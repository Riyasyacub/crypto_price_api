require "rails_helper"

RSpec.describe PriceRefreshJob do
  subject(:job) { described_class.new }

  let(:client) { instance_double(CoinGecko::Client) }

  before { allow(CoinGecko::Client).to receive(:new).and_return(client) }

  it "fetches all supported symbols once and writes the batch" do
    allow(client).to receive(:fetch_prices)
      .and_return("btc" => BigDecimal("67000"), "eth" => BigDecimal("3500"))

    job.perform

    expect(client).to have_received(:fetch_prices).once
    expect(Price.pluck(:symbol)).to contain_exactly("btc", "eth")
    expect(PriceCache.read("btc")).to include(price_usd: BigDecimal("67000"))
  end

  it "writes nothing when CoinGecko fails, keeping existing prices intact" do
    PriceWriter.call({ "btc" => BigDecimal("100") }, fetched_at: 10.minutes.ago)
    allow(client).to receive(:fetch_prices).and_raise(CoinGecko::Error, "down")

    expect { job.perform }.not_to change(Price, :count)
    expect(PriceCache.read("btc")).to include(price_usd: BigDecimal("100"))
  end

  it "keeps old prices for coins missing from a partial response" do
    PriceWriter.call({ "eth" => BigDecimal("3000") }, fetched_at: 10.minutes.ago)
    allow(client).to receive(:fetch_prices).and_return("btc" => BigDecimal("67000"))

    job.perform

    expect(PriceCache.read("btc")).to include(price_usd: BigDecimal("67000"))
    expect(PriceCache.read("eth")).to include(price_usd: BigDecimal("3000"))
  end

  it "logs CoinGecko failures instead of re-raising" do
    allow(client).to receive(:fetch_prices).and_raise(CoinGecko::Error, "rate limited")
    allow(Rails.logger).to receive(:error)

    expect { job.perform }.not_to raise_error
    expect(Rails.logger).to have_received(:error).with(/rate limited/)
  end

  it "exits without fetching when another refresh holds the lock" do
    REDIS.with { |r| r.set("lock:price_refresh", "other-worker", ex: 30) }
    allow(client).to receive(:fetch_prices)

    job.perform

    expect(client).not_to have_received(:fetch_prices)
  end
end
