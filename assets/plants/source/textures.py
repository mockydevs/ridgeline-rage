"""Paints every plant and rock texture. No images are loaded from anywhere."""
import math
import os
import random

import numpy as np

from common import fbm, value_noise, write_png

CELL = 1024  # painted at double size, then halved for smooth edges
OUT_CELL = 512
BOTTOM = CELL - 6
MID = CELL / 2


class Canvas:
    def __init__(self, size=CELL):
        self.size = size
        self.rgb = np.zeros((size, size, 3))
        self.alpha = np.zeros((size, size))

    def _blend(self, x0, y0, mask, colour):
        h, w = mask.shape
        region = self.rgb[y0:y0 + h, x0:x0 + w]
        region[mask] = colour[mask] if colour.ndim == 3 else colour
        self.alpha[y0:y0 + h, x0:x0 + w][mask] = 1.0

    def _window(self, xs, ys, pad):
        x0 = max(0, int(min(xs) - pad))
        x1 = min(self.size, int(max(xs) + pad) + 1)
        y0 = max(0, int(min(ys) - pad))
        y1 = min(self.size, int(max(ys) + pad) + 1)
        if x1 <= x0 or y1 <= y0:
            return None
        gx, gy = np.meshgrid(np.arange(x0, x1) + 0.5, np.arange(y0, y1) + 0.5)
        return x0, y0, gx, gy

    def leaf(self, base, angle, length, width, colour, fat=1.0, tip=1.0, bend=0.0,
             rib=1.18, serrate=0.0, torn=None):
        """A leaf blade from base; angle in radians, 0 = straight up the card."""
        dx, dy = math.sin(angle), -math.cos(angle)
        end = (base[0] + dx * length, base[1] + dy * length)
        window = self._window((base[0], end[0]), (base[1], end[1]), width + abs(bend) * length)
        if window is None:
            return
        x0, y0, gx, gy = window
        along = (gx - base[0]) * dx + (gy - base[1]) * dy
        across = -(gx - base[0]) * dy + (gy - base[1]) * dx
        t = along / length
        inside = (t > 0.0) & (t < 1.0)
        tc = np.clip(t, 0.0, 1.0)
        across = across - bend * length * tc * tc
        half = width * 0.5 * np.power(np.clip(np.sin(math.pi * np.power(tc, fat)), 0.0, 1.0), tip)
        if serrate > 0.0:
            half = half * (1.0 - serrate * np.mod(tc * 18.0, 1.0))
        mask = inside & (np.abs(across) <= half)
        if torn:
            for at_t, depth, side in torn:
                notch = (np.abs(tc - at_t - np.abs(across) / length * 0.4) < 0.007) & (across * side > half * (1 - depth))
                mask = mask & ~notch
        if not mask.any():
            return
        ratio = np.where(half > 0, across / np.maximum(half, 1e-3), 0.0)
        shade = 0.9 + 0.14 * ratio + 0.1 * tc
        if width > 60:
            shade = shade * (1.0 + 0.09 * (np.mod(tc * 14.0 - np.abs(ratio) * 2.0, 1.0) < 0.18))
        out = np.asarray(colour)[None, None, :] * shade[:, :, None]
        out = np.where((np.abs(across) < max(1.2, width * 0.035))[:, :, None], out * rib, out)
        self._blend(x0, y0, mask, out)

    def line(self, points, width0, width1, colour):
        count = len(points) - 1
        for i in range(count):
            a = np.array(points[i], float)
            b = np.array(points[i + 1], float)
            r0 = (width0 + (width1 - width0) * i / count) * 0.5
            r1 = (width0 + (width1 - width0) * (i + 1) / count) * 0.5
            window = self._window((a[0], b[0]), (a[1], b[1]), max(r0, r1) + 1)
            if window is None:
                continue
            x0, y0, gx, gy = window
            seg = b - a
            length = max(float(seg.dot(seg)), 1e-6)
            t = np.clip(((gx - a[0]) * seg[0] + (gy - a[1]) * seg[1]) / length, 0, 1)
            dist = np.hypot(gx - a[0] - seg[0] * t, gy - a[1] - seg[1] * t)
            mask = dist <= r0 + (r1 - r0) * t
            if mask.any():
                self._blend(x0, y0, mask, np.asarray(colour, float))

    def dot(self, centre, radius, colour):
        self.line([centre, (centre[0] + 0.1, centre[1])], radius * 2, radius * 2, colour)


def curve(start, angle, length, turn, steps=8):
    """Polyline growing from start; returns points and headings."""
    points = [start]
    angles = [angle]
    x, y = start
    for _ in range(steps):
        angle += turn / steps
        x += math.sin(angle) * length / steps
        y -= math.cos(angle) * length / steps
        points.append((x, y))
        angles.append(angle)
    return points, angles


def jitter(rng, colour, amount=0.12, warm=0.05):
    light = 1.0 + rng.uniform(-amount, amount)
    hue = rng.uniform(-warm, warm)
    return (colour[0] * light * (1 + hue), colour[1] * light, colour[2] * light * (1 - hue))


def at(points, angles, t):
    f = t * (len(points) - 1)
    i = min(int(f), len(points) - 2)
    u = f - i
    a, b = points[i], points[i + 1]
    return (a[0] + (b[0] - a[0]) * u, a[1] + (b[1] - a[1]) * u), angles[i]


def toward(p, angle, size):
    return (p[0] + math.sin(angle) * size, p[1] - math.cos(angle) * size)


def cell_acacia(c, rng, sparse=False):
    """Umbrella thorn: tiny bipinnate leaflets on short twigs with paired thorns."""
    stem = (0.33, 0.24, 0.17)
    green = (0.34, 0.45, 0.15) if not sparse else (0.39, 0.45, 0.21)
    twigs = []
    count = 6 if sparse else 9
    for i in range(count):
        angle = -1.25 + 2.5 * i / (count - 1) + rng.uniform(-0.1, 0.1)
        points, angles = curve((MID, BOTTOM), angle * 0.95,
                               rng.uniform(560, 880) * (1 - 0.18 * abs(angle)), rng.uniform(-0.5, 0.5))
        twigs.append((points, angles))
        c.line(points, 13, 4, stem)
    leaflets = 9 if sparse else 15
    for points, angles in twigs:
        for k in range(leaflets):
            position, heading = at(points, angles, min(0.18 + 0.82 * k / (leaflets - 1), 0.999))
            for side in (-1, 1):
                if rng.random() < 0.12:
                    continue
                rachis, ra = curve(position, heading + side * rng.uniform(0.6, 1.2), rng.uniform(75, 140),
                                   rng.uniform(-0.4, 0.4), 4)
                c.line(rachis, 3.5, 2, (0.34, 0.38, 0.15))
                leaf_colour = jitter(rng, green, 0.22, 0.08)
                for j in range(9):
                    p, a = at(rachis, ra, 0.08 + 0.9 * j / 8)
                    for s2 in (-1, 1):
                        c.leaf(p, a + s2 * 1.15, rng.uniform(20, 29), 11, leaf_colour, rib=1.0)
    for points, angles in twigs:
        for k in range(8):
            position, heading = at(points, angles, rng.uniform(0.05, 0.95))
            for side in (-1, 1):
                a = heading + side * rng.uniform(1.2, 1.7)
                c.line([position, toward(position, a, rng.uniform(28, 70))], 7, 1.5, (0.86, 0.82, 0.70))
    if sparse:  # whistling thorn: swollen dark galls with long white spines
        for points, angles in twigs:
            for _ in range(3):
                position, heading = at(points, angles, rng.uniform(0.15, 0.8))
                for side in (-1, 1):
                    c.line([position, toward(position, heading + side * 1.3, 110)], 10, 1.5, (0.92, 0.89, 0.80))
                c.dot(position, rng.uniform(17, 28), jitter(rng, (0.14, 0.09, 0.07)))


def cell_leleshwa(c, rng):
    """Camphor bush: narrow grey-green leaves, pale undersides, woolly seed heads."""
    for i in range(7):
        angle = -1.1 + 2.2 * i / 6 + rng.uniform(-0.15, 0.15)
        points, angles = curve((MID, BOTTOM), angle, rng.uniform(560, 860), rng.uniform(-0.6, 0.6))
        c.line(points, 12, 4, (0.42, 0.38, 0.31))
        for k in range(32):
            position, heading = at(points, angles, min(0.15 + 0.85 * k / 31, 0.999))
            side = 1 if k % 2 else -1
            colour = (0.43, 0.50, 0.39) if rng.random() < 0.65 else (0.68, 0.72, 0.64)
            c.leaf(position, heading + side * rng.uniform(0.3, 1.0), rng.uniform(100, 170),
                   rng.uniform(30, 40), jitter(rng, colour, 0.1, 0.03), bend=rng.uniform(-0.12, 0.12))
        if rng.random() < 0.55:
            tip = points[-1]
            for _ in range(30):
                c.dot((tip[0] + rng.gauss(0, 28), tip[1] + rng.gauss(0, 24)), rng.uniform(5, 10),
                      jitter(rng, (0.84, 0.80, 0.68), 0.08))


def cell_eucalyptus(c, rng):
    """Long sickle leaves hanging from thin twigs."""
    for i in range(7):
        angle = -1.3 + 2.6 * i / 6 + rng.uniform(-0.2, 0.2)
        points, angles = curve((MID, BOTTOM), angle, rng.uniform(450, 800), rng.uniform(-0.8, 0.8))
        c.line(points, 9, 3, (0.48, 0.30, 0.18))
        for _ in range(18):
            position, heading = at(points, angles, rng.uniform(0.15, 0.99))
            side = rng.choice((-1, 1))
            colour = (0.24, 0.37, 0.23) if rng.random() < 0.82 else (0.46, 0.43, 0.19)
            c.leaf(position, heading + side * rng.uniform(0.4, 1.4), rng.uniform(160, 270),
                   rng.uniform(32, 48), jitter(rng, colour), fat=0.75, bend=side * rng.uniform(0.08, 0.24),
                   rib=1.3)


def cell_grevillea(c, rng):
    """Silky oak: fern-like divided leaves, some showing silvery backs."""
    for i in range(9):
        angle = -1.2 + 2.4 * i / 8 + rng.uniform(-0.12, 0.12)
        points, angles = curve((MID, BOTTOM), angle, rng.uniform(520, 880), rng.uniform(-0.6, 0.6))
        c.line(points, 8, 3, (0.36, 0.33, 0.20))
        colour = (0.23, 0.36, 0.15) if rng.random() < 0.72 else (0.56, 0.61, 0.51)
        for k in range(13):
            position, heading = at(points, angles, 0.12 + 0.86 * k / 12)
            for side in (-1, 1):
                size = 150 * math.sin(math.pi * (0.15 + 0.8 * k / 12)) + 30
                a = heading + side * 0.75
                c.leaf(position, a, size, 24, jitter(rng, colour, 0.08))
                for j in (0.35, 0.65):
                    c.leaf(toward(position, a, size * j), a + side * 0.55, size * 0.4, 15, jitter(rng, colour, 0.08))


def cell_tea(c, rng):
    """Glossy tea leaves with bright young flush at the tips."""
    for _ in range(80):
        base = (MID + rng.gauss(0, 190), BOTTOM - rng.uniform(0, 640))
        angle = rng.uniform(-1.4, 1.4)
        young = (BOTTOM - base[1]) > 420 and rng.random() < 0.6
        colour = (0.46, 0.64, 0.14) if young else (0.14, 0.32, 0.09)
        c.line([(MID + (base[0] - MID) * 0.4, BOTTOM), base], 8, 4, (0.24, 0.24, 0.10))
        for _ in range(4):
            c.leaf(base, angle + rng.uniform(-1.5, 1.5), rng.uniform(100, 180), rng.uniform(52, 78),
                   jitter(rng, colour, 0.15, 0.06), fat=0.9, tip=0.85, serrate=0.07, rib=1.3)


def cell_hedge(c, rng):
    for _ in range(30):
        c.line([(MID, BOTTOM), (MID + rng.gauss(0, 200), BOTTOM - rng.uniform(100, 800))], 7, 2,
               (0.27, 0.22, 0.14))
    for _ in range(560):
        base = (MID + rng.gauss(0, 180), BOTTOM - rng.uniform(0, 800))
        c.leaf(base, rng.uniform(-2.2, 2.2), rng.uniform(55, 95), rng.uniform(32, 48),
               jitter(rng, (0.20, 0.35, 0.11), 0.25, 0.08), tip=0.8)


def cell_dense(c, rng):
    """Opaque leafy wall for the inside of hedges and tea."""
    c.rgb[:] = (0.06, 0.12, 0.04)
    c.alpha[:] = 1.0
    for _ in range(2600):
        c.leaf((rng.uniform(0, CELL), rng.uniform(0, CELL)), rng.uniform(-3.14, 3.14),
               rng.uniform(50, 90), rng.uniform(26, 44), jitter(rng, (0.11, 0.24, 0.07), 0.35), rib=1.2)


def cell_grass(c, rng, kind):
    """A clump of blades fanning from the bottom middle."""
    count, main, other, width, reach = {
        "oat": (80, (0.64, 0.46, 0.20), (0.73, 0.57, 0.27), 18, 0.92),
        "straw": (90, (0.77, 0.65, 0.34), (0.64, 0.58, 0.29), 17, 0.92),
        "short": (120, (0.56, 0.56, 0.23), (0.74, 0.65, 0.35), 20, 0.9),
    }[kind]
    for _ in range(count):
        base = (MID + rng.gauss(0, 80), BOTTOM + 4)
        angle = (base[0] - MID) / 300 + rng.gauss(0, 0.28)
        length = rng.uniform(0.35, reach) * CELL * (1 - 0.2 * min(abs(angle), 1.0))
        points, _ = curve(base, angle, length, angle * rng.uniform(0.3, 1.4) + rng.gauss(0, 0.2), 10)
        colour = jitter(rng, main if rng.random() < 0.6 else other, 0.18, 0.08)
        c.line(points, rng.uniform(0.7, 1.2) * width, 3, colour)
    if kind == "oat":  # red oat grass: drooping rusty spikelet bunches
        for _ in range(18):
            base = (MID + rng.gauss(0, 60), BOTTOM)
            angle = rng.gauss(0, 0.3)
            points, angles = curve(base, angle, rng.uniform(0.75, 0.93) * CELL, angle * 0.8 + rng.gauss(0, 0.3), 10)
            c.line(points, 9, 5, (0.68, 0.43, 0.20))
            for _ in range(7):
                position, heading = at(points, angles, rng.uniform(0.6, 0.99))
                side = rng.choice((-1, 1))
                for _ in range(4):
                    c.leaf(position, heading + side * rng.uniform(1.5, 2.9), rng.uniform(40, 75), 17,
                           jitter(rng, (0.62, 0.26, 0.12), 0.2), rib=1.1)
    elif kind == "straw":
        for _ in range(12):
            base = (MID + rng.gauss(0, 60), BOTTOM)
            angle = rng.gauss(0, 0.25)
            points, _ = curve(base, angle, rng.uniform(0.7, 0.92) * CELL, angle * 0.7, 10)
            c.line(points, 8, 5, (0.83, 0.71, 0.40))
            c.leaf(points[-2], angle * 1.6, 120, 26, (0.80, 0.64, 0.37))


def cell_napier(c, rng):
    """One long blade with a pale midrib."""
    c.leaf((MID, BOTTOM), 0.0, CELL - 30, 190, (0.31, 0.48, 0.14), fat=0.65, tip=0.8, rib=1.55)


def cell_banana(c, rng):
    tears = [(rng.uniform(0.15, 0.85), rng.uniform(0.5, 0.95), rng.choice((-1, 1))) for _ in range(10)]
    c.leaf((MID, BOTTOM - 100), 0.0, CELL - 130, 600, (0.25, 0.46, 0.12), fat=0.8, tip=0.45,
           rib=1.0, torn=tears)
    c.line([(MID, BOTTOM), (MID, BOTTOM - 130)], 46, 36, (0.42, 0.52, 0.20))
    c.line([(MID, BOTTOM - 100), (MID, 80)], 26, 4, (0.55, 0.64, 0.28))


def cell_fern(c, rng):
    c.line([(MID, BOTTOM), (MID, 30)], 20, 4, (0.38, 0.30, 0.13))
    for k in range(27):
        t = k / 26
        y = BOTTOM - 50 - t * (CELL - 110)
        size = 440 * math.sin(math.pi * (0.1 + 0.85 * t)) ** 0.8
        for side in (-1, 1):
            colour = jitter(rng, (0.19, 0.40, 0.11), 0.12)
            points, angles = curve((MID, y), side * (1.35 - 0.45 * t), size, -side * 0.15, 6)
            c.line(points, 6, 2, (0.30, 0.36, 0.12))
            for j in range(14):
                p, h = at(points, angles, 0.05 + 0.93 * j / 13)
                for s2 in (-1, 1):
                    c.leaf(p, h + s2 * 1.2, 36 * (1 - 0.5 * j / 13), 16, colour, rib=1.0)


def cell_flower(c, rng):
    """Aloe raceme: a stem hung with orange-red tubes."""
    c.line([(MID, BOTTOM), (MID, 60)], 26, 8, (0.45, 0.22, 0.12))
    for _ in range(170):
        t = rng.random()
        y = 80 + t * 700
        side = rng.choice((-1, 1))
        reach = (40 + 130 * t) * rng.random()
        colour = jitter(rng, (0.95, 0.35, 0.05) if t > 0.3 else (0.94, 0.57, 0.08), 0.12)
        c.line([(MID, y - 25), (MID + side * reach, y)], 6, 5, (0.55, 0.25, 0.10))
        c.leaf((MID + side * reach, y - 5), math.pi - side * rng.uniform(0.0, 0.4), rng.uniform(75, 105), 32,
               colour, rib=1.1)


def cell_blooms(c, rng):
    """Flat yellow flower and bulbil clusters on the sisal pole."""
    for _ in range(14):
        end = (MID + rng.gauss(0, 200), BOTTOM - rng.uniform(380, 760))
        c.line([(MID, BOTTOM), end], 16, 8, (0.50, 0.46, 0.22))
        for _ in range(45):
            c.dot((end[0] + rng.gauss(0, 55), end[1] + rng.gauss(0, 45)), rng.uniform(12, 24),
                  jitter(rng, (0.74, 0.66, 0.20), 0.2, 0.12))


LEAF_CELLS = [
    cell_acacia,                                       # 0
    lambda c, r: cell_acacia(c, r, True),              # 1 whistling thorn / scrub
    cell_leleshwa,                                     # 2
    cell_eucalyptus,                                   # 3
    cell_grevillea,                                    # 4
    cell_tea,                                          # 5
    cell_hedge,                                        # 6
    lambda c, r: cell_grass(c, r, "oat"),              # 7
    lambda c, r: cell_grass(c, r, "straw"),            # 8
    lambda c, r: cell_grass(c, r, "short"),            # 9
    cell_napier,                                       # 10
    cell_banana,                                       # 11
    cell_fern,                                         # 12
    cell_flower,                                       # 13
    cell_blooms,                                       # 14
    cell_dense,                                        # 15
]


def halve(a):
    return (a[0::2, 0::2] + a[1::2, 0::2] + a[0::2, 1::2] + a[1::2, 1::2]) * 0.25


def bleed(rgb, alpha):
    """Spread leaf colour into clear texels so mipmaps get no dark fringes."""
    levels = [(rgb * alpha[:, :, None], alpha.copy())]
    while levels[-1][1].shape[0] > 1:
        colour, weight = levels[-1]
        levels.append((halve(colour), halve(weight)))
    colour, weight = levels[-1]
    filled = colour / np.maximum(weight[:, :, None], 1e-6)
    for colour, weight in reversed(levels[:-1]):
        filled = np.repeat(np.repeat(filled, 2, axis=0), 2, axis=1)
        here = colour / np.maximum(weight[:, :, None], 1e-6)
        k = np.clip(weight, 0, 1)[:, :, None]
        filled = here * k + filled * (1 - k)
    return filled


def leaf_atlas():
    """(2048, 2048, 4) float image."""
    atlas = np.zeros((OUT_CELL * 4, OUT_CELL * 4, 4))
    for index, paint in enumerate(LEAF_CELLS):
        canvas = Canvas()
        paint(canvas, random.Random(1000 + index))
        alpha = halve(canvas.alpha)
        colour = halve(canvas.rgb * canvas.alpha[:, :, None]) / np.maximum(alpha[:, :, None], 1e-6)
        colour = bleed(colour, (alpha > 0.01) * alpha)
        y, x = (index // 4) * OUT_CELL, (index % 4) * OUT_CELL
        atlas[y:y + OUT_CELL, x:x + OUT_CELL, :3] = colour
        atlas[y:y + OUT_CELL, x:x + OUT_CELL, 3] = alpha
    return atlas


# ------------------------------------------------------------ bark and skins

W, H = 256, 1024  # one column of the solid atlas; u spans one repeat, v repeats


def normal_from_height(height, strength):
    dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * 0.5 * strength
    dy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * 0.5 * strength
    n = np.stack((-dx, dy, np.ones_like(height)), axis=2)
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    return n * 0.5 + 0.5


def occlusion_from_height(height):
    blurred = height.copy()
    for shift in (2, 4, 8, 16):
        blurred = (blurred + np.roll(blurred, shift, 0) + np.roll(blurred, -shift, 0)
                   + np.roll(blurred, shift, 1) + np.roll(blurred, -shift, 1)) / 5
    return np.clip(1.0 + np.minimum(height - blurred, 0.0) * 2.2, 0.35, 1.0)


def mix(a, b, t):
    return np.asarray(a)[None, None, :] * (1 - t[:, :, None]) + np.asarray(b)[None, None, :] * t[:, :, None]


def over(colour, paint, t):
    return colour * (1 - t[:, :, None]) + np.asarray(paint)[None, None, :] * t[:, :, None]


def step(edge0, edge1, x):
    t = np.clip((x - edge0) / (edge1 - edge0), 0, 1)
    return t * t * (3 - 2 * t)


def warped_x(amount, seed):
    x = np.tile(np.arange(W) / W, (H, 1))
    return x + (fbm(W, H, 4, 8, 4, seed) - 0.5) * amount


def bark_furrowed(seed, ridge, furrow, count, warp, cross):
    x = warped_x(warp, seed)
    plates = step(0.05, 0.55, np.abs(np.sin(x * math.pi * count)))
    breaks = step(0.42, 0.52, fbm(W, H, 8, 48, 3, seed + 5))
    height = plates * (1 - cross * (1 - breaks)) + fbm(W, H, 32, 128, 3, seed + 9) * 0.35
    colour = mix(furrow, ridge, step(0.15, 0.9, height))
    colour *= (0.78 + 0.45 * fbm(W, H, 16, 32, 4, seed + 13))[:, :, None]
    return colour, height, 9.0


def bark_eucalyptus():
    x = warped_x(0.12, 71)
    strips = fbm(W, H, 6, 5, 4, 73)
    peel = step(0.47, 0.5, strips)
    tan = step(0.55, 0.58, fbm(W, H, 5, 3, 4, 75))
    colour = over(mix((0.84, 0.80, 0.70), (0.60, 0.57, 0.50), peel), (0.68, 0.46, 0.28), tan)
    colour *= (1 - 0.45 * np.clip(1 - np.abs(strips - 0.485) * 45, 0, 1))[:, :, None]
    fine = value_noise(W, H, 48, 24, 77)
    colour *= (0.9 + 0.2 * fine + 0.05 * np.sin(x * math.pi * 40))[:, :, None]
    return colour, peel * 0.5 + tan * 0.3 + fine * 0.2, 4.0


def bark_dead():
    x = warped_x(0.09, 91)
    cracks = step(0.0, 0.16, np.abs(np.sin(x * math.pi * 13)))
    long_cracks = 1 - (1 - cracks) * step(0.45, 0.6, fbm(W, H, 8, 6, 3, 93))
    height = long_cracks * 0.8 + value_noise(W, H, 96, 8, 95) * 0.3
    colour = mix((0.24, 0.21, 0.18), (0.66, 0.62, 0.55), step(0.1, 0.9, height))
    colour *= (0.82 + 0.36 * fbm(W, H, 6, 12, 4, 97))[:, :, None]
    return colour, height, 5.0


def skin_euphorbia():
    """One repeat is one rib: u = 0 is the spiny ridge."""
    u = np.tile(np.arange(W) / W, (H, 1))
    edge = np.minimum(u, 1 - u)
    ridge = np.clip(1 - edge * 9, 0, 1)
    colour = over(mix((0.23, 0.38, 0.18), (0.38, 0.52, 0.23), step(0.0, 1.0, fbm(W, H, 4, 12, 4, 111))),
                  (0.48, 0.38, 0.24), ridge)
    yy = np.tile(np.arange(H)[:, None], (1, W))
    spine = ((yy % 64) < 14) & (edge < 0.09)
    colour[spine] = (0.16, 0.11, 0.08)
    groove = step(0.0, 0.2, np.abs(u - 0.5))
    return colour * (0.88 + 0.12 * groove)[:, :, None], ridge * 0.4 + spine * 0.6 + groove * 0.3, 3.0


def skin_succulent():
    """Waxy grey-green, faint lengthwise streaks, reddish-brown margins at the u edges."""
    u = np.tile(np.arange(W) / W, (H, 1))
    streak = value_noise(W, H, 48, 6, 121)
    colour = mix((0.36, 0.48, 0.35), (0.49, 0.60, 0.46), streak)
    colour *= (0.88 + 0.24 * fbm(W, H, 5, 10, 4, 123))[:, :, None]
    margin = np.clip(1 - np.minimum(u, 1 - u) * 16, 0, 1)
    return over(colour, (0.42, 0.25, 0.14), margin), streak * 0.25 + margin * 0.3, 2.0


def skin_cactus():
    colour = mix((0.30, 0.43, 0.19), (0.46, 0.57, 0.28), fbm(W, H, 4, 16, 4, 131))
    height = value_noise(W, H, 32, 128, 133) * 0.15
    yy, xx = np.mgrid[0:H, 0:W]
    for row in range(16):
        for col in range(4):
            cx = (col + 0.5 * (row % 2) + 0.25) * W / 4
            cy = (row + 0.5) * H / 16
            d = np.hypot((xx - cx + W / 2) % W - W / 2, (yy - cy) * 0.7)
            colour[d < 7] = (0.55, 0.46, 0.25)
            colour[d < 3] = (0.90, 0.85, 0.62)
            height[d < 7] += 0.5
    return colour, height, 3.0


def skin_fibre():
    """Banana and tree fern stems: fibrous brown with old leaf scars."""
    fibres = value_noise(W, H, 64, 12, 141)
    colour = mix((0.22, 0.15, 0.09), (0.54, 0.42, 0.23), fibres)
    yy, xx = np.mgrid[0:H, 0:W]
    height = fibres * 0.5
    for row in range(14):
        for col in range(3):
            cx = (col + 0.5 * (row % 2) + 0.2) * W / 3
            cy = (row + 0.5) * H / 14
            d = np.hypot((xx - cx + W / 2) % W - W / 2, (yy - cy) * 0.6)
            scar = d < 24
            colour[scar] = colour[scar] * 0.55 + np.array((0.16, 0.10, 0.05)) * 0.45
            colour[(d >= 24) & (d < 30)] *= 1.25
            height[scar] -= 0.35
    colour *= (0.8 + 0.4 * fbm(W, H, 4, 8, 4, 143))[:, :, None]
    return colour, height, 5.0


def solid_atlas():
    """(albedo + occlusion in alpha, normal), 2048 x 1024."""
    columns = [
        bark_furrowed(11, (0.47, 0.40, 0.33), (0.14, 0.11, 0.08), 9, 0.24, 0.6),
        bark_eucalyptus(),
        bark_dead(),
        bark_furrowed(41, (0.44, 0.40, 0.35), (0.20, 0.16, 0.13), 14, 0.14, 0.35),
        skin_euphorbia(),
        skin_succulent(),
        skin_cactus(),
        skin_fibre(),
    ]
    albedo = np.zeros((H, W * 8, 4))
    normal = np.zeros((H, W * 8, 3))
    for i, (colour, height, strength) in enumerate(columns):
        albedo[:, i * W:(i + 1) * W, :3] = colour
        albedo[:, i * W:(i + 1) * W, 3] = occlusion_from_height(height)
        normal[:, i * W:(i + 1) * W] = normal_from_height(height, strength)
    return albedo, normal


def rock_maps():
    """Tileable weathered volcanic rock: pitted brown-grey with lichen."""
    size = 1024
    base = fbm(size, size, 4, 4, 6, 201)
    fine = fbm(size, size, 32, 32, 4, 205)
    pits = step(0.66, 0.74, value_noise(size, size, 96, 96, 207)) * step(0.4, 0.6, fbm(size, size, 6, 6, 3, 209))
    cracks = 1 - step(0.0, 0.025, np.abs(fbm(size, size, 6, 6, 4, 211) - 0.5))
    height = base * 0.9 + fine * 0.35 - pits * 0.25 - cracks * 0.18
    colour = mix((0.28, 0.23, 0.19), (0.57, 0.47, 0.37), step(0.3, 0.72, base))
    colour = over(colour, (0.52, 0.31, 0.18), 0.6 * step(0.55, 0.72, fbm(size, size, 5, 5, 4, 213)))
    colour = over(colour, (0.68, 0.68, 0.57), 0.75 * step(0.62, 0.68, fbm(size, size, 9, 9, 5, 215)))
    colour *= (0.72 + 0.56 * fine)[:, :, None]
    colour *= (1 - 0.35 * pits - 0.25 * cracks)[:, :, None]
    albedo = np.concatenate((colour, occlusion_from_height(height)[:, :, None]), axis=2)
    return albedo, normal_from_height(height, 14.0)


def paint_all(folder):
    """Writes the textures and returns those the far-card renderer samples."""
    leaves = leaf_atlas()
    solid, solid_normal = solid_atlas()
    rock, rock_normal = rock_maps()
    write_png(os.path.join(folder, "tex_leaves.png"), leaves)
    write_png(os.path.join(folder, "tex_solid.png"), solid)
    write_png(os.path.join(folder, "tex_solid_normal.png"), solid_normal)
    write_png(os.path.join(folder, "tex_rock.png"), rock)
    write_png(os.path.join(folder, "tex_rock_normal.png"), rock_normal)
    return {"foliage": leaves, "solid": solid}
