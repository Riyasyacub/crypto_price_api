class SymbolRequestFlushJob
  include Sidekiq::Job

  LOCK_TTL_SECONDS = 55

  def perform
    RedisLock.with_lock("symbol_request_flush", ttl: LOCK_TTL_SECONDS) do
      SymbolRequestCounter.flush!
    end
  end
end
