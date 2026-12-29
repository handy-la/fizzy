require "test_helper"

# Authoring answers: docs/test-audits/fizzy-custom-4109.md.
class SubscriptionUsagesControllerTest < ActionDispatch::IntegrationTest
  include SubscriptionUsageTestHelper

  PATHS = [ [ :subscription_usages_path ], [ :subscription_usage_path, "claude-default" ], [ :subscription_usages_indicator_path ] ].freeze

  setup do
    travel_to Time.utc(2026, 12, 29, 22, 27)
    cookies[:timezone] = "America/Mexico_City"
  end

  teardown { ENV.delete("SUBSCRIPTION_USAGE_SOURCE_FILE") }

  test "an administrator reaches every route, from the menu too" do
    serve_usage usage_answer(usage_subscription)
    sign_in_as :kevin

    PATHS.each do |path|
      get public_send(*path)
      assert_response :success, path
    end
    get my_menu_path
    assert_select ".nav__hotkeys a[href=?]", subscription_usages_path, text: /Uso por suscripción/
    get root_path
    assert_select "header turbo-frame[id^=usage_indicator][src=?]", subscription_usages_indicator_path, 1
  end

  test "a member is refused by the server on every route and sees no way in" do
    serve_usage usage_answer(usage_subscription(windows: [ usage_window(remaining: 61) ]))
    sign_in_as :david

    PATHS.each do |path|
      get public_send(*path)
      assert_response :forbidden, path
      assert_no_match(/61 %|Claude/, response.body)
    end
    get my_menu_path
    assert_select "a[href=?]", subscription_usages_path, 0
    get root_path
    assert_select "turbo-frame[id^=usage_indicator]", 0
  end

  test "a menu kept by the browser follows a change of role" do
    sign_in_as :kevin
    get my_menu_path
    etag = response.headers["ETag"]

    get my_menu_path, headers: { "If-None-Match" => etag }
    assert_response :not_modified

    users(:kevin).update_columns(role: "member")
    get my_menu_path, headers: { "If-None-Match" => etag }
    assert_response :success
    assert_select "a[href=?]", subscription_usages_path, 0
  end

  test "a page answered to its own frame has no src, which Turbo would refuse" do
    serve_usage usage_answer(usage_subscription)
    sign_in_as :kevin

    get subscription_usages_path, headers: { "Turbo-Frame" => "subscription_usage" }

    assert_select "turbo-frame#subscription_usage:not([src])", 1
  end

  test "a reading made just now is not in the future" do
    show_index usage_subscription(measured_at: Time.current)

    assert_match "(hace menos de 1 min)", card("Claude").text.squish
  end

  test "the three providers are always there, and an unknown one shows no number and no bar" do
    show_index usage_subscription, usage_subscription("codex")

    assert_equal [ "Claude", "Codex", "AGY" ], css_select(".usage-card__title").map { |title| title.text.strip }
    agy = card("AGY")
    assert_match "No disponible", agy.text
    assert_no_match(/\d+ ?%/, agy.text)
    assert_empty agy.css("[role=meter]")
  end

  test "a positive balance names its window, its renewal and its date" do
    show_index usage_subscription(windows: [ usage_window(remaining: 89, resets_at: Time.utc(2027, 1, 1, 6)), usage_window("5h", remaining: 72.5, resets_at: 2.hours.from_now) ])

    text = card("Claude").text.squish
    assert_match "Disponible", text
    assert_match "Semanal Queda 89 % Se renueva vie 1 ene 2027, 00:00", text
    assert_match "5 horas Queda 72.5 % Se renueva hoy 18:27", text
    assert_match "Medido: hoy 16:22 (hace 5 min)", text
    assert_match "America/Mexico City (UTC−6)", response.body
    assert_no_red
  end

  test "a confirmed exhaustion is red with its text, and the page still tells the accounts apart" do
    show_index usage_subscription(account: "segunda", windows: [ usage_window(remaining: 0, exhausted: true) ]), usage_subscription(windows: [ usage_window(remaining: 80) ])

    assert_select ".usage-card--exhausted", 1
    assert_match "Agotada", card("Claude · segunda").text
    assert_match "Sin saldo en «Semanal»", card("Claude · segunda").text
    assert_match "Queda 80 %", card("Claude · principal").text
  end

  test "a limit of one model is not an exhausted account" do
    show_index usage_subscription(limits: [ usage_limit(model: "fable") ])

    assert_select ".usage-card--exhausted", 0
    assert_match "Límite confirmado sólo en Fable", card("Claude").text
    assert_match "La cuenta no está agotada.", card("Claude").text
  end

  test "below Dédalo's reserve is explained apart and is not red" do
    show_index usage_subscription(windows: [ usage_window(remaining: 9) ])

    assert_match "Bajo la reserva de Dédalo", card("Claude").text
    assert_match "Queda 9 %; la reserva es 15 %. No está agotada.", card("Claude").text
    assert_no_red
  end

  test "every read error is told by name, dated, and never red" do
    { "unauthorized" => "Error 401", "forbidden" => "Error 403", "rate_limited" => "Error 429", "timeout" => "no respondió a tiempo" }.each do |code, words|
      show_index usage_subscription(status: "error", error: code, windows: [ usage_window(remaining: 4) ], measured_at: 5.hours.ago, valid_until: 2.hours.ago)

      text = card("Claude").text.squish
      assert_match "No se pudo leer", text
      assert_match words, text
      assert_match "Quedaba 4 %", text
      assert_match "Última medición válida: hoy 11:27", text
      assert_no_red
    end
  end

  test "an expired measurement is old data, not the current balance" do
    show_index usage_subscription(valid_until: 1.minute.ago, windows: [ usage_window(remaining: 50) ])

    assert_match "Dato antiguo", card("Claude").text
    assert_match "Quedaba 50 %", card("Claude").text
    assert_no_match(/Disponible/, card("Claude").text)
  end

  test "a window past its renewal gives no number until it is measured again" do
    show_index usage_subscription(windows: [ usage_window("5h", remaining: 3, resets_at: 1.minute.ago) ])

    assert_match "Lectura incompleta", card("Claude").text
    assert_match "Ya se renovó; falta una medición nueva", card("Claude").text
    assert_no_match(/3 %/, card("Claude").text)
  end

  test "a confirmed limit stays red beside a failed read" do
    show_index usage_subscription(status: "error", error: "timeout", limits: [ usage_limit ], measured_at: 5.hours.ago, valid_until: 2.hours.ago)

    assert_select ".usage-card--exhausted", 1
    assert_match "Agotada: límite confirmado", card("Claude").text
    assert_match "No se pudo leer ahora", card("Claude").text
  end

  test "the detail keeps apart the quota, the reserve, the credits, the resets and the local activity" do
    serve_usage usage_answer(usage_subscription(credits_in_use: true, banked_resets: { "available" => 0, "checked_at" => 1.hour.ago.iso8601 },
      windows: [ usage_window(remaining: 9), usage_window(remaining: nil, model: "opus", resets_at: nil) ], limits: [ usage_limit(model: "fable") ]))
    sign_in_as :kevin

    get subscription_usage_path("claude-default")

    assert_response :success
    assert_match "Queda 9 % · usado 91 %", section("usage-quota")
    assert_match "Semanal · sólo Opus No disponible", section("usage-quota")
    assert_match "Semanal: queda 9 %, bajo la reserva.", section("usage-reserve")
    assert_match "En uso", section("usage-credits")
    assert_match "Saldo No disponible Moneda No disponible", section("usage-credits")
    assert_match "Disponibles 0", section("usage-resets")
    assert_match "No disponible en esta fuente", section("usage-activity")
    assert_match "Sólo el modelo Fable", section("usage-limits")
    assert_match "Próxima renovación No disponible La evidencia vale hasta hoy 17:17 (UTC−6) · en 50 min", section("usage-limits")
  end

  test "unknown credits and resets are said to be unknown" do
    serve_usage usage_answer(usage_subscription)
    sign_in_as :kevin

    get subscription_usage_path("claude-default")

    assert_match "No se sabe si esta cuenta usa créditos pagados", section("usage-credits")
    assert_match "No disponible", section("usage-resets")
    get subscription_usage_path("claude-inexistente")
    assert_response :not_found
  end

  test "the pages offer nothing that changes something" do
    serve_usage usage_answer(usage_subscription)
    sign_in_as :kevin

    [ subscription_usages_path, subscription_usage_path("claude-default") ].each do |path|
      get path
      assert_select "main form, main button, main input", 0
      assert_select "main a[data-turbo-method], main a[data-method]", 0
    end
  end

  test "a source that is missing or broken says so, with nothing invented" do
    sign_in_as :kevin

    get subscription_usages_path
    assert_match "La fuente de uso no está configurada.", response.body
    assert_no_red

    serve_usage "{"
    get subscription_usages_path
    assert_match "No se pudo leer a Dédalo: la respuesta no se pudo interpretar.", response.body
    assert_match "esto no indica un agotamiento", response.body
    assert_no_red
  end

  test "the detail of an account explains the failure when there is no reading to look it up in" do
    sign_in_as :kevin
    serve_usage "{"

    get subscription_usage_path("claude-segunda")
    assert_response :success
    assert_select "h1", text: "Claude · segunda"
    assert_match "No se pudo leer a Dédalo", response.body
    assert_no_red

    [ "otro-segunda", "claude-Persona@example", "claude" ].each do |id|
      get subscription_usage_path(id)
      assert_response :not_found, id
    end
  end

  test "what does not fit the contract never reaches the page" do
    show_index usage_subscription("codex", account: "persona@example.test"), usage_subscription.merge("home" => "/home/persona")

    assert_match "2 suscripciones no se muestran", response.body
    assert_no_match(%r{persona@example|/home/persona}, response.body)
  end

  test "the indicator names only the exhausted accounts" do
    indicator = show_indicator usage_subscription(limits: [ usage_limit(model: "fable") ], windows: [ usage_window(remaining: 5) ]), usage_subscription("codex", status: "error", error: "timeout")
    assert_equal "Uso", indicator.text.squish
    assert_equal "Uso por suscripción: sin agotamientos confirmados", indicator["aria-label"]
    assert_select ".usage-indicator--exhausted", 0

    spent = { windows: [ usage_window(remaining: 0, exhausted: true) ] }
    indicator = show_indicator usage_subscription(**spent), usage_subscription(account: "segunda", **spent), usage_subscription("codex", **spent)
    assert_equal "Agotadas: Claude · principal, Claude · segunda y 1 más", indicator.text.squish
    assert_equal "Uso por suscripción. Agotadas: Claude · principal, Claude · segunda, Codex.", indicator["aria-label"]
  end

  test "a source that cannot be read is not an exhaustion in the indicator" do
    serve_usage "{"
    sign_in_as :kevin

    get subscription_usages_indicator_path

    assert_select ".usage-indicator--exhausted", 0
    assert_select ".usage-indicator:not(.usage-when-outdated)", text: "Uso: sin lectura", count: 1
  end

  private
    def show_index(*subscriptions)
      serve_usage usage_answer(*subscriptions)
      sign_in_as :kevin
      get subscription_usages_path
      assert_response :success
    end

    def show_indicator(*subscriptions)
      serve_usage usage_answer(*subscriptions)
      sign_in_as :kevin
      get subscription_usages_indicator_path
      css_select("a.usage-until-outdated").sole
    end

    def card(name)
      css_select(".usage-card").find { |card| card.at_css("h2").text.strip == name }
    end

    def section(id)
      css_select("section[aria-labelledby=#{id}]").sole.text.squish
    end

    def assert_no_red
      assert_select "[class*='--exhausted']", 0
    end
end
