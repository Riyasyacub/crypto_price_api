require "rails_helper"

RSpec.describe ThirdParty::HttpClient do
  let(:url) { "https://api.example.com/data" }
  let(:params) { { "q" => "btc" } }

  def last_log = ThirdPartyApiLog.order(:created_at).last

  describe ".get" do
    it "returns the response and logs the successful call" do
      stub_request(:get, url).with(query: params).to_return(status: 200, body: '{"ok":true}')

      response = described_class.get(service: "example", url: url, params: params)

      expect(response.status).to eq(200)
      expect(last_log).to have_attributes(
        service: "example", http_method: "GET", url: url,
        request_params: params, response_status: 200, response_body: '{"ok":true}'
      )
      expect(last_log.duration_ms).to be >= 0
    end

    it "logs failed responses and still returns them to the caller" do
      stub_request(:get, url).to_return(status: 500, body: "boom")

      response = described_class.get(service: "example", url: url)

      expect(response.status).to eq(500)
      expect(last_log).to have_attributes(response_status: 500, response_body: "boom")
    end

    it "logs timeouts with an error message and re-raises to the caller" do
      stub_request(:get, url).to_timeout

      expect { described_class.get(service: "example", url: url) }.to raise_error(Faraday::Error)
      expect(last_log).to have_attributes(response_status: nil, error_message: /timeout|timed out|execution expired/i)
    end

    it "never breaks the call when the log insert itself fails" do
      stub_request(:get, url).to_return(status: 200, body: "ok")
      allow(ThirdPartyApiLog).to receive(:create!).and_raise(ActiveRecord::StatementInvalid)
      allow(Rails.logger).to receive(:error)

      response = described_class.get(service: "example", url: url)

      expect(response.status).to eq(200)
      expect(Rails.logger).to have_received(:error).with(/third_party_api_log/i)
    end

    it "never persists request headers" do
      stub_request(:get, url).to_return(status: 200, body: "ok")

      described_class.get(service: "example", url: url, headers: { "Authorization" => "secret" })

      expect(last_log.attributes.to_json).not_to include("secret", "Authorization")
    end
  end
end

RSpec.describe ThirdPartyApiLog, type: :model do
  it "is invalid without service, http_method or url" do
    expect(ThirdPartyApiLog.new(http_method: "GET", url: "u")).not_to be_valid
    expect(ThirdPartyApiLog.new(service: "s", url: "u")).not_to be_valid
    expect(ThirdPartyApiLog.new(service: "s", http_method: "GET")).not_to be_valid
  end
end
