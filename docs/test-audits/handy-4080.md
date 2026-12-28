# Observaciones de rendimiento en tarjetas terminadas — Handy 4080

Base del fork: `4b4e8ef0d8722002bb011e15b2dac0b1bd853b1a` (`origin/main`).
Contrato: [`docs/performance-observations.md`](../performance-observations.md).
Origen: Dédalo #4074, que pidió esta dependencia.

## Verificación previa

1. **La capacidad no existía.** En la base no hay tabla, modelo, ruta ni vista
   con `performance` u `observation` (`grep -rli` sobre `app`, `config/routes.rb`
   y `db/schema.rb`; sólo aparece `performance-notice.css`, que es otro aviso).
2. **Lo que se reutiliza.** El indicador accesible es el reloj de las esperas
   automáticas (`cards/display/preview/_automatic_waits`): un `<button>` con
   `aria-label`, `aria-controls`, `aria-expanded` y un `popover`, manejado por
   `automatic_wait_controller.js` (hover, foco, Enter, Espacio, Escape). La
   vista nueva usa ese marcado, sus clases y su controlador sin cambiarlos. El
   filtro es el de estado (`indexed_by`), el mismo que da `Done`; el índice
   nuevo `observation_pending` es `closed` más la observación pendiente.
3. **Las esperas automáticas no cambian.** El diff no toca
   `card/automatic_wait*`, `automatically_waitable.rb`, `closeable.rb` ni su
   controlador: al cerrar, las esperas se siguen retirando igual. La
   observación vive en otra tabla y el cierre no la retira.
4. **El contrato v1.** `dedalo work show dedalo-4074 --comments 40` (sólo
   lectura, canal de Dédalo) no publica otro contrato: sus comentarios
   coordinan el indicador y el filtro con Handy y remiten a esta tarjeta. El
   contrato que se implementa es el de la especificación de Handy #4080, sin
   suposiciones fuera de ella; las decisiones que la especificación no fija
   están en `docs/performance-observations.md` («Decisiones de esta versión»).

## Autoría antes de editar pruebas

Tres archivos nuevos y una línea en una lista existente. No se cambia ni
retira ninguna prueba.

### `test/controllers/cards/performance_observations_controller_test.rb`

- **Contrato:** `GET` y `PUT …/performance_observations/:key` contestan
  `{"card":{"number","board_id"},"observation"}`; `observation` es `null` sólo
  sin registro y, si existe, es exactamente el objeto escrito. `PUT` acepta
  `pending` con secuencia 1 y `satisfied`/`review_required`/`inconclusive` con
  secuencia 2, también en una tarjeta cerrada, sin reabrirla, sin comentario,
  sin evento y sin notificación. El mismo cuerpo otra vez es 200 sin otra
  escritura; un retroceso (`regression`), otro cuerpo con la misma secuencia
  (`sequence_conflict`) o un resultado que cambia la obligación
  (`obligation_mismatch`) es 409; un `board_id` que no es el de la tarjeta es
  409 `board_mismatch`. Un token de lectura lee y no escribe; una tarjeta de
  un tablero sin acceso, de otra cuenta o un borrador ajeno es 404/403. El
  cuerpo es JSON estricto y acotado. Dueños:
  `Cards::PerformanceObservationsController` y
  `Card::PerformanceObservation::Write`; frontera: HTTP y base de datos.
- **Regresión:** devolver un objeto reconstruido en vez del guardado (por
  ejemplo, normalizar `due_at`), contestar `{}` en vez de `null`, aceptar una
  secuencia 1 después de la 2, sobrescribir con otro cuerpo de la misma
  secuencia, rechazar una tarjeta cerrada, reabrirla con `resume`/`reopen`,
  crear un `Event` o un `Comment` (que generan notificaciones), resolver la
  tarjeta con `Card.find_by(number:)` en vez de `accessible_cards`, o ignorar
  una propiedad ajena.
- **Cobertura:** no hay pruebas previas de esta API. Las de esperas
  automáticas (`automatic_waits_controller_test.rb`) y de movimiento
  condicionado protegen otras tablas y otras reglas (una espera nueva sobre
  una tarjeta cerrada es 409 `card_closed`, lo contrario de esta API).
- **Seam:** ninguno.

### `test/models/card/performance_observation_filter_test.rb`

- **Contrato:** el índice `observation_pending` del filtro de estado muestra
  sólo tarjetas cerradas con al menos una observación `pending`, dentro de las
  tarjetas accesibles del creador del filtro; el filtro cuenta como «sólo
  cerradas». Dueños: `Card.indexed_by`, `Card.with_pending_performance_observation`,
  `Filter#cards`, `Filter#only_closed?`. Frontera: base de datos.
- **Regresión:** olvidar `closed` (aparecería una tarjeta abierta con una
  observación pendiente), contar un resultado ya escrito como pendiente, o
  dejar fuera el índice de `only_closed?` (el filtro aplicaría `open` y no
  devolvería nada).
- **Cobertura:** `test/models/filter_test.rb` prueba los índices existentes
  y no conoce este.
- **Seam:** ninguno.

### `test/controllers/cards/performance_observations_display_test.rb`

- **Contrato:** una tarjeta en Done con observación muestra el indicador
  reutilizado: un botón con nombre accesible que dice estado y fecha prevista
  (UTC), `aria-controls` que apunta a su `popover` y `aria-expanded="false"`,
  y en el popover cada observación con su estado y un `<time datetime>`. Una
  tarjeta abierta con observación no lo muestra. Después de escribir el
  resultado, la vista cacheada cambia (la escritura toca la tarjeta). Dueños:
  `cards/display/preview/_performance_observations` y
  `PerformanceObservationsHelper`. Frontera: HTML de la lista filtrada.
- **Regresión:** quitar el `aria-label`, romper el par
  `aria-controls`/`id`, mostrar la fecha sólo con JavaScript (el nombre
  accesible quedaría vacío), mostrarlo en tarjetas abiertas, o quitar el
  `touch` del modelo (la vista cacheada seguiría diciendo «pendiente»).
- **Cobertura:** `test/system/automatic_waits_test.rb` prueba el
  comportamiento de teclado y puntero del mismo controlador, que no cambia;
  esta prueba cubre el marcado nuevo que lo usa.
- **Seam:** ninguno.

### `test/lib/rails_ext/active_record_sql_redaction_test.rb` (prueba existente, una entrada)

Una entrada en `NOT_SECRET`. No cambia ninguna aserción ni otra entrada.

- **Contrato:** toda columna cuyo nombre parece de secreto
  (`SECRET_LOOKING_COLUMN`, aquí `key`) está redactada en
  `ActiveRecordSqlRedaction::TABLES` o declarada no secreta con su motivo.
  `card_performance_observations.key` no es secreto: son 64 dígitos
  hexadecimales que nombran la obligación y ya van en la ruta HTTP, como
  `card_automatic_waits.key` y `card_conditional_moves.key`. Dueño: la lista
  `NOT_SECRET` de la prueba; frontera: el esquema cargado.
- **Regresión:** agregar una columna con nombre de secreto sin clasificarla;
  sin la entrada, la prueba falla con
  «Expected ["card_performance_observations.key"] to be empty» (comprobado).
  Con la entrada, una columna secreta nueva de la misma tabla (por ejemplo,
  un `token`) seguiría fallando: la entrada nombra la columna, no la tabla.
- **Cobertura:** es la única prueba que recorre todas las columnas con nombre
  de secreto; las demás de ese archivo prueban la redacción de tablas
  concretas y no conocen esta tabla. Clasificar la columna aquí es lo que
  la prueba pide para cada tabla nueva.
- **Seam:** ninguno. No se agrega API ni punto de acceso; la entrada es dato
  de la prueba y no tiene consumidores productivos.

## RED y GREEN

Es una capacidad nueva, no la corrección de un fallo: no hay incidente que
reproducir. **Excepción RED explícita:** las pruebas nuevas se ejecutaron
contra la base `4b4e8ef0d` en una exportación aislada (ver abajo) y fallan
porque falta la capacidad (ruta, tabla y vista inexistentes), no por un
contrato distinto. Ese fallo no prueba la sensibilidad de cada aserción; la
sustituyen las regresiones nombradas arriba, que se comprobaron una a una con
cambios temporales (sección siguiente).

### Evidencia

Desde `fizzy-custom/` (y desde la exportación), con Ruby 4.0.10 de mise
primero en `PATH`, las variables de RVM/Bundler limpias, `SAAS=false`,
`BUNDLE_GEMFILE=Gemfile`, `PARALLEL_WORKERS=2` y SQLite:

```bash
bin/rails test test/controllers/cards/performance_observations_controller_test.rb \
  test/controllers/cards/performance_observations_display_test.rb \
  test/models/card/performance_observation_filter_test.rb
```

- **RED (base):** `git archive 4b4e8ef0d` en `.context/handy-4080-base`, con
  sólo los tres archivos de prueba nuevos copiados. Salida 1: 17 casos,
  17 errores — `undefined method 'card_performance_observation_path'` (11),
  `uninitialized constant Card::PerformanceObservation` (3) y
  `undefined method 'performance_observations' for Card` (3). Falta la
  capacidad; no hay otro contrato.
- **GREEN (este cambio):** salida 0, 17 casos, 0 fallos. La lista de
  redacción SQL (`active_record_sql_redaction_test.rb`) falla sin la entrada
  nueva («Expected ["card_performance_observations.key"] to be empty») y pasa
  con ella.
- **Sensibilidad:** cada cambio temporal, revertido después, hace fallar al
  menos un caso de las tres pruebas: quitar `closed` del índice; quitar
  `touch: true`; no rechazar el retroceso; devolver `due_at` normalizado en
  vez del objeto guardado; quitar el índice de `only_closed?` (2 fallos);
  mostrar el indicador en tarjetas abiertas; devolver `{}` en vez de `null`.
- **Esquema:** en la exportación, `db:schema:load db:migrate` (SQLite) genera
  la tabla igual que `db/schema_sqlite.rb`. La única otra diferencia del
  volcado (`error_category`, `limit: 255`) ya existía en la base. El esquema
  MySQL se escribió a mano con el orden alfabético del volcado; no se ejecutó
  contra MySQL en esta máquina.
- **Vecinas:** `test/controllers/cards/`, `test/models/card/`,
  `filter_test.rb`, `cards_controller_test.rb`, `filters_controller_test.rb`
  y la de redacción: 427 casos, 0 fallos. La suite completa la corre el job
  `fizzy-custom-test` para el sha exacto.

## Correcciones después de la primera ronda

- **Reintento tras `RecordNotUnique`:** ahora toma el bloqueo de la tarjeta
  antes de decidir, como la primera decisión. No hay prueba propia: el índice
  único sólo choca con dos escrituras de la misma clave a la vez, y en SQLite
  la transacción `IMMEDIATE` ya las serializa; el camino queda protegido por
  el mismo `lock_card` que ejercen todas las pruebas de escritura.
- **JSON mal formado:** se quitó el `rescue JSON::ParserError` del
  controlador. Rails lee el cuerpo como parámetros antes de la acción
  (`ActionDispatch::Http::Parameters::ParseError`), así que el rescate no se
  alcanzaba. En el entorno de prueba, la vista de depuración de Rails vuelve a
  leer los parámetros y falla, también con `show_detailed_exceptions: false`
  (comprobado con una prueba temporal), por eso no hay prueba del 400. El
  contrato documenta ese 400 sin el cuerpo de error.

## Lo que no se verificó

- La integración real Dédalo → API: la hace Dédalo #4074 con datos aislados.
- El 400 de un JSON mal formado en producción (ver arriba).
- El esquema MySQL contra un servidor MySQL.
- El comportamiento de teclado del indicador en un navegador: es el mismo
  controlador, sin cambios, que cubre `test/system/automatic_waits_test.rb`.
