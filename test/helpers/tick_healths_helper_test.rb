require "test_helper"

# Authoring and RED: docs/test-audits/handy-3786.md.
class TickHealthsHelperTest < ActionView::TestCase
  SUMMARY = "3 en espera: 2 a una persona, la más vieja de 5 h.".freeze

  test "an idle stage shows its waiting summary instead of the fixed label" do
    assert_equal SUMMARY, tick_health_label(stage("noop", SUMMARY))
    assert_equal SUMMARY, tick_health_label(stage("scheduled", SUMMARY))
  end

  test "an idle stage without a summary keeps its fixed label" do
    [ nil, "", "Sin cambios", "Sin cambios." ].each { assert_equal "Sin cambios", tick_health_label(stage("noop", it)) }
    [ nil, "Programado", "Ciclo completado." ].each { assert_equal "Programado", tick_health_label(stage("scheduled", it)) }
  end

  test "other states and stale evidence keep their labels whatever the phase says" do
    assert_equal "En curso", tick_health_label(stage("running", SUMMARY))
    assert_equal "Esperando CI", tick_health_label(stage("waiting_ci", SUMMARY))
    assert_equal "Desactualizado", tick_health_label(stage("noop", SUMMARY, freshness: "stale"))
  end

  private
    def stage(state, phase, freshness: "current")
      { "state" => state, "phase" => phase, "revision" => 1, "freshness" => freshness }
    end
end
