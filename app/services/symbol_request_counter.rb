class SymbolRequestCounter
  LIVE_KEY = "symbol_requests:live".freeze
  PLAUSIBLE_TICKER = /\A[a-z0-9\-]{1,30}\z/

  def self.increment(symbol)
    return unless symbol.match?(PLAUSIBLE_TICKER)

    REDIS.with { |redis| redis.hincrby(LIVE_KEY, symbol, 1) }
  end
end
