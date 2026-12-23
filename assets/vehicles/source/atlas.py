"""Paints the one atlas every vehicle shares, and its roughness/metallic map. No images are loaded.

Image coordinates: pixels, y down. Body swatches are read by height: the bottom of a band is the
ground and its top is 4 m up, so the murram dust sits on the lower part of every vehicle.
"""
import math

import numpy as np

SIZE = 2048
HEIGHT_SPAN = 4.0
PAINT = (0, 832, 2048, 384)
SWATCH_Y, SWATCH_H, SWATCH_W = 1216, 384, 80
ART_VAN = (0, 0, 1024, 448)
ART_BUS = (1024, 0, 1024, 448)
ART_VAN_END = (0, 448, 512, 384)
ART_BUS_END = (512, 448, 512, 384)
ART_WHITE = (1024, 448, 256, 384)
SIGNS = (1280, 448, 768, 384)
STICKERS = (1248, 1600, 800, 64)
TREAD = (0, 1600, 256, 128)
RIM = (256, 1600, 128, 128)
HEAD = (384, 1600, 128, 128)
BRAKE = (512, 1600, 128, 128)
AMBER = (640, 1600, 128, 128)
PLATE_Y, PLATE_W, PLATE_H = 1728, 256, 64

DUST = np.array((0.55, 0.30, 0.18))

# name: (colour, roughness, metallic, dust strength, grain)
SWATCHES = {
    "black": ((0.045, 0.045, 0.05), 0.55, 0.0, 0.8, 0.02),
    "trim": ((0.11, 0.11, 0.12), 0.6, 0.0, 0.55, 0.03),
    "chrome": ((0.72, 0.74, 0.76), 0.28, 0.9, 0.6, 0.02),
    "steel": ((0.38, 0.38, 0.39), 0.5, 0.7, 0.9, 0.05),
    "chassis": ((0.085, 0.08, 0.08), 0.75, 0.3, 1.0, 0.04),
    "under": ((0.03, 0.025, 0.022), 0.95, 0.0, 0.5, 0.01),
    "interior": ((0.17, 0.16, 0.15), 0.85, 0.0, 0.0, 0.02),
    "seat": ((0.20, 0.15, 0.13), 0.9, 0.0, 0.0, 0.04),
    "glass": ((0.10, 0.15, 0.18), 0.06, 0.0, 0.15, 0.0),
    "window": ((0.055, 0.085, 0.105), 0.10, 0.2, 0.35, 0.0),
    "white": ((0.80, 0.80, 0.77), 0.45, 0.0, 0.8, 0.02),
    "yellow": ((0.93, 0.68, 0.04), 0.4, 0.0, 0.7, 0.02),
    "wood": ((0.45, 0.28, 0.15), 0.85, 0.0, 0.9, 0.16),
    "rust": ((0.42, 0.20, 0.11), 0.8, 0.3, 0.9, 0.14),
    "hessian": ((0.62, 0.50, 0.31), 0.95, 0.0, 0.5, 0.12),
    "sisal": ((0.76, 0.72, 0.62), 0.95, 0.0, 0.4, 0.09),
    "charcoal": ((0.075, 0.07, 0.07), 0.8, 0.0, 0.25, 0.08),
    "cabbage": ((0.38, 0.55, 0.22), 0.75, 0.0, 0.2, 0.12),
    "canvas": ((0.13, 0.16, 0.14), 0.92, 0.0, 0.6, 0.06),
    "skin_a": ((0.34, 0.20, 0.13), 0.7, 0.0, 0.0, 0.02),
    "skin_b": ((0.22, 0.13, 0.09), 0.7, 0.0, 0.0, 0.02),
    "skin_c": ((0.46, 0.30, 0.20), 0.7, 0.0, 0.0, 0.02),
    "hair": ((0.035, 0.028, 0.025), 0.9, 0.0, 0.0, 0.02),
    "shirt_a": ((0.18, 0.33, 0.55), 0.9, 0.0, 0.0, 0.04),
    "shirt_b": ((0.72, 0.70, 0.64), 0.9, 0.0, 0.0, 0.04),
}
# A second row for more colours: index continues past the first 25.
MORE = {
    "shirt_c": ((0.55, 0.16, 0.12), 0.9, 0.0, 0.0, 0.04),
    "shirt_d": ((0.17, 0.40, 0.25), 0.9, 0.0, 0.0, 0.04),
    "shirt_e": ((0.66, 0.42, 0.10), 0.9, 0.0, 0.0, 0.04),
    "container": ((0.20, 0.34, 0.44), 0.55, 0.4, 0.9, 0.06),
    "tank": ((0.70, 0.71, 0.72), 0.3, 0.75, 0.8, 0.04),
    "red": ((0.62, 0.07, 0.05), 0.35, 0.0, 0.7, 0.02),
}
# Modern finishes, in the strip right of the second row and below the stickers.
MODERN = {
    "gloss": ((0.016, 0.018, 0.022), 0.10, 0.0),
    "tint": ((0.010, 0.017, 0.024), 0.03, 0.5),
    "alloy": ((0.74, 0.76, 0.79), 0.22, 0.95),
    "gunmetal": ((0.17, 0.18, 0.20), 0.30, 0.85),
    "led": ((0.97, 0.98, 1.00), 0.12, 0.0),
    "magenta": ((0.80, 0.02, 0.42), 0.18, 0.2),
    "cyan": ((0.02, 0.66, 0.80), 0.18, 0.2),
    "lime": ((0.55, 0.86, 0.06), 0.18, 0.1),
    "orange": ((0.98, 0.42, 0.02), 0.18, 0.1),
    "navy": ((0.015, 0.035, 0.16), 0.18, 0.3),
}
# clearcoat paint with metallic flakes: white, read by height like PAINT
PAINT_M = (0, 1920, 2048, 128)
NAMES = list(SWATCHES) + list(MORE)
ALL = dict(SWATCHES)
ALL.update(MORE)

GLYPHS = {
    "A": "0,6 0,2 2,0 4,2 4,6|0,4 4,4", "B": "0,0 0,6 3,6 4,5 4,4 3,3 0,3|0,0 3,0 4,1 4,2 3,3",
    "C": "4,1 3,0 1,0 0,1 0,5 1,6 3,6 4,5", "D": "0,0 0,6 2,6 4,4 4,2 2,0 0,0", "E": "4,0 0,0 0,6 4,6|0,3 3,3",
    "F": "4,0 0,0 0,6|0,3 3,3", "G": "4,1 3,0 1,0 0,1 0,5 1,6 3,6 4,5 4,3 2,3", "H": "0,0 0,6|4,0 4,6|0,3 4,3",
    "I": "1,0 3,0|2,0 2,6|1,6 3,6", "J": "4,0 4,5 3,6 1,6 0,5", "K": "0,0 0,6|4,0 0,3 4,6",
    "L": "0,0 0,6 4,6", "M": "0,6 0,0 2,3 4,0 4,6", "N": "0,6 0,0 4,6 4,0", "O": "1,0 3,0 4,1 4,5 3,6 1,6 0,5 0,1 1,0",
    "P": "0,6 0,0 3,0 4,1 4,2 3,3 0,3", "Q": "1,0 3,0 4,1 4,5 3,6 1,6 0,5 0,1 1,0|2,4 4,6",
    "R": "0,6 0,0 3,0 4,1 4,2 3,3 0,3|2,3 4,6", "S": "4,1 3,0 1,0 0,1 0,2 1,3 3,3 4,4 4,5 3,6 1,6 0,5",
    "T": "0,0 4,0|2,0 2,6", "U": "0,0 0,5 1,6 3,6 4,5 4,0", "V": "0,0 2,6 4,0", "W": "0,0 1,6 2,3 3,6 4,0",
    "X": "0,0 4,6|4,0 0,6", "Y": "0,0 2,3 4,0|2,3 2,6", "Z": "0,0 4,0 0,6 4,6",
    "0": "1,0 3,0 4,1 4,5 3,6 1,6 0,5 0,1 1,0", "1": "1,1 2,0 2,6|1,6 3,6", "2": "0,1 1,0 3,0 4,1 4,2 0,6 4,6",
    "3": "0,0 4,0 2,3 3,3 4,4 4,5 3,6 1,6 0,5", "4": "3,6 3,0 0,4 4,4", "5": "4,0 0,0 0,3 3,3 4,4 4,5 3,6 0,6",
    "6": "3,0 1,0 0,2 0,5 1,6 3,6 4,5 4,4 3,3 0,3", "7": "0,0 4,0 1,6", "8": "1,0 3,0 4,1 4,2 3,3 1,3 0,2 0,1 1,0|1,3 0,4 0,5 1,6 3,6 4,5 4,4 3,3",
    "9": "4,3 1,3 0,2 0,1 1,0 3,0 4,1 4,4 3,6 1,6", "-": "1,3 3,3", "!": "2,0 2,4|2,6 2,6",
}


class Canvas:
    def __init__(self):
        self.rgb = np.zeros((SIZE, SIZE, 3))
        self.orm = np.zeros((SIZE, SIZE, 3))
        self.orm[..., 0] = 1.0
        self.orm[..., 1] = 0.6

    def rect(self, box, colour, rough=None, metal=None):
        x, y, w, h = [int(round(v)) for v in box]
        self.rgb[y:y + h, x:x + w] = colour
        if rough is not None:
            self.orm[y:y + h, x:x + w, 1] = rough
        if metal is not None:
            self.orm[y:y + h, x:x + w, 2] = metal

    def mask(self, box, inside, colour):
        """inside(gx, gy) -> bool, in box-local pixels."""
        x, y, w, h = box
        gx, gy = np.meshgrid(np.arange(w) + 0.5, np.arange(h) + 0.5)
        m = inside(gx, gy)
        self.rgb[y:y + h, x:x + w][m] = colour

    def poly(self, box, points, colour):
        def inside(gx, gy):
            m = np.zeros(gx.shape, bool)
            for (ax, ay), (bx, by) in zip(points, points[1:] + points[:1]):
                cross = (ay > gy) != (by > gy)
                if ay != by:
                    m ^= cross & (gx < ax + (gy - ay) * (bx - ax) / (by - ay))
            return m
        self.mask(box, inside, colour)

    def stroke(self, box, points, width, colour):
        def inside(gx, gy):
            m = np.zeros(gx.shape, bool)
            for (ax, ay), (bx, by) in zip(points, points[1:]):
                dx, dy = bx - ax, by - ay
                t = np.clip(((gx - ax) * dx + (gy - ay) * dy) / max(dx * dx + dy * dy, 1e-6), 0, 1)
                m |= (gx - ax - t * dx) ** 2 + (gy - ay - t * dy) ** 2 <= (width * 0.5) ** 2
            return m
        self.mask(box, inside, colour)

    def text(self, box, words, cx, cy, height, colour, weight=0.17, outline=None, slant=0.0):
        unit = height / 6.0
        total = (len(words) * 5.6 - 1.6) * unit
        for pass_colour, extra in ((outline, 0.2), (colour, 0.0)):
            if pass_colour is None:
                continue
            x = cx - total / 2
            for ch in words:
                for line in GLYPHS.get(ch, "").split("|") if ch != " " else []:
                    pts = [tuple(map(float, p.split(","))) for p in line.split()]
                    pts = [(x + px * unit + (6 - py) * unit * slant, cy - height / 2 + py * unit) for px, py in pts]
                    self.stroke(box, pts, height * (weight + extra), pass_colour)
                x += 5.6 * unit


def noise(w, h, cx, cy, seed):
    rng = np.random.default_rng(seed)
    grid = rng.random((cy, cx))
    x = np.arange(w) * cx / w
    y = np.arange(h) * cy / h
    x0, y0 = x.astype(int), y.astype(int)
    fx, fy = x - x0, y - y0
    fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    x1, y1 = (x0 + 1) % cx, (y0 + 1) % cy
    a, b = grid[np.ix_(y0, x0)], grid[np.ix_(y0, x1)]
    c, d = grid[np.ix_(y1, x0)], grid[np.ix_(y1, x1)]
    top = a + (b - a) * fx[None, :]
    return top + (c + (d - c) * fx[None, :] - top) * fy[:, None]


def dust_field(w, h, metres, seed):
    """How much murram lies at each pixel of a band whose height covers 0..metres."""
    height = (1.0 - (np.arange(h) + 0.5) / h) * metres
    base = np.clip((1.05 - height[:, None]) / 0.85, 0.0, 1.0) ** 1.6
    blotch = noise(w, h, max(4, w // 40), max(4, h // 24), seed) * 0.6 + noise(w, h, max(4, w // 9), max(4, h // 7), seed + 1) * 0.4
    return np.clip(base * (0.35 + 1.25 * blotch) + 0.06 * blotch, 0.0, 0.92)


def apply_dust(c, box, metres, strength, seed):
    x, y, w, h = box
    d = dust_field(w, h, metres, seed)[..., None] * strength
    c.rgb[y:y + h, x:x + w] = c.rgb[y:y + h, x:x + w] * (1 - d) + DUST * d
    c.orm[y:y + h, x:x + w, 1] = c.orm[y:y + h, x:x + w, 1] * (1 - d[..., 0]) + 0.93 * d[..., 0]
    c.orm[y:y + h, x:x + w, 2] *= 1 - d[..., 0]


def swatch_box(name):
    if name in MODERN:
        return (1248 + list(MODERN).index(name) * 80, 1664, 80, 64)
    i = NAMES.index(name)
    row, col = divmod(i, 25)
    # The second row shares the free strip beside the lamps and tread.
    if row == 0:
        return (col * SWATCH_W, SWATCH_Y, SWATCH_W, SWATCH_H)
    return (768 + col * SWATCH_W, 1600, SWATCH_W, 128)


def plate_box(index, rear):
    row, col = divmod(index * 2 + (1 if rear else 0), 8)
    return (col * PLATE_W, PLATE_Y + row * PLATE_H, PLATE_W, PLATE_H)


def art(c, box, length, metres, main, second, third, slogan, seed):
    """One side of a matatu: our own shapes - sun rays, the escarpment, stripes and a slogan."""
    x, y, w, h = box
    sx, sy = w / length, h / metres

    def py(m):
        return h - m * sy

    white = (0.82, 0.82, 0.79)
    c.rect(box, white, 0.35, 0.0)
    c.rect((x, y + int(py(1.28 * metres / 2.2)), w, h - int(py(1.28 * metres / 2.2))), main)
    k = metres / 2.2
    # sun rays fanning out from the back corner
    for i in range(9):
        a0 = math.pi * (0.02 + i * 0.055)
        a1 = a0 + 0.028 * math.pi
        o = (w * 0.16, py(0.38 * k))
        r = w * 0.42
        c.poly(box, [o, (o[0] + math.cos(a0) * r, o[1] - math.sin(a0) * r * 0.55),
                     (o[0] + math.cos(a1) * r, o[1] - math.sin(a1) * r * 0.55)], second)
    c.mask(box, lambda gx, gy: (gx - w * 0.16) ** 2 + (gy - py(0.38 * k)) ** 2 < (0.27 * sy) ** 2, third)
    # the ridge line
    peaks = [0.40, 0.72, 0.52, 0.88, 0.60, 0.78, 0.45, 0.66, 0.42]
    ridge = [(w * (0.30 + 0.70 * i / 8), py(p * k)) for i, p in enumerate(peaks)]
    c.poly(box, ridge + [(w, py(0.30 * k)), (w * 0.30, py(0.30 * k))], third)
    c.stroke(box, ridge, 9, (0.04, 0.04, 0.05))
    # swoops
    for off, col, wid in ((0.0, second, 0.085), (0.13, white, 0.035)):
        pts = [(w * t, py((0.34 + off + 0.75 * t ** 3) * k)) for t in np.linspace(0, 1, 30)]
        c.stroke(box, pts, wid * sy * k, col)
    for i in range(7):
        sxp, syp = w * (0.08 + 0.045 * i), py((1.10 + 0.05 * math.sin(i * 2.1)) * k)
        r = 9 + (i % 3) * 4
        star = [(sxp + math.sin(j * math.pi / 5) * (r if j % 2 == 0 else r * 0.42),
                 syp - math.cos(j * math.pi / 5) * (r if j % 2 == 0 else r * 0.42)) for j in range(10)]
        c.poly(box, star, third)
    c.text(box, slogan, w * 0.60, py(1.02 * k), 0.23 * sy * k, third, 0.2, (0.04, 0.03, 0.05), 0.22)
    # the yellow side stripe every matatu wears
    c.rect((x, y + int(py(0.93 * k)), w, int(0.11 * sy * k)), (0.95, 0.70, 0.03))
    apply_dust(c, box, metres, 0.85, seed)


def art_end(c, box, width, metres, main, second, third, top_word, seed):
    x, y, w, h = box
    sy = h / metres
    k = metres / 2.2

    def py(m):
        return h - m * sy

    c.rect(box, (0.82, 0.82, 0.79), 0.35, 0.0)
    c.rect((x, y + int(py(1.20 * k)), w, h - int(py(1.20 * k))), main)
    for i in range(10):
        a = math.pi * i / 10
        o = (w / 2, py(0.5 * k))
        c.poly(box, [o, (o[0] + math.cos(a) * w * 0.55, o[1] - math.sin(a) * w * 0.3),
                     (o[0] + math.cos(a + 0.15) * w * 0.55, o[1] - math.sin(a + 0.15) * w * 0.3)], second)
    c.rect((x, y + int(py(0.93 * k)), w, int(0.11 * sy * k)), (0.95, 0.70, 0.03))
    c.text(box, top_word, w / 2, py(1.09 * k), 0.13 * sy * k, (0.97, 0.96, 0.9), 0.18, (0.04, 0.03, 0.05))
    apply_dust(c, box, metres, 0.9, seed)


def paint():
    """Returns (colour, orm) as float arrays, SIZE square."""
    c = Canvas()
    # body paint: white, so the game can tint it; faded patches and dust
    x, y, w, h = PAINT
    fade = noise(w, h, 24, 6, 5) * 0.6 + noise(w, h, 120, 40, 6) * 0.4
    c.rect(PAINT, (0.83, 0.83, 0.82), 0.34, 0.0)
    c.rgb[y:y + h, x:x + w] *= (0.93 + 0.12 * fade)[..., None]
    c.orm[y:y + h, x:x + w, 1] = 0.26 + 0.22 * fade
    apply_dust(c, PAINT, HEIGHT_SPAN, 1.0, 11)
    for n, name in enumerate(NAMES):
        colour, rough, metal, dust, grain = ALL[name]
        box = swatch_box(name)
        bx, by, bw, bh = box
        c.rect(box, colour, rough, metal)
        if grain:
            fine = noise(bw, bh, bw // 4, bh // 4, 40 + n)
            if name in ("wood", "rust", "container"):
                fine = noise(bw, bh, bw // 3, max(3, bh // 40), 40 + n) * 0.7 + fine * 0.3
            if name == "hessian" or name == "sisal":
                gx, gy = np.meshgrid(np.arange(bw), np.arange(bh))
                fine = fine * 0.85 + 0.15 * (((gx // 3) + (gy // 3)) % 2)
            c.rgb[by:by + bh, bx:bx + bw] *= (1.0 + grain * 3.0 * (fine - 0.5))[..., None]
        if name == "glass" or name == "window":
            # the sky lies lighter across the top of each window band
            gy = np.linspace(1.25, 0.8, bh)[:, None, None]
            c.rgb[by:by + bh, bx:bx + bw] *= gy
        if dust and bh == SWATCH_H:
            apply_dust(c, box, HEIGHT_SPAN, dust, 70 + n)

    art(c, ART_VAN, 5.0, 2.2, (0.42, 0.03, 0.40), (0.02, 0.62, 0.68), (1.0, 0.62, 0.05), "SAFARI NJEMA", 201)
    art(c, ART_BUS, 7.6, 3.1, (0.04, 0.10, 0.34), (0.86, 0.12, 0.08), (0.55, 0.88, 0.10), "TWENDE PAMOJA", 202)
    art_end(c, ART_VAN_END, 1.8, 2.2, (0.42, 0.03, 0.40), (0.02, 0.62, 0.68), (1.0, 0.62, 0.05), "KARIBU", 203)
    art_end(c, ART_BUS_END, 2.2, 3.1, (0.04, 0.10, 0.34), (0.86, 0.12, 0.08), (0.55, 0.88, 0.10), "ASANTE", 204)
    c.rect(ART_WHITE, (0.82, 0.82, 0.79), 0.35, 0.0)
    apply_dust(c, ART_WHITE, 3.1, 0.8, 205)

    # painted boards: coach stripe, lorry and trailer lettering
    sx, sy, sw, sh = SIGNS
    c.rect(SIGNS, (0.82, 0.81, 0.77), 0.45, 0.0)
    c.poly(SIGNS, [(0, 40), (sw, 10), (sw, 60), (0, 110)], (0.75, 0.12, 0.08))
    c.poly(SIGNS, [(0, 112), (sw, 62), (sw, 85), (0, 130)], (0.95, 0.65, 0.05))
    c.text(SIGNS, "LONG ROAD HOME", sw / 2, 180, 52, (0.08, 0.14, 0.35), 0.18, None, 0.2)
    c.rect((sx, sy + 224, sw, 80), (0.62, 0.07, 0.05))
    c.text(SIGNS, "HAKUNA HARAKA", sw / 2, 264, 48, (0.96, 0.86, 0.3), 0.19)
    c.rect((sx, sy + 304, sw, 80), (0.9, 0.62, 0.04))
    c.text(SIGNS, "DANGER - FUEL", sw / 2, 344, 48, (0.05, 0.04, 0.03), 0.2)

    # stickers across the back windows
    for i, word in enumerate(("NO HURRY", "STILL GOING")):
        box = (STICKERS[0] + i * 400, STICKERS[1], 400, 64)
        c.rect(box, (0.05, 0.08, 0.10), 0.1, 0.2)
        c.text(box, word, 200, 32, 34, (0.98, 0.74, 0.08), 0.2, None, 0.2)

    x, y, w, h = TREAD
    c.rect(TREAD, (0.05, 0.048, 0.047), 0.92, 0.0)
    c.mask(TREAD, lambda gx, gy: ((gx + np.abs(gy - 64) * 0.6) % 32 < 8), (0.018, 0.017, 0.016))
    c.mask(TREAD, lambda gx, gy: (np.abs(gy - 44) < 4) | (np.abs(gy - 84) < 4), (0.015, 0.014, 0.013))
    tone = noise(w, h, 32, 16, 301)[..., None]
    c.rgb[y:y + h, x:x + w] = c.rgb[y:y + h, x:x + w] * (1 - 0.4 * tone) + DUST * 0.55 * 0.4 * tone
    x, y, w, h = RIM
    c.rect(RIM, (0.55, 0.56, 0.57), 0.45, 0.6)
    tone = noise(w, h, 14, 14, 302)[..., None]
    c.rgb[y:y + h, x:x + w] = c.rgb[y:y + h, x:x + w] * (1 - 0.55 * tone) + DUST * 0.55 * tone

    r = lambda gx, gy: np.sqrt((gx - 64) ** 2 + (gy - 64) ** 2)
    c.rect(HEAD, (0.82, 0.85, 0.86), 0.08, 0.6)
    c.mask(HEAD, lambda gx, gy: (gx % 11 < 3), (0.66, 0.70, 0.74))
    c.mask(HEAD, lambda gx, gy: r(gx, gy) < 30, (0.93, 0.93, 0.88))
    c.mask(HEAD, lambda gx, gy: r(gx, gy) < 15, (0.99, 0.98, 0.90))
    c.rect(BRAKE, (0.55, 0.03, 0.02), 0.15, 0.0)
    c.mask(BRAKE, lambda gx, gy: (gy % 14 < 5), (0.36, 0.015, 0.01))
    c.rect(AMBER, (0.95, 0.45, 0.02), 0.15, 0.0)
    c.mask(AMBER, lambda gx, gy: (gx % 14 < 5), (0.70, 0.29, 0.01))

    for i, letter in enumerate("ABCDEFGHJKLM"):
        for rear in (False, True):
            box = plate_box(i, rear)
            c.rect(box, (0.93, 0.72, 0.05) if rear else (0.88, 0.89, 0.87), 0.3, 0.0)
            c.stroke(box, [(4, 4), (252, 4), (252, 60), (4, 60), (4, 4)], 4, (0.05, 0.05, 0.05))
            c.text(box, "KRR 00%d%s" % (i % 10, letter), 128, 32, 31, (0.03, 0.03, 0.03), 0.19)
            apply_dust(c, box, 1.6, 0.35, 400 + i)
    for name, (colour, rough, metal) in MODERN.items():
        c.rect(swatch_box(name), colour, rough, metal)
    x, y, w, h = PAINT_M
    flake = np.random.default_rng(17).random((h, w))
    c.rect(PAINT_M, (0.85, 0.85, 0.85), 0.14, 0.42)
    c.rgb[y:y + h, x:x + w] *= (0.99 + 0.02 * flake)[..., None]
    c.orm[y:y + h, x:x + w, 1] = 0.11 + 0.07 * flake
    apply_dust(c, PAINT_M, HEIGHT_SPAN, 0.9, 19)
    return np.clip(c.rgb, 0, 1), np.clip(c.orm, 0, 1)
