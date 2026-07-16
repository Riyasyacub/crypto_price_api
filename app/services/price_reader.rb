class PriceReader
  Result = Data.define(:symbol, :price_usd, :fetched_at)

  def self.call(symbol)
    from_cache(symbol) || from_database(symbol)
  end

  def self.from_cache(symbol)
    cached = PriceCache.read(symbol)
    cached && Result.new(symbol: symbol, **cached)
  end
  private_class_method :from_cache

  def self.from_database(symbol)
    price = Price.latest_for(symbol)
    return nil unless price

    PriceCache.write(symbol: symbol, price_usd: price.price_usd, fetched_at: price.fetched_at)
    Result.new(symbol: symbol, price_usd: price.price_usd, fetched_at: price.fetched_at)
  end
  private_class_method :from_database
end
