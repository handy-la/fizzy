# Fizzy Custom 4128: sincronización con basecamp/fizzy 1fa2f51d4

El merge `5631662afd5ab089fb708152dd984920d82ebddd` trae 6 commits de upstream,
de `bac8c471a` a `1fa2f51d4093bb5a2fc502bf89d4ab900876fa9c`. La tarjeta nombra
los tres primeros; los otros tres llegaron durante el trabajo. La base del fork
es `d5280ead8ae41d3ba3a97ac0e778e3cdc1920d98` (`origin/main`).

Upstream escribió todas las pruebas nuevas. El único conflicto fue
`test/models/filter_test.rb`: dos helpers privados en el mismo lugar. Quedan los
dos, `search_predicates` del fork y `filter_cards` de upstream.

## Comando RED común

Exportación aislada de la base (`git archive origin/main`) con los cuatro
archivos de prueba y `test/test_helpers/oauth_device_redirects_test_helper.rb`
del merge copiados encima. Ruby 4.0.10 de mise, sin variables heredadas de Ruby
o Bundler, base de prueba nueva (`db:create db:schema:load`):

```bash
SAAS=false BUNDLE_GEMFILE=Gemfile PARALLEL_WORKERS=1 bin/rails test \
  test/models/filter_test.rb test/models/oauth/client_test.rb \
  test/integration/oauth_dcr_secret_redirects_test.rb \
  test/system/filter_dropdown_test.rb
# base: exit 1, 119 pruebas, 9 fallos, 1 error
```

## 1. Varias etiquetas filtran con «y» (upstream #3433)

Casos: `cards have every selected tag`, `cards have any selected assignee and
every selected tag` y `summary` en `filter_test.rb`; `selecting several tags
narrows the cards` en `filter_dropdown_test.rb`.

1. **Contrato:** una tarjeta sale sólo si tiene todas las etiquetas elegidas; los
   otros filtros de varios valores siguen aceptando cualquiera. El menú y el
   resumen unen las etiquetas con «and». Dueño: `Filter#cards`,
   `Card::Taggable.tagged_with` y `Filter::Summarized#tag_summary`.
2. **Regresión:** volver a `tagged_with(tags.ids)` o a `to_choice_sentence`.
3. **Cobertura:** las pruebas previas filtraban con una sola etiqueta.
4. **Seam:** ninguno.

**RED:** los dos casos de tarjetas reciben un conjunto distinto del esperado;
`summary` recibe «#mobile or #web»; la prueba de sistema no encuentra el menú
«#mobile and #web» (línea 44).

Cambia el resultado de las URL y de los filtros guardados con varias etiquetas, y
de `tag_ids[]` en la API. El límite de términos del fork (`filter_terms`) y el
filtro `column_ids` se conservan en `Filter#cards`.

## 2. Registro OAuth con secreto (upstream #3436)

Casos: los de `oauth_dcr_secret_redirects_test.rb` y los cuatro de callbacks con
secreto en `client_test.rb`.

1. **Contrato:** un registro dinámico que pide un secreto sólo acepta callbacks
   https a un host remoto (400 `invalid_redirect_uri`). Un cliente público
   conserva loopback y esquemas de aplicación, y uno guardado antes de la regla
   sigue sirviendo. Dueño: `Oauth::ClientsController`,
   `Oauth::Client#secret_holders_redirect_remotely` y
   `Oauth.remote_https_redirect?`.
2. **Regresión:** quitar la validación del controlador o la del modelo.
3. **Cobertura:** las pruebas previas de registro no combinaban un secreto con un
   callback local.
4. **Seam:** ninguno; el helper sólo lista direcciones.

**RED:** la base registra el cliente (`Oauth::Client.count didn't change by 0, but
by 1`) o responde con otro mensaje; el modelo no agrega el error esperado. Los
casos que aceptan callbacks válidos pasan en la base: son controles contra un
rechazo de más.

## 3. Lexxy 1.0.7 (upstream #3432)

Upstream no agrega pruebas. El código Ruby de la gema sólo cambia su versión, así
que `lexxy.sanitization` es el mismo y las listas de
`config/initializers/sanitization.rb` siguen vigentes (Handy 2433). Los eventos
`lexxy:*` que escucha el fork son los mismos. `lexxy.css` del fork define su
propia animación del cursor, que la gema deja de traer. Las pruebas de sistema
del editor (pegado, Mermaid, código, sugerencias, comentarios) son la
validación.

## 4. SaaS (#3407 y `ad2010949`): excepción RED explícita

Casos: los de `saas/test/lib/queenbee_api_token_test.rb`.

1. **Contrato:** fuera de desarrollo y prueba, Fizzy no arranca sin
   `QUEENBEE_API_TOKEN`, ni con `QUEENBEE_API_TOKEN_PREVIOUS` en blanco.
2. **Regresión:** volver a un valor por omisión en el engine.
3. **Cobertura:** las pruebas previas no cubrían el token ausente.
4. **Seam:** `Fizzy::Saas::QueenbeeApiToken` es productivo.

**Excepción RED.** La variante SaaS necesita gemas privadas de Basecamp que esta
máquina no tiene. El fork corre sin SaaS, así que ni este código ni
`saas/Dockerfile` llegan a la caja. Validación alternativa: el CI SaaS de upstream.

## Validación

| Comando sobre el merge | Resultado |
|---|---|
| Job `test` del CI de Dédalo (`bin/rails test`) | Pasa |
| Pruebas de sistema, 32 archivos en dos mitades simultáneas | 179 pruebas: mitad B, 100 sin fallos; mitad A, 79 con 5 errores de `CodeBlockCopyTest` |
| Mitad A sola, misma semilla (24007) | 79 pruebas, 1 fallo de `CardStageNavigationTest` |
| `bin/rubocop` (archivos Ruby cambiados), `bin/brakeman`, `bin/bundle-drift check`, `script/check_agents_docs` | Sin observaciones |

- **`CodeBlockCopyTest`:** los 5 errores son `ECONNREFUSED` hacia chromedriver. La
  clase pasa completa en la mitad A sola, con la misma semilla: el fallo sólo
  aparece con dos procesos de pruebas de sistema que arrancan a la vez.
- **`CardStageNavigationTest`, «Done from the mobile header…»:** ya era
  intermitente (Handy 4100). Falla con el mismo mensaje en la base, 2 de 3
  veces. En el merge falla 3 de 3 veces sola y en la segunda corrida de la
  mitad A, y pasa en la primera.
