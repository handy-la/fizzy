# Pruebas de la sincronización con 30 commits de Basecamp

Base de Handy: `414f6de1955dc5f9e2ef9a3d8d29e58b18674702`.
Punta de Basecamp: `ddb925dc1fccc7c793346fef78bae8bd07bc689b`.
El merge conserva las pruebas anteriores de Handy. Los siguientes contratos
cubren los casos que llegan de Basecamp y los ajustes necesarios en el fork.
El despliegue de Handy conserva el comportamiento previo de las altas: la
configuración sólo activa `Idempotency-Key` en pruebas. Handy #3892 sigue la
activación y los cambios adicionales del mecanismo.

| Pruebas | Contrato y dueño | Regresión que detectan y cobertura anterior |
| --- | --- | --- |
| `test/controllers/idempotency_keys_{api,coverage}_test.rb`, `test/models/idempotent_request{,_/entry_store,_/key}_test.rb` | Los POST JSON con clave devuelven el mismo registro o estado. Si hubo un fallo posterior a una escritura confirmada, conservan el marcador. La clave distingue solicitud, cliente y cuenta. Dueños: `IdempotencyKeys`, `IdempotentRequest`, `Key` y `EntryStore`. Fronteras: respuesta HTTP, rutas de alta, reloj y persistencia del marcador. | Quitar el límite de edad, reclamar la clave dos veces, perder el marcador en un fallo o ignorar cambios en el cuerpo incumple las respuestas y conteos. Las pruebas anteriores de controladores cubren altas y permisos. El token Handy de comentarios cubre sólo una ruta. |
| `test/controllers/idempotency_keys_api_test.rb`, dos casos de producción de Handy | Usando la configuración de producción, dos POST JSON con la misma cabecera crean dos registros y la respuesta carece de `Idempotency-Key-Honored` incluso si se pidió anunciarla. Dueños: `IdempotentRequest.honors?` y el middleware `IdempotencyKeysHonored`. Fronteras: configuración de arranque, HTTP y base de datos. | Si se reclaman marcadores, la segunda alta se deduplica. Si el anuncio sigue activo por su opción anterior, la respuesta afirma soporte. Las pruebas de Basecamp sólo cubren el anuncio y los controles por acción con la función activa. Los casos nuevos usan `config_for` y el ayudante de configuración existente. |
| `test/models/webhook/tls_test.rb` | Una entrega usa el cliente HTTPS que verifica el certificado y entrega a Surfguard la política de redes del despliegue. Frontera: conexión local y resolvedor simulado. | Omitir la política incumple la expectativa del resolvedor. Los casos de entrega no prueban el certificado que usa el cliente. El test conserva la simulación DNS existente y actualiza su firma. |
| `test/models/account/import_test.rb` | El barrido de importaciones fallidas retira la cuenta temporal y sus cargos cuando tiene adjuntos. Dueño: `Account::Import.cleanup`. Frontera: tablas de la cuenta, importación y entradas de almacenamiento. | Dejar los adjuntos o cargos bloquea completar el barrido. El caso de limpieza previo usa cuentas sin adjuntos. Se conserva el caso de Basecamp y se comprueba la tabla de cargos de Handy. No requiere un seam. |
| `test/system/details_styling_test.rb` | El marcador gira al abrir el bloque y el cuerpo queda alineado con el texto del resumen. Dueño: `app/assets/stylesheets/lexxy.css`. Frontera: navegador y geometría de los elementos. | Quitar la imagen del marcador o su sangría rompe el contrato. Las pruebas previas cubren la edición de texto, sin verificar la presentación del bloque. No requiere un seam. |
| `test/integration/oauth_{authorization_prompt,authorization_switch,audience}_test.rb` | La autorización respeta las opciones de inicio de sesión y conserva la cuenta, audiencia y permisos correctos al reanudar. El correo sugerido aparece en el formulario y queda fuera de la URL de inicio de sesión. Dueños: controladores de autorización, cambio de cuenta y sesión. Frontera: flujo HTTP y formulario. | Ignorar `prompt=login` muestra directamente el consentimiento, o quitar el correo guardado deja vacío el formulario. Las pruebas anteriores de OAuth cubren audiencias y el cambio de cuenta sin esas opciones. |
| Caso de una solicitud OAuth ordinaria por encima del presupuesto de login_hint | Un GET válido sin `prompt` ni `login_hint` que cabe en la sesión preserva el destino y sus parámetros durante el inicio de sesión. Dueños: `Oauth::AuthorizationsController` y el redirect de autenticación. Frontera HTTP, formulario de cambio de cuenta y cookie de sesión real. | Aplicar el límite más estricto de las opciones nuevas pierde el destino. Los casos existentes cubren login_hint y el descarte de una solicitud ordinaria demasiado larga. Los casos nuevos usan la autenticación y el formulario existentes, sin un seam. |
| `test/{initializers/surfguard,models/surfguard_policy,models/oauth/client_metadata/fetcher,models/push/subscription,models/webhook/delivery}_test.rb` y `saas/test/lib/{surfguard_deploy,production_secrets}_test.rb` | Los clientes salientes aplican la política de redes del despliegue junto con la predeterminada. La configuración de SaaS entrega esa política a cada rol. Fronteras: inicialización, selección de IP, entrega simulada, manifiesto y asignación de variables. Dueños: inicializador Surfguard, fetcher OAuth, suscripciones, entregas y manifiestos SaaS. | Quitar la política de una rama de resolución o de un rol deja una decisión o variable sin la configuración del despliegue. Las pruebas anteriores cubren los rechazos predeterminados, entrega y secretos existentes. |
| `saas/test/integration/read_your_writes_test.rb` y `saas/test/lib/deployment/{fresh_after_answer,fresh_after_gtid,read_your_writes}_test.rb` | Una lectura con token sólo afirma frescura de la conexión que responde. Se conserva la ruta de caída y su presupuesto. Las respuestas obsoletas quedan fuera de caché. Dueños: `Deployment::DatabaseResolver`, `FreshAfter` y su contexto y middleware. Fronteras: HTTP, réplica MySQL y cabeceras. | Omitir la comprobación de la conexión o dejar una cabecera de caché en una respuesta obsoleta incumple el contrato. La prueba anterior de `TransactionPinning` cubre sólo la espera y caída de la sesión heredada. |
| `test/lib/rails_ext/active_record_sql_redaction_test.rb` | El inventario de columnas con nombres sensibles conserva las excepciones propias de Handy y clasifica las claves internas de Solid Cache. Dueño: el filtro de datos SQL. Frontera: inventario del esquema. | Sobrescribir cualquiera de las dos listas deja columnas sin clasificar. Las demás pruebas de SQL comprueban valores redactados y no enumeran todas las columnas. |
| Caso nuevo de `test/system/private_offline_cache_test.rb` | El navegador no guarda una página de consentimiento OAuth con parámetros en Cache Storage. Dueño: el service worker de Handy. Frontera: navegación real y claves de caché del navegador. | Almacenar HTML OAuth en el worker hace que aparezca esa URL. Las pruebas existentes cubren tarjetas, JSON, adjuntos, sesión y assets públicos, pero faltaba consultar el almacenamiento después del consentimiento. |

Ningún contrato requiere un seam productivo nuevo para pruebas.
`IdempotencyTestHelper` prepara una tabla temporal de Solid Cache y conecta
el mismo almacén que producción. Las pruebas de DNS simulan la resolución
existente, sin peticiones a destinos reales.

## Integración con Handy

- El inicializador de `TransactionPinning` espera a que se carguen las
  extensiones y se registre `DatabaseRoleLogger`. Se declara después de los
  demás inicializadores del motor para que el orden implícito de Rails no
  retrase la configuración que debe ejecutarse antes de Active Storage.

- Exportaciones: el alta con clave sigue dentro de `Export.start_for`; sus
  locks y cuotas se conservan. La prueba de reintento tras alcanzar la cuota
  y los casos de admisión anteriores verifican pasos distintos del mismo POST.
- Cargas: la prueba de Basecamp ahora cuenta el blob y la reserva. El caso
  nuevo comprueba por HTTP que la URL de un reintento funciona dentro de la
  vigencia original y queda inutilizable después. Las pruebas anteriores de
  cuotas y vencimiento no reenviaban la solicitud con la misma clave.
- Worker: los casos nuevos de Basecamp en `pwa_controller_test.rb` y
  `service_worker_rules_test.rb` fijaban los selectores de Turbo Offline y
  esperaban que otras páginas entren a su caché. Esas expectativas no aplican
  al worker de Handy. El merge conserva la prueba propia del controlador y
  sustituye la aserción de OAuth con el caso de navegador indicado arriba.
  El riesgo de omitir una regla de caché queda cubierto por esa prueba y por
  `PrivateOfflineCacheTest` y `OfflineCacheTest`, que verifican assets
  públicos, páginas privadas, cambios de sesión y solicitudes sin red.
- Réplica: los cuatro casos heredados de Handy #965 conservan su archivo y
  su seam para simular GTID. Las sesiones anteriores a la actualización usan
  ese control hasta recibir una respuesta con Fresh-After. La autenticación y
  la autorización siguen leyendo del writer.

## Evidencia

Intérprete de mise Ruby 4.0.10, `SAAS=false BUNDLE_GEMFILE=Gemfile`,
`PARALLEL_WORKERS=1`. Base exportada con `git archive`, con sus propias
bases SQLite, bundle y `RAILS_ENV=test bin/rails db:prepare`.

- **Configuración del fork, RED/GREEN.** Se ejecutó `bin/rails test
  test/controllers/idempotency_keys_api_test.rb -i '/Handy_production/'` con
  los dos casos nuevos sobre `df242ce3c9bb1627a8787267b71bde2062197627`
  y los tres commits restantes integrados, antes del cambio de configuración.
  Salida 1, 2 fallos de contrato: se creó una tarjeta en vez de dos y se
  anunció soporte. Ambos pasan en el conjunto integrado.
- **API RED.** En la base de Handy se ejecutó `bin/rails test
  test/controllers/idempotency_keys_api_test.rb --verbose`, con los 38 casos
  que activan la función. La copia integró el generador UUIDv7 del ayudante
  y usó la ventana de una hora del merge. Salida 1, 27 fallos de contrato,
  9 pruebas en verde y 2 errores por la ausencia del almacén en los casos
  de marcador en curso y commit cuyo resultado se desconoce. Entre los fallos
  están la repetición de tarjetas y comentarios, los 410 por antigüedad o
  caducidad, la URL de carga, los rechazos por cuerpo distinto y el anuncio.
  Los casos en verde incluyen el rechazo por permisos y los POST sin clave.
- **OAuth RED.** `bin/rails test
  test/integration/oauth_authorization_prompt_test.rb --verbose` en la base.
  Salida 1, 55 pruebas, 42 fallos de aserción, cero errores y 13 verdes.
  En la copia se adaptó el nombre de la constante de longitud y la etiqueta
  del botón del caso de logs. Los fallos abarcan pedir identificación,
  mostrar el correo sugerido, retomar el consentimiento para la identidad
  correcta y mantener los límites de la solicitud. Los casos en verde
  incluyen negar el consentimiento y completar el cambio de cuenta.
- **OAuth ordinario, RED/GREEN.** `bin/rails test
  test/integration/oauth_authorization_prompt_test.rb
  -i '/sign-in_resumes_an_ordinary_authorization/'`. En la base Handy
  `414f6de19`: salida 0, una prueba con 17 aserciones. Sólo se sustituyó
  en la copia el nombre del límite que aún no existía en la base.
  En `4182fa3e7a8b5a27f4c660e53a2b85fbf52c8ca2`: salida 1. La URL
  válida, mayor a 1 600 bytes en JSON y menor a 2 000 como URL, quedó
  ausente en la sesión. Con el ajuste, la autorización se reanuda y conserva
  el estado. El mismo almacén de cookies de Rails mide el caso legado sin
  escribir una cookie adicional y conserva margen para el inicio de sesión.
  El segundo caso, `-i '/switching_accounts_resumes_an_ordinary_authorization/'`,
  pasa en la base con 20 aserciones. Falla en
  `f374cdd9772d1f9e5ef704b1a86c6dd482abd3b5` con 400 al enviar el formulario
  de cambio de cuenta. Ahora el mismo control se aplica al hacer el POST y
  mide la sesión nueva antes de cerrar la anterior. Los dos archivos completos
  pasan con 66 pruebas, 838 aserciones y cero fallos.
- **OAuth con consentimiento explícito, RED/GREEN.** `bin/rails test
  test/integration/oauth_authorization_prompt_test.rb
  -i '/sign-in_resumes_consent_requested/'`. El caso pasa en la base de
  Handy con 17 aserciones. En `e5e6d287e21f6a6fc3880968b8cb73400dce8245`
  falla porque el GET con `prompt=consent` deja el destino vacío. Ahora
  todos los flujos contrastan el tamaño de la sesión que se escribirá
  con el presupuesto de Rails. Se retiene el límite anterior de 2 000 bytes
  de URL. Los casos con el correo más largo siguen comprobando el tamaño
  de la cookie, el destino y el correo. Los casos de rechazo ahora usan
  una URL que supera ese límite. Pasaron 67 pruebas de OAuth y cambio de
  cuenta, con 855 aserciones y cero fallos.
- **Importaciones.** La prueba de limpieza con adjuntos importada de Basecamp
  pasa también en la base de Handy, que ya retira esos cargos. Demuestra que
  integrar el cambio en el borrado de la cuenta temporal conserva ese contrato.
- **GREEN.** `bin/rails test test/controllers/idempotency_keys_api_test.rb
  test/controllers/idempotency_keys_coverage_test.rb
  test/models/idempotent_request_test.rb
  test/controllers/active_storage/direct_uploads_controller_test.rb
  test/integration/oauth_authorization_prompt_test.rb
  test/models/account/import_test.rb test/models/webhook/tls_test.rb`.
  Salida 0, 185 pruebas, 1 452 aserciones y cero fallos.
- **Navegador RED/GREEN.** `bin/rails test
  test/system/details_styling_test.rb` sobre la base con los dos casos
  de Basecamp. Salida 1, dos fallos: faltaban el marcador y la sangría.
  En el merge, con Chromium, `bin/rails test
  test/system/details_styling_test.rb test/system/private_offline_cache_test.rb
  -i '/details_block|authorization_pages_stay_out/'`. Salida 0, 3 pruebas,
  31 aserciones y cero fallos.
- **Excepciones RED.** La prueba del worker confirma conducta que el fork ya
  ofrecía. La lista de excepciones SQL y los ficheros de configuración fijan
  contratos nuevos de las dependencias. En idempotencia, las capas que
  preceden al POST (almacén y parser) aún no existían en la base: se verifican
  sus contratos y estados con la implementación importada. Las pruebas
  nuevas de política de Surfguard requieren la API de configuración que
  aporta el merge. Los casos de despliegue y GTID de FreshAfter requieren
  el bundle privado y una réplica MySQL, sin equivalente en SQLite. Se
  mantiene ese límite para la validación de lectura en réplica.
- **Arranque del middleware de réplica, RED/GREEN aislado.** Ruby 4.0.10,
  bundle OSS, prueba `bundle exec ruby ../.context/fizzy-minimo-boot-probe.rb
  "$PWD/saas/lib/fizzy/saas/engine.rb" with [SHA]` desde `fizzy-custom`.
  Ejecuta el inicializador real, los hooks de carga y construcción en la
  colección de Rails, la extensión del repositorio y la inserción en el stack.
  En `54540aeb59503a9f9d70853a8a46c8f18827c4b4`, salida 1 por
  `NoMethodError` en `replica_configured?`. Con el ajuste, salida 0 con
  `with` y `without`. Con réplica se mantiene el orden selector, logger
  y pinning. Sin réplica no se instala el middleware. Hotcell sigue antes de
  la configuración de Active Storage. El bundle privado y las conexiones
  MySQL quedan sin verificar.
- **SaaS.** Se ejecutaron los cuatro casos heredados de
  `saas/test/lib/transaction_pinning_test.rb` con el shim de métricas de
  Handy #965 sobre el bundle OSS. Salida 0, 7 aserciones. El bundle privado
  y un entorno con réplica MySQL no se comprobaron.
