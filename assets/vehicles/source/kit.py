"""Mesh building in Godot axes (+X right, +Y up, -Z forward, metres)."""
import math
import random

from mathutils import Vector

import atlas


def V(x, y, z):
    return Vector((x, y, z))


# ---------------------------------------------------------------- texture mappings (point, face centre, normal) -> pixels

# The modern fleet reads its swatches by height only, so that faces share vertices and files stay small.
SHARED = False
TINY = 2e-6  # faces under this, twice their area in m2, are left out


def sw(name):
    """A body swatch: read by height so dust gathers low down."""
    bx, by, bw, bh = atlas.swatch_box(name)

    def at(p, c, n):
        if SHARED:
            v = by + bh - max(0.01, min(0.99, p.y / atlas.HEIGHT_SPAN)) * bh if bh == atlas.SWATCH_H else by + bh * 0.5
            return bx + bw * 0.5, v
        along = (p.x - c.x) * (1.0 if abs(n.z) > 0.6 else 0.0) + (p.z - c.z) * (0.0 if abs(n.z) > 0.6 else 1.0)
        u = bx + bw * 0.5 + max(-0.45, min(0.45, along * 0.9 + 0.18 * math.sin(c.z * 7.3 + c.x * 3.1))) * bw
        if bh == atlas.SWATCH_H:
            v = by + bh - max(0.01, min(0.99, p.y / atlas.HEIGHT_SPAN)) * bh
        else:
            v = by + bh * 0.5 - max(-0.45, min(0.45, (p.y - c.y))) * bh
        return u, v
    return at


def paint(p, c, n):
    x, y, w, h = atlas.PAINT
    along = p.z if abs(n.z) < 0.7 else p.x + 3.0
    return x + max(0.005, min(0.995, (along + 10.0) / 17.0)) * w, y + h - max(0.005, min(0.995, p.y / atlas.HEIGHT_SPAN)) * h


def region(box, u, v):
    x, y, w, h = box
    return x + max(0.004, min(0.996, u)) * w, y + max(0.004, min(0.996, v)) * h


def side_art(box, z0, z1, top):
    """Both sides read left to right, so the lettering is never mirrored."""
    def at(p, c, n):
        u = (z1 - p.z) / (z1 - z0) if c.x >= 0 else (p.z - z0) / (z1 - z0)
        return region(box, u, 1.0 - p.y / top)
    return at


def end_art(box, width, top):
    def at(p, c, n):
        u = 0.5 + (p.x / width if c.z > 0 else -p.x / width)
        return region(box, u, 1.0 - p.y / top)
    return at


def spot(box):
    """A flat colour taken from the middle of a box."""
    return lambda p, c, n: (box[0] + box[2] * 0.5, box[1] + box[3] * 0.5)


class Mesh:
    def __init__(self):
        self.verts = []
        self.faces = []  # (indices, material, pixel uvs)

    def v(self, p):
        self.verts.append(Vector(p))
        return len(self.verts) - 1

    def face(self, idx, mat, tex, out=None):
        pts = [self.verts[i] for i in idx]
        n = V(0, 0, 0)
        for a, b in zip(pts, pts[1:] + pts[:1]):
            n += V((a.y - b.y) * (a.z + b.z), (a.z - b.z) * (a.x + b.x), (a.x - b.x) * (a.y + b.y))
        if n.length < TINY:
            return
        n.normalize()
        c = sum(pts, V(0, 0, 0)) / len(pts)
        if out is not None and n.dot(out) < 0:
            idx = idx[::-1]
            pts = pts[::-1]
            n = -n
        self.faces.append((list(idx), mat, [tex(p, c, n) for p in pts]))

    def quad(self, a, b, c, d, mat, tex, out=None):
        self.face([self.v(a), self.v(b), self.v(c), self.v(d)], mat, tex, out)

    def triangles(self):
        return sum(len(f[0]) - 2 for f in self.faces)

    def add(self, other, offset=None, mirror=False):
        base = len(self.verts)
        for p in other.verts:
            q = V(-p.x if mirror else p.x, p.y, p.z)
            self.verts.append(q + offset if offset else q)
        for idx, mat, uvs in other.faces:
            idx = [i + base for i in idx]
            if mirror:
                idx, uvs = idx[::-1], uvs[::-1]
            self.faces.append((idx, mat, uvs))

    # ------------------------------------------------------------ solids

    def box(self, centre, size, mat, tex, r=0.0, seg=1, yaw=0.0, pitch=0.0):
        """A box with rounded edges of radius r (0 = sharp, 12 triangles)."""
        c = Vector(centre)
        h = [s * 0.5 for s in size]
        r = min(r, min(h) * 0.99)

        def samples(half):
            if r <= 0:
                return [-half, half]
            inner = half - r
            out = [-half + r * (1 - math.sin(math.pi / 2 * (1 - i / seg))) for i in range(seg)]
            return out + [-inner, inner] + [-v for v in reversed(out)]

        def place(p):
            if r > 0:
                q = V(*[max(-(h[i] - r), min(h[i] - r, p[i])) for i in range(3)])
                d = V(*p) - q
                p = q + d.normalized() * r if d.length > 1e-9 else V(*p)
            p = Vector(p)
            if pitch:
                p = V(p.x, p.y * math.cos(pitch) - p.z * math.sin(pitch), p.y * math.sin(pitch) + p.z * math.cos(pitch))
            if yaw:
                p = V(p.x * math.cos(yaw) + p.z * math.sin(yaw), p.y, -p.x * math.sin(yaw) + p.z * math.cos(yaw))
            return c + p

        cache = {}

        def vert(p):
            key = tuple(round(v, 5) for v in p)
            if key not in cache:
                cache[key] = self.v(place(p))
            return cache[key]

        for axis in range(3):
            a, b = (axis + 1) % 3, (axis + 2) % 3
            sa, sb = samples(h[a]), samples(h[b])
            for sign in (-1, 1):
                for i in range(len(sa) - 1):
                    for j in range(len(sb) - 1):
                        ids = []
                        for u, w in ((i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)):
                            p = [0.0, 0.0, 0.0]
                            p[axis] = sign * h[axis]
                            p[a], p[b] = sa[u], sb[w]
                            ids.append(vert(p))
                        if len(set(ids)) < 3:
                            continue
                        centre_now = sum((self.verts[k] for k in ids), V(0, 0, 0)) / 4
                        self.face(ids, mat, tex, out=centre_now - c)

    def tube(self, points, radius, sides, mat, tex, caps=True):
        pts = [Vector(p) for p in points]
        radii = radius if isinstance(radius, (list, tuple)) else [radius] * len(pts)
        side = None
        rings = []
        for i, p in enumerate(pts):
            d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            if side is None:
                side = d.orthogonal().normalized()
            side = (side - d * side.dot(d)).normalized()
            other = d.cross(side)
            rings.append([self.v(p + (side * math.cos(2 * math.pi * k / sides) + other * math.sin(2 * math.pi * k / sides)) * radii[i])
                          for k in range(sides)])
        for i in range(len(pts) - 1):
            mid = (pts[i] + pts[i + 1]) / 2
            for k in range(sides):
                ids = [rings[i][k], rings[i][(k + 1) % sides], rings[i + 1][(k + 1) % sides], rings[i + 1][k]]
                c = sum((self.verts[j] for j in ids), V(0, 0, 0)) / 4
                self.face(ids, mat, tex, out=c - mid)
        if caps:
            self.face(rings[0], mat, tex, out=pts[0] - pts[1])
            self.face(rings[-1], mat, tex, out=pts[-1] - pts[-2])

    def ball(self, centre, radii, around, rows, mat, tex, lumps=0.0, seed=1, flat=0.0):
        """An ellipsoid; lumps roughen it, flat squashes the underside."""
        rng = random.Random(seed)
        c = Vector(centre)
        rings = []
        for j in range(rows + 1):
            a = -math.pi / 2 + math.pi * j / rows
            ring = []
            for k in range(around):
                b = 2 * math.pi * k / around
                j_ = 1.0 + (rng.uniform(-lumps, lumps) if 0 < j < rows else 0.0)
                y = math.sin(a)
                if y < 0:
                    y *= 1.0 - flat
                ring.append(self.v(c + V(math.cos(a) * math.cos(b) * radii[0] * j_, y * radii[1] * j_,
                                         math.cos(a) * math.sin(b) * radii[2] * j_)))
            rings.append(ring)
        for j in range(rows):
            for k in range(around):
                ids = [rings[j][k], rings[j][(k + 1) % around], rings[j + 1][(k + 1) % around], rings[j + 1][k]]
                if j == 0:
                    ids = [ids[0], ids[2], ids[3]]
                elif j == rows - 1:
                    ids = ids[:3]
                p = sum((self.verts[i] for i in ids), V(0, 0, 0)) / len(ids)
                self.face(ids, mat, tex, out=p - c)

    def rings(self, rings, mat, tex, caps=True, closed=True):
        """Joins rings of points (equal counts) into a skin."""
        ids = [[self.v(p) for p in ring] for ring in rings]
        n = len(rings[0])
        for i in range(len(rings) - 1):
            mid = (sum((Vector(p) for p in rings[i]), V(0, 0, 0)) + sum((Vector(p) for p in rings[i + 1]), V(0, 0, 0))) / (2 * n)
            for k in range(n if closed else n - 1):
                f = [ids[i][k], ids[i][(k + 1) % n], ids[i + 1][(k + 1) % n], ids[i + 1][k]]
                c = sum((self.verts[j] for j in f), V(0, 0, 0)) / 4
                self.face(f, mat, tex, out=c - mid)
        if caps:
            a = sum((Vector(p) for p in rings[0]), V(0, 0, 0)) / n
            b = sum((Vector(p) for p in rings[-1]), V(0, 0, 0)) / n
            self.face(ids[0], mat, tex, out=a - b)
            self.face(ids[-1], mat, tex, out=b - a)


def table(rows, z):
    """Linear lookup in [(z, value)] sorted by z."""
    if isinstance(rows, (int, float)):
        return float(rows)
    if z <= rows[0][0]:
        return rows[0][1]
    for (a, va), (b, vb) in zip(rows, rows[1:]):
        if z <= b:
            return va + (vb - va) * (z - a) / max(b - a, 1e-9)
    return rows[-1][1]
