"""The player's Duara saloon: its own body, lofted through half cross-sections that follow smooth
curves along the car, with round wheel openings, recesses and panel gaps cut into the finished skin.

It is a modern.Body, so the door (hero_door.py) and the cabin (cabins.py) read it as they read the
others: section(z) gives the same 14 rows. The curves are sampled into the same tables too.
Axes as the game's: -Z forward, +X right.
"""
import math

from mathutils.bvhtree import BVHTree

import modern
import modern_cars as cars
from kit import V, table
from modern import half

Z0, Z1 = -2.28, 2.47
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
TOP = curve([(Z0, 0.712), (-2.24, 0.756), (-2.16, 0.788), (-1.95, 0.836), (-1.60, 0.902), (-1.25, 0.950),
             (-1.00, 0.986), (-0.75, 1.122), (-0.50, 1.255), (-0.25, 1.364), (-0.02, 1.424), (0.30, 1.450),
             (0.62, 1.449), (0.92, 1.424), (1.20, 1.360), (1.50, 1.245), (1.78, 1.136), (1.97, 1.108),
             (2.20, 1.100), (2.36, 1.116), (2.42, 1.102), (Z1, 1.052)])
# the foot of the side windows, the crest of the wings
BELT = curve([(Z0, 0.678), (-2.16, 0.748), (-1.95, 0.794), (-1.60, 0.858), (-1.25, 0.902), (-0.95, 0.928),
              (-0.40, 0.934), (0.40, 0.948), (1.20, 0.984), (1.70, 1.028), (2.10, 1.058), (2.36, 1.074),
              (Z1, 1.015)])
# the shoulder line
SHOULDER = curve([(Z0, 0.585), (-2.10, 0.672), (-1.80, 0.752), (-1.41, 0.808), (-0.90, 0.832), (0.40, 0.858),
                  (1.41, 0.895), (2.00, 0.925), (2.36, 0.932), (Z1, 0.900)])
SILL = curve([(Z0, 0.285), (-2.14, 0.225), (-1.90, 0.200), (1.80, 0.208), (2.15, 0.270), (Z1, 0.375)])
# half the width at the shoulder
WIDTH = curve([(Z0, 0.745), (-2.20, 0.800), (-2.02, 0.860), (-1.75, 0.903), (-1.41, 0.920), (-0.90, 0.910),
               (0.20, 0.908), (1.00, 0.914), (1.41, 0.920), (1.90, 0.903), (2.20, 0.872), (2.38, 0.830),
               (Z1, 0.775)])
# how far the foot of the glass stands in from the widest point
INSET = curve([(Z0, 0.115), (-1.60, 0.098), (-0.95, 0.072), (1.70, 0.074), (Z1, 0.085)])
# half the width of the roof at the head of the glass
ROOF = curve([(-1.00, 0.705), (-0.50, 0.648), (0.00, 0.612), (0.60, 0.608), (1.10, 0.598), (1.45, 0.620),
              (1.76, 0.690)])
# the side's section under the shoulder: how far in, from the sill (0) to the shoulder (1)
FLANK = curve([(0.0, -0.092), (0.035, -0.052), (0.10, -0.026), (0.22, -0.010), (0.31, -0.012), (0.54, -0.043),
               (0.70, -0.040), (0.85, -0.016), (0.945, -0.003), (1.0, 0.0)])
# how far the two ends stand back: by height, and towards the corners
NOSE = curve([(0.20, 0.080), (0.30, 0.022), (0.43, 0.000), (0.56, 0.000), (0.66, 0.016), (0.76, 0.040),
              (1.2, 0.040)])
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
FLANK_T = (0.0, 0.025, 0.06, 0.12, 0.21, 0.31, 0.43, 0.55, 0.66, 0.76, 0.85, 0.92, 0.965, 1.0)
N_LEDGE, N_GLASS, N_EDGE, N_ROOF = 3, 5, 3, 7


class Saloon(modern.Body):
    def __init__(self, c, lod):
        super().__init__(c, lod)
        self.covers = []  # the clear covers of the lamps, as rows of points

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
            if d < 0.20 and abs(z - az) < ARCH + 0.20:
                k = 1.0 - smoothstep(max(0.0, d) / 0.20)
                dx = mix(dx, max(dx, -0.002), k)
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
        control = (w - 0.030, shoulder + min(0.028, (belt - shoulder) * 0.4))
        pts += [quad_bezier(ledge_from, control, crest, i / N_LEDGE) for i in range(1, N_LEDGE + 1)]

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
        mid = p[i_side + 7]
        belt, glass, edge = p[i_belt], p[i_glass], p[i_edge]
        rows = [(0.0, sill), (p[i_side][0] - 0.03, sill), (p[i_side + 2][0], sill + 0.03), (p[i_side + 3][0], sill + 0.09),
                mid, p[i_sh], belt, (belt[0] - 0.012, belt[1] + 0.016),
                ((belt[0] + glass[0]) / 2, (belt[1] + glass[1]) / 2), glass, edge, p[i_edge + 2], p[i_edge + 4], p[-1]]
        floor = self.arch(z) if arches else -1.0
        return [[x, max(y, floor) if i < 7 else y] for i, (x, y) in enumerate(rows)]

    # -------------------------------------------------------- the skin

    def stations(self):
        density = self.c.get("density", 1.0)
        step = 0.078 / density
        keys = {}
        for end, s in ((Z0, 1), (Z1, -1)):
            for d in (0.0, 0.008, 0.022, 0.042, 0.068, 0.105, 0.155, 0.215):
                keys[end + s * d] = True
        for az in AXLES:
            n = max(6, int(18 * density))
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

    def ring(self, z):
        """The finished half section at a station, rounded off towards the two ends."""
        pts = [V(x, y, z) for x, y in self.profile(z)]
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
            for j in range(len(a) - 1):
                tag = "black" if j < 3 else "paint"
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
                p, q, r, s = self.V[a], self.V[b], down(b), down(a)
                n = (q - p).cross(r - p)
                if n.length < 1e-9:
                    continue
                n.normalize()
                ids = [add(x.copy(), n) for x in (p, q, r, s)]
                self.T.append([[ids[0], ids[1], ids[2]], wall])
                self.T.append([[ids[0], ids[2], ids[3]], wall])
            self.refresh()

    def groove(self, view, pts, width=0.0055, depth=0.008, sides=(1, -1)):
        """A panel gap: narrow, with depth, dark at the bottom."""
        dense = [pts[0]]
        for a, b in zip(pts, pts[1:]):
            k = max(1, int(math.hypot(b[0] - a[0], b[1] - a[1]) / 0.16))
            dense += [(mix(a[0], b[0], (i + 1) / k), mix(a[1], b[1], (i + 1) / k)) for i in range(k)]
        left, right = modern.ribbon(dense, width)
        quads = [[left[i], left[i + 1], right[i + 1], right[i]] for i in range(len(dense) - 1)]
        self.recess(view, quads, depth, "gloss", "gloss", sides=sides, straight=False)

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


def _nothing(m, b):
    pass


# The numbers the door, the cabin and the fittings read.
SALOON = dict(
    index=5, z0=Z0, z1=Z1, radius=WHEEL_Y, axles=AXLES, half_width=0.92, roof=1.45, pivot=1.0,
    top=_densely(TOP), belt=_densely(BELT), sill=_densely(SILL), width=_densely(WIDTH),
    roof_width=[(Z0, 0.70), (-1.0, 0.70), (0.0, 0.61), (1.1, 0.60), (Z1, 0.70)],
    arches=tuple((a, WHEEL_Y, ARCH) for a in AXLES),
    windows=[(-0.93, -0.19, 0.335, 0.335), (0.425, 0.425, 1.03, 1.48)],
    screen=(-1.0, -0.18), rear_screen=(1.05, 1.70),
    cabin=(-0.90, 1.35), dash=-0.76, mirror=(-0.80, 0.985),
    people=[(0.40, 0.52, 0.05, "driver", 64), (-0.38, 0.54, 0.85, "p", 19)], apart=True,
    wipers=((0.58, -0.945, 0.05, -0.79), (0.0, -0.95, -0.52, -0.80)),
    plate_front=0.470, plate_rear=0.775, lamp_at=(0.58, 0.65), arch_tag=None,
    body_class=Saloon, shut_lines=_no_lines, front=_nothing, rear=_nothing,
)


def _front_stub(m, b):
    b.band("front", [(0.40, 0.668), (0.72, 0.70)], [(0.42, 0.625), (0.72, 0.63)], "light_front", 0.004)
    b.band("front", [(0.56, 0.61), (0.72, 0.615)], [(0.56, 0.59), (0.72, 0.595)], "turn", 0.004)


def _rear_stub(m, b):
    b.band("back", [(0.40, 0.99), (0.78, 0.99)], [(0.42, 0.91), (0.78, 0.91)], "light_brake", 0.004)


SALOON.update(front=_front_stub, rear=_rear_stub)
