"""The plants. Each grower builds one plant at level 0 (near) or 1 (middle).

The random stream is the same at both levels, so the middle level keeps the
near level's skeleton with fewer sides and fewer, larger leaves.
"""
import math

import numpy as np

from common import LEAF_ROWS, UP, Builder, bezier, lerp, norm, path_at, rotate, seeded, side_of, v

ACACIA, EUCALYPT, DEAD, SHRUB_BARK, EUPHORBIA, SUCCULENT, CACTUS, FIBRE = range(8)
(C_ACACIA, C_THORN, C_LELESHWA, C_EUCALYPT, C_GREVILLEA, C_TEA, C_HEDGE, C_OAT, C_STRAW,
 C_SHORT, C_NAPIER, C_BANANA, C_FERN, C_FLOWER, C_BLOOMS, C_DENSE,
 C_OAT_PALE, C_GREY, C_LITTER, C_TWIGS, C_SAND_OLIVE, C_CROTON, C_SEARSIA, C_WILD_OLIVE, C_BROADLEAF,
 C_CLIMBER, C_VERGE, C_VERGE_THIN, C_PALM, C_BANANA_TORN, C_JACARANDA, C_BOUGAINVILLEA) = range(32)


class Plant:
    def __init__(self, name, lod, bend=0.0):
        self.lod = lod
        self.b = Builder(bend)
        self.r = seeded(name)
        self.cards = []

    # -------- random helpers
    def u(self, a, b):
        return self.r.uniform(a, b)

    def around(self):
        a = self.u(0, 2 * math.pi)
        return v(math.cos(a), 0, math.sin(a))

    # -------- geometry helpers
    def tube(self, points, r0, r1, sides, column, height, branch=(0.0, 0.0), phase=0.0,
             repeats=1, swell=1.0, **kwargs):
        if self.lod == 1:
            sides = max(3, sides // 2 + 1)
            if len(points) > 4:
                points = points[::2] if len(points) % 2 else points[:-2:2] + [points[-1]]
        n = len(points)
        radii = [lerp(r0, r1, i / (n - 1)) for i in range(n)]
        radii[0] *= swell
        wind = [(trunk_weight(p[1], height), lerp(branch[0], branch[1], i / (n - 1))) for i, p in enumerate(points)]
        self.b.tube(points, radii, sides, column, wind=wind, phase=phase, repeats=repeats, **kwargs)

    def leaf(self, *args, **kwargs):
        self.cards.append((args, kwargs))

    def flush_cards(self, keep=3, grow=1.65):
        """Emits the leaf cards; the middle level keeps one in `keep`, enlarged."""
        for i, (args, kwargs) in enumerate(self.cards):
            base, along, across, length, width = args[:5]
            if self.lod == 1:
                if i % keep:
                    continue
                base = base - norm(along) * length * (grow - 1) * 0.5
                length *= grow
                width *= grow
                kwargs = dict(kwargs, segments=max(1, kwargs.get("segments", 1) // 2))
            self.b.card(base, along, across, length, width, *args[5:], **kwargs)
        self.cards = []


def trunk_weight(y, height):
    return min(max(y / max(height, 0.1), 0.0), 1.0) ** 2 * min(height / 10.0, 1.0)


def bent(p, direction, length, pull, steps, wobble=0.0, r=None):
    """A branch path that turns towards `pull` as it grows."""
    points = [p]
    d = norm(direction)
    for _ in range(steps):
        jitter = v(r.uniform(-1, 1), r.uniform(-1, 1), r.uniform(-1, 1)) * wobble if r else 0
        d = norm(d + (pull - d) * 0.25 + jitter)
        points.append(points[-1] + d * (length / steps))
    return points


def sunflower(count, i, phase=0.0):
    radius = math.sqrt((i + 0.5) / count)
    angle = i * 2.39996 + phase
    return radius * math.cos(angle), radius * math.sin(angle)


# ------------------------------------------------------------------ Mai Mahiu

def acacia(plant, height, spread, limbs):
    """Umbrella thorn: short bole, ascending limbs, flat layered crown."""
    p, r = plant, plant.r
    base = v(0, -0.15, 0)
    fork = v(p.u(-0.3, 0.3), height * p.u(0.18, 0.27), p.u(-0.3, 0.3))
    trunk_r = 0.035 * height
    trunk = bezier(base, lerp(base, fork, 0.35) + v(p.u(-0.2, 0.2), 0, p.u(-0.2, 0.2)),
                   lerp(base, fork, 0.7), fork, 6)
    flared_trunk(p, trunk, trunk_r, height)
    pads = []
    top_count = int(spread * spread * 1.25)
    turn = p.u(0, 6.28)
    for i in range(top_count):
        x, z = sunflower(top_count, i, turn)
        x = x * spread * p.u(0.9, 1.08)
        z = z * spread * p.u(0.9, 1.08)
        d2 = (x * x + z * z) / spread ** 2
        pads.append((v(x, height - 0.25 - height * 0.09 * d2 + p.u(-0.2, 0.2), z), 1.0))
    for i in range(int(top_count * 0.3)):
        angle = i * 2.2 + p.u(-0.4, 0.4)
        radius = spread * p.u(0.45, 0.95)
        pads.append((v(math.cos(angle) * radius, height * p.u(0.68, 0.76), math.sin(angle) * radius), 0.8))
    sector = 2 * math.pi / limbs
    offset = p.u(0, sector)
    groups = [[] for _ in range(limbs)]
    for pad in pads:
        angle = (math.atan2(pad[0][2], pad[0][0]) - offset) % (2 * math.pi)
        groups[int(angle / sector) % limbs].append(pad)
    for g, group in enumerate(groups):
        if not group:
            continue
        mean = sum(pad[0] for pad in group) / len(group)
        hub = v(mean[0] * 0.72, height * p.u(0.62, 0.72), mean[2] * 0.72)
        start = path_at(trunk, p.u(0.75, 0.99))[0]
        out = v(hub[0] - start[0], 0, hub[2] - start[2])
        limb = bezier(start, start + out * 0.12 + v(0, (hub[1] - start[1]) * 0.55, 0),
                      lerp(start, hub, 0.65) + v(p.u(-0.4, 0.4), p.u(-0.1, 0.4), p.u(-0.4, 0.4)), hub, 9)
        limb_r = trunk_r * p.u(0.55, 0.66)
        p.tube(limb, limb_r, limb_r * 0.4, 6, ACACIA, height, (0.0, 0.35), g * 1.7, v_scale=0.9, repeats=2)
        for k, (pad, density) in enumerate(sorted(group, key=lambda item: -np.linalg.norm(item[0] - hub))):
            t = p.u(0.45, 1.0)
            origin, direction = path_at(limb, t)
            end = pad - v(0, 0.22, 0)
            mid = lerp(origin, end, 0.5)
            sub = bezier(origin, lerp(origin, mid, 0.6) + direction * 0.25 + v(0, 0.1, 0),
                         v(mid[0], end[1] - p.u(0.15, 0.55), mid[2]) + p.around() * 0.25, end, 6)
            sub_r = limb_r * lerp(0.5, 0.3, t)
            phase = g * 1.7 + k * 0.37
            p.tube(sub, sub_r, sub_r * 0.3, 4, ACACIA, height, (0.35 * t, 0.7), phase)
            for n in range(3):
                reach = p.around() * p.u(0.5, 0.95) + v(0, p.u(0.05, 0.25), 0)
                start = path_at(sub, p.u(0.7, 1.0))[0]
                twig = [start, lerp(start, pad + reach, 0.5) + v(0, p.u(-0.05, 0.12), 0), pad + reach * 0.9]
                if p.lod == 0:
                    p.tube(twig, sub_r * 0.3, 0.008, 3, ACACIA, height, (0.7, 0.9), phase, cap=False)
            acacia_pad(p, pad, density, height, spread, phase)
    p.flush_cards(keep=3, grow=1.6)


def flared_trunk(p, path, radius, height):
    """A bole that spreads into the ground, with uneven root swellings, and narrows to the fork."""
    stations = (0.0, 0.08, 0.15, 0.24, 0.4, 0.6, 0.8, 1.0) if p.lod == 0 else (0.0, 0.15, 0.4, 1.0)
    points = [path_at(path, t)[0] for t in stations]
    points[-1] = path[-1]
    radii = [radius * lerp(1.0, 0.72, t) * (1.0 + 0.85 * math.exp(-max(q[1], 0.0) / 0.2))
             for t, q in zip(stations, points)]
    wind = [(trunk_weight(q[1], height), 0.0) for q in points]
    ao = [min(1.0, 0.55 + max(q[1], 0.0) * 1.2) for q in points]
    p.b.tube(points, radii, 10 if p.lod == 0 else 6, ACACIA, wind=wind, repeats=3, v_scale=0.9, ao=ao,
             cap=False)


def acacia_pad(p, pad, density, height, spread, phase):
    """One flat cushion of foliage."""
    def normal(q):
        return norm(v(q[0] / spread * 0.9, 0.85 + (q[1] - pad[1]) * 0.8, q[2] / spread * 0.9))

    for i in range(int(44 * density)):
        x, z = sunflower(int(44 * density), i, phase)
        outward = norm(v(x, 0, z) + p.around() * 0.5)
        rise = p.u(-0.18, 0.3)
        along = norm(outward + v(0, rise, 0))
        across = rotate(side_of(along), along, p.u(-0.55, 0.55))
        size = p.u(0.4, 0.66)
        lift = p.u(-0.16, 0.2)
        base = pad + v(x * 0.85, lift, z * 0.85) - along * size * 0.45
        # The underside of the crown sits in its own shade.
        ao = min(1.0, 0.45 + 0.55 * (lift + 0.16) / 0.36 + 0.2 * (x * x + z * z))
        if density < 1.0:
            ao *= 0.8
        p.leaf(base, along, across, size, size, C_ACACIA, normal,
               wind=(trunk_weight(pad[1], height), 0.9, 1.0), phase=phase + i * 0.6, ao=ao)


def thorn_shrub(p, height, stems, spread, leaf_count, galls):
    """Whistling thorn and low thorn scrub: many dark stems and sparse foliage."""
    for s in range(stems):
        direction = norm(p.around() * p.u(0.25, spread) + UP)
        base = p.around() * p.u(0.0, 0.18) + v(0, -0.08, 0)
        stem = bent(base, direction, height * p.u(0.7, 1.05), norm(direction + UP), 5, 0.22, p.r)
        phase = s * 1.3
        p.tube(stem, 0.0115 * height ** 0.6, 0.004, 5, SHRUB_BARK, height, (0.0, 0.7), phase)
        for k in range(9):
            origin, d = path_at(stem, p.u(0.25, 0.95))
            twig_dir = norm(rotate(d, p.around(), p.u(0.6, 1.3)) + UP * 0.3)
            twig = bent(origin, twig_dir, height * p.u(0.18, 0.36), UP, 3, 0.3, p.r)
            if p.lod == 0 or k % 2 == 0:
                p.tube(twig, 0.012, 0.004, 3, SHRUB_BARK, height, (0.4, 0.9), phase, cap=False)
            if p.lod == 0:
                for n in range(2):
                    point, d2 = path_at(twig, p.u(0.15, 0.95))
                    spike = norm(rotate(d2, p.around(), p.u(1.1, 1.6)))
                    p.b.tube([point, point + spike * p.u(0.05, 0.09)], [0.0045, 0.0006], 3, DEAD,
                             wind=[(0.0, 0.8), (0.0, 0.9)], phase=phase, cap=False)
            for n in range(leaf_count):
                point, d2 = path_at(twig, p.u(0.1, 1.0))
                along = norm(d2 + p.around() * 0.9 + UP * p.u(-0.2, 0.6))
                size = p.u(0.2, 0.34) * (1.0 if galls else 1.15)
                p.leaf(point, along, rotate(side_of(along), along, p.u(-1.4, 1.4)), size, size, C_THORN,
                       norm(v(point[0], height * 0.55, point[2])),
                       wind=(0.0, 0.9, 1.0), phase=phase + n, ao=0.55 + 0.45 * min(point[1] / height, 1.0))
    p.flush_cards(keep=3, grow=1.6)


def euphorbia(p, height, arms):
    """Candelabra tree: a woody bole under a dome of upswept, four-angled arms."""
    fork = v(p.u(-0.15, 0.15), height * p.u(0.3, 0.38), p.u(-0.15, 0.15))
    p.tube(bezier(v(0, -0.15, 0), v(0, height * 0.12, 0), lerp(v(0, 0, 0), fork, 0.7), fork, 6),
           0.042 * height, 0.034 * height, 10, ACACIA, height, swell=1.3, repeats=2)

    def arm(start, out, reach, top, radius, phase, level):
        elbow = start + out * reach + v(0, (top - start[1]) * 0.12, 0)
        path = bezier(start, lerp(start, elbow, 0.9) + out * reach * 0.15, elbow + out * 0.15
                      + v(0, (top - start[1]) * 0.45, 0), v(elbow[0], top, elbow[2]) + out * p.u(-0.1, 0.25), 13)
        joints = p.u(2.4, 3.4)
        radii = [radius * (1.0 - 0.38 * max(0.0, math.cos(2 * math.pi * joints * i / 12)) ** 8)
                 * (1.0 - 0.25 * (i / 12) ** 3) for i in range(13)]
        repeats, sides = (4, 3) if p.lod == 0 else (4, 2)
        step = 1 if p.lod == 0 else 2
        wind = [(trunk_weight(q[1], height), 0.2 * i / 12) for i, q in enumerate(path)]
        ao = [0.55 + 0.45 * min(i / 8, 1.0) for i in range(13)]
        p.b.tube(path[::step], radii[::step], sides, EUPHORBIA, wind=wind[::step], phase=phase,
                 repeats=repeats, ribs=0.42, ao=ao[::step], v_scale=0.7)
        if level == 0 and p.r.random() < 0.65:
            origin = path[5]
            side = norm(rotate(out, UP, p.u(0.7, 1.4) * p.r.choice((-1, 1))))
            arm(origin, side, reach * 0.45, top - p.u(0.2, 0.9), radius * 0.78, phase + 1, 1)

    for i in range(arms):
        angle = i * 2.39996 + p.u(-0.2, 0.2)
        ring = math.sqrt((i + 0.6) / arms)
        out = v(math.cos(angle), 0, math.sin(angle))
        reach = height * 0.33 * ring
        start = fork + v(0, p.u(-0.25, 0.35), 0)
        top = height - height * 0.2 * ring * ring + p.u(-0.3, 0.2)
        arm(start, out, reach, top, 0.017 * height, i * 0.9, 0)


def leleshwa(p, height, stems):
    """Camphor bush: a rounded, many-stemmed silver-grey shrub."""
    width = height * 0.55
    centre = v(0, height * 0.55, 0)
    tips = []
    for s in range(stems):
        direction = norm(p.around() * p.u(0.3, 1.0) + UP)
        stem = bent(p.around() * p.u(0, 0.15) + v(0, -0.08, 0), direction, height * p.u(0.6, 0.85),
                    UP, 5, 0.18, p.r)
        p.tube(stem, 0.02 * height, 0.008, 4, SHRUB_BARK, height, (0.0, 0.6), s)
        tips.append(stem[-1])
    turn = p.u(0, 6.28)
    count = 10 + int(height * 1.5)
    for i in range(count):
        x, z = sunflower(count, i, turn)
        lump = width * p.u(0.28, 0.55)
        ring = math.hypot(x, z)
        y = height * p.u(0.45, 0.95) - height * 0.35 * ring * ring - lump * 0.5
        q = v(x * width * p.u(0.7, 1.15), max(y, lump * 0.6), z * width * p.u(0.7, 1.15))
        clump(p, q, lump, int(34 * lump / width) + 8, 0.46, C_LELESHWA, centre, height, i * 1.7)
    p.flush_cards(keep=3, grow=1.6)


def blade(p, base, heading, length, width, rise, droop, column, segments=6, fold=0.45, wind=0.2,
          phase=0.0, ao=1.0, spine=False, twist=0.0, blunt=2.2):
    """A thick, V-folded succulent leaf growing from a rosette."""
    if p.lod == 1:
        segments = max(2, segments // 2)
    side = norm(np.cross(heading, UP))
    direction = norm(heading * math.cos(rise) + UP * math.sin(rise))
    point = np.array(base, float)
    rows, normals, uvs, colours = [], [], [], []
    for s in range(segments + 1):
        t = s / segments
        if s:
            direction = norm(direction - UP * droop / segments)
            point = point + direction * (length / segments)
        w = width * (0.55 + 0.45 * math.sin(math.pi * min(t * 1.5, 1.0) * 0.5)) * max(1.0 - t ** blunt, 0.03)
        across = rotate(side, direction, twist * t)
        above = norm(np.cross(across, direction))
        lift = above * w * fold
        rows.append([point - across * w * 0.5 + lift, point, point + across * w * 0.5 + lift])
        normals.append([norm(above + across * 0.5), above, norm(above - across * 0.5)])
        u0, u1 = (column + 0.01) / 8, (column + 0.99) / 8
        uvs.append([(u0, t * length * 0.6), ((u0 + u1) / 2, t * length * 0.6), (u1, t * length * 0.6)])
        colours.append([(0.0, wind * t, 0.0, ao * (0.55 + 0.45 * min(t * 2, 1)))] * 3)
    p.b.grid(rows, normals, uvs, colours, material="solid", uv2=(phase, p.b.bend))
    if spine and p.lod == 0:
        p.tube([point - direction * 0.02, point + direction * 0.07], 0.008, 0.001, 3, ACACIA, 1.0, cap=False)


def aloe(p):
    for i in range(24):
        angle = i * 2.39996
        age = i / 24
        heading = v(math.cos(angle), 0, math.sin(angle))
        blade(p, v(0, 0.06 + 0.2 * age, 0) + heading * 0.05, heading, p.u(0.45, 0.68) * (1.05 - 0.3 * age),
              p.u(0.13, 0.17), lerp(0.25, 1.25, age), lerp(0.2, -0.5, age), SUCCULENT, fold=0.7,
              phase=i, ao=0.7 + 0.3 * age)
    for s in range(2):
        stalk = bent(v(0, 0.2, 0), norm(UP + p.around() * 0.25), p.u(0.85, 1.15), UP, 5, 0.05, p.r)
        p.tube(stalk, 0.014, 0.007, 4, SHRUB_BARK, 1.3, (0.0, 0.7), s)
        heads = [(stalk[-1], UP)]
        for k in range(2):
            origin = path_at(stalk, p.u(0.6, 0.8))[0]
            branch = bent(origin, norm(p.around() + UP * 0.8), p.u(0.22, 0.34), UP, 3)
            p.tube(branch, 0.008, 0.005, 3, SHRUB_BARK, 1.3, (0.4, 0.9), s + k)
            heads.append((branch[-1], UP))
        for point, up in heads:
            for n in range(3):
                across = rotate(v(1, 0, 0), UP, n * math.pi / 3)
                p.b.card(point - up * 0.08, up, across, 0.36, 0.22, C_FLOWER, norm(UP + p.around()),
                         wind=(0.0, 0.8, 0.2), phase=s, ao=1.0)


def sisal(p, pole):
    for i in range(52):
        angle = i * 2.39996
        age = i / 52
        heading = v(math.cos(angle), 0, math.sin(angle))
        blade(p, v(0, 0.12 + 0.35 * age, 0) + heading * 0.08, heading, p.u(0.95, 1.3) * (1.0 - 0.25 * age),
              p.u(0.1, 0.13), lerp(0.2, 1.4, age ** 0.8), lerp(0.12, -0.05, age), SUCCULENT,
              segments=4, fold=0.5, phase=i, ao=0.65 + 0.35 * age, spine=True, wind=0.08)
    p.tube([v(0, -0.05, 0), v(0, 0.45, 0)], 0.17, 0.11, 7, FIBRE, 1.0)
    if not pole:
        return
    top = 5.6
    stalk = bezier(v(0, 0.3, 0), v(0.03, 2, 0), v(0.12, 4, 0.05), v(0.1, top, 0.05), 10)
    p.tube(stalk, 0.075, 0.03, 6, FIBRE, top)
    for k in range(16):
        t = 0.55 + 0.43 * k / 16
        origin = path_at(stalk, t)[0]
        out = rotate(v(1, 0, 0), UP, k * 2.39996)
        reach = lerp(1.0, 0.3, (t - 0.55) / 0.45)
        branch = bent(origin, norm(out + UP * 0.25), reach, UP, 3)
        p.tube(branch, 0.018, 0.008, 3, FIBRE, top, (0.2, 0.6), k, cap=False)
        for n in range(3):
            across = rotate(out, UP, n * math.pi / 3 + 0.4)
            p.leaf(branch[-1] - v(0, 0.18, 0), UP, across, 0.42, 0.42, C_BLOOMS, norm(out + UP),
                   wind=(trunk_weight(origin[1], top), 0.6, 0.5), phase=k)
    p.flush_cards(keep=2, grow=1.3)


def pad_disc(p, base, up, face, length, width, column, phase, ao):
    """A flat oval cactus pad with a little thickness."""
    around, rows_n = (10, 5) if p.lod == 0 else (6, 4)
    across = norm(np.cross(up, face))
    face = norm(np.cross(across, up))
    rows, normals, uvs, colours = [], [], [], []
    for i in range(rows_n + 1):
        t = i / rows_n
        half = width * 0.5 * math.sin(math.pi * (0.04 + 0.92 * t)) ** 0.7
        thick = 0.045 * math.sin(math.pi * (0.06 + 0.88 * t))
        centre = base + up * length * t
        row, ns, ts, cs = [], [], [], []
        for k in range(around + 1):
            a = 2 * math.pi * k / around
            row.append(centre + across * math.cos(a) * half + face * math.sin(a) * thick)
            ns.append(norm(across * math.cos(a) / max(half, 0.01) * 0.04 + face * math.sin(a) + up * (t - 0.5) * 0.6))
            ts.append(((column + 0.01 + 0.98 * abs(2 * k / around - 1)) / 8, t * length))
            cs.append((0.0, 0.03, 0.0, ao * (0.75 + 0.25 * t)))
        rows.append(row)
        normals.append(ns)
        uvs.append(ts)
        colours.append(cs)
    p.b.grid(rows, normals, uvs, colours, material="solid", uv2=(phase, p.b.bend))


def prickly_pear(p):
    def grow(base, up, face, size, depth, phase):
        pad_disc(p, base, up, face, size, size * 0.72, CACTUS, phase, 0.6 + 0.13 * depth)
        tip = base + up * size * 0.94
        if depth >= 2:
            if p.r.random() < 0.7:
                p.b.card(tip - up * 0.03, up, norm(np.cross(up, face)), 0.14, 0.14, C_BLOOMS, up, phase=phase)
                p.b.card(tip - up * 0.03, up, face, 0.14, 0.14, C_BLOOMS, up, phase=phase)
            return
        for n in range(2 if depth < 1 or p.r.random() < 0.75 else 1):
            new_up = norm(up + p.around() * p.u(0.45, 0.95) + UP * 0.35)
            new_face = rotate(face, new_up, p.u(-1.2, 1.2))
            grow(base + up * size * p.u(0.72, 0.92), new_up, new_face, size * p.u(0.76, 0.92), depth + 1,
                 phase + n + 1)

    for s in range(4):
        angle = s * 1.57 + p.u(-0.4, 0.4)
        out = v(math.cos(angle), 0, math.sin(angle))
        grow(out * 0.22 + v(0, -0.06, 0), norm(UP + out * p.u(0.15, 0.6)), rotate(out, UP, p.u(-0.8, 0.8)),
             p.u(0.4, 0.52), 0, s * 3)


def flat_card(p, centre, angle, size, cell, ao=1.0):
    """A square lying on the ground: litter and stubble seen from above."""
    along = v(math.cos(angle), 0, math.sin(angle))
    across = v(-along[2], 0, along[0])
    p.b.card(centre - along * size * 0.5, along, across, size, size, cell, UP, ao=ao, material="grass")


def grass(p, cells, height, spread, cards, lean, litter):
    """An untidy tuft: a few uneven sub-clumps of blade cards at different heights and leans,
    some broken over or lying flat, on a mat of its own dead stems."""
    clumps = [v(0, 0, 0)] + [p.around() * spread * p.u(0.7, 1.5) for _ in range(2)]
    keep = cards if p.lod == 0 else max(4, int(cards * 0.45))
    favoured = p.around()
    for i in range(cards):
        out = norm(p.around() + favoured * 0.35)
        root = clumps[i % len(clumps)] + p.around() * spread * p.u(0.0, 0.5)
        flattened = i % 6 == 5
        cell = cells[p.r.randrange(len(cells))]
        if flattened:
            axis = norm(out + UP * p.u(0.12, 0.4))
            tall = height * p.u(0.55, 0.85)
            width = height * p.u(0.4, 0.55)
            droop = 0.15
        else:
            tall = height * p.u(0.55, 1.18) * (1.0 if i % len(clumps) == 0 else 0.82)
            axis = norm(UP + out * p.u(0.05, 1.0) * lean)
            width = height * p.u(0.5, 0.75)
            droop = p.u(0.0, 0.4) * lean
        across = norm(np.cross(axis, rotate(out, UP, p.u(-1.2, 1.2))))
        if i >= keep:
            continue
        if p.lod == 1:
            width *= 1.45
        p.b.card(root + v(0, -0.035, 0), axis, across, tall, width, cell, norm(UP + out * 0.35),
                 wind=(0.0, min(tall, 1.0), 0.25), phase=i * 0.9, ao=p.u(0.82, 1.0),
                 segments=2 if p.lod == 0 else 1, droop=droop, material="grass")
    turn = p.u(0, 6.28)
    if p.lod == 0 and litter > 0.0:
        flat_card(p, v(0, 0.012, 0), turn, litter, C_LITTER, 0.85)


def ground_cover(p, size, twigs):
    """The low layer between tufts: litter lying on the soil, stubble and a few dry twigs."""
    cell = C_TWIGS if twigs else C_LITTER
    if p.lod == 2:
        flat_card(p, v(0, 0.02, 0), p.u(0, 6.28), size * 1.35, cell)
        return
    for i in range(4):
        angle = i * 1.6 + p.u(-0.5, 0.5)
        offset = v(math.cos(angle), 0, math.sin(angle)) * size * p.u(0.25, 0.55)
        turn, scale = p.u(0, 6.28), size * p.u(0.65, 1.05)
        if p.lod == 0 or i < 2:
            flat_card(p, offset + v(0, 0.012 + 0.006 * i, 0), turn, scale * (1.0 if p.lod == 0 else 1.2),
                      cell, p.u(0.85, 1.0))
    for i in range(12 if not twigs else 6):
        root = p.around() * size * p.u(0.05, 0.8)
        out = p.around()
        tall = p.u(0.09, 0.21)
        if p.lod == 0 or i < 3:
            p.b.card(root + v(0, -0.015, 0), norm(UP + out * p.u(0.2, 0.9)), side_of(out), tall,
                     tall * p.u(1.3, 1.9), C_STRAW if i % 3 == 0 else C_SHORT, UP, wind=(0.0, 0.15, 0.2), phase=i, material="grass")
    if not twigs:
        return
    for k in range(3):
        start = p.around() * size * p.u(0.0, 0.45) + v(0, 0.025, 0)
        heading = p.around()
        twig = [start, start + heading * 0.18 + v(0, 0.02, 0), start + norm(heading + p.around() * 0.6) * 0.38]
        if p.lod == 0:
            p.tube(twig, 0.007, 0.002, 3, SHRUB_BARK, 1.0, cap=False)


def fallen_branch(p):
    def limb(start, direction, length, radius, depth):
        path = bent(start, direction, length, norm(v(direction[0], 0.0, direction[2])), 6, 0.3, p.r)
        for q in path:
            q[1] = max(q[1], radius * 0.4)
        p.tube(path, radius, radius * 0.45, 6, DEAD, 1.0, v_scale=0.6)
        if depth < 2:
            for _ in range(3 - depth):
                origin, d = path_at(path, p.u(0.2, 0.9))
                side = norm(rotate(d, UP, p.u(0.6, 1.3) * p.r.choice((-1, 1))) + UP * p.u(0.0, 0.5))
                limb(origin, side, length * p.u(0.3, 0.5), radius * 0.5, depth + 1)

    limb(v(-1.4, 0.09, 0), v(1, 0.02, 0.1), 2.8, 0.11, 0)


def dead_tree(p):
    height = 6.0

    def limb(start, direction, length, radius, depth, phase):
        path = bent(start, direction, length, norm(direction + UP * 0.5), 6, 0.26, p.r)
        p.tube(path, radius, radius * 0.42, 7 if depth == 0 else 5, DEAD, height, (0.0, 0.1 * depth), phase,
               repeats=2 if depth == 0 else 1, swell=1.5 if depth == 0 else 1.0)
        if depth < 3:
            for n in range(4 if depth == 0 else 3):
                origin, d = path_at(path, p.u(0.4, 0.98))
                side = norm(rotate(d, p.around(), p.u(0.6, 1.2)) + UP * 0.25)
                limb(origin, side, length * p.u(0.45, 0.68), radius * 0.45, depth + 1, phase + n)

    limb(v(0, -0.15, 0), v(0.06, 1, 0.0), height * 0.62, 0.24, 0, 0)


def crown_core(p, centre, rx, ry, sides=7):
    """A dark leafy heart so that a crown has shade inside it and no sky showing through."""
    u0, u1 = 0.76, 0.99  # cell 15 of the leaf atlas
    v0, v1 = (3 + 0.04) / LEAF_ROWS, (3 + 0.96) / LEAF_ROWS
    if p.lod == 1:
        sides = 5
    rows, normals, uvs, colours = [], [], [], []
    rings = (-0.8, 0.0, 0.7, 1.0)
    for i, level in enumerate(rings):
        width = math.sqrt(max(1.0 - level * level, 0.02)) * 0.86
        row, ns, ts, cs = [], [], [], []
        for k in range(sides + 1):
            a = 2 * math.pi * k / sides
            wobble = 0.8 + 0.4 * ((k * 5 + i * 3) % 7) / 6.0 if k < sides else 0.8 + 0.4 * ((i * 3) % 7) / 6.0
            q = centre + v(math.cos(a) * rx * width * wobble, ry * level * 0.86, math.sin(a) * rx * width * wobble)
            row.append(q)
            ns.append(norm(q - centre + UP * 0.3))
            ts.append((lerp(u0, u1, k / sides), lerp(v1, v0, i / (len(rings) - 1))))
            cs.append((0.0, 0.1, 0.0, 0.3 + 0.12 * i))
        rows.append(row)
        normals.append(ns)
        uvs.append(ts)
        colours.append(cs)
    p.b.grid(rows, normals, uvs, colours, uv2=(0.0, p.b.bend))


def clump(p, centre, radius, sprays, size, cell, crown, height, phase, hang=0.0):
    """Leafy branch ends reaching out of one mass, each to its own length, so that the outline
    stays broken and there are gaps into the dark between them."""
    sprays = int(sprays * 1.05 + 0.5)
    size *= 1.0
    for n in range(sprays):
        y = 1.0 - 1.75 * (n + 0.5) / sprays
        ring = math.sqrt(max(1.0 - y * y, 0.0))
        angle = n * 2.39996 + phase
        out = v(math.cos(angle) * ring, y, math.sin(angle) * ring)
        s = size * p.u(0.75, 1.2)
        tip = centre + out * radius * (p.u(1.05, 1.22) if n % 6 == 0 else p.u(0.68, 1.04))
        tip[1] = max(tip[1], 0.2)
        along = norm(out + UP * (0.45 - 1.6 * hang) + p.around() * p.u(0.1, 0.7))
        base = tip - along * s
        base[1] = max(base[1], 0.04)
        along = norm(tip - base)
        # Every card is turned its own way; the shader hides those seen edge-on.
        face = UP * 0.55 + p.around() * p.u(0.2, 1.1) + out * 0.35
        face = norm(face - along * np.dot(face, along))
        across = norm(np.cross(along, face))
        lit = min(max(tip[1] / height, 0.0), 1.0)
        normal = norm(out * 0.9 + norm(tip - crown) * 0.6 + UP * 0.35)
        p.leaf(base, along, across, s, s * p.u(0.82, 1.0), cell, normal,
               wind=(trunk_weight(tip[1], height), 0.7, 1.0), phase=phase + n * 0.6,
               ao=min(1.0, 0.36 + 0.44 * lit + 0.28 * max(out[1], 0.0) + p.u(-0.05, 0.06)), material="leafy")
        if p.lod == 0 and n % 11 == 0:
            p.tube([centre - UP * radius * 0.2, lerp(base, tip, 0.45)],
                   0.022, 0.006, 3, SHRUB_BARK, height, (0.0, 0.5), phase, cap=False)


def bush(p, cell, height, radius, clumps, sprays, size, upright):
    """An evergreen bush: uneven masses of leaf on their own limbs, reaching to the ground."""
    crown = v(0, height * 0.45, 0)
    turn = p.u(0, 6.28)
    if p.lod == 1:  # close up, one looks into the limbs instead
        crown_core(p, v(0, height * 0.34, 0), radius * 0.36, height * 0.24)
    for i in range(clumps):
        x, z = sunflower(clumps - 1, i, turn) if i else (0.0, 0.0)
        ring = math.hypot(x, z)
        lump = radius * p.u(0.28, 0.56)
        top = height - lump * 0.9
        y = top - height * (0.55 - upright * 0.3) * ring * ring - p.u(0.0, 0.42) * height * (i > 0)
        push = (radius - lump * 0.6) * p.u(0.8, 1.2)
        centre = v(x * push, max(y, lump * 0.55), z * push)
        clump(p, centre, lump, sprays, size, cell, crown, height, i * 1.9)
        root = v(x * 0.12, -0.1, z * 0.12)
        p.tube(bezier(root, lerp(root, centre, 0.2) + v(0, height * 0.2, 0), lerp(root, centre, 0.7), centre, 2),
               0.016 * height, 0.008, 3, SHRUB_BARK, height, (0.0, 0.4), i, cap=False)
    p.flush_cards(keep=5, grow=2.05)


def broadleaf(p, height, radius, clumps, cell):
    """A forest-edge tree with a full, rounded, slightly uneven crown."""
    fork = v(p.u(-0.3, 0.3), height * p.u(0.26, 0.34), p.u(-0.3, 0.3))
    trunk = bezier(v(0, -0.15, 0), v(0, height * 0.1, 0), lerp(v(0, 0, 0), fork, 0.7), fork, 6)
    p.tube(trunk, 0.032 * height, 0.024 * height, 7, SHRUB_BARK, height, repeats=2, swell=1.5, cap=False)
    crown = v(0, height * 0.66, 0)
    turn = p.u(0, 6.28)
    for i in range(clumps):
        y = 1.0 - 1.6 * (i + 0.5) / clumps
        ring = math.sqrt(max(1.0 - y * y, 0.0))
        angle = i * 2.39996 + turn
        lump = radius * p.u(0.32, 0.47)
        centre = crown + v(math.cos(angle) * ring * (radius - lump * 0.5), y * (height * 0.33 - lump * 0.4),
                           math.sin(angle) * ring * (radius - lump * 0.5)) * p.u(0.8, 1.15)
        clump(p, centre, lump * p.u(0.85, 1.15), 40, 0.8, cell, crown, height, i * 1.3)
        if i % 2 == 0:
            limb = bezier(fork, lerp(fork, centre, 0.25) + v(0, height * 0.08, 0), lerp(fork, centre, 0.7), centre, 4)
            p.tube(limb, 0.015 * height, 0.008, 4, SHRUB_BARK, height, (0.0, 0.4), i, cap=False)
    p.flush_cards(keep=3, grow=1.65)


def lone_tree(p, height):
    """The tall survivor on the skyline: a long bare bole and a thin, ragged, one-sided crown."""
    top = v(p.u(0.3, 0.7), height * 0.82, p.u(-0.4, 0.4))
    trunk = bezier(v(0, -0.2, 0), v(-0.25, height * 0.3, 0.1), v(0.1, height * 0.55, -0.1), top, 9)
    p.tube(trunk, 0.028 * height, 0.008 * height, 8, SHRUB_BARK, height, repeats=2, swell=1.5)
    crown = v(top[0], height * 0.84, top[2])
    for i, (dx, dy, dz, lump) in enumerate(((0.0, 1.0, 0.0, 1.1), (1.9, 0.2, 0.3, 0.95), (-1.6, -0.2, -0.4, 0.8),
                                            (0.5, -0.9, 1.3, 0.7), (-0.7, 0.9, 0.9, 0.65), (2.6, -0.8, -0.6, 0.55),
                                            (-2.4, -2.0, 0.5, 0.45))):
        centre = crown + v(dx, dy, dz)
        clump(p, centre, lump * 1.15, int(24 * lump) + 6, 0.7, C_WILD_OLIVE, crown, height, i * 2.1)
        origin = path_at(trunk, min(0.72 + 0.045 * i, 0.99))[0]
        limb = bezier(origin, lerp(origin, centre, 0.3) + v(0, 0.3, 0), lerp(origin, centre, 0.75), centre, 4)
        p.tube(limb, 0.09, 0.012, 4, SHRUB_BARK, height, (0.0, 0.4), i, cap=False)
    p.flush_cards(keep=3, grow=1.65)


def climber(p, height, radius):
    """A tangled mound of creeper that drapes over whatever stands beside it."""
    crown = v(0, height * 0.25, 0)
    crown_core(p, v(0, height * 0.2, 0), radius * 0.5, height * 0.4)
    turn = p.u(0, 6.28)
    for i in range(10):
        x, z = sunflower(10, i, turn)
        ring = math.hypot(x, z)
        lump = radius * p.u(0.24, 0.38)
        centre = v(x * radius * 0.8, max(height * (0.85 - 0.65 * ring * ring) * p.u(0.6, 1.1) - lump * 0.4, 0.15),
                   z * radius * 0.8)
        clump(p, centre, lump, 17, 0.62, C_CLIMBER, crown, height, i * 1.7, hang=0.85 * ring)
    # Loose trailing shoots that reach out of the mound.
    for i in range(14):
        out = p.around()
        base = out * radius * p.u(0.4, 0.8) + v(0, height * p.u(0.35, 0.8), 0)
        along = norm(out + UP * p.u(-0.5, 0.4))
        p.leaf(base, along, side_of(along), 0.75, 0.45, C_CLIMBER, norm(out + UP), wind=(0.0, 0.9, 1.0),
               phase=i, ao=0.85, segments=2, droop=0.6)
    p.flush_cards(keep=3, grow=1.65)


# ------------------------------------------------------------------ highlands

def tea(p, height):
    """One 2.4 m length of a plucked row: flat table top, dense sides."""
    length, width = 2.4, 1.2
    core_box(p, length - 0.04, height - 0.14, width - 0.3, 0.04)
    p.tube([v(-0.6, -0.05, 0), v(-0.6, 0.45, 0)], 0.035, 0.02, 4, SHRUB_BARK, 1.0)
    p.tube([v(0.6, -0.05, 0), v(0.6, 0.45, 0)], 0.035, 0.02, 4, SHRUB_BARK, 1.0)
    for layer in (0, 1):
        for ix in range(17):
            for iz in range(8):
                x = -length / 2 + (ix + 0.5) * length / 17 + p.u(-0.07, 0.07)
                z = -width / 2 + (iz + 0.5) * width / 8 + p.u(-0.07, 0.07)
                edge = abs(z) / (width / 2)
                y = height - 0.09 - 0.1 * edge ** 4 + p.u(-0.025, 0.02) - 0.07 * layer
                along = norm(p.around() + UP * p.u(0.05, 0.45))
                size = p.u(0.24, 0.32)
                p.leaf(v(x, y, z) - along * size * 0.45, along, rotate(side_of(along), along, p.u(-0.4, 0.4)),
                       size, size, C_TEA, norm(v(x * 0.05, 1.0, z * 0.5)),
                       wind=(0.0, 0.12, 0.6), phase=ix + iz * 0.4, ao=1.0 - 0.3 * layer)
    for sign in (-1, 1):
        for ix in range(17):
            for iy in range(6):
                x = -length / 2 + (ix + 0.5) * length / 17 + p.u(-0.06, 0.06)
                y = 0.06 + iy * (height - 0.3) / 5 + p.u(-0.05, 0.05)
                z = sign * (width / 2 - 0.13 + 0.05 * iy / 5)
                along = norm(v(p.u(-0.6, 0.6), 0.8, sign * p.u(0.2, 0.8)))
                p.leaf(v(x, y, z), along, rotate(side_of(along), along, p.u(-0.5, 0.5)), 0.27, 0.27, C_TEA,
                       norm(v(0, 0.55, sign)), wind=(0.0, 0.08, 0.5), phase=ix + iy,
                       ao=0.35 + 0.55 * y / height)
    p.flush_cards(keep=3, grow=1.6)


def core_box(p, length, height, width, bottom):
    """The opaque leafy inside of a clipped bush."""
    x, z = length / 2, width / 2
    faces = [((-x, -z), (x, -z), v(0, 0.4, -1)), ((x, z), (-x, z), v(0, 0.4, 1)),
             ((x, -z), (x, z), v(1, 0.4, 0)), ((-x, z), (-x, -z), v(-1, 0.4, 0))]
    u0, u1 = 0.76, 0.99  # cell 15 of the leaf atlas
    v0, v1 = (3 + 0.04) / LEAF_ROWS, (3 + 0.96) / LEAF_ROWS
    for a, b, n in faces:
        rows = [[v(a[0], bottom, a[1]), v(b[0], bottom, b[1])], [v(a[0], height, a[1]), v(b[0], height, b[1])]]
        p.b.grid(rows, [[norm(n)] * 2] * 2, [[(u0, v1), (u1, v1)], [(u0, v0), (u1, v0)]],
                 [[(0, 0, 0, 0.45)] * 2, [(0, 0, 0, 0.85)] * 2])
    rows = [[v(-x, height, -z), v(x, height, -z)], [v(-x, height, z), v(x, height, z)]]
    p.b.grid(rows, [[UP] * 2] * 2, [[(u0, v0), (u1, v0)], [(u0, v1), (u1, v1)]], [[(0, 0, 0, 0.9)] * 2] * 2)


def hedge(p):
    length, width, height = 2.5, 1.0, 1.5
    core_box(p, length - 0.02, height - 0.16, width - 0.28, 0.0)
    for i in range(520):
        face = i % 5
        x = p.u(-length / 2, length / 2)
        y = p.u(0.05, height - 0.2)
        if face < 2:
            sign = 1 if face == 0 else -1
            base, n = v(x, y - 0.1, sign * (width / 2 - 0.14)), v(0, 0.35, sign)
        elif face < 4:
            base, n = v(x, height - 0.22, p.u(-width / 2, width / 2) * 0.8), UP
        else:
            sign = p.r.choice((-1, 1))
            base, n = v(sign * (length / 2 - 0.05), y - 0.1, p.u(-width / 2, width / 2) * 0.7), v(sign, 0.3, 0)
        along = norm(norm(n) * p.u(0.1, 0.7) + UP * 0.7 + p.around() * 0.5)
        size = p.u(0.26, 0.38)
        p.leaf(base, along, rotate(side_of(along), along, p.u(-1.4, 1.4)), size, size, C_HEDGE, norm(n + UP * 0.2),
               wind=(0.0, 0.1, 0.5), phase=i, ao=0.5 + 0.5 * min(base[1] / height, 1.0))
    p.flush_cards(keep=3, grow=1.6)


def maize(p, height, ripe):
    """Two rows of maize, 2.4 m long: stalks in line, each with arching blades to both sides."""
    for row in (-0.4, 0.4):
        for n in range(7):
            tall = height * p.u(0.86, 1.1)
            foot = v(-1.2 + (n + 0.5) * 2.4 / 7 + p.u(-0.07, 0.07), -0.05, row + p.u(-0.05, 0.05))
            stalk = bent(foot, norm(UP + p.around() * 0.06), tall, UP, 4, 0.01, p.r)
            phase = n * 1.7 + row
            p.tube(stalk, 0.016, 0.007, 3, SUCCULENT, height, (0.0, 0.5), phase)
            # The blades stand in one plane, by turns to either side, most of them across the row.
            plane = rotate(v(0, 0, 1), UP, p.u(-0.9, 0.9))
            blades = 8
            for k in range(blades):
                t = 0.14 + 0.78 * k / (blades - 1)
                heading = plane * (1 if k % 2 else -1)
                long = tall * (0.42 - 0.35 * (t - 0.55) ** 2) * p.u(0.9, 1.1)
                p.leaf(path_at(stalk, t)[0], norm(heading * 0.62 + UP), norm(np.cross(heading, UP)), long, long * 0.56, C_NAPIER,
                       norm(UP + heading * 0.35), wind=(0.0, 0.8, 0.7), phase=phase + k, ao=0.45 + 0.55 * t, segments=3,
                       droop=p.u(1.1, 1.9))
            if ripe:
                for turn in (0.0, 1.57):  # the tassel
                    p.b.card(stalk[-1] - v(0, 0.06, 0), UP, rotate(v(1, 0, 0), UP, turn + n), 0.3, 0.13, C_GREY, UP,
                             wind=(0.0, 0.6, 0.6), phase=phase)
                if n % 2 == 0 and p.lod == 0:  # a cob in its husk
                    at = path_at(stalk, 0.5)[0]
                    p.tube([at, at + plane * 0.05 + v(0, 0.12, 0), at + plane * 0.075 + v(0, 0.24, 0)], 0.028, 0.012, 4,
                           SUCCULENT, height, (0.0, 0.3), phase)
    p.flush_cards(keep=2, grow=1.35)


def beans(p):
    """Two low, leafy rows, 2.4 m long, of beans or potatoes, with earth between them."""
    for row in (-0.4, 0.4):
        for n in range(8):
            x = -1.2 + (n + 0.5) * 2.4 / 8 + p.u(-0.04, 0.04)
            for k in range(9):
                out = rotate(v(1, 0, 0), UP, k * 2.39996 + n)
                size = p.u(0.26, 0.36)
                base = v(x, p.u(0.0, 0.1), row) + out * p.u(0.0, 0.07)
                along = norm(out * p.u(0.35, 1.3) + UP)
                p.leaf(base, along, rotate(side_of(along), along, p.u(-0.5, 0.5)), size, size, C_CLIMBER,
                       norm(UP + out * 0.6), wind=(0.0, 0.4, 0.8), phase=n + k, ao=1.0)
    p.flush_cards(keep=3, grow=1.6)


def wheat(p, height):
    """Ripe wheat as it stands in a great field: a close carpet, 2.4 m long and 1.6 m deep, all of one height."""
    for row in range(4):
        for n in range(8):
            foot = v(-1.2 + (n + 0.5) * 0.3 + p.u(-0.06, 0.06), -0.04, -0.6 + row * 0.4 + p.u(-0.07, 0.07))
            lean = p.around() * 0.1
            tall, across, cell = height * p.u(0.92, 1.06), rotate(v(1, 0, 0), UP, p.u(-0.8, 0.8)), C_OAT_PALE if (n + row) % 3 else C_STRAW
            if p.lod == 1 and (n + row) % 2:
                continue
            p.b.card(foot, norm(UP + lean), across, tall, 0.62 if p.lod == 0 else 0.95, cell, norm(UP + lean * 2.0),
                     wind=(0.0, 0.7, 0.3), phase=n * 0.5 + row, ao=p.u(0.86, 1.0), segments=2 if p.lod == 0 else 1,
                     droop=p.u(0.0, 0.15), material="grass")


def cypress(p, height):
    """Mexican cypress: a straight stem and a narrow, closed cone of dark, feathery, upswept sprays."""
    def wide(t):
        return height * 0.19 * (1.02 - t) ** 0.8 * min(1.0, 0.45 + t * 3.0)

    trunk = bent(v(0, -0.2, 0), UP, height * 0.97, UP, 8, 0.02, p.r)
    p.tube(trunk, 0.016 * height, 0.02, 8, SHRUB_BARK, height, swell=1.3, repeats=2)
    for t in (0.2, 0.38, 0.56, 0.74):  # dark within
        crown_core(p, v(0, height * t, 0), wide(t + 0.05) * 0.55, height * 0.13)
    count = 620
    for k in range(count):
        t = 0.07 + 0.92 * (1.0 - math.sqrt(1.0 - (k + 0.5) / count))
        out = rotate(v(1, 0, 0), UP, k * 2.39996 + p.u(-0.3, 0.3))
        # Boughs stand out unevenly, so that the outline is ragged and there is shade between them.
        bough = 0.86 + 0.16 * math.sin(k * 2.39996 * 3.0 + t * 40.0)
        depth = p.u(0.62, 1.0)
        size = (1.15 - 0.6 * t) * p.u(0.8, 1.15)
        along = norm(out * p.u(0.55, 1.1) + UP * 0.85)
        base = v(0, height * t - size * 0.3, 0) + out * max(wide(t) * bough * depth - size * 0.35, 0.03)
        p.leaf(base, along, rotate(side_of(along), along, p.u(-0.9, 0.9)), size, size * 0.8, C_GREVILLEA, norm(out + UP * 0.45),
               wind=(trunk_weight(height * t, height), 0.35, 0.5), phase=k * 0.05, ao=(0.35 + 0.65 * (depth - 0.62) / 0.38))
    p.flush_cards(keep=3, grow=1.7)


def coffee(p, height):
    """A coffee bush: a few stems, and tier over tier of level branches that bend down under glossy leaves."""
    for s in range(3):
        lean = rotate(v(1, 0, 0), UP, s * 2.1 + 0.4)
        stem = bent(lean * 0.06 + v(0, -0.05, 0), norm(UP + lean * 0.16), height * p.u(0.86, 0.97), UP, 5, 0.02, p.r)
        p.tube(stem, 0.028, 0.009, 4, SHRUB_BARK, height)
        for k in range(17):
            t = 0.16 + 0.82 * k / 16
            origin = path_at(stem, min(t, 0.999))[0]
            out = norm(rotate(lean, UP, k * 2.39996 * 0.5 + p.u(-0.4, 0.4)) + lean * 0.35)
            reach = height * (0.46 * (1.06 - t) ** 0.6 * min(1.0, 0.6 + t)) * p.u(0.8, 1.1)
            branch = bent(origin, norm(out + UP * 0.35), reach, norm(out - UP * 0.5), 4)
            if k % 2 == 0:
                p.tube(branch, 0.01, 0.004, 3, SHRUB_BARK, height, (0.0, 0.4), k, cap=False)
            for n in range(4):
                at, _ = path_at(branch, min(0.3 + 0.23 * n, 0.999))[:2]
                along = norm(out * 0.9 + UP * p.u(-0.15, 0.5) + side_of(out) * (0.7 if n % 2 else -0.7))
                size = p.u(0.4, 0.54)
                p.leaf(at - along * size * 0.15, along, rotate(side_of(along), along, p.u(-0.5, 0.5)), size, size, C_BROADLEAF,
                       norm(UP + out * 0.7), wind=(0.0, 0.3, 0.6), phase=k + n, ao=0.42 + 0.33 * t + 0.08 * n)
    p.flush_cards(keep=3, grow=1.65)


def cypress_hedge(p):
    """2.5 m of the clipped cypress that stands round a homestead: dense, feathery, a little uneven on top."""
    length, width, height = 2.5, 1.0, 1.9
    core_box(p, length - 0.02, height - 0.2, width - 0.3, 0.0)
    for i in range(560):
        face = i % 7
        x = p.u(-length / 2, length / 2)
        y = p.u(0.0, height - 0.3)
        if face == 6:  # the ends, seen where a hedge stops
            sign = p.r.choice((-1, 1))
            base, n = v(sign * (length / 2 - 0.08), y, p.u(-width / 2, width / 2) * 0.75), v(sign, 0.3, 0)
        elif face < 4:
            sign = 1 if face % 2 else -1
            base, n = v(x, y, sign * (width / 2 - 0.12)), v(0, 0.3, sign)
        else:
            base, n = v(x, height - 0.28 + p.u(-0.05, 0.06), p.u(-width / 2, width / 2) * 0.75), UP
        along = norm(norm(n) * p.u(0.25, 0.7) + UP * 0.8 + p.around() * 0.3)
        size = p.u(0.3, 0.42)
        p.leaf(base, along, rotate(side_of(along), along, p.u(-1.2, 1.2)), size, size, C_GREVILLEA, norm(n + UP * 0.2),
               wind=(0.0, 0.1, 0.5), phase=i, ao=0.45 + 0.55 * min(base[1] / height, 1.0))
    p.flush_cards(keep=3, grow=1.6)


def eucalyptus(p, height):
    """A tall pale bole, and limbs that climb steeply and carry their leaves in hanging tufts, with sky between them."""
    base = v(0, -0.2, 0)
    top = v(p.u(-0.6, 0.6), height * 0.93, p.u(-0.6, 0.6))
    trunk = bezier(base, lerp(base, top, 0.33) + v(p.u(-0.5, 0.5), 0, p.u(-0.5, 0.5)),
                   lerp(base, top, 0.66) + v(p.u(-0.5, 0.5), 0, p.u(-0.5, 0.5)), top, 14)
    r0 = 0.0155 * height
    p.tube(trunk, r0, 0.035, 10, EUCALYPT, height, swell=1.35, repeats=2, v_scale=0.3)
    crown = v(0, height * 0.7, 0)
    limbs = 10
    for k in range(limbs):
        t = 0.42 + 0.5 * (k + p.u(-0.25, 0.25)) / (limbs - 1)
        origin = path_at(trunk, t)[0]
        out = rotate(v(1, 0, 0), UP, k * 2.39996 + p.u(-0.4, 0.4))
        reach = height * (0.27 - 0.16 * (t - 0.42) / 0.5) * p.u(0.75, 1.2)
        limb = bent(origin, norm(out + UP * p.u(0.5, 1.0)), reach, norm(out * 0.45 + UP), 6, 0.1, p.r)
        phase = k * 0.8
        p.tube(limb, r0 * 0.42 * (1.25 - t), 0.02, 5, EUCALYPT, height, (0.0, 0.6), phase)
        for n, along in enumerate((0.55, 0.8, 1.0)):
            lump = height * p.u(0.043, 0.062) * (0.8 if n == 0 else 1.0)
            aside = norm(rotate(out, UP, p.u(1.0, 1.8) * (-1) ** (n + k)))
            centre = path_at(limb, min(along, 0.999))[0] + aside * lump * (0.9 if n < 2 else 0.1) + UP * lump * 0.2
            clump(p, centre, lump, 17, 1.05, C_EUCALYPT, crown, height, phase + n * 1.7, hang=0.85)
    clump(p, top + UP * height * 0.02, height * 0.05, 20, 1.0, C_EUCALYPT, crown, height, 3.0, hang=0.6)
    p.flush_cards(keep=3, grow=1.65)


def grevillea(p, height=12.0):
    """Silky oak: a straight stem, and side branches in uneven storeys, the lower ones longer."""
    trunk = bent(v(0, -0.2, 0), UP, height * 0.94, UP, 10, 0.05, p.r)
    p.tube(trunk, 0.21, 0.03, 9, SHRUB_BARK, height, swell=1.3, repeats=2)
    crown = v(0, height * 0.58, 0)
    count = 21
    for k in range(count):
        t = 0.23 + 0.74 * k / (count - 1)
        origin = path_at(trunk, min(t, 0.999))[0]
        out = rotate(v(1, 0, 0), UP, k * 2.39996 + p.u(-0.5, 0.5))
        reach = height * 0.24 * (1.08 - t) ** 0.8 * p.u(0.65, 1.25) + 0.25
        branch = bent(origin, norm(out + UP * 0.45), reach, norm(out * 0.6 + UP), 5, 0.1, p.r)
        phase = k * 0.7
        p.tube(branch, 0.065 * (1.15 - t), 0.01, 4, SHRUB_BARK, height, (0.0, 0.7), phase)
        lump = (0.95 - 0.45 * t) * p.u(0.8, 1.15)
        clump(p, branch[-1], lump, 22, 0.85, C_GREVILLEA, crown, height, phase)
        if t < 0.72:
            aside = norm(np.cross(out, UP)) * (1 if k % 2 else -1)
            clump(p, path_at(branch, 0.55)[0] + aside * lump * 0.7, lump * 0.7, 12, 0.8, C_GREVILLEA, crown, height, phase + 2.0)
    clump(p, trunk[-1], 0.5, 14, 0.8, C_GREVILLEA, crown, height, 1.0)
    p.flush_cards(keep=3, grow=1.65)


def napier(p):
    """Elephant grass: a clump of canes with long arching blades."""
    for c in range(14):
        out = rotate(v(1, 0, 0), UP, c * 2.39996)
        base = out * p.u(0.05, 0.35)
        cane = bent(base + v(0, -0.05, 0), norm(UP + out * p.u(0.05, 0.25)), p.u(1.5, 2.6), UP, 4)
        p.tube(cane, 0.017, 0.008, 4, SUCCULENT, 2.5, (0.0, 0.6), c)
        for n in range(7):
            t = 0.2 + 0.78 * n / 7
            point = path_at(cane, t)[0]
            heading = rotate(out, UP, p.u(-2.2, 2.2))
            p.leaf(point, norm(heading * p.u(0.4, 0.9) + UP), norm(np.cross(heading, UP)), p.u(0.8, 1.25),
                   p.u(0.3, 0.42), C_NAPIER, norm(UP + heading * 0.4), wind=(0.0, 0.9, 0.7),
                   phase=c + n, ao=0.5 + 0.5 * t, segments=4, droop=p.u(0.9, 1.6))
    p.flush_cards(keep=2, grow=1.3)


def frond(p, base, heading, length, width, rise, droop, cell, wind, phase, segments=7, fold=0.18):
    """A long leaf or frond as a bent sheet showing the whole atlas cell."""
    if p.lod == 1:
        segments = 3
    side = norm(np.cross(heading, UP))
    direction = norm(heading * math.cos(rise) + UP * math.sin(rise))
    point = np.array(base, float)
    cx, cy = cell % 4, cell // 4
    rows, normals, uvs, colours = [], [], [], []
    for s in range(segments + 1):
        t = s / segments
        if s:
            direction = norm(direction - UP * droop / segments)
            point = point + direction * (length / segments)
        above = norm(np.cross(side, direction))
        lift = above * width * fold
        rows.append([point - side * width * 0.5 - lift, point, point + side * width * 0.5 - lift])
        normals.append([norm(UP + above - side * 0.4), norm(above + UP), norm(UP + above + side * 0.4)])
        tv = (cy + min(max(1 - t, 0.005), 0.995)) / LEAF_ROWS
        uvs.append([((cx + 0.005) / 4, tv), ((cx + 0.5) / 4, tv), ((cx + 0.995) / 4, tv)])
        colours.append([(wind[0], wind[1] * t, wind[2] * t, 0.6 + 0.4 * min(t * 2, 1))] * 3)
    p.b.grid(rows, normals, uvs, colours, uv2=(phase, p.b.bend))


def papyrus(p):
    """A clump of papyrus: bare stems, each with a mop of fine green rays that hang over at their ends."""
    for c in range(17):
        out = rotate(v(1, 0, 0), UP, c * 2.39996 + p.u(-0.3, 0.3))
        base = out * p.u(0.05, 0.55)
        stem = bent(base + v(0, -0.05, 0), norm(UP + out * p.u(0.02, 0.22)), p.u(1.3, 2.8), UP, 4)
        p.tube(stem, 0.013, 0.007, 4, SUCCULENT, 2.5, (0.0, 0.6), c)
        top = stem[-1]
        for n in range(17):
            heading = rotate(out, UP, n * 2.39996 + p.u(-0.25, 0.25))
            p.leaf(top, norm(heading * p.u(0.35, 1.0) + UP * p.u(0.1, 1.5)), norm(np.cross(heading, UP)), p.u(0.28, 0.42),
                   p.u(0.08, 0.12), C_NAPIER, norm(UP + heading * 0.4), wind=(0.0, 1.0, 0.7),
                   phase=c + n, ao=0.75 + 0.25 * p.u(0.0, 1.0), segments=2, droop=p.u(0.9, 1.7))
    p.flush_cards(keep=2, grow=1.35)


def banana(p):
    height = 2.4
    for s, (offset, tall) in enumerate(((v(0, 0, 0), 2.4), (v(0.6, 0, 0.25), 1.6), (v(-0.3, 0, 0.55), 0.9))):
        stem = [offset + v(0, -0.1, 0), offset + v(0.02, tall * 0.5, 0), offset + v(0.05, tall, 0.02)]
        p.tube(stem, 0.13 * tall / 2.4 + 0.03, 0.06, 8, SUCCULENT, height, repeats=2)
        for n in range(10 - 2 * s):
            angle = n * 2.39996 + s
            age = n / (10 - 2 * s)
            heading = v(math.cos(angle), 0, math.sin(angle))
            frond(p, stem[-1] - v(0, 0.25 * (1 - age), 0), heading, p.u(1.6, 2.2) * (0.5 + 0.5 * tall / 2.4),
                  p.u(0.7, 0.95) * (0.55 + 0.45 * tall / 2.4), lerp(0.35, 1.45, age), lerp(1.5, 0.5, age),
                  C_BANANA if age > 0.7 else C_BANANA_TORN, (0.3, 0.8, 0.6), s * 3 + n, fold=0.12)


def tree_fern(p):
    height = 3.6
    trunk = bent(v(0, -0.15, 0), norm(v(0.08, 1, 0.03)), height, UP, 6, 0.04, p.r)
    p.tube(trunk, 0.17, 0.11, 10, FIBRE, height, swell=1.5, repeats=2, v_scale=0.7)
    crown = trunk[-1]
    for n in range(17):
        angle = n * 2.39996
        age = n / 17
        heading = v(math.cos(angle), 0, math.sin(angle))
        frond(p, crown - v(0, 0.15 * (1 - age), 0), heading, p.u(1.9, 2.5), p.u(0.75, 0.95),
              lerp(0.1, 1.2, age), lerp(1.0, 1.2, age), C_FERN, (trunk_weight(height, height), 0.9, 0.6), n)


def palm(p, height):
    """Coconut: a thin ringed trunk that leans and straightens, and a round head of long feathers:
    young ones upright, the oldest hanging down against the trunk."""
    trunk = bent(v(0, -0.2, 0), norm(v(0.34, 1, 0.1)), height, UP, 8, 0.03, p.r)
    p.tube(trunk, 0.19, 0.12, 9, SHRUB_BARK, height, swell=1.7, repeats=2, v_scale=0.5)
    crown = trunk[-1]
    count = 28
    for n in range(count):
        angle = n * 2.39996 + p.u(-0.2, 0.2)
        age = n / count
        heading = v(math.cos(angle), 0, math.sin(angle))
        frond(p, crown - v(0, 0.35 * (1 - age), 0), heading, p.u(3.5, 4.5) * (0.85 + 0.15 * age), p.u(1.15, 1.45),
              lerp(-0.55, 1.35, age) + p.u(-0.12, 0.12), lerp(0.9, 1.7, age), C_PALM,
              (trunk_weight(height, height), 0.9, 0.5), n, fold=0.34)
    # Nuts under the feathers.
    for n in range(7):
        angle = n * 0.9
        at = crown + v(math.cos(angle) * 0.24, -0.42 - 0.08 * (n % 2), math.sin(angle) * 0.24)
        p.tube([at + v(0, 0.13, 0), at, at - v(0, 0.13, 0)], 0.1, 0.06, 6, SUCCULENT, height)


def jacaranda(p, height, spread):
    """Jacaranda in flower: a short bole, a few long crooked limbs and a wide, airy, violet crown."""
    fork = v(p.u(-0.2, 0.2), height * 0.24, p.u(-0.2, 0.2))
    p.tube(bezier(v(0, -0.15, 0), v(0.05, height * 0.1, 0), lerp(v(0, 0, 0), fork, 0.7), fork, 6),
           0.034 * height, 0.027 * height, 8, SHRUB_BARK, height, repeats=2, swell=1.5, cap=False)
    crown = v(0, height * 0.55, 0)
    limbs = 6
    for k in range(limbs):
        out = rotate(v(1, 0, 0), UP, 2 * math.pi * k / limbs + p.u(-0.2, 0.2))
        steep = 1.9 if k == 0 else p.u(0.55, 1.15)
        end = fork + norm(out + UP * steep) * math.hypot(spread, height * 0.55) * p.u(0.72, 0.95)
        end[1] = min(end[1], height * 0.93)
        limb = bezier(fork, lerp(fork, end, 0.3) + UP * height * p.u(-0.02, 0.08),
                      lerp(fork, end, 0.7) + p.around() * 0.5, end, 7)
        p.tube(limb, 0.017 * height, 0.02, 6, SHRUB_BARK, height, (0.0, 0.4), k, cap=False)
        for n, along in enumerate((0.55, 0.75, 0.9, 1.0)):
            origin = path_at(limb, min(along, 0.999))[0]
            aside = norm(rotate(out, UP, (-1) ** n * p.u(0.7, 1.7)) + UP * p.u(0.2, 0.7))
            centre = origin + aside * spread * p.u(0.12, 0.3) * (1.0 if n < 3 else 0.3)
            p.tube([origin, lerp(origin, centre, 0.5) + UP * 0.1, centre], 0.045, 0.012, 4, SHRUB_BARK, height,
                   (0.2, 0.5), k + n, cap=False)
            clump(p, centre, spread * p.u(0.19, 0.27), 26, 0.85, C_JACARANDA if (k * 4 + n) % 11 != 5 else C_ACACIA, crown, height,
                  k * 1.3 + n * 2.1)
    p.flush_cards(keep=3, grow=1.65)


# ------------------------------------------------------------------ the streets of the towns

def terminalia(p, height, spread):
    """Umbrella tree: a straight stem and flat plates of small leaves, one over the other with light between."""
    trunk = bent(v(0, -0.2, 0), UP, height * 0.97, UP, 9, 0.03, p.r)
    p.tube(trunk, 0.02 * height, 0.02, 8, SHRUB_BARK, height, swell=1.4, repeats=2)
    tiers = 6
    for i in range(tiers):
        t = lerp(0.36, 0.985, (i / (tiers - 1)) ** 0.9)
        origin = path_at(trunk, min(t, 0.999))[0]
        wide = spread * (1.0 - 0.72 * (i / (tiers - 1)) ** 1.5) * p.u(0.9, 1.08)
        arms = 7 if i < tiers - 1 else 4
        turn = p.u(0, 6.28)
        for k in range(arms):
            out = rotate(v(1, 0, 0), UP, 2 * math.pi * k / arms + turn + p.u(-0.25, 0.25))
            reach = wide * p.u(0.78, 1.08)
            limb = bezier(origin, origin + out * reach * 0.3 + UP * 0.3, origin + out * reach * 0.7 + UP * 0.38,
                          origin + out * reach + UP * 0.12, 4)
            phase = i * 1.7 + k
            p.tube(limb, 0.0058 * height * (1.25 - 0.6 * t), 0.008, 4, SHRUB_BARK, height, (0.0, 0.5), phase, cap=False)
            sprays = int(21 * reach / spread) + 6
            for n in range(sprays):
                f = math.sqrt((n + 0.6) / sprays)
                at = path_at(limb, min(0.12 + 0.88 * f, 0.999))[0]
                side = norm(np.cross(out, UP)) * (1 if n % 2 else -1)
                size = 0.95 * p.u(0.8, 1.2)
                along = norm(out * p.u(0.4, 1.0) + side * p.u(0.2, 1.2) + UP * p.u(-0.05, 0.4))
                base = at + side * reach * 0.3 * f * p.u(0.0, 1.0) + UP * p.u(-0.06, 0.12)
                face = norm(UP + p.around() * p.u(0.2, 0.95))
                face = norm(face - along * np.dot(face, along))
                p.leaf(base, along, norm(np.cross(along, face)), size, size * 0.95, C_SAND_OLIVE,
                       norm(UP * 0.9 + out * 0.5 * f), wind=(trunk_weight(at[1], height), 0.6, 1.0),
                       phase=phase + n * 0.5, ao=min(1.0, 0.5 + 0.28 * f + 0.25 * t), material="leafy")
    p.flush_cards(keep=3, grow=1.7)


def mast_tree(p, height):
    """Mast tree, the 'ashoka' of gates and drives: a narrow dark column of long leaves that all hang down."""
    def wide(t):
        return height * 0.088 * min(1.0, 0.55 + 2.6 * t) * (1.0 - t ** 5) ** 0.7

    trunk = bent(v(0, -0.2, 0), UP, height * 0.97, UP, 8, 0.015, p.r)
    p.tube(trunk, 0.012 * height, 0.015, 7, SHRUB_BARK, height, swell=1.3, repeats=2)
    for t in (0.24, 0.42, 0.6, 0.78):  # dark within
        crown_core(p, v(0, height * t, 0), wide(t) * 0.6, height * 0.12)
    count = 430
    for k in range(count):
        t = 0.1 + 0.9 * (k + 0.5) / count
        out = rotate(v(1, 0, 0), UP, k * 2.39996 + p.u(-0.3, 0.3))
        depth = p.u(0.6, 1.12)
        size = height * 0.085 * p.u(0.8, 1.2)
        along = norm(out * p.u(0.25, 0.6) - UP)
        base = v(0, height * t, 0) + out * wide(t) * depth * 0.72
        if t > 0.97:  # the leading shoot
            size *= 0.6
            along = norm(out * 0.5 + UP)
            base = v(0, height * (t - 0.045), 0) + out * 0.05
        p.leaf(base, along, rotate(side_of(along), along, p.u(-0.8, 0.8)), size, size * 0.72, C_SEARSIA,
               norm(out + UP * 0.35), wind=(trunk_weight(height * t, height), 0.35, 0.8), phase=k * 0.07,
               ao=0.42 + 0.58 * (depth - 0.6) / 0.52, material="leafy")
    p.flush_cards(keep=3, grow=1.7)


def nandi_flame(p, height, radius):
    """Nandi flame: a tall, dense, dark crown with scarlet flowers that stand up from its outside."""
    fork = v(p.u(-0.2, 0.2), height * 0.3, p.u(-0.2, 0.2))
    p.tube(bezier(v(0, -0.15, 0), v(0, height * 0.1, 0), lerp(v(0, 0, 0), fork, 0.7), fork, 6),
           0.03 * height, 0.023 * height, 8, SHRUB_BARK, height, repeats=2, swell=1.5, cap=False)
    crown = v(0, height * 0.63, 0)
    turn = p.u(0, 6.28)
    clumps = 16
    for i in range(clumps):
        y = 1.0 - 1.7 * (i + 0.5) / clumps
        ring = math.sqrt(max(1.0 - y * y, 0.0))
        out = v(math.cos(i * 2.39996 + turn) * ring, y, math.sin(i * 2.39996 + turn) * ring)
        lump = radius * p.u(0.36, 0.5)
        centre = crown + out * v(radius - lump * 0.5, height * 0.34 - lump * 0.4, radius - lump * 0.5) * p.u(0.88, 1.1)
        clump(p, centre, lump, 34, 0.9, C_CROTON, crown, height, i * 1.3)
        if i % 2 == 0:
            limb = bezier(fork, lerp(fork, centre, 0.25) + UP * height * 0.08, lerp(fork, centre, 0.7), centre, 4)
            p.tube(limb, 0.014 * height, 0.008, 4, SHRUB_BARK, height, (0.0, 0.4), i, cap=False)
        if y < -0.45:
            continue
        for n in range(12):
            a = p.around()
            tip = centre + norm(out * 0.8 + a * 0.75 + UP * 0.55) * lump * p.u(0.92, 1.12)
            along = norm(UP + a * 0.5 + out * 0.35)
            size = p.u(0.42, 0.62)
            p.leaf(tip - along * size * 0.3, along, rotate(side_of(along), along, p.u(0, 3.1)), size, size * 1.3, C_FLOWER,
                   norm(out * 0.6 + UP), wind=(trunk_weight(tip[1], height), 0.6, 0.8), phase=i + n, ao=p.u(0.85, 1.0))
    p.flush_cards(keep=3, grow=1.6)


# ------------------------------------------------------------------ Mount Kenya, above the trees

def rosette(p, centre, up, count, length, width, phase, wind=0.1, blunt=2.2):
    """A cabbage of thick leaves: the oldest hang, the youngest stand upright in the middle."""
    side = side_of(up)
    for i in range(count):
        age = i / count
        heading = norm(rotate(side, up, i * 2.39996 + phase) + up * 0.02)
        blade(p, centre + up * (0.02 + length * 0.3 * age) + heading * length * 0.1 * (1.0 - age), heading,
              length * p.u(0.88, 1.08) * (1.0 - 0.45 * age ** 2), width * (1.0 - 0.3 * age), lerp(-0.25, 1.45, age ** 0.75),
              lerp(0.55, -0.4, age), SUCCULENT, segments=4, fold=0.25, phase=phase + i, ao=0.5 + 0.5 * age, wind=wind, blunt=blunt)


def groundsel(p, height, heads):
    """Giant groundsel: a thick stem in a coat of its own dead leaves, forked like a candlestick, a cabbage on each arm."""
    fork = height * p.u(0.4, 0.5)
    stem = bezier(v(0, -0.15, 0), v(0, fork * 0.3, 0), v(p.u(-0.1, 0.1), fork * 0.7, p.u(-0.1, 0.1)), v(0, fork, 0), 6)
    p.tube(stem, 0.17, 0.15, 9, SHRUB_BARK, height, repeats=2, swell=1.35, cap=False)
    turn = p.u(0, 6.28)
    for k in range(heads):
        angle = turn + k * 2 * math.pi / heads
        out = v(math.cos(angle), 0, math.sin(angle)) * (0.0 if heads == 1 else p.u(0.5, 0.85))
        tip = v(0, height * p.u(0.82, 1.0) - 0.3, 0) + out
        arm = bezier(stem[-1], stem[-1] + out * 0.7 + UP * 0.1, tip - UP * (tip[1] - fork) * 0.5, tip, 6)
        p.tube(arm, 0.13, 0.12, 8, SHRUB_BARK, height, (0.0, 0.15), k, repeats=2, cap=False)
        # Dead leaves hang round the arm like thatch, and round the upper half of the stem.
        for ring in range(11):
            at, along = path_at(arm, 0.99 * ring / 10)
            for n in range(9):
                heading = rotate(side_of(along), along, n * math.pi / 4.5 + ring * 0.4)
                blade(p, at + heading * 0.09, heading, p.u(0.3, 0.44), 0.15, p.u(-0.9, -0.5), 0.7, FIBRE, segments=2, fold=0.1,
                      phase=k + n, ao=p.u(0.5, 0.85), wind=0.05, blunt=4.0)
        rosette(p, tip, norm(UP + out * 0.25), 46, p.u(0.5, 0.62), 0.25, k * 1.9, blunt=4.5)


def lobelia(p, height, hairy):
    """Giant lobelia: a low rosette and out of it one tall spike, shaggy with silver hairs or set with close bracts."""
    rosette(p, v(0, 0.14, 0), UP, 40, 0.42, 0.095, 0.0)
    if height <= 0.0:
        return
    spike = bezier(v(0, 0.1, 0), v(0, height * 0.35, 0), v(0.03, height * 0.7, 0.02), v(0.05, height, 0.02), 7)
    p.tube(spike, 0.11, 0.05 if hairy else 0.018, 8, DEAD if hairy else SUCCULENT, height * 2, (0.0, 0.3), 0.0)
    rows = int(height * (15 if hairy else 21))
    for i in range(rows * 9):
        t = 0.14 + 0.85 * (i / (rows * 9))
        at, along = path_at(spike, t)
        heading = rotate(side_of(along), along, i * 2.39996)
        size = (0.3 if hairy else 0.2) * (1.05 - 0.45 * t)
        blade(p, at + heading * (0.07 if hairy else 0.09 * (1.0 - t)), heading, size * p.u(0.85, 1.15), 0.05 if hairy else 0.1, -0.2 if hairy else 0.55,
              0.9 if hairy else -0.3, DEAD if hairy else SUCCULENT, segments=2, fold=0.2, phase=i, ao=p.u(0.75, 1.0), wind=0.25)


def bamboo(p, height):
    """Mountain bamboo: a close stand of green canes, bare below, feathery and nodding at the top."""
    for c in range(15):
        x, z = sunflower(15, c, 0.7)
        out = norm(v(x, 0.001, z))
        tall = height * p.u(0.72, 1.0)
        foot = v(x * 1.35, -0.1, z * 1.35)
        cane = bezier(foot, foot + UP * tall * 0.4, foot + UP * tall * 0.8 + out * 0.25, foot + UP * tall + out * p.u(0.7, 1.7) - UP * 0.3, 8)
        p.tube(cane, 0.04, 0.012, 5, SUCCULENT, height, (0.0, 0.6), c, v_scale=0.4, cap=False)
        for n in range(17):
            t = 0.42 + 0.58 * n / 16
            point, along = path_at(cane, t)
            heading = rotate(out, UP, n * 2.39996 + c)
            size = lerp(1.15, 0.75, t)
            p.leaf(point, norm(heading + UP * p.u(0.15, 0.55)), norm(np.cross(heading, UP)), size, size * 0.62, C_SAND_OLIVE,
                   norm(UP + heading * 0.6), wind=(trunk_weight(point[1], height), 0.7, 0.8), phase=c + n * 0.3,
                   ao=0.5 + 0.5 * t, segments=2, droop=p.u(0.5, 1.1))
    p.flush_cards(keep=3, grow=1.75)


def doum(p, height):
    """Doum palm, the one palm that forks, and forks again: a round head of stiff fans on every arm, old ones hanging."""
    tips = [(v(0, -0.2, 0), norm(v(0.06, 1, 0.03)), height * 0.42, 0.2)]
    heads = []
    for level in range(3):
        grown = []
        for base, way, long, thick in tips:
            stem = bent(base, way, long, UP, 5, 0.03, p.r)
            p.tube(stem, thick, thick * 0.84, 9 - 2 * level, SHRUB_BARK, height, (0.05 * level, 0.05 * (level + 1)), level, repeats=2,
                   v_scale=0.6, swell=1.3 if level == 0 else 1.0, cap=False)
            if level == 2:
                heads.append(stem[-1])
                continue
            out = p.around() if level == 0 else norm(v(way[2], 0, -way[0]) + p.around() * 0.3)
            for side in (-1, 1):
                grown.append((stem[-1], norm(UP * 1.25 + out * side + v(way[0], 0, way[2])), height * (0.3 if level == 0 else 0.22) * p.u(0.85, 1.1), thick * 0.78))
        tips = grown
    for h, crown in enumerate(heads):
        count = 21
        for n in range(count):
            age = n / count
            angle = n * 2.39996 + h
            heading = v(math.cos(angle), 0, math.sin(angle))
            rise = lerp(-1.0, 1.3, age)
            stalk = norm(heading * math.cos(rise) + UP * math.sin(rise))
            tip = crown + stalk * p.u(0.55, 0.75)
            p.tube([crown, tip], 0.016, 0.01, 3, SUCCULENT, height, (0.3, 0.6), h + n, cap=False)
            frond(p, tip - stalk * 0.12, heading, p.u(0.8, 1.0), p.u(1.15, 1.4), rise, 0.5, C_PALM,
                  (trunk_weight(height, height), 0.7, 0.6), h + n * 0.3, segments=3, fold=0.3)


def baobab(p, height, girth, limbs):
    """Baobab: a grey trunk as wide as a hut, folded and bottle-shaped, short limbs that taper fast and fork like
    roots held up to the sky, and only at their ends small tufts of leaves."""
    shoulder = height * 0.52
    steps = (0.0, 0.05, 0.14, 0.3, 0.5, 0.7, 0.86, 1.0)
    shape = (1.28, 1.08, 0.98, 1.0, 1.03, 0.94, 0.78, 0.5)
    if p.lod == 1:
        steps, shape = steps[::2] + (1.0,), shape[::2] + (0.5,)
    lean = v(p.u(-0.3, 0.3), 0, p.u(-0.3, 0.3))
    line = [v(0, -0.25, 0) + (v(0, shoulder + 0.25, 0) + lean) * t for t in steps]
    sides, folds = (9, 2) if p.lod == 1 else (13, 3)
    p.b.tube(line, [girth * w for w in shape], sides, DEAD, wind=[(0.0, 0.0)] * len(line), repeats=folds,
             v_scale=0.22, ribs=0.075, rib_count=5, ao=[0.62, 0.85] + [1.0] * (len(line) - 2))
    crown = v(0, height * 0.8, 0) + lean
    turn = p.u(0, 6.28)
    for k in range(limbs):
        out = rotate(v(1, 0, 0), UP, 2 * math.pi * k / limbs + turn + p.u(-0.25, 0.25))
        steep = p.u(0.45, 0.9) if k % 3 else p.u(1.2, 1.9)
        start = line[-1] + out * girth * 0.22 - UP * girth * p.u(0.25, 0.7)
        reach = height * p.u(0.36, 0.5)
        limb = bent(start, norm(out + UP * steep), reach, norm(out * 0.9 + UP * 0.5), 6, 0.13, p.r)
        thick = girth * p.u(0.27, 0.36)
        p.tube(limb, thick, thick * 0.24, 8, DEAD, height, (0.0, 0.25), k, v_scale=0.3, swell=1.35)
        for n, along in enumerate((0.42, 0.62, 0.8, 0.999)):
            fork = path_at(limb, along)[0]
            aside = norm(rotate(out, UP, (-1) ** (n + k) * p.u(0.5, 1.3)) + UP * p.u(0.35, 1.1))
            long = height * p.u(0.11, 0.18)
            branch = bent(fork, aside, long, norm(aside + UP * p.u(-0.3, 0.6)), 4, 0.16, p.r)
            thin = thick * (0.36 - 0.05 * n)
            p.tube(branch, thin, thin * 0.28, 5, DEAD, height, (0.15, 0.5), k + n, v_scale=0.4)
            for m in range(3):
                at = path_at(branch, 0.5 + 0.249 * m)[0]
                way = norm(aside + p.around() * 0.9 + UP * 0.35)
                twig = at + way * height * p.u(0.045, 0.085)
                p.tube([at, lerp(at, twig, 0.5) + UP * 0.05, twig], thin * 0.24, 0.012, 3, DEAD, height, (0.3, 0.6), k + n + m, cap=False)
                clump(p, twig, height * p.u(0.036, 0.055), 9, 0.66, C_WILD_OLIVE, crown, height, k * 1.3 + n * 2.1 + m)
    p.flush_cards(keep=3, grow=1.6)


def mangrove(p, height, radius, roots, clumps):
    """Red mangrove of a creek: a short trunk held up on a cage of arching stilt roots, some let down from the
    boughs, and a low, broad, glossy crown that begins just over the tide."""
    stand = height * 0.27
    turn = p.u(0, 6.28)
    fork = v(p.u(-0.25, 0.25), height * 0.5, p.u(-0.25, 0.25))
    p.tube([v(0, stand * 0.5, 0), v(0, stand, 0), fork], 0.03 * height, 0.02 * height, 6, SHRUB_BARK, height, repeats=2, cap=False)
    for k in range(roots if p.lod == 0 else roots // 2 + 1):
        out = rotate(v(1, 0, 0), UP, k * 2.39996 + turn)
        high, reach = stand * p.u(0.55, 1.5), radius * p.u(0.28, 0.72)
        top = v(0, high, 0) + out * 0.03
        foot = rotate(out, UP, p.u(-0.3, 0.3)) * reach - UP * 0.9
        line = bezier(top, top + out * reach * 0.5 + UP * 0.12, foot + UP * (high + 0.5), foot, 7 if p.lod == 0 else 4)
        p.tube(line, 0.036, 0.028, 5 if p.lod == 0 else 3, SHRUB_BARK, height, repeats=1, cap=False)
        if k % 3 == 0 and p.lod == 0:  # one root stands on another
            at = path_at(line, 0.5)[0]
            aside = rotate(out, UP, 1.1) * reach * 0.35
            p.tube(bezier(at, at + aside * 0.6, at + aside + UP * 0.05, v(at[0], -0.9, at[2]) + aside, 5), 0.026, 0.02, 4, SHRUB_BARK, height, cap=False)
    crown = v(0, height * 0.62, 0)
    for i in range(clumps):
        y = 1.0 - 1.75 * (i + 0.5) / clumps
        ring = math.sqrt(max(1.0 - y * y, 0.0))
        out = rotate(v(1, 0, 0), UP, i * 2.39996 + turn)
        lump = radius * p.u(0.34, 0.48)
        centre = crown + (out * ring * (radius - lump * 0.5) + UP * y * height * 0.27) * p.u(0.85, 1.12)
        clump(p, centre, lump, 42, 0.62, C_WILD_OLIVE, crown, height, i * 1.3)
        if i % 2 == 0:
            limb = bezier(fork, lerp(fork, centre, 0.3) + UP * height * 0.04, lerp(fork, centre, 0.7), centre, 4)
            p.tube(limb, 0.014 * height, 0.01, 4, SHRUB_BARK, height, (0.0, 0.3), i, cap=False)
    p.flush_cards(keep=3, grow=1.65)


# ------------------------------------------------------------------ catalogue

# name: (grower, arguments, category, bend, collision radius, density per 100 m2)
PLANTS = {
    "acacia_a": (acacia, (6.0, 3.8, 4), "tree", 0.0, 0.24, 0.25),
    "acacia_b": (acacia, (7.4, 4.8, 5), "tree", 0.0, 0.30, 0.2),
    "acacia_c": (acacia, (8.8, 5.4, 5), "tree", 0.0, 0.34, 0.15),
    "whistling_thorn": (thorn_shrub, (2.3, 8, 0.75, 3, True), "shrub", 0.6, 0.0, 2.0),
    "thorn_scrub": (thorn_shrub, (1.2, 12, 1.7, 3, False), "shrub", 0.8, 0.0, 2.5),
    "euphorbia_a": (euphorbia, (5.6, 10), "tree", 0.0, 0.26, 0.15),
    "euphorbia_b": (euphorbia, (7.6, 11), "tree", 0.0, 0.34, 0.1),
    "leleshwa_a": (leleshwa, (2.2, 7), "shrub", 0.5, 0.0, 2.0),
    "leleshwa_b": (leleshwa, (3.3, 9), "shrub", 0.3, 0.0, 1.0),
    "aloe": (aloe, (), "shrub", 0.3, 0.0, 1.0),
    "sisal": (sisal, (False,), "shrub", 0.1, 0.0, 1.0),
    "sisal_pole": (sisal, (True,), "shrub", 0.1, 0.0, 0.3),
    "prickly_pear": (prickly_pear, (), "shrub", 0.1, 0.0, 0.5),
    "grass_red_oat": (grass, ((C_OAT, C_OAT, C_OAT_PALE), 0.9, 0.14, 15, 0.55, 0.85), "grass", 1.0, 0.0, 30.0),
    "grass_straw": (grass, ((C_STRAW, C_STRAW, C_OAT_PALE), 0.66, 0.15, 14, 0.75, 0.8), "grass", 1.0, 0.0, 30.0),
    "grass_tuft": (grass, ((C_SHORT, C_SHORT, C_STRAW), 0.3, 0.12, 9, 1.1, 0.6), "grass", 1.0, 0.0, 30.0),
    "grass_dry": (grass, ((C_GREY, C_STRAW), 0.42, 0.11, 9, 1.4, 0.65), "grass", 1.0, 0.0, 20.0),
    "fallen_branch": (fallen_branch, (), "wood", 0.0, 0.0, 0.4),
    "dead_tree": (dead_tree, (), "tree", 0.0, 0.28, 0.05),
    "tea_a": (tea, (0.95,), "crop", 0.4, 0.0, 24.0),
    "tea_b": (tea, (1.0,), "crop", 0.4, 0.0, 24.0),
    "tea_c": (tea, (1.05,), "crop", 0.4, 0.0, 24.0),
    "tea_d": (tea, (0.9,), "crop", 0.4, 0.0, 24.0),
    "eucalyptus_a": (eucalyptus, (18.0,), "tree", 0.0, 0.34, 0.5),
    "eucalyptus_b": (eucalyptus, (22.0,), "tree", 0.0, 0.42, 0.4),
    "eucalyptus_c": (eucalyptus, (26.0,), "tree", 0.0, 0.48, 0.3),
    "grevillea": (grevillea, (), "tree", 0.0, 0.26, 0.3),
    "napier": (napier, (), "shrub", 0.7, 0.0, 6.0),
    "banana": (banana, (), "shrub", 0.1, 0.14, 1.0),
    "tree_fern": (tree_fern, (), "tree", 0.0, 0.2, 0.5),
    "hedge": (hedge, (), "crop", 0.2, 0.0, 30.0),
    # New kinds go at the end: each one's place decides its tiles in tex_far.png.
    "grass_oat_pale": (grass, ((C_OAT_PALE, C_OAT_PALE, C_GREY), 0.74, 0.16, 11, 0.8, 0.8), "grass", 1.0, 0.0, 20.0),
    "grass_grey": (grass, ((C_GREY, C_GREY, C_SHORT), 0.52, 0.17, 11, 1.0, 0.75), "grass", 1.0, 0.0, 20.0),
    "ground_cover": (ground_cover, (1.5, False), "ground", 0.0, 0.0, 45.0),
    "ground_litter": (ground_cover, (1.3, True), "ground", 0.0, 0.0, 10.0),
    # The escarpment. Bushes: leaf cell, height, crown radius, leaf masses, sprays each, spray size, upright
    "bush_sand_olive": (bush, (C_SAND_OLIVE, 2.7, 1.35, 8, 22, 0.62, 0.35), "bush", 0.4, 0.0, 4.0),
    "bush_croton": (bush, (C_CROTON, 3.3, 1.7, 9, 24, 0.72, 0.1), "bush", 0.3, 0.0, 4.0),
    "bush_searsia": (bush, (C_SEARSIA, 1.9, 1.45, 7, 24, 0.6, 0.0), "bush", 0.5, 0.0, 5.0),
    "bush_wild_olive": (bush, (C_WILD_OLIVE, 3.9, 1.8, 10, 24, 0.75, 0.2), "bush", 0.2, 0.0, 2.0),
    "climber": (climber, (1.7, 2.1), "bush", 0.5, 0.0, 2.0),
    "tree_round_a": (broadleaf, (6.4, 3.0, 13, C_BROADLEAF), "tree", 0.0, 0.26, 0.5),
    "tree_round_b": (broadleaf, (8.8, 3.7, 17, C_WILD_OLIVE), "tree", 0.0, 0.34, 0.3),
    "tree_lone": (lone_tree, (11.5,), "tree", 0.0, 0.30, 0.02),
    "grass_verge_a": (grass, ((C_VERGE, C_VERGE, C_VERGE_THIN), 1.05, 0.17, 14, 0.75, 0.0), "grass", 1.0, 0.0, 40.0),
    "grass_verge_b": (grass, ((C_VERGE_THIN, C_VERGE_THIN, C_VERGE), 0.72, 0.17, 12, 0.9, 0.0), "grass", 1.0, 0.0, 40.0),
    "palm": (palm, (11.0,), "tree", 0.0, 0.2, 0.2),
    "jacaranda": (jacaranda, (9.0, 4.8), "tree", 0.0, 0.3, 0.2),
    "bougainvillea": (bush, (C_BOUGAINVILLEA, 2.4, 1.5, 9, 24, 0.7, 0.1), "bush", 0.3, 0.0, 1.0),
    # The farms of the highlands.
    "maize_a": (maize, (2.3, True), "crop", 0.6, 0.0, 26.0),
    "maize_b": (maize, (1.15, False), "crop", 0.6, 0.0, 26.0),
    "beans": (beans, (), "crop", 0.7, 0.0, 26.0),
    "coffee": (coffee, (2.0,), "crop", 0.3, 0.0, 14.0),
    "cypress": (cypress, (13.0,), "tree", 0.0, 0.26, 0.4),
    "cypress_hedge": (cypress_hedge, (), "crop", 0.2, 0.0, 30.0),
    # The streets of the towns.
    "terminalia": (terminalia, (9.5, 4.3), "tree", 0.0, 0.24, 0.2),
    "mast_tree": (mast_tree, (11.0,), "tree", 0.0, 0.18, 0.3),
    "nandi_flame": (nandi_flame, (10.5, 3.9), "tree", 0.0, 0.34, 0.2),
    # Mount Kenya, above the trees.
    "groundsel_a": (groundsel, (3.6, 3), "tree", 0.0, 0.2, 1.0),
    "groundsel_b": (groundsel, (2.2, 1), "tree", 0.0, 0.2, 1.0),
    "lobelia_a": (lobelia, (1.7, True), "shrub", 0.1, 0.0, 3.0),
    "lobelia_b": (lobelia, (1.25, False), "shrub", 0.1, 0.0, 3.0),
    "lobelia_c": (lobelia, (0.0, False), "shrub", 0.1, 0.0, 3.0),
    "bamboo": (bamboo, (9.5,), "tree", 0.0, 0.5, 6.0),
    "palm_doum": (doum, (10.0,), "tree", 0.0, 0.24, 0.3),
    # The coast.
    "baobab_a": (baobab, (13.5, 1.75, 7), "tree", 0.0, 1.75, 0.02),
    "baobab_b": (baobab, (10.5, 1.15, 6), "tree", 0.0, 1.15, 0.03),
    # The great wheat fields of Narok.
    "wheat": (wheat, (0.85,), "crop", 0.8, 0.0, 26.0),
    # The creeks of the coast.
    "mangrove_a": (mangrove, (6.0, 2.9, 15, 14), "tree", 0.0, 0.2, 6.0),
    "mangrove_b": (mangrove, (3.7, 2.1, 12, 9), "tree", 0.0, 0.14, 6.0),
    # The swamps.
    "papyrus": (papyrus, (), "shrub", 0.7, 0.0, 6.0),
}


def grow(name, lod):
    grower, args, _, bend, _, _ = PLANTS[name]
    plant = Plant(name, lod, bend)
    grower(plant, *args)
    return plant.b
