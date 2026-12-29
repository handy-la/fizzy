# El Fizzy de la caja (`bin/fizzy-local`)

Un contenedor de esta máquina sirve los tableros de todos los productos de
Dédalo. Este repositorio puede construirlo y desplegarlo sin leer otro checkout.
Hoy está **apagado**: Handy a Bordo lo despliega hasta el relevo.

## Quién despliega: la marca `deploy-owner`

`dedalo/deploy-owner` lee el archivo `~/.local/share/handy/fizzy/deploy-owner`.
Un solo producto despliega a la vez.

| Marca | `dedalo/rollout` | Monitor de upstream |
|---|---|---|
| No existe | Avanza el checkout e informa que el dueño es otro. No toca el contenedor. | No reporta nada. |
| Dice `fizzy-custom` | Avanza el checkout y despliega si el contenedor sirve otro commit. Si sólo cambiaron documentos o pruebas, no despliega. | Abre la tarjeta. |
| Ilegible o con otro valor | Se detiene. No mueve ni despliega nada. | Falla. No abre tarjetas. |

`bin/fizzy-local deploy` y `backup` también exigen la marca: un despliegue a mano
no la evita. Ningún script escribe ni borra la marca. Una tarjeta tampoco.

## Relevo y reversa

Orden del relevo. Cada paso necesita el anterior:

1. Instala la credencial: `dedalo --product fizzy-custom cred install
   fizzy-fireworks-api-key`. Necesita su referencia de 1Password en
   `[products.fizzy-custom.op]` del registro de Dédalo. No copies el valor a un
   comando, a una tarjeta ni a este repositorio.
2. Handy quita de su manifiesto el canal, el job de CI, el monitor y el repo.
   Ese cambio debe estar instalado en esta máquina.
   Antes, cada tarjeta de Handy que integra upstream debe estar integrada: el monitor
   de este producto no la ve y abriría otra. Orden y comprobaciones:
   [fizzy-upstream-monitor.md](fizzy-upstream-monitor.md#relevo-desde-handy).
3. Una persona escribe la marca:
   `echo fizzy-custom > ~/.local/share/handy/fizzy/deploy-owner`.
4. El siguiente rollout de este producto despliega si hay un commit nuevo.
   Compruébalo con `bin/fizzy-local status`.
   El monitor de upstream necesita además un sondeo con `--once`.
5. Handy conserva su copia de `fizzy-fireworks-api-key` hasta ese primer
   despliegue: el contenedor actual todavía monta el archivo de Handy.

Reversa: integra primero las tarjetas de este producto que traen upstream; el monitor
de Handy no las ve. Después borra la marca: este producto deja de desplegar en el
siguiente rollout. El contenedor sigue con su versión actual. Al final, Handy recupera
su canal y su monitor.

## Qué hace `deploy`

1. Comprueba la marca, la instancia, el contenedor, el checkout y las credenciales.
2. Construye la imagen. El contenedor anterior sigue en servicio.
3. Detiene Fizzy y archiva `storage/` en `backups/fizzy-deploy-<fecha>.tar.gz`,
   con su SHA-256. Después de un despliegue comprobado conserva los cinco más nuevos.
   Un reintento del mismo commit no crea otro respaldo: el útil es el anterior a esa
   imagen.
4. Crea el contenedor con la imagen nueva. Es el único reinicio.
5. Espera un 200 local, de Mailpit y por Tailscale. Compara la etiqueta
   `la.handy.source-commit` del contenedor con el commit construido.

Si algo falla mientras Fizzy está detenido, o si el plazo de Dédalo lo interrumpe,
vuelve a arrancar el contenedor anterior con su imagen anterior. Si falla la imagen nueva, no hay
reversa automática: Fizzy pudo migrar la base. El mensaje nombra el respaldo.

`deploy` se niega, sin construir ni detener nada, si:

- La raíz no tiene `storage/production.sqlite3` y `production.env`. Una raíz vacía
  crea una instancia nueva: contesta 200 y rechaza cada token (Handy #456).
- El contenedor existente monta otro `storage/`.
- El checkout no está limpio, en `main` y en el commit que Dédalo probó.
- Falta una credencial, o la puede leer otro usuario.

```bash
bin/fizzy-local status   # dueño, revisión, salud y contenedores; sólo lee
bin/fizzy-local logs
bin/fizzy-local backup   # detiene Fizzy cerca de un minuto; nunca se poda
bin/fizzy-local deploy
```

## Nombres que no cambian

Un nombre nuevo crea un segundo contenedor sobre la misma base.

| Cosa | Valor |
|---|---|
| Proyecto de Compose | `handy-fizzy-local` |
| Imagen | `handy-fizzy-local:latest` |
| Etiqueta de la revisión | `la.handy.source-commit` |
| Puertos locales | 3008 (Fizzy), 8026 (Mailpit) |
| Puertos de Tailscale | 43008 (Fizzy), 48026 (Mailpit) |
| Raíz de datos | `~/.local/share/handy/fizzy` |

Correo: `smtp.env` de la raíz define `FIZZY_SMTP_*`. Sin ese archivo, el correo
queda en Mailpit. Las credenciales se montan como secretos del contenedor desde
`~/.dedalo/fizzy-custom/credentials/fizzy-fireworks-api-key` y
`~/.dedalo/machine/credentials/work-map-token`.

## Tiempos

Medidos el 28 de diciembre de 2026, sin desplegar. Las fuentes son los registros
de los despliegues de Handy de esta misma imagen, el historial de BuildKit y las
fechas de los respaldos.

| Paso | Medido | Fuente |
|---|---|---|
| Construcción normal | 10 a 14 s | `docker buildx history ls`, 4 construcciones |
| Construcción con gemas nuevas | 48 a 93 s | registro del rollout de Handy, 6 de 66 |
| Construcción con paquetes nuevos | 103 a 125 s | el mismo registro, 5 de 66 |
| Respaldo de 2.9 a 3.0 GB | 58 a 61 s | creación y último cambio de 5 archivos |
| CI de `main` | 44 s | muestra del rollout de este producto |

El peor caso suma 125 s de construcción, 30 s para detener, 61 s de respaldo y 400 s de
esperas de salud: 616 s. `install_reserve_seconds = 750` lo cubre, y
`deadline_seconds = 1500` deja el resto para esperar la CI. El respaldo crece con
`storage/`: mídelo otra vez cuando pase de 9 GB. El plazo no puede pasar de 1790 s,
porque el rollout corre cada 30 minutos.

Las pruebas están en `test/dedalo/`. Usan Docker, Tailscale y curl simulados, y
una raíz de datos temporal.
