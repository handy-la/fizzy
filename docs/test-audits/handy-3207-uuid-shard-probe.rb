# Validación alternativa de «every search shard generates uuid primary keys, before and after a
# schema reset» (test/models/uuid_primary_key_test.rb), que sólo se define con MySQL.
# Construye los modelos como MysqlSharded#shard_models (Class.new(Search::Record) con su propia
# tabla) sobre tablas SQLite con clave UUID, y pide un id antes y después de
# reset_column_information. Borra sus tablas al terminar.
# Uso: RAILS_ENV=test bin/rails runner <este archivo>
SHARDS = 4
connection = ActiveRecord::Base.connection
tables = SHARDS.times.map { |shard_id| "uuid_shard_probe_#{shard_id}" }

begin
  tables.each { |table| connection.create_table table, id: :uuid, force: true }
  shards = tables.map { |table| Class.new(Search::Record) { self.table_name = table } }

  uuid = /\A[0-9a-z]{25}\z/
  results = {
    "before a schema reset" => -> { shards.all? { |shard| shard.new.id.to_s.match?(uuid) } },
    "after a schema reset" => -> { shards.each(&:reset_column_information); shards.all? { |shard| shard.new.id.to_s.match?(uuid) } }
  }

  failed = results.reject do |name, check|
    ok = begin; check.call; rescue => e; puts "  #{name}: #{e.class}: #{e.message.lines.first}"; false; end
    puts "#{ok ? "PASS" : "FAIL"} #{name}"
    ok
  end
  puts "#{results.size} casos, #{failed.size} fallos"
  exit(failed.empty? ? 0 : 1)
ensure
  tables.each { |table| connection.drop_table table, if_exists: true }
end
