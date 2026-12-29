# The conditional card creation, for a program: it creates the card only if the
# board still is as the program read it, and keeps the answer under the
# program's key. Authentication and board resolution are the existing ones
# (BoardScoped): a read-only token cannot write, and a board the user cannot
# reach is 404. The body is a bounded JSON object read as is: an unknown
# property is refused, never ignored. The ordinary creation
# (CardsController#create) is untouched. Contract: docs/conditional-cards.md.
class Boards::ConditionalCardsController < ApplicationController
  include BoardScoped

  STATUS = { created: :created, replayed: :ok, stale: :conflict, gone: :gone, not_found: :not_found, invalid: :unprocessable_entity }.freeze

  ignores_idempotency_keys only: :create, because: "Its body carries a key of its own, whose receipt lasts as long as the board"

  # Nobody knows from these whether the request was decided: send it again.
  rescue_from ActiveRecord::StatementTimeout, ActiveRecord::LockWaitTimeout, ActiveRecord::Deadlocked do
    response.headers["Retry-After"] = "1"
    render_error :service_unavailable, :busy
  end

  def create
    if request.raw_post.bytesize > Card::ConditionalCreation::Request::MAX_BODY_BYTES
      render_error :payload_too_large, :body_too_large
    elsif !request.content_mime_type&.json?
      render_error :unsupported_media_type, :json_required
    else
      answer Card::ConditionalCreation::Request.perform(board: @board, body: JSON.parse(request.raw_post), user: Current.user)
    end
  rescue JSON::ParserError
    # An empty body: Rails parses any other into params first, and answers 400.
    render_error :bad_request, :invalid_json
  end

  def show
    receipt = @board.conditional_creations.find_by(creator: Current.user, key: params[:key])

    if receipt.nil?
      render_error :not_found, :receipt_not_found
    elsif !receipt.created?
      render json: { receipt: receipt_json(receipt) }
    elsif card = receipt.accessible_card
      render json: { receipt: receipt_json(receipt), card: card_json(card) }
    else
      render_error :gone, :card_unavailable
    end
  end

  private
    def answer(result)
      if result.card
        render status: STATUS.fetch(result.status),
          json: { result: result.status.to_s, receipt: receipt_json(result.receipt), card: card_json(result.card) }
      else
        render_error STATUS.fetch(result.status), result.code, details: result.details, receipt: result.receipt && receipt_json(result.receipt)
      end
    end

    def receipt_json(receipt)
      { key: receipt.key, outcome: receipt.created? ? "created" : "rejected", decided_at: receipt.created_at.utc.iso8601(6) }
    end

    # The card as it is now, which on a replay may be elsewhere.
    def card_json(card)
      { number: card.number, board_id: card.board_id, url: card_url(card) }
    end

    def render_error(status, code, **details)
      render status: status, json: { error: code.to_s, **details.compact }
    end
end
