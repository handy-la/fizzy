class Cards::SuggestionsController < ApplicationController
  include CardScoped

  before_action -> { response.headers["Cache-Control"] = "no-store" }
  # Refused before the key is claimed, so a resend once suggestions are configured runs (Handy #3892).
  before_action :ensure_suggestions_configured, only: :create
  # Claimed before the rate limit, so a resend answered from its key's marker spends none of it.
  honors_idempotency_keys only: :create
  rate_limit to: 10, within: 1.minute, by: -> { Current.user.id }, only: :create

  def create
    if params[:kind] == "title" && @card.drafted? && @card.title.blank? && sufficient_description?
      accept_request("title", params[:description].to_s)
    elsif params[:kind] == "comment" && @card.commentable?
      accept_request("comment")
    else
      head :no_content
    end
  end

  def show
    request = Card::SuggestionRequest.find_by!(card: @card, user: Current.user, token: params[:request_id])
    render json: request.state, status: request.reload.status.in?(%w[ pending running ]) ? :accepted : :ok
  end

  private
    def ensure_suggestions_configured
      head :service_unavailable if RubyLLM.config.openai_api_key.blank?
    end

    # The request a resend asked for, as it is now, answered as its create answered.
    def replay_idempotent_create(request_id)
      request = Card::SuggestionRequest.find_by!(id: request_id, card: @card, user: Current.user)
      render json: request.state, status: :accepted
    end

    def sufficient_description?
      description = params[:description].to_s
      description.bytesize <= Card::Suggestion::CONTEXT_LIMIT && ActionText::Content.new(description).to_plain_text.strip.length >= 20
    end

    def accept_request(kind, description = nil)
      @idempotent_record = request = Card::SuggestionRequest.request(@card, user: Current.user, kind: kind, description: description)
      render json: request.state, status: :accepted
    rescue Card::SuggestionQueue::Full => error
      response.headers["Retry-After"] = (error.retry_after || Card::Suggestion::REQUEST_TIMEOUT).to_s
      head :too_many_requests
    end
end
