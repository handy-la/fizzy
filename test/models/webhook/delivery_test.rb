require "test_helper"

class Webhook::DeliveryTest < ActiveSupport::TestCase
  PUBLIC_TEST_IP = "93.184.216.34" # example.com's real IP, used as a public IP stand-in

  setup do
    freeze_time
    webhook_deliveries(:in_progress).completed!
    stub_dns_resolution(PUBLIC_TEST_IP)
  end

  test "create" do
    webhook = webhooks(:active)
    event = events(:layout_commented)
    delivery = Webhook::Delivery.create!(webhook: webhook, event: event)

    assert_equal "pending", delivery.state
  end

  test "succeeded" do
    webhook = webhooks(:active)
    event = events(:layout_commented)
    delivery = Webhook::Delivery.new(
      webhook: webhook,
      event: event,
      response: { code: 200 },
      state: :completed
    )
    assert delivery.succeeded?

    delivery.response[:code] = 422
    assert_not delivery.succeeded?, "resonse must have a 2XX status"

    delivery.response[:code] = 200
    delivery.state = :pending
    assert_not delivery.succeeded?, "state must be completed"

    delivery.state = :in_progress
    assert_not delivery.succeeded?, "state must be completed"

    delivery.state = :errored
    assert_not delivery.succeeded?, "state must be completed"

    delivery.state = :completed
    delivery.response[:error] = :destination_unreachable

    assert_not delivery.succeeded?, "the response can't have an error"
  end

  test "sanitized_request strips signature headers" do
    delivery = webhook_deliveries(:successfully_completed)
    delivery.update!(request: {
      headers: {
        "User-Agent" => "fizzy/1.0.0 Webhook",
        "Content-Type" => "application/json",
        "X-Webhook-Signature" => "super-secret-signature",
        "X-Webhook-Attempt-Signature" => "super-secret-attempt-signature",
        "X-Webhook-Timestamp" => "2025-12-05T19:36:35.401Z"
      }
    })

    result = delivery.sanitized_request
    assert_equal %w[ User-Agent Content-Type X-Webhook-Timestamp ], result[:headers].keys
    assert_not result[:headers].key?("X-Webhook-Signature")
    assert_not result[:headers].key?("X-Webhook-Attempt-Signature")
  end

  test "sanitized_request returns nil when request is blank" do
    delivery = webhook_deliveries(:pending)
    delivery.update_columns(request: nil)

    assert_nil delivery.sanitized_request
  end

  test "response_summary returns code and error" do
    delivery = webhook_deliveries(:successfully_completed)
    delivery.update!(response: { code: 200, error: nil })

    result = delivery.response_summary
    assert_equal 200, result[:code]
    assert_nil result[:error]
  end

  test "response_summary returns nil when response is blank" do
    delivery = webhook_deliveries(:pending)
    delivery.update_columns(response: nil)

    assert_nil delivery.response_summary
  end

  test "deliver_later" do
    delivery = webhook_deliveries(:pending)

    assert_enqueued_with job: Webhook::DispatchJob do
      delivery.deliver_later
    end
  end

  test "deliver" do
    delivery = webhook_deliveries(:pending)
    delivery.event.update_column(:created_at, 1.day.ago)
    sent = nil

    stub_request(:post, delivery.webhook.url)
      .with { |request| sent = request; true }
      .to_return(status: 200, headers: { "content-type" => "application/json" })

    assert_equal "pending", delivery.state

    tracker = delivery.webhook.delinquency_tracker
    tracker.update!(consecutive_failures_count: 0)

    assert_no_difference -> { tracker.reload.consecutive_failures_count } do
      delivery.deliver
    end

    assert delivery.persisted?
    assert_equal "completed", delivery.state
    assert delivery.request[:headers].present?
    assert_equal 200, delivery.response[:code]
    assert delivery.response[:error].blank?
    assert delivery.succeeded?
    assert_equal Time.current.utc.iso8601(6), sent.headers["X-Webhook-Timestamp"]
    assert_equal OpenSSL::HMAC.hexdigest("SHA256", delivery.webhook.signing_secret, sent.body),
      sent.headers["X-Webhook-Signature"]
    assert_equal OpenSSL::HMAC.hexdigest("SHA256", delivery.webhook.signing_secret,
      "#{sent.headers['X-Webhook-Timestamp']}.#{sent.body}"), sent.headers["X-Webhook-Attempt-Signature"]
  end

  test "deliver a comment whose body has a content attachment" do
    comment = comments(:layout_overflowing_david)
    comment.update! body: %(<action-text-attachment content-type="text/html" content="&lt;p&gt;Embedded content&lt;/p&gt;"></action-text-attachment>)
    delivery = Webhook::Delivery.create!(webhook: webhooks(:active), event: events(:layout_commented))

    request_stub = stub_request(:post, delivery.webhook.url)
      .with { |request| JSON.parse(request.body).dig("eventable", "body", "html").include?("Embedded content") }
      .to_return(status: 200, headers: { "content-type" => "application/json" })

    delivery.deliver

    assert_requested request_stub
    assert_equal "completed", delivery.state
  end

  test "deliver when the network timeouts" do
    delivery = webhook_deliveries(:pending)
    stub_request(:post, delivery.webhook.url).to_timeout

    tracker = delivery.webhook.delinquency_tracker
    assert_no_difference -> { tracker.reload.consecutive_failures_count } do
      delivery.deliver
    end

    assert_equal "pending", delivery.state
    assert_equal "connection_timeout", delivery.response[:error]
    assert_not delivery.succeeded?
  end

  # Handy #2372: the 2 × ENDPOINT_TIMEOUT budget covers the whole request.
  # A response that is slow before its first byte used to end only when it
  # arrived, because the deadline was checked per body chunk.
  test "deliver gives up when the whole request passes its total deadline" do
    delivery = webhook_deliveries(:pending)
    stub_const(Webhook::Delivery, :ENDPOINT_TIMEOUT, 0.1.seconds) do
      stub_request(:post, delivery.webhook.url).to_return(->(_request) { sleep 1.5; { status: 200, body: "" } })

      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      delivery.deliver
      elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started

      assert_equal "connection_timeout", delivery.response[:error]
      assert_operator elapsed, :<, 1.0, "the request stopped at its deadline, not when the response arrived"
    end
  end

  test "deliver when the connection is refused" do
    delivery = webhook_deliveries(:pending)
    stub_request(:post, delivery.webhook.url).to_raise(Errno::ECONNREFUSED)

    delivery.deliver

    assert_equal "pending", delivery.state
    assert_equal "destination_unreachable", delivery.response[:error]
  end

  test "deliver when the network can't reach the destination" do
    [ Errno::ENETUNREACH, Errno::EADDRNOTAVAIL, Errno::EAFNOSUPPORT, Errno::EPIPE ].each do |error|
      delivery = Webhook::Delivery.create!(webhook: webhooks(:active), event: events(:layout_commented))
      stub_request(:post, delivery.webhook.url).to_raise(error)

      # The fork retries an unreachable destination before it counts a failure (Handy 942).
      tracker = delivery.webhook.delinquency_tracker
      assert_no_difference -> { tracker.reload.consecutive_failures_count }, error.name do
        delivery.deliver
      end

      assert_equal "pending", delivery.state, error.name
      assert_equal "destination_unreachable", delivery.response[:error], error.name
      # A pending delivery holds back later ones on the same card; isolate each error.
      delivery.destroy!
    end
  end

  test "deliver when an SSL error occurs" do
    delivery = webhook_deliveries(:pending)
    stub_request(:post, delivery.webhook.url).to_raise(OpenSSL::SSL::SSLError)

    delivery.deliver

    assert_equal "pending", delivery.state
    assert_equal "failed_tls", delivery.response[:error]
  end

  test "deliver when the destination answers with something other than HTTP" do
    [ EOFError, Net::HTTPBadResponse, Net::HTTPHeaderSyntaxError ].each do |error|
      delivery = Webhook::Delivery.create!(webhook: webhooks(:active), event: events(:layout_commented))
      stub_request(:post, delivery.webhook.url).to_raise(error)

      tracker = delivery.webhook.delinquency_tracker
      assert_difference -> { tracker.reload.consecutive_failures_count }, 1, error.name do
        delivery.deliver
      end

      assert_equal "completed", delivery.state, error.name
      assert_equal "invalid_response", delivery.response[:error], error.name
    end
  end

  test "deliver when the response has a malformed header" do
    delivery = webhook_deliveries(:pending)
    stub_request(:post, delivery.webhook.url).to_raise(ArgumentError.new("header field value cannot include CR/LF"))

    tracker = delivery.webhook.delinquency_tracker
    assert_difference -> { tracker.reload.consecutive_failures_count }, 1 do
      delivery.deliver
    end

    assert_equal "completed", delivery.state
    assert_equal "invalid_response", delivery.response[:error]
  end

  test "deliver still fails the job when the payload can't be built" do
    delivery = webhook_deliveries(:pending)
    # deliver reloads the delivery, and with it the webhook and its renderer.
    ActionController::Renderer.any_instance.stubs(:render).raises(ArgumentError)

    assert_raises(ArgumentError) { delivery.deliver }
    assert_equal "errored", delivery.state
  end

  test "deliver asks for an uncompressed response" do
    delivery = webhook_deliveries(:pending)
    stub_request(:post, delivery.webhook.url).to_return(status: 200)

    delivery.deliver

    assert_requested :post, delivery.webhook.url, headers: { "Accept-Encoding" => "identity" }
  end

  test "deliver refuses a port other than 80 or 443 without connecting" do
    webhook = webhooks(:active)
    webhook.update_column :url, "https://example.com:25/webhook"
    delivery = Webhook::Delivery.create!(webhook: webhook, event: events(:layout_commented))

    tracker = webhook.delinquency_tracker
    assert_difference -> { tracker.reload.consecutive_failures_count }, 1 do
      delivery.deliver
    end

    assert_not_requested :post, "https://example.com:25/webhook"
    assert_equal "completed", delivery.state
    assert_equal "forbidden_port", delivery.response[:error]
  end

  test "deliver when an unexpected error occurs" do
    delivery = webhook_deliveries(:pending)
    stub_request(:post, delivery.webhook.url).to_raise(StandardError, "Unexpected error")

    assert_raises(StandardError) do
      delivery.deliver
    end

    assert_equal "errored", delivery.state
  end

  test "deliver with basecamp webhook format" do
    webhook = Webhook.create!(
      board: boards(:writebook),
      name: "Basecamp",
      url: "https://3.basecamp.com/123/integrations/webhook/buckets/456/chats/789/lines"
    )
    event = events(:layout_commented)
    delivery = Webhook::Delivery.create!(webhook: webhook, event: event)

    request_stub = stub_request(:post, webhook.url)
      .with do |request|
        body = URI.decode_www_form(request.body).to_h
        body.key?("content") && body["content"].present? &&
        request.headers["Content-Type"] == "application/x-www-form-urlencoded"
      end
      .to_return(status: 200)

    delivery.deliver

    assert_requested request_stub
    assert delivery.succeeded?
  end

  test "deliver with campfire webhook format" do
    webhook = Webhook.create!(
      board: boards(:writebook),
      name: "Campfire",
      url: "https://example.com/rooms/123/456-room-name/messages"
    )
    event = events(:layout_commented)
    delivery = Webhook::Delivery.create!(webhook: webhook, event: event)

    request_stub = stub_request(:post, webhook.url)
      .with do |request|
        request.body.is_a?(String) && !request.body.start_with?("{") && request.body.present? &&
        request.headers["Content-Type"] == "text/html"
      end
      .to_return(status: 200)

    delivery.deliver

    assert_requested request_stub
    assert delivery.succeeded?
  end

  test "deliver with slack webhook format" do
    webhook = Webhook.create!(
      board: boards(:writebook),
      name: "Slack",
      url: "https://hooks.slack.com/services/T12345678/B12345678/abcdefghijklmnopqrstuvwx" # gitleaks:allow
    )
    event = events(:layout_commented)
    delivery = Webhook::Delivery.create!(webhook: webhook, event: event)

    request_stub = stub_request(:post, webhook.url)
      .with do |request|
        body = JSON.parse(request.body)
        body.key?("text") && body["text"].present? &&
        request.headers["Content-Type"] == "application/json"
      end
      .to_return(status: 200)

    delivery.deliver

    assert_requested request_stub
    assert delivery.succeeded?
  end

  test "deliver with generic webhook format" do
    webhook = Webhook.create!(
      board: boards(:writebook),
      name: "Generic",
      url: "https://example.com/webhook"
    )
    event = events(:layout_commented)
    delivery = Webhook::Delivery.create!(webhook: webhook, event: event)

    request_stub = stub_request(:post, webhook.url)
      .with do |request|
        body = JSON.parse(request.body)
        body.present? && !body.key?("line") && !body.key?("text") &&
        request.headers["Content-Type"] == "application/json"
      end
      .to_return(status: 200)

    delivery.deliver

    assert_requested request_stub
    assert delivery.succeeded?
  end

  test "retry 530 and 500 without counting delinquency" do
    [ 530, 500 ].each do |code|
      webhook = Webhook.create!(board: boards(:writebook), name: "Retry", url: "https://example.com/retry")
      delivery = Webhook::Delivery.create!(webhook: webhook, event: events(:shipping_closed))
      stub_request(:post, delivery.webhook.url).to_return(status: code)
      tracker = delivery.webhook.delinquency_tracker
      tracker.update!(consecutive_failures_count: 9, first_failure_at: 2.hours.ago)

      delivery.deliver
      assert_equal 1.minute.from_now, Time.iso8601(delivery.request[:next_attempt_at])

      assert delivery.reload.pending?
      assert_equal 9, tracker.reload.consecutive_failures_count
      assert delivery.webhook.reload.active?
      delivery.destroy!
    end
  end

  test "4xx is terminal without retry" do
    delivery = webhook_deliveries(:pending)
    stub_request(:post, delivery.webhook.url).to_return(status: 403)

    assert_no_enqueued_jobs only: Webhook::DeliveryJob do
      delivery.deliver
    end

    assert delivery.reload.completed?
    assert_equal 403, delivery.response[:code]
  end

  test "retry succeeds with the same signed bytes and event id" do
    delivery = webhook_deliveries(:pending)
    bodies = []
    signatures = []
    timestamps = []
    attempt_signatures = []
    stub_request(:post, delivery.webhook.url).to_return do |request|
      bodies << request.body
      signatures << request.headers["X-Webhook-Signature"]
      timestamps << request.headers["X-Webhook-Timestamp"]
      attempt_signatures << request.headers["X-Webhook-Attempt-Signature"]
      { status: bodies.size == 1 ? 530 : 200 }
    end

    delivery.deliver
    # An old pending request has only the body signature and the event date.
    legacy_headers = delivery.reload.request[:headers].except("X-Webhook-Attempt-Signature")
    legacy_headers["X-Webhook-Timestamp"] = delivery.event.created_at.utc.iso8601
    delivery.update!(request: delivery.request.merge(headers: legacy_headers))
    events(:shipping_closed).eventable.update_column(:title, "Changed after first attempt")
    travel 6.minutes do
      delivery.reload.deliver
    end

    assert delivery.reload.succeeded?
    assert_equal 2, bodies.size
    assert_equal bodies.first, bodies.last
    assert_equal delivery.event_id, JSON.parse(bodies.last)["id"]
    assert_equal signatures.first, signatures.last
    assert_equal [ Time.current.utc.iso8601(6), 6.minutes.from_now.utc.iso8601(6) ], timestamps
    2.times do |index|
      assert_equal OpenSSL::HMAC.hexdigest("SHA256", delivery.webhook.signing_secret,
        "#{timestamps[index]}.#{bodies[index]}"), attempt_signatures[index]
    end
    assert_not_equal attempt_signatures.first, attempt_signatures.last
    assert_equal 0, delivery.webhook.delinquency_tracker.reload.consecutive_failures_count

    delivery.deliver
    assert_equal 2, bodies.size, "a duplicate job must not resend a terminal delivery"
  end

  test "later delivery on the same card waits but another card proceeds" do
    first = webhook_deliveries(:pending)
    comment_event = Event.create!(eventable: comments(:shipping_1), board: first.event.board,
      creator: first.event.creator, action: "comment_created")
    second = Webhook::Delivery.create!(webhook: first.webhook, event: comment_event)
    other = Webhook::Delivery.create!(webhook: first.webhook, event: events(:logo_published))
    # Historical unfinished fixtures must not block the unrelated card.
    webhook_deliveries(:in_progress).completed!
    seen = []
    stub_request(:post, first.webhook.url).to_return do |request|
      seen << JSON.parse(request.body)["id"]
      { status: seen.size == 1 ? 530 : 200 }
    end

    first.deliver
    second.deliver
    assert_equal [ first.event_id ], seen
    other.deliver
    assert_equal [ first.event_id, other.event_id ], seen
    travel 1.minute do
      first.reload.deliver
      second.reload.deliver
    end
    assert first.reload.succeeded?
    assert second.reload.succeeded?
    assert_equal [ first.event_id, other.event_id, first.event_id, second.event_id ], seen
  end

  test "a stale interrupted delivery recovers before its later comment" do
    first = webhook_deliveries(:pending)
    comment_event = Event.create!(eventable: comments(:shipping_1), board: first.event.board,
      creator: first.event.creator, action: "comment_created")
    second = Webhook::Delivery.create!(webhook: first.webhook, event: comment_event)
    seen = []
    stub_request(:post, first.webhook.url).to_return do |request|
      seen << JSON.parse(request.body)["id"]
      { status: 200 }
    end
    first.update!(state: :in_progress, updated_at: 6.minutes.ago)
    Webhook::Delivery.recover_stalled

    second.deliver
    assert_empty seen
    assert first.reload.pending?
    assert_enqueued_with job: Webhook::DispatchJob
    first.deliver
    travel 1.minute do
      second.deliver
    end
    assert first.reload.succeeded?
    assert second.reload.succeeded?
    assert_equal [ first.event_id, second.event_id ], seen
  end

  test "an interrupted request preserves bytes and its active lease is respected" do
    delivery = webhook_deliveries(:pending)
    bodies = []
    attempt_headers = []
    stub_request(:post, delivery.webhook.url).to_return do |request|
      bodies << request.body
      attempt_headers << request.headers.slice("X-Webhook-Timestamp", "X-Webhook-Attempt-Signature")
      raise SystemExit if bodies.size == 1
      { status: 200 }
    end

    assert_raises(SystemExit) { delivery.deliver }
    assert delivery.reload.in_progress?
    delivery.deliver
    assert_equal 1, bodies.size, "an active request must not be reclaimed"
    delivery.event.eventable.update_column(:title, "Changed while worker was stopped")

    travel 6.minutes do
      delivery.deliver
    end
    assert delivery.reload.succeeded?
    assert_equal 2, bodies.size
    assert_equal bodies.first, bodies.last
    assert_equal 6.minutes.from_now.utc.iso8601(6), attempt_headers.last["X-Webhook-Timestamp"]
    assert_equal OpenSSL::HMAC.hexdigest("SHA256", delivery.webhook.signing_secret,
      "#{attempt_headers.last['X-Webhook-Timestamp']}.#{bodies.last}"), attempt_headers.last["X-Webhook-Attempt-Signature"]
    assert_not_equal attempt_headers.first, attempt_headers.last
  end

  test "large payloads are persisted and retried without truncation" do
    delivery = webhook_deliveries(:pending)
    Current.session = sessions(:david)
    delivery.event.eventable.update!(description: "<p>#{'Large description & detail. ' * 5_000}</p>")
    bodies = []
    stub_request(:post, delivery.webhook.url).to_return do |request|
      bodies << request.body
      { status: bodies.size == 1 ? 530 : 200 }
    end

    delivery.deliver
    assert delivery.reload.pending?
    assert_operator delivery.request[:payload].bytesize, :>, 65_535
    assert_equal bodies.first, delivery.request[:payload]
    travel 1.minute do
      delivery.deliver
    end
    assert delivery.reload.succeeded?
    assert_equal 2, bodies.size
    assert_equal bodies.first, bodies.last
  end

  test "retry delay increases and is capped at thirty minutes" do
    delivery = webhook_deliveries(:pending)
    stub_request(:post, delivery.webhook.url).to_return(status: 503)

    [ 1, 2, 4, 8, 16, 30, 30 ].each do |minutes|
      delivery.reload.deliver
      assert_equal minutes.minutes.from_now, Time.iso8601(delivery.request[:next_attempt_at])
      travel minutes.minutes
    end
    assert delivery.reload.pending?
  end

  test "retry window expires and counts one terminal failure" do
    delivery = webhook_deliveries(:pending)
    stub_request(:post, delivery.webhook.url).to_timeout
    tracker = delivery.webhook.delinquency_tracker
    delivery.deliver

    travel 24.hours do
      assert_difference -> { tracker.reload.consecutive_failures_count }, 1 do
        assert_no_enqueued_jobs only: Webhook::DeliveryJob do
          delivery.reload.deliver
        end
      end
    end
    assert delivery.reload.completed?
    assert_equal "connection_timeout", delivery.response[:error]
  end

  test "cleanup" do
    webhook = webhooks(:active)
    event = events(:layout_commented)

    fresh_delivery = Webhook::Delivery.create!(webhook: webhook, event: event)
    stale_delivery = Webhook::Delivery.create!(webhook: webhook, event: event, created_at: 8.days.ago)

    Webhook::Delivery.cleanup

    assert Webhook::Delivery.exists?(fresh_delivery.id)
    assert_not Webhook::Delivery.exists?(stale_delivery.id)
  end

  test "renders the creator name when event creator is current user" do
    webhook = Webhook.create!(
      board: boards(:writebook),
      name: "Basecamp",
      url: "https://3.basecamp.com/123/integrations/webhook/buckets/456/chats/789/lines"
    )
    event = events(:logo_published)
    delivery = Webhook::Delivery.create!(webhook: webhook, event: event)

    Current.session = sessions(:david)

    request_stub = stub_request(:post, webhook.url)
      .with { |request| URI.decode_www_form(request.body).to_h["content"].include?("David added") }
      .to_return(status: 200)

    delivery.deliver

    assert_requested request_stub
  end

  test "basecamp webhook payload html-escapes special characters" do
    cards(:logo).update_column(:title, %(Tom & Jerry's <Great> "Adventure"))

    webhook = Webhook.create!(
      board: boards(:writebook),
      name: "Basecamp",
      url: "https://3.basecamp.com/123/integrations/webhook/buckets/456/chats/789/lines"
    )
    delivery = Webhook::Delivery.create!(webhook: webhook, event: events(:logo_published))

    captured_body = nil
    stub_request(:post, webhook.url)
      .with { |request| captured_body = request.body; true }
      .to_return(status: 200)

    delivery.deliver

    content = URI.decode_www_form(captured_body).to_h["content"]

    expected = <<~HTML.strip
      David added &quot;Tom &amp; Jerry&#39;s &lt;Great&gt; &quot;Adventure&quot;&quot;
      <a href="http://example.org/897362094/cards/1">↗︎</a>
    HTML
    assert_equal expected, content
  end

  test "slack webhook payload html-escapes special characters" do
    cards(:logo).update_column(:title, %(Tom & Jerry's <Great> "Adventure"))

    webhook = Webhook.create!(
      board: boards(:writebook),
      name: "Slack",
      url: "https://hooks.slack.com/services/T12345678/B12345678/abcdefghijklmnopqrstuvwx" # gitleaks:allow
    )
    delivery = Webhook::Delivery.create!(webhook: webhook, event: events(:logo_published))

    captured_body = nil
    stub_request(:post, webhook.url)
      .with { |request| captured_body = request.body; true }
      .to_return(status: 200)

    delivery.deliver

    text = JSON.parse(captured_body)["text"]

    expected = <<~TEXT.strip
      David added &quot;Tom &amp; Jerry&#39;s &lt;Great&gt; &quot;Adventure&quot;&quot; <http://example.com/897362094/cards/1|Open in Fizzy>
    TEXT
    assert_equal expected, text
  end

  test "campfire webhook payload html-escapes special characters" do
    cards(:logo).update_column(:title, %(Tom & Jerry's <Great> "Adventure"))

    webhook = Webhook.create!(
      board: boards(:writebook),
      name: "Campfire",
      url: "https://example.com/rooms/123/456-room-name/messages"
    )
    delivery = Webhook::Delivery.create!(webhook: webhook, event: events(:logo_published))

    captured_body = nil
    stub_request(:post, webhook.url)
      .with { |request| captured_body = request.body; true }
      .to_return(status: 200)

    delivery.deliver

    expected = <<~HTML.strip
      David added &quot;Tom &amp; Jerry&#39;s &lt;Great&gt; &quot;Adventure&quot;&quot;
      <a href="http://example.org/897362094/cards/1">↗︎</a>
    HTML
    assert_equal expected, captured_body
  end

  test "generic webhook payload json-encodes special characters" do
    cards(:logo).update_column(:title, %(Tom & Jerry's <Great> "Adventure"))

    webhook = Webhook.create!(
      board: boards(:writebook),
      name: "Generic",
      url: "https://example.com/webhook"
    )
    delivery = Webhook::Delivery.create!(webhook: webhook, event: events(:logo_published))

    captured_body = nil
    stub_request(:post, webhook.url)
      .with { |request| captured_body = request.body; true }
      .to_return(status: 200)

    delivery.deliver

    json = JSON.parse(captured_body)
    assert_equal %(Tom & Jerry's <Great> "Adventure"), json["eventable"]["title"]
  end

  test "renders creator name when event creator is not current user" do
    webhook = Webhook.create!(
      board: boards(:writebook),
      name: "Basecamp",
      url: "https://3.basecamp.com/123/integrations/webhook/buckets/456/chats/789/lines"
    )
    event = events(:logo_published)
    delivery = Webhook::Delivery.create!(webhook: webhook, event: event)

    Current.session = sessions(:kevin)

    request_stub = stub_request(:post, webhook.url)
      .with { |request| URI.decode_www_form(request.body).to_h["content"].include?("David added") }
      .to_return(status: 200)

    delivery.deliver

    assert_requested request_stub
  end

  test "blocks DNS rebinding attack where hostname resolves to private IP after validation" do
    webhook = Webhook.create!(
      board: boards(:writebook),
      name: "Rebind Attack",
      url: "https://rebind.attacker.example/webhook"
    )
    event = events(:layout_commented)
    delivery = Webhook::Delivery.create!(webhook: webhook, event: event)

    # Stub DNS to return a private IP (simulating rebind to internal host)
    stub_dns_resolution("169.254.169.254") # AWS IMDS link-local address

    delivery.deliver

    assert_equal "completed", delivery.state
    assert_equal "private_uri", delivery.response[:error]
    assert_not delivery.succeeded?
  end

  test "blocks a host that resolves to a network the deployment denies" do
    webhook = Webhook.create!(
      board: boards(:writebook),
      name: "Denied Network",
      url: "https://ours.example/webhook"
    )
    event = events(:layout_commented)
    delivery = Webhook::Delivery.create!(webhook: webhook, event: event)

    with_outbound_policy Surfguard::Policy.default.deny("93.184.215.0/24") do
      stub_dns_resolution("93.184.215.14")

      delivery.deliver
    end

    assert_equal "completed", delivery.state
    assert_equal "private_uri", delivery.response[:error]
    assert_not delivery.succeeded?
  end

  test "reports a DNS resolution failure as a lookup failure, not a blocked address" do
    webhook = Webhook.create!(
      board: boards(:writebook),
      name: "Unresolvable",
      url: "https://nxdomain.example.invalid/webhook"
    )
    event = events(:layout_commented)
    delivery = Webhook::Delivery.create!(webhook: webhook, event: event)

    # Host resolves to nothing (timeout/NXDOMAIN), distinct from resolving to a
    # blocked address, which stays private_uri (see the rebinding test above).
    stub_dns_failure

    delivery.deliver

    assert_equal "pending", delivery.state
    assert_equal "dns_lookup_failed", delivery.response[:error]
    assert_not delivery.succeeded?
  end

  test "connects to the pinned IP address preventing DNS re-resolution" do
    webhook = Webhook.create!(
      board: boards(:writebook),
      name: "Pinned IP",
      url: "https://example.com/webhook"
    )
    event = events(:layout_commented)
    delivery = Webhook::Delivery.create!(webhook: webhook, event: event)

    stub_dns_resolution(PUBLIC_TEST_IP)

    # Keep the logical hostname for SNI and certificate verification, and pin
    # only the connection address.
    response_mock = stub(code: "200")
    response_mock.stubs(:read_body)

    http_mock = mock("http")
    http_mock.expects(:use_ssl=).with(true)
    http_mock.expects(:ipaddr=).with(PUBLIC_TEST_IP)
    http_mock.stubs(:open_timeout=)
    http_mock.stubs(:read_timeout=)
    http_mock.stubs(:request).yields(response_mock).returns(response_mock)

    Net::HTTP.expects(:new).with("example.com", 443, nil).returns(http_mock)

    delivery.deliver

    assert delivery.succeeded?
  end

  test "blocks legacy HTTP deliveries before DNS or HTTP" do
    delivery = webhook_deliveries(:pending)
    delivery.webhook.update_columns(url: "http://example.com/webhook")

    Surfguard.expects(:resolve_public_ips).never
    Net::HTTP.expects(:new).never

    assert_no_enqueued_jobs only: Webhook::DeliveryJob do
      delivery.deliver
    end

    assert_equal "completed", delivery.reload.state
    assert_equal "insecure_uri", delivery.response[:error]
    assert_not delivery.succeeded?
  end

  test "blocks legacy HTTP retries with an already persisted message" do
    delivery = webhook_deliveries(:pending)
    delivery.webhook.update_columns(url: "http://example.com/webhook")
    delivery.update!(request: {
      payload: '{"id":"old-event"}',
      headers: { "X-Webhook-Signature" => "old-signature" },
      attempts: 1,
      first_attempt_at: 1.minute.ago.iso8601,
      next_attempt_at: 1.second.ago.iso8601
    })

    Surfguard.expects(:resolve_public_ips).never
    Net::HTTP.expects(:new).never

    assert_no_enqueued_jobs only: Webhook::DeliveryJob do
      delivery.deliver
    end

    assert_equal "completed", delivery.reload.state
    assert_equal "insecure_uri", delivery.response[:error]
    assert_not delivery.succeeded?
  end

  test "a legacy HTTP delivery deactivates its delinquent webhook without changing the URL" do
    delivery = webhook_deliveries(:pending)
    webhook = delivery.webhook
    webhook.update_columns(url: "http://example.com/webhook")
    webhook.delinquency_tracker.update!(consecutive_failures_count: 9, first_failure_at: 2.hours.ago)

    Surfguard.expects(:resolve_public_ips).never
    Net::HTTP.expects(:new).never

    delivery.deliver

    assert_equal "completed", delivery.reload.state
    assert_equal "insecure_uri", delivery.response[:error]
    assert_not webhook.reload.active?
    assert_equal "http://example.com/webhook", webhook.url
  end

  test "connects to the pinned IP address even when a proxy is configured" do
    webhook = Webhook.create!(
      board: boards(:writebook),
      name: "Proxied",
      url: "https://example.com/webhook"
    )
    delivery = Webhook::Delivery.create!(webhook: webhook, event: events(:layout_commented))

    saved = ENV.slice("http_proxy", "HTTP_PROXY", "https_proxy", "HTTPS_PROXY", "no_proxy", "NO_PROXY")
    %w[ no_proxy NO_PROXY ].each { |key| ENV.delete(key) }
    %w[ http_proxy HTTP_PROXY https_proxy HTTPS_PROXY ].each { |key| ENV[key] = "http://proxy.internal:3128" }

    TCPSocket.expects(:open).with { |*args, **| args.first == "proxy.internal" }.never
    TCPSocket.expects(:open).with { |*args, **| args.first == PUBLIC_TEST_IP && args[1] == 443 }.throws(:not_proxied)

    assert_throws :not_proxied do
      delivery.deliver
    end
  ensure
    %w[ http_proxy HTTP_PROXY https_proxy HTTPS_PROXY no_proxy NO_PROXY ].each { |key| ENV.delete(key) }
    saved.each { |key, value| ENV[key] = value }
  end

  test "handles response too large error" do
    delivery = webhook_deliveries(:pending)

    large_body = "x" * 200.kilobytes
    stub_request(:post, delivery.webhook.url).to_return(status: 200, body: large_body)

    delivery.deliver

    assert_equal "completed", delivery.state
    assert_equal "response_too_large", delivery.response[:error]
    assert_not delivery.succeeded?
  end

  test "allows responses within size limit" do
    delivery = webhook_deliveries(:pending)

    small_body = "x" * 50.kilobytes
    stub_request(:post, delivery.webhook.url).to_return(status: 200, body: small_body)

    delivery.deliver

    assert_equal "completed", delivery.state
    assert_equal 200, delivery.response[:code]
    assert delivery.succeeded?
  end
end
