# Uso por suscripción — Fizzy Custom 4109

Base: `2ffd278544e0da41f141149c142fd22c52c9a4da`. Contrato:
[`docs/subscription-usage.md`](../subscription-usage.md).

## Verificación previa

1. **Fizzy no tenía esta vista.** Ninguna ruta ni modelo leía la cuota.
2. **Dédalo no la ofrecía por HTTP.** Sin credencial, `/work-map` responde 401 y
   `/quota`, 404. La cuota sólo salía por `dedalo quota status`. La ruta es
   Dédalo #4114; esta tarjeta consume su contrato.
3. **El mapa ya resolvía la lectura acotada** (plazo, tamaño, token). Se extrajo
   a `DedaloSource`; sus pruebas pasan sin cambios.

## Autoría antes de editar pruebas

Archivos nuevos. Ninguna prueba existente cambia de aserción ni se retira.

### `test/models/subscription_usage_test.rb`

- **Contrato:** sólo la evidencia vigente agota; un límite de modelo no agota la
  cuenta; desconocido no es cero; una medición vencida no es actual; la reserva
  no es un agotamiento.
- **Regresión:** juzgar por `status` en vez de por fecha; tomar el fin de la
  evidencia como renovación.
- **Cobertura:** ninguna anterior. **Seam:** el reloj.

### `test/models/subscription_usage/snapshot_test.rb`

- **Contrato:** lista cerrada de claves y valores. Una suscripción fuera de
  contrato se descarta entera y se cuenta; un sobre distinto se rechaza.
- **Regresión:** dejar pasar un correo, una ruta o un porcentaje imposible.
- **Cobertura:** ninguna anterior. **Seam:** ninguno.

### `test/models/subscription_usage/source_test.rb`

- **Contrato:** una petición por minuto, 15 s tras un fallo, un lector a la vez;
  401, 403, 429, plazo y respuesta inválida tienen nombre y conservan lo último.
- **Regresión:** estampida; borrar lo guardado al fallar; nombrar el token.
- **Cobertura:** `work_map` cubre el HTTP común. **Seam:** WebMock y un
  `MemoryStore`: el caché de prueba es `:null_store`.

### `test/controllers/subscription_usages_controller_test.rb`

- **Contrato:** 403 del servidor a un miembro en las tres rutas; los tres
  proveedores siempre; cada estado con su texto; rojo sólo con límite vigente;
  ninguna acción que cambie algo; un dato fuera de contrato no llega al HTML.
- **Regresión:** ocultar el enlace sin cerrar la ruta; un menú guardado que
  ignora el cambio de rol; un marco con `src`.
- **Cobertura:** ninguna anterior. **Seam:** un archivo de muestra, que
  producción ignora.

### `test/system/subscription_usages_test.rb`

- **Contrato:** indicador, resumen y detalle con el teclado; «Actualizar» en su
  lugar sin perder el foco; el rojo se quita si no se puede volver a leer; 390 px
  sin desborde.
- **Regresión:** encontrada al escribirla: con `src` en el marco, Turbo rechaza
  la respuesta y vacía la página. Las pruebas de controlador no lo ven.
- **Seam:** se sustituye `fetch` y se atrasa la fecha del marco en una prueba.

## Sensibilidad (cambios temporales controlados)

Sobre las 48 pruebas de modelo y controlador; con el código final, 0 fallos.

| Cambio | Resultado |
| --- | --- |
| Quitar el control de administrador | 1 fallo |
| Un límite vencido sigue vigente | 1 fallo |
| Un fallo borra lo guardado | 1 error |
| Un límite de modelo agota la cuenta | 1 fallo |
| Una medición vencida se da por actual | 2 fallos |
| Esperar el turno de lectura en vez de seguir | la prueba se bloquea |
| Una ventana renovada conserva su número | 2 fallos |
| El marco lleva `src` | 1 fallo |

Tras la primera revisión, con PASS, se agregaron tres casos: una ventana agotada
sin alcance conocido no agota la cuenta; el detalle de una cuenta explica el
fallo cuando no hay lectura guardada, en vez de 404; una página de error del
servidor no saca a la persona del panel (sin la corrección, 1 fallo).

## Suite de sistema (el CI no la incluye)

Dos partes a la vez, cada una con un proceso y su propia base: 171 casos. La
única prueba de este cambio que falló tenía una carrera propia: atrasaba la fecha
antes de terminar la primera carga del indicador. Corregida, cuatro repeticiones
sin fallos.

`ai_suggestion_test.rb` falla según el orden, también sin el indicador: con
`--seed 31563` falla la misma prueba (`IME and Shift do not accept`) con y sin
él. Con el archivo aislado y otra semilla, pasa. No se corrige aquí.

## Lo que no se verificó

- La lectura real: exige Dédalo #4114 instalado y este cambio desplegado. Los
  datos de estas pruebas y de las capturas son inventados.
- AGY con datos: su fuente es Dédalo #4110. Hoy sale «No disponible».
- MySQL: la vista no usa tablas propias.
