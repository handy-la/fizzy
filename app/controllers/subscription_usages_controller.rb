# Fizzy Custom #4109: the quota of this machine's subscriptions, for the owner
# and the administrators. Two GETs that write nothing, and nothing in them
# starts a login, a purchase, a reset or a change of account.
class SubscriptionUsagesController < ApplicationController
  before_action :ensure_admin
  before_action :set_report

  def index
  end

  def show
    @subscription = @report.find(params[:id])
  end

  private
    def ensure_admin
      render :denied, status: :forbidden unless Current.user.admin?
    end

    def set_report
      @report = SubscriptionUsage::Report.new
    end
end
