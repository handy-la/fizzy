# Performance observations on a card, for an external producer (Dédalo).
# Authentication is the existing one (session or bearer token; a read-only
# token cannot write), and every request resolves the card through the user's
# accessible cards in the current account (CardScoped), so account, board
# access and card membership are checked on each operation. A closed card is
# found and written like any other: writing never reopens it. The body is a
# bounded JSON object read as is: an unknown property is refused, never
# ignored. Contract: docs/performance-observations.md.
class Cards::PerformanceObservationsController < ApplicationController
  include CardScoped

  STATUS = { created: :created, updated: :ok, replayed: :ok, invalid: :unprocessable_entity, conflict: :conflict }.freeze

  def show
    if Card::PerformanceObservation::Write.valid_key?(params[:key])
      render_document @card.performance_observations.find_by(key: params[:key])
    else
      render_error :unprocessable_entity, :invalid, details: [ { attribute: "key", code: "invalid_format" } ]
    end
  end

  def update
    if request.raw_post.bytesize > Card::PerformanceObservation::Write::MAX_BODY_BYTES
      render_error :payload_too_large, :body_too_large
    elsif !request.content_mime_type&.json?
      render_error :unsupported_media_type, :json_required
    else
      # Malformed JSON never gets here: Rails parses the body into params
      # before the action and answers 400 itself (docs/performance-observations.md).
      answer Card::PerformanceObservation::Write.perform(card: @card, key: params[:key], body: JSON.parse(request.raw_post), user: Current.user)
    end
  end

  private
    def answer(result)
      if result.success?
        render_document result.observation, status: STATUS.fetch(result.status)
      else
        render_error STATUS.fetch(result.status), result.code, details: result.details
      end
    end

    # `observation` is null only when the card has no row for the key;
    # otherwise it is exactly the stored object.
    def render_document(observation, status: :ok)
      render status: status, json: { card: { number: @card.number, board_id: @card.board_id }, observation: observation&.object }
    end

    def render_error(status, code, details: nil)
      render status: status, json: { error: code.to_s, details: details }.compact
    end
end
