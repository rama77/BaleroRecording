# Balero

Grabador nativo para macOS 15 o posterior. Abrí Balero.app con doble clic. Para mover los controles, arrastrá la barra de título o el cronómetro. El botón amarillo minimiza la ventana. El rojo cierra la ventana sin salir de la app. Para salir, usá ⌘Q. Para recuperar la ventana, hacé clic en Balero en el Dock o en el ícono circular de la barra de menús. Con Balero activo, ⌘1 también la centra en el monitor del puntero.

1. Elegí la pantalla, la cámara y el micrófono. Podés pasar a otra pantalla durante la grabación pulsando su fila. La marca verde indica cuál se captura. Se conserva el tamaño de video inicial y la burbuja pasa a la esquina inferior izquierda de la nueva pantalla. El panel permanece en su lugar. Si macOS duplica las pantallas, configurá un escritorio extendido para usarlas por separado. Con «Apagada» podés grabar sin cámara. Si no aparece un dispositivo, conectalo y revisá sus permisos en Ajustes del Sistema → Privacidad y seguridad.
2. Arrastrá la burbuja de cámara y ajustá su tamaño. Durante la grabación, el botón junto al nombre de la cámara alterna entre las entradas y la opción apagada. La burbuja debe permanecer en la pantalla que grabás.
3. Elegí si querés incluir el audio del sistema. Si apagás también el micrófono, solo se genera video sin sonido.
4. Pulsá Grabar pantalla. Aceptá los permisos que necesites y volvé a abrir Balero si macOS lo pide. Probá unos segundos antes de grabar una sesión larga.
5. El panel queda excluido de la captura de Balero. Si otra aplicación comparte la pantalla, usá Control + Opción + B para ocultar o recuperar el panel. También podés hacer clic en el ícono circular de Balero en la barra de menú o en el ícono del Dock para recuperarlo.
6. Pulsá Detener y guardar. Esperá a que termine la exportación. Grabaciones abre la carpeta ~/Movies/Balero. El MP4 incluye sonido y el M4A contiene la mezcla de las fuentes activas.

El tamaño mostrado corresponde al video. Balero solicita detener la captura si detecta menos de 500 MB libres. Reservá espacio adicional para la exportación, que puede necesitar una segunda copia del video cuando hay varias pistas.

## Instalación

En una Mac con herramientas de línea de comandos de Xcode, SDK de macOS 15 o posterior y `uv`, ejecutá `./build.sh` y después `./install.sh`. La primera compilación descarga Whisper. Abrí Balero desde Aplicaciones o con Spotlight. Si querés conservar el ícono en el Dock después de salir, usá el menú del ícono y elegí Opciones → Mantener en el Dock. Para actualizar, compilá y ejecutá `./install.sh --check`. Esta comprobación no instala ni restablece permisos. Si hay cambios, cerrá Balero y ejecutá `./install.sh`. Si la copia instalada ya es idéntica, el instalador la deja intacta.

## Desarrollo

Con las herramientas de línea de comandos de Xcode y el SDK de macOS 15 o posterior, ejecutá `./build.sh`. La app se firma localmente para la arquitectura de la Mac. Al recompilar, macOS puede volver a solicitar permisos.

Prueba de exportación con archivos sintéticos de una y dos pistas de audio:

```sh
swiftc -target "$(uname -m)-apple-macosx15.0" Sources/Media.swift Sources/Quality.swift Tests/MediaTest.swift -o .build/media-test
.build/media-test
```

## Desenfoque de cámara

Elegí una cámara y ajustá Desenfoque debajo de Tamaño. El extremo izquierdo desactiva el efecto. Podés cambiarlo mientras grabás. Balero recuerda la intensidad y procesa la imagen localmente con Vision y Core Image. Si no detecta a nadie, desenfoca toda la imagen. La separación puede ser imprecisa alrededor del pelo o con poca luz. El efecto se aplica a la burbuja de Balero y queda en el video.

## Reuniones y tutoriales

Abrí Opciones antes de grabar. Reunión elige hasta 720p a 15 fps, voz mono a 64 kb/s y oculta los controles cuando empieza la captura. Tutorial elige hasta 1080p a 30 fps, estéreo a 128 kb/s y resalta los clics en el video. También podés elegir hasta 4K y estéreo a 192 kb/s. La resolución conserva la proporción del monitor y no supera su tamaño nativo. Los kb/s son objetivos del codificador AAC. Una fuente mono no obtiene separación estéreo real.

Empezá a grabar antes de compartir toda la pantalla. Esperá a que desaparezca el panel. Si lo mostrás de nuevo, otras personas podrían verlo. También podés compartir una ventana específica o mover el panel a un monitor que no compartas. La barra del sistema y la cámara siguen visibles si compartís el escritorio completo.

| Atajo | Acción |
| --- | --- |
| ⌃⌥B | Mostrar u ocultar controles |
| ⌃⌥M | Guardar el momento actual |
| ⌃⌥S | Guardar un PNG de la pantalla grabada y marcar el momento |
| ⌃⌥P | Pausar o continuar |
| ⌃⌥Z | Activar o quitar zoom 2× alrededor del puntero |
| ⌃⌥D | Dibujar o borrar un recuadro |
| ⌃⌥R | Detener y guardar |

Al pausar se detiene la captura. Al continuar se inicia otro tramo. Balero une los tramos al guardar y conserva el material original si falla la exportación. La vista previa de cámara sigue activa durante la pausa. Los medidores de pico de micrófono y sistema aparecen mientras se graba con esas fuentes activadas.

El zoom modifica el encuadre del video. El botón del panel amplía el centro y el atajo usa el puntero. La cámara puede quedar fuera del encuadre. Desactivá el zoom para cambiar de monitor. Para dibujar, usá el atajo y arrastrá en la pantalla seleccionada. El recuadro amarillo desaparece a los seis segundos. El recuadro se ve en el escritorio y también puede verse al compartir pantalla. Las capturas PNG guardan la pantalla completa.

Los atajos usan Control y Opción. Si otra aplicación ocupa alguno, aparece en Opciones. Abrí el archivo HTML junto al MP4 para saltar a cada momento. Mantené ambos archivos en la misma carpeta sin renombrarlos. El archivo marcas.txt contiene la lista para copiar.

## Transcripción

Activá Transcribir al terminar o elegí Transcribir un audio existente en Opciones y seleccioná el M4A. Balero usa Whisper.cpp 1.8.2 con el modelo multilingüe small Q5_1 incluido. Funciona localmente, sin Dictado ni permisos de reconocimiento de voz. Dejá abierta la app hasta que aparezca Abrir TXT. Cada segmento muestra inicio y fin. Si ya existe un TXT, crea otro numerado. Cancelar guarda el texto parcial disponible. Los nombres propios, el ruido y las voces simultáneas pueden afectar la precisión.

La primera compilación requiere uv, curl e internet para descargar CMake, el código de Whisper.cpp y el modelo. Tools/build-whisper.sh comprueba el SHA-256 del modelo y compila el ejecutable con Metal. En uso normal no se descargan archivos.

Para probar la transcripción después de compilar la app:

```sh
say -v Mónica -o .build/speech/sample.aiff 'Esta es una prueba de reconocimiento de voz en español para grabar reuniones y tutoriales.'
swiftc -target "$(uname -m)-apple-macosx15.0" Sources/Media.swift Sources/Quality.swift Sources/Transcript.swift Tests/TranscriptTest.swift -o .build/transcript-test
.build/transcript-test
```

Para ejecutar todas las pruebas sintéticas después de compilar, usá `Tests/run.sh`.

### Permiso activado que Balero no reconoce

Si una actualización cambia la firma, el interruptor de macOS puede seguir asociado a la versión anterior. El instalador comprueba la firma y ofrece restablecer el permiso de pantalla cuando cambia. No concede acceso por su cuenta.

Para repararlo manualmente, cerrá Balero y ejecutá `tccutil reset ScreenCapture com.balero.recording`. Abrí `/Applications/Balero.app`, pulsá Permitir grabación de pantalla y autorizá Balero en Configuración del Sistema. Si macOS lo solicita, elegí Salir y volver a abrir. Verificá que el panel muestre Grabar pantalla.

La compilación usa firma ad hoc si no configuraste una identidad. Para reutilizar una identidad de firma del llavero, consultá `security find-identity -v -p codesigning` y usá `BALERO_SIGN_IDENTITY="nombre de la identidad" ./build.sh`. Para hacerla permanente, guardá solo el nombre o la huella pública en `~/Library/Application Support/Balero/signing-identity`. La variable tiene prioridad. Si la identidad configurada falla, la compilación conserva la última app válida. Nunca guardes la clave privada en el proyecto.

`Tests/InstallTest.sh` comprueba una instalación inicial, una copia idéntica, una firma inválida y un cambio de identidad con apps temporales. No modifica Aplicaciones ni los permisos.


### Prueba de ventana

Con una sesión gráfica de macOS abierta, ejecutá `Tests/window.sh`. La prueba abre una ventana temporal, comprueba su ubicación, la minimiza, ejecuta la recuperación que usa el Dock y prueba cerrar y mostrar los controles otra vez. No inicia capturas.
