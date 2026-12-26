"""The player's Duara saloon: its own body, lofted through half cross-sections that follow smooth
curves along the car, with round wheel openings, recesses and panel gaps cut into the finished skin.

It is a modern.Body, so the door (hero_door.py) and the cabin (cabins.py) read it as they read the
others: section(z) gives the same 14 rows. The curves are sampled into the same tables too.
Axes as the game's: -Z forward, +X right.
"""
import math

from mathutils.bvhtree import BVHTree

import atlas
import modern
import modern_cars as cars
from kit import Mesh, V, table
from modern import half

Z0, Z1 = -2.28, 2.41
AXLES, WHEEL_Y, ARCH = (-1.41, 1.41), 0.34, 0.38
WELL = 0.57  # how far in the wheel wells go


def curve(points):
    """A smooth curve through (z, value) points that never overshoots them."""
    xs, ys = [p[0] for p in points], [p[1] for p in points]
    h = [b - a for a, b in zip(xs, xs[1:])]
    d = [(b - a) / w for a, b, w in zip(ys, ys[1:], h)]
    m = [d[0]]
    for i in range(1, len(d)):
        if d[i - 1] * d[i] <= 0:
            m.append(0.0)
        else:
            a, b = 2 * h[i] + h[i - 1], h[i] + 2 * h[i - 1]
            m.append((a + b) / (a / d[i - 1] + b / d[i]))
    m.append(d[-1])

    def at(x):
        if x <= xs[0]:
            return ys[0]
        if x >= xs[-1]:
            return ys[-1]
        i = 0
        while x > xs[i + 1]:
            i += 1
        t = (x - xs[i]) / h[i]
        t2, t3 = t * t, t * t * t
        return ((2 * t3 - 3 * t2 + 1) * ys[i] + (t3 - 2 * t2 + t) * h[i] * m[i]
                + (-2 * t3 + 3 * t2) * ys[i + 1] + (t3 - t2) * h[i] * m[i + 1])
    return at


# ------------------------------------------------------------ the car's lines

# the roof, bonnet and boot lid along the middle
TOP = curve([(Z0, 0.752), (-2.24, 0.795), (-2.16, 0.826), (-1.95, 0.868), (-1.60, 0.920), (-1.25, 0.957),
             (-1.00, 0.986), (-0.75, 1.122), (-0.50, 1.255), (-0.25, 1.364), (-0.02, 1.424), (0.30, 1.450),
             (0.62, 1.449), (0.92, 1.424), (1.20, 1.360), (1.50, 1.245), (1.77, 1.138), (1.95, 1.110),
             (2.15, 1.101), (2.30, 1.115), (2.36, 1.103), (Z1, 1.056)])
# the foot of the side windows, the crest of the wings
BELT = curve([(Z0, 0.718), (-2.16, 0.787), (-1.95, 0.827), (-1.60, 0.878), (-1.25, 0.912), (-0.95, 0.930),
              (-0.40, 0.934), (0.40, 0.948), (1.20, 0.984), (1.70, 1.028), (2.06, 1.058), (2.30, 1.073),
              (Z1, 1.018)])
# the shoulder line
SHOULDER = curve([(Z0, 0.618), (-2.10, 0.705), (-1.80, 0.772), (-1.41, 0.815), (-0.90, 0.832), (0.40, 0.858),
                  (1.41, 0.895), (1.96, 0.924), (2.30, 0.932), (Z1, 0.902)])
SILL = curve([(Z0, 0.292), (-2.14, 0.228), (-1.90, 0.200), (1.80, 0.215), (2.09, 0.300), (Z1, 0.400)])
# half the width at the shoulder
WIDTH = curve([(Z0, 0.745), (-2.20, 0.800), (-2.02, 0.860), (-1.75, 0.903), (-1.41, 0.920), (-0.90, 0.910),
               (0.20, 0.908), (1.00, 0.914), (1.41, 0.920), (1.86, 0.903), (2.15, 0.872), (2.32, 0.830),
               (Z1, 0.778)])
# how far the foot of the glass stands in from the widest point
INSET = curve([(Z0, 0.115), (-1.60, 0.098), (-0.95, 0.072), (1.70, 0.074), (Z1, 0.085)])
# half the width of the roof at the head of the glass
ROOF = curve([(-1.00, 0.705), (-0.50, 0.648), (0.00, 0.612), (0.60, 0.608), (1.10, 0.598), (1.45, 0.620),
              (1.76, 0.690)])
# the side's section under the shoulder: how far in, from the sill (0) to the shoulder (1)
FLANK = curve([(0.0, -0.092), (0.035, -0.052), (0.10, -0.026), (0.22, -0.010), (0.31, -0.012), (0.54, -0.043),
               (0.70, -0.040), (0.85, -0.022), (0.945, -0.008), (1.0, 0.0)])
# how far the two ends stand back: by height, and towards the corners
NOSE = curve([(0.20, 0.048), (0.30, 0.010), (0.43, 0.000), (0.58, 0.000), (0.69, 0.008), (0.79, 0.028),
              (1.2, 0.030)])
TAIL = curve([(0.28, 0.105), (0.43, 0.030), (0.60, 0.000), (0.74, 0.010), (0.90, 0.036), (1.00, 0.022),
              (1.12, 0.034), (1.3, 0.04)])
NOSE_REACH, TAIL_REACH = 0.66, 0.56


def smoothstep(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)


def mix(a, b, t):
    return a + (b - a) * t


def quad_bezier(a, c, b, t):
    u = 1 - t
    return (u * u * a[0] + 2 * u * t * c[0] + t * t * b[0], u * u * a[1] + 2 * u * t * c[1] + t * t * b[1])


# where the points of the side lie between the lower edge and the shoulder
FLANK_T = (0.0, 0.035, 0.11, 0.22, 0.32, 0.43, 0.54, 0.70, 0.85, 0.945, 1.0)
N_LEDGE, N_GLASS, N_EDGE, N_ROOF = 2, 4, 3, 6


class Saloon(modern.Body):
    def __init__(self, c, lod):
        super().__init__(c, lod)
        self.gaps = []

    # -------------------------------------------------------- one half cross-section

    def arch_of(self, z):
        for az in AXLES:
            if abs(z - az) < ARCH:
                return WHEEL_Y + math.sqrt(ARCH * ARCH - (z - az) ** 2)
        return None

    def side_x(self, z, y, sill, shoulder):
        dx = FLANK(max(0.0, min(1.0, (y - sill) / (shoulder - sill))))
        for az in AXLES:
            # the wings swell out round the wheel openings
            d = math.hypot(z - az, y - WHEEL_Y) - ARCH
            if d < 0.34:
                k = 1.0 - smoothstep(max(0.0, d) / 0.34)
                dx = mix(dx, max(dx, -0.014), k)
        return WIDTH(z) + dx

    def profile(self, z, inside=True):
        """[(x, y)] from the middle of the floor to the middle of the roof, always equally many."""
        sill, top, belt, w = SILL(z), TOP(z), BELT(z), WIDTH(z)
        shoulder = min(SHOULDER(z), belt - 0.03)
        arch = self.arch_of(z) if inside else None
        low = max(sill, arch) if arch else sill
        low = min(low, shoulder - 0.02)
        xe = self.side_x(z, low, sill, shoulder)
        well = WELL if abs(abs(z) - 1.41) < 0.55 else min(WELL, xe - 0.08)
        pts = [(0.0, sill), (well, sill), (well, low), (xe - (0.035 if arch else 0.02), low)]
        for t in FLANK_T:
            y = low + (shoulder - low) * t
            pts.append((self.side_x(z, y, sill, shoulder), y))
        xb = w - INSET(z)
        ledge_from, crest = (pts[-1][0], shoulder), (xb, belt)
        lit = (ledge_from[0] - 0.022, shoulder + min(0.022, (belt - shoulder) * 0.5))
        pts += [lit, crest]

        high = top - belt
        g = smoothstep((high - 0.065) / 0.24)
        roof = ROOF(z)
        glass = (mix(xb - 0.050, roof, g), mix(belt + high * 0.42, top - 0.074, g))
        edge = (mix(xb - 0.170, roof - 0.062, g), mix(belt + high * 0.80, top - 0.026, g))
        bulge = 0.016 * g
        for i in range(1, N_GLASS + 1):
            t = i / N_GLASS
            pts.append((mix(xb, glass[0], t) + bulge * math.sin(math.pi * t), mix(belt, glass[1], t)))
        control = (mix((glass[0] + edge[0]) / 2, glass[0] - 0.012, g), mix((glass[1] + edge[1]) / 2, edge[1] - 0.004, g))
        pts += [quad_bezier(glass, control, edge, i / N_EDGE) for i in range(1, N_EDGE + 1)]
        for i in range(1, N_ROOF + 1):
            f = 1.0 - i / N_ROOF
            pts.append((edge[0] * f, top - (top - edge[1]) * f * f))
        return pts

    def section(self, z, arches=True):
        """The 14 rows the door and the cabin read."""
        p = self.profile(z, False)
        i_side = 4
        i_sh = i_side + len(FLANK_T) - 1
        i_belt = i_sh + N_LEDGE
        i_glass = i_belt + N_GLASS
        i_edge = i_glass + N_EDGE
        sill = SILL(z)
        mid = p[i_side + 6]
        belt, glass, edge = p[i_belt], p[i_glass], p[i_edge]
        rows = [(0.0, sill), (p[i_side][0] - 0.03, sill), (p[i_side + 2][0], sill + 0.03), (p[i_side + 3][0], sill + 0.09),
                mid, p[i_sh], belt, (belt[0] - 0.012, belt[1] + 0.016),
                ((belt[0] + glass[0]) / 2, (belt[1] + glass[1]) / 2), glass, edge, p[i_edge + 2], p[i_edge + 3], p[-1]]
        floor = self.arch(z) if arches else -1.0
        return [[x, max(y, floor) if i < 7 else y] for i, (x, y) in enumerate(rows)]

    # -------------------------------------------------------- the skin

    def stations(self):
        density = self.c.get("density", 1.0)
        step = 0.088 / density
        keys = {}
        for end, s in ((Z0, 1), (Z1, -1)):
            for d in (0.0, 0.012, 0.035, 0.068, 0.108, 0.16, 0.23):
                keys[end + s * d] = True
        for az in AXLES:
            n = max(6, int(14 * density))
            for i in range(1, n):
                keys[az - ARCH * math.cos(math.pi * i / n)] = True
            keys[az - ARCH - 0.0015] = True
            keys[az - ARCH + 0.0015] = True
            keys[az + ARCH - 0.0015] = True
            keys[az + ARCH + 0.0015] = True
        for z in (-1.0, -0.93, -0.18, 0.33, 0.43, 0.98, 1.42, 1.76, 2.36, 2.42):
            keys.setdefault(z, True)
        zs = sorted(keys)
        out = [zs[0]]
        for z in zs[1:]:
            n = max(1, int(math.ceil((z - out[-1]) / step - 0.02)))
            a = out[-1]
            out += [a + (z - a) * i / n for i in range(1, n + 1)]
        return out

    def ring(self, z, arches=True):
        """The finished half section at a station, rounded off towards the two ends."""
        pts = [V(x, y, z) for x, y in self.profile(z, arches)]
        d0, d1 = z - Z0, Z1 - z
        d, rr = (d0, 0.105) if d0 < d1 else (d1, 0.075)
        if d < rr:
            inset = rr - math.sqrt(max(0.0, rr * rr - (rr - d) ** 2))
            sill, top, w = SILL(z), TOP(z), WIDTH(z)
            ymid, hh = (sill + top) * 0.5, (top - sill) * 0.5
            for p in pts:
                p.x *= (w - inset) / w
                p.y = ymid + (p.y - ymid) * (1.0 - inset * 0.50 / hh)
        return pts

    @staticmethod
    def shaped(p):
        """The nose and the tail swept back towards their corners, leaning as their profiles say."""
        z = p.z
        corner = (abs(p.x) / 0.92) ** 3.4
        if z - Z0 < NOSE_REACH:
            fall = (1.0 - (z - Z0) / NOSE_REACH) ** 2
            z += fall * (NOSE(p.y) + 0.175 * corner)
        elif Z1 - z < TAIL_REACH:
            fall = (1.0 - (Z1 - z) / TAIL_REACH) ** 2
            z -= fall * (TAIL(p.y) + 0.135 * corner)
        return V(p.x, p.y, z)

    def build(self, mesh, style=None, cap_style=None):
        cols = [self.ring(z) for z in self.stations()]
        verts, index, tris = [], {}, []

        def vert(p):
            key = (round(p.x, 4), round(p.y, 4), round(p.z, 4))
            if key not in index:
                index[key] = len(verts)
                verts.append(self.shaped(p))
            return index[key]

        def face(pts, tag):
            ids = []
            for p in pts:
                i = vert(p)
                if i not in ids:
                    ids.append(i)
            for k in range(1, len(ids) - 1):
                a, b, c = verts[ids[0]], verts[ids[k]], verts[ids[k + 1]]
                if (b - a).cross(c - a).length > 2e-7:
                    tris.append([[ids[0], ids[k], ids[k + 1]], tag])

        def mirrored(p):
            return V(-p.x, p.y, p.z)

        for a, b in zip(cols, cols[1:]):
            in_arch = self.arch_of((a[0].z + b[0].z) / 2) is not None
            for j in range(len(a) - 1):
                tag = "gloss" if j < 3 else "paint"
                if j < 4 and in_arch:  # the wheel wells and their lips: matt, so they never glint
                    tag = "liner"
                quad = [a[j], a[j + 1], b[j + 1], b[j]]
                face(quad, tag)
                face([mirrored(p) for p in quad[::-1]], tag)
        i_side = 4
        i_belt = i_side + len(FLANK_T) - 1 + N_LEDGE
        for col, front in ((cols[0], True), (cols[-1], False)):
            across = col[i_belt:][::-1]  # from the middle out to the corner
            corner = across[-1]
            y0, y1 = col[i_side].y, corner.y
            rows = []
            for j in range(i_side, i_belt + 1):
                edge = col[j]
                v = (edge.y - y0) / (y1 - y0)
                row = [V(t.x / corner.x * edge.x, edge.y + (t.y - y1) * v ** 3, edge.z) for t in across]
                if j == i_belt:
                    row = [V(t.x, t.y, t.z) for t in across]
                rows.append(row)
            for low, up in zip(rows, rows[1:]):
                for u in range(len(across) - 1):
                    quad = [low[u], up[u], up[u + 1], low[u + 1]]
                    if not front:
                        quad = quad[::-1]
                    face(quad, "paint")
                    face([mirrored(p) for p in quad[::-1]], "paint")

        self.V = verts
        self.T = tris
        self.kx, self.ky, self.pivot = 1.0, 1.0, 1.0
        normals = [V(0, 0, 0) for _ in verts]
        for ids, _ in tris:
            a, b, c = (verts[i] for i in ids)
            n = (b - a).cross(c - a)
            for i in ids:
                normals[i] += n
        self.N = [n.normalized() for n in normals]
        self.mesh = mesh
        self.refresh()
        glazing(self)

    def emit(self):
        """As Body's, then the wheel wells are read from a matt swatch, high up where no dust is."""
        liner = [t for t in self.T if t[1] == "liner"]
        for t in liner:
            t[1] = "gloss"
        first, base = len(self.mesh.faces), len(self.mesh.verts)
        super().emit()
        mine = {frozenset(base + i for i in ids) for ids, _ in liner}
        x, y, w, _ = atlas.swatch_box("charcoal")
        for k in range(first, len(self.mesh.faces)):
            ids, mat, uvs = self.mesh.faces[k]
            if frozenset(ids) in mine:
                self.mesh.faces[k] = (ids, mat, [(x + w * 0.5, y + 2.0)] * len(ids))
        for t in liner:
            t[1] = "liner"

    def refresh(self):
        self.tree = BVHTree.FromPolygons(self.V, [t[0] for t in self.T])
        self.facing = {}

    # -------------------------------------------------------- cuts and recesses

    def cut_many(self, view, polys, tag, side=1):
        """As modern.Body.cut, for many convex outlines at once."""
        welded = {(round(p.x, 4), round(p.y, 4), round(p.z, 4)): i for i, p in enumerate(self.V)}
        eye = self.towards(view, side)
        tree = self.tree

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

        def facing(t):
            ids = t[0]
            n = self.N[ids[0]] + self.N[ids[1]] + self.N[ids[2]]
            if n.normalized().dot(eye) <= 0.10:
                return None
            flat = [self.flat(view, self.V[i], side) for i in ids]
            return (flat, min(a for a, _ in flat), max(a for a, _ in flat), min(b for _, b in flat),
                    max(b for _, b in flat))

        info = [facing(t) for t in self.T]
        for poly in polys:
            area = sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(poly, poly[1:] + poly[:1]))
            if abs(area) < 1e-8:
                continue
            if area < 0:
                poly = poly[::-1]
            lo_a, hi_a = min(a for a, _ in poly), max(a for a, _ in poly)
            lo_b, hi_b = min(b for _, b in poly), max(b for _, b in poly)
            add, drop = [], set()
            for t, got in enumerate(info):
                if got is None:
                    continue
                flat, a0, a1, b0, b1 = got
                if a1 < lo_a or a0 > hi_a or b1 < lo_b or b0 > hi_b:
                    continue
                ids, old = self.T[t]
                inside = [(flat[i], self.V[k], self.N[k]) for i, k in enumerate(ids)]
                outside = []
                for ea, eb in zip(poly, poly[1:] + poly[:1]):
                    rest = half(inside, ea, eb, False)
                    inside = half(inside, ea, eb, True)
                    if len(rest) >= 3:
                        outside.append(rest)
                    if not inside:
                        break
                if len(inside) < 3:
                    continue
                centre = sum((self.V[i] for i in ids), V(0, 0, 0)) / 3
                _, _, _, far = tree.ray_cast(centre + eye * 8.0, -eye)
                if far is not None and far < 7.96:
                    continue
                drop.add(t)
                add += keep(inside, tag)
                for piece in outside:
                    add += keep(piece, old)
            if drop:
                self.T = [t for i, t in enumerate(self.T) if i not in drop] + add
                info = [g for i, g in enumerate(info) if i not in drop] + [facing(t) for t in add]
        self.refresh()

    def recess(self, view, polys, depth, floor="gloss", wall="gloss", sides=(1,), straight=True):
        """Sinks what lies within the outlines: walls down from the skin, a floor at the bottom."""
        for side in sides:
            self.cut_many(view, polys, "~", side)
            marked = [t for t in self.T if t[1] == "~"]
            key = lambda i: (round(self.V[i].x, 4), round(self.V[i].y, 4), round(self.V[i].z, 4))
            edges = {(key(t[0][k]), key(t[0][(k + 1) % 3])) for t in marked for k in range(3)}
            walls = [(t[0][k], t[0][(k + 1) % 3]) for t in marked for k in range(3)
                     if (key(t[0][(k + 1) % 3]), key(t[0][k])) not in edges]
            eye = self.towards(view, side)
            sunk = {}

            def down(i):
                way = eye if straight else self.N[i]
                return self.V[i] - way * depth

            def add(p, n):
                self.V.append(p)
                self.N.append(n)
                return len(self.V) - 1

            for t in marked:
                ids = []
                for i in t[0]:
                    if i not in sunk:
                        sunk[i] = add(down(i), self.N[i])
                    ids.append(sunk[i])
                t[0], t[1] = ids, floor
            for a, b in walls:
                # the walls share their points with skin and floor, so the panel stays one piece
                ids = [a, b, sunk[b], sunk[a]]
                self.T.append([[ids[0], ids[1], ids[2]], wall])
                self.T.append([[ids[0], ids[2], ids[3]], wall])
            self.refresh()

    def gap(self, view, pts, sides=(1, -1)):
        """Notes a panel gap; lay_gaps draws them all once the skin is finished."""
        self.gaps += [(view, pts, side) for side in sides]

    def lay_gaps(self, ring, width=0.0055, lift=0.0022):
        """Unbroken dark strips a constant way off the finished skin: (the body's, the door's)."""
        body, leaf = Mesh(), Mesh()
        dark = lambda p, c, n: (0.0, 0.0)
        for view, pts, side in self.gaps:
            run = []
            for a, b in zip(pts, pts[1:]):
                k = max(1, int(math.ceil(math.hypot(b[0] - a[0], b[1] - a[1]) / 0.008)))
                run += [(mix(a[0], b[0], i / k), mix(a[1], b[1], i / k)) for i in range(k)]
            run.append(pts[-1])
            on = []
            for a, b in run:
                p, n = self.hit(view, a, b, side)
                if not self.missed:
                    on.append((p + n * lift, n))
            # points a straight piece would pass close by are left out
            keep = [0]
            for i in range(2, len(on)):
                a, b = on[keep[-1]][0], on[i][0]
                along = (b - a).normalized()
                if (b - a).length > 0.09 or any((on[k][0] - a).cross(along).length > 0.0007 for k in range(keep[-1] + 1, i)):
                    keep.append(i - 1)
            keep.append(len(on) - 1)
            on = [on[k] for k in keep]
            edges = []
            for i, (p, n) in enumerate(on):
                along = on[min(i + 1, len(on) - 1)][0] - on[max(i - 1, 0)][0]
                across = n.cross(along).normalized() * width * 0.5
                edges.append((p + across, p - across))
            for i in range(len(on) - 1):
                mid = (on[i][0] + on[i + 1][0]) / 2
                swings = mid.x > 0.3 and (inside_ring(ring, mid) or off_ring(ring, mid) < 0.006)
                m = leaf if swings else body
                m.quad(edges[i][0], edges[i + 1][0], edges[i + 1][1], edges[i][1], "gap", dark, out=on[i][1] + on[i + 1][1])
        return body, leaf

    def patch(self, view, upper, lower, n=10, m=4, side=1):
        """Rows of points on the skin between two lines, for a lamp's cover."""
        rows = []
        for j in range(m + 1):
            row = []
            for i in range(n + 1):
                a, b = modern.along(upper, i / n), modern.along(lower, i / n)
                p, normal = self.hit(view, mix(a[0], b[0], j / m), mix(a[1], b[1], j / m), side)
                row.append((p, normal))
            rows.append(row)
        return rows


def shader():
    """(point, normal) -> normal. The skin's columns step where the arches are cut into them, and the
    light shows every step; the same surface lofted whole has none, so the skin takes its normals."""
    b = Saloon(dict(SALOON), 0)
    cols = [b.ring(z, False) for z in b.stations()]
    n_rows = len(cols[0])
    verts = [b.shaped(V(p.x * side, p.y, p.z)) for side in (1, -1) for col in cols for p in col]
    faces = []
    for s, side in enumerate((1, -1)):
        first = s * len(cols) * n_rows
        for i in range(len(cols) - 1):
            for j in range(3, n_rows - 1):
                k = first + i * n_rows + j
                quad = [k, k + 1, k + n_rows + 1, k + n_rows]
                faces.append(quad[::-1] if side < 0 else quad)
    normals = [V(0, 0, 0) for _ in verts]
    for f in faces:
        for a, b_, c in ((f[0], f[1], f[2]), (f[0], f[2], f[3])):
            n = (verts[b_] - verts[a]).cross(verts[c] - verts[a])
            for i in (a, b_, c):
                normals[i] += n
    normals = [n.normalized() for n in normals]
    tree = BVHTree.FromPolygons(verts, faces)

    def shade(p, own):
        at, _, index, far = tree.find_nearest(p)
        if at is None or far > 0.008:
            return own
        f = faces[index]
        total, share = V(0, 0, 0), 0.0
        for i in f:
            w = 1.0 / max((verts[i] - at).length, 1e-5) ** 2
            total += normals[i] * w
            share += w
        better = (total / share).normalized()
        if better.dot(own) < 0.0:
            better = -better
        # edges, recesses and the ends (closed by caps the loft has not) keep their own
        # (slivers where the arch is cut in give wild normals of their own: only walls are left alone)
        like = max(0.0, min(1.0, (better.dot(own) - 0.35) / 0.25))
        inner = max(0.0, min(1.0, (min(p.z - Z0, Z1 - p.z) - 0.14) / 0.24))
        return own.lerp(better, like * inner).normalized()

    return shade


# Far off, the same outline lofted coarsely: the rows of the close profile that are kept, and stations.
FAR_LOFTS = (
    ((3, 4, 8, 12, 14, 16, 18, 20, 23, 26, 29),
     (-2.28, -2.23, -2.10, -1.88, -1.788, -1.70, -1.55, -1.41, -1.27, -1.12, -1.032, -0.93, -0.55, -0.18,
      0.33, 0.43, 0.98, 1.032, 1.12, 1.27, 1.41, 1.55, 1.70, 1.788, 2.0, 2.2, 2.34, 2.41)),
    ((3, 14, 16, 20, 29), (-2.28, -2.10, -1.74, -1.41, -0.95, -0.25, 0.40, 1.10, 1.60, 2.15, 2.41)),
)


def far_levels(mesh_type):
    """The two far levels of detail, with the surfaces the traffic model's have: (lod1, lod2)."""
    b = Saloon(dict(SALOON), 0)
    b.build(mesh_type())
    out = []
    for level, (rows, stations) in enumerate(FAR_LOFTS, 1):
        m = mesh_type()
        window = ("trim", modern.sw("window")) if level == 1 else ("paint", modern.flat("gloss"))
        black = ("trim", modern.flat("gloss")) if level == 1 else ("paint", modern.flat("gloss"))
        paint = modern.look("paint")
        rings = [b.ring(z) for z in stations]
        assert len(rings[0]) == 30
        cols = [[[m.v(b.shaped(V(r[j].x * side, r[j].y, r[j].z))) for j in rows] for r in rings] for side in (1, -1)]

        def face(ids, finish, side, out=None):
            ids = [i for k, i in enumerate(ids) if (m.verts[i] - m.verts[ids[k - 1]]).length > 1e-4]
            if len(ids) >= 3:
                m.face(ids[::-1] if side < 0 else ids, finish[0], finish[1], out=out)

        for side, grid in zip((1, -1), cols):
            for i in range(len(stations) - 1):
                z = (stations[i] + stations[i + 1]) / 2
                for k in range(len(rows) - 1):
                    low, high = rows[k], rows[k + 1]
                    finish = paint
                    if high <= 4:
                        finish = black
                    elif low >= 16 and high <= 20 and -0.80 < z < 1.30:
                        finish = window
                    elif low >= (23 if level == 1 else 20) and (-0.95 < z < -0.20 or 1.05 < z < 1.70):
                        finish = window
                    face([grid[i][k], grid[i][k + 1], grid[i + 1][k + 1], grid[i + 1][k]], finish, side)
        for end, front_ in ((0, True), (-1, False)):
            for k in range(len(rows) - 1):
                quad = [cols[0][end][k], cols[1][end][k], cols[1][end][k + 1], cols[0][end][k + 1]]
                face(quad, black if rows[k + 1] <= 4 else paint, 1, V(0, 0, -1 if front_ else 1))
        if level == 1:
            # the lamps, laid just off the skin
            for upper, lower, view, mat in ((TAIL_UP, TAIL_LOW, "back", "light_brake"),
                                            (HEAD_UP, HEAD_LOW, "front", "trim")):
                tex = modern.look("light_brake")[1] if view == "back" else modern.flat("tint")
                for side in (1, -1):
                    got = b.patch(view, upper, lower, 3, 1, side)
                    for i in range(3):
                        quad = [got[0][i], got[0][i + 1], got[1][i + 1], got[1][i]]
                        n = sum((q[1] for q in quad), V(0, 0, 0)).normalized()
                        m.quad(*[q[0] + q[1] * 0.012 for q in quad], mat, tex, out=n)
        else:
            # the wheels are gone this far off: a dark shape stands for each
            for az in AXLES:
                for side in (1, -1):
                    ring = [m.v(V(side * 0.86, WHEEL_Y + 0.33 * math.sin(a), az + 0.33 * math.cos(a)))
                            for a in (math.tau * i / 8 for i in range(8))]
                    m.face(ring, "paint", black[1], out=V(side, 0, 0))
        out.append(m)
    return out


def off_ring(ring, p):
    best = 9.0
    for a, b in zip(ring, ring[1:] + ring[:1]):
        dz, dy = b[0] - a[0], b[1] - a[1]
        f = max(0.0, min(1.0, ((p.z - a[0]) * dz + (p.y - a[1]) * dy) / (dz * dz + dy * dy or 1.0)))
        best = min(best, math.hypot(p.z - a[0] - dz * f, p.y - a[1] - dy * f))
    return best


def inside_ring(ring, p):
    """Within a convex outline given anticlockwise in (z, y)."""
    return all((b[0] - a[0]) * (p.y - a[1]) - (b[1] - a[1]) * (p.z - a[0]) >= 0 for a, b in zip(ring, ring[1:] + ring[:1]))


def ring_of(upper, lower):
    return list(upper) + list(lower)[::-1]


def hull(points):
    import door
    return door.hull(points)


def window_outlines(b):
    """The two side windows in the side view, from the same numbers the cabin's frames use."""
    out = []
    for lf, hf, hr, lr in b.c["windows"]:
        def high(z):
            return b.section(z)[9][1] - 0.010

        def low(z):
            return BELT(z) + 0.014
        pts = [(lf, low(lf)), (lr, low(lr))]
        for i in range(13):
            z = mix(hf, hr, i / 12)
            pts.append((z, max(high(z), low(z) + 0.004)))
        out.append(hull(pts))
    return out


# the two screens seen from above: (z, half width)
SCREEN = ((-0.975, 0.700), (-0.90, 0.690), (-0.60, 0.628), (-0.33, 0.572), (-0.185, 0.530))
BACKLIGHT = ((1.02, 0.505), (1.20, 0.530), (1.50, 0.578), (1.70, 0.615))


def glazing(b):
    for outline in window_outlines(b):
        for side in (1, -1):
            b.cut_many("side", [outline], "glass", side)
    for table_ in (SCREEN, BACKLIGHT):
        pts = [(x, z) for z, x in table_] + [(-x, z) for z, x in table_]
        b.cut_many("top", [hull(pts)], "glass")
    # the pillar between the doors, gloss black
    post = [(0.338, BELT(0.34) + 0.02), (0.422, BELT(0.42) + 0.02), (0.422, b.section(0.42)[9][1] - 0.016),
            (0.338, b.section(0.34)[9][1] - 0.016)]
    for side in (1, -1):
        b.cut_many("side", [post], "gloss", side)
    # black sills between the wheels
    for side in (1, -1):
        b.cut_many("side", [[(-1.04, 0.10), (1.04, 0.10), (1.04, 0.318), (-1.04, 0.318)]], "gloss", side)


def _densely(f, step=0.04):
    n = int((Z1 - Z0) / step) + 1
    return [(Z0 + (Z1 - Z0) * i / n, f(Z0 + (Z1 - Z0) * i / n)) for i in range(n + 1)]


def _no_lines(b, c):
    pass


# The numbers the door, the cabin and the fittings read.
SALOON = dict(
    index=5, z0=Z0, z1=Z1, radius=WHEEL_Y, axles=AXLES, half_width=0.92, roof=1.45, pivot=1.0,
    top=_densely(TOP), belt=_densely(BELT), sill=_densely(SILL), width=_densely(WIDTH),
    roof_width=[(Z0, 0.70), (-1.0, 0.70), (0.0, 0.61), (1.1, 0.60), (Z1, 0.70)],
    arches=tuple((a, WHEEL_Y, ARCH) for a in AXLES),
    seat_seg=1, lining_step=0.5,
    windows=[(-0.93, -0.19, 0.335, 0.335), (0.425, 0.425, 1.03, 1.48)],
    screen=(-1.0, -0.18), rear_screen=(1.05, 1.70),
    cabin=(-0.90, 1.35), dash=-0.76, mirror=(-0.80, 0.985),
    people=[(0.40, 0.52, 0.05, "driver", 64), (-0.38, 0.54, 0.85, "p", 19)], apart=True,
    wipers=((0.58, -0.945, 0.05, -0.79), (0.0, -0.95, -0.52, -0.80)),
    plate_front=0.470, plate_rear=0.758, lamp_at=(0.58, 0.65), arch_tag=None,
    body_class=Saloon, shut_lines=_no_lines, door_edge=0.012,
)


# ------------------------------------------------------------ the two ends and the flanks

def closed(pts):
    return list(pts) + [pts[0]]


def grown(pts, by):
    """A closed outline moved outwards by about this much."""
    cx, cy = sum(p[0] for p in pts) / len(pts), sum(p[1] for p in pts) / len(pts)
    out = []
    for x, y in pts:
        d = math.hypot(x - cx, y - cy) or 1.0
        out.append((x + (x - cx) / d * by, y + (y - cy) / d * by))
    return out


def lens_unit(m, b, view, x, y, radius, side):
    """A small projector: barrel, bright ring, smoked ring and a lens that lights."""
    p, n = b.hit(view, x, y, side)
    n = (n + b.towards(view, side) * 2.0).normalized()
    across = V(0, 1, 0).cross(n).normalized()
    up = n.cross(across)
    axis = [across * math.cos(t * math.pi / 6) + up * math.sin(t * math.pi / 6) for t in range(12)]
    prev = None
    for r, z, tag in ((1.05, 0.0, None), (1.0, 0.016, "gunmetal"), (0.86, 0.019, "chrome"), (0.66, 0.012, "gloss"),
                      (0.48, 0.017, "tint"), (0.24, 0.022, "light_front")):
        ring = [p + n * z + d * (r * radius) for d in axis]
        if prev:
            for i in range(12):
                m.quad(prev[i - 1], prev[i], ring[i], ring[i - 1], *modern.look(tag), out=n)
        prev = ring
    m.face([m.v(q) for q in prev], *modern.look("light_front"), out=n)


# the lamps' outlines: front view and back view, (x, y), the right one
HEAD_UP = [(0.345, 0.698), (0.55, 0.727), (0.73, 0.747), (0.845, 0.752)]
HEAD_LOW = [(0.385, 0.644), (0.58, 0.646), (0.73, 0.670), (0.845, 0.732)]
TAIL_UP = [(0.345, 0.985), (0.56, 1.000), (0.76, 0.999), (0.862, 0.976)]
TAIL_LOW = [(0.385, 0.912), (0.56, 0.898), (0.74, 0.894), (0.862, 0.928)]

GRILLE = [(-0.318, 0.665), (0.318, 0.665), (0.405, 0.622), (0.300, 0.550), (-0.300, 0.550), (-0.405, 0.622)]
INTAKE = [(-0.505, 0.390), (0.505, 0.390), (0.575, 0.345), (0.455, 0.262), (-0.455, 0.262), (-0.575, 0.345)]
FOG = [(0.625, 0.385), (0.775, 0.412), (0.770, 0.345), (0.665, 0.322)]
PLATE_WELL = [(-0.305, 0.678), (0.305, 0.678), (0.335, 0.842), (-0.335, 0.842)]
EXHAUST_X, EXHAUST_Y = 0.50, 0.466

# the clear covers of the lamps, for the game to give them their own glass
COVERS = []
# the panel gaps: the body's and the door's
GAPS = []


def cover(b, view, upper, lower):
    for side in (1, -1):
        COVERS.append(b.patch(view, upper, lower, 12, 4, side))


def covers_mesh(mesh_type):
    m = mesh_type()
    for rows in COVERS:
        high, long = len(rows) - 1, len(rows[0]) - 1

        def lift(j, i):
            dome = math.sin(math.pi * j / high) * min(1.0, 3.0 * math.sin(math.pi * (i + 0.4) / (long + 0.8)))
            p, n = rows[j][i]
            return p + n * (0.003 + 0.013 * dome)

        for j in range(high):
            for i in range(long):
                quad = [(j, i), (j, i + 1), (j + 1, i + 1), (j + 1, i)]
                n = sum((rows[a][c][1] for a, c in quad), V(0, 0, 0)).normalized()
                m.quad(*[lift(a, c) for a, c in quad], "lens", lambda p, cc, nn: (0.0, 0.0), out=n)
    return m


def plate(m, b, front_, y, index):
    """The shared plate, its backing black: the shared swatch turns brown this low down."""
    made = Mesh()
    modern.plate(made, b, front_, y, index, 0.022)
    black = modern.flat("gloss")(None, None, None)
    base = len(m.verts)
    m.verts.extend(made.verts)
    for k, (ids, mat, uvs) in enumerate(made.faces):
        m.faces.append(([base + i for i in ids], mat, uvs if k == 0 else [black] * len(ids)))


def front(m, b):
    del COVERS[:]
    cover(b, "front", HEAD_UP, HEAD_LOW)
    # panel gaps round the bonnet, before anything is sunk into the nose
    b.gap("top", [(0.600, -2.175), (0.690, -1.93), (0.752, -1.55), (0.765, -1.035)])
    b.gap("top", [(-0.766, -1.035), (-0.40, -1.028), (0.0, -1.025), (0.40, -1.028), (0.766, -1.035)], sides=(1,))
    b.gap("top", [(-0.601, -2.175), (-0.35, -2.195), (0.0, -2.205), (0.35, -2.195), (0.601, -2.175)], sides=(1,))
    # the bumper's joint, from the arch to the lamp
    b.gap("side", [(-1.775, 0.660), (-1.90, 0.690), (-2.03, 0.722)])

    b.recess("front", [ring_of(HEAD_UP, HEAD_LOW)], 0.034, "gloss", "gloss", sides=(1, -1), straight=False)
    b.recess("front", [GRILLE], 0.040, "gloss", "gloss")
    b.recess("front", [INTAKE], 0.055, "gloss", "gloss")
    b.recess("front", [FOG], 0.028, "gloss", "gloss", sides=(1, -1), straight=False)
    # the black lip under the bumper, round to the arches
    b.cut_many("front", [[(-0.99, 0.10), (0.99, 0.10), (0.99, 0.261), (-0.99, 0.261)]], "gloss")
    for side in (1, -1):
        b.cut_many("side", [[(-2.45, 0.10), (-1.76, 0.10), (-1.76, 0.272), (-2.45, 0.261)]], "gloss", side)

    b.line("front", [(0.365, 0.686), (0.55, 0.710), (0.72, 0.729), (0.815, 0.739)], 0.014, "drl", 0.008)
    b.line("front", [(0.365, 0.670), (0.55, 0.686)], 0.005, "alloy", 0.006)
    for side in (1, -1):
        lens_unit(m, b, "front", 0.575, 0.679, 0.026, side)
        lens_unit(m, b, "front", 0.662, 0.689, 0.026, side)
    b.line("front", [(0.62, 0.654), (0.73, 0.676), (0.805, 0.712)], 0.011, "turn", 0.008)

    for edge, by in ((HEAD_UP, -0.008), (HEAD_LOW, 0.008)):
        b.line("front", [(x, y + by) for x, y in edge], 0.004, "alloy", 0.006)
    b.line("front", closed(grown(GRILLE, 0.008)), 0.009, "alloy", 0.003, sides=(1,))
    b.line("front", closed(grown(INTAKE, 0.007)), 0.006, "gunmetal", 0.003, sides=(1,))
    for y, half_ in ((0.580, 0.335), (0.610, 0.378), (0.640, 0.370)):
        b.line("front", [(-half_, y), (0.0, y), (half_, y)], 0.007, "gunmetal", 0.016, sides=(1,))
    modern.emblem(b, "front", "duara", 0.0, 0.705, 0.048, 0.006)
    b.line("front", [(0.655, 0.360), (0.750, 0.378)], 0.013, "alloy", 0.008)


def rear(m, b):
    cover(b, "back", TAIL_UP, TAIL_LOW)
    lamp = ring_of(TAIL_UP, TAIL_LOW)
    # the boot lid's gaps
    b.gap("top", [(0.665, 1.83), (0.690, 2.06), (0.668, 2.30)])
    b.gap("top", [(-0.667, 1.83), (0.0, 1.835), (0.667, 1.83)], sides=(1,))
    b.gap("back", [(0.335, 1.030), (0.338, 0.90), (0.365, 0.665), (0.335, 0.648)])
    b.gap("side", [(1.780, 0.662), (1.95, 0.700), (2.045, 0.800), (2.085, 0.952)])
    b.gap("back", [(-0.337, 0.648), (0.0, 0.648), (0.337, 0.648)], sides=(1,))

    b.recess("back", [lamp], 0.024, "gloss", "gloss", sides=(1, -1), straight=False)
    for side in (1, -1):
        b.cut_many("side", [[(2.05, 0.948), (2.36, 0.992), (2.36, 0.912)]], "light_brake", side)
    b.recess("back", [PLATE_WELL], 0.022, "paint", "paint")
    b.recess("back", [[(-0.33, 0.958), (0.33, 0.958), (0.33, 0.992), (-0.33, 0.992)]], 0.012, "gloss", "gloss")
    # the dark lower part of the bumper
    b.cut_many("back", [[(-0.80, 0.15), (0.80, 0.15), (0.80, 0.525), (-0.80, 0.525)]], "gloss")
    for side in (1, -1):
        b.cut_many("side", [[(1.70, 0.10), (2.55, 0.10), (2.55, 0.525), (2.14, 0.525), (1.70, 0.318)]], "gloss", side)
    pipe = [(EXHAUST_X + 0.092 * math.cos(a), EXHAUST_Y + 0.036 * math.sin(a)) for a in (2 * math.pi * i / 12 for i in range(12))]
    b.recess("back", [pipe], 0.060, "gloss", "gloss", sides=(1, -1))

    b.line("back", [(0.375, 0.972), (0.56, 0.984), (0.76, 0.982), (0.865, 0.968)], 0.016, "light_brake", 0.007)
    b.line("back", [(0.405, 0.924), (0.56, 0.914), (0.74, 0.911), (0.860, 0.932)], 0.016, "light_brake", 0.007)
    b.line("back", [(0.62, 0.947), (0.83, 0.950)], 0.013, "turn", 0.007)
    for edge, by in ((TAIL_UP, -0.009), (TAIL_LOW, 0.009)):
        b.line("back", [(x, y + by) for x, y in edge], 0.004, "alloy", 0.006)
    b.line("back", [(-0.315, 0.975), (0.0, 0.977), (0.315, 0.975)], 0.008, "light_brake", 0.005, sides=(1,))
    b.line("back", [(-0.56, 0.528), (0.0, 0.528), (0.56, 0.528)], 0.009, "alloy", 0.004, sides=(1,))
    b.line("back", [(0.66, 0.578), (0.80, 0.584)], 0.022, "light_brake", 0.005)
    for side in (1, -1):
        rim = [b.surface("back", x, y, 0.001, side)[0] for x, y in grown(pipe, 0.003)]
        m.tube(closed(rim), 0.008, 6, *modern.look("alloy"), caps=False)
    flanks(m, b)
    import door
    del GAPS[:]
    GAPS.extend(b.lay_gaps(door.outline("saloon", b)))


def flanks(m, b):
    """Door gaps, flush handles, the fuel flap and the thin surround of the windows."""
    import door

    def over(z):
        return b.section(z)[9][1] + 0.032
    b.gap("side", closed(door.outline("saloon", b)))
    b.gap("side", [(0.375, 0.370), (0.975, 0.370), (0.980, 0.455), (1.025, 0.585), (1.115, 0.695), (1.27, 0.800),
                      (1.44, 0.885), (1.525, 0.995), (1.40, 1.120)] + [(z, over(z)) for z in (1.10, 0.76, 0.42)])
    for z, y in ((0.14, 0.820), (1.08, 0.842)):
        slot = [(z - 0.095, y - 0.006), (z - 0.075, y - 0.020), (z + 0.075, y - 0.018), (z + 0.095, y - 0.003),
                (z + 0.095, y + 0.008), (z + 0.075, y + 0.022), (z - 0.075, y + 0.020), (z - 0.095, y + 0.008)]
        b.recess("side", [slot], 0.009, "gloss", "gloss", sides=(1, -1))
        b.line("side", [(z - 0.078, y + 0.001), (z + 0.078, y + 0.003)], 0.024, "paint", 0.008)
        b.line("side", [(z - 0.070, y + 0.010), (z + 0.070, y + 0.012)], 0.004, "alloy", 0.010)
    b.gap("side", closed([(1.66, 0.835), (1.69, 0.805), (1.77, 0.812), (1.79, 0.84), (1.785, 0.90), (1.76, 0.918),
                             (1.68, 0.912), (1.66, 0.89)]), sides=(-1,))
    for outline in window_outlines(b):
        b.line("side", closed(grown(outline, 0.003)), 0.008, "alloy", 0.004)


def mirror(m, b, z, y, lod, tag="paint"):
    """Door mirrors: a slim stalk and a housing that narrows outwards."""
    for side in (1, -1):
        base, _ = b.hit("side", z, y, side)
        head = base + V(side * 0.155, 0.075, 0.015)

        def ring(dx, ry, rz, lift, back):
            out = []
            for i in range(14):
                a = 2 * math.pi * i / 14
                c, s = math.cos(a), math.sin(a)
                e = lambda v: math.copysign(abs(v) ** 0.7, v)
                # flat towards the rear, where the glass is, round towards the wind
                out.append(head + V(side * dx, lift + ry * e(s), back + rz * e(c) * (1.0 if c < 0 else 0.45)))
            return out
        rings = [ring(-0.085, 0.030, 0.035, -0.012, 0.012), ring(-0.06, 0.052, 0.062, -0.002, 0.005),
                 ring(0.02, 0.060, 0.068, 0.002, 0.0), ring(0.075, 0.052, 0.058, 0.006, 0.006),
                 ring(0.095, 0.028, 0.030, 0.008, 0.016)]
        m.rings(rings, *modern.look(tag))
        m.tube([base - V(side * 0.03, 0.01, 0), head + V(-side * 0.065, -0.035, 0.0)], 0.020, 8, *modern.look("gloss"))
        c = head + V(side * 0.0, 0.0, 0.034)
        m.quad(c + V(-0.062, -0.038, 0), c + V(0.062, -0.038, 0), c + V(0.062, 0.042, 0), c + V(-0.062, 0.042, 0),
               *modern.look("alloy"), out=V(0, 0, 1))
        mat, tex = modern.look("light_turn_R" if side > 0 else "light_turn_L")
        m.box(head + V(side * 0.012, -0.012, -0.068), (0.11, 0.011, 0.008), mat, tex)


def leaf_fit(v):
    """The door's front corners, drawn clear of the body they swing past."""
    if v.y > 0.90 and v.z < -0.90 and v.x < 0.745:
        return V(0.745, v.y, v.z)
    if v.y < 0.3701 and v.x < 0.885 and v.z < -0.75:
        return V(v.x, 0.3735, v.z)
    return v


SALOON["leaf_fit"] = leaf_fit
SALOON.update(front=front, rear=rear, mirror_fn=mirror, plate_fn=plate)
