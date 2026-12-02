#!/usr/bin/env python3
# Makes the macOS app icon, src/assets/klash.icns: the Klash cat on the
# rounded tile macOS app icons come on, in the blue of klash.svg.
#
#   python3 tools/make_macos_icon.py
#
# Needs Pillow (python3 -m pip install Pillow) and iconutil (macOS). The
# result is committed, so this only has to run when the logo or the design
# changes; it prints nothing and overwrites the icon.

import math
import os
import shutil
import subprocess
import tempfile

from PIL import Image, ImageDraw

# The tile: a superellipse of this exponent comes close to the system's
# continuously curved corners, and takes 824 of the 1024 points of the
# canvas, leaving the margin the system's icons keep
CURVE = 5.0
TILE_HALF = 0.4025
# From the top of the tile to its bottom
BLUE_TOP = (0x3D, 0xA9, 0xF7)
BLUE_BOTTOM = (0x0E, 0x7F, 0xE0)
# The logo's side as a fraction of the canvas
CAT = 0.66
# Drawn this large and reduced, for smooth edges
DRAWN = 4096
SIZES = [16, 32, 128, 256, 512]


def tile_mask(size):
    points = []
    for step in range(3600):
        angle = 2 * math.pi * step / 3600
        cos, sin = math.cos(angle), math.sin(angle)
        points.append((size / 2 + size * TILE_HALF * math.copysign(abs(cos) ** (2 / CURVE), cos),
                       size / 2 + size * TILE_HALF * math.copysign(abs(sin) ** (2 / CURVE), sin)))
    mask = Image.new("L", (size, size), 0)
    ImageDraw.Draw(mask).polygon(points, fill=255)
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
    side = int(DRAWN * CAT)
    drawn.alpha_composite(logo.resize((side, side), Image.LANCZOS),
                          ((DRAWN - side) // 2, (DRAWN - side) // 2))
    return drawn.resize((size, size), Image.LANCZOS)


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    icon_path = os.path.join(here, "..", "src", "assets", "klash.icns")
    work = tempfile.mkdtemp(prefix="klash-icon-")
    try:
        iconset = os.path.join(work, "klash.iconset")
        os.mkdir(iconset)
        for size in SIZES:
            icon(size).save(os.path.join(iconset, "icon_%dx%d.png" % (size, size)))
            icon(size * 2).save(os.path.join(iconset, "icon_%dx%d@2x.png" % (size, size)))
        subprocess.run(["iconutil", "-c", "icns", iconset, "-o", icon_path], check=True)
    finally:
        shutil.rmtree(work)


if __name__ == "__main__":
    main()
