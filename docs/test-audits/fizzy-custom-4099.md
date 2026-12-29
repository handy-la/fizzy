# Alta condicionada de tarjeta — Fizzy Custom 4099

Base: `800cc4b75594e3ffe5aeb3bcc38ed1cebf34324f`. Contrato:
[`docs/conditional-cards.md`](../conditional-cards.md).

## Verificación previa

1. **El cruce existe.** El alta ordinaria no mira el tablero: la prueba «the
   ordinary creation does not look at the evidence» lo reproduce con código que
   este cambio no toca. Es la reproducción del defecto, no un RED de la
   corrección. En el recorrido HTTP, tres programas que leen y luego crean con
   el alta ordinaria dejaron tres tarjetas por fuente.
2. **Ninguna condición existente basta.** `Card::ConditionalMove` compara el
   origen de una tarjeta. `Idempotency-Key` reconoce una repetición, no un
   tablero cambiado, y está desactivada en el despliegue. `boards.updated_at`
   cambia cuando una persona abre el tablero (`Access#accessed`) y no cambia
   cuando una tarjeta se borra o sale.
3. **`cards.updated_at` sí basta para una tarjeta.** Comentarios, pasos,
   etiquetas, cierre, Not Now, imagen y texto enriquecido la tocan en su
   transacción. La excepción es borrar una columna: vacía `column_id` antes de
   tocar. Por eso la huella nombra también columna, cierre y Not Now.

## Autoría antes de editar pruebas

Tres archivos nuevos y dos entradas en una lista. Ninguna prueba existente
cambia de aserción ni se retira.

### `test/models/board/card_evidence_test.rb`

- **Contrato:** cada escritura que puede cubrir una fuente cambia la huella; lo
  que no cambia las tarjetas del tablero la conserva; cada tarjeta publicada
  aparece una vez, en el estado en que la lista la muestra.
- **Regresión:** quitar un campo de la huella o un `touch: true` de un modelo;
  volver a `boards.updated_at`; un estado que difiere de `Filter#cards`.
- **Cobertura:** ninguna prueba anterior une esos `touch`.
- **Seam:** ninguno.

### `test/controllers/boards/conditional_cards_controller_test.rb`

- **Contrato:** 201, 200, 409, 410, 422 y 503 del contrato; el rechazo no cambia
  ninguna fila de ninguna otra tabla ni encola trabajos; el alta conserva
  autor, evento y webhook; la clave es de su usuario; un recibo no da acceso.
- **Regresión:** no comparar la huella, no guardar el rechazo, resolver la
  tarjeta sin `accessible_cards`, no repetir el control de acceso.
- **Cobertura:** `cards_controller_test.rb` cubre el alta ordinaria, sin cambios.
- **Seam:** `Request#perform` se sustituye sólo en la prueba de `busy`. El
  recorrido HTTP produce ese 503 con un bloqueo real.

### `test/models/card/conditional_creation_concurrency_test.rb`

- **Contrato:** con transacciones reales en varias conexiones, dos altas sobre
  la misma huella dejan una; copias simultáneas de una petición dejan una
  tarjeta; una escritura en curso se espera y vuelve obsoleta la huella; una
  que llega después espera y se aplica después; un fallo antes de confirmar no
  deja nada.
- **Regresión:** comparar antes del bloqueo; guardar el recibo fuera de la
  transacción.
- **Seam:** `create!` del recibo falla una vez, en la última prueba.

### `test/lib/rails_ext/active_record_sql_redaction_test.rb`

Dos entradas en `NOT_SECRET`, con su motivo. La clave es un nombre del
programa, ya visible en la URL del recibo; el digest no autentica a nadie.

## Sensibilidad (cambios temporales controlados)

Sobre las 26 pruebas nuevas; con el código final, 0 fallos.

| Cambio | Resultado |
| --- | --- |
| No comparar la huella | 7 fallos |
| No guardar el rechazo | 3 fallos |
| No repetir el control de acceso | 1 error |
| Resolver la tarjeta del recibo sin acceso | 1 fallo |
| Huella con `created_at` en vez de `updated_at` | 4 fallos |
| Comparar la huella antes del bloqueo | 2 fallos de concurrencia |

Suite completa, modo OSS y SQLite, cuatro procesos: 3653 casos, 21412
aserciones, 0 fallos, 0 errores, 5 omisiones.

## Recorrido HTTP aislado

Servidor en modo producción con tres procesos de Puma, sobre una copia del
commit y una base temporal con 135 tarjetas en tres estados. 21 de 21:

- el inventario leído de la lista, dos páginas por estado, es igual a la huella;
- dos altas a la vez: un 201 y un 409; seis copias a la vez: una tarjeta;
- conexión cortada después de escribir: 200 y una tarjeta;
- `kill -9` después de escribir y reinicio: el recibo sigue, 200, una tarjeta;
- `kill -9` con la petición detenida en el bloqueo: sin recibo ni tarjeta; la
  misma petición crea una vez;
- bloqueo real de más de cinco segundos: 503 `busy`; la misma petición crea una
  vez;
- un rechazo es igual tras reiniciar;
- tres programas, cuatro fuentes y una persona que comenta: una tarjeta por
  fuente. El control con el alta ordinaria dejó tres por fuente.

## Instalación y reversa, sólo en copias temporales

- Migrar la base creada por el código anterior conserva los datos: la suma de
  todas las tablas es igual antes y después.
- El código anterior funciona sobre la base migrada: revertir no exige deshacer
  la migración.
- `db:rollback:primary` con recibos guardados devuelve el esquema exacto de la
  base y conserva el resto de los datos. Los recibos se pierden: hazlo sólo
  cuando ningún programa tenga una petición sin resolver.

## Costo

Mediana, base temporal, en la caja: con 1000 tarjetas, huella 4 ms y alta
condicionada 18 ms (ordinaria 9 ms). Con 5000, 19 ms y 36 ms (ordinaria 13 ms);
el inventario mide 39 KB.

## Lo que no se verificó

- La ruta de MySQL y las réplicas de lectura.
- El par con el consumidor de Handy Sales #4058: falta su adopción.
