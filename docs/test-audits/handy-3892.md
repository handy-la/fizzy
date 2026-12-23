# Idempotency-Key en el fork de Handy: revisión antes de activarla

Base de Handy: `9c56103237fdcbc370841174703163068a83fdf1` (merge de
Basecamp `ddb925dc1fccc7c793346fef78bae8bd07bc689b`, Handy #3847).
La función sigue desactivada en el despliegue (`config/idempotency.yml`,
`enabled: false`). Este cambio corrige los contratos de Handy que una clave
podía romper y deja la activación para una decisión aparte (sección final).

## Correcciones

- **Una sesión de navegador es su propio cliente.** `idempotency_client`
  devolvía `"session"` para toda sesión, así que dos sesiones de una misma
  identidad compartían el marcador de una clave. Una segunda sesión con la
  misma clave recibía `422 idempotency_key_reused` o la respuesta de la otra
  sesión. Ahora el ámbito es `session/<id>`. Los tokens no cambian.
- **La verificación push no usa claves.**
  `Users::PushSubscriptionVerificationsController#create` comprueba la sesión
  actual y retira un registro ajeno. Un marcador repetía el `204` de otra
  sesión y dejaba vivo un registro que debía retirarse. Ahora declara
  `ignores_idempotency_keys`; repetirla no hace daño.
- **Un reintento no gasta el cupo de altas nuevas.** `rate_limit` y
  `ensure_creation_budget` son `before_action` y corrían antes de reclamar la
  clave: cada reintento gastaba el cupo. Ahora `honors_idempotency_keys` va
  antes del cupo en push (10 en 10 minutos por usuario), correo (5 por hora),
  webhooks (10 altas por minuto por cuenta) y sugerencias (10 por minuto por
  usuario). Los controles de acceso siguen antes del reclamo. Un `429` no
  escribe en la acción, así que libera la clave.
- **Comentarios con `client_token`.** Un reenvío con clave respondía `201`
  sin `Comment-Replay`. Handy responde a un reintento con `200` y
  `Comment-Replay`. Ahora el reenvío con `client_token` usa esa misma
  respuesta. Además, un primer intento con clave que encontraba el comentario
  por su token dejaba un marcador no repetible: el tercer envío recibía `409`.
  Ahora `replay_create` registra el comentario para el marcador.
- **Sugerencias.** El `202` con el estado de la solicitud no se podía repetir
  (`409 idempotency_unreplayable`). Ahora el reenvío muestra la solicitud tal
  como está, con `202`. El `503` sin proveedor configurado se respondía dentro
  de la acción y dejaba el resultado como desconocido para siempre. Ahora es
  un `before_action` antes del reclamo, y la clave queda libre.

Formatos, códigos y cupos de Handy sin clave: sin cambios. Las suites de
push, correo, webhooks, comentarios y sugerencias siguen verdes.

## Revisado sin cambio

- **Limpieza de la caché.** Los marcadores son filas de
  `solid_cache_entries` con el namespace de `Rails.cache`
  (`IdempotentRequest::EntryStore`). `Rails.cache.clear` las borra
  (`SolidCache::Entry.clear_truncate` o `clear_delete`). Después, un reenvío
  dentro de la ventana corre otra vez. Con la función activa, tras limpiar la
  caché fija `IDEMPOTENCY_HONORED_SINCE` en la hora de la limpieza más cinco
  minutos: las claves UUIDv7 anteriores sin marcador reciben `410`. Una clave
  sin fecha no tiene esa protección. `config/cache.yml` sólo fija `max_age`
  (60 días, más de dos ventanas); Solid Cache 1.0.10 no tiene `max_size`
  por omisión, así que no expulsa marcadores por tamaño.
- **Fallo posterior a la escritura.** Una escritura confirmada seguida de un
  error, o un `4xx` tras escribir, deja el resultado como desconocido
  (`409 idempotency_outcome_unknown`) y nunca vuelve a correr. Cubren el caso
  `a crash between the commit and the marker's update…` y
  `an action that answers 422 after a write committed…`.
- **Cambio de autorización.** El reclamo ocurre después de los controles de
  acceso, y cada `replay_idempotent_create` busca el registro dentro del
  acceso actual (`a resend is checked against the user's access as it stands
  now`). Una sesión borrada no se autentica, y su ámbito ya no es el de otra.
- **Vencimiento.** Ventana `W` de 3600 s. Una clave UUIDv7 más vieja que `W`
  recibe `410`; una con fecha más de `W` en el futuro, `400`. Los casos de
  `Key` e `IdempotentRequest` lo cubren.
- **Carga directa.** El código está en `config/initializers/active_storage.rb`
  (`ActiveStorageDirectUploadReservations`); el archivo
  `app/controllers/active_storage/direct_uploads_controller.rb` que nombra la
  tarjeta no existe. Un reenvío busca la reserva por blob, cuenta e identidad,
  no reserva de nuevo y firma la URL sólo hasta el vencimiento original; tras
  él responde `410`. Lo cubren `a resent direct upload gets the first blob
  back` y `a resent direct upload cannot extend…` (Handy #3847). Con el ámbito
  por sesión, dos sesiones con la misma clave hacen dos reservas, como dos
  cargas sin clave.
- **Webhooks.** El alta muestra el secreto una sola vez: su reenvío con clave
  recibe `409 idempotency_unreplayable` y no crea otro webhook. Ahora tampoco
  gasta el presupuesto de altas.

## Activación y despliegue gradual

La función queda desactivada. En esta máquina no encontré un cliente que envíe la cabecera:
Dédalo no la usa (búsqueda en `/home/hermes/src/dedalo`) y la CLI `fizzy`
4.0.1 sólo contiene la constante de `net/http` de Go. Activarla hoy no
protege a ningún cliente y agrega riesgo.

Orden para activarla después:

1. Desplegar `enabled: true` con `advertise: false`. Mientras dura el
   despliegue, un servidor viejo ignora la clave: un intento en un servidor
   viejo y su reenvío en uno nuevo crean dos registros.
2. En el mismo cambio, o justo al terminar, fijar
   `IDEMPOTENCY_HONORED_SINCE` en el fin del despliegue más cinco minutos.
   Las claves UUIDv7 anteriores sin marcador reciben `410`. Sin esa fecha, un
   reenvío de un intento que corrió en el servidor viejo corre otra vez.
3. Anunciar (`IDEMPOTENCY_ADVERTISE=true`) sólo cuando todos los servidores
   honran claves y la fecha está fijada; el arranque rechaza anunciar sin
   fecha. Con el anuncio activo, un POST con clave a una acción que no la
   honra recibe `400 idempotency_unsupported`, así que primero hay que
   confirmar que ningún cliente envía claves a esas acciones.

## Pruebas

`test/controllers/idempotency_keys_handy_contracts_test.rb`, 9 casos HTTP.

- **Contrato:** las respuestas HTTP y los conteos de registros, cupos y
  correos de push, verificación push, correo, webhooks, comentarios y
  sugerencias con clave. Dueños: `IdempotencyKeys` y esos controladores.
- **Regresión:** volver al ámbito `"session"`, reclamar la clave después del
  cupo, honrar claves en la verificación o responder un reenvío con
  `client_token` sin `Comment-Replay` hace fallar su caso.
- **Cobertura:** `idempotency_keys_api_test.rb` sólo usa tokens, tarjetas,
  comentarios sin `client_token` y cargas; las suites de cada controlador no
  envían claves.
- **Seam:** ninguno nuevo. Los cupos usan la técnica de
  `push_subscriptions_controller_test.rb` (un `increment` en memoria sobre el
  store nulo de pruebas); la segunda sesión es una fila de `Session` con su
  cookie firmada.

### Evidencia

Ruby 4.0.10 de mise, `SAAS=false BUNDLE_GEMFILE=Gemfile PARALLEL_WORKERS=1`,
directorio `fizzy-custom/`.

- **RED.** Sobre la base, sólo con el archivo de pruebas nuevo:
  `bin/rails test test/controllers/idempotency_keys_handy_contracts_test.rb
  --verbose --seed 3892`. Salida 1, `9 tests, 80 assertions, 9 failures`:
  `422` en la segunda sesión; `204` en la verificación ajena; `429` en push,
  correo y webhooks; `201` sin `Comment-Replay`; `409` en el tercer envío
  con `client_token`; `409` en el reenvío de sugerencia y tras el `503`.
- **GREEN.** El mismo comando con las correcciones: salida 0,
  `9 tests, 130 assertions, 0 failures`.
- **Suites cercanas.** Idempotencia (API, cobertura, modelos), `test/controllers/users`,
  webhooks, comentarios, sugerencias y `test/controllers/active_storage`:
  `270 tests, 1685 assertions, 0 failures, 0 errors`.
- **Suite completa.** `bin/rails test` (sin pruebas de sistema): salida 0,
  `3564 tests, 20303 assertions, 0 failures, 0 errors, 5 skips`.

No verificado: un despliegue real con la función activa, y clientes fuera de
esta máquina que envíen la cabecera.
