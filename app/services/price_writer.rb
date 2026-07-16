class PriceWriter
  def self.call(prices, fetched_at:)
    return if prices.empty?

    rows = prices.map { |symbol, price_usd| { symbol: symbol, price_usd: price_usd, fetched_at: fetched_at } }
    Price.insert_all!(rows)
    PriceCache.write_many(prices, fetched_at: fetched_at)
  end
end
