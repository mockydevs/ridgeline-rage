"""Woven and printed cloth for the loose shirts: python assets/people/source/make_prints.py <sleeves.json of sleeves.gd> [out folder for the bare patterns]

Draws each pattern of PRINTS and lays it over the white picture of that figure's shirt, folds and seams and all:
assets/people/shirts/<name>_print.jpg. Run it after new shirts. The names are those of Person.PRINTS.
"""
import json
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

SHIRTS = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "shirts")
SIZE, METRE = 1024, 1010  # pixels of the picture, and of a metre of cloth in it
BUTTON, PEARL = (0.26, 0.15), "e6dfd0"  # GREY of make_collars.gd: there the buttons take their colour from
FINE = 4  # times as large while it is drawn


def rgb(text):
    return tuple(int(text[k:k + 2], 16) for k in (0, 2, 4))


def bands(width, stripes, ground):
    """A row of colours, one a pixel: stripes are (from, to, colour, how much of it) in parts of the width."""
    row = np.tile(np.array(rgb(ground), float), (width, 1))
    at = (np.arange(width) + 0.5) / width
    for a, b, colour, much in stripes:
        on = (at >= a) & (at < b)
        row[on] = row[on] * (1 - much) + np.array(rgb(colour), float) * much
    return row


def woven(metres, warp, weft=None, twill=True):
    """Threads that cross: where both have the colour it is full, elsewhere half, in the slant of a twill."""
    n = round(metres * METRE * FINE)
    down, over = bands(n, *warp), bands(n, *(weft or warp))
    y, x = np.mgrid[0:n, 0:n]
    mix = (0.5 + 0.18 * np.sign(np.sin((x + y) * 2 * np.pi / 10)) if twill else np.full((n, n), 0.5))[..., None]
    return Image.fromarray((down[None, :, :] * mix + over[:, None, :] * (1 - mix)).clip(0, 255).astype(np.uint8))


def lines(metres, stripes, ground, upright=True):
    n = round(metres * METRE * FINE)
    row = bands(n, stripes, ground)[None].repeat(n, 0)
    return Image.fromarray((row if upright else row.transpose(1, 0, 2)).astype(np.uint8))


def printed(metres, ground, draw, half_drop=True):
    """A tile; draw(pen, x, y, size) is called for each motif, also for those over the edges."""
    n = round(metres * METRE * FINE)
    tile = Image.new("RGB", (n, n), rgb(ground))
    pen = ImageDraw.Draw(tile)
    for x, y in [(0, 0), (1, 0), (0, 1), (1, 1)] + ([(0.5, 0.5)] if half_drop else []):
        draw(pen, x * n, y * n, n)
    return tile


def ring(pen, x, y, r, colour):
    pen.ellipse((x - r, y - r, x + r, y + r), fill=rgb(colour))


def turned(points, x, y, angle):
    c, s = np.cos(angle), np.sin(angle)
    return [(x + px * c - py * s, y + px * s + py * c) for px, py in points]


def leaf(length, width, start=0.0):
    t = np.linspace(0, 1, 24)
    side = np.sin(np.pi * t) ** 0.8 * width / 2
    return [(start + a * length, b) for a, b in zip(t, side)] + [(start + a * length, -b) for a, b in zip(t[::-1], side[::-1])]


def suns(pen, x, y, n):
    """Rings with rays round them, and small dots between."""
    for k in range(16):
        pen.polygon(turned(leaf(0.115 * n, 0.055 * n, 0.235 * n), x, y, 2 * np.pi * k / 16), fill=rgb("f2b22a" if k % 2 else "f4ead2"))
    for r, colour in ((0.225, "f4ead2"), (0.200, "b3261e"), (0.150, "f2b22a"), (0.110, "123a5c"), (0.060, "f4ead2"), (0.030, "b3261e")):
        ring(pen, x, y, r * n, colour)
    for k in range(4):
        ring(pen, x + 0.5 * n * np.cos(np.pi * k / 2), y + 0.5 * n * np.sin(np.pi * k / 2), 0.028 * n, "f2b22a")


def leaves(pen, x, y, n):
    """Flowers of eight leaves with veins."""
    for k in range(8):
        a = 2 * np.pi * k / 8
        pen.polygon(turned(leaf(0.27 * n, 0.115 * n, 0.045 * n), x, y, a), fill=rgb("f3ead6"))
        pen.polygon(turned(leaf(0.22 * n, 0.075 * n, 0.065 * n), x, y, a), fill=rgb("d8661f" if k % 2 else "e9a62b"))
        pen.line(turned([(0.08 * n, 0), (0.26 * n, 0)], x, y, a), fill=rgb("f3ead6"), width=max(1, round(0.010 * n)))
    ring(pen, x, y, 0.065 * n, "f3ead6")
    ring(pen, x, y, 0.042 * n, "7a1f3d")


def steps(pen, x, y, n):
    """Diamonds within diamonds."""
    for r, colour in ((0.49, "141414"), (0.42, "e8b422"), (0.33, "141414"), (0.26, "c8371f"), (0.17, "f1e7cf"), (0.09, "1d6b45")):
        pen.polygon([(x - r * n * 0.98, y), (x, y - r * n * 0.98), (x + r * n * 0.98, y), (x, y + r * n * 0.98)], fill=rgb(colour))


def dots(pen, x, y, n):
    ring(pen, x, y, 0.13 * n, "f4eee2")


PRINTS = {
    "man3": lambda: woven(0.085, ([(0.0, 0.34, "7d2b26", 1.0), (0.44, 0.50, "e7d9b8", 1.0), (0.60, 0.90, "2f4a3a", 1.0), (0.73, 0.77, "d9a441", 1.0)], "1d2a44")),
    "man4": lambda: lines(0.012, [(0.0, 0.30, "3f6ea5", 1.0)], "f1efe8"),
    "man3_c": lambda: woven(0.060, ([(0.0, 0.36, "141216", 1.0), (0.62, 0.68, "141216", 1.0), (0.80, 0.86, "141216", 1.0)], "b81f1c")),
    "man6_c": lambda: printed(0.115, "14324f", suns),
    "man4_c": lambda: lines(0.055, [(0.0, 0.45, "8a2f28", 1.0), (0.47, 0.51, "8a2f28", 1.0)], "ece5d3", False),
    "woman_b": lambda: printed(0.120, "125a55", leaves),
    "woman3": lambda: printed(0.034, "8d2f45", dots),
    "woman5_b": lambda: lines(0.028, [(0.0, 0.42, "1f3157", 1.0)], "f3f1ea", False),
    "woman6_c": lambda: printed(0.100, "f1e7cf", steps),
}


def main():
    sleeves = json.load(open(sys.argv[1]))
    for name, pattern in PRINTS.items():
        tile = pattern()
        if len(sys.argv) > 2:
            tile.resize((400, 400), Image.LANCZOS).save(os.path.join(sys.argv[2], name + ".png"))
        # Whole tiles at their own size would leave seams at odd pixels: lay them large, then shrink.
        cloth = Image.new("RGB", (SIZE * FINE, SIZE * FINE))
        for x in range(0, SIZE * FINE, tile.width):
            for y in range(0, SIZE * FINE, tile.height):
                cloth.paste(tile, (x, y))
        cloth = cloth.resize((SIZE, SIZE), Image.BOX)
        # Sleeves lie a quarter turned in the picture.
        mask = Image.new("L", (SIZE, SIZE))
        pen = ImageDraw.Draw(mask)
        for corners in sleeves[name.split("_")[0]]:
            pen.polygon([(u * SIZE, v * SIZE) for u, v in corners], fill=255, outline=255)
        cloth.paste(cloth.rotate(90), (0, 0), mask.filter(ImageFilter.MaxFilter(9)))
        cloth = np.asarray(cloth, float) / 255
        plain = np.asarray(Image.open(os.path.join(SHIRTS, name.split("_")[0] + ".jpg")).convert("RGB"), float) / 255
        # What the white shirt darkens, a dye darkens too; its white is not quite white.
        made = cloth * np.minimum(plain / 0.93, 1.0)
        x, y = (round(part * SIZE) for part in BUTTON)
        made[y - 16:y + 16, x - 16:x + 16] = np.array(rgb(PEARL)) / 255
        Image.fromarray((made * 255).round().astype(np.uint8)).save(os.path.join(SHIRTS, name + "_print.jpg"), quality=86, subsampling=0)
        print(name, tile.size)


main()
