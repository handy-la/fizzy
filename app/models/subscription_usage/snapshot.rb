# Fizzy Custom #4109: what Dédalo answers about each subscription, read through
# an allow-list. An object with an unknown key, a value out of range or a bad
# date is dropped whole and counted, never repaired, and an e-mail address or a
# path fits no field. Contract: docs/subscription-usage.md.
class SubscriptionUsage::Snapshot < Data.define(:generated_at, :reserve_percent, :subscriptions, :dropped)
  class Invalid < StandardError; end

  SCHEMA = 1
  MAX_SUBSCRIPTIONS = 50
  MAX_ROWS = 50

  ACCOUNT = /\A[a-z0-9][a-z0-9_-]{0,62}\z/
  LABEL = /\A[\p{L}\p{N}][\p{L}\p{N} ._+()-]{0,39}\z/

  STATUSES = %w[ fresh stale error unknown ].freeze
  ERRORS = %w[ unauthorized forbidden rate_limited timeout unreachable login_expired identity_mismatch not_configured invalid_response other ].freeze

  TOP_KEYS = %w[ schema generated_at reserve_percent subscriptions ].freeze
  SUBSCRIPTION_KEYS = %w[ provider account plan status error measured_at checked_at valid_until windows limits credits_in_use banked_resets ].freeze
  WINDOW_KEYS = %w[ name model blocks_account remaining_percent exhausted resets_at ].freeze
  LIMIT_KEYS = %w[ model confirmed_at expires_at ].freeze
  RESET_KEYS = %w[ available checked_at ].freeze

  def self.parse(data)
    Parser.new(data).snapshot
  end

  class Parser
    class Rejected < StandardError; end

    def initialize(data)
      @data = data
    end

    def snapshot
      envelope = exactly(@data, TOP_KEYS)
      reject! unless envelope["schema"] == SCHEMA && envelope["subscriptions"].is_a?(Array) && envelope["subscriptions"].size <= MAX_SUBSCRIPTIONS

      subscriptions = envelope["subscriptions"].filter_map { |row| subscription_or_nil(row) }.uniq(&:id)

      SubscriptionUsage::Snapshot.new(generated_at: time(envelope["generated_at"]) || reject!, reserve_percent: percent(envelope["reserve_percent"]),
        subscriptions:, dropped: envelope["subscriptions"].size - subscriptions.size)
    rescue Rejected
      raise Invalid
    end

    private
      def subscription_or_nil(row)
        subscription(row)
      rescue Rejected
        nil
      end

      def subscription(row)
        exactly(row, SUBSCRIPTION_KEYS)

        SubscriptionUsage.new(
          provider: one_of(row["provider"], SubscriptionUsage::PROVIDERS.keys), account: matching(row["account"], ACCOUNT) || reject!,
          plan: matching(row["plan"], LABEL), status: one_of(row["status"], STATUSES), error: (one_of(row["error"], ERRORS) if row["error"]),
          measured_at: time(row["measured_at"]), checked_at: time(row["checked_at"]), valid_until: time(row["valid_until"]),
          windows: rows(row["windows"]) { |window| window(window) }, limits: rows(row["limits"]) { |limit| limit(limit) },
          credits_in_use: (one_of(row["credits_in_use"], [ true, false ]) unless row["credits_in_use"].nil?),
          banked_resets: (banked_resets(row["banked_resets"]) if row["banked_resets"]))
      end

      def window(row)
        exactly(row, WINDOW_KEYS)

        SubscriptionUsage::Window.new(name: matching(row["name"], LABEL), model: matching(row["model"], LABEL),
          blocks_account: one_of(row["blocks_account"], [ true, false ]), remaining_percent: percent(row["remaining_percent"]),
          exhausted: one_of(row["exhausted"], [ true, false ]), resets_at: time(row["resets_at"]))
      end

      def limit(row)
        exactly(row, LIMIT_KEYS)

        SubscriptionUsage::Limit.new(model: matching(row["model"], LABEL), confirmed_at: time(row["confirmed_at"]) || reject!,
          expires_at: time(row["expires_at"]) || reject!)
      end

      def banked_resets(row)
        exactly(row, RESET_KEYS)
        reject! unless row["available"].is_a?(Integer) && row["available"].between?(0, 1_000)

        SubscriptionUsage::BankedResets.new(available: row["available"], checked_at: time(row["checked_at"]) || reject!)
      end

      def rows(list, &)
        reject! unless list.is_a?(Array) && list.size <= MAX_ROWS
        list.map(&)
      end

      def exactly(value, keys)
        reject! unless value.is_a?(Hash) && value.keys.sort == keys.sort
        value
      end

      def one_of(value, allowed)
        allowed.include?(value) ? value : reject!
      end

      def matching(value, pattern)
        reject! unless value.nil? || (value.is_a?(String) && value.match?(pattern))
        value
      end

      def percent(value)
        reject! unless value.nil? || (value.is_a?(Numeric) && value.between?(0, 100))
        value
      end

      def time(value)
        unless value.nil?
          reject! unless value.is_a?(String) && value.length <= 40
          Time.iso8601(value).in_time_zone
        end
      rescue ArgumentError
        reject!
      end

      def reject!
        raise Rejected
      end
  end
end
