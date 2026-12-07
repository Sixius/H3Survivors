"""Draws the UI placeholders in assets/placeholder/ui/ that windows and buttons
use before the player has imported HoMM3's art, as in the install screen of a
downloaded game. Each is one flat colour with a plain edge; only the colours
follow HoMM3's dialogs. Sizes fit the margins in ui/homm3_theme.tres (window 20,
button and title 6, panel, tooltip and status bar 4).

    python tools/make_placeholder_ui.py

Standard library only.
"""

import struct
import zlib
from pathlib import Path

OUT = Path(__file__).resolve().parent.parent / "assets" / "placeholder" / "ui"

# HoMM3's dialog colours.
BROWN = (70, 45, 25)
BROWN_DARK = (45, 29, 16)
BROWN_LIGHT = (100, 65, 36)
GREY = (78, 74, 70)
GOLD_LIGHT = (249, 234, 151)
GOLD = (214, 180, 95)
GOLD_DARK = (150, 120, 60)
RED = (148, 0, 0)
BLACK = (0, 0, 0)


def write_png(path, width, height, pixels):
    """pixels: rows of (r, g, b)."""
    raw = b"".join(b"\0" + bytes(c for p in row for c in p + (255,)) for row in pixels)

    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

    data = (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))
    path.write_bytes(data)


def box(width, height, fill, edges):
    """A flat fill with one-pixel edges, outermost first."""
    pixels = [[fill] * width for _ in range(height)]
    for inset, color in enumerate(edges):
        for x in range(inset, width - inset):
            pixels[inset][x] = pixels[height - 1 - inset][x] = color
        for y in range(inset, height - inset):
            pixels[y][inset] = pixels[y][width - 1 - inset] = color
    return pixels


def main():
    """Draws each placeholder and writes it to assets/placeholder/ui/."""
    OUT.mkdir(parents=True, exist_ok=True)
    pictures = {
        "window_frame": box(48, 48, BROWN, [GOLD, GOLD, RED, RED, RED, GOLD]),
        "window_title": box(24, 24, BROWN_DARK, [GOLD]),
        "panel_bg": box(16, 16, BROWN_DARK, [GOLD_DARK]),
        "tooltip": box(16, 16, BROWN_DARK, [GOLD]),
        "button_normal": box(24, 24, BROWN, [GOLD]),
        "button_hover": box(24, 24, BROWN_LIGHT, [GOLD_LIGHT]),
        "button_pressed": box(24, 24, BROWN_DARK, [GOLD]),
        "button_disabled": box(24, 24, GREY, [GOLD_DARK]),
        "button_focus": box(24, 24, BROWN, [GOLD_LIGHT]),
        "status_bar": box(24, 24, BROWN_DARK, [BLACK]),
    }
    for name, pixels in pictures.items():
        write_png(OUT / f"{name}.png", len(pixels[0]), len(pixels), pixels)
        print(f"{name}.png {len(pixels[0])}x{len(pixels)}")


if __name__ == "__main__":
    main()
