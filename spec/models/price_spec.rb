require "rails_helper"

RSpec.describe Price, type: :model do
  describe "validations" do
    it "is invalid without a symbol" do
      expect(build(:price, symbol: nil)).not_to be_valid
    end

    it "is invalid without a price_usd" do
      expect(build(:price, price_usd: nil)).not_to be_valid
    end

    it "is invalid without a fetched_at" do
      expect(build(:price, fetched_at: nil)).not_to be_valid
    end

    it "is invalid with a negative price_usd" do
      expect(build(:price, price_usd: -1)).not_to be_valid
    end
  end

  describe ".latest_for" do
    it "returns the newest row for the given symbol" do
      create(:price, symbol: "btc", fetched_at: 3.minutes.ago)
      newest = create(:price, symbol: "btc", fetched_at: 1.minute.ago)
      create(:price, symbol: "btc", fetched_at: 2.minutes.ago)

      expect(Price.latest_for("btc")).to eq(newest)
    end

    it "does not return rows belonging to another symbol" do
      create(:price, symbol: "eth", fetched_at: 1.minute.ago)
      btc = create(:price, symbol: "btc", fetched_at: 1.hour.ago)

      expect(Price.latest_for("btc")).to eq(btc)
    end

    it "returns nil when the symbol has no rows" do
      expect(Price.latest_for("btc")).to be_nil
    end

    it "issues exactly one SQL query" do
      create(:price, symbol: "btc")

      queries = []
      callback = ->(*, payload) { queries << payload[:sql] unless payload[:name] == "SCHEMA" }
      ActiveSupport::Notifications.subscribed(callback, "sql.active_record") do
        Price.latest_for("btc")
      end

      expect(queries.size).to eq(1)
    end
  end
end
