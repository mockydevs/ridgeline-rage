"""The kit for the 2020s fleet: bodies from creased subdivision cages, details projected onto the
finished skin, alloy and truck wheels, deep thin lamps and mirrors.

A body is half a cross-section of 14 rows (bottom centre to top centre) swept along columns:
rows 0-2 underside, 3-6 the flank up to the waist, 7-9 the side glass, 10-13 the roof or bonnet.
"""
import math

import bpy
from mathutils.bvhtree import BVHTree

import atlas
import parts
from kit import Mesh, V, spot, sw, table


# ---------------------------------------------------------------- textures and tags

def paint_m(p, c, n):
    x, y, w, h = atlas.PAINT_M
    along = p.z if abs(n.z) < 0.7 else p.x + 3.0
    return x + max(0.005, min(0.995, (along + 10.0) / 17.0)) * w, y + h - max(0.02, min(0.98, p.y / atlas.HEIGHT_SPAN)) * h


def flat(name):
    return spot(atlas.swatch_box(name))


def swatch(name):
    """A swatch read by height only, so that neighbouring faces share their vertices and the files
    stay small. The dust still gathers low down."""
    bx, by, bw, bh = atlas.swatch_box(name)
    if bh != atlas.SWATCH_H:
        return flat(name)
    return lambda p, c, n: (bx + bw * 0.5, by + bh - max(0.01, min(0.99, p.y / atlas.HEIGHT_SPAN)) * bh)


def look(tag):
    """(material, texture) of a named finish."""
    if tag == "paint":
        return "paint", paint_m
    if tag == "glass":
        return "glass", flat("tint")
    if tag == "lower":
        return "trim", swatch("trim")
    if tag == "under":
        return "trim", swatch("under")
    if tag in ("light_front", "light_brake", "light_turn_L", "light_turn_R"):
        box = {"light_front": atlas.HEAD, "light_brake": atlas.BRAKE}.get(tag, atlas.AMBER)
        return tag, spot(box)
    if tag == "drl":
        return "light_front", flat("led")
    return "trim", flat(tag) if tag in atlas.MODERN else swatch(tag)


# ---------------------------------------------------------------- the body

FULL = list(range(14))
MID = [0, 2, 3, 5, 6, 7, 9, 10, 11, 13]
FAR = [0, 3, 6, 9, 10, 13]


class Body:
    """c: z0, z1, top, belt, sill, width, roof_width, gtop (tables of (z, value) or numbers) and
    windows [(low front, high front, high rear, low rear)], screen/rear_screen (z at the roof),
    arches [(z, y, radius)], face_front/face_rear [(y, how far the end stands back)]."""

    def __init__(self, c, lod):
        self.c, self.lod = c, lod
        self.z0, self.z1 = c["z0"], c["z1"]
        self.mesh = None
        self.tree = None

    def arch(self, z):
        y = -1.0
        for az, ay, r in self.c.get("arches", ()):
            if abs(z - az) < r:
                y = max(y, ay + math.sqrt(r * r - (z - az) ** 2))
        return y

    def section(self, z, arches=True):
        c = self.c
        top, belt, sill = table(c["top"], z), table(c["belt"], z), table(c["sill"], z)
        w, wt = table(c["width"], z), table(c["roof_width"], z)
        belt = min(belt, top - 0.05)
        rb = c.get("side_round", 0.09)
        r = min(c.get("top_round", 0.1), max((top - belt) * 0.5, 0.015))
        roof_edge = max(top - r, belt + 0.035)
        gtop = min(table(c["gtop"], z) if "gtop" in c else roof_edge - 0.012, roof_edge - 0.012)
        gtop = max(gtop, belt + 0.022)
        wb = max(w - c.get("tumble", 0.055), wt)
        xg = wb + (wt - wb) * max(0.0, min(1.0, (gtop - belt) / max(roof_edge - belt, 0.01)))
        shoulder = max(belt - c.get("shoulder", 0.11), sill + rb + 0.02)
        crown = c.get("crown", 0.035)
        pts = [(0.0, sill), (w - rb, sill), (w - rb * 0.3, sill + rb * 0.3), (w - 0.012, sill + rb),
               (w, (sill + rb + shoulder) * 0.5), (w - 0.002, shoulder), (w - 0.035, belt), (wb, belt + 0.016),
               ((wb + xg) * 0.5 + 0.012, (belt + gtop) * 0.5), (xg, gtop), (wt, roof_edge),
               (wt - r * 0.8, top - r * 0.08), ((wt - r) * 0.52, top + crown * 0.72), (0.0, top + crown)]
        floor = self.arch(z) if arches else -1.0
        pts = [[x, max(y, floor + (0.0 if i else 0.0)) if i < 7 else y] for i, (x, y) in enumerate(pts)]
        d0, d1 = z - self.z0, self.z1 - z
        d, rr = (d0, c.get("end_round", (0.12, 0.1))[0]) if d0 < d1 else (d1, c.get("end_round", (0.12, 0.1))[1])
        if d < rr:
            inset = rr - math.sqrt(max(0.0, rr * rr - (rr - d) ** 2))
            ymid = (sill + top) * 0.5
            hh = max((top - sill) * 0.5, 0.05)
            for p in pts:
                p[0] *= max(0.0, w - inset) / w
                p[1] = ymid + (p[1] - ymid) * max(0.0, 1.0 - inset * 0.35 / hh)
        return pts

    def warp(self):
        rows = [(self.z0, self.z0)]
        for a, b, c, d in self.c.get("windows", ()):
            rows += [(a, b), (d, c)]
        rows.append((self.z1, self.z1))
        rows.sort()
        return rows

    def columns(self):
        c, lod = self.c, self.lod
        warp = self.warp()
        back = sorted((b, a) for a, b in warp)
        keys = {self.z0, self.z1}
        windows = c.get("windows", ())
        # far off the glass is one long band, so only its two ends need a column
        for a, _, _, d in windows if lod < 2 or not windows else [(windows[0][0], 0, 0, windows[-1][3])]:
            keys |= {a, d}
        for name in ("screen", "rear_screen"):
            if c.get(name):
                keys |= {table(back, z) for z in c[name]}
        if lod < 2:
            for name in ("top", "belt", "sill", "width", "roof_width"):
                if not isinstance(c[name], (int, float)):
                    keys |= {z for z, _ in c[name]}
            for az, _, r in c.get("arches", ()):
                n = c.get("arch_samples", 8) if lod == 0 else 4
                keys |= {az - r * math.cos(math.pi * i / n) for i in range(n + 1)}
            for end, rr, s in ((self.z0, c.get("end_round", (0.12, 0.1))[0], 1), (self.z1, c.get("end_round", (0.12, 0.1))[1], -1)):
                keys |= {end + s * rr * t for t in ((0.25, 1.0) if lod == 0 else (0.6,))}
        else:
            for az, _, r in c.get("arches", ()):
                keys |= {az - r, az, az + r}
        keys = sorted(z for z in keys if self.z0 - 1e-6 <= z <= self.z1 + 1e-6)
        step = c.get("step", 0.28) * (1.0 if lod == 0 else (2.6 if lod == 1 else 99))
        gap_min = c.get("gap_min", 0.035) if lod == 0 else (0.11 if lod == 1 else 0.3)
        out = [keys[0]]
        for z in keys[1:]:
            gap = z - out[-1]
            if gap < gap_min and z != keys[-1]:
                continue
            if gap < gap_min and len(out) > 1:
                out[-1] = z
                continue
            n = max(1, int(math.ceil(gap / step)))
            a = out[-1]
            out += [a + gap * (i + 1) / n for i in range(n)]
        return [(z, table(warp, z)) for z in out]

    def point(self, zl, zh, k):
        """The cage point of column (zl, zh) and row k."""
        f = 0.0 if k <= 6 else (1.0 if k >= 9 else (k - 6) / 3.0)
        z = zl + (zh - zl) * f
        x, y = self.section(z)[k]
        for rows, end, s, reach in ((self.c.get("face_front"), self.z0, 1, self.c.get("front_reach", 0.6)),
                                    (self.c.get("face_rear"), self.z1, -1, self.c.get("rear_reach", 0.5))):
            if rows:
                fall = max(0.0, 1.0 - abs(z - end) / reach)
                z += s * table(rows, y) * fall
        return V(x, y, z)

    def build(self, mesh, style, cap_style):
        """style(z low, z high, k) and cap_style(front, k, across 0..1) name the finish of each face."""
        lod = self.lod
        keys = [FULL, MID, FAR][lod]
        cols = self.columns()
        grid = [[self.point(zl, zh, k) for k in keys] for zl, zh in cols]
        verts, faces, tags, creases = [], [], [], {}
        index = {}

        def vert(p):
            key = (round(p.x, 4), round(p.y, 4), round(p.z, 4))
            if key not in index:
                index[key] = len(verts)
                verts.append(p)
            return index[key]

        def crease(a, b, v):
            if v > 0 and a != b:
                e = (min(a, b), max(a, b))
                creases[e] = max(v, creases.get(e, 0))

        def face(pts, tag):
            ids = []
            for p in pts:
                i = vert(p)
                if i not in ids:
                    ids.append(i)
            if len(ids) >= 3:
                faces.append(ids)
                tags.append(tag)

        def mirrored(p):
            return V(-p.x, p.y, p.z)

        row_crease = self.c.get("creases", {1: 0.6, 3: 0.55, 5: 0.6, 6: 0.75, 7: 0.75, 9: 0.6, 10: 0.45})
        for i in range(len(cols) - 1):
            zl = (cols[i][0] + cols[i + 1][0]) * 0.5
            zh = (cols[i][1] + cols[i + 1][1]) * 0.5
            for j in range(len(keys) - 1):
                probe = (keys[j] + keys[j + 1] - 1) // 2
                tag = style(zl, zh, probe)
                a, b, c, d = grid[i][j], grid[i][j + 1], grid[i + 1][j + 1], grid[i + 1][j]
                face([a, b, c, d], tag)
                face([mirrored(d), mirrored(c), mirrored(b), mirrored(a)], tag)
        for i in range(len(cols) - 1):
            for j, k in enumerate(keys):
                for m in (lambda p: p, mirrored):
                    crease(vert(m(grid[i][j])), vert(m(grid[i + 1][j])), row_crease.get(k, 0))
        # the two ends: a patch spanned by the ring of the last column
        bottom = [j for j, k in enumerate(keys) if k <= 3]
        top = [j for j, k in enumerate(keys) if k >= 10]
        lo, hi = bottom[-1], top[0]
        n = len(bottom) - 1
        for front, col in ((True, 0), (False, len(cols) - 1)):
            ring = grid[col]
            bow = self.c.get("bow", (0.08, 0.05))[0 if front else 1]
            sign = -1 if front else 1
            across = 2 * n + 1

            def boundary(row_ids, u):
                """Point u (0..across-1) of the top or bottom edge."""
                if u >= n:
                    return ring[row_ids[u - n]]
                return mirrored(ring[row_ids[n - u]])
            b_ids = bottom
            t_ids = top[::-1]
            t_ids = t_ids[:n + 1]
            rows = []
            side = list(range(lo, hi + 1))
            for v, j in enumerate(side):
                row = []
                edge = ring[j]
                for u in range(across):
                    if j == lo:
                        p = boundary(b_ids, u)
                    elif j == hi:
                        p = boundary(t_ids, u)
                    else:
                        g = v / (len(side) - 1)
                        pb, pt = boundary(b_ids, u), boundary(t_ids, u)
                        xb = pb.x / max(ring[lo].x, 1e-4)
                        xt = pt.x / max(ring[hi].x, 1e-4)
                        fx = xb + (xt - xb) * g
                        y = edge.y + (pb.y - ring[lo].y) * (1 - g) + (pt.y - ring[hi].y) * g * abs(fx)
                        y += (ring[keys.index(13)].y - ring[hi].y) * max(0.0, g - 0.75) * 4 * (1 - fx * fx) * 0.5
                        p = V(fx * edge.x, y, edge.z)
                    f = p.x / max(abs(edge.x), ring[lo].x, 1e-4)
                    row.append(V(p.x, p.y, p.z + sign * bow * max(0.0, 1 - f * f)))
                rows.append(row)
            # the skin's end ring must use the very same points as the patch
            for u in range(across):
                for r_i, ids in ((0, b_ids), (len(rows) - 1, t_ids)):
                    old = boundary(ids, u)
                    new = rows[r_i][u]
                    if (old - new).length > 1e-6:
                        key = (round(old.x, 4), round(old.y, 4), round(old.z, 4))
                        if key in index:
                            verts[index[key]] = new
                            index[(round(new.x, 4), round(new.y, 4), round(new.z, 4))] = index[key]
                        else:
                            index[key] = vert(new)
            for v in range(len(rows) - 1):
                probe = (keys[side[v]] + keys[side[v + 1]] - 1) // 2
                for u in range(across - 1):
                    tag = cap_style(front, probe, abs((u + 0.5) / (across - 1) * 2 - 1))
                    f = [rows[v][u], rows[v + 1][u], rows[v + 1][u + 1], rows[v][u + 1]]
                    face(f if front else f[::-1], tag)
            # crisp lower and upper edges for screens set in an end
            for v, j in enumerate(side):
                if keys[j] in self.c.get("cap_creases", ()):
                    for u in range(across - 1):
                        crease(vert(rows[v][u]), vert(rows[v][u + 1]), 0.7)
            rc = self.c.get("end_crease", 0.45)
            for v in range(len(rows) - 1):
                for u in (0, across - 1):
                    crease(vert(rows[v][u]), vert(rows[v + 1][u]), rc)
        self._finish(mesh, verts, faces, tags, creases)

    def _finish(self, mesh, verts, faces, tags, creases):
        if self.lod == 0:
            verts, faces, tags = subdivide(verts, faces, tags, creases, self.c.get("levels", 1))
        # fit the finished skin to the real width and roof height
        want_w = self.c.get("half_width") or max(v for _, v in self.c["width"])
        have_w = max(abs(v.x) for v in verts)
        kx = want_w / have_w
        want_h = self.c.get("roof")
        have_h = max(v.y for v in verts)
        pivot = self.c.get("pivot", 1.0)
        ky = (want_h - pivot) / (have_h - pivot) if want_h else 1.0
        verts = [V(v.x * kx, pivot + (v.y - pivot) * ky if v.y > pivot else v.y, v.z) for v in verts]
        self.kx, self.ky, self.pivot = kx, ky, pivot
        self.V = verts
        self.T = []
        for ids, tag in zip(faces, tags):
            for i in range(1, len(ids) - 1):
                self.T.append([[ids[0], ids[i], ids[i + 1]], tag])
        normals = [V(0, 0, 0) for _ in verts]
        for ids, _ in self.T:
            pa, pb, pc = (verts[i] for i in ids)
            n = (pb - pa).cross(pc - pa)
            for i in ids:
                normals[i] += n
        self.N = [n.normalized() for n in normals]
        self.tree = BVHTree.FromPolygons(verts, [t[0] for t in self.T])
        self.facing = {}
        self.mesh = mesh

    def emit(self):
        """Adds the skin, with whatever has been cut into it, to the mesh."""
        base = len(self.mesh.verts)
        self.mesh.verts.extend(self.V)
        for ids, tag in self.T:
            mat, tex = look(tag)
            if tag == "paint" and self.c.get("art"):
                # liveried vehicles wear their own colour, which the game does not tint
                mat = "art"
            if self.lod > 0 and tag == "glass":
                mat, tex = "trim", sw("window")
            self.mesh.face([base + i for i in ids], mat, tex)

    # ------------------------------------------------------------ details cut from the finished skin

    @staticmethod
    def flat(view, p, side):
        if view == "side":
            return p.z, p.y
        if view == "top":
            return p.x * side, p.z
        return p.x * side, p.y

    @staticmethod
    def towards(view, side):
        """The direction from the skin to the eye."""
        return {"side": V(side, 0, 0), "front": V(0, 0, -1), "back": V(0, 0, 1), "top": V(0, 1, 0)}[view]

    def candidates(self, view, side):
        key = (view, side)
        if key not in self.facing:
            eye = self.towards(view, side)
            out = []
            for index, (ids, _) in enumerate(self.T):
                n = self.N[ids[0]] + self.N[ids[1]] + self.N[ids[2]]
                if n.normalized().dot(eye) > 0.12:
                    flat = [self.flat(view, self.V[i], side) for i in ids]
                    out.append((index, flat, min(a for a, _ in flat), max(a for a, _ in flat),
                                min(b for _, b in flat), max(b for _, b in flat)))
            self.facing[key] = out
        return self.facing[key]

    def seen(self, view, side, p):
        eye = self.towards(view, side)
        _, _, _, d = self.tree.ray_cast(p + eye * 8.0, -eye)
        return d is None or d > 7.96

    def decal(self, view, cells, lift, material, tex, side):
        """Lays convex cells (lists of view points) on the skin: every piece lies in the plane of the
        triangle under it, so nothing sinks or wobbles."""
        mesh = self.mesh
        eye = self.towards(view, side)
        index = {}

        def vert(p):
            key = (round(p.x, 4), round(p.y, 4), round(p.z, 4))
            if key not in index:
                index[key] = mesh.v(p)
            return index[key]

        tris = self.candidates(view, side)
        for cell in cells:
            area = sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(cell, cell[1:] + cell[:1]))
            if abs(area) < 1e-7:
                continue
            if area < 0:
                cell = cell[::-1]
            lo_a, hi_a = min(a for a, _ in cell), max(a for a, _ in cell)
            lo_b, hi_b = min(b for _, b in cell), max(b for _, b in cell)
            for t, flat, a0, a1, b0, b1 in tris:
                if a1 < lo_a or a0 > hi_a or b1 < lo_b or b0 > hi_b:
                    continue
                poly = [(flat[i], self.V[k], self.N[k]) for i, k in enumerate(self.T[t][0])]
                for ea, eb in zip(cell, cell[1:] + cell[:1]):
                    poly = half(poly, ea, eb, True)
                    if not poly:
                        break
                if len(poly) < 3:
                    continue
                centre = sum((q[1] for q in poly), V(0, 0, 0)) / len(poly)
                if not self.seen(view, side, centre):
                    continue
                ids = []
                for _, p, n in poly:
                    i = vert(p + n.normalized() * lift)
                    if i not in ids:
                        ids.append(i)
                if len(ids) >= 3:
                    mesh.face(ids, material, tex, out=eye)

    def cut(self, view, polygon, tag, sides=(1,)):
        """Changes the finish of the skin inside a convex outline, splitting the triangles on its edge."""
        area = sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(polygon, polygon[1:] + polygon[:1]))
        if area < 0:
            polygon = polygon[::-1]
        for side in sides:
            welded = {(round(p.x, 4), round(p.y, 4), round(p.z, 4)): i for i, p in enumerate(self.V)}

            def vert(p, n):
                key = (round(p.x, 4), round(p.y, 4), round(p.z, 4))
                if key not in welded:
                    welded[key] = len(self.V)
                    self.V.append(p)
                    self.N.append(n.normalized())
                return welded[key]

            def keep(poly, tag_now):
                ids = []
                for _, p, n in poly:
                    i = vert(p, n)
                    if i not in ids:
                        ids.append(i)
                return [[[ids[0], ids[i], ids[i + 1]], tag_now] for i in range(1, len(ids) - 1)] if len(ids) >= 3 else []

            add, drop = [], set()
            for t, flat, *_ in self.candidates(view, side):
                ids, old = self.T[t]
                if not self.seen(view, side, sum((self.V[i] for i in ids), V(0, 0, 0)) / 3):
                    continue
                inside = [(flat[i], self.V[k], self.N[k]) for i, k in enumerate(ids)]
                outside = []
                for ea, eb in zip(polygon, polygon[1:] + polygon[:1]):
                    rest = half(inside, ea, eb, False)
                    inside = half(inside, ea, eb, True)
                    if len(rest) >= 3:
                        outside.append(rest)
                    if not inside:
                        break
                if len(inside) < 3:
                    continue
                drop.add(t)
                add += keep(inside, tag)
                for piece in outside:
                    add += keep(piece, old)
            self.T = [t for i, t in enumerate(self.T) if i not in drop] + add
            self.facing = {}
        self.tree = BVHTree.FromPolygons(self.V, [t[0] for t in self.T])

    # ------------------------------------------------------------ details placed on the skin

    def hit(self, view, a, b, side=1):
        """view 'side' (z, y), 'front'/'back' (x, y) or 'top' (x, z). Returns (point, normal)."""
        if view == "side":
            o, d = V(side * 6.0, b, a), V(-side, 0, 0)
        elif view == "front":
            o, d = V(a * side, b, self.z0 - 6.0), V(0, 0, 1)
        elif view == "back":
            o, d = V(a * side, b, self.z1 + 6.0), V(0, 0, -1)
        else:
            o, d = V(a * side, 8.0, b), V(0, -1, 0)
        p, n, _, _ = self.tree.ray_cast(o, d)
        self.missed = p is None
        if p is None:
            p, n, _, _ = self.tree.find_nearest(o + d * 6.0)
        if n.dot(d) > 0:
            n = -n
        return p, n

    def surface(self, view, a, b, lift, side=1):
        p, n = self.hit(view, a, b, side)
        return p + n * lift, n

    def band(self, view, upper, lower, tag, lift=0.004, n=8, m=1, sides=(1, -1), mat=None):
        """A sheet on the skin between two polylines given in the view's coordinates."""
        ts = sorted({round(t, 4) for line in (upper, lower) for t in params(line)})
        up, low = [along(upper, t) for t in ts], [along(lower, t) for t in ts]
        for side in sides:
            material, tex = look(("light_turn_R" if side > 0 else "light_turn_L") if tag == "turn" else tag)
            cells = []
            for i in range(len(ts) - 1):
                quad = [up[i], up[i + 1], low[i + 1], low[i]]
                if convex(quad):
                    cells.append(quad)
                else:
                    cells += [[quad[0], quad[1], quad[2]], [quad[0], quad[2], quad[3]]]
            self.decal(view, cells, lift, mat or material, tex, side)

    def line(self, view, pts, width, tag="gloss", lift=0.003, sides=(1, -1), step=0.12):
        """A strip of constant width along a polyline, mitred at its corners."""
        left, right = ribbon(pts, width)
        for side in sides:
            material, tex = look(("light_turn_R" if side > 0 else "light_turn_L") if tag == "turn" else tag)
            cells = [[left[i], left[i + 1], right[i + 1], right[i]] for i in range(len(pts) - 1)]
            self.decal(view, cells, lift, material, tex, side)

    def ridge(self, view, pts, width, height, tag="gloss", sides=(1, -1)):
        """A raised moulding: a flat top with walls down to the skin, so what lies within it looks inset."""
        self.line(view, pts, width, tag, height, sides=sides)
        left, right = ribbon(pts, width)
        material, tex = look(tag)
        for edge, outward in ((left, 1), (right, -1)):
            dense = [edge[0]]
            for a, b in zip(edge, edge[1:]):
                k = max(1, int(math.hypot(b[0] - a[0], b[1] - a[1]) / 0.09))
                dense += [(a[0] + (b[0] - a[0]) * (i + 1) / k, a[1] + (b[1] - a[1]) * (i + 1) / k) for i in range(k)]
            for side in sides:
                rows = []
                for a, b in dense:
                    p, n = self.hit(view, a, b, side)
                    rows.append((p, p + n * height, self.missed))
                for (p0, q0, g0), (p1, q1, g1) in zip(rows, rows[1:]):
                    if g0 or g1:
                        continue
                    run = p1 - p0
                    wall = run.cross(self.towards(view, side)) * outward * side * (-1 if view == "back" else 1)
                    self.mesh.quad(p0, p1, q1, q0, material, tex, out=wall)

    def lamp(self, view, upper, lower, kind, guides=(), sides=(1, -1), n=8, frame=0.012):
        """A lamp set into a raised gloss surround: bright reflector, dark lower half and light guides."""
        if self.lod:
            self.band(view, upper, lower, kind, 0.012, sides=sides)
            return
        ring = list(upper) + list(lower)[::-1] + [upper[0]]
        self.ridge(view, ring, frame * 1.6, 0.022, "gloss", sides=sides)
        ts = sorted({round(t, 4) for line in (upper, lower) for t in params(line)})
        mid = [tuple((x + y) * 0.5 for x, y in zip(along(upper, t), along(lower, t))) for t in ts]
        self.band(view, upper, mid, "alloy", 0.006, sides=sides)
        self.band(view, mid, lower, "gunmetal", 0.006, sides=sides)
        for frac, width, tag in guides:
            path = [tuple(x + (y - x) * frac for x, y in zip(along(upper, t), along(lower, t))) for t in ts]
            self.line(view, path, width, tag if tag != "main" else kind, 0.012, sides=sides)
        if not guides:
            self.band(view, upper, lower, kind, 0.010, sides=sides)

    def inner(self, mesh, z0, z1, gap=0.045, step=0.45, ceiling=True, roof_from=None, plain=None):
        """The dark inside: floor, walls to the waist, roof lining and both bulkheads. With `plain`
        (a swatch), the roof lining has that colour and so have walls up beside the windows, seen
        only from across the cabin, so that nobody looks straight through."""
        n = max(2, int((z1 - z0) / step))
        zs = [z0 + (z1 - z0) * i / n for i in range(n + 1)]
        tex = swatch("interior")
        low, high, wall = [0, 1, 3, 6], [9, 10, 11, 13], [6, 9]
        for side in (1, -1):
            for keys in ([low, high] if ceiling else [low]) + ([wall] if plain else []):
                rows = []
                zs_now = zs
                if keys is not low and roof_from is not None:
                    # the lining starts where the roof does, never under the bonnet
                    zs_now = [roof_from] + [z for z in zs if z > roof_from + 0.1]
                for z in zs_now:
                    pts = self.section(z)
                    floor = self.arch(z)
                    row = []
                    for k in keys:
                        x, y = max(0.0, pts[k][0] * self.kx - gap), pts[k][1]
                        if y > self.pivot:
                            y = self.pivot + (y - self.pivot) * self.ky
                        y = y - gap if k >= 9 else max(y + (gap if k < 2 else 0.0), floor + gap)
                        row.append(mesh.v(V(side * x, y, z)))
                    rows.append(row)
                for a, b in zip(rows, rows[1:]):
                    for j in range(len(keys) - 1):
                        f = [a[j], b[j], b[j + 1], a[j + 1]]
                        mesh.face(f if side > 0 else f[::-1], "trim", tex if keys is low else swatch(plain or "interior"))
        for z, facing in ((z0, 1), (z1, -1)):
            pts = self.section(z)
            sill = max(pts[0][1], self.arch(z)) + gap
            belt = pts[6][1] - 0.02
            x = pts[6][0] - gap
            mesh.quad(V(-x, sill, z), V(x, sill, z), V(x, belt, z), V(-x, belt, z), "trim", tex, out=V(0, 0, facing))
            if plain and facing < 0:
                # and above it to the top of the lining, seen from the front only
                up = []
                for k in (9, 10, 11, 13):
                    px, py = max(0.0, pts[k][0] * self.kx - gap), pts[k][1]
                    if py > self.pivot:
                        py = self.pivot + (py - self.pivot) * self.ky
                    up.append((px, py - gap))
                ring = [(x, belt)] + up + [(-px, py) for px, py in reversed(up) if px > 0.01] + [(-x, belt)]
                mesh.face([mesh.v(V(px, py, z)) for px, py in ring], "trim", swatch(plain), out=V(0, 0, facing))


def half(poly, a, b, inside):
    """Clips [(view point, position, normal)] to one side of the line a-b."""
    ex, ey = b[0] - a[0], b[1] - a[1]
    length = math.hypot(ex, ey) or 1.0
    sign = 1.0 if inside else -1.0
    d = [sign * (ex * (q[0][1] - a[1]) - ey * (q[0][0] - a[0])) / length for q in poly]
    out = []
    for i, q in enumerate(poly):
        j = (i + 1) % len(poly)
        if d[i] >= -1e-6:
            out.append(q)
        if (d[i] > 1e-6 and d[j] < -1e-6) or (d[i] < -1e-6 and d[j] > 1e-6):
            t = d[i] / (d[i] - d[j])
            o = poly[j]
            out.append(((q[0][0] + (o[0][0] - q[0][0]) * t, q[0][1] + (o[0][1] - q[0][1]) * t),
                        q[1].lerp(o[1], t), q[2].lerp(o[2], t)))
    return out


def params(pts):
    """How far along the polyline each of its points is, 0 to 1."""
    lengths = [0.0]
    for a, b in zip(pts, pts[1:]):
        lengths.append(lengths[-1] + math.hypot(b[0] - a[0], b[1] - a[1]))
    total = lengths[-1] or 1.0
    return [d / total for d in lengths]


def along(pts, t):
    ts = params(pts)
    for (a, ta), (b, tb) in zip(zip(pts, ts), zip(pts[1:], ts[1:])):
        if t <= tb + 1e-9:
            f = (t - ta) / (tb - ta) if tb > ta else 0.0
            return a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f
    return pts[-1]


def convex(quad):
    signs = set()
    for i in range(4):
        a, b, c = quad[i], quad[(i + 1) % 4], quad[(i + 2) % 4]
        cross = (b[0] - a[0]) * (c[1] - b[1]) - (b[1] - a[1]) * (c[0] - b[0])
        if abs(cross) > 1e-9:
            signs.add(cross > 0)
    return len(signs) <= 1


def ribbon(pts, width):
    """The two edges of a strip of the given width, mitred."""
    left, right = [], []
    closed = len(pts) > 2 and math.hypot(pts[0][0] - pts[-1][0], pts[0][1] - pts[-1][1]) < 1e-6

    def unit(a, b):
        dx, dy = b[0] - a[0], b[1] - a[1]
        d = math.hypot(dx, dy) or 1.0
        return dx / d, dy / d

    for i, p in enumerate(pts):
        before = unit(pts[i - 1], p) if i else (unit(pts[-2], p) if closed else unit(p, pts[1]))
        after = unit(p, pts[i + 1]) if i < len(pts) - 1 else (unit(p, pts[1]) if closed else before)
        nx, ny = -(before[1] + after[1]), before[0] + after[0]
        d = math.hypot(nx, ny) or 1.0
        nx, ny = nx / d, ny / d
        k = width * 0.5 / max(0.45, nx * -after[1] + ny * after[0])
        left.append((p[0] + nx * k, p[1] + ny * k))
        right.append((p[0] - nx * k, p[1] - ny * k))
    return left, right


def resample(pts, n):
    if len(pts) == 1:
        return [pts[0]] * (n + 1)
    lengths = [math.hypot(b[0] - a[0], b[1] - a[1]) for a, b in zip(pts, pts[1:])]
    total = sum(lengths) or 1.0
    out = []
    for i in range(n + 1):
        s = total * i / n
        for (a, b), d in zip(zip(pts, pts[1:]), lengths):
            if s <= d + 1e-9:
                t = s / d if d else 0.0
                out.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))
                break
            s -= d
        else:
            out.append(pts[-1])
    return out


def subdivide(verts, faces, tags, creases, levels):
    """Catmull-Clark with creased edges; every new face keeps its cage face's finish."""
    data = bpy.data.meshes.new("cage")
    data.from_pydata([tuple(v) for v in verts], [], faces)
    names = sorted(set(tags))
    for name in names:
        data.materials.append(bpy.data.materials.get("tag_" + name) or bpy.data.materials.new("tag_" + name))
    data.polygons.foreach_set("material_index", [names.index(t) for t in tags])
    attr = data.attributes.new("crease_edge", "FLOAT", "EDGE")
    attr.data.foreach_set("value", [creases.get((min(e.vertices), max(e.vertices)), 0.0) for e in data.edges])
    obj = bpy.data.objects.new("cage", data)
    bpy.context.scene.collection.objects.link(obj)
    mod = obj.modifiers.new("s", "SUBSURF")
    mod.levels = mod.render_levels = levels
    graph = bpy.context.evaluated_depsgraph_get()
    out = obj.evaluated_get(graph).to_mesh()
    verts2 = [V(*v.co) for v in out.vertices]
    faces2 = [list(p.vertices) for p in out.polygons]
    tags2 = [names[p.material_index] for p in out.polygons]
    bpy.data.objects.remove(obj)
    bpy.data.meshes.remove(data)
    return verts2, faces2, tags2


# ---------------------------------------------------------------- lettering

def lettering(body, side, words, z, y, height, tag="gloss", lift=0.012, weight=0.17, slant=0.2, view="side", solid=False):
    """Stroke lettering on a flank or an end, reading left to right from outside; z (or x) is its middle."""
    unit = height / 6.0
    total = (len(words) * 5.6 - 1.6) * unit
    # which way along the coordinate is to the reader's right
    run = -side if view == "side" else (1 if view == "back" else -1)
    start = -total / 2
    for ch in words:
        for stroke in atlas.GLYPHS.get(ch, "").split("|") if ch != " " else []:
            pts = []
            for part in stroke.split():
                px, py = map(float, part.split(","))
                pts.append((z + run * (start + px * unit + (6 - py) * unit * slant), y + height / 2 - py * unit))
            if solid:
                # where the panel curves, the strokes are clipped from the skin so none of them sinks
                body.line(view, pts, height * weight, tag, lift, sides=(side if view == "side" else 1,))
                continue
            # strokes are shorter than the panels under them: one flat quad each is enough
            material, tex = look(tag)
            s = side if view == "side" else 1
            for (ax, ay), (bx, by) in zip(pts, pts[1:]):
                d = math.hypot(bx - ax, by - ay) or 1.0
                ux, uy = (bx - ax) / d * height * weight * 0.5, (by - ay) / d * height * weight * 0.5
                corners = [(ax - ux - uy, ay - uy + ux), (bx + ux - uy, by + uy + ux), (bx + ux + uy, by + uy - ux), (ax - ux + uy, ay - uy - ux)]
                quad = [body.surface(view, a, b, lift, s)[0] for a, b in corners]
                body.mesh.quad(*quad, material, tex, out=body.towards(view, s))
        start += 5.6 * unit


# ---------------------------------------------------------------- wheels

def revolve(m, x0, outer, profile, segments, phase=0.0):
    """profile: [(x towards the outer face, radius, material, texture)] turned about the axle."""
    rings = []
    for x, rad, _, _ in profile:
        rings.append([m.v(V(x0 + x * outer, rad * math.sin(2 * math.pi * k / segments + phase), rad * math.cos(2 * math.pi * k / segments + phase)))
                      for k in range(segments)] if rad > 0 else [m.v(V(x0 + x * outer, 0, 0))])
    for i in range(len(profile) - 1):
        xa, ra = profile[i][0], profile[i][1]
        xb, rb, mat, tex = profile[i + 1]
        nx, nr = ra - rb, xb - xa
        for k in range(segments):
            j = (k + 1) % segments
            a = 2 * math.pi * (k + 0.5) / segments + phase
            out = V(nx * outer, nr * math.sin(a), nr * math.cos(a))
            if ra <= 0:
                f = [rings[i][0], rings[i + 1][j], rings[i + 1][k]]
            elif rb <= 0:
                f = [rings[i][k], rings[i][j], rings[i + 1][0]]
            else:
                f = [rings[i][k], rings[i][j], rings[i + 1][j], rings[i + 1][k]]
            m.face(f, mat, tex, out=out)


def polar(x, r, a):
    return V(x, r * math.sin(a), r * math.cos(a))


def tyre(m, r, hw, rim, x0, outer, segments, full=True, grooves=False):
    rub = lambda p, c, n: (atlas.TREAD[0] + 3, atlas.TREAD[1] + 3)

    def tread(p, c, n):
        a = math.atan2(c.y, c.z)
        d = (math.atan2(p.y, p.z) - a + math.pi) % (2 * math.pi) - math.pi
        return atlas.TREAD[0] + (((a / (2 * math.pi) * 6) % 0.7) + 0.15 + d * 6 / (2 * math.pi)) * atlas.TREAD[2], \
            atlas.TREAD[1] + (0.5 + max(-0.45, min(0.45, (p.x - x0) / (hw * 2) * 0.9))) * atlas.TREAD[3]
    bev = min(0.045, hw * 0.35)
    prof = [(-hw + 0.04, 0.0, None, None), (-hw, rim, "rubber", flat("gloss")), (-hw, r - bev, "rubber", rub),
            (-hw + bev, r, "rubber", rub), (hw - bev, r, "rubber", tread), (hw, r - bev, "rubber", rub),
            (hw + 0.008, (r + rim) * 0.52, "rubber", rub), (hw - 0.004, rim + 0.008, "rubber", rub)]
    if grooves:
        cuts = []
        for x in (-0.45, 0.0, 0.45):
            c = x * (hw - bev)
            cuts += [(c - 0.018, r, "rubber", tread), (c - 0.010, r - 0.016, "rubber", flat("gloss")),
                     (c + 0.010, r - 0.016, "rubber", flat("gloss")), (c + 0.018, r, "rubber", flat("gloss"))]
        prof = prof[:4] + cuts + prof[4:]
    if not full:
        prof = [prof[0], prof[1], prof[3], prof[4], prof[7]]
    revolve(m, x0, outer, prof, segments)


def wheel(r, width, rim, side, style, dual=False):
    """style: 'fleet' (day cab), 'aero' (electric), 'spoke5', 'spoke6' (4x4 and pickup), 'multi', 'truck', 'steel'."""
    m = Mesh()
    fleet = style == "fleet"
    if fleet:
        style = "truck"
    seg = 24 if r < 0.4 else (40 if fleet else 32)
    hw = width * 0.5
    x0 = width * 0.55 * side if dual else 0.0
    if dual:
        tyre(m, r, hw, rim, -x0, side, 16, False)
    tyre(m, r, hw, rim, x0, side, seg, grooves=style == "truck" and not dual)
    bright = ("metal", flat("alloy"))
    grey = ("metal", flat("gunmetal"))
    black = ("metal", flat("gloss"))
    face = x0 + (hw - 0.004) * side
    if style in ("truck", "steel"):
        metal = bright if style == "truck" else ("metal", sw("steel"))
        # a polished dished disc with hand holes, nuts and a hub cap
        revolve(m, x0, side, [(hw - 0.004, rim + 0.008, None, None), (hw + 0.012, rim - 0.004) + metal,
                              (hw - 0.02, rim * 0.93) + metal, (hw - 0.085, rim * 0.80) + metal,
                              (hw - 0.035, rim * 0.50) + metal, (hw - 0.03, rim * 0.34) + metal,
                              (hw + 0.04, rim * 0.27) + grey, (hw + 0.075, rim * 0.19) + metal, (hw + 0.085, 0.0) + metal], seg)
        if fleet:
            # Embossed sidewall ridge, machined outer flange and stepped bearing cap.
            revolve(m, x0, side, [(hw+.006, r*.875, None, None),
                                   (hw+.011, r*.861, "rubber", flat("gloss")),
                                   (hw+.007, r*.848, "rubber", flat("gloss"))], 40)
            revolve(m, x0, side, [(hw+.005, rim+.003, None, None), (hw+.016, rim-.004)+bright,
                                   (hw+.01, rim-.013)+grey], 40)
            revolve(m, x0, side, [(hw+.068, rim*.217, None, None),
                                   (hw+.087, rim*.19)+bright, (hw+.09, rim*.155)+black,
                                   (hw+.092, 0)+grey], 24)
        for i in range(10):
            a = 2 * math.pi * i / 10
            cr, rr = rim * 0.66, rim * 0.095
            x = x0 + (hw - 0.052) * side
            hole = [m.v(polar(x, cr, a) + V(0.006 * side * math.cos(k * math.pi / 3), rr * math.sin(k * math.pi / 3), rr * math.cos(k * math.pi / 3))) for k in range(6)]
            m.face(hole, "metal", flat("gloss"), out=V(side, 0, 0))
            b = a + math.pi / 10
            if fleet:
                m.tube([polar(x0 + (hw - .034)*side, rim*.42, b), polar(x0 + (hw - .019)*side, rim*.42, b)],
                       .026, 8, *black)
                m.tube([polar(x0 + (hw - .02)*side, rim*.42, b), polar(x0 + (hw + .01)*side, rim*.42, b)],
                       .019, 6, *bright)
                continue
            m.tube([polar(x0 + (hw - 0.033) * side, rim * 0.42, b), polar(x0 + (hw - 0.004) * side, rim * 0.42, b)], 0.018, 5, *metal)
        return m
    # alloys: a dark barrel behind, a bright lip, then the face
    revolve(m, x0, side, [(hw - 0.004, rim + 0.008, None, None), (hw + 0.006, rim - 0.006) + bright,
                          (hw - 0.012, rim * 0.92) + bright, (hw - 0.07, rim * 0.88) + grey,
                          (hw - 0.085, rim * 0.35) + black, (hw - 0.08, 0.0) + black], seg)

    def spoke(a, w_in, w_out, sweep, mat_tex):
        r0, r1 = rim * 0.2, rim * 0.93
        for x_off, r_a, r_b in ((0.004, r0, r1),):
            pa = polar(face + 0.006 * side, r_a, a)
            pb = polar(face - 0.012 * side, r_b, a + sweep)
            ta = polar(0, 1.0, a + math.pi / 2)
            tb = polar(0, 1.0, a + sweep + math.pi / 2)
            f = [pa - ta * w_in / 2, pb - tb * w_out / 2, pb + tb * w_out / 2, pa + ta * w_in / 2]
            back = [p - V(0.035 * side, 0, 0) for p in f]
            m.quad(*f, *mat_tex, out=V(side, 0, 0))
            m.quad(f[0], f[1], back[1], back[0], "metal", flat("gunmetal"), out=-ta)
            m.quad(f[3], f[2], back[2], back[3], "metal", flat("gunmetal"), out=ta)
    if style == "spoke5":
        for i in range(5):
            a = math.pi / 2 + 2 * math.pi * i / 5
            spoke(a - 0.09, rim * 0.12, rim * 0.14, -0.20, bright)
            spoke(a + 0.09, rim * 0.12, rim * 0.14, 0.20, bright)
    elif style == "spoke6":
        for i in range(6):
            a = math.pi / 2 + 2 * math.pi * i / 6
            spoke(a, rim * 0.28, rim * 0.34, 0.0, bright)
            spoke(a, rim * 0.06, rim * 0.09, 0.0, black)
    elif style == "multi":
        for i in range(10):
            a = 2 * math.pi * i / 10
            spoke(a, rim * 0.10, rim * 0.15, 0.22, bright)
    elif style == "aero":
        revolve(m, x0, side, [(hw - 0.012, rim * 0.915, None, None), (hw + 0.008, rim * 0.6) + grey, (hw + 0.016, rim * 0.22) + grey, (hw + 0.018, 0.0) + grey], seg)
        for i in range(5):
            a = math.pi / 2 + 2 * math.pi * i / 5
            pts = [polar(x0 + (hw + 0.0105) * side, rim * 0.30, a), polar(x0 + (hw + 0.004) * side, rim * 0.90, a + 0.20),
                   polar(x0 + (hw + 0.004) * side, rim * 0.90, a + 0.68)]
            m.face([m.v(p + V(0.006 * side, 0, 0)) for p in pts], *bright, out=V(side, 0, 0))
    revolve(m, x0, side, [(hw - 0.02, rim * 0.24, None, None), (hw + 0.022, rim * 0.19) + grey, (hw + 0.028, 0.0) + black], 10)
    return m


# ---------------------------------------------------------------- mirrors, emblems, plates, fittings

def pod(m, centre, size, tag, lod=0, lean=0.0):
    """A rounded housing (mirror cap, roof unit, sensor)."""
    mat, tex = look(tag)
    m.box(centre, size, mat, tex, r=min(size) * 0.42, seg=2 if lod == 0 else 1, pitch=lean)


def car_mirror(m, body, z, y, lod, tag="paint"):
    for side in (1, -1):
        base, _ = body.hit("side", z, y, side)
        head = base + V(side * 0.16, 0.075, 0.015)
        m.tube([base - V(side * 0.02, 0, 0), head - V(side * 0.07, 0.04, 0)], 0.022, 5 if lod == 0 else 3, "trim", flat("gloss"))
        pod(m, head, (0.19, 0.115, 0.085), tag, lod)
        if lod == 0:
            c = head + V(0, 0, 0.044)
            m.quad(c + V(-0.075, -0.04, 0), c + V(0.075, -0.04, 0), c + V(0.075, 0.04, 0), c + V(-0.075, 0.04, 0), "trim", flat("alloy"), out=V(0, 0, 1))
            # the indicator repeater in the cap
            mat, t = look("light_turn_R" if side > 0 else "light_turn_L")
            m.box(head + V(side * 0.01, -0.02, -0.045), (0.12, 0.016, 0.01), mat, t)


def arc(r, a0, a1, n=7, dy=0.0):
    return [(math.cos(math.radians(a0 + (a1 - a0) * i / n)) * r, math.sin(math.radians(a0 + (a1 - a0) * i / n)) * r + dy) for i in range(n + 1)]


EMBLEMS = {
    # our own marks, strokes in a unit square around the centre
    # two rhino horns on a bar
    "kifaru": [[(-0.5, -0.3), (-0.22, -0.08), (-0.16, 0.46), (0.0, -0.06), (0.1, -0.3)], [(0.1, -0.3), (0.3, 0.14), (0.46, -0.3)], [(-0.5, -0.3), (0.46, -0.3)]],
    # buffalo horns over a diamond boss
    "nyati": [[(-0.55, 0.36), (-0.45, 0.04), (-0.2, -0.06), (0.2, -0.06), (0.45, 0.04), (0.55, 0.36)], [(0.0, -0.06), (0.11, -0.24), (0.0, -0.44), (-0.11, -0.24), (0.0, -0.06)]],
    # a water drop with a leaf vein
    "umeme": [[(0.0, 0.52), (0.26, 0.12), (0.34, -0.14), (0.24, -0.38), (0.0, -0.48), (-0.24, -0.38), (-0.34, -0.14), (-0.26, 0.12), (0.0, 0.52)], [(-0.14, -0.26), (-0.04, -0.06), (0.16, 0.08)]],
    # a pair of gazelle horns in a V that does not close
    "duara": [[(-0.46, 0.46), (-0.40, 0.18), (-0.26, -0.14), (-0.08, -0.44)], [(0.46, 0.46), (0.40, 0.18), (0.26, -0.14), (0.08, -0.44)]],
    "twiga": [[(-0.3, -0.5), (-0.05, 0.3), (0.3, 0.5)], [(0.0, -0.5), (0.2, 0.05)]],
}


def emblem(body, view, name, x, y, size, lift=0.02, tag="alloy", pad=False):
    if body.lod:
        return
    if pad:
        # a plain boss that keeps the grille bars clear of the mark
        h = size * 0.66
        body.band(view, [(x - h, y + h), (x + h, y + h)], [(x - h * 0.55, y - h), (x + h * 0.55, y - h)], "gloss", lift - 0.004, sides=(1,))
    for stroke in EMBLEMS[name]:
        body.line(view, [(x + a * size, y + b * size) for a, b in stroke], size * 0.13, tag, lift, sides=(1,), step=size * 0.3)


def plate(m, body, front, y, index, lift=0.028, w=0.52, h=0.13):
    p, _ = body.hit("front" if front else "back", 0.0, y)
    facing = -1 if front else 1
    parts.plate(m, (0, y, p.z + lift * facing), facing, index, not front, w, h)


def wiper(body, m, x0, y0, x1, y1, view="front"):
    """A blade resting on the screen."""
    a, _ = body.surface(view, x0, y0, 0.028)
    b, _ = body.surface(view, x1, y1, 0.032)
    mid, _ = body.surface(view, (x0 + x1) / 2, (y0 + y1) / 2, 0.045)
    m.tube([a, mid, b], 0.009, 4, "trim", flat("gloss"), caps=False)


def people(m, specs, lod=0, who=None):
    for x, y, z, kind, seed in specs:
        if kind == "driver":
            parts.driver(m, (x, y, z), seed, who)
        else:
            parts.person(who or m, (x, y, z), seed)
            parts.seat(m, (x, y, z))
