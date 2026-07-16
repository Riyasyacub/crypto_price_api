require "connection_pool"

REDIS = ConnectionPool.new(size: Integer(ENV.fetch("REDIS_POOL_SIZE", 10)), timeout: 5) do
  Redis.new(url: ENV.fetch("REDIS_URL", "redis://localhost:6379/0"))
end
