# Validación alternativa de saas/test/lib/hotcell_pdf_previewer_test.rb sin el bundle SaaS.
# Carga el previewer real de activestorage-hotcell-client 0.6.0 (sha256 del Gemfile.saas.lock)
# sobre el Rails del bundle OSS, y después el parche del fork.
# Uso: bin/rails runner <este archivo> <lib de activestorage-hotcell-client> <lib de hotcell-client> \
#        <lib de hotcell-core> <ruta de hotcell_pdf_previewer.rb o "none">
gem_libs, patch = ARGV.first(3), ARGV.fetch(3)
$LOAD_PATH.unshift(*gem_libs)
require "active_storage/hot_cell/client/previewers/pdf/mutool"

mutool = ActiveStorage::HotCell::Client::Previewers::Pdf::Mutool
unless patch == "none"
  module Fizzy; module Saas; end; end
  load patch
end

expected = { "application/pdf" => true, "image/png" => false, nil => false }
failed = expected.reject do |content_type, previewable|
  blob = ActiveStorage::Blob.new(content_type: content_type)
  ok = begin
    mutool.accept?(blob) == previewable
  rescue => error
    puts "  #{content_type.inspect}: #{error.class}: #{error.message.lines.first}"
    false
  end
  puts "#{ok ? "PASS" : "FAIL"} #{content_type.inspect} -> #{previewable}"
  ok
end
puts "#{expected.size} casos, #{failed.size} fallos"
exit(failed.empty? ? 0 : 1)
