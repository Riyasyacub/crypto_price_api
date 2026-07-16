module CryptoSymbols
  COINGECKO_IDS = {
    "btc"  => "bitcoin",
    "eth"  => "ethereum",
    "sol"  => "solana",
    "doge" => "dogecoin",
    "ada"  => "cardano"
  }.freeze

  SUPPORTED = COINGECKO_IDS.keys.freeze

  def self.supported?(symbol)
    SUPPORTED.include?(symbol)
  end
end
