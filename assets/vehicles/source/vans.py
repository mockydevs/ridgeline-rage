"""The 14-seat matatu, the 33-seat matatu bus and the long-distance coach."""
import atlas
import parts
from cars import LOD, band, lamp_z, arch_lips, bumper, glass, occupants, window_seals, windscreen_wipers, exhaust, styler
from kit import Mesh, V, end_art, paint, region, side_art, spot, sw, table
from shell import Shell


def art_style(lod, c, side_box, end_box):
    base = styler(lod, c["windows"], c["screen"], c["rear_screen"])
    sides = side_art(side_box, c["z0"], c["z1"], c["art_top"])
    ends = end_art(end_box, c["end_width"], c["art_top"])
    roof = spot(atlas.ART_WHITE)

    def style(z, k, side):
        mat, tex = base(z, k, side)
        if tex is not paint:
            return mat, tex
        if side == 0:
            return "art", ends
        return "art", (roof if k >= 10 else sides)
    return style


def sticker(m, index, half, y0, y1, z):
    box = (atlas.STICKERS[0] + index * 400, atlas.STICKERS[1], 400, 64)
    m.quad((-half, y0, z), (half, y0, z), (half, y1, z), (-half, y1, z), "trim",
           lambda p, cc, n: region(box, 0.5 + p.x / (2 * half), (y1 - p.y) / (y1 - y0)), out=V(0, 0, 1))


def big_lamps(m, sh, lod, c):
    hx, hy, hw, hh = c["head"]
    rx, ry, rw, rh = c["tail"]
    n = 12 if lod == 0 else 6
    for side, turn in ((-1, "light_turn_L"), (1, "light_turn_R")):
        parts.lens(m, (side * hx, hy, lamp_z(sh, True, hx, hw, hy)), -1, hw, hh, "light_front", atlas.HEAD, depth=0.022, bezel=lod == 0, n=n)
        tx = hx + hw * 0.5 + 0.06
        parts.lens(m, (side * tx, hy, sh.end_z(True, tx, hy)), -1, 0.085, hh * 0.9, turn, atlas.AMBER, depth=0.02, bezel=False, n=8 if lod == 0 else 4)
        parts.lens(m, (side * rx, ry, sh.end_z(False, rx, ry)), 1, rw, rh, "light_brake", atlas.BRAKE, depth=0.025, bezel=lod == 0, n=10 if lod == 0 else 4)
        parts.lens(m, (side * rx, ry - rh * 0.5 - 0.05, sh.end_z(False, rx, ry - rh * 0.7)), 1, rw, 0.085, turn, atlas.AMBER,
                   depth=0.02, bezel=False, n=8 if lod == 0 else 4)


def van_like(c, lod, style_of):
    m = Mesh()
    r, (a0, a1) = c["radius"], c["axles"]
    sh = Shell(c["z0"], c["z1"], c["top"], c["belt"], c["sill"], c["width"], c["roof_width"],
               arches=((a0, r, r + 0.07), (a1, r, r + 0.07)), **c["shell"])
    o = LOD[lod]
    breaks = [z for w in band(c["windows"], lod) for z in w] + [z for k in ("screen", "rear_screen") if c[k] for z in c[k]]
    step = o["step"] * (1.6 if lod == 0 else 2.0)
    sh.build(m, style_of(lod), breaks=breaks, step=step, arch_samples=o["arch"], keys=o["keys"], columns=o["columns"])
    if lod == 2:
        return m, sh
    big_lamps(m, sh, lod, c)
    arch_lips(m, sh, lod, 0.03)
    gy, gw, gh = c["grille"]
    gz = sh.end_z(True, 0.0, gy)
    m.box((0, gy, gz + 0.005), (gw, gh, 0.03), "trim", sw("black"), r=0.012 if lod == 0 else 0)
    if lod == 0:
        for t in (-0.25, 0.05, 0.3):
            m.box((0, gy + gh * t, gz - 0.014), (gw * 0.9, 0.016, 0.012), "trim", sw("chrome"))
    for front in (True, False):
        y, h = c["bumper"][0 if front else 1]
        bumper(m, sh, front, y, h, 0.08, sw(c.get("bumper_tex", "trim")), points=11 if lod == 0 else 5)
    y = c["bumper"][0][0]
    parts.plate(m, (0, y, sh.end_z(True, 0.0, y) - 0.098), -1, c["index"], False)
    y = c["rear_plate"]
    parts.plate(m, (0, y, sh.end_z(False, 0.0, y) + (0.098 if y == c["bumper"][1][0] else 0.022)), 1, c["index"], True)
    mz, my, reach, size = c["mirror"]
    for side in (1, -1):
        parts.mirror(m, (side * (sh.x_at(mz, my) - 0.02), my, mz), side, reach, size, detail=1 - lod)
    if lod == 0:
        window_seals(m, sh, c["windows"], c["screen"], c["rear_screen"])
        for z, k0, k1 in c["gaps"]:
            sh.line_up(m, z, k0, k1, 0.012, "trim", sw("black"), out=0.003)
        sh.inner(m, c["screen"][1] - 0.1, c["cabin_end"], step=0.6, plain="shirt_b" if c.get("bus") else None)
        dz = c["screen"][1] - 0.1
        m.box((0, table(sh.belt, dz) - 0.1, dz), (table(sh.width, dz) * 1.85, 0.18, 0.3), "trim", sw("interior"), r=0.06)
        if c.get("bus"):
            occupants(m, c["people"][:1])
            riders = [(x, y, z) for x, y, z, _, _ in c["people"][1:]]
            for (x, y, z), spec in zip(riders, c["people"][1:]):
                parts.person(m, (x, y, z), spec[4])
            for x, y, z in riders + list(c["seats"]):
                parts.bus_seat(m, (x, y, z), 0.42)
            parts.deck(m, min(p[2] for p in riders) - 0.5, c["cabin_end"] - 0.05, min(p[1] for p in riders) - 0.46, c["width"][-1][1] - 0.12)
        else:
            occupants(m, c["people"])
            for x, y, z in c["seats"]:
                m.box((x, y + 0.27, z + 0.17), (0.4, 0.62, 0.1), "trim", sw("seat"), r=0.04)
        windscreen_wipers(m, sh, c["screen"])
        exhaust(m, c["exhaust"], lod)
        # the post down the middle of the screen
        if c.get("split_screen"):
            sh.line_along(m, 12.97, c["screen"][0], c["screen"][1], 0.03, "trim", sw("black"), sides=(1,), out=0.008, step=0.1)
    return m, sh


# ---------------------------------------------------------------- 14-seat matatu

MATATU = dict(
    index=4, z0=-2.21, z1=2.61, axles=(-1.3, 1.3), radius=0.34, art_top=2.2, end_width=1.8,
    top=[(-2.21, 1.03), (-2.08, 1.15), (-1.96, 1.22), (-1.48, 1.86), (-1.25, 1.945), (-0.8, 1.975), (2.3, 1.965), (2.52, 1.90), (2.61, 1.78)],
    belt=[(-2.21, 0.96), (-1.95, 1.17), (-1.6, 1.22), (2.61, 1.23)],
    sill=[(-2.21, 0.42), (-1.9, 0.34), (2.3, 0.34), (2.61, 0.46)],
    width=[(-2.21, 0.82), (-1.8, 0.87), (-1.0, 0.875), (2.61, 0.855)],
    roof_width=[(-2.21, 0.76), (-1.5, 0.78), (-1.0, 0.79), (2.61, 0.77)],
    windows=[(-1.66, -0.68), (-0.56, 0.42), (0.54, 1.46), (1.58, 2.36)], screen=(-1.94, -1.46), rear_screen=None,
    gaps=[(-1.78, 2.4, 6.9), (-0.62, 2.4, 6.9), (0.48, 2.4, 6.9)], cabin_end=2.48,
    head=(0.57, 0.80, 0.27, 0.17), tail=(0.73, 0.98, 0.13, 0.26), grille=(0.82, 0.6, 0.2),
    bumper=((0.52, 0.22), (0.50, 0.22)), rear_plate=0.66, mirror=(-1.82, 1.27, 0.13, (0.16, 0.24)), exhaust=(-0.55, 0.36, 2.66),
    people=[(0.43, 0.95, -1.12, "driver", 11), (-0.45, 0.95, -1.12, "p", 25), (-0.45, 1.0, -0.1, "p", 2), (0.45, 1.0, -0.1, "p", 33),
            (0.45, 1.0, 0.9, "p", 14), (-0.45, 1.0, 1.85, "p", 41)],
    seats=[(0.0, 1.0, -0.1), (0.0, 1.0, 0.9), (-0.45, 1.0, 0.9), (0.45, 1.0, 1.85), (0.0, 1.0, 1.85)],
    shell=dict(end_round=(0.14, 0.13), bow=(0.11, 0.035), top_round=0.16, crown=0.03),
)


def matatu(lod):
    c = MATATU
    m, sh = van_like(c, lod, lambda l: art_style(l, c, atlas.ART_VAN, atlas.ART_VAN_END))
    if lod == 2:
        m.box((0, 2.05, 0.6), (1.3, 0.1, 2.6), "art", sw("black"))
        return m
    parts.rack(m, 0.68, 2.085, -0.75, 2.15, 0.09, 5 if lod == 0 else 2, sides=6 if lod == 0 else 3)
    # the rear window, high in the tailgate
    z = sh.end_z(False, 0.0, 1.55) + 0.006
    m.box((0, 1.56, z - 0.01), (1.36, 0.46, 0.024), "trim", sw("black"), r=0.01 if lod == 0 else 0)
    m.quad((-0.64, 1.37, z + 0.008), (0.64, 1.37, z + 0.008), (0.64, 1.75, z + 0.008), (-0.64, 1.75, z + 0.008), "trim", sw("window"), out=V(0, 0, 1))
    sticker(m, 0, 0.5, 1.6, 1.76, z + 0.012)
    if lod == 0:
        # luggage on the roof
        parts.sack(m, (0.2, 2.02, 1.3), (0.55, 0.13, 0.8), 5, neck=False)
        m.box((-0.3, 2.035, 0.55), (0.5, 0.1, 0.65), "trim", sw("shirt_a"), r=0.04)
        # the sliding door's rail and handle, on the kerb side
        sh.line_along(m, 5.0, 0.5, 2.0, 0.03, "trim", sw("black"), sides=(-1,), out=0.012)
        for side, hz in ((-1, -0.52), (-1, -1.7), (1, -0.74)):
            m.box(sh.point(hz, 5.6, side, 0.015), (0.03, 0.04, 0.15), "trim", sw("chrome"), r=0.012)
        for side in (1, -1):
            m.box((side * 0.66, 0.29, 1.3 + 0.44), (0.3, 0.32, 0.02), "trim", sw("black"))
    return m


# ---------------------------------------------------------------- 33-seat matatu bus

BUS_Z = [(-1.75 + 0.02, -0.72), (-0.6, 0.42), (0.54, 1.56), (1.68, 2.7), (2.82, 3.76)]

MINIBUS = dict(
    bus=True, index=5, z0=-3.53, z1=4.01, axles=(-2.1, 2.1), radius=0.45, art_top=3.1, end_width=2.2,
    top=[(-3.53, 1.66), (-3.45, 1.80), (-3.2, 2.66), (-3.0, 2.80), (-2.6, 2.86), (3.7, 2.85), (3.92, 2.78), (4.01, 2.62)],
    belt=[(-3.53, 1.50), (-3.3, 1.63), (4.01, 1.66)],
    sill=[(-3.53, 0.62), (-3.2, 0.52), (3.4, 0.52), (4.01, 0.72)],
    width=[(-3.53, 1.04), (-3.0, 1.095), (-2.4, 1.10), (4.01, 1.07)],
    roof_width=[(-3.53, 0.99), (-3.0, 1.02), (4.01, 0.99)],
    windows=[(-3.14, -1.86)] + BUS_Z, screen=(-3.47, -3.17), rear_screen=None,
    gaps=[(-3.3, 1.5, 6.9), (-2.72, 1.5, 6.9), (-1.8, 2.6, 6.9)], cabin_end=3.85,
    head=(0.74, 0.96, 0.32, 0.2), tail=(0.92, 1.22, 0.14, 0.3), grille=(1.04, 0.9, 0.26),
    bumper=((0.70, 0.26), (0.72, 0.24)), bumper_tex="chrome", rear_plate=1.0, mirror=(-3.36, 2.05, 0.2, (0.18, 0.34)), exhaust=(-0.7, 0.5, 4.08),
    people=[(0.55, 1.42, -2.7, "driver", 51), (-0.62, 1.5, -1.2, "p", 62), (0.62, 1.5, -0.1, "p", 73), (-0.62, 1.5, 0.95, "p", 84),
            (0.62, 1.5, 2.1, "p", 95), (-0.62, 1.5, 3.2, "p", 16), (0.3, 1.5, 3.2, "p", 27)],
    seats=[(x, 1.5, z) for z in (-1.2, -0.1, 0.95, 2.1) for x in (-0.3, 0.3)] + [(0.62, 1.5, -1.2), (-0.62, 1.5, -0.1), (0.62, 1.5, 0.95), (-0.62, 1.5, 2.1)],
    shell=dict(end_round=(0.14, 0.16), bow=(0.14, 0.05), top_round=0.22, crown=0.04, side_round=0.12),
    split_screen=True,
)


def minibus(lod):
    c = MINIBUS
    m, sh = van_like(c, lod, lambda l: art_style(l, c, atlas.ART_BUS, atlas.ART_BUS_END))
    if lod == 2:
        m.box((0, 2.94, 0.9), (1.7, 0.12, 4.4), "art", sw("black"))
        return m
    parts.rack(m, 0.86, 2.978, -1.3, 3.2, 0.11, 7 if lod == 0 else 3, radius=0.022, sides=6 if lod == 0 else 3)
    z = sh.end_z(False, 0.0, 2.25) + 0.006
    m.box((0, 2.24, z - 0.012), (1.76, 0.56, 0.03), "trim", sw("black"), r=0.012 if lod == 0 else 0)
    m.quad((-0.83, 2.01, z + 0.009), (0.83, 2.01, z + 0.009), (0.83, 2.47, z + 0.009), (-0.83, 2.47, z + 0.009), "trim", sw("window"), out=V(0, 0, 1))
    sticker(m, 1, 0.62, 2.24, 2.44, z + 0.014)
    if lod == 0:
        for i, (x, zz) in enumerate(((0.3, -0.6), (-0.35, 0.35), (0.25, 2.3), (-0.2, 2.9))):
            parts.sack(m, (x, 2.9, zz), (0.65, 0.18, 0.8), 60 + i, swatch="hessian" if i % 2 else "sisal", neck=False)
        for side in (1, -1):
            m.box((side * 0.88, 0.42, 2.1 + 0.6), (0.42, 0.44, 0.025), "trim", sw("black"))
            # a row of marker lamps along the roof edge
            for x in (0.2, 0.55, 0.85):
                zz = sh.skin_z(True, 2.74)
                m.box((side * x, 2.74, zz - 0.01), (0.09, 0.045, 0.03), "trim", sw("yellow"), r=0.012)
        # ladder at the back
        for x in (0.62, 0.92):
            m.tube([(x, 0.95, 4.08), (x, 1.9, 4.09), (x, 2.7, 4.07), (x, 2.98, 3.6)], 0.018, 5, "trim", sw("chrome"), caps=False)
        for i in range(6):
            y = 1.1 + i * 0.3
            m.tube([(0.62, y, 4.09), (0.92, y, 4.09)], 0.013, 4, "trim", sw("chrome"), caps=False)
    return m


# ---------------------------------------------------------------- coach

COACH = dict(
    bus=True, index=6, z0=-4.97, z1=5.97, axles=(-2.8, 2.8), radius=0.52,
    top=[(-4.97, 1.75), (-4.9, 1.92), (-4.62, 2.95), (-4.4, 3.18), (-3.9, 3.26), (5.6, 3.26), (5.87, 3.18), (5.97, 3.0)],
    belt=[(-4.97, 1.55), (-4.7, 1.78), (-3.0, 1.90), (5.97, 1.90)],
    sill=[(-4.97, 0.56), (-4.6, 0.44), (5.4, 0.44), (5.97, 0.70)],
    width=[(-4.97, 1.17), (-4.3, 1.245), (-3.6, 1.25), (5.97, 1.22)],
    roof_width=[(-4.97, 1.10), (-4.2, 1.15), (5.97, 1.12)],
    windows=[(-4.56, -3.62), (-3.5, -2.28), (-2.16, -0.94), (-0.82, 0.4), (0.52, 1.74), (1.86, 3.08), (3.2, 4.42), (4.54, 5.6)],
    screen=(-4.93, -4.58), rear_screen=None,
    gaps=[(-4.66, 1.3, 6.9), (-3.7, 1.3, 6.9), (-1.6, 2.3, 5.0), (-0.1, 2.3, 5.0), (1.4, 2.3, 5.0), (4.0, 2.3, 5.0)], cabin_end=5.8,
    head=(0.82, 0.95, 0.38, 0.2), tail=(1.05, 1.35, 0.14, 0.42), grille=(1.12, 1.0, 0.24),
    bumper=((0.66, 0.30), (0.72, 0.30)), rear_plate=1.05, mirror=(-4.75, 2.45, 0.24, (0.18, 0.42)), exhaust=(-0.8, 0.5, 6.05),
    people=[(0.62, 1.6, -4.05, "driver", 71), (-0.75, 1.72, -2.9, "p", 12), (0.75, 1.72, -1.5, "p", 43), (-0.75, 1.72, -0.2, "p", 54),
            (0.75, 1.72, 1.15, "p", 65), (-0.75, 1.72, 2.5, "p", 76), (0.75, 1.72, 3.8, "p", 87), (-0.75, 1.72, 5.0, "p", 98)],
    seats=[(x, 1.72, z) for z in (-2.9, -1.5, -0.2, 1.15, 2.5, 3.8) for x in (-0.32, 0.32)],
    shell=dict(end_round=(0.2, 0.2), bow=(0.2, 0.07), top_round=0.3, crown=0.05, side_round=0.16),
    split_screen=True,
)


def coach(lod):
    c = COACH
    m, sh = van_like(c, lod, lambda l: styler(l, c["windows"], c["screen"], None))
    if lod == 2:
        m.box((0, 3.34, 1.0), (1.6, 0.12, 2.6), "paint", sw("white"))
        return m
    # our own swooping stripe, painted along both sides
    box = (atlas.SIGNS[0], atlas.SIGNS[1], atlas.SIGNS[2], 216)
    y0, y1 = 1.12, 1.80
    zs = [-4.3 + 9.9 * i / (16 if lod == 0 else 4) for i in range((16 if lod == 0 else 4) + 1)]
    for side in (1, -1):
        for z0, z1 in zip(zs, zs[1:]):
            def tex(p, cc, n, side=side):
                u = (zs[-1] - p.z) / (zs[-1] - zs[0]) if side > 0 else (p.z - zs[0]) / (zs[-1] - zs[0])
                return (box[0] + 2 + u * (box[2] - 4), box[1] + (y1 - p.y) / (y1 - y0) * (box[3] - 2) + 1)
            pts = [V(side * (sh.x_at(z, y) + 0.008), y, z) for z, y in ((z0, y0), (z1, y0), (z1, y1), (z0, y1))]
            # leave the wheel arches open
            for p in pts:
                p.y = max(p.y, sh.arch(p.z) + 0.05)
            m.quad(*pts, "trim", tex, out=V(side, 0, 0))
    z = sh.end_z(False, 0.0, 2.55) + 0.006
    m.box((0, 2.52, z - 0.012), (1.9, 0.62, 0.03), "trim", sw("black"), r=0.012 if lod == 0 else 0)
    m.quad((-0.9, 2.26, z + 0.009), (0.9, 2.26, z + 0.009), (0.9, 2.78, z + 0.009), (-0.9, 2.78, z + 0.009), "trim", sw("window"), out=V(0, 0, 1))
    m.box((0, 3.335, 1.0), (1.7, 0.13, 2.6), "paint", paint, r=0.06, seg=2 if lod == 0 else 1)
    if lod == 0:
        for zz in (-2.6, 3.9):
            m.box((0, 3.33, zz), (0.8, 0.07, 0.9), "trim", sw("trim"), r=0.03)
        for x in (-0.5, 0.0, 0.5):
            for zz, face in ((sh.skin_z(True, 3.05) - 0.05, -1), (sh.skin_z(False, 3.04), 1)):
                m.box((x, 3.04, zz + 0.012 * face), (0.1, 0.05, 0.03), "trim", sw("yellow"), r=0.012)
    return m


def meta(c, main, mass, length, width, height, track, tyre, rim, dual):
    r = c["radius"]
    a0, a1 = c["axles"]
    wheels = [dict(name="Wheel_FL", x=-track / 2, z=a0, r=r, width=tyre, rim=rim),
              dict(name="Wheel_FR", x=track / 2, z=a0, r=r, width=tyre, rim=rim)]
    for name, x in (("Wheel_RL", -1), ("Wheel_RR", 1)):
        wheels.append(dict(name=name, x=x * (track / 2 - (tyre * 0.55 if dual else 0)), z=a1, r=r, width=tyre, rim=rim, dual=dual))
    return dict(main=main, length=length, width=width, height=height, wheelbase=a1 - a0, track=track, wheel_radius=r, mass=mass,
                axles=[a0, a1], wheels=wheels,
                headlights=[[-c["head"][0], c["head"][1], c["z0"]], [c["head"][0], c["head"][1], c["z0"]]],
                exhaust=list(c["exhaust"]))


VEHICLES = {
    "matatu": (matatu, meta(MATATU, "art", 2100, 4.9, 1.75, 2.10, 1.50, 0.21, 0.21, False)),
    "minibus": (minibus, meta(MINIBUS, "art", 5200, 7.6, 2.20, 3.00, 1.88, 0.25, 0.28, True)),
    "coach": (coach, meta(COACH, "paint", 13500, 11.0, 2.50, 3.40, 2.10, 0.30, 0.32, True)),
}
