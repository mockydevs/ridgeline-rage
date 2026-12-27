"""A small East African goat: a short straight back, a neck held up, swept back horns, a beard and a tail
that stands up. Built on the legs of the cow and shown less than half as big by the game (see
WildAnimal.KINDS). Metres; +Y forward, +Z up, +X its right."""
import math

import numpy as np

import far
import kit
import rig
import sculpt
from kit import Cone, Ell

NAME = "goat"
LABEL = "Small East African goat"
SOURCES = ["sculpt.py", "goat.py", "goat_coat.py", "goat_motion.py"]
PARTS = ["body", "ear", "eye", "hoof", "horn", "tail", "lid", "rim", "fringe"]  # the skin first
MID_DROPS = ()
BUDGETS = {"near": 26000, "mid": 6500, "far": 900, "vfar": 150}
TARGETS = {"near": 25900, "mid": 6400}
SCULPT = True
STAGED = True
BONES = (25, 40)
SEEDS = (11, 205, 977)
KEY_STEP = {"idle": 2, "graze": 2, "alert": 2, "walk": 2}
RELAX = 14
SIDE = (-1.34, -0.02, 2.10)
MEASURES = {"shoulder_height": 1.482, "body_length": 2.469, "head_length": 0.487}
VOXEL = 0.0056
BOUNDS = ((-0.50, -1.24, -0.02), (0.50, 1.60, 2.05))

# ---- landmarks: (x, y, z); x is the right-hand side --------------------------------------------
FRONT = {"scap": (0.15, 0.36, 1.36), "shoulder": (0.23, 0.68, 1.02), "elbow": (0.232, 0.47, 0.80),
         "knee": (0.200, 0.50, 0.44), "fetlock": (0.198, 0.50, 0.17), "coronet": (0.198, 0.545, 0.082),
         "sole": (0.198, 0.565, 0.0)}
HIND = {"hip": (0.19, -0.76, 1.14), "stifle": (0.235, -0.57, 0.82), "hock": (0.185, -0.92, 0.50),
        "fetlock": (0.178, -0.855, 0.17), "coronet": (0.178, -0.815, 0.082), "sole": (0.178, -0.795, 0.0)}
LIMBS = {
    "F": {"joints": FRONT, "points": ("scap", "shoulder", "elbow", "knee", "fetlock", "coronet", "sole"),
          "bones": ("scap", "humerus", "forearm", "cannon_f", "pastern_f", "hoof_f"), "parent": "chest",
          "girdle": True, "swing_share": 0.55, "bend": -1.0, "least_fold": -0.04,
          "sway": (0.15, 0.35, 0.65, 0.9, 1.0, 1.0)},
    "H": {"joints": HIND, "points": ("hip", "stifle", "hock", "fetlock", "coronet", "sole"),
          "bones": ("femur", "tibia", "cannon_h", "pastern_h", "hoof_h"), "parent": "pelvis",
          "girdle": False, "swing_share": 0.0, "bend": 1.0, "least_fold": -0.30,
          "sway": (0.2, 0.55, 0.85, 1.0, 1.0)}}
FOOT = {"toe": 0.100, "heel": -0.075, "clear": 0.13}
SOLE_RADIUS = 0.13
PIVOT = (0, -0.18, 1.10)
PELVIS, SPINE, CHEST = (0, -0.34, 1.20), (0, -0.34, 1.20), (0, 0.16, 1.20)
NECK_BASE, NECK_MID, POLL = (0, 0.54, 1.22), (0, 0.78, 1.38), (0, 0.98, 1.54)
HEAD_TOP = np.array((0.0, 1.030, 1.630))  # where the head's axis starts, under the boss
PITCH = math.radians(46.0)  # the nose is carried this far down
AXIS = np.array((0.0, math.cos(PITCH), -math.sin(PITCH)))
FACE = np.array((0.0, math.sin(PITCH), math.cos(PITCH)))
HEAD_LENGTH = 0.55
HEAD_SCALE = 0.86  # against the cow's, from which its forms are taken
MUZZLE = HEAD_TOP + AXIS * HEAD_LENGTH * HEAD_SCALE
JAW = (0, 1.050, 1.470)
TAIL = [(0, -1.030, 1.300), (0, -1.105, 1.360), (0, -1.150, 1.430), (0, -1.165, 1.500)]


def narrow(s):
    """How wide the head is against the cow's, s down its axis: it runs to a small mouth."""
    return float(np.interp(s, [0.10, 0.25, 0.45], [0.92, 0.84, 0.66]))


def head(s, d=0.0, x=0.0):
    """A place on the head: s metres down the axis, d toward the forehead, x to the side."""
    return tuple(HEAD_TOP + (AXIS * s + FACE * d + np.array((x * narrow(s), 0, 0))) * HEAD_SCALE)


EAR_BASE, EAR_TIP = head(0.135, -0.092, 0.122), (0.295, 1.085, 1.395)
EYE = head(0.226, -0.016, 0.130)
EYE_RADIUS = 0.0215
# the mouth's line, laid on the surface of the muzzle from the front to the corner
MOUTH = [head(0.540, -0.087, 0.0), head(0.536, -0.089, 0.082), head(0.520, -0.089, 0.118),
         head(0.480, -0.092, 0.131), head(0.440, -0.096, 0.125), head(0.402, -0.100, 0.110)]
NOSTRIL = np.array(head(0.532, -0.006, 0.080))  # right side
NOSTRIL_LONG = np.array((0.52, 0.0, 0.0)) + FACE * 0.80  # up and out: the comma's thick end
NOSTRIL_LONG = NOSTRIL_LONG / np.linalg.norm(NOSTRIL_LONG)
VIEWS = {"scale": 1.2, "at": [0.0, 0.90, -0.20], "head": [0.0, 1.25, -1.34], "headside": [0.0, 1.25, -1.30],
         "head_scale": 1.3, "seam": [0.0, 1.00, -0.15], "legs": [0.0, 0.42, -0.05], "sheet": [0.0, 0.85, 0.0]}


# bone: (parent, head, tail)
def skeleton():
    bones = {"root": (None, (0, 0, 0), (0, 0.3, 0)),
             "spine": ("root", SPINE, CHEST), "chest": ("spine", CHEST, NECK_BASE),
             "pelvis": ("root", PELVIS, (0, -0.95, 1.24)),
             "neck1": ("chest", NECK_BASE, NECK_MID), "neck2": ("neck1", NECK_MID, POLL),
             "head": ("neck2", POLL, tuple(MUZZLE)), "jaw": ("head", JAW, head(0.50, -0.12))}
    for side, mark in ((-1, "_L"), (1, "_R")):
        centre = eye_centre(side)
        bones["lid" + mark] = ("head", tuple(centre), tuple(centre + AXIS * 0.03))
    for i in range(3):
        bones["tail%d" % (i + 1)] = ("pelvis" if i == 0 else "tail%d" % i, TAIL[i], TAIL[i + 1])
    for side, mark in ((-1, "_L"), (1, "_R")):
        def at(p, side=side):
            return (p[0] * side, p[1], p[2])
        bones["ear" + mark] = ("head", at(EAR_BASE), at(EAR_TIP))
        bones.update(rig.leg_bones(LIMBS["F"], side))
        bones.update(rig.leg_bones(LIMBS["H"], side))
    return bones


def lean(m):
    """The cow's masses made into a goat's: a barrel on thin legs, a slim neck, a small wedge of a head."""
    for one in m:
        if one.bone in ("spine", "chest", "pelvis"):
            wide, thick = 0.76, 0.90
        elif one.bone in ("scap", "humerus", "femur"):
            wide, thick = 0.72, 0.84
        elif one.bone in ("neck1", "neck2"):
            wide, thick = 0.80, 0.86
        elif one.bone in ("head", "jaw"):
            at = one.c if isinstance(one, Ell) else (one.a + one.b) / 2
            w = narrow(float((at - HEAD_TOP) @ AXIS) / HEAD_SCALE)
            one.k *= HEAD_SCALE
            if isinstance(one, Ell):
                one.r = one.r * HEAD_SCALE * np.array((w, 1.0, 1.0))
            elif not one.sub:
                one.ra, one.rb, one.flat = one.ra * HEAD_SCALE, one.rb * HEAD_SCALE, one.flat * w
            continue
        else:
            wide, thick = 0.70, 0.72
        if isinstance(one, Ell):
            one.r = one.r * np.array((wide, thick, 0.95 if one.bone in ("spine", "chest", "pelvis") else 0.98))
            if one.bone in ("spine", "chest", "pelvis"):
                one.c = one.c * np.array((0.80, 1.0, 1.0))
        else:
            one.ra, one.rb = one.ra * thick, one.rb * thick
            one.flat = max(one.flat * wide / thick, 0.42)
            if one.bone in ("spine", "chest", "pelvis"):
                one.a, one.b = one.a * np.array((0.80, 1.0, 1.0)), one.b * np.array((0.80, 1.0, 1.0))
    m += [Ell("head", head(0.030, 0.000), (0.070, 0.060, 0.055), k=0.035)]  # the poll between the horns
    return m


def masses():
    m = []
    # ---- the barrel: huge and deep, the belly lowest behind the middle
    m += [Ell("spine", (0, -0.14, 1.075), (0.385, 0.56, 0.375), k=0.06),
          Ell("spine", (0, -0.20, 0.960), (0.350, 0.44, 0.300), k=0.10),  # belly
          Ell("spine", (0.13, -0.10, 1.030), (0.270, 0.34, 0.285), k=0.08),  # the spring of the ribs
          Ell("chest", (0, 0.30, 1.100), (0.315, 0.40, 0.385), tilt=0.10, k=0.09),
          Ell("chest", (0, 0.62, 0.990), (0.245, 0.225, 0.305), k=0.09),  # brisket
          Cone("chest", (0, 0.66, 0.84), (0, 0.34, 0.775), 0.115, 0.125, 1.35, k=0.08),
          Cone("chest", (0, 0.46, 1.335), (0, 0.08, 1.360), 0.095, 0.080, 1.05, k=0.12),  # withers
          Cone("spine", (0, 0.10, 1.368), (0, -0.28, 1.350), 0.072, 0.064, 1.3, k=0.13),
          Cone("spine", (0, 0.06, 1.355), (0, -0.55, 1.345), 0.064, 0.068, 1.7, k=0.09),  # back
          # ---- hind quarters: squarish, the hip bones showing
          Ell("pelvis", (0, -0.73, 1.170), (0.300, 0.33, 0.245), tilt=-0.10, k=0.09),
          Ell("pelvis", (0.130, -0.890, 1.145), (0.155, 0.205, 0.215), k=0.07),  # buttock
          Cone("pelvis", (0.02, -0.55, 1.352), (0.02, -0.995, 1.325), 0.062, 0.055, 1.7, k=0.07),  # flat rump top
          Cone("pelvis", (0.245, -0.545, 1.275), (0.165, -0.720, 1.305), 0.070, 0.055, 1.0, k=0.085),  # point of hip
          Ell("pelvis", (0.140, -1.040, 1.180), (0.060, 0.070, 0.085), k=0.06),  # pin bone
          Ell("pelvis", (0.195, -0.700, 1.000), (0.140, 0.230, 0.285), tilt=0.28, k=0.07),  # thigh
          Ell("femur", (0.215, -0.610, 0.880), (0.110, 0.175, 0.185), tilt=0.55, k=0.06),  # stifle
          Cone("femur", (0.170, -0.920, 1.040), (0.185, -0.900, 0.740), 0.140, 0.095, 0.85, k=0.07),  # hamstrings
          Cone("tibia", (0.215, -0.640, 0.800), (0.185, -0.895, 0.550), 0.158, 0.085, 0.78, k=0.055),  # gaskin
          Cone("tibia", (0.185, -0.950, 0.720), (0.185, -0.975, 0.545), 0.052, 0.040, 0.85, k=0.04),  # heel tendon
          # ---- hind leg
          Ell("cannon_h", (0.185, -0.925, 0.500), (0.066, 0.092, 0.125), tilt=0.06, k=0.045),  # hock
          Cone("cannon_h", (0.185, -0.985, 0.560), (0.185, -0.930, 0.480), 0.037, 0.052, 0.8, k=0.020),  # its point
          Cone("cannon_h", (0.182, -0.900, 0.470), (0.178, -0.852, 0.185), 0.068, 0.064, 0.90, k=0.030),
          Cone("cannon_h", (0.182, -0.942, 0.480), (0.178, -0.888, 0.185), 0.035, 0.036, 0.80, k=0.016),  # tendon
          Ell("pastern_h", (0.178, -0.855, 0.168), (0.063, 0.070, 0.062), tilt=0.3, k=0.035),
          Cone("pastern_h", (0.178, -0.852, 0.158), (0.178, -0.808, 0.075), 0.056, 0.062, 1.08, k=0.022),
          # ---- shoulder and fore leg: very heavy
          Ell("scap", (0.222, 0.455, 1.105), (0.128, 0.200, 0.300), tilt=-0.55, k=0.10),
          Ell("humerus", (0.222, 0.630, 0.985), (0.110, 0.140, 0.170), tilt=-0.5, k=0.11),  # point of shoulder
          Ell("humerus", (0.215, 0.455, 0.915), (0.115, 0.158, 0.195), tilt=0.3, k=0.09),  # triceps
          Ell("forearm", (0.232, 0.400, 0.820), (0.058, 0.072, 0.085), k=0.04),  # elbow
          Cone("forearm", (0.228, 0.475, 0.800), (0.202, 0.502, 0.490), 0.155, 0.078, 0.95, k=0.045),
          Ell("forearm", (0.215, 0.515, 0.685), (0.108, 0.135, 0.180), tilt=-0.08, k=0.03),
          Ell("cannon_f", (0.200, 0.505, 0.440), (0.080, 0.083, 0.100), k=0.032),  # knee
          Cone("cannon_f", (0.200, 0.508, 0.430), (0.198, 0.508, 0.185), 0.065, 0.062, 0.98, k=0.028),
          Cone("cannon_f", (0.200, 0.465, 0.430), (0.198, 0.466, 0.190), 0.033, 0.035, 0.80, k=0.016),  # tendon
          Ell("cannon_f", (0.200, 0.452, 0.475), (0.034, 0.036, 0.048), k=0.018),
          Ell("cannon_f", (0.200, 0.548, 0.445), (0.050, 0.034, 0.055), k=0.022),
          Ell("cannon_f", (0.232, 0.490, 0.300), (0.012, 0.014, 0.110), k=0.018, sub=True),
          Ell("pastern_f", (0.198, 0.498, 0.168), (0.064, 0.068, 0.062), tilt=0.3, k=0.035),
          Cone("pastern_f", (0.198, 0.506, 0.158), (0.198, 0.548, 0.075), 0.058, 0.064, 1.08, k=0.022),
          # ---- neck: slim, held up
          Cone("neck1", (0, 0.44, 1.150), (0, 0.78, 1.350), 0.265, 0.165, 0.72, k=0.09),
          Cone("neck2", (0, 0.76, 1.340), (0, 1.02, 1.545), 0.170, 0.135, 0.85, k=0.06),
          Cone("neck1", (0, 0.40, 1.320), (0, 0.72, 1.470), 0.085, 0.070, 0.95, k=0.09),  # crest
          Cone("neck2", (0, 0.72, 1.470), (0, 0.97, 1.630), 0.070, 0.066, 1.0, k=0.06)]
    # ---- head: broad and heavy, a deep jaw, a broad square muzzle
    t = -PITCH

    def on(s, d, x, r, tilt=0.0, k=0.02, sub=False, bone="head"):
        return Ell(bone, head(s, d, x), r, tilt=t + tilt, k=k, sub=sub)

    m += [Cone("head", head(0.050, -0.070), head(0.200, -0.075), 0.140, 0.128, 1.05, k=0.045),  # skull
          on(0.105, -0.010, 0.055, (0.095, 0.115, 0.066), k=0.035),  # the broad forehead
          Cone("head", head(0.15, -0.030), head(0.48, -0.045), 0.092, 0.086, 1.45, k=0.030),  # nose bridge
          on(0.210, -0.004, 0.116, (0.040, 0.056, 0.030), k=0.022),  # bone over the eye
          on(0.236, -0.060, 0.108, (0.038, 0.066, 0.034), k=0.025),
          on(0.190, -0.140, 0.074, (0.076, 0.142, 0.122), k=0.035),  # the round of the jaw
          Cone("head", head(0.18, -0.135), head(0.45, -0.105), 0.116, 0.086, 1.12, k=0.040),
          Cone("head", head(0.245, -0.058, 0.128), head(0.405, -0.050, 0.102), 0.032, 0.022, k=0.018),  # cheek ridge
          on(0.458, -0.060, 0.028, (0.110, 0.086, 0.084), k=0.038),  # the muzzle
          on(0.494, -0.028, 0.076, (0.064, 0.056, 0.054), k=0.018),  # nostril's swelling
          on(0.503, -0.042, 0.030, (0.096, 0.046, 0.070), k=0.018),  # the pad's middle
          on(0.490, -0.074, 0.062, (0.062, 0.054, 0.032), k=0.016),  # upper lip
          on(0.474, -0.120, 0.020, (0.082, 0.060, 0.032), k=0.012, bone="jaw"),  # lower lip
          on(0.418, -0.130, 0.015, (0.072, 0.064, 0.038), k=0.022, bone="jaw"),  # chin
          Cone("head", head(0.130, -0.092, 0.095), head(0.137, -0.092, 0.138), 0.044, 0.033, k=0.030),  # ear root
          on(0.496, -0.052, 0.086, (0.046, 0.050, 0.056), k=0.016),  # the muzzle's square corners
          on(0.508, -0.046, 0.0, (0.104, 0.038, 0.070), k=0.016),  # and its flat front
          on(0.185, -0.162, 0.070, (0.058, 0.090, 0.082), k=0.022),  # the round angle of the jaw
          on(0.335, 0.052, 0.0, (0.085, 0.085, 0.030), k=0.035, sub=True),  # the dip in the bridge
          on(0.285, -0.140, 0.150, (0.030, 0.070, 0.040), k=0.028, sub=True),  # before the jaw's round
          # carved: hollows, eye socket, nostril, mouth
          on(0.345, -0.092, 0.142, (0.022, 0.085, 0.032), k=0.030, sub=True),
          on(0.335, 0.032, 0.102, (0.018, 0.085, 0.020), k=0.030, sub=True),
          Ell("head", (EYE[0] + 0.012, EYE[1], EYE[2]), (0.022, 0.035, 0.022), tilt=t, k=0.007, sub=True),
          Ell("head", tuple(NOSTRIL + NOSTRIL_LONG * 0.010 + AXIS * 0.012), (0.032, 0.040, 0.029), tilt=t,
              k=0.005, sub=True),
          Ell("head", tuple(NOSTRIL - NOSTRIL_LONG * 0.016 + AXIS * 0.012 - np.array((0.006, 0, 0))),
              (0.018, 0.034, 0.018), tilt=t, k=0.008, sub=True)]
    m += [Cone("jaw", a, b, (0.0030, 0.0065)[i] if i < 2 else 0.0100, 0.0100 if i < 4 else 0.0070, k=0.003, sub=True)
          for i, (a, b) in enumerate(zip(MOUTH[:-1], MOUTH[1:]))]
    return lean(m)


# ---- what shows through the hide: (y, z) in the side view, how wide, how deep (metres) ------------
LINES = [
    ([(0.34, 1.44), (0.50, 1.25), (0.68, 1.08)], 0.060, -0.0075),  # before the shoulder blade
    ([(0.20, 1.34), (0.23, 1.14), (0.26, 0.97), (0.33, 0.83)], 0.070, -0.0110),  # behind the shoulder
    ([(0.33, 1.38), (0.45, 1.20), (0.58, 1.05)], 0.038, 0.0050),  # the blade's spine
    ([(0.52, 1.03), (0.40, 0.94), (0.36, 0.84)], 0.040, -0.0070),  # over the triceps
    ([(0.49, 0.74), (0.51, 0.62), (0.515, 0.51)], 0.022, -0.0040),  # down the forearm
    ([(-0.90, 1.30), (-0.83, 1.06), (-0.80, 0.82)], 0.060, -0.0080),  # between the thigh muscles
    ([(-0.56, 1.19), (-0.47, 1.05), (-0.40, 0.90)], 0.085, -0.0120),  # the hollow of the flank
    ([(-0.50, 1.33), (-0.34, 1.29), (-0.18, 1.25)], 0.070, -0.0085),  # under the loin
    ([(-0.36, 0.83), (-0.48, 0.75), (-0.58, 0.73)], 0.040, -0.0060),  # under the stifle
    ([(-0.66, 0.73), (-0.79, 0.63), (-0.89, 0.55)], 0.026, -0.0055),  # before the heel tendon
    ([(-0.10, 0.74), (0.10, 0.72), (0.28, 0.75)], 0.014, 0.0030)]  # the vein along the belly
FACE_LINES = [  # (metres down the face, toward the forehead)
    ([(0.270, -0.070), (0.340, -0.045), (0.405, -0.020)], 0.010, 0.0022),  # vein over the cheek
    ([(0.272, -0.030), (0.245, -0.048), (0.205, -0.050)], 0.008, -0.0050),  # folds under the eye
    ([(0.288, -0.044), (0.252, -0.070), (0.195, -0.070)], 0.009, -0.0046),
    ([(0.302, -0.062), (0.265, -0.092), (0.200, -0.094)], 0.009, -0.0036),
    ([(0.262, -0.038), (0.232, -0.060), (0.196, -0.060)], 0.008, 0.0028),
    ([(0.182, 0.008), (0.220, 0.020), (0.268, 0.004)], 0.007, -0.0042),  # and over it
    ([(0.455, -0.100), (0.466, -0.050), (0.482, 0.010)], 0.011, -0.0045),  # where the bare pad begins
    ([(0.19, -0.110), (0.23, -0.170), (0.30, -0.185)], 0.014, -0.0030)]


def relief(p):
    """(metres) How far the hide at points of the body is pushed out."""
    q = np.stack([np.abs(p[:, 0]), p[:, 1], p[:, 2]], 1)
    side = sculpt.crooked(q, 0.024, 411)
    out = sculpt.lines(side, LINES)
    # the last ribs, just showing
    slant = side[:, 0] + 0.34 * (side[:, 1] - 1.05)
    ribs = kit.smooth(-0.42, -0.28, slant) * kit.smooth(0.16, 0.02, slant) * kit.smooth(0.80, 0.94, side[:, 1]) * kit.smooth(1.30, 1.17, side[:, 1])
    ribs = ribs * kit.smooth(0.18, 0.28, q[:, 0])
    out += np.sin(slant * 2 * np.pi / 0.105) * 0.0030 * ribs
    # hide creases: short, broken ones, thickest on the neck
    neck = kit.smooth(0.55, 0.75, side[:, 0]) * kit.smooth(1.05, 0.95, side[:, 0]) * kit.smooth(0.95, 1.1, side[:, 1])
    wave = side[:, 0] + 0.25 * (side[:, 1] - 1.2) + 0.035 * kit.noise(q * 9.0, 412)
    out -= 0.0008 * neck * np.maximum(np.sin(wave * 2 * np.pi / 0.071), 0.0) ** 4 * (0.6 + 0.6 * kit.noise(q * 13.0, 414))
    out *= kit.smooth(0.020, 0.070, q[:, 0])
    out += kit.noise(q * 7.0, 415) * 0.0030 + kit.noise(q * 19.0, 416) * 0.0014
    rel = p - HEAD_TOP
    s, d = rel @ AXIS / HEAD_SCALE, rel @ FACE / HEAD_SCALE
    on_head = kit.smooth(0.0, 0.08, s) * kit.smooth(0.96, 1.04, p[:, 1]) * kit.smooth(1.05, 1.15, p[:, 2])
    face = sculpt.lines(np.stack([s, d], 1), FACE_LINES) * kit.smooth(0.025, 0.045, q[:, 0])
    face += kit.noise(q * 34.0, 417) * 0.0007
    face -= 0.004 * kit.smooth(0.009, 0.0, q[:, 0]) * kit.smooth(0.47, 0.52, s) * kit.smooth(-0.075, -0.05, d)
    # the bare pad is pebbled
    pad = kit.smooth(0.445, 0.475, s) * kit.smooth(-0.10, -0.08, d)
    face += kit.noise(q * 110.0, 418) * 0.0008 * pad
    out = out * (1 - on_head) + face * on_head
    return out * kit.smooth(0.10, 0.20, q[:, 2])


def refine(v, faces):
    return sculpt.push(v, faces, relief)


# ---- pieces made on purpose ---------------------------------------------------------------------

def _unit(v):
    v = np.array(v, float)
    return v / np.linalg.norm(v)


def ear_frame(side):
    base = np.array((EAR_BASE[0] * side, EAR_BASE[1], EAR_BASE[2]))
    tip = np.array((EAR_TIP[0] * side, EAR_TIP[1], EAR_TIP[2]))
    up = _unit(tip - base)
    front = _unit(np.array((0.42 * side, 1.0, 0.28)))
    front = _unit(front - up * (front @ up))
    across = np.cross(up, front)
    if across[2] < 0:
        across = -across  # +across is the ear's upper rim
    return base, tip, up, front, across, float(np.linalg.norm(tip - base))


def ear_point(side, s):
    """The ear's middle line, sagging a little: s from the root (0) to the tip (1)."""
    base, tip, up, front, across, length = ear_frame(side)
    return base + up * length * s + np.array((0, 0, 0.028)) * math.sin(math.pi * min(max(s, 0.0), 1.0))


def ear_wide(s):
    return float(np.interp(s, [-0.3, 0.0, 0.2, 0.42, 0.62, 0.80, 0.92, 1.0], [0.032, 0.036, 0.055, 0.072, 0.068, 0.051, 0.030, 0.006]))


def ear(side, rows, n):
    """A tube at the root that opens into a broad cupped leaf with a ragged edge."""
    base, tip, up, front, across, length = ear_frame(side)
    rng = np.random.default_rng(31 if side > 0 else 57)
    torn = rng.random((2, 24))
    rings = []
    for j in range(rows + 1):
        t = j / rows
        s = -0.28 + 1.28 * t
        wide = ear_wide(s)
        deep = np.interp(s, [-0.3, 0.0, 0.3, 0.7, 1.0], [0.032, 0.030, 0.022, 0.014, 0.004])
        cup = float(kit.smooth(0.06, 0.34, s))
        c = ear_point(side, s)
        pts = []
        # the rim is nicked and uneven, more on the lower edge
        k = int(min(max(s, 0.0), 0.999) * 23)
        nick = 1.0 - (0.34 if torn[0][k] > 0.78 else 0.07 * torn[0][k]) * float(kit.smooth(0.3, 0.45, s))
        nick_up = 1.0 - (0.18 if torn[1][k] > 0.86 else 0.05 * torn[1][k]) * float(kit.smooth(0.3, 0.45, s))
        for i in range(n):
            a = 2 * math.pi * i / n
            x, y = math.cos(a), math.sin(a)
            forward = y * deep if y <= 0 else deep * y * (1.0 - cup * 1.55 * max(0.0, 1 - x * x) ** 0.7)
            pts.append(c + across * x * wide * (nick_up if x > 0 else nick) + front * forward)
        rings.append(np.array(pts))
    return kit.loft(rings)


def fringe(side):
    """Half of the beard: locks hanging from under the chin."""
    rng = np.random.default_rng(83 if side > 0 else 91)
    out = []
    for i in range(11):
        root = np.array(head(0.37 + 0.10 * rng.random(), -0.135, 0.004 + 0.042 * rng.random())) * np.array((side, 1.0, 1.0))
        long = 0.10 + 0.11 * rng.random()
        end = root + np.array((0.012 * side * (rng.random() - 0.3), -0.035 - 0.03 * rng.random(), -long))
        mid = (root + end) / 2 + np.array((0.0, 0.012, 0.0))
        a, b = np.array((1.0, 0.0, 0.0)), np.array((0.0, 1.0, 0.0))
        out.append(kit.loft([kit.ring(root, a, b, 0.0130, 0.0110, 4), kit.ring(mid, a, b, 0.0095, 0.0070, 4),
                             kit.ring(end, a, b, 0.0010, 0.0010, 4)]))
    return out


def eye_centre(side):
    return np.array(((EYE[0] - 0.006) * side, EYE[1], EYE[2]))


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
    """A heavy flap over the top of the eyeball; rolled forward, it shuts the eye."""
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
            radius = EYE_RADIUS + (0.0012 + (0.0070 * sweep * (0.4 + 0.6 * share) if i < half else 0.0))
            way = along * math.cos(phi) + (up * math.cos(e) + out * math.sin(e)) * sweep
            ring.append(centre + way * radius)
        rings.append(np.array(ring))
    return kit.loft(rings)


def lid(side, upper, steps, n):
    """A thick rim of bare skin under the eyeball."""
    along, up, out = lid_frame(side)
    lift = up if upper else -up
    elevation = 0.72 if upper else 0.86
    middle = _unit(lift * math.cos(elevation) + out * math.sin(elevation))
    thick = 0.0075 if upper else 0.0065
    rings = []
    for j in range(steps + 1):
        phi = math.pi * (0.04 + 0.92 * j / steps)
        way = along * math.cos(phi) + middle * math.sin(phi)
        at = eye_centre(side) + way * (EYE_RADIUS + 0.0018)
        tangent = _unit(-along * math.sin(phi) + middle * math.cos(phi))
        u = _unit(np.cross(tangent, way))
        v = np.cross(tangent, u)
        r = thick * (0.35 + 0.65 * math.sin(phi))
        rings.append(np.array([at + (u * math.cos(2 * math.pi * i / n) + v * math.sin(2 * math.pi * i / n)) * r for i in range(n)]))
    return kit.loft(rings)


def eye(side, n):
    return kit.sphere(eye_centre(side), EYE_RADIUS, n, max(4, n * 2 // 3))


def hoof(front, side, n):
    """A broad hoof split into two claws, flat underneath."""
    sole = (FRONT if front else HIND)["sole"]
    x = sole[0] * side
    y = sole[1]
    big = 0.60 if front else 0.57
    out = []
    for half in (-1, 1):
        rings = []
        for z, rx, ry, dy, off in ((0.0, 0.040, 0.080, 0.014, 0.041), (0.010, 0.044, 0.087, 0.014, 0.042),
                                   (0.048, 0.044, 0.081, 0.004, 0.040), (0.088, 0.042, 0.070, -0.010, 0.035),
                                   (0.122, 0.030, 0.050, -0.024, 0.029)):
            pts = []
            for i in range(n):
                a = 2 * math.pi * (i + 0.5) / n
                cx, cy = math.cos(a), math.sin(a)
                inner = cx * half < 0  # the two claws face each other with a nearly straight side
                w = rx * big * (0.62 if inner else 1.0)
                point = 1.0 - 0.30 * max(0.0, cy) ** 3 * (1.0 if not inner else 0.0)  # a blunt point at the toe
                pts.append((x + half * off * big + cx * w * point,
                            y + dy + cy * ry * big - (0.010 * max(0.0, cy) if not inner else 0.0), z))
            rings.append(np.array(pts))
        out.append(kit.loft(rings))
    return out


def dew_claws(front, side, n):
    j = FRONT if front else HIND
    x, y = j["fetlock"][0] * side, j["fetlock"][1]
    out = []
    for half in (-1, 1):
        cx = x + half * 0.020
        rings = [kit.ring((cx, y - 0.030, 0.168), (1, 0, 0), (0, 1, 0), 0.008, 0.008, n),
                 kit.ring((cx + half * 0.002, y - 0.044, 0.155), (1, 0, 0), (0, 1, 0), 0.014, 0.013, n),
                 kit.ring((cx + half * 0.003, y - 0.049, 0.137), (1, 0, 0), (0, 1, 0), 0.012, 0.011, n),
                 kit.ring((cx + half * 0.004, y - 0.046, 0.122), (1, 0, 0), (0, 1, 0), 0.004, 0.004, n)]
        out.append(kit.loft(rings))
    return out


# ---- the horns ----------------------------------------------------------------------------------

def horn_path():
    """The right horn: (place, half size along the head, half depth). It starts inside the poll, goes up
    and bends back."""
    return [(head(0.060, -0.010, 0.030), 0.030, 0.024),
            (head(0.055, 0.030, 0.040), 0.031, 0.025),
            (head(0.048, 0.075, 0.046), 0.030, 0.024),
            ((0.050, 1.120, 1.760), 0.029, 0.022),
            ((0.060, 1.105, 1.815), 0.027, 0.020),
            ((0.074, 1.070, 1.865), 0.024, 0.018),
            ((0.090, 1.022, 1.902), 0.021, 0.016),
            ((0.106, 0.968, 1.922), 0.017, 0.013),
            ((0.121, 0.914, 1.926), 0.012, 0.010),
            ((0.133, 0.868, 1.916), 0.007, 0.006),
            ((0.142, 0.836, 1.904), 0.0022, 0.0022)]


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


HORN_STEPS = 24


def horn_line(steps=HORN_STEPS):
    """Places, half sizes and how far along (0 to 1) down the right horn."""
    rows = smooth_path([(p[0], p[1], p[2], a, b) for p, a, b in horn_path()], steps)
    along = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(rows[:, :3], axis=0), axis=1))])
    return rows[:, :3], np.maximum(rows[:, 3:], 0.0012), along / along[-1]


def horn_coords(q):
    """For places (n, 3) on the right horn: how far along it (0 to 1) and the angle round it."""
    line, _, share = horn_line()
    _, t = kit.polyline(q, line)
    mid = np.stack([np.interp(t, share, line[:, k]) for k in range(3)], 1)
    way = np.stack([np.interp(t + 0.01, share, line[:, k]) - np.interp(t - 0.01, share, line[:, k]) for k in range(3)], 1)
    way /= np.maximum(np.linalg.norm(way, axis=1), 1e-9)[:, None]
    u = AXIS - way * (way @ AXIS)[:, None]
    u /= np.maximum(np.linalg.norm(u, axis=1), 1e-9)[:, None]
    v = np.cross(way, u)
    off = q - mid
    return t, np.arctan2(np.einsum("ij,ij->i", off, v), np.einsum("ij,ij->i", off, u))


def horn_furrows(t, around):
    """0..1 in the furrows: rough broken lines, mostly lengthwise."""
    round_ = np.stack([np.cos(around), np.sin(around)], 1)
    at = np.concatenate([(t * 5.0)[:, None], round_ * 3.4], 1)
    at = at + np.stack([kit.noise(at * 2.3, 75), kit.noise(at * 2.3, 76), kit.noise(at * 2.3, 77)], 1) * 0.30
    deep = kit.smooth(0.30, 0.0, np.abs(kit.noise(at, 73)))
    fine = kit.smooth(0.22, 0.0, np.abs(kit.noise(at * np.array((2.2, 2.4, 2.4)), 74)))
    return np.clip(deep * 0.8 + fine * 0.45, 0, 1) * kit.smooth(0.72, 0.30, t)


def horn(side, rows, n):
    """Many round rings along a smooth curve; the boss is rough and grooved."""
    line, size, share = horn_line()
    along = np.linspace(0, 1, rows + 1) ** 1.0
    mirror = np.array((float(side), 1.0, 1.0))
    centres = np.stack([np.interp(along, share, line[:, k]) for k in range(3)], 1) * mirror
    sizes_ = np.stack([np.interp(along, share, size[:, k]) for k in range(2)], 1)
    rings = []
    u = None
    for j, t in enumerate(along):
        tangent = _unit(centres[min(j + 1, rows)] - centres[max(j - 1, 0)])
        want = AXIS if u is None else u
        u = _unit(want - tangent * (want @ tangent))  # carried along without twisting
        v = _unit(np.cross(tangent, u))
        if v @ FACE < 0 and j == 0:
            v = -v
        elif j and v @ last < 0:
            v = -v
        last = v
        a = np.arange(n) * 2 * math.pi / n
        ring = centres[j] + np.outer(np.cos(a) * sizes_[j, 0], u) + np.outer(np.sin(a) * sizes_[j, 1], v)
        # grooves and lumps, strong on the boss and dying out along the horn
        rough = float(kit.smooth(0.50, 0.16, t))
        deep = kit.noise(ring * np.array((26.0, 48.0, 48.0)), 71) * 0.0012 + kit.noise(ring * 85.0, 72) * 0.0006
        ridge = math.sin(t * 2 * math.pi * 17) * 0.0010 * float(kit.smooth(0.62, 0.30, t))
        furrow = horn_furrows(np.full(n, t), a) * 0.0012
        out_way = ring - centres[j]
        out_way /= np.maximum(np.linalg.norm(out_way, axis=1), 1e-9)[:, None]
        ring = ring + out_way * (deep * rough + ridge - furrow)[:, None]
        rings.append(ring)
    return kit.loft(rings)


def tail(rows, n, seed=3):
    """Short, broad and held up."""
    line = np.array(TAIL)
    line = np.concatenate([[line[0] + (0, 0.085, -0.015)], line, [(0, -1.160, 1.545)]])
    along = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))])
    rng = np.random.default_rng(seed)
    rings = []
    for j in range(rows + 1):
        t = j / rows
        s = t * along[-1]
        c = np.array([np.interp(s, along, line[:, k]) for k in range(3)])
        r = np.interp(t, [0, 0.10, 0.28, 0.48, 0.62, 0.72, 0.84, 0.93, 1.0], [0.052, 0.050, 0.050, 0.052, 0.052, 0.050, 0.042, 0.028, 0.004])
        ragged = np.ones(n)
        if t > 0.64:
            ragged = 1.0 + (rng.random(n) - 0.5) * 0.75
        a = np.arange(n) * 2 * math.pi / n
        rings.append(c + np.stack([np.cos(a) * r * ragged, np.sin(a) * r * ragged * 0.75,
                                   (rng.random(n) - 0.5) * (0.030 if t > 0.66 else 0.0)], 1))
    return kit.loft(rings)


# ---- how the pieces are made, worn and measured -------------------------------------------------

def parts(mid, top):
    out = []
    for side in (-1, 1):
        out.append(("ear",) + ear(side, 4 if mid else 16, 8 if mid else 18))
        out.append(("eye",) + eye(side, 6 if mid else 12))
        out.append(("lid",) + upper_lid(side, 4 if mid else 10, 6 if mid else 10))
        out.append(("rim",) + lid(side, False, 4 if mid else 10, 4 if mid else 6))
        out.append(("horn",) + horn(side, 12 if mid else 30, 6 if mid else 12))
        for front in (True, False):
            out += [("hoof",) + h for h in hoof(front, side, 6 if mid else 14)]
            if not mid:
                out += [("hoof",) + h for h in dew_claws(front, side, 6)]
        out += [("fringe",) + f for f in fringe(side)[::3 if mid else 1]]
    out.append(("tail",) + tail(8 if mid else 28, 6 if mid else 14))
    return out


def weigh(part, at):
    x, y, z = at
    side = "_R" if x > 0 else "_L"
    if part in ("eye", "rim", "horn"):
        return [("head", 1.0)]
    if part == "lid":
        return [("lid" + side, 1.0)]
    if part == "fringe":
        return [("jaw", 1.0)]
    if part == "ear":
        k = float(kit.smooth(0.0, 0.07, abs(x) - EAR_BASE[0]))
        return [("ear" + side, k), ("head", 1 - k)]
    if part == "hoof":
        front = "f" if y > -0.15 else "h"
        return [(("pastern_" if z > 0.112 else "hoof_") + front + side, 1.0)]
    if part == "tail":
        z1, z2, z3 = TAIL[0][2], TAIL[1][2], TAIL[2][2]
        a = float(kit.smooth(z1 - 0.03, z1 + 0.05, z))
        b = float(kit.smooth(z2 - 0.04, z2 + 0.04, z))
        c = float(kit.smooth(z3 - 0.04, z3 + 0.04, z))
        return [("pelvis", 1 - a), ("tail1", a * (1 - b)), ("tail2", a * b * (1 - c)), ("tail3", a * b * c)]
    return None


def unwrap_boost(verts):
    """Head, horns and lower legs made bigger, so that they get more texels."""
    big = verts.copy()
    nose = kit.smooth(0.94, 1.04, verts[:, 1]) * kit.smooth(1.05, 1.15, verts[:, 2])
    centre = np.array((0, 1.18, 1.52))
    big += (verts - centre) * (nose * 0.8)[:, None]
    low = kit.smooth(0.65, 0.50, verts[:, 2]) * (np.abs(verts[:, 1]) > 0.35)
    big[:, :2] += (verts[:, :2] - np.stack([np.sign(verts[:, 0]) * 0.195, np.where(verts[:, 1] > 0, 0.50, -0.86)], 1)) * (low * 0.30)[:, None]
    return big


def dense_places(verts):
    keep = np.zeros(len(verts))
    keep = np.maximum(keep, kit.smooth(0.96, 1.10, verts[:, 1]) * kit.smooth(1.05, 1.2, verts[:, 2]) * 0.45)
    for c in (EYE, tuple(NOSTRIL), head(0.50, -0.09, 0.05)):
        d = np.linalg.norm(verts * np.where(verts[:, :1] < 0, (-1, 1, 1), (1, 1, 1)) - c, axis=1)
        keep = np.maximum(keep, kit.smooth(0.10, 0.04, d))
    keep = np.maximum(keep, kit.smooth(0.85, 0.5, verts[:, 2]) * 0.3)
    return keep


def sizes(v):
    measured = measure(v, v)
    belly = v[(np.abs(v[:, 0]) < 0.05) & (v[:, 1] > -0.35) & (v[:, 1] < 0.1)][:, 2].min()
    out = {k: round(float(n), 3) for k, n in measured.items()}
    out["belly_height"] = round(float(belly), 3)
    return out


def measure(v, no_tail):
    trunk = v[(v[:, 1] > 0.05) & (v[:, 1] < 0.50) & (np.abs(v[:, 0]) < 0.2)]
    nose = v[(v[:, 1] > 1.20) & (np.abs(v[:, 0]) < 0.12)]
    return {"shoulder_height": float(trunk[:, 2].max()), "body_length": float(no_tail[:, 1].max() - no_tail[:, 1].min()),
            "head_length": float(((nose - HEAD_TOP) @ AXIS).max())}


# ---- the far levels ------------------------------------------------------------------------------

# trunk as rings: (y, z low, z high, half width), back to front
TRUNK = [(-1.09, 1.04, 1.33, 0.10), (-0.93, 0.88, 1.40, 0.20), (-0.62, 0.80, 1.41, 0.25), (-0.24, 0.70, 1.41, 0.29),
         (0.14, 0.72, 1.43, 0.27), (0.48, 0.77, 1.42, 0.23), (0.66, 0.84, 1.36, 0.16), (0.76, 0.95, 1.24, 0.08)]
# neck and head as (centre y, z, half height, half width), along the animal
NECK = [(0.50, 1.20, 0.25, 0.17), (0.78, 1.37, 0.17, 0.12), (0.98, 1.54, 0.13, 0.10), (1.09, 1.56, 0.115, 0.10),
        (1.20, 1.45, 0.095, 0.075), (1.27, 1.375, 0.075, 0.060), (1.33, 1.315, 0.060, 0.060)]


def _leg(front, side, level, sides):
    j = FRONT if front else HIND
    top = (0.20, 0.48 if front else -0.74, 1.05 if front else 1.10)
    x = j["sole"][0]
    if level == "far":
        if front:
            path = [(top[1], top[2], 0.13), (0.475, 0.76, 0.105), (0.502, 0.47, 0.065), (0.502, 0.41, 0.055),
                    (0.502, 0.18, 0.062), (0.54, 0.09, 0.060), (0.57, 0.0, 0.080)]
        else:
            path = [(top[1], top[2], 0.16), (-0.66, 0.80, 0.13), (-0.93, 0.53, 0.075), (-0.91, 0.45, 0.058),
                    (-0.857, 0.18, 0.062), (-0.815, 0.09, 0.060), (-0.79, 0.0, 0.080)]
    else:
        path = [(top[1], top[2], 0.18), (0.50 if front else -0.91, 0.46 if front else 0.50, 0.08), (j["sole"][1], 0.0, 0.085)]
    rings = []
    for y, z, r in path:
        rings.append(np.array([(side * (x + r * np.cos(2 * np.pi * i / sides + 0.5)), y + r * np.sin(2 * np.pi * i / sides + 0.5), z)
                               for i in range(sides)]))
    return rings


def _horns(at, sides):
    """Both horns as one bent tube from tip to tip, through the points `at` of horn_path."""
    path = horn_path()
    chain = [(path[i], -1) for i in reversed(at)] + [(path[i], 1) for i in at]
    rings = []
    last = np.array([(np.array(p[0]) * (s, 1, 1)) for p, s in chain])
    u = np.array(AXIS)
    for j, ((p, a, b), side) in enumerate(chain):
        t = _unit(last[min(j + 1, len(last) - 1)] - last[max(j - 1, 0)])
        u = _unit(AXIS - t * (AXIS @ t))
        v = np.cross(t, u)
        angles = np.arange(sides) * 2 * math.pi / sides
        rings.append(last[j] + np.outer(np.cos(angles) * max(a * 0.8, 0.008), u) + np.outer(np.sin(angles) * max(b, 0.008), v))
    return rings


def _ear_far(side, n):
    base = np.array((EAR_BASE[0] * side, EAR_BASE[1], EAR_BASE[2]))
    tip = np.array((EAR_TIP[0] * side, EAR_TIP[1], EAR_TIP[2]))
    mid = (base + tip) / 2
    rings = []
    for c, high, deep in ((base, 0.035, 0.025), (mid, 0.072, 0.012), (tip, 0.012, 0.005)):
        rings.append(np.array([c + (0, np.sin(2 * np.pi * i / n) * deep, np.cos(2 * np.pi * i / n) * high) for i in range(n)]))
    return rings


def _tail_far(path, n):
    return [np.array([(r * np.cos(2 * np.pi * i / n), y + r * np.sin(2 * np.pi * i / n), z) for i in range(n)]) for y, z, r in path]


def far_pieces(level):
    if level == "vfar":
        return _farthest()
    pieces = [kit.loft([far.ring(y, (lo + hi) / 2, (hi - lo) / 2, w, 12) for y, lo, hi, w in TRUNK]),
              kit.loft([far.ring(y, z, u, w, 10, t) for (y, z, u, w), t in zip(NECK, (0.3, 0.6, 0.4, -0.5, -0.75, -0.80, -0.80))]),
              kit.loft(_horns((0, 2, 4, 6, 8, 10), 5))]
    for side in (-1, 1):
        for front in (True, False):
            pieces.append(kit.loft(_leg(front, side, "far", 6)))
        pieces.append(kit.loft(_ear_far(side, 4)))
    pieces.append(kit.loft(_tail_far(((-1.02, 1.29, 0.055), (-1.11, 1.37, 0.050), (-1.15, 1.45, 0.045), (-1.16, 1.54, 0.012)), 6)))
    return pieces


def _farthest():
    """Under 150 triangles: a five-sided trunk and neck, one tube for both horns, three-sided legs."""
    pieces = [kit.loft([far.ring(y, (lo + hi) / 2, (hi - lo) / 2, w, 5) for y, lo, hi, w in (TRUNK[1], TRUNK[3], TRUNK[5])])]
    pieces.append(kit.loft([far.ring(y, z, u, w, 4, t) for (y, z, u, w), t in
                            zip((NECK[0], NECK[3], NECK[6]), (0.3, -0.5, -0.80))]))
    pieces.append(far.triangle_caps(_horns((2, 6, 10), 3)))
    for side in (-1, 1):
        for front in (True, False):
            pieces.append(far.triangle_caps(_leg(front, side, "vfar", 3)))
    pieces.append(far.triangle_caps(_tail_far(((-1.02, 1.28, 0.06), (-1.16, 1.53, 0.05)), 3)))
    return pieces
