# handy-3786 — el botón de salud muestra el resumen de espera

Cambio: con `state` `noop` o `scheduled` y un `phase` que no es la etiqueta
fija del productor, el botón de salud de la columna muestra `phase`. Dédalo
manda ahí el resumen de PUBLISHING («3 en espera: 2 a una persona, la más
vieja de 5 h.»). El contrato v1 no cambia.

## Autoría

Casos: `test/helpers/tick_healths_helper_test.rb` (3 pruebas) y
`TickHealthsTest#test_a_waiting_summary_in_phase_replaces_the_idle_label_and_the_fixed_phase_keeps_it`
en `test/system/tick_healths_test.rb`.

1. **Contrato.** El texto del botón de salud (`TickHealthsHelper#tick_health_label`
   al renderizar y `tick_health_controller.js#summary` en vivo) para una etapa
   inactiva. Frontera: la vista del tablero y la API PUT con un documento v1.
2. **Regresión.** Volver a elegir el texto sólo por `state`, mostrar `phase`
   también con la frase fija de Dédalo («Sin cambios.», «Ciclo completado.»),
   mostrarlo en otros estados o sobre evidencia desactualizada, o cambiar sólo
   una de las dos copias (Ruby o JS).
3. **Cobertura.** Las pruebas de sistema existentes sólo comprueban etiquetas
   por estado con el `phase` del fixture, en estados activos; ninguna escribe
   `noop` o `scheduled` con un resumen. La prueba de helper cubre el render
   del servidor, que el JS reemplaza al conectar; la de sistema cubre el JS
   y el camino Cable con escrituras reales.
4. **Seam.** Ninguno nuevo. `write` de la prueba de sistema recibe `phase:`
   opcional; sin él escribe el fixture como antes. La prueba de iconos ahora
   escribe `scheduled` con «Ciclo completado.», la fase real de Dédalo
   (`lib/dedalo/tick_health.rb#payload`, catálogo `tick_health.scheduled`).

## RED y GREEN

Base del repo dueño (`fizzy-custom`): `99cd87578727f97160ac9bad04cbc03202cdda87`,
con las pruebas nuevas y sin el arreglo. Desde `fizzy-custom/`, OSS, un worker,
Ruby 4.0.10 de mise al principio de PATH (`docs/test-audits/handy-2575.md`):

```
env -u GEM_HOME -u GEM_PATH -u RUBYOPT -u BUNDLE_PATH -u BUNDLE_BIN -u BUNDLE_GEMFILE \
  -u MY_RUBY_HOME -u RUBY_VERSION PATH="$(dirname "$(mise which ruby)"):$PATH" \
  SAAS=false PARALLEL_WORKERS=1 ruby bin/rails test test/helpers/tick_healths_helper_test.rb \
  test/system/tick_healths_test.rb -i "/waiting summary|idle stage|other states|status icons/"
```

RED: exit 1; 5 pruebas, 67 aserciones, 2 fallos, 0 errores. El helper
devolvió «Sin cambios» en lugar del resumen; el sistema encontró «Sin
cambios» en la etiqueta del botón. Las otras 3 pruebas pasaron en la base.

GREEN con el arreglo, mismo entorno, archivos completos de salud de ticks
(`test/helpers/tick_healths_helper_test.rb`, `test/system/tick_healths_test.rb`,
`test/controllers/boards/tick_healths_controller_test.rb`,
`test/models/tick_health/declaration_test.rb`): exit 0, 32 pruebas, 394
aserciones, sin fallos ni errores. `bin/rubocop` sobre los archivos Ruby
cambiados: sin infracciones.

## Límites

No se retiró ninguna prueba ni seam. Las frases fijas copian el catálogo
`es` de Dédalo: si Dédalo cambia esa frase, el botón mostrará la nueva frase
en lugar de la etiqueta, sin error. No se probó una lectura de producción.
