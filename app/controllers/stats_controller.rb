class StatsController < ApplicationController
  def symbol_requests
    stats = SymbolRequestStat.order(count: :desc, symbol: :asc).pluck(:symbol, :count)

    render json: {
      symbol_requests: stats.map { |symbol, count| { symbol: symbol, count: count } }
    }
  end
end
