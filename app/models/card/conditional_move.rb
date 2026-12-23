# The receipt of a conditional move: a program moved the card from the column
# it read to another one, and nobody had moved it in between. The row is
# written in the same transaction as the move, so a receipt exists exactly when
# the move applied. A nil column is Maybe?. Writes go through
# Card::ConditionalMove::Request. Contract: docs/conditional-moves.md.
class Card::ConditionalMove < ApplicationRecord
  self.table_name = "card_conditional_moves"

  belongs_to :account, default: -> { card.account }
  belongs_to :card, class_name: "::Card"
  belongs_to :moved_by, class_name: "User", optional: true

  def same_request?(card:, from_column_id:, to_column_id:)
    card_id == card.id && self.from_column_id == from_column_id && self.to_column_id == to_column_id
  end
end
