"""Paints every plant and rock texture. No images are loaded from anywhere."""
import math
import os
import random

import numpy as np

from common import LEAF_COLUMNS, LEAF_ROWS, fbm, value_noise, write_png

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


def feather(c, rng, position, heading, length, colour):
    """One bipinnate leaf: a hair-thin stalk with rows of leaflets a few millimetres long."""
    rachis, ra = curve(position, heading, length, rng.uniform(-0.5, 0.5), 3)
    c.line(rachis, 3.0, 2.0, colour)
    for j in range(7):
        p, a = at(rachis, ra, 0.08 + 0.9 * j / 6)
        for side in (-1, 1):
            c.leaf(p, a + side * 1.2, rng.uniform(11, 16), 5.0, colour, tip=0.7, rib=1.0)


def cell_acacia(c, rng):
    """Umbrella thorn: fine feathery leaves on thin twigs, open enough to see sky through."""
    stem = (0.36, 0.30, 0.23)
    greens = ((0.33, 0.39, 0.24), (0.40, 0.46, 0.33), (0.27, 0.33, 0.19), (0.39, 0.42, 0.27))
    twigs = []
    for i in range(7):
        angle = -1.25 + 2.5 * i / 6 + rng.uniform(-0.18, 0.18)
        points, angles = curve((MID + rng.gauss(0, 25), BOTTOM), angle,
                               rng.uniform(520, 860) * (1 - 0.2 * abs(angle)), rng.uniform(-0.8, 0.8))
        twigs.append((points, angles))
        c.line(points, 9, 3, stem)
        for _ in range(3):
            position, heading = at(points, angles, rng.uniform(0.2, 0.9))
            side, sa = curve(position, heading + rng.choice((-1, 1)) * rng.uniform(0.7, 1.4),
                             rng.uniform(90, 220), rng.uniform(-0.8, 0.8), 5)
            twigs.append((side, sa))
            c.line(side, 5, 2, stem)
    for index, (points, angles) in enumerate(twigs):
        colour = greens[index % len(greens)]
        for k in range(6 if index % 7 == 0 else 5):
            position, heading = at(points, angles, rng.uniform(0.25, 0.999))
            feather(c, rng, position, heading + rng.choice((-1, 1)) * rng.uniform(0.4, 1.5),
                    rng.uniform(44, 80), jitter(rng, colour, 0.14, 0.04))
    for points, angles in twigs[::2]:
        for _ in range(3):
            position, heading = at(points, angles, rng.uniform(0.1, 0.9))
            for side in (-1, 1):
                a = heading + side * rng.uniform(1.2, 1.7)
                c.line([position, toward(position, a, rng.uniform(20, 42))], 3.0, 1.0, (0.55, 0.52, 0.42))


def cell_thorn(c, rng):
    """Thorn scrub and whistling thorn: mostly bare twig, long pale thorns, a few small leaves."""
    stem = (0.36, 0.30, 0.25)
    twigs = []
    for i in range(6):
        angle = -1.2 + 2.4 * i / 5 + rng.uniform(-0.2, 0.2)
        points, angles = curve((MID, BOTTOM), angle, rng.uniform(520, 850), rng.uniform(-0.9, 0.9))
        twigs.append((points, angles))
        c.line(points, 14, 4, stem)
        for _ in range(3):
            position, heading = at(points, angles, rng.uniform(0.2, 0.85))
            side, sa = curve(position, heading + rng.choice((-1, 1)) * rng.uniform(0.6, 1.3),
                             rng.uniform(90, 240), rng.uniform(-0.6, 0.6), 4)
            twigs.append((side, sa))
            c.line(side, 8, 3, stem)
    for index, (points, angles) in enumerate(twigs):
        for _ in range(3):
            position, heading = at(points, angles, rng.uniform(0.08, 0.95))
            for side in (-1, 1):
                a = heading + side * rng.uniform(1.0, 1.7)
                c.line([position, toward(position, a, rng.uniform(35, 90))], 5.5, 1.5,
                       jitter(rng, (0.70, 0.66, 0.56), 0.08))
        if True:
            for _ in range(4):
                position, heading = at(points, angles, rng.uniform(0.3, 0.999))
                feather(c, rng, position, heading + rng.choice((-1, 1)) * rng.uniform(0.3, 1.4),
                        rng.uniform(36, 60), jitter(rng, (0.34, 0.39, 0.21), 0.16, 0.05))
    for points, angles in twigs[::3]:  # the hollow galls ants live in
        position, heading = at(points, angles, rng.uniform(0.3, 0.8))
        c.dot(position, rng.uniform(16, 24), jitter(rng, (0.20, 0.14, 0.11)))


def cell_leleshwa(c, rng):
    """Camphor bush: narrow leaves 3 to 6 cm long, grey-green above and nearly white below."""
    stem = (0.45, 0.40, 0.32)
    for i in range(10):
        angle = -1.3 + 2.6 * i / 9 + rng.uniform(-0.15, 0.15)
        points, angles = curve((MID + rng.gauss(0, 40), BOTTOM), angle, rng.uniform(420, 860),
                               rng.uniform(-0.7, 0.7))
        c.line(points, 8, 3, stem)
        for k in range(30):
            position, heading = at(points, angles, min(0.12 + 0.88 * k / 29, 0.999))
            side = 1 if k % 2 else -1
            colour = (0.42, 0.47, 0.32) if rng.random() < 0.72 else (0.60, 0.63, 0.50)
            c.leaf(position, heading + side * rng.uniform(0.25, 1.1), rng.uniform(68, 112),
                   rng.uniform(17, 24), jitter(rng, colour, 0.1, 0.03), bend=rng.uniform(-0.15, 0.15),
                   rib=1.12)
        if rng.random() < 0.3:
            tip = points[-1]
            for _ in range(20):
                c.dot((tip[0] + rng.gauss(0, 20), tip[1] + rng.gauss(0, 18)), rng.uniform(4, 7),
                      jitter(rng, (0.66, 0.62, 0.48), 0.08))


def cell_eucalyptus(c, rng):
    """A drooping branch end: narrow sickle leaves, grey-green, a few of them turning. The card hangs, so that
    what is up here is down on the tree."""
    sprig(c, rng, ((0.23, 0.33, 0.20), (0.28, 0.38, 0.24), (0.19, 0.28, 0.17), (0.36, 0.43, 0.31)),
          (0.42, 0.42, 0.20), (104, 158), (15, 22), 7.6, twig=(0.42, 0.27, 0.17), fat=0.75, rib=1.2, sides=10)


def cell_grevillea(c, rng):
    """Silky oak: a branch end with fern-like divided leaves, some turned to show their silvery backs."""
    main, angles = curve((MID, BOTTOM), rng.uniform(-0.1, 0.1), 830, rng.uniform(-0.3, 0.3), 10)
    c.line(main, 11, 4, (0.27, 0.22, 0.15))
    for i in range(21):
        t = 0.1 + 0.89 * i / 20
        position, heading = at(main, angles, min(t, 0.999))
        side = 1 if i % 2 else -1
        reach = rng.uniform(250, 390) * (1.0 - 0.45 * t)
        rachis, turns = curve(position, heading + side * rng.uniform(0.5, 1.15) * (0.2 if i == 20 else 1.0), reach,
                              side * rng.uniform(-0.2, 0.6), 6)
        colour = (0.20, 0.31, 0.13) if rng.random() < 0.78 else (0.47, 0.53, 0.42)
        c.line(rachis, 4, 2, colour)
        for k in range(10):
            q, a = at(rachis, turns, min(0.12 + 0.87 * k / 9, 0.999))
            size = (86 * math.sin(math.pi * (0.2 + 0.72 * k / 9)) + 16) * (1.0 - 0.3 * t)
            for way in (-1, 1):
                c.leaf(q, a + way * 0.7, size, 12, jitter(rng, colour, 0.1))
                c.leaf(toward(q, a + way * 0.7, size * 0.4), a + way * 0.15, size * 0.5, 9, jitter(rng, colour, 0.1))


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


def grass_blade(c, rng, base, angle, length, width, colour, broken=False):
    turn = angle * rng.uniform(0.2, 1.2) + rng.gauss(0, 0.25)
    points, angles = curve(base, angle, length * (0.65 if broken else 1.0), turn, 8)
    c.line(points, width, 2.5, colour)
    if broken:  # snapped over and hanging
        side = 1 if angle >= 0 else -1
        tail, _ = curve(points[-1], angles[-1] + side * rng.uniform(1.3, 2.3), length * 0.35, side * 0.4, 4)
        c.line(tail, width * 0.7, 2.0, colour)


def grass_fan(c, rng, count, colours, width, short, tall, spread):
    for _ in range(count):
        base = (MID + rng.gauss(0, 95), BOTTOM - rng.uniform(-4, 40))
        angle = rng.gauss(0, spread) + (base[0] - MID) / 700
        length = rng.uniform(short, tall) * CELL * (1 - 0.18 * min(abs(angle), 1.3))
        grass_blade(c, rng, base, angle, length, rng.uniform(0.75, 1.25) * width,
                    jitter(rng, rng.choice(colours), 0.14, 0.05), rng.random() < 0.09)


def grass_base(c, rng, colours):
    """Short dead and green-grey leaves packed round the roots."""
    for _ in range(46):
        base = (MID + rng.gauss(0, 90), BOTTOM - rng.uniform(-4, 20))
        angle = rng.gauss(0, 0.75)
        grass_blade(c, rng, base, angle, rng.uniform(0.06, 0.24) * CELL, rng.uniform(8, 13),
                    jitter(rng, rng.choice(colours), 0.2, 0.05))


def spikelets(c, rng, position, heading, colour):
    """A small nodding cluster on a hair stalk."""
    side = rng.choice((-1, 1))
    stalk, angles = curve(position, heading + side * rng.uniform(0.5, 1.0), rng.uniform(30, 62),
                          side * rng.uniform(1.2, 2.2), 4)
    c.line(stalk, 3.5, 2.5, (0.66, 0.52, 0.33))
    end = stalk[-1]
    for _ in range(5):
        c.leaf(end, angles[-1] + rng.uniform(-0.7, 0.7), rng.uniform(18, 32), rng.uniform(5, 7.5),
               jitter(rng, colour, 0.18, 0.06), rib=1.15)


def cell_oat(c, rng, culms=13, head=(0.56, 0.39, 0.22)):
    """Red oat grass: thin upright culms, a few rusty nodding heads in the top third."""
    grass_fan(c, rng, 48, ((0.68, 0.55, 0.34), (0.62, 0.47, 0.31), (0.55, 0.50, 0.33)), 11, 0.14, 0.55, 0.42)
    grass_base(c, rng, ((0.60, 0.49, 0.31), (0.46, 0.46, 0.30), (0.45, 0.34, 0.22)))
    for _ in range(culms):
        base = (MID + rng.gauss(0, 85), BOTTOM - rng.uniform(-4, 20))
        angle = rng.gauss(0, 0.17) + (base[0] - MID) / 900
        points, angles = curve(base, angle, rng.uniform(0.66, 0.96) * CELL, angle * 0.6 + rng.gauss(0, 0.22), 10)
        stem = jitter(rng, rng.choice(((0.72, 0.56, 0.37), (0.68, 0.47, 0.36), (0.76, 0.62, 0.40))), 0.1)
        c.line(points, 9.0, 5.0, stem)
        for t in (0.70, 0.79, 0.88, 0.95, 0.999):
            if rng.random() < 0.72:
                position, heading = at(points, angles, min(t + rng.uniform(-0.03, 0.01), 0.999))
                spikelets(c, rng, position, heading, head)


def cell_straw(c, rng, colours=((0.75, 0.61, 0.35), (0.66, 0.54, 0.31), (0.79, 0.68, 0.43)),
               base=((0.66, 0.58, 0.34), (0.50, 0.50, 0.29), (0.52, 0.40, 0.24))):
    grass_fan(c, rng, 74, colours, 11, 0.18, 0.82, 0.40)
    grass_base(c, rng, base)
    for _ in range(9):
        start = (MID + rng.gauss(0, 80), BOTTOM - 6)
        angle = rng.gauss(0, 0.22)
        points, angles = curve(start, angle, rng.uniform(0.7, 0.96) * CELL, angle * 0.6 + rng.gauss(0, 0.15), 10)
        c.line(points, 6.5, 4.0, jitter(rng, colours[0], 0.1))
        for k in range(9):
            position, heading = at(points, angles, 0.84 + 0.155 * k / 8)
            c.leaf(position, heading + rng.choice((-1, 1)) * rng.uniform(0.3, 0.7), rng.uniform(28, 46), 9,
                   jitter(rng, colours[2], 0.12))


def cell_short(c, rng):
    grass_fan(c, rng, 85, ((0.62, 0.58, 0.32), (0.76, 0.66, 0.40), (0.52, 0.55, 0.30)), 11, 0.18, 0.72, 0.62)
    grass_base(c, rng, ((0.60, 0.50, 0.30), (0.45, 0.48, 0.26), (0.55, 0.45, 0.30)))


def cell_litter(c, rng, twigs=7):
    """Seen from above: fallen straw, chaff and twigs, ragged at the edge so it melts into soil."""
    colours = ((0.64, 0.50, 0.31), (0.52, 0.40, 0.26), (0.58, 0.48, 0.35), (0.40, 0.29, 0.19),
               (0.69, 0.57, 0.37))
    lobes = [rng.uniform(0.35, 1.0) for _ in range(9)]

    def spot():
        angle = rng.uniform(0, 2 * math.pi)
        f = angle / (2 * math.pi) * len(lobes)
        reach = lobes[int(f) % 9] * (1 - f % 1) + lobes[(int(f) + 1) % 9] * (f % 1)
        radius = CELL * 0.43 * reach * rng.random() ** 0.6
        return MID + math.cos(angle) * radius, MID + math.sin(angle) * radius

    tufts = [spot() for _ in range(22)]
    for centre in tufts:  # rooted stubble
        for _ in range(16):
            angle = rng.uniform(0, 2 * math.pi)
            points, _ = curve(centre, angle, rng.uniform(22, 70), rng.uniform(-1.0, 1.0), 4)
            c.line(points, 8, 2, jitter(rng, rng.choice(colours), 0.15, 0.05))
    for _ in range(220):
        points, _ = curve(spot(), rng.uniform(0, 2 * math.pi), rng.uniform(30, 120), rng.uniform(-0.9, 0.9), 4)
        c.line(points, rng.uniform(5, 8), 3, jitter(rng, rng.choice(colours), 0.15, 0.05))
    for _ in range(100):
        c.leaf(spot(), rng.uniform(-3.14, 3.14), rng.uniform(14, 34), rng.uniform(9, 18),
               jitter(rng, rng.choice(colours), 0.25, 0.08))
    for _ in range(twigs):
        start = spot()
        angle = rng.uniform(0, 2 * math.pi)
        points, angles = curve(start, angle, rng.uniform(70, 190), rng.uniform(-0.9, 0.9), 5)
        shade = jitter(rng, (0.40, 0.33, 0.27), 0.25)
        c.line(points, 11, 5, shade)
        position, heading = at(points, angles, rng.uniform(0.3, 0.7))
        c.line([position, toward(position, heading + rng.choice((-1, 1)), rng.uniform(30, 80))], 7, 3, shade)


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


def sprig(c, rng, palette, young, length, width, density, twig=(0.24, 0.19, 0.13), fat=1.0, rib=1.12, sides=9):
    """One leafy branch end: a stem with side twigs of uneven length, every leaf set on wood.
    The gaps between the twigs are what break a crown's outline."""
    main, angles = curve((MID, BOTTOM), rng.uniform(-0.12, 0.12), rng.uniform(760, 900), rng.uniform(-0.4, 0.4), 10)
    c.line(main, 12, 4, twig)
    shoots = [(main, angles, 0.3, 840.0)]
    for i in range(sides):
        t = 0.08 + 0.8 * i / sides + rng.uniform(-0.04, 0.04)
        position, heading = at(main, angles, t)
        side = 1 if i % 2 else -1
        reach = rng.uniform(150, 500) * (1.0 - 0.35 * t)
        points, turns = curve(position, heading + side * rng.uniform(0.55, 1.25), reach, -side * rng.uniform(0.0, 0.7), 8)
        c.line(points, 7, 3, twig)
        shoots.append((points, turns, 0.12, reach))
    for points, turns, start, reach in shoots:
        number = max(3, int(reach * (1.0 - start) * density / 100.0))
        for k in range(number):
            position, heading = at(points, turns, min(start + (1.0 - start) * k / (number - 1), 0.999))
            colour = young if k >= number - 3 and rng.random() < 0.5 else palette[rng.randrange(len(palette))]
            side = 1 if k % 2 else -1
            c.leaf(position, heading + side * rng.uniform(0.35, 1.2) * (0.3 if k == number - 1 else 1.0),
                   rng.uniform(*length), rng.uniform(*width), jitter(rng, tuple(min(v * 1.16, 1.0) for v in colour), 0.08, 0.03), fat=fat, rib=rib)


def cell_sand_olive(c, rng):
    """Dodonaea: narrow upright leaves, sticky yellow-green."""
    sprig(c, rng, ((0.23, 0.36, 0.11), (0.28, 0.41, 0.13), (0.19, 0.31, 0.10)), (0.36, 0.48, 0.15),
          (70, 108), (20, 27), 8.5)


def cell_croton(c, rng):
    """Croton: broader pointed leaves, a few of the old ones turning."""
    sprig(c, rng, ((0.17, 0.31, 0.10), (0.22, 0.36, 0.12), (0.14, 0.26, 0.10)), (0.34, 0.44, 0.17),
          (74, 112), (40, 54), 5.2, fat=0.85, rib=1.22)
    for _ in range(2):
        c.leaf((MID + rng.gauss(0, 110), MID + rng.gauss(0, 130)), rng.uniform(-3, 3), rng.uniform(70, 96),
               rng.uniform(36, 46), jitter(rng, (0.46, 0.34, 0.12), 0.1), fat=0.85, rib=1.2)


def cell_searsia(c, rng):
    """Searsia: small leaflets, a dense dark bush."""
    sprig(c, rng, ((0.14, 0.27, 0.11), (0.18, 0.32, 0.12), (0.11, 0.22, 0.09)), (0.27, 0.39, 0.14),
          (44, 66), (25, 34), 11.0, fat=1.15, sides=10)


def cell_wild_olive(c, rng):
    """Wild olive: small leathery leaves, dull above with pale undersides."""
    sprig(c, rng, ((0.20, 0.29, 0.15), (0.25, 0.34, 0.18), (0.16, 0.24, 0.13), (0.36, 0.42, 0.28)),
          (0.33, 0.41, 0.21), (58, 86), (19, 27), 9.5)


def cell_broadleaf(c, rng):
    """Canopy tree: glossy rounded leaves."""
    sprig(c, rng, ((0.13, 0.27, 0.09), (0.17, 0.33, 0.11), (0.11, 0.22, 0.08)), (0.29, 0.43, 0.13),
          (60, 88), (36, 48), 6.2, fat=1.1, rib=1.18)


def cell_climber(c, rng):
    """Scrambler: heart-shaped leaves along looping stems."""
    for _ in range(4):
        points, turns = curve((MID + rng.gauss(0, 200), rng.uniform(220, 520)), rng.uniform(2.4, 3.9),
                              rng.uniform(300, 520), rng.uniform(-1.6, 1.6), 8)
        c.line(points, 6, 3, (0.30, 0.33, 0.12))
        for k in range(9):
            position, heading = at(points, turns, k / 9.0)
            c.leaf(position, heading + rng.choice((-1, 1)) * rng.uniform(0.6, 1.4), rng.uniform(56, 82),
                   rng.uniform(44, 62), jitter(rng, (0.27, 0.41, 0.11), 0.08), fat=0.7, rib=1.22)
    sprig(c, rng, ((0.26, 0.40, 0.11), (0.30, 0.45, 0.13), (0.20, 0.33, 0.10)), (0.40, 0.52, 0.17),
          (56, 82), (44, 60), 4.0, fat=0.7, rib=1.22)


def cell_verge(c, rng, heads):
    """Roadside grass: green for most of its height, with fine straw-gold heads bending over."""
    for _ in range(140):
        base = (MID + rng.gauss(0, 135), BOTTOM - rng.uniform(-4, 30))
        angle = rng.gauss(0, 0.3) + (base[0] - MID) / 800
        length = rng.uniform(0.2, 0.72) * CELL * (1 - 0.15 * min(abs(angle), 1.2))
        points, _ = curve(base, angle, length, angle * rng.uniform(0.3, 1.4) + rng.gauss(0, 0.35), 8)
        green = jitter(rng, rng.choice(((0.24, 0.39, 0.10), (0.32, 0.46, 0.12), (0.18, 0.30, 0.09))), 0.1)
        dry = jitter(rng, rng.choice(((0.38, 0.49, 0.14), (0.58, 0.55, 0.26), (0.30, 0.44, 0.11))), 0.08)
        c.line(points[:8], 13, 7, green)
        c.line(points[7:], 7, 2, dry)
    for _ in range(heads):
        start = (MID + rng.gauss(0, 110), BOTTOM - 10)
        angle = rng.gauss(0, 0.26)
        points, angles = curve(start, angle, rng.uniform(0.74, 1.08) * CELL,
                               (1 if angle >= 0 else -1) * rng.uniform(0.6, 2.1), 16)
        c.line(points[:9], 6, 4, (0.42, 0.48, 0.18))
        c.line(points[8:], 4, 3, (0.66, 0.60, 0.33))
        for k in range(18):
            position, heading = at(points, angles, 0.8 + 0.199 * k / 17)
            c.leaf(position, heading + rng.choice((-1, 1)) * rng.uniform(0.2, 0.6), rng.uniform(18, 32),
                   rng.uniform(5, 8), jitter(rng, (0.75, 0.61, 0.27), 0.09, 0.02))


def cell_palm(c, rng):
    """Coconut feather: long narrow leaflets with air between them, hanging a little back from the rib."""
    for k in range(44):
        t = k / 43
        y = BOTTOM - 70 - t * (CELL - 130)
        size = 430 * math.sin(math.pi * (0.16 + 0.76 * t)) ** 0.7
        for side in (-1, 1):
            if rng.random() < 0.05:
                continue
            colour = (0.21, 0.35, 0.10) if rng.random() < 0.9 else (0.42, 0.40, 0.16)
            c.leaf((MID, y + rng.uniform(-6, 6)), side * (1.25 - 0.75 * t + rng.uniform(-0.09, 0.09)),
                   size * rng.uniform(0.85, 1.05), 15, jitter(rng, colour, 0.12), fat=0.6, bend=side * 0.12, rib=1.25)
    c.line([(MID, BOTTOM), (MID, 40)], 18, 4, (0.46, 0.44, 0.19))


def cell_banana_torn(c, rng):
    """A banana leaf after some wind: strips that still hang on the rib, with gaps between them."""
    y = BOTTOM - 110.0
    top = 60.0
    span = y - top
    for side in (-1, 1):
        t = 0.0
        while t < 0.97:
            wide = rng.choice((0.035, 0.05, 0.08, 0.12))
            half = 285 * math.sin(math.pi * min(0.14 + 0.84 * t, 0.985)) ** 0.55
            droop = rng.uniform(-0.05, 0.12)
            colour = jitter(rng, (0.25, 0.43, 0.12), 0.07)
            steps = max(2, int(wide * 60))
            for n in range(steps):
                at_y = y - (t + wide * n / steps) * span
                c.line([(MID, at_y), (MID + side * half * rng.uniform(0.95, 1.0), at_y - half * (0.42 - droop))],
                       span * wide / steps * 1.5, span * wide / steps * 1.25, jitter(rng, colour, 0.035, 0.01))
            if rng.random() < 0.3:
                c.line([(MID + side * half * 0.8, y - t * span - half * 0.33), (MID + side * half, y - t * span - half * 0.42)],
                       14, 9, (0.44, 0.35, 0.15))
            t += wide + rng.choice((0.004, 0.012, 0.03, 0.05))
    c.line([(MID, BOTTOM), (MID, y)], 44, 34, (0.42, 0.50, 0.20))
    c.line([(MID, y), (MID, top)], 26, 5, (0.55, 0.62, 0.28))


def cell_jacaranda(c, rng):
    """A branch end in flower: loose violet-blue bunches, and a few young feather leaves."""
    points, angles = curve((MID, BOTTOM), 0.05, 780, 0.2, 10)
    c.line(points, 12, 4, (0.30, 0.26, 0.21))
    for k in range(5):
        position, heading = at(points, angles, 0.25 + 0.15 * k)
        feather(c, rng, position, heading + rng.choice((-1, 1)) * rng.uniform(0.8, 1.3), rng.uniform(150, 230), (0.27, 0.39, 0.15))
    for k in range(13):
        t = 0.16 + 0.83 * k / 12
        position, heading = at(points, angles, min(t, 0.999))
        side = 1 if k % 2 else -1
        stalk, turns = curve(position, heading + side * rng.uniform(0.5, 1.2) * (0.2 if k == 12 else 1.0),
                             rng.uniform(190, 360) * (1.1 - 0.4 * t), -side * 0.4, 6)
        c.line(stalk, 6, 3, (0.33, 0.27, 0.24))
        for _ in range(30):
            q, a = at(stalk, turns, rng.uniform(0.2, 0.999))
            q = (q[0] + rng.gauss(0, 24), q[1] + rng.gauss(0, 24))
            colour = rng.choice(((0.44, 0.35, 0.68), (0.51, 0.42, 0.74), (0.37, 0.28, 0.60), (0.60, 0.52, 0.80)))
            c.leaf(q, a + rng.uniform(-1.6, 1.6), rng.uniform(34, 52), rng.uniform(19, 27), jitter(rng, colour, 0.08, 0.02),
                   fat=1.3, rib=1.12)


def cell_bougainvillea(c, rng):
    """An arching shoot, green below and thick with magenta bracts towards its end."""
    sprig(c, rng, ((0.17, 0.31, 0.10), (0.22, 0.36, 0.12), (0.14, 0.26, 0.09)), (0.33, 0.44, 0.16),
          (44, 64), (26, 35), 7.0, fat=0.95)
    for k in range(9):
        q = (MID + rng.gauss(0, 150), rng.uniform(170, BOTTOM - 360))
        for _ in range(15):
            colour = rng.choice(((0.72, 0.10, 0.38), (0.80, 0.16, 0.46), (0.62, 0.07, 0.32)))
            c.leaf((q[0] + rng.gauss(0, 36), q[1] + rng.gauss(0, 36)), rng.uniform(-3.1, 3.1), rng.uniform(24, 36),
                   rng.uniform(19, 26), jitter(rng, colour, 0.1, 0.03), fat=1.0, rib=1.15)


LEAF_CELLS = [
    cell_acacia,                                       # 0
    cell_thorn,                                        # 1 whistling thorn / scrub
    cell_leleshwa,                                     # 2
    cell_eucalyptus,                                   # 3
    cell_grevillea,                                    # 4
    cell_tea,                                          # 5
    cell_hedge,                                        # 6
    cell_oat,                                          # 7
    cell_straw,                                        # 8
    cell_short,                                        # 9
    cell_napier,                                       # 10
    cell_banana,                                       # 11
    cell_fern,                                         # 12
    cell_flower,                                       # 13
    cell_blooms,                                       # 14
    cell_dense,                                        # 15
    lambda c, r: cell_oat(c, r, 11, (0.64, 0.50, 0.31)),  # 16 paler, later in the season
    lambda c, r: cell_straw(c, r, ((0.60, 0.53, 0.38), (0.51, 0.46, 0.34), (0.66, 0.60, 0.45)),
                            ((0.52, 0.49, 0.38), (0.45, 0.47, 0.33), (0.42, 0.35, 0.26))),  # 17 grey-buff
    cell_litter,                                       # 18
    lambda c, r: cell_litter(c, r, 34),                # 19 twiggy litter
    cell_sand_olive,                                   # 20
    cell_croton,                                       # 21
    cell_searsia,                                      # 22
    cell_wild_olive,                                   # 23
    cell_broadleaf,                                    # 24
    cell_climber,                                      # 25
    lambda c, r: cell_verge(c, r, 20),                 # 26
    lambda c, r: cell_verge(c, r, 8),                  # 27
    cell_palm,                                         # 28
    cell_banana_torn,                                  # 29
    cell_jacaranda,                                    # 30
    cell_bougainvillea,                                # 31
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
    """(height, width, 4) float image, LEAF_COLUMNS by LEAF_ROWS cells."""
    atlas = np.zeros((OUT_CELL * LEAF_ROWS, OUT_CELL * LEAF_COLUMNS, 4))
    for index, paint in enumerate(LEAF_CELLS):
        canvas = Canvas()
        paint(canvas, random.Random(1000 + index))
        alpha = halve(canvas.alpha)
        colour = halve(canvas.rgb * canvas.alpha[:, :, None]) / np.maximum(alpha[:, :, None], 1e-6)
        colour = bleed(colour, (alpha > 0.01) * alpha)
        y, x = (index // LEAF_COLUMNS) * OUT_CELL, (index % LEAF_COLUMNS) * OUT_CELL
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


def bark_acacia():
    """Umbrella thorn: narrow, wandering upright fissures in grey-brown bark, low contrast."""
    x = warped_x(0.16, 11)
    ridges = step(0.0, 0.7, np.abs(np.sin(x * math.pi * 14 + fbm(W, H, 8, 32, 4, 17) * 9.0)))
    breaks = step(0.46, 0.56, fbm(W, H, 16, 40, 3, 16))
    fine = fbm(W, H, 64, 192, 3, 20)
    height = ridges * (1 - 0.6 * breaks) + fine * 0.7
    colour = mix((0.29, 0.25, 0.21), (0.46, 0.42, 0.36), step(0.1, 1.3, height))
    colour *= (0.86 + 0.28 * fbm(W, H, 8, 16, 4, 24))[:, :, None]
    return colour, height * 0.7, 4.0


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
        bark_acacia(),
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
    """Tileable weathered gneiss and lava: close-toned grain, quiet lichen, no painted cracks."""
    size = 1024
    base = fbm(size, size, 4, 4, 6, 201)
    fine = fbm(size, size, 48, 48, 4, 205)
    grain = fbm(size, size, 192, 192, 2, 207)
    pits = 0.45 * step(0.78, 0.90, value_noise(size, size, 128, 128, 208)) * step(0.45, 0.65, fbm(size, size, 6, 6, 3, 209))
    height = base * 0.55 + fine * 0.45 + grain * 0.08 - pits * 0.18
    colour = mix((0.36, 0.32, 0.29), (0.50, 0.45, 0.39), step(0.3, 0.72, base))
    colour = over(colour, (0.46, 0.34, 0.26), 0.45 * step(0.5, 0.75, fbm(size, size, 3, 3, 5, 213)))
    colour *= (0.82 + 0.36 * fine)[:, :, None]
    colour = over(colour, (0.66, 0.64, 0.60), 0.35 * step(0.62, 0.78, grain))
    colour = over(colour, (0.20, 0.18, 0.17), 0.45 * step(0.64, 0.8, fbm(size, size, 160, 160, 2, 210)))
    speck = fbm(size, size, 40, 40, 3, 215)
    patch = step(0.50, 0.70, fbm(size, size, 5, 5, 4, 217))
    colour = over(colour, (0.62, 0.63, 0.52), 0.7 * patch * step(0.60, 0.68, speck))
    colour = over(colour, (0.66, 0.50, 0.24), 0.6 * step(0.62, 0.74, fbm(size, size, 4, 4, 4, 219))
                  * step(0.64, 0.72, fbm(size, size, 56, 56, 2, 221)))
    colour *= (1 - 0.3 * pits)[:, :, None]
    albedo = np.concatenate((colour, occlusion_from_height(height)[:, :, None]), axis=2)
    return albedo, normal_from_height(height, 11.0)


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
    return {"foliage": leaves, "leafy": leaves, "grass": leaves, "solid": solid}
