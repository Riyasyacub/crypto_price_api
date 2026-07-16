require "rails_helper"

RSpec.describe "rate limiting", type: :request do
  def exhaust_limit(ip: "127.0.0.1")
    100.times { get "/prices/xyz", env: { "REMOTE_ADDR" => ip } }
  end

  it "throttles the 101st request in a minute with a JSON 429" do
    exhaust_limit
    expect(response).to have_http_status(:not_found)

    get "/prices/xyz"

    expect(response).to have_http_status(:too_many_requests)
    expect(response.parsed_body).to eq("error" => "rate_limited")
  end

  it "limits per client IP, not globally" do
    exhaust_limit(ip: "10.0.0.1")

    get "/prices/xyz", env: { "REMOTE_ADDR" => "10.0.0.2" }

    expect(response).to have_http_status(:not_found)
  end

  it "stores throttle counters in Redis so all processes share the limit" do
    get "/prices/xyz"

    expect(REDIS.with { |r| r.keys("rack::attack*") }).not_to be_empty
  end

  it "never throttles the health check" do
    exhaust_limit

    get "/up"

    expect(response).to have_http_status(:ok)
  end
end
