"""Small mesh kit for the boda bodas. Godot axes throughout: +X right, +Y up, -Z forward."""
import math

import bmesh
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

# Palette slots: the game colours each per variant (BodaMeshes.palette). Slot 0 shows the atlas as it is.
(PLAIN, PAINT, ACCENT, SEAT, PIPING, SHIRT, TROUSERS, SHOES, HELMET, VEST, SKIN, P_TOP, P_BOTTOM, P_SHOES,
 P_HELMET, P_SKIN, LOAD, CANOPY, MUFFS, HAIR, P_HAIR, PLATE, SAYING) = range(23)
# Lamps: 0 none, 1 head, 2 tail or brake, 3 left, 4 right.
HEAD, TAIL, LEFT, RIGHT = 1, 2, 3, 4


def V(*a):
    return Vector(a)


class Part:
    def __init__(self, lod=0):
        self.lod = lod
        self.verts = []
        self.faces = []  # (ids, tile, slot, lamp, uvs, tint, material)

    def seg(self, n):
        """Segments round something, fewer further off."""
        return max(3, int(round(n * (1.0, 0.36, 0.25)[self.lod])))

    def face(self, pts, tile, slot=PLAIN, lamp=0, uvs=None, tint=None, mat="body"):
        base = len(self.verts)
        self.verts += [Vector(p) for p in pts]
        self.faces.append((list(range(base, base + len(pts))), tile, slot, lamp, uvs, tint, mat))

    def add(self, verts, faces, tile, slot=PLAIN, lamp=0, uvs=None, tints=None, mat="body"):
        base = len(self.verts)
        self.verts += [Vector(p) for p in verts]
        for k, f in enumerate(faces):
            t = tile[k] if isinstance(tile, list) else tile
            s = slot[k] if isinstance(slot, list) else slot
            self.faces.append(([base + i for i in f], t, s, lamp, None if uvs is None else uvs[k],
                               None if tints is None else tints[k], mat))

    def extend(self, other, move=None):
        base = len(self.verts)
        self.verts += [v.copy() if move is None else move @ v for v in other.verts]
        self.faces += [([base + i for i in f[0]],) + f[1:] for f in other.faces]

    def mirror_of(self, other):
        base = len(self.verts)
        self.verts += [Vector((-v.x, v.y, v.z)) for v in other.verts]
        for f in other.faces:
            lamp = {LEFT: RIGHT, RIGHT: LEFT}.get(f[3], f[3])
            uvs = None if f[4] is None else f[4][::-1]
            self.faces.append(([base + i for i in f[0][::-1]], f[1], f[2], lamp, uvs, f[5], f[6]))

    def triangles(self):
        return sum(len(f[0]) - 2 for f in self.faces)

    def bounds(self):
        a = np.array([v[:] for v in self.verts])
        return a.min(axis=0), a.max(axis=0)


def _outward(part, faces_from, centre_of):
    """Turns faces added since faces_from so their normals point away from centre_of(face centre)."""
    for k in range(faces_from, len(part.faces)):
        ids = part.faces[k][0]
        p = [part.verts[i] for i in ids]
        n = Vector()
        for i in range(1, len(p) - 1):
            n += (p[i] - p[0]).cross(p[i + 1] - p[0])
        c = sum(p, Vector()) / len(p)
        if n.dot(c - centre_of(c)) < 0:
            f = part.faces[k]
            part.faces[k] = (ids[::-1], f[1], f[2], f[3], None if f[4] is None else f[4][::-1], f[5], f[6])


def loft(part, rings, tile, slot=PLAIN, lamp=0, closed=True, caps=(True, True), uv_box=None, mat="body", flip=False, wound=False):
    """Surface through rings of equal length. uv_box: (u0, v0, u1, v1) stretched once over it (decal)."""
    n, m = len(rings[0]), len(rings)
    base = len(part.verts)
    for r in rings:
        part.verts += [Vector(p) for p in r]
    start = len(part.faces)
    for j in range(m - 1):
        for i in range(n if closed else n - 1):
            ids = [base + j * n + i, base + j * n + (i + 1) % n, base + (j + 1) * n + (i + 1) % n, base + (j + 1) * n + i]
            pts = [part.verts[k] for k in ids]
            keep = []
            for k, p in zip(ids, pts):
                if all((p - part.verts[q]).length > 1e-5 for q in keep):
                    keep.append(k)
            if len(keep) < 3:
                continue
            uvs = None
            if uv_box:
                nn = n if closed else n - 1
                at = [(i / nn, j / (m - 1)), ((i + 1) / nn, j / (m - 1)), ((i + 1) / nn, (j + 1) / (m - 1)),
                      (i / nn, (j + 1) / (m - 1))]
                uvs = [(uv_box[0] + a * (uv_box[2] - uv_box[0]), uv_box[1] + b * (uv_box[3] - uv_box[1])) for a, b in at]
                uvs = [uvs[ids.index(k)] for k in keep]
            part.faces.append((keep, tile, slot, lamp, uvs, None, mat))
    centres = [sum((Vector(p) for p in r), Vector()) / n for r in rings]

    def nearest(c):
        best, where = 1e9, centres[0]
        for a, b in zip(centres, centres[1:]):
            d = b - a
            t = max(0.0, min(1.0, (c - a).dot(d) / max(d.length_squared, 1e-12)))
            q = a + d * t
            if (c - q).length < best:
                best, where = (c - q).length, q
        return where

    if not wound:
        _outward(part, start, nearest)
    if flip:
        for k in range(start, len(part.faces)):
            f = part.faces[k]
            part.faces[k] = (f[0][::-1],) + f[1:]
    if closed:
        for end, on in zip((0, m - 1), caps):
            if not on:
                continue
            at = len(part.faces)
            ids = [base + end * n + i for i in range(n)]
            keep = []
            for k in ids:
                if all((part.verts[k] - part.verts[q]).length > 1e-5 for q in keep):
                    keep.append(k)
            if len(keep) < 3:
                continue
            if wound:
                part.faces.append((keep[::-1] if (end == 0) != flip else keep, tile, slot, lamp, None, None, mat))
                continue
            part.faces.append((keep, tile, slot, lamp, None, None, mat))
            other = centres[1 if end == 0 else m - 2]
            _outward(part, at, lambda c: c + (other - centres[end]))


def smooth_path(points, per=4):
    """Catmull-Rom through the points."""
    p = [Vector(x) for x in points]
    if len(p) < 3 or per < 2:
        return p
    out = []
    for i in range(len(p) - 1):
        a, b, c, d = p[max(i - 1, 0)], p[i], p[i + 1], p[min(i + 2, len(p) - 1)]
        for k in range(per):
            t = k / per
            out.append(0.5 * ((2 * b) + (-a + c) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (-a + 3 * b - 3 * c + d) * t ** 3))
    return out + [p[-1]]


def tube(part, points, radius, tile, slot=PLAIN, sides=10, lamp=0, caps=True, per=1, flat=1.0, up=None, closed=False):
    """Swept tube; per > 1 rounds the path's bends."""
    if part.lod == 0:
        per = max(1, int(per * 0.65 + 0.5))
        sides = max(min(sides, 8), int(sides * 0.78 + 0.5))
        # thin rods, stays and leads need no more than this to read as round
        thick = max(radius) if isinstance(radius, (list, tuple)) else radius
        if thick <= 0.0095:
            sides = min(sides, 6 if thick > 0.0064 else 5)
    if part.lod:
        per = 1
    pts = smooth_path(points, per)
    sides = part.seg(sides)
    n = len(pts)
    rad = [radius[min(int(i * len(radius) / n), len(radius) - 1)] if isinstance(radius, (list, tuple)) else radius
           for i in range(n)]
    ref = Vector(up) if up else None
    rings = []
    x = None
    for i in range(n):
        a = pts[i - 1] if i > 0 or closed else pts[i]
        b = pts[(i + 1) % n] if closed or i < n - 1 else pts[i]
        t = (b - a).normalized()
        if x is None:
            r = ref or (Vector((0, 1, 0)) if abs(t.y) < 0.9 else Vector((1, 0, 0)))
            x = t.cross(r).normalized()
        else:
            x = (x - t * x.dot(t)).normalized()
        y = x.cross(t)
        rings.append([pts[i] + x * (math.cos(2 * math.pi * k / sides) * rad[i])
                      + y * (math.sin(2 * math.pi * k / sides) * rad[i] * flat) for k in range(sides)])
    if closed:
        rings.append(rings[0])
        caps = False
    loft(part, rings, tile, slot, lamp, caps=(caps, caps))


def lathe(part, origin, axis, profile, tile, slot=PLAIN, segs=32, lamp=0, mat="body", phase=0.0, sweep=2 * math.pi):
    """profile: (radius, along the axis) pairs; tile and slot may be lists, one per band."""
    o, a = Vector(origin), Vector(axis).normalized()
    u = a.cross(Vector((0, 0, 1)) if abs(a.z) < 0.9 else Vector((0, 1, 0))).normalized()
    w = a.cross(u)
    segs = part.seg(segs)
    full = sweep >= 2 * math.pi - 1e-6
    count = segs if full else segs + 1
    base = len(part.verts)
    for r, h in profile:
        for i in range(count):
            t = phase + sweep * i / segs
            part.verts.append(o + a * h + (u * math.cos(t) + w * math.sin(t)) * r)
    for j in range(len(profile) - 1):
        band_tile = tile[j] if isinstance(tile, list) else tile
        band_slot = slot[j] if isinstance(slot, list) else slot
        r0, h0 = profile[j]
        r1, h1 = profile[j + 1]
        for i in range(segs):
            k = (i + 1) % count
            ids = [base + j * count + i, base + j * count + k, base + (j + 1) * count + k, base + (j + 1) * count + i]
            if r0 < 1e-6:
                ids = ids[1:]
            elif r1 < 1e-6:
                ids = ids[:3]
            # The profile's left-hand side is outside: going up the axis at a radius faces away from it.
            part.faces.append((ids, band_tile, band_slot, lamp, None, None, mat))


def ball(part, centre, radii, tile, slot=PLAIN, segs=14, rows=8, lamp=0, power=1.0, basis=None, mat="body"):
    """Ellipsoid; power < 1 squares it off."""
    segs, rows = part.seg(segs), max(3, part.seg(rows))
    c = Vector(centre)
    m = basis or Matrix.Identity(3)

    def s(v):
        return math.copysign(abs(v) ** power, v)

    rings = []
    for j in range(rows + 1):
        lat = -math.pi / 2 + math.pi * j / rows
        rings.append([c + m @ Vector((s(math.cos(lat)) * s(math.cos(2 * math.pi * i / segs)) * radii[0],
                                      s(math.sin(lat)) * radii[1],
                                      s(math.cos(lat)) * s(math.sin(2 * math.pi * i / segs)) * radii[2]))
                      for i in range(segs)])
    loft(part, rings, tile, slot, lamp, caps=(False, False), mat=mat)


def box(part, centre, size, tile, slot=PLAIN, r=0.008, basis=None, lamp=0, mat="body"):
    """Box with bevelled edges."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
    r = min(r, min(size) * 0.45)
    if r > 0 and part.lod == 0:
        # one bevel face is enough with weighted normals; big soft things get two
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=r, segments=2 if r >= 0.03 else 1,
                        profile=0.5, affect="EDGES")
    bm.verts.index_update()
    m = basis or Matrix.Identity(3)
    c = Vector(centre)
    verts = [c + m @ v.co for v in bm.verts]
    faces = [[v.index for v in f.verts] for f in bm.faces]
    bm.free()
    part.add(verts, faces, tile, slot, lamp, mat=mat)


def shell(part, fn, nu, nv, thick, tile, slot=PLAIN, lamp=0, uv_box=None, under_tile=None, mat="body"):
    """A curved plate with thickness. fn(u, v) -> (point, outward normal), u and v in 0..1."""
    nu, nv = max(2, part.seg(nu - 1) + 1), max(2, part.seg(nv - 1) + 1)
    pts = [[fn(i / (nu - 1), j / (nv - 1)) for i in range(nu)] for j in range(nv)]
    top = [Vector(p) for row in pts for p, _ in row]
    out = [Vector(n).normalized() for row in pts for _, n in row]
    base = len(part.verts)
    count = nu * nv
    part.verts += top
    part.verts += [p - n * thick for p, n in zip(top, out)]

    def quad(ids, tl, sl, lp, uvs, away):
        p = [part.verts[i] for i in ids]
        n = (p[2] - p[0]).cross(p[3] - p[1])
        if n.dot(away) < 0:
            ids, uvs = ids[::-1], None if uvs is None else uvs[::-1]
        part.faces.append((ids, tl, sl, lp, uvs, None, mat))

    for j in range(nv - 1):
        for i in range(nu - 1):
            a = j * nu + i
            ids = [a, a + 1, a + nu + 1, a + nu]
            uvs = None
            if uv_box:
                uvs = [(uv_box[0] + (k % nu) / (nu - 1) * (uv_box[2] - uv_box[0]),
                        uv_box[1] + (k // nu) / (nv - 1) * (uv_box[3] - uv_box[1])) for k in ids]
            quad([base + k for k in ids], tile, slot, lamp, uvs, out[a])
            if thick > 0:
                quad([base + count + k for k in ids], under_tile or tile, slot, 0, None, -out[a])
    if thick <= 0:
        return
    edge = [(j * nu, (j + 1) * nu, (1, 0)) for j in range(nv - 1)]
    edge += [(j * nu + nu - 1, (j + 1) * nu + nu - 1, (-1, 0)) for j in range(nv - 1)]
    edge += [(i, i + 1, (0, 1)) for i in range(nu - 1)]
    edge += [((nv - 1) * nu + i, (nv - 1) * nu + i + 1, (0, -1)) for i in range(nu - 1)]
    for a, b, (du, dv) in edge:
        inward = top[a + du + dv * nu] - top[a]
        quad([base + a, base + b, base + count + b, base + count + a], tile, slot, 0, None, -inward)


def plate(part, outline, thick, origin, u_axis, v_axis, tile, slot=PLAIN, bevel=0.004, lamp=0, uv_box=None, mat="body"):
    """A flat shape cut from sheet: outline in (u, v), thickness across, edges bevelled."""
    o, u, v = Vector(origin), Vector(u_axis).normalized(), Vector(v_axis).normalized()
    n = u.cross(v)
    if sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(outline, outline[1:] + outline[:1])) < 0:
        outline = outline[::-1]
    cu = sum(p[0] for p in outline) / len(outline)
    cv = sum(p[1] for p in outline) / len(outline)
    size = max(max(abs(p[0] - cu), abs(p[1] - cv)) for p in outline)
    bevel = min(bevel, thick * 0.45) if part.lod == 0 else 0.0
    shrink = 1.0 - bevel / max(size, 1e-6) * 1.5

    def ring(h, k):
        return [o + u * (cu + (p[0] - cu) * k) + v * (cv + (p[1] - cv) * k) + n * h for p in outline]

    half = thick / 2
    rings = [ring(-half, shrink), ring(-half + bevel, 1), ring(half - bevel, 1), ring(half, shrink)] if bevel else \
        [ring(-half, 1), ring(half, 1)]
    start = len(part.faces)
    loft(part, rings, tile, slot, lamp, mat=mat, wound=True)
    if uv_box:  # a face picture on the +n side
        lo = [min(p[i] for p in outline) for i in (0, 1)]
        hi = [max(p[i] for p in outline) for i in (0, 1)]
        front = ring(half + 0.0004, shrink)
        uvs = [(uv_box[0] + (cu + (p[0] - cu) * shrink - lo[0]) / (hi[0] - lo[0]) * (uv_box[2] - uv_box[0]),
                uv_box[1] + (1 - (cv + (p[1] - cv) * shrink - lo[1]) / (hi[1] - lo[1])) * (uv_box[3] - uv_box[1])) for p in outline]
        ids = list(range(len(front)))
        area = Vector()
        for i in range(1, len(front) - 1):
            area += (front[i] - front[0]).cross(front[i + 1] - front[0])
        if area.dot(n) < 0:
            ids = ids[::-1]
        part.face([front[i] for i in ids], uv_box[4] if len(uv_box) > 4 else tile, slot if len(uv_box) <= 5 else uv_box[5],
                  uvs=[uvs[i] for i in ids], mat=mat)


# ----- smooth surfaces through a few key sections ---------------------------------------------

def pchip(xs, ys, xq):
    """Monotone cubic through (xs, ys), ys one row per key: smooth, and never outside the keys."""
    x, y, q = np.asarray(xs, float), np.asarray(ys, float), np.asarray(xq, float)
    y = y.reshape(len(x), -1)
    h = np.diff(x)[:, None]
    d = np.diff(y, axis=0) / h
    m = np.zeros_like(y)
    if len(x) == 2:
        m[:] = d[0]
    else:
        w1, w2 = 2 * h[1:] + h[:-1], h[1:] + 2 * h[:-1]
        same = d[:-1] * d[1:] > 0
        with np.errstate(divide="ignore", invalid="ignore"):
            inner = (w1 + w2) / (w1 / d[:-1] + w2 / d[1:])
        m[1:-1] = np.where(same, inner, 0.0)
        for end, i, j in ((0, 0, 1), (-1, -1, -2)):
            s = ((2 * h[i] + h[j]) * d[i] - h[i] * d[j]) / (h[i] + h[j])
            s = np.where(s * d[i] <= 0, 0.0, s)
            m[end] = np.where((d[i] * d[j] < 0) & (np.abs(s) > 3 * np.abs(d[i])), 3 * d[i], s)
    k = np.clip(np.searchsorted(x, q, side="right") - 1, 0, len(x) - 2)
    hk = h[k]
    t = (q[:, None] - x[k][:, None]) / hk
    t2, t3 = t * t, t * t * t
    return ((2 * t3 - 3 * t2 + 1) * y[k] + (t3 - 2 * t2 + t) * hk * m[k] + (-2 * t3 + 3 * t2) * y[k + 1]
            + (t3 - t2) * hk * m[k + 1])


def smooth_half(points, counts):
    """The right half of a section, from the top middle to the bottom middle, as (x, y) control points:
    a smooth curve through them with counts[i] steps between point i and the next (so that sections
    correspond point for point). Level where it crosses the middle."""
    p = [(float(a), float(b)) for a, b in points]
    q = [(-p[1][0], p[1][1])] + p + [(-p[-2][0], p[-2][1])]
    q = np.array(q)
    step = np.sqrt(np.maximum(np.linalg.norm(np.diff(q, axis=0), axis=1), 1e-5))
    at = np.concatenate([[0.0], np.cumsum(step)])
    want = []
    for i, n in enumerate(counts):
        a, b = at[i + 1], at[i + 2]
        want += [a + (b - a) * k / n for k in range(n)]
    want.append(at[len(counts) + 1])
    return pchip(at, q, want)


def mirrored(half, z):
    """A whole ring from a right half."""
    pts = [Vector((float(x), float(y), z)) for x, y in half]
    return pts + [Vector((-v.x, v.y, z)) for v in pts[-2:0:-1]]


def round_outline(points, radius, steps=4):
    """A closed (u, v) outline with its corners rounded off."""
    out, n = [], len(points)
    for i in range(n):
        a, c, b = (np.array(points[(i + k) % n], float) for k in (-1, 0, 1))
        la, lb = np.linalg.norm(a - c), np.linalg.norm(b - c)
        r = min(radius, la * 0.48, lb * 0.48)
        p0, p1 = c + (a - c) / la * r, c + (b - c) / lb * r
        for k in range(steps + 1):
            t = k / steps
            out.append(tuple((1 - t) ** 2 * p0 + 2 * t * (1 - t) * c + t * t * p1))
    return out


def by_length(outline, count):
    """A closed outline resampled into count points evenly spaced along it."""
    q = np.array(list(outline) + [outline[0]], float)
    at = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))])
    want = np.arange(count) * at[-1] / count
    return [(float(np.interp(w, at, q[:, 0])), float(np.interp(w, at, q[:, 1]))) for w in want]


# ----- what nobody can ever see --------------------------------------------------------------------

def shells(part):
    """The separate connected surfaces of a part: lists of face numbers."""
    weld, ids = {}, []
    for v in part.verts:
        ids.append(weld.setdefault((round(v.x, 4), round(v.y, 4), round(v.z, 4)), len(weld)))
    parent = list(range(len(weld)))

    def find(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i

    for f in part.faces:
        for i in f[0][1:]:
            parent[find(ids[i])] = find(ids[f[0][0]])
    found = {}
    for k, f in enumerate(part.faces):
        found.setdefault(find(ids[f[0][0]]), []).append(k)
    return list(found.values()), ids


def solids(part):
    """The closed, opaque shells of a part, each ready to ask whether a point is within it."""
    out = []
    groups, ids = shells(part)
    for faces in groups:
        if any(part.faces[k][6] != "body" for k in faces):
            continue
        edges = set()
        for k in faces:
            f = [ids[i] for i in part.faces[k][0]]
            edges.update(zip(f, f[1:] + f[:1]))
        if any((b, a) not in edges for a, b in edges):
            continue
        used = sorted({i for k in faces for i in part.faces[k][0]})
        index = {o: n for n, o in enumerate(used)}
        verts = [part.verts[i] for i in used]
        tree = BVHTree.FromPolygons(verts, [[index[i] for i in part.faces[k][0]] for k in faces])
        low = Vector([min(v[a] for v in verts) for a in range(3)])
        high = Vector([max(v[a] for v in verts) for a in range(3)])
        out.append((low, high, tree))
    return out


_RAYS = (Vector((0.5377, 0.7071, 0.4589)).normalized(), Vector((-0.6131, 0.3217, -0.7216)).normalized())


def _within(p, solid):
    low, high, tree = solid
    if any(not low[a] < p[a] < high[a] for a in range(3)):
        return False
    near = tree.find_nearest(p)
    if near[3] is not None and near[3] < 0.0006:
        return False
    for ray in _RAYS:
        at, hits = p, 0
        while hits < 64:
            found = tree.ray_cast(at, ray)[0]
            if found is None:
                break
            hits += 1
            at = found + ray * 0.00001
        if hits % 2 == 0:
            return False
    return True


def take(part, names):
    """Moves the faces under the marks named out of `part` into a part of their own."""
    taken, left = Part(part.lod), []
    spans = [(name, first, part.marks[i + 1][1] if i + 1 < len(part.marks) else len(part.faces))
             for i, (name, first) in enumerate(part.marks)]
    moved = set()
    for name, first, end in spans:
        if name in names:
            moved.update(range(first, end))
    seen = {}
    for k, face in enumerate(part.faces):
        if k not in moved:
            left.append(face)
            continue
        ids = []
        for i in face[0]:
            if i not in seen:
                seen[i] = len(taken.verts)
                taken.verts.append(part.verts[i].copy())
            ids.append(seen[i])
        taken.faces.append((ids,) + tuple(face[1:]))
    # the marks that are left, each starting as many faces earlier as were taken from before it
    part.marks = [(name, sum(1 for k in range(first) if k not in moved)) for name, first in part.marks if name not in names]
    part.faces = left
    return taken


def cull(part, others=()):
    """Takes out every face that lies wholly inside some closed thing, of the part itself or of others:
    buried ends of tubes, the floor of a mudguard under a seat. Returns part, its marks kept right."""
    around = solids(part)
    for other in others:
        around += solids(other)
    known = {}

    def hidden(p):
        key = (round(p.x, 5), round(p.y, 5), round(p.z, 5))
        if key not in known:
            known[key] = [n for n, s in enumerate(around) if _within(p, s)]
        return known[key]

    keep = []
    for f in part.faces:
        pts = [part.verts[i] for i in f[0]]
        if f[6] != "body":
            keep.append(True)
            continue
        inside = set(hidden(pts[0]))
        for q in pts[1:] + [(a + b) / 2 for a, b in zip(pts, pts[1:] + pts[:1])] + [sum(pts, Vector()) / len(pts)]:
            if not inside:
                break
            inside &= set(hidden(q))
        keep.append(not inside)
    if hasattr(part, "marks"):
        part.marks = [(name, sum(keep[:first])) for name, first in part.marks]
    part.faces = [f for f, k in zip(part.faces, keep) if k]
    return part
