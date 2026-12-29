# Handy #2348: one aggregated, bounded read of Dédalo's execution graph for all
# products, done when someone opens the work map and kept 30 s for everybody.
# There is no copy in Fizzy's database and no read per card. A failure is
# returned as a status, never raised and never shown as an empty product.
# Contract: docs/work-map.md.
class WorkMap::Source
  include DedaloSource

  Result = Data.define(:status, :error, :snapshot) do
    def ok? = status == "ok"
  end

  TIMEOUT = 5.seconds
  MAX_BYTES = 2.megabytes
  CACHE_KEY = "work_map/source/v1"
  CACHE_TTL = 30.seconds
  FAILURE_TTL = 10.seconds

  def self.default
    new(url: ENV["WORK_MAP_SOURCE_URL"].presence, token_file: ENV["WORK_MAP_SOURCE_TOKEN_FILE"].presence,
      file: (ENV["WORK_MAP_SOURCE_FILE"].presence if Rails.env.local?))
  end

  # `file` reads a sample graph from disk instead of Dédalo, only outside
  # production: it is how the map is shown and rehearsed with sample data.
  def initialize(url: nil, token_file: nil, file: nil, cache: Rails.cache)
    @url = url
    @token_file = token_file
    @file = file
    @cache = cache
  end

  def read
    if configured?
      cached_read
    else
      Result.new(status: "not_configured", error: nil, snapshot: nil)
    end
  end

  private
    def cached_read
      if result = @cache.read(CACHE_KEY)
        result
      else
        fetch.tap { |result| @cache.write(CACHE_KEY, result, expires_in: result.ok? ? CACHE_TTL : FAILURE_TTL) }
      end
    end

    def fetch
      read_answer { |answer| Result.new(status: "ok", error: nil, snapshot: WorkMap::Snapshot.parse(answer)) }
    rescue WorkMap::Snapshot::Invalid
      failure "invalid_response"
    end

    def failure(code)
      Result.new(status: "failed", error: code, snapshot: nil)
    end
end
