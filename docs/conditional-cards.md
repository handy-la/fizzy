# Alta condicionada de tarjeta

Contrato entre Fizzy y un programa que crea una tarjeta sólo si otra no cubre
ya la misma fuente. El programa lee el tablero, decide y crea. Con el alta
ordinaria (`POST …/boards/:board_id/cards`), una tarjeta o un comentario que
aparece entre la lectura y el alta produce un duplicado. Otra lectura del
programa no cierra ese espacio. Esta operación crea la tarjeta **sólo si el
tablero sigue como el programa lo leyó**, y guarda la decisión bajo una clave
del programa (Fizzy Custom #4099, origen Handy Sales #4058).

Es opcional. El alta ordinaria y las altas de las personas no cambian. Ningún
tablero guarda una época: la huella se calcula cuando un programa la pide.

Código: `Board::CardEvidence` (huella), `Card::ConditionalCreation` (recibo),
`Card::ConditionalCreation::Request` (única operación que escribe),
`Boards::CardEvidencesController`, `Boards::ConditionalCardsController`.
Pruebas y ficha: [`docs/test-audits/fizzy-custom-4099.md`](test-audits/fizzy-custom-4099.md).

**Versión: 1.** La respuesta de la huella trae `version` y la huella empieza
con `1:`. Una huella de otra versión contesta 422 `invalid`. Un servidor sin
este contrato contesta 404 al pedir la huella: el programa se detiene, y nunca
usa el alta ordinaria en su lugar.

## Autenticación y autorización

La existente: sesión o token `Authorization: Bearer …`. Un token de lectura
puede leer la huella y sus recibos; crear con él contesta 401
`insufficient_scope` (403 si es de una app OAuth). El tablero se resuelve con
`Current.user.boards` en la cuenta de la URL; uno inaccesible contesta 404. El
acceso se comprueba otra vez dentro de la transacción. La tarjeta y su evento
tienen como autor al usuario del token.

La clave pertenece a **su usuario**: otro usuario no lee ni reutiliza el recibo.
Un recibo no da acceso: si la tarjeta ya no está al alcance del usuario, la
respuesta no lleva ni su número.

## Rutas

Bajo la cuenta, siempre JSON (la ruta fija el formato):

- `GET /boards/:board_id/card_evidence`: huella e inventario.
- `POST /boards/:board_id/conditional_cards`: crea si la huella sigue vigente.
- `GET /boards/:board_id/conditional_cards/:key`: lee el recibo de una clave.

### Huella e inventario

```json
{
  "version": 1,
  "board_id": "03gx…",
  "revision": "1:5f0c…",
  "cards": { "open": [12, 15], "closed": [3], "not_now": [7] }
}
```

`cards` nombra por número **todas** las tarjetas publicadas del tablero, cada
una en un solo estado. Los estados son los de la lista de tarjetas:
`open` es la lista sin `indexed_by` (incluye Maybe?), `closed` es
`indexed_by=closed` y `not_now` es `indexed_by=not_now`. La huella y los
números salen de una sola consulta. No hay paginación: la respuesta mide unos
siete bytes por tarjeta.

**Qué cambia la huella.** En una tarjeta publicada del tablero, abierta,
cerrada o en Not Now:

- crearla, publicarla, borrarla, o moverla hacia el tablero o fuera de él;
- título, descripción, imagen, etiquetas, pasos, columna;
- cerrarla, reabrirla, enviarla a Not Now o sacarla;
- crear, editar o borrar un comentario;
- cualquier otra escritura que actualiza `updated_at`: asignación, reacción a la
  tarjeta o a un comentario, seguimiento, tarjeta dorada, espera automática,
  observación de rendimiento, o el nombre del tablero o de su columna.

La última línea da rechazos de más, nunca de menos: el programa lee otra vez.

**Qué no la cambia:** leer, abrir el tablero, un borrador (sólo lo ve su
autor), otro tablero.

### Cuerpo del alta

`Content-Type: application/json`, un objeto de 128 KiB como máximo, con
exactamente estas cuatro propiedades. Una propiedad ajena o ausente es 422.

- `key`: texto que cumple `^[a-z0-9][a-z0-9._:-]{0,63}$`. Nombra **un intento**:
  una huella y un contenido.
- `revision`: la huella leída **antes** del inventario.
- `title`: texto no vacío, 255 caracteres como máximo.
- `description`: texto o HTML, como en el alta ordinaria. Puede ser `""`.

## Decisión

Todo ocurre en una transacción que toma el bloqueo de escritura **antes de
leer**, con un `UPDATE` de la cuenta y otro del tablero. En SQLite la
transacción ya abre como `IMMEDIATE`. Toda escritura de la lista anterior que
puede agregar cobertura actualiza el tablero: o confirmó antes y se ve, o espera
y se aplica después.

En este orden:

1. **Acceso al tablero** retirado mientras tanto: 404 `board_not_found`.
2. **Recibo con la misma clave** del usuario. Con otros datos (tablero, huella,
   título o descripción): 422 `key_reused`. Con los mismos: la misma decisión.
3. **Huella distinta de la actual**: 409 `evidence_stale`. No hay tarjeta,
   número consumido, evento, aviso ni webhook. Sólo se guarda el recibo del
   rechazo.
4. **Huella vigente**: el alta ordinaria (`board.cards.create!`, publicada, en
   Maybe?), con su evento `card_published` y sus webhooks. El recibo se guarda
   en la misma transacción.

El rechazo es **definitivo** para su clave: una copia atrasada de esa petición
tampoco crea, ni siquiera si el tablero vuelve a quedar igual.

## Respuestas

`201` (`created`) y `200` (`replayed`):

```json
{
  "result": "created",
  "receipt": { "key": "sales:8493159917:1", "outcome": "created", "decided_at": "2026-12-29T07:00:00.000000Z" },
  "card": { "number": 4100, "board_id": "03gx…", "url": "https://…/1/cards/4100" }
}
```

En un `replayed`, `card` es la tarjeta como está ahora: puede estar en otro
tablero accesible.

| Estado | `error` | ¿Creó? | Qué hace el programa |
| --- | --- | --- | --- |
| 201, 200 | — | Sí, una vez | Sigue con `card.number`. |
| 409 | `evidence_stale` (con `receipt`) | No, y esa clave nunca creará | Lee todo otra vez, decide otra vez, usa **otra clave**. |
| 410 | `card_unavailable` | Sí, antes | La tarjeta se borró o ya no es accesible. No crea otra: pide revisión. |
| 422 | `invalid` (con `details`) | No | Corrige el programa. |
| 422 | `key_reused` | No con estos datos | La clave ya nombra otro intento. Error del programa. |
| 400, 413, 415 | — o `invalid_json`, `body_too_large`, `json_required` | No | Corrige el programa. |
| 401, 403, 404 | según el caso | Esta petición no | Sin permiso, cuota de archivos llena o sin acceso. Se detiene. En un reintento **no se sabe** si creó la anterior: al recuperar el acceso, repite la misma petición. |
| 503 | `busy` (con `Retry-After`) | **No se sabe** | Repite la **misma** petición. |
| Otro 5xx, corte, tiempo agotado | — | **No se sabe** | Repite la **misma** petición. |

`GET …/conditional_cards/:key`: 200 con `receipt` (y `card` si creó); 410
`card_unavailable`; 404 `receipt_not_found`. Un 404 **no** prueba que no se
creó: la petición puede seguir en curso. Sólo repetir el `POST` lo decide.

## Uso desde un programa

1. `GET card_evidence`. Guarda `revision` y `cards`.
2. Lee la lista de cada estado, todas sus páginas, hasta que la respuesta no
   traiga `Link: …; rel="next"`. Lee los comentarios que necesites.
3. **Compara los números leídos con `cards`, estado por estado.** Deben ser los
   mismos conjuntos. Si no lo son, algo cambió durante la lectura (una tarjeta
   puede saltar de página cuando otra desaparece): vuelve al paso 1.
4. Decide: duplicados, cupo, fuentes. Lee por última vez las fuentes externas.
5. Elige una clave nueva y **guarda en disco la petición completa** antes de
   enviarla. Después, `POST`.
6. Sin respuesta clara, repite la misma petición, también después de reiniciar
   el programa. Cada respuesta que llega decide: la espera termina con la
   primera.
7. Con 409, vuelve al paso 1 con un límite de vueltas por ejecución. Al
   agotarlo no hay nada pendiente: el intento quedó rechazado.

Para mover la tarjeta creada a una columna usa
[`conditional_moves`](conditional-moves.md) con `from_column_id: null`.

### Ejemplo

```bash
api="$FIZZY_URL/$ACCOUNT"
auth=(-H "Authorization: Bearer $FIZZY_TOKEN" -H "Accept: application/json")

revision=$(curl -fsS "${auth[@]}" "$api/boards/$BOARD/card_evidence" | jq -r .revision)
jq -n --arg r "$revision" '{key: "demo:1", revision: $r, title: "Rediseño", description: "<p>Fuente</p>"}' > request.json

post() { curl -sS -w '\n%{http_code}\n' "${auth[@]}" -H "Content-Type: application/json" --data-binary @request.json "$api/boards/$BOARD/conditional_cards"; }
post   # 201 created
post   # 200 replayed, la misma tarjeta

# El alta cambió el tablero: la huella anterior ya no sirve.
jq '.key = "demo:2"' request.json > next.json && mv next.json request.json
post   # 409 evidence_stale
post   # 409 evidence_stale, el mismo recibo
```

## Por qué no `Idempotency-Key`

El alta ordinaria ya honra `Idempotency-Key`, pero no basta para este contrato.
En el despliegue está desactivada (`config/idempotency.yml`), y un servidor que
no la honra crea sin avisar. Su marca vive una hora en la caché y puede quedar
en «resultado desconocido» para siempre. Aquí la clave va en el cuerpo y el
recibo vive en la base, en la transacción que decidió. El encabezado se ignora
en esta ruta, y se rechaza con 400 si el servidor anuncia que lo honra.

## Límites

- No hay transacción con otros sistemas. Una fuente externa queda como estaba en
  la última lectura del programa. La condición tampoco impide que alguien edite
  el tablero después del alta.
- Fizzy no decide qué es un duplicado, un cupo o una referencia informativa.
- La huella usa `updated_at`, con microsegundos. Una escritura directa en la
  base que no lo actualice no se ve.
- Con réplicas de lectura, una lista puede venir atrasada respecto a la huella.
  Este contrato supone una sola base, como el Fizzy de la caja.
- El costo crece con las tarjetas del tablero, dentro del bloqueo de escritura:
  unos 19 ms más con 5000 tarjetas.
- Los recibos se borran con el tablero, no con la tarjeta. Las exportaciones no
  los incluyen.
- La ruta de MySQL (bloqueo de fila por el `UPDATE`) no tiene prueba local.
