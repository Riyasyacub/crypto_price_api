require "rails_helper"

RSpec.describe CoinGecko::Client do
  subject(:client) { described_class.new }

  let(:endpoint) { "https://api.coingecko.com/api/v3/simple/price" }
  let(:all_ids) { "bitcoin,ethereum,solana,dogecoin,cardano" }

  def stub_prices(body, status: 200)
    stub_request(:get, endpoint)
      .with(query: { ids: all_ids, vs_currencies: "usd" }, headers: { "Accept" => "application/json" })
      .to_return(status: status, body: body, headers: { "Content-Type" => "application/json" })
  end

  describe "#fetch_prices" do
    it "makes one batched request for all supported symbols" do
      stub = stub_prices({ bitcoin: { usd: 1.0 } }.to_json)

      client.fetch_prices

      expect(stub).to have_been_requested.once
    end

    it "parses the response into BigDecimal prices keyed by our symbols" do
      stub_prices({
        bitcoin: { usd: 67123.45 }, ethereum: { usd: 3500.1 }, solana: { usd: 180.0 },
        dogecoin: { usd: 0.12 }, cardano: { usd: 0.45 }
      }.to_json)

      prices = client.fetch_prices

      expect(prices.keys).to contain_exactly("btc", "eth", "sol", "doge", "ada")
      expect(prices.values).to all(be_a(BigDecimal))
      expect(prices["btc"]).to eq(BigDecimal("67123.45"))
    end

    it "returns only the coins present when the response is partial" do
      stub_prices({ bitcoin: { usd: 67000.0 }, ethereum: {} }.to_json)

      expect(client.fetch_prices).to eq("btc" => BigDecimal("67000"))
    end

    it "raises CoinGecko::Error on HTTP 500" do
      stub_prices("error", status: 500)

      expect { client.fetch_prices }.to raise_error(CoinGecko::Error)
    end

    it "raises CoinGecko::Error on HTTP 429" do
      stub_prices("rate limited", status: 429)

      expect { client.fetch_prices }.to raise_error(CoinGecko::Error)
    end

    it "raises CoinGecko::Error on timeout" do
      stub_request(:get, endpoint).with(query: hash_including).to_timeout

      expect { client.fetch_prices }.to raise_error(CoinGecko::Error)
    end

    it "authenticates with the demo API key from credentials" do
      allow(Rails.application.credentials).to receive(:coingecko_api_key).and_return("demo-key")
      stub = stub_request(:get, endpoint)
        .with(query: hash_including, headers: { "x-cg-demo-api-key" => "demo-key" })
        .to_return(status: 200, body: {}.to_json)

      client.fetch_prices

      expect(stub).to have_been_requested
    end

    it "records the call in third_party_api_logs" do
      stub_prices({ bitcoin: { usd: 1.0 } }.to_json)

      expect { client.fetch_prices }.to change(ThirdPartyApiLog, :count).by(1)
      expect(ThirdPartyApiLog.last.service).to eq("coingecko")
    end

    it "raises CoinGecko::Error on a malformed body" do
      stub_prices("not json at all")

      expect { client.fetch_prices }.to raise_error(CoinGecko::Error)
    end
  end
end
