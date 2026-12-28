# Performance observations recorded on the card (Card::PerformanceObservation).
# They stay with the card after it closes, and closing, reopening or moving the
# card does not change them. Contract: docs/performance-observations.md.
module Card::PerformanceObservable
  extend ActiveSupport::Concern

  included do
    has_many :performance_observations, class_name: "Card::PerformanceObservation", dependent: :delete_all

    scope :with_pending_performance_observation, -> {
      where(id: Card::PerformanceObservation.pending.select(:card_id))
    }
  end

  # In the order the card shows them, from the preloaded rows when there are any.
  def presented_performance_observations
    performance_observations.sort_by { [ it.pending? ? 0 : 1, it.due_at, it.key ] }
  end
end
