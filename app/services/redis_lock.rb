class RedisLock
  RELEASE_IF_OWNED = <<~LUA.freeze
    if redis.call("get", KEYS[1]) == ARGV[1] then
      return redis.call("del", KEYS[1])
    end
    return 0
  LUA

  def self.with_lock(name, ttl:)
    key = "lock:#{name}"
    token = SecureRandom.uuid
    return false unless REDIS.with { |redis| redis.set(key, token, nx: true, ex: ttl) }

    begin
      yield
      true
    ensure
      REDIS.with { |redis| redis.eval(RELEASE_IF_OWNED, keys: [ key ], argv: [ token ]) }
    end
  end
end
