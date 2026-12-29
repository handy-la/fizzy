# The part of the header that names the exhausted subscriptions. It is its own
# request so a slow source never delays a board.
class SubscriptionUsages::IndicatorsController < ApplicationController
  before_action :ensure_admin

  def show
    @report = SubscriptionUsage::Report.new
  end
end
