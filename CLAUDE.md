# Fizzy

Responde únicamente en español técnico simplificado (equivalente al estándar ASD-STE100).

Fizzy is a kanban-style project management and issue tracker: cards move
across columns on boards, with comments, mentions, and assignments.

These instructions are defaults with reasons, not law — when the code in
front of you disagrees, take the better path and flag the conflict; invariants
(data loss, security, CI gates) are surfaced, not overridden. Attack your own
diff before calling it done.

## Deploy

Default branch: `main`

Self-hosted deploys run Kamal against `config/deploy.yml` — see `docs/kamal-deployment.md`.

El Fizzy de la caja no usa Kamal: `dedalo/rollout` llama a `bin/fizzy-local deploy`,
sólo si la marca `deploy-owner` de la raíz de datos dice `fizzy-custom`. Sin la
marca, Handy lo despliega. No escribas ni borres la marca, y no cambies el proyecto
de Compose, la imagen, la etiqueta ni los puertos: un nombre nuevo crea un segundo
contenedor sobre la misma base. Contrato, relevo y tiempos: `docs/fizzy-local.md`.

Un script que Dédalo corre en el checkout fuente no puede usar el Ruby de mise: ahí
nadie confió en `.mise.toml` y el shim se niega a arrancar. Usa bash o
`/usr/bin/ruby`. Ejemplo: `docs/fizzy-upstream-monitor.md`.

## Shells with another Ruby

A shell may enter this checkout with RVM already active. `bin/setup`
clears inherited Ruby/Bundler variables and `bin/dev` re-enters through the Ruby
pinned by mise. Do not remove that boundary: mixing RVM native extensions with
the mise Ruby fails later as an unrelated OpenSSL or psych activation error.

Run tests through `mise exec` too, after clearing inherited Ruby/Bundler
variables. For `test/dev-port-test`, select Ruby before entering its temporary
sandboxes: a Ruby shim resolves configuration from the sandbox's directory,
which can change the selected Ruby or fail its trust check. Evidence and commands:
`docs/test-audits/handy-610.md`.

Al recargar SQLite de prueba, `db:schema:load` sobre una base existente puede
fallar con `search_records_fts already exists`. Reconstruye las bases de prueba
con `RAILS_ENV=test bin/rails db:drop db:create db:schema:load`, bajo el Ruby
seleccionado por mise. Evidencia: `docs/test-audits/handy-933.md`.

## La seguridad del fork es del upstream

Este fork es una herramienta interna de Handy, sin exposición a internet. No
hagas mejoras de seguridad aquí: se hacen en el Fizzy original (basecamp/fizzy)
y llegan al fork con sus actualizaciones. La auditoría semanal de seguridad no
escanea este repositorio (Handy #1206). Un hallazgo de seguridad sobre el fork no
se trabaja en una tarjeta de este producto. Un fallo funcional sí.

## SaaS mode

For local agent work, `tmp/saas.txt` is the checkout-level SaaS switch used by `bin/setup`. When present, read `saas/AGENTS.md` before continuing. Otherwise, do not apply its instructions.

`purestorage` verifica el certificado y usa un bucket por entorno. Beta antes
compartía producción: prepara su migración y una CA confiable antes de desplegar.
Procedimiento y rotación: [`docs/saas-storage-tls.md`](docs/saas-storage-tls.md).

## Multi-tenancy is URL-based

Accounts get a decimal `external_account_id` URL prefix (`/{account_id}/boards/...`).
`AccountSlug::Extractor` middleware sets `Current.account` and moves the slug
from `PATH_INFO` to `SCRIPT_NAME`, so Rails behaves as if mounted at that
path — route helpers and request specs that assume a bare root will mislead
you. Domain records are account-scoped; identity, session, and authentication
records are the global exceptions. Background jobs serialize and restore
`Current.account` themselves.

A global `Identity` (email-based) can hold `Users` in multiple accounts, so
an email address is not a single account membership. Board access is per-user
`Access` records.

Los borradores sólo son visibles para su creador o un administrador con acceso
al tablero. Usa `User#accessible_cards`, que aplica `Card.visible_to(user)`;
no uses `board.cards` para resolver una tarjeta por número recibido. El filtro
usa el dueño de la asociación, no `Current.user`, porque también se usa en
exportaciones y Cable. Política y evidencia: `docs/test-audits/handy-938.md`.

La revocación de `Access` borra las notificaciones del tablero en su misma
transacción; el job de limpieza sigue como defensa secundaria. Filtra las
colecciones con `Notification.accessible` y vuelve a comprobar `accessible?`
antes de renderizar un aviso o enviarlo por push. La comprobación consulta
el acceso del destinatario en la base: una asociación o un fragmento cargado
antes de revocar no autoriza la entrega. Un push en cola cuyo aviso fue borrado
se descarta al deserializar. Evidencia y límites: `docs/test-audits/handy-924.md`.

Con réplica, la sesión, la identidad, el usuario, su rol, staff y el estado
de la cuenta se leen en el writer (`ApplicationRecord.with_writing_role` en
`Authentication` y `Authorization`): otra sesión puede revocar y la réplica
no lo sabe. Si `TransactionPinning` no confirma la réplica (vence o falla),
toda la solicitud va al writer. Evidencia: `docs/test-audits/handy-965.md`.

## UUID primary keys

All tables use UUIDv7 keys, base36-encoded to 25 characters. Fixture UUIDs
are generated to sort older than any runtime record, so `.first`/`.last`
stay deterministic in tests — don't "fix" ordering by comparing insertion
order to id order.

Los UUIDv7 de ejecución pueden invertir el orden dentro del mismo milisegundo.
Una prueba de cursor debe usar IDs con orden explícito. Este tipo `Uuid` espera
25 caracteres base36; `cast` no convierte un UUID con guiones. Usa datos base36
o `ActiveRecord::Type::Uuid.hex_to_base36` sobre los dígitos hexadecimales.
Pasar UUIDs con guiones puede truncarlos al mismo valor al guardar.

## Search is sharded on MySQL, single-index on SQLite

Full-text search runs in the database through ActiveSearch, not Elasticsearch.
On MySQL it is sharded 16 ways by CRC32 of the account ID, through our own
`ActiveSearch::StoreAdapters::MysqlSharded`; on SQLite it is a single FTS5 index
through the gem's `sqlite` adapter. Don't assume the sharded shape when working
under SQLite. Index schema, adapter registration and the document class are all
in `config/search.rb`.

Models join the index with `has_search`, and the store adapter owns every
read and write. Don't reach for a search table directly — go through
`ActiveSearch.index(:searchable)`.

El `board_id` de un comentario en el índice puede quedar atrasado al mover su
tarjeta. `User#search` autoriza por `card_id` con una subconsulta de
`accessible_cards`, antes de paginar o hidratar. No uses el tablero del índice
como permiso: el reindex asíncrono sólo mantiene el índice.
Evidencia: `docs/test-audits/handy-939.md`.

`Search::Query#valid?` sanea los términos (`before_validation`). Llámalo antes
de `.search(query.to_s)`: después, el índice recibe el texto crudo y un espacio
sin corte se busca como frase. Evidencia: `docs/test-audits/handy-1162.md`.

## Imports and exports

La admisión de exportaciones usa `Export.start_for`: el UPDATE del principal
debe ocurrir antes del conteo, en la misma transacción que crea la fila.
`with_lock` por sí solo no toma un bloqueo de escritura en SQLite. El límite
diario cuenta todos los estados; el cupo de trabajo cuenta pending y processing
sin fecha. Completed y failed liberan ese cupo, pero no el límite diario.
`DataExportJob` comparte un lease de 24 horas por cuenta o usuario, según el
tipo de exportación. Evidencia y límites: `docs/test-audits/handy-937.md`.

Data transfer between instances (`app/models/account/data_transfer/`,
`app/models/zip_file`) must work against both local and S3 storage, and
exports can exceed hundreds of gigabytes — stream, never buffer a whole
file. Imports have the admission limits described below.

En modo de cuenta única, `Account.create_with_owner` es la operación que
controla la admisión. Crea el tenant remoto dentro de su bloque de atributos:
crearlo antes permite recursos remotos cuando el registro se rechaza.
`Account::SignupLock` toma un bloqueo de escritura antes de consultar las
cuentas; bloquear una cuenta existente no protege el primer registro.
El seed de desarrollo activa varias cuentas sólo en su proceso y restaura la
configuración al terminar. No agregues una excepción al registro público.
Evidencia y límites: `docs/test-audits/handy-781.md`.

Una importación abre su ZIP con `Account::Import::LIMITS`: `ZipFile::Limits`
rechaza el directorio central (entradas, bytes por entrada, límite menor para
JSON, total, relación de compresión) antes de extraer, y `ZipFile::Reader::IO`
detiene una entrada cuyos bytes reales pasan su tamaño declarado. Lee las
entradas sólo con `ZipFile::Reader#read`: el extractor de ZipKit directo omite
ese contador e infla un trozo completo de una vez. Un límite en `process` borra
las filas y archivos importados (`Manifest#delete_files` y después
`Manifest#discard_records`, que sólo borra filas).
Evidencia: `docs/test-audits/handy-782.md`.

`Account::Import.start` usa `Account::Import::Admission`: un cupo activo y tres
intentos por identidad en 24 horas, incluidos los inválidos. Su UPDATE de
identidad ocurre antes de leer; la reserva toma después el lock de cuenta
compartido con cargas directas. El cargo incluye ZIP y expansión en Disk y S3.
El máximo comprimido es 100 MiB; la expansión y el presupuesto activo por
identidad son 1 GiB; el máximo es 10.000 registros. Capacidad desconocida
rechaza la carga. La reserva no vence mientras haya datos sin borrar.
Al terminar, la conciliación y el traspaso a cargo de adjuntos o reservas de
blobs sin adjunto ocurren bajo el mismo lock. Los errores terminales purgan
ZIP y datos parciales; primero se borra el objeto, después se libera su cargo.
La purga de una importación fallida borra los objetos antes del lock de cuenta:
en SQLite ese lock detiene a todos los escritores. `cleanup` aísla cada
importación y sigue con las demás. Evidencia: `docs/test-audits/handy-954.md`.
No uses `purge_later` para esta limpieza. Los metadatos de cuota importados se
eliminan; el servidor crea filas de reserva con los bytes comprobados. Evidencia: `docs/test-audits/handy-943.md`.

Un proceso detenido entre `claim` y el import, o una cuenta destruida, deja la
admisión sin terminar y la identidad recibe 429 para siempre. La recuperación
es `bin/rails imports:recover_admissions EMAIL=…` (`Admission#recover`). No
liberes admisiones por fecha: rechaza si es reciente, si hay import activo o
si la cuenta tiene blobs. Un import fallido sigue por `purge_failed_files`.
Evidencia: `docs/test-audits/handy-953.md`.

`ZipKit::FileReader#read_zip_structure` lee todo el tramo final y confía en el
tamaño del EOCD ZIP64. Usa `ZipFile::Reader::Structure`: valida los metadatos
antes de crear entradas y lee sólo `cdir_size`. `ZipFile::Limits` limita el
directorio a 16 MiB por defecto. Un tamaño declarado incorrecto se rechaza;
no agregues una lectura hasta EOF como recuperación.
Evidencia: `docs/test-audits/handy-829.md`.

`Account::DataImportJob` permite tres reanudaciones y sólo los errores de
`Account::Import::TRANSIENT_ERRORS`, además de una interrupción del worker.
Un paso reanudado puede fallar sin avanzar: captura esos errores en `perform`,
porque `Continuable` no los reintenta por sí solo. JSON debe ser un objeto
con UTF-8 válido; el estado fallido y su correo se guardan sólo al terminar.
Evidencia: `docs/test-audits/handy-932.md`.

`Account::Import` admite 20.000 entradas y un directorio de 4 MiB como máximo,
antes de crear entradas. El lector conserva un índice por nombre para evitar
recorrer toda la lista en cada lectura. `Account::Import.start` reserva una sola
importación pendiente o en curso por identidad global bajo un lock de escritura;
el controlador debe usar esa operación antes de crear cuenta, blob o trabajo.
`DataImportJob` también serializa por identidad en Solid Queue, para incluir
reintentos y trabajos admitidos antes de esta política.
Una consulta por cuenta no protege una identidad que crea otra cuenta.
Evidencia y presupuesto medido: `docs/test-audits/handy-936.md`.

Los blobs de importación se miden en `BlobRecordSet` mediante lecturas acotadas.
Tamaño y checksum deben coincidir con el manifiesto; se guardan los valores
medidos antes de cargar archivos o crear adjuntos. `Blob#upload` no guarda
atributos de un blob ya insertado: usa `upload_without_unfurling` con el
checksum medido. La metadata portable sólo conserva datos de presentación;
los campos quota_* no se importan. Las reservas de `mark_completed` usan los
valores medidos y excluyen los blobs que sólo pertenecen a derivados.
La cuota excluye `Storage::DERIVED_RECORD_TYPES` en reconciliación y callbacks.
El purge de `mark_as_failed` elimina objetos antes de borrar filas o liberar
reservas. Evidencia y límites: `docs/test-audits/handy-933.md`.

El avatar de `User` no es un registro rastreado: `User::Avatar` rechaza más
de `MAX_AVATAR_BYTES` en un `before_validation` con `prepend: true` (el
análisis de `has_one_attached` corre en su propio `before_validation`), marca
el blob con `quota_upload` y envuelve `save` con `Storage::Mutation.wrap`, como
`Storage::Tracked`: el adjunto se crea en un `after_save`. Evidencia: `docs/test-audits/handy-1204.md`.

## Medios externos y saneado de Action Text

`ActionText::Content#to_s` también usa el layout de Action Text al serializar
respuestas. Agrega controles de lectura a las vistas que muestran el contenido,
no a ese layout: sus atributos cambian el HTML que recibe la API. Evidencia:
`docs/test-audits/handy-2272.md`.

Action Text vuelve a sanear el HTML que generan los partials. Su lista por
omisión quita `rel` y `target`: un enlace seguro en el partial pierde su
protección al mostrar una tarjeta. Conserva esos atributos en el initializer
de saneado y prueba `ActionText::Content#to_s`, además de la vista directa.
El scrubber fuerza `noopener noreferrer` cuando un enlace aporta `rel` o
`target`, y sólo conserva `target=_blank`. Asigna las listas de etiquetas y
atributos al scrubber: al pasarlo, Rails deja de usar las opciones del filtro.
Los medios remotos requieren una acción explícita; `img-src` y `media-src`
no deben permitir todo HTTPS. Para S3 o un CDN, autoriza su origen exacto.
Evidencia y límites: `docs/test-audits/handy-922.md`.

El scrubber guarda una copia de las listas al arrancar. Desde Lexxy 1.0.4,
Lexxy agrega su marcado (`data-language`, `audio`, `style`…) en un
`after_initialize` que corre después del nuestro: por eso
`config/initializers/sanitization.rb` nombra ese marcado. Al subir Lexxy,
compara su `lexxy.sanitization` con esa lista; sin ella, Mermaid y el audio
desaparecen sin error. Evidencia: `docs/test-audits/handy-2433.md`.

## Coding style

Before editing or reviewing code, read STYLE.md.

## Aviso de siguiente tarjeta

Captura la etapa antes de mover o cerrar: una tarjeta cerrada conserva
`column_id`, pero ya pertenece a Done. El aviso se actualiza fuera del
contenedor de tarjeta para que Turbo Stream pueda mostrarlo después de Done.
Una transición por HTML desde el selector debe usar `turbo_frame: "_top"`;
de otro modo, Turbo extrae sólo el frame de etapas y pierde el aviso.
El contenedor lleva un id propio de la tarjeta. Su controlador conserva el
aviso sólo cuando un morph del mismo contenedor llega vacío: el refresco de
Cable no debe quitarlo, pero otro movimiento debe sustituirlo. No uses
`data-turbo-permanent` en el aviso: conserva texto anterior o duplica avisos
al mover de nuevo. `data-turbo-temporary` evita guardarlo al volver por el
historial; el contenedor de destino del stream sí permanece.
Evidencia: `docs/test-audits/handy-628.md`.

Una prueba de sistema que cambia el tamaño de la ventana debe restaurarlo
en `ensure`. Capybara reutiliza el navegador: dejarlo en tamaño móvil oculta
elementos y rompe pruebas de navegación o notificaciones posteriores.

Una prueba sin transacciones debe borrar en `teardown` los registros que crea
en tablas sin fixtures. `fixtures :all` sólo limpia tablas con fixtures:
dejar una sugerencia pendiente puede consumir cupos y hacer que un job de
una prueba posterior genere para la tarjeta anterior. Evidencia y limpieza:
`docs/test-audits/handy-934.md`.

## Power Through y pendientes de una persona

`Card::PendingRequest` decide qué tarjeta espera a una persona sólo con lo que
Fizzy ve: comentarios con la marca invisible de Dédalo y la etapa. La espera
estructurada vive en Dédalo. No uses el último comentario, la antigüedad ni el
autor como prueba: un caso dudoso es «Revisar contexto». Una respuesta reenvía
su `client_token` hasta que el servidor la resuelve; el índice único de
`comments` evita el duplicado. Contrato: `docs/power-through.md`; evidencia:
`docs/test-audits/handy-2304.md`.

## Franja superior del título

La franja superior del título vive en `cards/_container.html.erb`: el guardado
local actualiza ese contenedor mediante Turbo Stream. Ponerla sólo en `show`
deja el título anterior después de editar, aunque el refresco remoto funcione.
Evidencia: `docs/test-audits/handy-1217.md`.

## Espera automática en tarjetas

Fizzy guarda y muestra las esperas que declara Dédalo; nunca las infiere de
comentarios, antigüedad o columna, y mostrarlas no cambia la tarjeta. Sólo
`Card::AutomaticWait::Declaration` escribe: bloqueo de tarjeta, época,
revisión esperada y ejecución creciente. Una limpieza deja una lápida; no
borres filas, porque la lápida impide que una ejecución retirada reclame la
espera. La lista de vistas previas usa `cached: true`: el texto que depende
de la hora lo recalcula `automatic_wait_controller.js`. En el tablero, la
lista navegable convierte Enter en un clic en el enlace de la tarjeta: un
control dentro de la vista previa maneja Enter y Espacio y detiene la
propagación. Una prueba de sistema nueva usa el driver común: otra clase con
`driven_by :selenium, using: :headless_chrome` comparte el driver que
`CodeBlockCopyTest` cierra, y Chrome muere en la suite completa. Contrato:
`docs/automatic-waits.md`; evidencia: `docs/test-audits/handy-2306.md`.
Un `valid_until` o un `next_check_at` pasados son evidencia, no un error:
guárdalos con su fecha original y nunca los renueves; sólo el futuro tiene
límite. Así el productor actualiza un pendiente humano sin simular otro
reporte del monitor. Evidencia:
`docs/test-audits/handy-2314.md`.

## Movimiento condicionado de tarjeta

Un programa que mueve una tarjeta después de leer su columna usa
`POST …/conditional_moves` (origen, destino y clave), nunca `…/triage`: el
movimiento ordinario no compara el origen y su `resume` reabre una tarjeta
cerrada o la saca de Not Now. El bloqueo se toma con un UPDATE de la tarjeta
antes de leer; el recibo se guarda en la misma transacción. No cambies el
movimiento ordinario para esto. Contrato: `docs/conditional-moves.md`;
evidencia: `docs/test-audits/handy-3925.md`.

## Alta condicionada de tarjeta

Un programa que crea una tarjeta después de buscar duplicados usa
`GET …/card_evidence` y `POST …/conditional_cards`, nunca el alta ordinaria. La
huella sale de `cards.updated_at`: toda escritura nueva que cambie una tarjeta
o sus comentarios debe tocar la tarjeta en su transacción; un `update_all` o
`delete_all` sin tocarla deja pasar un duplicado. Un rechazo también guarda
recibo y es definitivo para su clave. Contrato: `docs/conditional-cards.md`;
evidencia: `docs/test-audits/fizzy-custom-4099.md`.

## Observación de rendimiento en tarjetas terminadas

`PUT …/performance_observations/:key` guarda el objeto de Dédalo tal cual y
lo devuelve igual; también en Done, sin reabrir, comentar, crear evento ni
notificar. Sólo avanza de `pending` (1) a su resultado (2). No la retires al
cerrar: las esperas automáticas sí se retiran. Contrato:
`docs/performance-observations.md`; evidencia: `docs/test-audits/handy-4080.md`.

## Salud del tick por columna

El indicador por columna usa el registro explícito de productos de Dédalo y
`TickHealth::Declaration`; no consulta procesos ni deduce etapas de nombres.
Su canal emite invalidaciones tras commit, relee el snapshot y comprueba el
acceso en cada entrega. Usa `stream_from nombre do … end`: con una llamada
anidada, las llaves se pueden enlazar al método que calcula el nombre y Cable
transmite la invalidación sin recuperar el snapshot. Contrato y evidencia:
`docs/tick-health.md`, `docs/test-audits/handy-2575.md`.

## Pegado en pruebas de sistema

Lexxy 1.0.1 emite `lexxy:change` antes de programar su validez para el siguiente
frame. El listener del formulario debe esperar dos frames antes de consultar
`checkValidity()`: con uno lee el estado anterior y deja bloqueado un pegado
único o habilitado un campo recién vaciado. Evidencia: `docs/test-audits/handy-1862.md`.

La barra flotante de una tarjeta puede cubrir el centro de `lexxy-editor`.
Para pegar, haz clic cerca de la esquina superior del campo `contenteditable`,
tras dejarlo completo dentro de la ventana. Comprueba su foco y envía el evento
a ese campo. Un clic en el contenedor
seguido de un pegado a `document.activeElement` puede enviarlo a `BODY`.
Evidencia: `docs/test-audits/handy-568.md`.

## Comentario nuevo y borrador local

Después de publicar, el formulario se renueva con `turbo_stream.replace`, no
con `update`: el partial ya trae el `div` con el mismo id, y `update` lo anida.
Con el DOM anidado, el refresco de la tarjeta no empareja el `div`
`data-turbo-permanent` y `local-save#restoreContent` sobrescribe el editor con
un borrador más viejo. `local-save` nunca vuelve a guardar el contenido de un
envío exitoso: el guardado diferido de 300 ms lo reescribía y el comentario
anterior volvía al editor (Handy #2341). Evidencia:
`docs/test-audits/handy-2341.md`.

## Fireworks y RubyLLM

RubyLLM 2.0 usa Responses como protocolo OpenAI predeterminado. Para Fireworks,
crea el chat con `provider: :openai, protocol: :chat_completions,
assume_model_exists: true`: el router de Fireworks no está en el registro de
modelos de OpenAI. Las sugerencias son texto para editar; nunca publican un
comentario por sí mismas. `Card::Suggestion` conserva todos los comentarios;
un contexto demasiado grande se rechaza, nunca se recorta sin avisar.

Las sugerencias se generan en `Card::SuggestionJob`, en la cola exclusiva
`ai_suggestions`. Nunca esperes al proveedor en una petición web. La lista de
colas normales en `config/queue.yml` es explícita: al agregar una cola normal,
agrégala allí; `*` permitiría que sus workers esperen también al proveedor.
El evento `lexxy:change` es sintético incluso al escribir: sólo un `beforeinput`
o un `paste` real autoriza el debounce del título (Lexical cancela el pegado
antes del `beforeinput`). En comentarios, un foco programático
puede tener `isTrusted`: exige también la intención real de puntero o Tab.
En un celular el foco llega tras esa intención; lo autoriza el `click` del toque.

La admisión de IA cuenta solicitudes `pending` y `running` bajo
`Card::SuggestionQueue`: una por usuario, dos por cuenta y cuatro globales.
El presupuesto por hora es diez por cuenta y 120 global (Handy #1858); sin
`MULTI_TENANT` la única cuenta recibe el global, y las variables
`AI_SUGGESTION_*_BUDGET` lo cambian (Handy #999).
Los jobs sólo avisan al planificador global, que da turnos por cuenta; no
vuelvas a encolar directamente una llamada por tarjeta. Las reservas de gasto
viven fuera de la fila reutilizable de solicitud. Contrato y recuperación:
`docs/ai-suggestions.md`; evidencia: `docs/test-audits/handy-934.md`.

## Reintentos de webhooks

Una entrega pendiente conserva el cuerpo y la firma del evento del primer intento en
`request` (texto largo, como los cuerpos de ActionText); los reintentos usan esos mismos bytes. Dédalo deduplica por el `id`
JSON del evento, no por una cabecera nueva. La espera crece de 1 a 30 minutos,
durante 24 horas desde el primer intento. Los 4xx y los destinos privados son
fallos terminales. Los límites son 5 webhooks por tablero, 20 por cuenta y 10
peticiones de creación por minuto por cuenta. Inactivos también cuentan. La admisión y la reserva de
reintento toman un UPDATE de cuenta antes de leer, dentro de su transacción.

`Webhook::Dispatch` conserva un único aviso global y alterna cuentas; sólo su
job hace HTTP en la cola exclusiva `webhook_dispatch`. No encoles jobs por
entrega ni por sucesor bloqueado. Conserva el orden por tarjeta y limita a un
HTTP por cuenta, con un máximo global de uno. La cuota de 100 pendientes/en
progreso por cuenta descarta las entregas nuevas al llenarse; el evento se
conserva. Hay hasta 8 intentos por entrega y 60 reintentos por hora por cuenta.
El barrido por minuto recupera leases de cinco minutos y despierta reintentos
vencidos. `webhooks` queda separada para drenar jobs antiguos. Contrato y
límites: `docs/webhook-resources.md`; evidencia: `docs/test-audits/handy-942.md`.

Los webhooks sólo aceptan HTTPS. La migración desactiva las URLs HTTP antiguas
sin convertirlas: el mismo destino puede no ofrecer TLS. Una entrega antigua
también debe rechazar HTTP antes de DNS y de `Net::HTTP`, aunque conserve
un mensaje para reintentar. Conserva `Net::HTTP.new(hostname, port)` e
`ipaddr` por separado para mantener SNI y verificación del certificado.
Pruebas y dependencia del receptor: `docs/test-audits/handy-941.md`.
Un destino HTTP heredado no pasa la validación: `deactivate` escribe sólo
`active` sin validar, y `activate` devuelve falso con el motivo para el usuario.
No uses `update!` ni `update_attribute` ahí. Evidencia: `docs/test-audits/handy-958.md`.

Cada intento renueva `X-Webhook-Timestamp` y firma `<fecha>.<cuerpo persistido>`
en `X-Webhook-Attempt-Signature` (ADR-0053 de Dédalo). La firma original del
cuerpo se conserva. No reutilices la fecha inicial: el receptor exige hasta
cinco minutos de antigüedad y 60 segundos hacia el futuro. La primera firma
de intento válida activa el rechazo de fechas sin firmar en el receptor;
volver a un emisor antiguo después de eso produce 401. Ambas firmas se
ocultan en el historial.

Las propuestas de comentario llegan por `CardSuggestionChannel`, privado por
usuario, cuenta y token. El canal vuelve a comprobar acceso al recuperar o
recibir una notificación; el broadcast no contiene texto. La huella del contexto
usa UTC con microsegundos: un hilo de Cable puede tener otra zona horaria y una
huella basada en `Time#to_s` descarta resultados válidos. El placeholder de Lexxy
se copia al editable interior al crearlo; hay que actualizar ambos atributos e
interceptar Enter y Tab en captura antes de Lexical. Guía y tiempos:
`docs/ai-suggestions.md`.

Para consultar tarjetas citadas desde una sugerencia de comentario, conserva
`tool_choice: auto`: el modelo decide si necesita contexto. La herramienta sólo
lee referencias directas con `user.accessible_cards` en su cuenta; no sigue
enlaces por HTTP ni amplía las referencias. Las rondas comparten el plazo de
generación y el límite de contexto. Contrato: `docs/ai-suggestions.md`.

Al aceptar una propuesta multilínea, convierte cada salto del texto en `<br>`
antes de asignar HTML a Lexxy. Los saltos literales dentro de `p.textContent`
se importan como espacios; conserva el texto de cada línea con nodos de texto.
Evidencia: `docs/test-audits/handy-1573.md`.

Una cancelación revoca las sugerencias dentro de su transacción y cierra Cable
en `after_create_commit`. Cierra por `account.users`, nunca por `Identity`: una
identidad puede tener otra cuenta activa. Recarga la cuenta antes de generar
o transmitir; una asociación cargada conserva el estado anterior. Contrato y
límites: `docs/ai-suggestions.md`; evidencia: `docs/test-audits/handy-783.md`.

Los controladores de Active Storage no incluyen `Authorization`: un control
de cuenta activa en `ensure_can_access_account` no los alcanza. Repite el
estado de cuenta y usuario en `lib/rails_ext/active_storage_authorization.rb`;
un blob público también exige que la cuenta del adjunto siga activa.
Evidencia: `docs/test-audits/handy-784.md`.

Una representación se procesa en el GET, contra un procesador compartido (en
SaaS, la celda HotCell). `lib/rails_ext/active_storage_representation_admission.rb`
guarda el veredicto de un fallo permanente (`permanent_errors`; SaaS registra
`Cell::UnprocessableAttachment`) y responde 422 sin procesar. También limita a
cada identidad a 30 procesamientos por minuto y a cada cuenta a 2 a la vez
(429). Sólo cuenta trabajo pendiente: una representación ya procesada pasa.
Veredictos y contadores viven en `Rails.cache` (en test `:null_store`; las
pruebas usan un `MemoryStore`). Los cupos no: `write(unless_exist:)` de Solid
Cache no es exclusivo en MySQL si la clave falta. Son filas de
`Storage::RepresentationSlot` con índice único, borradas por id; `hold` las
renueva cada minuto mientras procesan, así que sólo vence la de un proceso
muerto. Nunca guardes
un error transitorio como veredicto.
Evidencia: `docs/test-audits/handy-968.md`.

## Cuotas y envío push

`Push::Subscription.register_for` bloquea al usuario con UPDATE antes de leer
o sustituir destinos; `with_lock` solo no basta en SQLite. El navegador conserva
`client_id` en localStorage para sustituir tokens. El pool reserva presupuesto
por cuenta antes del DNS y reparte workers por turnos. Conserva el límite de
lectura para filas antiguas; `find_each` omite el orden de esa selección.
Política de descarte y evidencia: `docs/test-audits/handy-940.md`.

## Passkeys: un challenge autentica una vez

`MagicLink#consume` acepta el canje sólo si un DELETE por id y vigencia borra
una fila. Comprobar la vigencia sólo al leer o devolver el objeto después de
`destroy` permite dos canjes concurrentes o un canje vencido. Conserva el
control del correo en el controlador. Evidencia: `docs/test-audits/handy-935.md`.

El challenge sigue firmado y sin estado, pero `ActionPack::Passkey#authenticate`
lo consume en `action_pack_passkey_consumed_challenges` (índice único) en la
misma transacción que avanza `sign_count` con un `UPDATE` condicionado. No
vuelvas a `update!`: con contador cero, sólo el consumo detiene un replay. El
mensaje firmado es `<nonce>:<user verification>:<vence en>`; `cleanup` borra una fila sólo cuando
su challenge ya venció, y por eso `consume!` comprueba el vencimiento después
de insertar: una petición detenida hasta después de la limpieza no reutiliza
el challenge. Los campos WebAuthn y `passkey.id` se filtran en
`config/application.rb`. Evidencia: `docs/test-audits/handy-778.md`.

El servidor exige UV por su cuenta: `userVerification` en las opciones es sólo
una petición al navegador. `ActionPack::Passkey` recalcula la política (valores
globales más el holder, leído después de encontrar la credencial) y la pasa a la
respuesta; ésta exige UV si esa política o la firmada en el challenge es
`required`. No llames a `PublicKeyCredential#authenticate` sin `user_verification:`.
Evidencia: `docs/test-audits/handy-945.md`.

Una clave RS256 se acepta sólo con módulo de 2048 a 4096 bits y exponente
65537. `CoseKey` lo comprueba sobre los bytes, antes de `OpenSSL::BN`: la
clave se guarda y cada inicio de sesión verifica con ella. En una prueba de
integración, un helper de ruta en una aserción hace que el siguiente challenge
sin tenant redirija y llegue `nil`; haz un registro por prueba.
Evidencia: `docs/test-audits/handy-946.md`.

## Un QR se incrusta en la página

`qr_code_image` inserta el SVG como data URI en la respuesta autenticada. No
vuelvas a servirlo desde una ruta propia: el QR codifica un enlace de
auto-login o de invitación, y el registro de Rails guarda cada ruta completa.
Evidencia: `docs/test-audits/handy-1203.md`.

## Cuota y borrado de cargas directas

Una carga directa reserva espacio antes de emitir la URL: máximo 100 MiB por
objeto, 20 cargas en curso por identidad global y 100 por cuenta durante la URL
y su margen. Los borradores retenidos ya no ocupan esos cupos después de esa
ventana, pero siguen consumiendo bytes. El servidor propio
limita cada cuenta a 10 GiB; SaaS usa `storage_limit`. La cuota usa el consumo
exacto, incluidas las reservas, bajo locks de identidad y cuenta, en ese orden.
Un UPDATE antes de leer obtiene el lock también en SQLite.

Al repetir una carga con `Idempotency-Key`, comprueba la reserva de la cuenta
y la identidad y firma sólo hasta su vencimiento original. Tras el
vencimiento devuelve 410. Extender una hora por cada reintento permite que un
PUT llegue después de que la limpieza libere la reserva.
Evidencia: `docs/test-audits/handy-3847.md`.

Los callbacks de adjuntos transfieren el cargo dentro de la transacción. Los
avatares cargados por esta vía también cuentan. Al quitar el último adjunto se
restaura la reserva: una URL PUT de S3 puede recrear el objeto tras borrarlo.
No liberes espacio ni pierdas la clave antes de borrar el objeto con éxito,
después del vencimiento de la URL (una hora) y su margen (una hora).
`Storage::CleanupUploadsJob` reintenta cada 15 minutos. Un archivo subido puede
seguir en un borrador local: conserva la reserva 30 días, separados de la URL.
Puede adjuntarse mientras exista. Si no hay objeto después de vencer la URL y
el margen, la limpieza libera la reserva. Los blobs antiguos sin reserva usan
la misma conservación de 30 días, que cubre sus URLs anteriores de 48 horas.
La fila de reserva emitida por el servidor se conserva al adjuntar; mientras
el blob tenga adjuntos, no suma bytes ni ocupa cupos de subida. El último
borrado sólo actualiza esa fila, sin crear otra desde metadata. Su identidad,
tamaño y fecha de emisión vienen de la reserva; la identidad debe tener un
usuario en la cuenta al emitirla. La importación reconstruye sólo metadata
portable y admite tanto el objeto JSON como la cadena JSON del export. Nunca
restaures quota_* ni reconstruyas reservas antiguas desde esos datos. Al completar
una importación, crea reservas locales con la identidad del importador y los
bytes comprobados. Conserva esas filas también para blobs adjuntos: los avatares
usan su presencia al conciliar y al desvincular. Sólo las filas sin adjuntos
suman bytes; crear campos quota_* en metadata rompe este contrato.
Evidencia y límites: `docs/test-audits/handy-779.md`,
`docs/test-audits/handy-931.md`, `docs/test-audits/handy-950.md` y
`docs/test-audits/handy-943.md`.

`pending` deriva su estado de los adjuntos reales con `NOT IN`. No lo
sustituyas por una marca «adjunta» en la fila: `detach` y `delete_all` quitan
adjuntos sin callbacks, y una marca desfasada baja el saldo y oculta la fila a
la limpieza. Su costo es lineal en las filas de la cuenta (unos 23 ms con
100 000). Medición y umbral: `docs/test-audits/handy-951.md`.

Un embed de ActionText puede reutilizar un blob y cada adjunto cobra
`blob.byte_size` otra vez. El límite se decide en los callbacks del adjunto, en
create y update de cualquier entrada. `Storage::Tracked#save` abre un
`Storage::Mutation`: el primer cambio de adjunto bloquea la cuenta y lee el uso;
al final se rechaza sólo si el uso crece y pasa el límite. No compruebes cada
adjunto por separado: Rails guarda el rich text en `after_update` y quita una
imagen en `after_save`. `Storage::QuotaExceeded` revierte el guardado (403).
Evidencia: `docs/test-audits/handy-967.md`.

## Idempotency-Key en el fork

Está desactivada en el despliegue (`config/idempotency.yml`). Un POST con
cupo (`rate_limit`, presupuesto de altas) declara `honors_idempotency_keys`
antes del cupo y después de los controles de acceso: si no, cada reintento
gasta el cupo. Una sesión de navegador es su propio ámbito de clave. Antes de
activarla, fija `IDEMPOTENCY_HONORED_SINCE` en el mismo cambio y anuncia
después. Evidencia y orden: `docs/test-audits/handy-3892.md`.

## Caché offline y cambios de sesión

El worker sólo guarda recursos estáticos públicos del mismo origen en
`fizzy-assets-v3`. Nunca guardes HTML autenticado, JSON ni adjuntos: una
revocación no se puede comprobar sin red. Conserva los controles HTTP de
credenciales de `OfflineCaching` y su after_action: `fresh_when` puede
reemplazar Cache-Control. Las solicitudes con Authorization o X-CSRF-Token
no se cachean; las claves de assets se construyen sólo con su URL pública.
Al activar, borra toda caché anterior excepto la pública actual. Vacía el
registro IndexedDB por transacción, también con conexiones antiguas abiertas.
Las transiciones de sesión y las respuestas sensibles esperan ese borrado;
la generación evita que una respuesta tardía restaure el ámbito anterior.
Turbo cambia de usuario sin ejecutar módulos otra vez: limpia en turbo:load
y pageshow. Una passkey usa form.submit(), que no emite submit.
No reactives el preloader de TurboOffline. Preserva la limpieza de snapshots
antes del logout y los controles de credenciales de Handy 925.
Evidencia: `docs/test-audits/handy-925.md` y `docs/test-audits/handy-927.md`.

Al integrar un cambio de `ApplicationController::RENDERING_VERSION`, conserva
esa versión dentro del worker: cambia sus bytes y provoca una activación que
borra cachés privadas antiguas. No restaures el caché de páginas de upstream
para adoptar su invalidación. Evidencia: `docs/test-audits/handy-1394.md`.

Un submit que espera Cache Storage debe bloquear otros submits antes del
primer `await` y liberar el bloqueo si falla el borrado. La guarda de reentrada
del envío reanudado no evita dos limpiezas concurrentes. Conserva el campo del
código activo hasta `turbo:submit-start`, cuando Turbo ya capturó sus datos.
Evidencia: `docs/test-audits/handy-926.md`.

## Push: el permiso del navegador no identifica al usuario

Una `PushSubscription` existente sólo se activa después de verificar usuario
**y sesión** en servidor. No la vuelvas a vincular al conectar una pantalla:
si cambió el dueño, retira el registro con las claves del navegador, llama
`unsubscribe()` y exige otra activación explícita. El endpoint tiene una
huella SHA-256 única entre cuentas; un índice por usuario permite doble envío.
`Session` borra sus registros al salir y el envío usa el scope `active`, que
excluye sesiones eliminadas incluso sin callbacks. El service worker verifica
el registro firmado antes de mostrar cada mensaje para detener entregas que
ya estaban en tránsito. Si no puede comprobarlo por red, descarta el mensaje. La reconciliación
conserva el endpoint ante errores temporales y deja la UI sin activar; sólo un
rechazo definitivo o la falta de usuario autoriza su cancelación.
La migración retira registros anteriores porque no tienen prueba de sesión.
`clear-offline-cache#clearCache` también sirve al ingreso con código. Conserva
la espera de borrado de caché y deshabilita el código en `turbo:submit-start`.
`#logout` limpia esa misma caché antes de esperar `unsubscribe()` y de enviar
el formulario. Un fallo de limpieza impide salir; uno de push permite que el
servidor revoque los registros. No combines ambos envíos recursivamente.
Evidencia y límites: `docs/test-audits/handy-928.md`.

Por eso un token (personal, OAuth o delegado) recibe 403 al registrar push.
Upstream sí lo permite y sus pruebas OAuth lo esperan: al sincronizar, conserva
este controlador y adapta esas pruebas (403 y fila plantada en el modelo).
Evidencia: `docs/test-audits/handy-1712.md`.

## Mapa de trabajo

`/{cuenta}/work_map` muestra en un grafo las tarjetas de todos los tableros
accesibles y la ejecución que Dédalo responde. Fizzy no guarda dependencias:
lee una respuesta agregada (`WorkMap::Source`, 30 s de caché) y la filtra por
`User#accessible_cards`. Un extremo sin acceso no lleva producto, número ni
título, y es un marcador por relación. El navegador recibe sólo los campos de
`WorkMapsHelper`. Las flechas del lienzo detienen la propagación: la página
tiene `keydown.left@document` hacia Home. Contrato: `docs/work-map.md`;
evidencia: `docs/test-audits/handy-2348.md`.

Una tarjeta Not Now está abierta para `Card.open`, pero no es trabajo
vigente: nunca es nodo del mapa. Si una relación la nombra, el extremo es un
marcador `postponed` (producto y número, sin título). Una cerrada sí sigue
como nodo de contexto. Evidencia: `docs/test-audits/handy-2412.md`.

## Notificación al entrar a una etapa

Es una preferencia de cada usuario: `Column::Mute` silencia una etapa para un
usuario y `Column#entry_watchers` la aplica. No vuelvas a un valor por etapa:
un usuario lo apagaba para todos (Handy #2957). El evento `card_triaged`
guarda `column_id`; un evento anterior usa la etapa actual de la tarjeta.
Evidencia: `docs/test-audits/handy-2957.md`.

## Uso por suscripción

`/{cuenta}/subscription_usages` muestra la cuota que Dédalo ya midió; sólo para
dueños y administradores, y sólo desde el menú principal. Fizzy no mide, no sondea y no guarda
el dato en su base. El rojo es sólo para un límite confirmado vigente: un error,
un dato vencido, UNKNOWN o estar bajo la reserva nunca son rojos, y un fallo de
lectura no borra un límite vigente. Un dato desconocido nunca es 0. El marco de
la página no lleva `src` desde el servidor: Turbo rechaza una respuesta cuyo
marco apunta a sí mismo y deja la página vacía. Contrato:
`docs/subscription-usage.md`; evidencia: `docs/test-audits/fizzy-custom-4109.md`.
