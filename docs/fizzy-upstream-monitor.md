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
