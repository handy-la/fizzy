# Observaciones de rendimiento en tarjetas — contrato v1

Contrato entre Fizzy y un productor externo (Dédalo) para guardar en una
tarjeta, normalmente ya en Done, una observación de rendimiento: una medición
prevista para una fecha, pendiente hasta que el productor escribe su
resultado. Fizzy guarda y muestra lo que el productor escribe. **Guardar una
observación no reabre la tarjeta, no comenta, no crea un evento y no
notifica.** Cerrar, reabrir o mover la tarjeta no cambia sus observaciones.

Origen: Dédalo #4074 pidió esta dependencia en Handy #4080. Código:
`Card::PerformanceObservation` (fila), `Card::PerformanceObservation::Write`
(único escritor), `Cards::PerformanceObservationsController`, la vista
`cards/display/preview/_performance_observations` y
`PerformanceObservationsHelper`. Pruebas y ficha:
[`docs/test-audits/handy-4080.md`](test-audits/handy-4080.md).

## Autenticación y autorización

La existente, como en las [esperas automáticas](automatic-waits.md): sesión o
token `Authorization: Bearer …`. Un token de lectura lee; escribir con él
contesta 401 `insufficient_scope`. Cada operación resuelve la tarjeta con
`Current.user.accessible_cards` dentro de la cuenta de la URL: cuenta, acceso
al tablero, pertenencia y borradores ajenos. Una tarjeta inaccesible es 404;
una cuenta sin usuario para la identidad es 403. Una tarjeta cerrada se
encuentra y se escribe como cualquier otra.

## Rutas

Bajo la cuenta, siempre JSON:

| Método | Ruta | Uso |
|---|---|---|
| `GET` | `/:account/cards/:number/performance_observations/:key` | Lee la observación de esa clave. |
| `PUT` | `/:account/cards/:number/performance_observations/:key` | Escribe la obligación o su resultado. |

`:key` son 64 dígitos hexadecimales en minúscula (`^[0-9a-f]{64}$`). La clave
identifica la obligación y su revisión; otra forma es 422 `invalid`.

## Respuesta

`GET` y todo `PUT` correcto contestan:

```json
{ "card": { "number": 42, "board_id": "03gx…" }, "observation": null }
```

`observation` es `null` **sólo** cuando la tarjeta no tiene registro para la
clave. Si lo tiene, es exactamente el objeto que el productor escribió, con
sus propiedades y valores tal como llegaron (por ejemplo, `due_at` conserva su
zona). `PUT` contesta 201 al crear y 200 al actualizar o al repetir.

## Cuerpo de `PUT`

`Content-Type: application/json`, un objeto de 2 KiB como máximo, con estas
ocho propiedades y ninguna otra:

```json
{"schema":1,"key":"<64 hex>","board_id":"…","attempt":1,"channel":"web-g2",
 "due_at":"2027-01-01T00:00:00Z","state":"pending","sequence":1}
```

| Propiedad | Regla |
|---|---|
| `schema` | El entero `1`. |
| `key` | Igual a la clave de la ruta. |
| `board_id` | El tablero actual de la tarjeta, como lo imprime Fizzy. |
| `attempt` | Entero ≥ 1. |
| `channel` | `^[a-z0-9][a-z0-9._-]{0,63}$`, por ejemplo `web-g2`. |
| `due_at` | Fecha prevista, `AAAA-MM-DDTHH:MM:SS[.ffffff]` con `Z` o `±HH:MM`; una fecha que no existe es inválida. |
| `state` y `sequence` | `pending` con `1`; `satisfied`, `review_required` o `inconclusive` con `2`. |

## Reglas de escritura

Se decide bajo el bloqueo de escritura de la tarjeta (un UPDATE de su fila
antes de leer):

1. `board_id` distinto del tablero actual de la tarjeta: 409 `board_mismatch`.
2. Sin registro: se crea (201). Más de 50 claves por tarjeta: 409
   `too_many_observations`.
3. El mismo objeto otra vez: 200 con el objeto guardado y sin otra escritura
   (reintento idempotente).
4. Una secuencia menor que la guardada: 409 `regression`.
5. Otro objeto con la misma secuencia: 409 `sequence_conflict`.
6. Un resultado (secuencia 2) que cambia `schema`, `key`, `attempt`, `channel`
   o `due_at` de la obligación guardada: 409 `obligation_mismatch`.
7. Si no, el resultado reemplaza la obligación pendiente (200).

Un 409 lleva `details` con el `state` y la `sequence` guardados cuando hay
registro. Un 422 `invalid` lleva en `details` cada `{attribute, code}`:
`unknown_property`, `missing`, `unsupported`, `key_mismatch`,
`invalid_format`, `invalid_integer`, `invalid_date`, `unknown_value`,
`state_mismatch`, `not_an_object`. Otros errores: 415 `json_required`,
413 `body_too_large`. Un JSON mal formado no llega al controlador: Rails lee
el cuerpo como parámetros antes de la acción y contesta 400 por su cuenta,
sin el cuerpo `{error, details}`. Corrige el cuerpo antes de reintentar.

## Decisiones de esta versión

La especificación de Handy #4080 no fija estos puntos:

- Un resultado (secuencia 2) sin una obligación pendiente previa se acepta y
  se crea: no es un retroceso ni un conflicto.
- La comparación de un reintento es por objeto JSON: el mismo instante con
  otra zona (`Z` frente a `+00:00`) es otro objeto y da 409
  `sequence_conflict`.
- No hay `DELETE`: una observación no se borra por la API.

## Presentación y filtro

Una tarjeta **cerrada** con observaciones muestra el indicador de las esperas
automáticas, reutilizado sin cambios (botón con `aria-label`,
`aria-controls`, `aria-expanded`, `popover` y `automatic_wait_controller.js`),
con un icono de rayo. Su nombre accesible y el popover dicen el estado y la
fecha prevista en UTC de cada observación; un `review_required` lo pinta como
atención. Una tarjeta abierta no lo muestra. La vista previa se guarda en
caché por tarjeta: escribir toca la tarjeta, y ningún texto depende del reloj.

El filtro de estado tiene el índice `observation_pending` («Done, observation
pending»): tarjetas cerradas con al menos una observación `pending`, dentro
de las tarjetas accesibles del usuario.

## Lo que no cambia

Las esperas automáticas siguen retirándose al cerrar, reabrir o mover la
tarjeta, y siguen rechazando una espera nueva en una tarjeta cerrada; esta
tabla es otra y el cierre no la toca. Ninguna aprobación de columna ni
integración cambia.
