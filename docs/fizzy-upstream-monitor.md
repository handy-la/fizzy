# Monitor semanal de basecamp/fizzy (`bin/fizzy-upstream-monitor`)

Una vez por semana, `[monitors.fizzy-upstream]` compara `basecamp/fizzy` con este
fork. Si upstream trae commits que no tenemos, abre **una** tarjeta que los integra.

Sin la marca `deploy-owner` no consulta upstream ni abre tarjetas: el monitor de
Handy sigue a cargo. Una marca inválida es una falla del monitor. La regla
completa está en [fizzy-local.md](fizzy-local.md).

## Reglas que no se adivinan

- **La identidad del hallazgo es el commit más viejo que falta** en la cadena de
  primer padre de `upstream/main`, no la punta. Mientras la tarjeta está abierta,
  upstream puede avanzar sin que se abra otra.
- **Cerrar o posponer la tarjeta sin integrar silencia el monitor** hasta que
  alguien integre esos commits. Para descartar una parte, integra el resto y
  revierte lo que no queremos.
- **La tarjeta nombra los commits sólo por su SHA** (Handy #3440). Un tercero
  escribe el autor, el asunto y el diff, y un agente recibe la tarjeta sin que una
  persona la lea. No agregues `%an` ni `%s`.
- **Un fetch que falla es una falla del monitor** (salida 2). Nunca responde «sin
  cambios».
- **Usa `/usr/bin/ruby`**, no el Ruby de mise. El checkout fuente no confía en
  `.mise.toml` y ahí el `ruby` de los shims se niega a arrancar.

```bash
bin/fizzy-upstream-monitor pending              # lo que falta hoy; no necesita la marca
dedalo --product fizzy-custom monitor run fizzy-upstream --dry-run
```

## Relevo desde Handy

El monitor de Handy y éste consultan los mismos dos repositorios y nombran un lote
igual. **Git es el único cursor**: un commit que ya está en `origin/main` no vuelve, y
uno que falta sigue pendiente aunque nadie sondee. No se copia ningún registro.

| | Handy (origen) | Fizzy Custom (destino) |
|---|---|---|
| Identidad del lote | `upstream-<12 hex del commit más viejo que falta>` | igual |
| Clave de la tarjeta | `mon-fizzy-upstream-<huella>-g1` | igual |
| Marca en la tarjeta | `dedalo:handy:<clave>` | `dedalo:fizzy-custom:<clave>` |
| Dónde busca antes de crear | su tablero | su tablero |
| Ledger, cursor y reservas | `~/.dedalo/handy/monitors/fizzy-upstream/` | `~/.dedalo/fizzy-custom/monitors/fizzy-upstream/` |
| Cuándo produce | siempre que su manifiesto lo declara | sólo con la marca `deploy-owner` |

La marca y el tablero cambian con el producto, así que **ninguno ve la tarjeta del
otro**. Lo que evita dos tarjetas del mismo lote es el orden:

1. **Integra los lotes de Handy.** Ninguna tarjeta `fizzy-upstream` de Handy puede
   seguir sin integrar, tampoco una cerrada o pospuesta. Su merge conserva los
   commits de upstream: un squash los haría volver.
2. **Handy retira su monitor** y ese manifiesto está instalado:
   `dedalo --product handy monitor status` ya no lo nombra. Su monitor no lee la marca.
   Si Handy abrió otra tarjeta mientras tanto, vuelve al paso 1.
3. **Una persona escribe la marca** ([fizzy-local.md](fizzy-local.md)). Entre 2 y 3
   nadie produce y nada se pierde: `bin/fizzy-upstream-monitor pending` lo muestra.
4. **Sondea una vez**, primero con `--dry-run`:
   `dedalo --product fizzy-custom monitor run fizzy-upstream --once`. Un sondeo sin la
   marca también gasta la cadencia: sin `--once`, el primero útil tarda hasta siete días.
5. Comprueba con `monitor status`: una tarjeta en el tablero Fizzy Custom si falta
   algo, ninguna si no.

No borres ni copies `state.json`, `pending/` ni `work/pending-create/` de ningún
producto. Tampoco cambies el nombre del monitor: es parte de la clave. Si una creación
queda sin respuesta, repite el sondeo: Dédalo encuentra la tarjeta y no crea otra.

La reversa sigue el mismo orden: integra las tarjetas de Fizzy Custom, borra la marca y
después Handy declara su monitor.

Evidencia: [test-audits/fizzy-custom-4112.md](test-audits/fizzy-custom-4112.md).
