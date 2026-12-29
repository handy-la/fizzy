# Fizzy Custom #4109: one bounded read of the quota Dédalo already measured,
# done when an administrator looks and shared by everybody for a minute. It
# never makes Dédalo probe a provider. While one request reads, the others get
# what is kept; the last good answer outlives a failed read, because each fact
# in it carries its own date of expiry. Contract: docs/subscription-usage.md.
class SubscriptionUsage::Source
  include DedaloSource

  Result = Data.define(:status, :error, :snapshot, :read_at)

  TIMEOUT = 5.seconds
  MAX_BYTES = 256.kilobytes
  CACHE_KEY = "subscription_usage/source/v1"
  CACHE_TTL = 60.seconds
  FAILURE_TTL = 15.seconds
  KEEP_TTL = 24.hours

  READING = Mutex.new

  # The quota lives beside the work map, in the same service and behind the same
  # token, so an installation that has the map needs no other setting.
  def self.default
    new(url: ENV["SUBSCRIPTION_USAGE_SOURCE_URL"].presence || beside_work_map(ENV["WORK_MAP_SOURCE_URL"].presence),
      token_file: ENV["SUBSCRIPTION_USAGE_SOURCE_TOKEN_FILE"].presence || ENV["WORK_MAP_SOURCE_TOKEN_FILE"].presence,
      file: (ENV["SUBSCRIPTION_USAGE_SOURCE_FILE"].presence if Rails.env.local?))
  end

  def self.beside_work_map(url)
    url.sub(%r{/work-map\z}, "/quota") if url&.end_with?("/work-map")
  end
  private_class_method :beside_work_map

  # `file` reads a sample answer from disk, only outside production.
  def initialize(url: nil, token_file: nil, file: nil, cache: Rails.cache)
    @url = url
    @token_file = token_file
    @file = file
    @cache = cache
  end

  def read
    if configured?
      kept = @cache.read(CACHE_KEY)
      due?(kept) ? read_alone(kept) : kept
    else
      Result.new(status: "not_configured", error: nil, snapshot: nil, read_at: nil)
    end
  end

  private
    def due?(kept)
      kept.nil? || kept.read_at <= (kept.status == "ok" ? CACHE_TTL : FAILURE_TTL).ago
    end

    # One read at a time per process. Nobody waits for it: a thread blocked on
    # a slow source is a thread the boards lose.
    def read_alone(kept)
      if READING.try_lock
        begin
          latest = @cache.read(CACHE_KEY)
          due?(latest) ? fetch(latest) : latest
        ensure
          READING.unlock
        end
      else
        kept || Result.new(status: "loading", error: nil, snapshot: nil, read_at: nil)
      end
    end

    def fetch(kept)
      @kept_snapshot = kept&.snapshot
      result = read_answer { |answer| Result.new(status: "ok", error: nil, snapshot: parse(answer), read_at: Time.current) }
      result.tap { @cache.write(CACHE_KEY, result, expires_in: KEEP_TTL) }
    end

    def parse(answer)
      SubscriptionUsage::Snapshot.parse(answer)
    rescue SubscriptionUsage::Snapshot::Invalid
      raise Failure, "invalid_response"
    end

    def failure(code)
      Result.new(status: "failed", error: code, snapshot: keepable(@kept_snapshot), read_at: Time.current)
    end

    def keepable(snapshot)
      snapshot if snapshot && snapshot.generated_at > KEEP_TTL.ago
    end
end
