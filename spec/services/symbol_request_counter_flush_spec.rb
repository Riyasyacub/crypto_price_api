require "rails_helper"

RSpec.describe SymbolRequestCounter, ".flush!" do
  def stat_count(symbol) = SymbolRequestStat.find_by(symbol: symbol)&.count

  def live_hash = REDIS.with { |r| r.hgetall(described_class::LIVE_KEY) }

  def staging_keys = REDIS.with { |r| r.keys("#{described_class::STAGING_PREFIX}*") }

  it "moves live counts into Postgres and empties the live hash" do
    3.times { described_class.increment("btc") }
    described_class.increment("xyz")

    described_class.flush!

    expect(stat_count("btc")).to eq(3)
    expect(stat_count("xyz")).to eq(1)
    expect(live_hash).to be_empty
    expect(staging_keys).to be_empty
  end

  it "adds to existing rows on subsequent flushes instead of overwriting" do
    3.times { described_class.increment("btc") }
    described_class.flush!
    2.times { described_class.increment("btc") }

    described_class.flush!

    expect(stat_count("btc")).to eq(5)
  end

  it "preserves counts that arrive after staging, alongside a crashed staging key" do
    REDIS.with { |r| r.hset("#{described_class::STAGING_PREFIX}crashed", "btc", 2) }
    3.times { described_class.increment("btc") }

    described_class.flush!

    expect(stat_count("btc")).to eq(5)
    expect(staging_keys).to be_empty
  end

  it "recovers a leftover staging key even when there is no live traffic" do
    REDIS.with { |r| r.hset("#{described_class::STAGING_PREFIX}crashed", "eth", 4) }

    described_class.flush!

    expect(stat_count("eth")).to eq(4)
    expect(staging_keys).to be_empty
  end

  it "is a clean no-op when nothing was counted" do
    expect { described_class.flush! }.not_to change(SymbolRequestStat, :count)
  end

  it "applies a batch of N symbols with a single SQL statement" do
    %w[btc eth sol].each { |s| described_class.increment(s) }

    queries = []
    callback = ->(*, payload) { queries << payload[:sql] unless payload[:name] == "SCHEMA" }
    ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { described_class.flush! }

    expect(queries.grep(/INSERT/i).size).to eq(1)
  end
end

RSpec.describe SymbolRequestFlushJob do
  it "flushes under the lock" do
    SymbolRequestCounter.increment("btc")

    described_class.new.perform

    expect(SymbolRequestStat.find_by(symbol: "btc").count).to eq(1)
  end

  it "exits without flushing when another flush holds the lock" do
    REDIS.with { |r| r.set("lock:symbol_request_flush", "other-worker", ex: 30) }
    SymbolRequestCounter.increment("btc")

    described_class.new.perform

    expect(SymbolRequestStat.find_by(symbol: "btc")).to be_nil
  end
end

RSpec.describe SymbolRequestStat, type: :model do
  it "is invalid without a symbol" do
    expect(SymbolRequestStat.new(count: 1)).not_to be_valid
  end

  it "enforces symbol uniqueness at the database level" do
    SymbolRequestStat.create!(symbol: "btc", count: 1)

    expect {
      SymbolRequestStat.insert_all!([ { symbol: "btc", count: 2 } ])
    }.to raise_error(ActiveRecord::RecordNotUnique)
  end
end
