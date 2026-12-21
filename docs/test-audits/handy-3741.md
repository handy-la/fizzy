# Etapa actual en la franja fija de la tarjeta

## Autoría antes de editar pruebas

Base del repo: `43fab0ff85617af55a5894bf313f0f828b788982`.

- **Contrato:** al bajar en el detalle, la franja fija muestra la etapa actual
  de la tarjeta junto al producto y al número: el nombre de la columna, «Maybe?»
  sin columna, «Not now» si está pospuesta y «Done» si está cerrada (una
  tarjeta cerrada conserva `column_id`, pero ya está en Done). La etapa cambia
  con un movimiento remoto y con Done, y queda dentro de la pantalla a 1280 y
  390 píxeles con un producto largo. Dueños: `CardsHelper#card_stage_name`,
  `cards/_container.html.erb` y `card-title-bar.css`. Frontera: DOM visible y
  geometría del navegador; para los cuatro estados, el valor del helper.
- **Regresión:** omitir la etapa, mostrar la columna guardada de una tarjeta
  cerrada o pospuesta en lugar de Done o Not now, dejar la etapa anterior
  después de un refresco remoto, o recortarla fuera de la pantalla.
- **Cobertura:** `CardTitleBarTest` ya comprueba producto, número, título,
  colores y geometría, pero no la etapa. Se amplía `assert_title_bar` con la
  etapa esperada en los tres casos (scroll, refresco remoto con movimiento a
  Review y Done, guardado local). La regla de los cuatro estados se prueba en
  `CardsHelperTest`: el navegador no es necesario para Maybe? y Not now, y la
  prueba de sistema ya cubre la columna y Done.
- **Seam:** ninguno nuevo. `card_stage_name` es un helper de vista con un
  consumidor productivo (`cards/_container.html.erb`).

## Evidencia

Directorio: `fizzy-custom/`. Ruby 4.0.10 de mise. Comando exacto en ambos
estados:

```bash
env -u GEM_HOME -u GEM_PATH -u BUNDLE_PATH -u RUBYOPT -u RUBYLIB \
  PATH=/home/hermes/.local/share/mise/installs/ruby/4.0.10/bin:/usr/local/bin:/usr/bin:/bin \
  SAAS=false BUNDLE_GEMFILE=Gemfile PARALLEL_WORKERS=1 CI_PROGRESS_BAR=false \
  ruby bin/rails test test/system/card_title_bar_test.rb test/helpers/cards_helper_test.rb
```

- **RED:** las pruebas finales sobre la base indicada, antes de editar helper,
  vista y CSS. Salida 1; 5 casos, 29 aserciones, 4 fallos y 1 error. Los
  cuatro casos de `CardTitleBarTest` fallan por el contrato: `expected to find
  css ".card-title-bar__stage" but there were no matches`. El caso de
  `CardsHelperTest` da `NoMethodError` (`card_stage_name` no existe en la
  base): es la ausencia del helper, no un RED de la regla de estados; esa regla
  se demuestra con el GREEN, con el RED de la prueba de sistema (Done) y con
  la sensibilidad siguiente.
- **Excepción RED del helper:** el helper es nuevo, así que no hay una versión
  anterior que lo haga fallar. Sensibilidad con un cambio temporal controlado:
  el helper devuelve la columna guardada antes de mirar Done y Not now.
  `ruby bin/rails test test/helpers/cards_helper_test.rb`: salida 1, `Expected:
  "Not now"`, `Actual: "Maybe?"` (posponer quita la columna). La prueba
  también exige que la tarjeta cerrada conserve su columna antes de pedir
  «Done», así que ese caso no pasa por accidente. Restaurado el helper: salida
  0, 1 caso, 6 aserciones.
- **GREEN:** con helper, vista y CSS nuevos. Salida 0; 5 casos, 207
  aserciones, sin fallos ni errores.
- Pruebas cercanas, mismo entorno: `test/system/card_dock_test.rb`,
  `test/system/card_latest_message_test.rb`,
  `test/system/card_stage_navigation_test.rb`,
  `test/integration/card_dock_test.rb` y
  `test/controllers/cards_controller_test.rb`. Salida 0; 67 casos, 397
  aserciones.
- RuboCop de los archivos Ruby modificados: salida 0, sin infracciones.
- Capturas antes y después a 1280 × 800 y 390 × 844, con el mismo usuario,
  tarjeta y tema, más una a 390 × 844 con producto y etapa largos: adjuntas a
  la tarjeta.

No se verificó con un lector de pantalla ni con un navegador distinto de
Chrome. La franja conserva `aria-hidden`: repite datos que la tarjeta ya
muestra en su selector de etapas.
