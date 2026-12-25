"""General tools for building an animal from nothing: an implicit surface of blended masses, its
mesh, small closed parts, noise, and texture baking. Nothing here knows which animal it is making.

Axes while building (Blender's): +X the animal's right, +Y forward, +Z up. The .glb comes out with
-Z forward, as Godot wants it."""
import math

import numpy as np


# ---- the implicit surface ----------------------------------------------------------------------

class Mass:
    """One muscle or bone mass. Given for the right side only (x >= 0): the body is evaluated at |x|,
    so it is symmetrical by construction."""

    def __init__(self, bone, k, sub=False):
        self.bone, self.k, self.sub = bone, k, sub


class Ell(Mass):
    """An ellipsoid, its long axis turned by `tilt` radians in the side view."""

    def __init__(self, bone, centre, radii, tilt=0.0, k=0.05, sub=False):
        super().__init__(bone, k, sub)
        self.c, self.r, self.tilt = np.array(centre, float), np.array(radii, float), tilt

    def dist(self, x, y, z):
        px, py, pz = x - self.c[0], y - self.c[1], z - self.c[2]
        if self.tilt:
            c, s = math.cos(self.tilt), math.sin(self.tilt)
            py, pz = py * c + pz * s, -py * s + pz * c
        rx, ry, rz = self.r
        k0 = np.sqrt((px / rx) ** 2 + (py / ry) ** 2 + (pz / rz) ** 2)
        k1 = np.sqrt((px / rx ** 2) ** 2 + (py / ry ** 2) ** 2 + (pz / rz ** 2) ** 2)
        return k0 * (k0 - 1.0) / np.maximum(k1, 1e-9)

    def box(self):
        r = self.r.max()
        return self.c - r, self.c + r


class Cone(Mass):
    """A capsule with a radius at each end. `flat` narrows it across the body."""

    def __init__(self, bone, a, b, ra, rb, flat=1.0, k=0.03, sub=False):
        super().__init__(bone, k, sub)
        self.a, self.b = np.array(a, float), np.array(b, float)
        self.ra, self.rb, self.flat = ra, rb, flat

    def dist(self, x, y, z):
        a, b = self.a, self.b
        x = a[0] + (x - a[0]) / self.flat
        ba = np.array([(b[0] - a[0]) / self.flat, b[1] - a[1], b[2] - a[2]])
        l2 = float(ba @ ba)
        rr = self.ra - self.rb
        a2 = l2 - rr * rr
        il2 = 1.0 / l2
        px, py, pz = x - a[0], y - a[1], z - a[2]
        along = px * ba[0] + py * ba[1] + pz * ba[2]
        zz = along - l2
        qx, qy, qz = px * l2 - ba[0] * along, py * l2 - ba[1] * along, pz * l2 - ba[2] * along
        x2 = qx * qx + qy * qy + qz * qz
        y2 = along * along * l2
        z2 = zz * zz * l2
        k = math.copysign(1.0, rr) * rr * rr * x2
        d = (np.sqrt(np.maximum(x2 * a2 * il2, 0.0)) + along * rr) * il2 - self.ra
        d = np.where(np.sign(zz) * a2 * z2 > k, np.sqrt(x2 + z2) * il2 - self.rb, d)
        d = np.where(np.sign(along) * a2 * y2 < k, np.sqrt(x2 + y2) * il2 - self.ra, d)
        return d * min(1.0, 0.5 + 0.5 * self.flat)

    def box(self):
        r = max(self.ra, self.rb)
        return np.minimum(self.a, self.b) - r, np.maximum(self.a, self.b) + r


def smin(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
    return b + (a - b) * h - k * h * (1.0 - h)


def distance(points, masses):
    """The masses' surface function at points (n, 3): negative inside. Each mass is asked only near it."""
    x, y, z = np.abs(points[:, 0]), points[:, 1], points[:, 2]
    out = np.full(len(points), 0.5)
    for m in masses:
        lo, hi = m.box()
        pad = m.k + 0.10
        at = np.nonzero((x > lo[0] - pad) & (x < hi[0] + pad) & (y > lo[1] - pad) & (y < hi[1] + pad) & (z > lo[2] - pad) & (z < hi[2] + pad))[0]
        if not len(at):
            continue
        d = m.dist(x[at], y[at], z[at])
        out[at] = -smin(-out[at], d, m.k) if m.sub else smin(out[at], d, m.k)
    return out


def slope(points, masses, e=0.0012):
    """Which way out is, from the surface function: finer than any mesh made of it."""
    out = np.zeros_like(points)
    for way in ((1, -1, -1), (-1, -1, 1), (-1, 1, -1), (1, 1, 1)):
        w = np.array(way, float)
        out += w * distance(points + w * e, masses)[:, None]
    return out / np.maximum(np.linalg.norm(out, axis=1), 1e-9)[:, None]


def hollow(points, normal, masses):
    """0..1: how open to the sky a place is; small in folds, between toes, in corners."""
    out = np.ones(len(points))
    for h, weight in ((0.006, 0.35), (0.018, 0.45), (0.050, 0.45)):
        out *= 1.0 - weight * np.clip(1.0 - distance(points + normal * h, masses) / h, 0.0, 1.0)
    return out


def field(masses, low, high, step):
    """Signed distance on a grid, negative inside. Only x >= 0 is computed and then mirrored."""
    nx = int(math.ceil(high[0] / step))
    xs = (np.arange(nx) + 0.5) * step
    ys = np.arange(low[1], high[1] + step, step)
    zs = np.arange(low[2], high[2] + step, step)
    out = np.full((nx, len(ys), len(zs)), 0.5, dtype=np.float32)
    for m in masses:
        lo, hi = m.box()
        pad = m.k + 2 * step
        cut = []
        for axis, line in enumerate((xs, ys, zs)):
            i0 = int(np.searchsorted(line, lo[axis] - pad))
            i1 = int(np.searchsorted(line, hi[axis] + pad))
            if axis == 0 and lo[0] - pad <= 0:
                i0 = 0
            cut.append(slice(i0, max(i1, i0)))
        gx, gy, gz = np.meshgrid(xs[cut[0]], ys[cut[1]], zs[cut[2]], indexing="ij", sparse=True)
        d = m.dist(gx, gy, gz).astype(np.float32)
        view = out[tuple(cut)]
        if m.sub:
            out[tuple(cut)] = -smin(-view, d, m.k)
        else:
            out[tuple(cut)] = smin(view, d, m.k)
    full = np.concatenate([out[::-1], out], axis=0)
    origin = np.array([-(nx - 0.5) * step, low[1], low[2]])
    return full, origin


# six tetrahedra round one diagonal of a cube
_CORNERS = np.array([(0, 0, 0), (1, 0, 0), (1, 1, 0), (0, 1, 0), (0, 0, 1), (1, 0, 1), (1, 1, 1), (0, 1, 1)])
_TETS = [(0, 5, 1, 6), (0, 1, 2, 6), (0, 2, 3, 6), (0, 3, 7, 6), (0, 7, 4, 6), (0, 4, 5, 6)]


def mesh_field(f, origin, step):
    """Marching tetrahedra: a closed manifold surface at f = 0."""
    f = np.where(np.abs(f) < 1e-6, 1e-6, f)
    nx, ny, nz = f.shape
    inside = f < 0
    cnt = np.zeros((nx - 1, ny - 1, nz - 1), dtype=np.int8)
    for c in _CORNERS:
        cnt += inside[c[0]:nx - 1 + c[0], c[1]:ny - 1 + c[1], c[2]:nz - 1 + c[2]]
    cubes = np.argwhere((cnt > 0) & (cnt < 8))
    flat = f.ravel()
    ids = np.stack([((cubes[:, 0] + c[0]) * ny + cubes[:, 1] + c[1]) * nz + cubes[:, 2] + c[2] for c in _CORNERS], 1)
    tris, outward = [], []

    def point_of(i):
        return np.stack([i // (ny * nz), (i // nz) % ny, i % nz], 1).astype(np.float64)

    for tet in _TETS:
        t = ids[:, tet]
        neg = flat[t] < 0
        code = neg[:, 0] * 1 + neg[:, 1] * 2 + neg[:, 2] * 4 + neg[:, 3] * 8
        for case in range(1, 15):
            rows = t[code == case]
            if not len(rows):
                continue
            ins = [i for i in range(4) if case >> i & 1]
            outs = [i for i in range(4) if not case >> i & 1]
            if len(ins) == 1:
                found = [[(ins[0], o) for o in outs]]
            elif len(outs) == 1:
                found = [[(i, outs[0]) for i in ins]]
            else:
                a, b = ins
                c, d = outs
                found = [[(a, c), (a, d), (b, d)], [(a, c), (b, d), (b, c)]]
            way = sum(point_of(rows[:, o]) for o in outs) / len(outs) - sum(point_of(rows[:, i]) for i in ins) / len(ins)
            for tri in found:
                tris.append(np.stack([np.stack([rows[:, i], rows[:, j]], 1) for i, j in tri], 1))
                outward.append(way)
    edges = np.concatenate(tris)  # (triangles, 3, 2)
    outward = np.concatenate(outward)
    edges.sort(axis=2)
    keys = edges[..., 0].astype(np.int64) * flat.size + edges[..., 1]
    unique, faces = np.unique(keys, return_inverse=True)
    faces = faces.reshape(-1, 3)
    a, b = unique // flat.size, unique % flat.size
    fa, fb = flat[a].astype(np.float64), flat[b].astype(np.float64)
    t = np.clip(fa / (fa - fb), 0.02, 0.98)[:, None]
    pa, pb = point_of(a), point_of(b)
    verts = pa + (pb - pa) * t
    n = np.cross(verts[faces[:, 1]] - verts[faces[:, 0]], verts[faces[:, 2]] - verts[faces[:, 0]])
    wrong = np.einsum("ij,ij->i", n, outward) < 0
    faces[wrong] = faces[wrong][:, ::-1]
    return verts * step + origin, faces


def adjacency(faces):
    e = np.concatenate([faces[:, [0, 1]], faces[:, [1, 2]], faces[:, [2, 0]]])
    return np.concatenate([e, e[:, ::-1]])


def relax(values, pairs, rounds, amount):
    """Moves each row toward the mean of its neighbours. A negative second amount (Taubin) keeps size."""
    count = np.bincount(pairs[:, 0], minlength=len(values)).astype(float)[:, None]
    for r in range(rounds):
        total = np.zeros_like(values)
        for c in range(values.shape[1]):
            total[:, c] = np.bincount(pairs[:, 0], weights=values[pairs[:, 1], c], minlength=len(values))
        a = amount if not isinstance(amount, tuple) else amount[r % 2]
        values = values + a * (total / np.maximum(count, 1) - values)
    return values


def largest_shell(verts, faces):
    parent = np.arange(len(verts))
    pairs = adjacency(faces)
    while True:
        low = parent.copy()
        np.minimum.at(low, pairs[:, 0], parent[pairs[:, 1]])
        low = low[low]
        if np.array_equal(low, parent):
            break
        parent = low
    labels, counts = np.unique(parent, return_counts=True)
    keep = parent == labels[counts.argmax()]
    index = np.cumsum(keep) - 1
    return verts[keep], index[faces[keep[faces[:, 0]]]]


# ---- small closed parts ------------------------------------------------------------------------

def loft(rings, cap_start=True, cap_end=True):
    """A closed tube through rings of equal size, each given going anticlockwise seen from the end."""
    n = len(rings[0])
    verts = np.concatenate(rings)
    faces = []
    for r in range(len(rings) - 1):
        for i in range(n):
            a, b = r * n + i, r * n + (i + 1) % n
            c, d = a + n, b + n
            faces += [(a, b, d), (a, d, c)]
    for on, ring, flip in ((cap_start, 0, True), (cap_end, len(rings) - 1, False)):
        if not on:
            continue
        mid = len(verts)
        verts = np.concatenate([verts, rings[ring].mean(0)[None]])
        for i in range(n):
            a, b = ring * n + i, ring * n + (i + 1) % n
            faces.append((b, a, mid) if flip else (a, b, mid))
    faces = np.array(faces)
    # whichever way the rings ran, make it face out
    tri = verts[faces] - verts.mean(0)
    if np.einsum("ij,ij->i", tri[:, 0], np.cross(tri[:, 1], tri[:, 2])).sum() < 0:
        faces = faces[:, ::-1]
    return verts, faces


def ring(centre, u, v, ru, rv, n, phase=0.0):
    a = np.arange(n) * 2 * math.pi / n + phase
    return np.array(centre) + np.outer(np.cos(a) * ru, u) + np.outer(np.sin(a) * rv, v)


def sphere(centre, radius, n=10, rows=7):
    c = np.array(centre, float)
    rings = []
    for j in range(1, rows):
        a = math.pi * j / rows
        rings.append(ring(c + (0, 0, -math.cos(a) * radius), (1, 0, 0), (0, 1, 0),
                          math.sin(a) * radius, math.sin(a) * radius, n))
    return loft(rings)


# ---- noise -------------------------------------------------------------------------------------

def noise(p, seed=0):
    """Smooth value noise in -1..1 at points (n, 3)."""
    i = np.floor(p).astype(np.int64)
    f = p - i
    f = f * f * (3 - 2 * f)
    out = 0.0
    for c in _CORNERS:
        q = i + c
        h = (q[:, 0] * 73856093) ^ (q[:, 1] * 19349663) ^ (q[:, 2] * 83492791) ^ (seed * 2654435761)
        h = (h ^ (h >> 13)) * 1274126177
        h = ((h ^ (h >> 16)) & 0xFFFFFF) / float(0xFFFFFF)
        w = np.where(c[0], f[:, 0], 1 - f[:, 0]) * np.where(c[1], f[:, 1], 1 - f[:, 1]) * np.where(c[2], f[:, 2], 1 - f[:, 2])
        out = out + h * w
    return out * 2 - 1


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def segment_distance(p, a, b):
    """Distance from points (n, k) to the segment ab, and how far along it (0..1)."""
    ab = b - a
    t = np.clip((p - a) @ ab / float(ab @ ab), 0.0, 1.0)
    return np.linalg.norm(p - a - t[:, None] * ab, axis=1), t


def polyline(p, points):
    """Distance from points (n, k) to a polyline, and the share of its length (0..1) at the nearest place."""
    points = np.asarray(points, float)
    lengths = np.linalg.norm(np.diff(points, axis=0), axis=1)
    total = lengths.sum()
    best = np.full(len(p), 1e9)
    along = np.zeros(len(p))
    done = 0.0
    for a, b, length in zip(points[:-1], points[1:], lengths):
        d, t = segment_distance(p, a, b)
        near = d < best
        best = np.where(near, d, best)
        along = np.where(near, (done + t * length) / total, along)
        done += length
    return best, along


# ---- baking ------------------------------------------------------------------------------------

def rasterise(uv, attributes, size):
    """uv: (triangles, 3, 2) in 0..1, v up. attributes: (triangles, 3, k). Gives the texels covered
    (flat indices, image rows from the top) and the attributes there."""
    w, h = size
    where, values = [], []
    pts = np.empty_like(uv)
    pts[..., 0] = uv[..., 0] * w - 0.5
    pts[..., 1] = (1.0 - uv[..., 1]) * h - 0.5
    for t in range(len(pts)):
        a, b, c = pts[t]
        x0, y0 = np.floor(np.minimum(np.minimum(a, b), c)).astype(int)
        x1, y1 = np.ceil(np.maximum(np.maximum(a, b), c)).astype(int)
        x0, y0, x1, y1 = max(x0, 0), max(y0, 0), min(x1, w - 1), min(y1, h - 1)
        if x1 < x0 or y1 < y0:
            continue
        gx, gy = np.meshgrid(np.arange(x0, x1 + 1), np.arange(y0, y1 + 1))
        area = (b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1])
        if abs(area) < 1e-9:
            continue
        v = ((gx - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (gy - a[1])) / area
        u = ((b[0] - a[0]) * (gy - a[1]) - (gx - a[0]) * (b[1] - a[1])) / area
        on = (u >= -0.02) & (v >= -0.02) & (u + v <= 1.02)
        if not on.any():
            continue
        bary = np.stack([1 - u[on] - v[on], v[on], u[on]], 1)
        where.append(gy[on] * w + gx[on])
        values.append(bary @ attributes[t])
    where = np.concatenate(where)
    values = np.concatenate(values)
    where, first = np.unique(where, return_index=True)
    return where, values[first]


def bleed(image, covered, rounds):
    """Spreads painted texels outward so that seams and smaller mipmaps find the right colour."""
    image, covered = image.copy(), covered.copy()
    for _ in range(rounds):
        total = np.zeros_like(image)
        count = np.zeros(covered.shape, np.float32)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            c = np.roll(covered, (dy, dx), (0, 1))
            total += np.roll(image, (dy, dx), (0, 1)) * c[..., None]
            count += c
        new = ~covered & (count > 0)
        image[new] = total[new] / count[new][:, None]
        covered |= new
    return image
