class PriceRefreshJob
  include Sidekiq::Job

  LOCK_TTL_SECONDS = 55

  def perform
    RedisLock.with_lock("price_refresh", ttl: LOCK_TTL_SECONDS) do
      refresh
    end
  end

  private

  def refresh
    prices = CoinGecko::Client.new.fetch_prices
    PriceWriter.call(prices, fetched_at: Time.current)
  rescue CoinGecko::Error => e
    Rails.logger.error("price refresh failed: #{e.message}")
  end
end
