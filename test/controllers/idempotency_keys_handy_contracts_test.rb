require "test_helper"

# Handy #3892: the contracts Handy's fork adds on top of Idempotency-Key, checked over HTTP before the
# deployment turns keys on (config/idempotency.yml). Audit: docs/test-audits/handy-3892.md.
#
# Each case protects a contract a resend could break once keys are honored:
# - a browser session is its own client, so two sessions of one identity never share a key's marker;
# - verifying a push subscription answers from the session as it is now, never from a marker;
# - a resend answered from its marker spends no create budget (rate limits, webhook admissions);
# - a comment's client_token replay keeps its 200 and Comment-Replay answer;
# - a suggestion request is shown again (202) and a refusal before it runs leaves no marker.
class IdempotencyKeysHandyContractsTest < ActionDispatch::IntegrationTest
  include IdempotencyTestHelper

  setup do
    stub_web_push_dns_resolution
  end

  test "two sessions of one identity register push subscriptions independently under the same key" do
    first_session = signing_in_as(:david)
    post_push_subscription endpoint: push_endpoint("first"), key: "k-1"
    assert_response :created

    second_session = signing_in_as(:david)
    assert_not_equal first_session, second_session

    post_push_subscription endpoint: push_endpoint("second"), key: "k-1"
    assert_response :created
    assert_nil response.headers["Idempotent-Replayed"]
    assert_equal second_session, Push::Subscription.find_by!(endpoint: push_endpoint("second")).session
    assert_equal first_session, Push::Subscription.find_by!(endpoint: push_endpoint("first")).session
  end

  test "verifying a push subscription answers for the session as it is now, never from another session's marker" do
    signing_in_as :david
    post_push_subscription endpoint: push_endpoint("shared")
    assert_response :created

    post_push_verification endpoint: push_endpoint("shared"), key: "k-1"
    assert_response :no_content

    signing_in_as :david
    post_push_verification endpoint: push_endpoint("shared"), key: "k-1"
    assert_response :conflict
    assert_nil response.headers["Idempotent-Replayed"]
    assert_not Push::Subscription.exists?(endpoint: push_endpoint("shared"))
  end

  test "resent push registrations spend none of the rate limit left for new registrations" do
    sign_in_as :david

    with_rate_limits do
      post_push_subscription endpoint: push_endpoint("first"), key: "k-1"
      assert_response :created

      9.times do
        post_push_subscription endpoint: push_endpoint("first"), key: "k-1"
        assert_response :created
        assert_equal "true", response.headers["Idempotent-Replayed"]
      end

      post_push_subscription endpoint: push_endpoint("new"), key: "k-2"
      assert_response :created
      assert users(:david).push_subscriptions.exists?(endpoint: push_endpoint("new"))
    end
  end

  test "resent email address changes spend none of the rate limit left for new ones" do
    sign_in_as :david

    with_rate_limits do
      assert_enqueued_emails 2 do
        post_email_address "first@example.com", key: "k-1"
        assert_response :created

        4.times do
          post_email_address "first@example.com", key: "k-1"
          assert_response :created
          assert_equal "true", response.headers["Idempotent-Replayed"]
        end

        post_email_address "second@example.com", key: "k-2"
        assert_response :created
      end
    end
  end

  test "resent webhook creates spend none of the account's creation budget, and make nothing twice" do
    freeze_time
    sign_in_as :kevin
    board = boards(:writebook)

    assert_difference -> { Webhook.count }, +2 do
      post_webhook board, key: "k-1"
      assert_response :created

      9.times do
        post_webhook board, key: "k-1"
        assert_response :conflict
        assert_equal "idempotency_unreplayable", response.parsed_body["code"]
      end

      post_webhook board, key: "k-2", url: "https://example.com/second"
      assert_response :created
    end
  end

  test "a keyed resend of a comment with a client token keeps the client token's replay answer" do
    sign_in_as :kevin

    assert_difference -> { Comment.count }, +1 do
      post_comment key: "k-1", client_token: "client-token-0001"
      assert_response :created

      post_comment key: "k-1", client_token: "client-token-0001"
      assert_response :ok
      assert_equal "true", response.headers["Idempotent-Replayed"]
      assert_equal "same", response.headers["Comment-Replay"]
    end
  end

  test "a keyed comment found by its client token can be sent again under the same key" do
    sign_in_as :kevin

    assert_difference -> { Comment.count }, +1 do
      post_comment client_token: "client-token-0001"
      assert_response :created

      2.times do
        post_comment key: "k-1", client_token: "client-token-0001"
        assert_response :ok
        assert_equal "same", response.headers["Comment-Replay"]
      end
      assert_equal "true", response.headers["Idempotent-Replayed"]
    end
  end

  test "a resent suggestion request shows the same request again, spending no rate limit" do
    sign_in_as :kevin
    card = cards(:logo)

    with_openai_key "test-key" do
      with_rate_limits do
        post_suggestion card, key: "k-1"
        assert_response :accepted
        request_id = response.parsed_body["request_id"]

        10.times do
          post_suggestion card, key: "k-1"
          assert_response :accepted
          assert_equal "true", response.headers["Idempotent-Replayed"]
          assert_equal request_id, response.parsed_body["request_id"]
        end

        get suggestion_url(card), params: { request_id: request_id }, as: :json
        assert_response :accepted
      end
    end
  end

  test "a suggestion refused because suggestions aren't configured leaves no marker for its resend" do
    sign_in_as :kevin

    with_openai_key nil do
      2.times do
        post_suggestion cards(:logo), key: "k-1"
        assert_response :service_unavailable
      end
    end

    with_openai_key "test-key" do
      post_suggestion cards(:logo), key: "k-1"
      assert_response :accepted
      assert_nil response.headers["Idempotent-Replayed"]
    end
  end

  private
    # Signs the browser in to a new session of its own, leaving the identity's earlier ones alive, as
    # a second browser or device would.
    def signing_in_as(identity)
      identities(identity).sessions.create!.tap do |session|
        jar = ActionDispatch::TestRequest.create.cookie_jar
        jar.signed[:session_token] = session.signed_id
        cookies[:session_token] = jar[:session_token]
      end
    end

    def post_push_subscription(endpoint:, key: nil)
      post user_push_subscriptions_path(users(:david)), as: :json, headers: key_header(key),
        params: { push_subscription: { endpoint: endpoint, p256dh_key: "key", auth_key: "auth" } }
    end

    def post_push_verification(endpoint:, key: nil)
      post user_push_subscription_verification_path(users(:david)), as: :json, headers: key_header(key),
        params: { push_subscription: { endpoint: endpoint, p256dh_key: "key", auth_key: "auth" } }
    end

    def post_email_address(address, key:)
      post user_email_addresses_path(users(:david)), as: :json, headers: key_header(key), params: { email_address: address }
    end

    def post_webhook(board, key:, url: "https://example.com/first")
      post board_webhooks_path(board), as: :json, headers: key_header(key),
        params: { webhook: { name: "Keyed", url: url } }
    end

    def post_comment(key: nil, client_token:)
      post card_comments_path(cards(:logo), format: :json), as: :json, headers: key_header(key),
        params: { comment: { body: "Looks good", client_token: client_token } }
    end

    def post_suggestion(card, key:)
      post suggestion_url(card), as: :json, headers: key_header(key), params: { kind: "comment" }
    end

    def suggestion_url(card)
      "/#{card.account.external_account_id}/cards/#{card.number}/suggestion"
    end

    def push_endpoint(name)
      "https://fcm.googleapis.com/fcm/send/#{name}"
    end

    def key_header(key)
      key ? { "Idempotency-Key" => key } : {}
    end

    def with_openai_key(key)
      previous, RubyLLM.config.openai_api_key = RubyLLM.config.openai_api_key, key
      yield
    ensure
      RubyLLM.config.openai_api_key = previous
    end

    # Tests cache in a null store, where rate_limit never counts. Counts in memory instead, as the
    # push subscription tests do.
    def with_rate_limits
      store = ApplicationController.cache_store
      memory = ActiveSupport::Cache::MemoryStore.new
      store.define_singleton_method(:increment) { |*args, **options| memory.increment(*args, **options) }
      yield
    ensure
      store.singleton_class.remove_method(:increment)
    end
end
