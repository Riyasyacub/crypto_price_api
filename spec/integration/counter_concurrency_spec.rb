require "rails_helper"

RSpec.describe "symbol request counting under concurrency" do
  self.use_transactional_tests = false

  after { SymbolRequestStat.delete_all }

  it "conserves every increment while flushes run concurrently" do
    incrementers = Array.new(8) do
      Thread.new { 250.times { SymbolRequestCounter.increment("btc") } }
    end
    flusher = Thread.new do
      ActiveRecord::Base.connection_pool.with_connection do
        10.times do
          SymbolRequestFlushJob.new.perform
          sleep 0.005
        end
      end
    end

    (incrementers + [ flusher ]).each(&:join)
    SymbolRequestCounter.flush!

    expect(SymbolRequestStat.find_by(symbol: "btc").count).to eq(8 * 250)
  end
end
