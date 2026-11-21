# Sincronización de Basecamp: Handy 2730

Base del fork: `8349bdfdfeb9915495f02855cab0a9ac49021061`.
Upstream: `67305bee55469942a91ffd6c662186ad977dbcb0`, 16 commits. Upstream no
avanzó entre la apertura de la tarjeta y el fetch. Merge con segundo padre
(`e542a8f96`); sin cherry-pick.

## Resolución de conflictos y personalizaciones

Sólo `Gemfile.lock` tuvo conflicto: se conservan `faraday`, `faraday-multipart`,
`faraday-net_http` y `faraday-retry` (dependencias de `ruby_llm`, Handy) y se
agrega la plataforma `ruby` de `ffi` que trae upstream. `bundle lock` con Ruby
4.0.10 no cambia el archivo. Git unió solo el resto; ningún archivo de una
personalización de `CLAUDE.md` cambió de lado del fork.

## Prueba adaptada: TLS del almacenamiento SaaS

El merge sube aws-sdk-s3 a 1.242.0 y aws-sdk-core de 3.257.0 a 3.270.0. Desde
esa versión los clientes de AWS usan el modo de reintentos `standard` por
defecto (CHANGELOG de aws-sdk-core). Ese modo ignora `retry_limit` y usa
`max_attempts` (3 por defecto).

`test/lib/saas_storage_tls_test.rb` fijaba `"retry_limit" => 0` para hacer un
solo intento. Con el modo nuevo el cliente reintenta. El servidor TLS de la
prueba termina su hilo después del primer rechazo del handshake, el segundo
intento queda en la cola de `listen` sin `accept` y falla con
`Net::OpenTimeout` en lugar de `certificate verify failed`.

Cambio: en `with_tls_storage`, `"retry_limit" => 0` pasa a `"max_attempts" => 1`,
el mismo contrato (un intento) en el modo `standard`. Ni
`saas/config/storage.yml` ni `config/storage.yml` configuran reintentos:
producción no depende de esta opción.

Cuatro respuestas:

1. **Contrato:** sin cambio respecto a Handy 964 (`handy-964.md`, commits
   `0db554164` y `458ac0fea`): `purestorage` rechaza un certificado no
   confiable o de otro host antes de enviar una petición firmada. Dueño:
   `saas/config/storage.yml` y `ActiveStorage::Service::S3WithDirectEndpointsService`.
   Frontera: un servidor TLS real en `127.0.0.1`.
2. **Regresión:** si el cliente deja de verificar el par o el host, el servidor
   recibe la petición y `requests.empty?` falla; si el error deja de ser de
   certificado, falla el `assert_match`. El cambio sólo quita los reintentos
   que ocultaban ese error detrás de un timeout.
3. **Cobertura:** ninguna otra prueba abre un handshake TLS real contra el
   almacenamiento. Se modifica el caso existente; no se agrega uno.
4. **Seam:** ninguno. `max_attempts` es una opción pública del cliente de AWS.

Evidencia (entorno de «Validación»; `bin/rails test test/lib/saas_storage_tls_test.rb`):

- **Base con Ruby 4.0.10:** exportación de `8349bdfdf` (gemas anteriores) con
  `.ruby-version` en 4.0.10: 7 casos, 0 fallos. Ruby no es la causa.
- **RED:** merge `e542a8f96`, prueba sin cambio: 2 fallos,
  `Expected /certificate verify failed/ to match "Net::OpenTimeout"` en
  «untrusted storage certificate fails before any signed HTTP request» y
  «trusted certificate for another hostname fails before any signed HTTP
  request». El job `fizzy-custom-test` de Dédalo dio lo mismo para ese sha
  (ejecución `01a1fc3a-4388-7b26-a638-86ab09c21a1b`, 3303 casos, 2 fallos).
- **GREEN:** el mismo merge con `max_attempts => 1`: 7 casos, 50 aserciones,
  0 fallos.

## Pruebas importadas de upstream

Upstream agrega o cambia tres archivos bajo `test/` y `saas/test/`
(`git diff --name-status HEAD^1 HEAD -- test saas/test` en el merge). Entran
sin cambios y sin seam productivo nuevo.

**`test/integration/oauth_flow_test.rb`**, dueño `Oauth::ClientsController#validated_scopes` (be11c24c7, #3319):

- «DCR naming no scope registers read and write, and the consent screen offers
  both». Contrato: un registro dinámico sin scope, con `""`, con
  `offline_access` o con `[]` registra `read write`, como un documento de
  metadatos de cliente, y la pantalla de consentimiento ofrece las dos
  opciones. Regresión detectable: volver a `Oauth.canonical_scope` sin el caso
  vacío (registra sólo `read`). Cobertura previa: «DCR registering write also
  registers read, which write implies» sólo cubre un scope explícito (`write`). Seam: ninguno; usa
  `Oauth::ClientMetadata::Document::DEFAULT_SCOPES`, constante productiva.
- «DCR naming only scopes Fizzy doesn't issue still registers read alone».
  Contrato: scopes desconocidos no amplían a escritura. Regresión detectable:
  tratar «sin scopes reconocidos» como «sin scope» y registrar `read write`.
  Cobertura previa: ninguna para scopes desconocidos. Seam: ninguno.

**`test/system/oauth_consent_test.rb`**, dueño `app/views/oauth/authorizations/new.html.erb` (f35c972bf, #3321):

- «authorizing after signing in mid-flow redirects the browser to the client».
  Contrato: después de iniciar sesión con código a mitad del flujo, Authorize
  lleva el navegador al callback del cliente. Regresión detectable: quitar
  `turbo_page_requires_reload`; Turbo conserva la CSP de la página de ingreso
  (`form-action 'self'`) y el navegador no sigue la redirección. Cobertura
  previa: «authorizing redirects the browser to a loopback client» entra con
  `sign_in_as` antes de visitar, sin el ingreso por Turbo.
  Seam: ninguno. Pasa por el ingreso con código del fork (Handy 926/928).

**`saas/test/integration/client_geo_logging_test.rb`** (cinco casos), dueño
`saas/lib/fizzy/saas/client_geo_logging.rb` (90601196e, #3324). Contrato:
el log estructurado SaaS incluye `client.geo` desde las cabeceras de
Cloudflare; sin cabeceras no hay geo; una coordenada ausente, no numérica,
infinita o fuera de rango se omite sin perder la petición. Regresión
detectable: quitar el `include` del engine o el control de rango. Cobertura
previa: ninguna. Seam: ninguno. Sólo se carga en modo SaaS, que la caja de
Handy no usa.

### RED histórico

Exportación de la base con `git archive 8349bdfdf` en el scratchpad de la
sesión (no es otro worktree ni el checkout fuente), con `.ruby-version` en
4.0.10 y los dos archivos OSS copiados sin cambios desde el merge:

```
bin/rails test test/integration/oauth_flow_test.rb test/system/oauth_consent_test.rb
```

Salida 1: 117 casos, 2 fallos, 0 errores.

- RED por contrato: «DCR naming no scope…» falla con `registered with {}.
  Expected: "read write" Actual: "read"`; «authorizing after signing in
  mid-flow…» se queda en `/oauth/authorization/new?…` en lugar del callback.
- Sin RED (regresión): «DCR naming only scopes Fizzy doesn't issue…» ya pasaba
  en la base, que también registraba `read`.

El mismo comando sobre el merge: salida 0, 117 casos, 708 aserciones.

### Excepción RED: `client_geo_logging_test.rb`

**Impedimento.** `saas/test/**` no se puede ejecutar: el bundle SaaS necesita
el repositorio privado `basecamp/rails-structured-logging` (Handy 1394, igual
que en Handy 2119). Comprobado el 2026-11-20:
`git ls-remote https://github.com/basecamp/rails-structured-logging` responde
`Repository not found`. En la base el módulo no existe, así que tampoco hay
un RED histórico posible (un `LoadError` no es RED).

**Contrato aún comprobable.** El cálculo de `client.geo` no depende de la gema
privada. Sólo dependen de ella `logger.struct` y la línea JSON del log.
`handy-2730-geo-probe.rb`, junto a esta ficha, carga el módulo real en un
controlador mínimo del bundle OSS. Reemplaza `logger` por un objeto que guarda
lo que recibe `struct`. Después ejecuta los cinco casos de la prueba con los
mismos encabezados y los mismos valores esperados. Pasa el resultado por
`JSON.generate`/`JSON.parse`, como hace la línea de log.

```
SAAS=false BUNDLE_GEMFILE=Gemfile RAILS_ENV=test \
  bin/rails runner docs/test-audits/handy-2730-geo-probe.rb saas/lib/fizzy/saas/client_geo_logging.rb
```

Mismo entorno de «Validación». Resultados:

- **Módulo del merge:** salida 0, 5 casos, 0 fallos.
- **Sensibilidad:** una copia del módulo sin el control de rango (`if latitude
  && longitude`): salida 1, falla «leaves out overflow or out of range» con
  `JSON::GeneratorError: Infinity not allowed in JSON`. Es el defecto que el
  control de rango evita.

**Riesgo sin probar.** El arnés no prueba el `include` en
`ActionController::Base` desde el initializer del engine. Tampoco prueba que
`geo` quede junto a `client.ip` en la misma línea de log, ni el formato real
de `rails_structured_logging`. Esas tres cosas son SaaS y no corren en la caja
de Handy, que usa `SAAS=false`.

## Pruebas retiradas

Ninguna. El merge no quita casos (`git diff HEAD^1 HEAD -- test saas/test` no
tiene líneas `test "…"` quitadas).

## Validación

Entorno: variables de RVM y Bundler retiradas, `SAAS=false`,
`BUNDLE_GEMFILE=Gemfile`, Ruby 4.0.10 de mise **delante** de `/usr/bin` en el
`PATH` (`mise exec` lo dejaba detrás y `bin/rails` tomaba Ruby 3.4 del
sistema, como en Handy 2119), SQLite, bases recreadas, `PARALLEL_WORKERS=1`.

- OAuth (`oauth_flow_test.rb`, `oauth_consent_test.rb`): salida 0, 117 casos.
- `saas_storage_tls_test.rb` con el ajuste: salida 0, 7 casos.
- Suite OSS completa: job `fizzy-custom-test` de Dédalo sobre el commit final.
- Pruebas de sistema OSS (`bin/rails test:system`, sobre el merge): 162 casos,
  0 fallos, 1 error `SQLite3::BusyException` en `board_scroll_test.rb`, causado
  por otra prueba lanzada a la vez sobre la misma base SQLite. El archivo solo:
  salida 0, 4 casos. El ajuste TLS no toca pruebas de sistema.
