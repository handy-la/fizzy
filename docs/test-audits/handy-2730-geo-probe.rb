# Validación alternativa de saas/test/integration/client_geo_logging_test.rb sin el bundle SaaS.
# Uso: bin/rails runner <este archivo> <ruta del módulo client_geo_logging.rb>
require "json"
load ARGV.fetch(0)

class GeoProbeController < ActionController::Base
  include Fizzy::Saas::ClientGeoLogging
  class Capture; attr_reader :lines; def initialize = @lines = []; def struct(h) = @lines << h; end
  def self.capture = (@capture ||= Capture.new)
  def logger = self.class.capture
  def show = head(:ok)
end

def logged_client_geo(headers)
  GeoProbeController.capture.lines.clear
  env = Rack::MockRequest.env_for("/", headers.to_h { |k, v| [ "HTTP_#{k.upcase.tr('-', '_')}", v ] })
  status, = GeoProbeController.action(:show).call(env)
  raise "status #{status}" unless status == 200
  line = GeoProbeController.capture.lines.last
  line && JSON.parse(JSON.generate(line)).dig("client", "geo")
end

CF = { "CF-IPCountry" => "BR", "CF-Region-Code" => "SP", "CF-IPCity" => "São Paulo".b,
       "CF-IPLatitude" => "-23.54750", "CF-IPLongitude" => "-46.63611" }
checks = {
  "logs where the request comes from" => -> { logged_client_geo(CF) == { "country_iso_code" => "BR", "region_iso_code" => "SP", "city_name" => "São Paulo", "location" => { "lat" => -23.5475, "lon" => -46.63611 } } },
  "logs only the country" => -> { logged_client_geo("CF-IPCountry" => "BR") == { "country_iso_code" => "BR" } },
  "leaves out a missing or non-numeric coordinate" => -> { logged_client_geo(CF.except("CF-IPLongitude"))["location"].nil? && logged_client_geo(CF.merge("CF-IPLatitude" => "nowhere"))["location"].nil? },
  "leaves out overflow or out of range" => -> { [ { "CF-IPLatitude" => "1e999" }, { "CF-IPLongitude" => "-1e999" }, { "CF-IPLatitude" => "91" }, { "CF-IPLongitude" => "180.5" } ].all? { |h| (logged_client_geo(CF.merge(h)) || {})["location"].nil? } },
  "logs no geo without Cloudflare's headers" => -> { logged_client_geo({}).nil? }
}
failed = checks.reject do |name, check|
  ok = begin; check.call; rescue => e; puts "  #{name}: #{e.class}: #{e.message.lines.first}"; false; end
  puts "#{ok ? "PASS" : "FAIL"} #{name}"; ok
end
puts "#{checks.size} casos, #{failed.size} fallos"
exit(failed.empty? ? 0 : 1)
