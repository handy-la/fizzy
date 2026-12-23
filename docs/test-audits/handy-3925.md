# Movimiento condicionado de tarjeta — Handy 3925

Base del fork: `33441ebcd66a4f04f4e2fd1045eb2333e3fa6cec` (el commit que la
tarjeta leyó en el contenedor instalado). Contrato:
[`docs/conditional-moves.md`](../conditional-moves.md).

## Verificación previa

1. **El cruce existe.** `Cards::TriagesController#create` recibe sólo
   `column_id` y `Card#triage_into` no compara el origen: la prueba
   «the ordinary move does not compare the origin» lo reproduce sobre la
   operación actual (una persona mueve a Review, el programa pide In progress
   y la tarjeta queda en In progress). La prueba usa sólo código que este
   cambio no toca (`git diff` no cambia `triageable.rb` ni
   `triages_controller.rb`), por eso pasa igual en la base. Es la
   reproducción del defecto, no un RED de la corrección.
2. **El bloqueo de escritura en SQLite.** El adaptador de Rails de este fork
   abre las transacciones de SQLite como `IMMEDIATE`
   (`sqlite3_adapter.rb`, `default_transaction_mode: :immediate`): la
   transacción toma el bloqueo de la base al empezar. El `UPDATE` previo de la
   fila de la tarjeta, el mismo patrón de `Card::AutomaticWait::Fence.lock_for`,
   da el bloqueo de fila en MySQL y no depende del modo de transacción. Lo que
   no basta es leer con el objeto ya cargado: la relectura después del bloqueo
   es la que ve un movimiento confirmado antes.

## Autoría antes de editar pruebas

Dos archivos nuevos. No se cambia ni retira ninguna prueba existente.

### `test/controllers/cards/conditional_moves_controller_test.rb`

- **Contrato:** `POST …/conditional_moves` mueve sólo si la tarjeta está activa
  en el origen; si no, 409 con el estado actual y sin evento ni recibo. Una
  tarjeta cerrada o en Not Now no se reabre. Maybe? sirve como origen y
  destino. El recibo se guarda con el movimiento; la misma clave y los mismos
  datos devuelven el mismo recibo sin mover, aunque la tarjeta se haya movido
  después; la misma clave con otros datos (en esta tarjeta u otra de la cuenta)
  es 422; el recibo se lee por clave sólo en su tarjeta. El movimiento conserva
  el evento `card_triaged` / `card_sent_back_to_triage` y la entrega del
  webhook. El cuerpo es JSON estricto, un id de columna sólo se acepta en su
  forma canónica y un token de lectura no mueve. Dueños:
  `Card::ConditionalMove::Request` y `Cards::ConditionalMovesController`;
  frontera: HTTP, base de datos y `Webhook::Delivery`.
- **Regresión:** quitar la comparación del origen (comprobado abajo), llamar
  `resume` antes de mirar el estado, guardar el recibo fuera de la transacción
  o no consultarlo antes del estado (un reintento tras un movimiento de una
  persona daría 409 o movería otra vez), aceptar otra petición con la misma
  clave, mover con un evento distinto del ordinario o sin webhook, aceptar una
  propiedad ajena o un token de lectura.
- **Cobertura:** `test/controllers/cards/triages_controller_test.rb` prueba el
  movimiento ordinario y sigue sin cambios; no conoce origen ni clave.
  `test/models/card/triageable_test.rb` prueba `triage_into` sin cruce.
- **Seam:** ninguno.

### `test/models/card/conditional_move_concurrency_test.rb`

- **Contrato:** de dos movimientos simultáneos desde el mismo origen, con
  claves y destinos distintos, sólo uno se aplica; el otro es 409
  `origin_mismatch`; queda un recibo y un evento. Dueño:
  `Card::ConditionalMove::Request#lock_card` y la transacción. Frontera: dos
  conexiones reales a SQLite (`use_transactional_tests = false`). La tarjeta se
  crea en la prueba y se destruye en `teardown` con sus eventos y recibos.
- **Regresión:** decidir con la tarjeta leída antes del bloqueo (sin
  `lock_card`), o sin comparar el origen: los dos movimientos se aplican.
- **Cobertura:** la prueba de controlador es secuencial; no ve dos
  transacciones a la vez.
- **Seam:** ninguno. La prueba llama la operación del modelo, la misma que usa
  el controlador.

### `test/lib/rails_ext/active_record_sql_redaction_test.rb` (una entrada)

- **Contrato:** sin cambio. La prueba existente exige clasificar cada columna
  que parece secreta. Falló en la suite con
  `Expected ["card_conditional_moves.key"] to be empty`: la tabla nueva tiene
  una columna `key`.
- **Regresión:** sin cambio. La prueba sigue fallando si una columna nueva con
  forma de secreto queda sin clasificar; la entrada nueva sólo clasifica
  `card_conditional_moves.key`. Si esa columna guardara un secreto, la entrada
  lo ocultaría de esta prueba: por eso la clave tiene un formato limitado
  (`KEY_FORMAT`) y el contrato la define como un nombre del programa, no como
  una credencial.
- **Cobertura:** la misma prueba es la única que inventaría las columnas con
  forma de secreto; ninguna otra cubre la tabla nueva. La entrada sigue el
  precedente de `card_automatic_waits.key`, en la misma lista.
- **Seam:** ninguno; ni la prueba ni `ActiveRecordSqlRedaction` cambian de API.
- **Cambio:** una entrada en `NOT_SECRET`, con su motivo: la clave es un
  nombre del programa para un movimiento y ya va en la URL del recibo. No se
  cambia ninguna aserción.

## Sensibilidad (cambio temporal controlado)

Desde `fizzy-custom/`, Ruby 4.0.10 de mise (por ruta explícita en `PATH`), OSS
y SQLite:

```bash
env -u GEM_HOME -u GEM_PATH -u MY_RUBY_HOME -u RUBY_VERSION -u RUBYOPT -u RUBYLIB \
  -u BUNDLE_PATH -u BUNDLE_WITH -u BUNDLE_WITHOUT \
  PATH=$HOME/.local/share/mise/installs/ruby/4.0.10/bin:$PATH \
  SAAS=false BUNDLE_GEMFILE=Gemfile PARALLEL_WORKERS=1 CI_PROGRESS_BAR=false \
  bin/rails test test/models/card/conditional_move_concurrency_test.rb \
                 test/controllers/cards/conditional_moves_controller_test.rb
```

- Sin la llamada `lock_card` en `Request#perform`: salida 1, 12 casos, 1 fallo:
  `Expected: [:conflict, :moved]  Actual: [:moved, :moved]` (prueba de
  concurrencia).
- Sin la comparación `@card.column_id != from_column_id`: salida 1, 2 fallos:
  la prueba de concurrencia (`[:moved, :moved]`) y «a person who moved the card
  first wins» (`Event.count` cambió en 1).
- Aceptando cualquier texto como id de columna (sin `column_id?`): salida 1,
  1 fallo en «a malformed request is refused before anything is read» (el id
  en mayúsculas y el id fuera de rango no se rechazan como `invalid`).
- Con el código final: salida 0, 12 casos, 0 fallos. La prueba de concurrencia
  pasó cinco veces seguidas.

Suite completa, mismo entorno con `PARALLEL_WORKERS=2 bin/rails test`: salida
0; 3576 casos, 20376 aserciones, 0 fallos, 0 errores, 5 omisiones.

**Excepción RED de las pruebas nuevas.** Sobre la base, las pruebas del
movimiento condicionado fallan sólo porque la ruta no existe: no es un RED
válido. El defecto queda reproducido por la prueba del movimiento ordinario
(punto 1) y la sensibilidad de las pruebas nuevas queda demostrada por los dos
cambios temporales anteriores.

## Lo que no se verificó

- La ruta de MySQL: no hay MySQL en este entorno. El bloqueo de fila por el
  `UPDATE` y el `RecordNotUnique` de una clave usada a la vez en dos tarjetas
  no tienen prueba local.
- La integración real con Dédalo: es de Dédalo #3921.
