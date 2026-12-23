"""Saloon, hatchback, estate and pickup."""
import math

import atlas
import parts
from kit import Mesh, V, paint, spot, sw, table
from shell import Shell

LOD = {0: dict(step=0.14, arch=14, keys=None, columns=(-1, -0.86, -0.6, -0.3, 0, 0.3, 0.6, 0.86, 1)),
       1: dict(step=0.55, arch=5, keys=[0, 2, 3, 5, 6, 7, 9, 11, 13], columns=(-1, -0.6, 0, 0.6, 1)),
       2: dict(step=9.0, arch=0, keys=[0, 4, 7, 9, 11, 13], columns=(-1, 0, 1))}


def band(windows, lod):
    """Far off, one long window with no pillars saves most of the cross-sections."""
    return [(windows[0][0], windows[-1][1])] if lod == 2 else list(windows)


def glass(lod):
    return ("glass", sw("glass")) if lod == 0 else ("trim", sw("window"))


def styler(lod, windows, screen, rear_screen, lower="trim", cladding=2, body="paint", body_tex=paint, pillar="black"):
    """What each face of a cab is made of."""
    windows = band(windows, lod)
    def style(z, k, side):
        if side == 0:
            return (lower, sw("trim")) if k <= 2 else (body, body_tex)
        if k <= 1:
            return "trim", sw("under")
        if k <= cladding:
            return lower, sw("trim")
        if k in (7, 8):
            for a, b in windows:
                if a < z < b:
                    return glass(lod)
            if windows and windows[0][0] < z < windows[-1][1]:
                return "trim", sw(pillar)
        if k in (11, 12) or k == 10:
            for r in (screen, rear_screen):
                if r and r[0] < z < r[1] and k in (11, 12):
                    return glass(lod)
        return body, body_tex
    return style


def lamp_z(sh, front, x, w, y):
    """Sunk far enough that a flat lamp does not stand off a curved face."""
    a, b = sh.end_z(front, x - w * 0.4, y), sh.end_z(front, x + w * 0.4, y)
    return (a + b) * 0.5 + (0.004 if front else -0.004)


def bumper(m, sh, front, y, height, depth, tex, mat="trim", wrap=0.22, points=11, z_extra=0.0):
    """A rounded bar across one end that wraps round the corners."""
    z_end = sh.z0 if front else sh.z1
    s = -1 if front else 1
    half = sh.x_at(z_end - s * 0.12, y)
    path = []
    z_in = z_end - s * wrap
    path.append((-sh.x_at(z_in, y), z_in))
    for i in range(points):
        f = -1 + 2 * i / (points - 1)
        x = f * (sh.x_at(z_end - s * 0.06, y) if abs(f) == 1 else half)
        z = sh.end_z(front, x * 0.97, y) + s * z_extra
        if abs(f) == 1:
            z = z_end - s * 0.07
        path.append((x, z))
    path.append((sh.x_at(z_in, y), z_in))
    profile = [(-0.4, -0.5), (0.55, -0.5), (1.0, -0.2), (1.0, 0.25), (0.6, 0.5), (-0.4, 0.5)]
    if points < 7:
        profile = [(-0.4, -0.5), (1.0, -0.3), (1.0, 0.35), (-0.4, 0.5)]
    rings = []
    for i, (x, z) in enumerate(path):
        a, b = path[max(i - 1, 0)], path[min(i + 1, len(path) - 1)]
        dx, dz = b[0] - a[0], b[1] - a[1]
        length = math.hypot(dx, dz) or 1.0
        nx, nz = -dz / length, dx / length
        if nx * x + nz * (z - (z_end - s * 1.2)) < 0:
            nx, nz = -nx, -nz
        rings.append([V(x + nx * depth * d, y + height * h, z + nz * depth * d) for d, h in profile])
    m.rings(rings, mat, tex)


def arch_lips(m, sh, lod, radius=0.02, tex=None, mat="trim"):
    for az, ay, r in sh.arches:
        for side in (1, -1):
            pts = []
            n = 14 if lod == 0 else 6
            for i in range(n + 1):
                a = math.pi * (0.04 + 0.92 * i / n)
                z, y = az - r * math.cos(a), ay + r * math.sin(a)
                pts.append((side * (sh.x_at(z, y + 0.02) + 0.002), y, z))
            m.tube(pts, radius, 5 if lod == 0 else 3, mat, tex or sw("trim"))


def window_seals(m, sh, windows, screen, rear_screen):
    for a, b in windows:
        sh.line_along(m, 7.02, a, b, 0.028, "trim", sw("black"), step=0.12)
        sh.line_along(m, 8.97, a, b, 0.025, "trim", sw("black"), step=0.12)
        sh.line_up(m, a, 7, 9, 0.025, "trim", sw("black"))
        sh.line_up(m, b, 7, 9, 0.025, "trim", sw("black"))
    for r in (screen, rear_screen):
        if r:
            sh.line_along(m, 11.02, r[0], r[1], 0.035, "trim", sw("black"), step=0.1, out=0.005)
            for z in r:
                sh.line_up(m, z, 11, 13, 0.03, "trim", sw("black"), out=0.005)


def doors(m, sh, edges, handles):
    for z in edges:
        sh.line_up(m, z, 2.6, 6.9, 0.009, "trim", sw("black"), out=0.003)
    sh.line_along(m, 2.9, edges[0], edges[-1], 0.008, "trim", sw("black"), out=0.003)
    for z in handles:
        for side in (1, -1):
            p = sh.point(z, 5.3, side, 0.012)
            m.box(p, (0.028, 0.035, 0.14), "trim", sw("black"), r=0.012)


def occupants(m, specs):
    for i, (x, y, z, kind, seed) in enumerate(specs):
        if kind == "driver":
            parts.driver(m, (x, y, z), seed)
        else:
            parts.person(m, (x, y, z), seed)
            parts.seat(m, (x, y, z))


def car_details(m, sh, lod, c):
    """Lamps, grille, bumpers, plates, mirrors, wipers and exhaust from the car's own numbers."""
    hx, hy, hw, hh = c["head"]
    for side, turn in ((-1, "light_turn_L"), (1, "light_turn_R")):
        parts.lens(m, (side * hx, hy, lamp_z(sh, True, hx, hw, hy)), -1, hw, hh, "light_front", atlas.HEAD, depth=0.022, bezel=lod == 0, n=12 if lod == 0 else 6)
        tx = hx + hw * 0.5 + 0.055
        tz = sh.end_z(True, tx, hy)
        parts.lens(m, (side * tx, hy - 0.01, tz), -1, 0.085, hh * 0.9, turn, atlas.AMBER, depth=0.02, bezel=False, n=8 if lod == 0 else 4)
        rx, ry, rw, rh = c["tail"]
        rz = sh.end_z(False, rx, ry)
        parts.lens(m, (side * rx, ry, rz), 1, rw, rh, "light_brake", atlas.BRAKE, depth=0.025, bezel=lod == 0, n=10 if lod == 0 else 4)
        parts.lens(m, (side * rx, ry - rh * 0.5 - 0.035, sh.end_z(False, rx, ry - rh * 0.6)), 1, rw, 0.06, turn, atlas.AMBER,
                   depth=0.02, bezel=False, n=8 if lod == 0 else 4)
    gy, gw, gh = c["grille"]
    gz = sh.end_z(True, 0.0, gy)
    m.box((0, gy, gz + 0.005), (gw, gh, 0.03), "trim", sw("black"), r=0.012 if lod == 0 else 0)
    if lod == 0:
        for t in (-0.22, 0.22):
            m.box((0, gy + gh * t, gz - 0.014), (gw * 0.9, 0.012, 0.012), "trim", sw("chrome"))
    for front in (True, False):
        y, h = c["bumper"][0 if front else 1]
        bumper(m, sh, front, y, h, 0.07, sw(c.get("bumper_tex", "trim")), points=11 if lod == 0 else 5)
    fy = c["bumper"][0][0]
    parts.plate(m, (0, fy, sh.end_z(True, 0.0, fy) - 0.088), -1, c["index"], False)
    py = c["rear_plate"]
    parts.plate(m, (0, py, sh.end_z(False, 0.0, py) + (0.088 if py == c["bumper"][1][0] else 0.022)), 1, c["index"], True)
    mz, my = c["mirror"]
    for side in (1, -1):
        parts.mirror(m, (side * (sh.x_at(mz, my) - 0.01), my, mz), side, 0.1, (0.17, 0.11), detail=1 - lod)


def windscreen_wipers(m, sh, screen):
    z0, z1 = screen
    for x0, x1 in ((0.05, 0.5), (-0.5, -0.05)):
        a, b = z0 + 0.04, z0 + 0.14
        parts.wiper(m, (x0, table(sh.top, a) + sh.crown + 0.012, a), (x1, table(sh.top, b) + sh.crown + 0.004, b))


def exhaust(m, at, lod):
    x, y, z = at
    m.tube([(x, y, z - 0.45), (x, y, z - 0.1), (x, y - 0.01, z)], 0.032, 7 if lod == 0 else 4, "trim", sw("steel"))


# ---------------------------------------------------------------- the four cars

def make_shell(c):
    ax = c["axle"]
    r = c["radius"]
    return Shell(c["z0"], c["z1"], c["top"], c["belt"], c["sill"], c["width"], c["roof_width"],
                 arches=((-ax, r, r + 0.065), (ax, r, r + 0.065)) if not c.get("no_rear_arch") else ((-ax, r, r + 0.065),),
                 **c.get("shell", {}))


def body(c, lod):
    m = Mesh()
    sh = make_shell(c)
    o = LOD[lod]
    breaks = [z for w in band(c["windows"], lod) for z in w] + [z for r in (c["screen"], c["rear_screen"]) if r for z in r]
    sh.build(m, styler(lod, c["windows"], c["screen"], c["rear_screen"]), breaks=breaks, step=o["step"],
             arch_samples=o["arch"], keys=o["keys"], columns=o["columns"])
    if lod == 2:
        return m
    car_details(m, sh, lod, c)
    arch_lips(m, sh, lod)
    if lod == 0:
        window_seals(m, sh, c["windows"], c["screen"], c["rear_screen"])
        doors(m, sh, c["doors"], c["handles"])
        sh.inner(m, c["screen"][0] + 0.08, c["cabin_end"])
        dz = c["dash"]
        m.box((0, table(sh.belt, dz) - 0.09, dz), (table(sh.width, dz) * 1.8, 0.16, 0.3), "trim", sw("interior"), r=0.06)
        occupants(m, c["people"])
        windscreen_wipers(m, sh, c["screen"])
        exhaust(m, c["exhaust"], lod)
        # fuel flap and the aerial
        sh.line_up(m, c["flap"], 4.6, 5.6, 0.12, "trim", sw("black"), sides=(-1,), out=0.0025)
        sh.line_up(m, c["flap"], 4.66, 5.54, 0.105, "paint", paint, sides=(-1,), out=0.0045)
        az = c["rear_screen"][0] - 0.1
        m.tube([(-0.35, table(sh.top, az) + 0.01, az), (-0.35, table(sh.top, az) + 0.065, az + 0.3)], 0.005, 4, "trim", sw("black"))
    return m


SALOON = dict(
    index=0, z0=-2.09, z1=2.13, axle=1.275, radius=0.30,
    top=[(-2.09, 0.72), (-1.95, 0.79), (-1.5, 0.87), (-0.95, 0.93), (-0.8, 0.98), (-0.4, 1.28), (-0.2, 1.385), (0.15, 1.415), (0.55, 1.41), (0.85, 1.35), (1.1, 1.22), (1.4, 1.04), (1.55, 1.015), (1.95, 0.99), (2.13, 0.93)],
    belt=[(-2.09, 0.66), (-1.5, 0.80), (-0.85, 0.885), (0.0, 0.915), (1.45, 0.96), (2.13, 0.88)],
    sill=[(-2.09, 0.30), (-1.7, 0.23), (1.7, 0.24), (2.13, 0.36)],
    width=[(-2.09, 0.80), (-1.6, 0.842), (-0.6, 0.85), (1.5, 0.848), (2.13, 0.81)],
    roof_width=[(-2.09, 0.70), (-0.85, 0.74), (-0.2, 0.615), (0.85, 0.60), (1.45, 0.69), (2.13, 0.70)],
    windows=[(-0.68, 0.17), (0.27, 1.08)], screen=(-0.82, -0.22), rear_screen=(0.8, 1.42),
    doors=[-0.8, 0.22, 1.14], handles=[0.0, 0.95], cabin_end=1.4, dash=-0.66, flap=1.68,
    head=(0.54, 0.64, 0.33, 0.13), tail=(0.62, 0.79, 0.27, 0.14), grille=(0.63, 0.62, 0.11),
    bumper=((0.43, 0.22), (0.50, 0.24)), rear_plate=0.73, mirror=(-0.66, 0.98), exhaust=(0.5, 0.29, 2.17),
    people=[(0.38, 0.52, 0.02, "driver", 3), (-0.38, 0.52, 0.02, "p", 8), (-0.36, 0.55, 0.85, "p", 21)],
)

HATCH = dict(
    index=1, z0=-1.93, z1=1.75, axle=1.2, radius=0.28,
    top=[(-1.93, 0.72), (-1.8, 0.80), (-1.4, 0.89), (-1.05, 0.94), (-0.92, 0.99), (-0.5, 1.34), (-0.28, 1.45), (0.1, 1.49), (0.9, 1.47), (1.35, 1.40), (1.5, 1.33), (1.66, 1.05), (1.75, 0.99)],
    belt=[(-1.93, 0.66), (-1.4, 0.83), (-0.9, 0.91), (0.2, 0.95), (1.4, 1.02), (1.75, 0.95)],
    sill=[(-1.93, 0.31), (-1.55, 0.23), (1.45, 0.25), (1.75, 0.38)],
    width=[(-1.93, 0.775), (-1.5, 0.815), (-0.5, 0.825), (1.2, 0.822), (1.75, 0.78)],
    roof_width=[(-1.93, 0.68), (-0.95, 0.72), (-0.3, 0.605), (1.2, 0.60), (1.75, 0.66)],
    windows=[(-0.78, 0.13), (0.23, 0.98), (1.06, 1.36)], screen=(-0.94, -0.3), rear_screen=(1.46, 1.68),
    doors=[-0.9, 0.18, 1.02], handles=[-0.04, 0.84], cabin_end=1.5, dash=-0.76, flap=1.5,
    head=(0.52, 0.66, 0.29, 0.14), tail=(0.63, 0.90, 0.14, 0.24), grille=(0.64, 0.5, 0.09),
    bumper=((0.44, 0.24), (0.52, 0.26)), rear_plate=0.78, mirror=(-0.76, 1.01), exhaust=(0.45, 0.28, 1.80),
    people=[(0.37, 0.53, -0.06, "driver", 5), (-0.36, 0.56, 0.74, "p", 13)],
    shell=dict(end_round=(0.16, 0.12)),
)

ESTATE = dict(
    index=2, z0=-2.14, z1=2.23, axle=1.3, radius=0.31,
    top=[(-2.14, 0.73), (-2.0, 0.80), (-1.5, 0.88), (-1.0, 0.94), (-0.85, 0.99), (-0.45, 1.27), (-0.22, 1.37), (0.15, 1.405), (1.5, 1.40), (1.9, 1.35), (2.05, 1.27), (2.18, 1.02), (2.23, 0.96)],
    belt=[(-2.14, 0.67), (-1.5, 0.81), (-0.85, 0.89), (0.2, 0.93), (2.0, 0.98), (2.23, 0.91)],
    sill=[(-2.14, 0.31), (-1.75, 0.24), (1.75, 0.25), (2.23, 0.40)],
    width=[(-2.14, 0.80), (-1.6, 0.842), (-0.6, 0.85), (1.8, 0.848), (2.23, 0.81)],
    roof_width=[(-2.14, 0.70), (-0.88, 0.74), (-0.22, 0.625), (1.7, 0.625), (2.23, 0.68)],
    windows=[(-0.72, 0.15), (0.25, 1.05), (1.14, 1.86)], screen=(-0.87, -0.24), rear_screen=(1.99, 2.19),
    doors=[-0.84, 0.2, 1.1], handles=[-0.02, 0.92], cabin_end=2.05, dash=-0.7, flap=1.75,
    head=(0.54, 0.65, 0.33, 0.13), tail=(0.66, 0.86, 0.14, 0.26), grille=(0.64, 0.6, 0.1),
    bumper=((0.44, 0.22), (0.52, 0.24)), rear_plate=0.76, mirror=(-0.70, 0.99), exhaust=(0.5, 0.29, 2.27),
    people=[(0.38, 0.52, 0.0, "driver", 9), (-0.38, 0.55, 0.8, "p", 4)],
)


def estate_extra(m, lod):
    parts.rack(m, 0.55, 1.49, 0.05, 1.75, 0.075, 4 if lod == 0 else 2, sides=5 if lod == 0 else 3)
    if lod == 0:
        m.box((0.05, 1.485, 1.2), (0.7, 0.03, 0.55), "trim", sw("canvas"), r=0.01)


def saloon(lod):
    return body(SALOON, lod)


def hatch(lod):
    return body(HATCH, lod)


def estate(lod):
    m = body(ESTATE, lod)
    if lod < 2:
        estate_extra(m, lod)
    else:
        m.box((0, 1.48, 0.9), (1.14, 0.03, 1.7), "trim", sw("black"))
    return m


# ---------------------------------------------------------------- pickup

PICKUP = dict(
    index=3, z0=-2.33, z1=0.42, axle=1.525, radius=0.37, no_rear_arch=True,
    top=[(-2.33, 0.92), (-2.2, 1.02), (-1.7, 1.09), (-1.12, 1.14), (-0.98, 1.21), (-0.66, 1.55), (-0.46, 1.69), (-0.15, 1.715), (0.25, 1.70), (0.42, 1.66)],
    belt=[(-2.33, 0.85), (-1.7, 1.02), (-1.0, 1.10), (0.42, 1.14)],
    sill=[(-2.33, 0.50), (-2.0, 0.40), (0.42, 0.40)],
    width=[(-2.33, 0.84), (-1.9, 0.89), (0.42, 0.895)],
    roof_width=[(-2.33, 0.74), (-1.05, 0.79), (-0.46, 0.70), (0.42, 0.69)],
    windows=[(-0.86, 0.2)], screen=(-1.02, -0.48), rear_screen=None,
    doors=[-1.0, 0.26], handles=[0.04], cabin_end=0.34, dash=-0.86, flap=0.34,
    head=(0.56, 0.80, 0.3, 0.16), tail=(0.79, 0.90, 0.13, 0.26), grille=(0.82, 0.68, 0.2),
    bumper=((0.55, 0.22), (0.55, 0.14)), rear_plate=0.73, mirror=(-0.84, 1.21), exhaust=(0.55, 0.42, 2.76),
    people=[(0.40, 0.76, -0.2, "driver", 17), (-0.40, 0.76, -0.2, "p", 6)],
    shell=dict(end_round=(0.14, 0.08), top_round=0.12),
)


def pickup(lod):
    c = PICKUP
    m = Mesh()
    sh = make_shell(c)
    o = LOD[lod]
    breaks = [z for w in band(c["windows"], lod) for z in w] + list(c["screen"])
    sh.build(m, styler(lod, c["windows"], c["screen"], None), breaks=breaks, step=o["step"], arch_samples=o["arch"],
             keys=o["keys"], columns=o["columns"])
    # the load bed: walls with an open top
    bed = Shell(0.47, 2.73, 1.2, 1.13, 0.50, 0.9, 0.82, arches=((c["axle"], 0.37, 0.45),), side_round=0.06, end_round=(0.02, 0.05), bow=(0, 0))
    zs = bed.stations([], {0: 0.2, 1: 0.6}[lod], {0: 14, 1: 5}[lod]) if lod < 2 else [0.47, 1.525, 2.73]
    keys = {0: [0, 1, 2, 3, 4, 5, 6], 1: [0, 3, 5, 6], 2: [0, 4, 6]}[lod]
    for side in (1, -1):
        rows = []
        for z in zs:
            pts = bed.section(z)
            floor = max(0.74, bed.arch(z) + 0.02)
            ring = [(pts[k][0], pts[k][1], k) for k in keys]
            ring += [(0.875, 1.16, 7), (0.82, 1.16, 8), (0.80, floor, 9), (0.0, max(0.74, floor if bed.arch(z) < 0 else 0.74), 10)]
            rows.append([(m.v(V(side * x, y, z)), k) for x, y, k in ring])
        for a, b in zip(rows, rows[1:]):
            for j in range(len(a) - 1):
                k = a[j][1]
                if k <= 1:
                    mat, tex = "trim", sw("under")
                elif k <= 5:
                    mat, tex = "paint", paint
                elif k in (6, 7):
                    mat, tex = "trim", sw("black")
                else:
                    mat, tex = "trim", sw("rust")
                f = [a[j][0], a[j + 1][0], b[j + 1][0], b[j][0]]
                m.face(f if side > 0 else f[::-1], mat, tex)
    r = 0.025 if lod == 0 else 0
    m.box((0, 0.91, 0.50), (1.72, 0.50, 0.06), "paint", paint, r=r)
    m.box((0, 0.91, 2.72), (1.74, 0.50, 0.07), "paint", paint, r=r)
    if lod == 2:
        for side in (1, -1):
            m.box((side * 0.6, 1.4, 1.6), (0.45, 0.55, 1.7), "trim", sw("hessian"))
        return m
    front_only(m, sh, lod, c)
    arch_lips(m, sh, lod, 0.035)
    arch_lips(m, bed, lod, 0.035)
    for side, turn in ((-1, "light_turn_L"), (1, "light_turn_R")):
        parts.lens(m, (side * 0.79, 0.94, 2.755), 1, 0.12, 0.2, "light_brake", atlas.BRAKE, bezel=lod == 0, n=10 if lod == 0 else 4)
        parts.lens(m, (side * 0.79, 0.78, 2.755), 1, 0.12, 0.08, turn, atlas.AMBER, bezel=False, n=8 if lod == 0 else 4)
    m.box((0, 0.56, 2.77), (1.78, 0.13, 0.12), "trim", sw("chassis"), r=0.04 if lod == 0 else 0)
    parts.plate(m, (0, 0.73, 2.79), 1, c["index"], True)
    # chassis and the frame for the load
    for side in (1, -1):
        m.box((side * 0.42, 0.52, 1.2), (0.09, 0.14, 3.0), "trim", sw("chassis"))
    steel = sw("chassis")
    n = 6 if lod == 0 else 3
    for side in (1, -1):
        for z in (0.56, 1.64, 2.66):
            m.tube([(side * 0.85, 1.15, z), (side * 0.85, 1.72, z)], 0.028, n, "trim", steel)
        m.tube([(side * 0.85, 1.72, 0.54), (side * 0.85, 1.72, 2.68)], 0.028, n, "trim", steel)
        if lod == 0:
            m.tube([(side * 0.85, 1.45, 0.56), (side * 0.85, 1.45, 2.66)], 0.02, 5, "trim", steel)
    for z in (0.56, 2.66):
        m.tube([(-0.85, 1.72, z), (0.85, 1.72, z)], 0.028, n, "trim", steel)
    parts.heap(m, -0.78, 0.78, 0.56, 2.64, 0.75, 31, size=(0.52, 0.42, 0.68), layers=2, around=9 if lod == 0 else 6, rows=6 if lod == 0 else 3, taper=0.1)
    if lod == 0:
        doors(m, sh, c["doors"], c["handles"])
        window_seals(m, sh, c["windows"], c["screen"], None)
        sh.inner(m, c["screen"][0] + 0.08, c["cabin_end"])
        m.box((0, 1.0, c["dash"]), (1.6, 0.18, 0.3), "trim", sw("interior"), r=0.06)
        occupants(m, c["people"])
        windscreen_wipers(m, sh, c["screen"])
        exhaust(m, c["exhaust"], lod)
        # the window in the back of the cab
        z = 0.425
        m.box((0, 1.40, z), (1.16, 0.34, 0.012), "trim", sw("black"), r=0.004)
        m.quad((-0.54, 1.26, z + 0.01), (0.54, 1.26, z + 0.01), (0.54, 1.54, z + 0.01), (-0.54, 1.54, z + 0.01), "glass", sw("glass"), out=V(0, 0, 1))
    return m


def front_only(m, sh, lod, c):
    hx, hy, hw, hh = c["head"]
    for side, turn in ((-1, "light_turn_L"), (1, "light_turn_R")):
        parts.lens(m, (side * hx, hy, lamp_z(sh, True, hx, hw, hy)), -1, hw, hh, "light_front", atlas.HEAD, depth=0.022, bezel=lod == 0, n=12 if lod == 0 else 6)
        tx = hx + hw * 0.5 + 0.06
        parts.lens(m, (side * tx, hy - 0.01, sh.end_z(True, tx, hy)), -1, 0.09, hh * 0.9, turn, atlas.AMBER, depth=0.02, bezel=False, n=8 if lod == 0 else 4)
    gy, gw, gh = c["grille"]
    gz = sh.end_z(True, 0.0, gy)
    m.box((0, gy, gz + 0.005), (gw, gh, 0.03), "trim", sw("black"), r=0.012 if lod == 0 else 0)
    if lod == 0:
        for t in (-0.25, 0.0, 0.25):
            m.box((0, gy + gh * t, gz - 0.014), (gw * 0.9, 0.014, 0.012), "trim", sw("chrome"))
    y, h = c["bumper"][0]
    bumper(m, sh, True, y, h, 0.07, sw("chassis"), points=11 if lod == 0 else 5)
    parts.plate(m, (0, y, sh.end_z(True, 0.0, y) - 0.088), -1, c["index"], False)
    mz, my = c["mirror"]
    for side in (1, -1):
        parts.mirror(m, (side * (sh.x_at(mz, my) - 0.01), my, mz), side, 0.11, (0.18, 0.15), detail=1 - lod)


def meta_car(c, mass, height, track, tyre, rim, length, width, rear_z=None):
    r = c["radius"]
    ax = c["axle"]
    wheels = [("Wheel_FL", -track / 2, -ax), ("Wheel_FR", track / 2, -ax), ("Wheel_RL", -track / 2, ax), ("Wheel_RR", track / 2, ax)]
    return dict(length=length, width=width, height=height, wheelbase=ax * 2, track=track, wheel_radius=r, mass=mass,
                axles=[-ax, ax], wheels=[dict(name=n, x=x, z=z, r=r, width=tyre, rim=rim) for n, x, z in wheels],
                headlights=[[-c["head"][0], c["head"][1], c["z0"]], [c["head"][0], c["head"][1], c["z0"]]],
                exhaust=list(c["exhaust"]))


VEHICLES = {
    "saloon": (saloon, meta_car(SALOON, 1150, 1.45, 1.48, 0.19, 0.19, 4.3, 1.70)),
    "hatch": (hatch, meta_car(HATCH, 960, 1.50, 1.44, 0.18, 0.18, 3.7, 1.65)),
    "estate": (estate, meta_car(ESTATE, 1230, 1.50, 1.48, 0.19, 0.195, 4.45, 1.70)),
    "pickup": (pickup, meta_car(PICKUP, 1750, 1.75, 1.54, 0.235, 0.22, 5.1, 1.80)),
}
