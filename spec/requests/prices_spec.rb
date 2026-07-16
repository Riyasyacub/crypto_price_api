require "rails_helper"

RSpec.describe "GET /prices/:symbol", type: :request do
  def live_count(symbol)
    REDIS.with { |r| r.hget("symbol_requests:live", symbol) }.to_i
  end

  context "with a cached price" do
    before { PriceWriter.call({ "btc" => BigDecimal("67123.45") }, fetched_at: Time.utc(2026, 7, 17, 10, 0, 0)) }

    it "returns the price with price_usd as a string" do
      get "/prices/btc"

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body).to eq(
        "symbol" => "btc", "price_usd" => "67123.45", "fetched_at" => "2026-07-17T10:00:00Z"
      )
    end

    it "treats symbols case-insensitively and counts them under one key" do
      get "/prices/BTC"

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body["symbol"]).to eq("btc")
      expect(live_count("btc")).to eq(1)
    end

    it "increments the demand counter on a 200" do
      expect { get "/prices/btc" }.to change { live_count("btc") }.by(1)
    end

    it "serves the request without any SQL query" do
      queries = []
      callback = ->(*, payload) { queries << payload[:sql] unless payload[:name] == "SCHEMA" }
      ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { get "/prices/btc" }

      expect(queries).to be_empty
    end
  end

  context "with an unsupported but plausible symbol" do
    it "returns 404 and still counts the demand" do
      get "/prices/xyz"

      expect(response).to have_http_status(:not_found)
      expect(response.parsed_body).to eq("error" => "unsupported_symbol")
      expect(live_count("xyz")).to eq(1)
    end
  end

  context "with an implausible symbol" do
    it "returns 404 without counting" do
      get "/prices/#{CGI.escape('!!!')}"
      get "/prices/#{'a' * 31}"

      expect(response).to have_http_status(:not_found)
      expect(REDIS.with { |r| r.hgetall("symbol_requests:live") }).to be_empty
    end
  end

  context "with a supported symbol that has never been fetched" do
    it "returns 503 and still counts the demand" do
      get "/prices/btc"

      expect(response).to have_http_status(:service_unavailable)
      expect(response.parsed_body).to eq("error" => "price_unavailable")
      expect(live_count("btc")).to eq(1)
    end
  end
end
