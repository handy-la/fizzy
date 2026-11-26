module Column::Notifiable
  extend ActiveSupport::Concern

  included do
    has_many :mutes, dependent: :delete_all
  end

  def entry_watchers
    board.watchers.where.not(id: mutes.select(:user_id))
  end

  def notifies_entry_to?(user)
    !mutes.exists?(user: user)
  end

  def notify_entry_to(user)
    mutes.where(user: user).delete_all
  end

  def mute_entry_for(user)
    mutes.create_or_find_by!(user: user)
  end
end
