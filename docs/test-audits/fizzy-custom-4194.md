# Acceso a uso por suscripción sólo en el menú — Fizzy Custom 4194

Contrato: [`docs/subscription-usage.md`](../subscription-usage.md).

La barra de tableros ya no lleva el indicador de uso. Se retiran su ruta, su
controlador, sus vistas y sus estilos: nada más los usaba. La página y la
entrada del menú no cambian.

## Pruebas que cambian

- **Se retiran** las dos pruebas de controlador del indicador: su contrato ya no
  existe. El rojo sólo con límite vigente sigue cubierto en la página.
- **Nueva:** la pantalla principal de un administrador no contiene ningún enlace
  ni marco hacia la vista. Regresión: volver a poner el acceso en la barra.
- **Sistema:** el recorrido empieza ahora en el menú, con un clic. Las demás
  pruebas pierden sólo sus aserciones del indicador.
- **Modelo:** `Report#exhausted` se retira; la prueba de dos cuentas consulta
  `exhausted?` en cada suscripción.
