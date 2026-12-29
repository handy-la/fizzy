require "application_system_test_case"

# Authoring answers: docs/test-audits/fizzy-custom-4109.md.
class SubscriptionUsagesSystemTest < ApplicationSystemTestCase
  include SubscriptionUsageTestHelper

  setup do
    serve_usage usage_answer(
      usage_subscription(windows: [ usage_window("5h", remaining: 72), usage_window(remaining: 38) ], limits: [ usage_limit(model: "fable") ]),
      usage_subscription(account: "segunda", windows: [ usage_window(remaining: 0, exhausted: true) ]),
      usage_subscription("codex", windows: [ usage_window(remaining: 9) ]))
    Capybara.using_wait_time(10) { sign_in_as(users(:kevin)) }
  end

  teardown { ENV.delete("SUBSCRIPTION_USAGE_SOURCE_FILE") }

  test "the indicator names the exhausted account and leads to the overview and its detail by keyboard" do
    visit root_url

    indicator = find(".usage-indicator--exhausted", text: "Agotada: Claude · segunda")
    assert_no_text "Uso: sin lectura"
    indicator.send_keys(:enter)

    assert_selector "h1", text: "Uso por suscripción"
    assert_selector ".usage-card", count: 4
    find(".usage-card__title a", text: "Codex").send_keys(:enter)

    assert_selector "h1", text: "Codex"
    assert_text "Semanal: queda 9 %, bajo la reserva."
    find("body").send_keys(:escape)
    assert_selector "h1", text: "Uso por suscripción"
  end

  test "Actualizar reads the page again in place, and the indicator survives the visit" do
    visit subscription_usages_url
    assert_selector ".usage-card--exhausted", count: 1
    assert_selector ".usage-indicator--exhausted"

    serve_usage usage_answer(usage_subscription(windows: [ usage_window(remaining: 55) ]))
    find_link("Actualizar").send_keys(:enter)

    assert_text "Queda 55 %"
    assert_no_selector ".usage-card--exhausted"
    assert_equal "Actualizar", evaluate_script("document.activeElement.textContent.trim()")
    assert_current_path subscription_usages_path
  end

  test "evidence that cannot be read again for minutes stops being red" do
    visit subscription_usages_url
    assert_selector ".usage-indicator--exhausted"
    assert_selector "turbo-frame[id^=usage_indicator][complete]:not([busy])", visible: :all

    execute_script <<~JS
      window.fetch = () => Promise.reject(new TypeError("offline"))
      document.querySelectorAll("[data-controller~=usage-refresh]").forEach(frame => frame.dataset.loadedAt = Date.now() - 4 * 60_000)
      document.dispatchEvent(new Event("visibilitychange"))
    JS

    assert_text "Uso: sin lectura"
    assert_no_selector ".usage-indicator--exhausted"
    assert_text "Esta página no se ha podido actualizar en los últimos minutos."
  end

  test "an error page of the server does not take the person out of the panel" do
    visit subscription_usages_url
    assert_selector ".usage-card", count: 4

    execute_script <<~JS
      window.answered = 0
      window.fetch = async () => { window.answered++; return new Response("<html><body>Error 500</body></html>", { status: 500, headers: { "Content-Type": "text/html" } }) }
    JS
    find_link("Actualizar").click
    assert_selector "#subscription_usage[complete]:not([busy])", visible: :all

    assert_equal 1, evaluate_script("window.answered")
    assert_selector ".usage-card", count: 4
    assert_no_text "Error 500"
  end

  test "on a phone nothing overflows and the indicator stays in sight" do
    window = page.current_window
    original_size = window.size
    window.resize_to(390, 844)

    [ subscription_usages_url, subscription_usage_url("claude-segunda") ].each do |url|
      visit url
      assert_selector ".usage-indicator--exhausted", text: "Agotada: Claude · segunda"
      assert_selector ".usage-notice, .usage-card, .usage-panel"
      assert evaluate_script("document.documentElement.scrollWidth <= document.documentElement.clientWidth"), url
    end
  ensure
    window.resize_to(*original_size)
  end
end
