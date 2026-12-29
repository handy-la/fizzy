# Continuidad del monitor de upstream, de Handy a Fizzy Custom — Fizzy Custom 4112

Base: `2ffd278544e0da41f141149c142fd22c52c9a4da`. Contrato:
[`docs/fizzy-upstream-monitor.md`](../fizzy-upstream-monitor.md#relevo-desde-handy).

**Resultado:** el código del fork no tiene brecha. Este cambio agrega el contrato del
relevo y dos pruebas; no toca el adaptador ni el manifiesto.

## Estado instalado el 29 de diciembre de 2026

Leído con `dedalo monitor status` y los `state.json` de esta máquina, sin escribir.

| | Handy | Fizzy Custom |
|---|---|---|
| Productor | activo | instalado y apagado: no hay marca `deploy-owner` |
| Primer sondeo | 2026-10-03 03:36 UTC | 2026-12-29 04:56 UTC |
| Último sondeo | 2026-12-29 05:46 UTC | 2026-12-29 04:56 UTC |
| Siguiente por cadencia | 2027-01-05 05:46 UTC | 2027-01-05 04:56 UTC |
| Cursor | `8b11d48ea681` | nulo |
| Ledger | 13 lotes, todos con tarjeta | vacío |
| Reservas de creación pendientes | ninguna | ninguna |

- Doce de los trece lotes ya están en `origin/main` (`git merge-base --is-ancestor`).
  Falta `upstream-5c193b9fef5f`: es Handy #4100, 35 commits hasta `8b11d48ea681`.
- El ledger de Handy dice `open` para los trece. No es un error: Dédalo sólo vuelve a
  mirar una tarjeta cuando su lote reaparece, y un lote integrado no reaparece.
- Upstream avanzó a `b666f2b5c97c`, 9 commits más. Faltan 44 en total, con la misma
  identidad: es el mismo lote mientras #4100 no aterrice.

## Ensayo aislado

Reales: el `Monitor::Runner`, el estado, los locks y el proveedor Fizzy de Dédalo
(`bf35d31e`), la CLI `fizzy` 4.0.1, los adaptadores y las tablas del manifiesto de los
dos productos, el servidor Fizzy de esta rama y los commits reales de upstream.
Aislados: la raíz de Dédalo, el HOME, los dos tableros, los dos remotos de git y la marca.
El script y su salida están en la tarjeta 4112.

| Caso | Resultado |
|---|---|
| Convivencia sin marca | Handy abre 1 tarjeta, con la misma clave que la real; Fizzy, 0, y no consulta upstream |
| Replay | sigue 1 en Handy y 0 en Fizzy |
| Marca antes de integrar el lote (orden prohibido) | Fizzy abriría otra tarjeta del mismo lote |
| #4100 integrada y Handy sin monitor | nadie produce; quedan pendientes los 9 commits y no vuelven los 35 |
| Marca, sin `--once` | el sondeo espera 604 500 s |
| Se pierde la respuesta de la creación | el sondeo falla y conserva la reserva; con el tablero caído no crea otra; después adopta la misma tarjeta, en To work y con su etiqueta |
| Upstream avanza con la tarjeta abierta | sigue 1 |
| Lote siguiente, dos procesos a la vez | 1 tarjeta, en el tablero Fizzy Custom |
| Marca borrada | Fizzy deja de producir y conserva su ledger |

En el ensayo #4100 aterriza hasta `8b11d48ea681`. Si aterriza hasta un commit posterior,
el lote siguiente empieza después de ése.

## Límites

- **Un `state.json` borrado abre un duplicado**, en los dos productos. Dédalo busca la
  marca como último párrafo, y la API de Fizzy cierra la descripción con un `</div>`
  después. Comprobado también con el HTML de la tarjeta real #4100. Es un defecto de
  Dédalo (Dédalo #4115); el relevo no borra ese archivo.
- Handy aprueba por adelantado las tarjetas que crea Hermes
  (`[kanban].approved_creator`) y este producto no. La tarjeta del monitor va a esperar
  aquí a que una persona apruebe su especificación. Es política: no se cambió.
- Un ensayo no prueba la operación. El productor efectivo se comprueba después del corte.

## Autoría de pruebas: `test/dedalo/fizzy_upstream_monitor_test.rb`

Dos pruebas nuevas; ninguna existente cambia.

- **Contrato:** tras integrar el lote del productor anterior con un merge, sólo los
  commits posteriores son un hallazgo, con otra identidad; los sondeos sin marca no
  ocultan nada al primero que la tiene.
- **Regresión:** derivar los pendientes del cursor o de la fecha del relevo; guardar un
  cursor mientras el monitor está apagado.
- **Cobertura:** las anteriores prueban cada estado por separado, no el paso de uno a otro.
- **RED:** no hay. Describen conducta que ya era correcta.
- **Seam:** ninguno.
