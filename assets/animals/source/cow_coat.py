"""The hide of a zebu cow, painted from where each texel lies on the standing body: short smooth hair,
one of three colours (see hide), a little dust and mud. Every random number is drawn from the seed before
anything is skipped, and nothing is taken over the texels as a whole."""
import math

import numpy as np

import cow
import kit

HIDE = np.array((0.305, 0.254, 0.218))
WARM = np.array((0.345, 0.262, 0.200))
FACE = np.array((0.335, 0.280, 0.246))
PALE = np.array((0.480, 0.420, 0.368))
WORN = np.array((0.450, 0.392, 0.336))
MUD = np.array((0.470, 0.360, 0.255))
DUSTY = np.array((0.480, 0.388, 0.285))
NOSE = np.array((0.088, 0.078, 0.076))
MUZZLE = np.array((0.285, 0.245, 0.222))
HORN = np.array((0.420, 0.370, 0.300))
BOSS = np.array((0.400, 0.350, 0.285))
TIP = np.array((0.060, 0.048, 0.040))
HOOF = np.array((0.190, 0.165, 0.142))
HAIR = np.array((0.200, 0.163, 0.136))

# one look for each seed: how dark, how red, how much wear, mud and dust
LOOKS = {11: ((1.00, 1.00, 1.00), 0.45, 0.22, 0.45),
         205: ((1.10, 1.10, 1.10), 0.35, 0.30, 0.35),
         977: ((0.90, 0.90, 0.90), 0.30, 0.25, 0.25)}


def look(seed):
    return LOOKS.get(seed, LOOKS[11])


def hide(p, seed):
    """The colour of the hair at each point: red brown, cream with grey shoulders, or black and white."""
    y, z = p[:, 1], p[:, 2]
    if seed == 205:
        grey = np.clip(kit.smooth(0.15, 0.60, y) * kit.smooth(0.75, 1.05, z) * 0.8 + kit.smooth(0.55, 0.30, z) * 0.35, 0, 1)
        return np.array((0.780, 0.730, 0.640)) + (np.array((0.560, 0.520, 0.465)) - np.array((0.780, 0.730, 0.640))) * grey[:, None]
    if seed == 977:
        side = p * np.array((1.0, 1.0, 0.8)) + np.stack([kit.noise(p * 6.0, 311), kit.noise(p * 6.0, 312), kit.noise(p * 6.0, 313)], 1) * 0.05
        white = kit.smooth(-0.02, 0.03, kit.noise(side * 1.9, 977) + 0.30 * kit.smooth(0.95, 0.70, z) - 0.25 * kit.smooth(0.9, 1.1, y))
        return np.array((0.095, 0.080, 0.072)) + (np.array((0.800, 0.770, 0.710)) - np.array((0.095, 0.080, 0.072))) * white[:, None]
    dark = np.clip(kit.smooth(0.70, 0.30, z) * 0.6 + kit.smooth(0.4, 0.9, y) * 0.25, 0, 1)
    return np.array((0.455, 0.255, 0.145)) * (1.0 - 0.35 * dark)[:, None]


def _mix(colour, other, share):
    return colour + (other - colour) * np.clip(share, 0, 1)[:, None]


def head_frame(p):
    rel = p - cow.HEAD_TOP
    return rel @ cow.AXIS, rel @ cow.FACE


def on_head(p):
    s, _ = head_frame(p)
    return kit.smooth(0.0, 0.08, s) * kit.smooth(1.09, 1.17, p[:, 1])


def pad(p):
    """1 on the bare wet nose pad: the front of the muzzle, between and just round the nostrils."""
    s, d = head_frame(p)
    q = np.stack([np.abs(p[:, 0]), p[:, 1], p[:, 2]], 1)
    wob = kit.noise(q * 45.0, 21) * 0.008
    nostril = np.linalg.norm(q - cow.NOSTRIL, axis=1) + wob
    front = kit.smooth(0.478, 0.522, s + wob) * kit.smooth(0.112, 0.082, q[:, 0])
    out = np.maximum(front, kit.smooth(0.064, 0.038, nostril))
    return out * kit.smooth(-0.090, -0.058, d + wob) * on_head(p)


def worn_places(p, seed):
    """0..1 where the hair has rubbed away: ribs, hips, shoulders, elbows, knees, hocks, brow."""
    rng = np.random.default_rng(seed + 3)
    q = np.stack([np.abs(p[:, 0]), p[:, 1], p[:, 2]], 1)
    spots = [((0.36, -0.15, 1.12), 0.36, 0.60), ((0.27, -0.58, 1.27), 0.17, 1.0), ((0.33, 0.55, 1.08), 0.22, 0.90),
             ((0.25, -0.98, 1.16), 0.17, 0.75), ((0.20, 0.56, 0.45), 0.13, 1.0), ((0.19, -0.96, 0.52), 0.13, 0.9),
             ((0.24, 0.40, 0.82), 0.13, 0.8), ((0.0, 0.32, 1.50), 0.22, 0.55), ((0.16, -0.62, 0.85), 0.18, 0.5),
             ((0.0, 1.32, 1.23), 0.16, 0.45)]
    out = np.zeros(len(p))
    warp = np.stack([kit.noise(p * 7.0, seed + 61), kit.noise(p * 7.0, seed + 62), kit.noise(p * 7.0, seed + 63)], 1)
    for centre, radius, much in spots:
        at = np.array(centre) + rng.normal(0, 0.035, 3)
        big = radius * rng.uniform(0.8, 1.25)
        d = np.linalg.norm(q + warp * 0.07 - at, axis=1)
        out = np.maximum(out, much * kit.smooth(big * 1.45, big * 0.25, d))
    blotch = kit.noise(p * 11.0, seed + 64) * 0.55 + kit.noise(p * 34.0, seed + 65) * 0.45
    return np.clip(out * (0.75 + 0.9 * blotch), 0, 1)


def mud_places(p, normal, seed):
    """0..1 of dried pale mud: thick on the lower legs, run into streaks; a little along the belly."""
    q = p + np.stack([kit.noise(p * 9.0, seed + 71), kit.noise(p * 9.0, seed + 72), kit.noise(p * 9.0, seed + 73)], 1) * 0.04
    # drawn out up and down, so that it lies the way it dried and not in round spots
    tall = q * np.array((1.0, 1.0, 0.35))
    patch = kit.noise(tall * 9.0, seed + 74) * 0.60 + kit.noise(tall * 24.0, seed + 75) * 0.30 + kit.noise(p * 60.0, seed + 76) * 0.14
    height = p[:, 2]
    # how much of the noise passes: most of it at the feet, little at the belly, none high up
    level = np.interp(height, [0.0, 0.14, 0.45, 0.66, 0.85, 1.05, 1.30], [-0.55, -0.34, -0.02, 0.22, 0.50, 0.85, 1.0])
    cover = kit.smooth(-0.22, 0.30, patch - level + kit.noise(p * 55.0, seed + 79) * 0.12) * kit.smooth(1.05, 0.20, height) ** 0.35
    return np.clip(cover * (0.80 + 0.35 * kit.noise(p * 30.0, seed + 78)), 0, 1)


def scratches(p, seed):
    """0..1 on thin pale scars across the flanks, shoulders and rump."""
    rng = np.random.default_rng(seed + 9)
    out = np.zeros(len(p))
    warp = np.stack([kit.noise(p * 16.0, seed + 81), kit.noise(p * 16.0, seed + 82)], 1) * 0.012
    at = p[:, 1:3] + warp
    for i in range(34):
        # every random number is drawn before anything is skipped
        start = np.array((rng.uniform(-0.95, 0.75), rng.uniform(0.80, 1.40)))
        way = rng.uniform(-0.6, 0.6)
        long = rng.uniform(0.05, 0.22)
        side = 1.0 if rng.random() < 0.5 else -1.0
        wide = rng.uniform(0.0022, 0.0045)
        strength = rng.uniform(0.45, 1.0)
        end = start + long * np.array((math.cos(way), math.sin(way)))
        near = np.nonzero((p[:, 0] * side > 0.12) & (at[:, 0] > min(start[0], end[0]) - 0.02) & (at[:, 0] < max(start[0], end[0]) + 0.02)
                          & (at[:, 1] > min(start[1], end[1]) - 0.02) & (at[:, 1] < max(start[1], end[1]) + 0.02))[0]
        if not len(near):
            continue
        d, t = kit.segment_distance(at[near], start, end)
        out[near] = np.maximum(out[near], strength * kit.smooth(wide, wide * 0.3, d) * np.sin(np.pi * np.clip(t, 0.05, 0.95)))
    return out


_HORN = []


def horn_places(p):
    """Along the horn from the middle of the boss (0) to the tip (1)."""
    if not _HORN:
        _HORN.append(cow.horn_line()[0])
    q = np.stack([np.abs(p[:, 0]), p[:, 1], p[:, 2]], 1)
    return kit.polyline(q, _HORN[0])[1]


def cracks(p, scale, seed, width=0.11):
    """1 in a network of fine creases."""
    q = p + kit.noise(p * scale * 0.7, seed + 1)[:, None] * (0.5 / scale)
    return kit.smooth(width, 0.0, np.abs(kit.noise(q * scale, seed)))


def paint(p, normal, part, seed):
    """p, normal (n, 3), part (n) numbered as cow.PARTS. Returns colour (sRGB), roughness and
    the height of the surface for the normal map."""
    tone, wear_much, mud_much, dust_much = look(seed)
    pelt = hide(p, seed)
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    body = part == 0
    skinlike = body | (part == 1) | (part == 5)
    patch = kit.noise(p * 4.5, seed + 40) * 0.6 + kit.noise(p * 13.0, seed + 41) * 0.4
    grain = kit.noise(p * 190.0, 5) * 0.6 + kit.noise(p * 80.0, 6) * 0.4

    colour = np.tile(np.ones(3), (len(p), 1)) * pelt
    colour *= (1.0 + 0.09 * patch)[:, None]
    # darker along the neck, legs below and the belly line; a browner cast on the barrel
    colour *= (1.0 - 0.07 * kit.smooth(0.55, 0.95, y) * kit.smooth(0.9, 1.1, z))[:, None]

    # warm brown along the back
    warm = kit.smooth(0.25, 0.85, normal[:, 2]) * kit.smooth(1.05, 1.32, z) * np.clip(0.8 + patch, 0, 1)
    colour = _mix(colour, pelt * 1.05, warm * 0.8 * skinlike)

    wear = worn_places(p, seed) * wear_much
    colour = _mix(colour, np.minimum(pelt * 1.10, 0.9), wear * 0.6 * skinlike)
    # old skin shows as paler and darker speckle where bare
    speck = kit.noise(p * 75.0, seed + 43)
    colour *= (1.0 + 0.10 * speck * np.clip(wear, 0, 1) * skinlike)[:, None]

    # the creases of the hide: dark in the bottom, a little pale on the crest beside them
    relief = cow.relief(p) * body
    colour *= (1.0 + np.clip(12.0 * relief, -0.12, 0.10))[:, None]
    net = cracks(p, 48.0, 301) * 0.7 + cracks(p, 115.0, 303) * 0.4
    colour *= (1.0 - 0.05 * np.clip(net, 0, 1) * skinlike)[:, None]

    scar = scratches(p, seed) * body
    colour = _mix(colour, np.array((0.52, 0.44, 0.37)), scar * 0.12)

    # dust lying on the back and the top of the neck
    dusty = kit.smooth(0.35, 0.92, normal[:, 2]) * kit.smooth(1.12, 1.38, z) * kit.smooth(1.25, 1.05, y)
    dusty = dusty * np.clip(0.60 + 0.8 * patch + 0.35 * kit.noise(p * 40.0, seed + 44), 0, 1) * dust_much
    colour = _mix(colour, DUSTY, dusty * 0.35 * skinlike)

    # ---- the head ----
    head = body & (on_head(p) > 0.001)
    nose = np.zeros(len(p))
    if head.any():
        h = p[head]
        s, d = head_frame(h)
        q = np.stack([np.abs(h[:, 0]), h[:, 1], h[:, 2]], 1)
        c = _mix(colour[head], pelt[head] * 0.94 * (1.0 + 0.16 * kit.noise(q * 30.0, seed + 46))[:, None], on_head(h) * 0.85)
        # warm brown on the forehead, paler grey-brown on the jaw's round and the cheek ridge
        c = _mix(c, pelt[head], kit.smooth(0.30, 0.12, s) * kit.smooth(-0.05, 0.02, d) * 0.7)
        jaw = kit.smooth(0.13, 0.05, np.linalg.norm(q - np.array(cow.head(0.20, -0.165, 0.12)), axis=1))
        ridge = kit.smooth(0.040, 0.012, kit.polyline(q, [cow.head(0.245, -0.050, 0.135), cow.head(0.405, -0.045, 0.108)])[0])
        under = kit.smooth(-0.095, -0.150, d) * kit.smooth(0.15, 0.30, s)
        c = _mix(c, np.minimum(pelt[head] * 1.15, 0.88), np.maximum(np.maximum(jaw * 0.6, ridge * 0.55), under * 0.6))
        # bare dark skin round muzzle and mouth, then the wet black pad
        c = _mix(c, MUZZLE * (1.0 + 0.16 * kit.noise(q * 55.0, 23))[:, None], kit.smooth(0.390, 0.490, s + kit.noise(q * 25.0, 24) * 0.02) * 0.65)
        n = pad(h)
        pebble = cracks(h, 90.0, 305, 0.16)
        c = _mix(c, NOSE * (1.0 + 0.25 * kit.noise(q * 120.0, 25) - 0.35 * pebble)[:, None], n)
        # the lips: a little paler and browner, the mouth a dark slit
        mouth, _ = kit.polyline(q, cow.MOUTH)
        c = _mix(c, PALE, kit.smooth(0.034, 0.013, mouth) * 0.75 * (1.0 - n * 0.6))
        c *= (1.0 - 0.78 * kit.smooth(0.012, 0.005, mouth))[:, None]
        hole = q - cow.NOSTRIL
        long = hole @ cow.NOSTRIL_LONG
        across = np.linalg.norm(hole - long[:, None] * cow.NOSTRIL_LONG, axis=1)
        r = np.sqrt((long / 0.036) ** 2 + (across / 0.022) ** 2)
        c = _mix(c, np.array((0.010, 0.007, 0.006)), kit.smooth(1.15, 0.70, r))
        eye = np.linalg.norm(q - cow.EYE, axis=1)
        # pale bare skin round the eye, dark at the very edge of the socket
        c = _mix(c, PALE, kit.smooth(0.085, 0.045, eye) * 0.55)
        c = _mix(c, np.array((0.155, 0.118, 0.098)), kit.smooth(0.040, 0.030, eye))
        colour[head] = c
        nose[head] = n

    # ---- the ears ----
    ear = part == 1
    if ear.any():
        for side in (-1, 1):
            at = np.nonzero(ear & (np.sign(x) == side))[0]
            if not len(at):
                continue
            base, tip, up, front, across, length = cow.ear_frame(side)
            rel = p[at] - base
            along = rel @ up / length
            wide = rel @ across - 0.040 * np.sin(np.pi * np.clip(along, 0, 1)) * across[2]
            half = np.interp(along, [-0.3, 0.0, 0.2, 0.42, 0.62, 0.80, 0.92, 1.0], [0.032, 0.036, 0.055, 0.072, 0.068, 0.051, 0.030, 0.006])
            inside = kit.smooth(0.05, 0.45, normal[at] @ front)
            strands = kit.noise(p[at] * np.array((300.0, 110.0, 110.0)), seed + 31)
            outside = pelt[at] * 0.86 * (1.0 + 0.25 * strands)[:, None]
            c = _mix(colour[at], outside, kit.smooth(-0.02, 0.18, along))
            fur = np.array((0.560, 0.440, 0.370)) * (1.0 + 0.40 * strands)[:, None]
            fur = _mix(fur, np.array((0.360, 0.250, 0.200)), kit.smooth(0.55, 0.05, np.abs(wide + 0.012) / half) * kit.smooth(0.75, 0.35, along))
            share = inside * kit.smooth(0.02, 0.20, along) * kit.smooth(0.90, 0.60, np.abs(wide) / half + 0.1 * strands)
            c = _mix(c, fur, share)
            colour[at] = _mix(c, pelt[at] * 0.55, np.maximum(kit.smooth(0.74, 0.96, np.abs(wide) / half), kit.smooth(0.86, 0.98, along)) * 0.9)

    fringe = part == 8
    if fringe.any():
        strands = kit.noise(p[fringe] * np.array((420.0, 420.0, 90.0)), seed + 33)
        c = np.array((0.125, 0.100, 0.082)) * tone * (1.0 + 0.5 * strands)[:, None]
        colour[fringe] = _mix(c, np.array((0.22, 0.175, 0.13)), kit.smooth(0.25, 0.65, kit.noise(p[fringe] * 55.0, seed + 34)) * 0.4)

    tail = part == 5
    if tail.any():
        q = p[tail]
        strands = kit.noise(q * np.array((260.0, 260.0, 22.0)), seed + 30)
        tuft = kit.smooth(0.80, 0.70, q[:, 2] + 0.04 * strands)
        hair = np.array((0.110, 0.088, 0.072)) * (0.85 + 0.75 * np.clip(strands, -0.4, 1.0))[:, None]
        hair = _mix(hair, np.array((0.30, 0.235, 0.165)), kit.smooth(0.45, 0.75, strands) * kit.smooth(0.56, 0.42, q[:, 2]))
        colour[tail] = _mix(colour[tail], hair, tuft)

    # ---- mud, over the hide, the tail's hair and the hooves ----
    mud = mud_places(p, normal, seed) * mud_much
    mud[(part == 2) | (part == 6) | (part == 7) | (part == 4) | (part == 1) | (part == 8)] = 0
    mud *= 1.0 - kit.smooth(0.0, 0.5, on_head(p))
    dried = cracks(p, 70.0, 307, 0.10)
    mud_colour = MUD * (1.0 + 0.16 * kit.noise(p * 28.0, seed + 45) + 0.10 * grain - 0.30 * dried)[:, None]
    colour = _mix(colour, mud_colour, mud * np.where(tail, 0.45, 0.84))

    # hair: sparse dark strands over the skin
    hairy = skinlike & (nose < 0.5)
    f = flow(p, normal, part)
    q = p - f * (np.einsum("ij,ij->i", p, f) * 0.86)[:, None]
    strand = kit.noise(q * 240.0, 94)
    cover = kit.smooth(0.18, 0.55, strand) * (1.0 - np.clip(wear * 1.1 + mud, 0, 1))
    colour = _mix(colour, pelt * 0.72, cover * 0.30 * hairy)
    colour *= (1.0 + 0.075 * grain * (nose < 0.5))[:, None]

    # ---- horns ----
    rough_horn = np.zeros(len(p))
    horns = part == 4
    if horns.any():
        h = p[horns]
        t = horn_places(h) + kit.noise(h * 30.0, seed + 90) * 0.02
        q = np.stack([np.abs(h[:, 0]), h[:, 1], h[:, 2]], 1)
        c = np.tile(HORN * (0.6 + 0.4 * tone[0]), (len(h), 1))
        along, around = cow.horn_coords(q)
        fibres = kit.noise(np.stack([along * 9.0, np.cos(around) * 9.0, np.sin(around) * 9.0], 1), 95)
        c *= (1.0 + 0.12 * fibres + 0.07 * np.sin(t * 2 * np.pi * 17) * kit.smooth(0.62, 0.30, t)
              + 0.12 * kit.noise(q * 24.0, seed + 91))[:, None]
        boss = kit.smooth(0.42, 0.20, t)
        flake = kit.smooth(-0.25, 0.45, kit.noise(q * 30.0, seed + 92) + 0.4 * kit.noise(q * 90.0, seed + 93))
        c = _mix(c, BOSS * (1.0 + 0.10 * kit.noise(q * 60.0, 96))[:, None], boss * (0.40 + 0.40 * flake))
        c = _mix(c, np.array((0.150, 0.118, 0.092)), cow.horn_furrows(along, around) * 0.40)
        c = _mix(c, TIP, kit.smooth(0.62, 0.88, t))
        c *= (1.0 - 0.45 * kit.smooth(0.016, 0.0, q[:, 0]))[:, None]
        colour[horns] = c
        rough_horn[horns] = 0.82 * boss + (1 - boss) * (0.55 - 0.30 * kit.smooth(0.55, 0.85, t))

    hooves = part == 3
    if hooves.any():
        h = p[hooves]
        c = HOOF * (1 + 0.28 * kit.noise(h * np.array((170.0, 170.0, 26.0)), seed) + 0.12 * np.sin(h[:, 2] / 0.011 * 2 * np.pi))[:, None]
        colour[hooves] = _mix(c, MUD * 0.85, mud[hooves] * kit.smooth(0.01, 0.06, h[:, 2]) * 0.55)

    eyes = part == 2
    if eyes.any():
        glint = np.stack([0.80 * np.sign(p[eyes][:, 0]), np.full(eyes.sum(), 0.38), np.full(eyes.sum(), 0.47)], 1)
        lit = kit.smooth(0.958, 0.988, np.einsum("ij,ij->i", normal[eyes], glint / np.linalg.norm(glint, axis=1)[:, None]))
        ball = np.array((0.035, 0.018, 0.010))
        colour[eyes] = ball + (np.array((0.95, 0.96, 1.0)) - ball) * lit[:, None] * 0.45
    colour[part == 7] = (0.255, 0.200, 0.170)
    lids = part == 6
    if lids.any():
        colour[lids] = np.array((0.265, 0.215, 0.182)) * (1.0 + 0.25 * kit.noise(p[lids] * 110.0, 97))[:, None]

    rough = np.full(len(p), 0.70)
    rough -= 0.10 * np.clip(wear, 0, 1) * skinlike
    rough = rough + (0.92 - rough) * np.clip(mud + dusty * 0.6, 0, 1)
    rough = rough + (0.24 + 0.08 * kit.noise(p * 90.0, 98) - rough) * nose
    rough += 0.04 * patch
    rough[eyes] = 0.07
    rough[part == 7] = 0.35
    rough[lids] = 0.55
    rough[horns] = rough_horn[horns]
    rough[hooves] = 0.48
    rough[(tail & (z < 0.75)) | fringe] = 0.68

    height = hair_height(p, normal, part)
    return np.clip(colour, 0, 1), np.clip(rough, 0.05, 1), height


def flow(p, normal, part):
    """Which way the hair lies: back along the trunk and neck, down the legs, down the face."""
    y, z = p[:, 1], p[:, 2]
    along = np.tile(np.array((0.0, -0.92, -0.39)), (len(p), 1))
    down = np.array((0.0, -0.1, -1.0))
    legs = kit.smooth(0.90, 0.62, z)[:, None]
    along = along + (down - along) * legs
    neck = (kit.smooth(0.55, 0.75, y) * kit.smooth(0.90, 1.05, z))[:, None]
    along = along + (np.array((0.0, -0.75, -0.65)) - along) * neck
    head = on_head(p)[:, None]
    along = along + (cow.AXIS - along) * head
    along[(part == 5)] = down
    along[(part == 8)] = down
    along -= normal * np.einsum("ij,ij->i", along, normal)[:, None]
    return along / np.maximum(np.linalg.norm(along, axis=1), 1e-6)[:, None]


def fur_length(p, normal, part):
    """0..1 of the kind's longest hair (see animal_model.gd): a very short thin coat, longer along the
    nape and belly, long on the ears' edges and the tail's tuft."""
    y, z = p[:, 1], p[:, 2]
    body = part == 0
    long = np.full(len(p), 0.17)
    long += 0.20 * kit.smooth(-0.3, -0.85, normal[:, 2]) * kit.smooth(0.55, 0.75, z)
    long += 0.18 * kit.smooth(0.06, 0.0, np.abs(p[:, 0])) * kit.smooth(0.6, 0.9, normal[:, 2]) * (y > 0.1) * (y < 1.1)
    long += (0.10 - long) * kit.smooth(0.65, 0.40, z)
    long *= 1.0 - 0.55 * worn_places(p, 11)
    head = body & (on_head(p) > 0.5)
    if head.any():
        s, _ = head_frame(p[head])
        face = np.interp(s, (0.0, 0.15, 0.32, 0.42, 0.50), (0.22, 0.13, 0.08, 0.02, 0.0))
        q = np.stack([np.abs(p[head, 0]), y[head], z[head]], 1)
        face *= kit.smooth(0.030, 0.050, np.linalg.norm(q - cow.EYE, axis=1))
        face *= kit.smooth(0.006, 0.016, kit.polyline(q, cow.MOUTH)[0])
        long[head] = face * (1.0 - pad(p[head]))
    long[part == 1] = 0.28
    long[part == 8] = 0.7
    tail = part == 5
    long[tail] = 0.20 + 0.80 * kit.smooth(0.82, 0.66, z[tail])
    for bare in (2, 3, 4, 6, 7):
        long[part == bare] = 0
    return np.clip(long, 0, 1)


def fur_flow(p, normal):
    return flow(p, normal, np.zeros(len(p), int))


def hair_height(p, normal, part):
    """Metres. Creased leathery hide with short strands; rough boss, ringed horn, pebbled nose."""
    f = flow(p, normal, part)
    a = np.einsum("ij,ij->i", p, f)
    q = p - f * (a * 0.84)[:, None]
    nose = pad(p)
    h = kit.noise(q * 170.0, 90) * 0.00034 + kit.noise(q * 370.0, 91) * 0.00016
    # leathery creases, deeper on the neck where the hide hangs in folds
    neck = kit.smooth(0.50, 0.75, p[:, 1]) * kit.smooth(0.75, 0.95, p[:, 2])
    h -= cracks(p, 48.0, 301) * (0.00015 + 0.0003 * neck)
    h += kit.noise(p * 24.0, 92) * 0.0004
    h = h * (1 - nose)
    h += (kit.noise(p * 130.0, 99) * 0.00035 - cracks(p, 90.0, 305, 0.16) * 0.0007) * nose
    h += cow.relief(p) * (part == 0)
    h[(part == 2) | (part == 6) | (part == 7)] = 0
    hooves = part == 3
    h[hooves] = kit.noise(p[hooves] * np.array((260, 260, 40)), 93) * 0.0004 + np.sin(p[hooves, 2] / 0.011 * 2 * np.pi) * 0.0003
    horns = part == 4
    if horns.any():
        o = p[horns]
        t = horn_places(o)
        m = np.stack([np.abs(o[:, 0]), o[:, 1], o[:, 2]], 1)
        boss = kit.smooth(0.45, 0.20, t)
        along, around = cow.horn_coords(m)
        fibres = kit.noise(np.stack([along * 9.0, np.cos(around) * 9.0, np.sin(around) * 9.0], 1), 95)
        h[horns] = (fibres * 0.0005 * kit.smooth(0.85, 0.55, t) - cow.horn_furrows(along, around) * 0.0030
                    + kit.noise(m * 95.0, 100) * 0.0012 * boss)
    return h
