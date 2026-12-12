
import math
import subprocess
from pathlib import Path
from PIL import Image, ImageDraw

WIDTH = 1920
HEIGHT = 1080
EYE_WIDTH = WIDTH // 2

FPS = 30
DURATION = 60
TOTAL_FRAMES = FPS * DURATION

OUTPUT = Path("Assets/despicable_me_3d_test.mp4")
OUTPUT.parent.mkdir(parents=True, exist_ok=True)

command = [
    "ffmpeg",
    "-y",
    "-f", "rawvideo",
    "-pixel_format", "rgb24",
    "-video_size", f"{WIDTH}x{HEIGHT}",
    "-framerate", str(FPS),
    "-i", "-",
    "-c:v", "h264_videotoolbox",
    "-b:v", "12M",
    "-pix_fmt", "yuv420p",
    "-movflags", "+faststart",
    str(OUTPUT)
]

process = subprocess.Popen(
    command,
    stdin=subprocess.PIPE
)


def render_eye(t, eye):

    image = Image.new(
        "RGB",
        (EYE_WIDTH, HEIGHT),
        (18, 24, 35)
    )

    draw = ImageDraw.Draw(image)

    # Cuadrícula de referencia
    for x in range(0, EYE_WIDTH, 60):
        draw.line(
            (x, 0, x, HEIGHT),
            fill=(35, 42, 52),
            width=1
        )

    for y in range(0, HEIGHT, 120):
        draw.line(
            (0, y, EYE_WIDTH, y),
            fill=(35, 42, 52),
            width=1
        )

    objects = [
        # Posición, color y disparidad
        (240, (65, 130, 220), 12),
        (480, (55, 180, 110), 0),
        (720, (220, 145, 55), -12)
    ]

    for index, (base_x, color, depth) in enumerate(objects):

        x = base_x + eye * depth

        y = 540 + math.sin(
            t * 1.4 + index
        ) * 150

        # Compensar el formato Half SBS
        rx = 55
        ry = 110

        draw.ellipse(
            (
                x - rx,
                y - ry,
                x + rx,
                y + ry
            ),
            fill=color,
            outline=(180, 180, 180),
            width=2
        )

    return image


try:
    for frame in range(TOTAL_FRAMES):

        t = frame / FPS

        left = render_eye(t, 1)
        right = render_eye(t, -1)

        sbs = Image.new(
            "RGB",
            (WIDTH, HEIGHT)
        )

        sbs.paste(left, (0, 0))
        sbs.paste(right, (EYE_WIDTH, 0))

        process.stdin.write(sbs.tobytes())

        if frame % FPS == 0:
            progress = frame / TOTAL_FRAMES * 100

            print(
                f"Generando: {progress:.1f}%",
                flush=True
            )

finally:
    process.stdin.close()
    return_code = process.wait()

if return_code != 0:
    raise RuntimeError("Error de FFmpeg")

print(f"Video generado: {OUTPUT}")
