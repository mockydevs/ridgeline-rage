"""Builds the off-road rider and exports assets/rider/rider.glb.

    blender --background --factory-startup --python assets/rider/build_rider.py

Blender space here: +X is the rider's right, +Y is forward, +Z is up. The glTF exporter turns that
into Godot's -Z forward, +Y up.

The body comes from human_base.npz (see make_human.py). Cloth is that body offset outward, pulled
taut across its hollows, creased and given a hem; gloves are the hands themselves, a few millimetres
proud. Armour and straps are projected onto the finished cloth, so they sit on it. Skin weights are
read from the body underneath, so a garment and whatever is worn over it move together.
"""
import math
import os

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "rider.glb")
TARGETS = [60000, 12000, 3000]


UV_PER_METRE = 4.0

# --------------------------------------------------------------------------------------------
# The body and its skeleton

BASE = dict(np.load(os.path.join(HERE, "human_base.npz")))
BONES = [str(n) for n in BASE["bones"]]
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
    # The two sides never crease alike: shift the phase and depth.
    side = np.where(p[:, 0] > 0, 1.0, 0.0)
    n1, n2 = vnoise(p, 14.0) + 0.75 * side, vnoise(p + 3.1, 23.0) - 0.5 * side
    deep = 0.82 + 0.36 * side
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
    # Cloth blousing over the belt and hanging under the upper arm.
    d += torso * gauss(z, 1.14, 0.045) * (0.006 + 0.004 * vnoise(p + 9.0, 9.0))
    d += arm * gauss(x, 0.30, 0.10) * smooth01(0.0, -0.045, z - HAND_Z) * (0.006 + 0.003 * side)
    # Hollow of the spine.
    d -= torso * gauss(p[:, 0], 0.0, 0.016) * smooth01(-0.02, -0.07, y) * gauss(z, 1.25, 0.13) * 0.005
    d = d * deep
    d += 0.0028 * vnoise(p, 18.0) + 0.0012 * vnoise(p, 46.0)
    return d


def folds_trousers(p):
    x, y, z = np.abs(p[:, 0]), p[:, 1], p[:, 2]
    side = np.where(p[:, 0] > 0, 1.0, 0.0)
    n1, n2 = vnoise(p + 1.7, 14.0) + 0.7 * side, vnoise(p + 5.2, 25.0) - 0.6 * side
    back = smooth01(0.03, -0.035, y)
    d = gauss(z, KNEE_Z, 0.07) * (0.003 + 0.0075 * back) * ridges(z * 2 * math.pi / 0.036 + 2.8 * n1 + 9.0 * (x - HIP_X))
    d += gauss(z, 0.475, 0.04) * 0.0055 * ridges(z * 2 * math.pi / 0.028 + 3.0 * n2)
    crotch = gauss(z, 0.875, 0.075) * gauss(x, 0.07, 0.085)
    d += crotch * 0.0090 * ridges((z + 0.80 * x) * 2 * math.pi / 0.046 + 2.2 * n1)
    d += gauss(z, 0.66, 0.11) * 0.0035 * ridges((z - 0.55 * x) * 2 * math.pi / 0.085 + 2.0 * n1)
    d *= 1.15 - 0.3 * side
    d += 0.0028 * vnoise(p, 17.0) + 0.0012 * vnoise(p, 44.0)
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
        self.eye = BASE["eye"]
        faces = [[int(i) for i in f if i >= 0] for f in BASE["faces"]]
        self.eye_faces = [[f for f in faces if all(self.eye[i] == k for i in f)] for k in (1, 2)]
        faces = [f for f in faces if all(self.eye[i] == 0 for i in f)]
        used = sorted({i for f in faces for i in f})
        remap = {old: new for new, old in enumerate(used)}
        self.eye_verts = self.verts
        v, w = self.verts[used], self.weights[used]
        self.verts, self.faces, self.weights = smoothed(v, [[remap[i] for i in f] for f in faces], w)
        self.normals = vertex_normals(self.verts, self.faces)
        self.dom = np.argmax(self.weights, axis=1)
        self.surface = Surface(self.verts, self.faces)
        eyes = [self.eye_verts[self.eye == k].mean(axis=0) for k in (1, 2)]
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
          reach=0.4, **kw):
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
        self.smooth = Surface(p + normals * 0.005, f)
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

    def trim(self, planes):
        """Straight hems. planes: (point, normal, mask); what lies beyond the normal goes."""
        v, f = self.verts, [list(map(int, x)) for x in triangles(self.faces)]
        for co, no, mask in planes:
            v, f = cut(v, f, [(co, no, mask)])
            c = centres_of(v, f)
            beyond = ((c - co) @ np.asarray(no, float) > 0) & mask(c)
            _u, v, f = submesh(v, [x for x, b in zip(f, beyond) if not b])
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
    off = 0.011 + 0.002 * arm
    off += (1 - arm) * gauss(z, 1.10, 0.09) * 0.008   # loose at the waist
    off += arm * gauss(x, ELBOW_X, 0.09) * 0.005       # and at the elbows
    off -= smooth01(0.60, 0.69, x) * 0.008             # snug at the wrist
    off -= smooth01(1.07, 1.02, z) * 0.006             # tucked into the trousers
    return off


def trousers_offset(v):
    x, y, z = np.abs(v[:, 0]), v[:, 1], v[:, 2]
    off = np.full(len(v), 0.012)
    off += gauss(z, 1.04, 0.05) * 0.008
    off += gauss(z, KNEE_Z, 0.09) * 0.006
    off += gauss(z, 0.86, 0.07) * gauss(x, 0.05, 0.07) * 0.006
    off += gauss(z, 0.70, 0.13) * 0.004
    off -= smooth01(BOOT_TOP + 0.02, BOOT_TOP - 0.06, z) * 0.007   # tucked into the boot
    return off


def glove_offset(v):
    x = np.abs(v[:, 0])
    return 0.0022 + 0.006 * smooth01(WRIST_X + 0.03, WRIST_X - 0.02, x)


def make_garments(body):
    hand_bones = [b for b in BONES if any(k in b for k in ("Hand", "Thumb", "Index", "Middle", "Ring", "Little"))]
    any_face = lambda v, f: True
    jersey = Garment(body, body.select(lambda v, n: (v[:, 2] > 0.95) & (np.abs(v[:, 0]) < 0.73)
                                       & (v[:, 2] < 1.57)), jersey_offset, folds_jersey)
    everywhere = lambda c: np.ones(len(c), bool)
    jersey.trim([((0, 0, 0.995), (0, 0, -1), everywhere),
                 ((0, 0.0, 1.530), (0, 0.26, 1), lambda c: (np.abs(c[:, 0]) < 0.14) & (c[:, 2] > 1.40)),
                 ((0.700, 0, 0), (1, 0, 0), everywhere), ((-0.700, 0, 0), (-1, 0, 0), everywhere)])
    trousers = Garment(body, body.select(lambda v, n: (v[:, 2] < 1.11) & (v[:, 2] > 0.27) & (np.abs(v[:, 0]) < 0.32)),
                       trousers_offset, folds_trousers, relax=22)
    trousers.trim([((0, 0, 1.062), (0, 0, 1), everywhere), ((0, 0, 0.31), (0, 0, -1), everywhere)])
    gloves = []
    for s in (1, -1):
        g = Garment(body, body.select(lambda v, n: (v[:, 0] * s > 0.66)), glove_offset, no_folds, relax=4, clear=0.85)
        g.trim([((s * 0.688, 0, 0), (-s, 0, 0), everywhere)])
        g.finish()
        gloves.append(g)
    jersey.finish()
    trousers.finish()
    return jersey, trousers, gloves


def panel_jersey(v, f, detail):
    planes = []
    arm = lambda c: (np.abs(c[:, 0]) > 0.19) & (c[:, 2] > 1.3)
    for sx in (-1, 1):
        planes += [((sx * 0.555, 0, 0), (1, 0, 0), arm), ((sx * 0.590, 0, 0), (1, 0, 0), arm)]
    planes += [((0, 0, 1.400), (0, 0, 1), lambda c: np.abs(c[:, 0]) < 0.27),
               ((0.230, 0, 0), (1, 0, 0), lambda c: c[:, 2] > 1.3), ((-0.230, 0, 0), (1, 0, 0), lambda c: c[:, 2] > 1.3)]
    if detail < 2:
        # Slanted flank panels.
        flank = lambda s: (lambda c: (c[:, 0] * s > 0.03) & (np.abs(c[:, 0]) < 0.23) & (c[:, 2] < 1.33))
        planes += [((0.095, 0, 1.0), (1, 0, -0.16), flank(1)), ((-0.095, 0, 1.0), (1, 0, 0.16), flank(-1))]
    v, f = cut(v, f, planes)
    c = centres_of(v, f)
    x, z = np.abs(c[:, 0]), c[:, 2]
    accent = (x > 0.555) & (x < 0.590) & (z > 1.3)
    accent |= (z > 1.400) & (x < 0.230)
    accent |= (x > 0.095 + 0.16 * (z - 1.0)) & (x < 0.23) & (z < 1.33)
    return v, f, np.where(accent, "jersey_accent", "jersey").tolist()


def panel_trousers(v, f, detail):
    side = lambda s: (lambda c: (np.sign(c[:, 0]) == s) & (c[:, 2] < 1.0) & (c[:, 2] > 0.66))
    planes = [((0, 0, 1.030), (0, 0, 1), lambda c: c[:, 2] > 0.9),
              ((0, 0, 0.660), (0, 0, 1), lambda c: c[:, 2] < 0.8), ((0, 0, 0.700), (0, 0, 1), lambda c: c[:, 2] < 0.8)]
    for s in (-1, 1):
        planes += [((s * 0.165, 0, 0.96), (1, 0, s * 0.03), side(s))]
    planes += [((0, -0.015, 0), (0, 1, 0), lambda c: (c[:, 2] < 1.0) & (c[:, 2] > 0.70) & (np.abs(c[:, 0]) > 0.13))]
    v, f = cut(v, f, planes)
    c = centres_of(v, f)
    x, y, z = np.abs(c[:, 0]), c[:, 1], c[:, 2]
    accent = (x > 0.165 - 0.03 * (z - 0.96)) & (y > -0.015) & (z < 1.0) & (z > 0.70)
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
    p.shade = np.clip(1.0 + g.folds(v) * 24.0, 0.80, 1.0)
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
    n = 30 if detail == 0 else 12
    sides = 4 if detail == 0 else 3
    ju, tl = BODY.weight_fn("upper"), BODY.weight_fn("lower")
    for s in (-1, 1):
        # Along the top of the sleeve, and the set-in sleeve ring.
        out.append(seam(jersey, [(s * x, -0.02, 1.56) for x in np.linspace(0.19, 0.67, 16)], ju,
                        "jersey_accent", 0.0024, count=n, sides=sides))
        ring = [(s * 0.215 + s * 0.02 * math.sin(a), 0.11 * math.cos(a), 1.405 + 0.11 * math.sin(a))
                for a in np.linspace(0, 2 * math.pi, 16, endpoint=False)]
        out.append(seam(jersey, ring, ju, "jersey", 0.0026, closed=True, count=n + 6, sides=sides))
        lx = lambda z: float(leg_centre(z)[0])
        out.append(seam(trousers, [(s * (lx(z) + 0.16), -0.02, z) for z in np.linspace(0.98, 0.66, 10)], tl,
                        "trousers", 0.0026, count=n, sides=sides))
        out.append(seam(trousers, [(s * (lx(z) - 0.11), 0.0, z) for z in np.linspace(0.82, 0.47, 10)], tl,
                        "trousers", 0.0024, count=n, sides=sides))
        # Pocket zip.
        out.append(seam(trousers, [(s * 0.07, 0.3, 0.985), (s * 0.12, 0.3, 0.915), (s * 0.155, 0.25, 0.875)], tl,
                        "rubber", 0.0038, count=n // 2 + 2, sides=sides))
        if detail == 0:
            tip = surface_point(trousers, [(s * 0.07, 0.2, 0.982)], 0.006)[0]
            out.append(slab(tip, (0.007, 0.005, 0.020), "metal", tl))
    out.append(seam(trousers, [(0, 0.25, z) for z in np.linspace(1.02, 0.89, 6)], tl, "trousers", 0.0032,
                    count=8, sides=sides))
    out.append(seam(trousers, [(0, -0.25, z) for z in np.linspace(1.02, 0.90, 6)], tl, "trousers", 0.0026,
                    count=8, sides=sides))
    # Waist belt edge and buckle.
    ring = [(0.3 * math.sin(a), 0.3 * math.cos(a), 1.030) for a in np.linspace(0, 2 * math.pi, 40, endpoint=False)]
    out.append(seam(trousers, ring, tl, "trousers_accent", 0.0032, closed=True, count=3 * n, sides=sides))
    front = surface_point(trousers, [(0, 0.2, 1.047)], 0.006)[0]
    out.append(slab(front, (0.050, 0.010, 0.028), "metal", tl))
    out.append(slab(front + (0, 0.006, 0), (0.030, 0.005, 0.015), "rubber", tl))
    return out
def chest_plate(jersey, detail, back):
    surf, wf = jersey.smooth, BODY.weight_fn("upper")
    nu, nv = [(23, 19), (11, 9), (5, 5)][detail]
    face = -1.0 if back else 1.0
    low, high = (1.175, 1.445) if back else (1.215, 1.430)

    def rays(u, v):
        s = u * 2 - 1
        half = np.where(v < 0.62, 0.55 + 0.55 * v, 0.89 - 0.55 * np.maximum(v - 0.62, 0))
        z = low + v * (high - low)
        # Scooped neckline and a pointed lower edge.
        z = z - 0.040 * np.maximum(v - 0.6, 0) / 0.4 * (1 - s * s) * (0.5 if back else 1.0)
        z = z - 0.028 * np.maximum(0.3 - v, 0) / 0.3 * (1 - np.abs(s))
        return spine_rays(0.035 * s, s * half * (0.98 if back else 0.90), z, face)
    out = [patch(surf, rays, nu, nv, 0.012, 0.008, "armour", wf, crown=0.006, reach=0.30)]
    if detail < 2 and not back:
        def keel(u, v):
            z = 1.225 + v * 0.155
            x = (u - 0.5) * (0.066 - 0.028 * (1 - v))
            return spine_rays(x, x * 3.0, z)
        out.append(patch(surf, keel, 5 if detail else 7, 6 if detail else 10, 0.023, 0.009, "armour", wf,
                         crown=0.005, reach=0.30))
        for s in (-1, 1):
            for k in range(3 if detail == 0 else 2):
                def rib(u, v, s=s, k=k):
                    z = 1.385 - 0.045 * k - 0.024 * u + (v - 0.5) * 0.015
                    return spine_rays(np.full_like(u, 0.02 * s), s * (0.32 + 0.45 * u), z)
                out.append(patch(surf, rib, 7 if detail == 0 else 4, 3, 0.022, 0.007, "armour", wf, reach=0.30))
    if back and detail < 2:
        # Articulated spine segments below the number.
        for k in range(2):
            def seg(u, v, k=k):
                z = 1.130 + k * 0.052 + v * 0.044 - 0.014 * np.abs(u - 0.5)
                x = (u - 0.5) * (0.080 + 0.008 * k)
                return spine_rays(x, x * 2.5, z, -1.0)
            out.append(patch(surf, seg, 7 if detail == 0 else 5, 3, 0.020, 0.008, "armour", wf, reach=0.30))
    return out


def number_panel(jersey):
    def rays(u, v):
        x = (0.5 - u) * 0.21
        z = 1.268 + v * 0.130
        return spine_rays(x * 0.8, x * 1.2, z, -1.0)
    p = patch(jersey.smooth, rays, 9, 7, 0.0195, 0.0, "number_panel", BODY.weight_fn("upper"), reach=0.30)
    uu, vv = np.meshgrid(np.linspace(0, 1, 9), np.linspace(0, 1, 7))
    coords = np.stack([uu.ravel(), vv.ravel()], axis=1)
    p.uvs = [coords[f] for f in p.faces]
    return p


def shoulder_caps(jersey, detail):
    surf, wf = jersey.smooth, BODY.weight_fn("upper")
    nu, nv = [(17, 13), (8, 6), (5, 4)][detail]
    out = []
    for s in (-1, 1):
        def rays(u, v, s=s, inner=0.165, outer=0.292, spread=1.0):
            x = inner + u * (outer - inner)
            ang = (v - 0.5) * 2 * (1.20 - 0.50 * u) * spread
            o = np.stack([s * x, np.full_like(x, 0.012), np.full_like(x, HAND_Z - 0.01)], axis=1)
            d = np.stack([s * (0.30 - 0.55 * (1 - u)) * np.ones_like(x), np.sin(ang), np.cos(ang)], axis=1)
            return o, d
        out.append(patch(surf, rays, nu, nv, 0.008, 0.006, "armour", wf, crown=0.008, reach=0.2))
        if detail < 2:
            def ridge(u, v, s=s):
                return rays(u * 0.9 + 0.05, 0.5 + (v - 0.5) * 0.30, s)
            out.append(patch(surf, ridge, nu, 3, 0.017, 0.007, "armour", wf, crown=0.008, reach=0.2))

            def lower_edge(u, v, s=s):
                return rays(u, v, s, 0.292, 0.330, 0.7)
            out.append(patch(surf, lower_edge, 4, nv, 0.006, 0.004, "armour", wf, reach=0.2))
    return out


def armour_straps(jersey, detail):
    surf, wf = jersey.smooth, BODY.weight_fn("upper")
    out = []
    n = [21, 9, 5][detail]
    for s in (-1, 1):
        # Over the shoulder.
        def over(u, v, s=s):
            ang = (u - 0.5) * 2.5
            x = s * (0.095 + (v - 0.5) * 0.040)
            o = np.stack([x, axis_y(np.full_like(x, 1.36)), np.full_like(x, 1.36)], axis=1)
            d = np.stack([np.zeros_like(x), np.sin(ang), np.cos(ang)], axis=1)
            return o, d
        out.append(patch(surf, over, n, 3, 0.0065, 0.004, "armour", wf, reach=0.22))

        # Under the arm, front to back.
        def flank(u, v, s=s):
            ang = 0.70 + u * 1.75
            z = 1.245 + (v - 0.5) * 0.038 + 0.012 * np.sin(ang)
            o = np.stack([np.zeros_like(u), axis_y(z), z], axis=1)
            d = np.stack([s * np.sin(ang), np.cos(ang), np.zeros_like(u)], axis=1)
            return o, d
        out.append(patch(surf, flank, n, 3, 0.006, 0.004, "rubber", wf, reach=0.30))
        if detail < 2:
            at = radial(surf, (0, axis_y(1.255), 1.255), (s, 0.15, 0), 0.010, reach=0.25)
            out.append(slab(at, (0.034, 0.008, 0.028), "metal", wf, frame_from((s, 0.15, 0))))

    # Kidney belt round the waist.
    def belt(u, v):
        ang = u * 2 * math.pi
        z = 1.130 + (v - 0.5) * 0.055
        o = np.stack([np.zeros_like(u), axis_y(z), z], axis=1)
        d = np.stack([np.sin(ang), np.cos(ang), np.zeros_like(u)], axis=1)
        return o, d
    if detail < 2:
        out.append(patch(surf, belt, [64, 30, 12][detail], [5, 3, 3][detail], 0.008, 0.005, "rubber", wf,
                         closed_u=True, reach=0.30, crown=0.002))
        at = radial(surf, (0, axis_y(1.130), 1.130), (0, 1, 0), 0.014, reach=0.25)
        out.append(slab(at, (0.058, 0.008, 0.036), "armour", wf))
    return out


def collar(jersey, trousers, gloves_, detail):
    """Thick edges at the neck, cuffs, waist and boot."""
    ju, tl = BODY.weight_fn("upper"), BODY.weight_fn("lower")
    sides = [8, 5, 3][detail]
    out = hems(jersey, 0.0055, lambda c: "jersey_accent", ju, [56, 24, 12][detail], sides)
    # The bottom of the jersey is tucked in, so it gets no edge.
    out = [p for p in out if p.verts[:, 2].mean() > 1.2]
    if detail < 2:
        for g in gloves_:
            out += hems(g, 0.0032, lambda c: "rubber", BODY.weight_fn("hands"), [32, 14, 8][detail], sides)
    return out


def person(detail):
    out = []
    v, faces = BODY.verts, BODY.faces
    eye_z = BODY.eyes[0][2]

    def seen(p, n):
        neck = (p[:, 2] > 1.47) & (p[:, 2] < eye_z - 0.085) & (np.abs(p[:, 0]) < 0.10)
        face = (np.abs(p[:, 2] - eye_z + 0.015) < 0.075) & (p[:, 1] > HC[1] + 0.035) & (np.abs(p[:, 0]) < 0.085)
        return neck | face | ((p[:, 2] >= eye_z - 0.085) & (p[:, 2] < eye_z - 0.05) & (p[:, 1] > HC[1])
                              & (np.abs(p[:, 0]) < 0.085))
    _used, sv, sf = submesh(v, BODY.select(seen))
    sv, sf = decimate(sv, sf, [4200, 1100, 250][detail])
    piece = Piece(sv, sf, "skin", BODY.weight_fn("neck"), smooth_angle=75.0)
    piece.uvs = box_uvs(sv, sf)
    x = np.abs(sv[:, 0])
    ex = abs(BODY.eyes[0][0])
    brow = gauss(sv[:, 2], eye_z + 0.021 - 3.0 * (x - ex) ** 2, 0.0038) * smooth01(0.006, 0.016, x) * smooth01(0.064, 0.052, x)
    brow *= smooth01(HC[1] + 0.06, HC[1] + 0.08, sv[:, 1])
    lash = gauss(sv[:, 2], eye_z + 0.006, 0.0030) * gauss(x, ex, 0.012)
    shade = (1.0 - 0.70 * brow) * (1.0 - 0.35 * lash) * (0.93 + 0.07 * vnoise(sv, 90.0))
    # Shaded by the chin guard above and the collar below.
    piece.shade = shade * (1.0 - 0.28 * gauss(sv[:, 2], 1.60, 0.045))
    piece.use_ao = False
    out.append(piece)
    if detail == 2:
        return out
    for eye_faces, centre in zip(BODY.eye_faces, (BASE_EYES[0], BASE_EYES[1])):
        _u, ev, ef = submesh(BODY.eye_verts, eye_faces)
        eye = Piece(ev, ef, "eyes", w_bone("Head"), smooth_angle=80.0)
        eye.uvs = box_uvs(ev, ef)
        d = unit(ev - centre)
        angle = np.arccos(np.clip(d[:, 1], -1, 1))
        eye.shade = np.where(angle < 0.14, 0.05, np.where(angle < 0.46, 0.20, 0.82))
        eye.use_ao = False
        out.append(eye)
        # Iris and pupil: a shallow cap on the front of the eyeball.
        front = ev[:, 1].max()
        mid = (ev.max(axis=0) + ev.min(axis=0)) * 0.5
        for radius, depth, tone in ((0.0062, 0.0004, 0.16), (0.0026, 0.0009, 0.02)):
            a = np.linspace(0, 2 * math.pi, 12 if detail == 0 else 6, endpoint=False)
            ring = np.stack([mid[0] + radius * np.cos(a), np.full_like(a, front + depth - 0.0006),
                             mid[2] + radius * np.sin(a)], axis=1)
            verts = np.vstack([ring, [mid[0], front + depth, mid[2]]])
            cap = [[(i + 1) % len(a), i, len(a)] for i in range(len(a))]
            iris = Piece(verts, cap, "eyes", w_bone("Head"), smooth_angle=80.0)
            iris.uvs = box_uvs(verts, cap)
            iris.shade = np.full(len(verts), tone)
            iris.use_ao = False
            out.append(iris)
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
        out.append(patch(surf, rays, nu, nv, 0.009, 0.006, "armour", wf, crown=0.008, reach=0.14))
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
    nu, nv = [(19, 25), (8, 11), (5, 6)][detail]
    out = []

    def around(s, z, ang):
        cx, cy = leg_centre(z)
        o = np.stack([s * cx, cy, z], axis=1)
        d = np.stack([np.sin(ang), np.cos(ang), np.zeros_like(z)], axis=1)
        return o, d
    for s in (-1, 1):
        def rays(u, v, s=s, lo=BOOT_TOP - 0.01, hi=KNEE_Z + 0.095, spread=1.0):
            z = lo + v * (hi - lo)
            half = (0.72 + 0.55 * np.exp(-((z - KNEE_Z) / 0.055) ** 2)
                    - 0.30 * np.clip((z - KNEE_Z - 0.05) / 0.04, 0, 1)) * spread
            return around(s, z, (u - 0.5) * 2 * half)
        out.append(patch(surf, rays, nu, nv, 0.010, 0.007, "armour", wf, crown=0.008, reach=0.13))
        if detail < 2:
            def cap(u, v, s=s):
                return rays(u, v, s, KNEE_Z - 0.038, KNEE_Z + 0.048, 0.55)
            out.append(patch(surf, cap, 11, 11, 0.022, 0.009, "trousers_accent", wf, crown=0.008, reach=0.13))
            for k in range(2):
                def rib(u, v, s=s, k=k):
                    return rays(u, v, s, KNEE_Z - 0.078 + 0.026 * k, KNEE_Z - 0.064 + 0.026 * k, 0.60)
                out.append(patch(surf, rib, 9, 3, 0.019, 0.007, "armour", wf, reach=0.13))
        for z0 in (KNEE_Z - 0.060, KNEE_Z + 0.068):
            def strap(u, v, s=s, z0=z0):
                return around(s, z0 + (v - 0.5) * 0.026, u * 2 * math.pi)
            out.append(patch(surf, strap, [36, 16, 8][detail], 2 if detail else 3, 0.004, 0.0035, "rubber", wf,
                             closed_u=True, reach=0.13))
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
        n = [40, 20, 10][detail]
        ang = np.linspace(0, 2 * math.pi, n, endpoint=False)
        y = mid + length * np.sign(np.cos(ang)) * np.abs(np.cos(ang)) ** 0.8
        cx = np.interp(y, ys, xs_mid)
        half = np.interp(y, ys, halves) + 0.004
        x = cx + half * np.sign(np.sin(ang)) * np.abs(np.sin(ang)) ** 0.6
        rings = []
        for z, grow in ((0.0, -0.006), (0.006, 0.0), (0.030, 0.0015), (0.042, -0.008)):
            rings.append(np.stack([s * (cx + (x - cx) * (1 + grow / 0.06)), mid + (y - mid) * (1 + grow / 0.16),
                                   np.full(n, z)], axis=1))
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
        out.append(round_boot(0.275, 0.280, 0.0085, 0.007, "boots", arc=(-0.80, 0.80), crown=0.007,
                              nu=[11, 7, 5][detail], nv=[17, 8, 4][detail]))
        if detail < 2:
            out.append(round_boot(0.21, 0.17, 0.006, 0.005, "boots", arc=(math.pi - 0.75, math.pi + 0.75),
                                  crown=0.004, nu=9, nv=8))
            # Toe cap and instep strap, wrapped round the foot.
            for y0, depth, off, mat in ((toe - 0.050, 0.055, 0.005, "boots"), (mid + 0.010, 0.026, 0.008, "rubber")):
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
    painted = lambda c: np.linalg.norm(c - HC, axis=1) > 0.1
    if detail < 2:
        planes = [(HC + (0, 0, -0.062), (0, 0.42, 1), painted), (HC + (0, 0, -0.028), (0, 0.42, 1), painted),
                  (HC + (0.026, 0, 0), (1, 0, 0), painted), (HC + (-0.026, 0, 0), (1, 0, 0), painted),
                  (HC + (0, 0, -0.085), (0, 0, 1), painted)]
        verts, out_faces, mats = cut(verts, out_faces, planes, mats)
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
    "goggle_lens": ((0.34, 0.45, 0.58), 0.05, 0.55, None),
    "jersey": ((0.76, 0.14, 0.08), 0.82, 0.0, "knit"),
    "jersey_accent": ((0.88, 0.88, 0.85), 0.80, 0.0, "knit"),
    "armour": ((0.09, 0.09, 0.10), 0.38, 0.0, None),
    "trousers": ((0.14, 0.15, 0.17), 0.70, 0.0, "ripstop"),
    "trousers_accent": ((0.72, 0.13, 0.08), 0.68, 0.0, "ripstop"),
    "gloves": ((0.12, 0.12, 0.13), 0.68, 0.0, "twill"),
    "boots": ((0.30, 0.31, 0.33), 0.45, 0.0, None),
    "rubber": ((0.045, 0.045, 0.05), 0.72, 0.0, None),
    "metal": ((0.62, 0.63, 0.65), 0.36, 0.9, None),
    "number_panel": ((0.95, 0.95, 0.95), 0.75, 0.0, None),
    "skin": ((0.45, 0.29, 0.20), 0.52, 0.0, "pores"),
    "eyes": ((0.86, 0.83, 0.80), 0.12, 0.0, None),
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
        for c in (x, y):
            h = h + 0.5 * np.exp(-(((c * 16) % 1.0 - 0.5) / 0.09) ** 2)
        strength = 0.40
    else:
        h = value_noise2(x, y, 64, 3) + 0.6 * value_noise2(x, y, 128, 5)
        strength = 0.30
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5 * size / 64 / 6.0
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5 * size / 64 / 6.0
    nrm = unit(np.stack([-dx * strength * 3, -dy * strength * 3, np.ones_like(h)], axis=-1))
    return packed_image("weave_" + kind, nrm * 0.5 + 0.5)


def skin_roughness(size=256):
    y, x = np.mgrid[0:size, 0:size] / size
    r = 0.52 + 0.20 * (value_noise2(x, y, 7, 11) - 0.5) + 0.12 * (value_noise2(x, y, 40, 13) - 0.5)
    return packed_image("skin_roughness", np.stack([r, r, np.zeros_like(r)], axis=-1))


def make_materials():
    weaves = {k: weave_normal(k) for k in ("knit", "ripstop", "twill", "pores")}
    rough_map = skin_roughness()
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
        if name == "skin":
            tex = nodes.new("ShaderNodeTexImage")
            tex.image = rough_map
            split = nodes.new("ShaderNodeSeparateColor")
            links.new(tex.outputs["Color"], split.inputs["Color"])
            links.new(split.outputs["Green"], bsdf.inputs["Roughness"])
        if name == "goggle_lens":
            bsdf.inputs["Alpha"].default_value = 0.55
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
    m = smooth01(0.34, 0.02, z) * 1.0
    m += gauss(z, KNEE_Z, 0.10) * smooth01(-0.02, 0.05, y) * 0.85
    m += gauss(z, 0.91, 0.085) * smooth01(-0.03, -0.10, y) * 0.8
    m += gauss(x, ELBOW_X + 0.015, 0.075) * smooth01(0.01, -0.04, y) * (z > 1.3) * 0.75
    m += gauss(z, 0.74, 0.20) * smooth01(0.02, 0.08, y) * 0.3
    m += gauss(z, 1.60, 0.035) * smooth01(0.10, 0.17, y) * 0.35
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


def assemble(name, pieces, mats, arm_ob, target, shapes):
    order = [m for m in MATERIALS if any(m in p.mats for p in pieces)]
    verts, faces, face_mat, uvs, shade, weights, vert_mat = [], [], [], [], [], [], []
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
    me.uv_layers.new(name="Dirt").data.foreach_set("uv", second.ravel())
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

    ob.parent = arm_ob
    mod = ob.modifiers.new("skin", "ARMATURE")
    mod.object = arm_ob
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
    boot = SdfGarment(field, (-0.24, -0.16, 0.01), (0.24, 0.25, BOOT_TOP + 0.02), 0.005)
    helmet_proxy = helmet_shell(1)
    occ_v = [jersey.verts, trousers.verts, boot.surface.v, helmet_proxy.verts, BODY.verts]
    occ_f = [jersey.faces, trousers.faces, boot.surface.tri, helmet_proxy.faces, BODY.faces]
    offset, faces = 0, []
    for v, f in zip(occ_v, occ_f):
        faces += [[int(i) + offset for i in face] for face in f]
        offset += len(v)
    BODY_OCCLUDER = Surface(np.concatenate(occ_v), faces)

    for detail in range(3):
        print("level", detail)
        pieces = boots(boot, field, outline, shaft, detail) + gloves(glove_cloth, detail)
        pieces.append(helmet_shell(detail))
        pieces += helmet_details(detail) + goggles(detail)
        pieces += chest_plate(jersey, detail, False) + chest_plate(jersey, detail, True)
        pieces += shoulder_caps(jersey, detail) + armour_straps(jersey, detail)
        pieces += collar(jersey, trousers, glove_cloth, detail) + person(detail)
        pieces += elbow_guards(jersey, detail) + knee_guards(trousers, detail)
        if detail < 2:
            pieces += seams(jersey, trousers, detail)
        pieces.append(number_panel(jersey))
        cloth = share_budget(pieces, jersey, trousers, detail)
        pieces += cloth
        assemble("Rider_LOD%d" % detail, pieces, mats, arm_ob, int(TARGETS[detail] * 0.985), detail < 2)

    bpy.ops.export_scene.gltf(
        filepath=OUT, export_format="GLB", export_yup=True, export_apply=False,
        export_skins=True, export_animations=False, export_morph=True, export_morph_normal=True,
        export_try_sparse_sk=True, export_vertex_color="ACTIVE", export_all_vertex_colors=False,
        export_tangents=True, export_texcoords=True, export_image_format="AUTO", export_def_bones=False)
    print("wrote", OUT, os.path.getsize(OUT))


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

    def __init__(self, sdf, lo, hi, voxel):
        v, f = surface_nets(sdf, lo, hi, voxel)
        edges = np.concatenate([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 3]], f[:, [3, 0]]])
        deg = np.bincount(edges[:, 0], minlength=len(v)) + np.bincount(edges[:, 1], minlength=len(v))
        for _ in range(3):
            acc = np.zeros_like(v)
            np.add.at(acc, edges[:, 0], v[edges[:, 1]])
            np.add.at(acc, edges[:, 1], v[edges[:, 0]])
            v = v + 0.6 * (acc / deg[:, None] - v)
        self.verts, self.faces, self.folds = v, f, no_folds
        self.surface = Surface(v, f)

    def level(self, target):
        return decimate(self.verts, self.faces, target)


def triangle_count(pieces):
    return sum(len(f) - 2 for p in pieces for f in p.faces)


def reduce_piece(p, ratio):
    """Cuts down a part of one colour. Colour borders never move, so panels stay straight."""
    if len(set(p.mats)) != 1 or triangle_count([p]) < 24 or p.mats[0] in ("number_panel", "eyes"):
        return
    v, f = decimate(p.verts, p.faces, max(12, int(triangle_count([p]) * ratio)))
    old = p.verts
    near = np.array([np.argmin(((old - q) ** 2).sum(axis=1)) for q in v])
    p.verts, p.faces, p.mats = v, f, [p.mats[0]] * len(f)
    p.weights, p.shade = p.weights[near], p.shade[near]
    p.uvs = box_uvs(v, f)


def share_budget(pieces, jersey, trousers, detail):
    """Gives the cloth what the hard gear leaves, trimming the gear first if it takes too much."""
    total = int(TARGETS[detail] * 0.982)
    least = [18000, 4200, 900][detail]
    for _ in range(3):
        hard = triangle_count(pieces)
        if hard <= total - least:
            break
        single = triangle_count([p for p in pieces if len(set(p.mats)) == 1])
        ratio = max(0.15, (total - least - (hard - single)) / single)
        for p in pieces:
            reduce_piece(p, ratio)
    spare = total - triangle_count(pieces)
    print("  hard gear", triangle_count(pieces), "cloth budget", spare)
    ask = 0.92
    while True:
        cloth = [
            garment_piece(jersey, int(spare * ask * 0.63), panel_jersey, BODY.weight_fn("upper"), upper_axis, detail),
            garment_piece(trousers, int(spare * ask * 0.37), panel_trousers, BODY.weight_fn("lower"), lower_axis,
                          detail)]
        if triangle_count(cloth) <= spare or ask < 0.5:
            return cloth
        ask -= 0.07


main()
