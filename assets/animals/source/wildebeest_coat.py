"""The white-bearded wildebeest's coat, painted from where each texel lies on the standing body: slate grey hair
with a brown cast, dark upright brindles over neck, shoulder and ribs, a black face, black mane and tail, a pale
beard, tawny legs. A seed moves the brindles and the tone, so that each animal has its own coat."""
import numpy as np

import kit
import wildebeest

SLATE = np.array((0.425, 0.400, 0.375))
BROWN = np.array((0.430, 0.345, 0.265))
PALE = np.array((0.535, 0.505, 0.465))
BRINDLE = np.array((0.185, 0.150, 0.125))
BLACK = np.array((0.090, 0.075, 0.068))
BROW = np.array((0.265, 0.185, 0.125))
TAWNY = np.array((0.450, 0.340, 0.235))
CREAM = np.array((0.800, 0.745, 0.625))
HORN = np.array((0.215, 0.180, 0.150))
TIP = np.array((0.055, 0.045, 0.040))
HOOF = np.array((0.120, 0.105, 0.095))
DUST = np.array((0.560, 0.440, 0.310))

# one look for each seed: the tone, how brown, how strong the brindles, how dusty
LOOKS = {11: ((1.00, 1.00, 1.00), 0.20, 0.72, 0.30), 205: ((0.84, 0.85, 0.89), 0.05, 0.85, 0.20), 977: ((1.08, 1.02, 0.95), 0.50, 0.62, 0.50)}


def _mix(colour, other, share):
    return colour + (other - colour) * np.clip(share, 0, 1)[:, None]


def head_frame(p):
    rel = p - wildebeest.HEAD_TOP
    return rel @ wildebeest.AXIS / wildebeest.LONGER, rel @ wildebeest.FACE


def brindles(p, seed):
    """0..1 in the dark upright bands: crowded on the neck, wide apart on the ribs, gone before the hip."""
    warp = np.stack([kit.noise(p * 3.2, seed + 11), kit.noise(p * 3.2, seed + 12)], 1)
    y = p[:, 1] + 0.30 * (p[:, 2] - 1.0) * kit.smooth(0.35, 0.65, p[:, 1]) + 0.022 * warp[:, 0] + 0.010 * kit.noise(p * 11.0, seed + 13)
    # how many bands lie behind a place: they draw together toward the head
    at = np.linspace(-0.6, 1.2, 181)
    count = np.concatenate([[0], np.cumsum(np.interp(at[1:], [-0.4, 0.2, 0.9], [13.0, 18.0, 25.0]) * 0.01)])
    band = 0.5 + 0.5 * np.cos(2 * np.pi * np.interp(y, at, count))
    # no two are equally broad or dark, and each is broken along its length
    which = np.round(np.interp(y, at, count))
    own = 0.5 + 0.5 * np.sin(which * 12.9898 + seed)
    broken = kit.smooth(-0.55, 0.10, kit.noise(np.stack([which * 3.7, p[:, 2] * 5.5, np.sign(p[:, 0]) * 2.0], 1), seed + 14) + 0.25 * own)
    edge = 0.60 - 0.24 * own
    strand = 0.10 * kit.noise(p * np.array((90.0, 130.0, 26.0)), seed + 15)
    where = kit.smooth(-0.34, 0.06, p[:, 1]) * kit.smooth(0.70, 0.90, p[:, 2] + 0.10 * warp[:, 1]) * (1 - wildebeest.on_head(p))
    return kit.smooth(edge, edge + 0.26, band + strand) * (0.55 + 0.45 * own) * broken * where


def paint(p, normal, part, seed):
    """p, normal (n, 3), part (n) numbered as wildebeest.PARTS. Returns colour (sRGB), roughness and the height of
    the surface for the normal map."""
    tone, brown, strong, dusty = LOOKS.get(seed, LOOKS[11])
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    body = part == 0
    patch = kit.noise(p * 4.5, seed + 40) * 0.6 + kit.noise(p * 13.0, seed + 41) * 0.4
    grain = kit.noise(p * 190.0, 5) * 0.6 + kit.noise(p * 80.0, 6) * 0.4

    colour = np.tile(SLATE * tone, (len(p), 1)) * (1.0 + 0.16 * patch)[:, None]
    colour = _mix(colour, BROWN * tone, (brown + 0.35 * patch) * kit.smooth(0.95, 1.20, z))
    # a silver sheen on the ribs and rump, darker under the belly
    colour = _mix(colour, PALE * tone, 0.45 * kit.smooth(0.95, 1.10, z + 0.06 * patch) * kit.smooth(0.25, -0.25, y))
    colour *= (1.0 - 0.34 * kit.smooth(-0.1, -0.9, normal[:, 2]) * kit.smooth(0.50, 0.62, z))[:, None]
    # the legs are tawny, browner behind
    colour = _mix(colour, TAWNY * tone * (1.0 + 0.12 * patch)[:, None], kit.smooth(0.80, 0.56, z + 0.05 * patch) * 0.85)
    colour = _mix(colour, BRINDLE * tone, brindles(p, seed) * strong * body)
    colour = _mix(colour, BLACK, 0.55 * body * kit.smooth(0.060, 0.020, np.abs(x)) * kit.smooth(0.55, 0.90, normal[:, 2]) * kit.smooth(-0.1, 0.25, y))
    colour = _mix(colour, DUST, dusty * 0.5 * kit.smooth(0.45, 0.95, normal[:, 2]) * np.clip(0.5 + patch, 0, 1) * body)

    nose = np.zeros(len(p))
    here = body & (wildebeest.on_head(p) > 0.001)
    if here.any():
        h = p[here]
        s, d = head_frame(h)
        q = np.stack([np.abs(h[:, 0]), h[:, 1], h[:, 2]], 1)
        wob = 0.02 * kit.noise(q * 22.0, seed + 46)
        face = np.tile(BLACK, (len(h), 1)) * (1.0 + 0.25 * kit.noise(q * 30.0, seed + 47))[:, None]
        face = _mix(face, BROW * tone, kit.smooth(0.19, 0.08, s + wob) * kit.smooth(-0.07, 0.0, d) * 0.9)  # the brown brow
        face = _mix(face, SLATE * tone * 0.72, kit.smooth(-0.075, -0.115, d + wob) * kit.smooth(0.33, 0.20, s))  # the jaw's round
        c = _mix(colour[here], face, kit.smooth(0.10, 0.75, wildebeest.on_head(h) + 2.0 * wob))
        n = kit.smooth(0.470, 0.500, s + wob * 0.5) * kit.smooth(-0.075, -0.055, d)
        c = _mix(c, np.array((0.070, 0.062, 0.062)) * (1.0 + 0.25 * kit.noise(q * 120.0, 25))[:, None], n)
        mouth, _ = kit.polyline(q, wildebeest.MOUTH)
        c = _mix(c, np.array((0.21, 0.185, 0.17)), kit.smooth(0.026, 0.010, mouth) * 0.6)
        c *= (1.0 - 0.75 * kit.smooth(0.010, 0.004, mouth))[:, None]
        hole = q - wildebeest.NOSTRIL
        long = hole @ wildebeest.NOSTRIL_LONG
        across = np.linalg.norm(hole - long[:, None] * wildebeest.NOSTRIL_LONG, axis=1)
        c = _mix(c, np.array((0.012, 0.008, 0.008)), kit.smooth(1.15, 0.75, np.sqrt((long / 0.030) ** 2 + (across / 0.019) ** 2)))
        eye = np.linalg.norm(q - wildebeest.EYE, axis=1)
        c = _mix(c, np.array((0.060, 0.048, 0.042)), kit.smooth(0.046, 0.032, eye))
        colour[here] = c
        nose[here] = n

    ear = part == 1
    if ear.any():
        e = p[ear]
        far_ = np.clip((np.abs(e[:, 0]) - wildebeest.EAR_BASE[0]) / (wildebeest.EAR_TIP[0] - wildebeest.EAR_BASE[0]), 0, 1)
        strands = kit.noise(e * np.array((110.0, 300.0, 300.0)), seed + 31)
        c = SLATE * tone * 0.82 * (1.0 + 0.25 * strands)[:, None]
        inside = kit.smooth(0.25, 0.65, normal[ear, 1])
        c = _mix(c, np.array((0.34, 0.285, 0.24)) * (1.0 + 0.35 * strands)[:, None], inside)
        colour[ear] = _mix(c, BLACK * 1.3, kit.smooth(0.80, 1.0, far_) * 0.8)

    for n, tint, tips, scale in ((5, BLACK, BROW * 0.8, (260.0, 260.0, 22.0)), (8, BLACK, BROW, (60.0, 300.0, 40.0)), (9, CREAM, CREAM * 1.1, (220.0, 300.0, 24.0))):
        hair = part == n
        if hair.any():
            strands = kit.noise(p[hair] * np.array(scale), seed + 30 + n)
            c = tint * (1.0 + (0.20 if n == 9 else 0.55) * strands)[:, None]
            colour[hair] = _mix(c, tips, kit.smooth(0.35, 0.75, strands) * 0.5)
    dock = (part == 5) & (z > 0.80)
    colour[dock] = _mix(colour[dock], SLATE * tone * 0.8, kit.smooth(0.88, 1.02, z[dock]))
    root = part == 9  # the beard darkens where it grows out of the throat
    colour[root] = _mix(colour[root], PALE * tone, kit.smooth(0.05, 0.0, np.abs(z[root] - np.interp(y[root], [0.60, 0.78, 0.97, 1.055], [0.92, 1.05, 1.10, 1.11]))) * 0.6)

    # hair strands over all the coat
    f = flow(p, normal, part)
    q = p - f * (np.einsum("ij,ij->i", p, f) * 0.86)[:, None]
    coat = body | ear
    colour *= (1.0 + (0.17 * kit.noise(q * 240.0, 94) + 0.06 * grain) * coat * (nose < 0.5))[:, None]

    horns = part == 4
    if horns.any():
        h = p[horns]
        q = np.stack([np.abs(h[:, 0]), h[:, 1], h[:, 2]], 1)
        along, around = wildebeest.horn_coords(q)
        c = HORN * (1.0 + 0.16 * kit.noise(q * 24.0, seed + 91) + 0.12 * kit.noise(np.stack([along * 9.0, np.cos(around) * 9.0, np.sin(around) * 9.0], 1), 95))[:, None]
        c = _mix(c, np.array((0.30, 0.255, 0.21)), kit.smooth(0.30, 0.08, along) * 0.6)
        c = _mix(c, np.array((0.110, 0.090, 0.075)), wildebeest.horn_furrows(along, around) * 0.45)
        colour[horns] = _mix(c, TIP, kit.smooth(0.55, 0.85, along))
    hooves = part == 3
    if hooves.any():
        h = p[hooves]
        c = HOOF * (1 + 0.28 * kit.noise(h * np.array((170.0, 170.0, 26.0)), seed))[:, None]
        colour[hooves] = _mix(c, DUST * 0.8, kit.smooth(0.045, 0.0, h[:, 2]) * 0.4)
    eyes = part == 2
    if eyes.any():
        glint = np.stack([0.80 * np.sign(p[eyes][:, 0]), np.full(eyes.sum(), 0.38), np.full(eyes.sum(), 0.47)], 1)
        lit = kit.smooth(0.958, 0.988, np.einsum("ij,ij->i", normal[eyes], glint / np.linalg.norm(glint, axis=1)[:, None]))
        ball = np.array((0.035, 0.020, 0.012))
        colour[eyes] = ball + (np.array((0.95, 0.96, 1.0)) - ball) * lit[:, None] * 0.45
    colour[(part == 6) | (part == 7)] = (0.085, 0.070, 0.062)

    rough = np.full(len(p), 0.74) + 0.04 * patch
    rough = rough + (0.34 - rough) * nose
    rough[eyes] = 0.07
    rough[part == 7] = 0.35
    rough[part == 6] = 0.55
    if horns.any():
        rough[horns] = 0.72 - 0.36 * kit.smooth(0.35, 0.80, along)
    rough[hooves] = 0.50
    rough[(part == 5) | (part == 8)] = 0.60
    rough[part == 9] = 0.80
    return np.clip(colour, 0, 1), np.clip(rough, 0.05, 1), hair_height(p, normal, part)


def flow(p, normal, part):
    """Which way the hair lies: back along the trunk and neck, down the legs, down the face."""
    y, z = p[:, 1], p[:, 2]
    along = np.tile(np.array((0.0, -0.92, -0.39)), (len(p), 1))
    down = np.array((0.0, -0.1, -1.0))
    along = along + (down - along) * kit.smooth(0.90, 0.62, z)[:, None]
    along = along + (np.array((0.0, -0.75, -0.65)) - along) * (kit.smooth(0.50, 0.70, y) * kit.smooth(0.90, 1.05, z))[:, None]
    along = along + (wildebeest.AXIS - along) * wildebeest.on_head(p)[:, None]
    along[(part == 5) | (part == 8) | (part == 9)] = down
    ear = part == 1
    along[ear] = np.stack([np.sign(p[ear, 0]), np.zeros(ear.sum()), np.full(ear.sum(), -0.35)], 1)
    along -= normal * np.einsum("ij,ij->i", along, normal)[:, None]
    return along / np.maximum(np.linalg.norm(along, axis=1), 1e-6)[:, None]


def fur_length(p, normal, part):
    """0..1 of the kind's longest hair (see animal_model.gd): short and sleek, longer under the throat, long on the
    tail, mane and beard."""
    y, z = p[:, 1], p[:, 2]
    body = part == 0
    long = np.full(len(p), 0.24)
    long += 0.30 * kit.smooth(0.55, 0.75, y) * kit.smooth(-0.2, -0.8, normal[:, 2]) * (1 - wildebeest.on_head(p))
    long += (0.12 - long) * kit.smooth(0.65, 0.40, z)
    here = body & (wildebeest.on_head(p) > 0.5)
    if here.any():
        s, _ = head_frame(p[here])
        face = np.interp(s, (0.0, 0.15, 0.32, 0.42, 0.49), (0.30, 0.20, 0.16, 0.05, 0.0))
        q = np.stack([np.abs(p[here, 0]), y[here], z[here]], 1)
        face *= kit.smooth(0.028, 0.046, np.linalg.norm(q - wildebeest.EYE, axis=1))
        long[here] = face * kit.smooth(0.005, 0.014, kit.polyline(q, wildebeest.MOUTH)[0])
    long[part == 1] = 0.25
    tail = part == 5
    long[tail] = 0.20 + 0.80 * kit.smooth(0.92, 0.74, z[tail])
    long[(part == 8) | (part == 9)] = 1.0
    for bare in (2, 3, 4, 6, 7):
        long[part == bare] = 0
    return np.clip(long, 0, 1)


def fur_flow(p, normal):
    return flow(p, normal, np.zeros(len(p), int))


def hair_height(p, normal, part):
    """Metres. Short lying hair, long strands on mane, beard and tail, ringed horns."""
    f = flow(p, normal, part)
    q = p - f * (np.einsum("ij,ij->i", p, f) * 0.84)[:, None]
    nose = wildebeest.on_head(p) * kit.smooth(0.47, 0.50, head_frame(p)[0])
    h = (kit.noise(q * 170.0, 90) * 0.00034 + kit.noise(q * 370.0, 91) * 0.00018) * (1 - nose)
    h += kit.noise(p * 130.0, 99) * 0.0003 * nose
    h += wildebeest.relief(p) * (part == 0)
    strands = (part == 5) | (part == 8) | (part == 9)
    h[strands] *= 4.0
    h[(part == 2) | (part == 6) | (part == 7)] = 0
    hooves = part == 3
    h[hooves] = kit.noise(p[hooves] * np.array((260, 260, 40)), 93) * 0.0004
    horns = part == 4
    if horns.any():
        m = np.stack([np.abs(p[horns, 0]), p[horns, 1], p[horns, 2]], 1)
        along, around = wildebeest.horn_coords(m)
        h[horns] = -wildebeest.horn_furrows(along, around) * 0.0018 + kit.noise(m * 95.0, 100) * 0.0006
    return h
