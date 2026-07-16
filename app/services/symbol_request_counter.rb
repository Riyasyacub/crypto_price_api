class SymbolRequestCounter
  LIVE_KEY = "symbol_requests:live".freeze
  PLAUSIBLE_TICKER = /\A[a-z0-9\-]{1,30}\z/

  STAGING_PREFIX = "symbol_requests:draining:".freeze
  UPSERT_INCREMENT = Arel.sql(
    "count = symbol_request_stats.count + EXCLUDED.count, updated_at = CURRENT_TIMESTAMP"
  )

  def self.increment(symbol)
    return unless symbol.match?(PLAUSIBLE_TICKER)

    REDIS.with { |redis| redis.hincrby(LIVE_KEY, symbol, 1) }
  end

  def self.flush!
    stage_live_counts
    staging_keys.each { |key| drain(key) }
  end

  def self.stage_live_counts
    REDIS.with { |redis| redis.rename(LIVE_KEY, "#{STAGING_PREFIX}#{SecureRandom.uuid}") }
  rescue Redis::CommandError => e
    raise unless e.message.include?("no such key")
  end
  private_class_method :stage_live_counts

  def self.staging_keys
    REDIS.with do |redis|
      keys = []
      cursor = "0"
      loop do
        cursor, batch = redis.scan(cursor, match: "#{STAGING_PREFIX}*")
        keys.concat(batch)
        break if cursor == "0"
      end
      keys
    end
  end
  private_class_method :staging_keys

  def self.drain(key)
    counts = REDIS.with { |redis| redis.hgetall(key) }
    apply(counts) unless counts.empty?
    REDIS.with { |redis| redis.del(key) }
  end
  private_class_method :drain

  def self.apply(counts)
    rows = counts.map { |symbol, count| { symbol: symbol, count: Integer(count) } }
    SymbolRequestStat.upsert_all(rows, unique_by: :symbol, on_duplicate: UPSERT_INCREMENT)
  end
  private_class_method :apply
end
