require "test_helper"

# Authoring answers: docs/test-audits/fizzy-custom-4109.md.
class SubscriptionUsage::SourceTest < ActiveSupport::TestCase
  include SubscriptionUsageTestHelper

  URL = "https://dedalo.example.test/quota"

  setup do
    @token_file = Tempfile.new("usage-token").tap { |file| file.write("secreto-de-prueba\n"); file.close }
    @cache = ActiveSupport::Cache::MemoryStore.new
  end

  test "without an address and a token the source is not configured and asks nothing" do
    assert_equal "not_configured", SubscriptionUsage::Source.new.read.status
    assert_equal "not_configured", SubscriptionUsage::Source.new(url: URL).read.status
  end

  test "one authenticated GET is shared for a minute" do
    request = stub_request(:get, URL).with(headers: { "Authorization" => "Bearer secreto-de-prueba" }).to_return(body: usage_answer(usage_subscription).to_json)

    3.times { assert_equal "ok", source.read.status }
    assert_requested request, times: 1

    travel 61.seconds
    source.read
    assert_requested request, times: 2
  end

  test "a failure is a short code, keeps the last good answer and is not asked again at once" do
    stub_request(:get, URL).to_return(body: usage_answer(usage_subscription).to_json)
    source.read

    { "http_401" => { status: 401 }, "http_403" => { status: 403 }, "http_429" => { status: 429 }, "invalid_json" => { body: "{" }, "invalid_response" => { body: "{}" } }.each do |code, response|
      travel 61.seconds
      WebMock.reset!
      request = stub_request(:get, URL).to_return(response)
      result = 2.times.map { source.read }.last

      assert_equal [ "failed", code, [ "claude-default" ] ], [ result.status, result.error, result.snapshot.subscriptions.map(&:id) ]
      assert_requested request, times: 1
    end
  end

  test "a timeout is a failure with nothing invented when nothing was kept" do
    stub_request(:get, URL).to_timeout

    assert_equal [ "failed", "timeout", nil ], source.read.then { |result| [ result.status, result.error, result.snapshot ] }
  end

  test "an answer older than a day is not kept" do
    stub_request(:get, URL).to_return({ body: usage_answer(usage_subscription, generated_at: 23.hours.ago).to_json }, { status: 500 })
    source.read

    travel 2.hours
    assert_nil source.read.snapshot
  end

  # The barrier holds the first read open, so the others really overlap it.
  test "requests that arrive together make one read, and nobody waits for it" do
    started, release = Queue.new, Queue.new
    request = stub_request(:get, URL).to_return(->(_) { started << true; release.pop; { body: usage_answer(usage_subscription).to_json } })

    reader = Thread.new { source.read }
    started.pop
    assert_equal [ "loading" ], 5.times.map { source.read.status }.uniq

    release << true
    assert_equal "ok", reader.value.status
    assert_equal "ok", source.read.status
    assert_requested request, times: 1
  ensure
    release << true
    reader&.join
  end

  test "while an old answer is read again the others get the old one" do
    stub_request(:get, URL).to_return(body: usage_answer(usage_subscription).to_json)
    source.read
    travel 61.seconds

    SubscriptionUsage::Source::READING.synchronize do
      assert_equal "ok", Thread.new { source.read.status }.value
    end
  end

  test "an installation with the work map reads the route beside it with the same token" do
    request = stub_request(:get, URL).with(headers: { "Authorization" => "Bearer secreto-de-prueba" }).to_return(body: usage_answer(usage_subscription).to_json)

    with_env("WORK_MAP_SOURCE_URL" => "https://dedalo.example.test/work-map", "WORK_MAP_SOURCE_TOKEN_FILE" => @token_file.path) do
      assert_equal "ok", SubscriptionUsage::Source.default.read.status
    end
    with_env("WORK_MAP_SOURCE_URL" => "https://dedalo.example.test/otra", "WORK_MAP_SOURCE_TOKEN_FILE" => @token_file.path) do
      assert_equal "not_configured", SubscriptionUsage::Source.default.read.status
    end
    assert_requested request, times: 1
  end

  test "the sample file is for development and tests only" do
    serve_usage usage_answer(usage_subscription)
    assert_equal "ok", SubscriptionUsage::Source.default.read.status

    Rails.env.stubs(:local?).returns(false)
    assert_equal "not_configured", SubscriptionUsage::Source.default.read.status
  ensure
    ENV.delete("SUBSCRIPTION_USAGE_SOURCE_FILE")
  end

  private
    def with_env(values)
      previous = values.keys.to_h { |key| [ key, ENV[key] ] }
      ENV.update(values)
      yield
    ensure
      ENV.update(previous)
    end

    def source
      SubscriptionUsage::Source.new(url: URL, token_file: @token_file.path, cache: @cache)
    end
end
