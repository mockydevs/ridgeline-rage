"""The plains zebra's coat, painted from where each texel lies on the standing body.

Stripes are strokes drawn in the side view, each with its own width along its length. The body is
read through a noise that differs from place to place in all three axes, so that left and right are
never the same and no band is a perfect ring, yet nothing breaks at the middle. A seed moves every
stroke a little, so each animal has its own coat."""
import math

import numpy as np

import kit
import zebra

WHITE = np.array((0.905, 0.875, 0.805))
BLACK = np.array((0.105, 0.080, 0.064))
SHADOW = np.array((0.560, 0.455, 0.350))
DUST = np.array((0.600, 0.370, 0.235))
MUZZLE = np.array((0.090, 0.072, 0.066))
HOOF = np.array((0.155, 0.130, 0.110))


def body_strokes():
    """[(points (y, z), half widths, has a faint stripe under it)]"""
    s = []

    def add(points, widths, shadow=0.0):
        s.append((points, widths, shadow))

    # neck: broad upright bands, square to the neck
    a, u = np.array((0.45, 1.10)), np.array((0.763, 0.646))
    v = np.array((-u[1], u[0]))
    # the bands nearest the head are drawn by the cheek's strokes, which bend round into them
    for i, at in enumerate((0.085, 0.180, 0.272, 0.362, 0.448)):
        c = a + u * at
        w = max(0.012, 0.026 - 0.0022 * max(0, i - 2))
        add([c - v * 0.34 + u * 0.035, c - v * 0.15 - u * 0.004, c + v * 0.02 - u * 0.012, c + v * 0.34 + u * 0.01],
            [w * 0.6, w, w * 1.08, w * 0.8])
    # shoulder: the bands turn forward round the point of the shoulder
    add([(0.44, 1.42), (0.465, 1.16), (0.51, 1.00), (0.60, 0.915), (0.80, 0.90)], [0.024, 0.030, 0.027, 0.020, 0.016])
    add([(0.335, 1.42), (0.350, 1.12), (0.375, 0.945), (0.46, 0.845), (0.62, 0.815), (0.78, 0.82)],
        [0.026, 0.034, 0.030, 0.024, 0.018, 0.015])
    # barrel
    add([(0.215, 1.42), (0.250, 1.12), (0.262, 0.92), (0.300, 0.805), (0.40, 0.765), (0.62, 0.74)],
        [0.028, 0.036, 0.033, 0.024, 0.020, 0.017])
    add([(0.085, 1.42), (0.125, 1.10), (0.135, 0.86), (0.115, 0.68), (0.105, 0.50)], [0.030, 0.037, 0.032, 0.025, 0.022])
    add([(-0.055, 1.42), (-0.010, 1.12), (0.000, 0.88), (-0.020, 0.66), (-0.025, 0.50)], [0.030, 0.038, 0.031, 0.022, 0.018])
    add([(-0.200, 1.42), (-0.150, 1.13), (-0.132, 0.92), (-0.135, 0.70), (-0.130, 0.50)], [0.030, 0.040, 0.030, 0.020, 0.014])
    # the fork at the flank, then long slanting bands over the rump
    add([(-0.135, 0.86), (-0.215, 1.00), (-0.275, 1.15), (-0.345, 1.29), (-0.40, 1.40)], [0.012, 0.026, 0.040, 0.040, 0.034], 1.0)
    add([(-0.175, 0.56), (-0.245, 0.80), (-0.335, 0.985), (-0.455, 1.125), (-0.60, 1.235), (-0.75, 1.32)],
        [0.014, 0.028, 0.044, 0.048, 0.040, 0.030], 1.0)
    add([(-0.245, 0.62), (-0.335, 0.82), (-0.465, 0.950), (-0.62, 1.055), (-0.76, 1.105), (-0.90, 1.13)],
        [0.016, 0.032, 0.047, 0.047, 0.038, 0.030], 1.0)
    add([(-0.285, 0.665), (-0.43, 0.790), (-0.58, 0.875), (-0.72, 0.925), (-0.90, 0.945)], [0.018, 0.038, 0.043, 0.036, 0.028], 1.0)
    add([(-0.32, 0.650), (-0.47, 0.680), (-0.62, 0.745), (-0.76, 0.780), (-0.90, 0.795)], [0.015, 0.028, 0.031, 0.028, 0.025])
    # rings down the legs, closer and thinner toward the hoof
    for front, lo_y, hi_y, top in ((True, 0.34, 0.66, 0.700), (False, -0.86, -0.38, 0.655)):
        z, i = top, 0
        while z > 0.085:
            gap = np.interp(z, [0.09, 0.3, 0.7], [0.032, 0.043, 0.062])
            w = gap * 0.27
            tilt = (0.012 if i % 3 else -0.014) * (1 if front else 1.6)
            add([(lo_y, z - tilt), ((lo_y + hi_y) / 2, z), (hi_y, z + tilt * 0.4)], [w, w, w])
            z -= gap
            i += 1
    return s


def spline(points, values, each=10):
    """A smooth curve (Catmull-Rom) through the points, with a value carried along it."""
    p = np.asarray(points, float)
    v = np.asarray(values, float)
    pts = np.concatenate([2 * p[:1] - p[1:2], p, 2 * p[-1:] - p[-2:-1]])
    t = np.linspace(0, 1, each, endpoint=False)[:, None]
    out, val = [], []
    for i in range(1, len(pts) - 2):
        a, b, c, d = pts[i - 1:i + 3]
        out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t * t * t))
        val.append(v[i - 1] + (v[i] - v[i - 1]) * t[:, 0])
    return np.concatenate(out + [p[-1:]]), np.concatenate(val + [v[-1:]])


def along_curve(at, pts, values):
    """Distance from each point to the curve, and the value at the nearest place."""
    d, t = kit.polyline(at, pts)
    lengths = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))])
    return d, np.interp(t, lengths / lengths[-1], values)


def _hp(s, d):
    """A place on the head (metres down the face, toward the forehead) as the side view's (y, z)."""
    at = zebra.head(s, d)
    return (at[1], at[2])


def cheek_strokes():
    """[(points (y, z), half widths)]: fine beside the nose, back under the eye and along the jaw, then
    up into the neck's bands, so that there is no edge between head and neck."""
    return [
        ([_hp(0.37, 0.008), _hp(0.28, -0.014), _hp(0.21, -0.040), _hp(0.13, -0.046), _hp(0.085, -0.016), _hp(0.052, 0.034)],
         [0.003, 0.0065, 0.008, 0.009, 0.008, 0.004]),
        ([_hp(0.385, -0.028), _hp(0.285, -0.055), _hp(0.19, -0.083), _hp(0.10, -0.071), _hp(0.035, -0.030), (0.93, 1.590), (0.85, 1.665)],
         [0.0035, 0.008, 0.0095, 0.012, 0.014, 0.016, 0.013]),
        ([_hp(0.37, -0.062), _hp(0.27, -0.096), _hp(0.18, -0.131), _hp(0.085, -0.120), (0.893, 1.478), (0.818, 1.566), (0.750, 1.645)],
         [0.004, 0.009, 0.011, 0.014, 0.017, 0.019, 0.015]),
        ([_hp(0.31, -0.110), _hp(0.22, -0.156), _hp(0.125, -0.182), (0.878, 1.393), (0.812, 1.463), (0.720, 1.578), (0.655, 1.665)],
         [0.003, 0.009, 0.012, 0.017, 0.021, 0.022, 0.018]),
        ([(1.025, 1.560), (0.982, 1.628), (0.945, 1.700)], [0.009, 0.014, 0.010]),  # over the poll
        # short ones that end free between them
        ([_hp(0.275, -0.126), _hp(0.205, -0.160), _hp(0.150, -0.165)], [0.001, 0.007, 0.002]),
        ([_hp(0.250, -0.190), _hp(0.165, -0.215), _hp(0.075, -0.214), (0.865, 1.335)], [0.002, 0.008, 0.011, 0.005]),
        ([_hp(0.245, -0.050), _hp(0.170, -0.062), _hp(0.120, -0.057)], [0.001, 0.0052, 0.001]),
    ]


# the lines of forehead and nose: (metres down the face, angle round it from the middle), half widths
FOREHEAD = [
    ([(-0.01, 0.00), (0.14, 0.03), (0.26, -0.01), (0.37, 0.01)], [0.0075, 0.0070, 0.0058, 0.0030]),
    ([(0.00, 0.38), (0.12, 0.35), (0.24, 0.30), (0.36, 0.27)], [0.0080, 0.0068, 0.0055, 0.0025]),
    ([(-0.01, 0.76), (0.09, 0.69), (0.20, 0.61), (0.30, 0.55), (0.40, 0.52)], [0.0090, 0.0075, 0.0062, 0.0065, 0.0028]),
    ([(0.00, 1.13), (0.07, 1.04), (0.14, 0.93), (0.24, 0.87), (0.34, 0.83), (0.41, 0.82)], [0.0088, 0.0078, 0.0072, 0.0062, 0.0055, 0.0028]),
    ([(0.065, 0.55), (0.135, 0.49), (0.19, 0.47)], [0.0008, 0.0048, 0.0008]),
    ([(0.200, 1.19), (0.29, 1.10), (0.38, 1.08)], [0.0015, 0.0062, 0.0025]),
    ([(0.010, 1.52), (0.06, 1.36), (0.105, 1.24)], [0.0075, 0.0058, 0.0012]),
]


def head_frame(p):
    """Metres down the face, toward the forehead, and the angle round the face from its middle."""
    rel = p - zebra.HEAD_TOP
    s = rel @ zebra.AXIS
    d = rel @ zebra.FACE
    return s, d, np.arctan2(np.abs(p[:, 0]), d + 0.055)


def stripes_on_head(p, seed):
    """Distance outside the dark stripes of the head: negative on a stripe."""
    out = np.full(len(p), 1.0)
    near = np.nonzero((p[:, 1] > 0.60) & (p[:, 2] > 1.12))[0]
    if not len(near):
        return out
    rng = np.random.default_rng(seed + 50)
    q = p[near]
    s, d, around = head_frame(q)
    warp = np.stack([kit.noise(q * 17.0, seed + 11), kit.noise(q * 15.0, seed + 12), kit.noise(q * 19.0, seed + 13)], 1)
    at = (q + warp * 0.0050 + kit.noise(q * 45.0, seed + 14)[:, None] * 0.0013)[:, 1:3]
    swell = 1.0 + 0.24 * kit.noise(q * 22.0, seed + 15)
    # the cheek's strokes stop short of the front of the face, where the lines along the nose take over
    side_on = np.where(s < 0.02, 1.0, np.maximum(kit.smooth(0.70, 1.14, around), kit.smooth(0.10, 0.04, s)))
    best = np.full(len(q), 1.0)
    for points, widths in cheek_strokes():
        pts, widths = spline(np.array(points) + rng.normal(0, 0.0035, (len(points), 2)), widths)
        dist, w = along_curve(at, pts, widths)
        best = np.minimum(best, dist - w * rng.uniform(0.85, 1.15) * swell * side_on + 0.004 * (1 - side_on))
    flat = np.stack([s + warp[:, 0] * 0.004,
                     (around + warp[:, 1] * 0.05 + np.where(q[:, 0] < 0, 0.03, -0.02) * kit.smooth(0.0, 0.3, around)) * 0.075], 1)
    facing = kit.smooth(-0.035, 0.02, s) * kit.smooth(1.75, 1.45, around) * kit.smooth(0.92, 0.95, q[:, 1])
    for points, widths in FOREHEAD:
        pts = np.array(points, float)
        if pts[0, 1] > 0:
            pts = pts + rng.normal(0, 1.0, pts.shape) * (0.006, 0.030)
        pts, widths = spline(pts * (1.0, 0.075), widths)
        dist, w = along_curve(flat, pts, widths)
        best = np.minimum(best, dist - w * rng.uniform(0.85, 1.15) * swell * facing + 0.004 * (1 - facing))
    out[near] = best
    return out


def stripes_on_body(p, seed):
    """Coverage 0..1 of dark stripes and of faint shadow stripes over the whole body but the head."""
    rng = np.random.default_rng(seed)
    warp = np.stack([kit.noise(p * 4.1, seed + 1), kit.noise(p * 3.7, seed + 2), kit.noise(p * 4.4, seed + 3)], 1)
    fine = np.stack([kit.noise(p * 15.0, seed + 4), kit.noise(p * 14.0, seed + 5), kit.noise(p * 16.0, seed + 6)], 1)
    low = kit.smooth(0.25, 0.75, p[:, 2])[:, None]  # the legs' narrow rings stand only a little warping
    q = p + warp * (0.017 + 0.015 * low) + fine * (0.005 + 0.002 * low)
    at = q[:, 1:3]
    swell = 1.0 + 0.28 * kit.noise(p * 7.5, seed + 7) + 0.12 * kit.noise(p * 23.0, seed + 8)
    dark = np.full(len(p), 1.0)
    faint = np.full(len(p), 1.0)
    strokes = body_strokes()
    s, _, _ = head_frame(p)
    on_head = kit.smooth(-0.015, 0.075, s) * kit.smooth(0.90, 0.95, p[:, 1]) * kit.smooth(1.08, 1.15, p[:, 2])
    for points, widths, shadow in strokes:
        pts = np.array(points, float)
        leg = pts[:, 1].max() < 0.73 and pts[:, 1].max() - pts[:, 1].min() < 0.05
        jitter = rng.normal(0, 0.006 if leg else 0.016, 2)
        pts = pts + jitter + rng.normal(0, 0.004 if leg else 0.010, pts.shape)
        pts, widths = spline(pts, widths)
        # every random number is drawn before anything is skipped: the coat is painted a piece at a time,
        # and each piece has to come to the same stripes
        broad = rng.uniform(0.65 if leg else 0.86, 1.25 if leg else 1.12)
        fork = rng.integers(8, len(pts) - 8) if not leg and rng.random() < 0.5 else None
        lo, hi = pts.min(0) - 0.14, pts.max(0) + 0.14
        near = np.nonzero((at[:, 0] > lo[0]) & (at[:, 0] < hi[0]) & (at[:, 1] > lo[1]) & (at[:, 1] < hi[1]))[0]
        if not len(near):
            continue
        d, w = along_curve(at[near], pts, widths)
        w = w * broad * swell[near]
        dark[near] = np.minimum(dark[near], d - w)
        if shadow:
            # a brownish shadow stripe in the white above and behind each broad rump band
            d2, t2 = kit.polyline(at[near] + (0.012, -0.070), pts)
            faint[near] = np.minimum(faint[near], d2 - 0.013 * swell[near] * np.sin(math.pi * np.clip(t2, 0.05, 0.95)))
        if fork is not None:  # a short fork leaving the band
            i = fork
            start = pts[i]
            along = pts[i + 1] - pts[i - 1]
            side = np.array((-along[1], along[0])) / np.linalg.norm(along)
            along = along / np.linalg.norm(along)
            spur = spline([start, start + side * 0.033 + along * 0.022, start + side * 0.058 + along * 0.060], [1, 1, 1])[0]
            d3, t3 = kit.polyline(at[near], spur)
            dark[near] = np.minimum(dark[near], d3 - 0.013 * (1 - t3) * swell[near])
    # the body's bands thin out and end as they reach the face, whose own strokes take over
    return np.minimum(dark + 0.06 * on_head, stripes_on_head(p, seed)), faint + on_head


def paint_face(colour, p, dark, seed):
    """Over the head's stripes: the tan and black of the nose, the skin of eye, nostril and mouth."""
    s, d, around = head_frame(p)
    x = p[:, 0]
    wob = kit.noise(p * 17.0, seed + 11) * 0.0070 + kit.noise(p * 43.0, seed + 12) * 0.0022
    # rusty tan down the front of the nose just above the muzzle
    tan = kit.smooth(0.30, 0.36, s) * kit.smooth(0.9, 0.3, around)
    colour = colour + (np.array((0.42, 0.25, 0.15)) - colour) * (tan * (1 - dark) * 0.6)[:, None]
    muzzle = kit.smooth(0.375, 0.425, s + wob * 2.2 + 0.20 * np.clip(-d - 0.04, 0, 0.1))
    colour = colour + (MUZZLE - colour) * muzzle[:, None]
    # skin round the eye
    eye = np.linalg.norm(np.stack([np.abs(x), p[:, 1], p[:, 2]], 1) - zebra.EYE, axis=1)
    colour = colour + (BLACK - colour) * kit.smooth(0.040, 0.028, eye)[:, None]
    # lips a little paler than the muzzle, the mouth a black slit between them
    side = np.stack([np.abs(x), p[:, 1], p[:, 2]], 1)
    mouth, _ = kit.polyline(side, zebra.MOUTH)
    colour = colour + (np.array((0.23, 0.19, 0.17)) - colour) * (kit.smooth(0.024, 0.010, mouth) * muzzle)[:, None]
    colour = colour * (1 - 0.92 * kit.smooth(0.0090, 0.0042, mouth))[:, None]
    # nostrils: a soft grey rim round a black hollow
    hole = side - zebra.NOSTRIL
    long = hole @ zebra.NOSTRIL_LONG
    across = np.linalg.norm(hole - long[:, None] * zebra.NOSTRIL_LONG, axis=1)
    r = np.sqrt((long / 0.030) ** 2 + (across / 0.018) ** 2)
    colour = colour + (np.array((0.29, 0.235, 0.21)) - colour) * kit.smooth(1.70, 1.20, r)[:, None]
    colour = colour + (np.array((0.012, 0.008, 0.007)) - colour) * kit.smooth(1.10, 0.78, r)[:, None]
    return colour


def paint(p, normal, part, seed):
    """p, normal (n, 3), part (n) numbered as build.PART_NAMES. Returns colour (sRGB), roughness and
    the height of the hair for the normal map."""
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    body = part == 0
    dark, faint = stripes_on_body(p, seed)
    cover = kit.smooth(0.0032, -0.0032, dark)
    colour = WHITE + (SHADOW - WHITE) * (kit.smooth(0.016, -0.012, faint) * 0.5 * kit.smooth(0.0, 0.025, dark))[:, None]
    # inside of the upper legs and between them: nearly unmarked
    inner = kit.smooth(0.10, 0.03, np.abs(x)) * kit.smooth(0.80, 0.60, z) * kit.smooth(0.15, 0.45, -normal[:, 0] * np.sign(x))
    cover = cover * (1 - 0.8 * inner)
    # the stripe along the back and the one under the belly
    spine = np.abs(x + 0.013 * kit.noise(p * 9.0, seed + 20))
    cover = np.maximum(cover, kit.smooth(0.028, 0.020, spine) * kit.smooth(0.55, 0.75, normal[:, 2]) * kit.smooth(0.42, 0.30, y) * (z > 0.9))
    beside = kit.smooth(0.055, 0.035, spine) * kit.smooth(0.020, 0.030, spine) * kit.smooth(0.55, 0.75, normal[:, 2]) * kit.smooth(0.0, -0.3, y) * (z > 0.9)
    cover = cover * (1 - beside)
    cover = np.maximum(cover, kit.smooth(0.040, 0.025, spine) * kit.smooth(-0.6, -0.85, normal[:, 2]) * (z < 0.75) * (z > 0.5))
    colour = colour + (BLACK - colour) * cover[:, None]

    head = body & (y > 0.90) & (z > 1.08)
    colour[head] = paint_face(colour[head], p[head], cover[head], seed)

    # mane: every hair has the colour of the neck where it grows, so the stripes run on up, dark tipped
    mane = part == 4
    if mane.any():
        roots = np.array(zebra.ROOTS)
        base_d, t = kit.polyline(p[mane][:, 1:3], roots)
        lengths = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(roots, axis=0), axis=1))])
        at = t * lengths[-1]
        root = np.stack([np.where(p[mane][:, 0] < 0, -0.035, 0.035),
                         np.interp(at, lengths, roots[:, 0]), np.interp(at, lengths, roots[:, 1]) - 0.022], 1)
        m_dark, _ = stripes_on_body(root, seed)
        m = WHITE + (BLACK - WHITE) * kit.smooth(0.0035, -0.0035, m_dark)[:, None]
        m = m + (BLACK - m) * kit.smooth(0.056, 0.082, base_d + 0.006 * kit.noise(p[mane] * 160, seed))[:, None]
        colour[mane] = m

    ear = part == 1
    if ear.any():
        q = p[ear]
        up = q[:, 2] - zebra.EAR_BASE[2]
        side = np.sign(q[:, 0])
        front = np.stack([0.45 * side, np.ones(len(q)), np.zeros(len(q))], 1) / math.hypot(0.45, 1.0)
        inside = kit.smooth(0.15, 0.50, np.einsum("ij,ij->i", normal[ear], front))
        back = np.where((np.sin((up + 0.008 * kit.noise(q * 30, seed)) / 0.062 * 2 * math.pi) > 0.25)[:, None], BLACK, WHITE)
        # soft pale hair inside, darker down in the hollow, a dark rim round it
        axis = np.abs(q[:, 0]) - (zebra.EAR_BASE[0] + (zebra.EAR_TIP[0] - zebra.EAR_BASE[0]) * up / 0.157)
        strands = kit.noise(np.stack([q[:, 0] * 420, q[:, 1] * 420, q[:, 2] * 70], 1), seed + 31)
        fur = np.array((0.60, 0.53, 0.46)) + (strands * 0.20)[:, None]
        fur = fur * (1 - 0.35 * kit.smooth(0.016, 0.0, np.abs(axis)))[:, None]
        fur = fur + (BLACK - fur) * kit.smooth(0.019, 0.027, np.abs(axis))[:, None]
        e = back + (fur - back) * (inside * kit.smooth(-0.005, 0.03, up))[:, None]
        e = e + (BLACK - e) * kit.smooth(0.112, 0.134, up)[:, None]
        colour[ear] = colour[ear] + (e - colour[ear]) * kit.smooth(-0.012, 0.022, up)[:, None]  # the root is coat

    tail = part == 5
    if tail.any():
        q = p[tail]
        rings = np.sin((q[:, 2] + 0.01 * kit.noise(q * 14, seed)) / 0.055 * 2 * math.pi) > 0.1
        t = np.where(rings[:, None], BLACK, WHITE)
        strands = kit.noise(np.stack([q[:, 0] * 260, q[:, 1] * 260, q[:, 2] * 18], 1), seed + 30)
        tuft = kit.smooth(0.86, 0.74, q[:, 2] + 0.035 * strands)
        hair = BLACK * (1.0 + 0.5 * np.clip(strands, -0.4, 1.0))[:, None]
        hair = hair + (WHITE * 0.7 - hair) * (kit.smooth(0.35, 0.7, strands) * kit.smooth(0.62, 0.78, q[:, 2]))[:, None]
        t = t + (hair - t) * tuft[:, None]
        colour[tail] = t

    colour[part == 3] = HOOF * (1 + 0.25 * kit.noise(p[part == 3] * np.array((180, 180, 30)), seed))[:, None]
    eyes = part == 2
    if eyes.any():
        # a dark brown ball with a painted glint up and to the front
        glint = np.stack([0.80 * np.sign(p[eyes][:, 0]), np.full(eyes.sum(), 0.38), np.full(eyes.sum(), 0.47)], 1)
        lit = kit.smooth(0.955, 0.985, np.einsum("ij,ij->i", normal[eyes], glint / np.linalg.norm(glint, axis=1)[:, None]))
        colour[eyes] = np.array((0.045, 0.026, 0.016)) + (np.array((0.95, 0.96, 1.0)) - (0.045, 0.026, 0.016)) * lit[:, None] * 0.25  # the sun and sky do the rest
    colour[part == 7] = (0.075, 0.055, 0.048)
    lids = part == 6
    if lids.any():
        # grey-brown skin, dark along the edge
        rel = p[lids] - np.array(zebra.EYE)
        edge = kit.smooth(0.012, 0.019, np.abs(rel[:, 0]) - 0.002)
        colour[lids] = np.array((0.175, 0.130, 0.105)) - np.array((0.10, 0.075, 0.060)) * edge[:, None]

    # a little shade in the hollows between the muscles
    colour = colour * (1.0 + 6.0 * zebra.relief(p) * body)[:, None]
    # hair: the black is a little brown and faded, the white warm and uneven
    grain = kit.noise(p * 210.0, 5)
    patch = kit.noise(p * 6.0, seed + 40) * 0.6 + kit.noise(p * 19.0, seed + 41) * 0.4
    luma = colour.mean(1)
    colour = colour * (1.0 + 0.055 * grain[:, None] + (0.055 * patch * np.where(luma < 0.4, 2.2, 0.7))[:, None])
    # red earth on the lower legs, a trace under the belly
    red = kit.smooth(0.46, 0.06, z) * (0.42 + 0.30 * kit.noise(p * 26.0, seed + 42) + 0.15 * kit.noise(p * 90, 3))
    red += 0.07 * kit.smooth(0.85, 0.55, z) * kit.smooth(0.0, -0.8, normal[:, 2])
    red[(part == 2) | (part == 6) | (part == 7)] = 0
    red[part == 3] *= 0.3
    colour = colour + (DUST - colour) * np.clip(red, 0, 0.6)[:, None]

    rough = np.full(len(p), 0.66)
    rough[part == 2] = 0.08
    rough[(part == 6) | (part == 7)] = 0.55
    rough[part == 3] = 0.45
    rough[(part == 4) | (part == 5)] = 0.75
    rough += 0.05 * patch - 0.04 * cover

    height = hair_height(p, normal, part)
    return np.clip(colour, 0, 1), np.clip(rough, 0.05, 1), height


def flow(p, normal, part):
    """Which way the hair lies: back along the trunk and neck, down the legs, down the face."""
    y, z = p[:, 1], p[:, 2]
    along = np.tile(np.array((0.0, -0.95, -0.3)), (len(p), 1))
    down = np.array((0.0, -0.1, -1.0))
    legs = kit.smooth(0.90, 0.62, z)[:, None]
    along = along + (down - along) * legs
    neck = (kit.smooth(0.45, 0.65, y) * kit.smooth(0.95, 1.15, z))[:, None]
    along = along + (np.array((0.0, -0.75, -0.65)) - along) * neck
    head = (kit.smooth(0.98, 1.05, y) * kit.smooth(1.05, 1.15, z))[:, None]
    along = along + (zebra.AXIS - along) * head
    along[(part == 4)] = (0.0, -0.45, 0.89)
    along[(part == 5)] = down
    along -= normal * np.einsum("ij,ij->i", along, normal)[:, None]
    return along / np.maximum(np.linalg.norm(along, axis=1), 1e-6)[:, None]


def fur_length(p, normal, part):
    """0..1 of the kind's longest hair (see animal_model.gd): the mane and the tail's tuft; the coat is short."""
    y, z = p[:, 1], p[:, 2]
    long = np.full(len(p), 0.26)
    long += 0.10 * kit.smooth(0.0, -0.7, normal[:, 2])
    long += (0.14 - long) * kit.smooth(0.75, 0.45, z)
    head = (part == 0) & (y > 0.90) & (z > 1.08)
    if head.any():
        s, d, _ = head_frame(p[head])
        face = np.interp(s, (0.0, 0.10, 0.30, 0.42, 0.50), (0.24, 0.16, 0.12, 0.05, 0.035))
        side = np.stack([np.abs(p[head, 0]), y[head], z[head]], 1)
        face *= kit.smooth(0.030, 0.042, np.linalg.norm(side - zebra.EYE, axis=1))
        face *= kit.smooth(0.016, 0.030, np.linalg.norm(side - zebra.NOSTRIL, axis=1))
        face *= kit.smooth(0.006, 0.014, kit.polyline(side, zebra.MOUTH)[0])
        long[head] = face
    long[part == 1] = 0.34
    long[part == 4] = 1.0
    tail = part == 5
    long[tail] = 0.25 + 0.75 * kit.smooth(0.90, 0.72, z[tail])
    for bare in (2, 3, 6, 7):
        long[part == bare] = 0
    return np.clip(long, 0, 1)


def fur_flow(p, normal):
    """As flow, for the coat; the mane's brush (over the neck's crest) stands up."""
    lies = flow(p, normal, np.zeros(len(p), int))
    brush = (np.abs(p[:, 0]) < 0.020) & (p[:, 2] > np.interp(p[:, 1], [q[0] for q in reversed(zebra.crest())], [q[1] for q in reversed(zebra.crest())]) - 0.01) & (p[:, 1] > 0.28) & (p[:, 1] < 1.02)
    lies[brush] = (0.0, -0.45, 0.89)
    return lies


def hair_height(p, normal, part):
    """Metres. Short strands: noise drawn out along the way the hair lies."""
    f = flow(p, normal, part)
    a = np.einsum("ij,ij->i", p, f)
    q = p - f * (a * 0.84)[:, None]
    h = kit.noise(q * 170.0, 90) * 0.00038 + kit.noise(q * 370.0, 91) * 0.00018
    h += kit.noise(p * 22.0, 92) * 0.0002
    h += zebra.relief(p) * (part == 0)  # the muscles
    h[(part == 2) | (part == 6) | (part == 7)] = 0
    h[part == 3] = kit.noise(p[part == 3] * np.array((300, 300, 40)), 93) * 0.0004
    return h
