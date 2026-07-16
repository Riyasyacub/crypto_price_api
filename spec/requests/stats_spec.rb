require "rails_helper"

RSpec.describe "GET /stats/symbol_requests", type: :request do
  it "returns symbols ranked by count descending, ties broken by symbol ascending" do
    SymbolRequestStat.create!([
      { symbol: "eth", count: 5 }, { symbol: "btc", count: 12 },
      { symbol: "ada", count: 5 }, { symbol: "xyz", count: 1 }
    ])

    get "/stats/symbol_requests"

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to eq(
      "symbol_requests" => [
        { "symbol" => "btc", "count" => 12 },
        { "symbol" => "ada", "count" => 5 },
        { "symbol" => "eth", "count" => 5 },
        { "symbol" => "xyz", "count" => 1 }
      ]
    )
  end

  it "returns an empty list when nothing has been counted yet" do
    get "/stats/symbol_requests"

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to eq("symbol_requests" => [])
  end

  it "serves the ranking with a single SQL query" do
    SymbolRequestStat.create!([ { symbol: "btc", count: 2 }, { symbol: "eth", count: 1 } ])

    queries = []
    callback = ->(*, payload) { queries << payload[:sql] unless payload[:name] == "SCHEMA" }
    ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { get "/stats/symbol_requests" }

    expect(queries.size).to eq(1)
  end

  it "reflects only flushed counts, not the live Redis hash" do
    SymbolRequestCounter.increment("btc")

    get "/stats/symbol_requests"

    expect(response.parsed_body).to eq("symbol_requests" => [])
  end
end

RSpec.describe "cron schedule" do
  it "registers both every-minute jobs with their correct classes" do
    schedule = YAML.load_file(Rails.root.join("config/schedule.yml"))
    Sidekiq::Cron::Job.load_from_hash!(schedule)

    jobs = Sidekiq::Cron::Job.all.index_by(&:name)

    expect(jobs.keys).to contain_exactly("price_refresh", "symbol_request_flush")
    expect(jobs["price_refresh"].klass).to eq("PriceRefreshJob")
    expect(jobs["symbol_request_flush"].klass).to eq("SymbolRequestFlushJob")
    expect(jobs.values.map(&:cron)).to all(eq("* * * * *"))
  end
end
