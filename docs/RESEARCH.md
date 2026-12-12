# Investigación técnica

## Metal y cadencia

El diagnóstico llama a `addPresentedHandler` en los drawables enviados mientras **D** está activado y recoge `presentedTime` junto con el ojo dibujado. Correlacionar cada presentación con su identificador de envío y PTS de vídeo sigue pendiente. La presentación informada por macOS no mide la emisión HDMI, la exposición del DLP ni el obturador de las gafas. [MTLDrawable.addPresentedHandler](https://developer.apple.com/documentation/metal/mtldrawable/addpresentedhandler(_:)).

Evaluar `CAMetalDisplayLink` con un `CAMetalLayer` y contrastar el timestamp objetivo con la distribución medida utilizando MTKView. A 120 Hz hay 60 parejas por segundo. Es necesario medir la repetición de cuadros a cada cadencia y conservar la misma muestra para ambos ojos. [CAMetalDisplayLink](https://developer.apple.com/documentation/quartzcore/cametaldisplaylink).

## Backend multimedia

AVFoundation conserva la ruta de referencia con audio, reloj y salida CoreVideo. Para v0.6, probar libavformat/libavcodec en una rama experimental y medir decodificación VideoToolbox, transferencia de buffers a Metal, sincronización de audio y coste de integrar pistas, subtítulos y capítulos. En paralelo, comprobar si la API de render de libmpv permite acceder a los cuadros y PTS requeridos para controlar ambas vistas y su cadencia. La decisión depende de las pruebas, el empaquetado y las licencias. [API de decodificación FFmpeg](https://ffmpeg.org/doxygen/trunk/group__lavc__decoding.html) y [API de render de libmpv](https://github.com/mpv-player/mpv/blob/master/include/mpv/render.h).

## Blu-ray 3D sin protección

La prueba de v0.8 debe recorrer UDF (evaluar libudfread), selección de títulos y playlists MPLS en BDMV (evaluar libbluray), acceso a M2TS/SSIF y decodificación de las vistas base y dependiente de H.264 MVC. La capacidad de listar títulos, demultiplexar o decodificar H.264 base no acredita la decodificación multivista. Se exige una captura con dos vistas distintas de 1920 × 1080, PTS compatibles y geometría estereoscópica esperada. Las capacidades MVC de las versiones concretas de FFmpeg, VideoToolbox y libbluray siguen pendientes de prueba. La ISO de Cars localizada mide 48.067.641.344 bytes y 7-Zip pudo enumerar UDF 2.50 y BDMV, con 396 archivos MPLS y 175 SSIF. Esto verifica la estructura de directorios y la lectura del prefijo de un segmento, con la integridad completa del contenido por comprobar. En un prefijo de 24 MiB de `00935.ssif`, FFmpeg 9.1 detectó dos pistas H.264. La pista base informó 1920 × 1080 y entregó los 12 cuadros solicitados. La otra pista quedó sin dimensiones y produjo cero cuadros con errores de SPS. La documentación de FFmpeg describe multivista para MV-HEVC. Esa capacidad corresponde a otro códec. [Decodificadores de FFmpeg](https://ffmpeg.org/ffmpeg-codecs.html).


La compatibilidad MKV actual usa el ejecutable FFmpeg del sistema y prepara un MP4 temporal. Evita redistribuir bibliotecas y conserva el decodificador y el renderer conocidos. El coste observado con el MKV de 94 minutos es de unos 136 segundos antes de reproducir y unos 3,9 GB de espacio temporal. Una arquitectura con demultiplexado en streaming sigue siendo el objetivo para evitar esa espera.
