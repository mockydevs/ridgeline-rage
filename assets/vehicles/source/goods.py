"""The lorry, the tractor unit, its two semi-trailers and the tuktuk."""
import math

import atlas
import parts
from cars import LOD, band, lamp_z, arch_lips, bumper, exhaust, occupants, styler, window_seals, windscreen_wipers
from kit import Mesh, V, paint, region, spot, sw, table
from shell import Shell
from vans import big_lamps


def cab(m, c, lod):
    """A flat-fronted cab over the front axle."""
    r, az = c["radius"], c["axle"]
    sh = Shell(c["z0"], c["z1"], c["top"], c["belt"], c["sill"], c["width"], c["roof_width"],
               arches=((az, r, r + 0.08),), **c["shell"])
    o = LOD[lod]
    breaks = [z for w in band(c["windows"], lod) for z in w] + list(c["screen"])
    sh.build(m, styler(lod, c["windows"], c["screen"], None), breaks=breaks, step=o["step"] * (1.0 if lod == 0 else 2),
             arch_samples=o["arch"], keys=o["keys"], columns=o["columns"])
    if lod == 2:
        return sh
    big_lamps_front(m, sh, lod, c)
    arch_lips(m, sh, lod, 0.045)
    gy, gw, gh = c["grille"]
    gz = sh.end_z(True, 0.0, gy)
    m.box((0, gy, gz + 0.005), (gw, gh, 0.035), "trim", sw("black"), r=0.015 if lod == 0 else 0)
    if lod == 0:
        for t in (-0.3, -0.05, 0.2):
            m.box((0, gy + gh * t, gz - 0.018), (gw * 0.9, 0.022, 0.014), "trim", sw("chrome"))
    y, h = c["bumper"]
    bumper(m, sh, True, y, h, 0.1, sw("chassis"), points=11 if lod == 0 else 5)
    parts.plate(m, (0, y, sh.end_z(True, 0.0, y) - 0.118), -1, c["index"], False)
    mz, my = c["mirror"]
    for side in (1, -1):
        parts.mirror(m, (side * (sh.x_at(mz, my) - 0.02), my, mz), side, 0.17, (0.17, 0.4), detail=1 - lod)
    # step under each door
    for side in (1, -1):
        m.box((side * (table(sh.width, c["step"]) - 0.12), c["step_y"], c["step"]), (0.24, 0.07, 0.4), "trim", sw("chassis"), r=0.02 if lod == 0 else 0)
    if lod == 0:
        window_seals(m, sh, c["windows"], c["screen"], None)
        for z in c["doors"]:
            sh.line_up(m, z, 2.4, 6.9, 0.014, "trim", sw("black"), out=0.003)
        for side in (1, -1):
            m.box(sh.point(c["doors"][1] - 0.14, 5.4, side, 0.018), (0.035, 0.045, 0.17), "trim", sw("black"), r=0.012)
        sh.inner(m, c["screen"][1] - 0.1, c["cabin_end"])
        dz = c["screen"][1] - 0.08
        m.box((0, table(sh.belt, dz) - 0.11, dz), (table(sh.width, dz) * 1.85, 0.2, 0.3), "trim", sw("interior"), r=0.06)
        occupants(m, c["people"])
        windscreen_wipers(m, sh, c["screen"])
        sh.line_along(m, 12.97, c["screen"][0], c["screen"][1], 0.035, "trim", sw("black"), sides=(1,), out=0.008, step=0.1)
    return sh


def big_lamps_front(m, sh, lod, c):
    hx, hy, hw, hh = c["head"]
    for side, turn in ((-1, "light_turn_L"), (1, "light_turn_R")):
        parts.lens(m, (side * hx, hy, lamp_z(sh, True, hx, hw, hy)), -1, hw, hh, "light_front", atlas.HEAD, depth=0.022, bezel=lod == 0, n=12 if lod == 0 else 6)
        tx = hx + hw * 0.5 + 0.065
        parts.lens(m, (side * tx, hy, sh.end_z(True, tx, hy)), -1, 0.09, hh * 0.9, turn, atlas.AMBER, depth=0.02, bezel=False, n=8 if lod == 0 else 4)


def tail_lamps(m, lod, x, y, z):
    for side, turn in ((-1, "light_turn_L"), (1, "light_turn_R")):
        m.box((side * (x - 0.07), y, z - 0.03), (0.34, 0.14, 0.05), "trim", sw("black"))
        parts.lens(m, (side * x, y, z), 1, 0.13, 0.11, "light_brake", atlas.BRAKE, bezel=False, n=8 if lod == 0 else 4)
        parts.lens(m, (side * (x - 0.15), y, z), 1, 0.12, 0.11, turn, atlas.AMBER, bezel=False, n=8 if lod == 0 else 4)


def chassis(m, x, y, z0, z1, lod, cross=4):
    for side in (1, -1):
        m.box((side * x, y, (z0 + z1) / 2), (0.1, 0.22, z1 - z0), "trim", sw("chassis"), r=0.015 if lod == 0 else 0)
    for i in range(cross):
        z = z0 + 0.15 + (z1 - z0 - 0.3) * i / (cross - 1)
        m.box((0, y, z), (x * 2, 0.12, 0.09), "trim", sw("chassis"))


def mudguard(m, x, width, az, ay, radius, lod, mat="trim", tex=None):
    n = 10 if lod == 0 else 4
    tex = tex or sw("chassis")
    outer, inner = [], []
    for i in range(n + 1):
        a = math.pi * (0.12 + 0.76 * i / n)
        outer.append((az - math.cos(a) * (radius + 0.02), ay + math.sin(a) * (radius + 0.02)))
        inner.append((az - math.cos(a) * radius, ay + math.sin(a) * radius))
    x0, x1 = x - width / 2, x + width / 2
    for i in range(n):
        for ring, out in ((outer, 1), (inner, -1)):
            (za, ya), (zb, yb) = ring[i], ring[i + 1]
            m.quad((x0, ya, za), (x1, ya, za), (x1, yb, zb), (x0, yb, zb), mat, tex, out=V(0, (ya + yb - 2 * ay) * out, (za + zb - 2 * az) * out))
        for xx, facing in ((x0, -1), (x1, 1)):
            m.quad((xx, inner[i][1], inner[i][0]), (xx, outer[i][1], outer[i][0]), (xx, outer[i + 1][1], outer[i + 1][0]),
                   (xx, inner[i + 1][1], inner[i + 1][0]), mat, tex, out=V(facing, 0, 0))


def flap(m, x, y, z, w, h):
    m.box((x, y, z), (w, h, 0.02), "trim", sw("black"))


def cylinder_x(m, centre, radius, length, sides, mat, tex, axis="x"):
    c = V(*centre)
    d = V(length / 2, 0, 0) if axis == "x" else V(0, 0, length / 2)
    bev = d.normalized() * min(0.04, length * 0.1)
    m.tube([c - d, c - d + bev, c + d - bev, c + d], [radius * 0.9, radius, radius, radius * 0.9], sides, mat, tex)


# ---------------------------------------------------------------- lorry

LORRY = dict(
    index=7, z0=-2.93, z1=-1.3, axle=-1.75, radius=0.48,
    top=[(-2.93, 1.66), (-2.86, 1.82), (-2.66, 2.34), (-2.5, 2.46), (-2.2, 2.52), (-1.45, 2.52), (-1.3, 2.46)],
    belt=[(-2.93, 1.52), (-2.7, 1.68), (-1.3, 1.72)],
    sill=[(-2.93, 0.82), (-2.6, 0.74), (-1.3, 0.74)],
    width=[(-2.93, 1.02), (-2.5, 1.09), (-1.3, 1.08)],
    roof_width=[(-2.93, 0.95), (-2.4, 0.98), (-1.3, 0.97)],
    windows=[(-2.55, -1.6)], screen=(-2.90, -2.62), doors=[-2.62, -1.52], cabin_end=-1.38,
    head=(0.74, 1.12, 0.22, 0.17), grille=(1.38, 1.24, 0.24), bumper=(0.82, 0.26), mirror=(-2.72, 1.95), step=-2.5, step_y=0.62,
    people=[(0.55, 1.42, -1.85, "driver", 81), (-0.55, 1.42, -1.85, "p", 37)],
    shell=dict(end_round=(0.14, 0.1), bow=(0.11, 0.0), top_round=0.2, crown=0.035, side_round=0.1),
)


def lorry(lod):
    c = LORRY
    m = Mesh()
    sh = cab(m, c, lod)
    floor, side_top = 1.18, 2.22
    z0, z1 = -1.14, 3.45

    def droop(z):  # an old lorry loaded past its springs sags behind the cab
        return 0.07 * max(0.0, (z - z0) / (z1 - z0)) - 0.035 * math.sin(math.pi * (z - z0) / (z1 - z0))

    n = 6 if lod == 0 else 2
    zs = [z0 + (z1 - z0) * i / n for i in range(n + 1)]

    def plank(x, y, h, thick, tex, mat="trim"):
        rings = []
        for z in zs:
            dy = -droop(z)
            rings.append([V(x - thick / 2, y + dy, z), V(x + thick / 2, y + dy, z), V(x + thick / 2, y + h + dy, z), V(x - thick / 2, y + h + dy, z)])
        m.rings(rings, mat, tex)

    if lod == 2:
        for side in (1, -1):
            m.box((side * 1.05, 1.65, 1.15), (0.08, 1.0, 4.6), "trim", sw("hessian"))
        m.box((0, 2.38, 1.15), (1.9, 0.75, 4.3), "trim", sw("sisal"))
        m.box((0, 0.9, 0.6), (0.9, 0.35, 5.4), "trim", sw("chassis"))
        for z in (z0 + 0.03, z1 - 0.03):
            m.box((0, 1.66, z), (2.1, 0.95, 0.07), "trim", sw("wood"))
        return m
    # bed floor, plank sides and iron posts
    m.box((0, floor - 0.07 - 0.035, 1.155), (2.16, 0.1, 4.59), "trim", sw("chassis"), pitch=0.015)
    for side in (1, -1):
        plank(side * 1.07, floor - 0.04, 0.16, 0.06, sw("rust"))
        for i in range(4):
            if lod == 0:
                plank(side * 1.055, floor + 0.16 + i * 0.23, 0.19, 0.045, sw("wood"))
        if lod == 1:
            plank(side * 1.055, floor + 0.16, 0.88, 0.045, sw("wood"))
        for z in (z0 + 0.05, z0 + 1.15, z0 + 2.3, z0 + 3.45, z1 - 0.05):
            m.box((side * 1.085, (floor + side_top) / 2 - droop(z), z), (0.05, side_top - floor + 0.1, 0.09), "trim", sw("rust"), r=0.012 if lod == 0 else 0)
    # headboard over the cab and the tailboard
    for i in range(5):
        m.box((0, floor + 0.11 + i * 0.235, z0 + 0.03), (2.12, 0.19, 0.05), "trim", sw("wood"), r=0.01 if lod == 0 else 0)
    for i in range(4):
        m.box((0, floor + 0.09 + i * 0.23 - droop(z1), z1 - 0.02), (2.1, 0.19, 0.05), "trim", sw("wood"), r=0.01 if lod == 0 else 0)
    sign = (atlas.SIGNS[0], atlas.SIGNS[1] + 224, atlas.SIGNS[2], 80)
    y = floor + 0.55 - droop(z1)
    m.quad((-0.82, y - 0.09, z1 + 0.012), (0.82, y - 0.09, z1 + 0.012), (0.82, y + 0.09, z1 + 0.012), (-0.82, y + 0.09, z1 + 0.012), "trim",
           lambda p, cc, nn: region(sign, 0.5 + p.x / 1.64, 0.5 - (p.y - y) / 0.18), out=V(0, 0, 1))
    # the load: sacks to well above the sides, cabbages netted on at the back
    around, rows = (8, 5) if lod == 0 else (5, 3)
    parts.heap(m, -1.02, 1.02, z0 + 0.1, 2.3, floor + 0.55, 71, size=(0.66, 0.46, 0.86), layers=2, around=around, rows=rows, sag=0.04, taper=0.12)
    for x, z, sw_name, seed in ((-0.5, 0.1, "charcoal", 3), (0.45, -0.5, "sisal", 4), (0.3, 1.4, "charcoal", 5), (-0.35, -0.75, "sisal", 6)):
        parts.sack(m, (x, 2.53, z), (0.62, 0.5, 0.8), seed, swatch=sw_name, around=around, rows=rows)
    parts.heap(m, -1.0, 1.0, 2.35, 3.38, floor + 0.62, 77, swatch="cabbage", size=(0.4, 0.34, 0.4), layers=3, around=7 if lod == 0 else 5, rows=4 if lod == 0 else 3, taper=0.1)
    m.box((0, 1.62, 1.2), (1.9, 0.9, 4.2), "trim", sw("hessian"))
    if lod == 0:
        for z in (-0.3, 1.1):
            m.tube([(-1.09, 2.2, z), (-0.6, 2.6, z), (0.0, 2.76, z + 0.05), (0.6, 2.6, z), (1.09, 2.2, z)], 0.014, 4, "trim", sw("sisal"), caps=False)
        for x in (-0.5, 0.4):
            m.tube([(x, 2.3, z0 + 0.1), (x, 2.77, -0.3), (x, 2.75, 1.5), (x, 2.45, 3.2)], 0.012, 4, "trim", sw("sisal"), caps=False)
    # running gear
    chassis(m, 0.45, 0.82, -2.6, 3.3, lod, 5)
    for side in (1, -1):
        mudguard(m, side * 0.93, 0.56, 1.75, 0.48, 0.55, lod)
        flap(m, side * 0.9, 0.55, 2.4, 0.55, 0.55)
    cylinder_x(m, (0.82, 0.74, -0.45), 0.27, 0.95, 14 if lod == 0 else 8, "trim", sw("steel"), axis="z")
    m.box((-0.82, 0.74, -0.5), (0.4, 0.34, 0.6), "trim", sw("chassis"), r=0.03 if lod == 0 else 0)
    m.box((0, 0.72, 3.38), (2.14, 0.14, 0.1), "trim", sw("chassis"), r=0.02 if lod == 0 else 0)
    m.box((0, 0.93, 3.36), (1.7, 0.3, 0.06), "trim", sw("chassis"))
    tail_lamps(m, lod, 0.94, 0.93, 3.41)
    parts.plate(m, (0, 0.93, 3.43), 1, c["index"], True)
    if lod == 0:
        m.tube([(-0.5, 0.66, -0.6), (-0.95, 0.62, -0.1), (-1.0, 0.62, 0.6)], 0.055, 7, "trim", sw("rust"))
        m.ball((0, 0.5, 1.75), (0.22, 0.2, 0.2), 10, 6, "trim", sw("chassis"))
        for z in (-1.75, 1.75):
            m.box((0, 0.48, z), (1.7, 0.09, 0.09), "trim", sw("chassis"))
    return m


# ---------------------------------------------------------------- tractor unit

TRUCK = dict(
    index=8, z0=-3.04, z1=-0.75, axle=-1.7, radius=0.52,
    top=[(-3.04, 2.02), (-2.97, 2.2), (-2.76, 2.9), (-2.55, 3.08), (-2.1, 3.15), (-0.95, 3.15), (-0.75, 3.05)],
    belt=[(-3.04, 1.86), (-2.8, 2.05), (-0.75, 2.1)],
    sill=[(-3.04, 1.0), (-2.7, 0.9), (-0.75, 0.9)],
    width=[(-3.04, 1.17), (-2.6, 1.248), (-0.75, 1.235)],
    roof_width=[(-3.04, 1.09), (-2.5, 1.13), (-0.75, 1.12)],
    windows=[(-2.7, -1.65)], screen=(-3.01, -2.73), doors=[-2.78, -1.55], cabin_end=-1.3,
    head=(0.82, 0.9, 0.24, 0.16), grille=(1.5, 1.5, 0.5), bumper=(0.82, 0.32), mirror=(-2.85, 2.35), step=-2.55, step_y=0.55,
    people=[(0.62, 1.78, -2.05, "driver", 91)],
    shell=dict(end_round=(0.16, 0.14), bow=(0.14, 0.02), top_round=0.24, crown=0.04, side_round=0.12),
)


def truck(lod):
    c = TRUCK
    m = Mesh()
    sh = cab(m, c, lod)
    # roof air deflector, rounded and sloping forward
    rings = []
    for z, h, w in ((-2.45, 0.02, 0.85), (-1.9, 0.14, 1.02), (-1.3, 0.23, 1.1), (-0.85, 0.235, 1.1)):
        base = 3.155
        rings.append([V(-w, base - 0.02, z), V(-w * 0.93, base + h * 0.75, z), V(-w * 0.6, base + h, z), V(w * 0.6, base + h, z),
                      V(w * 0.93, base + h * 0.75, z), V(w, base - 0.02, z)])
    m.rings(rings, "paint", paint)
    if lod == 2:
        m.box((0, 0.95, 0.9), (1.0, 0.3, 4.0), "trim", sw("chassis"))
        for side in (1, -1):
            m.box((side * 0.9, 1.1, 1.7), (0.55, 0.06, 2.3), "trim", sw("chassis"))
        return m
    chassis(m, 0.45, 0.92, -2.7, 2.85, lod, 5)
    for side in (1, -1):
        cylinder_x(m, (side * 0.9, 0.72, -0.1), 0.33, 1.15, 16 if lod == 0 else 8, "trim", sw("steel"), axis="z")
        if lod == 0:
            for z in (-0.45, 0.25):
                cylinder_x(m, (side * 0.9, 0.72, z), 0.338, 0.06, 16, "trim", sw("chassis"), axis="z")
        for z in (1.05, 2.35):
            mudguard(m, side * 0.93, 0.58, z, 0.52, 0.6, lod)
        flap(m, side * 0.93, 0.62, 2.95, 0.58, 0.6)
    # the fifth wheel, where the trailer rests
    m.box((0, 1.13, 1.6), (1.0, 0.1, 0.9), "trim", sw("chassis"), r=0.04 if lod == 0 else 0)
    m.box((0, 1.21, 1.6), (0.75, 0.07, 0.75), "trim", sw("black"), r=0.03 if lod == 0 else 0)
    m.box((0, 0.98, 2.86), (1.6, 0.18, 0.08), "trim", sw("chassis"))
    tail_lamps(m, lod, 0.7, 0.98, 2.91)
    parts.plate(m, (0, 0.98, 2.92), 1, c["index"], True)
    # exhaust stack behind the cab
    n = 9 if lod == 0 else 5
    m.tube([(-0.6, 0.85, -0.45), (-0.95, 0.9, -0.55), (-0.98, 1.3, -0.56), (-0.98, 3.2, -0.56)], 0.075, n, "trim", sw("steel"))
    if lod == 0:
        m.tube([(-0.98, 1.6, -0.56), (-0.98, 2.7, -0.56)], 0.1, 10, "trim", sw("chrome"))
        for x, s in ((0.35, "shirt_c"), (0.55, "trim")):
            m.tube([(x, 1.6, -0.74), (x, 1.2, -0.45), (x + 0.05, 1.08, 0.3), (x, 1.14, 1.15)], 0.022, 5, "trim", sw(s), caps=False)
        for x in (-0.6, -0.3, 0.0, 0.3, 0.6):
            zz = sh.skin_z(True, 2.97)
            m.box((x, 2.97, zz - 0.005), (0.09, 0.05, 0.035), "trim", sw("yellow"), r=0.012)
    return m


# ---------------------------------------------------------------- semi-trailers (origin under the middle axle)

T_FRONT, T_REAR, T_AXLES, T_PIN = -9.8, 2.6, (-1.33, 0.0, 1.33), -8.6


def trailer_gear(m, lod, index):
    chassis(m, 0.55, 1.22, T_FRONT + 0.2, T_REAR - 0.1, lod, 7)
    for side in (1, -1):
        for z in T_AXLES:
            mudguard(m, side * 0.96, 0.52, z, 0.52, 0.6, lod)
        flap(m, side * 0.96, 0.66, 2.1, 0.52, 0.6)
        # landing legs, wound up
        m.box((side * 0.85, 0.78, -6.9), (0.11, 0.75, 0.13), "paint", paint, r=0.015 if lod == 0 else 0)
        m.box((side * 0.85, 0.36, -6.9), (0.26, 0.06, 0.28), "trim", sw("chassis"))
        m.box((side * 1.19, 0.82, -3.9), (0.04, 0.08, 3.6), "trim", sw("steel"))
        m.box((side * 1.19, 0.58, -3.9), (0.04, 0.08, 3.6), "trim", sw("steel"))
        for z in (-5.6, -2.2):
            m.box((side * 1.17, 0.85, z), (0.05, 0.6, 0.07), "trim", sw("chassis"))
    for z in T_AXLES:
        m.box((0, 0.55, z), (1.9, 0.13, 0.13), "trim", sw("chassis"))
        for side in (1, -1):
            m.box((side * 0.55, 0.85, z), (0.1, 0.55, 0.12), "trim", sw("chassis"))
    m.box((0, 0.62, T_REAR - 0.05), (2.3, 0.14, 0.1), "paint", paint, r=0.025 if lod == 0 else 0)
    for side in (1, -1):
        m.box((side * 0.55, 0.88, T_REAR - 0.1), (0.1, 0.5, 0.08), "trim", sw("chassis"))
    m.box((0, 0.98, T_REAR - 0.07), (2.42, 0.22, 0.08), "trim", sw("chassis"))
    tail_lamps(m, lod, 1.06, 0.98, T_REAR - 0.02)
    parts.plate(m, (0, 0.98, T_REAR - 0.015), 1, index, True)


def trailer_box(lod):
    m = Mesh()
    y0, y1 = 1.36, 3.9
    if lod == 2:
        m.box((0, (y0 + y1) / 2, (T_FRONT + T_REAR) / 2), (2.5, y1 - y0, T_REAR - T_FRONT), "cargo", sw("container"))
        m.box((0, 1.2, -3.6), (1.2, 0.25, 12.0), "trim", sw("chassis"))
        return m
    trailer_gear(m, lod, 9)
    z0, z1 = T_FRONT + 0.06, T_REAR - 0.06
    w, lo, hi = 1.21, y0 + 0.12, y1 - 0.1
    ribs = 30 if lod == 0 else 8
    for side in (1, -1):
        pts = []
        pitch = (z1 - z0) / ribs
        for i in range(ribs):
            a = z0 + i * pitch
            pts += [(a, 0.0), (a + pitch * 0.35, 0.0), (a + pitch * 0.5, -0.035), (a + pitch * 0.85, -0.035)]
        pts.append((z1, 0.0))
        for (za, da), (zb, db) in zip(pts, pts[1:]):
            m.quad((side * (w + da), lo, za), (side * (w + db), lo, zb), (side * (w + db), hi, zb), (side * (w + da), hi, za),
                   "cargo", sw("container"), out=V(side, 0, (da - db) * side))
    m.box((0, (lo + hi) / 2, T_FRONT + 0.05), (2.4, hi - lo, 0.04), "cargo", sw("container"))
    m.box((0, y1 - 0.06, (z0 + z1) / 2), (2.42, 0.08, z1 - z0), "cargo", sw("container"), r=0.02 if lod == 0 else 0)
    m.box((0, y0 + 0.02, (z0 + z1) / 2), (2.38, 0.06, z1 - z0), "trim", sw("chassis"))
    # the steel frame round the edges
    for side in (1, -1):
        for y in (y0 + 0.07, y1 - 0.055):
            m.box((side * 1.195, y, (T_FRONT + T_REAR) / 2), (0.11, 0.11, T_REAR - T_FRONT), "cargo", sw("container"), r=0.02 if lod == 0 else 0)
        for z in (T_FRONT + 0.06, T_REAR - 0.06):
            m.box((side * 1.19, (y0 + y1) / 2, z), (0.12, y1 - y0, 0.12), "cargo", sw("container"), r=0.02 if lod == 0 else 0)
    for y in (y0 + 0.07, y1 - 0.055):
        for z in (T_FRONT + 0.06, T_REAR - 0.06):
            m.box((0, y, z), (2.4, 0.11, 0.11), "cargo", sw("container"))
    # doors and their locking bars
    m.box((0, (lo + hi) / 2, T_REAR - 0.09), (2.36, hi - lo, 0.04), "cargo", sw("container"))
    for x in (-0.85, -0.35, 0.35, 0.85):
        m.tube([(x, y0 + 0.08, T_REAR - 0.045), (x, y1 - 0.08, T_REAR - 0.045)], 0.022, 6 if lod == 0 else 3, "trim", sw("steel"), caps=False)
        if lod == 0:
            m.box((x + 0.1, 2.2, T_REAR - 0.035), (0.24, 0.04, 0.03), "trim", sw("steel"))
    m.box((0, (lo + hi) / 2, T_REAR - 0.062), (0.025, hi - lo, 0.02), "trim", sw("black"))
    sign = (atlas.SIGNS[0], atlas.SIGNS[1] + 140, atlas.SIGNS[2], 80)
    for side in (1, -1):
        x = side * 1.235
        m.quad((x, 2.3, -6.0), (x, 2.3, -1.6), (x, 2.82, -1.6), (x, 2.82, -6.0), "trim",
               lambda p, cc, nn, side=side: region(sign, (-1.6 - p.z) / 4.4 if side > 0 else (p.z + 6.0) / 4.4, (2.82 - p.y) / 0.52), out=V(side, 0, 0))
    return m


def trailer_tank(lod):
    m = Mesh()
    sides = 24 if lod == 0 else (12 if lod == 1 else 8)
    cy, rx, ry = 2.4, 1.24, 1.03

    def ring(z, k):
        return [V(math.cos(2 * math.pi * i / sides) * rx * k, cy + math.sin(2 * math.pi * i / sides) * ry * k, z) for i in range(sides)]

    a, b = T_FRONT + 0.1, T_REAR - 0.2
    prof = [(a, 0.6), (a + 0.08, 0.86), (a + 0.3, 1.0), (b - 0.3, 1.0), (b - 0.08, 0.86), (b, 0.6)]
    if lod == 2:
        prof = [(a, 0.85), (a + 0.3, 1.0), (b - 0.3, 1.0), (b, 0.85)]
    m.rings([ring(z, k) for z, k in prof], "cargo", sw("tank"))
    if lod == 2:
        m.box((0, 1.2, -3.6), (1.2, 0.25, 12.0), "trim", sw("chassis"))
        return m
    trailer_gear(m, lod, 10)
    for z in (-8.9, -6.4, -3.9, -1.4, 1.1):
        m.rings([ring(z - 0.05, 1.005), ring(z - 0.03, 1.025), ring(z + 0.03, 1.025), ring(z + 0.05, 1.005)], "cargo", sw("steel"), caps=False)
        m.box((0, 1.4, z), (1.5, 0.2, 0.18), "trim", sw("chassis"))
    for z in (-7.6, -4.6, -1.0):
        m.tube([(0, cy + ry - 0.02, z), (0, cy + ry + 0.07, z)], 0.3, 12 if lod == 0 else 6, "cargo", sw("steel"))
    m.box((0, cy + ry + 0.015, -3.6), (0.55, 0.03, 10.5), "trim", sw("chassis"))
    for x in (0.55, 0.85):
        m.tube([(x, 1.0, T_REAR - 0.1), (x, 2.6, T_REAR - 0.08), (x, 3.35, T_REAR - 0.25), (x * 0.6, 3.46, T_REAR - 0.7)], 0.018, 5, "trim", sw("steel"), caps=False)
    for i in range(7):
        y = 1.2 + i * 0.3
        m.tube([(0.55, y, T_REAR - 0.09), (0.85, y, T_REAR - 0.09)], 0.013, 4, "trim", sw("steel"), caps=False)
    sign = (atlas.SIGNS[0], atlas.SIGNS[1] + 304, atlas.SIGNS[2], 80)
    for side in (1, -1):
        x = side * (rx + 0.012)
        m.quad((x, 2.22, -5.9), (x, 2.22, -3.0 - 1.4), (x, 2.58, -3.0 - 1.4), (x, 2.58, -5.9), "trim",
               lambda p, cc, nn, side=side: region(sign, (-4.4 - p.z) / 1.5 if side > 0 else (p.z + 5.9) / 1.5, (2.58 - p.y) / 0.36), out=V(side, 0, 0))
        # a red band along the tank
        m.quad((x, 1.98, T_FRONT + 0.45), (x, 1.98, T_REAR - 0.55), (x, 2.12, T_REAR - 0.55), (x, 2.12, T_FRONT + 0.45), "trim", sw("red"), out=V(side, 0, 0))
    z = T_REAR - 0.19
    m.quad((-0.5, 2.3, z), (0.5, 2.3, z), (0.5, 2.55, z), (-0.5, 2.55, z), "trim", lambda p, cc, nn: region(sign, 0.5 + p.x, (2.55 - p.y) / 0.25), out=V(0, 0, 1))
    return m


# ---------------------------------------------------------------- tuktuk

def tuktuk(lod):
    m = Mesh()
    n = 7 if lod == 0 else 4
    steel = sw("black")
    # the rear tub and the nose
    # open above a low floor, so that those on the bench have somewhere for their legs
    tub = Shell(-0.28, 1.36, [(-0.28, 0.54), (0.2, 0.52), (1.36, 0.54)], [(-0.28, 0.50), (0.2, 0.48), (1.36, 0.50)],
                0.30, [(-0.28, 0.63), (0.4, 0.675), (1.36, 0.65)], 0.55, arches=((0.975, 0.22, 0.29),), side_round=0.09, end_round=(0.05, 0.14), bow=(0, 0.07))
    nose = Shell(-1.2, -0.62, [(-1.2, 0.80), (-1.0, 0.98), (-0.62, 1.05)], [(-1.2, 0.72), (-1.0, 0.9), (-0.62, 0.97)],
                 [(-1.2, 0.56), (-0.62, 0.34)], [(-1.2, 0.2), (-0.95, 0.38), (-0.62, 0.52)], [(-1.2, 0.12), (-0.62, 0.42)],
                 side_round=0.08, end_round=(0.16, 0.0), bow=(0.14, 0.0))
    cols = (-1, -0.6, 0, 0.6, 1) if lod < 2 else (-1, 0, 1)
    keys = None if lod == 0 else [0, 3, 6, 9, 11, 13]

    def style(z, k, side):
        return ("trim", sw("under")) if side and k <= 1 else ("paint", paint)

    for sh in (tub, nose):
        sh.build(m, style, step=0.16 if lod == 0 else 0.6, arch_samples=10 if lod == 0 else (4 if lod == 1 else 0), keys=keys if lod < 2 else [0, 6, 11, 13], columns=cols)
    # canvas roof
    roof = []
    for z, y, w in ((-0.86, 1.66, 0.5), (-0.6, 1.74, 0.6), (0.2, 1.765, 0.66), (1.0, 1.745, 0.66), (1.33, 1.66, 0.62)):
        roof.append([V(-w, y - 0.07, z), V(-w, y, z), V(-w * 0.6, y + 0.035, z), V(w * 0.6, y + 0.035, z), V(w, y, z), V(w, y - 0.07, z)])
    m.rings(roof, "trim", sw("canvas"))
    # floor, front shield and posts
    m.box((0, 0.33, -0.45), (1.1, 0.06, 0.5), "trim", sw("chassis"))
    m.box((0, 1.015, -0.80), (1.02, 0.12, 0.07), "paint", paint, r=0.02 if lod == 0 else 0)
    for side in (1, -1):
        m.tube([(side * 0.50, 1.0, -0.80), (side * 0.50, 1.66, -0.70)], 0.022, n, "trim", steel)
        m.tube([(side * 0.60, 0.85, 0.22), (side * 0.60, 1.70, 0.18)], 0.02, n, "trim", steel)
        m.tube([(side * 0.60, 0.89, 1.18), (side * 0.60, 1.68, 1.22)], 0.022, n, "trim", steel)
    m.tube([(-0.5, 1.66, -0.70), (0.5, 1.66, -0.70)], 0.02, n, "trim", steel)
    # the sides and tail behind the way in, the box under the bench and the one under the driver
    if lod < 2:
        for side in (1, -1):
            m.box((side * 0.615, 0.66, 0.99), (0.05, 0.30, 0.72), "paint", paint, r=0.015 if lod == 0 else 0)
        m.box((0, 0.66, 1.34), (1.24, 0.30, 0.05), "paint", paint, r=0.015 if lod == 0 else 0)
        m.box((0, 0.60, 0.98), (1.12, 0.18, 0.62), "trim", sw("under"))
        m.box((0.02, 0.61, -0.10), (0.34, 0.20, 0.26), "paint", paint, r=0.03 if lod == 0 else 0)
    back = 1.3
    m.box((0, 1.27, back), (1.22, 0.78, 0.035), "trim", sw("canvas"), r=0.012 if lod == 0 else 0)
    m.quad((-0.34, 1.22, back + 0.019), (0.34, 1.22, back + 0.019), (0.34, 1.50, back + 0.019), (-0.34, 1.50, back + 0.019), "trim", sw("window"), out=V(0, 0, 1))
    mat, tex = ("glass", sw("glass")) if lod == 0 else ("trim", sw("window"))
    if lod < 2:
        m.quad((-0.47, 1.08, -0.79), (0.47, 1.08, -0.79), (0.47, 1.62, -0.708), (-0.47, 1.62, -0.708), mat, tex, out=V(0, 0, -1))
    # front mudguard and fork
    mudguard(m, 0.0, 0.2, -0.975, 0.22, 0.26, min(lod, 1), "paint", paint)
    if lod == 2:
        return m
    for side in (1, -1):
        m.tube([(side * 0.085, 0.22, -0.975), (side * 0.085, 0.55, -0.93), (side * 0.06, 0.8, -0.86)], 0.022, n, "trim", sw("steel"))
        turn = "light_turn_L" if side < 0 else "light_turn_R"
        parts.lens(m, (side * 0.27, 0.86, nose.end_z(True, 0.0, 0.86) + 0.07), -1, 0.09, 0.08, turn, atlas.AMBER, bezel=False, n=8 if lod == 0 else 4)
        parts.lens(m, (side * 0.52, 0.66, 1.37), 1, 0.1, 0.17, "light_brake", atlas.BRAKE, bezel=lod == 0, n=8 if lod == 0 else 4)
        parts.lens(m, (side * 0.52, 0.51, 1.36), 1, 0.1, 0.07, turn, atlas.AMBER, bezel=False, n=8 if lod == 0 else 4)
        mudguard(m, side * 0.585, 0.17, 0.975, 0.22, 0.28, lod, "trim", sw("black"))
        parts.mirror(m, (side * 0.49, 1.08, -0.79), side, 0.1, (0.1, 0.12), detail=1 - lod)
    parts.lens(m, (0, 0.82, nose.end_z(True, 0.0, 0.82)), -1, 0.19, 0.16, "light_front", atlas.HEAD, bezel=lod == 0, n=12 if lod == 0 else 6)
    bumper(m, tub, False, 0.40, 0.11, 0.05, sw("chassis"), wrap=0.14, points=7 if lod == 0 else 5)
    parts.plate(m, (0, 0.66, 1.452), 1, 11, True, 0.42, 0.11)
    parts.plate(m, (0, 0.62, nose.end_z(True, 0.0, 0.62) - 0.02), -1, 11, False, 0.3, 0.085)
    if lod == 0:
        # handlebars, the driver on a single saddle and two passengers on the bench
        hand = 1.02
        m.tube([(-0.26, hand, -0.55), (-0.12, hand - 0.02, -0.62), (0.12, hand - 0.02, -0.62), (0.26, hand, -0.55)], 0.016, 5, "trim", steel)
        m.tube([(0, hand - 0.02, -0.62), (0, 0.8, -0.85)], 0.028, 6, "trim", steel)
        parts.person(m, (0.02, 0.72, -0.14), 29, hands=((-0.24, hand + 0.01, -0.55), (0.24, hand + 0.01, -0.55)), lean=0.08)
        parts.seat(m, (0.02, 0.72, -0.14), 0.34, 0.4)
        for x, seed in ((0.3, 44), (-0.3, 58)):
            parts.person(m, (x, 0.82, 0.86), seed)
        m.box((0, 0.75, 0.82), (1.14, 0.14, 0.46), "trim", sw("seat"), r=0.05)
        m.box((0, 1.05, 1.14), (1.14, 0.46, 0.1), "trim", sw("seat"), r=0.04)
        for side in (1, -1):
            m.tube([(side * 0.61, 0.98, 0.22), (side * 0.64, 0.97, 0.7), (side * 0.61, 0.99, 1.18)], 0.015, 5, "trim", sw("chrome"), caps=False)
            tub.line_up(m, 0.22, 2.0, 6.5, 0.012, "trim", sw("black"), sides=(side,), out=0.004)
            tub.line_along(m, 4.5, -0.2, 1.2, 0.05, "trim", sw("black"), sides=(side,), out=0.006)
        exhaust(m, (0.35, 0.33, 1.42), lod)
    return m


def cab_meta(c, mass, length, width, height, wheelbase, track, axles, wheels, **extra):
    return dict(length=length, width=width, height=height, wheelbase=wheelbase, track=track, wheel_radius=c["radius"], mass=mass,
                axles=axles, wheels=wheels, headlights=[[-c["head"][0], c["head"][1], c["z0"]], [c["head"][0], c["head"][1], c["z0"]]], **extra)


def pair(name, z, track, r, width, rim, dual):
    x = track / 2 - (width * 0.55 if dual else 0.0)
    return [dict(name="Wheel_%sL" % name, x=-x, z=z, r=r, width=width, rim=rim, dual=dual),
            dict(name="Wheel_%sR" % name, x=x, z=z, r=r, width=width, rim=rim, dual=dual)]


def singles(name, z, track, r, width, rim):
    wheels = pair(name, z, track, r, width, rim, False)
    return wheels


def trailer_meta(mass, height):
    wheels = []
    for name, z in zip(("R", "R2", "R3"), T_AXLES):
        wheels += pair(name, z, 1.92, 0.52, 0.27, 0.32, False)
    return dict(main="cargo", length=T_REAR - T_FRONT, width=2.50, height=height, wheelbase=T_AXLES[1] - T_PIN, track=1.92, wheel_radius=0.52, mass=mass,
                axles=list(T_AXLES), wheels=wheels, headlights=[], exhaust=[], empties={"Hitch": (0.0, 1.25, T_PIN)})


VEHICLES = {
    "lorry": (lorry, cab_meta(LORRY, 9500, 6.4, 2.20, 2.80, 3.5, 1.82, [-1.75, 1.75],
                              pair("F", -1.75, 1.86, 0.48, 0.26, 0.29, False) + pair("R", 1.75, 1.90, 0.48, 0.25, 0.29, True),
                              exhaust=[-1.0, 0.62, 0.6])),
    "truck": (truck, cab_meta(TRUCK, 8200, 6.0, 2.50, 3.40, 3.4, 2.04, [-1.7, 1.05, 2.35],
                              pair("F", -1.7, 2.08, 0.52, 0.30, 0.32, False) + pair("R", 1.05, 2.14, 0.52, 0.27, 0.32, True)
                              + pair("R2", 2.35, 2.14, 0.52, 0.27, 0.32, True),
                              exhaust=[-0.98, 3.2, -0.56], empties={"Fifth": (0.0, 1.25, 1.6)})),
    "trailer_box": (trailer_box, trailer_meta(18000, 3.90)),
    "trailer_tank": (trailer_tank, trailer_meta(21000, 3.50)),
    "tuktuk": (tuktuk, dict(length=2.75, width=1.35, height=1.80, wheelbase=1.95, track=1.17, wheel_radius=0.22, mass=420,
                            axles=[-0.975, 0.975],
                            wheels=[dict(name="Wheel_F", x=0.0, z=-0.975, r=0.22, width=0.11, rim=0.13)]
                            + pair("R", 0.975, 1.17, 0.22, 0.12, 0.13, False),
                            headlights=[[0.0, 0.82, -1.28]], exhaust=[0.35, 0.33, 1.42])),
}
