# Pruebas importadas de upstream en la sincronización 64df0b6fd

## Alcance

Base del fork: `da2228167702263bb6458cada56d276ecbfa7669`. Upstream:
`64df0b6fdd348923989161c127be383ab020779c`, 9 commits, merge `6fe4b1d75`
con segundo padre. `git diff --name-status 6fe4b1d75^1 6fe4b1d75 -- test
saas/test` da un solo archivo: `A test/integration/oauth_mcp_scope_test.rb`.
Entra sin cambios. Ninguna prueba se retira ni se modifica (el diff no toca
otro archivo de prueba). Ningún seam productivo nuevo es sólo para pruebas.

## `test/integration/oauth_mcp_scope_test.rb` (13 casos)

Dueños: `Oauth.requested_scopes`, `Oauth.mcp_scope?`,
`Oauth.default_mcp_resource` (`app/models/oauth.rb`);
`Oauth::Client#allows_scope?` y `#allows_mcp_scope?`;
`Oauth::AuthorizationsController#set_audience`;
`Oauth::TokensController#set_refresh_scope`; `Oauth::MetadataController`
(`scopes_supported`). Commit de upstream `64df0b6fd` (#3374).

- **Contrato:** un cliente autorregistrado que pide el scope `mcp` sin
  parámetro `resource` recibe un grant con audiencia del único servidor MCP
  configurado, ligado a una cuenta, que ese servidor puede intercambiar.
  `mcp` solo no pide acceso; junto al recurso de la API de Fizzy es
  `invalid_target`; un cliente provisto por el operador no lo puede pedir;
  los metadatos anuncian `mcp` sólo con un recurso MCP; un refresh con `mcp`
  sólo vale para un grant que ya tiene esa audiencia. Frontera: las
  respuestas HTTP de `/oauth/authorization`, `/oauth/token`, el registro y
  los metadatos.
- **Regresión:** quitar la rama `resource_param.nil?` de `set_audience` o la
  resta de `MCP_SCOPE` en `requested_scopes` deja los grants sin audiencia o
  rechaza el scope (es la base, ver RED).
- **Cobertura previa:** las pruebas OAuth existentes del fork cubren la
  audiencia sólo con un `resource` explícito. Sólo «DCR naming only scopes
  Fizzy doesn't issue still registers read alone» (`oauth_flow_test.rb`)
  nombra `mcp`, y sin un recurso MCP configurado: comprueba el registro, no
  la audiencia ni el token.
- **Seam:** ninguno nuevo. La prueba cambia
  `config.x.oauth.mcp_resources` y lo restaura en `teardown`.

La personalización de Handy que choca con OAuth (403 al registrar push con un
token, `docs/test-audits/handy-1712.md`) no se toca: el archivo nuevo no
registra push.

## Evidencia

Ruby 4.0.10 de mise (`PATH=$(mise where ruby)/bin:$PATH`), variables de
Ruby/Bundler borradas, `SAAS=false BUNDLE_GEMFILE=Gemfile PARALLEL_WORKERS=1
RAILS_ENV=test`, bases recreadas con `db:drop db:create db:schema:load`.

- **RED:** `git archive da2228167` en el scratchpad de la sesión (no es otro
  worktree ni el checkout fuente), con el archivo nuevo copiado sin cambios.
  `bin/rails test test/integration/oauth_mcp_scope_test.rb`: salida 1,
  13 casos, 5 fallos, 2 errores. Por contrato, por ejemplo: «a metadata
  document client asking for mcp…» (400 en vez de 2XX); «a dynamically
  registered client may ask for mcp» (`invalid_scope`); «mcp beside Fizzy's
  own API is invalid_target» (sin el error); «mcp is a scope only where one
  MCP resource is configured» (falta `mcp` en `scopes_supported`); «a
  refresh may name mcp…» (400). Los dos errores son `URI::InvalidURIError`
  al leer la redirección que la base no emite. Los 6 casos que pasan en la
  base fijan conducta que la versión nueva conserva (por ejemplo, «without
  mcp, … still gets an identity-wide grant»).
- **GREEN:** en el merge, `bin/rails test test/integration`: salida 0,
  645 casos, 0 fallos.
- **Suite completa:** `dedalo ci run fizzy-custom-test --sha 6fe4b1d75`
  (`01a26868-8a1f-730a-ad81-26f7a339eac8`): pass.
- **Lockfiles:** `bin/bundle-drift check`: `Gemfile.lock and
  Gemfile.saas.lock are in sync`.

## No verificado

El modo SaaS no se ejecuta en esta caja (Handy 1394: falta el repositorio
privado del bundle SaaS). Este merge no trae pruebas SaaS.
