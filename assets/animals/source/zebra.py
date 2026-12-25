"""The plains zebra (Equus quagga): where its joints are, the masses on them, and the pieces made on
purpose. Another animal is another file like this one. Metres; +Y forward, +Z up, +X its right."""
import math

import numpy as np

import far
import kit
import rig
import sculpt
from kit import Cone, Ell

NAME = "zebra"  # the file's name, and the start of every file built from it
LABEL = "plains zebra"
SOURCES = ["sculpt.py", "zebra.py", "zebra_coat.py", "zebra_motion.py"]
PARTS = ["body", "ear", "eye", "hoof", "mane", "tail", "lid", "rim"]  # the skin first; the coat knows them by number
# triangles each level may have, and what the near and middle ones aim for
BUDGETS = {"near": 36000, "mid": 9000, "far": 900, "vfar": 150}
TARGETS = {"near": 35900, "mid": 8900}
SCULPT = True  # the shape the triangles are too coarse for goes into the normal map
BONES = (25, 40)
SEEDS = (11, 205, 977)  # one coat each
# 60 keys a second for the slow clips keeps the files under 6 MB; the trot and gallop need all 120
KEY_STEP = {"idle": 2, "graze": 2, "alert": 2, "walk": 2}
RELAX = 16  # rounds of smoothing over the skin
SIDE = (-0.98, -0.02, 1.90)  # the side view in the texture: its back end, its foot, the metres it is tall
# What a real plains zebra measures; the checks hold the model to these.
MEASURES = {"shoulder_height": 1.30, "body_length": 2.25, "head_length": 0.52}
VOXEL = 0.0046
BOUNDS = ((-0.42, -0.98, -0.02), (0.42, 1.54, 1.85))

# ---- landmarks: (x, y, z); x is the right-hand side --------------------------------------------
FRONT = {"scap": (0.09, 0.34, 1.18), "shoulder": (0.14, 0.60, 0.94), "elbow": (0.135, 0.46, 0.755),
         "knee": (0.115, 0.485, 0.45), "fetlock": (0.11, 0.485, 0.17), "coronet": (0.11, 0.527, 0.078), "sole": (0.11, 0.545, 0.0)}
HIND = {"hip": (0.13, -0.50, 1.07), "stifle": (0.155, -0.34, 0.82), "hock": (0.125, -0.665, 0.525),
        "fetlock": (0.115, -0.605, 0.17), "coronet": (0.115, -0.565, 0.078), "sole": (0.115, -0.545, 0.0)}
# How each pair of legs is put together. points: the joints from the top; with a girdle the first is the
# shoulder blade's head. bend: which way the knee (-1) or hock (+1) folds; least_fold: how far it may
# open past straight to reach; sway: how much of the body's side shift each bone takes, top to sole.
LIMBS = {
    "F": {"joints": FRONT, "points": ("scap", "shoulder", "elbow", "knee", "fetlock", "coronet", "sole"),
          "bones": ("scap", "humerus", "forearm", "cannon_f", "pastern_f", "hoof_f"), "parent": "chest",
          "girdle": True, "swing_share": 0.55, "bend": -1.0, "least_fold": -0.04,
          "sway": (0.15, 0.35, 0.65, 0.9, 1.0, 1.0)},
    "H": {"joints": HIND, "points": ("hip", "stifle", "hock", "fetlock", "coronet", "sole"),
          "bones": ("femur", "tibia", "cannon_h", "pastern_h", "hoof_h"), "parent": "pelvis",
          "girdle": False, "swing_share": 0.0, "bend": 1.0, "least_fold": -0.30,
          "sway": (0.2, 0.55, 0.85, 1.0, 1.0)}}
FOOT = {"toe": 0.070, "heel": -0.055, "clear": 0.12}  # about the sole's middle; clear: watched below this height
SOLE_RADIUS = 0.09  # the flat of a hoof lies this near the sole's middle
PIVOT = (0, -0.10, 1.00)  # the whole trunk pitches about this
PELVIS, SPINE, CHEST = (0, -0.20, 1.10), (0, -0.20, 1.10), (0, 0.16, 1.10)
NECK_BASE, NECK_MID, POLL = (0, 0.50, 1.10), (0, 0.72, 1.31), (0, 0.95, 1.51)
HEAD_TOP = np.array((0.0, 0.975, 1.585))  # where the head's axis starts, between the ears
MUZZLE = np.array((0.0, 1.385, 1.275))  # and where it ends, at the lips
JAW = (0, 1.01, 1.41)
TAIL = [(0, -0.735, 1.17), (0, -0.83, 1.02), (0, -0.875, 0.80), (0, -0.885, 0.48)]
EAR_BASE, EAR_TIP = (0.070, 0.975, 1.603), (0.128, 0.945, 1.760)

AXIS = (MUZZLE - HEAD_TOP) / np.linalg.norm(MUZZLE - HEAD_TOP)
FACE = np.array((0.0, -AXIS[2], AXIS[1]))  # square to the axis, out of the forehead
HEAD_LENGTH = float(np.linalg.norm(MUZZLE - HEAD_TOP))


def head(s, d=0.0, x=0.0):
    """A place on the head: s metres down the axis, d toward the forehead, x to the side."""
    return tuple(HEAD_TOP + AXIS * s + FACE * d + np.array((x, 0, 0)))


EYE = head(0.155, -0.005, 0.0800)
EYE_RADIUS = 0.0245
MOUTH = [head(0.530, -0.074, 0.0), head(0.485, -0.073, 0.034), head(0.418, -0.071, 0.050)]
NOSTRIL = np.array(head(0.482, -0.006, 0.047))  # right side
NOSTRIL_LONG = np.array((0.0, 0.995, -0.097))
ROOTS = []  # where the mane grows, poll to withers as (y, z); filled by mane()
# where the studio looks, in Godot's axes, and how far off compared with a zebra
VIEWS = {"scale": 1.0, "at": [0.0, 0.85, -0.20], "head": [0.0, 1.45, -1.14], "headside": [0.0, 1.45, -1.12],
         "head_scale": 1.0, "seam": [0.0, 0.95, -0.15], "legs": [0.0, 0.40, -0.05], "sheet": [0.0, 0.78, 0.02]}


# bone: (parent, head, tail)
def skeleton():
    bones = {"root": (None, (0, 0, 0), (0, 0.3, 0)),
             "spine": ("root", SPINE, CHEST), "chest": ("spine", CHEST, NECK_BASE),
             "pelvis": ("root", PELVIS, (0, -0.65, 1.12)),
             "neck1": ("chest", NECK_BASE, NECK_MID), "neck2": ("neck1", NECK_MID, POLL),
             "head": ("neck2", POLL, tuple(MUZZLE)), "jaw": ("head", JAW, head(0.46, -0.10))}
    for side, mark in ((-1, "_L"), (1, "_R")):  # upper eyelids, hinged at the eye's middle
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


def masses():
    m = []
    # ---- barrel: deep and round, belly lowest just behind the middle
    m += [Ell("spine", (0, -0.02, 0.945), (0.310, 0.48, 0.315), k=0.05),
          Ell("spine", (0, -0.10, 0.875), (0.300, 0.36, 0.262), k=0.09),
          Ell("chest", (0, 0.33, 0.965), (0.232, 0.31, 0.295), tilt=0.15, k=0.09),
          Ell("chest", (0, 0.535, 0.92), (0.142, 0.150, 0.205), k=0.09),  # the breast
          Cone("chest", (0, 0.40, 1.19), (0, 0.16, 1.175), 0.082, 0.078, 0.75, k=0.12),  # withers
          Cone("spine", (0, 0.18, 1.175), (0, -0.32, 1.19), 0.070, 0.075, 1.3, k=0.10),  # back
          Ell("pelvis", (0, -0.47, 1.047), (0.252, 0.30, 0.235), tilt=-0.20, k=0.09),  # croup
          Ell("pelvis", (0.10, -0.60, 0.985), (0.125, 0.175, 0.200), tilt=-0.15, k=0.07),  # buttock
          Cone("pelvis", (0, -0.40, 1.215), (0, -0.720, 1.10), 0.068, 0.048, 1.4, k=0.08),
          Ell("pelvis", (0.175, -0.33, 1.12), (0.075, 0.13, 0.085), k=0.08),  # point of hip
          Ell("pelvis", (0.135, -0.43, 0.945), (0.115, 0.19, 0.245), tilt=0.30, k=0.07),  # thigh
          Ell("femur", (0.150, -0.36, 0.85), (0.090, 0.145, 0.165), tilt=0.55, k=0.06),  # stifle
          Cone("femur", (0.12, -0.60, 0.93), (0.13, -0.635, 0.71), 0.105, 0.052, 0.85, k=0.07),  # hamstrings
          Cone("tibia", (0.140, -0.40, 0.80), (0.125, -0.640, 0.565), 0.098, 0.040, 0.72, k=0.055),  # gaskin
          Cone("tibia", (0.125, -0.66, 0.72), (0.125, -0.700, 0.545), 0.030, 0.022, 0.8, k=0.035),  # tendon to the hock
          # ---- hind leg
          Ell("cannon_h", (0.125, -0.668, 0.520), (0.031, 0.050, 0.100), tilt=0.06, k=0.045),  # hock
          Cone("cannon_h", (0.125, -0.700, 0.56), (0.125, -0.668, 0.50), 0.022, 0.028, 0.8, k=0.018),
          Cone("cannon_h", (0.122, -0.645, 0.50), (0.116, -0.598, 0.185), 0.029, 0.026, 0.86, k=0.030),
          Cone("cannon_h", (0.122, -0.684, 0.50), (0.116, -0.632, 0.185), 0.0165, 0.0175, 0.80, k=0.012),  # the tendon behind it
          Ell("cannon_h", (0.146, -0.660, 0.545), (0.015, 0.026, 0.040), tilt=0.2, k=0.020),  # the hock's knob
          Ell("pastern_h", (0.115, -0.605, 0.168), (0.033, 0.042, 0.056), tilt=0.3, k=0.035),
          Cone("pastern_h", (0.115, -0.600, 0.158), (0.115, -0.560, 0.072), 0.027, 0.033, 0.95, k=0.022),
          # ---- shoulder and fore leg
          Ell("scap", (0.135, 0.43, 1.00), (0.098, 0.150, 0.265), tilt=-0.60, k=0.08),
          Ell("humerus", (0.140, 0.545, 0.885), (0.088, 0.115, 0.140), tilt=-0.5, k=0.07),  # point of shoulder
          Ell("humerus", (0.130, 0.455, 0.815), (0.080, 0.105, 0.135), tilt=0.3, k=0.06),  # triceps and elbow
          Cone("forearm", (0.130, 0.475, 0.77), (0.117, 0.487, 0.50), 0.078, 0.038, 0.85, k=0.045),
          Ell("forearm", (0.125, 0.500, 0.68), (0.052, 0.062, 0.135), tilt=-0.05, k=0.03),
          Ell("cannon_f", (0.115, 0.488, 0.448), (0.036, 0.043, 0.098), k=0.045),  # knee
          Cone("cannon_f", (0.115, 0.492, 0.44), (0.111, 0.492, 0.19), 0.025, 0.024, 0.92, k=0.030),
          Cone("cannon_f", (0.115, 0.455, 0.44), (0.111, 0.456, 0.19), 0.0155, 0.0165, 0.80, k=0.012),  # the tendon behind it
          Ell("cannon_f", (0.115, 0.446, 0.475), (0.017, 0.018, 0.028), k=0.018),  # the bone behind the knee
          Ell("pastern_f", (0.110, 0.482, 0.168), (0.033, 0.042, 0.056), tilt=0.3, k=0.035),
          Cone("pastern_f", (0.110, 0.490, 0.158), (0.110, 0.530, 0.072), 0.027, 0.034, 0.95, k=0.022),
          # ---- neck: short, deep and thick
          Cone("neck1", (0, 0.40, 1.035), (0, 0.725, 1.29), 0.238, 0.166, 0.60, k=0.09),
          Cone("neck2", (0, 0.70, 1.30), (0, 0.945, 1.488), 0.164, 0.114, 0.64, k=0.06),
          Cone("neck1", (0, 0.30, 1.150), (0, 0.69, 1.43), 0.085, 0.072, 0.62, k=0.08),  # crest
          Cone("neck2", (0, 0.67, 1.42), (0, 0.945, 1.567), 0.072, 0.058, 0.7, k=0.05)]
    # ---- head: straight-topped and heavy, deep in the jaw, blunt soft muzzle
    t = math.atan2(AXIS[2], AXIS[1])

    def on(s, d, x, r, tilt=0.0, k=0.02, sub=False, bone="head"):
        return Ell(bone, head(s, d, x), r, tilt=t + tilt, k=k, sub=sub)

    m += [Cone("head", head(0.055, -0.035), head(0.22, -0.038), 0.092, 0.086, 0.94, k=0.045),  # skull
          Cone("head", head(0.10, -0.012), head(0.435, -0.012), 0.066, 0.046, 1.02, k=0.030),  # nasal line
          on(0.165, -0.100, 0.036, (0.054, 0.112, 0.108), k=0.034),  # the round of the jaw
          Cone("head", head(0.16, -0.092), head(0.40, -0.062), 0.078, 0.046, 0.78, k=0.035),
          on(0.448, -0.030, 0.0, (0.053, 0.074, 0.053), k=0.034),  # muzzle
          on(0.497, -0.032, 0.0, (0.050, 0.034, 0.041), k=0.022),  # its blunt end
          on(0.478, -0.050, 0.022, (0.034, 0.052, 0.020), tilt=0.10, k=0.014),  # upper lip, a soft pad each side
          on(0.462, -0.004, 0.031, (0.021, 0.046, 0.024), tilt=0.42, k=0.013),  # nostril's outer wing
          on(0.492, -0.012, 0.021, (0.015, 0.024, 0.024), tilt=0.30, k=0.010),  # and its inner one
          on(0.468, -0.090, 0.0, (0.034, 0.043, 0.020), k=0.012, bone="jaw"),  # lower lip
          on(0.442, -0.102, 0.0, (0.030, 0.033, 0.021), k=0.016, bone="jaw"),  # chin
          on(0.140, 0.020, 0.070, (0.027, 0.050, 0.019), tilt=-0.10, k=0.018),  # the bone over the eye
          on(0.160, -0.034, 0.072, (0.020, 0.046, 0.015), tilt=0.06, k=0.018),  # the flesh under it
          on(0.092, -0.052, 0.074, (0.022, 0.036, 0.024), k=0.024),  # the joint of the jaw
          Cone("head", head(0.185, -0.040, 0.078), head(0.325, -0.030, 0.049), 0.017, 0.009, k=0.016),  # cheek ridge
          Cone("head", head(0.050, -0.005, 0.046), head(0.008, 0.020, 0.060), 0.032, 0.026, k=0.045),  # ear root
          on(0.078, 0.006, 0.090, (0.018, 0.034, 0.022), k=0.034, sub=True),  # the hollow above and behind the eye
          on(0.300, -0.050, 0.079, (0.018, 0.090, 0.022), tilt=0.06, k=0.030, sub=True),  # under the ridge
          on(0.350, 0.016, 0.052, (0.016, 0.070, 0.016), k=0.026, sub=True),  # beside the nose bone
          # carved: eye socket, nostril, mouth
          Ell("head", (EYE[0] + 0.012, EYE[1], EYE[2]), (0.022, 0.033, 0.0225), tilt=t, k=0.008, sub=True),
          on(0.480, -0.006, 0.050, (0.024, 0.030, 0.0120), tilt=0.62, k=0.007, sub=True),
          Cone("jaw", head(0.530, -0.074, 0.0), head(0.418, -0.071, 0.050), 0.0085, 0.0070, k=0.004, sub=True)]
    return m


# ---- what shows through the skin: (y, z) in the side view, how wide, how deep (metres) ------------
LINES = [
    ([(0.36, 1.20), (0.45, 1.04), (0.55, 0.90)], 0.060, -0.0055),  # before the shoulder blade
    ([(0.20, 1.16), (0.27, 1.00), (0.30, 0.86), (0.35, 0.76)], 0.065, -0.0070),  # behind the shoulder
    ([(0.32, 1.20), (0.42, 1.03), (0.51, 0.93)], 0.036, 0.0036),  # the blade's spine, just behind its edge
    ([(0.46, 0.96), (0.42, 0.86), (0.44, 0.76)], 0.038, -0.0045),  # over the triceps
    ([(0.455, 0.72), (0.475, 0.62), (0.485, 0.53)], 0.020, -0.0030),  # down the forearm
    ([(-0.62, 1.08), (-0.55, 0.90), (-0.53, 0.72)], 0.055, -0.0060),  # between the thigh muscles
    ([(-0.40, 1.14), (-0.33, 1.00), (-0.27, 0.86)], 0.060, -0.0060),  # the fold of the flank
    ([(-0.24, 0.82), (-0.30, 0.76), (-0.38, 0.74)], 0.040, -0.0050),  # under the stifle
    ([(-0.46, 0.76), (-0.56, 0.66), (-0.63, 0.57)], 0.024, -0.0040),  # before the heel tendon
    ([(0.92, 1.36), (0.76, 1.18), (0.60, 0.99)], 0.040, -0.0060),  # the groove low on the neck
    ([(0.84, 1.45), (0.70, 1.28), (0.52, 1.12)], 0.050, -0.0032),  # between the neck's muscles
    ([(0.02, 0.76), (0.14, 0.73), (0.26, 0.74)], 0.012, 0.0022)]  # the vein along the belly
FACE_LINES = [  # (metres down the face, toward the forehead)
    ([(0.215, -0.055), (0.270, -0.035), (0.330, 0.000)], 0.0075, 0.0016),  # the vein over the cheek
    ([(0.250, -0.045), (0.275, -0.090), (0.260, -0.130)], 0.0070, 0.0013),
    ([(0.195, -0.030), (0.180, -0.034), (0.155, -0.036)], 0.0060, -0.0016),  # the folds under the eye
    ([(0.205, -0.040), (0.180, -0.047), (0.145, -0.048)], 0.0060, -0.0012),
    ([(0.120, 0.020), (0.150, 0.027), (0.185, 0.018)], 0.0055, -0.0014),  # and over it
    ([(0.400, -0.060), (0.412, -0.045), (0.420, -0.022)], 0.0080, -0.0014)]  # behind the lips


def relief(p):
    """(metres) How far the skin at points of the body is pushed out."""
    q = np.stack([np.abs(p[:, 0]), p[:, 1], p[:, 2]], 1)
    side = sculpt.crooked(q, 0.022, 411)
    out = sculpt.lines(side, LINES)
    slant = side[:, 0] + 0.22 * (side[:, 1] - 0.95)
    ribs = kit.smooth(-0.26, -0.14, slant) * kit.smooth(0.18, 0.10, slant) * kit.smooth(0.74, 0.84, side[:, 1]) * kit.smooth(1.12, 1.02, side[:, 1])
    out += np.sin(slant * 2 * np.pi / 0.062) * 0.0004 * ribs * (0.5 + 0.5 * kit.noise(q * 6.0, 413))
    out *= kit.smooth(0.030, 0.070, q[:, 0])
    out += kit.noise(q * 9.0, 415) * 0.0020 + kit.noise(q * 22.0, 416) * 0.0007
    rel = p - HEAD_TOP
    s, d = rel @ AXIS, rel @ FACE
    on_head = kit.smooth(0.02, 0.09, s) * kit.smooth(0.90, 0.98, p[:, 1]) * kit.smooth(1.02, 1.12, p[:, 2])
    face = sculpt.lines(np.stack([s, d], 1), FACE_LINES) * kit.smooth(0.020, 0.034, q[:, 0])
    face += kit.noise(q * 40.0, 417) * 0.0004
    # the lips and nose are wrinkled skin
    face += kit.noise(q * np.array((60.0, 130.0, 130.0)), 418) * 0.0005 * kit.smooth(0.40, 0.46, s)
    out = out * (1 - on_head) + face * on_head
    return out * kit.smooth(0.10, 0.20, q[:, 2])


def refine(v, faces):
    return sculpt.push(v, faces, relief)


# ---- pieces made on purpose ---------------------------------------------------------------------

def _unit(v):
    v = np.array(v, float)
    return v / np.linalg.norm(v)


def ear(side, rows, n):
    """A tube at the root, growing smoothly out of the poll, that opens into a cupped leaf."""
    base = np.array((EAR_BASE[0] * side, EAR_BASE[1], EAR_BASE[2]))
    tip = np.array((EAR_TIP[0] * side, EAR_TIP[1], EAR_TIP[2]))
    up = _unit(tip - base)
    front = _unit(np.array((0.45 * side, 1.0, 0.0)))
    front = _unit(front - up * (front @ up))
    across = np.cross(up, front)
    length = np.linalg.norm(tip - base) * 1.06
    rings = []
    for j in range(rows + 1):
        t = j / rows
        s = -0.30 + 1.30 * t  # the first third is buried in the head
        wide = np.interp(s, [-0.3, 0.0, 0.2, 0.45, 0.65, 0.82, 0.92, 1.0], [0.030, 0.029, 0.033, 0.040, 0.037, 0.026, 0.017, 0.004])
        deep = np.interp(s, [-0.3, 0.0, 0.3, 0.7, 1.0], [0.030, 0.027, 0.024, 0.016, 0.003])
        cup = float(kit.smooth(0.08, 0.34, s))
        c = base + up * length * s
        pts = []
        for i in range(n):
            a = 2 * math.pi * i / n
            x, y = math.cos(a), math.sin(a)
            # the front half is pushed in: a hollow with a thick rim
            forward = y * deep if y <= 0 else deep * y * (1.0 - cup * 1.45 * max(0.0, 1 - x * x) ** 0.7)
            pts.append(c + across * x * wide + front * forward)
        rings.append(np.array(pts))
    return kit.loft(rings)


def eye_centre(side):
    return np.array(((EYE[0] - 0.005) * side, EYE[1], EYE[2]))


def lid_frame(side):
    """Along the eye's slit, up the face, and out of the eye."""
    along = _unit(AXIS)
    out = np.array((float(side), 0.0, 0.0))
    up = _unit(FACE - out * (FACE @ out))
    return along, up, out


def lid_turn(side, shut):
    """The upper lid's turn from open (0) to shut (1), about the slit."""
    along, up, out = lid_frame(side)
    a = 1.35 * shut * (1.0 if np.cross(along, up) @ out > 0 else -1.0)
    k = np.array(((0, -along[2], along[1]), (along[2], 0, -along[0]), (-along[1], along[0], 0)))
    return np.eye(3) + math.sin(a) * k + (1 - math.cos(a)) * (k @ k)


def upper_lid(side, steps, n):
    """A flap of skin lying back over the top of the eyeball; rolled forward, it shuts the eye."""
    along, up, out = lid_frame(side)
    centre = eye_centre(side)
    rings = []
    for j in range(steps + 1):
        phi = math.pi * (0.06 + 0.88 * j / steps)
        sweep = math.sin(phi)
        ring = []
        for i in range(n):  # over the outside to the edge, and back underneath
            half = n // 2
            share = i / (half - 1) if i < half else (n - 1 - i) / (half - 1)
            e = -0.85 + (0.74 + 0.85) * share
            radius = EYE_RADIUS + (0.0012 + (0.0050 * sweep * (0.4 + 0.6 * share) if i < half else 0.0))
            way = along * math.cos(phi) + (up * math.cos(e) + out * math.sin(e)) * sweep
            ring.append(centre + way * radius)
        rings.append(np.array(ring))
    return kit.loft(rings)


def lid(side, upper, steps, n):
    """A rim of dark skin from corner to corner over, or under, the eyeball."""
    along, up, out = lid_frame(side)
    lift = up if upper else -up
    elevation = 0.72 if upper else 0.90  # how far the edge is rolled toward the viewer
    middle = _unit(lift * math.cos(elevation) + out * math.sin(elevation))
    thick = 0.0072 if upper else 0.0050
    rings = []
    for j in range(steps + 1):
        phi = math.pi * (0.04 + 0.92 * j / steps)
        way = along * math.cos(phi) + middle * math.sin(phi)
        at = eye_centre(side) + way * (EYE_RADIUS + 0.0015)
        tangent = _unit(-along * math.sin(phi) + middle * math.cos(phi))
        u = _unit(np.cross(tangent, way))
        v = np.cross(tangent, u)
        r = thick * (0.35 + 0.65 * math.sin(phi))
        rings.append(np.array([at + (u * math.cos(2 * math.pi * i / n) + v * math.sin(2 * math.pi * i / n)) * r for i in range(n)]))
    return kit.loft(rings)


def eye(side, n):
    return kit.sphere(eye_centre(side), EYE_RADIUS, n, max(4, n * 2 // 3))


def hoof(front, side, n):
    """Small, hard and steep: a cut-off cone leaning back from the toe, flat underneath."""
    sole = (FRONT if front else HIND)["sole"]
    x = sole[0] * side
    y = sole[1]
    rings = []
    for z, rx, ry, dy in ((0.0, 0.046, 0.058, 0.010), (0.006, 0.049, 0.062, 0.010), (0.045, 0.043, 0.050, -0.004),
                          (0.080, 0.036, 0.040, -0.016), (0.094, 0.028, 0.032, -0.021)):
        rings.append(kit.ring((x, y + dy, z), (1, 0, 0), (0, 1, 0), rx, ry, n, math.pi / n))
    return kit.loft(rings)


def crest():
    """The line along the top of the neck the mane stands on, poll to withers."""
    return [(0.992, 1.642), (0.945, 1.636), (0.87, 1.592), (0.77, 1.522), (0.66, 1.450), (0.53, 1.378), (0.40, 1.312), (0.29, 1.266)]


def mane(segments, top_at):
    """An upright, clipped brush. top_at(y, z, out): the skin under a place on the guide line."""
    line = np.array(crest())
    along = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))])
    roots, rings = [], []
    for i in range(segments + 1):
        t = i / segments
        s = t * along[-1]
        y, z = np.interp(s, along, line[:, 0]), np.interp(s, along, line[:, 1])
        ahead = np.interp(s + 0.06, along, line[:, 0]) - np.interp(s - 0.06, along, line[:, 0])
        rise = np.interp(s + 0.06, along, line[:, 1]) - np.interp(s - 0.06, along, line[:, 1])
        out = _unit((0, rise, -ahead))  # up and away from the neck
        if out[2] < 0:
            out = -out
        y, z = top_at(y, z, out)
        roots.append((y, z))
        # one smooth edge, as if trimmed; only a hair's breadth of unevenness
        tall = np.interp(t, [0, 0.08, 0.18, 0.30, 0.55, 0.72, 0.86, 1.0], [0.030, 0.064, 0.082, 0.090, 0.088, 0.072, 0.044, 0.006])
        tall *= 1.0 + 0.018 * math.sin(i * 2.4)
        wide = np.interp(t, [0, 0.1, 0.8, 1.0], [0.011, 0.016, 0.015, 0.005])
        p = np.array((0.0, y, z))
        lean = np.array((0.0, 0.010, 0.0))
        rings.append(np.array([p + (wide, 0, 0) - out * 0.014, p + (wide * 0.86, 0, 0) + out * tall * 0.60,
                               p + (wide * 0.48, 0, 0) + out * tall + lean, p - (wide * 0.48, 0, 0) + out * tall + lean,
                               p + (-wide * 0.86, 0, 0) + out * tall * 0.60, p + (-wide, 0, 0) - out * 0.014]))
    if segments > 20:
        ROOTS[:] = roots
    return kit.loft(rings)


def tail(rows, n, seed=3):
    """The dock and, from halfway down, the loose dark tuft."""
    line = np.array(TAIL)
    line = np.concatenate([[line[0] + (0, 0.05, -0.02)], line, [line[-1] + (0, 0.004, -0.09)]])
    along = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))])
    rng = np.random.default_rng(seed)
    rings = []
    for j in range(rows + 1):
        t = j / rows
        s = t * along[-1]
        c = np.array([np.interp(s, along, line[:, k]) for k in range(3)])
        r = np.interp(t, [0, 0.12, 0.35, 0.52, 0.68, 0.82, 0.93, 1.0], [0.050, 0.043, 0.027, 0.032, 0.062, 0.064, 0.038, 0.006])
        ragged = np.ones(n)
        if t > 0.5:
            ragged = 1.0 + (rng.random(n) - 0.5) * 0.55
        a = np.arange(n) * 2 * math.pi / n
        rings.append(c + np.stack([np.cos(a) * r * ragged, np.sin(a) * r * ragged * 0.85, (rng.random(n) - 0.5) * (0.05 if t > 0.6 else 0.0)], 1))
    return kit.loft(rings)




# ---- how the pieces are made, worn and measured -------------------------------------------------

def parts(mid, top):
    """[(name, verts, faces)] of the made pieces. top(y, z, out): the skin along the neck's midline."""
    out = []
    for side in (-1, 1):
        out.append(("ear",) + ear(side, 4 if mid else 11, 8 if mid else 16))
        out.append(("eye",) + eye(side, 6 if mid else 14))
        out.append(("lid",) + upper_lid(side, 4 if mid else 10, 6 if mid else 10))
        out.append(("rim",) + lid(side, False, 4 if mid else 10, 4 if mid else 6))
        for front in (True, False):
            out.append(("hoof",) + hoof(front, side, 6 if mid else 16))
    out.append(("mane",) + mane(10 if mid else 52, top))
    out.append(("tail",) + tail(6 if mid else 22, 6 if mid else 12))
    return out


def weigh(part, at):
    """[(bone, share)] for a vertex of a made piece, or None to move as the skin under it does."""
    x, y, z = at
    side = "_R" if x > 0 else "_L"
    if part in ("eye", "rim"):
        return [("head", 1.0)]
    if part == "lid":
        return [("lid" + side, 1.0)]
    if part == "ear":
        k = float(kit.smooth(0.0, 0.05, z - EAR_BASE[2]))
        return [("ear" + side, k), ("head", 1 - k)]
    if part == "hoof":
        return [(("hoof_f" if y > 0 else "hoof_h") + side, 1.0)]
    if part == "tail":
        z1, z2, z3 = TAIL[0][2], TAIL[1][2], TAIL[2][2]
        a = float(kit.smooth(z1 + 0.02, z1 - 0.08, z))
        b = float(kit.smooth(z2 + 0.08, z2 - 0.08, z))
        c = float(kit.smooth(z3 + 0.10, z3 - 0.10, z))
        return [("pelvis", 1 - a), ("tail1", a * (1 - b)), ("tail2", a * b * (1 - c)), ("tail3", a * b * c)]
    return None


def unwrap_boost(verts):
    """The skin as it is unwrapped: head and lower legs made bigger, so that they get more texels."""
    big = verts.copy()
    nose = kit.smooth(0.90, 1.00, verts[:, 1]) * kit.smooth(1.05, 1.15, verts[:, 2])
    centre = np.array((0, 1.17, 1.45))
    big += (verts - centre) * (nose * 0.9)[:, None]
    low = kit.smooth(0.65, 0.50, verts[:, 2]) * (np.abs(verts[:, 1]) > 0.35)
    big[:, :2] += (verts[:, :2] - np.stack([np.sign(verts[:, 0]) * 0.12, np.where(verts[:, 1] > 0, 0.49, -0.6)], 1)) * (low * 0.35)[:, None]
    return big


def dense_places(verts):
    """1 about the head, the lower legs and the joints, where small shapes and bending need triangles."""
    keep = np.zeros(len(verts))
    keep = np.maximum(keep, kit.smooth(0.9, 1.05, verts[:, 1]) * kit.smooth(1.0, 1.15, verts[:, 2]) * 0.75)
    for c in (EYE, head(0.49, -0.02, 0.04), head(0.47, -0.065, 0.04)):
        d = np.linalg.norm(verts * np.where(verts[:, :1] < 0, (-1, 1, 1), (1, 1, 1)) - c, axis=1)
        keep = np.maximum(keep, kit.smooth(0.09, 0.035, d))
    keep = np.maximum(keep, kit.smooth(0.85, 0.5, verts[:, 2]) * 0.3)
    return keep


def sizes(v):
    """What the json says of the standing skin."""
    nose = ((v - HEAD_TOP) @ AXIS)[v[:, 1] > 1.1].max()
    return {"shoulder_height": round(float(v[(v[:, 1] > 0.15) & (v[:, 1] < 0.36)][:, 2].max()), 3),
            "body_length": round(float(v[:, 1].max() - v[:, 1].min()), 3),
            "head_length": round(float(nose), 3),
            "belly_height": round(float(v[(np.abs(v[:, 0]) < 0.05) & (np.abs(v[:, 1]) < 0.15)][:, 2].min()), 3)}


def measure(v, no_tail):
    """What the checks hold against MEASURES. v: the whole near mesh; no_tail: it without the tail."""
    trunk = v[(v[:, 1] > 0.15) & (v[:, 1] < 0.36) & (np.abs(v[:, 0]) > 0.026)]  # the mane is not the withers
    return {"shoulder_height": float(trunk[:, 2].max()), "body_length": float(no_tail[:, 1].max() - no_tail[:, 1].min()),
            "head_length": float(((v - HEAD_TOP) @ AXIS)[v[:, 1] > 1.1].max())}


# ---- the far levels ------------------------------------------------------------------------------

# trunk and neck as rings: (y, z low, z high, half width), back to front
TRUNK = [(-0.78, 0.92, 1.10, 0.07), (-0.66, 0.78, 1.25, 0.21), (-0.47, 0.72, 1.29, 0.265), (-0.22, 0.66, 1.25, 0.265),
         (0.05, 0.60, 1.26, 0.285), (0.32, 0.65, 1.31, 0.245), (0.56, 0.74, 1.30, 0.18), (0.70, 0.86, 1.18, 0.09)]
# neck and head as (centre y, z, half height, half width), along the animal
NECK = [(0.45, 1.08, 0.24, 0.15), (0.68, 1.29, 0.20, 0.11), (0.90, 1.49, 0.14, 0.08), (1.04, 1.52, 0.14, 0.095),
        (1.17, 1.42, 0.11, 0.075), (1.29, 1.33, 0.075, 0.055), (1.39, 1.27, 0.055, 0.050)]


def _leg(front, side, level, sides):
    j = FRONT if front else HIND
    top = (0.13, 0.49 if front else -0.48, 0.98 if front else 1.02)
    x = j["sole"][0]
    if level == "far":
        if front:
            path = [(top[1], top[2], 0.075), (0.465, 0.75, 0.066), (0.484, 0.47, 0.040), (0.484, 0.41, 0.036),
                    (0.486, 0.18, 0.040), (0.522, 0.085, 0.036), (0.548, 0.0, 0.055)]
        else:
            path = [(top[1], top[2], 0.10), (-0.40, 0.80, 0.092), (-0.66, 0.55, 0.050), (-0.66, 0.47, 0.040),
                    (-0.607, 0.18, 0.042), (-0.567, 0.085, 0.036), (-0.546, 0.0, 0.055)]
    else:
        path = [(top[1], top[2], 0.12), (0.485 if front else -0.655, 0.46 if front else 0.52, 0.055), (j["sole"][1], 0.0, 0.055)]
    rings = []
    for y, z, r in path:
        rings.append(np.array([(side * (x + r * np.cos(2 * np.pi * i / sides + 0.5)), y + r * np.sin(2 * np.pi * i / sides + 0.5), z)
                               for i in range(sides)]))
    return rings


def far_pieces(level):
    if level == "vfar":
        return _farthest()
    pieces = []
    pieces.append(kit.loft([far.ring(y, (lo + hi) / 2, (hi - lo) / 2, w, 14) for y, lo, hi, w in TRUNK]))
    pieces.append(kit.loft([far.ring(y, z, u, w, 10, t) for (y, z, u, w), t in zip(NECK, (0.75, 0.75, 0.6, -0.3, -0.6, -0.65, -0.65))]))
    for side in (-1, 1):
        for front in (True, False):
            pieces.append(kit.loft(_leg(front, side, "far", 6)))
        pieces.append(kit.loft(_ear_far(side, 4)))
    pieces.append(kit.loft(_tail_far(((-0.74, 1.15, 0.045), (-0.87, 0.82, 0.028), (-0.89, 0.60, 0.060), (-0.885, 0.40, 0.012)), 6)))
    hairs = [(1.00, 1.66, 0.07), (0.80, 1.54, 0.10), (0.55, 1.39, 0.09), (0.32, 1.28, 0.02)]
    pieces.append(kit.loft([np.array([(0.012, y, z - 0.02), (0.004, y - h * 0.5, z + h * 0.85),
                                      (-0.004, y - h * 0.5, z + h * 0.85), (-0.012, y, z - 0.02)]) for y, z, h in hairs]))
    return pieces


def _ear_far(side, n):
    ear_at = np.array((EAR_BASE[0] * side, EAR_BASE[1], EAR_BASE[2] - 0.04))
    tip = np.array((EAR_TIP[0] * side, EAR_TIP[1], EAR_TIP[2]))
    return [np.array([ear_at + (np.cos(2 * np.pi * i / n) * 0.035, np.sin(2 * np.pi * i / n) * 0.02, 0) for i in range(n)]),
            np.array([tip + (np.cos(2 * np.pi * i / n) * 0.008, np.sin(2 * np.pi * i / n) * 0.005, 0) for i in range(n)])]


def _tail_far(path, n):
    return [np.array([(r * np.cos(2 * np.pi * i / n), y + r * np.sin(2 * np.pi * i / n), z) for i in range(n)]) for y, z, r in path]


def _farthest():
    """Under 150 triangles: five-sided trunk, a neck whose top edge is the mane, three-sided legs and
    tail, two points for ears."""
    pieces = [kit.loft([far.ring(y, (lo + hi) / 2, (hi - lo) / 2, w, 5) for y, lo, hi, w in (TRUNK[0], TRUNK[2], TRUNK[4], TRUNK[6])])]
    neck = []
    for (y, z, u, w), tilt, mane_up in ((NECK[0], 0.75, 0.02), (NECK[2], 0.55, 0.09), (NECK[3], -0.45, 0.01), (NECK[6], -0.65, 0.0)):
        rim = far.ring(y, z, u, w, 4, tilt)
        rim[0] += np.array((0.0, -math.sin(tilt), math.cos(tilt))) * mane_up  # its first point is the top
        neck.append(rim)
    pieces.append(kit.loft(neck))
    for side in (-1, 1):
        for front in (True, False):
            pieces.append(far.triangle_caps(_leg(front, side, "vfar", 3)))
        base = np.array((EAR_BASE[0] * side, EAR_BASE[1], EAR_BASE[2] - 0.05))
        points = np.array([base + (0.035, 0.0, 0.0), base + (-0.02, 0.025, 0.0), base + (-0.02, -0.025, 0.0),
                           (EAR_TIP[0] * side, EAR_TIP[1], EAR_TIP[2] + 0.02)])
        faces = np.array([(0, 2, 1), (0, 1, 3), (1, 2, 3), (2, 0, 3)])
        tri = points[faces] - points.mean(0)
        if np.einsum("ij,ij->i", tri[:, 0], np.cross(tri[:, 1], tri[:, 2])).sum() < 0:
            faces = faces[:, ::-1]
        pieces.append((points, faces))
    pieces.append(far.triangle_caps(_tail_far(((-0.74, 1.15, 0.05), (-0.89, 0.45, 0.06)), 3)))
    return pieces
