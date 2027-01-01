"""The white-bearded wildebeest (Connochaetes taurinus mearnsi), an adult bull. It stands on a zebra's legs
and walks like one, so zebra.py is taken and given this animal's measures; the body, the neck carried low, the
long blunt face, mane and beard are its own. The horns and split hooves are made with the buffalo's tools."""
import math

import numpy as np

import buffalo
import far
import kit
import sculpt
import zebra
from kit import Cone, Ell

NAME = "wildebeest"
LABEL = "white-bearded wildebeest"
SOURCES = ["sculpt.py", "zebra.py", "buffalo.py", "wildebeest.py", "wildebeest_coat.py", "zebra_motion.py", "wildebeest_motion.py"]
PARTS = ["body", "ear", "eye", "hoof", "horn", "tail", "lid", "rim", "mane", "beard"]  # the skin first
BUDGETS = {"near": 36000, "mid": 9000, "far": 900, "vfar": 150}
TARGETS = {"near": 35900, "mid": 8900}
SCULPT = True
BONES = (25, 40)
SEEDS = (11, 205, 977)
KEY_STEP = {"idle": 2, "graze": 2, "alert": 2, "walk": 2}
RELAX = 16
SIDE = (-0.98, -0.02, 1.90)
MEASURES = {"shoulder_height": 1.35, "body_length": 2.18, "head_length": 0.56}
VOXEL = 0.0046
BOUNDS = ((-0.42, -0.98, -0.02), (0.42, 1.56, 1.60))

# ---- landmarks, as in zebra.py -------------------------------------------------------------------
FRONT = dict(zebra.FRONT, scap=(0.09, 0.34, 1.25), shoulder=(0.14, 0.61, 0.96))
HIND = dict(zebra.HIND, hip=(0.125, -0.50, 1.05))
LIMBS = {"F": dict(zebra.LIMBS["F"], joints=FRONT), "H": dict(zebra.LIMBS["H"], joints=HIND)}
FOOT, SOLE_RADIUS, PIVOT = zebra.FOOT, zebra.SOLE_RADIUS, zebra.PIVOT
PELVIS, SPINE, CHEST = (0, -0.20, 1.07), (0, -0.20, 1.07), (0, 0.16, 1.12)
NECK_BASE, NECK_MID, POLL = (0, 0.52, 1.13), (0, 0.79, 1.22), (0, 1.03, 1.28)
HEAD_TOP = np.array((0.0, 1.045, 1.355))  # where the head's axis starts, between the horns
PITCH = math.radians(56.0)  # the long face hangs
AXIS = np.array((0.0, math.cos(PITCH), -math.sin(PITCH)))
FACE = np.array((0.0, math.sin(PITCH), math.cos(PITCH)))
HEAD_LENGTH = 0.56
LONGER = 1.085  # than the zebra's face, which its masses are written for
MUZZLE = HEAD_TOP + AXIS * HEAD_LENGTH
JAW = (0, 1.03, 1.19)
TAIL = [(0, -0.720, 1.115), (0, -0.815, 0.970), (0, -0.865, 0.760), (0, -0.875, 0.450)]
EAR_BASE, EAR_TIP = (0.078, 1.035, 1.318), (0.222, 0.985, 1.262)  # out to the side, drooping, under the horns


def head(s, d=0.0, x=0.0):
    """A place on the head by the zebra's measures: s metres down the axis, d toward the forehead, x to the side."""
    return tuple(HEAD_TOP + AXIS * s * LONGER + FACE * d + np.array((x, 0, 0)))


EYE = head(0.160, -0.002, 0.0830)
EYE_RADIUS = 0.0240
MOUTH = [head(0.530, -0.074, 0.0), head(0.500, -0.074, 0.044), head(0.440, -0.073, 0.062), head(0.400, -0.072, 0.058)]
NOSTRIL = np.array(head(0.486, -0.004, 0.056))  # right side
NOSTRIL_LONG = np.array((0.0, 0.94, -0.34))
VIEWS = {"scale": 1.0, "at": [0.0, 0.80, -0.25], "head": [0.0, 1.20, -1.20], "headside": [0.0, 1.20, -1.18],
         "head_scale": 1.0, "seam": [0.0, 0.95, -0.15], "legs": [0.0, 0.40, -0.05], "sheet": [0.0, 0.74, 0.02]}


def horn_path():
    """The right horn as in buffalo.py: out of the poll to the side, dipping, then up and in like a hook."""
    return [(head(0.030, 0.030, 0.010), 0.050, 0.032), (head(0.030, 0.036, 0.052), 0.050, 0.040),
            ((0.112, 1.062, 1.388), 0.042, 0.039), ((0.186, 1.066, 1.362), 0.035, 0.034), ((0.252, 1.064, 1.358), 0.030, 0.029),
            ((0.300, 1.058, 1.396), 0.025, 0.025), ((0.312, 1.050, 1.464), 0.019, 0.019), ((0.288, 1.042, 1.528), 0.012, 0.012),
            ((0.256, 1.036, 1.566), 0.002, 0.002)]


# The borrowed tools look these up in their own files.
for _name in ("FRONT", "HIND", "LIMBS", "PELVIS", "SPINE", "CHEST", "NECK_BASE", "NECK_MID", "POLL", "HEAD_TOP", "AXIS", "FACE", "MUZZLE",
              "JAW", "TAIL", "EAR_BASE", "EAR_TIP", "EYE", "EYE_RADIUS", "MOUTH", "NOSTRIL", "NOSTRIL_LONG", "head"):
    setattr(zebra, _name, globals()[_name])
for _name in ("FRONT", "HIND", "AXIS", "FACE", "horn_path"):
    setattr(buffalo, _name, globals()[_name])

skeleton = zebra.skeleton
eye_centre, lid_turn = zebra.eye_centre, zebra.lid_turn
horn_line, horn_coords, horn_furrows = buffalo.horn_line, buffalo.horn_coords, buffalo.horn_furrows

LEGS = ("tibia", "cannon_h", "pastern_h", "forearm", "cannon_f", "pastern_f", "head", "jaw")  # the masses that are a zebra's


def masses():
    m = [part for part in zebra.masses() if part.bone in LEGS]
    # ---- the trunk: highest at the withers, deep in the chest, falling away to light quarters
    m += [Ell("spine", (0, -0.03, 0.945), (0.275, 0.48, 0.300), k=0.05),
          Ell("spine", (0, -0.10, 0.880), (0.262, 0.36, 0.245), k=0.09),
          Ell("chest", (0, 0.33, 0.995), (0.232, 0.32, 0.325), tilt=0.15, k=0.09),
          Ell("chest", (0, 0.555, 0.955), (0.150, 0.160, 0.235), k=0.09),  # the breast
          Cone("chest", (0, 0.42, 1.262), (0, 0.14, 1.236), 0.084, 0.078, 0.75, k=0.12),  # withers
          Cone("spine", (0, 0.16, 1.225), (0, -0.32, 1.145), 0.070, 0.072, 1.25, k=0.10),  # back
          Ell("pelvis", (0, -0.47, 1.012), (0.226, 0.29, 0.222), tilt=-0.24, k=0.09),  # croup
          Ell("pelvis", (0.092, -0.60, 0.960), (0.115, 0.165, 0.190), tilt=-0.15, k=0.07),  # buttock
          Cone("pelvis", (0, -0.40, 1.165), (0, -0.705, 1.045), 0.062, 0.045, 1.35, k=0.08),
          Ell("pelvis", (0.158, -0.33, 1.085), (0.070, 0.12, 0.080), k=0.08),  # point of hip
          Ell("pelvis", (0.130, -0.43, 0.935), (0.105, 0.18, 0.235), tilt=0.30, k=0.07),  # thigh
          Ell("femur", (0.145, -0.36, 0.845), (0.082, 0.140, 0.160), tilt=0.55, k=0.06),  # stifle
          Cone("femur", (0.12, -0.60, 0.92), (0.13, -0.635, 0.71), 0.098, 0.050, 0.85, k=0.07),  # hamstrings
          Ell("scap", (0.138, 0.43, 1.035), (0.098, 0.150, 0.285), tilt=-0.60, k=0.08),
          Ell("humerus", (0.142, 0.550, 0.900), (0.088, 0.115, 0.145), tilt=-0.5, k=0.07),  # point of shoulder
          Ell("humerus", (0.130, 0.455, 0.818), (0.078, 0.102, 0.135), tilt=0.3, k=0.06),  # triceps and elbow
          # ---- neck: short, flat-sided, reaching forward
          Cone("neck1", (0, 0.42, 1.070), (0, 0.80, 1.180), 0.230, 0.158, 0.58, k=0.09),
          Cone("neck2", (0, 0.77, 1.185), (0, 1.03, 1.240), 0.158, 0.112, 0.66, k=0.06),
          Cone("neck1", (0, 0.32, 1.195), (0, 0.79, 1.290), 0.084, 0.068, 0.62, k=0.08),  # crest
          Cone("neck2", (0, 0.77, 1.290), (0, 1.02, 1.315), 0.068, 0.058, 0.75, k=0.05)]
    t = math.atan2(AXIS[2], AXIS[1])

    def on(s, d, x, r, tilt=0.0, k=0.02, sub=False, bone="head"):
        return Ell(bone, head(s, d, x), r, tilt=t + tilt, k=k, sub=sub)

    # ---- the face: a long bowed nose and a muzzle as broad and blunt as a mower
    m += [on(0.290, 0.008, 0.0, (0.050, 0.170, 0.036), k=0.030),
          on(0.062, 0.006, 0.036, (0.060, 0.060, 0.046), k=0.030),  # the poll that carries the horns
          on(0.455, -0.034, 0.024, (0.056, 0.074, 0.056), k=0.026),
          on(0.502, -0.034, 0.030, (0.048, 0.033, 0.042), k=0.018),
          on(0.480, -0.056, 0.036, (0.036, 0.048, 0.022), k=0.014),
          on(0.466, -0.002, 0.040, (0.024, 0.046, 0.026), tilt=0.30, k=0.013),
          on(0.462, -0.092, 0.018, (0.040, 0.044, 0.021), k=0.012, bone="jaw"),
          Ell("head", tuple(NOSTRIL + np.array((0.010, 0, 0))), (0.030, 0.034, 0.0150), tilt=t + 0.50, k=0.006, sub=True)]
    m += [Cone("jaw", a, b, 0.0070, 0.0070, k=0.003, sub=True) for a, b in zip(MOUTH[:-1], MOUTH[1:])]
    return m


def relief(p):
    """(metres) How far the skin at points of the body is pushed out: a zebra's muscles, and ribs that show."""
    q = np.stack([np.abs(p[:, 0]), p[:, 1], p[:, 2]], 1)
    side = sculpt.crooked(q, 0.022, 411)
    out = sculpt.lines(side, zebra.LINES[:9])
    slant = side[:, 0] + 0.22 * (side[:, 1] - 0.95)
    ribs = kit.smooth(-0.30, -0.16, slant) * kit.smooth(0.20, 0.10, slant) * kit.smooth(0.74, 0.84, side[:, 1]) * kit.smooth(1.12, 1.00, side[:, 1])
    out += np.sin(slant * 2 * np.pi / 0.064) * 0.0007 * ribs * (0.5 + 0.5 * kit.noise(q * 6.0, 413))
    out *= kit.smooth(0.030, 0.070, q[:, 0])
    out += kit.noise(q * 9.0, 415) * 0.0020 + kit.noise(q * 22.0, 416) * 0.0007
    rel = p - HEAD_TOP
    s, d = rel @ AXIS / LONGER, rel @ FACE
    here = on_head(p)
    face = sculpt.lines(np.stack([s, d], 1), zebra.FACE_LINES) * kit.smooth(0.020, 0.034, q[:, 0])
    face += kit.noise(q * 40.0, 417) * 0.0004
    face += kit.noise(q * np.array((60.0, 130.0, 130.0)), 418) * 0.0005 * kit.smooth(0.40, 0.46, s)
    out = out * (1 - here) + face * here
    return out * kit.smooth(0.10, 0.20, q[:, 2])


def on_head(p):
    """1 on the head, 0 behind it."""
    s = (p - HEAD_TOP) @ AXIS
    return kit.smooth(0.02, 0.10, s) * kit.smooth(0.99, 1.07, p[:, 1]) * kit.smooth(0.70, 0.78, p[:, 2])


def refine(v, faces):
    return sculpt.push(v, faces, relief)


# ---- pieces made on purpose ---------------------------------------------------------------------

def claws(front, side, n, small):
    """The buffalo's two claws, and behind them the dew claws, at a slender leg's size."""
    sole = np.array((FRONT if front else HIND)["sole"]) * (side, 1, 1)
    out = []
    for v, f in buffalo.hoof(front, side, n):
        out.append((sole + (v - sole) * ((0.64, 0.66, 0.74) if front else (0.68, 0.68, 0.74)), f))
    if not small:
        for v, f in buffalo.dew_claws(front, side, 6):
            out.append((sole + (v - sole) * (0.62, 0.62, 0.74) + (0, 0.0, 0.026), f))
    return out


def crest():
    """The top of the neck from between the horns to the withers, as (y, z)."""
    return [(1.052, 1.400), (1.000, 1.396), (0.90, 1.376), (0.78, 1.362), (0.66, 1.350), (0.54, 1.340), (0.42, 1.330)]


def along_line(line, count):
    line = np.array(line, float)
    far_ = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))])
    for i in range(count + 1):
        s = i / count * far_[-1]
        at = np.array([np.interp(s, far_, line[:, k]) for k in range(2)])
        ahead = np.array([np.interp(s + 0.05, far_, line[:, k]) - np.interp(s - 0.05, far_, line[:, k]) for k in range(2)])
        yield i / count, at, ahead / np.linalg.norm(ahead)


def mane(segments, top_at):
    """Long black hair that stands a little and falls over to the left side of the neck, its edge ragged."""
    rng = np.random.default_rng(19)
    rings = []
    for t, (y, z), ahead in along_line(crest(), segments):
        out = np.array((0.0, ahead[1], -ahead[0]))
        out = out if out[2] > 0 else -out
        y, z = top_at(y, z, out)
        p = np.array((0.0, y, z))
        big = float(np.interp(t, [0, 0.10, 0.35, 0.75, 0.92, 1.0], [0.35, 0.80, 1.0, 0.95, 0.55, 0.10]))
        torn = 1.0 + (rng.random() - 0.5) * (0.55 if segments > 20 else 0.2)
        back = np.array((0.0, -0.03, 0.0)) * big * rng.random()
        x = np.array((1.0, 0, 0))
        rings.append(np.array([p + x * 0.016 - out * 0.014, p + x * 0.020 * big + out * 0.046 * big,
                               p - x * 0.006 + out * 0.062 * big, p - x * 0.050 * big + out * 0.034 * big + back * 0.5,
                               p - x * (0.030 + 0.062 * big) - out * 0.135 * big * torn + back, p - x * 0.030 - out * 0.020]))
    return kit.loft(rings)


def beard_line():
    return [(1.055, 1.090), (0.97, 1.082), (0.88, 1.062), (0.78, 1.032), (0.68, 0.975), (0.60, 0.900)]


def beard(segments):
    """The pale fringe hanging from the throat down to the breast."""
    rng = np.random.default_rng(23)
    rings = []
    for t, (y, z), ahead in along_line(beard_line(), segments):
        long = float(np.interp(t, [0, 0.12, 0.40, 0.80, 1.0], [0.035, 0.105, 0.140, 0.110, 0.02]))
        long *= 1.0 + (rng.random() - 0.5) * (0.60 if segments > 20 else 0.2)
        wide = float(np.interp(t, [0, 0.2, 0.8, 1.0], [0.018, 0.030, 0.026, 0.008]))
        sway = (rng.random() - 0.5) * 0.014
        p = np.array((0.0, y, z + 0.02))
        down = np.array((sway, -0.018, -long - 0.02))
        x = np.array((1.0, 0, 0))
        rings.append(np.array([p + x * wide, p + x * wide * 0.75 + down * 0.5, p + x * 0.004 + down, p - x * 0.004 + down,
                               p - x * wide * 0.75 + down * 0.5, p - x * wide]))
    return kit.loft(rings)


# ---- how the pieces are made, worn and measured -------------------------------------------------

def parts(mid, top):
    out = []
    for side in (-1, 1):
        out.append(("ear",) + zebra.ear(side, 4 if mid else 11, 8 if mid else 16))
        out.append(("eye",) + zebra.eye(side, 6 if mid else 14))
        out.append(("lid",) + zebra.upper_lid(side, 4 if mid else 10, 6 if mid else 10))
        out.append(("rim",) + zebra.lid(side, False, 4 if mid else 10, 4 if mid else 6))
        out.append(("horn",) + buffalo.horn(side, 16 if mid else 60, 7 if mid else 18))
        for front in (True, False):
            out += [("hoof",) + h for h in claws(front, side, 6 if mid else 12, mid)]
    out.append(("mane",) + mane(14 if mid else 90, top))
    out.append(("beard",) + beard(12 if mid else 70))
    out.append(("tail",) + zebra.tail(6 if mid else 22, 6 if mid else 12))
    return out


def weigh(part, at):
    x, y, z = at
    side = "_R" if x > 0 else "_L"
    if part == "horn":
        return [("head", 1.0)]
    if part == "ear":
        k = float(kit.smooth(0.0, 0.05, abs(x) - EAR_BASE[0]))
        return [("ear" + side, k), ("head", 1 - k)]
    if part == "hoof":
        return [(("pastern_" if z > 0.105 else "hoof_") + ("f" if y > 0 else "h") + side, 1.0)]
    if part in ("mane", "beard"):
        return None
    return zebra.weigh(part, at)


def unwrap_boost(verts):
    """Head and lower legs made bigger, so that they get more texels."""
    big = verts.copy()
    nose = kit.smooth(1.02, 1.12, verts[:, 1]) * kit.smooth(0.70, 0.80, verts[:, 2])
    big += (verts - np.array((0, 1.20, 1.15))) * (nose * 0.9)[:, None]
    low = kit.smooth(0.65, 0.50, verts[:, 2]) * (np.abs(verts[:, 1]) > 0.35)
    big[:, :2] += (verts[:, :2] - np.stack([np.sign(verts[:, 0]) * 0.12, np.where(verts[:, 1] > 0, 0.49, -0.6)], 1)) * (low * 0.35)[:, None]
    return big


def dense_places(verts):
    keep = on_head(verts) * 0.75
    for c in (EYE, tuple(NOSTRIL), head(0.47, -0.070, 0.05)):
        d = np.linalg.norm(verts * np.where(verts[:, :1] < 0, (-1, 1, 1), (1, 1, 1)) - c, axis=1)
        keep = np.maximum(keep, kit.smooth(0.09, 0.035, d))
    return np.maximum(keep, kit.smooth(0.85, 0.5, verts[:, 2]) * 0.3)


def measure(v, no_tail):
    trunk = v[(v[:, 1] > 0.10) & (v[:, 1] < 0.34)]  # behind the mane
    return {"shoulder_height": float(trunk[:, 2].max()), "body_length": float(no_tail[:, 1].max() - no_tail[:, 1].min()),
            "head_length": float(((v - HEAD_TOP) @ AXIS)[v[:, 1] > 1.2].max())}


def sizes(v):
    out = {k: round(n, 3) for k, n in measure(v, v).items()}
    out["belly_height"] = round(float(v[(np.abs(v[:, 0]) < 0.05) & (np.abs(v[:, 1]) < 0.15)][:, 2].min()), 3)
    return out


# ---- the far levels ------------------------------------------------------------------------------

TRUNK = [(-0.76, 0.88, 1.06, 0.07), (-0.66, 0.76, 1.19, 0.19), (-0.47, 0.71, 1.24, 0.235), (-0.22, 0.66, 1.25, 0.245),
         (0.05, 0.62, 1.30, 0.260), (0.32, 0.64, 1.35, 0.240), (0.56, 0.72, 1.33, 0.18), (0.70, 0.84, 1.24, 0.10)]
NECK = [(0.50, 1.10, 0.23, 0.14), (0.78, 1.19, 0.17, 0.095), (0.98, 1.24, 0.13, 0.080), (1.08, 1.24, 0.13, 0.090),
        (1.18, 1.12, 0.10, 0.075), (1.27, 1.01, 0.080, 0.062), (1.34, 0.91, 0.062, 0.070)]


def _hair():
    """The mane and the beard as two thin slabs, dark above and pale below."""
    top = [np.array([(0.030, y, z - 0.02), (0.0, y, z + 0.06), (-0.085, y - 0.02, z - 0.09)]) for y, z in (crest()[i] for i in (0, 2, 4, 6))]
    low = [np.array([(0.026, y, z + 0.02), (-0.026, y, z + 0.02), (0.0, y - 0.015, z - (0.12 if 0 < i < 5 else 0.03))])
           for i, (y, z) in ((i, beard_line()[i]) for i in (0, 2, 4, 5))]
    return [far.triangle_caps(top), far.triangle_caps(low)]


def far_pieces(level):
    near = level == "far"
    use = range(8) if near else (1, 3, 6)
    pieces = [kit.loft([far.ring(y, (lo + hi) / 2, (hi - lo) / 2, w, 11 if near else 5) for y, lo, hi, w in (TRUNK[i] for i in use)])]
    tilts = (0.35, 0.25, 0.1, -0.65, -0.9, -0.95, -0.98)
    use = range(7) if near else (0, 3, 6)
    pieces.append(kit.loft([far.ring(NECK[i][0], NECK[i][1], NECK[i][2], NECK[i][3], 10 if near else 4, tilts[i]) for i in use]))
    if near:
        pieces.append(kit.loft(buffalo._horns((0, 2, 4, 5, 6, 8), 5)))
    else:
        pieces.append(far.triangle_caps(buffalo._horns((2, 5, 8), 3)))
    pieces += _hair() if near else []
    for side in (-1, 1):
        for front in (True, False):
            leg = zebra._leg(front, side, level, 6 if near else 3)
            pieces.append(kit.loft(leg) if near else far.triangle_caps(leg))
        if near:
            pieces.append(kit.loft(zebra._ear_far(side, 4)))
    tail = ((-0.72, 1.10, 0.045), (-0.86, 0.80, 0.030), (-0.88, 0.58, 0.060), (-0.875, 0.36, 0.012)) if near else ((-0.72, 1.10, 0.05), (-0.88, 0.42, 0.06))
    pieces.append(kit.loft(zebra._tail_far(tail, 6)) if near else far.triangle_caps(zebra._tail_far(tail, 3)))
    return pieces
