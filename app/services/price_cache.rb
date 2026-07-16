class PriceCache
  def self.key(symbol) = "price:#{symbol}"

  def self.write(symbol:, price_usd:, fetched_at:)
    REDIS.with { |redis| redis.hset(key(symbol), entry(price_usd, fetched_at)) }
  end

  def self.write_many(prices, fetched_at:)
    REDIS.with do |redis|
      redis.pipelined do |pipe|
        prices.each { |symbol, price_usd| pipe.hset(key(symbol), entry(price_usd, fetched_at)) }
      end
    end
  end

  def self.read(symbol)
    data = REDIS.with { |redis| redis.hgetall(key(symbol)) }
    return nil if data.empty?

    { price_usd: BigDecimal(data.fetch("price_usd")), fetched_at: Time.iso8601(data.fetch("fetched_at")) }
  end

  def self.entry(price_usd, fetched_at)
    { "price_usd" => price_usd.to_s("F"), "fetched_at" => fetched_at.utc.iso8601 }
  end
  private_class_method :entry
end
