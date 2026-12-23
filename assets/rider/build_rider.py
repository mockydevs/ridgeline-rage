"""Builds the off-road rider and exports assets/rider/rider.glb.

    blender --background --factory-startup --python assets/rider/build_rider.py

Blender space here: +X is the rider's right, +Y is forward, +Z is up. The glTF exporter turns that
into Godot's -Z forward, +Y up. Everything is generated, so the file rebuilds from nothing.

Soft garments are signed distance fields turned into a surface, creased, then decimated per level.
Hard gear is projected onto those same fields, so it sits on the body instead of floating near it.
Skin weights come from one function of position, shared by a garment and whatever is worn over it.
"""
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "rider.glb")
TARGETS = [35000, 12000, 3000]
UV_PER_METRE = 4.0

# --------------------------------------------------------------------------------------------
# Skeleton (left side mirrors right)

HAND_Z = 1.44
WRIST_X = 0.735
ELBOW_X = 0.475
SHOULDER_X = 0.180
HIP_X = 0.095
HIP_Z = 0.945
KNEE_Z = 0.515
ANKLE_Z = 0.115

# name: (metacarpal/base, joint, joint, tip), radius at each
FINGERS = {
    "Index": ([(0.822, 0.027, 1.440), (0.855, 0.030, 1.439), (0.878, 0.032, 1.437), (0.897, 0.033, 1.435)],
              [0.0115, 0.0102, 0.0094, 0.0084]),
    "Middle": ([(0.826, 0.005, 1.441), (0.862, 0.006, 1.440), (0.887, 0.0065, 1.438), (0.908, 0.007, 1.436)],
               [0.0117, 0.0104, 0.0095, 0.0085]),
    "Ring": ([(0.822, -0.017, 1.440), (0.855, -0.020, 1.439), (0.879, -0.022, 1.437), (0.899, -0.024, 1.435)],
             [0.0113, 0.0100, 0.0092, 0.0083]),
    "Little": ([(0.814, -0.038, 1.438), (0.841, -0.044, 1.437), (0.860, -0.048, 1.435), (0.876, -0.052, 1.433)],
               [0.0103, 0.0090, 0.0083, 0.0076]),
    "Thumb": ([(0.752, 0.022, 1.431), (0.785, 0.050, 1.426), (0.813, 0.066, 1.424), (0.838, 0.077, 1.423)],
              [0.0190, 0.0140, 0.0115, 0.0092]),
}
FINGER_SEGMENTS = {"Thumb": ["ThumbMetacarpal", "ThumbProximal", "ThumbDistal"]}
for _f in ("Index", "Middle", "Ring", "Little"):
    FINGER_SEGMENTS[_f] = [_f + "Proximal", _f + "Intermediate", _f + "Distal"]


def bone_table():
    """(name, head, tail, parent) for every bone."""
    bones = [
        ("Hips", (0, 0, 0.975), (0, 0, 1.08), None),
        ("Spine", (0, -0.004, 1.08), (0, -0.008, 1.20), "Hips"),
        ("Chest", (0, -0.008, 1.20), (0, -0.012, 1.32), "Spine"),
        ("UpperChest", (0, -0.012, 1.32), (0, -0.018, 1.495), "Chest"),
        ("Neck", (0, -0.018, 1.495), (0, -0.002, 1.60), "UpperChest"),
        ("Head", (0, -0.002, 1.60), (0, -0.002, 1.78), "Neck"),
    ]
    for side, s in (("Left", -1.0), ("Right", 1.0)):
        def p(x, y, z):
            return (s * x, y, z)
        bones += [
            (side + "Shoulder", p(0.025, -0.012, 1.440), p(SHOULDER_X, -0.015, HAND_Z), "UpperChest"),
            (side + "UpperArm", p(SHOULDER_X, -0.015, HAND_Z), p(ELBOW_X, -0.020, HAND_Z), side + "Shoulder"),
            (side + "LowerArm", p(ELBOW_X, -0.020, HAND_Z), p(WRIST_X, -0.004, HAND_Z), side + "UpperArm"),
            (side + "Hand", p(WRIST_X, -0.004, HAND_Z), p(0.822, -0.002, HAND_Z), side + "LowerArm"),
            (side + "UpperLeg", p(HIP_X, 0.0, HIP_Z), p(HIP_X, 0.016, KNEE_Z), "Hips"),
            (side + "LowerLeg", p(HIP_X, 0.016, KNEE_Z), p(HIP_X, -0.022, ANKLE_Z), side + "UpperLeg"),
            (side + "Foot", p(HIP_X, -0.022, ANKLE_Z), p(HIP_X, 0.105, 0.040), side + "LowerLeg"),
            (side + "Toes", p(HIP_X, 0.105, 0.040), p(HIP_X, 0.190, 0.038), side + "Foot"),
        ]
        for finger, (pts, _r) in FINGERS.items():
            parent = side + "Hand"
            for i, seg in enumerate(FINGER_SEGMENTS[finger]):
                bones.append((side + seg, p(*pts[i]), p(*pts[i + 1]), parent))
                parent = side + seg
    return bones


# --------------------------------------------------------------------------------------------
# Signed distance fields (numpy, points are N x 3)

def smin(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
    return b + (a - b) * h - k * h * (1.0 - h)


def smax(a, b, k):
    return -smin(-a, -b, k)


def smooth01(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def cone(p, a, b, ra, rb):
    a = np.asarray(a, float)
    ab = np.asarray(b, float) - a
    t = np.clip((p - a) @ ab / (ab @ ab), 0.0, 1.0)
    return np.linalg.norm(p - a - t[:, None] * ab, axis=1) - (ra + (rb - ra) * t)


def ellipsoid(p, c, r):
    q = (p - np.asarray(c, float)) / np.asarray(r, float)
    k0 = np.linalg.norm(q, axis=1)
    k1 = np.linalg.norm(q / np.asarray(r, float), axis=1)
    return k0 * (k0 - 1.0) / np.maximum(k1, 1e-9)


def monotone_interp(x, xs, ys):
    """Smooth (Catmull-Rom) interpolation through stations, held flat past the ends."""
    xs = np.asarray(xs, float)
    ys = np.asarray(ys, float)
    m = np.gradient(ys, xs)
    xc = np.clip(x, xs[0], xs[-1])
    i = np.clip(np.searchsorted(xs, xc, side="right") - 1, 0, len(xs) - 2)
    h = xs[i + 1] - xs[i]
    t = (xc - xs[i]) / h
    t2, t3 = t * t, t * t * t
    return ((2 * t3 - 3 * t2 + 1) * ys[i] + (t3 - 2 * t2 + t) * h * m[i]
            + (-2 * t3 + 3 * t2) * ys[i + 1] + (t3 - t2) * h * m[i + 1])


def loft(p, axis, stations, k=0.02, power=2.0):
    """Body of superellipse sections along an axis.

    stations: (along, centre_u, centre_v, radius_u, radius_v_positive, radius_v_negative), where
    (u, v) are the two other axes in order.
    """
    st = np.asarray(stations, float)
    u_axis, v_axis = [i for i in range(3) if i != axis]
    s = p[:, axis]
    cu, cv, ru, rp, rn = [monotone_interp(s, st[:, 0], st[:, j]) for j in range(1, 6)]
    du = p[:, u_axis] - cu
    dv = p[:, v_axis] - cv
    rv = np.where(dv >= 0, rp, rn)
    q = (np.abs(du / ru) ** power + np.abs(dv / rv) ** power) ** (1.0 / power)
    d = (q - 1.0) * np.minimum(ru, rv)
    cap = np.maximum(st[0, 0] - s, s - st[-1, 0])
    return smax(d, cap, k)


def mirrored(p):
    q = p.copy()
    q[:, 0] = np.abs(q[:, 0])
    return q


TORSO_STATIONS = [
    # z, cx, cy, half width, front depth, back depth
    (0.985, 0, 0.000, 0.152, 0.104, 0.108),
    (1.040, 0, 0.000, 0.140, 0.101, 0.096),
    (1.100, 0, -0.002, 0.135, 0.098, 0.090),
    (1.180, 0, -0.004, 0.145, 0.108, 0.098),
    (1.260, 0, -0.008, 0.163, 0.126, 0.112),
    (1.340, 0, -0.010, 0.174, 0.132, 0.120),
    (1.410, 0, -0.012, 0.172, 0.118, 0.116),
    (1.455, 0, -0.016, 0.150, 0.096, 0.100),
    (1.490, 0, -0.018, 0.102, 0.074, 0.080),
    (1.520, 0, -0.016, 0.062, 0.062, 0.064),
]
ARM_STATIONS = [
    # x, cy, cz, half depth, half height up, half height down
    (0.150, -0.014, 1.425, 0.062, 0.066, 0.074),
    (0.205, -0.014, 1.434, 0.064, 0.066, 0.066),
    (0.290, -0.014, 1.440, 0.056, 0.055, 0.058),
    (0.385, -0.016, 1.440, 0.050, 0.049, 0.052),
    (0.475, -0.017, 1.440, 0.049, 0.047, 0.052),
    (0.545, -0.010, 1.440, 0.051, 0.048, 0.052),
    (0.635, -0.007, 1.440, 0.042, 0.038, 0.040),
    (0.705, -0.004, 1.440, 0.031, 0.027, 0.028),
    (0.760, -0.004, 1.440, 0.028, 0.022, 0.022),
]
LEG_STATIONS = [
    # z, cx, cy, half width, front depth, back depth
    (0.250, 0.095, -0.012, 0.048, 0.050, 0.052),
    (0.340, 0.095, -0.006, 0.054, 0.050, 0.066),
    (0.430, 0.095, 0.006, 0.055, 0.053, 0.068),
    (0.515, 0.095, 0.014, 0.060, 0.062, 0.058),
    (0.580, 0.095, 0.010, 0.064, 0.066, 0.065),
    (0.700, 0.095, 0.004, 0.077, 0.080, 0.079),
    (0.820, 0.094, -0.002, 0.088, 0.091, 0.093),
    (0.920, 0.090, -0.008, 0.090, 0.092, 0.104),
    (0.975, 0.084, -0.010, 0.078, 0.080, 0.094),
]
HIPS_STATIONS = [
    (0.870, 0, -0.006, 0.090, 0.070, 0.085),
    (0.920, 0, -0.008, 0.166, 0.100, 0.122),
    (0.975, 0, -0.006, 0.164, 0.110, 0.122),
    (1.030, 0, 0.000, 0.150, 0.110, 0.106),
    (1.075, 0, -0.002, 0.143, 0.106, 0.098),
]


def sdf_torso(p):
    d = loft(p, 2, TORSO_STATIONS, k=0.02, power=2.35)
    m = mirrored(p)
    d = smin(d, cone(m, (0.035, -0.022, 1.485), (0.182, -0.018, 1.447), 0.052, 0.052), 0.045)
    return d


def sdf_arms(p):
    m = mirrored(p)
    d = loft(m, 0, ARM_STATIONS, k=0.02)
    return smin(d, ellipsoid(m, (0.195, -0.014, 1.437), (0.075, 0.068, 0.066)), 0.03)


def sdf_jersey(p):
    d = smin(sdf_torso(p), sdf_arms(p), 0.045)
    return smax(d, 0.985 - p[:, 2], 0.01)


def sdf_legs(p):
    return loft(mirrored(p), 2, LEG_STATIONS, k=0.02)


def sdf_trousers(p):
    d = smin(loft(p, 2, HIPS_STATIONS, k=0.012, power=2.3), sdf_legs(p), 0.035)
    return smax(d, p[:, 2] - 1.072, 0.008)


def sdf_boot_one(m):
    shaft = loft(m, 2, [
        (0.070, 0.095, -0.022, 0.054, 0.060, 0.064),
        (0.130, 0.095, -0.018, 0.055, 0.066, 0.064),
        (0.200, 0.095, -0.016, 0.058, 0.064, 0.066),
        (0.300, 0.095, -0.006, 0.066, 0.066, 0.076),
        (0.400, 0.095, 0.004, 0.069, 0.069, 0.080),
        (0.458, 0.095, 0.009, 0.070, 0.074, 0.079)], k=0.006, power=2.3)
    foot = loft(m, 1, [
        # y, cx, cz, half width, up, down
        (-0.098, 0.095, 0.075, 0.034, 0.048, 0.050),
        (-0.070, 0.095, 0.082, 0.052, 0.070, 0.060),
        (-0.010, 0.095, 0.078, 0.055, 0.074, 0.056),
        (0.055, 0.095, 0.064, 0.056, 0.056, 0.042),
        (0.120, 0.095, 0.055, 0.057, 0.040, 0.033),
        (0.175, 0.095, 0.050, 0.051, 0.033, 0.028),
        (0.200, 0.095, 0.048, 0.032, 0.022, 0.022)], k=0.02, power=2.5)
    return smax(smin(shaft, foot, 0.025), 0.028 - m[:, 2], 0.005)


def sdf_boots(p):
    return sdf_boot_one(mirrored(p))


def sdf_glove(p):
    """Right glove."""
    palm = loft(p, 0, [
        (0.722, -0.003, 1.440, 0.028, 0.022, 0.022),
        (0.750, 0.000, 1.440, 0.036, 0.022, 0.022),
        (0.790, -0.003, 1.440, 0.046, 0.018, 0.018),
        (0.822, -0.005, 1.440, 0.046, 0.0145, 0.0145),
        (0.834, -0.005, 1.440, 0.040, 0.011, 0.011)], k=0.01, power=2.6)
    fingers = None
    thumb = None
    for name, (pts, radii) in FINGERS.items():
        d = None
        for i in range(3):
            c = cone(p, pts[i], pts[i + 1], radii[i], radii[i + 1])
            d = c if d is None else smin(d, c, 0.004)
        if name == "Thumb":
            thumb = d
        else:
            # Hard union between fingers so they never web together.
            fingers = d if fingers is None else np.minimum(fingers, d)
    d = smin(palm, fingers, 0.006)
    d = smin(d, thumb, 0.013)
    cuff = loft(p, 0, [
        (0.668, -0.006, 1.440, 0.042, 0.038, 0.040),
        (0.700, -0.004, 1.440, 0.035, 0.031, 0.032),
        (0.740, -0.003, 1.440, 0.033, 0.026, 0.026)], k=0.004)
    return smin(d, cuff, 0.008)


# --------------------------------------------------------------------------------------------
# Surface nets

def surface_nets(sdf, lo, hi, voxel):
    lo = np.asarray(lo, float)
    n = np.ceil((np.asarray(hi) - lo) / voxel).astype(int) + 1
    axes = [lo[i] + voxel * np.arange(n[i]) for i in range(3)]
    f = np.empty(n, np.float32)
    yy, zz = np.meshgrid(axes[1], axes[2], indexing="ij")
    slab = np.empty((yy.size, 3))
    slab[:, 1], slab[:, 2] = yy.ravel(), zz.ravel()
    for i in range(n[0]):
        slab[:, 0] = axes[0][i]
        f[i] = sdf(slab).reshape(n[1], n[2])
    inside = f < 0
    cells = tuple(n - 1)
    acc = np.zeros(cells + (3,))
    count = np.zeros(cells)
    for axis in range(3):
        u, v = [i for i in range(3) if i != axis]
        lo_s = [slice(None)] * 3
        hi_s = [slice(None)] * 3
        lo_s[axis], hi_s[axis] = slice(0, -1), slice(1, None)
        a, b = f[tuple(lo_s)], f[tuple(hi_s)]
        cross = inside[tuple(lo_s)] != inside[tuple(hi_s)]
        ix = np.nonzero(cross)
        t = a[ix] / (a[ix] - b[ix])
        pt = np.stack([lo[i] + voxel * ix[i] for i in range(3)], axis=1)
        pt[:, axis] += t * voxel
        for du in (0, 1):
            for dv in (0, 1):
                c = [ix[0].copy(), ix[1].copy(), ix[2].copy()]
                c[u] = c[u] - du
                c[v] = c[v] - dv
                ok = (c[u] >= 0) & (c[u] < cells[u]) & (c[v] >= 0) & (c[v] < cells[v])
                sel = tuple(x[ok] for x in c)
                np.add.at(acc, sel, pt[ok])
                np.add.at(count, sel, 1)
    used = count > 0
    index = -np.ones(cells, int)
    index[used] = np.arange(used.sum())
    verts = acc[used] / count[used][:, None]
    faces = []
    for axis in range(3):
        u, v = (axis + 1) % 3, (axis + 2) % 3
        lo_s = [slice(None)] * 3
        hi_s = [slice(None)] * 3
        lo_s[axis], hi_s[axis] = slice(0, -1), slice(1, None)
        cross = inside[tuple(lo_s)] != inside[tuple(hi_s)]
        ix = np.nonzero(cross)
        keep = (ix[u] > 0) & (ix[u] < cells[u]) & (ix[v] > 0) & (ix[v] < cells[v])
        ix = [x[keep] for x in ix]
        quad = []
        for du, dv in ((1, 1), (0, 1), (0, 0), (1, 0)):
            c = [ix[0].copy(), ix[1].copy(), ix[2].copy()]
            c[u] = c[u] - du
            c[v] = c[v] - dv
            quad.append(index[tuple(c)])
        q = np.stack(quad, axis=1)
        flip = ~inside[tuple(ix)]
        q[flip] = q[flip][:, ::-1]
        faces.append(q)
    return verts, np.concatenate(faces)


# --------------------------------------------------------------------------------------------
# Noise and creases

_rng = np.random.default_rng(7)
_noise = _rng.random((64, 64, 64)) * 2.0 - 1.0


def vnoise(p, scale):
    q = p * scale
    i = np.floor(q).astype(int)
    t = q - i
    t = t * t * (3 - 2 * t)
    out = 0.0
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                w = ((t[:, 0] if dx else 1 - t[:, 0]) * (t[:, 1] if dy else 1 - t[:, 1])
                     * (t[:, 2] if dz else 1 - t[:, 2]))
                out = out + w * _noise[(i[:, 0] + dx) % 64, (i[:, 1] + dy) % 64, (i[:, 2] + dz) % 64]
    return out


def gauss(x, c, w):
    return np.exp(-((x - c) / w) ** 2)


def ridges(phase):
    """Fold profile: broad soft ridge, narrow valley."""
    s = 0.5 + 0.5 * np.sin(phase)
    return np.sqrt(s) - 0.64


def folds_jersey(p):
    x, y, z = np.abs(p[:, 0]), p[:, 1], p[:, 2]
    n1, n2 = vnoise(p, 14.0), vnoise(p + 3.1, 23.0)
    arm = smooth01(0.21, 0.27, x)
    torso = 1.0 - arm
    around = np.arctan2(z - HAND_Z, y + 0.016)
    inner = 0.55 + 0.45 * np.clip((y + 0.016) / 0.05, -1, 1)
    d = arm * gauss(x, ELBOW_X, 0.075) * 0.0085 * inner * ridges(x * 2 * math.pi / 0.038 + 1.3 * np.sin(around) + 2.6 * n1)
    d += arm * gauss(x, 0.645, 0.055) * 0.0050 * ridges(x * 2 * math.pi / 0.030 + 0.9 * np.cos(around) + 3.0 * n2)
    d += arm * gauss(x, 0.305, 0.06) * 0.0050 * ridges((x + 0.035 * np.sin(around)) * 2 * math.pi / 0.05 + 2.2 * n1)
    # Drape from the armpit across the chest and back.
    pit = gauss(x, 0.165, 0.075) * gauss(z, 1.355, 0.085)
    d += pit * 0.0085 * ridges((z - 0.75 * x) * 2 * math.pi / 0.048 + 2.5 * n1)
    # Gathered at the waist, above the belt.
    waist = torso * gauss(z, 1.09, 0.065)
    d += waist * 0.0085 * ridges(z * 2 * math.pi / 0.040 + 3.2 * n1 + 14.0 * np.abs(x) * np.sign(y))
    d += 0.0028 * vnoise(p, 18.0) + 0.0012 * vnoise(p, 46.0)
    return d


def folds_trousers(p):
    x, y, z = np.abs(p[:, 0]), p[:, 1], p[:, 2]
    n1, n2 = vnoise(p + 1.7, 14.0), vnoise(p + 5.2, 25.0)
    back = smooth01(0.03, -0.035, y)
    d = gauss(z, KNEE_Z, 0.07) * (0.003 + 0.0075 * back) * ridges(z * 2 * math.pi / 0.036 + 2.8 * n1 + 9.0 * (x - HIP_X))
    d += gauss(z, 0.475, 0.04) * 0.0055 * ridges(z * 2 * math.pi / 0.028 + 3.0 * n2)
    crotch = gauss(z, 0.875, 0.075) * gauss(x, 0.07, 0.085)
    d += crotch * 0.0090 * ridges((z + 0.80 * x) * 2 * math.pi / 0.046 + 2.2 * n1)
    d += gauss(z, 0.66, 0.11) * 0.0035 * ridges((z - 0.55 * x) * 2 * math.pi / 0.085 + 2.0 * n1)
    d += 0.0028 * vnoise(p, 17.0) + 0.0012 * vnoise(p, 44.0)
    return d


def no_folds(p):
    return np.zeros(len(p))


# --------------------------------------------------------------------------------------------
# Skin weights

BONES = [b[0] for b in bone_table()]
BI = {n: i for i, n in enumerate(BONES)}


def w_torso(p):
    """Spine chain by height."""
    z = p[:, 2]
    w = np.zeros((len(p), len(BONES)))
    a = smooth01(1.04, 1.13, z)
    b = smooth01(1.15, 1.25, z)
    c = smooth01(1.27, 1.37, z)
    n = smooth01(1.485, 1.545, z)
    w[:, BI["Hips"]] = 1 - a
    w[:, BI["Spine"]] = a * (1 - b)
    w[:, BI["Chest"]] = b * (1 - c)
    w[:, BI["UpperChest"]] = c * (1 - n)
    w[:, BI["Neck"]] = c * n
    return w


def w_upper(p):
    """Torso, shoulders and arms."""
    ax, z = np.abs(p[:, 0]), p[:, 2]
    w = w_torso(p)
    # How far out along the arm; reaches further in under the armpit than over the shoulder.
    lean = (1.44 - z) * 0.25
    arm = smooth01(0.125, 0.262, ax - lean) * smooth01(1.27, 1.34, z + 0.6 * np.maximum(ax - 0.2, 0))
    clav = smooth01(0.035, 0.15, ax) * smooth01(1.33, 1.44, z) * 0.75
    elbow = smooth01(ELBOW_X - 0.060, ELBOW_X + 0.060, ax)
    wrist = smooth01(WRIST_X - 0.045, WRIST_X + 0.020, ax)
    for side, mask in (("Left", p[:, 0] < 0), ("Right", p[:, 0] >= 0)):
        m = mask.astype(float)
        for bone in ("Spine", "Chest", "UpperChest", "Neck", "Hips"):
            w[mask, BI[bone]] *= (1 - arm[mask]) * (1 - clav[mask])
        w[:, BI[side + "Shoulder"]] = m * clav * (1 - arm)
        w[:, BI[side + "UpperArm"]] = m * arm * (1 - elbow)
        w[:, BI[side + "LowerArm"]] = m * arm * elbow * (1 - wrist)
        w[:, BI[side + "Hand"]] = m * arm * elbow * wrist
    return w


def w_lower(p):
    """Hips and legs."""
    x, z = p[:, 0], p[:, 2]
    w = np.zeros((len(p), len(BONES)))
    hips_up = w_torso(p)
    # The thigh takes over lower down on the inside than on the outside, like a groin crease.
    edge = 0.945 - 0.07 * (1 - smooth01(0.02, 0.10, np.abs(x)))
    leg = smooth01(edge + 0.085, edge - 0.075, z)
    right = smooth01(-0.035, 0.035, x)
    knee = smooth01(KNEE_Z + 0.065, KNEE_Z - 0.065, z)
    ankle = smooth01(0.175, 0.095, z)
    toe = smooth01(0.085, 0.130, p[:, 1]) * smooth01(0.15, 0.09, z)
    w += hips_up * (1 - leg)[:, None]
    for side, m in (("Left", 1 - right), ("Right", right)):
        base = leg * m
        w[:, BI[side + "UpperLeg"]] = base * (1 - knee)
        w[:, BI[side + "LowerLeg"]] = base * knee * (1 - ankle)
        w[:, BI[side + "Foot"]] = base * knee * ankle * (1 - toe)
        w[:, BI[side + "Toes"]] = base * knee * ankle * toe
    return w


def w_glove_side(p, side):
    """Weights for a glove given points mirrored onto the right hand."""
    w = np.zeros((len(p), len(BONES)))
    names = list(FINGERS)
    dist = np.zeros((len(p), len(names)))
    for k, name in enumerate(names):
        pts, radii = FINGERS[name]
        dist[:, k] = np.min([cone(p, pts[i], pts[i + 1], radii[i], radii[i + 1]) for i in range(3)], axis=0)
    nearest = np.argmin(dist, axis=1)
    for k, name in enumerate(names):
        pts = np.asarray(FINGERS[name][0])
        sel = nearest == k
        q = p[sel]
        if not len(q):
            continue
        # Arc position along the finger chain.
        best = np.full(len(q), 1e9)
        arc = np.zeros(len(q))
        start = 0.0
        lengths = []
        for i in range(3):
            a, ab = pts[i], pts[i + 1] - pts[i]
            L = np.linalg.norm(ab)
            t = (q - a) @ ab / (ab @ ab)
            tc = np.clip(t, 0, 1)
            d = np.linalg.norm(q - a - tc[:, None] * ab, axis=1)
            tt = np.where((i == 0) & (t < 0), t, tc)
            closer = d < best
            arc[closer] = start + tt[closer] * L
            best = np.minimum(best, d)
            lengths.append(L)
            start += L
        j1, j2 = lengths[0], lengths[0] + lengths[1]
        a = smooth01(-0.010, 0.010, arc)
        b = smooth01(j1 - 0.008, j1 + 0.008, arc)
        c = smooth01(j2 - 0.007, j2 + 0.007, arc)
        seg = [side + s for s in FINGER_SEGMENTS[name]]
        rows = np.nonzero(sel)[0]
        w[rows, BI[side + "Hand"]] = 1 - a
        w[rows, BI[seg[0]]] = a * (1 - b)
        w[rows, BI[seg[1]]] = a * b * (1 - c)
        w[rows, BI[seg[2]]] = a * b * c
    wrist = smooth01(WRIST_X - 0.045, WRIST_X + 0.020, p[:, 0])
    w *= wrist[:, None]
    w[:, BI[side + "LowerArm"]] = 1 - wrist
    return w


def w_gloves(p):
    m = mirrored(p)
    left = w_glove_side(m, "Left")
    right = w_glove_side(m, "Right")
    return np.where((p[:, 0] < 0)[:, None], left, right)


def w_bone(name):
    def fn(p):
        w = np.zeros((len(p), len(BONES)))
        w[:, BI[name]] = 1
        return w
    return fn


def w_neck(p):
    w = np.zeros((len(p), len(BONES)))
    a = smooth01(1.47, 1.53, p[:, 2])
    b = smooth01(1.56, 1.62, p[:, 2])
    w[:, BI["UpperChest"]] = 1 - a
    w[:, BI["Neck"]] = a * (1 - b)
    w[:, BI["Head"]] = a * b
    return w


# --------------------------------------------------------------------------------------------
# Parts: a piece is (verts, faces, material per face, weights, uv per face corner, ao per vert)

class Piece:
    def __init__(self, verts, faces, mats, weight_fn, uvs=None, smooth_angle=60.0, ao=True, weight_points=None):
        self.verts = np.asarray(verts, float)
        self.faces = [list(f) for f in faces]
        self.mats = [mats] * len(self.faces) if isinstance(mats, str) else list(mats)
        self.weights = weight_fn(self.verts if weight_points is None else weight_points)
        self.uvs = uvs
        self.smooth_angle = smooth_angle
        self.use_ao = ao
        self.shade = np.ones(len(self.verts))


def mesh_object(name, verts, faces):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], [list(map(int, f)) for f in faces])
    me.update()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def decimate(verts, faces, target):
    ob = mesh_object("tmp", verts, faces)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bm.to_mesh(ob.data)
    have = len(bm.faces)
    bm.free()
    if have > target:
        mod = ob.modifiers.new("d", "DECIMATE")
        mod.ratio = target / have
        dg = bpy.context.evaluated_depsgraph_get()
        me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    else:
        me = ob.data.copy()
    v = np.empty(len(me.vertices) * 3, np.float32)
    me.vertices.foreach_get("co", v)
    f = [list(poly.vertices) for poly in me.polygons]
    bpy.data.objects.remove(ob)
    return v.reshape(-1, 3).astype(float), f


class Garment:
    """A soft part: dense creased surface built once, then cut down for each level."""

    def __init__(self, sdf, lo, hi, voxel, folds, smooth=2):
        self.sdf = sdf
        v, f = surface_nets(sdf, lo, hi, voxel)
        # Relax the grid stair-stepping before creasing.
        edges = np.concatenate([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 3]], f[:, [3, 0]]])
        deg = np.bincount(edges[:, 0], minlength=len(v)) + np.bincount(edges[:, 1], minlength=len(v))
        for _ in range(smooth):
            acc = np.zeros_like(v)
            np.add.at(acc, edges[:, 0], v[edges[:, 1]])
            np.add.at(acc, edges[:, 1], v[edges[:, 0]])
            v = v + 0.6 * (acc / deg[:, None] - v)
        n = sdf_normals(sdf, v)
        self.folds = folds
        self.base = v
        self.verts = v + n * folds(v)[:, None]
        self.faces = f
        self.bvh = None

    def level(self, target):
        return decimate(self.verts, self.faces, target)


def sdf_normals(sdf, p, h=0.002):
    g = np.stack([sdf(p + np.eye(3)[i] * h) - sdf(p - np.eye(3)[i] * h) for i in range(3)], axis=1)
    return g / np.maximum(np.linalg.norm(g, axis=1), 1e-9)[:, None]


def cut(verts, faces, planes):
    """Splits faces along planes so colour panels get straight edges.

    planes: (point, normal, mask) with mask(centres) choosing which faces the cut may touch.
    """
    bm = bmesh.new()
    vs = [bm.verts.new(v) for v in verts]
    for f in faces:
        try:
            bm.faces.new([vs[i] for i in f])
        except ValueError:
            pass
    bm.normal_update()
    for co, no, mask in planes:
        bm.faces.ensure_lookup_table()
        centres = np.array([f.calc_center_median()[:] for f in bm.faces])
        keep = mask(centres)
        chosen = [f for f, k in zip(bm.faces, keep) if k]
        geom = set(chosen)
        for f in chosen:
            geom.update(f.edges)
            geom.update(f.verts)
        bmesh.ops.bisect_plane(bm, geom=list(geom), plane_co=co, plane_no=no, dist=1e-5)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])
    bm.verts.index_update()
    out_v = np.array([v.co[:] for v in bm.verts])
    out_f = [[v.index for v in f.verts] for f in bm.faces]
    bm.free()
    return out_v, out_f


def centres_of(v, f):
    return np.array([v[face].mean(axis=0) for face in f])


def cylinder_uvs(v, faces, axis_fn):
    """UV in metres round a limb. axis_fn(centre) -> (axis index, centre u, centre v)."""
    uvs = []
    for face in faces:
        c = v[face].mean(axis=0)
        axis, cu, cv = axis_fn(c)
        a, b = [i for i in range(3) if i != axis]
        ang = np.arctan2(v[face, b] - cv, v[face, a] - cu)
        ref = math.atan2(c[b] - cv, c[a] - cu)
        ang = ref + np.angle(np.exp(1j * (ang - ref)))
        radius = max(math.hypot(c[a] - cu, c[b] - cv), 0.05)
        # A whole number of tiles round the limb, so the back seam lines up.
        circ = max(1, round(2 * math.pi * radius * UV_PER_METRE))
        uvs.append(np.stack([ang / (2 * math.pi) * circ, v[face, axis] * UV_PER_METRE], axis=1))
    return uvs


def box_uvs(v, faces):
    uvs = []
    for face in faces:
        p = v[face]
        n = np.cross(p[1] - p[0], p[2] - p[0])
        k = int(np.argmax(np.abs(n)))
        a, b = [i for i in range(3) if i != k]
        uvs.append(p[:, [a, b]] * UV_PER_METRE)
    return uvs


def upper_axis(c):
    if abs(c[0]) > 0.21 and c[2] > 1.3:
        return 0, -0.014, HAND_Z
    return 2, 0.0, -0.005


def lower_axis(c):
    if c[2] < 0.90:
        return 2, math.copysign(HIP_X, c[0]), 0.0
    return 2, 0.0, 0.0


# --------------------------------------------------------------------------------------------
# Patches: grids projected onto a distance field

def cast(sdf, origins, dirs, offset, reach=0.4, steps=64):
    """Outermost point along each ray where the field equals offset."""
    ts = np.linspace(0, reach, steps)
    pts = origins[:, None, :] + dirs[:, None, :] * ts[None, :, None]
    val = sdf(pts.reshape(-1, 3)).reshape(len(origins), steps) - offset
    inside = val < 0
    last = np.where(inside.any(axis=1), steps - 1 - np.argmax(inside[:, ::-1], axis=1), 0)
    lo = ts[last]
    hi = ts[np.minimum(last + 1, steps - 1)]
    for _ in range(14):
        mid = (lo + hi) * 0.5
        d = sdf(origins + dirs * mid[:, None]) - offset
        lo = np.where(d < 0, mid, lo)
        hi = np.where(d < 0, hi, mid)
    return origins + dirs * lo[:, None]


def unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)


def grid_faces(nu, nv, closed_u=False):
    faces = []
    for j in range(nv - 1):
        for i in range(nu if closed_u else nu - 1):
            a = j * nu + i
            b = j * nu + (i + 1) % nu
            faces.append([a, b, b + nu, a + nu])
    return faces


def shell(top, under, nu, nv, mats, weight_fn, closed_u=False, uv_scale=UV_PER_METRE, **kw):
    """A plate with thickness from two matching grids (nv rows of nu)."""
    faces = grid_faces(nu, nv, closed_u)
    count = nu * nv
    # Face the outward surface away from the underside.
    f0 = faces[len(faces) // 2]
    n = np.cross(top[f0[2]] - top[f0[0]], top[f0[3]] - top[f0[1]])
    if np.dot(n, top[f0[0]] - under[f0[0]]) < 0:
        faces = [f[::-1] for f in faces]
    face_mats = mats(centres_of(top, faces)) if callable(mats) else [mats] * len(faces)
    all_faces = list(faces)
    all_mats = list(face_mats)
    verts = [top]
    if under is not None:
        verts.append(under)
        # Boundary edges are those used once.
        edges = {}
        for k, f in enumerate(faces):
            for a, b in zip(f, f[1:] + f[:1]):
                edges[(a, b)] = k
        for (a, b), k in edges.items():
            if (b, a) not in edges:
                all_faces.append([b, a, a + count, b + count])
                all_mats.append(face_mats[k])
        for f, m in zip(faces, face_mats):
            all_faces.append([i + count for i in f[::-1]])
            all_mats.append(m)
    v = np.concatenate(verts)
    kw.setdefault("smooth_angle", 50.0)
    piece = Piece(v, all_faces, all_mats, weight_fn, None, **kw)
    piece.uvs = box_uvs(v, all_faces) if uv_scale else None
    return piece


def patch(sdf, ray_fn, nu, nv, offset, thick, mats, weight_fn, closed_u=False, crown=0.0, weight_base=True, **kw):
    """Plate over a field. ray_fn(u, v) -> (origins, directions) for u, v in [0, 1]."""
    u = np.linspace(0, 1, nu, endpoint=not closed_u)
    v = np.linspace(0, 1, nv)
    uu, vv = np.meshgrid(u, v)
    o, d = ray_fn(uu.ravel(), vv.ravel())
    d = unit(d)
    lift = np.zeros(len(o))
    if crown:
        lift = crown * np.sin(math.pi * np.clip(vv.ravel(), 0.02, 0.98))
        if not closed_u:
            lift *= np.sin(math.pi * np.clip(uu.ravel(), 0.02, 0.98))
    base = cast(sdf, o, d, 0.0)
    top = cast(sdf, o, d, offset) + d * lift[:, None]
    under = cast(sdf, o, d, offset - thick) + d * lift[:, None] * 0.6 if thick else None
    piece = shell(top, under if under is not None else top, nu, nv, mats, weight_fn, closed_u, **kw) if thick else None
    if piece is None:
        faces = grid_faces(nu, nv, closed_u)
        f0 = faces[len(faces) // 2]
        if np.dot(np.cross(top[f0[2]] - top[f0[0]], top[f0[3]] - top[f0[1]]), d[f0[0]]) < 0:
            faces = [f[::-1] for f in faces]
        piece = Piece(top, faces, mats(centres_of(top, faces)) if callable(mats) else mats, weight_fn,
                      smooth_angle=kw.get("smooth_angle", 60.0))
        piece.uvs = box_uvs(top, faces)
    if weight_base:
        # Follow the skin of what lies underneath, so plate and cloth move together.
        k = len(base)
        w = weight_fn(base)
        piece.weights = np.concatenate([w] * (len(piece.verts) // k))
    return piece


def tube(points, radius, sides, mat, weight_fn, closed=False, flat=1.0, up=(0, 1, 0)):
    """Swept tube; flat < 1 squashes it into a strip."""
    pts = np.asarray(points, float)
    n = len(pts)
    rad = np.broadcast_to(np.asarray(radius, float), (n,))
    rings = []
    for i in range(n):
        a = pts[(i - 1) % n] if closed or i > 0 else pts[i]
        b = pts[(i + 1) % n] if closed or i < n - 1 else pts[i]
        t = unit(b - a)
        x = unit(np.cross(t, np.asarray(up, float)))
        y = np.cross(x, t)
        ang = np.linspace(0, 2 * math.pi, sides, endpoint=False)
        rings.append(pts[i] + rad[i] * (np.cos(ang)[:, None] * x + np.sin(ang)[:, None] * y * flat))
    v = np.concatenate(rings)
    faces = []
    m = n if closed else n - 1
    for i in range(m):
        for j in range(sides):
            a = i * sides + j
            b = i * sides + (j + 1) % sides
            c = (i + 1) % n * sides + (j + 1) % sides
            d = (i + 1) % n * sides + j
            faces.append([a, b, c, d])
    if not closed:
        faces.append([j for j in range(sides)][::-1])
        faces.append([(n - 1) * sides + j for j in range(sides)])
    # Make sure faces point outwards.
    f = faces[0]
    nrm = np.cross(v[f[2]] - v[f[0]], v[f[3]] - v[f[1]])
    if np.dot(nrm, v[f].mean(axis=0) - (pts[0] + pts[1]) * 0.5) < 0:
        faces = [face[::-1] for face in faces]
    piece = Piece(v, faces, mat, weight_fn, smooth_angle=55.0)
    piece.uvs = box_uvs(v, faces)
    return piece


def slab(centre, size, mat, weight_fn, axes=None, bevel=0.25):
    """Small bevelled box: buckles, vents, bolts."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
    if bevel:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=min(size) * bevel, segments=1, affect="EDGES")
    bm.verts.index_update()
    v = np.array([x.co[:] for x in bm.verts])
    f = [[x.index for x in face.verts] for face in bm.faces]
    bm.free()
    axes = np.eye(3) if axes is None else np.asarray(axes, float)
    v = v @ axes + np.asarray(centre, float)
    if np.linalg.det(axes) < 0:
        f = [face[::-1] for face in f]
    piece = Piece(v, f, mat, weight_fn, smooth_angle=35.0, weight_points=np.tile(centre, (len(v), 1)))
    piece.uvs = box_uvs(v, f)
    return piece


def frame_from(normal, up=(0, 0, 1)):
    """Rows: tangent, normal, binormal. Matches slab's (x, y, z) size order."""
    n = unit(np.asarray(normal, float))
    t = unit(np.cross(n, np.asarray(up, float)))
    b = np.cross(t, n)
    return np.array([t, n, b])


# --------------------------------------------------------------------------------------------
# Jersey, trousers

def panel_jersey(v, f, detail):
    planes = []
    arm = lambda c: (np.abs(c[:, 0]) > 0.19) & (c[:, 2] > 1.3)
    torso = lambda c: np.abs(c[:, 0]) < 0.22
    for sx in (-1, 1):
        planes += [((sx * 0.565, 0, 0), (1, 0, 0), arm), ((sx * 0.60, 0, 0), (1, 0, 0), arm),
                   ((sx * 0.700, 0, 0), (1, 0, 0), arm)]
    if detail < 2:
        # Yoke line and the slanted flank panels.
        planes += [((0, 0, 1.385), (0, 0, 1), lambda c: np.abs(c[:, 0]) < 0.27),
                   ((0.092, 0, 1.0), (1, 0, -0.16), lambda c: torso(c) & (c[:, 0] > 0) & (c[:, 2] < 1.33)),
                   ((-0.092, 0, 1.0), (1, 0, 0.16), lambda c: torso(c) & (c[:, 0] < 0) & (c[:, 2] < 1.33))]
    v, f = cut(v, f, planes)
    c = centres_of(v, f)
    x, z = np.abs(c[:, 0]), c[:, 2]
    accent = ((x > 0.565) & (x < 0.60) & (z > 1.3)) | ((x > 0.700) & (z > 1.3))
    accent |= (z > 1.385) & (x < 0.27)
    accent |= (x > 0.092 + 0.16 * (z - 1.0)) & (x < 0.22) & (z < 1.30)
    return v, f, np.where(accent, "jersey_accent", "jersey").tolist()


def panel_trousers(v, f, detail):
    side = lambda s: (lambda c: (np.sign(c[:, 0]) == s) & (c[:, 2] < 0.99))
    planes = [((0, 0, 1.030), (0, 0, 1), lambda c: c[:, 2] > 0.9)]
    for s in (-1, 1):
        planes += [((s * 0.150, 0, 0.94), (1, 0, -s * 0.0) if False else (1, 0, s * 0.12), side(s)),
                   ((0, -0.015, 0), (0, 1, 0), lambda c: c[:, 2] < 0.99)]
        if detail < 2:
            planes += [((0, 0, 0.615), (0, -0.25 * 0, 1), side(s)), ((0, 0, 0.645), (0, 0, 1), side(s))]
    v, f = cut(v, f, planes)
    c = centres_of(v, f)
    x, y, z = np.abs(c[:, 0]), c[:, 1], c[:, 2]
    outer = x > 0.150 - 0.12 * (z - 0.94)
    accent = outer & (y > -0.015) & (z < 0.99) & (z > 0.645)
    accent |= (z > 0.615) & (z < 0.645)
    belt = z > 1.030
    mats = np.where(accent, "trousers_accent", "trousers")
    mats = np.where(belt, "rubber", mats)
    return v, f, mats.tolist()


def garment_piece(g, target, panel, weight_fn, axis_fn, detail):
    v, f = g.level(target)
    if panel:
        v, f, mats = panel(v, f, detail)
    p = Piece(v, f, mats, weight_fn, smooth_angle=75.0)
    p.uvs = cylinder_uvs(v, f, axis_fn)
    # Darken the valleys of the creases a little.
    p.shade = np.clip(1.0 + g.folds(v) * 26.0, 0.80, 1.06)
    return p


def surface_point(g, rough, offset):
    """Nearest point on the creased garment, lifted off it."""
    if g.bvh is None:
        g.bvh = BVHTree.FromPolygons([tuple(v) for v in g.verts], [list(map(int, f)) for f in g.faces])
    out = []
    for p in rough:
        co, no, _i, _d = g.bvh.find_nearest(Vector(p))
        out.append(np.array(co) + np.array(no) * offset)
    return np.array(out)


def seam(g, rough, weight_fn, mat, radius=0.0035, closed=False, count=24, sides=4):
    pts = np.asarray(rough, float)
    if closed:
        pts = np.vstack([pts, pts[:1]])
    lengths = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))])
    s = np.linspace(0, lengths[-1], count, endpoint=not closed)
    path = np.stack([np.interp(s, lengths, pts[:, i]) for i in range(3)], axis=1)
    on = surface_point(g, path, radius * 0.25)
    up = unit(on.mean(axis=0) - np.array([0.0, 0.0, on[:, 2].mean() + 0.3]))
    return tube(on, radius, sides, mat, weight_fn, closed=closed, flat=0.55, up=up)


def radial(sdf, o, d, offset=0.0):
    o = np.asarray(o, float)
    d = unit(np.asarray(d, float))
    return cast(sdf, np.atleast_2d(o), np.atleast_2d(d), offset)[0]


def seams(jersey, trousers, detail):
    out = []
    n = 26 if detail == 0 else 10
    sides = 4 if detail == 0 else 3
    for s in (-1, 1):
        # Shoulder-to-cuff seam along the top of the sleeve, and under it.
        out.append(seam(jersey, [(s * x, -0.03, 1.52) for x in np.linspace(0.19, 0.69, 14)], w_upper,
                        "jersey_accent", 0.0028, count=n, sides=sides))
        out.append(seam(jersey, [(s * 0.21, 0.02, 1.34), (s * 0.3, 0.0, 1.36), (s * 0.45, -0.02, 1.37),
                                 (s * 0.68, -0.01, 1.40)], w_upper, "jersey", 0.0032, count=n, sides=sides))
        # Set-in sleeve.
        ring = [(s * 0.215 + s * 0.02 * math.sin(a), 0.085 * math.cos(a) - 0.014, 1.425 + 0.09 * math.sin(a))
                for a in np.linspace(0, 2 * math.pi, 16, endpoint=False)]
        out.append(seam(jersey, ring, w_upper, "jersey", 0.0032, closed=True, count=n + 6, sides=sides))
        # Outer leg seam and inner leg seam.
        out.append(seam(trousers, [(s * 0.21, -0.02, z) for z in np.linspace(0.99, 0.48, 12)], w_lower,
                        "trousers", 0.0032, count=n, sides=sides))
        out.append(seam(trousers, [(s * 0.035, -0.0, z) for z in np.linspace(0.82, 0.48, 9)], w_lower,
                        "trousers", 0.0028, count=n, sides=sides))
        # Pocket zip and thigh stretch panel edge.
        out.append(seam(trousers, [(s * 0.062, 0.14, 0.965), (s * 0.115, 0.14, 0.875), (s * 0.15, 0.12, 0.84)],
                        w_lower, "rubber", 0.0042, count=n // 2 + 2, sides=sides))
        if detail == 0:
            tip = surface_point(trousers, [(s * 0.062, 0.13, 0.962)], 0.008)[0]
            out.append(slab(tip, (0.008, 0.006, 0.022), "metal", w_lower))
    out.append(seam(trousers, [(0, 0.14, z) for z in np.linspace(1.02, 0.88, 6)], w_lower, "trousers", 0.004,
                    count=8, sides=sides))
    out.append(seam(trousers, [(0, -0.16, z) for z in np.linspace(1.02, 0.87, 6)], w_lower, "trousers", 0.0032,
                    count=8, sides=sides))
    # Waist belt edge and buckle.
    ring = [(0.2 * math.sin(a), 0.16 * math.cos(a), 1.030) for a in np.linspace(0, 2 * math.pi, 24, endpoint=False)]
    out.append(seam(trousers, ring, w_lower, "trousers_accent", 0.004, closed=True, count=3 * n, sides=sides))
    front = surface_point(trousers, [(0, 0.16, 1.05)], 0.008)[0]
    out.append(slab(front, (0.052, 0.012, 0.030), "metal", w_lower))
    out.append(slab(front + (0, 0.007, 0), (0.030, 0.006, 0.016), "rubber", w_lower))
    return out


# --------------------------------------------------------------------------------------------
# Body armour

def chest_plate(detail, back):
    nu, nv = [(21, 17), (11, 9), (5, 5)][detail]
    face = -1.0 if back else 1.0
    low, high = (1.155, 1.43) if back else (1.175, 1.415)

    def rays(u, v):
        s = u * 2 - 1
        half = np.where(v < 0.62, 0.62 + 0.55 * v, 0.96 - 0.55 * np.maximum(v - 0.62, 0))
        ang = s * half * (0.98 if back else 0.92)
        z = low + v * (high - low)
        # Scooped neckline and a pointed lower edge.
        z = z - 0.045 * np.maximum(v - 0.6, 0) / 0.4 * (1 - s * s) * (0.5 if back else 1.0)
        z = z - 0.030 * np.maximum(0.3 - v, 0) / 0.3 * (1 - np.abs(s))
        o = np.stack([0.04 * s, np.full_like(s, -0.008), z], axis=1)
        d = np.stack([np.sin(ang), face * np.cos(ang), np.zeros_like(s)], axis=1)
        return o, d
    pieces = [patch(sdf_torso, rays, nu, nv, 0.020, 0.009, "armour", w_torso, crown=0.008)]
    if detail < 2 and not back:
        # Moulded centre keel and two ribbed wings.
        def keel(u, v):
            z = 1.19 + v * 0.175
            x = (u - 0.5) * (0.070 - 0.03 * (1 - v))
            o = np.stack([x, np.full_like(x, -0.008), z], axis=1)
            d = np.stack([x * 3.0, np.ones_like(x), np.zeros_like(x)], axis=1)
            return o, d
        pieces.append(patch(sdf_torso, keel, 5 if detail else 7, 6 if detail else 10, 0.033, 0.010, "armour",
                            w_torso, crown=0.006))
        for s in (-1, 1):
            for k in range(3 if detail == 0 else 2):
                def rib(u, v, s=s, k=k):
                    ang = s * (0.30 + 0.50 * u)
                    z = 1.365 - 0.047 * k - 0.026 * u + (v - 0.5) * 0.016
                    o = np.stack([np.full_like(u, 0.02 * s), np.full_like(u, -0.008), z], axis=1)
                    d = np.stack([np.sin(ang), np.cos(ang), np.zeros_like(u)], axis=1)
                    return o, d
                pieces.append(patch(sdf_torso, rib, 7 if detail == 0 else 4, 3, 0.032, 0.008, "armour", w_torso))
    if back and detail < 2:
        # Articulated spine segments.
        for k in range(4):
            def seg(u, v, k=k):
                z = 1.175 + k * 0.047 + v * 0.040 - 0.014 * np.abs(u - 0.5)
                x = (u - 0.5) * (0.075 + 0.008 * k)
                o = np.stack([x, np.full_like(x, -0.008), z], axis=1)
                d = np.stack([x * 2.5, -np.ones_like(x), np.zeros_like(x)], axis=1)
                return o, d
            if k < 2:
                pieces.append(patch(sdf_torso, seg, 7 if detail == 0 else 5, 3, 0.031, 0.008, "armour", w_torso))
    return pieces


def number_panel():
    def rays(u, v):
        x = (0.5 - u) * 0.21
        z = 1.268 + v * 0.130
        o = np.stack([x * 0.8, np.full_like(x, -0.008), z], axis=1)
        d = np.stack([x * 1.2, -np.ones_like(x), np.zeros_like(x)], axis=1)
        return o, d
    p = patch(sdf_torso, rays, 9, 7, 0.0305, 0.0, "number_panel", w_torso)
    u = np.linspace(0, 1, 9)
    v = np.linspace(0, 1, 7)
    uu, vv = np.meshgrid(u, v)
    coords = np.stack([uu.ravel(), vv.ravel()], axis=1)
    p.uvs = [coords[f] for f in p.faces]
    return p


def shoulder_caps(detail):
    nu, nv = [(15, 11), (8, 6), (5, 4)][detail]
    out = []
    for s in (-1, 1):
        def rays(u, v, s=s, inner=0.155, outer=0.285, spread=1.0):
            x = inner + u * (outer - inner)
            ang = (v - 0.5) * 2 * (1.25 - 0.55 * u) * spread
            o = np.stack([s * x, np.full_like(x, -0.014), np.full_like(x, 1.425)], axis=1)
            d = np.stack([s * (0.30 - 0.55 * (1 - u)) * np.ones_like(x), np.sin(ang), np.cos(ang)], axis=1)
            return o, d
        upper = lambda p: sdf_jersey(p)
        out.append(patch(upper, rays, nu, nv, 0.017, 0.008, "armour", w_upper, crown=0.012))
        if detail < 2:
            def ridge(u, v, s=s):
                return rays(u * 0.9 + 0.05, 0.5 + (v - 0.5) * 0.30, s)
            out.append(patch(upper, ridge, nu, 3, 0.031, 0.008, "armour", w_upper, crown=0.008))
            def lower_edge(u, v, s=s):
                return rays(u, v, s, 0.285, 0.325, 0.7)
            out.append(patch(upper, lower_edge, 4, nv, 0.012, 0.006, "armour", w_upper))
    return out


def armour_straps(detail):
    out = []
    n = [15, 8, 5][detail]
    for s in (-1, 1):
        # Over the shoulder.
        def over(u, v, s=s):
            ang = (u - 0.5) * 2.5
            x = s * (0.092 + (v - 0.5) * 0.042)
            o = np.stack([x, np.full_like(x, -0.012), np.full_like(x, 1.36)], axis=1)
            d = np.stack([np.zeros_like(x), np.sin(ang), np.cos(ang)], axis=1)
            return o, d
        out.append(patch(sdf_torso, over, n, 3, 0.014, 0.006, "armour", w_torso))
        # Under the arm, front to back.
        def flank(u, v, s=s):
            ang = 0.75 + u * 1.65
            z = 1.195 + (v - 0.5) * 0.040 + 0.015 * np.sin(ang)
            o = np.stack([np.zeros_like(u), np.full_like(u, -0.008), z], axis=1)
            d = np.stack([s * np.sin(ang), np.cos(ang), np.zeros_like(u)], axis=1)
            return o, d
        out.append(patch(sdf_torso, flank, n, 3, 0.012, 0.007, "rubber", w_torso))
        if detail < 2:
            at = radial(sdf_torso, (0, -0.008, 1.21), (s, 0.15, 0), 0.018)
            out.append(slab(at, (0.040, 0.010, 0.030), "metal", w_torso, frame_from((s, 0.15, 0))))
    # Kidney belt round the waist.
    def belt(u, v):
        ang = u * 2 * math.pi
        z = 1.118 + (v - 0.5) * 0.046
        o = np.stack([np.zeros_like(u), np.full_like(u, -0.004), z], axis=1)
        d = np.stack([np.sin(ang), np.cos(ang), np.zeros_like(u)], axis=1)
        return o, d
    out.append(patch(sdf_torso, belt, [48, 24, 12][detail], 3, 0.014, 0.008, "rubber", w_torso, closed_u=True))
    if detail < 2:
        at = radial(sdf_torso, (0, -0.004, 1.118), (0, 1, 0), 0.019)
        out.append(slab(at, (0.060, 0.012, 0.036), "armour", w_torso))
    return out


def collar(detail):
    out = []
    n = [32, 18, 10][detail]
    # Neck gaiter filling the gap under the helmet.
    def neck(u, v):
        ang = u * 2 * math.pi
        z = 1.475 + v * 0.125
        o = np.stack([np.zeros_like(u), np.full_like(u, -0.014), z], axis=1)
        d = np.stack([np.sin(ang), np.cos(ang), np.zeros_like(u)], axis=1)
        return o, d

    def neck_sdf(p):
        wrinkle = 0.0022 * np.sin(p[:, 2] * 2 * math.pi / 0.022 + 3 * p[:, 0] / 0.05)
        return cone(p, (0, -0.016, 1.40), (0, 0.000, 1.63), 0.066, 0.056) - wrinkle
    out.append(patch(neck_sdf, neck, n, [7, 5, 3][detail], 0.0, 0.0, "rubber", w_neck, closed_u=True))
    # Jersey collar band.
    def band(u, v):
        ang = u * 2 * math.pi
        z = 1.482 + v * 0.024 - 0.014 * np.cos(ang)
        o = np.stack([np.zeros_like(u), np.full_like(u, -0.015), z], axis=1)
        d = np.stack([np.sin(ang), np.cos(ang), np.zeros_like(u)], axis=1)
        return o, d
    band_sdf = lambda p: smin(sdf_torso(p), cone(p, (0, -0.016, 1.40), (0, -0.002, 1.60), 0.070, 0.062), 0.02)
    out.append(patch(band_sdf, band, n, 3, 0.008, 0.007, "jersey_accent", w_torso, closed_u=True))
    return out


def elbow_guards(detail):
    nu, nv = [(13, 17), (7, 9), (5, 5)][detail]
    out = []
    for s in (-1, 1):
        def rays(u, v, s=s, lo=0.445, hi=0.575, spread=1.0):
            x = lo + v * (hi - lo)
            half = (1.25 - 0.75 * np.clip((x - 0.485) / 0.09, 0, 1)
                    - 0.35 * np.clip((0.485 - x) / 0.04, 0, 1)) * spread
            ang = (u - 0.5) * 2 * half
            o = np.stack([s * x, np.full_like(x, -0.012), np.full_like(x, HAND_Z)], axis=1)
            d = np.stack([np.zeros_like(x), -np.cos(ang), np.sin(ang)], axis=1)
            return o, d
        out.append(patch(sdf_arms, rays, nu, nv, 0.018, 0.008, "armour", w_upper, crown=0.008))
        if detail < 2:
            def cap(u, v, s=s):
                return rays(u, v * 0.55, s, 0.455, 0.545, 0.55)
            out.append(patch(sdf_arms, cap, 7, 7, 0.031, 0.008, "armour", w_upper, crown=0.006))
        for k, x in enumerate((0.452, 0.560)):
            def strap(u, v, s=s, x=x):
                ang = u * 2 * math.pi
                xs = x + (v - 0.5) * 0.022
                o = np.stack([s * xs, np.full_like(u, -0.012), np.full_like(u, HAND_Z)], axis=1)
                d = np.stack([np.zeros_like(u), np.cos(ang), np.sin(ang)], axis=1)
                return o, d
            out.append(patch(sdf_arms, strap, [24, 12, 7][detail], 2 if detail else 3, 0.011, 0.005, "rubber",
                             w_upper, closed_u=True))
    return out


def knee_guards(detail):
    nu, nv = [(15, 21), (8, 11), (5, 6)][detail]
    out = []
    for s in (-1, 1):
        def rays(u, v, s=s, lo=0.400, hi=0.615, spread=1.0):
            z = lo + v * (hi - lo)
            half = (0.78 + 0.55 * np.exp(-((z - 0.525) / 0.055) ** 2) - 0.30 * np.clip((z - 0.575) / 0.04, 0, 1)) * spread
            ang = (u - 0.5) * 2 * half
            o = np.stack([np.full_like(z, s * HIP_X), np.full_like(z, 0.004), z], axis=1)
            d = np.stack([np.sin(ang), np.cos(ang), np.zeros_like(z)], axis=1)
            return o, d
        legs = sdf_trousers
        out.append(patch(legs, rays, nu, nv, 0.017, 0.008, "armour", w_lower, crown=0.010))
        if detail < 2:
            def cap(u, v, s=s):
                return rays(u, v, s, 0.482, 0.566, 0.58)
            out.append(patch(legs, cap, 9, 9, 0.033, 0.010, "trousers_accent", w_lower, crown=0.008))
            for k in range(2):
                def rib(u, v, s=s, k=k):
                    return rays(u, v, s, 0.420 + 0.028 * k, 0.436 + 0.028 * k, 0.62)
                out.append(patch(legs, rib, 9, 3, 0.031, 0.008, "armour", w_lower))
        for z0 in (0.472, 0.588):
            def strap(u, v, s=s, z0=z0):
                ang = u * 2 * math.pi
                z = z0 + (v - 0.5) * 0.028
                o = np.stack([np.full_like(u, s * HIP_X), np.full_like(u, 0.006), z], axis=1)
                d = np.stack([np.sin(ang), np.cos(ang), np.zeros_like(u)], axis=1)
                return o, d
            out.append(patch(legs, strap, [28, 14, 8][detail], 2 if detail else 3, 0.011, 0.006, "rubber",
                             w_lower, closed_u=True))
    return out


# --------------------------------------------------------------------------------------------
# Boots

def boots(garment, detail):
    target = [2400, 900, 330][detail]
    v, f = garment.level(target)
    p = Piece(v, f, "boots", w_lower, smooth_angle=60.0)
    p.uvs = box_uvs(v, f)
    out = [p]
    for s in (-1, 1):
        cx = s * HIP_X
        # Sole: a slab following the footprint with a tread step.
        n = [30, 18, 10][detail]
        ang = np.linspace(0, 2 * math.pi, n, endpoint=False)
        ys = 0.051 + 0.157 * np.sign(np.cos(ang)) * np.abs(np.cos(ang)) ** 0.8
        width = np.interp(ys, [-0.106, -0.075, -0.01, 0.06, 0.13, 0.18, 0.208], [0.03, 0.057, 0.058, 0.060, 0.063, 0.056, 0.03])
        xs = cx + width * np.sign(np.sin(ang)) * np.abs(np.sin(ang)) ** 0.55
        rings = []
        for z, grow in ((0.0, -0.006), (0.006, 0.0), (0.034, 0.002), (0.046, -0.010)):
            rings.append(np.stack([cx + (xs - cx) * (1 + grow / 0.06), 0.051 + (ys - 0.051) * (1 + grow / 0.16),
                                   np.full(n, z)], axis=1))
        verts = np.concatenate(rings)
        faces = grid_faces(n, 4, closed_u=True)
        faces.append(list(range(n)))
        faces.append([3 * n + i for i in range(n)][::-1])
        fc = faces[0]
        nrm = np.cross(verts[fc[2]] - verts[fc[0]], verts[fc[3]] - verts[fc[1]])
        if np.dot(nrm, verts[fc].mean(axis=0) - np.array([cx, 0.051, verts[fc[0], 2]])) < 0:
            faces = [face[::-1] for face in faces]
        sole = Piece(verts, faces, "rubber", w_lower, smooth_angle=40.0)
        sole.uvs = box_uvs(verts, faces)
        out.append(sole)

        def round_boot(z0, height, offset, thick, mat, arc=None, crown=0.0, nu=None, nv=None):
            def rays(u, v):
                a = u * 2 * math.pi if arc is None else arc[0] + u * (arc[1] - arc[0])
                z = z0 + (v - 0.5) * height
                o = np.stack([np.full_like(u, cx), np.full_like(u, -0.014) + 0.02 * np.clip((z - 0.2) / 0.25, 0, 1), z], axis=1)
                d = np.stack([np.sin(a), np.cos(a), np.zeros_like(u)], axis=1)
                return o, d
            count = nu or [30, 16, 9][detail]
            return patch(sdf_boots, rays, count, nv or (3 if detail < 2 else 2), offset, thick, mat, w_lower,
                         closed_u=arc is None, crown=crown)

        # Top gaiter, straps with buckles, shin and heel plates.
        out.append(round_boot(0.447, 0.030, 0.008, 0.012, "rubber"))
        for k, z in enumerate((0.390, 0.305, 0.220)):
            out.append(round_boot(z, 0.026, 0.0185 if k else 0.019, 0.007, "rubber"))
            if detail < 2:
                a = s * 1.35
                at = radial(sdf_boots, (cx, -0.008, z), (math.sin(a), math.cos(a), 0), 0.024)
                axes = frame_from((math.sin(a), math.cos(a), 0))
                out.append(slab(at, (0.052, 0.012, 0.026), "boots", w_lower, axes))
                out.append(slab(at + axes[1] * 0.008, (0.026, 0.008, 0.015), "metal", w_lower, axes))
                out.append(slab(at + axes[1] * 0.006 - axes[0] * 0.030 * s, (0.012, 0.010, 0.020), "metal", w_lower, axes))
        out.append(round_boot(0.285, 0.270, 0.013, 0.009, "boots", arc=(-0.85, 0.85), crown=0.010,
                              nu=[11, 7, 5][detail], nv=[15, 8, 4][detail]))
        if detail < 2:
            out.append(round_boot(0.20, 0.16, 0.010, 0.007, "boots", arc=(math.pi - 0.8, math.pi + 0.8), crown=0.006,
                                  nu=9, nv=8))
            # Toe cap and instep strap, both wrapped round the foot.
            for y0, depth, off, mat in ((0.168, 0.060, 0.006, "boots"), (0.052, 0.028, 0.010, "rubber")):
                def wrap(u, v, y0=y0, depth=depth):
                    a = (u - 0.5) * 3.8
                    y = y0 + (v - 0.5) * depth
                    o = np.stack([np.full_like(u, cx), y, np.full_like(u, 0.058)], axis=1)
                    d = np.stack([np.sin(a), np.zeros_like(u), np.cos(a)], axis=1)
                    return o, d
                out.append(patch(sdf_boots, wrap, 17 if detail == 0 else 9, 4, off, 0.006, mat, w_lower))
            a = s * 1.45
            axes = frame_from((math.sin(a), math.cos(a), 0))
            at = radial(sdf_boots, (cx, 0.052, 0.075), (math.sin(a), 0, 0.35), 0.017)
            out.append(slab(at, (0.030, 0.010, 0.022), "metal", w_lower, axes))
    return out


# --------------------------------------------------------------------------------------------
# Gloves

def gloves(garment, detail):
    target = [2600, 800, 130][detail]
    out = []
    v, f = garment.level(target)
    for s, side in ((1, "Right"), (-1, "Left")):
        mv = v.copy()
        mv[:, 0] *= s
        mf = f if s > 0 else [face[::-1] for face in f]
        bend = lambda p, side=side: w_glove_side(mirrored(p), side)
        planes = []
        mv2, mf2 = cut(mv, mf, [((s * 0.695, 0, 0), (1, 0, 0), lambda c: np.ones(len(c), bool))]) if detail < 2 else (mv, mf)
        p = Piece(mv2, mf2, "gloves", bend, smooth_angle=70.0)
        p.uvs = box_uvs(mv2, mf2)
        out.append(p)

        def m(point):
            return np.array([s * point[0], point[1], point[2]])

        # Wrist strap.
        def strap(u, v_, s=s):
            a = u * 2 * math.pi
            x = 0.716 + (v_ - 0.5) * 0.024
            o = np.stack([s * x, np.full_like(u, -0.004), np.full_like(u, HAND_Z)], axis=1)
            d = np.stack([np.zeros_like(u), np.cos(a), np.sin(a)], axis=1)
            return o, d
        glove_field = lambda q, s=s: sdf_glove(q * np.array([s, 1, 1]))
        out.append(patch(glove_field, strap, [20, 12, 6][detail], 2 if detail else 3, 0.0045, 0.0035, "rubber",
                         bend, closed_u=True, weight_base=False))
        if detail == 2:
            continue
        out.append(slab(m((0.716, 0.002, 1.4735)), (0.020, 0.028, 0.007), "rubber", bend))
        # Knuckle guard and finger sliders.
        def knuckle(u, v_, s=s):
            y = -0.040 + u * 0.074
            x = 0.806 + v_ * 0.028 - 0.010 * ((y + 0.003) / 0.04) ** 2
            o = np.stack([s * x, y, np.full_like(u, HAND_Z)], axis=1)
            d = np.stack([np.zeros_like(u), np.zeros_like(u), np.ones_like(u)], axis=1)
            return o, d
        out.append(patch(glove_field, knuckle, 15 if detail == 0 else 8, 5 if detail == 0 else 3, 0.0055, 0.004,
                         "rubber", bend, crown=0.003, weight_base=False))
        if detail == 0:
            for name in ("Index", "Middle", "Ring", "Little"):
                pts, radii = FINGERS[name]
                for i, frac in ((0, 0.62), (1, 0.55)):
                    a, b = np.array(pts[i]), np.array(pts[i + 1])
                    centre = a + (b - a) * frac
                    centre[2] += radii[i] * 0.93
                    along = unit(b - a) * np.array([s, 1, 1])
                    n = unit(np.cross(np.cross(along, (0, 0, 1)), along))
                    axes = np.array([unit(np.cross(n, along)), along, n])
                    out.append(slab(m(centre), (0.012, 0.014, 0.004), "rubber", bend, axes, bevel=0.3))
            # Seams along the back of the hand.
            for y0, y1 in ((0.016, 0.018), (-0.028, -0.029)):
                pts = [radial(sdf_glove, (x, y0 + (y1 - y0) * t, HAND_Z), (0, 0, 1), 0.001)
                       for t, x in zip(np.linspace(0, 1, 6), np.linspace(0.735, 0.803, 6))]
                out.append(tube([m(q) for q in pts], 0.0016, 4, "gloves", bend, up=(0, 0, 1)))
    return out


# --------------------------------------------------------------------------------------------
# Helmet and goggles. Angles are measured from a centre inside the head: az 0 = forward.

HC = np.array([0.0, 0.006, 1.665])


def helmet_field(p):
    q = p - HC
    dome = ellipsoid(q, (0, -0.010, 0.012), (0.128, 0.152, 0.140))
    jaw = loft(q, 2, [
        (-0.122, 0, 0.022, 0.078, 0.140, 0.095),
        (-0.100, 0, 0.022, 0.100, 0.172, 0.112),
        (-0.065, 0, 0.012, 0.117, 0.182, 0.126),
        (-0.025, 0, 0.002, 0.126, 0.166, 0.142),
        (0.030, 0, -0.006, 0.124, 0.146, 0.144)], k=0.022, power=2.3)
    d = smin(dome, jaw, 0.022)
    # Aero spoiler at the back.
    d = smin(d, ellipsoid(q, (0, -0.135, 0.020), (0.080, 0.040, 0.050)), 0.030)
    return d


def helmet_dirs(az, el):
    return np.stack([np.sin(az) * np.cos(el), np.cos(az) * np.cos(el), np.sin(el)], axis=1)


def helmet_cast(az, el, offset=0.0):
    d = helmet_dirs(az, el)
    return cast(helmet_field, np.tile(HC, (len(d), 1)), d, offset, reach=0.3)


EYE_AZ, EYE_EL, EYE_HALF_AZ, EYE_HALF_EL = 0.0, 0.015, 1.12, 0.300


def eye_value(az, el):
    """Below 1 inside the eye port."""
    e = (el - EYE_EL - 0.035 * np.cos(az * 2.2)) / EYE_HALF_EL
    return (np.abs(az - EYE_AZ) / EYE_HALF_AZ) ** 4 + np.abs(e) ** 4


def bottom_edge(az):
    """Lowest elevation of the shell at each azimuth."""
    return np.interp(np.abs(az), [0.0, 0.7, 1.4, 2.1, 2.7, math.pi], [-0.66, -0.68, -0.78, -0.66, -0.50, -0.46])


def helmet_shell(detail):
    n_az, n_el = [(96, 48), (48, 26), (22, 13)][detail]
    az = np.linspace(-math.pi, math.pi, n_az, endpoint=False)
    t = np.linspace(0, 1, n_el)
    aa, tt = np.meshgrid(az, t)
    a = aa.ravel().copy()
    lo = bottom_edge(a)
    e = lo + tt.ravel() * (math.pi / 2 - 0.02 - lo)
    faces = grid_faces(n_az, n_el, closed_u=True)
    inside = eye_value(a, e) < 1.0
    # Keep faces outside the port and slide their corners onto its outline.
    keep = [f for f in faces if sum(inside[i] for i in f) < 3]
    a2, e2 = a.copy(), e.copy()
    for i in np.nonzero(inside)[0]:
        da, de = a[i] - EYE_AZ, e[i] - EYE_EL - 0.035 * math.cos(a[i] * 2.2)
        k = eye_value(a[i:i + 1], e[i:i + 1])[0] ** 0.25
        if k < 1e-3:
            continue
        a2[i] = EYE_AZ + da / k
        e2[i] = EYE_EL + 0.035 * math.cos(a2[i] * 2.2) + de / k
    pts = helmet_cast(a2, e2)
    d = helmet_dirs(a2, e2)
    inner = pts - d * 0.016
    top_i = len(pts)
    pole = helmet_cast(np.array([0.0]), np.array([math.pi / 2]))[0]
    verts = np.concatenate([pts, inner, [pole], [pole - np.array([0, 0, 0.016])]])
    if np.dot(np.cross(pts[keep[0][2]] - pts[keep[0][0]], pts[keep[0][3]] - pts[keep[0][1]]), d[keep[0][0]]) < 0:
        keep = [f[::-1] for f in keep]
    edges = {}
    for f in keep:
        for x, y in zip(f, f[1:] + f[:1]):
            edges[(x, y)] = True
    out_faces, mats = [], []

    def colour(face_ids):
        c_a = math.atan2(sum(math.sin(a2[i]) for i in face_ids), sum(math.cos(a2[i]) for i in face_ids))
        c = pts[face_ids].mean(axis=0) - HC
        side = abs(c[0])
        # Side sweep that runs from the chin bar up over the back, and a crown stripe.
        sweep = c[2] - (-0.062 - 0.42 * c[1])
        if side > 0.055 and 0.0 < sweep < 0.034:
            return "helmet_accent"
        if side < 0.026 and c[2] > 0.06:
            return "helmet_accent"
        if c[2] < -0.085 and abs(c_a) < 0.62:
            return "helmet_accent"
        return "helmet"

    for f in keep:
        out_faces.append(f)
        mats.append(colour(f))
    for (x, y) in list(edges):
        if (y, x) not in edges and max(x, y) < top_i:
            # Open edges get a rubber trim; the pole ring is closed separately.
            if x >= (n_el - 1) * n_az and y >= (n_el - 1) * n_az:
                continue
            out_faces.append([y, x, x + top_i, y + top_i])
            mats.append("rubber")
    for f in keep:
        out_faces.append([i + top_i for i in f[::-1]])
        mats.append("rubber")
    ring = (n_el - 1) * n_az
    p0 = 2 * top_i
    flip = None
    for i in range(n_az):
        tri = [ring + i, ring + (i + 1) % n_az, p0]
        if flip is None:
            flip = np.dot(np.cross(verts[tri[1]] - verts[tri[0]], verts[tri[2]] - verts[tri[0]]), (0, 0, 1)) < 0
        if flip:
            tri = tri[::-1]
        out_faces.append(tri)
        mats.append(colour([ring + i, ring + (i + 1) % n_az]))
    p = Piece(verts, out_faces, mats, w_bone("Head"), smooth_angle=50.0)
    p.uvs = box_uvs(verts, out_faces)
    return p


def helmet_strip(az0, az1, el_fn, half_w, offset, thick, mat, n, rows=3, crown=0.0, weight=None):
    """Band lying on the helmet, following elevation el_fn(az)."""
    u = np.linspace(az0, az1, n)
    v = np.linspace(-1, 1, rows)
    uu, vv = np.meshgrid(u, v)
    a = uu.ravel()
    e = el_fn(a) + vv.ravel() * half_w
    top = helmet_cast(a, e, offset)
    if crown:
        top = top + helmet_dirs(a, e) * (crown * (1 - vv.ravel() ** 2))[:, None]
    under = helmet_cast(a, e, offset - thick)
    return shell(top, under, n, rows, mat, weight or w_bone("Head"))


def goggles(detail):
    out = []
    n = [56, 30, 14][detail]
    head = w_bone("Head")
    # Lens: a wrapped surface just inside the shell.
    nu, nv = [(33, 13), (19, 7), (9, 4)][detail]
    u = np.linspace(-1, 1, nu)
    v = np.linspace(-1, 1, nv)
    uu, vv = np.meshgrid(u, v)
    uu, vv = uu.ravel(), vv.ravel()
    a = uu * 0.90
    half = 0.205 * np.clip(1 - np.abs(uu) ** 4, 0, 1) ** 0.35 + 0.012
    notch = 0.085 * np.exp(-(uu / 0.16) ** 2)
    low = EYE_EL + 0.03 - half + notch
    high = EYE_EL + 0.03 + half * 0.92
    e = low + (vv + 1) * 0.5 * (high - low)
    lens = helmet_cast(a, e, -0.004)
    lens_under = helmet_cast(a, e, -0.010)
    out.append(shell(lens, lens_under, nu, nv, "goggle_lens", head, smooth_angle=60.0))
    rim = np.concatenate([lens[0:nu], lens[nu - 1::nu][1:-1], lens[(nv - 1) * nu:][::-1],
                          lens[0::nu][::-1][1:-1]])
    out.append(tube(rim, 0.0085, [8, 6, 4][detail], "rubber", head, closed=True, up=(0, 1, 0)))
    if detail < 2:
        # Coloured frame just outside the foam.
        outer = HC + (rim - HC) * np.where(np.arange(len(rim))[:, None] >= 0, 1.0, 1.0)
        mid = rim.mean(axis=0)
        outer = mid + (rim - mid) * np.array([1.07, 1.0, 1.16]) + unit(rim - HC) * 0.003
        out.append(tube(outer, 0.0048, 6 if detail == 0 else 4, "helmet_accent", head, closed=True, up=(0, 1, 0)))
    # Strap round the back of the shell, with a stripe.
    strap_el = lambda az: 0.050 + 0.05 * np.cos(az * 2.2) * (np.abs(az) < 1.3) - 0.02 * (1 - np.cos(az))
    for s in (-1, 1):
        out.append(helmet_strip(s * 1.00, s * math.pi, strap_el, 0.105, 0.007, 0.005, "rubber", n // 2 + 2))
        if detail < 2:
            out.append(helmet_strip(s * 1.12, s * math.pi, strap_el, 0.028, 0.0095, 0.004, "jersey_accent",
                                    n // 2))
            at = helmet_cast(np.array([s * 1.08]), np.array([strap_el(np.array([1.08]))[0]]), 0.006)[0]
            out.append(slab(at, (0.030, 0.016, 0.046), "rubber", head, frame_from(at - HC)))
    return out


def helmet_details(detail):
    out = []
    head = w_bone("Head")
    n = [40, 20, 10][detail]
    # Raised trim above the eye port and a chin bar spoiler.
    out.append(helmet_strip(-0.62, 0.62, lambda a: -0.515 + 0.02 * a * a, 0.055, 0.010, 0.010, "rubber",
                            n // 2 + 1, rows=3 if detail < 2 else 2, crown=0.004))
    if detail < 2:
        # Mouth vent slats and roost mesh.
        for k in range(5 if detail == 0 else 3):
            az = (k - (2 if detail == 0 else 1)) * (0.16 if detail == 0 else 0.3)
            at = helmet_cast(np.array([az]), np.array([-0.515]), 0.015)[0]
            out.append(slab(at, (0.010, 0.008, 0.028), "metal", head, frame_from(helmet_dirs(np.array([az]), np.array([-0.2]))[0])))
        for s in (-1, 1):
            # Cheek vents, rear exhaust vents and crown intakes.
            for az, el, size, mat in ((s * 0.98, -0.47, (0.046, 0.012, 0.020), "rubber"),
                                      (s * 2.75, 0.42, (0.042, 0.014, 0.018), "rubber"),
                                      (s * 0.42, 0.86, (0.030, 0.012, 0.042), "rubber"),
                                      (s * 2.50, 0.75, (0.030, 0.012, 0.050), "helmet_accent")):
                at = helmet_cast(np.array([az]), np.array([el]), 0.001)[0]
                nrm = helmet_dirs(np.array([az]), np.array([el]))[0]
                out.append(slab(at, size, mat, head, frame_from(nrm), bevel=0.4))
        out.append(helmet_strip(math.pi * 0.83, math.pi * 1.17, lambda a: np.full_like(a, -0.43), 0.05, 0.006, 0.008,
                                "rubber", 9))

    # Peak: from above the port, running forward and up.
    nu, nv = [(23, 11), (13, 7), (7, 4)][detail]
    u = np.linspace(-1, 1, nu)
    v = np.linspace(0, 1, nv)
    uu, vv = np.meshgrid(u, v)
    uu, vv = uu.ravel(), vv.ravel()
    a = uu * 0.95
    root_el = 0.50 - 0.05 * uu * uu
    root = helmet_cast(a, root_el, 0.006)
    reach = 0.108 - 0.072 * np.abs(uu) ** 2.4
    lift = 0.040 * vv - 0.006 * vv * vv
    fwd = np.stack([0.20 * uu, np.ones_like(uu), np.zeros_like(uu)], axis=1)
    top = root + unit(fwd) * (reach * vv)[:, None]
    top[:, 2] += lift * (1 - 0.35 * uu * uu)
    # Ridges along the peak.
    top[:, 2] += 0.006 * np.cos(uu * math.pi * 2.0) * np.sin(math.pi * np.clip(vv, 0.05, 0.9)) * (1 - uu * uu)
    under = top - np.array([0, 0, 0.0065])

    def peak_mats(c):
        x = np.abs(c[:, 0])
        return np.where((x > 0.030) & (x < 0.062), "helmet_accent", "helmet").tolist()
    out.append(shell(top, under, nu, nv, peak_mats, head, smooth_angle=45.0))
    if detail < 2:
        for s in (-1, 1):
            # Peak side arms and their screws.
            out.append(helmet_strip(s * 0.86, s * 1.45, lambda x: 0.47 - 0.10 * (np.abs(x) - 0.86), 0.050, 0.009,
                                    0.008, "helmet", 9))
            at = helmet_cast(np.array([s * 1.36]), np.array([0.415]), 0.011)[0]
            out.append(tube([at - unit(at - HC) * 0.006, at + unit(at - HC) * 0.003], 0.009, 8, "metal", head,
                            up=(0, 0, 1)))
    return out


# --------------------------------------------------------------------------------------------
# Materials

def srgb_to_linear(c):
    return tuple(((x / 12.92) if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4) for x in c)


MATERIALS = {
    # name: (sRGB colour, roughness, metallic, weave)
    "helmet": ((0.90, 0.90, 0.88), 0.28, 0.0, None),
    "helmet_accent": ((0.80, 0.16, 0.08), 0.28, 0.0, None),
    "goggle_lens": ((0.22, 0.18, 0.14), 0.06, 0.95, None),
    "jersey": ((0.76, 0.14, 0.08), 0.82, 0.0, "mesh"),
    "jersey_accent": ((0.88, 0.88, 0.85), 0.80, 0.0, "mesh"),
    "armour": ((0.09, 0.09, 0.10), 0.38, 0.0, None),
    "trousers": ((0.14, 0.15, 0.17), 0.80, 0.0, "twill"),
    "trousers_accent": ((0.72, 0.13, 0.08), 0.76, 0.0, "twill"),
    "gloves": ((0.12, 0.12, 0.13), 0.68, 0.0, "twill"),
    "boots": ((0.30, 0.31, 0.33), 0.45, 0.0, None),
    "rubber": ((0.045, 0.045, 0.05), 0.72, 0.0, None),
    "metal": ((0.62, 0.63, 0.65), 0.36, 0.9, None),
    "number_panel": ((0.95, 0.95, 0.95), 0.75, 0.0, None),
}


def weave_normal(kind, size=256):
    y, x = np.mgrid[0:size, 0:size] / size
    if kind == "mesh":
        # Perforated sports mesh: staggered dimples.
        n = 40
        row = np.floor(y * n)
        gx = (x * n + 0.5 * (row % 2)) % 1.0 - 0.5
        gy = (y * n) % 1.0 - 0.5
        h = -np.exp(-(gx * gx + gy * gy) / 0.06)
        strength = 0.9
    else:
        n = 48
        d = (x + y) * n
        h = 0.6 * np.sin(2 * math.pi * d) + 0.4 * np.sin(2 * math.pi * x * n) * np.sin(2 * math.pi * y * n)
        strength = 0.45
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5 * size / n / 6.0
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5 * size / n / 6.0
    nrm = unit(np.stack([-dx * strength * 3, -dy * strength * 3, np.ones_like(h)], axis=-1))
    rgba = np.ones((size, size, 4), np.float32)
    rgba[..., :3] = nrm * 0.5 + 0.5
    img = bpy.data.images.new("weave_" + kind, size, size, alpha=True)
    img.colorspace_settings.name = "Non-Color"
    img.pixels.foreach_set(rgba.ravel())
    img.pack()
    return img


def make_materials():
    weaves = {k: weave_normal(k) for k in ("mesh", "twill")}
    mats = {}
    for name, (colour, rough, metal, weave) in MATERIALS.items():
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        nodes, links = m.node_tree.nodes, m.node_tree.links
        bsdf = next(n for n in nodes if n.type == "BSDF_PRINCIPLED")
        bsdf.inputs["Base Color"].default_value = srgb_to_linear(colour) + (1,)
        bsdf.inputs["Roughness"].default_value = rough
        bsdf.inputs["Metallic"].default_value = metal
        m.use_backface_culling = True
        if weave:
            tex = nodes.new("ShaderNodeTexImage")
            tex.image = weaves[weave]
            nm = nodes.new("ShaderNodeNormalMap")
            nm.inputs["Strength"].default_value = 0.7
            links.new(tex.outputs["Color"], nm.inputs["Color"])
            links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
        if name == "number_panel":
            # Invisible until RiderLook paints a number on it.
            bsdf.inputs["Alpha"].default_value = 0.0
            m.blend_method = "BLEND"
        mats[name] = m
    return mats


# --------------------------------------------------------------------------------------------
# Assembly

def occluder(p):
    d = np.minimum(sdf_jersey(p), sdf_trousers(p))
    d = np.minimum(d, sdf_boots(p))
    return np.minimum(d, helmet_field(p))


def bake_ao(piece):
    v = piece.verts
    n = np.zeros_like(v)
    for f in piece.faces:
        a, b, c = v[f[0]], v[f[1]], v[f[2]]
        fn = np.cross(b - a, c - a)
        for i in f:
            n[i] += fn
    n = unit(n)
    occ = np.zeros(len(v))
    for step, weight in ((0.02, 0.45), (0.05, 0.35), (0.11, 0.2)):
        d = occluder(v + n * step)
        occ += weight * np.clip((step - d) / step, 0, 1)
    return 1.0 - 0.55 * np.clip(occ, 0, 1)


def assemble(name, pieces, mats, arm_ob):
    order = [m for m in MATERIALS if any(m in p.mats for p in pieces)]
    verts, faces, face_mat, uvs, shade, weights = [], [], [], [], [], []
    sharp_angle = []
    offset = 0
    for p in pieces:
        verts.append(p.verts)
        faces += [[i + offset for i in f] for f in p.faces]
        face_mat += [order.index(m) for m in p.mats]
        uvs += p.uvs
        s = p.shade * (bake_ao(p) if p.use_ao else 1.0)
        shade.append(np.clip(s, 0.0, 1.0))
        weights.append(p.weights)
        sharp_angle += [p.smooth_angle] * len(p.faces)
        offset += len(p.verts)
    verts = np.concatenate(verts)
    shade = np.concatenate(shade)
    weights = np.concatenate(weights)

    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], faces)
    assert len(me.polygons) == len(faces)
    for m in order:
        me.materials.append(mats[m])
    me.polygons.foreach_set("material_index", np.array(face_mat, np.int32))
    me.polygons.foreach_set("use_smooth", np.ones(len(faces), bool))
    uv = me.uv_layers.new(name="UVMap")
    flat = np.concatenate([np.asarray(u) for u in uvs]).astype(np.float32)
    uv.data.foreach_set("uv", flat.ravel())
    col = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    rgba = np.ones((len(verts), 4), np.float32)
    rgba[:, :3] = shade[:, None]
    col.data.foreach_set("color", rgba.ravel())
    me.color_attributes.active_color = col
    me.update()

    bm = bmesh.new()
    bm.from_mesh(me)
    bm.faces.ensure_lookup_table()
    for e in bm.edges:
        if len(e.link_faces) == 2:
            limit = math.radians(min(sharp_angle[e.link_faces[0].index], sharp_angle[e.link_faces[1].index]))
            if e.calc_face_angle(0.0) > limit:
                e.smooth = False
    bm.to_mesh(me)
    bm.free()

    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    # At most four bones per vertex, normalised.
    top = np.argsort(-weights, axis=1)[:, :4]
    vals = np.take_along_axis(weights, top, axis=1)
    vals[vals < 0.012] = 0
    vals = vals / vals.sum(axis=1, keepdims=True)
    groups = {}
    for bone in BONES:
        groups[bone] = ob.vertex_groups.new(name=bone)
    for k in range(4):
        for i in np.nonzero(vals[:, k] > 0)[0]:
            groups[BONES[top[i, k]]].add([int(i)], float(vals[i, k]), "ADD")
    ob.parent = arm_ob
    mod = ob.modifiers.new("skin", "ARMATURE")
    mod.object = arm_ob
    tris = sum(len(p.vertices) - 2 for p in me.polygons)
    print("%s: %d triangles, %d vertices" % (name, tris, len(me.vertices)))
    return tris


def make_armature():
    data = bpy.data.armatures.new("RiderSkeleton")
    ob = bpy.data.objects.new("Armature", data)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.mode_set(mode="EDIT")
    made = {}
    for name, head, tail, parent in bone_table():
        b = data.edit_bones.new(name)
        b.head, b.tail = head, tail
        # Local X ends up as the bending axis of elbows, knees and spine.
        b.align_roll(Vector((0, 1, 0)) if abs(b.vector.normalized().y) < 0.9 else Vector((0, 0, 1)))
        if parent:
            b.parent = made[parent]
        made[name] = b
    bpy.ops.object.mode_set(mode="OBJECT")
    return ob


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mats = make_materials()
    arm_ob = make_armature()

    print("surfacing garments")
    jersey = Garment(sdf_jersey, (-0.77, -0.19, 0.96), (0.77, 0.16, 1.55), 0.0055, folds_jersey)
    trousers = Garment(sdf_trousers, (-0.21, -0.17, 0.22), (0.21, 0.15, 1.10), 0.0055, folds_trousers)
    boot = Garment(sdf_boots, (-0.19, -0.13, 0.01), (0.19, 0.23, 0.48), 0.005, no_folds, smooth=2)
    glove = Garment(sdf_glove, (0.65, -0.07, 1.39), (0.92, 0.095, 1.49), 0.0019, no_folds, smooth=2)

    for detail in range(3):
        print("level", detail)

        def build(jersey_tris, trouser_tris):
            pieces = [
                garment_piece(jersey, jersey_tris, panel_jersey, w_upper, upper_axis, detail),
                garment_piece(trousers, trouser_tris, panel_trousers, w_lower, lower_axis, detail),
            ]
            pieces += boots(boot, detail) + gloves(glove, detail)
            pieces.append(helmet_shell(detail))
            pieces += helmet_details(detail) + goggles(detail)
            pieces += chest_plate(detail, False) + chest_plate(detail, True)
            pieces += shoulder_caps(detail) + armour_straps(detail) + collar(detail)
            pieces += elbow_guards(detail) + knee_guards(detail)
            if detail < 2:
                pieces += seams(jersey, trousers, detail)
            pieces.append(number_panel())
            return pieces

        # Cloth takes whatever the budget has left after the hard gear.
        jt, tt = [(7600, 6200), (2400, 2000), (520, 420)][detail]
        pieces = build(jt, tt)
        total = sum(len(f) - 2 for p in pieces for f in p.faces)
        spare = int(TARGETS[detail] * 0.99) - total
        if abs(spare) > TARGETS[detail] * 0.02:
            cloth = jt + tt
            scale = max(0.35, (cloth + spare * 0.9) / cloth)
            pieces = build(int(jt * scale), int(tt * scale))
        assemble("Rider_LOD%d" % detail, pieces, mats, arm_ob)

    bpy.ops.export_scene.gltf(
        filepath=OUT, export_format="GLB", export_yup=True, export_apply=False,
        export_skins=True, export_animations=False, export_morph=False,
        export_vertex_color="ACTIVE", export_all_vertex_colors=False,
        export_tangents=True, export_image_format="AUTO", export_def_bones=False)
    print("wrote", OUT, os.path.getsize(OUT))


main()
