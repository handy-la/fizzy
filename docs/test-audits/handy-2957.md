# Handy 2957: la notificación de cada etapa es personal

## Pedido

Cada usuario configura qué etapas de qué productos le notifican. La
configuración de un usuario no cambia lo que reciben los demás.

## Causa

`columns.notify_on_entry` (commit `42d9f536a`) era un solo valor por etapa.
`Card::Triageable#triage_into` lo copiaba al evento `card_triaged` y
`Notifier::CardEventNotifier` dejaba sin aviso a **todos** los observadores
del tablero cuando era `false`. Un usuario que lo apagaba lo apagaba para
todos.

## Cambio

- `Column::Mute` (tabla `column_mutes`): una fila silencia una etapa para un
  usuario. Sin fila, la etapa notifica, como el valor por omisión anterior.
- `Column::Notifiable#entry_watchers`: observadores del tablero menos los
  usuarios que silenciaron esa etapa. El producto (tablero) ya era personal:
  `Access#involvement` (`watching` / `access_only`).
- El evento `card_triaged` guarda `column_id`. Un evento anterior sin
  `column_id` usa la etapa actual de la tarjeta.
- `Boards::Columns::EntryNotificationsController#update` cambia sólo la
  preferencia de `Current.user`; `BoardScoped` exige acceso al tablero.
- Notification Settings muestra, en cada tablero, un interruptor por etapa.
- El interruptor global sale del formulario, de los parámetros y del JSON de
  columnas.
- La migración `20261126200000_create_column_mutes` copia el valor global como
  valor inicial: cada usuario con `Access` al tablero de una etapa silenciada
  recibe un `Column::Mute` de esa etapa. Después borra `notify_on_entry`.
  `down` vuelve a crear la columna encendida: las preferencias personales no
  se pueden reducir a un solo valor.
- `Column::Mute` entra en el manifiesto de exportación. Una exportación
  anterior trae `notify_on_entry` en columnas; la importación ignora esa clave.

## Autoría de pruebas (cuatro respuestas)

Casos: `Column::NotifiableTest` (4 casos),
`Boards::Columns::EntryNotificationsControllerTest` (3),
`Notifier::EventNotifierTest` («skip only the watchers who muted…», «still
notify a watcher who muted another column», «legacy … still notify watchers»,
«legacy … apply the mutes of the column the card is in»),
`Notifications::SettingsControllerTest` («show lists each board's columns…»)
y `Card::TriageableTest` («triage event records the destination column»).

1. **Contrato.** Dueños: `Column::Notifiable`, `Notifier::CardEventNotifier`,
   el controlador y la vista de ajustes. Frontera: destinatarios de
   `Notifier#notify`, filas de `column_mutes` después de un `PUT`, y el estado
   `checked` del interruptor en la página. Contrato: el silencio de un usuario
   en una etapa quita sólo a ese usuario y sólo para esa etapa.
2. **Regresión.** Volver a un valor por etapa (un silencio afecta a todos),
   ignorar los silencios en el notificador, aplicar un silencio a todo el
   tablero, guardar la preferencia para todos los usuarios, o mostrar el
   interruptor sin la elección del usuario. Cada una falla (mutaciones abajo).
3. **Cobertura.** Las pruebas anteriores sólo cubrían el valor global
   (`event_notifier_test` «do not notify watchers when disabled…»,
   `columns_controller_test` «update entry notification setting»,
   `triageable_test` «snapshots the destination column notification
   setting»). Esas pruebas se sustituyen: su contrato dejó de existir.
   Ninguna prueba cubría dos usuarios con elecciones distintas.
4. **Seam.** Sin seam de prueba. `mute_entry_for`, `notify_entry_to` y
   `notifies_entry_to?` son la API que usan el controlador y la vista.

## RED: excepción explícita y sensibilidad

- **Base:** `06ccfafa7eee2642c1b67f54f7ee2aaa0990ddfb` (origin/main de
  fizzy-custom), exportada con `git archive` a un directorio temporal, con las
  pruebas nuevas copiadas. Ruby 4.0.10 de mise, `SAAS=false
  BUNDLE_GEMFILE=Gemfile`, SQLite.
- **Resultado sobre la base:** `bin/rails test` de los cuatro archivos:
  31 pruebas, 11 errores, salida 1. Todos son `NoMethodError`
  (`mute_entry_for`, `notifies_entry_to?`, `board_column_entry_notification_path`).
- **Excepción RED:** es una función nueva. La base no tiene una preferencia
  por usuario, así que un error por API ausente es el único resultado posible
  y la skill no lo acepta como RED. Contrato aún comprobable: los
  destinatarios y el estado guardado por usuario. Validación alternativa: las
  mutaciones controladas siguientes, cada una aplicada sobre el arreglo y
  revertida.

| Mutación | Pruebas que fallan |
|---|---|
| M1: el notificador usa `board.watchers` y no los silencios | `EventNotifierTest`: «skip only the watchers who muted…» y «legacy … apply the mutes…» |
| M2: un silencio deja la etapa sin aviso para todos (`mutes.exists? ? User.none : board.watchers`) | `EventNotifierTest` «skip only…»; `Column::NotifiableTest` «muting a column for one user leaves the other watchers notified» |
| M3: el controlador silencia la etapa para todos los usuarios del tablero | `EntryNotificationsControllerTest` «update mutes the column for the current user only» |
| M4: la vista muestra siempre el interruptor encendido | `SettingsControllerTest` «show lists each board's columns…» |
| M5: un silencio en cualquier etapa silencia todo el tablero | `EventNotifierTest` «still notify a watcher who muted another column» |

- **GREEN sobre el arreglo:** los seis archivos, 48 pruebas, 0 fallos.

## Migración

Comprobada en SQLite de prueba: carga del esquema de la base, fixtures,
`notify_on_entry = 0` en «In progress» de Writebook (3 accesos),
`db:migrate:primary`: 3 filas en `column_mutes`, los mismos usuarios que los
accesos, la misma cuenta, y `columns` sin `notify_on_entry`.
`db:rollback:primary` restaura la columna y borra la tabla.
MySQL no se ejecutó en este equipo: `db/schema.rb` se editó a mano con la
misma forma que `schema_sqlite.rb`.

## Validación

- `PARALLEL_WORKERS=4 bin/rails test`: 3311 pruebas, 18 385 aserciones,
  0 fallos, 0 errores, 5 omisiones.
- `bin/rubocop` sobre los 18 archivos Ruby cambiados (sin los esquemas): sin
  infracciones. `bin/brakeman`: sin avisos.
- Navegador (servidor de desarrollo): un clic en el interruptor de una etapa
  guarda la elección y sobrevive a la recarga.

## Lo que no verifiqué

- La migración en MySQL.
- Pruebas de sistema (`test:system`): no cambian archivos JavaScript.
