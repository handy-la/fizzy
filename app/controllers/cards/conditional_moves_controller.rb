# The conditional card move, for a program (Dédalo): it moves the card only if
# it is still active in the column the program read, and keeps a receipt under
# the program's key. Authentication and card resolution are the existing ones
# (CardScoped): a read-only token cannot write, and a card the user cannot
# reach is 404. The body is a bounded JSON object read as is: an unknown
# property is refused, never ignored. The ordinary move (Cards::TriagesController)
# is untouched. Contract: docs/conditional-moves.md.
class Cards::ConditionalMovesController < ApplicationController
  include CardScoped

  STATUS = { moved: :created, replayed: :ok, invalid: :unprocessable_entity, conflict: :conflict }.freeze

  def create
    if request.raw_post.bytesize > Card::ConditionalMove::Request::MAX_BODY_BYTES
      render_error :payload_too_large, :body_too_large
    elsif !request.content_mime_type&.json?
      render_error :unsupported_media_type, :json_required
    else
      answer Card::ConditionalMove::Request.perform(card: @card, body: JSON.parse(request.raw_post), user: Current.user)
    end
  rescue JSON::ParserError
    render_error :bad_request, :invalid_json
  end

  def show
    if receipt = @card.conditional_moves.find_by(key: params[:key])
      render json: { receipt: receipt_json(receipt), card: card_json }
    else
      render_error :not_found, :receipt_not_found
    end
  end

  private
    def answer(result)
      @card.reload

      if result.success?
        render status: STATUS.fetch(result.status), json: { result: result.status.to_s, receipt: receipt_json(result.receipt), card: card_json }
      else
        render_error STATUS.fetch(result.status), result.code, details: result.details, card: card_json
      end
    end

    def receipt_json(receipt)
      { key: receipt.key, card_number: @card.number, from_column_id: receipt.from_column_id, to_column_id: receipt.to_column_id,
        moved_by_id: receipt.moved_by_id, moved_at: receipt.created_at.utc.iso8601(6) }
    end

    # The card as it is now, after the move or after the refusal.
    def card_json
      { number: @card.number, board_id: @card.board_id, state: card_state, column_id: @card.column_id, column_name: @card.column&.name }
    end

    def card_state
      if @card.closed? then "closed"
      elsif @card.postponed? then "postponed"
      elsif !@card.published? then "drafted"
      else "active"
      end
    end

    def render_error(status, code, details: nil, card: nil)
      render status: status, json: { error: code.to_s, details: details, card: card }.compact
    end
end
