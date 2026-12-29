# Fizzy Custom #4109: builds Dédalo's answer the way the producer sends it
# (docs/subscription-usage.md) and hands it to Fizzy through the sample file.
# Every value is invented.
module SubscriptionUsageTestHelper
  def usage_answer(*subscriptions, generated_at: Time.current, reserve_percent: 15, schema: 1)
    { "schema" => schema, "generated_at" => generated_at.utc.iso8601, "reserve_percent" => reserve_percent, "subscriptions" => subscriptions }
  end

  def usage_subscription(provider = "claude", account: "default", status: "fresh", measured_at: 5.minutes.ago, valid_until: 3.hours.from_now, windows: nil, limits: [], **extra)
    { "provider" => provider, "account" => account, "plan" => nil, "status" => status, "error" => nil,
      "measured_at" => measured_at&.utc&.iso8601, "checked_at" => 1.minute.ago.utc.iso8601, "valid_until" => valid_until&.utc&.iso8601,
      "windows" => windows || [ usage_window ], "limits" => limits, "credits_in_use" => nil, "banked_resets" => nil }.merge(extra.stringify_keys)
  end

  def usage_window(name = "weekly", remaining: 60, model: nil, blocks_account: model.nil?, exhausted: false, resets_at: 3.days.from_now)
    { "name" => name, "model" => model, "blocks_account" => blocks_account, "remaining_percent" => remaining,
      "exhausted" => exhausted, "resets_at" => resets_at&.utc&.iso8601 }
  end

  def usage_limit(model: nil, confirmed_at: 10.minutes.ago, expires_at: 50.minutes.from_now)
    { "model" => model, "confirmed_at" => confirmed_at.utc.iso8601, "expires_at" => expires_at.utc.iso8601 }
  end

  def usage_report(*subscriptions, **options)
    SubscriptionUsage::Report.new(source: SubscriptionUsage::Source.new(file: usage_file(usage_answer(*subscriptions, **options)), cache: ActiveSupport::Cache::NullStore.new))
  end

  def serve_usage(answer)
    ENV["SUBSCRIPTION_USAGE_SOURCE_FILE"] = usage_file(answer)
  end

  def usage_file(answer)
    file = Tempfile.new([ "subscription-usage", ".json" ])
    file.write(answer.is_a?(String) ? answer : answer.to_json)
    file.close
    (@usage_files ||= []) << file
    file.path
  end
end
