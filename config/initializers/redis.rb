require "connection_pool"

REDIS = ConnectionPool.new(size: Integer(ENV.fetch("REDIS_POOL_SIZE", 10)), timeout: 5) do
  Redis.new(url: REDIS_URL)
end
