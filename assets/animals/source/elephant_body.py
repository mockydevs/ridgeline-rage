"""The African bush elephant of Tsavo (Loxodonta africana): one body for the cow, the bull and the
calf, each made by make() with its own proportions. Metres; +Y forward, +Z up, +X its right.

Every number below is the adult cow's (2.6 m at the shoulder). make() turns them into the kind's own."""
import math

import numpy as np

import far
import kit
import rig
from kit import Cone, Ell, Mass

CURRENT = None  # the kind being built, for the coat and the movement

NECK_BASE = (0, 0.85, 2.10)
SKULL = (0, 1.40, 2.22)  # the head's joint, and the point a bigger head grows about
MUZZLE = (0, 2.05, 1.95)
FRONT = {"scap": (0.30, 0.62, 2.25), "shoulder": (0.40, 0.98, 1.78), "elbow": (0.40, 0.78, 1.36),
         "knee": (0.38, 0.89, 0.70), "fetlock": (0.38, 0.90, 0.30), "coronet": (0.38, 0.92, 0.14), "sole": (0.38, 0.93, 0.0)}
HIND = {"hip": (0.36, -0.98, 2.02), "stifle": (0.40, -0.85, 1.26), "hock": (0.38, -1.08, 0.58),
        "fetlock": (0.38, -1.08, 0.28), "coronet": (0.38, -1.05, 0.14), "sole": (0.38, -1.04, 0.0)}
# the hanging trunk, base to tip, as (y, z), and its radius at each of those places
TRUNK = [(1.99, 2.12), (2.16, 1.90), (2.27, 1.67), (2.32, 1.43), (2.34, 1.19), (2.34, 0.96), (2.34, 0.74),
         (2.34, 0.55), (2.35, 0.38), (2.38, 0.25), (2.44, 0.17), (2.53, 0.16)]
TRUNK_RADII = [0.255, 0.205, 0.170, 0.142, 0.118, 0.104, 0.091, 0.080, 0.070, 0.061, 0.053, 0.046]
TAIL = [(0, -1.60, 2.04), (0, -1.73, 1.76), (0, -1.78, 1.40), (0, -1.78, 1.02)]
EYE = (0.370, 1.875, 2.17)
# the ear: height, then how far behind its root the front and the back edge are (the shape of Africa)
EAR_W = [2.92, 2.85, 2.68, 2.46, 2.20, 2.00, 1.82, 1.66, 1.52, 1.40, 1.30]
EAR_FRONT = [0.14, 0.02, -0.02, -0.03, -0.02, 0.00, 0.03, 0.11, 0.22, 0.33, 0.45]
EAR_BACK = [0.34, 0.66, 0.95, 1.08, 1.09, 0.99, 0.82, 0.72, 0.66, 0.60, 0.50]
EAR_HINGE = (0.37, 1.60, 2.35)
EAR_FOLD = 2.615  # the height of the hem of the upper rim
TUSK = [(0.170, 1.90, 1.93), (0.225, 2.10, 1.62), (0.285, 2.34, 1.38), (0.305, 2.64, 1.29), (0.255, 2.92, 1.40)]


def _unit(v):
    v = np.array(v, float)
    return v / np.linalg.norm(v)


def trunk_rings(along, front):
    """The creases of a trunk, `along` metres down it (an adult cow's) and `front` 1 on its front to -1
    behind: -1 at the bottom of a groove to 1 on a swell, times how deep it is there. No two rings are
    alike in width or depth, and the back is nearly flat."""
    phase = along / 0.085 + 0.42 * np.sin(along * 11.3) + 0.23 * np.sin(along * 29.0 + 1.3)
    deep = 0.45 + 0.85 * np.abs(np.sin(along * 37.0 + 0.5)) ** 1.5
    return np.sin(phase * 2 * math.pi) * deep * np.clip(0.85 + 0.75 * front, 0.2, 1.5)


class TrunkRinged(Cone):
    """A segment of trunk, creased across."""

    def __init__(self, bone, a, b, ra, rb, depth, scale, start, **kw):
        super().__init__(bone, a, b, ra, rb, **kw)
        self.depth, self.scale, self.start = depth, scale, start

    def dist(self, x, y, z):
        d = super().dist(x, y, z)
        way = self.b - self.a
        way = way / np.linalg.norm(way)
        along = (x - self.a[0]) * way[0] + (y - self.a[1]) * way[1] + (z - self.a[2]) * way[2]
        ahead = np.array((0.0, -way[2], way[1]))  # across the trunk, to its front
        out = [x - self.a[0] - along * way[0], y - self.a[1] - along * way[1], z - self.a[2] - along * way[2]]
        front = (out[1] * ahead[1] + out[2] * ahead[2]) / np.maximum(np.sqrt(out[0] ** 2 + out[1] ** 2 + out[2] ** 2), 1e-6)
        return d - self.depth * trunk_rings((along + self.start) / self.scale, front)


def ear_fold_line(back):
    """The height (the cow's) of the hem of an ear's upper rim, `back` metres behind its root: arched, and
    not quite even."""
    return EAR_FOLD - 0.20 * (back - 0.45) ** 2 + 0.018 * np.sin(back * 13.0)


def _eased(points, each=5):
    """A smooth curve (Catmull-Rom) through 2D points, `each` steps from one to the next."""
    p = np.array(points, float)
    p = np.concatenate([[2 * p[0] - p[1]], p, [2 * p[-1] - p[-2]]])
    out = [p[1]]
    for a, b, c, d in zip(p[:-3], p[1:-2], p[2:-1], p[3:]):
        for t in np.arange(1, each + 1) / each:
            out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    return [tuple(float(v) for v in q) for q in out]


class Ridge(Mass):
    """A round bar along a curve, one surface with no swelling where its pieces meet."""

    def __init__(self, bone, points, radius, k=0.05):
        super().__init__(bone, k, False)
        self.pieces = [Cone(bone, a, b, radius, radius) for a, b in zip(points[:-1], points[1:])]

    def dist(self, x, y, z):
        d = self.pieces[0].dist(x, y, z)
        for piece in self.pieces[1:]:
            d = np.minimum(d, piece.dist(x, y, z))
        return d

    def box(self):
        boxes = [piece.box() for piece in self.pieces]
        return np.min([b[0] for b in boxes], axis=0), np.max([b[1] for b in boxes], axis=0)


class Ringed(Cone):
    """A cone whose surface is pressed into rings along its own length (the trunk, loose skin)."""

    def __init__(self, bone, a, b, ra, rb, depth, pitch, start=0.0, **kw):
        super().__init__(bone, a, b, ra, rb, **kw)
        self.depth, self.pitch, self.start = depth, pitch, start

    def dist(self, x, y, z):
        d = super().dist(x, y, z)
        way = self.b - self.a
        way = way / np.linalg.norm(way)
        along = (x - self.a[0]) * way[0] + (y - self.a[1]) * way[1] + (z - self.a[2]) * way[2] + self.start
        wave = np.sin(along * (2 * math.pi / self.pitch) + 1.7 * np.sin(x * 23.0) * 0.4)
        return d + self.depth * wave


def make(name, label, scale, head_k, trunk_k, tusk_k, tusk_r, ear_k, leg_k, measures, strides, young=False, male=False):
    """scale: of the whole cow. head_k: the head against the body. trunk_k: the trunk against the head.
    tusk_k, tusk_r: length and base radius of tusks (length 0: none). ear_k: ear size. leg_k: how long the
    legs are against the trunk of the body. strides: seconds of one stride, walking and going fast.
    young: a calf, round of forehead, big of eye with long lashes, thin of leg, smooth of skin.
    male: a bull, broad and hollow templed, thick at the root of the trunk, with tusks of unlike length."""
    global CURRENT
    lift = (leg_k - 1.0) * 1.3  # longer legs carry the body higher

    def body(p):
        x, y, z = p
        z = z * leg_k if z < 1.3 else z + lift
        if young:  # a calf is short in the body
            y *= 0.855
        return (x * scale, y * scale, z * scale)

    def headp(p):
        base = np.array(body(SKULL))
        rel = (np.array(p, float) - SKULL) * scale * head_k
        return tuple(base + rel)

    def trunkp(p):
        root = np.array((0.0,) + TRUNK[0])
        return headp(tuple(root + (np.array(p, float) - root) * trunk_k))

    S, H = scale, scale * head_k
    front = {k: body(v) for k, v in FRONT.items()}
    hind = {k: body(v) for k, v in HIND.items()}
    trunk = [trunkp((0.0, y, z)) for y, z in TRUNK]
    trunk_r = [r * H * (1.0 if i == 0 else 0.5 + 0.5 * trunk_k) * (1.25 if male and i == 0 else 1.0) for i, r in enumerate(TRUNK_RADII)]
    tail = [body(p) for p in TAIL]
    eye = np.array(headp(EYE))
    eye_r = 0.030 * scale * max(1.0, head_k * 1.1) * (1.22 if young else 1.0)
    hinge = np.array(headp(EAR_HINGE))
    girth = 0.85 if young else 1.0  # of the legs
    foot_r = {True: 0.215 * S * girth, False: 0.195 * S * girth}
    voxel = 0.0098 * max(scale, 0.62)

    # ---- the body ---------------------------------------------------------------------------------
    def E(bone, c, r, at=body, k=0.1, tilt=0.0, sub=False, size=S):
        return Ell(bone, at(c), tuple(v * size for v in r), tilt=tilt, k=k * size, sub=sub)

    def C(bone, a, b, ra, rb, at=body, flat=1.0, k=0.1, size=S):
        return Cone(bone, at(a), at(b), ra * size, rb * size, flat, k=k * size)

    def R(bone, a, b, ra, rb, depth, pitch, k=0.07):
        if young:  # a calf's folds are fewer and softer
            depth, pitch = depth * 0.4, pitch * 1.7
        return Ringed(bone, body(a), body(b), ra * S, rb * S, depth * S, pitch * S, k=k * S)

    def masses():
        m = [E("spine", (0, -0.15, 1.75), (0.70, 1.05, 0.69), tilt=-0.10),  # the belly line rises to the back
             E("spine", (0, -0.05, 1.57), (0.67, 0.86, 0.54), k=0.20, tilt=-0.20),
             E("chest", (0, 0.55, 1.78), (0.56, 0.66, 0.69), k=0.16),
             E("chest", (0, 0.66, 2.17), (0.34, 0.46, 0.44), k=0.17),  # the shoulders, highest of all
             E("chest", (0, 0.95, 1.63), (0.35, 0.34, 0.42), k=0.12),
             C("spine", (0, 0.35, 2.19), (0, -0.55, 2.155), 0.215, 0.21, k=0.22),  # the dipped back
             E("pelvis", (0, -0.93, 2.08), (0.50, 0.50, 0.44), k=0.22),  # the hips, the second height
             E("pelvis", (0, -1.22, 1.80), (0.50, 0.42, 0.55), k=0.16),
             E("pelvis", (0.36, -0.86, 2.16), (0.20, 0.28, 0.22), k=0.14),
             C("pelvis", (0, -1.33, 2.20), (0, -1.60, 2.02), 0.17, 0.09, k=0.10),
             C("neck1", (0, 0.85, 2.04), (0, 1.46, 2.22), 0.52, 0.41, flat=0.82, k=0.16)]
        # ---- the line of the back: a domed shoulder, a shallow dip, highest over the hips. One smooth run of
        # equal cones, told by the height of its top
        line = ((0.72, 2.590), (0.42, 2.575), (0.08, 2.525), (-0.28, 2.545), (-0.62, 2.615), (-0.92, 2.640),
                (-1.18, 2.555), (-1.42, 2.360))
        m.append(Ridge("spine", [body((0, y, top - 0.24)) for y, top in _eased(line)], 0.24 * S, k=0.11 * S))
        # ---- what shows through the hide: the hip and pin bones, the hollow of the flank before the thigh,
        # the slack web of the groin
        m += [E("pelvis", (0.400, -0.72, 2.290), (0.135, 0.150, 0.105), k=0.075),
              E("pelvis", (0.190, -1.46, 2.060), (0.080, 0.100, 0.100), k=0.09),
              E("spine", (0.420, -0.30, 2.510), (0.21, 0.68, 0.080), k=0.22, sub=True),  # beside the spine
              E("spine", (0.790, -0.46, 1.92), (0.205, 0.320, 0.420), k=0.24, tilt=0.45, sub=True),
              C("spine", (0.30, -0.42, 1.30), (0.40, -0.84, 1.235), 0.085, 0.070, k=0.10)]
        # ---- head: a high single dome, a flat broad forehead, sunk temples, heavy tusk sheaths
        m += [E("head", (0, 1.62, 2.36), (0.37, 0.38, 0.42), at=headp, size=H),
              E("head", (0.14, 1.72, 2.56), (0.19, 0.20, 0.19), at=headp, size=H, k=0.14),
              C("head", (0, 1.74, 2.32), (0, 2.02, 2.00), 0.29, 0.22, at=headp, size=H, k=0.12),
              C("head", (0.15, 1.70, 2.05), (0.175, 1.99, 1.80), 0.165, 0.105, at=headp, size=H, k=0.08),
              E("head", (0.31, 1.83, 2.27), (0.09, 0.12, 0.09), at=headp, size=H, k=0.09),  # brow
              E("head", (0.26, 1.72, 1.98), (0.09, 0.20, 0.15), at=headp, size=H, k=0.10),  # cheek
              E("head", (0.55, 1.60, 2.42), (0.20, 0.22, 0.20), at=headp, size=H, k=0.09, sub=True),  # temple
              E("jaw", (0, 1.68, 1.77), (0.19, 0.28, 0.17), at=headp, size=H, k=0.08),
              C("jaw", (0, 1.76, 1.74), (0, 1.97, 1.61), 0.115, 0.055, at=headp, size=H, k=0.06),
              Ell("head", tuple(eye + (0.022 * S, 0, 0)), (eye_r * 1.3, eye_r * 1.9, eye_r * 1.25), k=0.012 * S, sub=True)]
        # ---- the trunk, ringed from root to tip
        along = 0.0
        for i in range(len(trunk) - 1):
            length = float(np.linalg.norm(np.subtract(trunk[i + 1], trunk[i])))
            depth = 0.0062 * S * (1.0 - 0.5 * i / len(trunk)) * (0.4 if young else 1.0)
            m.append(TrunkRinged("trunk%d" % (i + 1), trunk[i], trunk[i + 1], trunk_r[i], trunk_r[i + 1], depth,
                                 S * (1.7 if young else 1.0), along, k=(0.10 if i == 0 else 0.025) * S))
            along += length
        # ---- columns of legs, with loose skin at elbow, knee and groin
        m += [E("scap", (0.36, 0.62, 1.95), (0.26, 0.36, 0.50), k=0.20, tilt=-0.3),
              C("humerus", (0.36, 0.96, 1.74), (0.39, 0.80, 1.38), 0.26, 0.24, k=0.12),
              E("forearm", (0.39, 0.66, 1.40), (0.13, 0.13, 0.22), k=0.07),  # the fold behind the elbow
              R("forearm", (0.40, 0.80, 1.38), (0.38, 0.89, 0.72), 0.235, 0.175, 0.0028, 0.13),
              R("forearm", (0.395, 0.76, 1.47), (0.395, 0.83, 1.17), 0.228, 0.192, 0.018, 0.12),  # slack at the elbow
              R("cannon_f", (0.38, 0.895, 0.83), (0.38, 0.89, 0.62), 0.186, 0.180, 0.012, 0.09),  # and over the knee
              E("cannon_f", (0.38, 0.91, 0.70), (0.165, 0.165, 0.21), k=0.07),
              R("cannon_f", (0.38, 0.89, 0.68), (0.38, 0.90, 0.30), 0.170, 0.172, 0.0022, 0.085),
              C("pastern_f", (0.38, 0.90, 0.30), (0.38, 0.93, 0.22), 0.172, 0.180, k=0.05),
              E("pelvis", (0.36, -0.96, 1.76), (0.30, 0.42, 0.55), k=0.14),
              E("femur", (0.27, -0.70, 1.36), (0.11, 0.20, 0.27), k=0.09),  # the web of the groin
              C("femur", (0.39, -0.98, 1.86), (0.40, -0.83, 1.28), 0.31, 0.215, k=0.14),
              E("femur", (0.40, -0.80, 1.27), (0.155, 0.175, 0.23), k=0.08),  # the knee
              R("tibia", (0.40, -0.85, 1.27), (0.38, -1.10, 0.58), 0.215, 0.160, 0.0028, 0.12),
              R("femur", (0.40, -0.84, 1.45), (0.40, -0.90, 1.10), 0.210, 0.190, 0.018, 0.125),
              R("cannon_h", (0.38, -1.11, 0.57), (0.38, -1.08, 0.28), 0.160, 0.162, 0.0022, 0.08),
              C("pastern_h", (0.38, -1.08, 0.29), (0.38, -1.04, 0.22), 0.160, 0.168, k=0.05)]
        if tusk_k > 0:
            m += sheaths([p for p in m if not p.sub and not p.bone.startswith("trunk")])
        if male:
            m += [E("head", (0.21, 1.70, 2.56), (0.23, 0.21, 0.21), at=headp, size=H, k=0.13),  # the broad forehead
                  E("head", (0.56, 1.62, 2.38), (0.22, 0.24, 0.23), at=headp, size=H, k=0.09, sub=True)]  # deep temples
        if young:
            # a round high forehead, no bones showing yet, and thinner legs
            m = [p for p in m if not (p.bone == "spine" and isinstance(p, Ell) and p.r[0] < 0.06 * S)]
            m.append(E("head", (0.0, 1.74, 2.46), (0.31, 0.29, 0.31), at=headp, size=H, k=0.16))
            for p in m:  # the barrel shortens with the body, and the belly is round
                if isinstance(p, Ell) and p.bone in ("spine", "chest", "pelvis"):
                    p.r = p.r * (1.0, 0.9, 1.0)
            m.append(E("spine", (0, -0.15, 1.56), (0.70, 0.66, 0.60), k=0.20))
            slim = {"forearm": girth, "cannon_f": girth, "pastern_f": girth, "tibia": girth, "cannon_h": girth,
                    "pastern_h": girth, "humerus": 0.93, "femur": 0.93}
            for p in m:
                k = slim.get(p.bone, 1.0)
                if k == 1.0:
                    continue
                if isinstance(p, Ell):
                    p.r = p.r * (k, k, 1.0)
                else:
                    p.ra, p.rb = p.ra * k, p.rb * k
        return m

    def sheaths(skin):
        """The lip skin that bulges round the root of each tusk and closes on the ivory in a soft wrinkled
        ring. Only x >= 0 is made and mirrored, so it is laid along the right tusk."""
        line = np.array(tusk_line(1))
        way = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))])

        def at(s):
            return np.array([np.interp(s, way, line[:, k]) for k in range(3)])

        s = np.linspace(0.0, way[-1], 200)
        pts = np.stack([np.interp(s, way, line[:, k]) for k in range(3)], 1)
        out_of = np.min([p.dist(pts[:, 0], pts[:, 1], pts[:, 2]) for p in skin], axis=0)
        exit_at = float(s[int(np.argmax(out_of > 0))])  # where the bare tusk left the face
        r = tusk_r * H
        end = exit_at + 0.055 * S
        CURRENT["sheath"] = (exit_at, end + 0.75 * r, r, float(way[-1]))  # the ivory shows from about here
        return [Ringed("head", tuple(at(exit_at - 0.13 * S)), tuple(at(end)), r * 1.75, r * 1.16, 0.0055 * S,
                       0.052 * S, k=0.055 * S),
                Cone("head", tuple(at(end - 0.022 * S)), tuple(at(end)), r * 1.27, r * 1.15, k=0.012 * S)]

    def skeleton():
        bones = {"root": (None, (0, 0, 0), (0, 0.6 * S, 0)),
                 "spine": ("root", body((0, -0.40, 2.10)), body((0, 0.35, 2.10))),
                 "chest": ("spine", body((0, 0.35, 2.10)), body(NECK_BASE)),
                 "pelvis": ("root", body((0, -0.40, 2.10)), body((0, -1.40, 2.10))),
                 "neck1": ("chest", body(NECK_BASE), body(SKULL)),
                 "head": ("neck1", body(SKULL), headp(MUZZLE)),
                 "jaw": ("head", headp((0, 1.58, 1.88)), headp((0, 1.98, 1.62)))}
        for i in range(len(trunk) - 1):
            bones["trunk%d" % (i + 1)] = ("head" if i == 0 else "trunk%d" % i, trunk[i], trunk[i + 1])
        for i in range(3):
            bones["tail%d" % (i + 1)] = ("pelvis" if i == 0 else "tail%d" % i, tail[i], tail[i + 1])
        for side, mark in ((-1, "_L"), (1, "_R")):
            at = (hinge[0] * side, hinge[1], hinge[2])
            bones["ear" + mark] = ("head", at, (at[0] + 0.3 * side * S, at[1] - 0.5 * S, at[2]))
            lid_at = (eye[0] * side - 0.006 * side * S, eye[1], eye[2])  # the upper lid turns about the eye
            bones["lid" + mark] = ("head", lid_at, (lid_at[0], lid_at[1] + 0.05 * S, lid_at[2] - 0.006 * S))
            bones.update(rig.leg_bones(limbs["F"], side))
            bones.update(rig.leg_bones(limbs["H"], side))
        return bones

    limbs = {
        "F": {"joints": front, "points": ("scap", "shoulder", "elbow", "knee", "fetlock", "coronet", "sole"),
              "bones": ("scap", "humerus", "forearm", "cannon_f", "pastern_f", "hoof_f"), "parent": "chest",
              "girdle": True, "swing_share": 0.55, "bend": -1.0, "least_fold": -0.03,
              "sway": (0.15, 0.35, 0.65, 0.9, 1.0, 1.0)},
        "H": {"joints": hind, "points": ("hip", "stifle", "hock", "fetlock", "coronet", "sole"),
              "bones": ("femur", "tibia", "cannon_h", "pastern_h", "hoof_h"), "parent": "pelvis",
              "girdle": False, "swing_share": 0.0, "bend": 1.0, "least_fold": -0.22,
              "sway": (0.2, 0.55, 0.85, 1.0, 1.0)}}

    # ---- pieces ------------------------------------------------------------------------------------

    def ear_point(side, v, u):
        """v: 0 at the top to 1 at the lower tip; u: 0 at the front edge to 1 at the back edge."""
        knots = np.linspace(0, 1, len(EAR_W))
        w, f, b = (float(_spline_at(knots, np.array(line), v)) for line in (EAR_W, EAR_FRONT, EAR_BACK))  # a round outline
        # the lower hind edge hangs in soft waves, with one small old tear
        b += 0.030 * math.sin(v * 41.0) * float(kit.smooth(0.42, 0.62, v)) * float(kit.smooth(1.0, 0.9, v))
        b -= 0.19 * max(0.0, 1 - abs(w - 1.72) / 0.065)
        d = f + (b - f) * u  # metres behind the root
        w += 0.022 * math.sin(u * 17.0) * u * float(kit.smooth(0.75, 1.0, v))
        back = max(d, 0.0)
        root_x = np.interp(w, [1.30, 1.90, 2.30, 2.80], [0.30, 0.355, 0.385, 0.335])
        root_y = np.interp(w, [1.30, 1.90, 2.30, 2.80], [1.66, 1.66, 1.60, 1.52])
        wave = 0.035 * math.sin(back * 8.5 + w * 3.2) * min(1.0, back / 0.35) + 0.012 * math.sin(back * 19.0 - w * 11.0) * min(1.0, back / 0.5)
        # cupped: the middle of the sheet stands off the shoulder; the top rim folds over, outward
        cup = 0.085 * math.sin(math.pi * min(1.0, max(0.0, u))) ** 1.5 * math.sin(math.pi * min(1.0, max(0.0, v)))
        x = root_x + 0.72 * back - 0.13 * back * back + wave + 0.03 * float(kit.smooth(0.8, 1.0, u)) + cup
        top = float(kit.smooth(0.22, 0.0, v))  # the upper edge arches instead of running straight
        w -= top * (0.20 * (u - 0.42) ** 2 + 0.010 * math.sin(u * 12.0) * u)
        # the upper rim folds over: what stands above the hem line turns out and hangs down the outside
        line = float(ear_fold_line(back))
        if w > line:
            turn = min(1.0, (w - line) / 0.24) * math.pi * 1.04
            roll = float(kit.smooth(0.0, 0.20, back))  # at the root there is no fold, only a lower corner
            w = (1.0 - roll) * min(w, line + 0.075) + roll * (line + 0.095 * math.sin(turn))
            x += roll * 0.085 * (1.0 - math.cos(turn))
        y = root_y - 0.84 * d
        rel = np.array((x, y, w)) - np.array(EAR_HINGE)
        out = hinge + rel * scale * head_k * ear_k
        return np.array((out[0] * side, out[1], out[2])), back

    def ear(side, rows, cols):
        """A thin sheet with thickness, closed round its edge."""
        front_face, back_face = [], []
        hem = max(3, rows // 4)  # more rows where the rim turns over
        down = np.concatenate([np.linspace(0.0, 0.15, hem + 1), np.linspace(0.15, 1.0, rows - 2)[1:]])
        rows = len(down) - 1
        for v in down:
            a, b = [], []
            for i in range(cols + 1):
                u = i / cols
                p, back = ear_point(side, v, u)
                thick = np.interp(back, [0, 0.15, 0.5, 1.1], [0.055, 0.030, 0.016, 0.014]) * scale
                a.append(p + (side * thick * 0.5, 0, 0))
                b.append(p - (side * thick * 0.5, 0, 0))
            front_face.append(a)
            back_face.append(b)
        n = cols + 1
        verts = np.concatenate([np.array(front_face).reshape(-1, 3), np.array(back_face).reshape(-1, 3)])
        half = (rows + 1) * n
        faces = []
        for j in range(rows):
            for i in range(cols):
                a, b, c, d = j * n + i, j * n + i + 1, (j + 1) * n + i, (j + 1) * n + i + 1
                faces += [(a, c, b), (b, c, d), (a + half, b + half, c + half), (b + half, d + half, c + half)]
        rim = [i for i in range(n)] + [j * n + cols for j in range(1, rows + 1)] + \
              [rows * n + i for i in range(cols - 1, -1, -1)] + [j * n for j in range(rows - 1, 0, -1)]
        for i, a in enumerate(rim):
            b = rim[(i + 1) % len(rim)]
            faces += [(a, b, a + half), (b, b + half, a + half)]
        faces = np.array(faces)
        tri = verts[faces] - verts.mean(0)
        if np.einsum("ij,ij->i", tri[:, 0], np.cross(tri[:, 1], tri[:, 2])).sum() < 0:
            faces = faces[:, ::-1]
        return verts, faces

    def tube(points, radii, n, rows=None):
        """A closed round tube along a smooth line."""
        pts = np.array(points, float)
        along = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))])
        rows = rows or len(pts) - 1
        rings = []
        for j in range(rows + 1):
            s = along[-1] * j / rows
            c = np.array([_spline_at(along, pts[:, k], s) for k in range(3)])
            ahead = np.array([_spline_at(along, pts[:, k], min(along[-1], s + 0.02)) for k in range(3)])
            behind = np.array([_spline_at(along, pts[:, k], max(0, s - 0.02)) for k in range(3)])
            t = _unit(ahead - behind)
            u = _unit(np.cross(t, (0.0, 1.0, 0.0) if abs(t[1]) < 0.8 else (0.0, 0.0, 1.0)))
            v = np.cross(t, u)
            r = np.interp(j / rows, np.linspace(0, 1, len(radii)), radii)
            a = np.arange(n) * 2 * math.pi / n
            rings.append(c + np.outer(np.cos(a) * r, u) + np.outer(np.sin(a) * r, v))
        return kit.loft(rings)

    def tusk_line(side):
        root = np.array(TUSK[0])
        k = tusk_k * (1.0 if side > 0 else 0.83 if male else 0.90)  # no two tusks are alike
        out = []
        for i, p in enumerate(TUSK):
            q = root + (np.array(p) - root) * k
            if side < 0:
                q += np.array((0.006, 0.0, 0.014)) * i
            if male:  # set wider apart, to clear the thicker trunk
                q[0] += 0.068 + 0.052 * i
            h = np.array(headp(tuple(q)))
            out.append((h[0] * side, h[1], h[2]))
        return out

    def foot(is_front, side, n):
        """A round pad, flat underneath, a little wider at the ground."""
        x, y, _ = (front if is_front else hind)["sole"]
        r = foot_r[is_front]
        rings = []
        for z, k, dy in ((0.0, 0.93, 0.02), (0.022, 1.02, 0.02), (0.075, 0.97, 0.012), (0.15, 0.86, 0.0),
                         (0.23, 0.75, -0.008), (0.29, 0.55, -0.012)):
            rings.append(kit.ring((x * side, y + dy * S, z * S), (1, 0, 0), (0, 1, 0), r * k, r * k * 1.06, n, math.pi / n))
        return kit.loft(rings)

    def nails(is_front, side, n):
        x, y, _ = (front if is_front else hind)["sole"]
        r = foot_r[is_front]
        out = []
        for angle in ((-0.95, -0.32, 0.32, 0.95) if is_front else (-0.55, 0.05, 0.65)):
            way = np.array((math.sin(angle) * side, math.cos(angle), 0.0))
            c = np.array((x * side, y + 0.015 * S, 0.064 * S)) + way * r * 0.965 * (1.0 + 0.04 * math.cos(angle))
            across = np.array((way[1], -way[0], 0.0))
            rings = []
            for t, k in ((-1.0, 0.80), (-0.80, 0.97), (-0.35, 1.0), (0.20, 0.95), (0.62, 0.78), (0.88, 0.48), (0.97, 0.18)):
                rings.append(c + way * (t * 0.012 * S) * 0 + np.array(
                    [across * math.cos(a) * 0.056 * S * k + way * math.sin(a) * 0.015 * S * k + np.array((0, 0, t * 0.052 * S))
                     for a in np.arange(n) * 2 * math.pi / n]))
            out.append(kit.loft(rings))
        return out

    def eyeball(side, n):
        return kit.sphere((eye[0] * side - 0.006 * side * S, eye[1], eye[2]), eye_r, n, max(4, n * 2 // 3))

    def lid(side, upper, steps, n):
        along = _unit((0, 1.0, -0.12))
        out = np.array((float(side), 0.0, 0.0))
        up = np.array((0.0, 0.12, 1.0)) / math.hypot(0.12, 1.0)
        elevation = 0.62 if upper else 0.85
        middle = _unit((up if upper else -up) * math.cos(elevation) + out * math.sin(elevation))
        centre = np.array((eye[0] * side - 0.006 * side * S, eye[1], eye[2]))
        thick = eye_r * (0.42 if upper else 0.46)
        rings = []
        for j in range(steps + 1):
            phi = math.pi * (0.03 + 0.94 * j / steps)
            way = along * math.cos(phi) + middle * math.sin(phi)
            at = centre + way * (eye_r * 1.08)
            tangent = _unit(-along * math.sin(phi) + middle * math.cos(phi))
            u = _unit(np.cross(tangent, way))
            v = np.cross(tangent, u)
            r = thick * (0.45 + 0.55 * math.sin(phi))
            rings.append(np.array([at + (u * math.cos(2 * math.pi * i / n) + v * math.sin(2 * math.pi * i / n)) * r for i in range(n)]))
        return kit.loft(rings)

    def upper_lid(side, steps, n):
        along = _unit((0, 1.0, -0.12))
        out = np.array((float(side), 0.0, 0.0))
        up = np.array((0.0, 0.12, 1.0)) / math.hypot(0.12, 1.0)
        centre = np.array((eye[0] * side - 0.006 * side * S, eye[1], eye[2]))
        rings = []
        for j in range(steps + 1):
            phi = math.pi * (0.06 + 0.88 * j / steps)
            sweep = math.sin(phi)
            ring = []
            half = n // 2
            for i in range(n):  # over the outside to the edge, and back underneath
                share = i / (half - 1) if i < half else (n - 1 - i) / (half - 1)
                e = -0.75 + (0.92 + 0.75) * share  # the heavy lid hangs over the top of the eye
                folds = 0.11 * math.sin(e * 11.0 + 0.6) if i < half else 0.0
                radius = eye_r * (1.07 + ((0.50 * (0.4 + 0.6 * share) + folds) * sweep if i < half else 0.0))
                ring.append(centre + (along * math.cos(phi) + (up * math.cos(e) + out * math.sin(e)) * sweep) * radius)
            rings.append(np.array(ring))
        return kit.loft(rings)

    def lid_turn(side, shut):
        along = _unit((0, 1.0, -0.12))
        up = np.array((0.0, 0.12, 1.0))
        a = 1.2 * shut * (1.0 if np.cross(along, up)[0] * side > 0 else -1.0)
        k = np.array(((0, -along[2], along[1]), (along[2], 0, -along[0]), (-along[1], along[0], 0)))
        return np.eye(3) + math.sin(a) * k + (1 - math.cos(a)) * (k @ k)

    if male:  # a bull's trunk tapers evenly from its root to a stout tip
        run = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(np.array(trunk), axis=0), axis=1))])
        end_r = 1.5 * TRUNK_RADII[-1] * H * (0.5 + 0.5 * trunk_k)
        trunk_r = [trunk_r[0]] + [end_r + (0.340 * scale / 1.2 - end_r) * (1.0 - s / run[-1]) ** 1.15 for s in run[1:]]

    def fingers(n):
        tip = np.array(trunk[-1])
        r = trunk_r[-1]
        upper = tube([tip + (0, -0.02 * S, 0.016 * S), tip + (0, 0.065 * S, 0.046 * S), tip + (0, 0.125 * S, 0.060 * S)], [r * 0.64, r * 0.38, r * 0.12], n, 4)
        lower = tube([tip + (0, -0.02 * S, -0.022 * S), tip + (0, 0.048 * S, -0.052 * S), tip + (0, 0.090 * S, -0.046 * S)], [r * 0.60, r * 0.38, r * 0.17], n, 3)
        return [upper, lower]

    def tail_piece(rows, n, hairs, seed=3):
        line = [tuple(np.add(tail[0], (0, 0.10 * S, -0.03 * S)))] + tail
        out = [tube(line, [0.095 * S, 0.078 * S, 0.052 * S, 0.036 * S, 0.028 * S], n, rows)]
        rng = np.random.default_rng(seed)
        end = np.array(tail[-1])
        for i in range(hairs):
            a = 2 * math.pi * i / hairs
            start = end + np.array((math.cos(a) * 0.022, math.sin(a) * 0.022, rng.uniform(0.0, 0.16))) * S
            drop = rng.uniform(0.22, 0.40) * S
            spread = np.array((math.cos(a), math.sin(a), 0.0)) * rng.uniform(0.02, 0.075) * S
            out.append(tube([start, start + spread * 0.8 + (0, 0, -drop * 0.5), start + spread + (0, 0, -drop)],
                            [r * max(S, 0.6) for r in (0.022, 0.016, 0.006)], 3, 2))
        return out

    def lashes(side, n=11, seed=7):
        """Long lashes along the edge of the upper lid; they close with it."""
        rng = np.random.default_rng(seed + side)
        along = _unit((0, 1.0, -0.12))
        out = np.array((float(side), 0.0, 0.0))
        up = np.array((0.0, 0.12, 1.0)) / math.hypot(0.12, 1.0)
        centre = np.array((eye[0] * side - 0.006 * side * S, eye[1], eye[2]))
        edge = 0.92  # the lid's lower edge, as upper_lid draws it
        made = []
        for i in range(n):
            phi = math.pi * (0.20 + 0.62 * i / (n - 1))
            way = along * math.cos(phi) + (up * math.cos(edge) + out * math.sin(edge)) * math.sin(phi)
            root = centre + way * (eye_r * 1.45)
            fall = _unit(out * 1.0 - up * (0.35 + rng.uniform(0.0, 0.2)) + along * rng.uniform(0.0, 0.35))
            long = eye_r * rng.uniform(1.6, 2.3)
            tip = root + fall * long
            made.append(tube([root - fall * eye_r * 0.15, root + fall * long * 0.55 + (0, 0, eye_r * 0.18), tip],
                             [eye_r * 0.085, eye_r * 0.055, eye_r * 0.02], 3, 3))
        return made

    def parts(mid, top):
        out = []
        for side in (-1, 1):
            out.append(("ear",) + ear(side, 13 if mid else 46, 8 if mid else 26))
            out.append(("eye",) + eyeball(side, 6 if mid else 18))
            out.append(("lid",) + upper_lid(side, 4 if mid else 14, 6 if mid else 18))
            out.append(("rim",) + lid(side, False, 4 if mid else 14, 4 if mid else 8))
            if tusk_k > 0:
                out.append(("tusk",) + tube(tusk_line(side), [tusk_r * H, tusk_r * H * 0.90, tusk_r * H * 0.68, tusk_r * H * 0.42, tusk_r * H * 0.08],
                                            10 if mid else 20, 8 if mid else 26))
            for is_front in (True, False):
                out.append(("foot",) + foot(is_front, side, 14 if mid else 36))
                out += [("nail",) + piece for piece in nails(is_front, side, 5 if mid else 14)]
        out += [("finger",) + piece for piece in fingers(6 if mid else 14)]
        out += [("tail" if i == 0 else "hair",) + piece for i, piece in enumerate(tail_piece(6 if mid else 20, 6 if mid else 14, 6 if mid else 26))]
        if young:
            for side in (-1, 1):
                out += [("lash",) + piece for piece in lashes(side)]
        return out

    def weigh(part, at):
        x, y, z = at
        side = "_R" if x > 0 else "_L"
        if part in ("eye", "rim", "tusk"):
            return [("head", 1.0)]
        if part in ("lid", "lash"):
            return [("lid" + side, 1.0)]
        if part == "ear":
            # how far behind the root: the root moves with the head, the rest with the flap
            back = (hinge[1] - y) / (scale * head_k * ear_k) + 0.02
            k = float(kit.smooth(0.0, 0.34, back))
            return [("ear" + side, k), ("head", 1 - k)]
        if part in ("foot", "nail"):
            end = "f" if y > 0 else "h"
            k = float(kit.smooth(0.27 * S, 0.14 * S, z))
            return [("hoof_%s%s" % (end, side), k), ("pastern_%s%s" % (end, side), 1 - k)]
        if part == "finger":
            return [("trunk%d" % (len(trunk) - 1), 1.0)]
        if part in ("tail", "hair"):
            z1, z2, z3 = tail[0][2], tail[1][2], tail[2][2]
            a = float(kit.smooth(z1 + 0.04 * S, z1 - 0.16 * S, z))
            b = float(kit.smooth(z2 + 0.16 * S, z2 - 0.16 * S, z))
            c = float(kit.smooth(z3 + 0.2 * S, z3 - 0.2 * S, z))
            return [("pelvis", 1 - a), ("tail1", a * (1 - b)), ("tail2", a * b * (1 - c)), ("tail3", a * b * c)]
        return None

    # ---- texture and triangles ---------------------------------------------------------------------

    def unwrap_boost(verts):
        big = verts.copy()
        head = kit.smooth(1.30 * S, 1.65 * S, verts[:, 1])
        centre = np.array(headp((0, 1.9, 1.9)))
        big += (verts - centre) * (head * 0.35)[:, None]
        return big

    def dense_places(verts):
        keep = np.zeros(len(verts))
        y, z = verts[:, 1], verts[:, 2]
        keep = np.maximum(keep, kit.smooth(1.4 * S, 1.9 * S, y) * 0.55)
        keep = np.maximum(keep, kit.smooth(2.05 * S, 2.35 * S, y) * 0.8)  # the trunk
        for c in (eye, np.array(headp((0.16, 1.96, 1.80)))):
            d = np.linalg.norm(verts * np.where(verts[:, :1] < 0, (-1, 1, 1), (1, 1, 1)) - c, axis=1)
            keep = np.maximum(keep, kit.smooth(0.22 * S, 0.09 * S, d))
        keep = np.maximum(keep, kit.smooth(1.4 * S, 0.8 * S, z) * 0.35)
        ridge = kit.smooth(2.28 * S, 2.42 * S, z) * kit.smooth(0.45 * S, 0.25 * S, np.abs(verts[:, 0]))
        keep = np.maximum(keep, ridge * kit.smooth(1.15 * S, 0.9 * S, y) * 0.8)  # the line of the back
        slack = kit.smooth(0.55 * S, 0.7 * S, z) * kit.smooth(1.55 * S, 1.35 * S, z)
        keep = np.maximum(keep, slack * 0.55)  # the folds at elbow, knee and groin
        return keep

    def sizes(v):
        back = v[(v[:, 1] > 0.3 * S) & (v[:, 1] < 1.0 * S) & (np.abs(v[:, 0]) < 0.25 * S)]
        return {"shoulder_height": round(float(back[:, 2].max()), 3),
                "body_length": round(float(headp((0, 2.0, 2.3))[1] - v[:, 1].min()), 3),
                "head_top": round(float(v[v[:, 1] > 1.4 * S][:, 2].max()), 3),
                "belly_height": round(float(v[(np.abs(v[:, 0]) < 0.1 * S) & (np.abs(v[:, 1]) < 0.3 * S)][:, 2].min()), 3)}

    def measure(v, no_tail):
        out = sizes(v)
        flap = np.array([ear_point(side, i / 30.0, u)[0] for side in (-1, 1) for i in range(31) for u in (0.45, 0.75, 1.0)])
        near = np.zeros(len(v), bool)
        for start in range(0, len(flap), 40):
            near |= (np.linalg.norm(v[:, None] - flap[None, start:start + 40], axis=2) < 0.022 * H).any(1)
        ears = v[near]
        return {"shoulder_height": out["shoulder_height"], "body_length": float(headp((0, 2.0, 2.3))[1] - no_tail[:, 1].min()),
                "ear_height": float(ears[:, 2].max() - ears[:, 2].min())}

    # ---- the far levels ----------------------------------------------------------------------------

    def rings_of(rows, at, sides, tilt=0.0, size=S):
        out = []
        for row in rows:
            y, lo, hi, w = row[:4]
            c = at((0.0, y, (lo + hi) / 2))
            out.append(far.ring(c[1], c[2], (hi - lo) / 2 * size, w * size, sides, row[4] if len(row) > 4 else tilt))
        return out

    def leg_line(is_front, side, fine, sides):
        j = front if is_front else hind
        x = j["sole"][0] * side
        if is_front:
            path = [(body((0, 0.85, 1.75)), 0.24), (j["elbow"], 0.20), (j["knee"], 0.165), (j["fetlock"], 0.16), (j["sole"], foot_r[True] / S)]
        else:
            path = [(body((0, -0.97, 1.80)), 0.28), (j["stifle"], 0.19), (j["hock"], 0.15), (j["fetlock"], 0.148), (j["sole"], foot_r[False] / S)]
        if not fine:
            path = [path[0], path[-1]]
        rings = []
        n = abs(sides)
        for p, r in path:
            rings.append(np.array([(x + r * S * math.cos(2 * math.pi * i / n + 0.5), p[1] + r * S * math.sin(2 * math.pi * i / n + 0.5), p[2])
                                   for i in range(n)]))
        return rings

    BARREL = [(-1.64, 1.55, 2.05, 0.16), (-1.40, 1.30, 2.40, 0.48), (-0.95, 1.20, 2.52, 0.62), (-0.30, 1.05, 2.45, 0.70),
              (0.30, 1.10, 2.48, 0.66), (0.70, 1.25, 2.61, 0.55), (1.10, 1.45, 2.55, 0.42)]
    HEAD = [(1.05, 1.60, 2.55, 0.42), (1.50, 1.72, 2.76, 0.40), (1.80, 1.72, 2.72, 0.36), (2.05, 1.78, 2.30, 0.20)]

    def far_ear(side, rows, cols):
        return ear(side, rows, cols)

    def far_pieces(level):
        fine = level == "far"
        pieces = []
        barrel = BARREL if fine else [BARREL[0], BARREL[2], BARREL[4], BARREL[6]]
        pieces.append(kit.loft(rings_of(barrel, body, 10 if fine else 5)))
        head = HEAD if fine else [HEAD[0], HEAD[2], HEAD[3]]
        pieces.append(kit.loft(rings_of(head, headp, 8 if fine else 4, size=H)))
        line = [trunk[i] for i in ((0, 2, 4, 6, 8, 11) if fine else (0, 4, 11))]
        radii = [trunk_r[i] for i in ((0, 2, 4, 6, 8, 11) if fine else (0, 4, 11))]
        if fine:
            pieces.append(tube(line, radii, 6))
        else:
            pieces.append(_three_sided(line, radii))
        for side in (-1, 1):
            pieces.append(far_ear(side, 4, 3) if fine else _flat_ear(side))
            if tusk_k > 0:
                line = tusk_line(side)
                if fine:
                    pieces.append(tube([line[0], line[2], line[4]], [tusk_r * H, tusk_r * H * 0.7, 0.012 * S], 4, 3))
                else:
                    pieces.append(_three_sided([line[0], line[4]], [tusk_r * H * 1.3, 0.025 * S]))
            for is_front in (True, False):
                if fine:
                    pieces.append(kit.loft(leg_line(is_front, side, True, 8)))
                else:
                    pieces.append(far.triangle_caps(leg_line(is_front, side, False, 3)))
        if fine:
            pieces.append(tube([tail[0], tail[1], tail[2], tail[3]], [0.09 * S, 0.055 * S, 0.035 * S, 0.028 * S], 4, 3))
            pieces.append(tube([tail[3], tuple(np.add(tail[3], (0, 0, -0.32 * S)))], [0.06 * S, 0.012 * S], 4, 2))
        else:
            pieces.append(_three_sided([tail[0], tail[2], tail[3]], [0.09 * S, 0.04 * S, 0.06 * S]))
        return pieces

    def _three_sided(points, radii):
        rings = []
        for p, r in zip(points, radii):
            rings.append(np.array([(p[0] + r * math.cos(2 * math.pi * i / 3), p[1] + r * math.sin(2 * math.pi * i / 3), p[2]) for i in range(3)]))
        return far.triangle_caps(rings)

    def _flat_ear(side):
        """Six points round the outline, twice: a thin closed plate."""
        outline = [ear_point(side, v, u)[0] for v, u in ((0.0, 0.3), (0.25, 1.0), (0.6, 1.0), (1.0, 0.8), (0.65, 0.0), (0.15, 0.0))]
        a = np.array(outline) + (0.012 * S * side, 0, 0)
        b = np.array(outline) - (0.012 * S * side, 0, 0)
        verts = np.concatenate([a, b])
        n = len(outline)
        faces = []
        for i in range(1, n - 1):
            faces += [(0, i, i + 1), (n, n + i + 1, n + i)]
        for i in range(n):
            j = (i + 1) % n
            faces += [(i, i + n, j), (j, i + n, j + n)]
        faces = np.array(faces)
        tri = verts[faces] - verts.mean(0)
        if np.einsum("ij,ij->i", tri[:, 0], np.cross(tri[:, 1], tri[:, 2])).sum() < 0:
            faces = faces[:, ::-1]
        return verts, faces

    views = {"scale": round(1.95 * scale * (1.0 if scale > 0.6 else 1.1), 3),
             "at": [0.0, round(1.45 * scale, 3), round(-0.35 * scale, 3)],
             "head": _godot(headp((0, 1.9, 1.95))), "headside": _godot(headp((0, 1.75, 2.0))),
             "head_scale": round(2.6 * scale * head_k, 3), "seam": _godot(body((0, 0.8, 1.9))),
             "legs": _godot(body((0, 0.0, 0.55))), "sheet": [0.0, round(1.35 * scale, 3), round(-0.3 * scale, 3)]}

    out = {
        "NAME": name, "LABEL": label,
        "SOURCES": sorted({name + ".py", "elephant_body.py", "elephant_coat.py", "elephant_motion.py"}),
        "COAT": "elephant_coat", "MOTION": "elephant_motion",
        "PARTS": ["body", "ear", "eye", "lid", "rim", "tusk", "foot", "nail", "finger", "tail", "hair", "lash"], "MID_DROPS": ["lash"],
        "BUDGETS": {"near": 40000, "mid": 9000, "far": 1000, "vfar": 180},
        "TARGETS": {"near": 39800, "mid": 8900}, "SCULPT": True,
        "BONES": (30, 60), "SEEDS": (23, 140, 611), "JPEG_QUALITY": 85,
        # the fast walk keeps every key: its feet slide with fewer
        "KEY_STEP": {clip: 4 for clip in ("idle", "graze", "dust", "alert", "charge", "walk")}, "RELAX": 10, "SIDE": (-1.95 * scale, -0.02, 3.6 * scale),
        "MEASURES": measures, "VOXEL": voxel,
        "BOUNDS": ((-0.95 * scale * head_k, -1.95 * scale, -0.02), (0.95 * scale * head_k, 2.85 * scale * head_k, 3.3 * scale * max(leg_k, head_k))),
        "FRONT": front, "HIND": hind, "LIMBS": limbs,
        "FOOT": {"toe": 0.21 * S, "heel": -0.20 * S, "clear": 0.35 * S}, "SOLE_RADIUS": 0.25 * S,
        "PIVOT": body((0, -0.15, 1.9)), "VIEWS": views, "STRIDES": strides,
        "SCALE": scale, "HEAD_K": head_k, "EAR_SIZE": scale * head_k * ear_k, "TUSKS": tusk_k > 0, "YOUNG": young,
        "headp": headp, "bodyp": body, "trunk": trunk, "trunk_r": trunk_r, "eye": eye, "eye_r": eye_r, "hinge": hinge,
        "ear_point": ear_point, "tusk_line": tusk_line, "lid_turn": lid_turn,
        "masses": masses, "skeleton": skeleton, "parts": parts, "weigh": weigh, "unwrap_boost": unwrap_boost,
        "dense_places": dense_places, "sizes": sizes, "measure": measure, "far_pieces": far_pieces,
    }
    CURRENT = out
    return out


def _godot(p):
    return [round(float(p[0]), 3), round(float(p[2]), 3), round(float(-p[1]), 3)]


def _spline_at(along, values, s):
    """Catmull-Rom through values placed at `along`, read at s."""
    i = int(np.clip(np.searchsorted(along, s, side="right") - 1, 0, len(along) - 2))
    h = along[i + 1] - along[i]
    t = (s - along[i]) / h
    m0 = (values[i + 1] - values[max(i - 1, 0)]) / (along[i + 1] - along[max(i - 1, 0)]) * h
    j = min(i + 2, len(along) - 1)
    m1 = (values[j] - values[i]) / (along[j] - along[i]) * h
    t2, t3 = t * t, t * t * t
    return (2 * t3 - 3 * t2 + 1) * values[i] + (t3 - 2 * t2 + t) * m0 + (-2 * t3 + 3 * t2) * values[i + 1] + (t3 - t2) * m1
