module ThirdParty
  class HttpClient
    TIMEOUT_SECONDS = 5

    def self.get(...) = new.get(...)

    def get(service:, url:, params: {}, headers: {}, timeout: TIMEOUT_SECONDS)
      started_at = monotonic_now
      response = connection(headers, timeout).get(url, params)
      record(service:, url:, params:, started_at:, status: response.status, body: response.body)
      response
    rescue Faraday::Error => e
      record(service:, url:, params:, started_at:, error: e.message)
      raise
    end

    private

    def connection(headers, timeout)
      Faraday.new(headers: headers) do |f|
        f.options.open_timeout = timeout
        f.options.timeout = timeout
      end
    end

    def record(service:, url:, params:, started_at:, status: nil, body: nil, error: nil)
      ThirdPartyApiLog.create!(
        service: service, http_method: "GET", url: url, request_params: params,
        response_status: status, response_body: body, error_message: error,
        duration_ms: ((monotonic_now - started_at) * 1000).round
      )
    rescue StandardError => e
      Rails.logger.error("third_party_api_log write failed: #{e.class} #{e.message}")
    end

    def monotonic_now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  end
end
