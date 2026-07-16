require "rails_helper"

RSpec.describe PriceWriter do
  let(:fetched_at) { Time.current.change(usec: 0) }
  let(:prices) { { "btc" => BigDecimal("67123.45"), "eth" => BigDecimal("3500.1") } }

  def count_sql_queries(&block)
    queries = []
    callback = ->(*, payload) { queries << payload[:sql] unless payload[:name] == "SCHEMA" }
    ActiveSupport::Notifications.subscribed(callback, "sql.active_record", &block)
    queries.size
  end

  it "persists all prices with a single INSERT statement" do
    expect(count_sql_queries { described_class.call(prices, fetched_at: fetched_at) }).to eq(1)

    expect(Price.pluck(:symbol)).to contain_exactly("btc", "eth")
    expect(Price.find_by(symbol: "btc").price_usd).to eq(BigDecimal("67123.45"))
  end

  it "writes every Redis price hash with no TTL" do
    described_class.call(prices, fetched_at: fetched_at)

    REDIS.with do |r|
      expect(r.hgetall("price:btc")).to include("price_usd" => "67123.45")
      expect(r.hgetall("price:eth")).to include("price_usd" => "3500.1")
      expect(r.ttl("price:btc")).to eq(-1)
    end
  end

  it "overwrites previous Redis values on the next write" do
    described_class.call({ "btc" => BigDecimal("100") }, fetched_at: 2.minutes.ago)
    described_class.call({ "btc" => BigDecimal("200") }, fetched_at: fetched_at)

    expect(PriceCache.read("btc")).to include(price_usd: BigDecimal("200"))
  end

  it "is a no-op for an empty batch" do
    expect { described_class.call({}, fetched_at: fetched_at) }.not_to change(Price, :count)
  end
end
