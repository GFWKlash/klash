#!/usr/bin/env python3
# Makes the Windows application icon, src/assets/klash.ico: the Klash cat
# on the blue tile of klash.icns, squared off at the corners as Windows
# icons are and filling more of the canvas, in the sizes Explorer and the
# taskbar pick from.
#
#   python3 tools/make_windows_icon.py
#
# Needs Pillow (python3 -m pip install Pillow). The result is committed, so
# this only has to run when the logo or the design changes; it prints
# nothing and overwrites the icon.

import io
import math
import os
import struct

from PIL import Image, ImageDraw

# A rounded rectangle: the corner radius as a fraction of the canvas
CORNER = 0.22
TILE_HALF = 0.47
# From the top of the tile to its bottom
BLUE_TOP = (0x3D, 0xA9, 0xF7)
BLUE_BOTTOM = (0x0E, 0x7F, 0xE0)
# The logo's side as a fraction of the canvas
CAT = 0.70
# Drawn this large and reduced, for smooth edges
DRAWN = 4096
# Up to 256 (the largest an .ico holds); the small ones get a bigger cat,
# which keeps it legible when a taskbar or a title bar scales it down
SIZES = [16, 20, 24, 32, 40, 48, 64, 128, 256]


def tile_mask(size):
    radius = size * CORNER
    mask = Image.new("L", (size, size), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        (size / 2 - size * TILE_HALF, size / 2 - size * TILE_HALF,
         size / 2 + size * TILE_HALF, size / 2 + size * TILE_HALF),
        radius=radius, fill=255)
    return mask


def icon(size):
    drawn = Image.new("RGBA", (DRAWN, DRAWN), (0, 0, 0, 0))
    gradient = Image.new("RGB", (1, DRAWN))
    for row in range(DRAWN):
        gradient.putpixel((0, row), tuple(int(top + (bottom - top) * row / (DRAWN - 1))
                                          for top, bottom in zip(BLUE_TOP, BLUE_BOTTOM)))
    drawn.paste(gradient.resize((DRAWN, DRAWN)), (0, 0), tile_mask(DRAWN))

    here = os.path.dirname(os.path.abspath(__file__))
    logo = Image.open(os.path.join(here, "..", "src", "assets", "logo.png")).convert("RGBA")
    side = int(DRAWN * (CAT if size >= 48 else 0.80))
    drawn.alpha_composite(logo.resize((side, side), Image.LANCZOS),
                          ((DRAWN - side) // 2, (DRAWN - side) // 2))
    return drawn.resize((size, size), Image.LANCZOS)


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    icon_path = os.path.join(here, "..", "src", "assets", "klash.ico")
    # An .ico is a directory of entries, each pointing at an image. Since
    # Windows Vista an entry may be a PNG, which keeps the frames as
    # rendered here instead of resampling a single large one; Explorer,
    # the taskbar and the title bar each pick the size that suits them.
    frames = []
    for size in SIZES:
        png = io.BytesIO()
        icon(size).save(png, format="PNG")
        frames.append((size, png.getvalue()))
    with open(icon_path, "wb") as file:
        file.write(struct.pack("<HHH", 0, 1, len(frames)))
        offset = 6 + 16 * len(frames)
        for size, data in frames:
            file.write(struct.pack("<BBBBHHII", size % 256, size % 256, 0, 0, 1, 32,
                                   len(data), offset))
            offset += len(data)
        for _, data in frames:
            file.write(data)


if __name__ == "__main__":
    main()
