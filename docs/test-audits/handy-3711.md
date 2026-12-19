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

- «the dock goes to the start of the last comment and back to the board» y
  «the dock goes to the bottom of the page when the card has no comment»
  (`test/system/card_dock_test.rb`, Handy 627). Su contrato era el salto al
  último comentario del botón de la derecha, que esta tarjeta reemplaza por el
  salto al inicio. El contrato dejó de existir en la barra. Los helpers
  `lastVisibleComment` y `scrollToComment` siguen en uso por
  `latest_message_controller.js` (apertura en el último mensaje), que no cambia
  y conserva su propia cobertura. La vuelta al tablero que también comprobaba
  el primer caso se conserva en la prueba nueva.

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
