# TickX

TickX es una aplicación de escritorio para una papelería y taller de reparación familiar. Sirve para registrar los equipos que los clientes dejan a reparar, dar seguimiento a su estado, guardar fotos del equipo, exportar un comprobante en PDF e imprimirlo.

Está pensada para uso interno del negocio: los datos se guardan localmente en la computadora y no se envían a ningún servicio en la nube.

## Funciones

- Registro de tickets con datos del cliente, teléfono, persona que recibe, tipo de dispositivo, modelo, problema reportado, condición física y diagnóstico técnico.
- Estados del equipo: **Recibido**, **En Reparación**, **Esperando Piezas**, **Listo para entregar** y **Entregado**, con barra interactiva de progreso en el detalle.
- Lista de equipos activos y lista independiente de equipos archivados.
- Búsqueda instantánea por cliente, modelo, folio, teléfono, quién recibe o problema reportado, con filtros por estado y conteo.
- Orden por fecha (recientes primero o antiguos primero).
- Atajos de teclado de escritorio: `Ctrl+N` (nuevo equipo), `Ctrl+F` (enfocar búsqueda) y `Esc` (cancelar formulario o limpiar búsqueda).
- Fotos del equipo:
  - Selección desde la PC.
  - Arrastrar y soltar archivos (escritorio).
  - Reordenar y quitar fotos antes de guardar.
  - Carga desde el celular mediante un enlace/QR en la misma red Wi-Fi.
  - Visor ampliado de fotos (lightbox) con zoom y navegación por teclado desde el detalle.
- Exportación a PDF e impresión mediante el diálogo del sistema.
- Copia del número de teléfono del cliente al portapapeles.
- Persistencia local con Sembast; las copias de las fotos se guardan dentro de la carpeta de datos de TickX.

## Plataforma

El objetivo principal y probado del proyecto es **Windows 10/11 de 64 bits** como aplicación de escritorio.

El repositorio incluye carpetas generadas por Flutter para otras plataformas (Android, iOS, Linux, macOS y Web), pero TickX usa APIs de escritorio y `dart:io`; no está pensado para funcionar como sitio web ni como app móvil nativa. La página web que se abre en el celular es únicamente el formulario temporal para subir fotos a la PC.

## Requisitos

- Flutter en el canal estable con Dart compatible con `sdk: ^3.11.0` (el proyecto se verificó con Flutter 3.41.1 / Dart 3.11.0).
- En Windows, las herramientas de compilación de Flutter: Visual Studio 2022 con la carga de trabajo **Desarrollo para escritorio con C++**.
- Para imprimir: una impresora instalada en Windows (física o PDF).

## Instalación y ejecución

```powershell
git clone https://github.com/tony2928/tickx.git
cd TickX
flutter pub get
flutter run -d windows
```

La ventana se abre maximizada.

Para generar una versión de producción:

```powershell
flutter build windows --release
```

El ejecutable queda en `build\windows\x64\runner\Release\tickx.exe`. Esa carpeta `Release` se puede copiar a otra PC con Windows para usarla sin instalar Flutter.

## Uso diario

### Registrar un equipo

1. Pulsa **Nuevo Equipo**.
2. Captura los datos del cliente y del dispositivo. Todos los campos de texto son obligatorios.
3. Agrega fotos si lo necesitas (desde la PC, arrastrándolas o desde el celular).
4. Pulsa **Crear Registro**. El ticket recibe un identificador único con formato `TX-AAAAMMDD-HHMMSS-NNN`.

Al guardar se crea una copia de cada foto dentro de la carpeta de datos de TickX. Si mueves o borras la foto original, el ticket conserva su copia.

### Editar, cambiar de estado y archivar

- Selecciona un equipo de la lista izquierda para ver su detalle.
- Usa el lápiz para editarlo. **Cancelar** descarta los cambios.
- Cambia el estado desde la lista desplegable del encabezado del ticket.
- **Archivar** quita el equipo de la lista de activos sin borrar sus datos. En **Ver Archivados** puedes consultarlo y desarchivarlo.
- **Nuevo Equipo** siempre cambia a la vista de equipos activos para que el registro nuevo no se mezcle con los archivados.

### Fotos desde el celular

Al abrir un registro nuevo, TickX inicia un servidor local temporal y muestra un código QR y un enlace.

1. Conecta la PC y el celular a la misma red Wi-Fi.
2. Escanea el QR o escribe el enlace en el navegador del celular.
3. Pulsa **Elegir de la galería** para seleccionar una o varias fotos guardadas, o **Tomar foto** para usar la cámara en ese momento.
4. Revisa las miniaturas, quita las que no quieras y pulsa **Subir fotos**. Cada foto se envía por separado y muestra su propio progreso; si alguna falla, las demás continúan y puedes reintentar solo las fallidas.

La carga se limita a un máximo de **8 imágenes por solicitud** y **15 MB por imagen**, en formato JPG, PNG o WebP. Las fotos pesadas o en otros formatos que el navegador pueda leer se convierten o reducen a JPG en el celular antes de enviarse. El enlace incluye un token aleatorio de la sesión; deja de funcionar cuando se cierra el formulario. Las imágenes quedan asociadas al ticket hasta que se guarda o se cancela el registro.

Si Windows muestra un aviso del Firewall, permite el acceso en redes privadas. La carga no requiere internet, solo que ambos dispositivos se vean en la red local. Algunas redes de invitados o con aislamiento de clientes bloquean la comunicación entre dispositivos; en ese caso usa otro Wi-Fi, comparte datos desde el celular o conecta las fotos desde la PC.

### PDF e impresión

En el detalle del ticket:

- **Exportar PDF** abre un diálogo para guardar el archivo (normalmente propone la carpeta `Descargas\TickX`). Si el diálogo no está disponible, pide elegir una carpeta; como último recurso guarda automáticamente en `Descargas\TickX`.
- **Imprimir** abre el diálogo de impresión de Windows.

El PDF incluye los datos del cliente, dispositivo, estado, observaciones y las fotos que sigan disponibles. Usa la fuente Roboto incluida en el proyecto para mostrar correctamente acentos y caracteres especiales. Si una foto falta o está dañada, el resto del PDF se genera sin ella.

## Datos y respaldos

TickX guarda todo en la carpeta de soporte de la aplicación, dentro de la subcarpeta `tickx_data`:

- `tickx.db`: base de datos de tickets.
- `media\<id-del-ticket>\`: copias de las fotos de cada ticket.
- `upload_sessions\`: archivos temporales de cargas desde celular; se limpian al cerrar el formulario.

En Windows, con la configuración actual del proyecto, la ruta es `%APPDATA%\com.example\tickx\tickx_data`.

### Cómo hacer un respaldo

1. Cierra TickX por completo para que la base no esté en uso.
2. Copia la carpeta completa `tickx_data` (base, fotos y subcarpetas) a una USB, disco externo o carpeta sincronizada.
3. Para restaurar, con TickX cerrado, reemplaza la carpeta `tickx_data` por la del respaldo.

No se debe ejecutar más de una instancia de TickX al mismo tiempo sobre la misma carpeta de datos. La aplicación no tiene sincronización entre computadoras ni respaldo automático; el respaldo es manual.

Los tickets y fotos contienen datos personales de clientes (nombre, teléfono, equipo). Mantén los respaldos en un lugar seguro.

## Pruebas y verificación

```powershell
flutter analyze
flutter test
flutter build windows --release
```

Las pruebas cubren:

- Serialización y compatibilidad del modelo de ticket.
- Alta, edición, estados, archivado, borrado y reapertura de la base.
- IDs únicos.
- Copia, conservación, eliminación y reversión de fotos administradas.
- Token, selectores separados de galería y cámara, cabeceras de seguridad, página de sesión terminada, validación de formato/tamaño y limpieza del servidor de carga móvil.
- Generación de PDF con acentos e imágenes.
- Flujos de interfaz: listar/ver un ticket, búsqueda y filtros por estado, atajos de teclado, crear desde archivados, validación del formulario y guardado sin mutar el original.

## Estructura del proyecto

```text
lib/
  main.dart                         Arranque y configuración de ventana
  home.dart                         Pantalla principal y coordinación de guardado
  styles.dart                       Tema Material 3
  models/ticket.dart                Modelo RepairTicket y generador de ID
  data/db.dart                      Repositorio Sembast (TicketsDatabase)
  services/
    app_storage.dart                Carpeta de datos (con override para pruebas)
    ticket_media_store.dart         Copia y limpieza de fotos administradas
    mobile_upload_server.dart       Servidor HTTP local para fotos del celular
    ticket_pdf_service.dart         Generación, exportación e impresión de PDF
  widgets/
    ticket_ui.dart                  Componentes y helpers compartidos de interfaz
    ticket_form.dart                Formulario de alta/edición
    ticket_detail.dart              Detalle y acciones del ticket
    photo_lightbox.dart             Visor modal ampliado de fotografías
    ticket_list.dart                Lista lateral con búsqueda y filtros
    app_notification.dart           Notificaciones flotantes
assets/fonts/                       Fuente Roboto para PDF (con su licencia)
test/                               Pruebas unitarias y de widgets
windows/, android/, ios/, ...       Carpetas generadas por Flutter
```

## Solución de problemas

- **`flutter` no se reconoce:** agrega el SDK de Flutter al `PATH` o ejecuta los comandos desde una terminal configurada por Flutter.
- **Falla `flutter build windows`:** instala las herramientas de escritorio de Visual Studio y ejecuta `flutter doctor`.
- **El enlace del QR no abre en el celular:** verifica que ambos estén en la misma Wi-Fi, desactiva VPN o datos móviles que saquen al celular de la red local, y permite TickX en el Firewall para redes privadas. Mantén abierto el formulario mientras subes fotos; el enlace caduca al cerrarlo.
- **Una foto antigua aparece como imagen rota:** en tickets creados antes de que existiera la copia local de fotos, la ruta podía apuntar al archivo original. Edita el ticket, quita la foto rota y vuelve a agregarla para que se guarde una copia administrada.
- **No aparece el diálogo para guardar el PDF:** TickX intentará pedir una carpeta y, si tampoco es posible, lo guardará en `Descargas\TickX`.
- **No imprime:** revisa que la impresora esté instalada y disponible en Windows.

## Alcance actual

TickX es una herramienta interna sencilla, no un sistema administrativo completo. No incluye facturación, inventario de refacciones, cuentas de usuario, permisos, historial de cambios, sincronización entre equipos ni respaldo automático.
