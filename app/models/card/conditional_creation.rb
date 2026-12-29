# The receipt of a conditional creation: what became of a program's request to
# create a card only if its board had not changed since the program read it. A
# receipt without a card is a rejection, and as final as a creation. The row is
# written in the transaction that decided. It outlives its card, so that a
# retry never creates again a card that somebody deleted. Writes go through
# Card::ConditionalCreation::Request. Contract: docs/conditional-cards.md.
class Card::ConditionalCreation < ApplicationRecord
  self.table_name = "card_conditional_creations"

  belongs_to :account, default: -> { board.account }
  belongs_to :board
  belongs_to :creator, class_name: "User"

  def created?
    card_id.present?
  end

  # The card as its creator can reach it now: a receipt grants no access.
  def accessible_card
    creator.accessible_cards.find_by(id: card_id) if created?
  end
end
