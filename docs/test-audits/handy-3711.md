# Barra flotante de la tarjeta: arriba, Done y etapa Android (Handy 3711)

## Autoría antes del cambio

- **Contrato:** en la barra flotante de la página de una tarjeta:
  1. el botón de la derecha lleva al inicio de la página (la tarjeta ya abre
     en su último mensaje);
  2. Done lleva el mismo arco de texto que las etapas: «Done» en una tarjeta
     abierta, «Undo Done» en una cerrada;
  3. una etapa cuyo nombre dice Android (Handy Sales: «ANDROID · LISTO PARA
     RELEASE») sólo se ofrece como siguiente a una tarjeta con la etiqueta
     `android`; otra tarjeta recibe la etapa que sigue.
  Dueños: `CardDockHelper`, `cards/container/_dock.html.erb` y
  `card_dock_controller.js`. Fronteras: HTML de la página y navegador real.
- **Regresión:** volver a `scrollToLastComment` o a la flecha hacia abajo;
  quitar el arco de Done; ofrecer siempre la columna de la derecha (la tarjeta
  sin la etiqueta vuelve a ver Android) o saltar la etapa también con la
  etiqueta (la tarjeta con cambios de Android ya no la ve).
- **Cobertura:** se amplía `test/integration/card_dock_test.rb`: el caso del
  borde derecho cambia su acción esperada y se agregan «Done is labelled like
  the stage moves» y «the next stage skips an Android stage unless the card is
  tagged android». Ningún caso anterior miraba el arco de Done ni el nombre de
  la etapa siguiente. En `test/system/card_dock_test.rb` el caso que iba al
  último comentario pasa a «the dock goes to the top of the page and back to
  the board»: el desplazamiento sólo se ve en un navegador.
- **Seam:** botones, enlaces y etiquetas productivos (`toggle_tag_with`). No
  se agrega una API para pruebas.

## Pruebas retiradas

Dos casos de `test/system/card_dock_test.rb`:

- «the dock goes to the start of the last comment and back to the board»;
- «the dock goes to the bottom of the page when the card has no comment».

| Campo | Evidencia |
|---|---|
| Identidad y dueño | `fizzy-custom`, `card_dock_controller.js#scrollToLastComment` (retirado) y el botón del borde derecho de `_dock.html.erb`. Contrato: ese botón lleva al inicio del último comentario visible, o al final de la página sin comentarios. |
| Fallo detectable | Un salto que acaba al final de la página y no al inicio del último comentario; un salto que toma un comentario de código resaltado (clase `comment` de Prism) por el último comentario; un salto que no baja sin comentarios. Sólo para el clic del botón, después de que el código se resaltó. |
| Consumidores | `scrollToLastComment` sólo lo llamaba el botón (`rg scrollToLastComment app test` sin resultados tras el cambio). `lastVisibleComment` y `scrollToComment` (`app/javascript/helpers/comment_helpers.js`) siguen en uso por `latest_message_controller.js`; no cambian. |
| Cobertura restante | El contrato dejó de existir: la tarjeta pide que el botón vaya al inicio, cubierto por «the dock goes to the top of the page and back to the board» (también conserva la vuelta al tablero). `test/system/card_latest_message_test.rb` sigue cubriendo la apertura en el último mensaje con los mismos helpers. |
| Historia | `814e9270feb9687a4e452b4a4d47f4e69ab45d47` (2026-10-03, Handy #627, «la flecha abajo lleva al inicio del último comentario»), ficha `docs/test-audits/handy-627.md`. Su RED 3 encontró que `.comments .comment` tomaba el comentario de código. |
| Riesgo | Se pierde la defensa del selector contra el comentario de código **en un desplazamiento posterior al resaltado**. Ya no hay ningún desplazamiento así: el único consumidor restante desplaza al abrir la tarjeta. Comprobado en una copia aislada de la base con la prueba de apertura y un caso extra con código resaltado al final del último mensaje: con el selector `.comments .comment` fallan 5 de las 6 pruebas de apertura existentes (atrapa también el formulario nuevo), y con `.comments > turbo-frame .comment` (sólo confunde el código) los 7 casos pasan, porque la apertura ocurre antes del resaltado. Ese caso extra no detectaba nada propio y no se conservó. Si un cambio futuro vuelve a desplazar después del resaltado, necesita su propia prueba. |
| Validación | Antes: los dos casos pasaban en la base. Después: `SAAS=false BUNDLE_GEMFILE=Gemfile bin/rails test test/integration/card_dock_test.rb test/system/card_dock_test.rb test/system/card_title_bar_test.rb test/system/card_stage_navigation_test.rb test/system/card_latest_message_test.rb` en verde; suite `bin/rails test` en verde (3398 tests). |
| Decisión | Sustituir por la prueba del salto al inicio; retirar los dos casos. |

## RED histórico y GREEN

Base sin el cambio: `ef8d535bf97008288f96da83fd20ca0748da8701`
(`origin/main` de `fizzy-custom`). Se exportó con `git archive HEAD` a un
directorio temporal del scratchpad de la sesión y se copiaron sólo las dos
pruebas finales. No se usó otro worktree ni el source checkout. Ruby 4.0.10
(mise), `RAILS_ENV=test bin/rails db:create db:schema:load` y después:

```sh
SAAS=false BUNDLE_GEMFILE=Gemfile bin/rails test test/integration/card_dock_test.rb test/system/card_dock_test.rb
```

RED (exit 1, 22 tests, 3 failures, 1 error), cada uno por su contrato:

- `the next stage skips an Android stage…`: `Expected at least 1 element
  matching ".card-dock__stage--next form[action=…column_id=<PUBLISHING>…]",
  found 0` (la base ofrece Android).
- `Done is labelled like the stage moves`: `".card-dock__done
  .card-dock__arc-text", found 0`.
- `…goes to the top at the far right`: `button[data-action="card-dock#scrollToTop"]`,
  found 0.
- `the dock goes to the top of the page…` (sistema): `Unable to find link or
  button "Go to the top"`.

GREEN con el cambio, en `fizzy-custom/` del worktree:

```sh
SAAS=false BUNDLE_GEMFILE=Gemfile bin/rails test test/integration/card_dock_test.rb test/system/card_dock_test.rb test/system/card_title_bar_test.rb test/system/card_stage_navigation_test.rb
```

28 tests, 0 failures. En una primera corrida
`CardStageNavigationTest#test_Done_from_the_mobile_header_offers_Continue…`
falló una vez esperando el refresco de Cable («Done card refreshed»); pasó en
la corrida siguiente sin cambios. Esa prueba usa el Done de la cabecera móvil,
que este cambio no toca.

## Sin prueba automática

El espacio bajo Post (`#main:has(.card-dock) .comment--new`) y el estilo
delineado de Done son sólo CSS. Su evidencia son las capturas antes/después
de la tarjeta.

## No verificado

La etiqueta `android` también la recibe una tarjeta «impacto sin APK», que
Dédalo manda a PUBLISHING. Para esa tarjeta la barra sugiere Android; la
persona puede elegir otra etapa en el selector.
