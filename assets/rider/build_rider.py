"""Builds the off-road riders and exports assets/rider/rider.glb or, with "woman", rider_woman.glb.

    blender --background --factory-startup --python assets/rider/build_rider.py [-- woman]

Blender space here: +X is the rider's right, +Y is forward, +Z is up. The glTF exporter turns that
into Godot's -Z forward, +Y up.

The body comes from human_base.npz (see make_human.py). Cloth is that body offset outward, pulled
taut across its hollows, creased and given a hem; gloves are the hands themselves, a few millimetres
proud. Armour and straps are projected onto the finished cloth, so they sit on it. Skin weights are
read from the body underneath, so a garment and whatever is worn over it move together.

The gear is modelled for the joints of human_base.npz. The woman is dressed with her joints moved to
those heights and reaches; at the end everything returns to her own proportions and height.
"""
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
WOMAN = "--" in sys.argv and "woman" in sys.argv[sys.argv.index("--") + 1:]
OUT = os.path.join(HERE, "rider_woman.glb" if WOMAN else "rider.glb")
SIZE = 1.68 / 1.755 if WOMAN else 1.0  # her height barefoot over the one both bodies are shaped at
TARGETS = [60000, 12000, 3000]


UV_PER_METRE = 4.0
# How far cloth is evened out before it is creased. Riding kit hangs straight over a narrower waist
# and wider hips instead of following them, which takes more.
JERSEY_RELAX, TROUSERS_RELAX, SLACK = (170, 110, 0.007) if WOMAN else (40, 22, 0.0)

# --------------------------------------------------------------------------------------------
# The body and its skeleton

BASE = dict(np.load(os.path.join(HERE, "human_woman.npz" if WOMAN else "human_base.npz")))
BONES = [str(n) for n in BASE["bones"]]


class Fit:
    """Moves a body's joints to those the gear is modelled for, and back again. Heights are matched
    everywhere, reaches only along the arms; the head just moves, so no face or helmet is stretched."""

    def __init__(self, base, model):
        bone = lambda data, name, axis: float(data["heads"][BONES.index(name)][axis])
        pairs = lambda names, axis: [(bone(base, n, axis), bone(model, n, axis)) for n in names]
        z = pairs(("RightFoot", "RightLowerLeg", "RightUpperLeg", "RightUpperArm", "Head"), 2)
        self.z = self.table([(-0.1, -0.1), (0.0, 0.0)] + z, 2.2)
        x = pairs(("RightUpperArm", "RightLowerArm", "RightHand"), 0)
        # Half of the shoulder's difference, so the chest keeps its own breadth.
        x[0] = (x[0][0], (x[0][0] + x[0][1]) * 0.5)
        self.x = self.table([(0.0, 0.0), (0.12, 0.12)] + x, 1.2)

    @staticmethod
    def table(stations, end):
        a, b = stations[-1]
        a, b = np.array(stations + [(a + 0.05, b + 0.05), (end, b + end - a)]).T
        fine = np.linspace(a[0], end, 4000)
        eased = np.interp(fine, a, b)
        for _ in range(3):  # round off the corners between stations
            wide = np.pad(eased, 20, mode="reflect", reflect_type="odd")
            eased = np.convolve(wide, np.ones(41) / 41, mode="valid")
        return fine, eased

    @staticmethod
    def arm(z):
        t = np.clip((z - 1.22) / 0.14, 0.0, 1.0)
        return t * t * (3 - 2 * t)

    def to_model(self, p):
        out = np.array(p, float)
        out[:, 2] = np.interp(out[:, 2], *self.z)
        reach = np.sign(out[:, 0]) * np.interp(np.abs(out[:, 0]), *self.x)
        out[:, 0] += (reach - out[:, 0]) * self.arm(out[:, 2])
        return out

    def to_body(self, p):
        out = np.array(p, float)
        # The reach at each height is a blend of two tables, so solve for it by halving.
        blend, want = self.arm(out[:, 2]), np.abs(out[:, 0])
        low, high = np.zeros(len(out)), np.full(len(out), 1.2)
        for _ in range(26):
            mid = (low + high) * 0.5
            over = mid + (np.interp(mid, *self.x) - mid) * blend > want
            low, high = np.where(over, low, mid), np.where(over, mid, high)
        out[:, 0] = np.sign(out[:, 0]) * (low + high) * 0.5
        out[:, 2] = np.interp(out[:, 2], self.z[1], self.z[0])
        return out


FIT = None
if WOMAN:
    FIT = Fit(BASE, dict(np.load(os.path.join(HERE, "human_base.npz"))))
    for _key in ("verts", "heads", "tails"):
        BASE[_key] = FIT.to_model(BASE[_key])
BI = {n: i for i, n in enumerate(BONES)}
HEADS = {n: BASE["heads"][i].astype(float) for i, n in enumerate(BONES)}
TAILS = {n: BASE["tails"][i].astype(float) for i, n in enumerate(BONES)}
PARENTS = {n: str(BASE["parents"][i]) or None for i, n in enumerate(BONES)}

HAND_Z = float(HEADS["RightLowerArm"][2])
ARM_Y = float(HEADS["RightLowerArm"][1])
WRIST_X = float(HEADS["RightHand"][0])
ELBOW_X = float(HEADS["RightLowerArm"][0])
HIP_X = float(HEADS["RightUpperLeg"][0])
KNEE_Z = float(HEADS["RightLowerLeg"][2])
ANKLE = HEADS["RightFoot"]
BOOT_TOP = 0.455


def bone_table():
    """(name, head, tail, parent) for every bone, parents first."""
    return [(n, tuple(HEADS[n]), tuple(TAILS[n]), PARENTS[n]) for n in BONES]


def leg_centre(z):
    """Where the leg bones run at a height, right leg."""
    pts = [HEADS["RightFoot"], HEADS["RightLowerLeg"], HEADS["RightUpperLeg"]]
    zs = [p[2] for p in pts]
    return np.interp(z, zs, [p[0] for p in pts]), np.interp(z, zs, [p[1] for p in pts])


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
    d = creases(p, JERSEY_CREASES, 21)
    # Plates of armour keep the cloth under them flat.
    flat = smooth01(0.175, 0.125, x) * smooth01(1.175, 1.215, z)
    d = d * (1.0 - 0.85 * flat)
    guard = gauss(x, ELBOW_X + 0.035, 0.085) * smooth01(0.005, -0.03, y - ARM_Y) * smooth01(1.30, 1.36, z)
    d = d * (1.0 - 0.85 * guard)
    d += 0.0030 * vnoise(p, 14.0) + 0.0010 * vnoise(p, 41.0)
    # Cloth blousing just above the kidney belt.
    d += gauss(z, 1.165, 0.024) * smooth01(0.22, 0.17, x) * (0.006 + 0.004 * vnoise(p + 9.0, 9.0))
    # Straps pull the cloth in.
    d -= gauss(z, 1.122, 0.026) * smooth01(0.22, 0.17, x) * 0.008
    d -= gauss(z, 1.248, 0.018) * smooth01(0.09, 0.12, x) * smooth01(0.21, 0.17, x) * 0.006
    d -= gauss(x, 0.108, 0.018) * smooth01(1.36, 1.42, z) * 0.005
    return d


def folds_trousers(p):
    d = creases(p, TROUSER_CREASES, 34)
    d *= 1.0 - 0.85 * gauss(p[:, 2], KNEE_Z + 0.02, 0.085) * smooth01(-0.005, 0.035, p[:, 1])
    d += 0.0030 * vnoise(p + 1.7, 13.0) + 0.0010 * vnoise(p + 5.2, 39.0)
    return d


def no_folds(p):
    return np.zeros(len(p))
def unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)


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


# --------------------------------------------------------------------------------------------
# Surfaces: ray and nearest-point queries on a triangle mesh

def triangles(faces):
    out = []
    for f in faces:
        f = [int(i) for i in f if i >= 0]
        for k in range(1, len(f) - 1):
            out.append((f[0], f[k], f[k + 1]))
    return out


def vertex_normals(v, faces):
    n = np.zeros_like(v)
    t = np.array(triangles(faces))
    fn = np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]])
    for k in range(3):
        np.add.at(n, t[:, k], fn)
    return unit(n)


class Surface:
    def __init__(self, verts, faces):
        self.v = np.asarray(verts, float)
        self.tri = triangles(faces)
        self.bvh = BVHTree.FromPolygons([tuple(p) for p in self.v], self.tri)

    def nearest(self, points):
        co = np.zeros((len(points), 3))
        no = np.zeros((len(points), 3))
        idx = np.zeros(len(points), int)
        for k, p in enumerate(points):
            c, n, i, _d = self.bvh.find_nearest(Vector(p))
            co[k], no[k], idx[k] = c, n, i
        return co, no, idx

    def cast(self, origins, dirs, offset=0.0, reach=0.4):
        """Outermost point along each ray, moved a further offset along it."""
        out = np.zeros((len(origins), 3))
        for k, (o, d) in enumerate(zip(origins, dirs)):
            start, direction = Vector(o), Vector(d)
            best = None
            travelled = 0.0
            while travelled < reach:
                hit, _n, _i, dist = self.bvh.ray_cast(start, direction, reach - travelled)
                if hit is None:
                    break
                best = hit
                travelled += dist + 1e-4
                start = hit + direction * 1e-4
            if best is None:
                best = self.bvh.find_nearest(Vector(o) + direction * reach * 0.4)[0]
            out[k] = np.array(best) + d * offset
        return out


class Body:
    def __init__(self):
        self.verts = BASE["verts"].astype(float)
        self.weights = BASE["weights"].astype(float)
        part = BASE["part"]
        faces = [[int(i) for i in f if i >= 0] for f in BASE["faces"]]
        faces = [f for f in faces if all(part[i] == 0 for i in f)]
        used = sorted({i for f in faces for i in f})
        remap = {old: new for new, old in enumerate(used)}
        v, w = self.verts[used], self.weights[used]
        self.verts, self.faces, self.weights = smoothed(v, [[remap[i] for i in f] for f in faces], w)
        self.normals = vertex_normals(self.verts, self.faces)
        self.dom = np.argmax(self.weights, axis=1)
        self.surface = Surface(self.verts, self.faces)
        eyes = [BASE["verts"][part == k].mean(axis=0).astype(float) for k in (1, 2)]
        self.eyes = sorted(eyes, key=lambda e: e[0])
        self._regions = {}

    def select(self, test):
        """Faces whose vertices all pass test(points, dominant bone names)."""
        names = np.array(BONES)[self.dom]
        ok = test(self.verts, names)
        return [f for f in self.faces if all(ok[i] for i in f)]

    def region(self, name):
        if name not in self._regions:
            tests = {
                "upper": lambda v, n: (v[:, 2] > 0.93) & (np.abs(v[:, 0]) < 0.79),
                "lower": lambda v, n: (v[:, 2] < 1.14) & (np.abs(v[:, 0]) < 0.33),
                "hands": lambda v, n: np.abs(v[:, 0]) > 0.66,
                "neck": lambda v, n: (v[:, 2] > 1.42) & (np.abs(v[:, 0]) < 0.14),
            }
            faces = self.select(tests[name])
            used = sorted({i for f in faces for i in f})
            remap = {old: new for new, old in enumerate(used)}
            surf = Surface(self.verts[used], [[remap[i] for i in f] for f in faces])
            self._regions[name] = (surf, self.weights[used])
        return self._regions[name]

    def weight_fn(self, name):
        surf, weights = self.region(name)

        def fn(points):
            co, _no, idx = surf.nearest(points)
            t = np.array(surf.tri)[idx]
            a, b, c = surf.v[t[:, 0]], surf.v[t[:, 1]], surf.v[t[:, 2]]
            v0, v1, v2 = b - a, c - a, co - a
            d00, d01, d11 = (v0 * v0).sum(1), (v0 * v1).sum(1), (v1 * v1).sum(1)
            d20, d21 = (v2 * v0).sum(1), (v2 * v1).sum(1)
            den = np.maximum(d00 * d11 - d01 * d01, 1e-18)
            vb = np.clip((d11 * d20 - d01 * d21) / den, 0, 1)
            wc = np.clip((d00 * d21 - d01 * d20) / den, 0, 1)
            u = np.clip(1 - vb - wc, 0, 1)
            out = weights[t[:, 0]] * u[:, None] + weights[t[:, 1]] * vb[:, None] + weights[t[:, 2]] * wc[:, None]
            return out / out.sum(axis=1)[:, None]
        return fn


def smoothed(v, faces, weights):
    """One level of subdivision surface, carrying the weights along."""
    ob = mesh_object("tmp", v, faces)
    groups = [ob.vertex_groups.new(name=n) for n in BONES]
    for i, b in zip(*np.nonzero(weights > 0.001)):
        groups[b].add([int(i)], float(weights[i, b]), "ADD")
    mod = ob.modifiers.new("s", "SUBSURF")
    mod.levels = mod.render_levels = 1
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
    out_v = np.array([p.co[:] for p in me.vertices])
    out_f = [list(p.vertices) for p in me.polygons]
    ob.modifiers.clear()
    ob.data = me
    w = np.zeros((len(out_v), len(BONES)))
    for i, p in enumerate(me.vertices):
        for g in p.groups:
            w[i, g.group] = g.weight
    bpy.data.objects.remove(ob)
    return out_v, out_f, w / np.maximum(w.sum(axis=1), 1e-9)[:, None]


def w_bone(name):
    def fn(p):
        w = np.zeros((len(p), len(BONES)))
        w[:, BI[name]] = 1
        return w
    return fn


class Piece:
    def __init__(self, verts, faces, mats, weight_fn, uvs=None, smooth_angle=60.0, ao=True, weight_points=None):
        self.verts = np.asarray(verts, float)
        self.faces = [list(f) for f in faces]
        self.mats = [mats] * len(self.faces) if isinstance(mats, str) else list(mats)
        self.weights = weight_fn(self.verts if weight_points is None else weight_points)
        self.uvs = uvs
        self.smooth_angle = smooth_angle
        self.use_ao = ao
        self.bead = None
        self.group = "Rider"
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


def cut(verts, faces, planes, tags=None):
    """Splits faces along planes so colour panels get straight edges.

    planes: (point, normal, mask) with mask(centres) choosing which faces the cut may touch.
    """
    bm = bmesh.new()
    vs = [bm.verts.new(v) for v in verts]
    for k, f in enumerate(faces):
        try:
            face = bm.faces.new([vs[i] for i in f])
            face.material_index = 0 if tags is None else int(tags[k])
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
    out_t = [f.material_index for f in bm.faces]
    bm.free()
    return (out_v, out_f) if tags is None else (out_v, out_f, out_t)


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


def patch(surf, ray_fn, nu, nv, offset, thick, mats, weight_fn, closed_u=False, crown=0.0, weight_base=True,
          reach=0.4, relief=None, **kw):
    """Plate over a surface. ray_fn(u, v) -> (origins, directions) for u, v in [0, 1]."""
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
    if relief is not None:
        lift = lift + relief(uu.ravel(), vv.ravel())
    base = surf.cast(o, d, 0.0, reach)
    top = base + d * (offset + lift)[:, None]
    if thick:
        under = base + d * (offset - thick + lift * 0.6)[:, None]
        piece = shell(top, under, nu, nv, mats, weight_fn, closed_u, **kw)
    else:
        faces = grid_faces(nu, nv, closed_u)
        f0 = faces[len(faces) // 2]
        if np.dot(np.cross(top[f0[2]] - top[f0[0]], top[f0[3]] - top[f0[1]]), d[f0[0]]) < 0:
            faces = [f[::-1] for f in faces]
        piece = Piece(top, faces, mats(centres_of(top, faces)) if callable(mats) else mats, weight_fn,
                      smooth_angle=kw.get("smooth_angle", 60.0))
        piece.uvs = box_uvs(top, faces)
    if weight_base:
        w = weight_fn(base)
        piece.weights = np.concatenate([w] * (len(piece.verts) // len(base)))
    return piece


def radial(surf, o, d, offset=0.0, reach=0.4):
    return surf.cast(np.atleast_2d(np.asarray(o, float)), unit(np.atleast_2d(np.asarray(d, float))), offset, reach)[0]


# --------------------------------------------------------------------------------------------
# Cloth

def submesh(verts, faces):
    used = sorted({i for f in faces for i in f})
    remap = {old: new for new, old in enumerate(used)}
    return np.array(used), verts[used], [[remap[i] for i in f] for f in faces]


class Garment:
    """The body pushed outward, relaxed like taut fabric, then creased."""

    def __init__(self, body, faces, offset, folds, relax=25, clear=0.7):
        used, v, f = submesh(body.verts, faces)
        n = body.normals[used]
        off = offset(v)
        p = v + n * off[:, None]
        tri = np.array(triangles(f))
        edges = np.concatenate([tri[:, [0, 1]], tri[:, [1, 2]], tri[:, [2, 0]]])
        count = {}
        for a, b in edges:
            count[(a, b)] = count.get((a, b), 0) + 1
        rim = {(a, b) for (a, b) in count if (b, a) not in count}
        on_rim = np.zeros(len(v), bool)
        for a, b in rim:
            on_rim[a] = on_rim[b] = True
        deg = np.zeros(len(v))
        np.add.at(deg, edges[:, 0], 1)
        for _ in range(relax):
            acc = np.zeros_like(p)
            np.add.at(acc, edges[:, 0], p[edges[:, 1]])
            move = acc / np.maximum(deg, 1)[:, None] - p
            move[on_rim] = 0
            p = p + 0.6 * move
            co, no, _i = body.surface.nearest(p)
            depth = ((p - co) * no).sum(axis=1)
            need = off * clear
            low = depth < need
            p[low] += no[low] * (need - depth)[low, None]
        normals = vertex_normals(p, f)
        # Rigid armour rides on the cloth as it was before creasing, lifted clear of the creases.
        self.smooth = Surface(p + normals * 0.003, f)
        p = p + normals * folds(p)[:, None]
        # A crease must never sink into the skin.
        co, no, _i = body.surface.nearest(p)
        depth = ((p - co) * no).sum(axis=1)
        low = depth < 0.003
        p[low] += no[low] * (0.003 - depth)[low, None]
        self.verts, self.faces, self.folds = p, f, folds
        self.surface = None

    def finish(self):
        self.surface = Surface(self.verts, self.faces)

    def trim(self, fields):
        """Smooth hems: whatever lies where a field is positive is cut off along its zero line."""
        v, f = self.verts, [list(map(int, x)) for x in triangles(self.faces)]
        for field in fields:
            v, f = iso_split(v, f, field)
            beyond = field(centres_of(v, f)) > 0
            _used, v, f = submesh(v, [x for x, b in zip(f, beyond) if not b])
        self.verts, self.faces = v, f

    def level(self, target):
        return decimate(self.verts, self.faces, target)


def boundary_loops(v, faces):
    edges = {}
    for f in faces:
        for a, b in zip(f, list(f[1:]) + [f[0]]):
            edges[(a, b)] = True
    nxt = {a: b for (a, b) in edges if (b, a) not in edges}
    loops = []
    while nxt:
        start = next(iter(nxt))
        loop = [start]
        cur = nxt.pop(start)
        while cur != start and cur in nxt:
            loop.append(cur)
            cur = nxt.pop(cur)
        if len(loop) > 8:
            loops.append(v[loop])
    return loops


def even_path(pts, count, closed):
    if closed:
        pts = np.vstack([pts, pts[:1]])
    lengths = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))])
    s = np.linspace(0, lengths[-1], count, endpoint=not closed)
    return np.stack([np.interp(s, lengths, pts[:, i]) for i in range(3)], axis=1)


def hems(g, radius, mats, weight_fn, count, sides):
    """A rolled, thick edge round every opening of a garment."""
    out = []
    for loop in boundary_loops(g.verts, g.faces):
        path = even_path(loop, count, True)
        for _ in range(2):
            path = path * 0.5 + (np.roll(path, 1, axis=0) + np.roll(path, -1, axis=0)) * 0.25
        centre = path.mean(axis=0)
        spread = path - centre
        axis = np.linalg.svd(spread)[2][2]
        out.append(tube(path, radius, sides, mats(centre), weight_fn, closed=True, up=axis))
    return out


def jersey_offset(v):
    x, z = np.abs(v[:, 0]), v[:, 2]
    arm = smooth01(0.21, 0.30, x)
    off = 0.019 - 0.005 * arm
    off += (1 - arm) * gauss(z, 1.14, 0.08) * 0.010     # loose at the waist
    off += (1 - arm) * gauss(z, 1.13, 0.13) * SLACK
    off += arm * gauss(x, ELBOW_X, 0.09) * 0.007        # and at the elbows
    off += arm * gauss(x, 0.31, 0.07) * 0.004
    off -= smooth01(0.60, 0.69, x) * 0.008              # snug at the wrist
    # Over the waistband where it hangs out, inside it where tucked.
    low = smooth01(1.10, 1.05, z)
    off += low * (0.031 + SLACK - off)
    return off


def trousers_offset(v):
    x, y, z = np.abs(v[:, 0]), v[:, 1], v[:, 2]
    off = np.full(len(v), 0.012)
    off += gauss(z, 1.04, 0.05) * 0.008 + gauss(z, 0.92, 0.09) * SLACK * 0.7
    off += gauss(z, KNEE_Z, 0.09) * 0.006
    off += gauss(z, 0.86, 0.07) * gauss(x, 0.05, 0.07) * 0.006
    off += gauss(z, 0.70, 0.13) * 0.004
    off -= smooth01(BOOT_TOP + 0.02, BOOT_TOP - 0.06, z) * 0.007   # tucked into the boot
    return off


def glove_offset(v):
    x = np.abs(v[:, 0])
    return 0.0022 + 0.006 * smooth01(WRIST_X + 0.03, WRIST_X - 0.02, x)


def make_garments(body):
    everywhere_below = lambda limit: (lambda p: p[:, 2] - limit)
    jersey = Garment(body, body.select(lambda v, n: (v[:, 2] > 0.90) & (np.abs(v[:, 0]) < 0.74)
                                       & (v[:, 2] < 1.58)), jersey_offset, folds_jersey, relax=JERSEY_RELAX)
    jersey.trim([
        # The hem hangs lower at the back and rides up where it is tucked.
        lambda p: (0.975 + 0.093 * tucked(p)) - p[:, 2],
        # Neckline, higher behind than in front.
        lambda p: np.where(np.abs(p[:, 0]) < 0.14, p[:, 2] + 0.26 * p[:, 1] - 1.530, -1.0),
        lambda p: np.abs(p[:, 0]) - 0.700])
    v = jersey.verts
    near = smooth01(-0.045, -0.004, v[:, 2] + 0.26 * v[:, 1] - 1.530) * (np.abs(v[:, 0]) < 0.14)
    co, no, _i = body.surface.nearest(v)
    jersey.verts = v + (co + no * 0.0045 - v) * near[:, None]
    trousers = Garment(body, body.select(lambda v, n: (v[:, 2] < 1.11) & (v[:, 2] > 0.27) & (np.abs(v[:, 0]) < 0.32)),
                       trousers_offset, folds_trousers, relax=TROUSERS_RELAX)
    trousers.trim([lambda p: p[:, 2] - 1.062, lambda p: 0.31 - p[:, 2]])
    gloves = []
    for s in (1, -1):
        g = Garment(body, body.select(lambda v, n: (v[:, 0] * s > 0.66)), glove_offset, no_folds, relax=4, clear=0.85)
        g.trim([lambda p, s=s: 0.688 - p[:, 0] * s])
        g.finish()
        gloves.append(g)
    jersey.finish()
    trousers.finish()
    return jersey, trousers, gloves


def panel_jersey(v, f, detail):
    ax = lambda p: np.abs(p[:, 0])
    flank = lambda p: ax(p) - (0.095 + 0.16 * (p[:, 2] - 1.0))
    fields = [lambda p: ax(p) - 0.555, lambda p: ax(p) - 0.590, lambda p: p[:, 2] - 1.400,
              lambda p: ax(p) - 0.230, lambda p: p[:, 2] - 1.3]
    fields += [flank, lambda p: p[:, 2] - 1.33]
    if detail < 2:
        fields += [lambda p: ax(p) - BEAD_FROM, lambda p: ax(p) - BEAD_TO]
    v, f = split_along(v, f, fields)
    c = centres_of(v, f)
    x, z = np.abs(c[:, 0]), c[:, 2]
    accent = (x > 0.555) & (x < 0.590) & (z > 1.3)
    accent |= (z > 1.400) & (x < 0.230)
    accent |= (x > 0.095 + 0.16 * (z - 1.0)) & (x < 0.23) & (z < 1.33)
    return v, f, np.where(accent, "jersey_accent", "jersey").tolist()


def panel_trousers(v, f, detail):
    x_ = lambda p: np.abs(p[:, 0])
    outer = lambda p: x_(p) - (0.165 - 0.03 * (p[:, 2] - 0.96))
    fields = [lambda p: p[:, 2] - 1.030, lambda p: p[:, 2] - 0.660, lambda p: p[:, 2] - 0.700, outer,
              lambda p: p[:, 1] + 0.015, lambda p: p[:, 2] - 1.0]
    v, f = split_along(v, f, fields)
    c = centres_of(v, f)
    x, y, z = np.abs(c[:, 0]), c[:, 1], c[:, 2]
    accent = (outer(c) > 0) & (y > -0.015) & (z < 1.0) & (z > 0.70)
    accent |= (z > 0.660) & (z < 0.700)
    mats = np.where(accent, "trousers_accent", "trousers")
    mats = np.where(z > 1.030, "rubber", mats)
    return v, f, mats.tolist()


def garment_piece(g, target, panel, weight_fn, axis_fn, detail, mat=None):
    v, f = g.level(target)
    if panel:
        v, f, mats = panel(v, f, detail)
    else:
        mats = mat
    p = Piece(v, f, mats, weight_fn, smooth_angle=75.0)
    p.uvs = cylinder_uvs(v, f, axis_fn) if axis_fn else box_uvs(v, f)
    # Darken the valleys of the creases a little.
    p.shade = np.clip(1.0 + g.folds(v) * 20.0, 0.82, 1.0)
    if panel is panel_jersey:
        p.bead = bead_band(v, f)
    return p


def surface_point(g, rough, offset):
    """Nearest point on the finished garment, lifted off it."""
    co, no, _i = g.surface.nearest(np.asarray(rough, float))
    return co + no * offset


def seam(g, rough, weight_fn, mat, radius=0.0035, closed=False, count=24, sides=4):
    pts = np.asarray(rough, float)
    if closed:
        pts = np.vstack([pts, pts[:1]])
    lengths = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))])
    s = np.linspace(0, lengths[-1], count, endpoint=not closed)
    path = np.stack([np.interp(s, lengths, pts[:, i]) for i in range(3)], axis=1)
    on = surface_point(g, path, radius * 0.25)
    for _ in range(3):
        # Iron out the zigzag that snapping onto creased cloth leaves.
        mid = (np.roll(on, 1, axis=0) + np.roll(on, -1, axis=0)) * 0.5
        if not closed:
            mid[0], mid[-1] = on[0], on[-1]
        on = on * 0.5 + mid * 0.5
    up = unit(on.mean(axis=0) - np.array([0.0, 0.0, on[:, 2].mean() + 0.3]))
    return tube(on, radius, sides, mat, weight_fn, closed=closed, flat=0.55, up=up)


def seams(jersey, trousers, detail):
    out = []
    n = 34 if detail == 0 else 12
    sides = 4 if detail == 0 else 3
    tl = BODY.weight_fn("lower")
    lx = lambda z: float(leg_centre(z)[0])
    for s in (-1, 1):
        out.append(seam(trousers, [(s * (lx(z) + 0.16), -0.02, z) for z in np.linspace(0.97, 0.68, 10)], tl,
                        "trousers", 0.0026, count=n, sides=sides))
        out.append(seam(trousers, [(s * (lx(z) - 0.11), 0.0, z) for z in np.linspace(0.80, 0.49, 10)], tl,
                        "trousers", 0.0022, count=n, sides=sides))
    front = surface_point(trousers, [(0, 0.2, 1.047)], 0.006)[0]
    out.append(slab(front, (0.050, 0.010, 0.028), "metal", tl))
    out.append(slab(front + (0, 0.006, 0), (0.030, 0.005, 0.015), "rubber", tl))
    return out
def chest_plate(jersey, detail, back):
    surf, wf = jersey.smooth, BODY.weight_fn("upper")
    nu, nv = [(23, 19), (11, 9), (5, 5)][detail]
    face = -1.0 if back else 1.0
    low, high = (1.200, 1.445) if back else (1.240, 1.432)

    def rays(u, v):
        s = u * 2 - 1
        half = np.where(v < 0.62, 0.55 + 0.55 * v, 0.89 - 0.55 * np.maximum(v - 0.62, 0))
        z = low + v * (high - low)
        # Scooped neckline and a pointed lower edge.
        z = z - 0.040 * np.maximum(v - 0.6, 0) / 0.4 * (1 - s * s) * (0.5 if back else 1.0)
        z = z - 0.028 * np.maximum(0.3 - v, 0) / 0.3 * (1 - np.abs(s))
        return spine_rays(0.035 * s, s * half * (0.98 if back else 0.90), z, face)

    def relief(u, v):
        # A moulded keel with flutes beside it, all in one shell.
        s = u * 2 - 1
        swell = 0.007 * np.exp(-(s / 0.22) ** 2)
        flutes = 0.0035 * np.clip(np.sin(v * 17.0), 0, 1) * smooth01(0.30, 0.45, np.abs(s)) \
            * smooth01(0.85, 0.70, np.abs(s))
        return (swell + flutes) * smooth01(0.04, 0.20, v) * smooth01(0.96, 0.82, v)
    plate = patch(surf, rays, nu, nv, 0.0085, 0.0065, "armour", wf, crown=0.004, reach=0.30,
                  relief=None if back or detail == 2 else relief)
    out = [plate]
    if detail < 2:
        out.append(edge_trim(plate, nu, nv, 0.0042, "rubber", wf, 5 if detail == 0 else 3))
    if back and detail < 2:
        # Articulated spine segments below the number.
        for k in range(2):
            def seg(u, v, k=k):
                z = 1.138 + k * 0.040 + v * 0.034 - 0.012 * np.abs(u - 0.5)
                x = (u - 0.5) * (0.080 + 0.008 * k)
                return spine_rays(x, x * 2.5, z, -1.0)
            out.append(patch(surf, seg, 7 if detail == 0 else 5, 3, 0.011, 0.007, "armour", wf, reach=0.30))
    return out


def number_panel(jersey):
    def rays(u, v):
        x = (u - 0.5) * 0.20
        z = 1.275 + v * 0.120
        return spine_rays(x * 0.8, x * 1.2, z, -1.0)
    p = patch(jersey.smooth, rays, 9, 7, 0.0145, 0.0, "number_panel", BODY.weight_fn("upper"), reach=0.30)
    uu, vv = np.meshgrid(np.linspace(0, 1, 9), np.linspace(0, 1, 7))
    coords = np.stack([uu.ravel(), vv.ravel()], axis=1)
    p.uvs = [coords[f] for f in p.faces]
    return p


def shoulder_caps(jersey, detail):
    surf, wf = jersey.smooth, BODY.weight_fn("upper")
    nu, nv = [(19, 15), (8, 6), (5, 4)][detail]
    out = []
    for s in (-1, 1):
        def rays(u, v, s=s):
            x = 0.165 + u * 0.160
            ang = (v - 0.5) * 2 * (1.20 - 0.60 * u)
            o = np.stack([s * x, np.full_like(x, 0.012), np.full_like(x, HAND_Z - 0.01)], axis=1)
            d = np.stack([s * (0.30 - 0.55 * (1 - u)) * np.ones_like(x), np.sin(ang), np.cos(ang)], axis=1)
            return o, d

        def relief(u, v):
            return 0.006 * np.exp(-((v - 0.5) / 0.13) ** 2) * smooth01(0.0, 0.2, u) * smooth01(0.92, 0.72, u) \
                - 0.0025 * gauss(u, 0.74, 0.035)
        cap = patch(surf, rays, nu, nv, 0.006, 0.0055, "armour", wf, crown=0.006, reach=0.2, relief=relief)
        out.append(cap)
        if detail == 0:
            out.append(edge_trim(cap, nu, nv, 0.0032, "rubber", wf, 4))
    return out


def armour_straps(jersey, detail):
    # Straps lie on the cloth itself, a millimetre sunk into it.
    surf, wf = jersey.surface, BODY.weight_fn("upper")
    out = []
    n = [33, 11, 5][detail]
    for s in (-1, 1):
        def over(u, v, s=s):
            ang = (u - 0.5) * 2.2
            x = s * (0.108 + (v - 0.5) * 0.034)
            o = np.stack([x, axis_y(np.full_like(x, 1.36)), np.full_like(x, 1.36)], axis=1)
            d = np.stack([np.zeros_like(x), np.sin(ang), np.cos(ang)], axis=1)
            return o, d
        out.append(patch(surf, over, n, 3, 0.0045, 0.0055, "armour", wf, reach=0.22,
                         relief=lambda u, v: -0.0065 * smooth01(0.30, 0.46, np.abs(u - 0.5))))

        def flank(u, v, s=s):
            ang = 0.70 + u * 1.75
            z = 1.248 + (v - 0.5) * 0.034 + 0.008 * np.sin(ang)
            o = np.stack([np.zeros_like(u), axis_y(z), z], axis=1)
            d = np.stack([s * np.sin(ang), np.cos(ang), np.zeros_like(u)], axis=1)
            return o, d
        out.append(patch(surf, flank, n, 3, 0.0045, 0.0055, "rubber", wf, reach=0.30))
        if detail < 2:
            at = radial(surf, (0, axis_y(1.255), 1.255), (s, 0.15, 0), 0.007, reach=0.25)
            out.append(slab(at, (0.034, 0.007, 0.028), "metal", wf, frame_from((s, 0.15, 0))))

    def belt(u, v):
        ang = u * 2 * math.pi
        z = 1.122 + (v - 0.5) * 0.052
        o = np.stack([np.zeros_like(u), axis_y(z), z], axis=1)
        d = np.stack([np.sin(ang), np.cos(ang), np.zeros_like(u)], axis=1)
        return o, d
    if detail < 2:
        out.append(patch(surf, belt, [96, 36][detail], [4, 3][detail], 0.0055, 0.0075, "rubber", wf,
                         closed_u=True, reach=0.30))
        at = radial(surf, (0, axis_y(1.122), 1.122), (0, 1, 0), 0.008, reach=0.25)
        out.append(slab(at, (0.058, 0.008, 0.036), "armour", wf))
    return out


def collar(jersey, trousers, gloves_, detail):
    """Thick edges at the neck, cuffs, hem and glove gauntlets."""
    ju = BODY.weight_fn("upper")
    sides = [8, 5, 3][detail]
    out = hems(jersey, 0.0045, lambda c: "jersey_accent" if c[2] > 1.2 else "jersey", ju, [72, 30, 12][detail], sides)
    if detail < 2:
        for g in gloves_:
            out += hems(g, 0.0032, lambda c: "rubber", BODY.weight_fn("hands"), [32, 14][detail], sides)
    return out


def elbow_guards(jersey, detail):
    surf, wf = jersey.smooth, BODY.weight_fn("upper")
    nu, nv = [(15, 19), (7, 9), (5, 5)][detail]
    out = []
    for s in (-1, 1):
        def rays(u, v, s=s, lo=ELBOW_X - 0.035, hi=ELBOW_X + 0.105, spread=1.0):
            x = lo + v * (hi - lo)
            half = (1.20 - 0.70 * np.clip((x - ELBOW_X - 0.01) / 0.09, 0, 1)
                    - 0.35 * np.clip((ELBOW_X + 0.01 - x) / 0.04, 0, 1)) * spread
            ang = (u - 0.5) * 2 * half
            o = np.stack([s * x, np.full_like(x, ARM_Y), np.full_like(x, HAND_Z)], axis=1)
            d = np.stack([np.zeros_like(x), -np.cos(ang), np.sin(ang)], axis=1)
            return o, d
        out.append(patch(surf, rays, nu, nv, 0.011, 0.007, "armour", wf, crown=0.008, reach=0.14))
        if detail < 2:
            def cap(u, v, s=s):
                return rays(u, v * 0.55, s, ELBOW_X - 0.025, ELBOW_X + 0.070, 0.55)
            out.append(patch(surf, cap, 9, 9, 0.019, 0.007, "armour", wf, crown=0.006, reach=0.14))
        for x in (ELBOW_X - 0.022, ELBOW_X + 0.085):
            def strap(u, v, s=s, x=x):
                ang = u * 2 * math.pi
                xs = x + (v - 0.5) * 0.020
                o = np.stack([s * xs, np.full_like(u, ARM_Y), np.full_like(u, HAND_Z)], axis=1)
                d = np.stack([np.zeros_like(u), np.cos(ang), np.sin(ang)], axis=1)
                return o, d
            out.append(patch(surf, strap, [32, 14, 7][detail], 2 if detail else 3, 0.0035, 0.003, "rubber", wf,
                             closed_u=True, reach=0.14))
    return out


def knee_guards(trousers, detail):
    surf, wf = trousers.smooth, BODY.weight_fn("lower")
    nu, nv = [(27, 37), (11, 15), (5, 7)][detail]
    out = []
    lo, hi = BOOT_TOP - 0.012, KNEE_Z + 0.105
    mid = (KNEE_Z - lo) / (hi - lo)

    def around(s, z, ang):
        cx, cy = leg_centre(z)
        o = np.stack([s * cx, cy, z], axis=1)
        d = np.stack([np.sin(ang), np.cos(ang), np.zeros_like(z)], axis=1)
        return o, d

    for s in (-1, 1):
        def half(z):
            return 0.70 + 0.55 * np.exp(-((z - KNEE_Z) / 0.052) ** 2) - 0.30 * np.clip((z - KNEE_Z - 0.06) / 0.045, 0, 1)

        def rays(u, v, s=s):
            z = lo + v * (hi - lo)
            return around(s, z, (u - 0.5) * 2 * half(z))

        def relief(u, v):
            # One shell: a domed cap, a hinge groove either side of it and a shin ridge below.
            z = lo + v * (hi - lo)
            a = u * 2 - 1
            cap = 0.013 * np.exp(-((z - KNEE_Z) / 0.040) ** 2) * np.exp(-(a / 0.62) ** 2)
            hinge = -0.0042 * (gauss(z, KNEE_Z - 0.047, 0.006) + gauss(z, KNEE_Z + 0.050, 0.006))
            ridge = 0.005 * np.exp(-(a / 0.16) ** 2) * smooth01(KNEE_Z - 0.05, KNEE_Z - 0.07, z)
            return cap + hinge + ridge
        faces_u, faces_v = nu - 1, nv - 1

        def paint(c, faces_u=faces_u, faces_v=faces_v):
            # Colour by grid cell, so the edge of the cap follows a row of the mesh.
            out_ = []
            for k in range(len(c)):
                i, j = k % faces_u, k // faces_u
                u, v = (i + 0.5) / faces_u, (j + 0.5) / faces_v
                z = lo + v * (hi - lo)
                out_.append("trousers_accent" if abs(z - KNEE_Z) < 0.034 and abs(u - 0.5) < 0.22 else "armour")
            return out_
        guard = patch(surf, rays, nu, nv, 0.0095, 0.007, paint, wf, reach=0.13, relief=relief)
        out.append(guard)
        if detail == 0:
            out.append(edge_trim(guard, nu, nv, 0.0036, "rubber", wf, 4))
        if detail < 2:
            for side in (-1, 1):
                z = np.array([KNEE_Z])
                o, d = around(s, z, np.array([side * half(z)[0] * 0.93]))
                at = radial(surf, o[0], d[0], 0.014, reach=0.13)
                out.append(tube([at - d[0] * 0.006, at + d[0] * 0.002], 0.012, 12 if detail == 0 else 6, "rubber",
                                wf, up=(0, 0, 1)))
        for z0 in (KNEE_Z - 0.066, KNEE_Z + 0.075):
            def strap(u, v, s=s, z0=z0):
                return around(s, z0 + (v - 0.5) * 0.026, u * 2 * math.pi)
            out.append(patch(trousers.surface, strap, [48, 20, 8][detail], 2 if detail else 3, 0.004, 0.005,
                             "rubber", wf, closed_u=True, reach=0.13))
    return out
def boot_field(body):
    """Signed distance of the right boot and the footprint of its sole."""
    v = body.verts[body.verts[:, 0] > 0.02]
    shaft = []
    for z in (0.075, 0.13, 0.20, 0.28, 0.37, BOOT_TOP):
        cx, cy = leg_centre(max(z, 0.10))
        near = v[(np.abs(v[:, 2] - z) < 0.018) & (np.abs(v[:, 0] - cx) < 0.09) & (v[:, 1] < cy + 0.09)]
        hx = (near[:, 0].max() - near[:, 0].min()) * 0.5
        mx = (near[:, 0].max() + near[:, 0].min()) * 0.5
        front = max(near[:, 1].max() - cy, 0.045) + 0.013
        back = max(cy - near[:, 1].min(), 0.045) + 0.013
        half = max(hx + 0.012, 0.053)
        shaft.append((z, mx, cy, half, min(front, 0.082), min(back, 0.090)))
    feet = v[v[:, 2] < 0.125]
    heel, toe = feet[:, 1].min(), feet[:, 1].max()
    foot, outline = [], []
    for k, t in enumerate((0.0, 0.10, 0.30, 0.52, 0.74, 0.92, 1.0)):
        y = heel - 0.006 + t * (toe - heel + 0.012)
        near = feet[np.abs(feet[:, 1] - np.clip(y, heel + 0.012, toe - 0.012)) < 0.014]
        mx = (near[:, 0].max() + near[:, 0].min()) * 0.5
        half = (near[:, 0].max() - near[:, 0].min()) * 0.5 + 0.008
        top = min(near[:, 2].max() + 0.012, 0.155)
        if k in (0, 6):
            half, top = half * 0.72, top * (0.9 if k == 0 else 0.82)
        cz = (top + 0.03) * 0.5
        foot.append((y, mx, cz, half, top - cz, cz - 0.022))
        outline.append((y, mx, half))

    def field(p):
        m = mirrored(p)
        a = loft(m, 2, shaft, k=0.006, power=2.25)
        b = loft(m, 1, foot, k=0.018, power=2.5)
        return smax(smin(a, b, 0.022), 0.026 - m[:, 2], 0.004)
    return field, np.array(outline), np.array(shaft)


def boots(garment, field, outline, shaft, detail):
    wf = BODY.weight_fn("lower")
    surf = garment.surface
    v, f = garment.level([3000, 1000, 340][detail])
    p = Piece(v, f, "boots", wf, smooth_angle=60.0)
    p.uvs = box_uvs(v, f)
    out = [p]
    ys, xs_mid, halves = outline[:, 0], outline[:, 1], outline[:, 2]
    heel, toe = ys[0] - 0.006, ys[-1] + 0.008
    mid, length = (heel + toe) * 0.5, (toe - heel) * 0.5
    for s in (-1, 1):
        n = [72, 24, 10][detail]
        ang = np.linspace(0, 2 * math.pi, n, endpoint=False)
        y = mid + length * np.sign(np.cos(ang)) * np.abs(np.cos(ang)) ** 0.8
        cx = np.interp(y, ys, xs_mid)
        half = np.interp(y, ys, halves) + 0.004
        x = cx + half * np.sign(np.sin(ang)) * np.abs(np.sin(ang)) ** 0.6
        # A separate heel block, a raised arch and lugs round the edge.
        arch = 0.014 * smooth01(mid - 0.060, mid - 0.045, y) * smooth01(mid + 0.030, mid + 0.010, y)
        lug = np.where(np.arange(n) % 3 == 0, -0.0028, 0.0) if detail == 0 else np.zeros(n)
        heel_lift = 0.006 * smooth01(mid - 0.045, mid - 0.065, y)
        rings = []
        for z, grow, tread in ((0.0, -0.002, 1.0), (0.010, 0.002, 1.0), (0.030, -0.001, 0.0), (0.042, -0.008, 0.0)):
            g = grow + lug * tread
            zz = arch + z if z < 0.02 else z + heel_lift + arch * 0.3
            rings.append(np.stack([s * (cx + (x - cx) * (1 + g / 0.06)), mid + (y - mid) * (1 + g / 0.16),
                                   np.broadcast_to(zz, (n,))], axis=1))
        verts = np.concatenate(rings)
        faces = grid_faces(n, 4, closed_u=True)
        faces.append(list(range(n)))
        faces.append([3 * n + i for i in range(n)][::-1])
        fc = faces[0]
        nrm = np.cross(verts[fc[2]] - verts[fc[0]], verts[fc[3]] - verts[fc[1]])
        if np.dot(nrm, verts[fc].mean(axis=0) - np.array([s * np.interp(mid, ys, xs_mid), mid, verts[fc[0], 2]])) < 0:
            faces = [face[::-1] for face in faces]
        sole = Piece(verts, faces, "rubber", wf, smooth_angle=40.0)
        sole.uvs = box_uvs(verts, faces)
        out.append(sole)

        def centre(z, s=s):
            return s * np.interp(z, shaft[:, 0], shaft[:, 1]), np.interp(z, shaft[:, 0], shaft[:, 2])

        def round_boot(z0, height, offset, thick, mat, arc=None, crown=0.0, nu=None, nv=None, centre=centre):
            def rays(u, v):
                a = u * 2 * math.pi if arc is None else arc[0] + u * (arc[1] - arc[0])
                z = z0 + (v - 0.5) * height
                cx_, cy_ = centre(z)
                o = np.stack([cx_, cy_, z], axis=1)
                d = np.stack([np.sin(a), np.cos(a), np.zeros_like(u)], axis=1)
                return o, d
            return patch(surf, rays, nu or [34, 16, 9][detail], nv or (3 if detail < 2 else 2), offset, thick, mat,
                         wf, closed_u=arc is None, crown=crown, reach=0.102)

        # Top gaiter, straps with buckles, shin and calf plates.
        out.append(round_boot(BOOT_TOP - 0.010, 0.032, 0.006, 0.009, "rubber"))
        for z in (0.385, 0.300, 0.215):
            out.append(round_boot(z, 0.024, 0.0125, 0.005, "rubber"))
            if detail < 2:
                a = s * 1.35
                cx_, cy_ = centre(z)
                axes = frame_from((math.sin(a), math.cos(a), 0))
                at = radial(surf, (cx_, cy_, z), (math.sin(a), math.cos(a), 0), 0.015, reach=0.1)
                out.append(slab(at, (0.048, 0.009, 0.024), "boots", wf, axes))
                out.append(slab(at + axes[1] * 0.006, (0.024, 0.006, 0.014), "metal", wf, axes))
                out.append(slab(at + axes[1] * 0.005 - axes[0] * 0.028 * s, (0.011, 0.008, 0.018), "metal", wf, axes))
        out.append(round_boot(0.300, 0.260, 0.0085, 0.008, "armour", arc=(-0.72, 0.72), crown=0.009,
                              nu=[11, 7, 5][detail], nv=[17, 8, 4][detail]))
        if detail < 2:
            out.append(round_boot(0.21, 0.17, 0.006, 0.005, "boots", arc=(math.pi - 0.75, math.pi + 0.75),
                                  crown=0.004, nu=9, nv=8))
            # Toe cap and instep strap, wrapped round the foot.
            for y0, depth, off, mat in ((toe - 0.050, 0.060, 0.0055, "armour"), (mid + 0.010, 0.026, 0.008, "rubber")):
                def wrap(u, v, y0=y0, depth=depth, s=s):
                    a = (u - 0.5) * 3.8
                    y_ = y0 + (v - 0.5) * depth
                    o = np.stack([s * np.interp(y_, ys, xs_mid), y_, np.full_like(u, 0.055)], axis=1)
                    d = np.stack([np.sin(a), np.zeros_like(u), np.cos(a)], axis=1)
                    return o, d
                out.append(patch(surf, wrap, 17 if detail == 0 else 9, 4, off, 0.005, mat, wf, reach=0.09))
    return out


def gloves(garments, detail):
    wf = BODY.weight_fn("hands")
    out = []
    for g, s in zip(garments, (1, -1)):
        side = "Right" if s > 0 else "Left"
        p = garment_piece(g, [4300, 1100, 180][detail], None, wf, None, detail, mat="gloves")
        out.append(p)
        if detail == 2:
            continue
        surf = g.surface

        def strap(u, v, s=s):
            a = u * 2 * math.pi
            x = WRIST_X - 0.020 + (v - 0.5) * 0.024
            o = np.stack([s * x, np.full_like(u, ARM_Y - 0.008), np.full_like(u, HAND_Z)], axis=1)
            d = np.stack([np.zeros_like(u), np.cos(a), np.sin(a)], axis=1)
            return o, d
        out.append(patch(surf, strap, [28, 12][detail], 2 if detail else 3, 0.0035, 0.003, "rubber", wf,
                         closed_u=True, reach=0.09))
        top = radial(surf, (s * (WRIST_X - 0.020), ARM_Y - 0.008, HAND_Z), (0, 0, 1), 0.005, reach=0.09)
        out.append(slab(top, (0.020, 0.028, 0.006), "rubber", wf))
        # Knuckle guard over the back of the hand.
        index, little = HEADS[side + "IndexProximal"], HEADS[side + "LittleProximal"]

        def knuckle(u, v, s=s, index=index, little=little):
            y = little[1] - 0.004 + u * (index[1] - little[1] + 0.008)
            x = abs(index[0]) - 0.028 + v * 0.030 - 0.010 * ((u - 0.55) * 1.6) ** 2
            o = np.stack([s * x, y, np.full_like(u, HAND_Z - 0.01)], axis=1)
            d = np.stack([np.zeros_like(u), np.zeros_like(u), np.ones_like(u)], axis=1)
            return o, d
        out.append(patch(surf, knuckle, 15 if detail == 0 else 8, 5 if detail == 0 else 3, 0.0045, 0.0038,
                         "rubber", wf, crown=0.0025, reach=0.07))
        if detail == 0:
            for name in ("Index", "Middle", "Ring", "Little"):
                for seg, frac in (("Proximal", 0.60), ("Intermediate", 0.55)):
                    a, b = HEADS[side + name + seg], TAILS[side + name + seg]
                    centre = a + (b - a) * frac
                    top = radial(surf, centre - (0, 0, 0.004), (0, 0, 1), 0.0012, reach=0.03)
                    along = unit(b - a)
                    n = unit(np.cross(np.cross(along, (0, 0, 1)), along))
                    axes = np.array([unit(np.cross(n, along)), along, n])
                    out.append(slab(top, (0.011, 0.013, 0.0035), "rubber", wf, axes, bevel=0.3))
    return out
HC = np.zeros(3)  # helmet centre, set from where the eyes are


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


EYE_AZ, EYE_EL, EYE_HALF_AZ, EYE_HALF_EL = 0.0, 0.015, 1.12, 0.285


def eye_value(az, el):
    """Below 1 inside the eye port."""
    e = (el - EYE_EL - 0.035 * np.cos(az * 2.2)) / EYE_HALF_EL
    return (np.abs(az - EYE_AZ) / EYE_HALF_AZ) ** 4 + np.abs(e) ** 4


def bottom_edge(az):
    """Lowest elevation of the shell at each azimuth."""
    return np.interp(np.abs(az), [0.0, 0.7, 1.4, 2.1, 2.7, math.pi], [-0.66, -0.68, -0.78, -0.66, -0.50, -0.46])


def helmet_shell(detail):
    n_az, n_el = [(84, 42), (40, 22), (22, 12)][detail]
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

    for f in keep:
        out_faces.append(f)
        mats.append(1)
    for (x, y) in list(edges):
        if (y, x) not in edges:
            # Open edges get a rubber trim; the pole ring is closed separately.
            if x >= (n_el - 1) * n_az and y >= (n_el - 1) * n_az:
                continue
            out_faces.append([y, x, x + top_i, y + top_i])
            mats.append(0)
    for f in keep:
        out_faces.append([i + top_i for i in f[::-1]])
        mats.append(0)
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
        mats.append(1)

    # Graphics: a sweep from the chin bar up over the back, a crown stripe and a chin flash.
    used = sorted({i for f in out_faces for i in f})
    remap = {old: new for new, old in enumerate(used)}
    verts = verts[used]
    out_faces = [[remap[i] for i in f] for f in out_faces]
    if detail < 2:
        tris, tags = [], []
        for f, m in zip(out_faces, mats):
            for t in triangles([f]):
                tris.append(list(t))
                tags.append(m)
        out_faces, mats = tris, tags
        sweep_at = lambda p: (p - HC)[:, 2] + 0.42 * (p - HC)[:, 1] + 0.062
        for field in (sweep_at, lambda p: sweep_at(p) - 0.034, lambda p: np.abs(p[:, 0]) - 0.055,
                      lambda p: np.abs(p[:, 0]) - 0.026, lambda p: (p - HC)[:, 2] - 0.06,
                      lambda p: (p - HC)[:, 2] + 0.085):
            verts, out_faces, mats = iso_split(verts, out_faces, field, mats)
    c = centres_of(verts, out_faces) - HC
    side = np.abs(c[:, 0])
    sweep = c[:, 2] + 0.42 * c[:, 1] + 0.062
    accent = (side > 0.055) & (sweep > 0) & (sweep < 0.034)
    accent |= (side < 0.026) & (c[:, 2] > 0.06)
    accent |= (c[:, 2] < -0.085) & (c[:, 1] > 0.1)
    names = ["rubber" if m == 0 else ("helmet_accent" if a else "helmet") for m, a in zip(mats, accent)]
    p = Piece(verts, out_faces, names, w_bone("Head"), smooth_angle=50.0)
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
    out.append(helmet_strip(-0.62, 0.62, lambda a: -0.50 + 0.02 * a * a, 0.055, 0.008, 0.009, "rubber",
                            n // 2 + 1, rows=3 if detail < 2 else 2, crown=0.004))
    if detail < 2:
        # Mouth vent: thin slats lying on the dark chin panel.
        for k in range(5 if detail == 0 else 3):
            az = (k - (2 if detail == 0 else 1)) * (0.13 if detail == 0 else 0.24)
            at = helmet_cast(np.array([az]), np.array([-0.50]), 0.0118)[0]
            out.append(slab(at, (0.005, 0.003, 0.012), "rubber", head,
                            frame_from(helmet_dirs(np.array([az]), np.array([-0.50]))[0])))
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
def srgb_to_linear(c):
    return tuple(((x / 12.92) if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4) for x in c)


MATERIALS = {
    # name: (sRGB colour, roughness, metallic, weave)
    "helmet": ((0.90, 0.90, 0.88), 0.28, 0.0, None),
    "helmet_accent": ((0.80, 0.16, 0.08), 0.28, 0.0, None),
    "goggle_lens": ((0.46, 0.43, 0.40), 0.05, 0.55, None),
    "jersey": ((0.76, 0.14, 0.08), 0.82, 0.0, "knit"),
    "jersey_accent": ((0.88, 0.88, 0.85), 0.80, 0.0, "knit"),
    "armour": ((0.09, 0.09, 0.10), 0.66, 0.0, None),
    "trousers": ((0.14, 0.15, 0.17), 0.70, 0.0, "ripstop"),
    "trousers_accent": ((0.72, 0.13, 0.08), 0.68, 0.0, "ripstop"),
    "gloves": ((0.12, 0.12, 0.13), 0.68, 0.0, "twill"),
    "boots": ((0.16, 0.16, 0.18), 0.45, 0.0, None),
    "rubber": ((0.045, 0.045, 0.05), 0.72, 0.0, None),
    "metal": ((0.62, 0.63, 0.65), 0.36, 0.9, None),
    "number_panel": ((0.95, 0.95, 0.95), 0.75, 0.0, None),
}


def packed_image(name, rgb):
    size = rgb.shape[0]
    rgba = np.ones((size, size, 4), np.float32)
    rgba[..., :3] = rgb
    img = bpy.data.images.new(name, size, size, alpha=True)
    img.colorspace_settings.name = "Non-Color"
    img.pixels.foreach_set(rgba.ravel())
    img.pack()
    return img


def value_noise2(x, y, cells, seed):
    g = np.random.default_rng(seed).random((cells, cells))
    fx, fy = x * cells, y * cells
    ix, iy = np.floor(fx).astype(int), np.floor(fy).astype(int)
    tx, ty = fx - ix, fy - iy
    tx, ty = tx * tx * (3 - 2 * tx), ty * ty * (3 - 2 * ty)
    def at(a, b):
        return g[a % cells, b % cells]
    return ((at(ix, iy) * (1 - tx) + at(ix + 1, iy) * tx) * (1 - ty)
            + (at(ix, iy + 1) * (1 - tx) + at(ix + 1, iy + 1) * tx) * ty)


def weave_normal(kind, size=256):
    y, x = np.mgrid[0:size, 0:size] / size
    if kind == "knit":
        # Interlocking V stitches in wales.
        wales, courses = 56, 72
        col = (x * wales) % 1.0
        h = np.sin(2 * math.pi * (y * courses + np.abs(col - 0.5) * 1.3)) * 0.6 + 0.7 * np.sin(math.pi * col)
        strength = 0.55
    elif kind == "ripstop":
        # Fine plain weave with the heavier reinforcing grid of riding nylon.
        n = 64
        h = 0.45 * np.sin(2 * math.pi * x * n) * np.sin(2 * math.pi * y * n)
        h = h + 0.5 * value_noise2(x, y, 48, 9)
        strength = 0.22
    else:
        h = value_noise2(x, y, 64, 3) + 0.6 * value_noise2(x, y, 128, 5)
        strength = 0.30
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5 * size / 64 / 6.0
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5 * size / 64 / 6.0
    nrm = unit(np.stack([-dx * strength * 3, -dy * strength * 3, np.ones_like(h)], axis=-1))
    return packed_image("weave_" + kind, nrm * 0.5 + 0.5)


def make_materials():
    weaves = {k: weave_normal(k) for k in ("knit", "ripstop", "twill")}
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
        if name == "goggle_lens":
            bsdf.inputs["Alpha"].default_value = 0.45
            m.blend_method = "BLEND"
        if name == "number_panel":
            # Invisible until RiderLook paints a number on it.
            bsdf.inputs["Alpha"].default_value = 0.0
            m.blend_method = "BLEND"
        mats[name] = m
    return mats
def occluder():
    return BODY_OCCLUDER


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
    bvh = BODY_OCCLUDER.bvh
    for step, weight in ((0.02, 0.45), (0.05, 0.35), (0.11, 0.2)):
        d = np.array([bvh.find_nearest(Vector(p))[3] for p in v + n * step])
        occ += weight * np.clip((step * 0.8 - d) / (step * 0.8), 0, 1)
    return 1.0 - 0.50 * np.clip(occ, 0, 1)


def dirt_mask(v, names):
    """Where mud and wear collect: boots, knees, seat, elbows and the chin."""
    x, y, z = np.abs(v[:, 0]), v[:, 1], v[:, 2]
    m = smooth01(0.34, 0.02, z) * 0.75
    m += gauss(z, KNEE_Z, 0.10) * smooth01(-0.02, 0.05, y) * 0.85
    m += gauss(z, 0.91, 0.085) * smooth01(-0.03, -0.10, y) * 0.8
    m += gauss(x, ELBOW_X + 0.015, 0.075) * smooth01(0.01, -0.04, y) * (z > 1.3) * 0.75
    m += gauss(z, 0.74, 0.20) * smooth01(0.02, 0.08, y) * 0.3
    m += gauss(z, 1.60, 0.035) * smooth01(0.10, 0.17, y) * 0.35
    m += smooth01(0.11, 0.16, y) * smooth01(0.12, 0.05, z) * 0.9   # scuffed toes
    m *= np.clip(0.25 + 1.5 * (0.5 + 0.5 * vnoise(v, 26.0)) + 0.5 * vnoise(v, 90.0) - 0.25, 0, 1.4)
    m[np.isin(names, ["skin", "eyes", "goggle_lens", "number_panel"])] = 0
    return np.clip(m, 0, 1)


def read_weights(ob):
    w = np.zeros((len(ob.data.vertices), len(BONES)))
    index = [BI[g.name] for g in ob.vertex_groups]
    for i, v in enumerate(ob.data.vertices):
        for g in v.groups:
            w[i, index[g.group]] = g.weight
    return w


def write_weights(ob, weights):
    """At most four bones per vertex, normalised."""
    ob.vertex_groups.clear()
    top = np.argsort(-weights, axis=1)[:, :4]
    vals = np.take_along_axis(weights, top, axis=1)
    vals[vals < 0.012] = 0
    vals = vals / vals.sum(axis=1, keepdims=True)
    groups = [ob.vertex_groups.new(name=bone) for bone in BONES]
    for k in range(4):
        for i in np.nonzero(vals[:, k] > 0)[0]:
            groups[top[i, k]].add([int(i)], float(vals[i, k]), "ADD")
    out = np.zeros_like(weights)
    np.put_along_axis(out, top, vals, axis=1)
    return out


# Reference bends for the corrective shapes, in radians. rider_correctives.gd uses the same.
ELBOW_REF = math.radians(110)


KNEE_REF = math.radians(110)


HIP_REF = math.radians(90)


SHOULDER_DIR = (0.35, 0.65, -0.68)
def corrective_poses():
    poses = {}
    for short, side, s in (("L", "Left", -1.0), ("R", "Right", 1.0)):
        down = Vector((s * SHOULDER_DIR[0], SHOULDER_DIR[1], SHOULDER_DIR[2])).normalized()
        poses["flex_elbow_" + short] = (side + "LowerArm", Matrix.Rotation(s * ELBOW_REF, 3, "Z"))
        poses["flex_knee_" + short] = (side + "LowerLeg", Matrix.Rotation(-KNEE_REF, 3, "X"))
        poses["flex_hip_" + short] = (side + "UpperLeg", Matrix.Rotation(HIP_REF, 3, "X"))
        poses["flex_shoulder_" + short] = (side + "UpperArm", Vector((s, 0, 0)).rotation_difference(down).to_matrix())
    return poses


def volume_delta(v, weights, bone, rotation):
    """Rest-space offsets that make linear skinning match dual quaternion skinning at this bend."""
    moved = {}
    quats = np.zeros((len(BONES), 4))
    duals = np.zeros((len(BONES), 4))
    mats = np.zeros((len(BONES), 4, 4))
    for name, head, _tail, parent in bone_table():
        m = moved.get(parent, Matrix.Identity(4))
        if name == bone:
            pivot = Matrix.Translation(Vector(head))
            m = m @ pivot @ rotation.to_4x4() @ pivot.inverted()
        moved[name] = m
        i = BI[name]
        mats[i] = np.array(m)
        q = m.to_quaternion()
        t = m.to_translation()
        d = Quaternion((0, t.x, t.y, t.z)) @ q
        quats[i] = q[:]
        duals[i] = np.array(d[:]) * 0.5
    lead = quats[np.argmax(weights, axis=1)]
    sign = np.where(lead @ quats.T < 0, -1.0, 1.0) * weights
    q = sign @ quats
    d = sign @ duals
    length = np.linalg.norm(q, axis=1)[:, None]
    q, d = q / length, d / length
    w, r = q[:, :1], q[:, 1:]
    dw, dr = d[:, :1], d[:, 1:]
    target = v + 2 * np.cross(r, np.cross(r, v) + w * v) + 2 * (w * dr - dw * r + np.cross(r, dr))
    blend = np.einsum("ij,jkl->ikl", weights, mats)
    linear = np.einsum("ikl,il->ik", blend[:, :3, :3], v) + blend[:, :3, 3]
    delta = np.linalg.solve(blend[:, :3, :3], (target - linear)[:, :, None])[:, :, 0]
    size = np.linalg.norm(delta, axis=1)
    return delta * np.minimum(1.0, 0.10 / np.maximum(size, 1e-9))[:, None]


def breathe_delta(v, weights):
    arms = sum(weights[:, BI[s + b]] for s in ("Left", "Right") for b in ("UpperArm", "LowerArm", "Hand"))
    out = np.stack([v[:, 0], v[:, 1] - axis_y(v[:, 2]), np.zeros(len(v))], axis=1)
    amount = gauss(v[:, 2], 1.33, 0.085) * smooth01(0.24, 0.15, np.abs(v[:, 0])) * np.clip(1 - 2 * arms, 0, 1)
    front = 0.7 + 0.3 * smooth01(-0.05, 0.05, v[:, 1])
    delta = unit(out) * (0.008 * amount * front)[:, None]
    delta[:, 2] = 0.003 * amount
    return delta


def assemble(name, pieces, mats, arm_ob, target, shapes, carrier=None):
    order = [m for m in MATERIALS if any(m in p.mats for p in pieces)]
    verts, faces, face_mat, uvs, shade, weights, vert_mat, bead = [], [], [], [], [], [], [], []
    sharp_angle = []
    offset = 0
    for p in pieces:
        verts.append(p.verts)
        faces += [[i + offset for i in f] for f in p.faces]
        face_mat += [order.index(m) for m in p.mats]
        uvs += p.uvs
        s = p.shade if p.shade.ndim == 2 else np.repeat(p.shade[:, None], 3, axis=1)
        s = s * (bake_ao(p)[:, None] if p.use_ao else 1.0)
        shade.append(np.clip(s, 0.0, 1.0))
        bead += p.bead if p.bead is not None else [np.zeros(len(f)) for f in p.faces]
        weights.append(p.weights)
        sharp_angle += [p.smooth_angle] * len(p.faces)
        owner = np.empty(len(p.verts), dtype="<U16")
        for f, m in zip(p.faces, p.mats):
            owner[f] = m
        vert_mat.append(owner)
        offset += len(p.verts)
    verts = np.concatenate(verts)
    shade = np.concatenate(shade)
    weights = np.concatenate(weights)
    dirt = dirt_mask(verts, np.concatenate(vert_mat))

    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], faces)
    assert len(me.polygons) == len(faces)
    for m in order:
        me.materials.append(mats[m])
    me.polygons.foreach_set("material_index", np.array(face_mat, np.int32))
    me.polygons.foreach_set("use_smooth", np.ones(len(faces), bool))
    flat = np.concatenate([np.asarray(u) for u in uvs]).astype(np.float32)
    me.uv_layers.new(name="UVMap").data.foreach_set("uv", flat.ravel())
    loop_vert = np.array([i for f in faces for i in f])
    second = np.zeros((len(loop_vert), 2), np.float32)
    second[:, 0] = dirt[loop_vert]
    # Godot reads V downwards, the exporter flips it, so write it flipped.
    second[:, 1] = 1.0 - np.concatenate(bead)
    me.uv_layers.new(name="Dirt").data.foreach_set("uv", second.ravel())
    col = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    rgba = np.ones((len(verts), 4), np.float32)
    rgba[:, :3] = shade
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
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()

    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    write_weights(ob, weights)
    if len(me.polygons) > target:
        mod = ob.modifiers.new("budget", "DECIMATE")
        mod.ratio = target / len(me.polygons)
        mod.use_collapse_triangulate = True
        dg = bpy.context.evaluated_depsgraph_get()
        cut_down = bpy.data.meshes.new_from_object(ob.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
        ob.modifiers.clear()
        ob.data = cut_down
        bpy.data.meshes.remove(me)
        me = cut_down
        me.name = name
    weights = write_weights(ob, read_weights(ob))

    if shapes:
        v = np.empty(len(me.vertices) * 3, np.float32)
        me.vertices.foreach_get("co", v)
        v = v.reshape(-1, 3).astype(float)
        ob.shape_key_add(name="Basis", from_mix=False)
        deltas = {key: volume_delta(v, weights, *pose) for key, pose in corrective_poses().items()}
        deltas["breathe"] = breathe_delta(v, weights)
        for key, delta in deltas.items():
            shape = ob.shape_key_add(name=key, from_mix=False)
            shape.data.foreach_set("co", (v + delta).astype(np.float32).ravel())

    if carrier is None:
        ob.parent = arm_ob
        mod = ob.modifiers.new("skin", "ARMATURE")
        mod.object = arm_ob
    else:
        # Rigid: no skin, placed about the carrier's origin.
        ob.vertex_groups.clear()
        me.transform(Matrix.Translation(-carrier.matrix_world.translation))
        ob.parent = carrier
        bpy.context.view_layer.update()
        ob.matrix_world = Matrix.Translation(carrier.matrix_world.translation)
    print("%s: %d triangles, %d vertices" % (name, len(me.polygons), len(me.vertices)))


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
    global BODY, BASE_EYES, BODY_OCCLUDER, TORSO_AXIS
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mats = make_materials()
    arm_ob = make_armature()

    BODY = Body()
    BASE_EYES = BODY.eyes
    eye = (BODY.eyes[0] + BODY.eyes[1]) * 0.5
    HC[:] = (0.0, eye[1] - 0.092, eye[2] - 0.003)
    head = BODY.verts[(BODY.verts[:, 2] > eye[2] - 0.11) & (np.abs(BODY.verts[:, 0]) < 0.12)]
    print("helmet centre", HC.round(3), "head in helmet", (head.min(axis=0) - HC).round(3),
          (head.max(axis=0) - HC).round(3))

    print("dressing")
    jersey, trousers, glove_cloth = make_garments(BODY)
    TORSO_AXIS = torso_axis(jersey)
    field, outline, shaft = boot_field(BODY)
    boot = SdfGarment(field, (-0.24, -0.16, 0.01), (0.24, 0.25, BOOT_TOP + 0.02), 0.005, boot_folds)
    helmet_proxy = helmet_shell(1)
    occ_v = [jersey.verts, trousers.verts, boot.surface.v, helmet_proxy.verts, BODY.verts]
    occ_f = [jersey.faces, trousers.faces, boot.surface.tri, helmet_proxy.faces, BODY.faces]
    offset, faces = 0, []
    for v, f in zip(occ_v, occ_f):
        faces += [[int(i) + offset for i in face] for face in f]
        offset += len(v)
    BODY_OCCLUDER = Surface(np.concatenate(occ_v), faces)

    carried = {name: attachment(name, HC, arm_ob) for name in ("Helmet", "Goggles")}
    build_head(Head(), mats, arm_ob)

    for detail in range(3):
        print("level", detail)
        pieces = boots(boot, field, outline, shaft, detail) + gloves(glove_cloth, detail)
        helmet = [helmet_shell(detail)] + helmet_details(detail) + helmet_liner(detail)
        eyewear = goggles(detail)
        for p in helmet:
            p.group = "Helmet"
        for p in eyewear:
            p.group = "Goggles"
        pieces += helmet + eyewear
        pieces += chest_plate(jersey, detail, False) + chest_plate(jersey, detail, True)
        pieces += shoulder_caps(jersey, detail) + armour_straps(jersey, detail)
        pieces += collar(jersey, trousers, glove_cloth, detail)
        pieces += elbow_guards(jersey, detail) + knee_guards(trousers, detail)
        if detail < 2:
            pieces += seams(jersey, trousers, detail)
        pieces.append(number_panel(jersey))
        if detail == 2:
            pieces = [p for p in pieces if not (set(p.mats) == {"rubber"} and np.ptp(p.verts[:, 2]) < 0.09
                                                and p.verts[:, 2].min() > 0.15 and p.verts[:, 2].max() < 1.5)]
        cloth = share_budget(pieces, jersey, trousers, detail)
        pieces += cloth
        total = max(triangle_count(pieces), 1)
        limit = int(TARGETS[detail] * 0.99)
        for group in ("Rider", "Helmet", "Goggles"):
            mine = [p for p in pieces if p.group == group]
            share = min(limit * triangle_count(mine) // total, triangle_count(mine))
            if group == "Rider":
                assemble("Rider_LOD%d" % detail, mine, mats, arm_ob, share, detail < 2)
            else:
                assemble("%s_LOD%d" % (group, detail), mine, mats, arm_ob, share, False, carried[group])

    if FIT:
        own_proportions(arm_ob, carried)
    bpy.ops.export_scene.gltf(
        filepath=OUT, export_format="GLB", export_yup=True, export_apply=False,
        export_skins=True, export_animations=False, export_morph=True, export_morph_normal=True,
        export_try_sparse_sk=True, export_vertex_color="ACTIVE", export_all_vertex_colors=False,
        export_tangents=True, export_texcoords=True, export_image_format="AUTO", export_def_bones=False)
    print("wrote", OUT, os.path.getsize(OUT))


def own_proportions(arm_ob, carried):
    """Takes the dressed rider from the shape the gear is modelled for back to their own."""
    def move(data):
        co = np.empty(len(data) * 3, np.float32)
        data.foreach_get("co", co)
        data.foreach_set("co", (FIT.to_body(co.reshape(-1, 3)) * SIZE).astype(np.float32).ravel())
    done = set()
    for ob in bpy.data.objects:
        if ob.type != "MESH" or ob.data.name in done or not ob.users_scene:
            continue
        done.add(ob.data.name)
        if ob.parent in carried.values():
            ob.data.transform(Matrix.Scale(SIZE, 4))
            continue
        if ob.data.shape_keys:
            for key in ob.data.shape_keys.key_blocks:
                move(key.data)
        move(ob.data.vertices)
        ob.data.update()
    origins = {ob: FIT.to_body([ob.matrix_world.translation])[0] * SIZE for ob in carried.values()}
    bpy.context.view_layer.objects.active = arm_ob
    bpy.ops.object.mode_set(mode="EDIT")
    for bone in arm_ob.data.edit_bones:
        ends = FIT.to_body([bone.head, bone.tail]) * SIZE
        bone.head, bone.tail = ends[0], ends[1]
        bone.align_roll(Vector((0, 1, 0)) if abs(bone.vector.normalized().y) < 0.9 else Vector((0, 0, 1)))
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.context.view_layer.update()
    for ob, origin in origins.items():
        ob.matrix_world = Matrix.Translation(Vector(origin))
    bpy.context.view_layer.update()


def axis_y(z):
    """Front-to-back middle of the dressed torso at a height."""
    return np.interp(z, TORSO_AXIS[0], TORSO_AXIS[1])


def torso_axis(jersey):
    v = jersey.verts
    zs = np.arange(1.0, 1.50, 0.02)
    ys = []
    for z in zs:
        band = v[(np.abs(v[:, 2] - z) < 0.015) & (np.abs(v[:, 0]) < 0.06)]
        ys.append((band[:, 1].min() + band[:, 1].max()) * 0.5 if len(band) else 0.0)
    return zs, np.array(ys)


def spine_rays(x, ang, z, face=1.0):
    o = np.stack([x, axis_y(z), z], axis=1)
    d = np.stack([np.sin(ang), face * np.cos(ang), np.zeros_like(z)], axis=1)
    return o, d


class SdfGarment:
    """A boot: a surface made from a distance field."""

    def __init__(self, sdf, lo, hi, voxel, folds):
        v, f = surface_nets(sdf, lo, hi, voxel)
        edges = np.concatenate([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 3]], f[:, [3, 0]]])
        deg = np.bincount(edges[:, 0], minlength=len(v)) + np.bincount(edges[:, 1], minlength=len(v))
        for _ in range(3):
            acc = np.zeros_like(v)
            np.add.at(acc, edges[:, 0], v[edges[:, 1]])
            np.add.at(acc, edges[:, 1], v[edges[:, 0]])
            v = v + 0.6 * (acc / deg[:, None] - v)
        normals = vertex_normals(v, f)
        v = v + normals * folds(v)[:, None]
        self.verts, self.faces, self.folds = v, f, folds
        self.surface = Surface(v, f)

    def level(self, target):
        return decimate(self.verts, self.faces, target)


def triangle_count(pieces):
    return sum(len(f) - 2 for p in pieces for f in p.faces)


def reduce_piece(p, ratio, mixed=False):
    """Cuts down a hard part. Parts of one colour always; two-colour ones only for distant levels."""
    if (len(set(p.mats)) != 1 and not mixed) or triangle_count([p]) < 24 or p.mats[0] in ("number_panel", "eyes"):
        return
    v, f = decimate(p.verts, p.faces, max(12, int(triangle_count([p]) * ratio)))
    if len(f) == 0:
        return
    old = p.verts
    near = np.array([np.argmin(((old - q) ** 2).sum(axis=1)) for q in v])
    if len(set(p.mats)) == 1:
        p.mats = [p.mats[0]] * len(f)
    else:
        centres = centres_of(old, p.faces)
        p.mats = [p.mats[int(np.argmin(((centres - c) ** 2).sum(axis=1)))] for c in centres_of(v, f)]
    p.verts, p.faces = v, f
    p.weights, p.shade = p.weights[near], p.shade[near]
    p.uvs = box_uvs(v, f)


def share_budget(pieces, jersey, trousers, detail):
    """Gives the cloth what the hard gear leaves, trimming the gear first if it takes too much."""
    total = int(TARGETS[detail] * 0.982)
    least = [17000, 4300, 950][detail]
    for attempt in range(4):
        hard = triangle_count(pieces)
        if hard <= total - least:
            break
        mixed = detail > 0
        chosen = [p for p in pieces if mixed or len(set(p.mats)) == 1]
        amount = triangle_count(chosen)
        ratio = max(0.2, (total - least - (hard - amount)) / amount)
        for p in chosen:
            reduce_piece(p, ratio, mixed)
    spare = total - triangle_count(pieces)
    print("  hard gear", triangle_count(pieces), "cloth budget", spare)
    ask = 0.92
    while True:
        cloth = [
            garment_piece(jersey, int(spare * ask * 0.62), panel_jersey, BODY.weight_fn("upper"), upper_axis, detail),
            garment_piece(trousers, int(spare * ask * 0.38), panel_trousers, BODY.weight_fn("lower"), lower_axis,
                          detail)]
        if triangle_count(cloth) <= spare or ask < 0.45:
            return cloth
        ask -= 0.07


BEAD_FROM, BEAD_TO = 0.335, 0.405
JERSEY_CREASES = [
    # Inside of the elbow.
    ((0.445, 0.055, 1.430), (1, 0, 0.3), 0.009, 0.045, 0.008),
    ((0.478, 0.055, 1.415), (1, 0, -0.2), 0.010, 0.050, 0.009),
    ((0.505, 0.040, 1.440), (1, 0.2, 0.5), 0.009, 0.040, 0.007),
    ((0.462, -0.01, 1.375), (1, 0, 0.4), 0.010, 0.045, 0.007),
    # Pulled from the shoulder toward the elbow.
    ((0.285, 0.040, 1.445), (0.75, 0, 0.65), 0.012, 0.080, 0.008),
    ((0.335, -0.01, 1.485), (0.65, 0.3, 0.7), 0.012, 0.075, 0.007),
    ((0.370, 0.045, 1.400), (0.6, 0, -0.8), 0.013, 0.085, 0.009),
    ((0.300, -0.07, 1.420), (0.8, 0, 0.6), 0.012, 0.075, 0.007),
    ((0.400, -0.05, 1.450), (0.7, 0.2, 0.7), 0.011, 0.060, 0.006),
    # Slack gathered above the cuff.
    ((0.640, 0.010, 1.440), (1, 0, 0.25), 0.008, 0.050, 0.006),
    ((0.668, 0.000, 1.430), (1, 0.2, -0.2), 0.007, 0.050, 0.006),
    # Out of the armpit.
    ((0.175, 0.075, 1.320), (0.55, 0, -0.85), 0.013, 0.085, 0.011),
    ((0.145, 0.095, 1.270), (0.65, 0, -0.75), 0.013, 0.085, 0.009),
    ((0.170, -0.090, 1.330), (0.55, 0, -0.85), 0.013, 0.085, 0.009),
    ((0.120, -0.110, 1.270), (0.45, 0, -0.90), 0.014, 0.090, 0.008),
    # Gathered at the waist.
    ((0.070, 0.110, 1.175), (0.15, 0, 1), 0.012, 0.085, 0.010),
    ((0.135, 0.050, 1.075), (-0.3, 0, 1), 0.012, 0.080, 0.011),
    ((0.150, -0.02, 1.180), (0.35, 0, 1), 0.012, 0.075, 0.010),
    ((0.065, 0.100, 1.060), (0.3, 0, 1), 0.011, 0.070, 0.008),
    ((0.085, -0.115, 1.065), (0.2, 0, 1), 0.012, 0.085, 0.011),
    ((0.050, -0.105, 1.180), (-0.25, 0, 1), 0.012, 0.075, 0.009),
    ((0.120, -0.090, 1.015), (0.45, 0, 1), 0.012, 0.070, 0.009),
]

TROUSER_CREASES = [
    # Gathered behind the knee.
    ((0.125, -0.055, 0.505), (0.15, 0, 1), 0.009, 0.060, 0.009),
    ((0.120, -0.055, 0.540), (-0.2, 0, 1), 0.010, 0.062, 0.010),
    ((0.128, -0.055, 0.578), (0.3, 0, 1), 0.009, 0.055, 0.008),
    # Hip creases running from the crotch out to the side.
    ((0.085, 0.085, 0.905), (-0.55, 0, 0.85), 0.011, 0.085, 0.009),
    ((0.060, 0.085, 0.865), (-0.40, 0, 0.90), 0.010, 0.065, 0.008),
    ((0.135, 0.060, 0.935), (-0.70, 0, 0.70), 0.011, 0.070, 0.007),
    # Under the seat.
    ((0.090, -0.130, 0.875), (0.25, 0, 1), 0.012, 0.080, 0.009),
    ((0.110, -0.115, 0.835), (-0.3, 0, 1), 0.011, 0.060, 0.007),
    # Twist down the thigh.
    ((0.110, 0.080, 0.765), (0.5, 0, 0.87), 0.014, 0.075, 0.007),
    ((0.160, 0.020, 0.820), (-0.2, 0.5, 0.85), 0.014, 0.070, 0.007),
    # Bunched over the top of the boot.
    ((0.120, 0.060, 0.475), (0.2, 0, 1), 0.008, 0.055, 0.008),
    ((0.160, -0.01, 0.490), (-0.3, 0, 1), 0.008, 0.055, 0.007),
    ((0.090, -0.03, 0.468), (0.25, 0, 1), 0.008, 0.055, 0.007),
]


def iso_split(v, faces, field, tags=None):
    """Splits triangles exactly where field(points) crosses zero, so a design line stays a line."""
    v = [np.asarray(p, float) for p in v]
    value = field(np.array(v))
    value = np.where(np.abs(value) < 2e-4, 0.0, value)
    made = {}
    out, out_tags = [], []

    def crossing(a, b):
        key = (min(a, b), max(a, b))
        if key not in made:
            t = value[a] / (value[a] - value[b])
            made[key] = len(v)
            v.append(v[a] + (v[b] - v[a]) * t)
        return made[key]
    for k, f in enumerate(faces):
        signs = [np.sign(value[i]) for i in f]
        if max(signs) <= 0 or min(signs) >= 0:
            pieces = [list(f)]
        else:
            low, high = [], []
            for i in range(3):
                a, b = f[i], f[(i + 1) % 3]
                if value[a] <= 0:
                    low.append(a)
                if value[a] >= 0:
                    high.append(a)
                if value[a] * value[b] < 0:
                    m = crossing(a, b)
                    low.append(m)
                    high.append(m)
            pieces = []
            for poly in (low, high):
                pieces += [[poly[0], poly[j], poly[j + 1]] for j in range(1, len(poly) - 1)]
        out += pieces
        out_tags += [0 if tags is None else tags[k]] * len(pieces)
    return (np.array(v), out) if tags is None else (np.array(v), out, out_tags)


def split_along(v, f, fields):
    f = [list(map(int, x)) for x in triangles(f)]
    for field in fields:
        v, f = iso_split(v, f, field)
    return v, f


def bead_band(v, faces):
    """Second-channel value per face corner: 1 to 2 across the beadwork band on each sleeve, else 0."""
    out = []
    for face in faces:
        c = v[face].mean(axis=0)
        inside = BEAD_FROM < abs(c[0]) < BEAD_TO and c[2] > 1.3
        t = 1.0 + np.clip((np.abs(v[face, 0]) - BEAD_FROM) / (BEAD_TO - BEAD_FROM), 0.0, 1.0)
        out.append(t if inside else np.zeros(len(face)))
    return out


def crease(p, centre, across, width, length, height):
    """One soft ridge of gathered cloth: a short line with a shallow valley beside it."""
    n = np.asarray(across, float)
    n = n / np.linalg.norm(n)
    rel = p - np.asarray(centre, float)
    s = rel @ n
    t = np.linalg.norm(rel - s[:, None] * n, axis=1)
    ridge = np.exp(-(s / width) ** 2) - 0.45 * np.exp(-((s - 1.7 * width) / width) ** 2)
    return height * ridge * np.exp(-(t / length) ** 4)


def creases(p, table, seed):
    """Lays the table on both sides of the body, never quite the same way twice."""
    rng = np.random.default_rng(seed)
    d = np.zeros(len(p))
    for s in (-1.0, 1.0):
        for centre, across, width, length, height in table:
            jitter = rng.uniform(-0.011, 0.011, 3)
            tilt = rng.uniform(-0.18, 0.18, 3)
            c = np.array([s * centre[0], centre[1], centre[2]]) + jitter
            n = np.array([s * across[0], across[1], across[2]]) + tilt
            d += crease(p, c, n, width, length, height * rng.uniform(0.7, 1.25))
    return d


def boot_folds(p):
    """Creases across the front of the ankle."""
    front = smooth01(-0.02, 0.04, p[:, 1])
    d = 0.0
    for z, height in ((0.128, 0.0045), (0.152, 0.0055), (0.178, 0.004)):
        d = d + height * (gauss(p[:, 2], z + 0.006 * vnoise(p, 30.0), 0.006)
                          - 0.7 * gauss(p[:, 2], z - 0.010, 0.005))
    return d * front


def tucked(v):
    """1 where the jersey is tucked into the trousers: the right front."""
    angle = np.arctan2(v[:, 0], v[:, 1])
    return smooth01(-0.65, -0.25, angle) * smooth01(1.20, 0.80, angle)


def edge_trim(piece, nu, nv, radius, mat, weight_fn, sides=5):
    """Foam edging round the outline of a plate."""
    top = piece.verts[:nu * nv]
    ring = np.concatenate([top[0:nu], top[nu - 1::nu][1:-1], top[(nv - 1) * nu:][::-1], top[0::nu][::-1][1:-1]])
    centre = ring.mean(axis=0)
    up = np.linalg.svd(ring - centre)[2][2]
    return tube(ring, radius, sides, mat, weight_fn, closed=True, up=up)


HEAD_CUT = 1.47
SKIN_TONE = (0.30, 0.205, 0.155)  # the default: deep brown


class Head:
    """The head as the base mesh made it: full, with every expression."""

    def __init__(self):
        v = BASE["verts"].astype(float)
        part = BASE["part"]
        faces = [[int(i) for i in f if i >= 0] for f in BASE["faces"]]
        uvs = BASE["uvs"]
        self.base_verts = v
        wanted = {0: lambda i: v[i, 2] > HEAD_CUT and abs(v[i, 0]) < 0.14}
        self.parts = {}
        for number in (0, 3, 4, 5, 6):
            test = wanted.get(number, lambda i: True)
            chosen = [k for k, f in enumerate(faces) if all(part[i] == number and test(i) for i in f)]
            self.parts[number] = ([faces[k] for k in chosen], [uvs[k][:len(faces[k])] for k in chosen])
        self.eyes = []
        for number in (1, 2):
            e = v[part == number]
            centre = (e.max(axis=0) + e.min(axis=0)) * 0.5
            self.eyes.append((centre, float((e[:, 0].max() - e[:, 0].min()) * 0.5)))
        self.eyes.sort(key=lambda item: item[0][0])
        self.shapes = {k[5:]: BASE[k].astype(float) for k in BASE if k.startswith("face_")}


def occlusion(verts, faces, rays=64, reach=0.035):
    """How enclosed each vertex is: darkens nostrils, ears, lids and the inside of the mouth."""
    normals = vertex_normals(verts, faces)
    bvh = Surface(verts, faces).bvh
    rng = np.random.default_rng(4)
    dirs = unit(rng.normal(size=(rays * 2, 3)))
    out = np.ones(len(verts))
    for i, (p, n) in enumerate(zip(verts, normals)):
        upward = dirs[dirs @ n > 0.15][:rays]
        start = Vector(p + n * 0.0006)
        hits = sum(bvh.ray_cast(start, Vector(d), reach)[0] is not None for d in upward)
        out[i] = 1.0 - 0.6 * (hits / max(len(upward), 1)) ** 1.6
    # Even out the sampling, or each vertex shows as a patch.
    tri = np.array(triangles(faces))
    edges = np.concatenate([tri[:, [0, 1]], tri[:, [1, 2]], tri[:, [2, 0]]])
    degree = np.maximum(np.bincount(edges[:, 0], minlength=len(verts)), 1)
    for _ in range(3):
        acc = np.bincount(edges[:, 0], weights=out[edges[:, 1]], minlength=len(verts))
        out = 0.5 * out + 0.5 * np.where(np.bincount(edges[:, 0], minlength=len(verts)) > 0, acc / degree, out)
    return out


def raster(size, tris_uv, tris_value):
    """Spreads per-corner values over a texture: (image, covered)."""
    image = np.zeros((size, size, tris_value.shape[2]))
    covered = np.zeros((size, size), bool)
    for uv, value in zip(tris_uv * (size - 1), tris_value):
        lo = np.maximum(np.floor(uv.min(axis=0)).astype(int) - 1, 0)
        hi = np.minimum(np.ceil(uv.max(axis=0)).astype(int) + 1, size - 1)
        xs, ys = np.meshgrid(np.arange(lo[0], hi[0] + 1), np.arange(lo[1], hi[1] + 1))
        a, b, c = uv
        den = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
        if abs(den) < 1e-9:
            continue
        w0 = ((b[1] - c[1]) * (xs - c[0]) + (c[0] - b[0]) * (ys - c[1])) / den
        w1 = ((c[1] - a[1]) * (xs - c[0]) + (a[0] - c[0]) * (ys - c[1])) / den
        w2 = 1 - w0 - w1
        inside = (w0 >= -0.02) & (w1 >= -0.02) & (w2 >= -0.02)
        pixel = w0[..., None] * value[0] + w1[..., None] * value[1] + w2[..., None] * value[2]
        image[ys[inside], xs[inside]] = pixel[inside]
        covered[ys[inside], xs[inside]] = True
    return image, covered


def bleed(image, covered, rounds=8):
    """Grows the painted islands outward so their edges never show."""
    for _ in range(rounds):
        for axis, step in ((0, 1), (0, -1), (1, 1), (1, -1)):
            near = np.roll(covered, step, axis) & ~covered
            image[near] = np.roll(image, step, axis)[near]
            covered = covered | near
    image[~covered] = image[covered].mean(axis=0)
    return image


def rgb_image(name, rgb, colour=True):
    h, w = rgb.shape[:2]
    rgba = np.ones((h, w, 4), np.float32)
    rgba[..., :rgb.shape[2]] = np.clip(rgb, 0, 1)
    img = bpy.data.images.new(name, w, h, alpha=True)
    if not colour:
        img.colorspace_settings.name = "Non-Color"
    img.pixels.foreach_set(rgba.ravel())
    img.pack()
    return img


def paint_skin(head, atlas, size=1024):
    """Colour, roughness and stubble of the face, painted from where each texel sits on the head."""
    faces, _uvs = head.parts[0]
    v = head.base_verts
    masks = np.stack([BASE["mask_lips"], BASE["mask_eyelids"], BASE["mask_ears"]], axis=1)
    tris_uv, tris_value = [], []
    for f, uv in zip(faces, atlas):
        for k in range(1, len(f) - 1):
            ids = [f[0], f[k], f[k + 1]]
            tris_uv.append([uv[0], uv[k], uv[k + 1]])
            tris_value.append(np.concatenate([v[ids], masks[ids]], axis=1))
    image, covered = raster(size, np.array(tris_uv), np.array(tris_value))
    p = image[covered][:, :3]
    lips, lids, ears = [np.clip(image[covered][:, 3 + i], 0, 1) for i in range(3)]
    x, y, z = np.abs(p[:, 0]), p[:, 1], p[:, 2]
    eye, radius = head.eyes[1]
    ex, ey, ez = abs(eye[0]), eye[1], eye[2]
    front = smooth01(ey - 0.045, ey - 0.02, y)
    tone = np.ones((len(p), 3))

    def mix(amount, colour):
        tone[:] *= 1 - amount[:, None] + amount[:, None] * np.asarray(colour)
    # Uneven colour at three sizes: blotches, mottling, pores.
    tone *= (1.0 + 0.08 * vnoise(p, 45.0) + 0.05 * vnoise(p + 3.0, 160.0) + 0.07 * vnoise(p + 7.0, 620.0))[:, None]
    tone *= (1.0 - 0.08 * smooth01(0.30, 0.65, vnoise(p + 5.0, 1100.0)))[:, None]
    mix(np.clip(vnoise(p + 11.0, 70.0), 0, 1) * 0.6, (1.02, 0.97, 0.95))
    # Warmer nose, cheeks and ears; darker around the eyes and at the hairline.
    nose = np.exp(-((x / 0.022) ** 2 + ((z - ez + 0.042) / 0.018) ** 2)) * front
    cheek = np.exp(-(((x - 0.045) / 0.022) ** 2 + ((z - ez + 0.038) / 0.022) ** 2)) * front
    mix(np.clip(nose + 0.7 * cheek + 0.9 * ears, 0, 1), (1.04, 0.91, 0.91))
    socket = np.exp(-(((x - ex) / 0.022) ** 2 + ((z - ez) / 0.017) ** 2)) * front
    mix(socket * 0.8, (0.86, 0.82, 0.82))
    mix(lids * 0.7, (0.90, 0.84, 0.84))
    mix(lips, (0.95, 0.80, 0.82))
    # Lower lip a touch lighter, creases across both.
    mix(lips * np.clip(vnoise(p * np.array([4.0, 1.0, 1.0]), 160.0), 0, 1), (0.92, 0.90, 0.90))
    mix(lips * smooth01(ez - 0.066, ez - 0.071, z), (1.12, 1.07, 1.07))
    # Brows: many short hairs along an arch.
    arch = ez + 0.0215 - 5.0 * (x - ex - 0.004) ** 2
    band = np.exp(-((z - arch) / 0.0042) ** 4) * smooth01(0.008, 0.017, x) * smooth01(0.062, 0.050, x) * front
    lean = z - 0.55 * x
    strands = vnoise(np.stack([x * 260.0, lean * 1100.0, y * 100.0], axis=1), 1.0)
    brow = band * smooth01(-0.35, 0.25, strands + 0.25 * vnoise(p, 900.0))
    mix(np.clip(brow * 0.5 + band * 0.55, 0, 1), (0.50, 0.44, 0.42))
    # Lash line.
    lash = np.exp(-((np.hypot(x - ex, (z - ez) * 2.1) - 0.0135) / 0.0022) ** 2) * front * smooth01(ey, ey + 0.008, y)
    mix(lash * 0.6 * smooth01(ez - 0.004, ez + 0.002, z), (0.4, 0.37, 0.36))
    # Stubble over the jaw, chin and upper lip.
    jaw = smooth01(ez - 0.050, ez - 0.066, z) * smooth01(HEAD_CUT + 0.075, HEAD_CUT + 0.10, z) * front
    dots = smooth01(-0.25, 0.55, vnoise(p, 1500.0))
    stubble = jaw * (1 - smooth01(0.1, 0.5, lips)) * (0.30 + 0.35 * dots)
    rough = 0.56 + 0.04 * vnoise(p, 110.0) + 0.02 * vnoise(p, 500.0)
    rough += 0.07 * smooth01(ez + 0.07, ez + 0.10, z) + 0.16 * ears
    rough -= 0.05 * np.exp(-((z - ez - 0.05) / 0.04) ** 2) * front + 0.07 * nose + 0.05 * lips
    middle = scalp_centre(ez)
    rel = p - middle
    bearing = np.arctan2(rel[:, 0], rel[:, 1])
    rise = np.arcsin(np.clip(rel[:, 2] / np.maximum(np.linalg.norm(rel, axis=1), 1e-9), -1, 1))
    over = rise - hairline(bearing) + 0.035 * vnoise(p, 240.0)
    ear = 1.0 - np.clip(ears * 3.0, 0, 1)
    roots = smooth01(-0.09, 0.07, over) * ear * (p[:, 2] > HEAD_CUT + 0.10)
    grain = 0.55 + 0.45 * smooth01(-0.3, 0.4, vnoise(p, 1300.0))
    mix(roots * grain * 0.8, (0.46, 0.43, 0.42))
    colour = np.zeros((size, size, 3))
    colour[covered] = tone * 0.88
    surface = np.zeros((size, size, 3))
    surface[covered] = np.stack([np.zeros(len(p)), rough, stubble], axis=1)
    return (rgb_image("skin_colour", bleed(colour, covered.copy())),
            rgb_image("skin_surface", bleed(surface, covered.copy()), colour=False))


def iris_image(size=256):
    y, x = (np.mgrid[0:size, 0:size] + 0.5) / size * 2 - 1
    r = np.hypot(x, y)
    a = np.arctan2(y, x)
    p = np.stack([x.ravel(), y.ravel(), np.zeros(x.size)], axis=1)
    white = np.zeros((size, size, 3)) + (0.78, 0.74, 0.70)
    veins = np.clip(vnoise(p, 14.0).reshape(size, size) * 2 - 0.5, 0, 1) * smooth01(0.55, 0.95, r)
    white += veins[..., None] * np.array([0.0, -0.22, -0.22])
    white *= (1 - 0.25 * smooth01(0.6, 1.0, r))[..., None]
    fibre = vnoise(np.stack([(a * 14).ravel(), (r * 5).ravel(), np.zeros(x.size)], axis=1), 1.0).reshape(size, size)
    iris = np.zeros((size, size, 3)) + (0.17, 0.075, 0.030)
    iris *= (1 + 0.55 * fibre + 0.9 * np.exp(-((r - 0.24) / 0.07) ** 2))[..., None]
    iris *= (1 - 0.7 * smooth01(0.41, 0.50, r))[..., None]
    out = np.where((r < 0.50)[..., None], iris, white)
    edge = np.exp(-((r - 0.50) / 0.025) ** 2)[..., None]
    out = out * (1 - edge * 0.55)
    out = np.where((r < 0.19)[..., None], np.array([0.006, 0.004, 0.004]), out)
    return rgb_image("iris", out)


def lash_image(width=256, height=64):
    y, x = np.mgrid[0:height, 0:width] + 0.5
    x, y = x / width, y / height
    rng = np.random.default_rng(12)
    alpha = np.zeros((height, width))
    for k in range(48):
        root = (k + rng.uniform(-0.3, 0.3)) / 48
        length = rng.uniform(0.6, 1.0)
        bend = rng.uniform(-0.03, 0.03) + (root - 0.5) * 0.10
        line = root + bend * (y / length) ** 2
        alpha = np.maximum(alpha, (np.abs(x - line) < 0.0030 * (1.1 - y / length)) * (y < length))
    alpha = np.maximum(alpha, y < 0.07)
    rgba = np.zeros((height, width, 4), np.float32)
    rgba[..., :3] = 0.02
    rgba[..., 3] = alpha
    img = bpy.data.images.new("lashes", width, height, alpha=True)
    img.pixels.foreach_set(rgba.ravel())
    img.pack()
    return img


def textured_material(name, image, roughness, tint=(1, 1, 1), alpha=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nodes, links = m.node_tree.nodes, m.node_tree.links
    bsdf = next(n for n in nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Base Color"].default_value = srgb_to_linear(tint) + (1,)
    m.use_backface_culling = alpha is None
    if image is not None:
        tex = nodes.new("ShaderNodeTexImage")
        tex.image = image
        if tint != (1, 1, 1):
            mix = nodes.new("ShaderNodeMix")
            mix.data_type = "RGBA"
            mix.blend_type = "MULTIPLY"
            mix.inputs["Factor"].default_value = 1.0
            mix.inputs[7].default_value = srgb_to_linear(tint) + (1,)
            links.new(tex.outputs["Color"], mix.inputs[6])
            links.new(mix.outputs[2], bsdf.inputs["Base Color"])
        else:
            links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
        if alpha == "clip":
            cut_off = nodes.new("ShaderNodeMath")
            cut_off.operation = "GREATER_THAN"
            cut_off.inputs[1].default_value = 0.5
            links.new(tex.outputs["Alpha"], cut_off.inputs[0])
            links.new(cut_off.outputs[0], bsdf.inputs["Alpha"])
    return m


def head_materials(mats, colour, surface):
    skin = textured_material("skin", colour, 0.55, tint=SKIN_TONE)
    nodes, links = skin.node_tree.nodes, skin.node_tree.links
    bsdf = next(n for n in nodes if n.type == "BSDF_PRINCIPLED")
    tex = nodes.new("ShaderNodeTexImage")
    tex.image = surface
    split = nodes.new("ShaderNodeSeparateColor")
    links.new(tex.outputs["Color"], split.inputs["Color"])
    links.new(split.outputs["Green"], bsdf.inputs["Roughness"])
    links.new(split.outputs["Blue"], bsdf.inputs["Metallic"])
    mats["skin"] = skin
    mats["eyes"] = textured_material("eyes", iris_image(), 0.25)
    cornea = textured_material("cornea", None, 0.02, tint=(0.02, 0.02, 0.02))
    bsdf = next(n for n in cornea.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Alpha"].default_value = 0.08
    cornea.blend_method = "BLEND"
    mats["cornea"] = cornea
    mats["lashes"] = textured_material("lashes", lash_image(), 0.6, alpha="clip")
    mats["brows"] = textured_material("brows", None, 1.0, tint=(0.085, 0.052, 0.036))
    mats["teeth"] = textured_material("teeth", None, 0.3, tint=(0.80, 0.74, 0.64))
    mats["mouth"] = textured_material("mouth", None, 0.4, tint=(0.40, 0.14, 0.14))


def skinned_object(name, verts, faces, corner_uvs, face_mats, shade, weights, mats, arm_ob, shapes):
    order = []
    for m in face_mats:
        if m not in order:
            order.append(m)
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], faces)
    for m in order:
        me.materials.append(mats[m])
    me.polygons.foreach_set("material_index", np.array([order.index(m) for m in face_mats], np.int32))
    me.polygons.foreach_set("use_smooth", np.ones(len(faces), bool))
    flat = np.concatenate([np.asarray(u) for u in corner_uvs]).astype(np.float32)
    me.uv_layers.new(name="UVMap").data.foreach_set("uv", flat.ravel())
    col = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    rgba = np.ones((len(verts), 4), np.float32)
    rgba[:, :3] = shade if np.ndim(shade) == 2 else np.asarray(shade)[:, None]
    col.data.foreach_set("color", rgba.ravel())
    me.color_attributes.active_color = col
    me.update()
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    write_weights(ob, weights)
    if shapes:
        ob.shape_key_add(name="Basis", from_mix=False)
        for key, delta in shapes.items():
            shape = ob.shape_key_add(name=key, from_mix=False)
            shape.data.foreach_set("co", (verts + delta).astype(np.float32).ravel())
    ob.parent = arm_ob
    ob.modifiers.new("skin", "ARMATURE").object = arm_ob
    tris = sum(len(f) - 2 for f in faces)
    print("%s: %d triangles" % (name, tris))
    return ob


def eyeball(centre, radius):
    """A ball with the iris on the front, and the clear dome over it."""
    out = []
    for mat, nu, nv, reach, swell in (("eyes", 24, 17, math.pi, 0.0), ("cornea", 16, 6, 0.62, 0.0011)):
        uu, vv = np.meshgrid(np.linspace(0, 1, nu, endpoint=False), np.linspace(0, 1, nv))
        az = uu.ravel() * 2 * math.pi
        polar = vv.ravel() ** (1.4 if mat == "eyes" else 1.0) * (reach - 0.02) + 0.01
        d = np.stack([np.sin(polar) * np.cos(az), np.cos(polar), np.sin(polar) * np.sin(az)], axis=1)
        r = radius + 0.0001 + swell * np.clip(np.cos(polar / reach * math.pi * 0.5), 0, 1) if swell else radius
        verts = centre + d * (np.asarray(r)[..., None] if swell else r)
        faces = grid_faces(nu, nv, closed_u=True)
        f0 = faces[len(faces) // 2]
        if np.dot(np.cross(verts[f0[2]] - verts[f0[0]], verts[f0[3]] - verts[f0[1]]), d[f0[0]]) < 0:
            faces = [f[::-1] for f in faces]
        uv = np.stack([d[:, 0] * 0.5 + 0.5, d[:, 2] * 0.5 + 0.5], axis=1)
        # The back of the ball only ever shows white.
        uv[d[:, 1] < 0] = 0.03
        out.append((mat, verts, faces, [uv[f] for f in faces]))
    return out


def refine(verts, faces, corner_uvs, region):
    """Splits the faces of a region once more, curving them, for a round skull and clean ears."""
    bm = bmesh.new()
    bverts = [bm.verts.new(p) for p in verts]
    layer = bm.loops.layers.uv.new("UVMap")
    chosen = []
    for f, uv, inside in zip(faces, corner_uvs, region):
        face = bm.faces.new([bverts[i] for i in f])
        for loop, value in zip(face.loops, uv):
            loop[layer].uv = value
        if inside:
            chosen.append(face)
    bm.normal_update()
    edges = list({e for f in chosen for e in f.edges})
    bmesh.ops.subdivide_edges(bm, edges=edges, cuts=1, use_grid_fill=True, smooth=0.8)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
    bm.normal_update()
    bm.verts.index_update()
    out_v = np.array([p.co[:] for p in bm.verts])
    out_f = [[p.index for p in f.verts] for f in bm.faces]
    out_uv = [np.array([loop[layer].uv[:] for loop in f.loops]) for f in bm.faces]
    bm.free()
    # The first vertices are the originals; new ones take the nearest original's binding.
    near = np.arange(len(out_v))
    for i in range(len(verts), len(out_v)):
        near[i] = np.argmin(((verts - out_v[i]) ** 2).sum(axis=1))
    return out_v, out_f, out_uv, near


def brows(head, surface):
    """Eyebrows as many fine hairs lying along the arch, each a tapered blade."""
    rng = np.random.default_rng(31)
    verts, faces = [], []
    ez = head.eyes[1][0][2]
    for centre, _radius in head.eyes:
        s = 1.0 if centre[0] > 0 else -1.0
        for _ in range(420):
            t = rng.random()
            x = 0.011 + t * 0.044
            arch = ez + 0.0188 - 5.0 * (x - abs(centre[0]) - 0.004) ** 2
            z = arch + rng.normal(0, 0.0018) * (1.0 - 0.6 * t)
            # Hairs stand up at the nose end and sweep outward along the rest.
            angle = 1.0 * max(0.0, 1.0 - t * 3.0) + 0.10 - 0.45 * max(0.0, t - 0.55) + rng.normal(0, 0.07)
            length = rng.uniform(0.0045, 0.0075) * (1.0 - 0.4 * t)
            path = []
            for k in range(3):
                u = k / 2.0
                p = np.array([s * (x + math.cos(angle) * length * u), 0.3, z + math.sin(angle) * length * u])
                hit = surface.cast(p[None, :], np.array([[0.0, -1.0, 0.0]]), 0.0, 0.3)
                hit = surface.bvh.ray_cast(Vector(p), Vector((0, -1, 0)), 0.4)[0]
                if hit is None:
                    break
                path.append(np.array(hit) + np.array([0, 0.0004 + 0.0005 * u, 0]))
            # Round the temple a ray can land far behind: no hair that long.
            if len(path) < 3 or max(np.linalg.norm(path[1] - path[0]), np.linalg.norm(path[2] - path[1])) > 0.006:
                continue
            side = np.array([-math.sin(angle) * s, 0.0, math.cos(angle)]) * 0.00010
            base = len(verts)
            verts += [path[0] - side, path[0] + side, path[1] - side * 0.7, path[1] + side * 0.7, path[2]]
            for tri in ((0, 1, 3), (0, 3, 2), (2, 3, 4)):
                face = [base + i for i in tri]
                n = np.cross(verts[face[1]] - verts[face[0]], verts[face[2]] - verts[face[0]])
                faces.append(face if n[1] > 0 else face[::-1])
    return np.array(verts), faces


HAIR_TONE = (0.115, 0.075, 0.052)  # very dark brown

# (bearing from straight ahead, elevation) round the hairline, seen from the middle of the skull:
# forehead, soft corner, temple, sideburn in front of the ear, over the ear, down behind it, nape.
HAIRLINE = [(0.0, 0.62), (0.45, 0.60), (0.74, 0.55), (0.88, 0.40), (0.96, 0.14), (1.02, -0.16), (1.08, -0.28),
            (1.15, -0.28), (1.19, -0.02), (1.27, 0.10), (1.52, 0.11), (1.68, 0.01), (1.82, -0.30), (2.10, -0.47),
            (2.55, -0.60), (math.pi, -0.60)]


def hairline(az):
    """Elevation where hair starts at each bearing."""
    a, e = np.array(HAIRLINE).T
    return np.interp(np.abs(az), a, e)


def scalp_centre(eye_z):
    return np.array([0.0, float(HC[1]) - 0.008, eye_z + 0.008])


class Scalp:
    def __init__(self, surface, eye_z):
        self.surface = surface
        self.centre = scalp_centre(eye_z)

    def at(self, dirs, lift):
        dirs = unit(np.atleast_2d(dirs))
        base = self.surface.cast(np.tile(self.centre, (len(dirs), 1)), dirs, 0.0, 0.25)
        return base + dirs * np.broadcast_to(lift, (len(dirs),))[:, None]

    @staticmethod
    def dirs(az, el):
        return np.stack([np.sin(az) * np.cos(el), np.cos(az) * np.cos(el), np.sin(el)], axis=1)

    def cap(self, n_az, n_el, lift_fn, edge=0.0):
        """A shell from the hairline to the crown; returns (verts, faces, uvs, rise 0..1)."""
        half = np.linspace(0, math.pi, n_az // 2 + 1)
        # Columns crowd round the temple and ear, where the hairline turns sharply.
        dense = np.interp(half, [0, 0.7, 0.8, 2.4, 2.5, math.pi], [0, 0.8, 0.9, 1.9, 2.2, math.pi])
        az = np.concatenate([-dense[::-1][:-1], dense[:-1]])
        n_az = len(az)
        aa, tt = np.meshgrid(az, np.linspace(0, 1, n_el))
        a, t = aa.ravel(), tt.ravel()
        low = hairline(a) - edge
        el = low + t * (math.pi / 2 - 0.03 - low)
        dirs = self.dirs(a, el)
        verts = self.at(dirs, lift_fn(a, t, dirs))
        faces = grid_faces(n_az, n_el, closed_u=True)
        f0 = faces[n_az // 2]
        if np.dot(np.cross(verts[f0[2]] - verts[f0[0]], verts[f0[3]] - verts[f0[1]]), dirs[f0[0]]) < 0:
            faces = [f[::-1] for f in faces]
        verts = np.vstack([verts, self.at([0, 0, 1], lift_fn(np.zeros(1), np.ones(1), np.array([[0, 0, 1.0]])))])
        top = len(verts) - 1
        ring = (n_el - 1) * n_az
        for i in range(n_az):
            tri = [ring + i, ring + (i + 1) % n_az, top]
            if np.cross(verts[tri[1]] - verts[tri[0]], verts[tri[2]] - verts[tri[0]])[2] < 0:
                tri = tri[::-1]
            faces.append(tri)
        rise = np.append(t, 1.0)
        return verts, faces, [u * 2.0 for u in box_uvs(verts, faces)], rise

    def wisps(self, count, length, width, lift, rng, spread=0.07):
        """Short single hairs straddling the hairline, so it has no hard edge."""
        a = rng.uniform(-math.pi, math.pi, count)
        # Most sit on the line, thinning out below it.
        offset = 0.035 - np.abs(rng.normal(0, spread, count))
        el = hairline(a) + offset
        roots = self.at(self.dirs(a, el), 0.0003)
        ups = self.at(self.dirs(a + rng.normal(0, 0.05, count), el + 0.06), 0.0003 + lift)
        verts, faces = [], []
        for root, up, o in zip(roots, ups, offset):
            along = unit(up - root)
            out = unit(root - self.centre)
            side = unit(np.cross(along, out)) * width * 0.5
            tip = root + along * length * rng.uniform(0.5, 1.2) * (1.0 + 5.0 * min(o, 0.0)) + out * lift
            base = len(verts)
            verts += [root - side, root + side, tip]
            face = [base, base + 1, base + 2]
            if np.dot(np.cross(verts[face[1]] - verts[face[0]], verts[face[2]] - verts[face[0]]), out) < 0:
                face = face[::-1]
            faces.append(face)
        verts = np.array(verts)
        return verts, faces, box_uvs(verts, faces), "scalp", np.ones(len(verts))


def curls_image(name, cover, size=256, seed=23):
    """Tight coils: a light texture to be tinted, holed to the given coverage."""
    y, x = (np.mgrid[0:size, 0:size] + 0.5) / size
    a = value_noise2(x, y, 96, seed)
    b = value_noise2(x, y, 48, seed + 1)
    coil = np.clip(0.5 + 1.6 * (a - 0.5) + 0.8 * (b - 0.5), 0, 1)
    rgba = np.ones((size, size, 4), np.float32)
    rgba[..., :3] = (0.62 + 0.38 * coil)[..., None]
    rgba[..., 3] = coil > (1.0 - cover) if cover < 1 else 1.0
    img = bpy.data.images.new(name, size, size, alpha=True)
    img.pixels.foreach_set(rgba.ravel())
    img.pack()
    return img


def hair_object(name, parts, mats, arm_ob):
    verts, faces, uvs, face_mats, shade = [], [], [], [], []
    offset = 0
    for v, f, uv, mat, s in parts:
        verts.append(v)
        faces += [[i + offset for i in face] for face in f]
        uvs += uv
        face_mats += [mat] * len(f)
        shade.append(s)
        offset += len(v)
    verts = np.concatenate(verts)
    skinned_object(name, verts, faces, uvs, face_mats, np.concatenate(shade), w_bone("Head")(verts), mats,
                   arm_ob, None)


def lock(path, radius, sides, rng):
    """A two-strand twist: an oval section wound round a path, rounded off at the tip."""
    pts = np.asarray(path)
    n = len(pts)
    rings = []
    phase = rng.uniform(0, 6.28)
    for i in range(n):
        u = i / (n - 1)
        t = unit(pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)])
        x = unit(np.cross(t, (0.31, 0.87, 0.38)))
        y = np.cross(t, x)
        turn = phase + u * 7.5
        a = np.linspace(0, 2 * math.pi, sides, endpoint=False)
        swell = radius * (1.0 - 0.22 * u) * (math.sqrt(1.0 - 0.75 * u ** 6))
        r = swell * (1.0 + 0.30 * np.cos(2 * (a - turn)))
        wind = (math.cos(turn) * x + math.sin(turn) * y) * swell * 0.10
        rings.append(pts[i] + wind + r[:, None] * (np.cos(a)[:, None] * x + np.sin(a)[:, None] * y))
    end = unit(pts[-1] - pts[-2])
    verts = np.concatenate(rings + [(rings[-1].mean(axis=0) + end * radius * 0.45)[None, :]])
    faces, shade = [], np.ones(len(verts))
    for i in range(n - 1):
        for j in range(sides):
            a0, a1 = i * sides + j, i * sides + (j + 1) % sides
            faces.append([a0, a1, a1 + sides, a0 + sides])
    for i in range(n):
        # The groove between the two strands stays darker as it winds.
        a = np.linspace(0, 2 * math.pi, sides, endpoint=False)
        shade[i * sides:(i + 1) * sides] = 0.75 + 0.35 * np.cos(2 * (a - phase - i / (n - 1) * 7.5))
    tip = len(verts) - 1
    faces += [[(n - 1) * sides + j, (n - 1) * sides + (j + 1) % sides, tip] for j in range(sides)]
    f0 = faces[0]
    if np.dot(np.cross(verts[f0[2]] - verts[f0[0]], verts[f0[3]] - verts[f0[1]]), verts[f0].mean(axis=0) - pts[0]) < 0:
        faces = [f[::-1] for f in faces]
    return verts, faces, shade


def build_hair(surface, eye_z, mats, arm_ob):
    mats["scalp"] = textured_material("scalp", curls_image("curls_solid", 1.0), 0.75, tint=HAIR_TONE)
    mats["stubble"] = textured_material("stubble", curls_image("curls_sparse", 0.30, seed=5), 0.8, tint=HAIR_TONE,
                                        alpha="clip")
    scalp = Scalp(surface, eye_z)
    rng = np.random.default_rng(17)

    v, f, uv, _rise = scalp.cap(96, 14, lambda a, t, d: 0.0005 + 0.0 * t)
    hair_object("Hair_shaved", [(v, f, [u * 2.0 for u in uv], "stubble", np.ones(len(v))),
                                scalp.wisps(900, 0.0022, 0.00035, 0.0002, rng)], mats, arm_ob)

    # Crop: a smooth, even volume with a fine curl over it.
    v, f, uv, _rise = scalp.cap(128, 26, lambda a, t, d: 0.0006 + smooth01(0.0, 0.16, t)
                                * (0.0062 + 0.0012 * vnoise(d, 9.0) + 0.0009 * vnoise(d, 55.0)))
    curl = 0.80 + 0.55 * vnoise(v, 420.0) + 0.22 * vnoise(v, 150.0)
    hair_object("Hair_crop", [(v, f, uv, "scalp", np.clip(curl, 0.5, 1.2)),
                              scalp.wisps(1700, 0.0050, 0.00055, 0.0016, rng)], mats, arm_ob)

    v, f, uv, _rise = scalp.cap(72, 12, lambda a, t, d: 0.0006 + 0.0022 * smooth01(0.0, 0.2, t))
    parts = [(v, f, uv, "scalp", np.full(len(v), 0.6)), scalp.wisps(900, 0.0040, 0.0005, 0.0010, rng)]
    # Even spread over the head by the golden angle.
    count = 540
    for k in range(count):
        z = 1.0 - (k + 0.5) / count * 1.60
        ang = k * 2.399963
        r = math.sqrt(max(1.0 - z * z, 0.0))
        d = np.array([r * math.sin(ang), r * math.cos(ang), z])
        a = math.atan2(d[0], d[1])
        if math.asin(z) < hairline(a) + 0.10:
            continue
        root = scalp.at(d, 0.001)[0]
        out = unit(root - scalp.centre)
        # Each grows its own way, lying over under its weight but never into the face.
        lean = rng.normal(0, 1.0, 3)
        lean -= out * (lean @ out)
        lean = unit(out * 0.62 + unit(lean) * 0.55 + np.array([0, -0.15, -0.45]))
        length = rng.uniform(0.018, 0.027)
        path = [root + lean * length * u + np.array([0, 0, -0.011]) * u * u + out * 0.004 * math.sin(math.pi * u)
                for u in np.linspace(0, 1, 5)]
        verts, faces, shade = lock(path, 0.0044, 5, rng)
        parts.append((verts, faces, box_uvs(verts, faces), "scalp", shade * rng.uniform(0.85, 1.15)))
    hair_object("Hair_twists", parts, mats, arm_ob)

    # Cornrows: braids lying front to back with the scalp showing in the partings.
    parts = [scalp.wisps(1100, 0.0035, 0.0004, 0.0004, rng)]
    for beta in np.linspace(-1.20, 1.20, 15):
        phi = np.linspace(0.0, math.pi + 0.80, 76)
        dirs = np.stack([np.full_like(phi, math.sin(beta)), np.cos(phi) * math.cos(beta),
                         np.sin(phi) * math.cos(beta)], axis=1)
        keep = np.arcsin(np.clip(dirs[:, 2], -1, 1)) > hairline(np.arctan2(dirs[:, 0], dirs[:, 1])) + 0.015
        # The longest unbroken run over the dome.
        runs = np.split(np.nonzero(keep)[0], np.nonzero(np.diff(np.nonzero(keep)[0]) > 1)[0] + 1)
        run = max(runs, key=len)
        if len(run) < 10:
            continue
        dirs = dirs[run]
        n = len(dirs)
        taper = np.clip(np.minimum(np.arange(n) + 2, n - np.arange(n)) / 8.0, 0.35, 1.0)
        for strand in (0.0, math.pi):
            # Two strands crossing over one another make the plait.
            wave = np.arange(n) * 1.5 + strand
            path = scalp.at(dirs, 0.0030 + 0.0010 * np.cos(wave))
            path = path + np.array([1.0, 0, 0]) * (np.sin(wave) * 0.0019 * taper)[:, None]
            radius = 0.0034 * taper * (1.0 + 0.16 * np.cos(2 * wave))
            piece = tube(path, radius, 4, "scalp", w_bone("Head"), up=(1, 0, 0))
            tone = np.repeat(0.90 + 0.28 * np.cos(wave), 4)
            shade = np.ones(len(piece.verts))
            shade[:len(tone)] = tone[:len(shade)]
            parts.append((piece.verts, piece.faces, piece.uvs, "scalp", shade))
    hair_object("Hair_cornrows", parts, mats, arm_ob)


def build_head(head, mats, arm_ob):
    faces, uvs = head.parts[0]
    everything = np.concatenate(uvs)
    low, span = everything.min(axis=0), np.ptp(everything, axis=0)
    atlas = [(u - low) / span * 0.99 + 0.005 for u in uvs]
    colour, surface = paint_skin(head, atlas)
    head_materials(mats, colour, surface)

    verts, all_faces, all_uvs, face_mats, shade, weights = [], [], [], [], [], []
    shape_parts = {k: [] for k in head.shapes}
    offset = 0

    def add(v, f, uv, mat, s, w, deltas):
        nonlocal offset
        verts.append(v)
        all_faces.extend([[i + offset for i in face] for face in f])
        all_uvs.extend(uv)
        face_mats.extend([mat] * len(f))
        shade.append(np.repeat(s[:, None], 3, axis=1))
        weights.append(w)
        for k in shape_parts:
            shape_parts[k].append(deltas[k] if deltas else np.zeros((len(v), 3)))
        offset += len(v)

    base_weights = BASE["weights"].astype(float)
    for number, mat in ((0, "skin"), (3, "lashes"), (4, "teeth"), (5, "teeth"), (6, "mouth")):
        part_faces, _u = head.parts[number]
        used, v, f = submesh(head.base_verts, part_faces)
        w = base_weights[used]
        deltas = {k: d[used] for k, d in head.shapes.items()}
        if number == 0:
            # Where no expression moves the skin and the outline shows: crown, back and ears.
            still = sum(np.abs(d).sum(axis=1) for d in deltas.values()) < 1e-5
            eye_z = head.eyes[0][0][2]
            wanted = still & ((v[:, 2] > eye_z + 0.035) | (np.abs(v[:, 0]) > 0.064) | (v[:, 1] < 0.0))
            region = [bool(wanted[list(face)].all()) for face in f]
            v2, f, uv, near = refine(v, f, atlas, region)
            rise = smooth01(eye_z + 0.06, eye_z + 0.11, v2[:, 2])
            mid = v2[:, 1] - HC[1] + 0.012
            v2[:, 2] += 0.0065 * rise * np.exp(-(v2[:, 0] / 0.05) ** 2 - (mid / 0.06) ** 2)
            deltas = {k: np.where((np.arange(len(v2)) < len(v))[:, None], d[near], 0.0) for k, d in deltas.items()}
            v, w = v2, w[near]
            s = occlusion(v, f)
            skin_surface = Surface(v, f)
        elif number == 3:
            # Root to tip across the strip, corner to corner along the lid.
            uv = []
            across = np.zeros(len(v))
            along = np.zeros(len(v))
            for centre, radius in head.eyes:
                mine = np.abs(v[:, 0] - centre[0]) < 0.03
                d = np.linalg.norm(v[mine] - centre, axis=1)
                across[mine] = (d - d.min()) / max(d.max() - d.min(), 1e-6)
                along[mine] = (v[mine, 0] - centre[0]) / 0.036 + 0.5
                # The lower lid's lashes are less than half as long.
                across[mine] *= np.where(v[mine, 2] < centre[2] - 0.001, 2.2, 1.0)
            coords = np.stack([along, across], axis=1)
            uv = [coords[face] for face in f]
            s = np.ones(len(v))
        else:
            uv = [u for u in box_uvs(v, f)]
            s = occlusion(v, f, rays=12, reach=0.02) * (0.42 if number != 6 else 0.8)
            # Set back so nothing shows through closed lips; the jaw shape still carries them.
            v = v - np.array([0.0, 0.009, 0.0])
        add(v, f, uv, mat, s, w, deltas)
    head_weight = w_bone("Head")
    hair_v, hair_f = brows(head, skin_surface)
    add(hair_v, hair_f, box_uvs(hair_v, hair_f), "brows", np.ones(len(hair_v)), head_weight(hair_v), None)
    for centre, radius in head.eyes:
        for mat, v, f, uv in eyeball(centre, radius):
            # The lids cast shade over the top of the eye.
            s = 1.0 - 0.45 * smooth01(centre[2], centre[2] + radius * 0.7, v[:, 2])
            add(v, f, uv, mat, s, head_weight(v), None)
    build_hair(skin_surface, float(head.eyes[0][0][2]), mats, arm_ob)
    glint = mats["glint"] = textured_material("glint", None, 0.05, tint=(0.95, 0.96, 1.0))
    bsdf = next(n for n in glint.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Emission Color"].default_value = (0.75, 0.8, 0.9, 1.0)
    bsdf.inputs["Emission Strength"].default_value = 0.6
    for centre, radius in head.eyes:
        a = np.linspace(0, 2 * math.pi, 8, endpoint=False)
        spot = centre + np.array([-0.0022, radius + 0.0012, 0.0022])
        ring = spot + 0.00082 * np.stack([np.cos(a), np.zeros_like(a), np.sin(a)], axis=1)
        v = np.vstack([ring, spot + (0, 0.0001, 0)])
        f = [[(i + 1) % len(a), i, len(a)] for i in range(len(a))]
        add(v, f, box_uvs(v, f), "glint", np.ones(len(v)), head_weight(v), None)
    # The back of the mouth, so an open jaw shows dark rather than the scenery behind the head.
    lower = head.base_verts[sorted({i for face in head.parts[5][0] for i in face})]
    middle = np.array([0.0, lower[:, 1].min() - 0.006, lower[:, 2].max() - 0.004])
    u, w_ = np.meshgrid(np.linspace(-1.45, 1.45, 9), np.linspace(-1.35, 1.2, 8))
    u, w_ = u.ravel(), w_.ravel()
    v = middle + np.stack([0.027 * np.sin(u) * np.cos(w_), 0.026 * (1.0 - np.cos(u) * np.cos(w_)),
                           0.026 * np.sin(w_)], axis=1)
    f = grid_faces(9, 8)
    normal = np.cross(v[f[27][2]] - v[f[27][0]], v[f[27][3]] - v[f[27][1]])
    if normal[1] < 0:
        f = [face[::-1] for face in f]
    add(v, f, box_uvs(v, f), "mouth", np.full(len(v), 0.22), head_weight(v), None)
    skinned_object("Head_LOD0", np.concatenate(verts), all_faces, all_uvs, face_mats, np.concatenate(shade),
                   np.concatenate(weights), mats, arm_ob, {k: np.concatenate(p) for k, p in shape_parts.items()})

    used, v, f = submesh(head.base_verts, faces)
    for level, target in ((1, 2400), (2, 420)):
        lv, lf = decimate(v, f, target)
        near = np.array([np.argmin(((v - q) ** 2).sum(axis=1)) for q in lv])
        corner = np.zeros((len(v), 2))
        for face, u in zip(f, atlas):
            corner[face] = u
        skinned_object("Head_LOD%d" % level, lv, lf, [corner[near[face]] for face in lf], ["skin"] * len(lf),
                       np.ones(len(lv)), base_weights[used][near], mats, arm_ob, None)


def helmet_liner(detail):
    """Padding seen when the helmet is held or hung up."""
    out = []
    head = w_bone("Head")
    n = [13, 7, 4][detail]
    for az0, az1, el0, el1 in ((0.95, 2.05, -0.62, -0.20), (-2.05, -0.95, -0.62, -0.20), (2.3, 3.98, -0.42, -0.02),
                               (-0.6, 0.6, -0.62, -0.50)):
        u, v = np.meshgrid(np.linspace(0, 1, n), np.linspace(0, 1, 5 if detail < 2 else 3))
        a = az0 + u.ravel() * (az1 - az0)
        e = el0 + v.ravel() * (el1 - el0)
        puff = 0.006 * np.sin(math.pi * u.ravel()) ** 0.5 * np.sin(math.pi * v.ravel()) ** 0.5
        top = helmet_cast(a, e, -0.0145) - helmet_dirs(a, e) * puff[:, None]
        under = helmet_cast(a, e, -0.012)
        out.append(shell(top, under, n, 5 if detail < 2 else 3, "rubber", head))
    return out


def attachment(name, origin, arm_ob):
    """An empty carried by the head bone: the thing a game picks up, carries or hangs on the bike."""
    ob = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(ob)
    ob.parent = arm_ob
    ob.parent_type = "BONE"
    ob.parent_bone = "Head"
    bpy.context.view_layer.update()
    ob.matrix_world = Matrix.Translation(Vector(origin))
    bpy.context.view_layer.update()
    return ob


main()
