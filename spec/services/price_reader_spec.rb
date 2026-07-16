require "rails_helper"

RSpec.describe PriceReader do
  def write_price(symbol: "btc", price_usd: BigDecimal("67123.45"), fetched_at: Time.current)
    PriceWriter.call({ symbol => price_usd }, fetched_at: fetched_at)
  end

  def count_sql_queries(&block)
    queries = []
    callback = ->(*, payload) { queries << payload[:sql] unless payload[:name] == "SCHEMA" }
    ActiveSupport::Notifications.subscribed(callback, "sql.active_record", &block)
    queries.size
  end

  it "serves a cached price from Redis without touching the database" do
    write_price

    result = nil
    expect(count_sql_queries { result = described_class.call("btc") }).to eq(0)
    expect(result.price_usd).to eq(BigDecimal("67123.45"))
  end

  it "falls back to Postgres on a cold cache and repairs Redis" do
    write_price
    REDIS.with(&:flushdb)

    result = described_class.call("btc")

    expect(result.price_usd).to eq(BigDecimal("67123.45"))
    expect(PriceCache.read("btc")).to include(price_usd: BigDecimal("67123.45"))
  end

  it "returns nil when the symbol has never been fetched" do
    expect(described_class.call("btc")).to be_nil
  end

  it "round-trips BigDecimal prices exactly through Redis" do
    write_price(price_usd: BigDecimal("0.1"))

    expect(described_class.call("btc").price_usd).to eq(BigDecimal("0.1"))
  end

  it "exposes symbol, price_usd and fetched_at" do
    now = Time.current.change(usec: 0)
    write_price(fetched_at: now)

    result = described_class.call("btc")

    expect(result.symbol).to eq("btc")
    expect(result.fetched_at).to eq(now)
  end
end
