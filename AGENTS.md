# AGENTS.md — TickX

Guía para agentes de IA y desarrolladores que trabajen en este repositorio.

## Propósito y alcance

TickX es una app Flutter de escritorio (objetivo principal: Windows) para una papelería/taller familiar. Registra equipos recibidos para reparación, su estado, fotos, PDF e impresión. Es de uso interno, en español, sin nube ni multiusuario.

No es un sistema de facturación, inventario ni punto de venta. No agregar esas funciones salvo petición explícita.

## Comandos

```powershell
flutter pub get
flutter analyze --no-pub
flutter test --no-pub
flutter run -d windows
flutter build windows --release
```

Usa `dart format lib test` después de modificar Dart. El ejecutable de release queda en `build\windows\x64\runner\Release\tickx.exe`.

## Mapa de arquitectura

- `lib/main.dart`: inicializa `window_manager` solo en Windows (maximiza) y arranca `MyApp`.
- `lib/home.dart`: pantalla principal; mantiene selección, modo archivados, edición/creación y coordina el guardado (asigna ID, materializa fotos, escribe la base y revierte si falla).
- `lib/models/ticket.dart`: `RepairTicket`, enums `DeviceType` y `RepairStatus`, `toMap`/`fromMap`, `copyWith` y `generateId`.
- `lib/data/db.dart`: fachada estática `TicketsDatabase` sobre Sembast. Mantiene caché en memoria de tickets y la base en `tickx_data/tickx.db`.
- `lib/services/app_storage.dart`: resuelve `tickx_data` dentro de `getApplicationSupportDirectory()`. `setRootForTesting` permite usar una carpeta temporal en pruebas.
- `lib/services/ticket_media_store.dart`: copia las fotos seleccionadas a `tickx_data/media/<ticketId>/`, conserva las ya administradas y borra las retiradas al guardar. También revierte copias nuevas si la escritura falla.
- `lib/services/mobile_upload_server.dart`: servidor HTTP local temporal (token por sesión, multipart, validación de firma JPG/PNG/WebP, límites de tamaño/cantidad, limpieza de sesión).
- `lib/services/ticket_pdf_service.dart`: genera el PDF con `pdf`, exporta con diálogo (`file_selector`/`file_picker`) e imprime con `printing`.
- `lib/widgets/`: `ticket_form.dart`, `ticket_detail.dart`, `ticket_list.dart`, `app_notification.dart`.
- `test/`: pruebas con `flutter_test`; `test/test_helpers.dart` crea una carpeta temporal y limpia el estado estático.

Las carpetas `android/`, `ios/`, `linux/`, `macos/`, `web/` y `windows/` son generadas por Flutter. Normalmente no se editan. La plataforma soportada y verificada es Windows.

## Invariantes importantes

### Persistencia

- El formato de mapa de `RepairTicket` es el formato guardado en Sembast. Mantén compatibilidad: `fromMap` debe seguir tolerando campos faltantes, valores de enum desconocidos y `imagePaths` inválidos.
- No vuelvas a generar IDs con `millisecondsSinceEpoch.toString().substring(...)`: colisionan. Usa `RepairTicket.generateId()` o `TicketsDatabase.generateUniqueId()`; `addTicket` también reemplaza IDs vacíos o repetidos.
- `TicketsDatabase` no debe modificar su caché en memoria antes de que la escritura en Sembast tenga éxito. Las operaciones de actualización fallan con `StateError` si el ID no existe.
- `Home` no debe mutar el ticket seleccionado antes de guardar. El formulario construye una copia con `copyWith`; `TicketForm.onSave` devuelve `Future<bool>` y el formulario espera el resultado.
- Las operaciones asíncronas de UI deben esperar la escritura, bloquear dobles envíos y mostrar error con `AppNotification` sin cerrar el formulario ni dejar datos a medias.
- No dejar que una excepción de `TicketsDatabase.init()` quede sin manejar: `Home` muestra error con botón **Reintentar**.

### Fotos

- Las fotos de tickets nuevos deben vivir en `tickx_data/media/<ticketId>/` mediante `TicketMediaStore.materialize`. No guardar como única referencia rutas arbitrarias del usuario ni archivos de `%TEMP%`.
- Las fotos subidas desde el celular se escriben primero en `tickx_data/upload_sessions/<token>/`; al guardar se copian a la carpeta del ticket y al cerrar el formulario se elimina la sesión temporal. No hacer que un ticket guardado apunte a `upload_sessions`.
- Los archivos originales del usuario nunca se borran. Solo se eliminan copias administradas dentro de la carpeta `media` del ticket.
- Si la escritura en la base falla después de copiar fotos nuevas, hay que llamar `rollbackNewCopies()`. Si la actualización tiene éxito, llamar `cleanupRemovedFiles()` para las fotos quitadas.
- Formatos aceptados: JPG/JPEG, PNG y WebP. En la carga móvil se valida la firma real del archivo, no solo la extensión.

### Carga desde celular

- El servidor es temporal, escucha en toda la interfaz IPv4 en un puerto efímero y usa un token aleatorio de 32 hex en la URL. Todas las rutas deben exigir el token; no eliminarlo para “simplificar”.
- Límites por defecto: 15 MB por archivo y 8 archivos por petición. Mantén ambos límites y devuelve JSON de error en `/upload`.
- `MobileUploadServer.stop()` debe cerrar el servidor y borrar la carpeta de la sesión. El formulario lo llama en `dispose`.
- Para pruebas, `start()` acepta `bindAddress`, `advertisedAddress` y `port`; usar loopback para no depender de la red real.

### Interfaz

- Todo el texto visible al usuario va en español.
- Se usa Material 3 con `appTheme` de `lib/styles.dart`. No rediseñar la interfaz sin que se pida.
- Las notificaciones usan `AppNotification.show(context, ...)`; si hay un `await` antes, verificar `mounted` / `context.mounted`.
- Crear un ticket estando en **Ver Archivados** debe regresar a la vista de activos.
- El botón de teléfono en el detalle copia el número; no dejarlo como callback vacío.
- Los archivos y nombres para mostrar se manejan con `package:path` (`p.basename`, `p.join`), no separadores manuales.

### PDF

- Las imágenes faltantes o dañadas no deben impedir generar el PDF; se omiten.
- El PDF usa las fuentes `assets/fonts/Roboto-Regular.ttf` y `Roboto-Bold.ttf` declaradas en `pubspec.yaml` para soportar acentos. No quitarlas ni volver a las fuentes Helvetica por defecto.
- Exportar e imprimir usan `TicketPdfService`; no duplicar la lógica del PDF en widgets.

## Pruebas

- Cada prueba que use `TicketsDatabase`, `AppStorage` o `TicketMediaStore` debe usar una carpeta temporal con `TestStorage.create()` y limpieza en `tearDown`/`addTearDown`.
- `TicketsDatabase` y `AppStorage` tienen estado estático: llama `TicketsDatabase.resetForTesting()` y `AppStorage.clearRootOverride()` entre pruebas (lo hace `TestStorage.dispose()`).
- En pruebas de widgets, fijar un tamaño de ventana grande (por ejemplo 1600×1500) porque Home usa una lista fija de 360 px, el formulario es alto y el AppBar tiene varias acciones.
- Para probar Home sin levantar el servidor HTTP real, usar `Home(enableMobileUpload: false)`. El servidor se prueba aparte por loopback.
- Las operaciones de archivo/Sembast iniciadas desde un tap deben esperarse dentro de `tester.runAsync(...)` con un pequeño delay real antes de volver a `pumpAndSettle`; de lo contrario el test de widgets puede quedar esperando I/O real.
- Para escribir en campos del formulario usa las llaves `ValueKey('ticket-field-<label>')`; el orden de los campos puede cambiar.
- No usar pruebas de red reales para la carga móvil: usar `InternetAddress.loopbackIPv4` y un `HttpClient` local.
- Antes de terminar, ejecutar como mínimo `flutter analyze --no-pub` y `flutter test --no-pub`. Si se tocó código de plataforma o dependencias, ejecutar también `flutter build windows --release`.
- La revisión visual fina de la interfaz la hace el usuario; no afirmar que se revisó visualmente si solo se ejecutaron pruebas automatizadas.

## Definición de terminado

- `flutter analyze --no-pub` sin errores ni advertencias.
- `flutter test --no-pub` en verde.
- `flutter build windows --release` exitoso cuando aplique.
- Flujos probados: crear ticket (incluido desde archivados), editar/cancelar, cambiar estado, archivar/desarchivar, fotos seleccionadas y desde celular, PDF/impresión, reapertura de la base conservando tickets y fotos.
- Actualizar README si cambian comandos, rutas de datos, límites de carga o funciones.
