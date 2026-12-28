# A performance observation an external producer (Dédalo) records on a card,
# usually after the card is done: a measurement is due at `due_at`, and it is
# `pending` until the producer writes its outcome. One row per obligation key;
# `body` is exactly the object the producer wrote, and the API returns it as
# stored. Recording one never reopens, comments on or notifies about the card.
# Writes go through Card::PerformanceObservation::Write.
# Contract: docs/performance-observations.md.
class Card::PerformanceObservation < ApplicationRecord
  self.table_name = "card_performance_observations"

  # The state each sequence may carry: a pending obligation first, then its outcome.
  SEQUENCES = { "pending" => 1, "satisfied" => 2, "review_required" => 2, "inconclusive" => 2 }.freeze
  STATES = SEQUENCES.keys.freeze

  belongs_to :account, default: -> { card.account }
  belongs_to :card, class_name: "::Card", touch: true
  belongs_to :board
  belongs_to :written_by, class_name: "User", optional: true

  validates :state, inclusion: { in: STATES }

  scope :pending, -> { where(state: "pending") }

  def object
    JSON.parse(body)
  end

  def pending?
    state == "pending"
  end
end
