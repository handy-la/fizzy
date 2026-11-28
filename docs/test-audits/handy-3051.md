# Sincronización de Basecamp: Handy 3051

Base del fork: `3973970bc2ed6d9f9870b39ba2b83fe243c66162`.
Upstream: `071062ca9193c416ec07a3225a7c5bae8da0db64`, 13 commits. Upstream no
avanzó entre la apertura de la tarjeta y la revisión (segundo fetch, mismo
sha). Merge con segundo padre (`14ae225f6`); sin cherry-pick.

## Resolución de conflictos y personalizaciones

Git unió todo sin conflictos. `bin/bundle-drift check`: los dos lockfiles
coinciden. El merge no cambia de lado del fork ningún archivo de una
personalización de `CLAUDE.md`. El código de producción de las pruebas de
abajo entra tal como lo escribió upstream. Ninguna prueba se adaptó.

La caja de Handy corre el modo OSS de producción. Ahí el nivel abierto de
metadatos sólo se activa con `OAUTH_CIMD_OPEN_REGISTRATION=true`
(`config/environments/production.rb`), que la caja no fija. `db67ede93` lo
activa sólo en el despliegue SaaS de Basecamp.

## Pruebas importadas de upstream

Entran sin cambios y sin un seam productivo nuevo, salvo
`Oauth::ClientMetadata::FetchLease`, que es código de producción de upstream
(más abajo). Las cuatro respuestas van por contrato. Cada bloque nombra sus
casos.

### Búsquedas y texto fuera de los logs (b5033ef0e, #3337)

`test/integration/content_parameter_logging_test.rb`, nueve casos: «search_cards'
words…», «a q nested in another parameter…», «a q nested as a list…», «what's
typed after #…», «list_cards' terms…», «a saved filter's terms are kept out of
its SQL», «the text the MCP server's writes send…», «a comment's text is kept
out of the search index's statements…» y «every field the MCP server sends
text in is filtered…».

1. **Contrato:** la línea `Started`, los parámetros y el SQL del log no llevan
   las palabras de búsqueda ni el texto que escriben las personas. Una clave
   que sólo contiene una `q` sigue visible. Dueños: `config.filter_parameters`
   en `config/application.rb` y `TABLES` en
   `lib/rails_ext/active_record_sql_redaction.rb` (`filters`, `search_records`
   y sus sufijos de shard o FTS). Frontera: el log real de una petición de
   integración.
2. **Regresión:** quitar un patrón de `filter_parameters` o una tabla de
   `TABLES`. El texto vuelve a aparecer en el log.
3. **Cobertura previa:** `active_record_sql_redaction_test.rb` sólo cubría las
   tablas de credenciales. Ninguna prueba miraba los parámetros de contenido.
4. **Seam:** ninguno.

`test/lib/rails_ext/active_record_sql_redaction_test.rb` cambia un caso
existente: su literal de control ya no es un correo de `identities`, sino un
estado de `cards`. Upstream filtra ahora `email_address`. El contrato del caso
no cambia: un literal de una tabla no listada sigue en el log.

### Token de cambio de correo fuera de los argumentos del job (71db50e30, #3341)

`test/models/user/email_address_changeable_test.rb`: «send_email_address_change_confirmation
keeps the token out of the job log» y «…binds the token to the address the
change was requested from».

1. **Contrato:** el job del correo de confirmación recibe `user:`, `from:` y
   `to:`. El token se genera al enviar y no queda en los argumentos del job ni
   en su log. El token sólo vale para la dirección desde la que se pidió el
   cambio. Dueños: `User::EmailAddressChangeable` y
   `UserMailer#email_change_confirmation`.
2. **Regresión:** volver a encolar `token:` como argumento, o generar el token
   sin la dirección de origen.
3. **Cobertura previa:** los otros cuatro casos del archivo comprueban el
   cambio de correo, no el log del job.
4. **Seam:** ninguno. `test/mailers/previews/user_mailer_preview.rb` sólo se
   adapta a la firma nueva.

### Pantalla de consentimiento sin form-action (2974b0964, #3344)

`test/integration/oauth_flow_test.rb`: «consent screen sets no form-action, so
the redirect may hop on anywhere», «consent answers set no form-action» y
«pages outside consent keep the app-wide form-action».
`test/integration/oauth_dcr_redirects_test.rb`, «an app-scheme client gets its
code at its app redirect»: la aserción `cursor:` pasa a `assert_no_match(/form-action/)`.

1. **Contrato:** la CSP de la pantalla de consentimiento y la de su respuesta
   no tienen `form-action`. Las demás páginas conservan la directiva global.
   Dueños: `Oauth::AuthorizationsController` y
   `app/views/oauth/authorizations/new.html.erb`.
2. **Regresión:** volver a escribir `form-action` en el consentimiento, o
   quitarlo de toda la aplicación.
3. **Cobertura previa:** los casos retirados (más abajo) comprobaban lo
   contrario.
4. **Seam:** ninguno.

### Perplexity y Muse como apps reconocidas (aaedaa316 #3334, 75aab757a #3342)

`oauth_client_metadata_documents_test.rb`: «Perplexity connects with its
published document and callback» y «Muse connects…, as a recognized app».
`client_metadata/url_test.rb`: «recognizes only the exact allowlisted hosts»
(se amplía con `www.perplexity.ai` y `platform.muse.ai`). Los fixtures son
`test/fixtures/files/oauth/{perplexity,muse}_client_metadata.json`.

1. **Contrato:** un documento publicado en esos hosts exactos se reconoce. Un
   subdominio, el dominio padre o un host parecido no se reconocen.
2. **Regresión:** quitar el host de `cimd_allowed_hosts`, o comparar por sufijo.
3. **Cobertura previa:** los mismos casos ya existían para Claude y ChatGPT,
   pero no para estos hosts.
4. **Seam:** ninguno.

### Nivel abierto de Client ID Metadata Documents (0ecbccecd, #3335)

Casos nuevos:

- en `oauth_client_metadata_documents_test.rb`, desde «while open registration
  is off…» hasta «a blocked domain is an unknown client…» (once casos);
- en `client_metadata/resolver_test.rb`, desde «while open registration is
  off, never fetches…» hasta «the lease is held for the fetch and released
  before the client is persisted»;
- en `client_metadata/url_test.rb`, los tres casos de `registrable_domain`;
- en `client_test.rb`, los tres casos de `cleanup` y `destroy_if_still_unused`;
- en `availability_test.rb`, «open registration of metadata documents is
  fail-closed, and subordinate to them»;
- en `audit_test.rb`, «each sweep is a named cleanup step», que agrega el paso
  `idle_open_tier_clients`;
- `client_metadata/fetch_lease_test.rb` completo (13 casos), con
  `test/test_helpers/fetch_lease_test_helper.rb`.

Los helpers `oauth_audit_test_helper.rb` y `oauth_availability_test_helper.rb`
sólo agregan las opciones nuevas.

1. **Contrato:** con el registro abierto apagado, un host fuera de la lista no
   se descarga y se trata como cliente desconocido, también si ya existía.
   Encendido, cualquier host https con un documento válido pide consentimiento
   con un aviso. Se aplican estos límites: un presupuesto de descargas por
   dominio registrable (`public_suffix`, con sufijos privados), un tope de apps
   abiertas por persona, una lista de dominios bloqueados, la limpieza de
   clientes sin uso después de un día y un lease de descargas concurrentes
   (`FetchLease`: no espera, rechaza ante un fallo del backend y libera el
   cupo). La telemetría que falla nunca cambia la respuesta. Dueños:
   `Oauth::ClientMetadata`, `::Resolver`, `::FetchLease`, `Oauth::Client`,
   `Oauth::Availability` y `Oauth::AuthorizationsController`.
2. **Regresión:** descargar un host fuera de la lista con el registro apagado;
   contar el presupuesto por host y no por dominio registrable; omitir el
   tope; no liberar el cupo del lease cuando el bloque lanza un error; borrar
   un cliente que tiene un grant vigente.
3. **Cobertura previa:** ninguna. La base sólo tenía el nivel de lista
   («a host that isn't allowlisted is an unknown client…», sustituido abajo).
4. **Seam:** `FetchLease` es código de producción. Lo usa `Resolver` en cada
   descarga del nivel abierto y lo activa `config.x.oauth.cimd_fetch_lease`.
   `config/environments/test.rb` lo apaga porque los workers paralelos se
   disputarían sus cupos. Sus pruebas lo encienden con
   `fetch_lease_test_helper.rb`. No tiene consumidores sólo de prueba.

### RED histórico

Exportación de la base con `git archive 3973970bc` al scratchpad de la sesión
(no es otro worktree ni el checkout fuente). Se copiaron sin cambios, desde
el merge, los archivos de `test/` que el merge agrega o modifica. Cada archivo
se corrió por separado:

```
bin/rails test <archivo>
```

Resultados (entorno de «Validación»):

- `content_parameter_logging_test.rb`: salida 1, 9 de 9 fallan por contrato.
  Por ejemplo, `Expected: "[FILTERED]"`, o `Started GET "…/search?search[q]=allotment"`
  con la palabra visible.
- `email_address_changeable_test.rb`: salida 1. «keeps the token out of the job
  log» falla por contrato: el log muestra `token: "eyJ…"` en los argumentos
  de `MailDeliveryJob`. «binds the token…» ya pasaba en la base, así que no
  tiene RED: la base ya ligaba el token a la dirección.
- `oauth_flow_test.rb`: salida 1, 2 fallos por contrato: `Expected ["'self'",
  "https://app.example.com"] to be nil`. «pages outside consent…» pasa en
  la base: la directiva global ya existía.
- `oauth_dcr_redirects_test.rb`: salida 1, 1 fallo por contrato (la CSP tiene
  `form-action`).
- `oauth_client_metadata_documents_test.rb`: salida 1, 8 fallos por contrato
  (400 donde se espera consentimiento o redirección, y un cliente desconocido
  que la base resuelve). También hay 2 errores `NameError`
  (`GRANT_CAP`, `FetchLease`).
- `client_metadata/url_test.rb`: salida 1. Un fallo por contrato («recognizes
  only the exact allowlisted hosts», `Expected false to be truthy`) y 3
  errores `NoMethodError` (`registrable_domain`).
- `client_test.rb`: salida 1. Un fallo por contrato (la base no borra el
  cliente sin uso) y un `NoMethodError` (`idle_metadata_documents`).
- `audit_test.rb`: salida 1. Un fallo por contrato (falta el paso
  `idle_open_tier_clients`).
- `active_record_sql_redaction_test.rb`: salida 0. Es el caso adaptado; su
  contrato no cambia, así que no hay RED que buscar.

### Excepción RED: casos que fallan por constante o método ausente

**Impedimento.** `resolver_test.rb` (42 errores) y `fetch_lease_test.rb`
(13 errores) fallan en la base con `NameError: uninitialized constant
Oauth::ClientMetadata::FetchLease`. Los 2 errores de
`oauth_client_metadata_documents_test.rb`, los 3 de `url_test.rb`, el de
`client_test.rb` y el de `availability_test.rb` (`cimd_open_registration_enabled?`)
fallan porque falta la API. Un error de carga no es RED. La base no tiene el
nivel abierto, así que no existe un RED histórico por contrato para estos
casos.

**Evidencia del contrato.** El RED por contrato de sus vecinos del mismo
commit (8 fallos en `oauth_client_metadata_documents_test.rb`, uno en
`client_test.rb` y otro en `audit_test.rb`) prueba que el comportamiento
observable no existía en la base. Los 13 casos de `FetchLease` comprueban
sobre el merge la admisión, el rechazo sin espera, la liberación con error y
los fallos del backend.

**Riesgo sin probar.** No se forzó una regresión controlada en `FetchLease`.
La caja de Handy no activa el nivel abierto, así que este código no corre ahí.

**Validación alternativa.** Los mismos archivos sobre el merge dan GREEN
(más abajo).

### Excepción RED: pruebas `saas/test/**`

Casos: los dos de `saas/test/integration/structured_log_redaction_test.rb`
(b5033ef0e), los tres de `saas/test/lib/yabeda/oauth_test.rb` (0ecbccecd) y
`saas/test/lib/oauth_cimd_allowed_hosts_test.rb` (aaedaa316, 75aab757a).

**Impedimento.** No se pueden correr, igual que en Handy 1394, 2119 y 2730:
el bundle SaaS necesita el repositorio privado
`basecamp/rails-structured-logging`. `git ls-remote` de ese repositorio
responde `Repository not found`. `oauth_cimd_allowed_hosts_test.rb` tampoco
corre con el bundle OSS: el ERB de `saas/config/deploy.yml` busca la gema
privada `fizzy-saas` (`Gem::MissingSpecError`). Estos archivos sólo se cargan
en modo SaaS, que la caja de Handy (`SAAS=false`) no usa.

**Cuatro respuestas.**

- **`saas/test/lib/oauth_cimd_allowed_hosts_test.rb`**, «production
  recognizes the metadata document hosts the tests do».
  1. Contrato: la lista `OAUTH_CIMD_ALLOWED_HOSTS` del despliegue SaaS de
     producción es igual a la de `config/environments/test.rb` e incluye
     `www.perplexity.ai` y `platform.muse.ai`. Dueño:
     `saas/config/deploy.yml`. Frontera: la configuración que Kamal lee.
  2. Regresión: agregar un host a las pruebas y no a producción, o al revés.
  3. Cobertura previa: ninguna. `url_test.rb` usa sólo la lista de pruebas.
  4. Seam: ninguno.
- **`saas/test/lib/yabeda/oauth_test.rb`**: «metadata document fetches and
  the clients they create, by outcome and tier», «metadata document refusals,
  by reason and tier, never by domain» y «fetch lease admissions, and the
  backend failures that refuse».
  1. Contrato: `saas/lib/yabeda/oauth.rb` cuenta las descargas por `outcome`,
     los clientes creados por `tier`, los rechazos por `reason` y `tier`, y
     las admisiones y los fallos del lease. Ninguna etiqueta lleva la URL ni
     el dominio. Productor OSS: los eventos `cimd_*.oauth` de
     `Oauth::ClientMetadata::Resolver` y `::FetchLease`. Consumidor: los
     suscriptores de Yabeda. Frontera: `ActiveSupport::Notifications`.
  2. Regresión: dejar de emitir un evento, cambiar su `outcome` o `tier`, o
     etiquetar un contador con el dominio.
  3. Cobertura previa: los casos anteriores del archivo sólo cubren tokens
     y grants.
  4. Seam: ninguno. Los eventos son código de producción de upstream.
- **`saas/test/integration/structured_log_redaction_test.rb`**: «a search's
  words are filtered from the structured request line's URL, query and
  referrer» y «Sentry reports a search's Referer without its words».
  1. Contrato: la línea estructurada SaaS y el Referer que recibe Sentry
     llevan `q=[FILTERED]`. Dueños:
     `Fizzy::Saas::SentrySqlRedaction#filter_query_of` y la gema privada
     `RailsStructuredLogging::QueryFilter`, con
     `Rails.application.config.filter_parameters`.
  2. Regresión: quitar el patrón de `q` de `filter_parameters`, o no pasar
     el Referer por `filter_query_of`.
  3. Cobertura previa: la línea estructurada ya filtraba credenciales, pero
     no las palabras de búsqueda.
  4. Seam: ninguno.

**Validación alternativa.** `docs/test-audits/handy-3051-saas-probe_test.rb`
corre con el bundle OSS y no forma parte de la suite:

```
SAAS=false BUNDLE_GEMFILE=Gemfile bin/rails test docs/test-audits/handy-3051-saas-probe_test.rb
```

- Hosts: es la misma prueba, con las mismas aserciones. Sólo cambia la
  búsqueda de `fizzy-saas`, que devuelve `saas/` (el ERB la usa sólo para
  `secrets_path`).
- Yabeda: los mismos tres casos y los mismos escenarios. El probe lee las
  etiquetas que cada suscriptor toma del payload directamente de
  `saas/lib/yabeda/oauth.rb` y las aplica a los eventos capturados. La
  prueba de upstream corre en MySQL (`NamedLocks`). Con SQLite el backend
  del lease es `FileSlots`, así que el probe hace fallar los dos.

Resultados (entorno de «Validación»):

- Sobre el merge: salida 0, 4 casos, 17 aserciones, 0 fallos.
- RED del caso de hosts sobre la base exportada: salida 1, `Expected
  ["mcp.claude.ai", "claude.ai", "claude.com", "chatgpt.com"] to include
  "www.perplexity.ai"`.
- Sensibilidad de Yabeda: una copia del merge cuyo contador de rechazos
  también etiqueta `domain:` da salida 1 en «refusals…»
  (`+[{reason: "blocked_domain", tier: "open", domain: ""}]`).
  Los casos de Yabeda no tienen RED en la base: allí falta `FetchLease`, y un
  `NameError` no es RED.
- Redacción estructurada: el filtro que reciben `QueryFilter` y
  `filter_query_of` es `config.filter_parameters`. Su patrón de `q` se
  comprueba con el bundle OSS en `content_parameter_logging_test.rb` («a q
  nested in another parameter…», «a q nested as a list…»), que tiene RED en
  la base (más arriba).

**Riesgo sin probar.** No se prueban `RailsStructuredLogging::QueryFilter`,
el formato de la línea estructurada, el Referer de Sentry ni el adaptador
real de Yabeda. Todo eso es SaaS y no corre en la caja de Handy.

## Pruebas retiradas

Upstream retira o sustituye seis casos. Ninguno es una personalización de Handy
(`git log -S` en la base: los seis vienen de los commits de upstream
`14bce347d` y `3a05f1e77`, ambos ancestros de `071062ca9`).

- **`oauth_flow_test.rb`**: «consent screen lets the form redirect to the
  validated loopback origin», «…validated https origin», «…allows only the
  http scheme for an IPv6 loopback…» y «an unvalidated redirect_uri adds nothing
  to form-action».
  - Identidad y dueño: `Oauth::AuthorizationsController`, la CSP del
    consentimiento.
  - Detectaban un `form-action` sin el origen validado del callback.
  - Cobertura restante: no hace falta. El contrato dejó de existir: #3344 quita
    `form-action` del consentimiento, porque la redirección después de
    Authorize puede pasar por otros hosts. Lo sustituyen «consent screen sets
    no form-action…», «consent answers set no form-action» y «pages outside
    consent keep the app-wide form-action», que tienen RED en la base.
  - Riesgo: el consentimiento ya no limita a dónde envía el formulario.
    `CLAUDE.md` deja la seguridad del fork a upstream. La caja de Handy no está
    expuesta a internet.
  - Decisión: retirar, como upstream.
- **`oauth_client_metadata_documents_test.rb`**, «a host that isn't
  allowlisted is an unknown client, and never fetched», y
  **`client_metadata/resolver_test.rb`**, «never fetches from a host that isn't
  allowlisted»: el contrato pasa a depender de la opción del registro abierto.
  - Los sustituyen «while open registration is off, a host that isn't
    allowlisted is an unknown client, and never fetched» y «while open
    registration is off, never fetches from a host that isn't allowlisted»:
    el mismo caso, con la opción apagada, que es la opción por omisión de la
    producción OSS.
  - Decisión: sustituir, como upstream.

## Validación

Entorno: variables de RVM y Bundler retiradas, `SAAS=false`,
`BUNDLE_GEMFILE=Gemfile`, Ruby 4.0.10 de mise delante en el `PATH`, SQLite,
bases recreadas con `db:drop db:create db:schema:load`, `PARALLEL_WORKERS=1`.

- Los 12 archivos del RED sobre el merge, en una sola ejecución: salida 0,
  351 casos, 2716 aserciones, 0 fallos.
- Suite OSS completa: job `fizzy-custom-test` de Dédalo sobre el merge
  `14ae225f6`, ejecución `01a22049-6e65-7f6b-870e-546c2dbaa201`: PASS.
- `bin/bundle-drift check`: salida 0.
