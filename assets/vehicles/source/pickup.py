"""The player's Duara double cab: its own body, made as the saloon's is (saloon.py): half
cross-sections lofted along smooth curves, with round wheel openings, recesses and panel gaps cut
into the finished skin. The cab and the load bed are two lofts with a gap between them; the bed's
section runs over the rail and down inside, so it has walls, a floor and wheel tubs of its own.

section(z) gives the 14 rows the door (hero_door.py) and the cabin (cabins.py) read.
Axes as the game's: -Z forward, +X right.
"""
import math

import atlas
import modern
import saloon
from kit import Mesh, V, table
from saloon import curve, mix, quad_bezier, smoothstep, closed, grown, ring_of

Z0, Z1 = -2.55, 2.65
CAB_END, BED_START = 0.975, 1.005
AXLES, WHEEL_Y, ARCH = (-1.60, 1.60), 0.40, 0.52
WELL = 0.44  # how far in the wheel wells go
FLOOR = 0.84  # of the load bed

# ------------------------------------------------------------ the car's lines

# the roof and bonnet along the middle
TOP = curve([(Z0, 1.135), (-2.47, 1.175), (-2.36, 1.200), (-2.0, 1.235), (-1.55, 1.268), (-1.16, 1.298),
             (-1.02, 1.385), (-0.82, 1.560), (-0.60, 1.715), (-0.42, 1.772), (-0.10, 1.800), (0.45, 1.803),
             (0.85, 1.788), (Z1, 1.77)])
# the foot of the side windows, the crest of the wings, the top of the bed's rail
BELT = curve([(Z0, 1.078), (-2.40, 1.122), (-2.0, 1.168), (-1.50, 1.205), (-1.10, 1.228), (-0.40, 1.245),
              (0.60, 1.270), (1.00, 1.285), (2.40, 1.285), (Z1, 1.265)])
# the shoulder line, from the lamp over both doors into the bed
SHOULDER = curve([(Z0, 0.985), (-2.35, 1.055), (-1.60, 1.100), (-1.00, 1.105), (0.40, 1.120), (1.60, 1.135),
                  (Z1, 1.125)])
SILL = curve([(Z0, 0.600), (-2.40, 0.510), (-2.18, 0.470), (-1.10, 0.500), (1.10, 0.500), (2.20, 0.540),
              (2.45, 0.640), (Z1, 0.660)])
# half the width at the shoulder
WIDTH = curve([(Z0, 0.800), (-2.46, 0.865), (-2.25, 0.912), (-1.60, 0.932), (-1.00, 0.915), (0.60, 0.915),
               (1.00, 0.920), (1.60, 0.934), (2.30, 0.924), (Z1, 0.905)])
# how far the foot of the glass stands in from the widest point
INSET = curve([(Z0, 0.110), (-1.60, 0.085), (-1.05, 0.062), (Z1, 0.062)])
# half the width of the roof at the head of the glass
ROOF = curve([(-1.16, 0.765), (-0.60, 0.712), (0.0, 0.705), (0.60, 0.705), (Z1, 0.700)])
# the side's section under the shoulder: how far in, from the sill (0) to the shoulder (1)
FLANK = curve([(0.0, -0.060), (0.05, -0.028), (0.12, -0.012), (0.30, -0.016), (0.55, -0.038), (0.72, -0.034),
               (0.86, -0.020), (0.945, -0.003), (1.0, 0.0)])
# how far the nose stands back, by height and towards the corners
NOSE = curve([(0.45, 0.080), (0.58, 0.022), (0.68, 0.000), (0.90, 0.004), (1.04, 0.022), (1.12, 0.058), (1.30, 0.11)])

# where the points of the side lie between the lower edge and the shoulder
FLANK_T = saloon.FLANK_T
N_LEDGE, N_GLASS, N_EDGE, N_ROOF = 2, 4, 3, 6
I_SIDE = 4
I_SHOULDER = I_SIDE + len(FLANK_T) - 1
I_BELT = I_SHOULDER + N_LEDGE
CORNER_C, CORNER_S = math.cos(math.radians(30)), math.sin(math.radians(30))


def rounded(outline, radius, n=6):
    """A convex outline with its corners rounded off, n pieces to a corner."""
    out = []
    for i, p in enumerate(outline):
        a, b = outline[i - 1], outline[(i + 1) % len(outline)]
        ax, ay, bx, by = a[0] - p[0], a[1] - p[1], b[0] - p[0], b[1] - p[1]
        la, lb = math.hypot(ax, ay), math.hypot(bx, by)
        if -(ax * bx + ay * by) / (la * lb) > math.cos(math.radians(25)):
            out.append(p)
            continue
        ka, kb = min(radius, la * 0.45) / la, min(radius, lb * 0.45) / lb
        start, end = (p[0] + ax * ka, p[1] + ay * ka), (p[0] + bx * kb, p[1] + by * kb)
        out += [quad_bezier(start, p, end, k / n) for k in range(n + 1)]
    return out


def neutral(mesh):
    """The dark trims are black plastic: their colour is read high above the red murram dust, which
    the swatches would otherwise gather low on the car."""
    boxes = [atlas.swatch_box(name) for name in ("trim", "under")]
    for ids, mat, uvs in mesh.faces:
        if mat != "trim":
            continue
        for x, y, w, h in boxes:
            if all(abs(u - (x + w * 0.5)) < 0.5 and y - 0.5 <= v <= y + h + 0.5 for u, v in uvs):
                uvs[:] = [(x + w * 0.5, y + 2.0)] * len(ids)
                break


class Pickup(saloon.Saloon):

    # -------------------------------------------------------- one half cross-section

    def arch_of(self, z):
        for az in AXLES:
            if abs(z - az) < ARCH:
                return WHEEL_Y + math.sqrt(ARCH * ARCH - (z - az) ** 2)
        return None

    def side_x(self, z, y, sill, shoulder):
        dx = FLANK(max(0.0, min(1.0, (y - sill) / (shoulder - sill))))
        for az in AXLES:
            # the wings swell softly round the wheels
            d = math.hypot(z - az, y - WHEEL_Y) - ARCH
            if d < 0.24:
                k = 1.0 - smoothstep(max(0.0, d) / 0.24)
                dx = mix(dx, max(dx, -0.012), k)
        return WIDTH(z) + dx

    def profile(self, z, inside=True):
        """[(x, y)] from the middle of the floor to the middle of the roof or bed, always 30."""
        sill, belt, w = SILL(z), BELT(z), WIDTH(z)
        shoulder = min(SHOULDER(z), belt - 0.03)
        arch = self.arch_of(z) if inside else None
        low = max(sill, arch) if arch else sill
        low = min(low, shoulder - 0.02)
        xe = self.side_x(z, low, sill, shoulder)
        pts = [(0.0, sill), (WELL, sill), (WELL, low), (xe - (0.04 if arch else 0.02), low)]
        for t in FLANK_T:
            # the rows stay level and only gather on the arch's edge, so the side shades smoothly
            y = max(low, sill + (shoulder - sill) * t)
            pts.append((self.side_x(z, y, sill, shoulder), y))
        xb = w - INSET(z)
        lit = (pts[-1][0] - 0.034, shoulder + min(0.024, (belt - shoulder) * 0.5))
        pts += [lit, (xb, belt)]
        if z > CAB_END + 0.01:
            return pts + self.bed_inside(z, xb, belt)

        top = TOP(z)
        high = top - belt
        g = smoothstep((high - 0.075) / 0.26)
        roof = ROOF(z)
        glass = (mix(xb - 0.060, roof, g), mix(belt + high * 0.42, top - 0.082, g))
        edge = (mix(xb - 0.185, roof - 0.058, g), mix(belt + high * 0.80, top - 0.030, g))
        bulge = 0.010 * g
        for i in range(1, N_GLASS + 1):
            t = i / N_GLASS
            pts.append((mix(xb, glass[0], t) + bulge * math.sin(math.pi * t), mix(belt, glass[1], t)))
        control = (mix((glass[0] + edge[0]) / 2, glass[0] - 0.006, g), mix((glass[1] + edge[1]) / 2, edge[1] - 0.002, g))
        pts += [quad_bezier(glass, control, edge, i / N_EDGE) for i in range(1, N_EDGE + 1)]
        # two soft ridges along the bonnet
        ridge = 0.026 * (1.0 - smoothstep((z + 1.5) / 0.36)) * smoothstep((z - Z0 - 0.02) / 0.22)
        for i in range(1, N_ROOF + 1):
            f = 1.0 - i / N_ROOF
            x = edge[0] * f
            y = top - (top - edge[1]) * f ** (2.0 if g > 0.5 else 2.6)
            if i == 2:
                y += ridge
            elif i == 3:
                y -= ridge * 0.25
            pts.append((x, y))
        return pts

    def bed_inside(self, z, xb, belt):
        """Over the rail, down the inner wall and across the floor, 13 points as the cab has."""
        arch = self.arch_of(z)
        floor = max(FLOOR, arch + 0.05) if arch else FLOOR
        floor = min(floor, belt - 0.10)
        rail = [(xb - 0.012, belt + 0.016), (xb - 0.040, belt + 0.022), (xb - 0.075, belt + 0.016),
                (xb - 0.088, belt - 0.008)]
        wall = [(xb - 0.090, belt - 0.05), (xb - 0.095, (belt + floor) / 2), (xb - 0.105, floor)]
        if floor > FLOOR + 0.001:
            across = [(0.62, floor), (0.57, floor - 0.02), (0.545, FLOOR), (0.36, FLOOR), (0.18, FLOOR), (0.0, FLOOR)]
        else:
            across = [(xb * f, FLOOR) for f in (0.74, 0.60, 0.45, 0.30, 0.15, 0.0)]
        return rail + wall + across

    def section(self, z, arches=True):
        """The 14 rows the door and the cabin read."""
        p = self.profile(min(z, CAB_END), False)
        i_glass = I_BELT + N_GLASS
        i_edge = i_glass + N_EDGE
        sill = SILL(z)
        belt, glass, edge = p[I_BELT], p[i_glass], p[i_edge]
        rows = [(0.0, sill), (p[I_SIDE][0] - 0.03, sill), (p[I_SIDE + 2][0], sill + 0.03),
                (p[I_SIDE + 3][0], sill + 0.09), p[I_SIDE + 6], p[I_SHOULDER], belt,
                (belt[0] - 0.012, belt[1] + 0.016), ((belt[0] + glass[0]) / 2, (belt[1] + glass[1]) / 2), glass, edge,
                p[i_edge + 2], p[i_edge + 3], p[-1]]
        floor = self.arch(z) if arches else -1.0
        return [[x, max(y, floor) if i < 7 else y] for i, (x, y) in enumerate(rows)]

    # -------------------------------------------------------- the view round a front corner

    # "corner": from ahead and a little outwards, so that a headlamp can wrap round the wing.
    # Its two coordinates are (across the view, height).

    @staticmethod
    def flat(view, p, side):
        if view == "corner":
            return p.x * side * CORNER_C + p.z * CORNER_S, p.y
        return saloon.Saloon.flat(view, p, side)

    @staticmethod
    def towards(view, side):
        if view == "corner":
            return V(side * CORNER_S, 0, -CORNER_C)
        return saloon.Saloon.towards(view, side)

    def hit(self, view, a, b, side=1):
        if view != "corner":
            return super().hit(view, a, b, side)
        eye = self.towards(view, side)
        o = V(side * CORNER_C * a, b, CORNER_S * a) + eye * 6.0
        p, n, _, _ = self.tree.ray_cast(o, -eye)
        self.missed = p is None
        if p is None:
            p, n, _, _ = self.tree.find_nearest(o - eye * 6.0)
        if n.dot(eye) < 0:
            n = -n
        return p, n

    # -------------------------------------------------------- the skin

    def stations(self, z0=Z0, z1=CAB_END):
        density = self.c.get("density", 1.0)
        step = 0.195 / density
        keys = {z0: True, z1: True}
        ends = ((z0, 1), (z1, -1))
        for end, s in ends:
            for d in ((0.014, 0.04, 0.08, 0.135, 0.20, 0.27) if end == Z0 else (0.012, 0.035, 0.07)):
                keys[end + s * d] = True
        for az in AXLES:
            n = max(6, int(10 * density))
            for i in range(1, n):
                keys[az - ARCH * math.cos(math.pi * i / n)] = True
            for off in (-0.0015, 0.0015):
                keys[az - ARCH + off] = True
                keys[az + ARCH + off] = True
        for z in (-1.16, -1.04, -0.97, -0.54, -0.13, -0.06, 0.66, 0.74):
            keys[z] = True
        zs = sorted(z for z in keys if z0 - 1e-6 <= z <= z1 + 1e-6)
        out = [zs[0]]
        for z in zs[1:]:
            n = max(1, int(math.ceil((z - out[-1]) / step - 0.02)))
            a = out[-1]
            out += [a + (z - a) * i / n for i in range(1, n + 1)]
        return out

    def bed_stations(self):
        return self.stations(BED_START, Z1)

    def ring(self, z, arches=True):
        """The finished half section at a station, rounded off towards the ends of its loft."""
        pts = [V(x, y, z) for x, y in self.profile(z, arches)]
        if z <= CAB_END + 0.01:
            d0, d1, r0, r1 = z - Z0, CAB_END - z, 0.135, 0.045
        else:
            d0, d1, r0, r1 = z - BED_START, Z1 - z, 0.025, 0.05
        d, rr = (d0, r0) if d0 < d1 else (d1, r1)
        if d < rr:
            inset = rr - math.sqrt(max(0.0, rr * rr - (rr - d) ** 2))
            sill, top, w = SILL(z), max(p.y for p in pts), WIDTH(z)
            ymid, hh = (sill + top) * 0.5, (top - sill) * 0.5
            for p in pts:
                p.x *= (w - inset) / w
                p.y = ymid + (p.y - ymid) * (1.0 - inset * 0.50 / hh)
        return pts

    @staticmethod
    def shaped(p):
        """The nose swept back towards its corners, leaning as its profile says."""
        z = p.z
        corner = (abs(p.x) / 0.92) ** 3.6
        if z - Z0 < 0.60:
            fall = (1.0 - (z - Z0) / 0.60) ** 2
            z += fall * (NOSE(p.y) + 0.15 * corner)
        elif Z1 - z < 0.30:
            fall = (1.0 - (Z1 - z) / 0.30) ** 2
            z -= fall * 0.04 * corner
        return V(p.x, p.y, z)

    def build(self, mesh, style=None, cap_style=None):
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

        def both(quad, tag):
            face(quad, tag)
            face([mirrored(p) for p in quad[::-1]], tag)

        def loft(cols, bed):
            for a, b in zip(cols, cols[1:]):
                in_arch = self.arch_of((a[0].z + b[0].z) / 2) is not None
                for j in range(len(a) - 1):
                    tag = "gloss" if j < 3 else "paint"
                    if j < 4 and in_arch:
                        tag = "liner"
                    if bed and j >= I_BELT:
                        tag = "lower"  # the rail's cap and the bed's liner
                    both([a[j], a[j + 1], b[j + 1], b[j]], tag)

        def cab_cap(col, front):
            """A nose or a back wall: rows from the sill to the belt, the top following the roof."""
            across = col[I_BELT:][::-1]
            corner = across[-1]
            y0, y1 = col[I_SIDE].y, corner.y
            rows = []
            for j in range(I_SIDE, I_BELT + 1):
                edge = col[j]
                v = (edge.y - y0) / (y1 - y0)
                row = [V(t.x / corner.x * edge.x, edge.y + (t.y - y1) * v ** 3, edge.z) for t in across]
                if j == I_BELT:
                    row = [V(t.x, t.y, t.z) for t in across]
                rows.append(row)
            for low, up in zip(rows, rows[1:]):
                for u in range(len(across) - 1):
                    quad = [low[u], up[u], up[u + 1], low[u + 1]]
                    both(quad if front else quad[::-1], "paint")
            # the floor's edge below the side points
            for j in range(I_SIDE):
                a, b = col[j], col[j + 1]
                both([a, V(0, a.y, a.z), V(0, b.y, b.z), b] if front else [b, V(0, b.y, b.z), V(0, a.y, a.z), a], "gloss")

        def bed_cap(col, front):
            """The bulkhead or the tailgate: a flat wall up to the rail, with its cap and inner side."""
            zc = col[0].z
            for j in range(0, I_BELT):
                a, b = col[j], col[j + 1]
                for k in range(3):
                    s, t = k / 3.0, (k + 1) / 3.0
                    quad = [V(a.x * s, a.y, a.z), V(b.x * s, b.y, b.z), V(b.x * t, b.y, b.z), V(a.x * t, a.y, a.z)]
                    both(quad if front else quad[::-1], "paint" if j >= 3 else "gloss")
            out_z, in_z = zc, zc + (0.065 if front else -0.065)
            top_x = col[I_BELT].x
            rail = col[I_BELT].y
            for k in range(3):
                s, t = top_x * k / 3.0, top_x * (k + 1) / 3.0
                cap = [V(s, rail, out_z), V(s, rail + 0.022, (out_z + in_z) / 2), V(t, rail + 0.022, (out_z + in_z) / 2),
                       V(t, rail, out_z)]
                both(cap if front else cap[::-1], "lower")
                cap = [V(s, rail + 0.022, (out_z + in_z) / 2), V(s, rail, in_z), V(t, rail, in_z),
                       V(t, rail + 0.022, (out_z + in_z) / 2)]
                both(cap if front else cap[::-1], "lower")
                wall = [V(s, rail, in_z), V(s, FLOOR, in_z), V(t, FLOOR, in_z), V(t, rail, in_z)]
                both(wall if front else wall[::-1], "lower")

        cab = [self.ring(z) for z in self.stations()]
        bed = [self.ring(z) for z in self.bed_stations()]
        loft(cab, False)
        loft(bed, True)
        cab_cap(cab[0], True)
        cab_cap(cab[-1], False)
        bed_cap(bed[0], True)
        bed_cap(bed[-1], False)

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


# ------------------------------------------------------------ the glass and the dark parts

WINDOWS = [(-0.965, -0.535, -0.135, -0.135), (-0.035, -0.035, 0.66, 0.75)]
# the screen seen from above: (z, half width); the rear window seen from behind
SCREEN = ((-1.150, 0.775), (-1.04, 0.758), (-0.85, 0.715), (-0.66, 0.668), (-0.575, 0.645))
BACK_WINDOW = [(-0.60, 1.375), (0.60, 1.375), (0.63, 1.41), (0.585, 1.665), (0.54, 1.695), (-0.54, 1.695),
               (-0.585, 1.665), (-0.63, 1.41)]


def window_outlines(b):
    """The two side windows in the side view, from the same numbers the cabin's frames use."""
    out = []
    for lf, hf, hr, lr in b.c["windows"]:
        def high(z):
            return b.section(z)[9][1] - 0.012

        def low(z):
            return BELT(z) + 0.016
        pts = [(lf, low(lf)), (lr, low(lr))]
        for i in range(13):
            z = mix(hf, hr, i / 12)
            pts.append((z, max(high(z), low(z) + 0.004)))
        out.append(saloon.hull(pts))
    return out


def glazing(b):
    for outline in window_outlines(b):
        for side in (1, -1):
            b.cut_many("side", [outline], "glass", side)
    pts = [(x, z) for z, x in SCREEN] + [(-x, z) for z, x in SCREEN]
    b.cut_many("top", [saloon.hull(pts)], "glass")
    b.cut_many("back", [saloon.hull(BACK_WINDOW)], "glass")
    # the pillar between the doors, gloss black
    post = [(-0.130, BELT(-0.13) + 0.012), (-0.040, BELT(-0.04) + 0.012), (-0.040, b.section(-0.04)[9][1] - 0.008),
            (-0.130, b.section(-0.13)[9][1] - 0.008)]
    for side in (1, -1):
        b.cut_many("side", [post], "gloss", side)
    # dark cladding along the sills
    for side in (1, -1):
        b.cut_many("side", [[(-1.12, 0.10), (0.98, 0.10), (0.98, 0.625), (-1.12, 0.625)]], "lower", side)


def _densely(f, step=0.04):
    n = int((Z1 - Z0) / step) + 1
    return [(Z0 + (Z1 - Z0) * i / n, f(Z0 + (Z1 - Z0) * i / n)) for i in range(n + 1)]


def _no_lines(b, c):
    pass


# The numbers the door, the cabin and the fittings read.
PICKUP = dict(
    index=7, z0=Z0, z1=Z1, radius=WHEEL_Y, axles=AXLES, half_width=0.945, roof=1.80, pivot=1.0,
    top=_densely(TOP), belt=_densely(BELT), sill=_densely(SILL), width=_densely(WIDTH),
    roof_width=[(Z0, 0.76), (-1.16, 0.765), (-0.60, 0.712), (0.0, 0.705), (Z1, 0.70)],
    arches=tuple((a, WHEEL_Y, ARCH) for a in AXLES),
    seat_seg=1, lining_step=0.8, rod_sides=4, smooth_mirrors=True, door_depth=0.090, dash_wide=1.46,
    windows=WINDOWS,
    screen=(-1.16, -0.58), rear_screen=None,
    cabin=(-1.05, 0.70), dash=-0.92, mirror=(-0.93, 1.30),
    people=[(0.42, 0.90, -0.30, "driver", 17), (-0.42, 0.90, -0.30, "p", 6)], apart=True,
    wipers=((0.62, -1.10, 0.08, -0.96), (0.02, -1.11, -0.56, -0.97)),
    plate_front=0.722, plate_rear=0.955, lamp_at=(0.70, 1.02), arch_tag=None,
    body_class=Pickup, shut_lines=_no_lines, door_edge=0.012,
)


# ------------------------------------------------------------ the ends

# the lamps' outlines: front view and back view, (x, y), the right one
HEAD_UP = [(-0.815, 1.048), (-0.69, 1.060), (-0.52, 1.066), (-0.345, 1.060)]  # in the corner view
HEAD_LOW = [(-0.785, 0.945), (-0.66, 0.930), (-0.52, 0.942), (-0.345, 1.008)]
HEAD = rounded(ring_of(HEAD_UP, HEAD_LOW), 0.035)
TAIL_UP = [(0.708, 1.214), (0.770, 1.222), (0.832, 1.208)]
TAIL_LOW = [(0.708, 0.800), (0.770, 0.792), (0.832, 0.806)]
TAIL = rounded(ring_of(TAIL_UP, TAIL_LOW), 0.030, 4)

GRILLE = [(-0.440, 1.036), (0.440, 1.036), (0.462, 0.990), (0.385, 0.812), (-0.385, 0.812), (-0.462, 0.990)]
# the moulding round it, its lower corners running out into the bumper (the right half)
SURROUND = [(0.497, 1.048), (0.505, 0.995), (0.448, 0.836), (0.485, 0.794), (0.575, 0.786)]
INTAKE = [(-0.485, 0.640), (0.485, 0.640), (0.430, 0.535), (-0.430, 0.535)]
FOG = [(0.595, 0.735), (0.800, 0.748), (0.785, 0.640), (0.640, 0.622)]

COVERS = []
GAPS = []


def cover(b, view, outline):
    """Rings of points on the unbroken skin within a lamp's outline, domed: its clear cover."""
    for side in (1, -1):
        edge = []
        for p, q in zip(outline, outline[1:] + outline[:1]):
            k = max(1, int(math.ceil(math.hypot(q[0] - p[0], q[1] - p[1]) / 0.03)))
            edge += [(mix(p[0], q[0], i / k), mix(p[1], q[1], i / k)) for i in range(k)]
        cx, cy = sum(p[0] for p in edge) / len(edge), sum(p[1] for p in edge) / len(edge)
        rings = []
        for t in (1.0, 0.82, 0.45, 0.0):
            ring = []
            for x, y in edge:
                p, n = b.hit(view, cx + (x - cx) * t, cy + (y - cy) * t, side)
                ring.append((p + n * (0.0025 + 0.010 * (1.0 - t ** 4)), n))
            rings.append(ring)
        COVERS.append(rings)


def covers_mesh(mesh_type):
    m = mesh_type()
    for rings in COVERS:
        for a, b_ in zip(rings, rings[1:]):
            for i in range(len(a)):
                quad = [a[i - 1], a[i], b_[i], b_[i - 1]]
                n = sum((q[1] for q in quad), V(0, 0, 0)).normalized()
                m.quad(*[q[0] for q in quad], "lens", lambda p, cc, nn: (0.0, 0.0), out=n)
    return m


def projector(m, b, u, y, radius, side):
    """A round unit standing in the lamp's pocket, facing ahead: black barrel, bright rim, lens."""
    p, _ = b.hit("corner", u, y, side)
    n = V(side * 0.20, 0, -1).normalized()
    across = V(0, 1, 0).cross(n).normalized()
    up = n.cross(across)
    axis = [across * math.cos(t * math.pi / 5) + up * math.sin(t * math.pi / 5) for t in range(10)]
    prev = None
    for r, z, tag in ((0.86, -0.006, None), (1.04, 0.026, "gunmetal"), (0.98, 0.034, "chrome"), (0.80, 0.031, "chrome"),
                      (0.64, 0.022, "gloss"), (0.46, 0.030, "tint"), (0.22, 0.036, "light_front")):
        ring = [p + n * z + d * (r * radius) for d in axis]
        if prev:
            for i in range(10):
                m.quad(prev[i - 1], prev[i], ring[i], ring[i - 1], *modern.look(tag), out=n + axis[i] * 0.3)
        prev = ring
    m.face([m.v(q) for q in prev], *modern.look("light_front"), out=n)


def front(m, b):
    del COVERS[:]
    cover(b, "corner", HEAD)
    # the bonnet's gaps, before anything is sunk into the nose: its front edge lies along the grille
    b.gap("top", [(0.625, -2.44), (0.715, -2.22), (0.765, -1.80), (0.785, -1.215)])
    b.gap("top", [(-0.786, -1.215), (-0.40, -1.200), (0.0, -1.195), (0.40, -1.200), (0.786, -1.215)], sides=(1,))
    b.gap("front", [(-0.53, 1.064), (-0.30, 1.074), (0.0, 1.078), (0.30, 1.074), (0.53, 1.064)], sides=(1,))

    b.recess("corner", [HEAD], 0.072, "gloss", "gloss", sides=(1, -1))
    b.recess("front", [GRILLE], 0.070, "gloss", "gloss")
    # the lower part of the bumper, dark from fog lamp to fog lamp and round to the arches
    b.cut_many("front", [[(-0.99, 0.20), (0.99, 0.20), (0.99, 0.64), (0.855, 0.768), (-0.855, 0.768), (-0.99, 0.64)]],
               "lower")
    for side in (1, -1):
        b.cut_many("side", [[(-2.65, 0.20), (-2.02, 0.20), (-2.02, 0.672), (-2.65, 0.672)]], "lower", side)
    b.recess("front", [INTAKE], 0.060, "gloss", "gloss")
    b.recess("front", [FOG], 0.035, "gloss", "gloss", sides=(1, -1), straight=False)

    for side in (1, -1):
        projector(m, b, -0.660, 0.992, 0.043, side)
        projector(m, b, -0.545, 1.000, 0.043, side)
        saloon.lens_unit(m, b, "front", 0.700, 0.688, 0.034, side)
    for side in (1, -1):
        eye = b.towards("corner", side)
        for pts, radius, tag in (([(-0.790, 1.022), (-0.70, 1.035), (-0.58, 1.040), (-0.46, 1.038), (-0.385, 1.033)], 0.007, "drl"),
                                 ([(-0.425, 0.988), (-0.378, 1.010)], 0.011, "light_turn_R" if side > 0 else "light_turn_L")):
            m.tube([b.hit("corner", u, y, side)[0] + eye * 0.022 for u, y in pts], radius, 6, *modern.look(tag))
    b.line("corner", closed(grown(HEAD, 0.006)), 0.008, "gunmetal", 0.003)

    # the moulding, the grille's frame within it and its bars standing back
    b.ridge("front", SURROUND, 0.042, 0.020, "paint")
    b.ridge("front", closed(grown(GRILLE, 0.008)), 0.020, 0.010, "gunmetal", sides=(1,))
    for y, half_ in ((0.996, 0.428), (0.949, 0.410), (0.902, 0.390), (0.855, 0.368)):
        b.line("front", [(-half_, y), (-0.2, y), (0.0, y), (0.2, y), (half_, y)], 0.018, "gunmetal", 0.042, sides=(1,))
        b.line("front", [(-half_, y + 0.007), (0.0, y + 0.007), (half_, y + 0.007)], 0.005, "alloy", 0.046, sides=(1,))
    boss = [(-0.072, 0.972), (0.072, 0.972), (0.052, 0.872), (-0.052, 0.872)]
    b.band("front", boss[:2], [boss[3], boss[2]], "gloss", 0.055, sides=(1,))
    modern.emblem(b, "front", "duara", 0.0, 0.922, 0.078, 0.061)
    b.line("front", [(-0.84, 0.772), (-0.5, 0.772), (0.0, 0.772), (0.5, 0.772), (0.84, 0.772)], 0.009, "alloy", 0.004,
           sides=(1,))
    b.ridge("front", closed(grown(INTAKE, 0.010)), 0.018, 0.008, "gunmetal", sides=(1,))
    for y in (0.590,):
        b.line("front", [(-0.42, y), (0.0, y), (0.42, y)], 0.010, "gunmetal", 0.030, sides=(1,))
    b.ridge("front", closed(grown(FOG, 0.008)), 0.016, 0.010, "gunmetal")
    nose_fittings(m, b)


def nose_fittings(m, b):
    """The skid plate with its slots, and two tow eyes."""
    lip = [b.surface("front", x, 0.525, 0.012)[0] for x in (0.0, 0.18, 0.36)]
    for side in (1, -1):
        row = [V(side * p.x, p.y, p.z) for p in lip]
        mid = [V(side * x, 0.425, z + 0.045) for x, z in ((0.0, row[0].z), (0.17, row[1].z), (0.33, row[2].z))]
        back = [V(side * x, 0.385, -2.18) for x in (0.0, 0.17, 0.33)]
        for upper, lower, way in ((row, mid, V(0, 0, -1)), (mid, back, V(0, -1, -0.2))):
            for i in range(2):
                quad = [upper[i], upper[i + 1], lower[i + 1], lower[i]]
                m.quad(*quad, *modern.look("alloy"), out=way)
                m.quad(*[p + V(0, 0.02, 0.02) for p in quad], *modern.look("gunmetal"), out=-way)
        m.tube([row[2], mid[2], back[2]], 0.016, 5, *modern.look("gunmetal"))
        for x in (0.07, 0.15):
            m.tube([V(side * x, 0.508, mid[0].z - 0.040), V(side * x, 0.450, mid[0].z - 0.018)], 0.011, 5,
                   *modern.look("gloss"))
        at, _ = b.hit("front", 0.545, 0.575, side)
        eye = [at + V(side * -0.035, 0, 0.05), at + V(side * -0.032, -0.005, -0.035), at + V(0, -0.008, -0.055),
               at + V(side * 0.032, -0.005, -0.035), at + V(side * 0.035, 0, 0.05)]
        m.tube(eye, 0.012, 6, *modern.look("red"))


def rear(m, b):
    cover(b, "back", TAIL)
    # the tailgate's gaps
    b.gap("back", [(0.686, 1.270), (0.690, 0.700), (0.35, 0.694), (0.0, 0.694), (-0.35, 0.694), (-0.690, 0.700),
                   (-0.686, 1.270)], sides=(1,))
    b.recess("back", [TAIL], 0.050, "gloss", "gloss", sides=(1, -1))
    b.recess("back", [[(-0.13, 1.135), (0.13, 1.135), (0.11, 1.195), (-0.11, 1.195)]], 0.022, "gloss", "gloss")
    b.recess("back", [[(-0.30, 0.875), (0.30, 0.875), (0.30, 1.035), (-0.30, 1.035)]], 0.012, "paint", "paint")

    b.line("back", [(-0.09, 1.150), (0.09, 1.150)], 0.018, "alloy", -0.002, sides=(1,))
    for side in (1, -1):
        def on_floor(pts, lift):
            return [b.surface("back", x, y, lift, side)[0] for x, y in pts]
        # a bent bar of light standing off the pocket's floor, the indicator and the reversing lamp in it
        bar = [(0.806, 1.186), (0.746, 1.190), (0.732, 1.172), (0.732, 1.00), (0.732, 0.838), (0.746, 0.820), (0.806, 0.824)]
        m.tube(on_floor(bar, 0.024), 0.012, 5, *modern.look("light_brake"))
        m.tube(on_floor([(0.772, 1.140), (0.808, 1.140)], 0.014), 0.020, 6, *modern.look("light_brake"))
        m.tube(on_floor([(0.772, 1.030), (0.808, 1.030)], 0.014), 0.022, 6,
               *modern.look("light_turn_R" if side > 0 else "light_turn_L"))
        m.tube(on_floor([(0.772, 0.910), (0.808, 0.910)], 0.014), 0.020, 6, *modern.look("drl"))
        b.line("back", closed(grown(TAIL, 0.005)), 0.008, "gunmetal", 0.003, sides=(side,))
    # the pressing across the gate
    for y in (0.775, 1.090):
        b.ridge("back", [(-0.66, y), (-0.30, y), (0.0, y), (0.30, y), (0.66, y)], 0.022, 0.006, "paint", sides=(1,))
    flanks(m, b)
    fittings(m, b)
    import door
    del GAPS[:]
    GAPS.extend(b.lay_gaps(door.outline("pickup", b)))


# ------------------------------------------------------------ the flanks

def flanks(m, b):
    """Door gaps, flush handles, the fuel flap, the window surrounds."""
    import door

    def over(z):
        return b.section(z)[9][1] + 0.032
    b.gap("side", closed(door.outline("pickup", b)))
    b.gap("side", [(-0.055, 0.640), (0.860, 0.640), (0.895, 0.90), (0.900, 1.20), (0.855, 1.38)]
          + [(z, over(z)) for z in (0.72, 0.40, -0.055)])
    for z, y in ((-0.285, 1.070), (0.625, 1.085)):
        slot = [(z - 0.100, y - 0.006), (z - 0.078, y - 0.025), (z + 0.078, y - 0.022), (z + 0.100, y - 0.003),
                (z + 0.100, y + 0.010), (z + 0.078, y + 0.028), (z - 0.078, y + 0.025), (z - 0.100, y + 0.010)]
        b.recess("side", [slot], 0.012, "gloss", "gloss", sides=(1, -1))
        b.line("side", [(z - 0.082, y + 0.001), (z + 0.082, y + 0.004)], 0.029, "paint", 0.011)
        b.line("side", [(z - 0.074, y + 0.013), (z + 0.074, y + 0.016)], 0.005, "alloy", 0.013)
    # the fuel flap, on the left of the bed, below the shoulder line
    b.gap("side", closed(rounded([(2.20, 0.900), (2.36, 0.900), (2.36, 1.060), (2.20, 1.060)], 0.035)), sides=(-1,))
    for outline in window_outlines(b):
        b.line("side", closed(grown(outline, 0.006)), 0.022, "gloss", 0.004)
    b.line("side", [(z, BELT(z) + 0.004) for z in (-0.95, -0.55, -0.13, 0.30, 0.74)], 0.012, "alloy", 0.008)


def band_round(m, rows, tag):
    """Joins rows of points (equal counts) with quads facing away from the car's middle."""
    for a, b_ in zip(rows, rows[1:]):
        for i in range(len(a) - 1):
            quad = [a[i], a[i + 1], b_[i + 1], b_[i]]
            c = sum(quad, V(0, 0, 0)) / 4
            m.quad(*quad, *modern.look(tag), out=V(c.x, 0.15, 0))


def arch_trim(m, b, az, side):
    """A moulded flare round a wheel: it starts inside the opening and dies into the wing."""
    low = SILL(az - ARCH) + 0.0
    rows = [[], [], [], [], []]
    n = 15
    a0 = math.asin((low - WHEEL_Y) / ARCH)
    for i in range(n + 1):
        a = a0 + (math.pi - 2 * a0) * i / n
        c, s = -math.cos(a), math.sin(a)

        def skin(r):
            z, y = az + c * r, WHEEL_Y + s * r
            p, _ = b.hit("side", z, y, side)
            return abs(p.x)
        inner = skin(ARCH + 0.006)
        outer = min(skin(ARCH + 0.085), inner + 0.01)
        for row, (r, x) in enumerate(((ARCH - 0.004, inner - 0.07), (ARCH - 0.006, inner + 0.026),
                                      (ARCH + 0.014, inner + 0.036), (ARCH + 0.064, outer + 0.024),
                                      (ARCH + 0.082, outer - 0.006))):
            rows[row].append(V(side * min(x, 0.966), WHEEL_Y + s * r, az + c * r))
    band_round(m, rows, "lower")
    for k in (2, 4, 7, 11, 13):
        m.tube([rows[3][k] + V(-side * 0.004, 0, 0), rows[3][k] + V(side * 0.006, 0, 0)], 0.009, 4,
               *modern.look("gloss"))


def mudflap(m, z, side):
    m.box((side * 0.79, 0.385, z), (0.29, 0.29, 0.014), *modern.look("lower"))
    m.box((side * 0.79, 0.30, z + 0.008), (0.24, 0.03, 0.006), *modern.look("gunmetal"))


def side_step(m, side):
    """A board between the wheels on three brackets, with a ribbed tread."""
    rings = []
    for z, shrink in ((-1.02, 0.35), (-0.99, 0.82), (-0.92, 1.0), (0.82, 1.0), (0.89, 0.82), (0.92, 0.35)):
        ring = []
        for x, y in ((0.845, 0.385), (0.855, 0.432), (0.960, 0.436), (0.978, 0.418), (0.975, 0.385), (0.945, 0.368),
                     (0.865, 0.368)):
            ring.append(V(side * (0.91 + (x - 0.91) * shrink), 0.402 + (y - 0.402) * shrink, z))
        rings.append(ring)
    m.rings(rings, *modern.look("gunmetal"))
    for x in (0.880, 0.915, 0.950):
        m.box((side * x, 0.440, -0.05), (0.016, 0.008, 1.66), *modern.look("gloss"))
    for z in (-0.76, -0.05, 0.68):
        m.tube([V(side * 0.60, 0.50, z), V(side * 0.80, 0.385, z), V(side * 0.92, 0.385, z)], 0.022, 4,
               *modern.look("gloss"))


def roll_bar(m, lod):
    n = 5 if lod == 0 else 4
    for side in (1, -1):
        foot = V(side * 0.805, 1.300, 1.42)
        m.tube([foot, V(side * 0.778, 1.50, 1.30), V(side * 0.722, 1.705, 1.19), V(side * 0.665, 1.745, 1.17),
                V(side * 0.45, 1.750, 1.17)], 0.030, n, *modern.look("gloss"), caps=False)
        back = V(side * 0.810, 1.300, 1.93)
        m.tube([back, V(side * 0.735, 1.67, 1.25)], 0.021, n, *modern.look("gloss"), caps=False)
        if lod == 0:
            for at in (foot, back):
                m.box(at + V(0, -0.004, 0), (0.085, 0.022, 0.15), *modern.look("gunmetal"), r=0.008)
                for dz in (-0.05, 0.05):
                    m.tube([at + V(0, 0, dz), at + V(0, 0.018, dz)], 0.009, 6, *modern.look("alloy"))
    m.tube([V(-0.45, 1.750, 1.17), V(0.45, 1.750, 1.17)], 0.030, n, *modern.look("gloss"), caps=False)
    if lod == 0:
        m.box((0.0, 1.752, 1.202), (0.26, 0.038, 0.030), *modern.look("light_brake"), r=0.01)


def bed_fittings(m, b):
    # ribs along the floor
    for x in (-0.44, -0.29, -0.145, 0.0, 0.145, 0.29, 0.44):
        m.box((x, FLOOR + 0.008, (BED_START + Z1) / 2), (0.055, 0.016, Z1 - BED_START - 0.20), *modern.look("gunmetal"))
    # tie rails along the walls, on short posts, and tie-down eyes low in the corners
    for side in (1, -1):
        x = side * (WIDTH(1.8) - 0.062 - 0.140)
        m.tube([V(x, 1.190, 1.16), V(x, 1.190, 2.50)], 0.015, 6, *modern.look("alloy"))
        for z in (1.18, 1.62, 2.06, 2.48):
            m.tube([V(x, 1.190, z), V(side * (WIDTH(z) - 0.160), 1.190, z)], 0.011, 5, *modern.look("gunmetal"))
        for z in (1.12, 2.50):
            m.box((side * (WIDTH(z) - 0.19), FLOOR + 0.02, z), (0.05, 0.035, 0.07), *modern.look("alloy"))
    # the tailgate's inner panel
    z = Z1 - 0.072
    m.box((0.0, 1.05, z), (1.28, 0.27, 0.014), *modern.look("gunmetal"), r=0.006)
    for y in (0.99, 1.05, 1.11):
        m.box((0.0, y, z - 0.009), (1.18, 0.018, 0.008), *modern.look("gloss"))


def rear_bumper(m):
    """A steel step bumper across the tail, clear of the skin, on two irons off the frame."""
    for side in (1, -1):
        rings = []
        for x, dz, shrink in ((0.0, 0.0, 1.0), (0.40, 0.0, 1.0), (0.80, -0.004, 1.0), (0.90, -0.03, 0.85),
                              (0.935, -0.09, 0.6)):
            ring = []
            for y, z in ((0.540, 2.64), (0.650, 2.64), (0.660, 2.70), (0.645, 2.735), (0.560, 2.738), (0.535, 2.71)):
                ring.append(V(side * x, 0.60 + (y - 0.60) * shrink, 2.66 + (z - 2.66) * shrink + dz))
            rings.append(ring)
        m.rings(rings, *modern.look("lower"), caps=True)
        m.box((side * 0.45, 0.555, 2.56), (0.08, 0.10, 0.20), *modern.look("gloss"))
        m.box((side * 0.70, 0.662, 2.695), (0.22, 0.012, 0.070), *modern.look("gunmetal"), r=0.004)
    m.box((0.0, 0.552, 2.755), (0.60, 0.045, 0.085), *modern.look("gunmetal"), r=0.012)
    for x in (-0.22, -0.11, 0.0, 0.11, 0.22):
        m.box((x, 0.578, 2.755), (0.05, 0.008, 0.065), *modern.look("alloy"))
    # the tow ball
    m.tube([V(0.0, 0.50, 2.62), V(0.0, 0.50, 2.79)], 0.025, 8, *modern.look("gunmetal"))
    m.tube([V(0.0, 0.50, 2.775), V(0.0, 0.545, 2.775)], [0.018, 0.026], 8, *modern.look("alloy"))


def underside(m):
    """The frame, the axles with their differentials, the exhaust and the spare wheel."""
    black, dark, grey = modern.look("gloss"), modern.look("under"), modern.look("gunmetal")
    for side in (1, -1):
        m.box((side * 0.38, 0.465, 0.12), (0.075, 0.115, 4.55), *dark, r=0.012)
    for z in (-2.05, -1.05, -0.2, 0.7, 1.25, 2.10, 2.42):
        m.box((0.0, 0.47, z), (0.76, 0.07, 0.08), *dark)
    # closes the gap between the cab and the bed
    m.box((0.0, 0.90, (CAB_END + BED_START) / 2), (1.66, 0.66, 0.008), *dark)
    for z, r in ((-1.60, 0.12), (1.60, 0.15)):
        m.tube([V(-0.66, WHEEL_Y, z), V(0.66, WHEEL_Y, z)], 0.045, 6, *black)
        x = 0.14 if z < 0 else 0.0
        m.tube([V(x - 0.13, WHEEL_Y, z), V(x - 0.08, WHEEL_Y, z), V(x, WHEEL_Y - 0.008, z), V(x + 0.08, WHEEL_Y, z),
                V(x + 0.13, WHEEL_Y, z)], [0.05, r * 0.85, r, r * 0.85, 0.05], 8, *grey)
        for side in (1, -1):
            # a spring and a damper up to the frame
            m.tube([V(side * 0.50, WHEEL_Y + 0.03, z + 0.07), V(side * 0.43, 0.60, z + 0.07)], 0.028, 5, *grey)
    m.tube([V(0.0, 0.42, 1.52), V(0.02, 0.46, -0.2), V(0.14, 0.42, -1.52)], 0.028, 7, *grey)
    m.box((0.02, 0.45, -0.55), (0.30, 0.20, 0.46), *grey, r=0.06)
    m.box((0.05, 0.43, -1.95), (0.55, 0.11, 0.52), *dark, r=0.04)
    m.box((-0.56, 0.47, 0.30), (0.24, 0.17, 0.70), *black, r=0.05)
    pipe = [V(0.28, 0.45, -1.20), V(0.55, 0.43, -0.6), V(0.56, 0.43, 0.9), V(0.34, 0.58, 1.35), V(0.34, 0.58, 1.9),
            V(0.62, 0.50, 2.20), V(0.62, 0.48, 2.62), V(0.62, 0.45, 2.70)]
    m.tube(pipe, 0.032, 6, *grey, caps=False)
    m.tube([V(0.62, 0.48, 2.60), V(0.62, 0.448, 2.705)], 0.040, 10, *modern.look("alloy"), caps=False)
    m.tube([V(0.34, 0.575, 1.45), V(0.34, 0.575, 1.80)], 0.075, 8, *grey)
    # the spare wheel, slung flat behind the axle
    profile = ((0.17, 0.0), (0.26, -0.085), (0.33, -0.10), (0.37, -0.06), (0.375, 0.06), (0.33, 0.10), (0.24, 0.08))
    rings = []
    for r, y in profile:
        rings.append([V(r * math.cos(a), 0.47 + y, 2.19 + r * math.sin(a)) for a in (math.tau * i / 12 for i in range(12))])
    for low, high in zip(rings, rings[1:]):
        for i in range(12):
            quad = [low[i - 1], low[i], high[i], high[i - 1]]
            c = sum(quad, V(0, 0, 0)) / 4
            out = V(c.x, (c.y - 0.47) * 3.0, c.z - 2.19)
            m.quad(*quad, *dark, out=out)
    m.face([m.v(p) for p in rings[0]], *grey, out=V(0, -1, 0))
    m.face([m.v(p + V(0, 0.001, 0)) for p in rings[-1]], *dark, out=V(0, 1, 0))


def roof_fittings(m, b):
    for side in (1, -1):
        pts = [b.surface("top", 0.50, z, 0.006, side)[0] for z in (-0.40, -0.10, 0.30, 0.70, 0.90)]
        m.tube(pts, [0.008, 0.016, 0.016, 0.014, 0.006], 6, *modern.look("gloss"))
    at, _ = b.hit("top", 0.0, 0.80, 1)
    m.tube([at + V(0, -0.01, 0.06), at + V(0, 0.035, -0.02), at + V(0, 0.038, -0.07)], [0.028, 0.018, 0.006], 8,
           *modern.look("gloss"))


def fittings(m, b):
    for side in (1, -1):
        for az in AXLES:
            arch_trim(m, b, az, side)
        side_step(m, side)
        mudflap(m, -1.085, side)
        mudflap(m, 2.17, side)
    roll_bar(m, 0)
    bed_fittings(m, b)
    rear_bumper(m)
    underside(m)
    roof_fittings(m, b)


def mirror(m, b, z, y, lod, tag="paint"):
    """Door mirrors on two stout arms: a painted cap on a black base, the glass set into it."""
    for side in (1, -1):
        base, _ = b.hit("side", z, y, side)
        head = base + V(side * 0.175, 0.055, 0.020)

        def ring(dz, scale):
            out = []
            for i in range(14):
                a = 2 * math.pi * i / 14
                c, s = math.cos(a), math.sin(a)
                e = lambda v: math.copysign(abs(v) ** 0.72, v)
                out.append(head + V(0.098 * scale * e(c), 0.100 * scale * e(s), dz * (1.0 - 0.25 * side * e(c) * (dz < 0))))
            return out

        def skin(rows, finish, way):
            for a, b_ in zip(rows, rows[1:]):
                for i in range(14):
                    quad = [a[i - 1], a[i], b_[i], b_[i - 1]]
                    m.quad(*quad, *finish, out=way(sum(quad, V(0, 0, 0)) / 4))
        # the cap's points are shared from ring to ring, so that it is shaded as one smooth shell
        cap = [ring(-0.064, 0.30), ring(-0.058, 0.62), ring(-0.044, 0.85), ring(-0.022, 0.97), ring(0.0, 1.0)]
        ids = [[m.v(p) for p in row] for row in cap]
        for a, b_ in zip(ids, ids[1:]):
            for i in range(14):
                f = [a[i - 1], a[i], b_[i], b_[i - 1]]
                # "out" is judged from a point well inside the shell
                m.face(f, *modern.look(tag), out=sum((m.verts[j] for j in f), V(0, 0, 0)) / 4 - head - V(0, 0, 0.05))
        m.face([m.v(p) for p in cap[0]], *modern.look(tag), out=V(0, 0, -1))
        black = modern.look("lower")
        skin([ring(0.0, 1.0), ring(0.024, 0.99), ring(0.033, 0.94)], black, lambda p: p - head)
        skin([ring(0.033, 0.94), ring(0.034, 0.88), ring(0.022, 0.85)], black, lambda p: V(0, 0, 1))
        m.face([m.v(p) for p in ring(0.022, 0.85)], *modern.look("alloy"), out=V(0, 0, 1))
        for up in (-0.058, -0.012):
            m.tube([base - V(side * 0.03, 0.02, 0), head + V(-side * 0.080, up, 0.004)], 0.015, 8, *modern.look("lower"))
        mat, tex = modern.look("light_turn_R" if side > 0 else "light_turn_L")
        m.box(head + V(side * 0.030, -0.028, -0.059), (0.095, 0.011, 0.012), mat, tex, r=0.004)


# ------------------------------------------------------------ far off

FAR_ROWS = ((3, 4, 8, 12, 14, 16, 18, 20, 22, 23, 26, 29), (3, 4, 14, 16, 20, 22, 26, 29))
FAR_STATIONS = (
    ((-2.55, -2.49, -2.36, -2.10, -1.96, -1.80, -1.60, -1.40, -1.24, -1.10, -1.04, -0.97, -0.80, -0.54, -0.13,
      -0.04, 0.30, 0.66, 0.75, CAB_END),
     (BED_START, 1.10, 1.24, 1.40, 1.60, 1.80, 1.96, 2.10, 2.40, 2.61, Z1)),
    ((-2.55, -2.40, -2.10, -1.60, -1.10, -0.97, -0.54, -0.13, 0.30, 0.75, CAB_END),
     (BED_START, 1.10, 1.60, 2.10, Z1)),
)


def far_levels(mesh_type):
    """The two far levels of detail, with the surfaces the traffic model's have: (lod1, lod2)."""
    b = Pickup(dict(PICKUP), 0)
    b.build(mesh_type())
    out = []
    for level in (1, 2):
        rows, parts_ = FAR_ROWS[level - 1], FAR_STATIONS[level - 1]
        m = mesh_type()
        window = ("trim", modern.sw("window")) if level == 1 else ("paint", modern.flat("gloss"))
        black = ("trim", modern.flat("gloss")) if level == 1 else ("paint", modern.flat("gloss"))
        paint = modern.look("paint")
        for part, stations in enumerate(parts_):
            bed = part == 1
            rings = [b.ring(z) for z in stations]
            cols = [[[m.v(b.shaped(V(r[j].x * side, r[j].y, r[j].z))) for j in rows] for r in rings] for side in (1, -1)]

            def face(ids, finish, side, way=None):
                ids = [i for k, i in enumerate(ids) if (m.verts[i] - m.verts[ids[k - 1]]).length > 1e-4]
                if len(ids) >= 3:
                    m.face(ids[::-1] if side < 0 else ids, finish[0], finish[1], out=way)

            for side, grid in zip((1, -1), cols):
                for i in range(len(stations) - 1):
                    z = (stations[i] + stations[i + 1]) / 2
                    for k in range(len(rows) - 1):
                        low, high = rows[k], rows[k + 1]
                        finish = paint
                        if high <= 4 or (bed and low >= I_BELT):
                            finish = black
                        elif not bed and low >= 16 and high <= 20 and (-0.97 < z < -0.13 or -0.04 < z < 0.72):
                            finish = window
                        elif not bed and low >= (22 if level == 1 else 20) and -1.12 < z < -0.58:
                            finish = window
                        face([grid[i][k], grid[i][k + 1], grid[i + 1][k + 1], grid[i + 1][k]], finish, side)
            # the ends: walls up to the belt, and the cab's up to its roof
            for end, ahead in ((0, True), (-1, False)):
                for k in range(len(rows) - 1):
                    if bed and rows[k + 1] > I_BELT:
                        continue
                    quad = [cols[0][end][k], cols[1][end][k], cols[1][end][k + 1], cols[0][end][k + 1]]
                    finish = black if rows[k + 1] <= 4 else paint
                    if not bed and not ahead and rows[k] >= 16 and rows[k + 1] <= 23:
                        finish = window
                    face(quad, finish, 1, V(0, 0, -1 if ahead else 1))

        def slab(view, upper, lower, mat, tex):
            for side in (1, -1):
                got = b.patch(view, upper, lower, 2, 1, side)
                for i in range(2):
                    quad = [got[0][i], got[0][i + 1], got[1][i + 1], got[1][i]]
                    n = sum((q[1] for q in quad), V(0, 0, 0)).normalized()
                    m.quad(*[q[0] + q[1] * 0.014 for q in quad], mat, tex, out=n)
        if level == 1:
            slab("back", TAIL_UP, TAIL_LOW, "light_brake", modern.look("light_brake")[1])
            slab("corner", HEAD_UP, HEAD_LOW, "trim", modern.flat("tint"))
            slab("front", [(0.02, 1.04), (0.44, 1.04)], [(0.02, 0.815), (0.38, 0.815)], "trim", modern.flat("gloss"))
            roll_bar(m, 1)
            for side in (1, -1):
                m.box((side * 0.91, 0.40, -0.05), (0.13, 0.06, 1.90), *modern.look("gunmetal"))
                base, _ = b.hit("side", -0.93, 1.30, side)
                m.box(base + V(side * 0.19, 0.06, 0.02), (0.17, 0.18, 0.09), *paint)
            m.box((0.0, 0.60, 2.70), (1.80, 0.11, 0.09), *modern.look("lower"))
        else:
            # the wheels are gone this far off: a dark shape stands for each
            for az in AXLES:
                for side in (1, -1):
                    ring = [m.v(V(side * 0.89, WHEEL_Y + 0.38 * math.sin(a), az + 0.38 * math.cos(a)))
                            for a in (math.tau * i / 8 for i in range(8))]
                    m.face(ring, "paint", black[1], out=V(side, 0, 0))
        out.append(m)
    return out


def shader():
    """(point, normal) -> normal, from the same surface lofted whole, as saloon.shader does."""
    b = Pickup(dict(PICKUP), 0)
    verts, faces = [], []
    for stations in (b.stations(), b.bed_stations()):
        cols = [b.ring(z, False) for z in stations]
        n_rows = len(cols[0])
        for side in (1, -1):
            first = len(verts)
            verts += [b.shaped(V(p.x * side, p.y, p.z)) for col in cols for p in col]
            for i in range(len(cols) - 1):
                for j in range(3, n_rows - 1):
                    k = first + i * n_rows + j
                    quad = [k, k + 1, k + n_rows + 1, k + n_rows]
                    faces.append(quad[::-1] if side < 0 else quad)
    normals = [V(0, 0, 0) for _ in verts]
    for f in faces:
        for i, j, k in ((f[0], f[1], f[2]), (f[0], f[2], f[3])):
            n = (verts[j] - verts[i]).cross(verts[k] - verts[i])
            for at in (i, j, k):
                normals[at] += n
    normals = [n.normalized() for n in normals]
    tree = saloon.BVHTree.FromPolygons(verts, faces)

    def shade(p, own):
        at, _, index, far = tree.find_nearest(p)
        if at is None or far > 0.008:
            return own
        total, share = V(0, 0, 0), 0.0
        for i in faces[index]:
            w = 1.0 / max((verts[i] - at).length, 1e-5) ** 2
            total += normals[i] * w
            share += w
        better = (total / share).normalized()
        if better.dot(own) < 0.0:
            better = -better
        like = max(0.0, min(1.0, (better.dot(own) - 0.40) / 0.25))
        inner = max(0.0, min(1.0, (min(p.z - Z0, abs(p.z - CAB_END), abs(p.z - BED_START)) - 0.10) / 0.20,
                             (Z1 - p.z - 0.04) / 0.08))
        return own.lerp(better, like * inner).normalized()

    return shade


def leaf_fit(v):
    """The door's lower edge, drawn clear of the sill it swings past."""
    if v.y < 0.648:
        return V(v.x, 0.648, v.z)
    return v


PICKUP["leaf_fit"] = leaf_fit
PICKUP.update(front=front, rear=rear, mirror_fn=mirror, plate_fn=saloon.plate)
