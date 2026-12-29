# Fizzy Custom #4109: the words of the usage panel. Every state has an icon and
# a text, and what nobody knows is said, never shown as a number.
module SubscriptionUsagesHelper
  USAGE_HEADLINES = {
    "exhausted" => [ "Agotada", "close-circle" ], "stale" => [ "Dato antiguo", "history" ], "error" => [ "No se pudo leer", "unseen" ],
    "unknown" => [ "No disponible", "minus" ], "reserve" => [ "Bajo la reserva de Dédalo", "lifebuoy" ],
    "incomplete" => [ "Lectura incompleta", "minus" ], "available" => [ "Disponible", "check-circle" ]
  }.freeze

  USAGE_ERRORS = {
    "unauthorized" => "Error 401: la fuente no aceptó la credencial.",
    "forbidden" => "Error 403: la fuente negó el acceso.",
    "rate_limited" => "Error 429: demasiadas consultas a la fuente. No es un agotamiento de la suscripción.",
    "timeout" => "La fuente no respondió a tiempo.",
    "unreachable" => "No se pudo conectar con la fuente.",
    "login_expired" => "La sesión de esta cuenta venció. Esta pantalla no la renueva.",
    "identity_mismatch" => "Respondió una cuenta distinta de la esperada. Esa lectura no se usa.",
    "not_configured" => "Dédalo no tiene una fuente de uso para esta suscripción.",
    "invalid_response" => "La fuente respondió algo que no se pudo interpretar.",
    "other" => "Error de lectura sin clasificar."
  }.freeze

  USAGE_SOURCE_ERRORS = {
    "timeout" => "no respondió a tiempo", "unreachable" => "no se pudo conectar", "missing_token" => "falta el token de lectura",
    "invalid_json" => "la respuesta no se pudo interpretar", "invalid_response" => "la respuesta no cumple el contrato",
    "too_large" => "la respuesta es demasiado grande", "http_401" => "error 401, no aceptó el token", "http_403" => "error 403, negó el acceso",
    "http_404" => "error 404, este Dédalo todavía no ofrece la lectura de uso", "http_429" => "error 429, demasiadas consultas"
  }.freeze

  USAGE_SUMMARY = {
    "exhausted" => [ "agotada", "agotadas" ], "reserve" => [ "bajo la reserva", "bajo la reserva" ],
    "unread" => [ "sin lectura actual", "sin lectura actual" ], "available" => [ "disponible", "disponibles" ]
  }.freeze

  USAGE_WINDOW_UNITS = { "m" => %w[ minuto minutos ], "h" => %w[ hora horas ], "d" => %w[ día días ] }.freeze
  USAGE_DAYS = %w[ dom lun mar mié jue vie sáb ].freeze
  USAGE_MONTHS = %w[ ene feb mar abr may jun jul ago sep oct nov dic ].freeze
  USAGE_INDICATOR_NAMES = 2

  def usage_name(report, subscription)
    name = SubscriptionUsage::PROVIDERS.fetch(subscription.provider)
    if report.shared_provider?(subscription) || !subscription.default_account?
      "#{name} · #{subscription.default_account? ? "principal" : subscription.account}"
    else
      name
    end
  end

  def usage_names(report, subscriptions)
    subscriptions.map { |subscription| usage_name(report, subscription) }
  end

  def usage_window_name(window)
    name = case window.name
    when nil then "Ventana sin nombre"
    when "weekly" then "Semanal"
    when /\A(\d+)([mhd])\z/ then "#{$1} #{USAGE_WINDOW_UNITS.fetch($2)[$1.to_i == 1 ? 0 : 1]}"
    else window.name
    end
    window.model ? "#{name} · sólo #{window.model.upcase_first}" : name
  end

  def usage_window_names(windows)
    windows.map { |window| "«#{usage_window_name(window)}»" }.to_sentence(two_words_connector: " y ", last_word_connector: " y ")
  end

  # The icon and the text of one state, never the colour alone.
  def usage_status(icon, title = nil, text = nil, modifier: nil, large: false)
    tag.p class: class_names("usage-status", ("usage-status--#{modifier}" if modifier), "usage-status--large": large) do
      concat icon_tag(icon)
      concat tag.span(safe_join([ (tag.strong(title) if title), text ].compact, " "))
    end
  end

  def usage_headline(subscription, reserve_percent, large: false)
    state = subscription.headline(reserve_percent)
    title, icon = USAGE_HEADLINES.fetch(state)
    title = "Agotada: límite confirmado" if state == "exhausted" && subscription.account_exhaustion.windows.none?
    title = "Fuente sin configurar" if subscription.error == "not_configured" && state.in?(%w[ error unknown ])

    usage_status icon, title, usage_explanation(state, subscription, reserve_percent),
      modifier: { "exhausted" => "exhausted", "reserve" => "reserve", "available" => "ok" }[state], large:
  end

  def usage_explanation(state, subscription, reserve_percent)
    case state
    when "exhausted" then usage_exhaustion_text(subscription.account_exhaustion)
    when "stale" then "#{subscription.valid_until&.past? ? "La medición venció #{usage_time(subscription.valid_until)}." : "La medición ya no es actual."} El saldo puede haber cambiado."
    when "error" then usage_error(subscription)
    when "unknown" then subscription.error ? usage_error(subscription) : "Dédalo todavía no tiene una medición de esta suscripción."
    when "reserve" then "Queda #{usage_percent(subscription.binding_window.remaining_percent)}; la reserva es #{usage_percent(reserve_percent)}. No está agotada."
    when "incomplete" then subscription.unmeasured_windows.any? ? "Falta el saldo actual de #{usage_window_names(subscription.unmeasured_windows)}." : "La fuente no dio el saldo de toda la cuenta."
    end
  end

  def usage_exhaustion_text(exhaustion)
    if exhaustion.windows.any?
      "Sin saldo en #{usage_window_names(exhaustion.windows)}. #{exhaustion.renews_at ? "Se renueva #{usage_time(exhaustion.renews_at)}." : "Renovación: no disponible."}"
    else
      "El proveedor rechazó una solicitud. La evidencia vale hasta #{usage_time(exhaustion.evidence_until)}."
    end
  end

  def usage_error(subscription)
    USAGE_ERRORS.fetch(subscription.error || "other")
  end

  def usage_source_error(report)
    USAGE_SOURCE_ERRORS[report.error] || "error #{report.error.to_s.delete_prefix("http_")}"
  end

  # How many subscriptions are in each state, in words.
  def usage_summary(report)
    counts = report.subscriptions.map { |subscription| subscription.headline(report.reserve_percent) }
      .map { |state| USAGE_SUMMARY.key?(state) ? state : "unread" }.tally
    USAGE_SUMMARY.keys.filter_map do |state|
      if count = counts[state]
        [ state, "#{count} #{USAGE_SUMMARY[state][count == 1 ? 0 : 1]}" ]
      end
    end
  end

  def usage_percent(value)
    number = value.positive? && value < 0.1 ? "menos de 0.1" : number_with_precision(value, precision: 1, strip_insignificant_zeros: true)
    "#{number} %"
  end

  def usage_unknown(text = "No disponible")
    tag.p(class: "usage-unknown") { icon_tag("minus") + text }
  end

  def usage_time_tag(time, offset: false)
    tag.time usage_time(time, offset:), datetime: time.utc.iso8601
  end

  # The server says the time in the person's zone, so it reads the same with
  # no JavaScript, and the zone is always named.
  def usage_time(time, offset: false)
    time = time.in_time_zone
    clock = time.strftime("%H:%M")
    day = case (time.to_date - Date.current).to_i
    when 0 then "hoy"
    when 1 then "mañana"
    when -1 then "ayer"
    else "#{USAGE_DAYS[time.wday]} #{time.day} #{USAGE_MONTHS[time.month - 1]} #{time.year},"
    end
    "#{day} #{clock}#{" (#{usage_offset(time)})" if offset}"
  end

  def usage_offset(time = Time.current)
    offset = time.in_time_zone.utc_offset
    hours, minutes = offset.abs.divmod(1.hour)
    offset.zero? ? "UTC" : "UTC#{offset.negative? ? "−" : "+"}#{hours}#{":%02d" % (minutes / 60) if minutes.positive?}"
  end

  def usage_distance(time)
    seconds = (time - Time.current).round
    "#{seconds.positive? ? "en" : "hace"} #{usage_duration(seconds.abs)}".tr(" ", "\u00a0")
  end

  def usage_duration(seconds)
    minutes = seconds / 60
    if minutes < 1
      "menos de 1 min"
    elsif minutes < 60
      "#{minutes} min"
    elsif minutes < 24 * 60
      [ "#{minutes / 60} h", ("#{minutes % 60} min" if (minutes % 60).positive?) ].compact.join(" ")
    else
      hours = minutes / 60
      [ "#{hours / 24} d", ("#{hours % 24} h" if (hours % 24).positive?) ].compact.join(" ")
    end
  end

  # A frame that already carries its content and reads itself again every minute.
  # It has no src: Turbo refuses an answer whose frame points at itself.
  def usage_page_frame(&)
    turbo_frame_tag("subscription_usage", refresh: "morph", target: "_top", class: "usage",
      data: { controller: "usage-refresh", usage_refresh_url_value: request.path, action: "turbo:frame-load->usage-refresh#loaded turbo:frame-missing->usage-refresh#missing" }, &)
  end

  def usage_back_link(label, path)
    link_to path, class: "btn btn--back btn--circle-mobile", data: { controller: "hotkey", action: "keydown.esc@document->hotkey#click" } do
      icon_tag("arrow-left") + tag.strong("Volver a #{label}", class: "overflow-ellipsis") + tag.kbd("ESC", class: "txt-x-small hide-on-touch")
    end
  end
end
