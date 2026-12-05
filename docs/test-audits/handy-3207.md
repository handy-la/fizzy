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
- **No verificado:** la prueba modificada sobre la base `7f433a3be`
  (zip_kit 6.4.1) no se ejecutó, porque exige instalar el conjunto de gemas
  anterior. Su mensaje (`data/card.json expands to at least 100 bytes, over
  the 10 byte limit`) también cumple la expresión nueva.
