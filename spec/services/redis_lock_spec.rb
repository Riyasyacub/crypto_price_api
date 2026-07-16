require "rails_helper"

RSpec.describe RedisLock do
  let(:key) { "lock:test" }

  it "runs the block when the lock is free and releases it afterward" do
    executed = false

    result = described_class.with_lock("test", ttl: 10) { executed = true }

    expect(executed).to be(true)
    expect(result).to be(true)
    expect(REDIS.with { |r| r.exists?(key) }).to be(false)
  end

  it "does not run the block while another holder owns the lock" do
    REDIS.with { |r| r.set(key, "someone-else", ex: 10) }
    executed = false

    result = described_class.with_lock("test", ttl: 10) { executed = true }

    expect(executed).to be(false)
    expect(result).to be(false)
  end

  it "releases the lock even when the block raises" do
    expect {
      described_class.with_lock("test", ttl: 10) { raise "boom" }
    }.to raise_error("boom")

    expect(REDIS.with { |r| r.exists?(key) }).to be(false)
  end

  it "never releases a lock that has been re-acquired by another holder" do
    described_class.with_lock("test", ttl: 10) do
      REDIS.with { |r| r.set(key, "new-holder", ex: 10) } # simulate expiry + takeover mid-block
    end

    expect(REDIS.with { |r| r.get(key) }).to eq("new-holder")
  end

  it "sets a TTL so a crashed holder cannot deadlock the system" do
    described_class.with_lock("test", ttl: 10) do
      expect(REDIS.with { |r| r.ttl(key) }).to be_between(1, 10)
    end
  end
end
