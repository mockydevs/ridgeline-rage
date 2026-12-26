"""The warthog's hide, painted from where each texel lies on the standing body: grey-brown skin under
sparse pale bristles, red-brown dust and dried mud from wallowing, a dark mane, pale whiskers, ivory
tusks. Every random number is drawn from the seed before anything is skipped, and nothing is taken
over the texels as a whole: the coat is painted a piece at a time and the pieces must join."""
import numpy as np

import kit
import warthog

HIDE = np.array((0.424, 0.359, 0.307))
BACK = np.array((0.339, 0.282, 0.237))
BELLY = np.array((0.514, 0.443, 0.375))
PALE = np.array((0.616, 0.548, 0.469))
DUST = np.array((0.520, 0.350, 0.230))
MUD = np.array((0.540, 0.430, 0.315))
DARK = np.array((0.254, 0.215, 0.186))
NOSE = np.array((0.299, 0.258, 0.232))
IVORY = np.array((0.800, 0.745, 0.610))
STAIN = np.array((0.470, 0.350, 0.200))
HOOF = np.array((0.170, 0.145, 0.125))
BRISTLE = np.array((0.560, 0.490, 0.400))
MANE = np.array((0.150, 0.120, 0.100))
MANE_TIP = np.array((0.300, 0.240, 0.180))

# one look for each seed: how light, how much red dust, how much mud
LOOKS = {11: ((1.00, 1.00, 1.00), 0.85, 0.75),
         205: ((0.90, 0.91, 0.93), 0.50, 1.00),
         977: ((1.08, 1.02, 0.96), 1.15, 0.55)}


def look(seed):
    return LOOKS.get(seed, LOOKS[11])


def _mix(colour, other, share):
    return colour + (other - colour) * np.clip(share, 0, 1)[:, None]


def head_frame(p):
    rel = p - warthog.HEAD_TOP
    return rel @ warthog.AXIS, rel @ warthog.FACE


def on_head(p):
    s, _ = head_frame(p)
    return kit.smooth(0.0, 0.05, s) * kit.smooth(0.41, 0.45, p[:, 1])


def disc(p):
    """1 on the bare front of the snout's disc."""
    s, _ = head_frame(p)
    return kit.smooth(0.378, 0.392, s + kit.noise(p * 80.0, 21) * 0.004) * on_head(p)


def cracks(p, scale, seed, width=0.11):
    """1 in a network of fine creases."""
    q = p + kit.noise(p * scale * 0.7, seed + 1)[:, None] * (0.5 / scale)
    return kit.smooth(width, 0.0, np.abs(kit.noise(q * scale, seed)))


def mud_places(p, seed):
    """0..1 of dried mud: thick on the lower legs and belly, in streaks up the flanks."""
    q = p + np.stack([kit.noise(p * 12.0, seed + 71), kit.noise(p * 12.0, seed + 72), kit.noise(p * 12.0, seed + 73)], 1) * 0.03
    tall = q * np.array((1.0, 1.0, 0.40))
    patch = kit.noise(tall * 13.0, seed + 74) * 0.60 + kit.noise(tall * 34.0, seed + 75) * 0.30 + kit.noise(p * 90.0, seed + 76) * 0.14
    level = np.interp(p[:, 2], [0.0, 0.08, 0.22, 0.34, 0.44, 0.56, 0.70], [-0.50, -0.30, -0.02, 0.18, 0.40, 0.72, 1.0])
    return kit.smooth(-0.22, 0.30, patch - level) * kit.smooth(0.70, 0.15, p[:, 2]) ** 0.35


def paint(p, normal, part, seed):
    """p, normal (n, 3), part (n) numbered as warthog.PARTS. Returns colour (sRGB), roughness and
    the height of the surface for the normal map."""
    tone, dust_much, mud_much = look(seed)
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    body = part == 0
    skinlike = body | (part == 1) | (part == 5)
    patch = kit.noise(p * 9.0, seed + 40) * 0.6 + kit.noise(p * 26.0, seed + 41) * 0.4
    grain = kit.noise(p * 300.0, 5) * 0.6 + kit.noise(p * 130.0, 6) * 0.4

    colour = np.tile(HIDE * tone, (len(p), 1))
    colour *= (1.0 + 0.20 * patch)[:, None]
    colour = _mix(colour, BACK * tone, kit.smooth(0.3, 0.9, normal[:, 2]) * kit.smooth(0.48, 0.60, z))
    colour = _mix(colour, BELLY * tone, kit.smooth(-0.25, -0.85, normal[:, 2]) * kit.smooth(0.22, 0.34, z))
    speck = kit.noise(p * 130.0, seed + 43)
    colour *= (1.0 + 0.16 * speck * skinlike)[:, None]

    # creases: dark in the bottom, a little pale beside them
    relief = warthog.relief(p) * body
    colour *= (1.0 + np.clip(30.0 * relief, -0.16, 0.10))[:, None]
    net = cracks(p, 80.0, 301) * 0.7 + cracks(p, 190.0, 303) * 0.4
    colour *= (1.0 - 0.15 * np.clip(net, 0, 1) * skinlike)[:, None]

    # red earth on the back and sides, where it rolled
    red = kit.smooth(-0.45, 0.35, kit.noise(p * 7.0, seed + 44) + 0.5 * kit.noise(p * 21.0, seed + 45) + 0.35 * normal[:, 2])
    red = red * np.clip(0.75 + 0.6 * kit.noise(p * 60.0, seed + 46), 0, 1) * dust_much
    colour = _mix(colour, DUST * (1.0 + 0.10 * grain)[:, None], red * 0.55 * skinlike)

    # ---- the head ----
    head = body & (on_head(p) > 0.001)
    nose = np.zeros(len(p))
    if head.any():
        h = p[head]
        s, d = head_frame(h)
        q = np.stack([np.abs(h[:, 0]), h[:, 1], h[:, 2]], 1)
        c = colour[head]
        # the dark face stripe down the middle, pale lower jaw
        c = _mix(c, DARK * tone, kit.smooth(0.075, 0.025, q[:, 0] + kit.noise(q * 40.0, seed + 47) * 0.015) * kit.smooth(-0.02, 0.01, d) * 0.55)
        c = _mix(c, PALE * tone, kit.smooth(-0.092, -0.115, d) * kit.smooth(0.08, 0.16, s) * 0.8)
        # dark round the eye
        eye = np.linalg.norm(q - warthog.EYE, axis=1)
        c = _mix(c, DARK * tone, kit.smooth(0.040, 0.014, eye) * 0.45)
        c = _mix(c, PALE * tone, kit.smooth(0.034, 0.024, eye) * kit.smooth(0.012, 0.019, eye) * 0.45)
        # warts: darker, rough, paler at their ends
        for a, b, r in ((warthog.head(0.165, -0.050, 0.085), warthog.head(0.172, -0.036, 0.152), 0.045),
                        (warthog.head(0.274, -0.036, 0.062), warthog.head(0.278, -0.022, 0.100), 0.026)):
            d_w, t = kit.segment_distance(q, np.array(a), np.array(b))
            wart = kit.smooth(r * 1.15, r * 0.6, d_w)
            c = _mix(c, DARK * 1.15 * tone, wart * 0.60)
            c = _mix(c, PALE * tone, wart * kit.smooth(0.55, 1.0, t) * 0.55)
        # the bare disc, its rim and the nostrils
        n = disc(h)
        pebble = cracks(h, 170.0, 305, 0.18)
        c = _mix(c, NOSE * (1.0 + 0.20 * kit.noise(q * 190.0, 25) - 0.28 * pebble)[:, None], np.maximum(n, kit.smooth(0.330, 0.375, s) * 0.55))
        hole = np.linalg.norm(q - warthog.NOSTRIL, axis=1)
        c = _mix(c, np.array((0.035, 0.022, 0.018)), kit.smooth(0.020, 0.010, hole))
        mouth, _ = kit.polyline(q, warthog.MOUTH)
        c = _mix(c, DARK, kit.smooth(0.016, 0.007, mouth) * 0.8)
        c *= (1.0 - 0.55 * kit.smooth(0.007, 0.002, mouth))[:, None]
        colour[head] = c
        nose[head] = n

    # ---- the ears: dark edged, pale hair inside ----
    ear = part == 1
    if ear.any():
        for side in (-1, 1):
            at = np.nonzero(ear & (np.sign(x) == side))[0]
            if not len(at):
                continue
            base, tip, up, front, across, length = warthog.ear_frame(side)
            rel = p[at] - base
            along = rel @ up / length
            wide = np.abs(rel @ across) / np.interp(along, [-0.2, 0.0, 0.25, 0.5, 0.72, 0.9, 1.0], [0.017, 0.022, 0.035, 0.036, 0.024, 0.011, 0.004])
            inside = kit.smooth(0.05, 0.45, normal[at] @ front) * kit.smooth(0.05, 0.25, along)
            strands = kit.noise(p[at] * np.array((500.0, 180.0, 180.0)), seed + 31)
            c = _mix(colour[at], BACK * tone, kit.smooth(0.0, 0.25, along) * 0.6)
            fur = PALE * (1.0 + 0.35 * strands)[:, None]
            fur = _mix(fur, DARK, kit.smooth(0.6, 0.1, wide) * kit.smooth(0.65, 0.3, along))
            c = _mix(c, fur, inside * kit.smooth(0.85, 0.55, wide + 0.2 * strands) * 0.9)
            colour[at] = _mix(c, MANE, np.maximum(kit.smooth(0.72, 0.95, wide), kit.smooth(0.82, 0.96, along)) * 0.85)

    mane = part == 8
    if mane.any():
        q = p[mane]
        strands = kit.noise(q * np.array((500.0, 120.0, 120.0)), seed + 33)
        c = MANE * tone * (1.0 + 0.55 * strands)[:, None]
        lift = kit.smooth(0.66, 0.78, q[:, 2] + 0.02 * strands)
        colour[mane] = _mix(c, MANE_TIP, np.maximum(lift * 0.7, kit.smooth(0.3, 0.6, kit.noise(q * 90.0, seed + 34)) * 0.45))

    whisker = part == 9
    colour[whisker] = np.array((0.780, 0.730, 0.640)) * (1.0 + 0.12 * kit.noise(p[whisker] * 200.0, seed + 35))[:, None]

    colour[part == 10] = MANE * (1.0 + 0.5 * kit.noise(p[part == 10] * 300.0, seed + 36))[:, None]
    tail = part == 5
    if tail.any():
        q = p[tail]
        strands = kit.noise(q * np.array((420.0, 420.0, 40.0)), seed + 30)
        tuft = kit.smooth(0.300, 0.255, q[:, 2] + 0.02 * strands)
        colour[tail] = _mix(colour[tail], MANE * (0.9 + 0.7 * np.clip(strands, -0.4, 1.0))[:, None], tuft)

    # ---- mud over hide, hooves and tail ----
    mud = mud_places(p, seed) * mud_much
    mud[(part != 0) & (part != 3) & (part != 5)] = 0
    mud *= 1.0 - kit.smooth(0.0, 0.5, on_head(p))
    dried = cracks(p, 115.0, 307, 0.10)
    mud_colour = MUD * (1.0 + 0.16 * kit.noise(p * 45.0, seed + 48) + 0.10 * grain - 0.28 * dried)[:, None]
    colour = _mix(colour, mud_colour, mud * 0.75)

    # sparse pale and dark bristles over the skin
    hairy = skinlike & (nose < 0.5)
    f = flow(p, normal, part)
    q = p - f * (np.einsum("ij,ij->i", p, f) * 0.88)[:, None]
    strand = kit.noise(q * 380.0, 94)
    colour = _mix(colour, BRISTLE * tone, kit.smooth(0.34, 0.66, strand) * 0.38 * hairy * (1.0 - np.clip(mud, 0, 1) * 0.7))
    colour = _mix(colour, DARK, kit.smooth(0.34, 0.66, -strand) * 0.25 * hairy)
    colour *= (1.0 + 0.07 * grain * (nose < 0.5))[:, None]

    # ---- tusks: ivory, stained and ringed at the root, worn pale at the point ----
    tusks = part == 4
    if tusks.any():
        h = p[tusks]
        q = np.stack([np.abs(h[:, 0]), h[:, 1], h[:, 2]], 1)
        upper = warthog.tusk_path(True)
        root = np.linalg.norm(q - np.array(upper[0][0]), axis=1)
        low = np.linalg.norm(q - np.array(warthog.tusk_path(False)[0][0]), axis=1)
        stain = kit.smooth(0.085, 0.025, np.minimum(root, low)) + 0.25 * kit.noise(q * 90.0, seed + 91)
        c = _mix(np.tile(IVORY, (len(h), 1)), STAIN, stain)
        colour[tusks] = c * (1.0 + 0.10 * kit.noise(q * np.array((300.0, 40.0, 40.0)), 95) + 0.06 * np.sin(root / 0.006 * 2 * np.pi) * kit.smooth(0.08, 0.04, root))[:, None]

    hooves = part == 3
    if hooves.any():
        h = p[hooves]
        c = HOOF * (1 + 0.28 * kit.noise(h * np.array((260.0, 260.0, 40.0)), seed))[:, None]
        colour[hooves] = _mix(c, MUD * 0.85, mud[hooves] * kit.smooth(0.008, 0.04, h[:, 2]) * 0.6)

    eyes = part == 2
    if eyes.any():
        glint = np.stack([0.80 * np.sign(p[eyes][:, 0]), np.full(eyes.sum(), 0.38), np.full(eyes.sum(), 0.47)], 1)
        lit = kit.smooth(0.950, 0.985, np.einsum("ij,ij->i", normal[eyes], glint / np.linalg.norm(glint, axis=1)[:, None]))
        ball = np.array((0.060, 0.030, 0.014))
        colour[eyes] = ball + (np.array((0.95, 0.96, 1.0)) - ball) * lit[:, None] * 0.5
    colour[part == 7] = (0.455, 0.372, 0.312)
    lids = part == 6
    if lids.any():
        colour[lids] = np.array((0.450, 0.380, 0.322)) * (1.0 + 0.25 * kit.noise(p[lids] * 180.0, 97))[:, None]

    rough = np.full(len(p), 0.72)
    rough = rough + (0.93 - rough) * np.clip(mud + red * 0.5, 0, 1)
    rough = rough + (0.42 + 0.08 * kit.noise(p * 140.0, 98) - rough) * nose
    rough += 0.04 * patch
    rough[eyes] = 0.07
    rough[part == 7] = 0.35
    rough[lids] = 0.55
    rough[tusks] = 0.32
    rough[hooves] = 0.50
    rough[mane | whisker | (part == 10)] = 0.62

    height = hair_height(p, normal, part)
    return np.clip(colour, 0, 1), np.clip(rough, 0.05, 1), height


def flow(p, normal, part):
    """Which way the bristles lie: back along the trunk and neck, down the legs, down the face."""
    y, z = p[:, 1], p[:, 2]
    along = np.tile(np.array((0.0, -0.90, -0.43)), (len(p), 1))
    down = np.array((0.0, -0.1, -1.0))
    legs = kit.smooth(0.38, 0.26, z)[:, None]
    along = along + (down - along) * legs
    head = on_head(p)[:, None]
    along = along + (warthog.AXIS - along) * head
    along[(part == 5) | (part == 8) | (part == 10)] = down
    along -= normal * np.einsum("ij,ij->i", along, normal)[:, None]
    return along / np.maximum(np.linalg.norm(along, axis=1), 1e-6)[:, None]


def fur_length(p, normal, part):
    """0..1 of the kind's longest hair (see animal_model.gd): sparse bristles, longer along the spine,
    the cheeks and the belly, none on the disc, warts' ends, tusks and hooves."""
    y, z = p[:, 1], p[:, 2]
    body = part == 0
    long = np.full(len(p), 0.30)
    long += 0.55 * kit.smooth(0.07, 0.01, np.abs(p[:, 0])) * kit.smooth(0.5, 0.9, normal[:, 2]) * (y > -0.35) * (y < 0.46)
    long += 0.15 * kit.smooth(-0.3, -0.85, normal[:, 2]) * kit.smooth(0.28, 0.36, z)
    long += (0.10 - long) * kit.smooth(0.34, 0.20, z)
    head = body & (on_head(p) > 0.5)
    if head.any():
        h = p[head]
        s, d = head_frame(h)
        face = np.interp(s, (0.0, 0.12, 0.25, 0.34, 0.38), (0.30, 0.18, 0.12, 0.05, 0.0))
        face += 0.45 * kit.smooth(-0.07, -0.11, d) * kit.smooth(0.34, 0.26, s)  # the jaw's fringe
        q = np.stack([np.abs(h[:, 0]), h[:, 1], h[:, 2]], 1)
        face *= kit.smooth(0.022, 0.040, np.linalg.norm(q - warthog.EYE, axis=1))
        face *= kit.smooth(0.006, 0.014, kit.polyline(q, warthog.MOUTH)[0])
        long[head] = face
    long[part == 1] = 0.30
    long[(part == 8) | (part == 9) | (part == 10)] = 0  # locks of their own: no fur shells on them
    tail = part == 5
    long[tail] = 0.12 + 0.85 * kit.smooth(0.31, 0.26, z[tail])
    for bare in (2, 3, 4, 6, 7):
        long[part == bare] = 0
    return np.clip(long, 0, 1)


def fur_flow(p, normal):
    return flow(p, normal, np.zeros(len(p), int))


def hair_height(p, normal, part):
    """Metres. Cracked leathery skin with short bristles, lumpy warts, a pebbled disc."""
    f = flow(p, normal, part)
    a = np.einsum("ij,ij->i", p, f)
    q = p - f * (a * 0.84)[:, None]
    nose = disc(p)
    h = kit.noise(q * 260.0, 90) * 0.00024 + kit.noise(q * 560.0, 91) * 0.00012
    h -= cracks(p, 80.0, 301) * 0.0007 + cracks(p, 190.0, 303) * 0.0003
    h += kit.noise(p * 40.0, 92) * 0.0004
    h = h * (1 - nose)
    h += (kit.noise(p * 220.0, 99) * 0.0003 - cracks(p, 170.0, 305, 0.18) * 0.0006) * nose
    h += warthog.relief(p) * (part == 0)
    h[(part == 2) | (part == 6) | (part == 7) | (part == 9) | (part == 10)] = 0
    hooves = part == 3
    h[hooves] = kit.noise(p[hooves] * np.array((380, 380, 60)), 93) * 0.0003
    tusks = part == 4
    h[tusks] = kit.noise(p[tusks] * np.array((600.0, 80.0, 80.0)), 95) * 0.00012
    return h
