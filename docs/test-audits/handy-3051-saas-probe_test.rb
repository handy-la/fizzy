# Validación alternativa de Handy 3051 para pruebas de saas/test que el bundle OSS no carga.
# Ver docs/test-audits/handy-3051.md. No forma parte de la suite: se corre a mano con
#   SAAS=false BUNDLE_GEMFILE=Gemfile bin/rails test docs/test-audits/handy-3051-saas-probe_test.rb
require "test_helper"
require "kamal"

class Handy3051SaasProbeTest < ActionDispatch::IntegrationTest
  # saas/test/lib/oauth_cimd_allowed_hosts_test.rb, mismo contrato y mismas aserciones. El ERB de
  # saas/config/deploy.yml busca la gema privada fizzy-saas sólo para secrets_path; aquí esa
  # búsqueda devuelve saas/, y nada más cambia.
  test "production recognizes the metadata document hosts the tests do" do
    assert_equal Rails.application.config.x.oauth.cimd_allowed_hosts, production_hosts
    assert_includes production_hosts, "www.perplexity.ai"
    assert_includes production_hosts, "platform.muse.ai"
  end

  # saas/test/lib/yabeda/oauth_test.rb: saas/lib/yabeda/oauth.rb convierte cada evento en un contador
  # con las claves del payload como etiquetas. Aquí se leen los mismos eventos, en los mismos casos.
  test "metadata document fetches and the clients they create, by outcome and tier" do
    url = "https://tools.example.com/client.json"
    WebMock.disable_net_connect!(allow_localhost: true)
    stub_dns_resolution("93.184.216.34")
    stub_request(:get, url).to_return status: 200, headers: { content_type: "application/json" },
      body: { client_id: url, client_name: "Tools", redirect_uris: [ "https://tools.example.com/callback" ] }.to_json

    events = capture_events do
      assert Oauth::ClientMetadata::Resolver.resolve_for_intake(url, requester: identities(:david)).success?
    end

    assert_equal [ { outcome: "ok" } ], tags(events, "cimd_fetch.oauth")
    assert_equal [ { tier: "open" } ], tags(events, "cimd_client_created.oauth")
    events.each { |_, payload| assert_not_includes payload.values.map(&:to_s), url }
  ensure
    WebMock.allow_net_connect!
  end

  test "metadata document refusals, by reason and tier, never by domain" do
    config = Rails.application.config.x.oauth
    saved = config.cimd_blocked_domains
    config.cimd_blocked_domains = %w[ example.com ]

    events = capture_events do
      assert_equal :blocked_domain, Oauth::ClientMetadata::Resolver.resolve_for_intake("https://tools.example.com/client.json", requester: identities(:david)).outcome
    end

    assert_equal [ { reason: "blocked_domain", tier: "open" } ], tags(events, "cimd_refusal.oauth")
    # El suscriptor sólo lee reason y tier; el dominio puede ir en el payload (para el log), nunca como etiqueta.
    assert_equal %i[ reason tier ], YABEDA_TAGS.fetch("cimd_refusal.oauth")
  ensure
    config.cimd_blocked_domains = saved
  end

  test "fetch lease admissions, and the backend failures that refuse" do
    config = Rails.application.config.x.oauth
    saved = config.cimd_fetch_lease
    config.cimd_fetch_lease = true

    events = capture_events do
      Oauth::ClientMetadata::FetchLease.admit { }
      # La prueba de upstream corre en MySQL (NamedLocks); con SQLite el backend es FileSlots.
      Oauth::ClientMetadata::FetchLease::NamedLocks.stubs(:acquire).raises(ActiveRecord::StatementInvalid, "boom")
      Oauth::ClientMetadata::FetchLease::FileSlots.stubs(:acquire).raises(Errno::EACCES)
      Oauth::ClientMetadata::FetchLease.admit { }
    end

    assert_equal [ { outcome: "admitted" }, { outcome: "refused" } ], tags(events, "cimd_lease.oauth")
    assert_equal [ { operation: "acquire" } ], tags(events, "cimd_lease_error.oauth")
  ensure
    config.cimd_fetch_lease = saved
  end

  # Las etiquetas que saas/lib/yabeda/oauth.rb lee de cada evento, leídas del propio archivo.
  YABEDA_TAGS = Rails.root.join("saas/lib/yabeda/oauth.rb").read
    .scan(/subscribe "(cimd_[a-z_]+\.oauth)" do \|event\|\n\s+\w+\.increment\(\{ ([^}]+) \}\)/)
    .to_h { |name, body| [ name, body.scan(/(\w+): event\.payload/).flatten.map(&:to_sym) ] }

  private
    def production_hosts
      web = configuration.role(:web)
      web.env(web.hosts.first).clear.fetch("OAUTH_CIMD_ALLOWED_HOSTS").split
    end

    def configuration
      saas_gem = Struct.new(:gem_dir).new(Rails.root.join("saas").to_s)
      # Gem::Specification define su propio .stubs (sin argumentos), que tapa el de mocha.
      Mocha::ObjectMethods.instance_method(:stubs).bind_call(Gem::Specification, :find_by_name).with("fizzy-saas").returns(saas_gem)
      Kamal::Configuration.create_from \
        config_file: Rails.root.join("saas/config/deploy.yml"), destination: "production", version: "test"
    end

    def capture_events(&block)
      events = []
      callback = ->(name, _start, _finish, _id, payload) { events << [ name, payload ] if name.start_with?("cimd_") }
      ActiveSupport::Notifications.subscribed(callback, /\Acimd_.*\.oauth\z/, &block)
      events
    end

    # Lo que el suscriptor de Yabeda etiquetaría: sólo sus claves, en texto.
    def tags(events, name)
      keys = YABEDA_TAGS.fetch(name)
      events.select { |event_name, _| event_name == name }.map { |_, payload| keys.to_h { |key| [ key, payload[key].to_s ] } }
    end
end
