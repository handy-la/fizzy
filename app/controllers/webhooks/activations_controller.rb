class Webhooks::ActivationsController < ApplicationController
  include BoardScoped

  before_action :ensure_admin

  def create
    @webhook = @board.webhooks.find(params[:webhook_id])

    if idempotently { @webhook if @webhook.activate }
      respond_to do |format|
        format.html { redirect_to @webhook }
        format.json { render_activated_webhook }
      end
    else
      respond_to do |format|
        format.html { redirect_to @webhook, alert: @webhook.errors.full_messages.to_sentence }
        format.json { render json: @webhook.errors, status: :unprocessable_entity }
      end
    end
  end

  private
    def replay_idempotent_create(webhook_id)
      @webhook = @board.webhooks.find(webhook_id)
      render_activated_webhook
    end

    def render_activated_webhook
      render "webhooks/show", formats: :json, status: :created
    end
end
