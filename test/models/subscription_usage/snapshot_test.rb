require "test_helper"

# Authoring answers: docs/test-audits/fizzy-custom-4109.md.
class SubscriptionUsage::SnapshotTest < ActiveSupport::TestCase
  include SubscriptionUsageTestHelper

  test "an unknown or missing key drops the subscription whole and counts it" do
    assert_dropped usage_subscription.merge("email" => "persona@example.test")
    assert_dropped usage_subscription.except("plan")
    assert_dropped usage_subscription(windows: [ usage_window.merge("source" => "/home/x/.claude") ])
  end

  test "an e-mail address, a path or an address fits no field" do
    %w[ persona@example.test /home/persona/.codex https://proveedor.example.test ].each do |leak|
      assert_dropped usage_subscription(account: leak)
      assert_dropped usage_subscription(plan: leak)
      assert_dropped usage_subscription(status: "error", error: leak)
      assert_dropped usage_subscription(windows: [ usage_window(leak) ])
      assert_dropped usage_subscription(limits: [ usage_limit(model: leak) ])
    end
  end

  test "a value out of range is dropped, never repaired" do
    assert_dropped usage_subscription("opencode")
    assert_dropped usage_subscription(status: "ok")
    assert_dropped usage_subscription(measured_at: nil, "measured_at" => "ayer")
    assert_dropped usage_subscription(windows: [ usage_window(remaining: 101) ])
    assert_dropped usage_subscription(windows: [ usage_window(remaining: "60") ])
    assert_dropped usage_subscription(credits_in_use: "no")
    assert_dropped usage_subscription(banked_resets: { "available" => -1, "checked_at" => Time.current.iso8601 })
    assert_dropped usage_subscription(limits: [ usage_limit.merge("expires_at" => nil) ])
  end

  test "one bad subscription does not take the others with it" do
    snapshot = parse usage_answer(usage_subscription(status: "ok"), usage_subscription("codex"))

    assert_equal [ [ "codex-default" ], 1 ], [ snapshot.subscriptions.map(&:id), snapshot.dropped ]
  end

  test "null stays unknown" do
    snapshot = parse usage_answer(usage_subscription(windows: [ usage_window(remaining: nil, resets_at: nil) ]), reserve_percent: nil)
    window = snapshot.subscriptions.sole.windows.sole

    assert_nil snapshot.reserve_percent
    assert_nil window.remaining_percent
    assert_nil window.resets_at
    assert_nil snapshot.subscriptions.sole.credits_in_use
  end

  test "an envelope of another shape is refused" do
    [ [], usage_answer(schema: 2), usage_answer.except("subscriptions"), usage_answer.merge("turn" => {}), usage_answer.merge("generated_at" => nil),
      usage_answer(*Array.new(51) { usage_subscription }) ].each do |answer|
      assert_raises(SubscriptionUsage::Snapshot::Invalid) { parse answer }
    end
  end

  private
    def parse(answer)
      SubscriptionUsage::Snapshot.parse(answer.as_json)
    end

    def assert_dropped(subscription)
      snapshot = parse usage_answer(subscription)
      assert_equal [ [], 1 ], [ snapshot.subscriptions, snapshot.dropped ], subscription.inspect
    end
end
