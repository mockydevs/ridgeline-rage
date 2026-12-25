"""Pieces shared by the vehicles: wheels, lamps, mirrors, plates, people, racks and loads."""
import math
import random

import atlas
from kit import Mesh, V, region, spot, sw

SKINS = ("skin_a", "skin_b", "skin_c")
SHIRTS = ("shirt_a", "shirt_b", "shirt_c", "shirt_d", "shirt_e")


# ---------------------------------------------------------------- wheels

def tyre(m, r, width, rim, segments, x0, outer, detail):
    """One tyre and rim centred at x0; outer is +1 or -1, the side that shows."""
    hw = width * 0.5
    rub = lambda p, c, n: (atlas.TREAD[0] + 3, atlas.TREAD[1] + 3)

    def tread(p, c, n):
        a = math.atan2(c.y, c.z)
        b = math.atan2(p.y, p.z)
        d = (b - a + math.pi) % (2 * math.pi) - math.pi
        return region(atlas.TREAD, ((a / (2 * math.pi) * 6) % 0.7) + 0.15 + d * 6 / (2 * math.pi), 0.5 + (p.x - x0) / width * 0.9)

    def metal(p, c, n):
        return region(atlas.RIM, 0.5 + p.z / (2.4 * rim), 0.5 - p.y / (2.4 * rim))

    dark = spot(sw_box("under"))
    bev = min(0.05, width * 0.2)
    # (x from the middle towards the outer face, radius, tread block depth, material, texture)
    prof = [(-hw + 0.05, 0.0, 0, None, None), (-hw, rim, 0, "rubber", dark), (-hw, r - bev, 0, "rubber", rub),
            (-hw + bev * 0.6, r - 0.008, 0, "rubber", rub), (-hw * 0.45, r, 1, "rubber", tread),
            (-hw * 0.2, r - 0.012, 0, "rubber", tread), (0.0, r, 1, "rubber", tread), (hw * 0.2, r - 0.012, 0, "rubber", tread),
            (hw * 0.45, r, 1, "rubber", tread), (hw - bev * 0.6, r - 0.008, 0, "rubber", tread), (hw, r - bev, 0, "rubber", rub),
            (hw + 0.006, (r + rim) * 0.5, 0, "rubber", rub), (hw - 0.012, rim + 0.012, 0, "rubber", rub),
            (hw - 0.008, rim, 0, "metal", metal), (hw - 0.03, rim * 0.88, 0, "metal", metal),
            (hw - min(0.07, width * 0.34), rim * 0.74, 0, "metal", metal), (hw - min(0.05, width * 0.24), rim * 0.36, 0, "metal", metal),
            (hw - 0.012, rim * 0.24, 0, "metal", metal), (hw - 0.002, 0.0, 0, "metal", metal)]
    if detail < 1:
        prof = [prof[0], prof[1], prof[3], prof[9], prof[12], prof[13], prof[15], prof[18]]
    rings = []
    for x, rad, block, _, _ in prof:
        ring = []
        for k in range(segments):
            a = 2 * math.pi * k / segments
            rr = rad - (0.011 if block and k % 2 else 0.0)
            ring.append(m.v(V(x0 + x * outer, rr * math.sin(a), rr * math.cos(a))))
        rings.append(ring)
    for i in range(len(prof) - 1):
        _, rad_a, _, _, _ = prof[i]
        x_b, rad_b, _, mat, tex = prof[i + 1]
        x_a = prof[i][0]
        # the outward normal of this band of the profile
        nx, nr = (rad_a - rad_b), (x_b - x_a)
        for k in range(segments):
            a = 2 * math.pi * (k + 0.5) / segments
            out = V(nx * outer, nr * math.sin(a), nr * math.cos(a))
            f = [rings[i][k], rings[i][(k + 1) % segments], rings[i + 1][(k + 1) % segments], rings[i + 1][k]]
            if rad_a == 0.0:
                f = f[1:]
            elif rad_b == 0.0:
                f = f[:3]
            m.face(f, mat, tex, out=out)
    if detail >= 1:
        # ventilation holes and wheel nuts
        face_x = hw - min(0.06, width * 0.28)
        for i in range(6):
            a = 2 * math.pi * (i + 0.5) / 6
            pts = []
            for da, rr in ((-0.2, 0.46), (0.2, 0.46), (0.25, 0.66), (-0.25, 0.66)):
                pts.append(V(x0 + (face_x + 0.012) * outer, rim * rr * math.sin(a + da), rim * rr * math.cos(a + da)))
            m.quad(*pts, "metal", dark, out=V(outer, 0, 0))
            b = 2 * math.pi * i / 6
            m.box((x0 + (hw - 0.012) * outer, rim * 0.15 * math.sin(b), rim * 0.15 * math.cos(b)),
                  (0.028, 0.024, 0.024), "metal", metal)


def sw_box(name):
    return atlas.swatch_box(name)


def wheel(r, width, rim, side, segments=24, dual=False, detail=1):
    m = Mesh()
    if dual:
        tyre(m, r, width, rim, segments, width * 0.56 * side, side, detail)
        tyre(m, r, width, rim, segments, -width * 0.56 * side, side, 0)
    else:
        tyre(m, r, width, rim, segments, 0.0, side, detail)
    return m


def far_wheel(m, centre, r, width, side, mat):
    dark = spot(sw_box("black"))
    hub = spot(sw_box("steel"))
    x = centre[0] + width * 0.5 * side
    def ring(xx):
        out = []
        for k in range(6):
            angle = 2 * math.pi * k / 6 - math.pi / 2
            out.append(V(xx, centre[1] + r * math.sin(angle), centre[2] + r * math.cos(angle)))
        return out

    a = ring(x)
    b = ring(x - width * side)
    for k in range(6):
        j = (k + 1) % 6
        mid = (a[k] + a[j]) / 2 - V(x, centre[1], centre[2])
        mid.x = 0
        m.quad(a[k], a[j], b[j], b[k], mat, dark, out=mid)
    m.face([m.v(p) for p in a], mat, hub, out=V(side, 0, 0))


# ---------------------------------------------------------------- lamps, plates, mirrors

def lens(m, centre, facing, w, h, mat, box, depth=0.03, bezel=True, n=12):
    """A lamp glass with rounded-square outline on a face looking along facing*Z."""
    c = V(*centre)

    def ring(scale, z, power=0.55):
        out = []
        for k in range(n):
            a = 2 * math.pi * k / n
            ca, sa = math.cos(a), math.sin(a)
            out.append(c + V(math.copysign(abs(ca) ** power, ca) * w * 0.5 * scale,
                             math.copysign(abs(sa) ** power, sa) * h * 0.5 * scale, z * facing))
        return out

    tex = lambda p, cc, nn: region(box, 0.5 + (p.x - c.x) / w * 0.92, 0.5 - (p.y - c.y) / h * 0.92)

    def skin(a, b, material, texture):
        for k in range(n):
            j = (k + 1) % n
            mid = (a[k] + a[j] + b[k] + b[j]) / 4 - c
            m.quad(a[k], a[j], b[j], b[k], material, texture, out=V(mid.x * 3, mid.y * 3, facing * 0.02))

    front = ring(0.82, depth)
    if bezel:
        skin(ring(1.16, -0.02), ring(1.12, depth * 0.7), "trim", sw("black"))
        skin(ring(1.12, depth * 0.7), ring(1.0, depth * 0.6), "trim", sw("chrome"))
    skin(ring(1.0, depth * 0.6), front, mat, tex)
    mid = m.v(c + V(0, 0, (depth + 0.008) * facing))
    ids = [m.v(p) for p in front]
    for k in range(n):
        m.face([ids[k], ids[(k + 1) % n], mid], mat, tex, out=V(0, 0, facing))


def plate(m, centre, facing, index, rear, w=0.52, h=0.13):
    c = V(*centre)
    box = atlas.plate_box(index, rear)
    right = V(facing, 0, 0)
    tex = lambda p, cc, nn: region(box, 0.5 + (p - c).dot(right) / w, 0.5 - (p.y - c.y) / h)
    up = V(0, h / 2, 0)
    m.quad(c - right * w / 2 - up, c + right * w / 2 - up, c + right * w / 2 + up, c - right * w / 2 + up,
           "trim", tex, out=V(0, 0, facing))
    m.box((c.x, c.y, c.z - 0.012 * facing), (w + 0.03, h + 0.03, 0.018), "trim", sw("black"))


def mirror(m, base, side, reach, size, shell="black", detail=1):
    b = V(*base)
    head = b + V(side * reach, 0.07, 0.02)
    m.tube([b, b + V(side * reach * 0.6, 0.06, 0.0), head], 0.012 + size[1] * 0.02, 5, "trim", sw("black"), caps=False)
    m.box(head + V(side * size[0] * 0.35, 0.02, 0), (size[0], size[1], 0.07), "trim", sw(shell), r=0.03, seg=2 if detail else 1)
    c = head + V(side * size[0] * 0.35, 0.02, 0.0365)
    hw, hh = size[0] * 0.4, size[1] * 0.4
    m.quad(c + V(-hw, -hh, 0), c + V(hw, -hh, 0), c + V(hw, hh, 0), c + V(-hw, hh, 0), "trim", sw("chrome"), out=V(0, 0, 1))


def wiper(m, a, b):
    a, b = V(*a), V(*b)
    mid = (a + b) / 2 + V(0, 0.015, -0.01)
    m.tube([a, mid, b], 0.008, 4, "trim", sw("black"), caps=False)
    d = (b - a).normalized()
    m.tube([mid - d * 0.2 + V(0, 0.004, 0), mid + d * 0.2], 0.009, 4, "trim", sw("black"), caps=False)


# ---------------------------------------------------------------- people

def ellipse(c, rx, rz, n=9):
    return [c + V(math.cos(2 * math.pi * k / n) * rx, 0, math.sin(2 * math.pi * k / n) * rz) for k in range(n)]


def person(m, seat, seed, hands=None, lean=0.02):
    """Head, shoulders, body and arms; seat is where the hips rest. Faces -Z."""
    rng = random.Random(seed)
    skin, shirt = rng.choice(SKINS), rng.choice(SHIRTS)
    s = V(*seat)
    k = rng.uniform(0.93, 1.05)
    rings = []
    for y, rx, rz, z in ((0.0, 0.16, 0.12, 0.0), (0.18, 0.15, 0.11, -0.01), (0.34, 0.18, 0.12, -lean), (0.45, 0.21, 0.11, -lean),
                         (0.51, 0.13, 0.09, -lean), (0.55, 0.055, 0.055, -lean)):
        rings.append(ellipse(s + V(0, y * k, z), rx * k, rz * k))
    m.rings(rings, "trim", sw(shirt), caps=False)
    m.tube([s + V(0, 0.52 * k, -lean), s + V(0, 0.61 * k, -lean - 0.01)], 0.05, 6, "trim", sw(skin), caps=False)
    head = s + V(0, 0.69 * k, -lean - 0.015)
    m.ball(head, (0.082, 0.112, 0.095), 10, 7, "trim", sw(skin))
    style = rng.random()
    if style < 0.6:
        m.ball(head + V(0, 0.035, 0.012), (0.09, 0.09, 0.1), 10, 5, "trim", sw("hair"))
    else:
        m.ball(head + V(0, 0.06, 0.008), (0.094, 0.07, 0.106), 10, 5, "trim", sw(rng.choice(SHIRTS)))
    for side in (1, -1):
        shoulder = s + V(side * 0.19 * k, 0.44 * k, -lean)
        if hands:
            hand = V(*hands[0 if side < 0 else 1])
            elbow = (shoulder + hand) / 2 + V(side * 0.06, -0.09, 0.05)
        else:
            elbow = s + V(side * 0.24, 0.19, -0.01)
            hand = s + V(side * 0.14, 0.1, -0.22)
        m.tube([shoulder, elbow], [0.055, 0.042], 5, "trim", sw(shirt))
        m.tube([elbow, hand], [0.038, 0.028], 5, "trim", sw(skin))
        m.ball(hand, (0.032, 0.028, 0.045), 6, 4, "trim", sw(skin))


def seat(m, at, width=0.46, back=0.55):
    s = V(*at)
    m.box(s + V(0, -0.07, -0.03), (width, 0.14, 0.46), "trim", sw("seat"), r=0.05)
    m.box(s + V(0, back * 0.45, 0.2), (width, back, 0.11), "trim", sw("seat"), r=0.05, pitch=-0.16)


def bus_seat(m, at, width=0.46):
    """A seat of a bus or coach, there whether anyone sits or not: a cushion 12 cm thick under the
    seat point, a backrest leaning a little back up to the neck with a rounded top, and a leg down
    to the deck 45 cm below."""
    s, h = V(*at), width / 2
    side = [(-0.25, -0.04), (-0.22, -0.01), (0.17, -0.01), (0.17, -0.13), (-0.21, -0.13), (-0.25, -0.10)]  # z, y
    m.rings([[s + V(x, y, z) for z, y in side] for x in (-h, h)], "trim", sw("shirt_a"))
    back = [(-h, -0.13), (h, -0.13), (h, 0.49), (h - 0.05, 0.57), (h * 0.45, 0.61), (-h * 0.45, 0.61), (0.05 - h, 0.57), (-h, 0.49)]
    m.rings([[s + V(x, y, z + (y + 0.01) * 0.14) for x, y in back] for z in (0.13, 0.22)], "trim", sw("shirt_a"))
    m.box(s + V(0, -0.29, 0.02), (0.07, 0.32, 0.07), "trim", sw("black"))


def deck(m, z0, z1, y, half):
    """The floor the seats of a bus stand on."""
    m.quad(V(-half, y, z0), V(half, y, z0), V(half, y, z1), V(-half, y, z1), "trim", sw("interior"), out=V(0, 1, 0))


def driver(m, at, seed=1, who=None):
    """A driver with hands on the wheel, and the wheel. `who` takes the person, if apart from the rest."""
    s = V(*at)
    wheel_c = s + V(0, 0.25, -0.40)
    tilt = 0.45
    pts = []
    for i in range(17):
        a = 2 * math.pi * i / 16
        pts.append(wheel_c + V(math.cos(a) * 0.18, math.sin(a) * 0.18 * math.cos(tilt), -math.sin(a) * 0.18 * math.sin(tilt)))
    m.tube(pts, 0.016, 5, "trim", sw("black"), caps=False)
    m.tube([wheel_c, wheel_c + V(0, -0.08, -0.17)], 0.028, 5, "trim", sw("black"))
    m.tube([wheel_c + V(-0.17, 0, 0), wheel_c + V(0.17, 0, 0)], 0.014, 4, "trim", sw("black"), caps=False)
    person(who or m, s, seed, hands=(wheel_c + V(-0.16, 0.04, 0.01), wheel_c + V(0.16, 0.04, 0.01)), lean=0.0)
    seat(m, s)


# ---------------------------------------------------------------- racks and loads

def rack(m, x, y, z0, z1, legs, bars, radius=0.016, sides=5):
    """A roof rack: side rails at height y, cross bars and legs down to the roof (legs metres long)."""
    steel = sw("black")
    for side in (1, -1):
        m.tube([(side * x, y, z0), (side * x, y, z1)], radius, sides, "trim", steel)
        for z in (z0 + 0.08, (z0 + z1) / 2, z1 - 0.08):
            m.tube([(side * x, y, z), (side * (x + 0.01), y - legs, z)], radius * 0.9, 4, "trim", steel, caps=False)
    for i in range(bars):
        z = z0 + (z1 - z0) * i / (bars - 1)
        m.tube([(-x, y, z), (x, y, z)], radius * 0.85, sides, "trim", steel, caps=False)


def sack(m, centre, size, seed, mat="trim", swatch="hessian", around=10, rows=7, neck=True):
    c = V(*centre)
    m.ball(c, (size[0] / 2, size[1] / 2, size[2] / 2), around, rows, mat, sw(swatch), lumps=0.09, seed=seed, flat=0.25)
    if neck and rows > 4:
        top = c + V(0, size[1] * 0.45, 0)
        m.tube([top, top + V(0.03, size[1] * 0.16, 0.02)], [size[0] * 0.14, size[0] * 0.09], 5, mat, sw(swatch))


def heap(m, x0, x1, z0, z1, floor, seed, swatch="hessian", size=(0.55, 0.42, 0.75), layers=2, mat="trim", around=9, rows=6, sag=0.0, taper=0.14):
    """Sacks or cabbages piled in a bed."""
    rng = random.Random(seed)
    for layer in range(layers):
        inset = layer * taper
        nx = max(1, int(round((x1 - x0 - inset * 2) / size[0])))
        nz = max(1, int(round((z1 - z0 - inset * 2) / size[2])))
        for i in range(nx):
            for j in range(nz):
                x = x0 + inset + (x1 - x0 - inset * 2) * (i + 0.5) / nx + rng.uniform(-0.05, 0.05)
                z = z0 + inset + (z1 - z0 - inset * 2) * (j + 0.5) / nz + rng.uniform(-0.05, 0.05)
                t = (z - z0) / (z1 - z0)
                y = floor + size[1] * (0.42 + layer * 0.72) + rng.uniform(-0.04, 0.05) - sag * math.sin(math.pi * t)
                sack(m, (x, y, z), (size[0] * rng.uniform(0.95, 1.2), size[1] * rng.uniform(0.9, 1.12), size[2] * rng.uniform(0.9, 1.15)),
                     seed * 100 + layer * 37 + i * 7 + j, mat, swatch, around, rows)
