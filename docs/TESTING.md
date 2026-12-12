# Protocolo de pruebas

## Compilación y pruebas automáticas

```sh
swift build -c release
swift test
```

Swift Testing comprueba las proporciones, los límites de los saltos, la recuperación tras un archivo inválido y la entrega del primer `CVPixelBuffer` mediante el vídeo H.264 de prueba. También comprueba la creación del pipeline cuando hay un dispositivo Metal accesible. Ejecuta las pruebas de vídeo en el sistema anfitrión con acceso a Metal y VideoToolbox. En el entorno restringido, VideoToolbox devolvió `kVTVideoDecoderMalfunctionErr` al solicitar el primer fotograma de un archivo que sí decodificó en el anfitrión.

Si la imagen sale negra pero se oye el audio, activa **D** y anota una línea de Terminal. Compara los callbacks de MTKView, los comandos enviados, las texturas adquiridas y las dimensiones del drawable. Incluye cualquier error de textura CoreVideo.

## BenQ TK700STi y gafas DLP-Link

El 9 de diciembre de 2026 el usuario confirmó que la imagen se veía bien tras corregir el arranque en negro con audio. Esta comprobación cubre la aparición de la imagen. El resto del protocolo físico sigue pendiente.

1. Conecta el BenQ por HDMI. En Pantallas de macOS selecciona 1920 × 1080 a 120 Hz. En el proyector selecciona **3D → Frame Sequential** y enciende las gafas. Mantén el firmware 1.03 de la referencia.
2. En la raíz del repositorio, lanza `.build/release/BenQ3DPlayer`. Pulsa **O** y abre `Assets/stereo_demo_sbs.mp4`. Comprueba que se proyecta en el BenQ, que las figuras se ven redondas y a distinta profundidad, y que no hay parpadeos o imágenes fantasma perceptibles. Pulsa **I** y verifica el cambio de profundidad. Pulsa **I** de nuevo para restaurar el orden.
3. Pulsa **O** y cancela el cuadro de diálogo. Confirma que la reproducción sigue. Abre `Assets/despicable_me_3d_test.mp4`, o una copia en un disco externo. Confirma que el sonido anterior cesa y que la proyección mantiene las proporciones. A 1920 × 1080 se esperan 20 píxeles arriba y abajo para esta muestra de 1920 × 1040.
4. Prueba **Espacio** dos veces, **←** y **→** en reproducción y en pausa, y repite varios saltos rápidos. Comprueba que el audio vuelve sincronizado, que en pausa la imagen mantiene profundidad y que cada salto no cambia la orientación de los ojos. Prueba **↑**, **↓** y **M** dos veces.
5. Pulsa **D**, deja reproducir durante al menos 30 segundos y comprueba los contadores de Terminal. La referencia histórica es aproximadamente 120 envíos/s y las adquisiciones deberían acercarse a 23,976/s o 30/s según el clip durante reproducción continua. Pulsa **D** de nuevo. Anota cualquier interrupción visible aunque los contadores parezcan estables.
6. Durante la reproducción intenta abrir un archivo de texto. Debe aparecer un aviso y, al cerrarlo, la película anterior debe continuar. Prueba también el cierre y reapertura de dos películas consecutivas.
7. Deja terminar la muestra. Debe quedar el último cuadro sin audio. Pulsa **Espacio** para volver al inicio y luego **Esc** para regresar a la ventana inicial. Pulsa **Esc** de nuevo para salir.


## Presentaciones y cadencia de v0.5

1. Con el BenQ a 120 Hz, abre el clip Half SBS de 30 FPS. Pulsa **D** y deja correr al menos 30 segundos. Guarda un tramo de líneas `MTKView:` y `Presentados por Metal:`. Deberían observarse alrededor de 120 envíos y presentaciones por segundo, con intervalos cercanos a 8,33 ms en condiciones estables.
2. Repite con el clip de 23,976 FPS. Compara los contadores de adquisición de vídeo y registra por separado cualquier pérdida de profundidad, parpadeo o cambio de fase percibido. Prueba también una pausa y un salto con **D** activo.
3. Observa si aparecen intervalos superiores a 12,5 ms o transiciones consecutivas al mismo ojo durante un tramo estable. Pulsa **I** como prueba separada. Una inversión intencional puede producir una transición al mismo ojo y conviene anotar cuándo ocurrió.

El error RMS se calcula respecto a un intervalo nominal de 1/120 s. Un intervalo largo señala una separación entre timestamps válidos superior a 1,5 veces ese intervalo. Los callbacks sin timestamp válido se cuentan aparte. Los eventos tardíos pueden desplazar el conteo entre ventanas de un segundo. Las cifras no reflejan por sí solas la señal HDMI ni la salida óptica del proyector.


### Primera medición en el BenQ PJ — 9 de diciembre de 2026

Prueba física comunicada por el usuario con `despicable_me_3d_test.mp4` (23,976 FPS), drawable de 1920 × 1080 y modo de 120 Hz.

| Ventana | Enviados a Metal (FPS) | Presentados por Metal (FPS) | Texturas adquiridas (FPS) |
| --- | ---: | ---: | ---: |
| 1, activación de D | 120,6 | 118,6 | 23,9 |
| 2 | 119,9 | 119,9 | 24,0 |
| 3 | 120,1 | 120,1 | 23,8 |
| 4 | 120,0 | 120,0 | 24,0 |

En las cuatro ventanas, los intervalos medio y máximo fueron de 8,33 ms y el error RMS fue de 0,00 ms a la resolución del informe. Hubo cero intervalos largos, cero callbacks sin timestamp y cero transiciones al mismo ojo. La diferencia de conteos al activar el diagnóstico es compatible con presentaciones cuyos callbacks cruzaron el límite de la ventana. Pendientes las capturas largas a 23,976 y 30 FPS, y las pruebas de pausa, saltos y recuperación de fase.


## Películas completas

El usuario confirmó en el BenQ que el MP4 completo de 1 h 34 min se ve bien al iniciar el reproductor y seleccionar el archivo desde **Abrir película…**. En una prueba automatizada separada, el mismo archivo entregó cuadros tras saltos a la mitad, al tramo final y de vuelta al minuto uno en pausa. La apertura por ruta en Terminal registró presentaciones de Metal en el BenQ, aunque el usuario no confirmó la imagen por esa vía.

Abre un MP4 Half SBS de una hora o más con **O** o pasando su ruta al ejecutable. Confirma la duración que aparece en Terminal. Pulsa **⇧→** varias veces, **T** para consultar la posición, y **⌥←** para regresar un minuto. Repite con el vídeo en pausa y comprueba la sincronía al continuar. Si el archivo está en un volumen externo, prueba el mismo recorrido desde ese volumen.

La prueba opcional de archivos largos requiere una muestra H.264 local de al menos una hora. Abre el archivo con el controlador, extrae el primer cuadro y comprueba que VideoToolbox entrega cuadros cerca de la mitad, a 15 segundos del final y al volver al minuto uno en pausa.

```sh
BENQ_LONG_TEST_FILE="/ruta/a/una/muestra.mp4" swift test -c release --filter opensLongMovieAndDecodesAfterDistantSeeks
```

## Paquete local y compatibilidad ampliada

- La compilación Release y las 12 pruebas pasaron con el MP4 completo. La prueba larga también pasó con el MKV original abriéndolo desde el controlador y utilizando la preparación temporal.
- La firma ad hoc del paquete pasó `codesign --verify --strict`. El ejecutable dentro del paquete abrió el MP4 completo en el BenQ PJ a 1920 × 1080. Tras el arranque, Metal informó aproximadamente 120 FPS en cuatro ventanas consecutivas. Queda la aceptación visual de esta compilación en el proyector.
- En el BenQ, selecciona **Imagen → Half SBS** y abre el MP4 validado. Confirma la profundidad y la sincronía. Prueba después **Reproducción → Controles…**, la selección de capítulos y el selector de pantalla.
- Para comprobar Top-Bottom, abre una muestra conocida y elige Half o Full según se haya empaquetado. Comprueba ojo por ojo que la mitad superior e inferior corresponden a sus vistas y que la relación de aspecto es correcta. Repite con Full SBS y 2D.


## Pantalla completa

Con la película en el BenQ, pulsa **F** o haz doble clic en la imagen. Redimensiona la ventana, vuelve a pantalla completa con **F** y sal con **Esc**. La ventana debe recuperar su tamaño dentro de la pantalla visible. Comprueba que la película sigue avanzando, se mantienen las proporciones, y el cursor y la barra se ocultan tras tres segundos fuera de los controles y reaparecen al moverlo. Con **D** activo, registra posibles huecos durante la transición por separado de la reproducción estable.


Comprueba que se puede pulsar o arrastrar la barra inferior hasta un punto concreto, también en pausa. Durante el arrastre, el tiempo mostrado corresponde al destino. Al soltar, comprueba que la reproducción continúa desde el punto elegido. En ventana, la barra debe permanecer visible debajo de la imagen. En pantalla completa, pulsa **T** para recuperarla. Comprueba el volumen y el silencio, y registra por separado el diagnóstico con la barra visible y oculta.
