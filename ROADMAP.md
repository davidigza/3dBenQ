# Hoja de ruta

| Versión | Objetivo | Estado |
| --- | --- | --- |
| v0.1–v0.3.1 | Validar separación ocular, percepción de profundidad, vídeo Half SBS en Metal y reproducción cinematográfica con audio | Validado físicamente en la instalación de referencia |
| v0.4 | Selector local, controles de teclado, errores, fin de película, reemplazo de medios y ajuste Half SBS con barras | Implementado. Imagen confirmada en el BenQ tras corregir el arranque en negro. Resto del protocolo físico pendiente |
| v0.5 | Registrar presentaciones, intervalos y jitter. Evaluar CAMetalDisplayLink, fase ocular y recuperación. Medir cadencias de 23,976, 24, 25, 30, 50 y 60 FPS | En curso. Diagnóstico de presentaciones y cadencia implementado |
| v0.6 | Evaluar FFmpeg frente a libmpv y VideoToolbox. Reproducción directa MKV, MP4 y MOV con H.264/HEVC y audio DTS, DTS-HD MA, AC-3, TrueHD, AAC y PCM. Pistas, subtítulos y capítulos | En curso. Apertura MKV con preparación temporal, audio y capítulos |
| v0.7 | Full SBS, Half/Full Top-Bottom, Frame Sequential y 2D. Detección por metadatos y selección manual, convergencia, corrección de aspecto y escalado | En curso. Formatos empacados y 2D seleccionables, convergencia y ajuste de aspecto |
| v0.8 | Evaluar ISO Blu-ray 3D sin protección, UDF, BDMV/MPLS, M2TS/SSIF y salida de ambas vistas MVC 1080p | Estructura UDF y SSIF comprobada parcialmente en Cars. FFmpeg 9.1 entrega la vista base, pista dependiente pendiente |
| v0.9 | SwiftUI/AppKit, arrastrar archivos, progreso y tiempos, pantalla completa, pantalla y formato seleccionables, ajustes oculares y convergencia, pistas, ficha técnica, preferencias, historial y diagnóstico | En curso. Arrastrar archivos, panel SwiftUI, pantalla, recientes y preferencias |
| v1.0 | Empaquetar `.app`, icono, persistencia, compilación Release, perfilado, pruebas y documentación de distribución y licencias | Paquete local ARM64 con icono y firma ad hoc. Distribución pública pendiente |
