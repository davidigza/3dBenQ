# BenQ3DPlayer

Reproductor nativo de vídeo estereoscópico para macOS y pantallas con modo Frame Sequential. La v0.4 abre películas locales directamente con AVFoundation y solicita 120 FPS en Metal. Si macOS detecta una pantalla con «BenQ» en el nombre, la aplicación la usa al iniciar la reproducción. En su defecto, usa la principal.

## Compilación y uso

En el entorno de referencia, instala Xcode con Swift 6.4 y ejecuta desde la raíz del repositorio:

```sh
swift build -c release
.build/release/BenQ3DPlayer
```

En el BenQ TK700STi, configura 1920 × 1080 a 120 Hz en macOS, habilita Frame Sequential en el proyector y enciende las gafas DLP-Link. Abre un MP4 Half SBS compatible desde el botón inicial o el teclado. El selector admite archivos de cualquier volumen montado que macOS permita leer. La aplicación no requiere tener archivos en `Assets` para arrancar.

Para abrir una película completa directamente desde Terminal, pasa su ruta entre comillas. También funciona con el botón **Abrir película…**.

```sh
.build/release/BenQ3DPlayer "/Volumes/Mis películas/Película Half SBS.mp4"
```

Si necesitas ver los mensajes desde el arranque, pon `--diagnostics` antes de la ruta. El reproductor imprime primero `Abriendo:`, luego `Archivo abierto:` cuando el elemento está listo y las estadísticas durante la reproducción.

## Aplicación local

En un Mac con Xcode y Swift 6.4, ejecuta `bash Scripts/build_app.sh`. El comando imprime la ruta de la aplicación firmada ad hoc en `.build/distribution`. Puedes abrir ese paquete desde Finder o elegirlo con **Abrir con**. Requiere macOS 14 o posterior, Metal y, para MKV, FFmpeg instalado por separado.

Puedes arrastrar un archivo al lanzador. Usa **Imagen** para seleccionar Half/Full SBS, Half/Full Top-Bottom, 2D, convergencia y pantalla. La barra inferior muestra el progreso, el tiempo transcurrido, el restante y la duración. Haz clic o arrastra sobre la barra para ir a otro punto. En pantalla completa, mueve el ratón o pulsa **T** para mostrar los controles. Las pistas y capítulos que AVFoundation exponga aparecen en el mismo menú.

La película empieza a pantalla completa. En ese modo el Dock y la barra de menús se ocultan automáticamente, y los controles y el puntero se ocultan tras tres segundos de inactividad fuera de la barra. Mueve el ratón para recuperarlo. El modo ventana conserva el tamaño y la posición durante la sesión. Puedes volver a pantalla completa con el botón verde.

Los MKV y MK3D se preparan localmente con FFmpeg antes de iniciar la reproducción. Se conserva el vídeo, se convierten las pistas de audio a AAC y se necesita espacio temporal para el MP4. Al cerrar o cambiar de archivo se elimina la copia temporal. El original se abre solo para lectura. Las ISOs Blu-ray 3D, las entradas Frame Sequential y los subtítulos siguen pendientes.

El paquete es para uso local. Una distribución pública requiere una identidad de firma, notarización y decidir la licencia del código. El paquete no redistribuye FFmpeg.

## Atajos

| Tecla | Acción |
| --- | --- |
| O o ⌘O | Abrir película |
| Espacio | Pausar, continuar o volver al principio tras el final |
| ← / → | Retroceder o avanzar 10 segundos |
| ⌥← / ⌥→ | Saltar 1 minuto |
| ⇧← / ⇧→ | Saltar 5 minutos |
| T | Mostrar la barra de progreso y registrar los tiempos en Terminal |
| ↑ / ↓ | Subir o bajar el volumen del reproductor en pasos del 10 % |
| I | Invertir ojos a partir de la próxima pareja |
| M | Silenciar o recuperar el nivel de audio |
| D | Activar o desactivar las estadísticas en Terminal |
| F, doble clic o ⌃⌘F | Alternar ventana y pantalla completa |
| Esc | Salir de pantalla completa, volver al selector o cerrar desde el selector |

Half SBS es el formato inicial. La selección de **Imagen** se guarda entre sesiones. Para la primera prueba usa un MP4 H.264 Half SBS, con AAC si tiene audio. El diagnóstico cuenta envíos a Metal, texturas adquiridas y presentaciones que Metal informa con un timestamp válido. También mide la cadencia y señala transiciones consecutivas al mismo ojo. Consulta el [protocolo de pruebas](docs/TESTING.md) para verificar la salida 3D y la [hoja de ruta](ROADMAP.md) para el resto de formatos.
