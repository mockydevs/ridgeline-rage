"""The Masai giraffe (Giraffa tippelskirchi), an adult cow: where its joints are, the masses on them,
and the pieces made on purpose. Metres; +Y forward, +Z up, +X its right."""
import math

import numpy as np

import far
import kit
import rig
import sculpt
from kit import Cone, Ell

NAME = "giraffe"
LABEL = "Masai giraffe"
SOURCES = ["sculpt.py", "giraffe.py", "giraffe_coat.py", "giraffe_motion.py"]
# the skin first; the coat knows them by number
PARTS = ["body", "ear", "eye", "hoof", "mane", "tail", "lid", "rim", "lash", "tuft", "lock", "wisp"]
BUDGETS = {"near": 40000, "mid": 9000, "far": 1000, "vfar": 180}
TARGETS = {"near": 39800, "mid": 8900}
MID_DROPS = ("lash", "wisp")
MID_WHOLE = {"tuft": 3, "lock": 3}  # hair locks are kept whole, one in three
SCULPT = True
BONES = (25, 40)
SEEDS = (11, 205, 977)
KEY_STEP = {"idle": 4, "graze": 4, "alert": 4, "walk": 3, "trot": 2}
JPEG_QUALITY = 88
RELAX = 14
SIDE = (-1.30, -0.02, 4.80)
MEASURES = {"shoulder_height": 2.85, "rump_height": 2.36, "height": 4.55, "trunk_length": 1.75, "head_length": 0.62}
VOXEL = 0.0065
BOUNDS = ((-0.55, -1.30, -0.02), (0.55, 2.08, 4.70))

_STEEP = math.radians(5.0)  # the neck and head are held this much steeper than they were first drawn


def up(y, z):
    """A place on the neck turned about its root; the turn comes in gently above the shoulders."""
    a = _STEEP * float(kit.smooth(2.40, 2.95, z))
    dy, dz = y - 0.40, z - 2.45
    return (0.40 + dy * math.cos(a) - dz * math.sin(a), 2.45 + dy * math.sin(a) + dz * math.cos(a))


def up3(x, y, z):
    return (x,) + up(y, z)


# ---- landmarks: (x, y, z); x is the right-hand side --------------------------------------------
FRONT = {"scap": (0.13, 0.20, 2.62), "shoulder": (0.215, 0.56, 2.11), "elbow": (0.195, 0.30, 1.73),
         "knee": (0.180, 0.365, 0.98), "fetlock": (0.170, 0.365, 0.245), "coronet": (0.170, 0.418, 0.105),
         "sole": (0.170, 0.440, 0.0)}
HIND = {"hip": (0.17, -0.70, 2.07), "stifle": (0.205, -0.49, 1.62), "hock": (0.170, -0.905, 0.98),
        "fetlock": (0.162, -0.850, 0.245), "coronet": (0.162, -0.797, 0.105), "sole": (0.162, -0.775, 0.0)}
LIMBS = {
    "F": {"joints": FRONT, "points": ("scap", "shoulder", "elbow", "knee", "fetlock", "coronet", "sole"),
          "bones": ("scap", "humerus", "forearm", "cannon_f", "pastern_f", "hoof_f"), "parent": "chest",
          "girdle": True, "swing_share": 0.55, "bend": -1.0, "least_fold": -0.04,
          "sway": (0.15, 0.35, 0.65, 0.9, 1.0, 1.0)},
    "H": {"joints": HIND, "points": ("hip", "stifle", "hock", "fetlock", "coronet", "sole"),
          "bones": ("femur", "tibia", "cannon_h", "pastern_h", "hoof_h"), "parent": "pelvis",
          "girdle": False, "swing_share": 0.0, "bend": 1.0, "least_fold": -0.30,
          "sway": (0.2, 0.55, 0.85, 1.0, 1.0)}}
FOOT = {"toe": 0.095, "heel": -0.070, "clear": 0.22}
SOLE_RADIUS = 0.11
PIVOT = (0, -0.22, 2.05)
PELVIS, SPINE, CHEST = (0, -0.42, 2.22), (0, -0.42, 2.22), (0, 0.02, 2.36)
NECK_BASE, NECK_MID, POLL = (0, 0.40, 2.48), up3(0, 0.90, 3.30), up3(0, 1.40, 4.11)
HEAD_TOP = np.array(up3(0.0, 1.455, 4.255))  # where the head's axis starts, between the ears
_DROP = math.radians(41)
AXIS = np.array((0.0, math.cos(_DROP), -math.sin(_DROP)))
FACE = np.array((0.0, -AXIS[2], AXIS[1]))  # square to the axis, out of the forehead
MUZZLE = HEAD_TOP + AXIS * 0.60
TAIL = [(0, -0.955, 2.12), (0, -1.065, 1.90), (0, -1.105, 1.63), (0, -1.105, 1.36)]


def head(s, d=0.0, x=0.0):
    """A place on the head: s metres down the axis, d toward the forehead, x to the side."""
    return tuple(HEAD_TOP + AXIS * s + FACE * d + np.array((x, 0, 0)))


JAW = head(0.13, -0.095)
EYE = head(0.175, -0.008, 0.098)
EYE_RADIUS = 0.031
NOSTRIL = np.array(head(0.565, -0.022, 0.033))  # right side
NOSTRIL_LONG = np.array((0.42, 0.66, -0.62)) / np.linalg.norm((0.42, 0.66, -0.62))
MOUTH = [head(0.625, -0.088, 0.0), head(0.585, -0.090, 0.034), head(0.50, -0.090, 0.049), head(0.425, -0.094, 0.052)]
EAR_BASE = head(0.035, -0.030, 0.085)
EAR_TIP = (EAR_BASE[0] + 0.215, EAR_BASE[1] - 0.070, EAR_BASE[2] + 0.030)
HORN_BASE = np.array(head(0.095, 0.010, 0.050))  # the ossicones: skin over bone, part of the skull
HORN_TIP = HORN_BASE + (0.016, -0.045, 0.165)
ROOTS = []  # where the mane grows, poll to withers as (y, z); filled by mane()
KEPT = ("ROOTS",)
VIEWS = {"scale": 2.7, "at": [0.0, 2.3, -0.30], "head": [0.0, 4.15, -1.70], "headside": [0.0, 4.15, -1.68],
         "head_scale": 1.2, "seam": [0.0, 2.3, -0.15], "legs": [0.0, 0.70, -0.05], "sheet": [0.0, 2.2, 0.0]}


def skeleton():
    bones = {"root": (None, (0, 0, 0), (0, 0.3, 0)),
             "spine": ("root", SPINE, CHEST), "chest": ("spine", CHEST, NECK_BASE),
             "pelvis": ("root", PELVIS, (0, -0.95, 2.15)),
             "neck1": ("chest", NECK_BASE, NECK_MID), "neck2": ("neck1", NECK_MID, POLL),
             "head": ("neck2", POLL, tuple(MUZZLE)), "jaw": ("head", JAW, head(0.56, -0.11))}
    for side, mark in ((-1, "_L"), (1, "_R")):
        centre = eye_centre(side)
        bones["lid" + mark] = ("head", tuple(centre), tuple(centre + AXIS * 0.035))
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
    # ---- trunk: short, deep and narrow, high at the withers and falling to the croup
    m += [Ell("spine", (0, -0.14, 2.14), (0.305, 0.50, 0.385), tilt=0.12, k=0.06),
          Ell("spine", (0, -0.20, 2.02), (0.275, 0.36, 0.285), k=0.10),
          Ell("chest", (0, 0.16, 2.21), (0.255, 0.40, 0.485), tilt=-0.12, k=0.10),  # the deep chest
          Cone("chest", (0, 0.50, 2.05), (0, 0.38, 1.875), 0.066, 0.078, 0.82, k=0.12),  # breastbone, a soft keel
          Cone("chest", (0, 0.38, 1.875), (0, -0.08, 1.815), 0.078, 0.085, 0.90, k=0.14),
          Ell("chest", (0, 0.455, 2.19), (0.172, 0.170, 0.280), k=0.13),  # breast
          Cone("chest", (0, 0.22, 2.69), (0, -0.04, 2.63), 0.135, 0.125, 0.75, k=0.11),  # withers
          Ell("chest", (0, 0.14, 2.70), (0.070, 0.20, 0.150), k=0.07),
          Ell("spine", (0, -0.26, 2.44), (0.135, 0.26, 0.120), tilt=0.45, k=0.11),
          Cone("spine", (0, 0.05, 2.62), (0, -0.62, 2.245), 0.110, 0.115, 1.35, k=0.11),  # back
          Ell("pelvis", (0, -0.66, 2.085), (0.265, 0.345, 0.260), tilt=0.50, k=0.09),  # croup
          Cone("pelvis", (0, -0.64, 2.275), (0, -0.93, 2.09), 0.085, 0.055, 1.35, k=0.07),  # root of the tail
          Ell("pelvis", (0.185, -0.50, 2.20), (0.065, 0.120, 0.080), tilt=0.4, k=0.09),  # point of hip
          Ell("pelvis", (0.125, -0.855, 1.965), (0.115, 0.165, 0.205), tilt=0.2, k=0.07),  # buttock
          Ell("pelvis", (0.170, -0.660, 1.855), (0.108, 0.225, 0.335), tilt=0.30, k=0.07),  # thigh
          Ell("femur", (0.180, -0.565, 1.730), (0.072, 0.120, 0.170), tilt=0.55, k=0.08),
          Cone("pelvis", (0.140, -0.25, 1.95), (0.180, -0.520, 1.700), 0.085, 0.070, 0.65, k=0.10),  # the flank's web  # stifle
          Cone("femur", (0.135, -0.875, 1.86), (0.158, -0.860, 1.42), 0.120, 0.066, 0.80, k=0.08),  # hamstrings
          Cone("tibia", (0.190, -0.555, 1.60), (0.172, -0.860, 1.10), 0.112, 0.055, 0.66, k=0.060),  # gaskin
          Cone("tibia", (0.165, -0.830, 1.48), (0.170, -0.935, 1.10), 0.090, 0.035, 0.45, k=0.050),
          Cone("tibia", (0.165, -0.90, 1.50), (0.170, -0.975, 1.08), 0.036, 0.024, 0.75, k=0.050),  # heel tendon
          # ---- hind leg: the hock with its point, a hard cannon and the tendon standing behind it
          Ell("cannon_h", (0.170, -0.908, 0.985), (0.050, 0.068, 0.130), tilt=0.10, k=0.045),
          Cone("cannon_h", (0.170, -0.985, 1.075), (0.170, -0.935, 0.955), 0.030, 0.035, 0.8, k=0.025),
          Cone("cannon_h", (0.168, -0.897, 0.93), (0.162, -0.850, 0.28), 0.048, 0.042, 0.84, k=0.030),
          Cone("cannon_h", (0.168, -0.952, 0.95), (0.162, -0.900, 0.29), 0.025, 0.024, 0.80, k=0.018),
          Ell("pastern_h", (0.162, -0.856, 0.245), (0.056, 0.072, 0.078), tilt=0.25, k=0.035),
          Cone("pastern_h", (0.162, -0.848, 0.230), (0.162, -0.800, 0.100), 0.049, 0.064, 0.98, k=0.022),
          # ---- shoulder and fore leg
          Ell("scap", (0.150, 0.355, 2.340), (0.105, 0.160, 0.405), tilt=0.52, k=0.11),
          Ell("humerus", (0.182, 0.490, 2.110), (0.092, 0.118, 0.165), tilt=0.45, k=0.10),  # point of shoulder
          Ell("humerus", (0.180, 0.335, 1.955), (0.095, 0.150, 0.215), tilt=-0.30, k=0.07),  # triceps
          Ell("humerus", (0.168, 0.265, 1.775), (0.052, 0.072, 0.100), k=0.045),  # point of elbow
          Cone("forearm", (0.195, 0.335, 1.77), (0.182, 0.368, 1.06), 0.108, 0.051, 0.82, k=0.045),
          Ell("forearm", (0.194, 0.358, 1.575), (0.068, 0.090, 0.210), k=0.035),
          Ell("cannon_f", (0.180, 0.374, 0.975), (0.064, 0.074, 0.135), k=0.040),  # the big knobbly knee
          Ell("cannon_f", (0.180, 0.412, 1.005), (0.044, 0.038, 0.058), k=0.020),
          Ell("cannon_f", (0.180, 0.317, 1.000), (0.028, 0.030, 0.048), k=0.022),  # the bone behind it
          Cone("cannon_f", (0.178, 0.372, 0.93), (0.170, 0.372, 0.28), 0.045, 0.041, 0.88, k=0.030),
          Cone("cannon_f", (0.178, 0.318, 0.92), (0.170, 0.320, 0.29), 0.023, 0.023, 0.80, k=0.016),
          Ell("pastern_f", (0.170, 0.362, 0.245), (0.056, 0.072, 0.078), tilt=0.25, k=0.035),
          Cone("pastern_f", (0.170, 0.370, 0.230), (0.170, 0.420, 0.100), 0.049, 0.064, 0.98, k=0.022),
          # ---- neck: long, deep where it leaves the shoulders, thinning to the head, flat at the sides
          Ell("chest", (0, 0.38, 2.46), (0.185, 0.225, 0.370), tilt=-0.55, k=0.14),  # root of the neck
          Cone("neck1", (0, 0.42, 2.48), up3(0, 0.91, 3.28), 0.276, 0.164, 0.64, k=0.11),
          Cone("neck2", up3(0, 0.90, 3.26), up3(0, 1.385, 4.09), 0.162, 0.108, 0.70, k=0.07),
          Cone("neck1", (0, 0.16, 2.73), up3(0, 0.73, 3.28), 0.088, 0.062, 0.72, k=0.10),  # the crest
          Cone("neck2", up3(0, 0.73, 3.28), up3(0, 1.375, 4.205), 0.060, 0.052, 0.8, k=0.07),
          Cone("neck1", (0, 0.54, 2.33), up3(0, 0.89, 3.04), 0.092, 0.058, 0.82, k=0.14),  # the throat
          Cone("neck2", up3(0, 0.89, 3.04), up3(0, 1.45, 4.03), 0.058, 0.055, 0.9, k=0.08),
          Cone("chest", (0, 0.53, 2.24), (0, 0.55, 2.62), 0.085, 0.040, 0.85, k=0.15),  # the curve from breast to neck
          Cone("neck1", (0.075, 0.56, 2.38), up3(0.048, 0.98, 3.32), 0.046, 0.030, 0.9, k=0.06)]  # muscle beside the throat
    # ---- head: long and narrowing to a soft, forward-reaching muzzle
    t = math.atan2(AXIS[2], AXIS[1])

    def on(s, d, x, r, tilt=0.0, k=0.02, sub=False, bone="head"):
        return Ell(bone, head(s, d, x), r, tilt=t + tilt, k=k, sub=sub)

    m += [Cone("head", head(0.055, -0.055), head(0.20, -0.055), 0.102, 0.098, 0.90, k=0.045),  # skull
          Cone("head", head(0.16, -0.038), head(0.50, -0.046), 0.074, 0.049, 0.90, k=0.035),  # long nasal line
          on(0.20, 0.024, 0.0, (0.042, 0.075, 0.034), k=0.035),  # the bump on the forehead
          on(0.165, -0.120, 0.035, (0.052, 0.098, 0.082), k=0.035),  # round of the jaw
          Cone("jaw", head(0.19, -0.118), head(0.49, -0.102), 0.058, 0.032, 0.78, k=0.030),
          on(0.515, -0.052, 0.0, (0.058, 0.088, 0.053), k=0.035),  # muzzle
          on(0.555, -0.030, 0.030, (0.031, 0.052, 0.030), tilt=0.10, k=0.018),  # around the nostril
          on(0.590, -0.063, 0.020, (0.037, 0.048, 0.028), tilt=-0.12, k=0.018),  # the long upper lip
          on(0.545, -0.108, 0.0, (0.032, 0.052, 0.017), k=0.012, bone="jaw"),  # lower lip
          on(0.500, -0.115, 0.0, (0.030, 0.042, 0.022), k=0.018, bone="jaw"),  # chin
          on(0.140, 0.020, 0.086, (0.030, 0.062, 0.022), tilt=-0.05, k=0.022),  # heavy brow
          on(0.180, -0.052, 0.080, (0.024, 0.058, 0.018), tilt=0.08, k=0.022),  # under the eye
          Cone("head", head(0.21, -0.062, 0.078), head(0.38, -0.050, 0.050), 0.018, 0.009, k=0.022),  # cheek ridge
          Cone("head", tuple(HORN_BASE - (0, 0, 0.02)), tuple(HORN_TIP), 0.040, 0.024, k=0.028),  # ossicone
          Ell("head", tuple(HORN_TIP), (0.029, 0.029, 0.026), k=0.012),
          Cone("head", head(0.045, -0.030, 0.048), tuple(np.array(EAR_BASE) + (0.018, -0.006, 0.0)), 0.038, 0.028, k=0.040),
          on(0.090, -0.004, 0.108, (0.018, 0.034, 0.022), k=0.030, sub=True),  # hollow behind the eye
          on(0.350, -0.075, 0.075, (0.016, 0.110, 0.022), k=0.030, sub=True),  # under the cheek ridge
          on(0.400, -0.000, 0.058, (0.014, 0.090, 0.018), k=0.028, sub=True),  # beside the nose bones
          Ell("head", (EYE[0] + 0.016, EYE[1], EYE[2]), (0.030, 0.043, 0.0285), tilt=t, k=0.010, sub=True),
          Ell("head", tuple(NOSTRIL + (0.010, 0.0, 0.004)), (0.0105, 0.036, 0.0105), tilt=t - 0.15, k=0.008, sub=True),
          Cone("jaw", head(0.645, -0.090, 0.0), head(0.585, -0.090, 0.036), 0.0075, 0.0075, k=0.004, sub=True),
          Cone("jaw", head(0.585, -0.090, 0.036), head(0.43, -0.094, 0.055), 0.0075, 0.0060, k=0.004, sub=True)]
    return m


# ---- what shows through the skin: (y, z) in the side view, how wide, how deep (metres) ------------
LINES = [
    ([(0.12, 2.74), (0.34, 2.45), (0.52, 2.24)], 0.085, -0.0075),  # before the shoulder blade
    ([(0.02, 2.62), (0.10, 2.30), (0.14, 2.02), (0.22, 1.82)], 0.100, -0.0100),  # behind the shoulder
    ([(0.14, 2.56), (0.28, 2.38), (0.45, 2.18)], 0.050, 0.0032),  # the blade's spine
    ([(0.43, 2.01), (0.30, 1.92), (0.23, 1.80)], 0.055, -0.0065),  # over the triceps
    ([(0.34, 1.62), (0.36, 1.38), (0.365, 1.12)], 0.028, -0.0045),  # down the forearm
    ([(0.33, 0.90), (0.34, 0.60), (0.34, 0.36)], 0.015, -0.0045),  # between cannon and tendon, fore
    ([(-0.885, 0.90), (-0.87, 0.60), (-0.868, 0.36)], 0.015, -0.0045),  # and hind
    ([(-0.925, 1.44), (-0.938, 1.26), (-0.945, 1.10)], 0.030, -0.0100),  # the hollow before the heel tendon
    ([(-0.90, 2.02), (-0.80, 1.80), (-0.76, 1.55)], 0.075, -0.0080),  # between the thigh muscles
    ([(-0.55, 2.16), (-0.44, 1.98), (-0.38, 1.80)], 0.085, -0.0085),  # the fold of the flank
    ([(0.62, 2.18), (0.82, 2.80), (1.09, 3.42), (1.42, 4.00)], 0.048, -0.0120),  # the groove along the neck
    ([(0.36, 2.62), (0.68, 3.08), (1.02, 3.62), (1.34, 4.10)], 0.075, -0.0080),  # between the neck's muscles
    ([(-0.22, 1.82), (0.02, 1.76), (0.20, 1.78)], 0.016, 0.0028),
    ([(0.68, 2.20), (0.93, 2.85), (1.20, 3.50), (1.44, 3.98)], 0.050, 0.0075),
    ([(0.30, 2.60), (0.52, 2.86), (0.62, 2.95)], 0.110, 0.0080),  # the vertebrae, swelling the neck in turn
    ([(0.62, 3.00), (0.75, 3.19), (0.84, 3.30)], 0.090, 0.0065),
    ([(0.88, 3.40), (0.98, 3.56), (1.06, 3.68)], 0.075, 0.0055),
    ([(1.11, 3.76), (1.18, 3.88), (1.25, 3.98)], 0.062, 0.0045),
    ([(0.52, 2.20), (0.55, 2.45), (0.50, 2.70)], 0.070, -0.0070)]  # where the neck leaves the shoulder  # the vein along the belly
FACE_LINES = [  # (metres down the face, toward the forehead)
    ([(0.24, -0.075), (0.31, -0.050), (0.40, -0.020)], 0.010, 0.0022),  # the vein over the cheek
    ([(0.235, -0.008), (0.210, -0.052), (0.170, -0.062)], 0.008, -0.0022),  # folds under the eye
    ([(0.110, 0.035), (0.165, 0.044), (0.225, 0.024)], 0.008, -0.0022),  # and over it
    ([(0.470, -0.090), (0.490, -0.060), (0.505, -0.025)], 0.010, -0.0016),  # behind the lips
    ([(0.20, -0.165), (0.24, -0.11), (0.23, -0.06)], 0.014, -0.0020)]


def _turned(drawn):
    return [([up(y, z) if y > 0.3 and z > 2.4 else (y, z) for y, z in points], wide, deep) for points, wide, deep in drawn]


def relief(p):
    """(metres) How far the skin at points of the body is pushed out."""
    q = np.stack([np.abs(p[:, 0]), p[:, 1], p[:, 2]], 1)
    side = sculpt.crooked(q, 0.028, 411)
    out = sculpt.lines(side, _turned(LINES))
    slant = side[:, 0] + 0.30 * (side[:, 1] - 2.15)
    ribs = kit.smooth(-0.36, -0.20, slant) * kit.smooth(0.14, 0.02, slant) * kit.smooth(1.84, 2.00, side[:, 1]) * kit.smooth(2.40, 2.22, side[:, 1])
    out += np.sin(slant * 2 * np.pi / 0.085) * 0.0009 * ribs * (0.5 + 0.5 * kit.noise(q * 5.0, 413))
    out *= kit.smooth(0.035, 0.080, q[:, 0])
    out += kit.noise(q * 6.0, 415) * 0.0030 + kit.noise(q * 16.0, 416) * 0.0010
    rel = p - HEAD_TOP
    s, d = rel @ AXIS, rel @ FACE
    on_head = kit.smooth(0.0, 0.08, s) * kit.smooth(1.34, 1.44, p[:, 1]) * kit.smooth(3.6, 3.75, p[:, 2])
    face = sculpt.lines(np.stack([s, d], 1), FACE_LINES) * kit.smooth(0.022, 0.040, q[:, 0])
    face += kit.noise(q * 34.0, 417) * 0.0006
    face += kit.noise(q * np.array((60.0, 110.0, 110.0)), 418) * 0.0006 * kit.smooth(0.48, 0.55, s)
    out = out * (1 - on_head) + face * on_head
    return out * kit.smooth(0.10, 0.22, q[:, 2])


def refine(v, faces):
    return sculpt.push(v, faces, relief)


# ---- pieces made on purpose ---------------------------------------------------------------------

def _unit(v):
    v = np.array(v, float)
    return v / np.linalg.norm(v)


def ear(side, rows, n):
    """A tube at the root that opens into a long narrow leaf, held out to the side, its hollow forward."""
    base = np.array((EAR_BASE[0] * side, EAR_BASE[1], EAR_BASE[2]))
    tip = np.array((EAR_TIP[0] * side, EAR_TIP[1], EAR_TIP[2]))
    up = _unit(tip - base)
    front = _unit(np.array((0.0, 1.0, 0.25)))
    front = _unit(front - up * (front @ up))
    across = np.cross(up, front)
    if across[2] < 0:
        across = -across
    length = np.linalg.norm(tip - base)
    rings = []
    for j in range(rows + 1):
        t = j / rows
        s = -0.18 + 1.18 * t  # the start is buried in the head
        wide = np.interp(s, [-0.18, 0.0, 0.15, 0.35, 0.55, 0.75, 0.9, 1.0], [0.024, 0.028, 0.036, 0.052, 0.051, 0.037, 0.019, 0.003])
        deep = np.interp(s, [-0.18, 0.0, 0.3, 0.7, 1.0], [0.025, 0.024, 0.021, 0.012, 0.002])
        cup = float(kit.smooth(0.04, 0.30, s))
        c = base + up * length * s + np.array((0, 0, 0.012 * math.sin(math.pi * max(0.0, s))))
        pts = []
        for i in range(n):
            a = 2 * math.pi * i / n
            x, y = math.cos(a), math.sin(a)
            forward = y * deep if y <= 0 else deep * y * (1.0 - cup * 1.5 * max(0.0, 1 - x * x) ** 0.7)
            pts.append(c + across * x * wide + front * forward)
        rings.append(np.array(pts))
    return kit.loft(rings)


def eye_centre(side):
    return np.array(((EYE[0] - 0.006) * side, EYE[1], EYE[2]))


def lid_frame(side):
    """Along the eye's slit, up the face, and out of the eye."""
    along = _unit(AXIS * 0.85 + FACE * 0.25)
    out = np.array((float(side), 0.0, 0.0))
    up = np.array((0.0, 0.0, 1.0))
    up = _unit(up - along * (up @ along))
    return along, up, out


def lid_turn(side, shut):
    """The upper lid's turn from open (0) to shut (1), about the slit."""
    along, up, out = lid_frame(side)
    a = 1.25 * shut * (1.0 if np.cross(along, up) @ out > 0 else -1.0)
    k = np.array(((0, -along[2], along[1]), (along[2], 0, -along[0]), (-along[1], along[0], 0)))
    return np.eye(3) + math.sin(a) * k + (1 - math.cos(a)) * (k @ k)


def upper_lid(side, steps, n):
    """A heavy flap of skin lying over the top of the eyeball; rolled forward, it shuts the eye."""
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
            e = -0.80 + (0.66 + 0.80) * share
            radius = EYE_RADIUS + (0.0015 + (0.0075 * sweep * (0.45 + 0.55 * share) if i < half else 0.0))
            way = along * math.cos(phi) + (up * math.cos(e) + out * math.sin(e)) * sweep
            ring.append(centre + way * radius)
        rings.append(np.array(ring))
    return kit.loft(rings)


def lid(side, upper, steps, n):
    """A rim of dark skin from corner to corner under the eyeball."""
    along, up, out = lid_frame(side)
    lift = up if upper else -up
    elevation = 0.72 if upper else 0.90
    middle = _unit(lift * math.cos(elevation) + out * math.sin(elevation))
    thick = 0.0075 if upper else 0.0062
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


def _lock(points, radius, sides=3):
    """A pointed wisp of hair: a thin closed solid along a few points."""
    points = np.array(points, float)
    rings = []
    for j, c in enumerate(points):
        t = j / (len(points) - 1)
        ahead = points[min(j + 1, len(points) - 1)] - points[max(j - 1, 0)]
        ahead = _unit(ahead)
        u = _unit(np.cross(ahead, (1.0, 0.0, 0.0)) if abs(ahead[0]) < 0.9 else np.cross(ahead, (0.0, 1.0, 0.0)))
        v = np.cross(ahead, u)
        r = radius * (1.0 - 0.9 * t ** 1.5)
        rings.append(np.array([c + (u * math.cos(2 * math.pi * i / sides) + v * math.sin(2 * math.pi * i / sides)) * r
                               for i in range(sides)]))
    return kit.loft(rings)


def lashes(side, count):
    """Long lashes from the upper lid's edge, out and then curling down."""
    along, up, out = lid_frame(side)
    centre = eye_centre(side)
    rng = np.random.default_rng(31)
    made = []
    for i in range(count):
        phi = math.pi * (0.14 + 0.72 * i / (count - 1))
        e = 0.66 + 0.04
        way = _unit(along * math.cos(phi) + (up * math.cos(e) + out * math.sin(e)) * math.sin(phi))
        root = centre + way * (EYE_RADIUS + 0.006)
        long = 0.036 * (0.7 + 0.3 * math.sin(phi)) * rng.uniform(0.85, 1.12)
        lean = _unit(out * 0.75 + up * 0.55 - along * 0.30 * math.cos(phi))
        tip = root + lean * long + np.array((0, 0, -0.010))
        made.append(_lock([root, root + lean * long * 0.55, tip], 0.0022))
    return made


def horn_tuft(side):
    """Short black hair standing round the ossicone's blunt top."""
    base = np.array((HORN_BASE[0] * side, HORN_BASE[1], HORN_BASE[2]))
    tip = np.array((HORN_TIP[0] * side, HORN_TIP[1], HORN_TIP[2]))
    axis = _unit(tip - base)
    u = _unit(np.cross(axis, (1.0, 0.0, 0.0)))
    v = np.cross(axis, u)
    rng = np.random.default_rng(41 + side)
    made = []
    for ring, count, tilt in ((1.0, 20, 1.70), (0.82, 17, 1.15), (0.55, 13, 0.65), (0.22, 8, 0.20)):
        for i in range(count):
            a = 2 * math.pi * (i + ring) / count
            way = _unit(u * math.cos(a) + v * math.sin(a))
            root = tip + way * 0.022 * ring + axis * (0.025 - 0.012 * ring)
            lean = _unit(axis * math.cos(tilt) + way * math.sin(tilt))
            long = rng.uniform(0.013, 0.018)
            drop = np.array((0, 0, -0.008 * ring))
            made.append(_lock([root - lean * 0.008, root + lean * long + drop], 0.0085))
    return made


def hoof(front, side, inner, n):
    """One of a foot's two toes: hard, steep in front, flat underneath."""
    sole = (FRONT if front else HIND)["sole"]
    x = sole[0] * side
    y = sole[1]
    way = -side if inner else side  # which side of the cleft
    rings = []
    for z, rx, ry, dy, gap in ((0.0, 0.040, 0.082, 0.014, 0.043), (0.010, 0.044, 0.088, 0.014, 0.045),
                               (0.060, 0.040, 0.074, -0.004, 0.040), (0.105, 0.034, 0.060, -0.020, 0.032),
                               (0.128, 0.026, 0.046, -0.028, 0.025)):
        points = kit.ring((x + way * gap, y + dy, z), (1, 0, 0), (0, 1, 0), rx, ry, n, math.pi / n)
        # the toes draw together at their points, and their inner faces are flat against the cleft
        middle = x + way * 0.004
        points[:, 0] = np.where((points[:, 0] - middle) * way < 0, middle, points[:, 0])
        ahead = np.clip((points[:, 1] - y - dy) / ry, 0, 1)
        points[:, 0] -= (points[:, 0] - middle) * 0.45 * ahead ** 2
        rings.append(points)
    return kit.loft(rings)


def crest():
    """The line along the top of the neck the mane stands on, poll to withers."""
    return [up(y, z) for y, z in ((1.385, 4.300), (1.300, 4.210), (1.130, 3.960), (0.940, 3.680), (0.740, 3.420),
                                  (0.540, 3.180), (0.360, 2.990), (0.200, 2.860), (0.060, 2.820))]


def _along_crest(line, along, s):
    """A place on the crest and the way up from it."""
    y, z = np.interp(s, along, line[:, 0]), np.interp(s, along, line[:, 1])
    ahead = np.interp(s + 0.12, along, line[:, 0]) - np.interp(s - 0.12, along, line[:, 0])
    rise = np.interp(s + 0.12, along, line[:, 1]) - np.interp(s - 0.12, along, line[:, 1])
    out = _unit((0, rise, -ahead))
    if out[2] < 0:
        out = -out
    return y, z, out, _unit((0, ahead, rise))


def _mane_tall(t):
    return float(np.interp(t, [0, 0.05, 0.14, 0.45, 0.75, 0.90, 1.0], [0.004, 0.036, 0.074, 0.082, 0.068, 0.040, 0.004]))


def mane(segments, top_at):
    """The thick root of the brush. top_at(y, z, out): the skin under a guide place."""
    line = np.array(crest())
    along = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))])
    rng = np.random.default_rng(17)
    roots, rings = [], []
    for i in range(segments + 1):
        t = i / segments
        s = t * along[-1]
        y, z, out, _ = _along_crest(line, along, s)
        y, z = top_at(y, z, out)
        roots.append((y, z))
        tall = _mane_tall(t) * 0.93
        tall *= 1.0 + 0.30 * (rng.random() - 0.5) + 0.20 * float(kit.noise(np.array([[s * 17.0, 0.5, 0.5]]), 19)[0])
        wide = np.interp(t, [0, 0.1, 0.8, 1.0], [0.011, 0.018, 0.016, 0.005])
        p = np.array((0.0, y, z))
        rings.append(np.array([p + (wide * 1.35, 0, 0) - out * 0.024, p + (wide * 0.66, 0, 0) + out * tall * 0.55,
                               p + (wide * 0.28, 0, 0) + out * tall, p - (wide * 0.28, 0, 0) + out * tall,
                               p + (-wide * 0.66, 0, 0) + out * tall * 0.55, p + (-wide * 1.35, 0, 0) - out * 0.024]))
    if segments > 20:
        ROOTS[:] = roots
    return kit.loft(rings)


def mane_wisps(count, top_at):
    """The hair ends that stand out of the brush, so that its top is never a smooth edge."""
    line = np.array(crest())
    along = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))])
    rng = np.random.default_rng(23)
    made = []
    for i in range(count):
        t = (i + rng.uniform(0.2, 0.8)) / count
        y, z, out, ahead = _along_crest(line, along, t * along[-1])
        y, z = top_at(y, z, out)
        side = rng.uniform(-1, 1) * 0.004
        root = np.array((side, y, z)) + out * _mane_tall(t) * 0.66
        long = _mane_tall(t) * rng.uniform(0.24, 0.62)
        lean = _unit(out + ahead * rng.uniform(-0.45, 0.20) + np.array((side * 30.0, 0, 0)))
        made.append(_lock([root, root + lean * long], 0.0068))
    return made


def tail(rows, n):
    """The thin tail, to where the long hair takes it over."""
    line = np.array(TAIL)
    line = np.concatenate([[line[0] + (0, 0.09, 0.0)], line, [line[-1] + (0, 0.0, -0.11)]])
    along = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))])
    rings = []
    for j in range(rows + 1):
        t = j / rows
        s = t * along[-1]
        c = np.array([np.interp(s, along, line[:, k]) for k in range(3)])
        r = np.interp(t, [0, 0.12, 0.35, 0.6, 0.85, 0.94, 1.0], [0.062, 0.050, 0.031, 0.023, 0.022, 0.028, 0.012])
        a = np.arange(n) * 2 * math.pi / n
        rings.append(c + np.stack([np.cos(a) * r, np.sin(a) * r * 0.9, np.zeros(n)], 1))
    return kit.loft(rings)


def tail_hair(count=54):
    """The long black tuft: many locks hanging from the end of the tail down to 0.95 m."""
    rng = np.random.default_rng(9)
    made = []
    end = np.array(TAIL[-1], float)
    for i in range(count):
        start = end + (0.0, 0.0, rng.uniform(-0.06, 0.20) if i > 5 else -0.05)
        a = 2.399963 * i
        spread = math.sqrt((i + 0.5) / count)
        way = np.array((math.cos(a), math.sin(a), 0.0))
        long = rng.uniform(0.27, 0.44) if i > 5 else 0.40 - 0.012 * i
        bottom = max(0.95 + rng.uniform(0.0, 0.10) * (i % 4), start[2] - long)
        out = way * (0.028 + 0.050 * spread)
        mid = start + out * 0.85 + (0, -0.006, (bottom - start[2]) * 0.40)
        low = start + out * 0.95 + (rng.uniform(-0.015, 0.015), rng.uniform(-0.02, 0.01), (bottom - start[2]) * 0.72)
        tip = np.array((start[0] + out[0] * 0.55, start[1] + out[1] * 0.55 - 0.01, bottom))
        made.append(_lock([start + way * 0.012, mid, low, tip], rng.uniform(0.012, 0.018)))
    return made


def parts(mid, top):
    """[(name, verts, faces)] of the made pieces. top(y, z, out): the skin along the neck's midline."""
    out = []
    for side in (-1, 1):
        out.append(("ear",) + ear(side, 4 if mid else 12, 8 if mid else 16))
        out.append(("eye",) + eye(side, 6 if mid else 14))
        out.append(("lid",) + upper_lid(side, 4 if mid else 10, 6 if mid else 10))
        out.append(("rim",) + lid(side, False, 4 if mid else 10, 4 if mid else 6))
        for piece in lashes(side, 13):
            out.append(("lash",) + piece)
        for piece in horn_tuft(side):
            out.append(("tuft",) + piece)
        for front in (True, False):
            for inner in (True, False):
                out.append(("hoof",) + hoof(front, side, inner, 6 if mid else 14))
    out.append(("mane",) + mane(14 if mid else 96, top))
    for piece in mane_wisps(260, top):
        out.append(("wisp",) + piece)
    out.append(("tail",) + tail(8 if mid else 26, 6 if mid else 10))
    for piece in tail_hair():
        out.append(("lock",) + piece)
    return out


def eye(side, n):
    return kit.sphere(eye_centre(side), EYE_RADIUS, n, max(4, n * 2 // 3))


def weigh(part, at):
    """[(bone, share)] for a vertex of a made piece, or None to move as the skin under it does."""
    x, y, z = at
    side = "_R" if x > 0 else "_L"
    if part in ("eye", "rim", "tuft"):
        return [("head", 1.0)]
    if part in ("lid", "lash"):
        return [("lid" + side, 1.0)]
    if part == "ear":
        k = float(kit.smooth(EAR_BASE[0], EAR_BASE[0] + 0.07, abs(x)))
        return [("ear" + side, k), ("head", 1 - k)]
    if part == "hoof":
        return [(("hoof_f" if y > 0 else "hoof_h") + side, 1.0)]
    if part in ("tail", "lock"):
        z1, z2, z3 = TAIL[0][2], TAIL[1][2], TAIL[2][2]
        a = float(kit.smooth(z1 + 0.04, z1 - 0.14, z))
        b = float(kit.smooth(z2 + 0.14, z2 - 0.14, z))
        c = float(kit.smooth(z3 + 0.18, z3 - 0.18, z))
        return [("pelvis", 1 - a), ("tail1", a * (1 - b)), ("tail2", a * b * (1 - c)), ("tail3", a * b * c)]
    return None


def unwrap_boost(verts):
    """The skin as it is unwrapped: head and lower legs made bigger, so that they get more texels."""
    big = verts.copy()
    nose = kit.smooth(1.34, 1.46, verts[:, 1]) * kit.smooth(3.7, 3.85, verts[:, 2])
    centre = np.array(head(0.27, -0.04))
    big += (verts - centre) * (nose * 0.9)[:, None]
    low = kit.smooth(1.30, 0.95, verts[:, 2]) * (np.abs(verts[:, 1]) > 0.2)
    mid = np.stack([np.sign(verts[:, 0]) * 0.17, np.where(verts[:, 1] > 0, 0.37, -0.87)], 1)
    big[:, :2] += (verts[:, :2] - mid) * (low * 0.35)[:, None]
    return big


def dense_places(verts):
    """1 about the head, the lower legs and the joints, where small shapes and bending need triangles."""
    keep = np.zeros(len(verts))
    keep = np.maximum(keep, kit.smooth(1.32, 1.46, verts[:, 1]) * kit.smooth(3.75, 3.9, verts[:, 2]) * 0.85)
    mirrored = verts * np.where(verts[:, :1] < 0, (-1, 1, 1), (1, 1, 1))
    for c, r in ((EYE, 0.11), (tuple(NOSTRIL), 0.10), (tuple(HORN_TIP), 0.12), (head(0.59, -0.08, 0.02), 0.09)):
        d = np.linalg.norm(mirrored - c, axis=1)
        keep = np.maximum(keep, kit.smooth(r, r * 0.45, d))
    keep = np.maximum(keep, kit.smooth(1.25, 0.95, verts[:, 2]) * 0.35)
    return keep


def measure(v, no_tail):
    """What the checks hold against MEASURES. v: the whole near mesh; no_tail: it without the tail."""
    off = np.abs(v[:, 0]) > 0.026  # the mane is not the withers
    withers = v[off & (v[:, 1] > -0.05) & (v[:, 1] < 0.16)]
    rump = v[off & (v[:, 1] > -0.72) & (v[:, 1] < -0.56)]
    trunk = no_tail[(no_tail[:, 2] > 1.85) & (no_tail[:, 2] < 2.20)]
    face = v[(v[:, 1] > 1.6) & (v[:, 2] > 3.5)]
    return {"shoulder_height": float(withers[:, 2].max()), "rump_height": float(rump[:, 2].max()),
            "height": float(v[:, 2].max()), "trunk_length": float(trunk[:, 1].max() - trunk[:, 1].min()),
            "head_length": float(((face - HEAD_TOP) @ AXIS).max())}


def sizes(v):
    """What the json says of the standing skin; body_length is nose to buttock, as the game uses it."""
    belly = v[(np.abs(v[:, 0]) < 0.05) & (v[:, 1] > -0.35) & (v[:, 1] < 0.25) & (v[:, 2] > 1.2)]
    withers = v[(np.abs(v[:, 0]) > 0.026) & (v[:, 1] > -0.05) & (v[:, 1] < 0.16)]
    return {"shoulder_height": round(float(withers[:, 2].max()), 3),
            "body_length": round(float(v[:, 1].max() - v[:, 1].min()), 3),
            "height": round(float(v[:, 2].max()), 3),
            "head_length": round(float(((v - HEAD_TOP) @ AXIS)[(v[:, 1] > 1.6) & (v[:, 2] > 3.5)].max()), 3),
            "belly_height": round(float(belly[:, 2].min()), 3)}


# ---- the far levels ------------------------------------------------------------------------------

# trunk as rings: (y, z low, z high, half width), back to front
TRUNK = [(-1.01, 1.88, 2.10, 0.08), (-0.82, 1.68, 2.27, 0.24), (-0.55, 1.78, 2.38, 0.29), (-0.25, 1.75, 2.52, 0.31),
         (0.05, 1.72, 2.80, 0.30), (0.40, 1.80, 2.72, 0.24), (0.68, 2.00, 2.35, 0.09)]
# neck and head as (centre y, z, half depth, half width, tilt)
NECK = [up(y, z) + (u, w, t) for y, z, u, w, t in (
    (0.36, 2.46, 0.31, 0.15, 0.55), (0.66, 2.92, 0.22, 0.13, 0.55), (0.98, 3.45, 0.155, 0.10, 0.55),
    (1.36, 4.08, 0.12, 0.075, 0.50), (1.54, 4.19, 0.125, 0.10, -0.60), (1.70, 4.06, 0.095, 0.070, -0.70),
    (1.90, 3.89, 0.055, 0.045, -0.70))]


def _leg(front, side, level, sides):
    j = FRONT if front else HIND
    x = j["sole"][0]
    if level == "far":
        if front:
            path = [(0.40, 2.10, 0.13), (0.32, 1.72, 0.11), (0.37, 1.10, 0.052), (0.37, 0.95, 0.066),
                    (0.36, 0.80, 0.044), (0.36, 0.30, 0.042), (0.37, 0.22, 0.062), (0.43, 0.09, 0.062), (0.45, 0.0, 0.090)]
        else:
            path = [(-0.66, 2.00, 0.19), (-0.65, 1.62, 0.15), (-0.91, 1.05, 0.062), (-0.92, 0.92, 0.050),
                    (-0.86, 0.30, 0.043), (-0.86, 0.22, 0.062), (-0.80, 0.09, 0.062), (-0.775, 0.0, 0.090)]
    else:
        path = [(0.36 if front else -0.66, 2.05, 0.15), (0.37 if front else -0.91, 1.02, 0.065),
                (0.44 if front else -0.775, 0.0, 0.085)]
    return [np.array([(side * (x + r * np.cos(2 * np.pi * i / sides + 0.5)), y + r * np.sin(2 * np.pi * i / sides + 0.5), z)
                      for i in range(sides)]) for y, z, r in path]


def _ear_far(side, n):
    base = np.array((EAR_BASE[0] * side - 0.02 * side, EAR_BASE[1], EAR_BASE[2]))
    tip = np.array((EAR_TIP[0] * side, EAR_TIP[1], EAR_TIP[2]))
    return [np.array([base + (0, np.cos(2 * np.pi * i / n) * 0.03, np.sin(2 * np.pi * i / n) * 0.045) for i in range(n)]),
            np.array([tip + (0, np.cos(2 * np.pi * i / n) * 0.006, np.sin(2 * np.pi * i / n) * 0.012) for i in range(n)])]


def _horn_far(side, n):
    out = []
    for at, r in ((HORN_BASE, 0.042), (HORN_TIP + (0, 0, 0.03), 0.030)):
        out.append(np.array([(at[0] * side + r * np.cos(2 * np.pi * i / n), at[1] + r * np.sin(2 * np.pi * i / n), at[2])
                             for i in range(n)]))
    return out


def _tail_far(path, n):
    return [np.array([(r * np.cos(2 * np.pi * i / n), y + r * np.sin(2 * np.pi * i / n), z) for i in range(n)]) for y, z, r in path]


def far_pieces(level):
    if level == "vfar":
        return _farthest()
    pieces = [kit.loft([far.ring(y, (lo + hi) / 2, (hi - lo) / 2, w, 12) for y, lo, hi, w in TRUNK]),
              kit.loft([far.ring(y, z, u, w, 10, t) for y, z, u, w, t in NECK])]
    for side in (-1, 1):
        for front in (True, False):
            pieces.append(kit.loft(_leg(front, side, "far", 6)))
        pieces.append(kit.loft(_ear_far(side, 4)))
        pieces.append(kit.loft(_horn_far(side, 4)))
    pieces.append(kit.loft(_tail_far(((-0.96, 2.12, 0.050), (-1.10, 1.65, 0.026), (-1.10, 1.38, 0.035),
                                      (-1.11, 1.20, 0.072), (-1.11, 0.96, 0.020)), 6)))
    hairs = [up(y, z) + (h,) for y, z, h in ((1.33, 4.24, 0.05), (1.00, 3.77, 0.08), (0.62, 3.28, 0.08), (0.22, 2.86, 0.03))]
    pieces.append(kit.loft([np.array([(0.014, y, z - 0.04), (0.005, y - h * 0.8, z + h * 0.6),
                                      (-0.005, y - h * 0.8, z + h * 0.6), (-0.014, y, z - 0.04)]) for y, z, h in hairs]))
    return pieces


def _farthest():
    """Under 180 triangles."""
    pieces = [kit.loft([far.ring(y, (lo + hi) / 2, (hi - lo) / 2, w, 5) for y, lo, hi, w in
                        (TRUNK[0], TRUNK[1], TRUNK[4], TRUNK[6])])]
    pieces.append(kit.loft([far.ring(y, z, u, w, 4, t) for y, z, u, w, t in (NECK[0], NECK[2], NECK[3], NECK[4], NECK[6])]))
    for side in (-1, 1):
        for front in (True, False):
            pieces.append(far.triangle_caps(_leg(front, side, "vfar", 3)))
        base = np.array((EAR_BASE[0] * side, EAR_BASE[1], EAR_BASE[2]))
        points = np.array([base + (0.0, 0.0, 0.04), base + (0.0, 0.025, -0.03), base + (0.0, -0.025, -0.03),
                           (EAR_TIP[0] * side, EAR_TIP[1], EAR_TIP[2])])
        faces = np.array([(0, 2, 1), (0, 1, 3), (1, 2, 3), (2, 0, 3)])
        tri = points[faces] - points.mean(0)
        if np.einsum("ij,ij->i", tri[:, 0], np.cross(tri[:, 1], tri[:, 2])).sum() < 0:
            faces = faces[:, ::-1]
        pieces.append((points, faces))
    pieces.append(far.triangle_caps(_tail_far(((-0.96, 2.10, 0.05), (-1.11, 1.30, 0.06), (-1.11, 0.96, 0.02)), 3)))
    return pieces
