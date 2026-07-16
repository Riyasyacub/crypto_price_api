class PricesController < ApplicationController
  def show
    symbol = params[:symbol].downcase
    SymbolRequestCounter.increment(symbol)

    return render_error :not_found, "unsupported_symbol" unless CryptoSymbols.supported?(symbol)

    price = PriceReader.call(symbol)
    return render_error :service_unavailable, "price_unavailable" unless price

    render json: {
      symbol: price.symbol,
      price_usd: price.price_usd.to_s("F"),
      fetched_at: price.fetched_at.utc.iso8601
    }
  end
end
