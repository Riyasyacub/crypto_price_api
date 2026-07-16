require "rails_helper"

RSpec.describe CryptoSymbols do
  it "supports exactly the five configured symbols" do
    expect(described_class::SUPPORTED).to contain_exactly("btc", "eth", "sol", "doge", "ada")
  end

  it "maps every supported symbol to its CoinGecko id" do
    expect(described_class::COINGECKO_IDS).to eq(
      "btc" => "bitcoin", "eth" => "ethereum", "sol" => "solana",
      "doge" => "dogecoin", "ada" => "cardano"
    )
  end

  it "recognizes supported and unsupported symbols" do
    expect(described_class.supported?("btc")).to be(true)
    expect(described_class.supported?("xyz")).to be(false)
  end

  it "freezes the configuration against runtime mutation" do
    expect(described_class::SUPPORTED).to be_frozen
    expect(described_class::COINGECKO_IDS).to be_frozen
  end
end
