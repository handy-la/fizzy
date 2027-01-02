require "test_helper"

# Authoring answers: docs/test-audits/fizzy-custom-4109.md.
class SubscriptionUsageTest < ActiveSupport::TestCase
  include SubscriptionUsageTestHelper

  setup { freeze_time }

  test "a positive balance is current and nothing is exhausted" do
    claude = usage_of usage_subscription(windows: [ usage_window(remaining: 60), usage_window("5h", remaining: 35) ])

    assert claude.current?
    assert_not claude.exhausted?
    assert_equal [ "5h", 35 ], [ claude.binding_window.name, claude.binding_window.remaining_percent ]
  end

  test "a spent account window is a confirmed exhaustion until it renews" do
    claude = usage_of usage_subscription(windows: [ usage_window("5h", remaining: 0, exhausted: true, resets_at: 2.hours.from_now), usage_window(remaining: 40) ])

    assert claude.exhausted?
    assert_equal [ "5h" ], claude.account_exhaustion.windows.map(&:name)
    assert_equal 2.hours.from_now, claude.account_exhaustion.renews_at

    travel 2.hours + 1.second
    assert_not claude.exhausted?
  end

  test "zero by rounding is not a confirmed exhaustion" do
    assert_not usage_of(usage_subscription(windows: [ usage_window(remaining: 0) ])).exhausted?
  end

  test "a refusal exhausts the account while its evidence lasts, and names no renewal it does not know" do
    codex = usage_of usage_subscription("codex", status: "unknown", windows: [], measured_at: nil, valid_until: nil, limits: [ usage_limit ])

    assert codex.exhausted?
    assert_nil codex.account_exhaustion.renews_at
    assert_equal 50.minutes.from_now, codex.account_exhaustion.evidence_until

    travel 51.minutes
    assert_not codex.exhausted?
  end

  test "a limit of one model or of its window never exhausts the account" do
    claude = usage_of usage_subscription(limits: [ usage_limit(model: "fable") ],
      windows: [ usage_window(remaining: 60), usage_window(remaining: 0, model: "opus", exhausted: true) ])

    assert_not claude.exhausted?
    assert_equal [ "fable", "opus" ], claude.model_exhaustions.map(&:model).sort
    assert_equal 60, claude.binding_window.remaining_percent
  end

  test "a spent window that names no scope is spent, but exhausts nothing" do
    claude = usage_of usage_subscription(windows: [ usage_window(remaining: 60), usage_window("5h", remaining: 0, blocks_account: false, exhausted: true) ])

    assert claude.spent?(claude.windows.last)
    assert_not claude.exhausted?
    assert_empty claude.model_exhaustions
  end

  test "below the reserve is not exhausted, and only a current measurement can say it" do
    low = [ usage_window(remaining: 9) ]

    assert usage_of(usage_subscription(windows: low)).below_reserve?(15)
    assert_not usage_of(usage_subscription(windows: low)).exhausted?
    assert_not usage_of(usage_subscription(windows: low)).below_reserve?(nil)
    assert_not usage_of(usage_subscription(windows: low, status: "stale")).below_reserve?(15)
    assert_not usage_of(usage_subscription(windows: [ usage_window(remaining: nil) ])).below_reserve?(15)
  end

  test "a measurement goes stale by its own date, without another read" do
    claude = usage_of usage_subscription(valid_until: 1.hour.from_now)

    assert_equal "current", claude.reading_state
    travel 61.minutes
    assert_equal "stale", claude.reading_state
  end

  test "a failed read keeps a confirmed exhaustion in force and lets go of an expired one" do
    failed = { status: "error", error: "timeout", valid_until: 1.hour.ago, measured_at: 4.hours.ago }

    assert usage_of(usage_subscription(**failed, windows: [ usage_window(remaining: 0, exhausted: true, resets_at: 1.hour.from_now) ])).exhausted?
    assert_not usage_of(usage_subscription(**failed, windows: [ usage_window(remaining: 0, exhausted: true, resets_at: 1.minute.ago) ])).exhausted?
    assert_not usage_of(usage_subscription(**failed, windows: [ usage_window(remaining: 0, exhausted: true, resets_at: nil) ])).exhausted?
  end

  test "no failed read is an exhaustion" do
    SubscriptionUsage::Snapshot::ERRORS.each do |code|
      claude = usage_of usage_subscription(status: "error", error: code, windows: [])

      assert_equal [ "error", false, nil ], [ claude.reading_state, claude.exhausted?, claude.binding_window ], code
    end
  end

  test "a window past its renewal no longer gives the balance" do
    claude = usage_of usage_subscription(windows: [ usage_window("5h", remaining: 3, resets_at: 1.minute.ago), usage_window(remaining: 70) ])

    assert_equal "weekly", claude.binding_window.name
  end

  test "two accounts of one provider keep their own evidence" do
    report = usage_report(
      usage_subscription(account: "segunda", windows: [ usage_window(remaining: 0, exhausted: true) ]), usage_subscription(windows: [ usage_window(remaining: 80) ]),
      usage_subscription("codex"))

    assert_equal %w[ claude-default claude-segunda codex-default agy-default ], report.subscriptions.map(&:id)
    assert_equal [ "claude-segunda" ], report.subscriptions.select(&:exhausted?).map(&:id)
    assert_equal 80, report.find("claude-default").binding_window.remaining_percent
    assert report.shared_provider?(report.find("claude-default"))
    assert_not report.shared_provider?(report.find("codex-default"))
  end

  test "a provider the source leaves out is unknown, not absent and not zero" do
    agy = usage_report(usage_subscription).find("agy-default")

    assert_equal [ "unknown", [], nil ], [ agy.reading_state, agy.windows, agy.binding_window ]
    assert_raises(ActiveRecord::RecordNotFound) { usage_report(usage_subscription).find("claude-otra") }
  end

  private
    def usage_of(subscription)
      usage_report(subscription).find("#{subscription["provider"]}-#{subscription["account"]}")
    end
end
