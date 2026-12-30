# Handy #4100: sincronización con basecamp/fizzy 8b11d48ea

El merge `Sincroniza el fork con basecamp/fizzy (8b11d48ea)` trae 35 commits
de upstream, desde `6d4e90270` hasta `8b11d48ea`. La base del fork es
`800cc4b75594e3ffe5aeb3bcc38ed1cebf34324f` (`origin/main`).

Upstream escribió las pruebas. Esta ficha registra, para cada grupo de casos
nuevos o cambiados respecto a la base, las cuatro respuestas de autoría y su
evidencia RED o una excepción RED explícita. Sólo
`test/controllers/account/imports_controller_test.rb` tiene una adaptación
de Handy (sección 1).

## Comando RED común

Exportación temporal aislada (`git archive 800cc4b75594e3ffe5aeb3bcc38ed1cebf34324f`)
con los archivos de prueba finales del merge copiados encima. El helper
`test/application_system_test_case.rb` se queda en la versión de la base.
Ruby 4.0.10 de mise, base de prueba nueva (`db:create db:schema:load`):

```bash
SAAS=false BUNDLE_GEMFILE=Gemfile PARALLEL_WORKERS=1 bin/rails test \
  test/controllers/account/imports_controller_test.rb \
  test/controllers/cards/comments/reactions_controller_test.rb \
  test/controllers/cards/comments_controller_test.rb \
  test/controllers/cards/reactions_controller_test.rb \
  test/controllers/cards_controller_test.rb \
  test/controllers/rendering_version_test.rb \
  test/controllers/searches_controller_test.rb \
  test/controllers/tags_controller_test.rb \
  test/controllers/users_controller_test.rb \
  test/helpers/rich_text_style_sanitization_test.rb \
  test/models/active_search/store_adapters/mysql_sharded_test.rb \
  test/models/reaction_test.rb \
  test/models/search_test.rb \
  test/models/storage/no_reuse_test.rb \
  test/system/replaced_document_retry_test.rb
```

Son los 15 archivos de `test/` del diff; el de `saas/test/` (sección 8) no
corre sin SaaS. Resultado en la base: exit 1, 216 pruebas, 11 fallos y 21 errores. Cada
sección cita el fallo de sus casos. El mismo comando en el merge pasa; la
suite completa `bin/rails test` también pasa (3658 pruebas, 0 fallos).

Los casos «control» pasan en la base a propósito: protegen el camino válido
contra una validación demasiado estricta. Para ellos el RED no aplica; su
regresión creíble es un rechazo de más, que la base no tiene.

## 1. Importación sin archivo (`imports_controller_test.rb`, upstream #3409)

Casos: `create without a file…` y `create with a blank or non-file param…`.
El archivo tuvo un conflicto add/add. Se conservan todas las pruebas de
admisión de Handy (Handy #781, #936, #954). La adaptación es
`sign_in_as identities(:david)` dentro de cada caso, porque el archivo de
Handy no tiene `setup`.

1. **Contrato:** sin un `ActionDispatch::Http::UploadedFile` en `file`,
   `Account::ImportsController#create` redirige a `new_account_import_path` con
   «Please choose a file to import.» y no crea cuenta, importación ni trabajo.
   Dueño: `ensure_import_file_present` e `import_file`.
2. **Regresión:** quitar el `before_action` o pasar otra vez `params[:file]` a
   `Account::Import.start`.
3. **Cobertura:** las pruebas de admisión de Handy siempre envían un archivo.
4. **Seam:** ninguno. `import_file` es un método privado productivo.

RED: `Expected response to be a <3XX: redirect>, but was a <422: Unprocessable Content>`
en los dos casos.

Prueba de upstream descartada: `create with an uploaded file creates an
account…` sube `"zip bytes"`, un ZIP que la admisión de Handy rechaza con 422.
`multi tenant import creates an account and schedules the import` ya cubre ese
camino con una exportación real.

## 2. Reacciones de 1 a 16 caracteres (upstream #3405)

Casos: `reaction_test.rb` `content is 1 to 16 characters, as the column holds`;
`cards/reactions_controller_test.rb` y `cards/comments/reactions_controller_test.rb`
`create as JSON refuses content over 16 characters`, `create as JSON refuses
blank content`, `a refused create lets its Idempotency-Key go`; control
`create as JSON takes up to 16 characters`.

1. **Contrato:** `Reaction` valida presencia y 16 caracteres como máximo; la
   API responde 422 con el error y no crea la reacción. Una clave
   Idempotency-Key de una solicitud rechazada queda libre.
2. **Regresión:** quitar `validates :content` o el `rescue RecordInvalid` del
   controlador.
3. **Cobertura:** antes sólo la restricción CHECK de la columna detenía el
   valor, como 500. Ninguna prueba enviaba más de 16 caracteres.
4. **Seam:** ninguno.

RED: `ActiveRecord::CheckViolation: … length("content") <= 16` en los dos
controladores (500); `Reaction.count didn't change by 0, but by 1` para el
contenido vacío; `Expected true to be nil or false` en el modelo.

## 3. signed_id de imagen y avatar (upstream #3406, #3408)

Casos de `cards_controller_test.rb`: `create as JSON refuses an image signed_id
that doesn't verify`, `update as JSON refuses an image signed_id that doesn't
verify, changing nothing`, `…another account's upload as the image…`, `…an image
already attached to another card`, `…an image whose file was never uploaded`.
`users_controller_test.rb`: `update as JSON refuses an avatar signed_id that
doesn't verify, changing nothing`. Control: `update as JSON sets the image from
an upload's signed_id`.

1. **Contrato:** un signed_id que no verifica, de un archivo nunca subido o que
   la regla de no reutilización rechaza falla la validación del atributo; la
   API responde 422 y el registro conserva su adjunto anterior.
   Dueño: `VerifiedSignedIds` y `active_storage_no_reuse.rb`.
2. **Regresión:** quitar `verifies_signed_ids_for` de `Card` o `User::Avatar`.
3. **Cobertura:** las pruebas de cuota y de no reutilización probaban el modelo
   con un blob válido, nunca un signed_id inválido por la API.
4. **Seam:** ninguno; `verifies_signed_ids_for` es la declaración productiva.

RED: `ActiveSupport::MessageVerifier::InvalidSignature: mismatched digest` en
`CardsController#create`, `#update` y `UsersController#update`;
`ActiveStorage::FileNotFoundError` en `CardsController#update`;
`FrozenError: can't modify frozen attributes` para el blob de otra cuenta; y
diferencia de respuesta para la imagen ya adjunta.

En `storage/no_reuse_test.rb`, dos casos cambian de `assert_raises
RecordNotSaved` a `assert_not attach` más el mensaje de error. El contrato
(no se adjunta el blob) se mantiene y la aserción ahora también exige el
mensaje. RED: `RecordNotSaved: Failed to save the new associated image_attachment`.

## 4. Embeds de rich text (upstream #3408, #3428)

Casos de `cards_controller_test.rb`: `update as JSON refuses an image the
description embeds in the same update, changing nothing`, `…a description
embedding another account's upload…`, `…a description embedding an upload whose
file was never uploaded`; control `update as JSON embeds an upload of the card's
account in the description`. `cards/comments_controller_test.rb`: `create as
JSON refuses a body embedding another account's upload`, `…an upload whose file
was never uploaded`, `update as JSON refuses a body embedding another account's
upload, changing nothing`, `a refused create lets its Idempotency-Key go`.
`storage/no_reuse_test.rb`: `rejects an image the description embeds in the
same save`.

1. **Contrato:** un embed de otra cuenta, de un archivo nunca subido o igual a
   la imagen de la misma tarjeta falla la validación del rich text; la API
   responde 422 sin cambios. Dueño: `config/initializers/action_text.rb`
   (`ensure_embeds_uploaded`, `embeds_attachable`) y
   `embedded_in_record_rich_text?`.
2. **Regresión:** quitar esas validaciones o el `rescue RecordInvalid` de
   `CardsController` o `Cards::CommentsController`.
3. **Cobertura:** `comments_controller_test.rb` de Handy prueba la repetición
   por `client_token`, no un cuerpo con embeds inválidos.
4. **Seam:** ninguno.

RED: `ActiveStorage::FileNotFoundError` desde `Storage::Tracked#save!`;
diferencias de respuesta (`--- expected +++ actual`) para los embeds de otra
cuenta y la imagen repetida; `RecordNotSaved` en el modelo.

## 5. Parámetro page mal formado (upstream #3412)

Casos: `searches_controller_test.rb` y `tags_controller_test.rb`
`a page param that isn't a page number is a bad request`.

1. **Contrato:** `page[]=x` responde 400, no 500.
2. **Regresión:** volver a geared_pagination 1.2 o quitar el `case` de
   `SearchesController#windowed_page_param`.
3. **Cobertura:** ninguna prueba enviaba un `page` que no fuera texto.
4. **Seam:** ninguno.

RED: `NoMethodError: undefined method 'to_i' for an instance of Array` en
`TagsController#index` y `SearchesController#windowed_page_param`.

## 6. Valores anidados en style (upstream, `cb896d9cd`, `936511634`)

Casos: `rich_text_style_sanitization_test.rb` `a style attribute's nested
values follow the same rules as the rest`; control `a style attribute keeps the
editor's highlight colors`. `rendering_version_test.rb` cambia de v3 a v4.

1. **Contrato:** un `var()` con `url(…)` u otra función no permitida se quita;
   los colores de Lexxy se conservan. RENDERING_VERSION v4 retira fragmentos y
   ETags anteriores; el service worker toma la misma constante (Handy #1394).
2. **Regresión:** quitar `lib/rails_ext/loofah_nested_style_values.rb` o no
   subir la versión.
3. **Cobertura:** las pruebas de saneado de Handy (Handy #922, #2433) no
   prueban valores dentro de `var()`.
4. **Seam:** ninguno.

RED: la prueba de valores anidados conserva `url(https://example.com/a.png)`;
`Expected: "v4" Actual: "v3"`.

## 7. Búsqueda MySQL (upstream #3410) — excepción RED explícita

Casos de `mysql_sharded_test.rb`: `boolean_query_for expands quoted phrases into
longest-first boolean tokens without FTS quotes` y `dominant_account? checks row
threshold, shard majority, and caches per account`. `search_test.rb`: `phrases
with short words, stopwords, or underscores match literally` y `mixed word and
phrase search keeps phrase adjacency`.

1. **Contrato:** en MySQL una frase se busca con tokens booleanos, sin comillas
   FTS (que hacían crecer la memoria de InnoDB), y los tokens de una cuenta
   dominante van al final. En los dos motores, las frases conservan su sentido.
2. **Regresión:** volver a `stem_query` con comillas FTS, o quitar el orden de
   `dominant_account?`.
3. **Cobertura:** `stem a query keeps each quoted phrase together` probaba el
   método anterior.
4. **Seam:** las pruebas llaman métodos privados del adaptador con `send`,
   igual que las pruebas de `stem` que ya existían.

**Excepción RED.** Impedimento: el fork corre las pruebas en SQLite y esta
máquina no tiene el MySQL fragmentado; en la base, los casos del adaptador
fallan con `NoMethodError` (`parse_search_terms`, `dominant_account?`), que es
un método ausente y no un RED válido. Los dos casos de `search_test.rb` pasan
en la base con SQLite, porque el cambio es del adaptador MySQL. Evidencia del
incidente: commit `7bed8a209` de upstream. Riesgo sin probar: la memoria de
InnoDB con frases reales. Validación alternativa: los cuatro casos pasan en el
merge, y `bin/rails test` completo también.

**Retirada de `stem a query keeps each quoted phrase together`.** Upstream
quitó `stem_query` del adaptador; ningún código del fork lo llama
(`rg stem_query app lib` vacío). Las dos entradas de la prueba retirada
(`say "BC3 IOS 1D8B" now` y `running ""`) siguen en la prueba nueva de
`boolean_query_for`, con el formato booleano nuevo. Decisión: sustituir.

## 8. Host de SaaS (upstream #3413) — excepción RED explícita

Casos: los seis de `saas/test/integration/host_authorization_test.rb`.

1. **Contrato:** el Fizzy alojado responde sólo para su host, rechaza un Host o
   X-Forwarded-Host ajeno con 403 `no-store` y deja `/up` abierto.
2. **Regresión:** no llamar a `HostAuthorization.configure` en el engine SaaS.
3. **Cobertura:** no había pruebas de host en SaaS.
4. **Seam:** `Fizzy::Saas::HostAuthorization` es productivo; el engine lo usa.

**Excepción RED.** Impedimento: la variante SaaS necesita gemas privadas de
Basecamp (`queenbee-plugin`) que esta máquina no tiene; `bin/rails test` con
`Gemfile.saas` se detiene con `Bundler::GitError`. El fork de Handy corre sin
SaaS, así que el código no llega a la caja. Riesgo sin probar: ninguno en el
despliegue de Handy. Validación alternativa: upstream corre esta prueba en su
CI SaaS.

## 9. Reintento de lecturas en pruebas de sistema (upstream #3411)

Casos de `test/system/replaced_document_retry_test.rb`: `an assertion retries
when a visibility read hits a replaced document`, `…a text read…`, `a failed
read does not count as an absent element`; control `a click is not repeated`.

1. **Contrato:** el helper `RetryReadsFromReplacedDocument` repite una lectura
   que ChromeDriver contesta con «Node with given id does not belong to the
   document», y nunca repite un clic.
2. **Regresión:** quitar los `prepend` del helper.
3. **Cobertura:** ninguna; el helper es nuevo.
4. **Seam:** el helper vive en `test/application_system_test_case.rb`; sólo lo
   consumen las pruebas de sistema. Upstream lo retira cuando Capybara pase de
   3.40.0 con la corrección.

RED con el helper de la base: `Selenium::WebDriver::Error::UnknownError: …
Node with given id does not belong to the document` en los tres casos de
lectura.

## 10. Segundo merge: basecamp/fizzy b666f2b5c (9 commits más)

Upstream avanzó mientras la tarjeta esperaba la aprobación. El merge
`82920db8c0ee165e7d029d5acdaa99bd81ad0876` (`Sincroniza el fork con
basecamp/fizzy (b666f2b5c)`) se aplica sobre la ficha
`2869fc3f1d11868d3170272c2d80e2edaf62d989` sin conflictos.

Esos dos SHA son anteriores al rebase sobre `origin/main`
`379de6f89` (Fizzy Custom 4109 y 4112). Sus equivalentes después del rebase
son `9b317233ee69049594688c8005f11b9076695d54` (merge) y
`16e98ef7239771c9aa4b1bf6c8253a612bb06a4b` (ficha). El rebase no cambió los
blobs de las dos pruebas, del parche de Action Text ni de
`multi_selection_combobox_controller.js` (comparados con `git rev-parse
<sha>:<archivo>`), así que la evidencia RED sigue valiendo.

Directorios y comandos (Ruby 4.0.10 de mise, sin variables de Ruby o Bundler
heredadas):

```bash
# Base RED: exportación aislada de la ficha anterior, con las pruebas finales encima.
git archive 2869fc3f1d11868d3170272c2d80e2edaf62d989 | tar -x -C "$RED_BASE"
for f in test/lib/rails_ext/action_text_content_attachment_render_by_path_test.rb \
         test/system/filter_dropdown_test.rb saas/test/lib/true_client_ip_test.rb; do
  git show 82920db8c0ee165e7d029d5acdaa99bd81ad0876:$f > "$RED_BASE/$f"
done
cd "$RED_BASE" && bundle install && PARALLEL_WORKERS=1 bin/rails test \
  test/lib/rails_ext/action_text_content_attachment_render_by_path_test.rb \
  test/system/filter_dropdown_test.rb
# exit 1: 5 pruebas, 2 fallos (los dos de filter_dropdown), 0 errores

# GREEN: el checkout de fizzy-custom en 82920db8c, mismo comando.
# exit 0: 5 pruebas, 14 aserciones, 0 fallos, 0 errores

# Mutaciones sobre una exportación aislada de 82920db8c ("$RED_MERGE"):
cd "$RED_MERGE"
# A: el parche sin formats: :html
sed -i 's/, formats: :html, locals/, locals/' lib/rails_ext/action_text_content_attachment_render_by_path.rb
bin/rails test test/lib/rails_ext/action_text_content_attachment_render_by_path_test.rb
# exit 1: 3 pruebas, 1 error (ActionView::MissingTemplate, formats: [:json])
# B: parche restaurado y la prueba guardia anterior (de 2869fc3f1) en el Rails nuevo
git show 2869fc3f1d11868d3170272c2d80e2edaf62d989:test/lib/rails_ext/action_text_content_attachment_render_by_path_test.rb \
  > test/lib/rails_ext/action_text_content_attachment_render_by_path_test.rb
bin/rails test test/lib/rails_ext/action_text_content_attachment_render_by_path_test.rb
# exit 1: 2 pruebas, 1 fallo («NoMethodError expected but nothing was raised»)
```

### 10a. Menús de filtro con lo elegido primero (upstream #3431)

Casos de `test/system/filter_dropdown_test.rb`: `selected items are listed
first in every dropdown` y `changing the selection sorts the options again`.

1. **Contrato:** en los menús de tablero, etiqueta, asignado, creador y
   cerrador, la opción exclusiva va primero, después lo elegido y después lo
   demás en su orden original; el orden se recalcula al cambiar la selección.
2. **Regresión:** quitar `#sortItems` de `multi_selection_combobox_controller.js`.
3. **Cobertura:** ninguna prueba previa revisaba el orden de las opciones.
4. **Seam:** ninguno nuevo; la prueba usa la pantalla real.

**RED en la base:** 2 fallos. `selected items…` espera `["Private board",
"Writebook"]` y recibe `["Writebook", "Private board"]`; `changing the
selection…` falla en la misma comparación (línea 28). En el merge: 2 pruebas,
0 fallos.

### 10b. Adjuntos de Action Text en JSON (upstream #3430, Rails e74ea732)

Casos de `test/lib/rails_ext/action_text_content_attachment_render_by_path_test.rb`:
`renders the nested content in a JSON request` (nuevo) y `the upstream
implementation this patch replaces still needs replacing` (cambiado).

1. **Contrato:** el contenido anidado sale como HTML aunque la petición sea
   JSON; la prueba guardia avisa cuando Rails ya no necesita el parche.
2. **Regresión:** quitar `formats: :html` del parche; para la guardia,
   conservar la versión anterior que espera `NoMethodError`.
3. **Cobertura:** la prueba anterior cubría sólo la petición sin formato.
4. **Seam:** `in_json_request` es un helper privado de la prueba; el parche
   es productivo.

Las dos pasan en la base porque el parche ya pedía HTML. **RED por mutación**
sobre el árbol del merge: sin `formats: :html`, el caso nuevo da `ERROR
ActionView::MissingTemplate … formats: [:json]`; la guardia anterior en el
Rails nuevo falla con «NoMethodError expected but nothing was raised», que es
por qué upstream la cambió. Con el árbol del merge: 3 pruebas, 0 fallos.

### 10c. Client-Ip en SaaS (upstream, `ef2ebd72b`) — excepción RED explícita

Caso de `saas/test/lib/true_client_ip_test.rb`: `True-Client-IP decides the
remote IP over a client-sent Client-Ip header`.

1. **Contrato:** con True-Client-IP presente, un Client-Ip que manda el
   cliente no cambia la IP remota ni produce `IpSpoofAttackError`.
2. **Regresión:** quitar `env.delete("HTTP_CLIENT_IP")`.
3. **Cobertura:** la prueba previa cubría sólo `Forwarded`.
4. **Seam:** `TrackTrueClientIp` es productivo en el engine SaaS.

**Excepción RED.** El mismo impedimento de la sección 8: la variante SaaS
necesita `queenbee-plugin`, que esta máquina no tiene. El fork de Handy corre
sin SaaS. Validación alternativa: el CI SaaS de upstream.

## Pruebas de sistema inestables (fuera del alcance)

`bin/rails test:system` (un worker) en el merge: 171 pruebas, 1 fallo y 7
errores en `CardStageNavigationTest` (Done desde la cabecera móvil) y
`AiSuggestionSystemTest` (`wait_for_request` vence a los 5 s). Las mismas dos
clases fallan también en una copia de `origin/main` sin el merge, con un
número variable de casos en cada corrida. Con el helper de la base el fallo
sigue, así que no viene del helper nuevo.

## Otra validación

`bin/rubocop`, `script/check_agents_docs`, `bin/bundle-drift check` y
`bin/brakeman` no tienen observaciones.

Después del segundo merge: `bin/rails test` da 3685 pruebas, 0 fallos y
0 errores (5 omitidas); rubocop (1252 archivos), `check_agents_docs`,
`bundle-drift check` y brakeman siguen sin observaciones.

Después del rebase sobre `379de6f89`: `bin/rails test` da 3737 pruebas,
0 fallos y 0 errores (5 omitidas); `filter_dropdown_test.rb` y
`subscription_usages_test.rb` pasan (7 pruebas); rubocop (1266 archivos),
`bundle-drift check` y `check_agents_docs` sin observaciones.
