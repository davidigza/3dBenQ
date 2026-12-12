# BenQ3DPlayer

- Continúa el desarrollo por fases según [ROADMAP.md](ROADMAP.md). La referencia física es la etiqueta Git `v0.3.1` (commit `e40e6e2`).
- Conserva la ruta AppKit, AVFoundation, CoreVideo y Metal mientras no exista una sustitución justificada y probada. Respeta el aislamiento del actor principal y el ciclo de vida de texturas, observadores y tareas.
- Compila Release, ejecuta las pruebas disponibles y registra cambios, verificaciones y límites. Distingue los envíos a Metal, las presentaciones informadas por macOS y la salida física del proyector.
- No modifiques el firmware ni los originales multimedia. No añadas películas o binarios grandes a Git. No ejecutes el generador si apunta a la muestra cinematográfica o a cualquier archivo que deba preservarse. No uses sudo ni subas datos sin autorización.
- La validación con proyector y gafas requiere observación física. Los criterios están en [docs/TESTING.md](docs/TESTING.md). Consulta [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) y [docs/RESEARCH.md](docs/RESEARCH.md) antes de cambiar el motor.
