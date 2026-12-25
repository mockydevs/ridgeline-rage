"""What Kenyan riders add to a boda, the loads it carries and the little bike seen far off."""
import math
import random

from mathutils import Matrix, Vector, noise

import bikes
import kit
from kit import (ACCENT, CANOPY, HEAD, LEFT, LOAD, MUFFS, PAINT, PIPING, PLAIN, RIGHT, SEAT, TAIL, Part, ball, box,
                 lathe, loft, shell, tube)

V = Vector
SIDES = (-1.0, 1.0)
LOADS = ("jerrycans", "crate_bread", "crate_soda", "sacks", "mattress", "parcel")


def cover(kind, lod):
    """A long two-person seat in a coloured cover with contrasting piping."""
    p = Part(lod)
    rings = bikes.seat_rings(kind, lod, grow=0.0065, ribbed=False)
    loft(p, rings, "cover", SEAT)
    bikes.open_underneath(p, rings)
    if lod < 2:
        extra = 2 if lod == 0 else 1
        inner = rings[extra:-extra]
        # piping along both upper edges, round the skirt and across the ends
        for s in SIDES:
            tube(p, bikes.seat_line(inner, bikes.SEAT_PIPE if lod == 0 else 2, s), 0.0055, "cover", PIPING, sides=5, caps=False)
            tube(p, bikes.seat_line(inner[::2] if lod == 0 else inner, bikes.SEAT_HEM if lod == 0 else 4, s), 0.0045,
                 "cover", PIPING, sides=4, caps=False)
        half = len(rings[0]) // 2
        for ring in (inner[1], inner[-2]):
            tube(p, ring[:half - 1], 0.0045, "cover", PIPING, sides=4)
            tube(p, [ring[0]] + ring[:half + 1:-1], 0.0045, "cover", PIPING, sides=4)
    return p


def muffs(lod):
    """Handlebar muffs against the cold and rain."""
    p = Part(lod)
    for s in SIDES:
        grip = V((s * bikes.GRIP.x, bikes.GRIP.y, bikes.GRIP.z))

        def ring(dx, ry, rz, dy=0.0, dz=0.0):
            n = 12 if lod == 0 else 6
            c = grip + V((s * dx, dy, dz))
            return [c + V((0, math.sin(2 * math.pi * i / n) * ry, math.cos(2 * math.pi * i / n) * rz)) for i in range(n)]

        # open at the inner end, where the arm goes in
        outer = [ring(-0.085, 0.064, 0.085, 0.006, 0.016), ring(-0.03, 0.070, 0.100, 0.006, -0.004),
                 ring(0.045, 0.058, 0.082, 0.002, -0.008), ring(0.080, 0.030, 0.040, 0.0, -0.004)]
        loft(p, outer, "fabric", MUFFS, caps=(False, True))
        if lod == 0:
            tube(p, outer[0], 0.006, "leather", MUFFS, sides=6, closed=True)
            tube(p, [r[3] for r in outer], 0.003, "reflect", PLAIN, sides=5)
    return p


def phone(lod):
    p = Part(lod)
    tilt = Matrix.Rotation(0.9, 3, "X")
    at = V((-0.11, 1.075, -0.318))
    tube(p, [(-0.11, 1.005, -0.300), at - V((0, 0.012, 0.004))], 0.007, "black", sides=6)
    box(p, at, (0.085, 0.014, 0.150), "black", r=0.006, basis=tilt)
    if lod == 0:
        box(p, at + tilt @ V((0, 0.008, 0)), (0.072, 0.002, 0.128), "glass_dark", r=0.001, basis=tilt)
    return p


def tape(lod):
    """Reflective strips on the carrier, fork and side."""
    p = Part(lod)
    for k, x in enumerate((-0.090, -0.030, 0.030, 0.090)):
        box(p, (x * 0.44, 0.801, 1.0145), (0.038, 0.018, 0.004), "red" if k % 2 else "reflect", r=0.0)
    for s in SIDES:
        box(p, (s * (bikes.grab_x(0.78) + 0.006), 0.800, 0.78), (0.004, 0.011, 0.080), "amber", r=0.0)
        tube(p, [(s * 0.084, 0.62, bikes.fork_z("a", 0.62)), (s * 0.084, 0.69, bikes.fork_z("a", 0.69))], 0.019, "reflect",
             sides=12, caps=False)
    return p


def canopy(lod):
    """A striped canopy on four thin poles."""
    p = Part(lod)

    def roof(u, v):
        x = (u - 0.5) * 0.78
        z = -0.50 + 1.38 * v
        y = 2.03 - 0.55 * x * x - 0.16 * (v - 0.55) ** 2
        return V((x, y, z)), V((1.1 * x, 1, 0.32 * (v - 0.55)))

    stripes = 7
    for k in range(stripes):
        fn = lambda u, v, k=k: roof((k + u) / stripes, v)
        slot = CANOPY if k % 2 == 0 else PLAIN
        shell(p, fn, 3 if lod == 0 else 2, 9 if lod == 0 else 4, 0.008 if lod == 0 else 0.0, "canopy", slot)
    if lod == 0:
        for v in (0.0, 1.0):
            tube(p, [roof(i / 10, v)[0] - V((0, 0.035, 0)) for i in range(11)], 0.006, "canopy", CANOPY, sides=5, flat=5.0,
                 up=(0, 0, 1))
    for s in SIDES:
        tube(p, [(s * bikes.GRAB.x, bikes.GRAB.y, 0.70), (s * 0.300, 1.30, 0.74), (s * 0.330, 1.93, 0.62)], 0.0095, "steel", sides=6, per=4)
        tube(p, [(s * 0.075, 0.99, -0.318), (s * 0.150, 1.16, -0.42), (s * 0.300, 1.93, -0.38)], 0.0095, "steel", sides=6, per=4)
        tube(p, [(s * 0.330, 1.94, -0.45), (s * 0.352, 1.975, 0.20), (s * 0.330, 1.94, 0.82)], 0.009, "steel", sides=6, per=4)
    return p


# ----- loads -----------------------------------------------------------------------------------

def section(p, axis, at):
    """Where the faces of a part cross the plane axis = at: (x, y) points across z, (z, y) across x."""
    other = 0 if axis == 2 else 2
    found = []
    for f in p.faces:
        pts = [p.verts[i] for i in f[0]]
        for a, b in zip(pts, pts[1:] + pts[:1]):
            if (a[axis] - at) * (b[axis] - at) < 0:
                q = a.lerp(b, (at - a[axis]) / (b[axis] - a[axis]))
                found.append((q[other], q[1]))
    return found


def hull(points):
    """The convex hull, anticlockwise: the line a taut strap takes."""
    pts = sorted(set((round(x, 4), round(y, 4)) for x, y in points))

    def half(seq):
        out = []
        for q in seq:
            while len(out) > 1 and ((out[-1][0] - out[-2][0]) * (q[1] - out[-2][1])
                                    - (out[-1][1] - out[-2][1]) * (q[0] - out[-2][0])) <= 0:
                out.pop()
            out.append(q)
        return out[:-1]

    return half(pts) + half(pts[::-1])


def lifted(ring, off):
    """A hull moved outward by the half thickness of a strap, its hard corners eased."""
    out, n = [], len(ring)
    for i in range(n):
        a, c, b = (V((ring[(i + k) % n][0], ring[(i + k) % n][1], 0)) for k in (-1, 0, 1))
        d0, d1 = (c - a).normalized(), (b - c).normalized()
        m = V((d0.y + d1.y, -d0.x - d1.x, 0))
        m = m.normalized() if m.length > 1e-6 else V((d0.y, -d0.x, 0))
        q = c + m * (off / max(0.5, m.dot(V((d0.y, -d0.x, 0)))))
        if d0.angle(d1, 0.0) > 0.5:
            out += [q - d0 * min(0.010, (c - a).length * 0.4), q * 1.0, q + d1 * min(0.010, (b - c).length * 0.4)]
            out[-2] = q - (d1 - d0) * 0.0015
        else:
            out.append(q)
    thin = [out[0]]
    for q in out[1:]:
        if (q - thin[-1]).length > 0.014:
            thin.append(q)
    return thin


def strap(p, points, lod, up=(0, 0, 1), closed=False):
    tube(p, points, 0.004, "black", sides=6, flat=3.6 if lod == 0 else 3.0, up=up, per=1, closed=closed)


def hook(p, x, z, s, lod):
    """A steel hook round the grab rail; the strap starts at its top."""
    if lod:
        return
    c = V((x, bikes.GRAB.y, z))
    tube(p, [c + V((s * math.sin(a), math.cos(a), 0)) * 0.0092 for a in (-0.35, 0.6, 1.55, 2.5, 3.4)], 0.0030, "steel",
         sides=5)


def seat_points(z):
    return [(q.x, q.y) for kind in "ab" for q in bikes.seat_section(z, kind, 1) if q.y > bikes.GRAB.y + 0.012]


def over(p, lod, z, bare):
    """A strap hooked on the grab rail at both sides and drawn tight over everything between: bare is
    the load without its straps."""
    x = bikes.grab_x(z)
    top = bikes.GRAB.y + 0.011
    ring = hull(section(bare, 2, z) + seat_points(z) + [(x, top), (-x, top)])
    low = [i for i, q in enumerate(ring) if abs(q[1] - top) < 1e-3 and abs(abs(q[0]) - x) < 1e-3]
    first = max(low, key=lambda i: ring[i][0])
    ring = ring[first:] + ring[:first]
    ring = ring[:max(range(len(ring)), key=lambda i: -ring[i][0] if abs(ring[i][1] - top) < 1e-3 else -9.0) + 1]
    path = [(x, top)] + [(q.x, q.y) for q in lifted(ring, 0.0042) if q.y > top + 0.006] + [(-x, top)]
    strap(p, [(u, v, z) for u, v in path], lod)
    for s in SIDES:
        hook(p, s * x, z, s, lod)


def jerrycan(p, centre, turned, lod):
    """A 20 litre can; turned: its narrow side faces out."""
    m = Matrix.Identity(3) if not turned else Matrix.Rotation(math.pi / 2, 3, "Y")
    c = V(centre)
    box(p, c, (0.165, 0.335, 0.270), "can", LOAD, r=0.045, basis=m)
    for z in (-0.055, 0.040):
        box(p, c + m @ V((0, 0.182, z)), (0.032, 0.048, 0.030), "can", LOAD, r=0.009, basis=m)
    box(p, c + m @ V((0, 0.205, -0.008)), (0.036, 0.026, 0.135), "can", LOAD, r=0.009, basis=m)
    lathe(p, c + m @ V((0, 0.162, 0.098)), (0, 1, 0), [(0.024, 0.0), (0.024, 0.038), (0.030, 0.040), (0.030, 0.058),
                                                       (0.0, 0.060)], "black", segs=14)
    if lod == 0:
        for s in SIDES:
            box(p, c + m @ V((s * 0.0835, 0.0, 0.0)), (0.004, 0.19, 0.16), "can", LOAD, r=0.0015, basis=m)


def sack(p, centre, half, high, deep, neck, lod):
    """A full woven sack lying across the carrier, slumped flat underneath, its neck gathered and tied.
    centre: the middle of its underside; neck: +1 or -1, the end it is tied at."""
    cx, base, cz = centre
    around = 20 if lod == 0 else 9
    # along the sack: place, girth, how far it is gathered into folds
    keys = [(-1.0, 0.22, 0.0), (-0.93, 0.62, 0.0), (-0.76, 0.95, 0.0), (-0.42, 1.08, 0.0), (-0.02, 0.92, 0.0),
            (0.34, 1.06, 0.0), (0.56, 0.88, 0.2), (0.71, 0.50, 0.7), (0.80, 0.20, 1.0), (0.86, 0.18, 1.0),
            (0.93, 0.36, 1.0), (1.0, 0.48, 0.8)]
    if lod:
        keys = [keys[i] for i in (0, 2, 4, 5, 7, 8, 11)]
    rings = []
    for u, k, gather in keys:
        middle = base + high * (0.5 * k if u < 0.55 else 0.5 * k + (0.60 - 0.5 * k) * min(1.0, (u - 0.55) / 0.3))
        ring = []
        for i in range(around):
            a = 2 * math.pi * i / around
            c, sn = math.cos(a), math.sin(a)
            wrinkle = 1.0 + 0.11 * noise.noise(V((u * 3.1 + neck, c * 2.3, sn * 2.3))) \
                + 0.17 * gather * math.sin(a * 6.0 + u * 9.0) * (1.0 if lod == 0 else 0.0)
            z = math.copysign(abs(c) ** 0.84, c) * deep * k * (1.0 + 0.10 * max(0.0, -sn)) * wrinkle
            y = math.copysign(abs(sn) ** (0.55 if sn < 0 else 1.0), sn) * high * 0.5 * k
            if sn > 0:
                y *= wrinkle
            ring.append(V((cx + neck * u * half, middle + y, cz + z)))
        rings.append(ring)
    loft(p, rings, "sack")
    if lod == 0:  # the twine round the neck
        tie = [rings[8][i].lerp(rings[9][i], 0.5) for i in range(around)]
        mid = sum(tie, V()) / around
        tube(p, [mid + (q - mid) * 1.07 for q in tie[::2]], 0.006, "leather", sides=5, closed=True)


def load(name, lod):
    p = Part(lod)
    top = bikes.LOAD_TOP
    rnd = random.Random(7)
    if name == "jerrycans":
        jerrycan(p, (0.0, top + 0.168, 0.775), True, lod)
        for s in SIDES:
            jerrycan(p, (s * 0.280, top - 0.195, 0.780), False, lod)
            x = bikes.grab_x(0.75)
            can = Part(lod)
            jerrycan(can, (s * 0.280, top - 0.195, 0.780), False, lod)
            ring = hull(section(can, 2, 0.75) + [(s * x, bikes.GRAB.y + 0.009), (s * x, bikes.GRAB.y - 0.009)])
            strap(p, [(q.x, q.y, 0.75) for q in lifted(ring, 0.0042)], lod, closed=True)
            hook(p, s * x, 0.75, s, lod)
        bare = Part(lod)
        jerrycan(bare, (0.0, top + 0.168, 0.775), True, lod)
        over(p, lod, 0.772, bare)
    elif name in ("crate_bread", "crate_soda"):
        w, d, h = 0.50, 0.37, 0.21 if name == "crate_bread" else 0.17
        cz = 0.785
        box(p, (0, top + 0.012, cz), (w, 0.022, d), "can", LOAD, r=0.008)
        # the top rim and the corner posts are moulded round, what hides among the goods is plain
        for y in ((0.055, h * 0.55, h) if name == "crate_bread" else (0.055, h)):
            for z in (-d / 2, d / 2):
                box(p, (0, top + y, cz + z), (w, 0.028, 0.018), "can", LOAD, r=0.006 if y == h else 0.0)
            for x in (-w / 2, w / 2):
                box(p, (x, top + y, cz), (0.018, 0.028, d - 0.016), "can", LOAD, r=0.006 if y == h else 0.0)
        for x in (-w / 2, -w / 6, w / 6, w / 2):
            for z in (-d / 2, d / 2):
                box(p, (x, top + h / 2, cz + z), (0.022, h, 0.020), "can", LOAD, r=0.006 if abs(x) == w / 2 else 0.0)
        if name == "crate_bread":
            for layer in range(2):
                for i, x in enumerate((-0.155, 0.0, 0.155)):
                    for z in (-0.088, 0.088):
                        at = V((x + rnd.uniform(-0.006, 0.006), top + 0.075 + layer * 0.105, cz + z))
                        ball(p, at, (0.070, 0.058, 0.082), "bread", segs=8, rows=5, power=0.6)
                        if lod == 0:  # a paper band round each loaf
                            box(p, at + V((0, 0.0, 0)), (0.142, 0.094, 0.050), "ticking", r=0.0)
            high = top + 0.245
        else:
            for i in range(6):
                for k in range(4):
                    at = V((-0.195 + 0.078 * i, top + 0.02, cz - 0.129 + 0.086 * k))
                    outer = i in (0, 5) or k in (0, 3)
                    lathe(p, at, (0, 1, 0), ([(0.031, 0.0)] if outer else []) + [(0.033, 0.11), (0.015, 0.170),
                          (0.013, 0.218), (0.0, 0.226)], (["glass_dark"] if outer else []) + ["glass_dark", "glass_dark",
                          "steel"], segs=7)
            high = top + 0.246
        bare = Part(lod)
        bare.extend(p)
        over(p, lod, cz - 0.09, bare)
        over(p, lod, cz + 0.09, bare)
    elif name == "sacks":
        sack(p, (0.0, top, 0.765), 0.335, 0.235, 0.205, 1.0, lod)
        turn = (Matrix.Translation((0, 0, 0.775)) @ Matrix.Rotation(0.17, 4, "Y") @ Matrix.Translation((0, 0, -0.775)))
        upper = Part(lod)
        sack(upper, (0.01, top + 0.208, 0.775), 0.295, 0.205, 0.175, -1.0, lod)
        p.extend(upper, turn)
        bare = Part(lod)
        bare.extend(p)
        over(p, lod, 0.705, bare)
        over(p, lod, 0.845, bare)
    elif name == "mattress":
        # rolled, lying across the carrier
        r = 0.175
        profile = [(0.0, -0.385), (r * 0.7, -0.39), (r, -0.36), (r * 1.02, 0.0), (r, 0.36), (r * 0.7, 0.39), (0.0, 0.385)]
        lathe(p, (0, top + r + 0.002, 0.785), (1, 0, 0), profile, "ticking", segs=24)
        if lod == 0:
            for s in SIDES:
                pts = []
                for i in range(70):
                    a = i / 70 * 2 * math.pi * 3.0
                    rr = r * (0.18 + 0.72 * i / 70)
                    pts.append((s * 0.392, top + r + math.sin(a) * rr, 0.785 + math.cos(a) * rr))
                tube(p, pts, 0.005, "leather", sides=4)
        for s in SIDES:
            # two straps round the roll, hooked on the rail before and behind it
            x, z0, z1 = s * 0.20, 0.665, 0.852
            ring = hull(section(p, 0, x) + [(z0, bikes.GRAB.y + 0.011), (z1, bikes.GRAB.y + 0.011)])
            first = ring.index((round(z1, 4), round(bikes.GRAB.y + 0.011, 4)))
            ring = ring[first:] + ring[:first]
            ring = ring[:ring.index((round(z0, 4), round(bikes.GRAB.y + 0.011, 4))) + 1]
            path = [ring[0]] + [(q.x, q.y) for q in lifted(ring, 0.0042) if q.y > bikes.GRAB.y + 0.017] + [ring[-1]]
            out = []
            for z, y in path:
                k = max(0.0, min(1.0, (y - bikes.GRAB.y - 0.011) / 0.075))
                rail = bikes.grab_x(z0 if z < 0.76 else z1)
                out.append((s * (rail + (0.20 - rail) * k), y, z))
            strap(p, out, lod, up=(1, 0, 0))
            for z in (z0, z1):
                hook(p, s * bikes.grab_x(z), z, s, lod)
    elif name == "parcel":
        w, h, d = 0.52, 0.40, 0.40
        cz = 0.790
        box(p, (0, top + h / 2 + 0.002, cz), (w, h, d), "card", r=0.012)
        box(p, (0, top + h + 0.004, cz), (w + 0.002, 0.003, 0.075), "leather", r=0.001)
        if lod == 0:
            box(p, (0, top + h * 0.55, cz + d / 2 + 0.001), (0.20, 0.13, 0.003), "ticking", r=0.001)
        bare = Part(lod)
        bare.extend(p)
        over(p, lod, cz - 0.11, bare)
        over(p, lod, cz + 0.085, bare)
    return p


# ----- far off ---------------------------------------------------------------------------------

def far_bike(kind):
    p = Part(0)
    for axle, w in ((bikes.AXLE_F[kind], 0.072), (bikes.AXLE_R[kind], 0.090)):
        r = axle.y
        ring = [(r - 0.072, -w / 2 * 0.6), (r - 0.018, -w / 2), (r, 0.0), (r - 0.018, w / 2), (r - 0.072, w / 2 * 0.6)]
        lathe(p, axle, (1, 0, 0), ring, "rubber", segs=9)
        # the bright rim shows from far off as much as the tyre does
        rim = [(r - 0.072, -w / 2 * 0.6), (r - 0.102, 0.0), (r - 0.072, w / 2 * 0.6)]
        lathe(p, axle, (1, 0, 0), rim, "steel" if kind == "a" else "alu", segs=9)
        lathe(p, axle, (1, 0, 0), [(0.02, -0.03), (0.07, 0.0), (0.02, 0.03)], "black" if kind != "c" else "chrome", segs=4)
        for k in range(3):
            a = math.pi * k / 3 + 0.3
            d = V((0, math.cos(a), math.sin(a))) * (r - 0.07)
            tube(p, [axle - d, axle + d], 0.012, "black" if kind == "a" else "alu", sides=3, caps=False)
    a, b = bikes.AXLE_F[kind], bikes.AXLE_R[kind]
    for s in SIDES:
        tube(p, [(s * 0.084, a.y, a.z), (s * 0.084, 0.99, bikes.fork_z(kind, 0.99))], 0.022, "alu", sides=4, caps=False)
        tube(p, [(s * 0.02, 0.99, -0.29), (s * 0.37, 1.045, -0.25)], 0.014, "black", sides=4)
        tube(p, [(s * 0.09, 0.39, 0.15), (s * 0.095, b.y, b.z)], 0.024, "black", sides=4, caps=False)
        tube(p, [(s * 0.128, b.y, b.z - 0.05), (s * 0.128, 0.69, 0.535)], 0.022, "black", sides=4, caps=False)
        box(p, (s * 0.175, 0.835, -0.428), (0.045, 0.040, 0.040), "amber", r=0.0, lamp=LEFT if s < 0 else RIGHT)
        box(p, (s * 0.160, 0.668, 0.952), (0.045, 0.040, 0.040), "amber", r=0.0, lamp=LEFT if s < 0 else RIGHT)
    box(p, (0, 0.40, -0.03), (0.18, 0.20, 0.27), "engine", r=0.0)
    box(p, (0, 0.55, -0.08), (0.14, 0.14, 0.17), "alu" if kind != "b" else "engine", r=0.0)
    tube(p, [(0.15, 0.27, 0.05), (0.17, 0.36, 0.86)], 0.040, "black" if kind == "b" else "chrome", sides=5)
    loft(p, [bikes.superellipse(0, 0.82, -0.30, 0.07, 0.06, 1.0, 8), bikes.superellipse(0, 0.85, -0.17, 0.15, 0.10, 0.8, 8),
             bikes.superellipse(0, 0.79, 0.02, 0.07, 0.05, 1.0, 8)], "paint", PAINT)
    loft(p, [bikes.superellipse(0, bikes.seat_shape(z, kind)[0] - 0.055, z, bikes.seat_shape(z, kind)[1], 0.055, 0.6, 6)
             for z in (-0.03, 0.45, 0.92)], "vinyl")
    box(p, (0, 0.63, 0.25), (0.25, 0.13, 0.40), "paint", PAINT, r=0.0)
    box(p, (0, 0.69, 0.76), (0.20, 0.07, 0.46), "paint", PAINT, r=0.0)
    box(p, (0, 0.885, -0.47), (0.24, 0.23, 0.13), "paint", PAINT, r=0.0)
    box(p, (0, 0.885, -0.541), (0.17, 0.16, 0.012), "reflector", r=0.0, lamp=HEAD)
    box(p, (0, 0.705, 0.978), (0.11, 0.065, 0.03), "red", r=0.0, lamp=TAIL)
    box(p, (0, 0.555, 1.012), (0.18, 0.11, 0.008), "can", PLAIN, r=0.0, basis=Matrix.Rotation(-0.24, 3, "X"))
    p.faces[-6:] = [f[:5] + ((0.95, 0.55, 0.02), f[6]) for f in p.faces[-6:]]
    mud = lambda u, v: (V((0.0, a.y, a.z)) + V((0, math.cos(-0.7 + 1.9 * v), math.sin(-0.7 + 1.9 * v))) * (a.y + 0.04)
                        + V(((u - 0.5) * 0.12, 0, 0)), V((0, 1, 0)))
    shell(p, mud, 2, 3, 0.0, "paint", PAINT)
    return p


def far_canopy():
    p = Part(0)
    for k in range(3):
        fn = lambda u, v, k=k: (V((-0.39 + 0.26 * (k + u), 2.03 - 0.55 * (-0.39 + 0.26 * (k + u)) ** 2, -0.50 + 1.38 * v)),
                                V((0, 1, 0)))
        shell(p, fn, 2, 1, 0.01, "canopy", CANOPY if k % 2 == 0 else PLAIN)
    for s in SIDES:
        for z0, z1 in ((0.70, 0.66), (-0.33, -0.40)):
            tube(p, [(s * 0.16, 0.80, z0), (s * 0.33, 1.95, z1)], 0.012, "steel", sides=3, caps=False)
    return p


def far_load(name):
    p = Part(0)
    top = bikes.LOAD_TOP
    if name == "jerrycans":
        box(p, (0, top + 0.17, 0.775), (0.27, 0.34, 0.17), "can", LOAD, r=0.0)
        for s in SIDES:
            box(p, (s * 0.280, top - 0.195, 0.78), (0.17, 0.34, 0.27), "can", LOAD, r=0.0)
    elif name in ("crate_bread", "crate_soda"):
        box(p, (0, top + 0.12, 0.785), (0.50, 0.23, 0.37), "bread" if name == "crate_bread" else "can",
            PLAIN if name == "crate_bread" else LOAD, r=0.0)
    elif name == "sacks":
        ball(p, (0, top + 0.22, 0.77), (0.29, 0.22, 0.21), "sack", segs=8, rows=4, power=0.7)
    elif name == "mattress":
        lathe(p, (0, top + 0.18, 0.785), (1, 0, 0), [(0.0, -0.39), (0.175, -0.37), (0.175, 0.37), (0.0, 0.39)], "ticking",
              segs=8)
    else:
        box(p, (0, top + 0.20, 0.790), (0.52, 0.40, 0.40), "card", r=0.0)
    return p
