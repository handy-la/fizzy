# Texts of the performance-observation indicator on a done card. The date is
# when the producer will measure, given in UTC so the accessible name and the
# visible text read the same on every machine. Card previews are cached by the
# card, so no text here depends on the clock: a stored row is shown as stored.
module PerformanceObservationsHelper
  PERFORMANCE_OBSERVATION_STATE_TEXT = {
    "pending" => "Observación pendiente",
    "satisfied" => "Observación satisfactoria",
    "review_required" => "Observación: requiere revisión",
    "inconclusive" => "Observación sin conclusión"
  }.freeze

  def performance_observation_state_text(observation)
    PERFORMANCE_OBSERVATION_STATE_TEXT.fetch(observation.state)
  end

  def performance_observation_due_text(observation)
    "Fecha prevista: #{observation.due_at.utc.strftime("%Y-%m-%d %H:%M")} UTC"
  end

  # The human-condition modifier of the reused automatic-wait indicator: an
  # outcome that asks for a review is the one that needs a person.
  def performance_observation_attention(observations)
    observations.any? { it.state == "review_required" } ? "required" : "not_required"
  end

  def performance_observation_label(observations)
    items = observations.map { "#{performance_observation_state_text(it)}, #{performance_observation_due_text(it).downcase_first}" }
    "Rendimiento: #{items.join("; ")}"
  end
end
