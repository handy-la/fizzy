class Boards::Columns::EntryNotificationsController < ApplicationController
  include BoardScoped

  before_action :set_column

  def update
    if notify?
      @column.notify_entry_to(Current.user)
    else
      @column.mute_entry_for(Current.user)
    end

    respond_to do |format|
      format.html
      format.json { head :no_content }
    end
  end

  private
    def set_column
      @column = @board.columns.find(params[:column_id])
    end

    def notify?
      ActiveModel::Type::Boolean.new.cast(params.require(:notify))
    end
end
