Rack::Attack.cache.store = ActiveSupport::Cache::RedisCacheStore.new(
  url: REDIS_URL, pool: { size: Integer(ENV.fetch("REDIS_POOL_SIZE", 10)) }
)

Rack::Attack.safelist("health check") do |request|
  request.path == "/up"
end

Rack::Attack.throttle("requests by ip", limit: 100, period: 1.minute) do |request|
  request.ip
end

Rack::Attack.throttled_responder = lambda do |_request|
  [ 429, { "Content-Type" => "application/json" }, [ { error: "rate_limited" }.to_json ] ]
end
