# Entrada ZIP que pasa su tamaño declarado, después de zip_kit 6.4.3

## Causa

La sincronización con basecamp/fizzy `b46f0fc92` trae zip_kit 6.4.3 (#3350).
Ese extractor deja de inflar una entrada cuando pasa su tamaño declarado y
lanza `ZipKit::FileReader::InvalidStructure`. Upstream agrega
`ZipFile::Reader#extract`, que traduce ese error a `ZipFile::EntryTooLargeError`
con el mensaje `«<entrada> expands past the <n> bytes it declares»`.

La prueba de Handy #782 `reader io stops an entry that expands beyond its
declared size` fijaba el mensaje de nuestra guarda `ensure_within`
(`«expands to at least 100 bytes, over the 10 byte limit»`). Ahora el extractor
se detiene antes de esa guarda: el error y la clase son los mismos, pero el
mensaje es el de upstream. El job `fizzy-custom-test` del merge
`98b8809742890b6625c64c1be4bdd704371a8f51` falló sólo en esa aserción
(3383 pruebas, 1 fallo).

## Autoría antes de editar la prueba

- **Contrato:** `ZipFile::Reader#read`, con y sin bloque, detiene una entrada
  que produce más bytes de los que declara con `ZipFile::EntryTooLargeError`,
  y el mensaje nombra la entrada y el tamaño declarado. Dueños:
  `ZipFile::Reader#extract`, `#ensure_within` y `ZipFile::Reader::IO`.
  Frontera: el error que recibe la importación (`Account::Import`).
- **Regresión:** quitar la traducción de `Reader#extract` (o subir zip_kit sin
  ella) deja salir `ZipKit::FileReader::InvalidStructure`, que no es un
  `ZipFile::InvalidFileError`: la importación lo trata como un error del job y
  no como un archivo inválido.
- **Cobertura:** la prueba de upstream `reader raises EntryTooLargeError when
  an entry expands past its declared size` cubre la lectura con buffer; la de
  upstream `reader io raises EntryTooLargeError when a streamed entry expands
  past its declared size` cubre el IO. Esta prueba de Handy comprueba las dos
  rutas en el mismo archivo con el tamaño declarado reescrito en el directorio
  central. Se conserva y sólo se cambia la aserción del mensaje: ahora no fija
  qué capa detiene la entrada. La aserción del bloque pasa de
  `InvalidFileError` a su subclase `EntryTooLargeError`.
- **Seam:** ninguno nuevo.

## Evidencia

Ruby 4.0.10 de mise, variables de Ruby/Bundler borradas,
`SAAS=false BUNDLE_GEMFILE=Gemfile PARALLEL_WORKERS=1`, en `fizzy-custom/`.

- **Antes del ajuste** (merge `98b880974`): `dedalo ci run fizzy-custom-test`
  falló con `Expected /expands to at least 100 bytes, over the 10 byte limit/
  to match "data/card.json expands past the 10 bytes it declares"`.
- **GREEN:** `bin/rails test test/models/zip_file_test.rb` → 25 pruebas,
  0 fallos.
- **Excepción RED explícita:** no hay defecto que reproducir sobre la base;
  el cambio adapta la prueba a la dependencia nueva. Como validación
  alternativa, un cambio temporal controlado reemplazó el `rescue
  ZipKit::FileReader::InvalidStructure` de `Reader#extract` por una clase que
  nunca se lanza. `bin/rails test test/models/zip_file_test.rb -n
  test_reader_io_stops_an_entry_that_expands_beyond_its_declared_size` dio
  ERROR (sale `InvalidStructure`). Al restaurar el archivo, GREEN.
- **Base con zip_kit 6.4.1:** la exportación de `7f433a3be` de la sección
  «RED» (abajo) con `test/models/zip_file_test.rb` del merge:
  `bin/rails test test/models/zip_file_test.rb`, salida 0, 25 casos. Allí
  detiene la entrada `ensure_within`, y su mensaje también cumple la
  expresión nueva.

## Pruebas importadas de upstream

Base del fork: `7f433a3bec4d58d6b52bab763260ffc68743a908`. Upstream:
`b46f0fc92831f8f23c9ce717126f4ba5b6e6ffbd`, 20 commits, merge `98b880974`
con segundo padre. `git diff --name-status -M 98b880974^1 98b880974 -- test
saas/test` da seis archivos; además, `bin/bundle-drift` agrega dos casos a su
`self-test`. Entran sin cambios. Ningún caso se retira (el diff no quita
líneas `test "…"` ni métodos `test_…`). Ningún seam productivo nuevo es sólo
para pruebas.

**`test/models/user/attachable_test.rb`** (nuevo) y el caso nuevo «locates
attachables in one query, in order» de
`test/lib/rails_ext/action_text_content_unrecognized_attachments_test.rb`;
dueño `lib/rails_ext/action_text_content_unrecognized_attachments.rb` con
Rails 439aad5a (9c2c4cfa6, 6fe4a8a7e):

- Contrato: Action Text busca los attachables de un contenido (blobs y
  menciones de usuarios) en una consulta, en el orden del texto, con el mismo
  resultado que `from_node` uno por uno.
- Regresión detectable: volver a `ActionText::Attachment.from_node(node)` en
  el parche (lo que tenía el fork) hace una consulta por adjunto.
- Cobertura previa: los casos del parche (Handy 2119) comprueban que un
  adjunto sin atributos reconocidos se conserva y se muestra, no el número de
  consultas.
- Seam: ninguno. El parche llama a `super(node, with_full_attributes: false)`,
  la API de Rails edge.

**«locates a deleted attachable and an attachment without recognized
attributes as missing attachables»** (mismo archivo): contrato, un attachable
borrado y un adjunto sin atributos reconocidos salen como
`MissingAttachable`, también con la búsqueda masiva. Regresión detectable:
que la búsqueda masiva descarte esos nodos o lance un error. Cobertura previa:
el caso «keeps attachments without recognized attributes» observa el HTML, no
el attachable. Seam: ninguno.

**`test/models/uuid_primary_key_test.rb`**; dueño
`config/initializers/uuid_primary_keys.rb` (94f0727eb):

- Contrato: la clave UUID por omisión sigue la tabla que el modelo tiene al
  cargar: también si leyó su clave antes de que la tabla existiera y si
  cambia de tabla a otra con otra clave UUID. En MySQL, cada shard de
  búsqueda genera UUID antes y después de `reset_column_information`.
- Regresión detectable: volver a `build_schema_context` con
  `PendingUuidDefault` (la versión anterior) falla con la tabla remapeada.
- Cobertura previa: los dos casos anteriores sólo comprueban `Identity`.
- Seam: ninguno. Las tablas `uuid_*_probes` se crean y se borran en la prueba
  (`use_transactional_tests = false` y `teardown`).

**`test/system/session_reset_test.rb`**; dueño `ChromeResetWithoutWildcardOrigin`
en `test/application_system_test_case.rb` (25d83552b, #3353):

- Contrato: después de cada prueba de sistema, el reinicio borra el
  `localStorage` de los dos orígenes del servidor de Capybara (`127.0.0.1` y
  `localhost`), también el de otra pestaña.
- Regresión detectable: limpiar sólo el origen final o sólo `127.0.0.1` deja
  datos de una prueba a la siguiente.
- Cobertura previa: ninguna; antes Capybara enviaba el origen `"*"`.
- Seam: el parche es código de pruebas, sin consumidores productivos. Queda
  hasta que Capybara pase de 3.40.0 con el arreglo (lo dice su comentario).

**`bin/bundle-drift self-test`**, dos casos nuevos; dueño
`GemfileDriftForwarder#patch_checksum` (43d7bdf93, #3356):

- Contrato: `forward` escribe una sola vez el checksum de cada variante de una
  gema nativa y no toca gemas vecinas con nombre parecido.
- Regresión detectable: sin la marca `replaced`, cada línea de variante recibe
  la línea de la plataforma `ruby` y el checksum se duplica.
- Cobertura previa: los casos de `forward` sólo usaban gemas sin variantes de
  plataforma.
- Seam: ninguno; el self-test vive en el mismo script.

**`saas/test/lib/hotcell_pdf_previewer_test.rb`** (nuevo); dueño
`saas/lib/fizzy/saas/hotcell_pdf_previewer.rb` (0459d870e): contrato, los
previewers de la celda aceptan PDF y vídeo y rechazan imágenes y blobs sin
tipo, con `ActiveStorage::Blob#pdf?` de Rails edge. Regresión detectable:
quitar el parche (`Mutool.accept?` llama a un método de clase que Rails
retiró y lanza `NoMethodError`). Cobertura previa: ninguna. Seam: ninguno;
sólo se carga en modo SaaS.

### RED

Exportación de la base con `git archive 7f433a3be` en el scratchpad de la
sesión (no es otro worktree ni el checkout fuente), con
`attachable_test.rb`, `action_text_content_unrecognized_attachments_test.rb`,
`uuid_primary_key_test.rb` y `session_reset_test.rb` copiados sin cambios
desde el merge. Entorno de «Evidencia» (arriba), `RAILS_ENV=test`, bases
recreadas con `db:drop db:create db:schema:load`:

```
bin/rails test test/models/user/attachable_test.rb \
  test/lib/rails_ext/action_text_content_unrecognized_attachments_test.rb \
  test/models/uuid_primary_key_test.rb
```

Salida 1: 10 casos, 2 fallos, 1 error.

- RED por contrato: «locates attachables in one query, in order» (`3 instead
  of 1 matching queries`); «rich text locates mentioned users in one query…»
  (`2 instead of 1`); «model remapped to a table with another uuid primary
  key» (`NoMethodError: undefined method 'with_user_default' for nil` en
  `PendingUuidDefault#apply_to`).
- Sin RED: «locates a deleted attachable…» y «model reads its primary key
  before its uuid table exists» ya pasaban en la base. Fijan conducta que la
  versión nueva debe conservar.

El mismo comando sobre el merge: salida 0, 10 casos, 21 aserciones.

`bin/bundle-drift`: una copia del script del merge sin las tres líneas de
`replaced` (es el código de la base con los casos nuevos), `ruby <copia>
self-test`: 19 casos, 1 fallo en
`test_forward_writes_each_checksum_of_a_native_gem_once`. El caso de vecinos
ya pasaba (sin RED). `bin/bundle-drift self-test` en el merge: 19 casos,
0 fallos.

### Excepción RED: `session_reset_test.rb`

**Impedimento.** El fallo de upstream aparece con Chrome 158. Esta caja tiene
Chromium 152.0.7977.82, que todavía acepta el origen `"*"`. En la base las dos
pruebas pasan (2 casos, 0 fallos).

**Validación alternativa.** Cambio temporal controlado en el merge:
`app_server_origins` devuelve sólo `127.0.0.1`. `bin/rails test
test/system/session_reset_test.rb`: 2 fallos (`Expected "other" to be nil`,
`Expected "second tab" to be nil`). Al restaurar el archivo: 2 casos,
0 fallos.

**Riesgo sin probar.** Que Chrome 158 rechace el origen `"*"`: es un hecho de
upstream (teamcapybara/capybara#2865), no del fork.

### Excepción RED: `hotcell_pdf_previewer_test.rb`

**Impedimento.** El bundle SaaS necesita el repositorio privado
`basecamp/rails-structured-logging` (Handy 1394). El 2026-12-04,
`git ls-remote` responde `Repository not found`. La caja de Handy corre con
`SAAS=false` y no carga el parche.

**Validación alternativa.** `handy-3207-hotcell-probe.rb`, junto a esta ficha,
carga el previewer real `ActiveStorage::HotCell::Client::Previewers::Pdf::Mutool`
sobre el Rails edge del bundle OSS. Las tres gemas (`activestorage-hotcell-client`,
`hotcell-client` y `hotcell-core`, 0.6.0) vienen de rubygems con `gem fetch` y
`gem unpack` en el scratchpad. Su sha256 es igual al de `Gemfile.saas.lock`.
La sonda comprueba los mismos tipos que la prueba para PDF: PDF sí, PNG no,
sin tipo no.

```
SAAS=false BUNDLE_GEMFILE=Gemfile RAILS_ENV=test bin/rails runner \
  docs/test-audits/handy-3207-hotcell-probe.rb <lib de activestorage-hotcell-client> \
  <lib de hotcell-client> <lib de hotcell-core> <parche o none>
```

- **Sin el parche (`none`):** salida 1, 3 fallos, cada uno con
  `NoMethodError: undefined method 'pdf?' for class …::Pdf::Mutool`. Es el
  defecto que corrige el parche.
- **Con `saas/lib/fizzy/saas/hotcell_pdf_previewer.rb`:** salida 0, 3 casos.

**Riesgo sin probar.** La sonda no carga `Fizzy::Saas::Cell` ni comprueba el
previewer de vídeo, que el parche no toca. Tampoco prueba el `require` del
engine SaaS.

### Excepción RED: el caso de shards de búsqueda en MySQL

**Impedimento.** «every search shard generates uuid primary keys…» sólo se
define con MySQL. La caja y el job usan SQLite, y en SQLite `Search::Record`
no está particionado.

**Validación alternativa.** `handy-3207-uuid-shard-probe.rb` construye cuatro
modelos como `MysqlSharded#shard_models`
(`lib/active_search/store_adapters/mysql_sharded.rb:90`:
`Class.new(Search::Record)` con su propia tabla), sobre tablas SQLite con
clave UUID. Pide un id antes y después de `reset_column_information` y borra
sus tablas al terminar. `RAILS_ENV=test bin/rails runner
docs/test-audits/handy-3207-uuid-shard-probe.rb`:

- **Merge:** salida 0, 2 casos.
- **Base `7f433a3be`** (exportación de «RED»): salida 0, 2 casos. Sin RED: la
  base también generaba la clave en este patrón.
- **Sensibilidad:** cambio temporal en el merge, el override de
  `apply_pending_attribute_modifications` devuelve `super` sin agregar el
  default. Salida 1, 2 fallos. Al restaurar el archivo, salida 0.

**Riesgo sin probar.** El adaptador MySQL, las 16 tablas reales y la lectura
del esquema de MySQL. El Fizzy de la caja no usa MySQL.

## Validación

- Pruebas enfocadas: arriba.
- Suite OSS completa: job `fizzy-custom-test` de Dédalo, verde sobre
  `3127dfe70`; se repite sobre el commit final.
