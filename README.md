# Balero

Grabador nativo para macOS 15 o posterior. Abrí Balero.app con doble clic. Para mover los controles, arrastrá la barra de título o el cronómetro. El botón amarillo minimiza la ventana. El rojo cierra la ventana sin salir de la app. Para salir, usá ⌘Q. Para recuperar la ventana, hacé clic en Balero en el Dock o en el ícono circular de la barra de menús. Con Balero activo, ⌘1 también la centra en el monitor del puntero.

1. Elegí la pantalla, la cámara y el micrófono. Podés pasar a otra pantalla durante la grabación pulsando su fila. La marca verde indica cuál se captura. Se conserva el tamaño de video inicial y la burbuja pasa a la esquina inferior izquierda de la nueva pantalla. El panel permanece en su lugar. Si macOS duplica las pantallas, configurá un escritorio extendido para usarlas por separado. Con «Apagada» podés grabar sin cámara. Si no aparece un dispositivo, conectalo y revisá sus permisos en Ajustes del Sistema → Privacidad y seguridad.
2. Arrastrá la burbuja de cámara y ajustá su tamaño. Durante la grabación, el botón junto al nombre de la cámara alterna entre las entradas y la opción apagada. La burbuja debe permanecer en la pantalla que grabás.
3. Elegí si querés incluir el audio del sistema. Si apagás también el micrófono, solo se genera video sin sonido.
4. Pulsá Grabar pantalla. Aceptá los permisos que necesites y volvé a abrir Balero si macOS lo pide. Probá unos segundos antes de grabar una sesión larga.
5. El panel queda excluido de la captura de Balero. Si otra aplicación comparte la pantalla, usá Control + Opción + B para ocultar o recuperar el panel. También podés hacer clic en el ícono circular de Balero en la barra de menú o en el ícono del Dock para recuperarlo.
6. Pulsá Detener y guardar. Esperá a que termine la exportación. Grabaciones abre la biblioteca de videos de ~/Movies/Balero. El MP4 incluye sonido y el M4A contiene la mezcla de las fuentes activas.

El tamaño mostrado corresponde al video. Balero solicita detener la captura si detecta menos de 500 MB libres. Reservá espacio adicional para la exportación, que puede necesitar una segunda copia del video cuando hay varias pistas.

## Instalación

**Si cambia la firma, el instalador bloquea la actualización para proteger los permisos.** Revisá el resultado de `./install.sh --check` antes de cerrar la app. Para una migración intencional de firma, usá `./install.sh --allow-identity-change`. Es posible que debas volver a autorizar pantalla, micrófono y cámara. El instalador nunca reinicia permisos.

En una Mac con herramientas de línea de comandos de Xcode, SDK de macOS 15 o posterior y `uv`, ejecutá `./build.sh` y después `./install.sh`. La primera compilación descarga Whisper. Abrí Balero desde Aplicaciones o con Spotlight. Si querés conservar el ícono en el Dock después de salir, usá el menú del ícono y elegí Opciones → Mantener en el Dock. Para actualizar, compilá y ejecutá `./install.sh --check`. Esta comprobación no instala ni restablece permisos. Si hay cambios, cerrá Balero y ejecutá `./install.sh`. Si la copia instalada ya es idéntica, el instalador la deja intacta.

## Desarrollo

Con las herramientas de línea de comandos de Xcode y el SDK de macOS 15 o posterior, ejecutá `./build.sh`. La app se firma localmente para la arquitectura de la Mac. Al recompilar, macOS puede volver a solicitar permisos.

Prueba de exportación con archivos sintéticos de una y dos pistas de audio:

```sh
swiftc -target "$(uname -m)-apple-macosx15.0" Sources/Media.swift Sources/Quality.swift Sources/Clip.swift Sources/AudioTake.swift Sources/Teaching.swift Tests/MediaTest.swift -o .build/media-test
.build/media-test
```

## Desenfoque de cámara

Elegí una cámara y ajustá Desenfoque debajo de Tamaño. El extremo izquierdo desactiva el efecto. Podés cambiarlo mientras grabás. Balero recuerda la intensidad y procesa la imagen localmente con Vision y Core Image. Si no detecta a nadie, desenfoca toda la imagen. La separación puede ser imprecisa alrededor del pelo o con poca luz. El efecto se aplica a la burbuja de Balero y queda en el video.

## Reuniones y tutoriales

Elegí el modo en la ventana principal y ajustá la calidad en Opciones antes de grabar. Reunión elige hasta 720p a 15 fps, voz mono a 64 kb/s y oculta los controles cuando empieza la captura. Tutorial elige hasta 1080p a 30 fps, estéreo a 128 kb/s y resalta los clics en el video. También podés elegir hasta 4K y estéreo a 192 kb/s. La resolución conserva la proporción del monitor y no supera su tamaño nativo. Los kb/s son objetivos del codificador AAC. Una fuente mono no obtiene separación estéreo real.

Empezá a grabar antes de compartir toda la pantalla. Esperá a que desaparezca el panel. Si lo mostrás de nuevo, otras personas podrían verlo. También podés compartir una ventana específica o mover el panel a un monitor que no compartas. La barra del sistema y la cámara siguen visibles si compartís el escritorio completo.

| Atajo | Acción |
| --- | --- |
| ⌃⌥B | Mostrar u ocultar controles |
| ⌃⌥M | Guardar el momento actual |
| ⌃⌥S | Guardar un PNG de la pantalla grabada y marcar el momento |
| ⌃⌥P | Pausar o continuar |
| ⌃⌥Z | Activar o quitar zoom 2× alrededor del puntero |
| ⌃⌥D | Activar o cancelar un recuadro en Tutorial o Presentación |
| ⌃⌥R | Detener y guardar |

Al pausar se detiene la captura. Al continuar se inicia otro tramo. Balero une los tramos al guardar y conserva el material original si falla la exportación. La vista previa de cámara sigue activa durante la pausa. Los medidores de pico de micrófono y sistema aparecen mientras se graba con esas fuentes activadas.

En **Reunión**, hacé clic en el tiempo de grabación de la barra de menús para pausar, agregar un marcador, capturar o detener. En ambos modos, al terminar la captura vuelve el panel principal mientras se guarda el video. Durante la grabación podés abrirlo desde el Dock sin detenerla. El menú de macOS puede verse en otras apps si compartís el escritorio entero.

En **Tutorial**, arrastrá la barra desde las tres líneas. Pasá el puntero por cada botón para leer su función. Los puntos suspensivos abren los controles completos. Recuperá la barra desde el contador de macOS. Balero excluye su barra y su ventana principal del video y los PNG. Las aplicaciones de terceros controlan sus propias capturas.

Antes de grabar, **Mostrar barra** y **Menú circular** permiten ensayar y dibujar sin generar archivos. La X roja termina la presentación. En Tutorial y Presentación, el botón de cuatro círculos o ⌃⌥T abre el menú circular. Podés cambiar o desactivar ese atajo desde Opciones.

Elegí una herramienta y arrastrá sobre el monitor seleccionado. La paleta ofrece colores, grosores, óvalo, texto, deshacer y borrar. Para texto hacé clic, escribí y pulsá Retorno. Esc o clic derecho cancela el trazo. Cada dibujo terminado devuelve los clics a la aplicación que está debajo. Los dibujos se ven en el escritorio y se borran al pausar, cambiar de pantalla o terminar. Cubrir pinta un rectángulo negro fijo. No sigue ventanas ni protege información que ya apareció en el video.

La lupa amplía 2× el video donde hacés clic. Volvé a pulsarla para salir. En Opciones podés activar el zoom automático por clic o al detener el puntero durante 1,2 segundos. Al usar la lupa volvés al modo manual. La cámara puede quedar fuera del encuadre. Desactivá el zoom para cambiar de monitor. Los PNG guardan la pantalla completa.

## Grabar solo audio

Para una charla presencial, elegí el micrófono, apagá **Audio del sistema** y pulsá **Grabar solo audio**. Solo necesitás permiso de micrófono. Para incluir a quienes hablan por la Mac, activá **Audio del sistema**. macOS puede solicitar acceso a la captura de pantalla y audio del sistema. Podés apagar el micrófono si solo querés lo que suena en la Mac.

Balero apaga la cámara al empezar y guarda un M4A sin video. La calidad de audio y la transcripción automática se configuran en Opciones. En Reunión, hacé clic en el contador de la barra de menús para pausar, marcar o terminar. Si activaste dos fuentes o pausaste la grabación, esperá a que termine la mezcla. Los archivos temporales Pista-… se conservan si falla la mezcla.

## Biblioteca y edición

Abrí **Grabaciones** para ver videos y audios en la misma ventana. **Volver a controles** recupera el panel. El M4A que acompaña a un MP4 se agrupa con él. Los M4A independientes permiten reproducir, recortar, guardar audio, leer transcripciones y usar marcadores.

**Renombrar** cambia el nombre de la grabación y de los archivos asociados. **Papelera** muestra los archivos antes de pedir confirmación. Incluye audio, transcripciones, marcas, índice HTML y capturas vinculadas. Las copias editadas son independientes. Esperá a que termine la transcripción o la exportación antes de renombrar o eliminar.

### Editar un video

En **Grabaciones → Editar**, arrastrá el mouse sobre la tira de fotogramas en cualquier dirección para seleccionar un tramo. Un clic mueve el cabezal sin cambiar la selección. Ajustá los extremos verdes si hace falta. También podés mover el cabezal y pulsar **Inicio aquí** o **Fin aquí**, o escribir el tiempo en segundos o como horas, minutos y segundos con decimales. **Todo** vuelve a seleccionar el video completo y conserva los textos y la lista de clips.

- **Crear clip MP4** guarda solo el tramo elegido. El video original sigue abierto en la misma posición. Arrastrá sobre otro tramo y repetí para generar más clips sin usar la lista. **Guardar audio…** guarda el audio del tramo en un M4A nuevo. El original se conserva.
- En **Clips**, pulsá **Añadir selección** por cada tramo que quieras conservar. Usá la flecha izquierda para cambiar el orden. La cruz quita el tramo de la lista. **Exportar clips** crea archivos separados y **Unir en MP4** crea un solo video en ese orden. Para quitar una pausa del medio, añadí lo anterior y lo posterior a la pausa y uní ambos tramos.
- En **Textos**, ubicá el cabezal y pulsá **Añadir texto**. Empieza en ese instante si está dentro de la selección y dura hasta cuatro segundos inicialmente. Ajustá los tiempos con **Desde aquí** y **Hasta aquí** o con los campos numéricos. **Usar selección** aplica el intervalo verde al texto. Elegí color, fondo, tamaño y posición. Con el menú **Textos** podés volver a editar cada uno.
- **Ver selección** reproduce el tramo con los textos. Las barras bajo los fotogramas indican cuándo aparecen. Al exportar, los textos se incorporan al video. Los borradores se mantienen al cambiar de grabación durante la sesión. Exportá antes de salir de Balero para conservar la edición.

**Transcripción** permite buscar y saltar a una frase. Si falta el texto, pulsá **Transcribir**. **Marcadores** permite ir a los momentos guardados. Las copias editadas tienen su propia línea de tiempo y no heredan los marcadores ni la transcripción del original.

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

Antes de usar el micrófono o la cámara, Balero consulta el permiso en macOS. Solo pide acceso si todavía no elegiste una opción. Para cambiar tu decisión, abrí Ajustes del Sistema → Privacidad y seguridad → Micrófono o Cámara y buscá Balero. El permiso de audio del sistema es independiente.

Si Ajustes muestra un ícono roto o Balero pide acceso repetidamente aunque el interruptor esté activo, revisá en Consola los mensajes de `tccd` para `com.balero.recording`. El mensaje `Failed to match existing code requirement` indica que macOS tiene un permiso asociado a otra firma.

Cerrá Balero cuando termine de guardar. Ejecutá únicamente el comando correspondiente al servicio afectado.

| Servicio que figura en el registro | Comando |
| --- | --- |
| kTCCServiceScreenCapture | `tccutil reset ScreenCapture com.balero.recording` |
| kTCCServiceMicrophone | `tccutil reset Microphone com.balero.recording` |
| kTCCServiceCamera | `tccutil reset Camera com.balero.recording` |

Abrí `/Applications/Balero.app`. Para pantalla, pulsá **Permitir pantalla**. Para micrófono o cámara, seleccioná el dispositivo y usalo. Aceptá el pedido de macOS y elegí Salir y volver a abrir si lo solicita.

La compilación usa firma ad hoc si no configuraste una identidad. Para reutilizar una identidad de firma del llavero, consultá `security find-identity -v -p codesigning` y usá `BALERO_SIGN_IDENTITY="nombre de la identidad" ./build.sh`. Para hacerla permanente, guardá solo el nombre o la huella pública en `~/Library/Application Support/Balero/signing-identity`. La variable tiene prioridad. Si la identidad configurada falla, la compilación conserva la última app válida. Nunca guardes la clave privada en el proyecto.

`Tests/InstallTest.sh` comprueba una instalación inicial, una copia idéntica, una firma inválida y el bloqueo de un cambio de identidad con apps temporales. Comprueba que la copia instalada queda intacta. No modifica Aplicaciones ni los permisos.


### Prueba de ventana

Con una sesión gráfica de macOS abierta, ejecutá `Tests/window.sh`. La prueba abre una ventana temporal, comprueba su ubicación, la minimiza, ejecuta la recuperación que usa el Dock y prueba cerrar y mostrar los controles otra vez. No inicia capturas.
