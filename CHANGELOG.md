# Historial de versiones

## v0.5 — En desarrollo

- Apertura MKV con preparación temporal mediante FFmpeg. Selección de audio y navegación por capítulos expuestos por AVFoundation.
- Selección manual de formatos SBS y Top-Bottom completos o comprimidos, modo 2D y ajuste de convergencia.
- Panel SwiftUI de transporte, archivos recientes, preferencias de pantalla y arrastrar archivos.
- Paquete local `.app` con icono y firma ad hoc.

- Apertura por ruta en Terminal, control de tiempo y saltos de uno y cinco minutos para películas largas.

- Diagnóstico de presentaciones de Metal, intervalos y desviación respecto a 120 Hz. Cuenta transiciones consecutivas al mismo ojo entre presentaciones con imagen.

## v0.4

- Apertura por selector de macOS con validación asíncrona de vídeo y manejo de errores.
- Pausa y continuación, saltos de diez segundos, volumen, silencio, inversión de ojos, estadísticas bajo demanda y cierre contextual.
- Conservación del último cuadro al terminar, con repetición desde el principio mediante Espacio.
- Ajuste Half SBS al tamaño del drawable con barras simétricas, y limpieza de observadores, audio y texturas al cambiar de archivo.
- Superficie Metal inicializada con dimensiones de pantalla y conexión de la salida de vídeo al estar listo el elemento. Las estadísticas incluyen callbacks de dibujo y dimensiones del drawable.
- Pruebas automatizadas de proporciones, límites de los saltos y recuperación tras errores de apertura. Validación con proyector pendiente.

## v0.3.1

- Reproducción comprobada físicamente con una muestra cinematográfica Half SBS H.264 de 1920 × 1040 a 23,976 FPS y AAC LC 5.1 a 48 kHz. Profundidad, fluidez y sincronía perceptualmente correctas.
- Referencia recuperable en `v0.3.1` (`e40e6e2557874fd4d464af7117c88fcc5bda7c90`).

## v0.3

- Reproducción del vídeo sintético Half SBS a 30 FPS con AVPlayer, CoreVideo y Metal. Aproximadamente 120 envíos a Metal por segundo en el proyector.

## v0.2

- Demostración física de profundidad mediante figuras con disparidad horizontal.

## v0.1

- Prueba física de separación ocular alternando rojo y verde a 120 FPS.
