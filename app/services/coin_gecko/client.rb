module CoinGecko
  class Error < StandardError; end

  class Client
    BASE_URL = "https://api.coingecko.com/api/v3".freeze
    SERVICE_NAME = "coingecko".freeze

    def fetch_prices(symbols = CryptoSymbols::SUPPORTED)
      response = ThirdParty::HttpClient.get(
        service: SERVICE_NAME,
        url: "#{BASE_URL}/simple/price",
        params: { ids: ids_for(symbols), vs_currencies: "usd" },
        headers: { "Accept" => "application/json", "x-cg-demo-api-key": Rails.application.credentials.coingecko_api_key }
      )
      raise Error, "CoinGecko responded with status #{response.status}" unless response.success?

      parse(response.body, symbols)
    rescue Faraday::Error => e
      raise Error, e.message
    end

    private

    def ids_for(symbols)
      symbols.map { |symbol| CryptoSymbols::COINGECKO_IDS.fetch(symbol) }.join(",")
    end

    def parse(body, symbols)
      data = JSON.parse(body)
      symbols.each_with_object({}) do |symbol, prices|
        usd = data.dig(CryptoSymbols::COINGECKO_IDS.fetch(symbol), "usd")
        prices[symbol] = BigDecimal(usd.to_s) if usd
      end
    rescue JSON::ParserError => e
      raise Error, "Unparseable CoinGecko response: #{e.message}"
    end
  end
end
