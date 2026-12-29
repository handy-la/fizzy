# One authenticated, bounded read of a Dédalo route: a total deadline, a size
# limit and a short code for every way it can fail. The including class sets
# TIMEOUT, MAX_BYTES, @url, @token_file and @file. A code never carries the
# address, the token or what the server answered.
module DedaloSource
  class Failure < StandardError; end

  private
    def configured?
      @file.present? || (@url.present? && @token_file.present?)
    end

    # What the block makes of the parsed JSON, or the failure code in `failure`.
    def read_answer
      yield JSON.parse(body)
    rescue JSON::ParserError, Encoding::UndefinedConversionError
      failure "invalid_json"
    rescue Failure => error
      failure error.message
    rescue URI::InvalidURIError
      failure "invalid_url"
    rescue Net::OpenTimeout, Net::ReadTimeout, Timeout::Error
      failure "timeout"
    rescue SocketError, SystemCallError, IOError, OpenSSL::SSL::SSLError, Net::HTTPBadResponse, Net::ProtocolError, Zlib::Error
      failure "unreachable"
    end

    def body
      data = @file.present? ? File.read(@file, self.class::MAX_BYTES + 1) : http_body
      too_large! if data.bytesize > self.class::MAX_BYTES
      data.force_encoding(Encoding::UTF_8).tap { |text| raise Failure, "invalid_json" unless text.valid_encoding? }
    end

    def http_body
      uri = URI.parse(@url)
      raise Failure, "invalid_url" unless uri.is_a?(URI::HTTP) && uri.host.present?

      request = Net::HTTP::Get.new(uri.request_uri, "Accept" => "application/json", "Authorization" => "Bearer #{token}")
      timeout = self.class::TIMEOUT

      # Net::HTTP's timeouts apply per phase and per read, and it retries an
      # idempotent GET once: only the outer timeout bounds the whole read
      # (connection, TLS, request, headers and body) to TIMEOUT (Handy #2372).
      Timeout.timeout(timeout) do
        Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https",
          open_timeout: timeout, read_timeout: timeout, write_timeout: timeout) do |http|
          read_response(http, request)
        end
      end
    end

    def read_response(http, request)
      buffer = +""
      http.request(request) do |response|
        raise Failure, "http_#{response.code.to_i}" unless response.is_a?(Net::HTTPOK)

        response.read_body do |chunk|
          buffer << chunk
          too_large! if buffer.bytesize > self.class::MAX_BYTES
        end
      end
      buffer
    end

    def token
      File.read(@token_file).strip.presence || raise(Failure, "missing_token")
    rescue SystemCallError
      raise Failure, "missing_token"
    end

    def too_large!
      raise Failure, "too_large"
    end
end
