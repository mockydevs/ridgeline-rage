"""Elephant skin, painted from where each texel lies on the standing body: grey hide cut into cracks,
folded at the joints and ringed on the trunk, under the red earth of Tsavo. A seed changes how much
dust an animal carries and where the patches lie."""
import math

import numpy as np

import elephant_body
import kit

SKIN = np.array((0.345, 0.318, 0.295))
SKIN_DARK = np.array((0.175, 0.155, 0.142))
DUST = np.array((0.540, 0.300, 0.180))
DUST_PALE = np.array((0.640, 0.430, 0.285))
WET = np.array((0.135, 0.105, 0.090))
IVORY = np.array((0.830, 0.760, 0.600))
NAIL = np.array((0.520, 0.460, 0.385))
# how much dust each of the three wears
AMOUNTS = {23: 0.70, 140: 1.0, 611: 0.45}


def cells(p, seed):
    """How far each point is from the nearest border between scattered cells (0 on a border)."""
    base = np.floor(p).astype(np.int64)
    first = np.full(len(p), 9.0, np.float32)
    second = np.full(len(p), 9.0, np.float32)
    for dx in (-1, 0, 1):
        for dy in (-1, 0, 1):
            for dz in (-1, 0, 1):
                c = base + (dx, dy, dz)
                h = (c[:, 0] * 73856093) ^ (c[:, 1] * 19349663) ^ (c[:, 2] * 83492791) ^ (seed * 2654435761)
                h = (h ^ (h >> 13)) * 1274126177
                h = h ^ (h >> 16)
                d = np.zeros(len(p), np.float32)
                for axis, shift in enumerate((0, 10, 20)):
                    d += (c[:, axis] + ((h >> shift) & 1023) / 1023.0 - p[:, axis]).astype(np.float32) ** 2
                nearer = d < first
                second = np.where(nearer, first, np.minimum(second, d))
                first = np.where(nearer, d, first)
    return np.sqrt(second) - np.sqrt(first)


def regions(p):
    """Where each point is, as smooth masks: trunk (with how far along it), legs, flank."""
    K = elephant_body.CURRENT
    S = K["SCALE"]
    trunk = np.array(K["trunk"], float)
    radii = np.array(K["trunk_r"], float)
    d, along = kit.polyline(p, trunk)
    lengths = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(trunk, axis=0), axis=1))])
    r = np.interp(along * lengths[-1], lengths, radii)
    on_trunk = kit.smooth(1.7, 1.25, d / r)
    legs = kit.smooth(1.35 * S, 1.0 * S, p[:, 2]) * (1 - on_trunk)
    return on_trunk, along * lengths[-1], legs


def veins(p):
    """0..1 on the branching veins of an ear, which spread from its root."""
    K = elephant_body.CURRENT
    hinge = K["hinge"]
    s = K["SCALE"] * K["HEAD_K"]
    q = np.stack([(hinge[1] - p[:, 1]) / s, (p[:, 2] - hinge[2]) / s], 1)
    q += np.stack([kit.noise(p * 9.0 / s, 71), kit.noise(p * 8.0 / s, 72)], 1) * 0.025
    out = np.zeros(len(p))
    for points, width in (([(0.0, 0.05), (0.25, 0.22), (0.55, 0.30), (0.85, 0.32)], 0.016),
                          ([(0.22, 0.20), (0.30, 0.36), (0.48, 0.44)], 0.010), ([(0.45, 0.28), (0.66, 0.16), (0.90, 0.13)], 0.009),
                          ([(0.0, -0.05), (0.30, -0.02), (0.55, -0.14), (0.80, -0.22)], 0.015),
                          ([(0.28, -0.02), (0.55, 0.05), (0.88, -0.02)], 0.010), ([(0.0, -0.18), (0.20, -0.34), (0.38, -0.58), (0.48, -0.80)], 0.013),
                          ([(0.20, -0.34), (0.45, -0.38), (0.66, -0.50)], 0.009), ([(0.42, -0.13), (0.52, -0.30), (0.70, -0.36)], 0.008)):
        d, t = kit.polyline(q, points)
        out = np.maximum(out, kit.smooth(width * (1.2 - 0.8 * t), width * 0.25, d))
    return out


def facing(p, normal, along):
    """1 where the skin faces the front of the hanging trunk, -1 where it faces back."""
    trunk = np.array(elephant_body.CURRENT["trunk"], float)
    steps = np.diff(trunk, axis=0)
    lengths = np.concatenate([[0], np.cumsum(np.linalg.norm(steps, axis=1))])
    at = np.clip(np.searchsorted(lengths, along, side="right") - 1, 0, len(steps) - 1)
    way = (steps / np.linalg.norm(steps, axis=1)[:, None])[at]
    return -normal[:, 1] * way[:, 2] + normal[:, 2] * way[:, 1]


def joints(p):
    """0..1 where the hide hangs slack: behind the elbow, over the knees, in the groin."""
    K = elephant_body.CURRENT
    out = np.zeros(len(p))
    side = np.stack([np.abs(p[:, 0]), p[:, 1], p[:, 2]], 1)
    for at, size in (((0.42, 0.68, 1.36), 0.34), ((0.40, 0.89, 0.74), 0.24), ((0.36, -0.52, 1.34), 0.38), ((0.42, -0.86, 1.22), 0.32)):
        d = np.linalg.norm(side - np.array(K["bodyp"](at)), axis=1)
        out = np.maximum(out, kit.smooth(size * K["SCALE"], size * 0.45 * K["SCALE"], d))
    return out


def wrinkles(p, fine):
    """The big creases that can still be made out from twenty metres."""
    n = kit.noise(p * np.array((5.0, 4.0, 13.0)) / fine + kit.noise(p * 3.0, 81)[:, None] * 1.3, 82)
    return kit.smooth(0.11, 0.0, np.abs(n)) * kit.smooth(-0.15, 0.35, kit.noise(p * 2.6 / fine, 83))


def small_folds(p):
    """Creases that fan across an ear."""
    wob = kit.noise(p * 6.0, 73)
    return np.maximum(0.0, np.sin((p[:, 2] + 0.45 * p[:, 1] + 0.05 * wob) / 0.075 * 2 * math.pi)) ** 8


def flanks(p, part):
    """1 on the sides and back of the body, where the hide's cracks are only half as strong."""
    S = elephant_body.CURRENT["SCALE"]
    y, z = p[:, 1], p[:, 2]
    return (part == 0) * kit.smooth(1.05 * S, 1.40 * S, z) * kit.smooth(1.45 * S, 1.10 * S, y)


def hair_height(p, normal, part):
    """Metres: the cracks of the hide, the folds at joints, the rings of the trunk, the veins of the ears."""
    K = elephant_body.CURRENT
    S = K["SCALE"]
    young = K["YOUNG"]
    fine = S ** 0.5 * (0.5 if young else 1.0)  # a calf's skin is finer
    soft = 0.33 * 2.0 if young else 1.0  # (of depths that shrink with `fine`)
    on_trunk, along, legs = regions(p)
    warp = np.stack([kit.noise(p * 13.0, 61), kit.noise(p * 12.0, 62), kit.noise(p * 14.0, 63)], 1)
    q = p / (0.095 * fine) + warp * 0.6
    q[:, 2] *= 1.25
    crack = kit.smooth(0.16, 0.0, cells(q, 5))
    small = kit.smooth(0.20, 0.0, cells(p / (0.028 * fine) + warp * 0.6, 9))
    weak = 1.0 - 0.4 * flanks(p, part)
    crack, small = crack * weak, small * weak
    h = -0.0030 * fine * crack * kit.smooth(-0.6, 0.3, kit.noise(p * 3.1, 58)) - 0.0016 * fine * small + 0.0022 * kit.noise(p * 26.0, 64) + 0.001 * kit.noise(p * 80.0, 65)
    # creases round the legs
    wob = kit.noise(p * 7.0, 66)
    wide = 2.0 if young else 1.0  # a calf has half as many creases round legs and trunk, and soft ones
    folds = np.maximum(0.0, np.sin((p[:, 2] + 0.035 * wob * S) / (0.062 * fine * wide) * 2 * math.pi)) ** (6 if not young else 3)
    folds = folds / wide
    h = h - 0.006 * fine * folds * legs * kit.smooth(-0.2, 0.4, kit.noise(p * 4.0, 67) + 0.2)
    slack = joints(p)
    drape = np.maximum(0.0, np.sin((p[:, 2] + 0.22 * np.abs(p[:, 1]) + 0.05 * wob * S) / (0.11 * fine) * 2 * math.pi)) ** 4
    h = h - 0.011 * fine * drape * slack
    h = h - 0.0030 * fine * wrinkles(p, fine) * (1 - on_trunk) * weak
    front = facing(p, normal, along)
    s = (along + 0.008 * wob * S) / S
    ring = elephant_body.trunk_rings(s / (1.7 if young else 1.0), front) * (0.55 if young else 1.0)
    fold = np.maximum(0.0, -ring) ** 2  # the big creases, then fine ones between them
    thin = np.maximum(0.0, np.sin(s / 0.029 * 2 * math.pi + 2.4 * np.sin(s * 17.0))) ** 6 * np.clip(0.6 + 0.6 * front, 0.25, 1.0)
    if young:
        thin = thin * 0.25
    h = h * (1 - 0.6 * on_trunk) - (0.0050 * S * fold + 0.0030 * S * thin) * on_trunk
    ear = part == 1
    if ear.any():
        h[ear] = 0.0035 * S * veins(p[ear]) - 0.0012 * crack[ear] - 0.0010 * small[ear] + 0.0018 * kit.noise(p[ear] * np.array((34.0, 34.0, 12.0)), 68)
    # creases that ring the eye
    eye = K["eye"]
    k = S * K["HEAD_K"]
    d = np.linalg.norm((np.stack([np.abs(p[:, 0]), p[:, 1], p[:, 2]], 1) - eye) * np.array((0.6, 0.75, 1.25)), axis=1) / k
    around = kit.smooth(0.17, 0.09, d) * kit.smooth(0.028, 0.045, d) * ((part == 0) | (part == 3) | (part == 4))
    ringed = np.maximum(0.0, np.sin(d / 0.021 * 2 * math.pi + 2.0 * kit.noise(p * 30.0, 71))) ** 4
    h = h * (1 - 0.5 * around) - 0.0045 * fine * ringed * around
    smooth_parts = (part == 2) | (part == 9) | (part == 10) | (part == 11)
    h *= soft
    if young:  # the fuzz: fine grain lying along the back
        h += 0.0007 * kit.noise(p * np.array((420.0, 130.0, 420.0)), 74) * fuzz_places(p, normal, part)
    h[smooth_parts] = 0
    if "sheath" in K:  # the soft creases of the lip where it closes on the ivory
        d, s = tusk_places(p)
        _, shows, r, _ = K["sheath"]
        lip = (part == 0) * kit.smooth(2.4 * r, 1.5 * r, d) * kit.smooth(shows - 0.16 * S, shows - 0.09 * S, s) * kit.smooth(shows + 0.05 * S, shows, s)
        crease = np.maximum(0.0, np.sin(s / (0.030 * S) * 2 * math.pi + 2.2 * kit.noise(p * 24.0, 75))) ** 3
        h = h * (1 - 0.6 * lip) - 0.0045 * S * crease * lip
    tusk = part == 5
    h[tusk] = 0.0004 * kit.noise(p[tusk] * np.array((300, 40, 300)), 69)
    nail = part == 7
    h[nail] = 0.0012 * kit.noise(p[nail] * np.array((70, 70, 260)), 70)
    return h


def fuzz_places(p, normal, part):
    """0..1 on a calf where the short soft hair grows: the top of the head and along the back."""
    K = elephant_body.CURRENT
    S = K["SCALE"]
    # thinning out a long way down the forehead, so that it has no edge
    top = kit.smooth(-0.1, 1.0, normal[:, 2])
    where = np.maximum(kit.smooth(1.0 * S, 1.5 * S, p[:, 1]) * kit.smooth(2.35 * S, 3.15 * S, p[:, 2]) ** 1.5,
                       kit.smooth(2.0 * S, 2.3 * S, p[:, 2]) * kit.smooth(0.9 * S, 0.3 * S, p[:, 1]))
    return top * where * ((part == 0) | (part == 1))


def tusk_places(p):
    """For each point: how far it is from its side's tusk (metres) and how far along the tusk from the root."""
    K = elephant_body.CURRENT
    d, s = np.full(len(p), 1e9), np.zeros(len(p))
    for side in (-1, 1):
        mine = p[:, 0] * side >= 0
        if mine.any():
            line = np.array(K["tusk_line"](side))
            far, share = kit.polyline(p[mine], line)
            d[mine], s[mine] = far, share * np.linalg.norm(np.diff(line, axis=0), axis=1).sum()
    return d, s


def paint(p, normal, part, seed):
    """p, normal (n, 3), part (n) numbered as the kind's PARTS. Returns colour (sRGB), roughness and
    the height for the normal map."""
    K = elephant_body.CURRENT
    S = K["SCALE"]
    fine = S ** 0.5
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    young = K["YOUNG"]
    mild = 0.33 if young else 1.0  # how strong a calf's marks are beside its mother's
    if young:
        fine = S ** 0.5 * 0.5
    height = hair_height(p, normal, part)
    on_trunk, along, legs = regions(p)
    broad = kit.noise(p * 2.3 / fine, seed + 1) * 0.6 + kit.noise(p * 6.0 / fine, seed + 2) * 0.4
    mid = kit.noise(p * 17.0, seed + 3)
    grain = kit.noise(p * 140.0, 7)
    base = np.array((0.400, 0.345, 0.305)) if young else SKIN  # a calf is warmer
    colour = base * (1.0 + (0.10 * broad + 0.05 * mid) * mild + 0.05 * grain)[:, None]
    deep = kit.smooth(-0.0008 * mild, -0.0040 * fine * (mild * 2 if young else 1.0), height)

    soften = 1.0 - 0.3 * flanks(p, part)
    deep = deep * soften
    # red earth: thick on the back, the head and the upper side of everything, up the legs from below,
    # lying in blotches, and on the trunk that throws it
    amount = AMOUNTS.get(seed, 0.7)
    up = kit.smooth(-0.15, 0.85, normal[:, 2])
    head = kit.smooth(1.2 * S, 1.65 * S, y) * kit.smooth(1.7 * S, 2.3 * S, z)
    low = kit.smooth(0.75 * S, 0.05 * S, z)
    patch = kit.smooth(-0.15, 0.55, kit.noise(p * 1.7 / fine, seed + 4) * 0.65 + kit.noise(p * 5.2 / fine, seed + 5) * 0.35)
    dust = amount * (0.30 + 0.55 * up + 0.30 * head + 0.50 * low + 0.34 * patch * mild - 0.10) + 0.10 * mid * mild
    if young:
        dust = 0.20 + 0.38 * dust
    dust = np.clip(dust, 0.0, 0.92)
    red = DUST + (DUST_PALE - DUST) * kit.smooth(-0.2, 0.6, (broad + mid * 0.4) * mild)[:, None]
    colour = colour + (red * (1.0 + 0.07 * grain)[:, None] - colour) * dust[:, None]
    colour = colour * (1.0 - 0.27 * mild * deep)[:, None]  # the cracks stay dark
    creased = np.maximum(wrinkles(p, fine) * (1 - on_trunk), 0.7 * joints(p))

    # wet: below the eyes, about the mouth and at the end of the trunk
    side = np.stack([np.abs(x), y, z], 1)
    eye = K["eye"]
    k = S * K["HEAD_K"]
    streak, t = kit.polyline(side, [eye + np.array((0.0, -0.16, 0.02)) * k, eye + np.array((0.005, -0.20, -0.12)) * k,
                                    eye + np.array((-0.01, -0.17, -0.30)) * k])
    tear, _ = kit.polyline(side, [eye + np.array((0.0, 0.05, -0.03)) * k, eye + np.array((-0.01, 0.10, -0.16)) * k])
    ragged = 0.025 * k * kit.noise(p * 26.0, seed + 6)
    wet = np.maximum(kit.smooth(0.075 * k, 0.02 * k, streak + ragged) * 0.9, kit.smooth(0.035 * k, 0.008 * k, tear + ragged) * 0.75)
    lengths = np.linalg.norm(np.diff(np.array(K["trunk"]), axis=0), axis=1).sum()
    wet = np.maximum(wet, on_trunk * kit.smooth(0.80 * lengths, 0.97 * lengths, along + 0.08 * S * mid))
    mouth = np.linalg.norm(side - np.array(K["headp"]((0.06, 1.95, 1.66))), axis=1)
    wet = np.maximum(wet, kit.smooth(0.20 * k, 0.06 * k, mouth + ragged * 2) * 0.8)
    if young:
        wet *= np.where(on_trunk > 0.5, 0.6, 0.25)
    colour = colour + (WET - colour) * (wet * 0.85)[:, None]
    colour = colour * (1.0 - 0.13 * mild * creased * soften * soften * ((part == 0) | (part == 6)))[:, None]  # dust does not lie in a crease
    skin = colour.copy()

    ear = part == 1
    if ear.any():
        v = veins(p[ear])
        front_face = normal[ear][:, 0] * np.sign(x[ear]) > 0
        hide = colour[ear] * (1.0 + 0.07 * v + 0.10 * kit.noise(p[ear] * 11.0, seed + 11) - 0.12 * small_folds(p[ear]))[:, None]
        # the flap's front carries the dust; behind it, against the neck, the skin stays grey and darker
        hide = np.where(front_face[:, None], hide, hide * 0.55 + SKIN_DARK * 0.45)
        back = (K["hinge"][1] - y[ear]) / k
        edge = kit.smooth(0.72, 1.02, back)
        hide = hide + (np.array((0.36, 0.27, 0.24)) - hide) * (edge * 0.45)[:, None]
        # the fold of the upper rim: a dusty edge with its own shadow under it, seen from the side
        w = (z[ear] - K["hinge"][2]) / K["EAR_SIZE"] + elephant_body.EAR_HINGE[2]
        line = elephant_body.ear_fold_line(np.maximum(back, 0.0))
        lip = kit.smooth(-0.022, 0.0, w - line) * kit.smooth(0.0, 0.25, back)
        under = kit.smooth(-0.085, -0.04, w - line) * kit.smooth(-0.005, -0.028, w - line) * kit.smooth(0.0, 0.25, back)
        hide = hide + (hide * 1.16 + 0.03 - hide) * lip[:, None]
        hide = hide * (1.0 - 0.38 * under * front_face)[:, None]
        colour[ear] = hide
    tusk = part == 5
    if tusk.any():
        root = np.array(K["tusk_line"](1)[0])
        out = np.linalg.norm(side[tusk] - root, axis=1) / (0.9 * k)
        lines = kit.noise(p[tusk] * np.array((260, 22, 260)), seed + 8)
        ivory = IVORY * (1.0 + 0.07 * lines)[:, None]
        stain = kit.smooth(0.55, 0.05, out + 0.15 * kit.noise(p[tusk] * 14.0, seed + 9))
        colour[tusk] = ivory + (np.array((0.40, 0.25, 0.14)) - ivory) * (stain * 0.8)[:, None]
        # the first ten centimetres out of the lip are stained darker
        _, s = tusk_places(p[tusk])
        shows = K["sheath"][1]
        near = kit.smooth(shows + 0.125 * S, shows + 0.075 * S, s + 0.018 * kit.noise(p[tusk] * 45.0, seed + 15))
        colour[tusk] += (np.array((0.235, 0.140, 0.075)) - colour[tusk]) * (near * 0.85)[:, None]
    eyes = part == 2
    if eyes.any():
        # dark amber round a darker pupil; the only light in it is what the sun puts there
        gaze = np.stack([0.93 * np.sign(x[eyes]), np.full(eyes.sum(), 0.37), np.zeros(eyes.sum())], 1)
        pupil = kit.smooth(0.90, 0.95, np.einsum("ij,ij->i", normal[eyes], gaze))
        iris = np.array((0.175, 0.088, 0.028)) * (1.0 + 0.25 * grain[eyes])[:, None]
        colour[eyes] = iris + (np.array((0.028, 0.016, 0.009)) - iris) * pupil[:, None]
    lids = (part == 3) | (part == 4)
    colour[lids] = skin[lids] * (0.78 + 0.10 * kit.noise(p[lids] * 90.0, seed + 12))[:, None]
    nail = part == 7
    if nail.any():
        worn = NAIL * (1.0 + 0.12 * kit.noise(p[nail] * np.array((60, 60, 230)), seed + 10))[:, None]
        colour[nail] = worn + (DUST - worn) * (0.35 * amount + 0.15 * low[nail] * np.maximum(mid[nail], 0))[:, None]
    hair = part == 10
    colour[hair] = np.array((0.075, 0.058, 0.048)) * (1.0 + 0.5 * grain[hair])[:, None]

    rough = 0.86 + 0.04 * mid - 0.22 * wet
    if young:
        # the soft reddish fuzz of head and back, told by its colour and its dullness
        streak = kit.noise(p * np.array((420.0, 120.0, 420.0)), seed + 13)
        down = fuzz_places(p, normal, part) * (0.72 + 0.28 * kit.noise(p * 23.0, seed + 14))
        hair_colour = np.array((0.350, 0.205, 0.125)) * (1.0 + 0.60 * streak)[:, None]
        colour = colour + (hair_colour - colour) * (down * 0.62)[:, None]
        rough = rough + (0.98 - rough) * down
        lash = part == 11
        colour[lash] = np.array((0.045, 0.030, 0.022)) * (1.0 + 0.4 * grain[lash])[:, None]
        rough[lash] = 0.6
    rough[part == 2] = 0.22
    rough[part == 5] = 0.34
    rough[part == 7] = 0.60
    rough[part == 10] = 0.70
    return np.clip(colour, 0, 1), np.clip(rough, 0.05, 1), height
