"""Footwear, made for each foot's own size: the bodies' own shoes are pale, and thinned they read as
bare feet. A sole with an edge that shows, an upper with laces or a strap, a neck that goes up into
the trouser leg; or a sandal, with the foot in it. Painted here too."""
import numpy as np

import folk

# style: (upper, sole edge, sole, laces or None, what strap or None)
STYLES = {
    "shoe_black": ((0.035, 0.032, 0.032), (0.50, 0.36, 0.20), (0.015, 0.013, 0.012), (0.42, 0.40, 0.36), None),
    "boot_brown": ((0.170, 0.085, 0.040), (0.62, 0.47, 0.27), (0.045, 0.030, 0.022), (0.055, 0.035, 0.025), None),
    "boot_strap": ((0.045, 0.040, 0.038), (0.34, 0.32, 0.30), (0.018, 0.016, 0.015), None, (0.16, 0.15, 0.14)),
    "shoe_brown": ((0.115, 0.050, 0.030), (0.52, 0.38, 0.22), (0.030, 0.020, 0.016), (0.035, 0.022, 0.016), None),
    "sandal": ((0.120, 0.065, 0.035), (0.36, 0.26, 0.15), (0.030, 0.022, 0.018), None, None),
    "trainer_white": ((0.55, 0.56, 0.58), (0.93, 0.92, 0.87), (0.80, 0.79, 0.74), (0.90, 0.90, 0.90), (0.62, 0.08, 0.06)),
    "trainer_blue": ((0.05, 0.11, 0.30), (0.90, 0.88, 0.82), (0.74, 0.72, 0.66), (0.90, 0.90, 0.88), (0.85, 0.85, 0.85)),
    "trainer_dark": ((0.09, 0.09, 0.10), (0.86, 0.85, 0.80), (0.70, 0.68, 0.62), (0.75, 0.75, 0.75), (0.75, 0.45, 0.05)),
}
SOLE_U = 0.14  # of the picture's width, at each side, is the sole's edge
# along the foot from heel to toe: (share of the length, half width, height), in half widths of the foot
LAST = [(0.00, 0.55, 0.070), (0.07, 0.80, 0.098), (0.27, 0.84, 0.112), (0.46, 0.88, 0.088), (0.66, 1.00, 0.066),
        (0.85, 0.94, 0.054), (0.96, 0.68, 0.043), (1.00, 0.36, 0.033)]
FAR_LAST = [LAST[0], LAST[2], LAST[4], LAST[7]]


def picture(style, size):
    """u (across) goes round the foot from one edge of the sole over the top to the other, v (down) from
    heel to toe."""
    upper, edge, sole, laces, strap = STYLES[style]
    u = (np.arange(size) + 0.5) / size
    u, v = np.meshgrid(u, u)
    rgb = np.empty((size, size, 3), np.float32)
    rgb[:] = upper
    rgb *= (1.0 + (folk._noise(size, 6, 11) - 0.5) * 0.18)[..., None]
    side = np.minimum(u, 1.0 - u)  # 0 at the ground, 0.5 along the top
    if laces is not None:
        top = (np.abs(u - 0.5) < 0.085) & (v > 0.36) & (v < 0.70)
        rgb[top] = np.array(upper) * 0.55
        cross = top & (((v * 17.0 + np.abs(u - 0.5) * 9.0) % 1.0) < 0.36)
        rgb[cross] = laces
    if strap is not None:
        rgb[(np.abs(v - 0.50) < 0.055) & (side > SOLE_U + 0.03)] = strap
        if style.startswith("trainer"):  # a stripe down each side
            rgb[(np.abs(side - 0.27) < 0.030) & (v > 0.12) & (v < 0.72)] = strap
    # a seam round the toe cap and the heel
    rgb[((np.abs(v - 0.80) < 0.006) | (np.abs(v - 0.14) < 0.006)) & (side > SOLE_U)] *= 0.55
    # the sole, its edge, and the line between it and the upper
    rgb[side < SOLE_U] = sole
    rgb[(side > SOLE_U * 0.45) & (side < SOLE_U)] = edge
    rgb[(side >= SOLE_U) & (side < SOLE_U + 0.022)] = np.array(edge) * 0.45
    rgb[u < 0.035] = (0.06, 0.05, 0.045)  # what touches the ground, and the colour of the sock
    return np.dstack([np.clip(rgb, 0, 1), np.ones((size, size))])


class _Build:
    def __init__(self, body):
        self.body = body
        self.verts, self.faces, self.uvs, self.weights = [], [], [], []

    def point(self, p, bones):
        row = np.zeros(len(self.body.bones))
        for name, share in bones:
            row[self.body.index[name]] += share
        self.verts.append(p)
        self.weights.append(row)
        return len(self.verts) - 1

    def face(self, ids, uvs, out):
        """Wound so that it faces the way `out` points."""
        p = np.array([self.verts[i] for i in ids])
        n = np.cross(p[1] - p[0], p[2] - p[0]) + (np.cross(p[2] - p[0], p[3] - p[0]) if len(ids) == 4 else 0)
        if np.dot(n, out) < 0:
            ids, uvs = ids[::-1], uvs[::-1]
        self.faces.append(list(ids))
        self.uvs.append(list(uvs))

    def mesh(self):
        return folk.Mesh(np.array(self.verts), self.faces, self.uvs, np.array(self.weights))


def _foot(body, side):
    """(middle x, heel z, toe z, half width) of the foot, from the person's own shoe."""
    v = body.meshes["Shoes"].verts
    v = v[(v[:, 0] * side > 0) & (v[:, 1] < 0.06)]
    x0, x1 = np.percentile(v[:, 0], 1), np.percentile(v[:, 0], 99)
    return (x0 + x1) / 2, float(v[:, 2].max()), float(v[:, 2].min()), min(0.056, max(0.044, (x1 - x0) / 2))


def _tube(build, rings, sides, bones, uv_of, start=0.0):
    """Rings of (centre, radius across, radius along) joined round: a neck, an ankle, a strap."""
    ids = []
    for k, (c, rx, rz) in enumerate(rings):
        ids.append([build.point(np.array((c[0] + rx * np.cos(start + 2 * np.pi * i / sides), c[1],
                                          c[2] + rz * np.sin(start + 2 * np.pi * i / sides))), bones[k])
                    for i in range(sides)])
    for k in range(len(rings) - 1):
        for i in range(sides):
            j = (i + 1) % sides
            a = start + 2 * np.pi * (i + 0.5) / sides
            build.face([ids[k][i], ids[k][j], ids[k + 1][j], ids[k + 1][i]],
                       [uv_of(i / sides, k), uv_of((i + 1) / sides, k), uv_of((i + 1) / sides, k + 1),
                        uv_of(i / sides, k + 1)], (np.cos(a), 0, np.sin(a)))


def footwear(body, lod):
    """(shoes Mesh in the shoe picture's coordinates, skin Mesh or None, in the person's skin picture's)."""
    style = body.feet
    sandal = style == "sandal"
    shoe, skin = _Build(body), _Build(body)
    # a plain patch of the person's own skin, off the back of a hand
    flesh = body.meshes["Skin"]
    hand = [k for k, f in enumerate(flesh.faces) if flesh.verts[f][:, 0].mean() > body.wrist + 0.035]
    patch = np.array(flesh.uvs[hand[len(hand) // 2]]).mean(axis=0)
    skin_uv = lambda u, k: (float(patch[0] + (u - 0.5) * 0.008), float(patch[1] + k * 0.004))
    for side, name in ((-1.0, "Left"), (1.0, "Right")):
        x, heel, toe, half = _foot(body, side)
        length = heel - toe
        foot = [(name + "Foot", 1.0)]
        rows = LAST if lod == 0 else FAR_LAST
        boot = style.startswith("boot")
        # the upper and the sole in one skin: (across in half widths, height as a share, picture u)
        trainer = style.startswith("trainer")
        under = 0.030 if trainer else 0.024
        rings = []
        for t, w, h in rows:
            z = heel - t * length
            w *= half
            if sandal:  # only the sole: the foot lies on it
                cut = [(-w * 1.06, 0.0), (-w * 1.10, 0.022), (w * 1.10, 0.022), (w * 1.06, 0.0)]
                us = [0.0, SOLE_U, 1.0 - SOLE_U, 1.0]
            else:
                top = h + (0.012 if boot and 0.05 < t < 0.5 else 0.0)
                cut = [(-w * 1.00, 0.0), (-w * 1.10, under), (-w * 0.93, under + 0.005), (-w * 0.90, top * 0.72),
                       (-w * 0.55, top * 0.95), (0.0, top)]
                if lod:
                    cut = [cut[0], cut[1], cut[3], cut[5]]
                us = [0.0, SOLE_U, SOLE_U + 0.02, 0.30, 0.40, 0.5]
                if lod:
                    us = [us[0], us[1], us[3], us[5]]
                cut = cut + [(-a, b) for a, b in cut[-2::-1]]
                us = us + [1.0 - a for a in us[-2::-1]]
            lift = 0.010 * max(0.0, (t - 0.8) / 0.2)  # the toe turns up a little
            rings.append(([shoe.point(np.array((x + a, b + lift, z)), foot) for a, b in cut],
                          [(u, t) for u in us], np.array((x, 0.035, z))))
        for (a, ua, ca), (b, ub, cb) in zip(rings, rings[1:]):
            n = len(a)
            for i in range(n):
                j = (i + 1) % n
                middle = (shoe.verts[a[i]] + shoe.verts[a[j]] + shoe.verts[b[i]] + shoe.verts[b[j]]) / 4
                uvs = [ua[i], ua[j], ub[j], ub[i]]
                if j == 0:  # underneath
                    uvs = [(0.02, ua[0][1]), (0.06, ua[0][1]), (0.06, ub[0][1]), (0.02, ub[0][1])]
                shoe.face([a[i], a[j], b[j], b[i]], uvs, middle - (ca + cb) / 2)
        for (ids, uvs, c), out in ((rings[0], (0, 0, 1)), (rings[-1], (0, 0, -1))):
            for i in range(1, len(ids) - 1):
                shoe.face([ids[0], ids[i], ids[i + 1]], [uvs[0], uvs[i], uvs[i + 1]], out)

        # the ankle: up into the trouser leg, so that no gap shows between them
        ankle = body.heads[name + "Foot"]
        leg = [(name + "LowerLeg", 1.0)]
        both = [(name + "LowerLeg", 0.5), (name + "Foot", 0.5)]
        low = 0.050 if sandal else 0.078
        sides = 10 if lod == 0 else 6
        necks = [((x, low, ankle.z + 0.004), 0.036 if sandal else 0.043, 0.045 if sandal else 0.054),
                 ((ankle.x, ankle.y + 0.045, ankle.z), 0.040, 0.043),
                 ((ankle.x, ankle.y + 0.135, ankle.z - 0.004), 0.046, 0.048)]
        if boot:
            necks[1] = ((ankle.x, ankle.y + 0.050, ankle.z), 0.049, 0.054)
        if sandal:
            _tube(skin, necks, sides, [foot, both, leg], skin_uv)
        else:
            _tube(shoe, necks[:2], sides, [foot, both], lambda u, k: (0.30 + 0.12 * u, 0.02 + 0.10 * k))
            # the sock, dark
            _tube(shoe, necks[1:], sides, [both, leg], lambda u, k: (0.008 + 0.016 * u, 0.3 + 0.1 * k))
        if sandal:
            # the foot, its toes level with the end of the sole
            last = [(0.04, 0.55, 0.052), (0.16, 0.72, 0.082), (0.40, 0.70, 0.084), (0.66, 0.92, 0.050),
                    (0.86, 0.88, 0.040), (0.95, 0.66, 0.034)]
            if lod:
                last = [last[0], last[2], last[3], last[5]]
            ring = []
            for t, w, h in last:
                w, z = w * half, heel - t * length
                cut = [(-w, 0.023), (-w * 0.92, 0.023 + (h - 0.023) * 0.7), (-w * 0.35, h), (w * 0.45, h * 0.97),
                       (w, 0.023 + (h - 0.023) * 0.55), (w * 0.95, 0.023)]
                ring.append(([skin.point(np.array((x + a * (-side), b, z)), foot) for a, b in cut],
                             np.array((x, 0.035, z))))
            for k, ((a, ca), (b, cb)) in enumerate(zip(ring, ring[1:])):
                for i in range(len(a) - 1):
                    middle = (skin.verts[a[i]] + skin.verts[a[i + 1]] + skin.verts[b[i]] + skin.verts[b[i + 1]]) / 4
                    skin.face([a[i], a[i + 1], b[i + 1], b[i]],
                              [skin_uv(i / 5, k), skin_uv((i + 1) / 5, k), skin_uv((i + 1) / 5, k + 1),
                               skin_uv(i / 5, k + 1)], middle - (ca + cb) / 2)
            for (ids, c), out in ((ring[0], (0, 0, 1)), (ring[-1], (0, 0, -1))):
                for i in range(1, len(ids) - 1):
                    skin.face([ids[0], ids[i], ids[i + 1]], [skin_uv(0.5, 0)] * 3, out)
            # the straps: over the toes, over the instep and round the heel
            for t, w, h, wide in ((0.72, 0.99, 0.050, 0.030), (0.45, 0.80, 0.086, 0.022), (0.12, 0.76, 0.064, 0.016)):
                w, z = w * half + 0.004, heel - t * length
                over = [(-w * 1.04, 0.020), (-w * 0.93, h * 0.82), (-w * 0.35, h + 0.005), (w * 0.45, h + 0.003),
                        (w * 1.01, h * 0.70), (w * 1.04, 0.020)]
                ends = [[shoe.point(np.array((x + a * (-side), b, z + d)), foot) for a, b in over]
                        for d in (wide / 2, -wide / 2)]
                for i in range(len(over) - 1):
                    middle = (shoe.verts[ends[0][i]] + shoe.verts[ends[1][i + 1]]) / 2
                    shoe.face([ends[0][i], ends[0][i + 1], ends[1][i + 1], ends[1][i]],
                              [(0.30, 0.2), (0.42, 0.2), (0.42, 0.26), (0.30, 0.26)], middle - np.array((x, 0.03, z)))
    return shoe.mesh(), skin.mesh() if sandal else None
