"""The common warthog (Phacochoerus africanus): where its joints are, the masses on them, and the
pieces made on purpose. Metres; +Y forward, +Z up, +X its right."""
import math

import numpy as np

import far
import kit
import rig
import sculpt
from kit import Cone, Ell

NAME = "warthog"
LABEL = "common warthog"
SOURCES = ["sculpt.py", "warthog.py", "warthog_coat.py", "warthog_motion.py"]
PARTS = ["body", "ear", "eye", "hoof", "tusk", "tail", "lid", "rim", "mane", "whisker", "brush"]  # the skin first
MID_DROPS = ("whisker", "brush")
MID_WHOLE = {"mane": 3}  # one lock in three stays further off
BUDGETS = {"near": 36000, "mid": 9000, "far": 900, "vfar": 150}
TARGETS = {"near": 35900, "mid": 8900}
SCULPT = True
BONES = (25, 40)
SEEDS = (11, 205, 977)
RELAX = 12
SIDE = (-0.62, -0.02, 0.95)
CARRY = (0.0, 0.05, 0.655)  # a fist in the mane over the shoulders
STANDING_HEIGHT = 0.68
MEASURES = {"shoulder_height": 0.68, "body_length": 1.28, "head_length": 0.40}
VOXEL = 0.0030
BOUNDS = ((-0.26, -0.56, -0.01), (0.26, 0.80, 0.80))

# ---- landmarks: (x, y, z); x is the right-hand side --------------------------------------------
FRONT = {"scap": (0.065, 0.13, 0.580), "shoulder": (0.098, 0.265, 0.455), "elbow": (0.100, 0.175, 0.345),
         "knee": (0.082, 0.190, 0.180), "fetlock": (0.080, 0.190, 0.072), "coronet": (0.080, 0.212, 0.034),
         "sole": (0.080, 0.222, 0.0)}
HIND = {"hip": (0.085, -0.375, 0.485), "stifle": (0.108, -0.285, 0.345), "hock": (0.085, -0.435, 0.215),
        "fetlock": (0.080, -0.400, 0.072), "coronet": (0.080, -0.380, 0.034), "sole": (0.080, -0.370, 0.0)}
LIMBS = {
    "F": {"joints": FRONT, "points": ("scap", "shoulder", "elbow", "knee", "fetlock", "coronet", "sole"),
          "bones": ("scap", "humerus", "forearm", "cannon_f", "pastern_f", "hoof_f"), "parent": "chest",
          "girdle": True, "swing_share": 0.55, "bend": -1.0, "least_fold": -0.04,
          "sway": (0.15, 0.35, 0.65, 0.9, 1.0, 1.0)},
    "H": {"joints": HIND, "points": ("hip", "stifle", "hock", "fetlock", "coronet", "sole"),
          "bones": ("femur", "tibia", "cannon_h", "pastern_h", "hoof_h"), "parent": "pelvis",
          "girdle": False, "swing_share": 0.0, "bend": 1.0, "least_fold": -0.30,
          "sway": (0.2, 0.55, 0.85, 1.0, 1.0)}}
FOOT = {"toe": 0.042, "heel": -0.030, "clear": 0.06}
SOLE_RADIUS = 0.055
PIVOT = (0, -0.09, 0.47)
PELVIS, SPINE, CHEST = (0, -0.17, 0.50), (0, -0.17, 0.50), (0, 0.07, 0.52)
NECK_BASE, NECK_MID, POLL = (0, 0.24, 0.53), (0, 0.33, 0.565), (0, 0.42, 0.595)
HEAD_TOP = np.array((0.0, 0.455, 0.650))  # where the head's axis starts, between the ears
PITCH = math.radians(46.0)
AXIS = np.array((0.0, math.cos(PITCH), -math.sin(PITCH)))
FACE = np.array((0.0, math.sin(PITCH), math.cos(PITCH)))
HEAD_LENGTH = 0.40
MUZZLE = HEAD_TOP + AXIS * HEAD_LENGTH
TAIL = [(0, -0.500, 0.555), (0, -0.545, 0.470), (0, -0.555, 0.370), (0, -0.558, 0.270)]


def head(s, d=0.0, x=0.0):
    """A place on the head: s metres down the axis, d toward the forehead, x to the side."""
    return tuple(HEAD_TOP + AXIS * s + FACE * d + np.array((x, 0, 0)))


JAW = head(0.07, -0.085)
EAR_BASE, EAR_TIP = head(0.035, 0.015, 0.070), (0.152, 0.420, 0.748)
EYE = head(0.135, 0.004, 0.087)
EYE_RADIUS = 0.0135
MOUTH = [head(0.385, -0.088, 0.0), head(0.372, -0.092, 0.040), head(0.330, -0.094, 0.060),
         head(0.275, -0.095, 0.068), head(0.215, -0.092, 0.073)]
NOSTRIL = np.array(head(0.398, -0.024, 0.031))  # right side, on the disc's face
DISC = np.array(head(0.385, -0.035, 0.0))  # the middle of the snout disc
VIEWS = {"scale": 0.62, "at": [0.0, 0.40, -0.10], "head": [0.0, 0.52, -0.56], "headside": [0.0, 0.52, -0.54],
         "head_scale": 0.66, "seam": [0.0, 0.45, -0.06], "legs": [0.0, 0.19, -0.03], "sheet": [0.0, 0.38, 0.0]}


# bone: (parent, head, tail)
def skeleton():
    bones = {"root": (None, (0, 0, 0), (0, 0.2, 0)),
             "spine": ("root", SPINE, CHEST), "chest": ("spine", CHEST, NECK_BASE),
             "pelvis": ("root", PELVIS, (0, -0.47, 0.51)),
             "neck1": ("chest", NECK_BASE, NECK_MID), "neck2": ("neck1", NECK_MID, POLL),
             "head": ("neck2", POLL, tuple(MUZZLE)), "jaw": ("head", JAW, head(0.36, -0.11))}
    for side, mark in ((-1, "_L"), (1, "_R")):
        centre = eye_centre(side)
        bones["lid" + mark] = ("head", tuple(centre), tuple(centre + AXIS * 0.02))
    for i in range(3):
        bones["tail%d" % (i + 1)] = ("pelvis" if i == 0 else "tail%d" % i, TAIL[i], TAIL[i + 1])
    for side, mark in ((-1, "_L"), (1, "_R")):
        def at(p, side=side):
            return (p[0] * side, p[1], p[2])
        bones["ear" + mark] = ("head", at(EAR_BASE), at(EAR_TIP))
        bones.update(rig.leg_bones(LIMBS["F"], side))
        bones.update(rig.leg_bones(LIMBS["H"], side))
    return bones


def masses():
    m = []
    # ---- a barrel trunk, high at the shoulders and falling to the rump
    m += [Ell("spine", (0, -0.11, 0.455), (0.172, 0.270, 0.172), k=0.05),
          Ell("spine", (0, -0.12, 0.405), (0.150, 0.210, 0.135), k=0.05),  # belly
          Ell("chest", (0, 0.11, 0.490), (0.150, 0.190, 0.182), tilt=0.12, k=0.05),
          Ell("chest", (0, 0.24, 0.445), (0.105, 0.105, 0.130), k=0.05),  # brisket
          Cone("chest", (0, 0.19, 0.608), (0, 0.02, 0.600), 0.058, 0.055, 1.1, k=0.07),  # withers
          Cone("spine", (0, 0.02, 0.585), (0, -0.30, 0.552), 0.050, 0.048, 1.6, k=0.05),  # back
          Ell("pelvis", (0, -0.350, 0.480), (0.135, 0.165, 0.128), tilt=-0.2, k=0.05),
          Ell("pelvis", (0.058, -0.425, 0.465), (0.074, 0.092, 0.105), k=0.035),  # buttock
          Ell("pelvis", (0.108, -0.290, 0.535), (0.036, 0.055, 0.036), k=0.035),  # point of hip
          Ell("pelvis", (0.090, -0.340, 0.410), (0.064, 0.108, 0.128), tilt=0.3, k=0.035),  # thigh
          Ell("femur", (0.100, -0.300, 0.360), (0.050, 0.080, 0.085), tilt=0.55, k=0.03),
          Cone("femur", (0.078, -0.435, 0.430), (0.084, -0.430, 0.310), 0.064, 0.040, 0.85, k=0.035),
          Cone("tibia", (0.098, -0.315, 0.335), (0.085, -0.425, 0.230), 0.055, 0.027, 0.75, k=0.028),
          Cone("tibia", (0.085, -0.450, 0.300), (0.085, -0.462, 0.232), 0.018, 0.012, 0.85, k=0.022),  # heel tendon
          # ---- thin hind leg
          Ell("cannon_h", (0.085, -0.436, 0.214), (0.022, 0.032, 0.046), k=0.022),
          Cone("cannon_h", (0.085, -0.462, 0.238), (0.085, -0.442, 0.205), 0.012, 0.018, 0.8, k=0.010),
          Cone("cannon_h", (0.084, -0.428, 0.200), (0.080, -0.400, 0.080), 0.022, 0.020, 0.9, k=0.015),
          Cone("cannon_h", (0.084, -0.447, 0.205), (0.080, -0.417, 0.080), 0.010, 0.011, 0.8, k=0.010),
          Ell("pastern_h", (0.080, -0.400, 0.070), (0.026, 0.030, 0.027), tilt=0.3, k=0.015),
          Cone("pastern_h", (0.080, -0.399, 0.066), (0.080, -0.378, 0.033), 0.022, 0.027, 1.05, k=0.011),
          # ---- shoulder and fore leg
          Ell("scap", (0.098, 0.150, 0.500), (0.058, 0.090, 0.140), tilt=-0.55, k=0.045),
          Ell("humerus", (0.098, 0.245, 0.440), (0.052, 0.068, 0.078), tilt=-0.5, k=0.045),
          Ell("humerus", (0.098, 0.170, 0.400), (0.052, 0.072, 0.085), tilt=0.3, k=0.035),
          Ell("forearm", (0.104, 0.145, 0.355), (0.026, 0.034, 0.040), k=0.022),  # elbow
          Cone("forearm", (0.098, 0.178, 0.345), (0.083, 0.191, 0.195), 0.052, 0.026, 0.9, k=0.022),
          Ell("cannon_f", (0.081, 0.193, 0.180), (0.030, 0.031, 0.040), k=0.015),  # knee
          Ell("cannon_f", (0.082, 0.214, 0.180), (0.023, 0.016, 0.028), k=0.012),  # its pad, knelt on
          Cone("cannon_f", (0.081, 0.192, 0.176), (0.080, 0.192, 0.078), 0.022, 0.020, 0.95, k=0.013),
          Cone("cannon_f", (0.081, 0.173, 0.172), (0.080, 0.174, 0.082), 0.010, 0.011, 0.8, k=0.010),
          Ell("pastern_f", (0.080, 0.190, 0.070), (0.026, 0.030, 0.027), tilt=0.3, k=0.015),
          Cone("pastern_f", (0.080, 0.192, 0.066), (0.080, 0.214, 0.033), 0.022, 0.027, 1.05, k=0.011),
          # ---- neck: short and thick
          Cone("neck1", (0, 0.19, 0.505), (0, 0.35, 0.540), 0.142, 0.112, 0.78, k=0.05),
          Cone("neck2", (0, 0.33, 0.545), (0, 0.46, 0.575), 0.108, 0.088, 0.85, k=0.035),
          Cone("neck1", (0, 0.20, 0.600), (0, 0.42, 0.625), 0.048, 0.042, 0.9, k=0.045)]
    # ---- the head: long, broad and flat, ending in the disc
    t = -PITCH

    def on(s, d, x, r, tilt=0.0, k=0.012, sub=False, bone="head"):
        return Ell(bone, head(s, d, x), r, tilt=t + tilt, k=k, sub=sub)

    m += [Cone("head", head(0.040, -0.045), head(0.150, -0.048), 0.082, 0.078, 1.15, k=0.025),  # skull
          on(0.105, -0.004, 0.040, (0.074, 0.095, 0.034), k=0.022),  # the broad flat forehead
          on(0.130, 0.006, 0.072, (0.028, 0.040, 0.022), k=0.015),  # bone over the eye
          Cone("head", head(0.13, -0.040), head(0.355, -0.038), 0.068, 0.051, 1.34, k=0.022),  # the long face
          on(0.170, -0.075, 0.052, (0.045, 0.085, 0.058), k=0.025),  # cheek
          Cone("head", head(0.09, -0.095), head(0.335, -0.092), 0.056, 0.030, 0.95, k=0.022, sub=False),
          Cone("jaw", head(0.14, -0.110), head(0.340, -0.108), 0.040, 0.020, 1.1, k=0.012),  # lower jaw
          # the snout's disc: broad and flat-faced
          Cone("head", head(0.290, -0.040), head(0.335, -0.036), 0.050, 0.062, 1.17, k=0.016),
          on(0.384, -0.035, 0.0, (0.074, 0.016, 0.064), k=0.010),
          # warts: the big pair below the eyes stands out sideways, the small pair before the tusks
          Cone("head", head(0.160, -0.052, 0.070), head(0.172, -0.036, 0.152), 0.046, 0.017, k=0.014),
          Cone("head", head(0.272, -0.038, 0.050), head(0.278, -0.022, 0.100), 0.027, 0.009, k=0.010),
          # the swelling each tusk grows out of
          on(0.312, -0.070, 0.056, (0.024, 0.040, 0.024), k=0.012),
          Cone("head", head(0.03, -0.010, 0.050), head(0.035, 0.012, 0.070), 0.030, 0.022, k=0.020),  # ear root
          # carved: eye socket, nostrils, the dip between the warts
          Ell("head", (EYE[0] + 0.008, EYE[1], EYE[2]), (0.010, 0.020, 0.0115), tilt=t, k=0.005, sub=True),
          on(0.402, -0.024, 0.031, (0.012, 0.022, 0.015), k=0.004, sub=True),
          on(0.230, -0.010, 0.095, (0.018, 0.040, 0.028), k=0.018, sub=True)]
    m += [Cone("jaw", a, b, 0.0050, 0.0050, k=0.003, sub=True) for a, b in zip(MOUTH[:-1], MOUTH[1:])]
    return m


# ---- what shows through the hide: (y, z) in the side view, how wide, how deep (metres) ------------
LINES = [
    ([(0.20, 0.62), (0.29, 0.52), (0.36, 0.44)], 0.028, -0.0040),  # before the shoulder
    ([(0.08, 0.60), (0.09, 0.48), (0.12, 0.36)], 0.032, -0.0060),  # behind the shoulder
    ([(-0.24, 0.55), (-0.21, 0.45), (-0.19, 0.37)], 0.038, -0.0055),  # the flank
    ([(-0.42, 0.54), (-0.39, 0.42), (-0.39, 0.32)], 0.028, -0.0040),  # between the thigh muscles
    ([(-0.31, 0.29), (-0.37, 0.255), (-0.43, 0.215)], 0.012, -0.0028),  # before the heel tendon
    # creases of the neck and shoulder
    ([(0.29, 0.62), (0.33, 0.52), (0.31, 0.42)], 0.012, -0.0035),
    ([(0.36, 0.62), (0.40, 0.53), (0.39, 0.45)], 0.010, -0.0030),
    ([(0.24, 0.57), (0.27, 0.50), (0.26, 0.44)], 0.010, -0.0022)]
FACE_LINES = [  # (metres down the face, toward the forehead)
    ([(0.110, -0.014), (0.138, -0.022), (0.170, -0.012)], 0.0050, -0.0022),  # folds under the eye
    ([(0.104, -0.026), (0.140, -0.036), (0.182, -0.022)], 0.0055, -0.0022),
    ([(0.112, 0.022), (0.138, 0.028), (0.165, 0.018)], 0.0050, -0.0018),
    ([(0.245, -0.075), (0.250, -0.035), (0.238, 0.000)], 0.0080, -0.0022),  # creases across the face
    ([(0.320, -0.072), (0.325, -0.035), (0.318, 0.005)], 0.0070, -0.0022),
    ([(0.355, -0.085), (0.362, -0.035), (0.355, 0.020)], 0.0055, -0.0030),  # behind the disc's rim
    ([(0.070, -0.095), (0.120, -0.125), (0.200, -0.120)], 0.0080, -0.0022)]


def relief(p):
    """(metres) How far the hide at points of the body is pushed out."""
    q = np.stack([np.abs(p[:, 0]), p[:, 1], p[:, 2]], 1)
    side = sculpt.crooked(q, 0.012, 411)
    out = sculpt.lines(side, LINES)
    slant = side[:, 0] + 0.34 * (side[:, 1] - 0.45)
    ribs = kit.smooth(-0.20, -0.13, slant) * kit.smooth(0.06, -0.01, slant) * kit.smooth(0.35, 0.42, side[:, 1]) * kit.smooth(0.56, 0.50, side[:, 1])
    out += np.sin(slant * 2 * np.pi / 0.052) * 0.0009 * ribs * kit.smooth(0.09, 0.13, q[:, 0])
    out *= kit.smooth(0.010, 0.030, q[:, 0])
    out += kit.noise(q * 16.0, 415) * 0.0015 + kit.noise(q * 42.0, 416) * 0.0007
    rel = p - HEAD_TOP
    s, d = rel @ AXIS, rel @ FACE
    on_head = kit.smooth(0.0, 0.05, s) * kit.smooth(0.41, 0.45, p[:, 1])
    face = sculpt.lines(np.stack([s, d], 1), FACE_LINES) * kit.smooth(0.012, 0.024, q[:, 0])
    face += kit.noise(q * 70.0, 417) * 0.0006
    face += kit.noise(q * 190.0, 418) * 0.0006 * kit.smooth(0.370, 0.385, s)  # the pebbled disc
    out = out * (1 - on_head) + face * on_head
    return out * kit.smooth(0.05, 0.10, q[:, 2])


def refine(v, faces):
    return sculpt.push(v, faces, relief)


# ---- pieces made on purpose ---------------------------------------------------------------------

def _unit(v):
    v = np.array(v, float)
    return v / np.linalg.norm(v)


def smooth_path(points, each):
    """A Catmull-Rom curve through the rows of `points`, `each` steps from one to the next."""
    p = np.asarray(points, float)
    pts = np.concatenate([2 * p[:1] - p[1:2], p, 2 * p[-1:] - p[-2:-1]])
    t = np.linspace(0, 1, each, endpoint=False)[:, None]
    out = []
    for i in range(1, len(pts) - 2):
        a, b, c, d = pts[i - 1:i + 3]
        out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t * t * t))
    return np.concatenate(out + [p[-1:]])


def ear_frame(side):
    base = np.array((EAR_BASE[0] * side, EAR_BASE[1], EAR_BASE[2]))
    tip = np.array((EAR_TIP[0] * side, EAR_TIP[1], EAR_TIP[2]))
    up = _unit(tip - base)
    front = _unit(np.array((0.35 * side, 1.0, 0.1)))
    front = _unit(front - up * (front @ up))
    across = _unit(np.cross(up, front))
    return base, tip, up, front, across, float(np.linalg.norm(tip - base))


def ear(side, rows, n):
    """A tube at the root that opens into a pointed leaf."""
    base, tip, up, front, across, length = ear_frame(side)
    rings = []
    for j in range(rows + 1):
        s = -0.20 + 1.20 * j / rows
        wide = float(np.interp(s, [-0.2, 0.0, 0.25, 0.5, 0.72, 0.9, 1.0], [0.017, 0.022, 0.035, 0.036, 0.024, 0.011, 0.002]))
        deep = float(np.interp(s, [-0.2, 0.0, 0.3, 0.7, 1.0], [0.018, 0.016, 0.011, 0.007, 0.002]))
        cup = float(kit.smooth(0.05, 0.30, s))
        c = base + up * length * s
        pts = []
        for i in range(n):
            a = 2 * math.pi * i / n
            x, y = math.cos(a), math.sin(a)
            forward = y * deep if y <= 0 else deep * y * (1.0 - cup * 1.55 * max(0.0, 1 - x * x) ** 0.7)
            pts.append(c + across * x * wide + front * forward)
        rings.append(np.array(pts))
    return kit.loft(rings)


def lock(root, way, long, wide, fall=0.0, sides=3):
    """One thin tapered lock of hair from `root`, `fall` metres sagging at its end."""
    way = _unit(way)
    a = np.cross(way, (0.0, 1.0, 0.0) if abs(way[1]) < 0.9 else (1.0, 0.0, 0.0))
    a = _unit(a)
    b = np.cross(way, a)
    mid = root + way * long * 0.55 - np.array((0, 0, fall * 0.3))
    end = root + way * long - np.array((0, 0, fall))
    return kit.loft([kit.ring(root, a, b, wide, wide * 0.6, sides), kit.ring(mid, a, b, wide * 0.6, wide * 0.36, sides),
                     kit.ring(end, a, b, 0.0004, 0.0003, sides)])


def mane(top):
    """Long coarse locks from the crown down the spine, standing and falling to the sides.
    top(y, z, out): the skin along the midline."""
    rng = np.random.default_rng(41)
    out = []
    count = 300
    for i in range(count):
        t = (i + rng.random()) / count
        y = 0.475 - t * 0.70  # crown to the middle of the back
        x = (rng.random() - 0.5) * 0.046 * (1.0 - 0.3 * t)
        _, z = top(y, 0.57, np.array((0.0, 0.0, 1.0)))
        z -= abs(x) * 0.12
        long = float(np.interp(t, [0, 0.1, 0.3, 0.55, 0.8, 1.0], [0.100, 0.165, 0.195, 0.160, 0.100, 0.050])) * (0.65 + 0.6 * rng.random())
        side = 1.0 if x > 0 else -1.0
        lay = rng.random()
        way = (side * (0.15 + 0.75 * lay * lay), -0.45 - 0.5 * rng.random(), 0.95 - 0.55 * lay)
        out.append(lock(np.array((x, y, z - 0.008)), way, long, 0.0030, long * (0.20 + 0.55 * lay)))
    return out


def whiskers(side):
    """Pale bristles along the lower jaw."""
    rng = np.random.default_rng(83 if side > 0 else 91)
    out = []
    for i in range(46):
        s = 0.095 + 0.165 * rng.random()
        d = -0.100 - 0.024 * rng.random()
        x = (0.052 - (s - 0.09) * 0.07) * side
        root = np.array(head(s, d, x))
        way = np.array((side * (0.5 + 0.5 * rng.random()), -0.35 + 0.3 * rng.random(), -0.45 - 0.5 * rng.random()))
        out.append(lock(root, way, 0.028 + 0.038 * rng.random(), 0.0014, 0.008))
    return out


def eye_centre(side):
    return np.array(((EYE[0] + 0.0025) * side, EYE[1], EYE[2]))


def lid_frame(side):
    along = _unit(AXIS)
    out = np.array((float(side), 0.0, 0.0))
    up = _unit(FACE - out * (FACE @ out))
    return along, up, out


def lid_turn(side, shut):
    along, up, out = lid_frame(side)
    a = 1.35 * shut * (1.0 if np.cross(along, up) @ out > 0 else -1.0)
    k = np.array(((0, -along[2], along[1]), (along[2], 0, -along[0]), (-along[1], along[0], 0)))
    return np.eye(3) + math.sin(a) * k + (1 - math.cos(a)) * (k @ k)


def upper_lid(side, steps, n):
    along, up, out = lid_frame(side)
    centre = eye_centre(side)
    rings = []
    for j in range(steps + 1):
        phi = math.pi * (0.04 + 0.92 * j / steps)
        sweep = math.sin(phi)
        ring = []
        for i in range(n):
            half = n // 2
            share = i / (half - 1) if i < half else (n - 1 - i) / (half - 1)
            e = -0.90 + (0.68 + 0.90) * share
            radius = EYE_RADIUS + (0.0008 + (0.0060 * sweep * (0.4 + 0.6 * share) if i < half else 0.0))
            way = along * math.cos(phi) + (up * math.cos(e) + out * math.sin(e)) * sweep
            ring.append(centre + way * radius)
        rings.append(np.array(ring))
    return kit.loft(rings)


def lid(side, steps, n):
    """A rim of bare skin under the eyeball."""
    along, up, out = lid_frame(side)
    middle = _unit(-up * math.cos(0.86) + out * math.sin(0.86))
    rings = []
    for j in range(steps + 1):
        phi = math.pi * (0.04 + 0.92 * j / steps)
        way = along * math.cos(phi) + middle * math.sin(phi)
        at = eye_centre(side) + way * (EYE_RADIUS + 0.0011)
        tangent = _unit(-along * math.sin(phi) + middle * math.cos(phi))
        u = _unit(np.cross(tangent, way))
        v = np.cross(tangent, u)
        r = 0.0062 * (0.45 + 0.55 * math.sin(phi))
        rings.append(np.array([at + (u * math.cos(2 * math.pi * i / n) + v * math.sin(2 * math.pi * i / n)) * r for i in range(n)]))
    return kit.loft(rings)


def eye(side, n):
    return kit.sphere(eye_centre(side), EYE_RADIUS, n, max(4, n * 2 // 3))


def hoof(front, side, n):
    """Two small sharp claws, and the two dew claws behind."""
    sole = (FRONT if front else HIND)["sole"]
    x = sole[0] * side
    y = sole[1]
    out = []
    for half in (-1, 1):
        rings = []
        for z, rx, ry, dy, off in ((0.0, 0.0155, 0.036, 0.008, 0.017), (0.006, 0.0175, 0.039, 0.008, 0.0175),
                                   (0.022, 0.0175, 0.035, 0.002, 0.017), (0.040, 0.0150, 0.027, -0.007, 0.014),
                                   (0.052, 0.010, 0.017, -0.012, 0.010)):
            pts = []
            for i in range(n):
                a = 2 * math.pi * (i + 0.5) / n
                cx, cy = math.cos(a), math.sin(a)
                inner = cx * half < 0
                w = rx * (0.62 if inner else 1.0)
                point = 1.0 - 0.45 * max(0.0, cy) ** 3 * (0.3 if inner else 1.0)
                pts.append((x + half * off + cx * w * point, y + dy + cy * ry, z))
            rings.append(np.array(pts))
        out.append(kit.loft(rings))
    fy = (FRONT if front else HIND)["fetlock"][1]
    for half in (-1, 1):
        cx = x + half * 0.015
        rings = [kit.ring((cx, fy - 0.022, 0.064), (1, 0, 0), (0, 1, 0), 0.004, 0.004, 6),
                 kit.ring((cx, fy - 0.029, 0.052), (1, 0, 0), (0, 1, 0), 0.0075, 0.0070, 6),
                 kit.ring((cx + half * 0.002, fy - 0.028, 0.038), (1, 0, 0), (0, 1, 0), 0.002, 0.002, 6)]
        out.append(kit.loft(rings))
    return out


def tusk_path(upper):
    """The right tusk: places and radii from the root to the point."""
    if upper:  # out, up and curling back over the snout, about 0.22 m
        return [(head(0.308, -0.072, 0.050), 0.0170), (head(0.320, -0.070, 0.092), 0.0165),
                (head(0.322, -0.040, 0.128), 0.0140), (head(0.306, 0.004, 0.136), 0.0105),
                (head(0.280, 0.036, 0.122), 0.0062), (head(0.262, 0.050, 0.100), 0.0012)]
    return [(head(0.342, -0.098, 0.040), 0.0100), (head(0.336, -0.078, 0.068), 0.0080),
            (head(0.318, -0.052, 0.082), 0.0048), (head(0.298, -0.036, 0.084), 0.0010)]


def tusk(side, upper, rows, n):
    path = tusk_path(upper)
    line = smooth_path([(*p, r) for p, r in path], 16)
    along = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(line[:, :3], axis=0), axis=1))])
    at = np.linspace(0, along[-1], rows + 1)
    centres = np.stack([np.interp(at, along, line[:, k]) for k in range(3)], 1) * (side, 1, 1)
    radius = np.maximum(np.interp(at, along, line[:, 3]), 0.0008)
    rings, u = [], None
    for j in range(rows + 1):
        way = _unit(centres[min(j + 1, rows)] - centres[max(j - 1, 0)])
        want = AXIS if u is None else u
        u = _unit(want - way * (want @ way))
        v = np.cross(way, u)
        a = np.arange(n) * 2 * math.pi / n
        rings.append(centres[j] + np.outer(np.cos(a) * radius[j], u) + np.outer(np.sin(a) * radius[j] * 0.82, v))
    return kit.loft(rings)


def tail(rows, n, seed=3):
    """A thin bare tail with a tuft at its end."""
    line = np.array(TAIL)
    line = np.concatenate([[line[0] + (0, 0.04, -0.008)], line, [(0, -0.556, 0.185)]])
    along = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))])
    rng = np.random.default_rng(seed)
    rings = []
    for j in range(rows + 1):
        t = j / rows
        c = np.array([np.interp(t * along[-1], along, line[:, k]) for k in range(3)])
        r = np.interp(t, [0, 0.12, 0.3, 0.62, 0.72, 0.84, 0.94, 1.0], [0.024, 0.017, 0.011, 0.008, 0.012, 0.014, 0.009, 0.002])
        ragged = 1.0 + (rng.random(n) - 0.5) * (0.15 if t > 0.68 else 0.0)
        a = np.arange(n) * 2 * math.pi / n
        rings.append(c + np.stack([np.cos(a) * r * ragged, np.sin(a) * r * ragged * 0.75,
                                   np.zeros(n)], 1))
    return kit.loft(rings)


def brush(seed=17):
    """The hairs of the tail's end: long, close together, all hanging the same way."""
    rng = np.random.default_rng(seed)
    out = []
    for i in range(26):
        z = 0.285 - 0.070 * rng.random()
        a = 2 * math.pi * (i / 26.0 + rng.random() * 0.03)
        root = np.array((0.008 * math.cos(a), -0.557 + 0.006 * math.sin(a), z))
        out.append(lock(root, (0.16 * math.cos(a), 0.12 * math.sin(a), -1.0), 0.060 + 0.025 * rng.random(), 0.0036))
    return out


# ---- how the pieces are made, worn and measured -------------------------------------------------

def parts(mid, top):
    out = []
    for side in (-1, 1):
        out.append(("ear",) + ear(side, 12, 14))
        out.append(("eye",) + eye(side, 12))
        out.append(("lid",) + upper_lid(side, 10, 10))
        out.append(("rim",) + lid(side, 10, 6))
        out.append(("tusk",) + tusk(side, True, 26, 12))
        out.append(("tusk",) + tusk(side, False, 10, 8))
        for front in (True, False):
            out += [("hoof",) + h for h in hoof(front, side, 12)]
        out += [("whisker",) + f for f in whiskers(side)]
    out += [("mane",) + f for f in mane(top)]
    out.append(("tail",) + tail(30, 12))
    out += [("brush",) + f for f in brush()]
    return out


def weigh(part, at):
    x, y, z = at
    side = "_R" if x > 0 else "_L"
    if part in ("eye", "rim", "tusk", "whisker"):
        return [("head", 1.0)]
    if part == "lid":
        return [("lid" + side, 1.0)]
    if part == "ear":
        k = float(kit.smooth(0.0, 0.04, z - EAR_BASE[2]))
        return [("ear" + side, k), ("head", 1 - k)]
    if part == "hoof":
        front = "f" if y > -0.08 else "h"
        return [(("pastern_" if z > 0.058 or (z > 0.036 and y < (0.17 if front == "f" else -0.41)) else "hoof_") + front + side, 1.0)]
    if part in ("tail", "brush"):
        z1, z2, z3 = TAIL[0][2], TAIL[1][2], TAIL[2][2]
        a = float(kit.smooth(-0.475, -0.505, y))  # all that shows is the tail's own, so that it stands up whole
        b = float(kit.smooth(z2 + 0.04, z2 - 0.04, z))
        c = float(kit.smooth(z3 + 0.05, z3 - 0.05, z))
        return [("pelvis", 1 - a), ("tail1", a * (1 - b)), ("tail2", a * b * (1 - c)), ("tail3", a * b * c)]
    return None


def unwrap_boost(verts):
    big = verts.copy()
    nose = kit.smooth(0.40, 0.46, verts[:, 1]) * kit.smooth(0.25, 0.32, verts[:, 2])
    centre = np.array((0, 0.60, 0.52))
    big += (verts - centre) * (nose * 0.6)[:, None]
    return big


def dense_places(verts):
    keep = np.zeros(len(verts))
    keep = np.maximum(keep, kit.smooth(0.42, 0.50, verts[:, 1]) * kit.smooth(0.3, 0.38, verts[:, 2]) * 0.75)
    for c in (EYE, tuple(NOSTRIL)):
        d = np.linalg.norm(verts * np.where(verts[:, :1] < 0, (-1, 1, 1), (1, 1, 1)) - c, axis=1)
        keep = np.maximum(keep, kit.smooth(0.055, 0.025, d))
    keep = np.maximum(keep, kit.smooth(0.34, 0.20, verts[:, 2]) * 0.35)
    return keep


def measure(v, no_tail):
    trunk = v[(v[:, 1] > 0.02) & (v[:, 1] < 0.22) & (np.abs(v[:, 0]) > 0.03) & (np.abs(v[:, 0]) < 0.06)]  # beside the mane
    trunk = trunk[np.abs(kit.distance(trunk, masses())) < 0.012]  # the skin, not the locks over it
    nose = v[(v[:, 1] > 0.62) & (np.abs(v[:, 0]) < 0.04)]
    return {"shoulder_height": float(trunk[:, 2].max()) + 0.012,
            "body_length": float(no_tail[:, 1].max() - no_tail[:, 1].min()),
            "head_length": float(((nose - HEAD_TOP) @ AXIS).max())}


def sizes(v):
    measured = measure(v, v[v[:, 1] > -0.52])
    belly = v[(np.abs(v[:, 0]) < 0.04) & (v[:, 1] > -0.2) & (v[:, 1] < 0.05)][:, 2].min()
    out = {k: round(float(n), 3) for k, n in measured.items()}
    out["belly_height"] = round(float(belly), 3)
    return out


# ---- the far levels ------------------------------------------------------------------------------

# trunk as rings: (y, z low, z high, half width), back to front
TRUNK = [(-0.51, 0.42, 0.55, 0.05), (-0.43, 0.34, 0.60, 0.12), (-0.28, 0.33, 0.61, 0.14), (-0.10, 0.28, 0.63, 0.17),
         (0.07, 0.30, 0.68, 0.15), (0.21, 0.33, 0.69, 0.13), (0.31, 0.38, 0.65, 0.09)]
# neck and head as (centre y, z, half height, half width), along the animal
NECK = [(0.22, 0.52, 0.15, 0.11), (0.38, 0.56, 0.10, 0.09), (0.50, 0.57, 0.09, 0.10), (0.60, 0.50, 0.08, 0.12),
        (0.68, 0.43, 0.065, 0.055), (0.735, 0.385, 0.055, 0.06)]


def _leg(front, side, level, sides):
    j = FRONT if front else HIND
    top = (0.09, 0.20 if front else -0.37, 0.47 if front else 0.46)
    x = j["sole"][0]
    if level == "far":
        if front:
            path = [(top[1], top[2], 0.062), (0.175, 0.33, 0.044), (0.192, 0.19, 0.027), (0.192, 0.16, 0.021),
                    (0.192, 0.075, 0.025), (0.210, 0.035, 0.026), (0.225, 0.0, 0.034)]
        else:
            path = [(top[1], top[2], 0.075), (-0.33, 0.33, 0.055), (-0.440, 0.225, 0.030), (-0.430, 0.19, 0.022),
                    (-0.402, 0.075, 0.025), (-0.382, 0.035, 0.026), (-0.368, 0.0, 0.034)]
    else:
        path = [(top[1], top[2], 0.08), (0.19 if front else -0.43, 0.19 if front else 0.21, 0.033), (j["sole"][1], 0.0, 0.035)]
    rings = []
    for y, z, r in path:
        rings.append(np.array([(side * (x + r * np.cos(2 * np.pi * i / sides + 0.5)), y + r * np.sin(2 * np.pi * i / sides + 0.5), z)
                               for i in range(sides)]))
    return rings


def _crest(level):
    """The mane as a thin fin."""
    hairs = [(0.47, 0.64, 0.07), (0.32, 0.66, 0.12), (0.15, 0.68, 0.10), (-0.02, 0.645, 0.07), (-0.2, 0.61, 0.02)]
    return [np.array([(0.012, y, z - 0.02), (0.004, y - h * 0.5, z + h * 0.8), (-0.004, y - h * 0.5, z + h * 0.8),
                      (-0.012, y, z - 0.02)]) for y, z, h in (hairs if level == "far" else hairs[::2])]


def _tail_far(path, n):
    return [np.array([(r * np.cos(2 * np.pi * i / n), y + r * np.sin(2 * np.pi * i / n), z) for i in range(n)]) for y, z, r in path]


def _ear_far(side, n):
    base = np.array((EAR_BASE[0] * side, EAR_BASE[1], EAR_BASE[2]))
    tip = np.array((EAR_TIP[0] * side, EAR_TIP[1], EAR_TIP[2]))
    rings = []
    for c, wide, deep in ((base, 0.022, 0.014), ((base + tip) / 2, 0.034, 0.007), (tip, 0.004, 0.003)):
        rings.append(np.array([c + (np.cos(2 * np.pi * i / n) * wide, np.sin(2 * np.pi * i / n) * deep, 0) for i in range(n)]))
    return rings


def _tusk_far(side, sides):
    path = tusk_path(True)
    rings = []
    for i in (1, 3, 5):
        p, r = np.array(path[i][0]) * (side, 1, 1), max(path[i][1], 0.004)
        rings.append(np.array([p + (0, np.cos(2 * np.pi * k / sides) * r, np.sin(2 * np.pi * k / sides) * r) for k in range(sides)]))
    return rings


def far_pieces(level):
    if level == "vfar":
        return _farthest()
    pieces = [kit.loft([far.ring(y, (lo + hi) / 2, (hi - lo) / 2, w, 12) for y, lo, hi, w in TRUNK]),
              kit.loft([far.ring(y, z, u, w, 10, t) for (y, z, u, w), t in zip(NECK, (-0.1, -0.3, -0.6, -0.75, -0.8, -0.8))]),
              kit.loft(_crest("far"))]
    for side in (-1, 1):
        for front in (True, False):
            pieces.append(kit.loft(_leg(front, side, "far", 6)))
        pieces.append(kit.loft(_ear_far(side, 4)))
        pieces.append(kit.loft(_tusk_far(side, 3)))
    pieces.append(kit.loft(_tail_far(((-0.50, 0.555, 0.02), (-0.555, 0.37, 0.009), (-0.558, 0.25, 0.026), (-0.556, 0.19, 0.004)), 5)))
    return pieces


def _farthest():
    """Under 150 triangles: five-sided trunk, four-sided head, a flat crest, three-sided legs and tail."""
    pieces = [kit.loft([far.ring(y, (lo + hi) / 2, (hi - lo) / 2, w, 5) for y, lo, hi, w in (TRUNK[1], TRUNK[3], TRUNK[5])])]
    pieces.append(kit.loft([far.ring(y, z, u, w, 4, t) for (y, z, u, w), t in zip((NECK[0], NECK[3], NECK[5]), (-0.1, -0.75, -0.8))]))
    pieces.append(far.triangle_caps([r[:3] for r in _crest("vfar")]))
    for side in (-1, 1):
        for front in (True, False):
            pieces.append(far.triangle_caps(_leg(front, side, "vfar", 3)))
    pieces.append(far.triangle_caps(_tail_far(((-0.50, 0.55, 0.022), (-0.558, 0.21, 0.024)), 3)))
    return pieces
