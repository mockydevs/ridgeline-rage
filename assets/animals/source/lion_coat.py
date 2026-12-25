"""The lion's coat, painted from where each texel lies on the standing body: short sandy fur, a paler
belly and inner legs, a darker line along the back, the face's pale patches, dark rims and whisker
spots. Cubs keep their spots; a grown lioness only a trace of them on belly and legs."""
import math

import numpy as np

import build
import kit

ANIMAL = __import__(build.ARGS[0])
CAT = ANIMAL.CAT

# one coat per seed: tawny, pale sandy, dusky
COATS = [{"base": (0.665, 0.495, 0.300), "back": (0.505, 0.350, 0.205), "belly": (0.845, 0.750, 0.585)},
         {"base": (0.735, 0.585, 0.385), "back": (0.600, 0.450, 0.280), "belly": (0.885, 0.815, 0.675)},
         {"base": (0.575, 0.440, 0.295), "back": (0.400, 0.295, 0.200), "belly": (0.790, 0.700, 0.560)}]
CREAM = np.array((0.905, 0.855, 0.745))
DARK = np.array((0.115, 0.075, 0.050))
BLACK = np.array((0.045, 0.030, 0.022))
NOSE = np.array((0.520, 0.305, 0.260))
MOUTH = np.array((0.300, 0.090, 0.085))
TONGUE = np.array((0.640, 0.330, 0.330))
TOOTH = np.array((0.905, 0.870, 0.770))
IRIS = np.array((0.450, 0.270, 0.080))
DUST = np.array((0.585, 0.380, 0.250))


def mix(a, b, t):
    return a + (b - a) * np.clip(t, 0, 1)[:, None]


def local_head(p):
    """(s along the face, d toward the forehead, x out from the middle), in the units of the head's plan."""
    rel = p - CAT.head_at
    s = rel @ CAT.axis / CAT.hk
    return CAT.plan_s(s), rel @ CAT.facing / CAT.hk / CAT.wr, np.abs(p[:, 0]) / CAT.hk / CAT.wr


def spots(q, seed, size, much):
    """Soft rounded blotches on a jittered grid in the side view, `size` apart."""
    g = q[:, 1:3] / size
    g = g + np.stack([kit.noise(q * 9.0, seed + 61), kit.noise(q * 9.0, seed + 62)], 1) * 0.35
    cell = np.floor(g)
    best = np.full(len(q), 9.0)
    for dy in (-1, 0, 1):
        for dz in (-1, 0, 1):
            c = cell + (dy, dz)
            h = np.sin(c[:, 0] * 127.1 + c[:, 1] * 311.7 + seed) * 43758.5453
            h2 = np.sin(c[:, 0] * 269.5 + c[:, 1] * 183.3 + seed) * 43758.5453
            centre = c + 0.2 + 0.6 * np.stack([h - np.floor(h), h2 - np.floor(h2)], 1)
            best = np.minimum(best, np.linalg.norm(g - centre, axis=1))
    return kit.smooth(0.36, 0.18, best + 0.10 * kit.noise(q * 40.0, seed + 63)) * much


def eye_frame(p):
    """(u, v, w) of points against the eye on their side, in eyeball radii: u toward the outer corner,
    v up, w the way the eye looks."""
    centre, look = CAT.eye()
    mirrored = p * np.stack([np.sign(p[:, 0]) + (p[:, 0] == 0), np.ones(len(p)), np.ones(len(p))], 1)
    e = (mirrored - centre) / CAT.eye_r
    across = np.cross(look, (0, 0, 1))
    across /= np.linalg.norm(across)
    return e @ across, e @ np.cross(across, look), e @ look


def outside_eye(u, v):
    """How far outside the open eye: a slanted almond, the inner corner lower, the upper lid a nearly
    straight line low over the iris, the lower lid touching its bottom."""
    t = np.clip(np.abs(u) / 0.98, 0, 1)
    level = v - 0.28 * u
    return np.maximum(np.maximum(level - 0.28 * (1 - t ** 6), -0.70 * (1 - t ** 2) - level), np.abs(u) - 0.98)


def paint_head(colour, p, normal, part, seed, tones):
    """The face, on the head's skin, jaw and lids."""
    s, d, x = local_head(p)
    wob = kit.noise(p * 45.0 / CAT.hk, seed + 3) * 0.004
    r = CAT.eye_r
    # the forehead a little darker, with the groove's line and a warmer bridge down to the nose
    forehead = kit.smooth(0.050, 0.068, d) * kit.smooth(0.090, 0.020, s)
    colour = mix(colour, np.array(tones["back"]), forehead * (0.40 + 0.4 * kit.noise(p * 60.0, seed + 4)))
    groove = kit.smooth(0.007, 0.001, x + wob * 0.4) * kit.smooth(0.054, 0.064, d) * kit.smooth(0.070, 0.035, s)
    colour = mix(colour, np.array(tones["back"]) * 0.80, groove * 0.45)
    bridge = kit.smooth(0.027, 0.014, x + wob) * kit.smooth(0.022, 0.032, d) * kit.smooth(0.055, 0.095, s)
    colour = mix(colour, np.array(tones["back"]) * 0.95, bridge * 0.65)
    # white round the mouth: the whisker pads, the chin and under the jaw
    off = np.array((0.800, 0.715, 0.570))
    jaw = part == CAT.PARTS.index("jaw")
    pads = kit.smooth(0.002, -0.022, d + wob * 1.2) * kit.smooth(0.092, 0.140, s + wob * 2) * ~jaw
    chin = kit.smooth(0.100, 0.145, s + wob * 2) * kit.smooth(-0.088, -0.062, d + wob) * jaw
    throat = kit.smooth(-0.094, -0.112, d + wob) * kit.smooth(-0.01, 0.050, s)
    colour = mix(colour, off, np.maximum(np.maximum(pads, chin * 0.85), throat * (0.0 if hasattr(CAT, "mane_masses") else 0.35)))
    # pale above the eye, and the pale patch under it
    u, v, w = eye_frame(p)
    above = kit.smooth(1.05, 0.45, np.sqrt((u + 0.15) ** 2 * 0.55 + (v - 1.85) ** 2 * 2.4) + wob * 20) * kit.smooth(-1.4, 0.0, w)
    colour = mix(colour, CREAM, above * 0.12)
    under = kit.smooth(1.20, 0.55, np.sqrt((u + 0.20) ** 2 * 0.40 + (v + 1.60) ** 2 * 2.0) + wob * 20) * kit.smooth(-1.4, 0.0, w)
    colour = mix(colour, CREAM, under * 0.28)
    # whisker spots in rows on the pads
    for row, dd in enumerate((-0.004, -0.011, -0.018, -0.025)):
        phase = 0.5 * (row % 2)
        along = (s - 0.112) / 0.0085 - phase
        dot = np.sqrt(((along - np.floor(along) - 0.5) * 0.0085) ** 2 + (d - dd) ** 2)
        on = kit.smooth(0.0019, 0.0007, dot) * kit.smooth(0.112, 0.120, s) * kit.smooth(0.160, 0.152, s) * kit.smooth(0.016, 0.024, x) * ~jaw
        colour = mix(colour, DARK, on * 0.65)
    # black-brown lids and corners round the almond, and the tear line from the inner corner down
    eye_on = CAT.eye()[0]
    mirrored = np.stack([np.abs(p[:, 0]), p[:, 1], p[:, 2]], 1)
    near = kit.smooth(1.9, 1.5, np.linalg.norm(mirrored - eye_on, axis=1) / r) * kit.smooth(-0.3, 0.0, w)
    rim = kit.smooth(0.34, 0.10, outside_eye(u, v)) * near
    colour = mix(colour, DARK * 0.75, rim * np.where(part == CAT.PARTS.index("lid"), 0.2, 0.95))
    cs, cd, cx = (float(a[0]) for a in local_head(inner_corner()[None]))
    side = (x > 0.014) & (x < 0.058)
    tear, t = kit.polyline(np.stack([s, d], 1), [(cs + 0.001, cd - 0.001), (cs + 0.009, cd - 0.010), (cs + 0.017, cd - 0.018)])
    colour = mix(colour, DARK * 0.8, kit.smooth(0.0058, 0.0010, tear + wob * 0.5) * (1 - 0.90 * t) * 0.72 * side)
    # the line under the nose, between the two pads
    philtrum = kit.smooth(0.0038, 0.0010, x) * kit.smooth(0.142, 0.152, s) * kit.smooth(0.007, 0.001, d) * kit.smooth(-0.047, -0.041, d) * ~jaw
    colour = mix(colour, DARK * 1.4, philtrum * 0.60)
    # the dark lip is the upper lip's own edge, wherever it turns under, back to the corner
    facing = normal @ CAT.facing
    skin = part == CAT.PARTS.index("body")
    under_lip = skin * kit.smooth(-0.30, -0.70, facing) * kit.smooth(-0.022, -0.028, d) * kit.smooth(-0.078, -0.066, d)
    under_lip = under_lip * kit.smooth(0.048, 0.060, s)
    colour = mix(colour, DARK * 1.5, under_lip * 0.55)
    # a thin dark line along the lips, seen from in front and from the side
    lip_at = np.interp(s, (0.030, 0.056, 0.095, 0.128, 0.165), (-0.068, -0.062, -0.049, -0.045, -0.041))  # lioness.lip_line
    line = kit.smooth(0.0030, 0.0008, np.abs(d - lip_at) + np.abs(wob) * 0.25) * kit.smooth(0.046, 0.058, s) * (skin | jaw) * (facing < 0.5)
    colour = mix(colour, DARK * 1.2, line * 0.75)
    # the crease that sets the muzzle off from the cheek, from the eye to the mouth's corner
    crease, t = kit.polyline(np.stack([s, d], 1), [(cs + 0.004, cd - 0.014), (0.062, -0.010), (0.052, -0.058)])
    colour = mix(colour, np.array(tones["back"]) * 0.60, kit.smooth(0.008, 0.002, crease + wob * 0.5) * 0.35 * ((x > 0.028) & (x < 0.075)) * (1 - 0.5 * t))
    # inside the mouth: what faces down on the upper side and up on the jaw
    roof = skin & (facing < -0.60) & (d < -0.030) & (s > 0.03) & (s < 0.155) & (x < 0.030)
    floor = jaw & (facing > 0.55) & (s > -0.01) & (s < 0.140) & (x < 0.030)
    lip = jaw & (facing > 0.55) & (s > -0.01) & (s < 0.150) & (x >= 0.030) & (x < 0.056)
    colour = mix(colour, DARK, lip * 0.88)  # the lower lip's line, not mouth red, at the sides
    colour = mix(colour, MOUTH, (roof | floor) * 1.0)
    return colour


def inner_corner():
    centre, look = CAT.eye()
    across = np.cross(look, (0, 0, 1))
    across /= np.linalg.norm(across)
    return centre + (across * -0.98 + np.cross(across, look) * -0.24 + look * 0.45) * CAT.eye_r


def paint(p, normal, part, seed):
    tones = COATS[ANIMAL.SEEDS.index(seed)]
    names = CAT.PARTS
    k = CAT.k
    q = p / k
    x, y, z = q[:, 0], q[:, 1], q[:, 2]
    base, back, belly = (np.array(tones[n]) for n in ("base", "back", "belly"))
    patch = kit.noise(p * 5.0 / k, seed + 40) * 0.6 + kit.noise(p * 17.0 / k, seed + 41) * 0.4
    warp = kit.noise(p * 14.0 / k, seed + 8) * 0.035
    colour = np.tile(base, (len(p), 1))
    # darker along the back, fading down the flanks
    top = kit.smooth(0.15, 0.85, normal[:, 2]) * kit.smooth(0.72, 0.92, z + warp)
    colour = mix(colour, back, top * 0.80)
    line = kit.smooth(0.055, 0.012, np.abs(x) + warp * 0.5) * kit.smooth(0.4, 0.8, normal[:, 2]) * kit.smooth(0.82, 0.90, z) * kit.smooth(0.45, 0.2, y)
    colour = mix(colour, back * 0.82, line * 0.75)
    # pale under the body and neck and inside the legs
    under = kit.smooth(-0.15, -0.75, normal[:, 2] + warp * 3) * kit.smooth(0.02, 0.10, z)
    inner = kit.smooth(0.30, 0.75, -normal[:, 0] * np.sign(x)) * kit.smooth(0.70, 0.45, z) * kit.smooth(0.20, 0.10, np.abs(x))
    chest = kit.smooth(0.35, 0.7, normal[:, 1]) * kit.smooth(0.80, 0.60, z) * kit.smooth(0.35, 0.50, y) * kit.smooth(0.15, 0.35, z)
    under = under * ~np.isin(part, (names.index("jaw"), names.index("cheek")))
    if hasattr(CAT, "mane_masses"):  # his throat is under the mane, whose hair is not pale
        under = under * kit.smooth(0.62, 0.50, y)
    colour = mix(colour, belly, np.maximum(np.maximum(under * 0.85, inner * 0.42), chest * 0.55))

    skin = part == names.index("body")
    legs_and_belly = kit.smooth(0.75, 0.50, z + warp * 3) * skin
    much = getattr(CAT, "spots", 0.0)
    if much:
        # a cub: spotted all over, most on the belly, legs and forehead
        where = (skin * (0.55 + 0.45 * kit.smooth(0.85, 0.55, z)))
        colour = mix(colour, back * 0.62, spots(q, seed, 0.085, much) * where)
    else:
        colour = mix(colour, back * 0.88, spots(q, seed, 0.062, getattr(CAT, "trace", 0.19)) * legs_and_belly)

    head_skin = skin & (np.linalg.norm(p - CAT.head_centre(), axis=1) < 0.30 * CAT.hk) & (y > 0.55)
    on_head = head_skin | (part == names.index("jaw")) | (part == names.index("lid"))
    if on_head.any():
        colour[on_head] = paint_head(colour[on_head], p[on_head], normal[on_head], part[on_head], seed, tones)
    if getattr(CAT, "paint_body", None):
        colour = CAT.paint_body(colour, p, normal, part, seed)

    web = part == names.index("cheek")
    if web.any():
        # fur outside, the mouth's dark red within, a dark lip along its front edge
        out = normal[web, 0] * np.sign(p[web, 0]) > 0.3
        s = local_head(p[web])[0]
        inside = mix(np.tile(MOUTH * 0.8, (int(web.sum()), 1)), DARK, kit.smooth(0.044, 0.060, s))
        colour[web] = np.where(out[:, None], mix(np.tile(base * 0.80, (int(web.sum()), 1)), DARK, kit.smooth(0.012, 0.045, s)), inside)

    ear = part == names.index("ear")
    if ear.any():
        e = p[ear]
        base_at = np.array(CAT.ear_base)
        up = (np.stack([np.abs(e[:, 0]), e[:, 1], e[:, 2]], 1) - base_at) @ (np.array(CAT.ear_tip) - base_at)
        up = up / np.sum((np.array(CAT.ear_tip) - base_at) ** 2)
        inside = kit.smooth(0.05, 0.45, normal[ear] @ np.array((0.0, 1.0, 0.0)))
        out = mix(colour[ear], DARK * 1.3, kit.smooth(0.25, 0.55, up) * kit.smooth(1.00, 0.72, up) * 0.82)
        hollow = mix(np.tile((base + CREAM) * 0.47, (len(e), 1)), np.array((0.33, 0.22, 0.15)), kit.smooth(0.60, 0.15, up) + 0.25 * kit.noise(e * 160, seed))
        rim = kit.smooth(0.55, 0.82, up + 0.05 * kit.noise(e * 90, seed))
        hollow = mix(hollow, base * 0.96, rim)
        colour[ear] = out + (hollow - out) * inside[:, None]

    eye = part == names.index("eye")
    if eye.any():
        centre, look = CAT.eye()
        e = p[eye] - np.stack([np.sign(p[eye, 0]) * centre[0], np.full(eye.sum(), centre[1]), np.full(eye.sum(), centre[2])], 1)
        ways = np.stack([np.sign(p[eye, 0]) * look[0], np.full(eye.sum(), look[1]), np.full(eye.sum(), look[2])], 1)
        a = np.arccos(np.clip(np.einsum("ij,ij->i", e, ways) / np.maximum(np.linalg.norm(e, axis=1), 1e-9), -1, 1))
        iris = IRIS * (1.0 + 0.16 * kit.noise(p[eye] * 700, seed))[:, None]
        iris = mix(iris, np.array((0.27, 0.15, 0.045)), kit.smooth(0.62, 0.90, a))
        iris = mix(iris, DARK, kit.smooth(0.90, 0.98, a))
        iris = mix(iris, BLACK, kit.smooth(0.37, 0.29, a))  # a round pupil
        # the lids, painted over the ball: dark along their edges, the fur's colour beyond
        u, v, w = eye_frame(p[eye])
        out = outside_eye(u, v)
        lid = mix(np.tile(DARK * 0.75, (int(eye.sum()), 1)), base * 0.90, kit.smooth(0.34, 0.50, out))
        iris = iris + (lid - iris) * kit.smooth(-0.05, 0.03, out)[:, None]
        iris = np.where((w < 0.0)[:, None], base * 0.90, iris)
        colour[eye] = iris

    nose = part == names.index("nose")
    if nose.any():
        s, d, sx = local_head(p[nose])
        n = np.tile(NOSE, (int(nose.sum()), 1)) * (1.0 + 0.12 * kit.noise(p[nose] * 260, seed))[:, None]
        # nostrils open to the sides: a comma from the lower front up round the outer corner
        nostril, t = kit.polyline(np.stack([sx, d], 1), [(0.0095, 0.0136), (0.0165, 0.0151), (0.0215, 0.0201)])
        n = mix(n, BLACK, kit.smooth(0.0050, 0.0025, nostril))
        n = mix(n, DARK, kit.smooth(0.0022, 0.0008, sx) * kit.smooth(0.0174, 0.0094, d))
        n = mix(n, DARK * 1.3, kit.smooth(0.0254, 0.0304, d) * 0.6)  # furred above
        n = mix(n, DARK, kit.smooth(0.019, 0.024, sx) * 0.55)
        n = mix(n, DARK, kit.smooth(0.0094, 0.0044, d) * 0.45)
        colour[nose] = n

    paw = part == names.index("paw")
    if paw.any():
        c = mix(np.tile(base, (int(paw.sum()), 1)), belly, 0.12 + 0.2 * kit.noise(p[paw] * 30, seed))
        v = p[paw]
        joints_y = np.where(v[:, 1] > 0, CAT.front["sole"][1], CAT.hind["sole"][1])
        pk = CAT.pk * np.where(v[:, 1] > 0, 1.0, 0.9)
        lx = (np.abs(v[:, 0]) - CAT.front["sole"][0]) / pk / 1.25
        ly = (v[:, 1] - joints_y) / pk
        seam = np.minimum(np.abs(np.abs(lx) - 0.0355 + 0.05 * np.maximum(0.045 - ly, 0)), np.abs(lx))
        c = mix(c, DARK, kit.smooth(0.0065, 0.0005, seam) * kit.smooth(0.026, 0.056, ly) * 0.42)
        c = mix(c, DARK * 1.6, kit.smooth(0.012, 0.002, v[:, 2]) * 0.8)
        colour[paw] = c

    tail = part == names.index("tail")
    if tail.any():
        v = p[tail]
        line_t = np.array(CAT.tail)
        d_end, along = kit.polyline(v, line_t)
        tuft = kit.smooth(0.765, 0.82, along + 0.04 * kit.noise(v * 120 / k, seed))
        c = mix(np.tile(base, (len(v), 1)), back, kit.smooth(0.0, 0.8, normal[tail] @ np.array((0, -0.7, 0.7))))
        c = mix(c, belly, kit.smooth(0.2, 0.9, normal[tail] @ np.array((0, 0.6, -0.8))))
        hair = np.tile(np.array((0.135, 0.085, 0.050)), (len(v), 1)) * (1 + 0.5 * kit.noise(v * np.array((300, 300, 60)) / k, seed))[:, None]
        colour[tail] = c + (hair - c) * tuft[:, None]

    colour[part == names.index("teeth")] = TOOTH
    tongue = part == names.index("tongue")
    colour[tongue] = TONGUE * (1 + 0.10 * kit.noise(p[tongue] * 300, seed))[:, None]
    colour[part == names.index("whisker")] = (0.93, 0.90, 0.83)

    # a little shade in the hollows between the muscles, and light on the ridge
    colour = colour * (1.0 + 9.0 * relief(p, part) / CAT.k)[:, None]
    # fur: fine grain and uneven patches
    hairy = ~(eye | nose | tongue | (part == names.index("teeth")) | (part == names.index("whisker")))
    grain = kit.noise(p * 260.0 / math.sqrt(k), 5)
    f = flow(p, normal, part)
    streak = kit.noise((p - f * (np.einsum("ij,ij->i", p, f) * 0.85)[:, None]) * 150.0 / math.sqrt(k), 77)
    colour = colour * (1.0 + (0.045 * grain + 0.070 * streak + 0.055 * patch) * hairy)[:, None]
    # a little earth on the feet and under the belly
    red = kit.smooth(0.20, 0.02, z) * (0.22 + 0.2 * kit.noise(p * 26.0 / k, seed + 42))
    colour = mix(colour, DUST, np.clip(red, 0, 0.5) * hairy)

    rough = np.full(len(p), 0.74) + 0.05 * patch
    rough[eye] = np.where(colour[eye].sum(1) > 1.15, 0.74, 0.06)
    rough[nose] = 0.45
    rough[tongue] = 0.4
    rough[part == names.index("teeth")] = 0.35
    return np.clip(colour, 0, 1), np.clip(rough, 0.05, 1), hair_height(p, normal, part)


def fur_length(p, normal, part):
    """0..1 of the kind's longest body hair (see animal_model.gd), 0 where the skin is bare."""
    names = CAT.PARTS
    q = p / CAT.k
    y, z = q[:, 1], q[:, 2]
    # the body: shorter along the back, longest under it, on the chest and throat and behind the thighs
    long = np.full(len(p), 0.68)
    long += 0.32 * kit.smooth(0.05, -0.60, normal[:, 2])
    long = np.maximum(long, kit.smooth(0.30, 0.70, normal[:, 1]) * kit.smooth(0.30, 0.45, y) * kit.smooth(0.30, 0.45, z))
    long = np.maximum(long, kit.smooth(-0.20, -0.70, normal[:, 1]) * kit.smooth(-0.30, -0.45, y) * kit.smooth(0.30, 0.42, z) * kit.smooth(0.85, 0.70, z))
    long += (0.26 - long) * kit.smooth(0.50, 0.24, z)  # short down the legs
    skin = part == names.index("body")
    head = (skin & (np.linalg.norm(p - CAT.head_centre(), axis=1) < 0.30 * CAT.hk) & (y > 0.55)) | (part == names.index("jaw"))
    if head.any():
        s, d, x = local_head(p[head])
        facing = normal[head] @ CAT.facing
        jaw = part[head] == names.index("jaw")
        face = np.interp(s, (-0.03, 0.02, 0.060, 0.095, 0.130, 0.150), (0.62, 0.42, 0.24, 0.15, 0.09, 0.04))
        face += 0.28 * kit.smooth(0.055, 0.085, x) * kit.smooth(0.07, 0.02, s)  # the ruff at the cheeks
        face = np.where(jaw, np.maximum(face * 0.9, 0.32 * kit.smooth(0.150, 0.11, s)), face)
        # bare: the lips, and all within the mouth
        lip_at = np.interp(s, (0.030, 0.056, 0.095, 0.128, 0.165), (-0.068, -0.062, -0.049, -0.045, -0.041))
        lips = kit.smooth(0.010, 0.004, np.abs(d - lip_at)) * kit.smooth(0.030, 0.046, s) * (facing < 0.6)
        lips = np.maximum(lips, (~jaw) * (facing < -0.45) * (d < -0.028) * (s > 0.03))
        lips = np.maximum(lips, jaw * (facing > 0.45) * (s > -0.01))
        face *= 1 - np.clip(lips, 0, 1)
        u, v, w = eye_frame(p[head])
        eye_on = CAT.eye()[0]
        mirrored = np.stack([np.abs(p[head, 0]), p[head, 1], p[head, 2]], 1)
        close = kit.smooth(2.1, 1.5, np.linalg.norm(mirrored - eye_on, axis=1) / CAT.eye_r) * (w > -0.3)
        face *= 1 - kit.smooth(0.75, 0.15, outside_eye(u, v)) * close
        long[head] = face

    ear = part == names.index("ear")
    if ear.any():
        e = p[ear]
        base_at = np.array(CAT.ear_base)
        way = np.array(CAT.ear_tip) - base_at
        up = (np.stack([np.abs(e[:, 0]), e[:, 1], e[:, 2]], 1) - base_at) @ way / (way @ way)
        inside = kit.smooth(0.05, 0.45, normal[ear][:, 1])
        long[ear] = np.maximum(0.28 + 0.22 * inside, 0.75 * kit.smooth(0.50, 0.80, up))
    paw = part == names.index("paw")
    long[paw] = 0.20 * kit.smooth(0.008, 0.022, p[paw, 2])  # none on the pads
    tail = part == names.index("tail")
    if tail.any():
        _, along = kit.polyline(p[tail], np.array(CAT.tail))
        long[tail] = 0.42 + 0.58 * kit.smooth(0.74, 0.82, along)
    long[part == names.index("lid")] = 0.04
    web = part == names.index("cheek")  # the mouth's corner: furred outside as the skin round it
    long[web] = np.where(normal[web, 0] * np.sign(p[web, 0]) > 0.3, 0.30, 0.0)
    for bare in ("eye", "nose", "teeth", "tongue", "whisker", "mane"):
        long[part == names.index(bare)] = 0
    return np.clip(long, 0, 1)


def flow(p, normal, part):
    """Which way the hair lies: back along the body, down the legs, back from the nose."""
    k = CAT.k
    y, z = p[:, 1] / k, p[:, 2] / k
    along = np.tile(np.array((0.0, -0.97, -0.25)), (len(p), 1))
    down = np.array((0.0, 0.05, -1.0))
    along = along + (down - along) * kit.smooth(0.62, 0.40, z)[:, None]
    head = kit.smooth(0.58, 0.68, y) * kit.smooth(0.72, 0.85, z)
    along = along + (-CAT.axis - along) * head[:, None]
    if getattr(CAT, "mane_flow", None):
        along = CAT.mane_flow(along, p, part)
    along[part == CAT.PARTS.index("tail")] = (0.0, -0.6, -0.8)
    along -= normal * np.einsum("ij,ij->i", along, normal)[:, None]
    return along / np.maximum(np.linalg.norm(along, axis=1), 1e-6)[:, None]


# where one muscle meets the next, as lines in the side view: (y, z) points, half width, depth in metres
GROOVES = [
    ([(0.42, 0.93), (0.47, 0.83), (0.48, 0.74)], 0.030, -0.0030),  # before the shoulder blade
    ([(0.19, 0.95), (0.27, 0.82), (0.38, 0.72)], 0.028, -0.0030),  # behind it
    ([(0.21, 0.62), (0.31, 0.68), (0.42, 0.66)], 0.028, -0.0065),  # under the triceps
    ([(0.24, 0.54), (0.30, 0.47), (0.33, 0.36)], 0.022, -0.0040),  # elbow into forearm
    ([(0.26, 0.93), (0.36, 0.84), (0.42, 0.76)], 0.030, 0.0025),  # the blade's spine
    ([(-0.57, 0.80), (-0.48, 0.64), (-0.43, 0.49)], 0.040, -0.0030),  # between the thigh muscles
    ([(-0.19, 0.55), (-0.29, 0.68), (-0.37, 0.80)], 0.040, -0.0035),  # the fold of the flank
    ([(-0.60, 0.47), (-0.655, 0.36)], 0.020, -0.0055),  # before the heel tendon
]


def relief(p, part):
    """(metres the skin rises or falls) from the muscles under it, on the body's sides."""
    q = p / CAT.k
    on = (part == CAT.PARTS.index("body")) * kit.smooth(0.05, 0.10, np.abs(q[:, 0]))
    out = np.zeros(len(p))
    for points, width, depth in GROOVES:
        d, t = kit.polyline(q[:, 1:3], points)
        out += depth * kit.smooth(width, 0.0, d) * (0.35 + 0.65 * np.sin(np.pi * np.clip(t, 0.08, 0.92)))
    return out * on * CAT.k


def hair_height(p, normal, part):
    """Metres. Short strands: noise drawn out along the way the hair lies; and the muscles."""
    f = flow(p, normal, part)
    scale = 1.0 / math.sqrt(CAT.k)
    a = np.einsum("ij,ij->i", p, f)
    q = p - f * (a * 0.84)[:, None]
    h = kit.noise(q * 190.0 * scale, 90) * 0.00034 + kit.noise(q * 400.0 * scale, 91) * 0.00016
    h += kit.noise(p * 22.0 * scale, 92) * 0.0004
    h += relief(p, part)
    names = CAT.PARTS
    for bare in ("eye", "teeth", "whisker"):
        h[part == names.index(bare)] = 0
    for leather in ("nose", "tongue"):
        on = part == names.index(leather)
        h[on] = kit.noise(p[on] * 420, 93) * 0.00035
    if getattr(CAT, "mane_height", None):
        h = CAT.mane_height(h, p, normal, part, f)
    return h
