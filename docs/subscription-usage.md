# Uso por suscripción (Fizzy Custom #4109)

`/{cuenta}/subscription_usages` muestra cuánto uso queda en cada suscripción de
Claude, Codex y AGY de esta máquina. Se abre sólo desde
el menú principal. Es una vista de sólo lectura.

La barra de tableros tuvo un indicador que nombraba las suscripciones agotadas.
Se quitó a petición de la persona (Fizzy Custom #4194): un agotamiento se ve
sólo en esta página.

## Fuentes y autoridad

Dédalo mide. `Quota::Broker` conserva las cuentas, las lecturas, los límites y
el historial. Fizzy no mide, no guarda una copia en su base y no provoca un
sondeo: lee lo que Dédalo ya sabe. Nada de esta vista cambia una reserva, un
permiso, una cuenta ni una sesión.

## Contrato de lectura (Dédalo → Fizzy), versión 1

Fizzy hace `GET` con `Authorization: Bearer <token>`. La ruta de Dédalo es
`/quota`, junto a `/work-map` y con su mismo token
([Dédalo #4114](https://hermes.tailbaa835.ts.net:43008/1/cards/4114)). Por eso
una instalación que ya tiene el mapa no necesita otra configuración: Fizzy
cambia `/work-map` por `/quota` en `WORK_MAP_SOURCE_URL` y usa el archivo de
`WORK_MAP_SOURCE_TOKEN_FILE`. `SUBSCRIPTION_USAGE_SOURCE_URL` y
`SUBSCRIPTION_USAGE_SOURCE_TOKEN_FILE` lo sustituyen. Sin dirección o sin token,
la fuente está «no configurada» y no se pide nada.

```json
{
  "schema": 1,
  "generated_at": "2026-12-29T22:27:00Z",
  "reserve_percent": 15,
  "subscriptions": [
    { "provider": "claude", "account": "default", "plan": null,
      "status": "fresh", "error": null,
      "measured_at": "2026-12-29T22:25:45Z", "checked_at": "2026-12-29T22:25:45Z",
      "valid_until": "2026-12-30T01:25:45Z",
      "windows": [
        { "name": "weekly", "model": null, "blocks_account": true,
          "remaining_percent": 89, "exhausted": false, "resets_at": "2027-01-01T06:00:00Z" }
      ],
      "limits": [
        { "model": "fable", "confirmed_at": "2026-12-29T22:00:00Z", "expires_at": "2026-12-29T23:00:00Z" }
      ],
      "credits_in_use": false,
      "banked_resets": { "available": 1, "checked_at": "2026-12-29T22:25:46Z" } }
  ]
}
```

- `reserve_percent`: la reserva operativa de Dédalo, de 0 a 100, o `null`.
- `provider`: `claude`, `codex` o `agy`. `account`: el id de `[[accounts]]`, o
  `default`; es el alias seguro, `[a-z0-9][a-z0-9_-]{0,62}`. Nunca un correo, ni
  la etiqueta `acct-…`, ni el id del proveedor.
- `plan`: texto corto sólo si la fuente lo dice; si no, `null`.
- `status`: `fresh`, `stale`, `error` (hay fuente y falló) o `unknown` (nunca se
  midió o no hay fuente).
- `error`: `null` o un código: `unauthorized` (401), `forbidden` (403),
  `rate_limited` (429), `timeout`, `unreachable`, `login_expired`,
  `identity_mismatch`, `not_configured`, `invalid_response` u `other`. Nunca un
  mensaje, una dirección ni una ruta.
- `measured_at`: cuándo midió la fuente. `checked_at`: último intento.
  `valid_until`: hasta cuándo la medición es actual. Cualquiera puede ser `null`.
- `windows`: la última medición válida **de la misma cuenta**, también cuando
  `status` es `error` o `stale`. Sin medición, `[]`. `remaining_percent` es un
  número de 0 a 100, o `null` si es desconocido; nunca 0 por falta de dato.
  `exhausted` es verdadero sólo si la fuente dice que no queda nada, sin
  redondeo. `blocks_account` dice si agotarla detiene toda la suscripción; una
  ventana de un modelo lleva falso.
- `limits`: los rechazos reales vigentes. `model` es `null` si el límite es de
  toda la cuenta. `expires_at` es el fin de la evidencia, **no** la renovación.
- `credits_in_use`: verdadero, falso o `null` (desconocido). No hay saldo ni
  moneda: Dédalo no los guarda.
- `banked_resets`: la última cuenta conocida de resets guardados, o `null`.

Un objeto con una clave desconocida o un valor fuera de contrato se descarta
entero y se cuenta; nunca se repara. Un sobre con otro esquema se rechaza.

## Permisos

Sólo los dueños y los administradores de la cuenta. El servidor lo comprueba en
las dos rutas (resumen y detalle): un miembro recibe 403 con la
página «Sin permiso», y su menú no lleva la entrada. Es el valor que se anunció en la tarjeta: el uso es de las suscripciones de la máquina,
no de un tablero.

## Lectura, caché y conservación

- Fizzy pide el dato sólo cuando un administrador mira. No hay job ni barrido.
- Una respuesta buena sirve 60 s para todos; un fallo, 15 s. Plazo de 5 s y
  256 KB como máximo.
- Un solo hilo lee por proceso. Los demás no esperan: reciben lo guardado, o
  «Leyendo…» si no hay nada, y la página vuelve a pedir a los 3 s.
- Un fallo no borra la última respuesta buena. Se conserva 24 h y cada dato se
  juzga con su propia fecha.
- El navegador vuelve a leer su marco cada 60 s con la pestaña visible. Si no lo
  logra en 3 minutos, avisa en la página: sin servidor nadie comprueba si la evidencia venció. Un 5xx o un
  429 conserva lo que hay en pantalla; un 403 o el fin de la sesión lo retira.
- «Actualizar» repite esa misma lectura, con la misma caché. No sondea a un
  proveedor ni reinicia una ventana.

## Qué se muestra

El titular de cada suscripción es el primero que se cumple:

1. **Agotada** (rojo): una ventana de toda la cuenta con `exhausted`, hasta su
   `resets_at`; o un rechazo sin modelo, hasta su `expires_at`. Sigue en rojo
   aunque una lectura posterior falle: la ventana no se rellena antes de su
   renovación. Las dos cosas se dicen.
2. **No se pudo leer**, **Dato antiguo** o **No disponible**, sin rojo. Los
   valores anteriores dicen «Quedaba» y llevan su fecha.
3. **Bajo la reserva de Dédalo**: ámbar. No es un agotamiento.
4. **Lectura incompleta**: falta el saldo de una ventana que detiene la cuenta,
   o la ventana ya se renovó y nadie la ha vuelto a medir.
5. **Disponible**.

Una ventana agotada que no detiene la cuenta ni nombra un modelo sale «Agotada»
en su fila, sin agotar nada más: nadie confirmó qué limita. Un límite de un solo modelo se nombra aparte y no agota la cuenta. Un dato desconocido es una caja con texto: nunca 0, un porcentaje ni
una barra vacía. Saldo, moneda y actividad local salen como «No disponible»: la
fuente no los da y Fizzy no los calcula. Las horas usan la zona del navegador y
la nombran.

Los tres proveedores aparecen siempre; uno que la fuente no nombra está «No
disponible» y no detiene a los demás. El alias de la cuenta aparece cuando el
proveedor tiene más de una, o cuando no es `default`.

## Activación

Nada que configurar si el mapa de trabajo ya funciona. Mientras el Dédalo
instalado no tenga `/quota`, la respuesta es 404 y la página da el motivo.

Para verla en desarrollo, `SUBSCRIPTION_USAGE_SOURCE_FILE` lee una respuesta de
un archivo JSON. Producción lo ignora.

Archivos: `app/models/subscription_usage*`, `app/models/concerns/dedalo_source.rb`
(HTTP acotado, compartido con el mapa), `app/views/subscription_usages/`,
`app/helpers/subscription_usages_helper.rb`, `subscription-usage.css` y
`usage_refresh_controller.js`. Pruebas: `docs/test-audits/fizzy-custom-4109.md` y
`docs/test-audits/fizzy-custom-4194.md`.
