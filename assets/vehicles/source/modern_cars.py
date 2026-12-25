"""2020s cars under our own makes: Umeme (electric) and Duara."""
import math

import atlas
import modern
import parts
from kit import Mesh, V, sw, table
from modern import Body, look


def block(m, centre, size, tag, r=0.0, lod=0, pitch=0.0):
    mat, tex = look(tag)
    m.box(centre, size, mat, tex, r=r if lod == 0 else 0, seg=2 if lod == 0 and r > 0.03 else 1, pitch=pitch)


def tube(m, points, radius, sides, tag, caps=False):
    mat, tex = look(tag)
    m.tube(points, radius, sides, mat, tex, caps=caps)


def car_style(c):
    windows = c["windows"]

    def style(zl, zh, k):
        if k <= 1:
            return "under"
        if k <= c.get("cladding", 2):
            return "lower"
        if k in (7, 8):
            for a, _, _, d in windows:
                if a < zl < d:
                    return "glass"
            if windows[0][0] < zl < windows[-1][3]:
                return "gloss"
        if k in (10, 11, 12):
            for name in ("screen", "rear_screen", "sunroof"):
                r = c.get(name)
                if r and r[0] < zh < r[1] and (k > 10 or name != "sunroof"):
                    return "gloss" if name == "sunroof" else "glass"
        if k == 9 and c.get("floating_roof") and c["floating_roof"][0] < zl < c["floating_roof"][1]:
            return "gloss"
        return "paint"

    def cap(front, k, across):
        if k <= c.get("cladding", 2):
            return "lower"
        if not front and c.get("tail_glass") and k in c["tail_glass"] and across < 0.86:
            return "glass"
        return "paint"
    return style, cap


def arch_band(b, c, width=0.075, tag="lower", lift=0.012):
    """Flares round the wheel openings, drawn on the skin."""
    for az, ay, r in c["arches"]:
        inner, outer = [], []
        n = c.get("arch_points", 14) if b.lod == 0 else 6
        for i in range(n + 1):
            a = math.pi * (0.02 + 0.96 * i / n)
            inner.append((az - (r + 0.006) * math.cos(a), ay + (r + 0.006) * math.sin(a)))
            outer.append((az - (r + width) * math.cos(a), ay + (r + width) * math.sin(a)))
        b.band("side", outer, inner, tag, lift, n=n)


def shut_lines(b, c):
    """Tight door gaps, the flush handles and the window surround."""
    for line in c.get("gaps", ()):
        b.line("side", line, 0.008)
    for z, y in c.get("handles", ()):
        b.line("side", [(z - 0.085, y), (z + 0.085, y)], 0.034, "gloss", 0.004)
        b.line("side", [(z - 0.075, y), (z + 0.075, y)], 0.012, c.get("handle_tag", "alloy"), 0.007)
    w = c["windows"]
    a, bh, _, _ = w[0]
    _, _, ch, d = w[-1]
    low = lambda z: table(c["belt"], z) + 0.02
    high = lambda z: table(c["gtop"], z) if "gtop" in c else table(c["top"], z) - min(c.get("top_round", 0.1), (table(c["top"], z) - table(c["belt"], z)) * 0.5) - 0.02
    under = [(z, low(z)) for z in (a, (a + d) * 0.3, (a + d) * 0.5, d)]
    under = [(a + (d - a) * i / 6.0, low(a + (d - a) * i / 6.0)) for i in range(7)]
    over = [(bh + (ch - bh) * i / 6.0, high(bh + (ch - bh) * i / 6.0) + 0.012) for i in range(7)]
    b.line("side", under, 0.022, c.get("belt_trim", "gloss"), 0.005)
    b.line("side", [(a, low(a))] + over + [(d, low(d))], 0.02, "gloss", 0.005)


def interior(m, b, c):
    z0, z1 = c["cabin"]
    b.inner(m, z0, z1, gap=0.055, step=c.get("lining", 0.45), roof_from=c["screen"][1] + 0.12 if c["screen"] else c.get("roof_from"),
            plain="shirt_b" if c.get("bus") else None)
    dz = c["dash"]
    w = table(c["width"], dz)
    block(m, (0, table(c["belt"], dz) - 0.09, dz), (w * 1.75, 0.15, 0.3), "interior", r=0.06)
    block(m, (0.04, table(c["belt"], dz) + 0.035, dz + 0.13), (0.34, 0.17, 0.035), "gloss", r=0.012)
    driver = others = None
    if c.get("apart"):
        # Nodes of their own, which a player's car hides. "Body_" makes traffic treat them as body.
        m.extra = {"Body_Driver": Mesh(), "Body_Passengers": Mesh()}
        driver, others = m.extra["Body_Driver"], m.extra["Body_Passengers"]
    modern.people(m, c["people"][:1], who=driver)
    for x, y, z, _, seed in c["people"][1:]:
        if c.get("bus"):
            parts.bus_seat(m, (x, y, z), 0.5)
        elif len(c["people"]) > 2:
            # many seats: plain backs are all that shows through the dark glass
            m.box((x, y + 0.18, z + 0.17), (0.4, 0.66, 0.1), "trim", sw("seat"))
        else:
            parts.seat(m, (x, y, z))
            if others is not None:
                parts.person(others, (x, y, z), seed)
    if c.get("bus"):
        first = min(spec[2] for spec in c["people"][1:])
        low = min(spec[1] for spec in c["people"][1:])
        parts.deck(m, first - 0.5, z1 - 0.2, low - 0.46, table(c["width"], 0.0) - 0.12)


def plates_and_mirrors(m, b, c, lod):
    lift = c.get("plate_lift", 0.028)
    modern.plate(m, b, True, c["plate_front"], c["index"], lift)
    if c["plate_rear"] is not None:
        modern.plate(m, b, False, c["plate_rear"], c["index"], lift)
    if c["mirror"]:
        z, y = c["mirror"]
        c.get("mirror_fn", modern.car_mirror)(m, b, z, y, lod, c.get("mirror_tag", "paint"))


def car(lod, c):
    m = Mesh()
    b = c.get("body_class", Body)(c, lod)
    style, cap = car_style(c)
    b.build(m, style, cap)
    if lod == 2:
        c["far"](m, b)
        b.emit()
        return m, b
    if "front_screen" in c:
        outline = c["front_screen"]
        b.cut("front", outline, "glass")
        if lod == 0:
            b.ridge("front", outline + [outline[0]], 0.07, 0.012, "gloss", sides=(1,))
    if "tail_window" in c:
        outline = c["tail_window"]
        b.cut("back", outline, "glass")
        if lod == 0:
            b.ridge("back", outline + [outline[0]], 0.05, 0.01, "gloss", sides=(1,))
    if c.get("arch_tag", "lower") is not None:
        arch_band(b, c, c.get("arch_width", 0.075), c.get("arch_tag", "lower"))
    c["front"](m, b)
    c["rear"](m, b)
    plates_and_mirrors(m, b, c, lod)
    if lod == 0:
        c.get("shut_lines", shut_lines)(b, c)
        interior(m, b, c)
        for x0, z0, x1, z1 in c.get("wipers", ()):
            modern.wiper(b, m, x0, z0, x1, z1, view="top")
    if "extra" in c:
        c["extra"](m, b)
    b.emit()
    return m, b


def meta_car(c, length, width, height, mass, track, tyre, rim, style, exhaust=()):
    r = c["radius"]
    a0, a1 = c["axles"]
    wheels = [dict(name=n, x=x * track / 2, z=z, r=r, width=tyre, rim=rim, style=style)
              for n, x, z in (("Wheel_FL", -1, a0), ("Wheel_FR", 1, a0), ("Wheel_RL", -1, a1), ("Wheel_RR", 1, a1))]
    hx, hy = c["lamp_at"]
    return dict(length=length, width=width, height=height, wheelbase=a1 - a0, track=track, wheel_radius=r, mass=mass,
                axles=[a0, a1], wheels=wheels, headlights=[[-hx, hy, c["z0"]], [hx, hy, c["z0"]]], exhaust=list(exhaust), glass=0.86)


# ---------------------------------------------------------------- Umeme crossover

def suv_front(m, b):
    lod = b.lod
    # one unbroken blade of light right across the nose and round both corners
    line = [(-0.74, 1.04), (-0.4, 1.04), (0.0, 1.04), (0.4, 1.04), (0.74, 1.04)]
    cap = [(0.74, 1.0775), (0.765, 1.068), (0.778, 1.04), (0.765, 1.012), (0.74, 1.0025)]
    b.line("front", line, 0.075, "gloss", 0.006, sides=(1,))
    b.band("front", [(0.74, 1.0775), (0.765, 1.068), (0.778, 1.04)], [(0.74, 1.0025), (0.765, 1.012), (0.778, 1.04)], "gloss", 0.006)
    b.line("front", line, 0.028, "drl", 0.012, sides=(1,))
    b.band("front", [(0.74, 1.054), (0.752, 1.04)], [(0.74, 1.026), (0.752, 1.04)], "drl", 0.012)
    # slim main lamps well below it
    b.lamp("front", [(0.54, 0.875), (0.68, 0.885), (0.82, 0.905)], [(0.56, 0.815), (0.68, 0.81), (0.81, 0.835)], "light_front",
           guides=((0.5, 0.022, "main"),))
    b.band("front", [(0.60, 0.775), (0.80, 0.80)], [(0.60, 0.745), (0.79, 0.77)], "turn", 0.008)
    b.band("front", [(-0.56, 0.66), (0.56, 0.66)], [(-0.44, 0.48), (0.44, 0.48)], "under", 0.004, sides=(1,))
    if lod == 0:
        b.ridge("front", [(-0.56, 0.66), (0.56, 0.66), (0.44, 0.48), (-0.44, 0.48), (-0.56, 0.66)], 0.04, 0.018, "gloss", sides=(1,))
        b.line("front", [(-0.48, 0.57), (0.48, 0.57)], 0.016, "gunmetal", 0.01, sides=(1,))
        b.line("front", [(-0.62, 0.44), (0.62, 0.44)], 0.035, "alloy", 0.006, sides=(1,))
        b.line("top", [(0.66, -1.98), (0.72, -1.7), (0.76, -1.24)], 0.008)
        modern.emblem(b, "front", "umeme", 0.0, 0.93, 0.12, 0.01)


def suv_rear(m, b):
    lod = b.lod
    line = [(-0.91, 1.24), (-0.4, 1.24), (0.4, 1.24), (0.91, 1.24)]
    b.line("back", line, 0.095, "gloss", 0.006, sides=(1,))
    b.line("back", line, 0.038, "light_brake", 0.012, sides=(1,))
    b.line("side", [(1.98, 1.24), (2.28, 1.24)], 0.095, "gloss", 0.006)
    b.line("side", [(2.02, 1.24), (2.28, 1.24)], 0.038, "light_brake", 0.012)
    b.band("back", [(0.56, 0.72), (0.80, 0.73)], [(0.58, 0.67), (0.78, 0.68)], "turn", 0.008)
    b.band("back", [(-0.66, 0.68), (0.66, 0.68)], [(-0.58, 0.48), (0.58, 0.48)], "under", 0.004, sides=(1,))
    if lod == 0:
        b.line("back", [(-0.52, 0.53), (0.52, 0.53)], 0.03, "alloy", 0.01, sides=(1,))
        b.line("back", [(-0.70, 0.78), (-0.71, 1.17)], 0.008, sides=(1,))
        b.line("back", [(0.70, 0.78), (0.71, 1.17)], 0.008, sides=(1,))
        b.line("back", [(-0.70, 0.78), (0.70, 0.78)], 0.008, sides=(1,))
        modern.emblem(b, "back", "umeme", 0.0, 1.10, 0.11, 0.01)


def suv_extra(m, b):
    lod = b.lod
    # the roof runs on into a short spoiler over the back window
    rings = []
    for x in (-0.60, -0.45, -0.15, 0.15, 0.45, 0.60):
        y = [b.hit("top", x, z)[0].y for z in (1.66, 1.82, 1.98)]
        rings.append([V(x, y[0] - 0.012, 1.66), V(x, y[1] + 0.008, 1.82), V(x, y[2] + 0.022, 2.0), V(x, y[2] + 0.012, 2.16),
                      V(x, y[2] - 0.028, 2.14), V(x, y[2] - 0.05, 1.98), V(x, y[1] - 0.05, 1.80)])
    m.rings(rings, *look("paint"))
    if lod == 0:
        mat, tex = look("gloss")
        p, _ = b.hit("top", 0.0, 1.45)
        rings = [[V(-0.028, p.y - 0.02, 1.34), V(0.028, p.y - 0.02, 1.34), V(0.006, p.y + 0.01, 1.36), V(-0.006, p.y + 0.01, 1.36)],
                 [V(-0.03, p.y - 0.035, 1.56), V(0.03, p.y - 0.035, 1.56), V(0.008, p.y + 0.06, 1.56), V(-0.008, p.y + 0.06, 1.56)]]
        m.rings(rings, mat, tex)
        b.line("side", [(-0.98, 0.55), (0.98, 0.55)], 0.04, "alloy", 0.008)
        b.line("side", [(1.66, 1.03), (1.86, 1.04), (1.86, 1.15), (1.66, 1.14), (1.66, 1.03)], 0.008, sides=(-1,))


def suv_far(m, b):
    block(m, (0, 1.24, b.z1), (1.4, 0.05, 0.02), "light_brake")


SUV = dict(
    index=0, z0=-2.24, z1=2.30, radius=0.40, axles=(-1.45, 1.45), half_width=0.95, roof=1.66, pivot=1.05,
    top=[(-2.24, 1.04), (-2.08, 1.13), (-1.7, 1.19), (-1.22, 1.24), (-0.98, 1.38), (-0.55, 1.60), (0.0, 1.67), (0.8, 1.675), (1.55, 1.64), (2.02, 1.55), (2.20, 1.36), (2.30, 1.26)],
    belt=[(-2.24, 0.98), (-1.6, 1.11), (-1.1, 1.16), (0.3, 1.19), (1.5, 1.27), (2.30, 1.22)],
    sill=[(-2.24, 0.48), (-1.95, 0.39), (1.95, 0.41), (2.30, 0.54)],
    width=[(-2.24, 0.86), (-1.85, 0.935), (-1.45, 0.955), (-0.6, 0.93), (0.7, 0.93), (1.45, 0.955), (2.30, 0.90)],
    roof_width=[(-2.24, 0.835), (-1.7, 0.875), (-1.22, 0.80), (-0.55, 0.70), (1.5, 0.68), (2.30, 0.72)],
    arches=((-1.45, 0.40, 0.46), (1.45, 0.40, 0.46)),
    windows=[(-1.12, -0.52, 0.24, 0.25), (0.33, 0.33, 1.08, 1.14), (1.23, 1.24, 1.66, 1.90)],
    screen=(-1.20, -0.52), rear_screen=(2.02, 2.20), sunroof=(-0.42, 1.45),
    face_front=[(0.4, 0.13), (0.65, 0.0), (0.95, 0.015), (1.1, 0.09)], front_reach=0.45,
    face_rear=[(0.5, 0.10), (0.8, 0.0), (1.3, 0.02), (1.5, 0.05)], rear_reach=0.4,
    end_round=(0.22, 0.12), bow=(0.15, 0.07), side_round=0.10, top_round=0.11, crown=0.035, tumble=0.07, shoulder=0.12,
    step=0.42, gap_min=0.09, arch_samples=6, cladding=3, arch_width=0.09,
    creases={1: 0.5, 3: 0.55, 5: 0.7, 6: 0.55, 7: 0.6, 9: 0.55, 10: 0.4}, end_crease=0.0,
    gaps=[[(-1.12, 0.60), (-1.12, 1.12), (-1.07, 1.17)], [(0.29, 0.60), (0.29, 1.19)], [(1.14, 0.78), (1.21, 1.24)], [(1.14, 0.78), (0.98, 0.60), (-1.12, 0.60)]],
    handles=[(0.02, 1.05), (0.93, 1.08)],
    cabin=(-1.05, 1.9), dash=-0.92, mirror=(-1.02, 1.23), mirror_tag="paint",
    people=[(0.42, 0.74, 0.0, "driver", 12), (-0.42, 0.74, 0.0, "p", 45)],
    wipers=((0.62, -1.13, 0.08, -1.0), (0.02, -1.14, -0.56, -1.01)),
    plate_front=0.75, plate_rear=0.96, lamp_at=(0.68, 0.86),
    front=suv_front, rear=suv_rear, extra=suv_extra, far=suv_far,
)


def suv_ev(lod):
    return car(lod, SUV)[0]


# ---------------------------------------------------------------- shared pieces for the other cars

def turn_strip(b, view, upper, lower):
    b.band(view, upper, lower, "turn", 0.012, n=4 if b.lod == 0 else 2)


def intake(b, view, upper, lower, bars=0, bar_tag="gunmetal"):
    """A grille or diffuser panel across the middle, with slats."""
    lod = b.lod
    b.band(view, upper, lower, "gloss", 0.009, n=16 if lod == 0 else 4, m=3 if lod == 0 else 1, sides=(1,))
    if lod == 0:
        for i in range(bars):
            t = (i + 1.0) / (bars + 1)
            path = [(u[0] + (l[0] - u[0]) * t, u[1] + (l[1] - u[1]) * t) for u, l in zip(modern.resample(upper, 12), modern.resample(lower, 12))]
            b.line(view, path, 0.012, bar_tag, 0.014, sides=(1,), step=0.1)


def full_bar(b, view, pts, tag, height=0.028, backing=0.014):
    b.band(view, [(x, y + backing + height / 2) for x, y in pts], [(x, y - backing - height / 2) for x, y in pts], "gloss", 0.009,
           n=20 if b.lod == 0 else 6, sides=(1,))
    b.band(view, [(x, y + height / 2) for x, y in pts], [(x, y - height / 2) for x, y in pts], tag, 0.017,
           n=20 if b.lod == 0 else 6, sides=(1,))


def rails(m, b, x, z0, z1, height=0.07, tag="alloy"):
    """Roof rails on their feet."""
    n = 6 if b.lod == 0 else 2
    for side in (1, -1):
        pts = []
        for i in range(n + 1):
            z = z0 + (z1 - z0) * i / n
            p, _ = b.hit("top", x, z, side)
            lift = height if 0 < i < n else 0.005
            pts.append(V(side * x, p.y + lift, z))
        tube(m, pts, 0.022, 6 if b.lod == 0 else 3, tag)


# ---------------------------------------------------------------- Umeme small hatch

def city_front(m, b):
    lod = b.lod
    # round-ended lamps that look like eyes, joined by a thin smile
    b.lamp("front", [(0.40, 0.80), (0.48, 0.835), (0.62, 0.84), (0.72, 0.805)], [(0.41, 0.755), (0.50, 0.71), (0.64, 0.71), (0.71, 0.76)],
           "light_front", guides=((0.14, 0.018, "drl"), (0.62, 0.04, "main")), n=10)
    turn_strip(b, "front", [(0.52, 0.67), (0.70, 0.69)], [(0.52, 0.645), (0.69, 0.665)])
    full_bar(b, "front", [(-0.37, 0.775), (-0.15, 0.745), (0.15, 0.745), (0.37, 0.775)], "drl", 0.016, 0.01)
    intake(b, "front", [(-0.46, 0.50), (0.46, 0.50)], [(-0.36, 0.36), (0.36, 0.36)], bars=2)
    if lod == 0:
        modern.emblem(b, "front", "umeme", 0.0, 0.84, 0.1, 0.014)


def city_rear(m, b):
    lod = b.lod
    b.lamp("back", [(0.56, 1.10), (0.70, 1.08)], [(0.56, 0.82), (0.70, 0.80)], "light_brake",
           guides=((0.3, 0.02, "main"), (0.75, 0.035, "main")), n=4)
    turn_strip(b, "back", [(0.56, 0.78), (0.70, 0.76)], [(0.56, 0.74), (0.69, 0.72)])
    full_bar(b, "back", [(-0.50, 1.04), (0.0, 1.05), (0.50, 1.04)], "light_brake", 0.018, 0.012)
    intake(b, "back", [(-0.52, 0.50), (0.52, 0.50)], [(-0.44, 0.36), (0.44, 0.36)])
    if lod == 0:
        modern.emblem(b, "back", "umeme", 0.0, 0.93, 0.09, 0.016)
        b.line("back", [(-0.52, 0.66), (0.52, 0.66)], 0.008, sides=(1,))


def city_far(m, b):
    block(m, (0, 1.04, b.z1), (1.0, 0.04, 0.02), "light_brake")


CITY = dict(
    index=1, z0=-1.86, z1=1.89, radius=0.32, axles=(-1.275, 1.275), half_width=0.87, roof=1.56, pivot=0.95,
    top=[(-1.86, 0.84), (-1.7, 0.94), (-1.3, 1.03), (-0.92, 1.09), (-0.68, 1.24), (-0.28, 1.48), (0.2, 1.56), (0.9, 1.55), (1.45, 1.48), (1.74, 1.30), (1.89, 1.05)],
    belt=[(-1.86, 0.78), (-1.3, 0.96), (-0.8, 1.01), (0.5, 1.03), (1.4, 1.09), (1.89, 0.99)],
    sill=[(-1.86, 0.34), (-1.55, 0.24), (1.55, 0.26), (1.89, 0.42)],
    width=[(-1.86, 0.76), (-1.5, 0.85), (-1.27, 0.872), (-0.5, 0.855), (0.7, 0.855), (1.27, 0.872), (1.89, 0.79)],
    roof_width=[(-1.86, 0.74), (-1.4, 0.79), (-0.9, 0.73), (-0.28, 0.63), (1.3, 0.62), (1.89, 0.66)],
    arches=((-1.275, 0.32, 0.37), (1.275, 0.32, 0.37)),
    windows=[(-0.84, -0.28, 0.33, 0.34), (0.42, 0.42, 1.02, 1.08), (1.17, 1.17, 1.34, 1.52)],
    screen=(-0.90, -0.26), rear_screen=(1.50, 1.82), floating_roof=(1.3, 1.62),
    face_front=[(0.3, 0.10), (0.55, 0.0), (0.75, 0.02), (0.9, 0.09)], front_reach=0.45,
    face_rear=[(0.4, 0.08), (0.7, 0.0), (1.0, 0.02), (1.3, 0.12)], rear_reach=0.4,
    end_round=(0.26, 0.2), bow=(0.16, 0.08), side_round=0.12, top_round=0.14, crown=0.04, tumble=0.065, shoulder=0.14,
    step=0.42, gap_min=0.09, arch_samples=6, creases={1: 0.4, 3: 0.4, 5: 0.45, 6: 0.55, 7: 0.6, 9: 0.45, 10: 0.3}, end_crease=0.0,
    gaps=[[(-0.86, 0.42), (-0.86, 0.98), (-0.80, 1.02)], [(0.37, 0.42), (0.37, 1.04)], [(1.02, 0.56), (1.10, 1.08)], [(1.02, 0.56), (0.88, 0.42), (-0.86, 0.42)]],
    handles=[(0.17, 0.90), (0.90, 0.92)],
    cabin=(-0.80, 1.45), dash=-0.68, mirror=(-0.74, 1.08), mirror_tag="gloss",
    people=[(0.38, 0.62, 0.05, "driver", 22)],
    wipers=((0.55, -0.84, 0.05, -0.70), (0.0, -0.85, -0.50, -0.72)),
    plate_front=0.60, plate_rear=0.78, lamp_at=(0.56, 0.77), arch_width=0.055,
    front=city_front, rear=city_rear, far=city_far,
)


def hatch_ev(lod):
    return car(lod, CITY)[0]


# ---------------------------------------------------------------- Duara large 4x4

def big_front(m, b):
    lod = b.lod
    # a tall upright grille with two heavy bars, and slim lamps high at the corners
    intake(b, "front", [(-0.50, 1.07), (0.50, 1.07)], [(-0.44, 0.68), (0.44, 0.68)], bars=4, bar_tag="alloy")
    b.lamp("front", [(0.53, 1.10), (0.68, 1.11), (0.79, 1.09)], [(0.53, 0.99), (0.68, 0.98), (0.79, 0.99)], "light_front",
           guides=((0.14, 0.022, "drl"), (0.64, 0.04, "main")), n=9)
    turn_strip(b, "front", [(0.55, 0.95), (0.78, 0.955)], [(0.56, 0.915), (0.77, 0.92)])
    intake(b, "front", [(-0.70, 0.62), (0.70, 0.62)], [(-0.56, 0.48), (0.56, 0.48)])
    if lod == 0:
        b.line("front", [(-0.50, 1.068), (0.50, 1.068)], 0.026, "alloy", 0.018, sides=(1,))
        modern.emblem(b, "front", "duara", 0.0, 0.975, 0.14, 0.032, pad=True)
        b.lamp("front", [(0.62, 0.66), (0.74, 0.665)], [(0.62, 0.59), (0.73, 0.595)], "light_front", n=4)
    mat, tex = look("alloy")
    # the skid plate under the chin
    m.rings([[V(x, y, z) for x in (-0.62, 0.62)] + [V(x, y - 0.07, z + 0.05) for x in (0.62, -0.62)]
             for y, z in ((0.60, b.z0 + 0.09), (0.52, b.z0 + 0.26))], mat, tex)


def big_rear(m, b):
    lod = b.lod
    b.lamp("back", [(0.64, 1.33), (0.76, 1.32)], [(0.64, 0.98), (0.77, 0.96)], "light_brake",
           guides=((0.22, 0.028, "main"), (0.72, 0.04, "main")), n=4)
    turn_strip(b, "back", [(0.65, 0.92), (0.77, 0.905)], [(0.65, 0.86), (0.76, 0.845)])
    intake(b, "back", [(-0.82, 0.66), (0.82, 0.66)], [(-0.72, 0.48), (0.72, 0.48)])
    if lod == 0:
        b.line("back", [(-0.60, 1.28), (0.60, 1.28)], 0.03, "alloy", 0.012, sides=(1,))
        b.line("back", [(-0.66, 0.72), (-0.66, 1.33), (-0.62, 1.37)], 0.009, sides=(1,))
        b.line("back", [(0.66, 0.72), (0.66, 1.33), (0.62, 1.37)], 0.009, sides=(1,))
        modern.emblem(b, "back", "duara", 0.0, 1.17, 0.11, 0.016)
    block(m, (0, 0.55, b.z1 - 0.10), (1.45, 0.14, 0.16), "gunmetal", r=0.05, lod=lod)


def big_extra(m, b):
    lod = b.lod
    rails(m, b, 0.70, -0.20, 1.95, 0.048)
    if lod == 0:
        for z in (0.35, 1.45):
            p, _ = b.hit("top", 0.70, z)
            tube(m, [V(-0.70, p.y + 0.048, z), V(0.70, p.y + 0.048, z)], 0.018, 5, "gloss")
    # side steps
    for side in (1, -1):
        tube(m, [V(side * 0.93, 0.44, -0.95), V(side * 0.99, 0.42, -0.85), V(side * 0.99, 0.42, 0.85), V(side * 0.93, 0.44, 0.95)],
             0.055, 7 if lod == 0 else 4, "gunmetal", True)
    # the raised air intake up the driver's side pillar
    a, _ = b.hit("side", -1.45, 1.05, 1)
    c, _ = b.hit("side", -0.97, 1.30, 1)
    d, _ = b.hit("side", -0.46, 1.80, 1)
    out = 0.065
    tube(m, [a + V(0.02, 0, 0), a + V(out, 0.08, 0.08), c + V(out, 0.02, 0), d + V(out, 0.03, 0.02)], 0.042, 8 if lod == 0 else 4, "black", True)
    modern.pod(m, d + V(out, 0.07, 0.03), (0.11, 0.17, 0.2), "black", lod)
    if lod == 0:
        head = d + V(out, 0.07, -0.072)
        m.quad(head + V(-0.035, -0.055, 0), head + V(0.035, -0.055, 0), head + V(0.035, 0.055, 0), head + V(-0.035, 0.055, 0), *look("under"), out=V(0, 0, -1))


def big_far(m, b):
    block(m, (0, 1.2, b.z1), (1.6, 0.05, 0.02), "light_brake")


BIG = dict(
    index=2, z0=-2.44, z1=2.42, radius=0.41, axles=(-1.43, 1.43), half_width=0.99, roof=1.89, pivot=1.1,
    top=[(-2.44, 1.10), (-2.3, 1.21), (-1.6, 1.29), (-1.05, 1.34), (-0.85, 1.52), (-0.52, 1.83), (-0.1, 1.895), (1.8, 1.89), (2.22, 1.84), (2.42, 1.62)],
    belt=[(-2.44, 1.02), (-1.6, 1.17), (-1.0, 1.22), (2.42, 1.26)],
    sill=[(-2.44, 0.55), (-2.1, 0.48), (2.1, 0.48), (2.42, 0.56)],
    width=[(-2.44, 0.90), (-2.0, 0.975), (-1.43, 0.995), (-0.8, 0.965), (0.8, 0.965), (1.43, 0.995), (2.42, 0.94)],
    roof_width=[(-2.44, 0.87), (-1.7, 0.90), (-1.05, 0.84), (-0.52, 0.775), (2.0, 0.77), (2.42, 0.78)],
    arches=((-1.43, 0.41, 0.48), (1.43, 0.41, 0.48)),
    windows=[(-0.98, -0.55, 0.16, 0.16), (0.27, 0.27, 1.15, 1.15), (1.27, 1.27, 1.95, 2.12)],
    screen=(-1.03, -0.52), rear_screen=None, floating_roof=None,
    tail_window=[(-0.60, 1.36), (0.60, 1.36), (0.62, 1.42), (0.58, 1.70), (0.53, 1.75), (-0.53, 1.75), (-0.58, 1.70), (-0.62, 1.42)],
    face_front=[(0.5, 0.14), (0.75, 0.0), (1.1, 0.02), (1.25, 0.10)], front_reach=0.4,
    face_rear=[(0.6, 0.03), (1.3, 0.0), (1.9, 0.12)], rear_reach=0.4,
    end_round=(0.17, 0.10), bow=(0.10, 0.04), side_round=0.08, top_round=0.12, crown=0.03, tumble=0.05, shoulder=0.12,
    step=0.75, gap_min=0.14, arch_samples=4, arch_points=9, cladding=3, arch_width=0.13,
    creases={1: 0.6, 3: 0.65, 5: 0.75, 6: 0.7, 7: 0.7, 9: 0.65, 10: 0.55}, end_crease=0.55,
    gaps=[[(-0.99, 0.66), (-0.99, 1.19), (-0.94, 1.23)], [(0.22, 0.66), (0.22, 1.26)], [(1.02, 0.86), (1.14, 1.26)], [(1.02, 0.86), (0.90, 0.66), (-0.99, 0.66)]],
    handles=[(0.0, 1.09), (0.93, 1.10)], handle_tag="alloy", belt_trim="alloy",
    cabin=(-0.92, 2.2), dash=-0.78, mirror=(-0.88, 1.31), mirror_tag="paint",
    people=[(0.44, 0.92, -0.05, "driver", 33), (-0.44, 0.92, -0.05, "p", 4)],
    wipers=((0.68, -0.99, 0.08, -0.86), (0.02, -1.0, -0.60, -0.87)),
    plate_front=0.82, plate_rear=0.90, lamp_at=(0.72, 1.04),
    front=big_front, rear=big_rear, extra=big_extra, far=big_far,
)


def suv_4x4(lod):
    return car(lod, BIG)[0]


# ---------------------------------------------------------------- Duara compact hatch

def compact_front(m, b):
    lod = b.lod
    b.lamp("front", [(0.34, 0.74), (0.56, 0.755), (0.75, 0.80)], [(0.36, 0.695), (0.56, 0.69), (0.74, 0.735)], "light_front",
           guides=((0.16, 0.014, "drl"), (0.66, 0.026, "main")), n=9)
    intake(b, "front", [(-0.30, 0.74), (0.30, 0.74)], [(-0.22, 0.66), (0.22, 0.66)], bars=1)
    intake(b, "front", [(-0.56, 0.56), (0.56, 0.56)], [(-0.44, 0.30), (0.44, 0.30)], bars=3)
    turn_strip(b, "front", [(0.54, 0.655), (0.72, 0.69)], [(0.54, 0.63), (0.71, 0.665)])
    if lod == 0:
        modern.emblem(b, "front", "duara", 0.0, 0.79, 0.09, 0.014)
        b.line("top", [(0.62, -1.90), (0.66, -1.5), (0.72, -0.98)], 0.008)


def compact_rear(m, b):
    lod = b.lod
    b.lamp("back", [(0.34, 0.985), (0.55, 0.99), (0.75, 1.0)], [(0.36, 0.935), (0.55, 0.92), (0.74, 0.90)], "light_brake",
           guides=((0.25, 0.018, "main"), (0.7, 0.028, "main")), n=8)
    turn_strip(b, "back", [(0.52, 0.66), (0.74, 0.67)], [(0.53, 0.625), (0.72, 0.635)])
    intake(b, "back", [(-0.56, 0.54), (0.56, 0.54)], [(-0.46, 0.36), (0.46, 0.36)])
    if lod == 0:
        modern.emblem(b, "back", "duara", 0.0, 0.97, 0.09, 0.016)
        b.line("back", [(-0.62, 0.72), (0.62, 0.72)], 0.008, sides=(1,))


def compact_spoiler(m, b):
    mat, tex = look("gloss")
    rings = []
    for x in (-0.56, -0.3, 0.3, 0.56):
        p, _ = b.hit("top", x, 1.40)
        rings.append([V(x, p.y - 0.035, 1.34), V(x, p.y + 0.012, 1.42), V(x, p.y - 0.02, 1.64), V(x, p.y - 0.045, 1.56)])
    m.rings(rings, mat, tex)


def compact_far(m, b):
    block(m, (0, 0.96, b.z1), (1.3, 0.05, 0.02), "light_brake")


COMPACT = dict(
    index=4, z0=-2.16, z1=2.12, radius=0.33, axles=(-1.33, 1.33), half_width=0.90, roof=1.47, pivot=0.9,
    top=[(-2.16, 0.74), (-2.0, 0.83), (-1.5, 0.93), (-0.95, 1.0), (-0.72, 1.14), (-0.22, 1.40), (0.25, 1.47), (0.8, 1.465), (1.35, 1.40), (1.8, 1.24), (2.12, 1.02)],
    belt=[(-2.16, 0.70), (-1.5, 0.86), (-0.9, 0.92), (0.4, 0.96), (1.4, 1.04), (2.12, 0.98)],
    sill=[(-2.16, 0.30), (-1.8, 0.21), (1.7, 0.23), (2.12, 0.40)],
    width=[(-2.16, 0.78), (-1.75, 0.88), (-1.33, 0.902), (-0.5, 0.882), (0.7, 0.882), (1.33, 0.902), (2.12, 0.81)],
    roof_width=[(-2.16, 0.76), (-1.6, 0.815), (-0.95, 0.75), (-0.22, 0.60), (1.2, 0.585), (2.12, 0.66)],
    arches=((-1.33, 0.33, 0.38), (1.33, 0.33, 0.38)),
    windows=[(-0.88, -0.22, 0.32, 0.33), (0.41, 0.41, 0.98, 1.08), (1.18, 1.18, 1.34, 1.66)],
    screen=(-0.94, -0.20), rear_screen=(1.55, 2.02), floating_roof=(1.4, 1.75),
    face_front=[(0.25, 0.10), (0.5, 0.0), (0.7, 0.02), (0.85, 0.11)], front_reach=0.5,
    face_rear=[(0.4, 0.09), (0.7, 0.0), (1.0, 0.03), (1.2, 0.12)], rear_reach=0.45,
    end_round=(0.24, 0.17), bow=(0.18, 0.09), side_round=0.09, top_round=0.1, crown=0.035, tumble=0.075, shoulder=0.12,
    step=0.42, gap_min=0.09, arch_samples=6, creases={1: 0.6, 3: 0.55, 5: 0.75, 6: 0.65, 7: 0.7, 9: 0.55, 10: 0.4}, end_crease=0.4,
    gaps=[[(-0.90, 0.38), (-0.90, 0.90), (-0.85, 0.94)], [(0.36, 0.38), (0.36, 0.97)], [(1.06, 0.55), (1.16, 1.03)], [(1.06, 0.55), (0.90, 0.38), (-0.90, 0.38)]],
    handles=[(0.14, 0.83), (0.92, 0.86)],
    cabin=(-0.82, 1.55), dash=-0.70, mirror=(-0.76, 0.99),
    people=[(0.40, 0.54, 0.05, "driver", 58), (-0.40, 0.54, 0.05, "p", 72)],
    wipers=((0.60, -0.87, 0.06, -0.72), (0.0, -0.88, -0.54, -0.74)),
    plate_front=0.46, plate_rear=0.80, lamp_at=(0.56, 0.72), arch_width=0.045, arch_tag="gloss",
    front=compact_front, rear=compact_rear, extra=compact_spoiler, far=compact_far,
)


def hatch_new(lod):
    return car(lod, COMPACT)[0]


# ---------------------------------------------------------------- Duara hybrid saloon

def sedan_front(m, b):
    lod = b.lod
    # one thin blade of light each side, meeting a low wide mouth
    b.lamp("front", [(0.24, 0.715), (0.52, 0.725), (0.77, 0.765)], [(0.26, 0.68), (0.52, 0.675), (0.76, 0.71)], "light_front",
           guides=((0.18, 0.012, "drl"), (0.68, 0.02, "main")), n=10)
    turn_strip(b, "front", [(0.56, 0.645), (0.76, 0.675)], [(0.56, 0.62), (0.75, 0.65)])
    intake(b, "front", [(-0.62, 0.56), (0.62, 0.56)], [(-0.46, 0.30), (0.46, 0.30)], bars=5)
    full_bar(b, "front", [(-0.22, 0.705), (0.22, 0.705)], "alloy", 0.016, 0.008)
    if lod == 0:
        b.line("front", [(-0.46, 0.285), (0.46, 0.285)], 0.02, "alloy", 0.012, sides=(1,))
        modern.emblem(b, "front", "duara", 0.0, 0.765, 0.085, 0.014)
        b.line("top", [(0.60, -2.12), (0.66, -1.6), (0.73, -1.02)], 0.008)


def sedan_rear(m, b):
    lod = b.lod
    full_bar(b, "back", [(-0.74, 0.94), (-0.4, 0.955), (0.4, 0.955), (0.74, 0.94)], "light_brake", 0.022, 0.012)
    b.band("back", [(0.48, 0.91), (0.74, 0.90)], [(0.52, 0.86), (0.72, 0.855)], "light_brake", 0.012, n=4 if lod == 0 else 2)
    turn_strip(b, "back", [(0.52, 0.60), (0.74, 0.61)], [(0.53, 0.565), (0.72, 0.575)])
    b.band("side", [(2.10, 0.965), (2.34, 0.975)], [(2.14, 0.92), (2.34, 0.90)], "light_brake", 0.012, n=4 if lod == 0 else 2)
    intake(b, "back", [(-0.60, 0.50), (0.60, 0.50)], [(-0.50, 0.32), (0.50, 0.32)])
    if lod == 0:
        modern.emblem(b, "back", "duara", 0.0, 1.02, 0.09, 0.016)
        b.line("back", [(-0.62, 0.33), (-0.40, 0.33)], 0.035, "alloy", 0.014)


def sedan_far(m, b):
    block(m, (0, 0.95, b.z1), (1.3, 0.05, 0.02), "light_brake")


SEDAN = dict(
    index=5, z0=-2.37, z1=2.39, radius=0.34, axles=(-1.41, 1.41), half_width=0.92, roof=1.45, pivot=0.9,
    top=[(-2.37, 0.71), (-2.2, 0.80), (-1.7, 0.90), (-1.02, 0.99), (-0.78, 1.13), (-0.18, 1.40), (0.35, 1.455), (0.75, 1.44), (1.2, 1.34), (1.72, 1.13), (2.15, 1.085), (2.39, 1.04)],
    belt=[(-2.37, 0.67), (-1.6, 0.85), (-0.9, 0.91), (0.6, 0.95), (1.6, 1.01), (2.39, 0.96)],
    sill=[(-2.37, 0.29), (-2.0, 0.20), (1.95, 0.22), (2.39, 0.40)],
    width=[(-2.37, 0.78), (-1.9, 0.895), (-1.41, 0.922), (-0.6, 0.90), (0.8, 0.90), (1.41, 0.92), (2.39, 0.83)],
    roof_width=[(-2.37, 0.76), (-1.7, 0.835), (-1.02, 0.77), (-0.18, 0.60), (0.9, 0.575), (1.72, 0.70), (2.39, 0.72)],
    arches=((-1.41, 0.34, 0.39), (1.41, 0.34, 0.39)),
    windows=[(-0.95, -0.20, 0.33, 0.33), (0.42, 0.42, 0.95, 1.40)],
    screen=(-1.01, -0.16), rear_screen=(1.05, 1.68),
    face_front=[(0.25, 0.10), (0.5, 0.0), (0.68, 0.02), (0.82, 0.12)], front_reach=0.55,
    face_rear=[(0.35, 0.10), (0.7, 0.0), (0.95, 0.01), (1.1, 0.07)], rear_reach=0.45,
    end_round=(0.25, 0.18), bow=(0.20, 0.10), side_round=0.09, top_round=0.09, crown=0.035, tumble=0.08, shoulder=0.11,
    step=0.42, gap_min=0.09, arch_samples=6, creases={1: 0.6, 3: 0.55, 5: 0.75, 6: 0.65, 7: 0.7, 9: 0.55, 10: 0.4}, end_crease=0.4,
    gaps=[[(-0.97, 0.37), (-0.97, 0.89), (-0.91, 0.93)], [(0.375, 0.37), (0.375, 0.96)], [(1.22, 0.70), (1.42, 1.0)], [(1.22, 0.70), (0.99, 0.37), (-0.97, 0.37)]],
    handles=[(0.14, 0.82), (1.04, 0.85)],
    cabin=(-0.90, 1.35), dash=-0.76, mirror=(-0.82, 0.98),
    people=[(0.40, 0.52, 0.05, "driver", 64), (-0.38, 0.54, 0.85, "p", 19)], apart=True,
    wipers=((0.60, -0.95, 0.06, -0.78), (0.0, -0.96, -0.54, -0.80)),
    plate_front=0.43, plate_rear=0.74, lamp_at=(0.55, 0.70), arch_width=0.035, arch_tag="gloss",
    front=sedan_front, rear=sedan_rear, far=sedan_far,
)


def saloon_new(lod):
    return car(lod, SEDAN)[0]


# ---------------------------------------------------------------- Duara double cab

BED0, BED1, BED_W = 0.755, 2.72, 0.94


def pickup_front(m, b):
    lod = b.lod
    # a wide dark mouth, two thin daylight blades above and the main lamps tucked below them
    intake(b, "front", [(-0.56, 1.10), (0.56, 1.10)], [(-0.40, 0.72), (0.40, 0.72)], bars=3, bar_tag="gunmetal")
    b.lamp("front", [(0.53, 1.12), (0.66, 1.13), (0.76, 1.12)], [(0.53, 1.07), (0.66, 1.075), (0.76, 1.07)], "light_front",
           guides=((0.5, 0.022, "drl"),))
    b.lamp("front", [(0.58, 0.99), (0.76, 1.0)], [(0.60, 0.90), (0.75, 0.91)], "light_front", guides=((0.5, 0.04, "main"),))
    turn_strip(b, "front", [(0.59, 0.865), (0.75, 0.875)], [(0.60, 0.83), (0.74, 0.84)])
    intake(b, "front", [(-0.66, 0.66), (0.66, 0.66)], [(-0.52, 0.52), (0.52, 0.52)])
    if lod == 0:
        b.line("front", [(-0.54, 1.095), (0.54, 1.095)], 0.035, "gunmetal", 0.02, sides=(1,))
        modern.emblem(b, "front", "duara", 0.0, 0.975, 0.14, 0.032, pad=True)


def pickup_rear(m, b):
    pass


def bed(m, b):
    """The open load bed, its tailgate and lamps, and the sports bar behind the cab."""
    lod = b.lod
    n = {0: 14, 1: 6, 2: 2}[lod]
    az, ay, r = 1.60, 0.40, 0.47

    def floor_of(z):
        return ay + math.sqrt(r * r - (z - az) ** 2) if abs(z - az) < r else -1.0

    zs = {BED0 + (BED1 - BED0) * i / n for i in range(n + 1)} | ({az - r, az - r * 0.7, az, az + r * 0.7, az + r} if lod < 2 else set())
    corner = 0.09
    if lod < 2:
        zs |= {BED1 - corner * t for t in (1.0, 0.6, 0.25, 0.0)} | {BED0 + corner * 0.4}
    zs = sorted(zs)
    paint_of, black, inner_of = look("paint"), look("gloss"), look("lower")

    def inset(z):
        d = BED1 - z
        return corner - math.sqrt(max(0.0, corner * corner - (corner - d) ** 2)) if d < corner else 0.0

    for side in (1, -1):
        rows = []
        for z in zs:
            low = max(0.50 if z < 2.0 else 0.68, floor_of(z))
            w = BED_W - inset(z)
            floor = max(0.84, low)
            rows.append([V(side * (w - 0.03), low, z), V(side * w, max(low + 0.02, 0.80), z), V(side * (w + 0.002), 1.08, z),
                         V(side * (w - 0.012), 1.19, z), V(side * (w - 0.032), 1.232, z), V(side * (w - 0.065), 1.25, z),
                         V(side * (w - 0.10), 1.243, z), V(side * (w - 0.122), 1.21, z), V(side * (w - 0.122), floor, z),
                         V(0.0, floor if floor_of(z) < 0 else 0.90, z)])
        looks = (paint_of,) * 5 + (black,) * 2 + (inner_of,) * 2
        for p, q in zip(rows, rows[1:]):
            for j, (mat, tex) in enumerate(looks):
                if lod == 2:
                    mat, tex = paint_of
                out = V(side, 0.25 + 0.3 * j, 0) if j < 6 else (V(-side, 0.4, 0) if j < 8 else V(0, 1, 0))
                m.quad(p[j], p[j + 1], q[j + 1], q[j], mat, tex, out=out)
        for row, facing in ((rows[0], -1), (rows[-1], 1)):
            m.face([m.v(row[i]) for i in (0, 1, 2, 3, 4, 5, 6, 7, 8)], *paint_of, out=V(0, 0, facing))
        if lod == 0:
            # the arch flare and the step
            pts = [V(side * (BED_W + 0.005), ay + math.sin(math.pi * i / 10) * (r + 0.035), az - math.cos(math.pi * i / 10) * (r + 0.035)) for i in range(11)]
            tube(m, pts, 0.035, 5, "lower")
    block(m, (0, 1.035, BED1 - 0.04), (1.66, 0.43, 0.075), "paint", r=0.035, lod=lod)
    block(m, (0, 1.03, BED0 + 0.02), (1.70, 0.40, 0.05), "paint")
    if lod == 2:
        block(m, (0, 1.14, BED1), (1.5, 0.08, 0.02), "light_brake")
        return
    block(m, (0, 1.14, BED1 + 0.002), (0.34, 0.05, 0.02), "gloss", r=0.008, lod=lod)
    block(m, (0, 0.56, BED1 + 0.01), (1.80, 0.13, 0.14), "gunmetal", r=0.04, lod=lod)
    parts.plate(m, (0, 0.92, BED1 + 0.012), 1, 7, True)
    for side in (1, -1):
        x = side * 0.875
        block(m, (x, 1.00, BED1 - 0.02), (0.14, 0.40, 0.05), "gloss", r=0.02, lod=lod)
        for y, h in ((1.10, 0.14), (0.95, 0.10)):
            parts.lens(m, (x, y, BED1 + 0.005), 1, 0.09, h, "light_brake", atlas.BRAKE, depth=0.02, bezel=False, n=8 if lod == 0 else 4)
        parts.lens(m, (x, 0.85, BED1 + 0.005), 1, 0.09, 0.06, "light_turn_R" if side > 0 else "light_turn_L", atlas.AMBER, depth=0.02, bezel=False, n=8 if lod == 0 else 4)
        # the sports bar: thick, swept back from the bed rails up to the roof line
        tube(m, [V(side * 0.86, 1.19, 1.50), V(side * 0.82, 1.55, 1.14), V(side * 0.72, 1.82, 0.93), V(side * 0.55, 1.85, 0.90)],
             0.05, 7 if lod == 0 else 4, "black")
        tube(m, [V(side * 0.86, 1.19, 1.02), V(side * 0.80, 1.66, 0.98)], 0.035, 6 if lod == 0 else 3, "black")
    tube(m, [V(-0.55, 1.85, 0.90), V(0.55, 1.85, 0.90)], 0.05, 7 if lod == 0 else 4, "black")
    if lod == 0:
        block(m, (0, 1.852, 0.90), (0.3, 0.05, 0.06), "light_brake", r=0.012)
    # side steps and the chassis under the bed
    for side in (1, -1):
        tube(m, [V(side * 0.90, 0.47, -1.08), V(side * 0.97, 0.43, -0.95), V(side * 0.97, 0.43, 0.95), V(side * 0.90, 0.47, 1.08)],
             0.055, 7 if lod == 0 else 4, "gunmetal", True)
        block(m, (side * 0.45, 0.55, 1.6), (0.1, 0.16, 2.3), "black")


def pickup_extra(m, b):
    bed(m, b)


def pickup_far(m, b):
    bed(m, b)


DOUBLE = dict(
    index=7, z0=-2.55, z1=0.76, radius=0.40, axles=(-1.60, 1.60), half_width=0.945, roof=1.84, pivot=1.1,
    top=[(-2.55, 1.10), (-2.38, 1.21), (-1.75, 1.29), (-1.22, 1.33), (-1.0, 1.50), (-0.66, 1.79), (-0.25, 1.85), (0.55, 1.84), (0.76, 1.78)],
    belt=[(-2.55, 1.03), (-1.75, 1.16), (-1.15, 1.22), (0.76, 1.26)],
    sill=[(-2.55, 0.56), (-2.2, 0.47), (0.76, 0.50)],
    width=[(-2.55, 0.86), (-2.1, 0.93), (-1.6, 0.95), (-1.0, 0.925), (0.76, 0.925)],
    roof_width=[(-2.55, 0.83), (-1.8, 0.86), (-1.2, 0.80), (-0.66, 0.735), (0.76, 0.735)],
    arches=((-1.60, 0.40, 0.47),),
    windows=[(-1.13, -0.68, -0.14, -0.14), (-0.04, -0.04, 0.58, 0.60)],
    screen=(-1.18, -0.66), rear_screen=None,
    tail_window=[(-0.56, 1.34), (0.56, 1.34), (0.58, 1.38), (0.54, 1.66), (0.50, 1.69), (-0.50, 1.69), (-0.54, 1.66), (-0.58, 1.38)],
    face_front=[(0.55, 0.13), (0.8, 0.0), (1.12, 0.02), (1.25, 0.10)], front_reach=0.4,
    end_round=(0.17, 0.05), bow=(0.11, 0.0), side_round=0.08, top_round=0.11, crown=0.03, tumble=0.055, shoulder=0.12,
    step=0.45, gap_min=0.09, arch_samples=6, cladding=3, arch_width=0.12,
    creases={1: 0.6, 3: 0.65, 5: 0.75, 6: 0.7, 7: 0.7, 9: 0.6, 10: 0.5}, end_crease=0.3,
    gaps=[[(-1.14, 0.66), (-1.14, 1.19), (-1.09, 1.23)], [(-0.09, 0.66), (-0.09, 1.25)], [(0.68, 0.66), (0.68, 1.25)], [(-1.14, 0.66), (0.68, 0.66)]],
    handles=[(-0.30, 1.10), (0.50, 1.11)],
    cabin=(-1.05, 0.70), dash=-0.92, mirror=(-1.02, 1.31), mirror_tag="paint",
    people=[(0.42, 0.90, -0.30, "driver", 17), (-0.42, 0.90, -0.30, "p", 6)], apart=True,
    wipers=((0.62, -1.13, 0.08, -1.0), (0.02, -1.14, -0.56, -1.01)),
    plate_front=0.80, plate_rear=None, lamp_at=(0.70, 1.0),
    front=pickup_front, rear=pickup_rear, extra=pickup_extra, far=pickup_far,
)


def pickup_new(lod):
    return car(lod, DOUBLE)[0]


VEHICLES = {
    "suv_ev": (suv_ev, meta_car(SUV, 4.54, 1.90, 1.68, 2050, 1.64, 0.26, 0.31, "aero")),
    "hatch_ev": (hatch_ev, meta_car(CITY, 3.75, 1.74, 1.56, 1350, 1.52, 0.21, 0.245, "aero")),
    "pickup_new": (pickup_new, dict(meta_car(DOUBLE, 5.30, 1.89, 1.90, 2100, 1.66, 0.28, 0.27, "spoke6", [0.6, 0.45, 2.75]))),
    "suv_4x4": (suv_4x4, meta_car(BIG, 4.95, 1.98, 1.98, 2500, 1.70, 0.29, 0.28, "spoke6", [0.62, 0.45, 2.45])),
    "hatch_new": (hatch_new, meta_car(COMPACT, 4.28, 1.80, 1.47, 1300, 1.58, 0.23, 0.25, "multi", [0.55, 0.28, 2.1])),
    "saloon_new": (saloon_new, meta_car(SEDAN, 4.75, 1.84, 1.45, 1500, 1.60, 0.23, 0.26, "spoke5", [0.55, 0.27, 2.35])),
}
