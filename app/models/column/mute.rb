class Column::Mute < ApplicationRecord
  belongs_to :account, default: -> { column.account }
  belongs_to :column
  belongs_to :user
end
