"""The Masai giraffe's coat, painted from where each texel lies on the standing body.

The blotches grow from places scattered over the skin, closer together down the legs and on the face.
Each is a ragged star: its reach differs with the direction, noise tears its edge into fingers, and a
cream lane is left between it and its neighbours. A seed scatters the places anew, so each animal has
its own coat. Painting depends only on where a texel is and on the seed."""
import math
import threading

import numpy as np

import giraffe
import kit

CREAM = np.array((0.800, 0.675, 0.495))
PALE = np.array((0.845, 0.750, 0.590))
EDGE = np.array((0.490, 0.325, 0.195))
BROWN = np.array((0.350, 0.230, 0.145))
CORE = np.array((0.245, 0.165, 0.112))
MANE = np.array((0.390, 0.265, 0.180))
BLACK = np.array((0.072, 0.052, 0.040))
MUZZLE = np.array((0.375, 0.305, 0.255))
HOOF = np.array((0.205, 0.165, 0.130))
DUST = np.array((0.560, 0.390, 0.245))

REACH = 0.66  # a blotch's usual radius, in shares of its spacing
_SITES = {}
_LOCK = threading.Lock()


def head_frame(p):
    """Metres down the face, toward the forehead."""
    rel = p - giraffe.HEAD_TOP
    return rel @ giraffe.AXIS, rel @ giraffe.FACE


def on_head(p):
    s, _ = head_frame(p)
    return kit.smooth(-0.02, 0.10, s) * kit.smooth(1.34, 1.46, p[:, 1]) * kit.smooth(3.70, 3.86, p[:, 2])


def spacing(p):
    """(metres) How far apart the blotches lie at each place."""
    y, z = p[:, 1], p[:, 2]
    s = np.interp(z, (0.15, 0.35, 0.60, 0.95, 1.35, 1.70, 2.05), (0.038, 0.050, 0.066, 0.092, 0.130, 0.175, 0.212))
    neck = kit.smooth(0.40, 0.70, y) * kit.smooth(2.35, 2.75, z)
    up = np.interp(z, (2.6, 3.3, 3.8, 4.15), (0.238, 0.215, 0.150, 0.080))
    s = s + (up - s) * neck
    s = s + (0.058 - s) * on_head(p)
    return s


def sites(seed):
    """Places on the skin, on both sides, no two closer than their spacing: (places, spacing, normals,
    tone, three turns of the star)."""
    with _LOCK:
        if seed in _SITES:
            return _SITES[seed]
        masses = [m for m in giraffe.masses() if not m.sub]
        rng = np.random.default_rng(seed * 7 + 3)
        picked = []
        for m in masses:
            lo, hi = m.box()
            size = hi - lo
            count = int(80 + 2.0 * (size[0] * size[1] + size[1] * size[2] + size[0] * size[2]) / 0.0022)
            at = lo + rng.random((count, 3)) * size
            at[:, 0] = np.abs(at[:, 0]) * np.where(rng.random(count) < 0.5, -1, 1)
            picked.append(at)
        at = np.concatenate(picked)
        whole = giraffe.masses()
        for _ in range(5):
            d = kit.distance(at, whole)
            at = at - kit.slope(at, whole) * np.clip(d, -0.08, 0.08)[:, None]
        at = at[np.abs(kit.distance(at, whole)) < 0.006]
        at = at[rng.permutation(len(at))]
        far = spacing(at) * 0.86
        cell = 0.20
        grid, kept = {}, []
        for i, (p, r) in enumerate(zip(at, far)):
            key = tuple(np.floor(p / cell).astype(int))
            free = True
            for dx in (-1, 0, 1):
                for dy in (-1, 0, 1):
                    for dz in (-1, 0, 1):
                        for j in grid.get((key[0] + dx, key[1] + dy, key[2] + dz), ()):
                            gap = min(r, far[j])
                            if (at[j][0] - p[0]) ** 2 + (at[j][1] - p[1]) ** 2 + (at[j][2] - p[2]) ** 2 < gap * gap:
                                free = False
                                break
                        if not free:
                            break
                    if not free:
                        break
                if not free:
                    break
            if free:
                grid.setdefault(key, []).append(i)
                kept.append(i)
        at = at[kept]
        n = len(at)
        made = (at, spacing(at) * rng.uniform(0.90, 1.12, n), kit.slope(at, whole), rng.uniform(-1, 1, n),
                rng.uniform(0, 2 * math.pi, (n, 3)))
        _SITES[seed] = made
        return made


def blotches(p, normal, seed):
    """(metres) How far inside a blotch each place is (negative: in a lane), and that blotch's tone."""
    at, size, facing, tone, phase = sites(seed)
    r = spacing(p)
    big = kit.smooth(0.055, 0.150, r)[:, None]

    def wander(freq, k):
        return np.stack([kit.noise(p * freq, seed + k), kit.noise(p * freq, seed + k + 1), kit.noise(p * freq, seed + k + 2)], 1)

    # broad bends, then the fingers, then torn hair; finer on the small blotches
    warp = (wander(8.0, 1) * 0.17 + wander(21.0, 4) * 0.11 + wander(48.0, 19) * 0.040) * big + (wander(27.0, 7) * 0.20 + wander(60.0, 10) * 0.12) * (1 - big)
    q = p + warp * r[:, None] + wander(75.0, 13) * 0.0038 + wander(170.0, 16) * 0.0016
    edge = np.full(len(p), -1.0)
    shade = np.zeros(len(p))
    cell = 0.16
    keys = np.floor(p / cell).astype(np.int64)
    code = (keys[:, 0] + 100) * 1000000 + (keys[:, 1] + 100) * 1000 + keys[:, 2] + 100
    order = np.argsort(code, kind="stable")
    starts = np.concatenate([[0], np.nonzero(np.diff(code[order]))[0] + 1, [len(order)]])
    for a, b in zip(starts[:-1], starts[1:]):
        here = order[a:b]
        mid = (keys[here[0]] + 0.5) * cell
        # every site that can matter to a texel of this cell, whichever texels are in this piece
        near = np.nonzero(((at - mid) ** 2).sum(1) < 0.50 ** 2)[0]
        if len(near) < 2:
            continue
        v = q[here][:, None, :] - at[near][None]
        nn = facing[near]
        dot = normal[here] @ nn.T
        # measured along the skin: what lies across it counts for less
        deep = np.einsum("ijk,jk->ij", v, nn)
        flat = v - deep[:, :, None] * nn[None]
        dist = np.sqrt((flat ** 2).sum(2) + (deep * 0.7) ** 2)
        u = np.cross(nn, (0.0, 1.0, 0.0))
        bad = np.linalg.norm(u, axis=1) < 0.2
        u[bad] = np.cross(nn[bad], (1.0, 0.0, 0.0))
        u /= np.linalg.norm(u, axis=1)[:, None]
        w = np.cross(nn, u)
        angle = np.arctan2(np.einsum("ijk,jk->ij", flat, w), np.einsum("ijk,jk->ij", flat, u))
        ph = phase[near]
        # sharp incisions between broad points, like a vine leaf
        star = 1.0 + 0.09 * np.cos(3 * angle + ph[:, 0]) + 0.36 * (np.abs(np.cos(2.5 * angle + ph[:, 1])) ** 0.6 - 0.70) \
            + 0.13 * (np.abs(np.cos(5.0 * angle + ph[:, 2])) ** 0.7 - 0.66)
        # each place measures through its own star, so the lanes between two blotches interlock like fingers
        d = dist / size[near] / star + 0.9 * np.maximum(0.35 - dot, 0)
        two = np.argpartition(d, 1, axis=1)[:, :2]
        rows = np.arange(len(here))[:, None]
        pair = d[rows, two]
        swap = pair[:, 0] > pair[:, 1]
        two[swap] = two[swap][:, ::-1]
        first, second = two[:, 0], two[:, 1]
        d1, d2 = d[rows[:, 0], first], d[rows[:, 0], second]
        inner = REACH - d1
        lane = (d2 - d1) * 0.5 - 0.060
        edge[here] = np.minimum(inner, lane) * size[near][first]
        shade[here] = tone[near][first]
    return edge, shade, r


def coat(p, normal, seed):
    """The hair of the body and head: colour, and how much of it is blotch."""
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    edge, shade, r = blotches(p, normal, seed)
    soft = 0.0022 + r * 0.016
    cover = kit.smooth(-soft, soft, edge)
    head = on_head(p)
    # pale under the belly, inside the legs and toward the hooves
    belly = kit.smooth(-0.45, -0.90, normal[:, 2]) * kit.smooth(2.05, 1.85, z) * kit.smooth(1.45, 1.65, z)
    inner = kit.smooth(0.30, 0.75, -normal[:, 0] * np.sign(x)) * kit.smooth(1.90, 1.55, z) * kit.smooth(0.30, 0.16, np.abs(x))
    throat = kit.smooth(-0.30, -0.80, normal[:, 2]) * kit.smooth(2.6, 3.0, z)
    pale = np.clip(np.maximum(np.maximum(belly, inner), throat * 0.7), 0, 1)
    low = kit.smooth(1.20, 0.35, z)
    ground = CREAM + (PALE - CREAM) * np.clip(pale + 0.30 * low, 0, 1)[:, None]
    mottle = kit.noise(p * 14.0, seed + 30) * 0.6 + kit.noise(p * 41.0, seed + 31) * 0.4
    ground = ground * (1.0 + mottle[:, None] * np.array((0.050, 0.065, 0.090)))
    # small freckles in the lanes and low on the legs
    fleck = kit.smooth(0.52, 0.72, kit.noise(p * 55.0, seed + 32)) * (0.20 + 0.20 * low) * kit.smooth(0.72, 0.95, z)
    ground = ground + (EDGE - ground) * (fleck * (1 - cover))[:, None]
    # the blotch: lighter and soft at its edge, darkest in its middle
    deep = kit.smooth(0.0, 0.004 + r * 0.14, edge + kit.noise(p * 34.0, seed + 33) * r * 0.05)
    core = kit.smooth(r * 0.10, r * 0.30, edge + kit.noise(p * 20.0, seed + 34) * r * 0.10)
    dark = EDGE + (BROWN - EDGE) * deep[:, None]
    dark = dark + (CORE - dark) * (core * 0.75)[:, None]
    dark = dark * (1.0 + 0.16 * shade + 0.09 * kit.noise(p * 26.0, seed + 35))[:, None]
    leg = kit.smooth(1.75, 0.95, z)
    strength = kit.smooth(0.70, 0.93, z + 0.05 * kit.noise(p * 18.0, seed + 36)) * (1.0 - 0.42 * leg) * (1 - 0.72 * pale) * (1 - 0.42 * head)
    cover = cover * strength
    colour = ground + (dark - ground) * cover[:, None]
    return colour, cover


def paint_face(colour, p, seed):
    s, d = head_frame(p)
    side = np.stack([np.abs(p[:, 0]), p[:, 1], p[:, 2]], 1)
    wob = kit.noise(p * 24.0, seed + 11) * 0.012 + kit.noise(p * 70.0, seed + 12) * 0.004
    # a browner forehead, the pale sides of the muzzle, then grey-brown bare skin at its end
    brow = kit.smooth(0.34, 0.18, s + wob * 3) * kit.smooth(-0.01, 0.05, d)
    colour = colour + (EDGE - colour) * (brow * 0.45)[:, None]
    pale = kit.smooth(0.34, 0.46, s + wob * 2)
    colour = colour + (PALE * 0.93 - colour) * (pale * 0.8)[:, None]
    muzzle = kit.smooth(0.50, 0.585, s + wob * 2 + 0.25 * np.clip(-d - 0.085, 0, 0.1))
    colour = colour + (MUZZLE - colour) * muzzle[:, None]
    eye = np.linalg.norm(side - giraffe.EYE, axis=1)
    ring = kit.smooth(0.088, 0.058, eye + wob * 0.3)
    colour = colour + (np.array((0.660, 0.515, 0.350)) - colour) * (ring * 0.72)[:, None]
    colour = colour + (np.array((0.215, 0.140, 0.095)) - colour) * kit.smooth(0.040, 0.034, eye)[:, None]
    mouth, _ = kit.polyline(side, giraffe.MOUTH)
    colour = colour + (np.array((0.30, 0.235, 0.195)) - colour) * (kit.smooth(0.022, 0.008, mouth) * pale)[:, None]
    colour = colour * (1 - 0.48 * kit.smooth(0.0075, 0.0034, mouth))[:, None]
    hole = side - giraffe.NOSTRIL
    long = hole @ giraffe.NOSTRIL_LONG
    across = np.linalg.norm(hole - long[:, None] * giraffe.NOSTRIL_LONG, axis=1)
    k = np.sqrt((long / 0.045) ** 2 + (across / 0.018) ** 2)
    colour = colour + (np.array((0.52, 0.43, 0.355)) - colour) * (kit.smooth(2.10, 1.35, k) * 0.85)[:, None]
    colour = colour + (np.array((0.085, 0.058, 0.046)) - colour) * kit.smooth(1.00, 0.70, k)[:, None]
    # the ossicones: darkening toward their hairy tops
    horn = np.linalg.norm(side - giraffe.HORN_TIP, axis=1)
    colour = colour + (np.array((0.230, 0.130, 0.068)) - colour) * (kit.smooth(0.150, 0.060, horn) * 0.8)[:, None]
    colour = colour + (BLACK - colour) * kit.smooth(0.052, 0.034, horn)[:, None]
    return colour


def paint(p, normal, part, seed):
    """p, normal (n, 3), part (n). Returns colour (sRGB), roughness and the hair's height."""
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    colour = np.tile(CREAM, (len(p), 1))
    cover = np.zeros(len(p))
    skin = (part == 0) | (part == 5)
    if skin.any():
        colour[skin], cover[skin] = coat(p[skin], normal[skin], seed)
    head = (part == 0) & (y > 1.30) & (z > 3.65)
    if head.any():
        colour[head] = paint_face(colour[head], p[head], seed)

    mane = (part == 4) | (part == 11)
    if mane.any():
        q = p[mane]
        roots = np.array(giraffe.ROOTS)
        base, t = kit.polyline(q[:, 1:3], roots)
        lengths = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(roots, axis=0), axis=1))])
        at = t * lengths[-1]
        strands = kit.noise(np.stack([at * 150, q[:, 0] * 220, base * 14], 1), seed + 40)
        clumps = kit.noise(np.stack([at * 17, q[:, 0] * 20, base * 3], 1), seed + 41)
        # pale where it leaves the coat, a dull brown, darker at the tips
        m = MANE + (np.array((0.640, 0.490, 0.310)) - MANE) * kit.smooth(0.030, 0.004, base)[:, None]
        m = m + (np.array((0.205, 0.125, 0.080)) - m) * kit.smooth(0.040, 0.078, base + 0.012 * strands)[:, None]
        m = m * (1.0 + 0.24 * strands + 0.18 * clumps)[:, None]
        way = np.where(q[:, 0] < 0, -1.0, 1.0)
        foot = np.stack([way * 0.030, np.interp(at, lengths, roots[:, 0]), np.interp(at, lengths, roots[:, 1]) - 0.012], 1)
        under, _ = coat(foot, np.stack([way, np.zeros(len(q)), np.zeros(len(q))], 1), seed)
        high = kit.smooth(0.008, 0.052, base + 0.010 * strands + 0.006 * clumps)
        colour[mane] = under + (m - under) * high[:, None]

    ear = part == 1
    if ear.any():
        q = p[ear]
        base = np.array(giraffe.EAR_BASE)
        span = np.array(giraffe.EAR_TIP) - base
        side = np.stack([np.abs(q[:, 0]), q[:, 1], q[:, 2]], 1)
        t = (side - base) @ span / float(span @ span)
        inside = kit.smooth(0.20, 0.60, normal[ear][:, 1])
        strands = kit.noise(np.stack([q[:, 0] * 90, q[:, 1] * 420, q[:, 2] * 420], 1), seed + 42)
        back = CREAM * (1.0 + 0.10 * kit.noise(q * 40, seed + 43))[:, None]
        fur = np.array((0.80, 0.67, 0.50)) * (1.0 + 0.16 * strands)[:, None]
        e = back + (fur - back) * inside[:, None]
        axis = base + span * np.clip(t, 0, 1)[:, None]
        rim = kit.smooth(0.60, 0.95, np.abs(side[:, 2] - axis[:, 2] - 0.010) / (0.012 + 0.045 * np.sin(np.pi * np.clip(t, 0.05, 0.92))))
        e = e + (np.array((0.36, 0.22, 0.12)) - e) * (rim * 0.65 * kit.smooth(0.12, 0.32, t))[:, None]
        e = e + (np.array((0.20, 0.11, 0.06)) - e) * kit.smooth(0.82, 0.98, t)[:, None]
        colour[ear] = e

    hair = part == 10  # the tail's long locks
    if hair.any():
        q = p[hair]
        strands = kit.noise(np.stack([q[:, 0] * 320, q[:, 1] * 320, q[:, 2] * 16], 1), seed + 44)
        c = BLACK * (1.0 + 0.55 * np.clip(strands, -0.4, 1.0))[:, None]
        c = c + (np.array((0.24, 0.13, 0.07)) - c) * (kit.smooth(1.25, 1.45, q[:, 2]))[:, None]
        colour[hair] = c
    tail = (part == 5) & (z < 1.60)
    colour[tail] = colour[tail] + (BLACK - colour[tail]) * kit.smooth(1.55, 1.36, z[tail])[:, None]

    colour[part == 9] = BLACK * (1.0 + 0.4 * kit.noise(p[part == 9] * 220, seed + 45))[:, None]
    colour[part == 8] = BLACK * 0.6
    hoof = part == 3
    if hoof.any():
        q = p[hoof]
        rings = kit.noise(np.stack([q[:, 0] * 30, q[:, 1] * 30, q[:, 2] * 260], 1), seed + 46)
        colour[hoof] = HOOF * (1.0 + 0.22 * rings + 0.25 * kit.smooth(0.07, 0.13, q[:, 2]))[:, None]
    eyes = part == 2
    if eyes.any():
        glint = np.stack([0.80 * np.sign(p[eyes][:, 0]), np.full(eyes.sum(), 0.38), np.full(eyes.sum(), 0.47)], 1)
        lit = kit.smooth(0.955, 0.985, np.einsum("ij,ij->i", normal[eyes], glint / np.linalg.norm(glint, axis=1)[:, None]))
        colour[eyes] = np.array((0.050, 0.028, 0.015)) + (np.array((0.95, 0.96, 1.0)) - (0.050, 0.028, 0.015)) * lit[:, None] * 0.25
    colour[part == 7] = (0.150, 0.098, 0.068)
    lids = part == 6
    if lids.any():
        rel = p[lids] - np.array(giraffe.EYE) * np.stack([np.sign(x[lids]), np.ones(lids.sum()), np.ones(lids.sum())], 1)
        turn = np.arctan2(np.abs(rel[:, 0] + 0.006 * np.sign(rel[:, 0])), rel[:, 2])  # from the top toward the slit
        colour[lids] = np.array((0.420, 0.300, 0.200)) - np.array((0.285, 0.210, 0.142)) * kit.smooth(0.62, 0.95, turn)[:, None]

    # shade in the hollows, the grain of the hair, red earth low down
    body = part == 0
    colour = colour * (1.0 + 4.0 * giraffe.relief(p) * body)[:, None]
    grain = kit.noise(p * 190.0, 5) * 0.6 + kit.noise(p * 420.0, 6) * 0.4
    colour = colour * (1.0 + 0.065 * grain)[:, None]
    red = kit.smooth(0.55, 0.08, z) * (0.14 + 0.18 * kit.noise(p * 22.0, seed + 47) + 0.15 * kit.noise(p * 80, 3))
    red[(part == 2) | (part == 6) | (part == 7) | (part == 8) | (part == 9)] = 0
    red[part == 3] *= 0.5
    colour = colour + (DUST - colour) * np.clip(red, 0, 0.55)[:, None]

    rough = np.full(len(p), 0.68)
    rough[part == 2] = 0.08
    rough[(part == 6) | (part == 7)] = 0.55
    rough[part == 3] = 0.48
    rough[(part == 4) | (part >= 8)] = 0.78
    rough += 0.04 * grain - 0.03 * cover

    return np.clip(colour, 0, 1), np.clip(rough, 0.05, 1), hair_height(p, normal, part)


def flow(p, normal, part):
    """Which way the hair lies: down the neck, back along the trunk, down the legs and face."""
    y, z = p[:, 1], p[:, 2]
    along = np.tile(np.array((0.0, -0.90, -0.45)), (len(p), 1))
    down = np.array((0.0, -0.05, -1.0))
    along = along + (down - along) * kit.smooth(1.80, 1.45, z)[:, None]
    neck = (kit.smooth(0.40, 0.70, y) * kit.smooth(2.3, 2.8, z))[:, None]
    along = along + (np.array((0.0, -0.55, -0.84)) - along) * neck
    along = along + (giraffe.AXIS - along) * on_head(p)[:, None]
    along[(part == 4) | (part == 11)] = (0.0, -0.55, 0.83)
    along[(part == 5) | (part == 10)] = down
    along -= normal * np.einsum("ij,ij->i", along, normal)[:, None]
    return along / np.maximum(np.linalg.norm(along, axis=1), 1e-6)[:, None]


def fur_length(p, normal, part):
    """0..1 of the kind's longest hair (see animal_model.gd): a short coat, a longer mane and tail."""
    z = p[:, 2]
    long = np.full(len(p), 0.22)
    long += (0.13 - long) * kit.smooth(1.5, 0.8, z)
    head = (part == 0) & (p[:, 1] > 1.30) & (z > 3.65)
    if head.any():
        s, _ = head_frame(p[head])
        face = np.interp(s, (0.0, 0.10, 0.30, 0.50, 0.57), (0.20, 0.14, 0.10, 0.05, 0.02))
        side = np.stack([np.abs(p[head, 0]), p[head, 1], z[head]], 1)
        face *= kit.smooth(0.040, 0.060, np.linalg.norm(side - giraffe.EYE, axis=1))
        face *= kit.smooth(0.018, 0.035, np.linalg.norm(side - giraffe.NOSTRIL, axis=1))
        face *= kit.smooth(0.008, 0.018, kit.polyline(side, giraffe.MOUTH)[0])
        long[head] = face
    long[part == 1] = 0.30
    long[part == 4] = 1.0
    if (part == 4).any() and giraffe.ROOTS:
        base, _ = kit.polyline(p[part == 4][:, 1:3], np.array(giraffe.ROOTS))
        long[part == 4] = 0.20 + 0.80 * kit.smooth(0.015, 0.060, base)
    long[part == 11] = 0.55
    long[part == 5] = 0.25
    long[part == 10] = 0.45
    long[part == 9] = 0.60
    for bare in (2, 3, 6, 7, 8):
        long[part == bare] = 0
    return np.clip(long, 0, 1)


def fur_flow(p, normal):
    """As flow, for the coat; the mane's brush along the back of the neck stands up."""
    lies = flow(p, normal, np.zeros(len(p), int))
    line = giraffe.crest()[::-1]
    brush = (np.abs(p[:, 0]) < 0.026) & (p[:, 2] > np.interp(p[:, 1], [q[0] for q in line], [q[1] for q in line]) - 0.01) \
        & (p[:, 1] > 0.06) & (p[:, 1] < 1.40)
    lies[brush] = (0.0, -0.55, 0.83)
    return lies


def hair_height(p, normal, part):
    """Metres. Short strands: noise drawn out along the way the hair lies."""
    f = flow(p, normal, part)
    a = np.einsum("ij,ij->i", p, f)
    q = p - f * (a * 0.84)[:, None]
    h = kit.noise(q * 150.0, 90) * 0.00050 + kit.noise(q * 330.0, 91) * 0.00022
    h += kit.noise(p * 18.0, 92) * 0.00035
    h += giraffe.relief(p) * (part == 0)
    h[(part == 2) | (part == 6) | (part == 7)] = 0
    h[part == 3] = kit.noise(p[part == 3] * np.array((200, 200, 40)), 93) * 0.0006
    return h
