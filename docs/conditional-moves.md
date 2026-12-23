# Movimiento condicionado de tarjeta

Contrato entre Fizzy y un programa (Dédalo) que mueve una tarjeta después de
leer su columna. El movimiento ordinario (`POST …/triage` con `column_id`)
no compara el origen: si una persona mueve la tarjeta entre la lectura y el
movimiento, el programa sobrescribe a la persona. Además, el movimiento
ordinario llama `resume`: reabre una tarjeta cerrada y saca una tarjeta de
Not Now. Esta operación mueve la tarjeta **sólo si sigue activa en la columna
que el programa leyó**, y guarda un recibo bajo una clave del programa
(Handy #3925, origen Dédalo #3921).

El movimiento ordinario y los movimientos de las personas no cambian.

Código: `Card::ConditionalMove` (recibo), `Card::ConditionalMove::Request`
(única operación que escribe), `Cards::ConditionalMovesController`.
Pruebas y ficha: [`docs/test-audits/handy-3925.md`](test-audits/handy-3925.md).

## Autenticación y autorización

La existente, como en [`automatic-waits.md`](automatic-waits.md): sesión o
token `Authorization: Bearer …`. Un token de lectura puede leer un recibo, pero
mover con él contesta 401 `insufficient_scope` (403 si es de una app OAuth).
La tarjeta se resuelve con `Current.user.accessible_cards` en la cuenta de la
URL. Una tarjeta inaccesible contesta 404. El evento del movimiento tiene como
autor al usuario del token.

## Rutas

Bajo la cuenta: `/:account_slug/cards/:card_number/conditional_moves`. Son
siempre JSON (la ruta fija el formato).

- `POST …/conditional_moves`: mueve la tarjeta si sigue en el origen.
- `GET …/conditional_moves/:key`: lee el recibo de esa clave en esa tarjeta.

### Cuerpo de `POST`

`Content-Type: application/json`, un objeto JSON de 2 KiB como máximo, con
exactamente estas tres propiedades. Una propiedad ajena o ausente es 422.

- `key`: texto que cumple `^[a-z0-9][a-z0-9._:-]{0,63}$`, por ejemplo
  `dedalo:handy-3921:attempt-1:deploying`. Es única en la **cuenta**, no sólo en
  la tarjeta.
- `from_column_id`: id de la columna que el programa leyó, tal como Fizzy lo
  imprime (25 caracteres `[0-9a-z]`), o `null` para Maybe?. Otra forma del
  mismo id es 422 `invalid`. Obligatoria aunque sea `null`.
- `to_column_id`: id de la columna destino en el tablero de la tarjeta, con la
  misma forma, o `null` para Maybe?. Obligatoria aunque sea `null`.

## Decisión

Todo ocurre en una transacción que toma el bloqueo de escritura **antes de
leer**: primero un `UPDATE` de la fila de la tarjeta, después la relectura.
En SQLite, Rails abre la transacción como `IMMEDIATE`, que ya toma el bloqueo
de la base; en MySQL el `UPDATE` toma el bloqueo de la fila. Así, un movimiento
de una persona que confirmó antes se ve y gana; uno que llega después espera
el bloqueo y se aplica después, como entre dos personas.

En este orden:

1. **Recibo con la misma clave en la cuenta.** Si la tarjeta, el origen y el
   destino son iguales, la respuesta es 200 `replayed` con el mismo recibo, y
   no se mueve nada otra vez, **aunque la tarjeta se haya movido después**. Si
   alguno cambia, 422 `key_reused`.
2. **Destino desconocido** (no es una columna del tablero de la tarjeta): 422
   `invalid` con `to_column_id` / `unknown_column`.
3. **Estado de la tarjeta**, sin mover nada: 409 `card_closed` (una tarjeta
   cerrada conserva su `column_id`, pero está en Done), 409 `card_postponed`
   (Not Now), 409 `card_not_published` (borrador), 409 `origin_mismatch` (no
   está en `from_column_id`).
4. **Movimiento**: el ordinario. Una columna usa `Card#triage_into` (evento
   `card_triaged`); Maybe? usa `Card#send_back_to_triage` (evento
   `card_sent_back_to_triage`). El evento, el comentario de sistema y los
   webhooks son los mismos de un movimiento de una persona. El recibo se guarda
   en la misma transacción: existe si, y sólo si, el movimiento se aplicó.

Un 409 o un 422 no guardan recibo. Por eso, la misma clave puede repetirse
después de un rechazo, y se decide otra vez con el estado de ese momento.

## Respuestas

`201` (`moved`) y `200` (`replayed`):

```json
{
  "result": "moved",
  "receipt": {
    "key": "dedalo:handy-3921:attempt-1:deploying",
    "card_number": 3921,
    "from_column_id": "03gx…",
    "to_column_id": "03gy…",
    "moved_by_id": "03gz…",
    "moved_at": "2026-12-23T19:00:00.000000Z"
  },
  "card": { "number": 3921, "board_id": "03gx…", "state": "active", "column_id": "03gy…", "column_name": "DEPLOYING" }
}
```

`card` es siempre el estado **actual** de la tarjeta. En un `replayed` puede
ser distinto del destino del recibo, si una persona la movió después.
`state` es `active`, `closed`, `postponed` o `drafted`; `column_id` es `null`
en Maybe? y en Not Now.

`409`: `{ "error": "<código>", "card": { … estado actual … } }`.

`422`: `{ "error": "invalid", "details": [ { "attribute": "…", "code": "…" } ], "card": { … } }`
o `{ "error": "key_reused", "card": { … } }`. Códigos de `details`: `unknown`,
`required`, `invalid`, `unknown_column`, `not_an_object`.

Otros: `413 body_too_large`, `415 json_required`, `400 invalid_json`.

`GET …/conditional_moves/:key`: `200 { "receipt": { … }, "card": { … } }`, o
`404 { "error": "receipt_not_found" }` si la clave no tiene recibo en esa
tarjeta.

## Uso desde un programa

1. Leer la tarjeta y su columna.
2. `POST` con esa columna como origen y una clave estable para este
   movimiento (la misma en cada reintento).
3. `201` o `200`: el movimiento está aplicado. `409`: no se movió; el programa
   decide con `card`, nunca reintenta con otro origen sin volver a decidir.
4. Si la respuesta se perdió (corte, tiempo agotado, conexión cerrada), el
   resultado es **desconocido**. Se resuelve repitiendo el mismo `POST` con la
   misma clave: la petición espera el bloqueo de la original, y contesta su
   recibo (`200 replayed`) si se aplicó o decide otra vez si no se aplicó.
   `GET …/conditional_moves/:key` sirve para leer un recibo: un 200 prueba el
   movimiento, pero un 404 **no** prueba que no ocurrió, porque la petición
   original puede seguir en curso en el servidor después de un corte.

## Límites

- No cambia `Cards::TriagesController` ni `Card#triage_into`.
- No borra recibos: se borran con la tarjeta.
- La prueba de concurrencia corre en SQLite. La ruta de MySQL (bloqueo de fila
  por el `UPDATE`) no tiene prueba local.
