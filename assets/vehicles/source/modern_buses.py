"""2020s public service vehicles: the tall-roof matatu van, the high-deck coach and the electric city bus."""
import math

import atlas
import modern
import parts
from kit import Mesh, V, sw, table
from modern import Body, look
from modern_cars import block, car, car_style, full_bar, intake, meta_car, turn_strip, tube


# ---------------------------------------------------------------- 14-seat matatu

def van_graphics(b):
    """Our own artwork: sharp speed blades, a sunburst of chevrons and Swahili lettering."""
    lod = b.lod
    for side in (1, -1):
        one = (side,)
        b.band("side", [(-1.95, 0.86), (-0.6, 1.10), (1.0, 1.20), (2.66, 1.62)], [(-1.95, 0.80), (-0.6, 0.70), (1.0, 0.70), (2.66, 0.98)], "magenta", 0.004, sides=one)
        b.band("side", [(-1.3, 0.70), (0.2, 0.66), (1.6, 0.74), (2.66, 0.98)], [(-1.3, 0.66), (0.2, 0.50), (1.6, 0.50), (2.66, 0.62)], "cyan", 0.006, sides=one)
        b.line("side", [(-2.2, 0.98), (-0.6, 1.16), (1.0, 1.27), (2.68, 1.74)], 0.05, "lime", 0.008, sides=one)
        if lod < 2:
            for i in range(3):
                z = 0.85 + i * 0.42
                b.band("side", [(z + 0.30, 1.19), (z + 0.45, 1.19)], [(z, 0.74), (z + 0.15, 0.74)], "orange" if i % 2 else "lime", 0.009, sides=one)
        if lod == 0:
            modern.lettering(b, side, "SAFARI NJEMA", -0.25, 0.93, 0.16, "white", 0.012)
            modern.lettering(b, side, "BLESSED", 0.2, 2.20, 0.17, "magenta", 0.008, weight=0.19, solid=True)
            b.line("side", [(-1.0, 2.07), (2.4, 2.07)], 0.035, "cyan", 0.008, sides=one)


def van_front(m, b):
    lod = b.lod
    b.lamp("front", [(0.46, 1.10), (0.66, 1.14), (0.84, 1.22)], [(0.50, 0.95), (0.68, 0.94), (0.83, 0.99)], "light_front",
           guides=((0.18, 0.022, "drl"), (0.66, 0.045, "main")))
    turn_strip(b, "front", [(0.62, 0.91), (0.83, 0.945)], [(0.62, 0.865), (0.82, 0.90)])
    intake(b, "front", [(-0.44, 1.12), (0.44, 1.12)], [(-0.38, 0.86), (0.38, 0.86)], bars=2, bar_tag="alloy")
    intake(b, "front", [(-0.66, 0.66), (0.66, 0.66)], [(-0.54, 0.46), (0.54, 0.46)], bars=1)
    b.band("front", [(-0.86, 0.80), (0.86, 0.80)], [(-0.86, 0.72), (0.86, 0.72)], "magenta", 0.006, sides=(1,))
    if lod == 0:
        modern.emblem(b, "front", "duara", 0.0, 0.99, 0.15, 0.034, pad=True)
        modern.lettering(b, 1, "KARIBU", 0.0, 1.23, 0.09, "cyan", 0.014, view="front")


def van_rear(m, b):
    lod = b.lod
    b.lamp("back", [(0.70, 1.55), (0.80, 1.53)], [(0.70, 0.88), (0.80, 0.86)], "light_brake", guides=((0.2, 0.025, "main"), (0.7, 0.035, "main")))
    turn_strip(b, "back", [(0.70, 0.83), (0.80, 0.815)], [(0.70, 0.73), (0.79, 0.715)])
    b.band("back", [(-0.66, 0.90), (0.66, 0.90)], [(-0.66, 0.72), (0.66, 0.72)], "magenta", 0.005, sides=(1,))
    if lod == 0:
        modern.lettering(b, 1, "ASANTE", 0.0, 1.24, 0.13, "cyan", 0.012, view="back")
        modern.lettering(b, 1, "NO HURRY", 0.0, 0.81, 0.10, "white", 0.014, view="back")
        b.line("back", [(-0.62, 0.58), (-0.64, 1.60)], 0.009, sides=(1,))
        b.line("back", [(0.62, 0.58), (0.64, 1.60)], 0.009, sides=(1,))
        b.line("back", [(0.0, 1.50), (0.0, 1.58)], 0.04, "alloy", 0.012, sides=(1,))


def van_extra(m, b):
    lod = b.lod
    van_graphics(b)
    # an air unit and marker lamps on the tall roof
    block(m, (0, 2.50, 0.45), (1.15, 0.10, 1.30), "white", r=0.045, lod=lod)
    if lod == 0:
        for x in (-0.55, -0.3, 0.3, 0.55):
            p, _ = b.hit("front", x, 2.30)
            block(m, (x, 2.30, p.z - 0.004), (0.11, 0.035, 0.025), "orange", r=0.01)
        # the sliding door runs on a rail along the kerb side
        b.line("side", [(-0.55, 1.30), (1.55, 1.30)], 0.045, "gloss", 0.006, sides=(-1,))
        for side in (1, -1):
            block(m, (side * 0.82, 0.30, 1.95), (0.26, 0.30, 0.02), "black")
    block(m, (0, 0.50, b.z1 - 0.10), (1.6, 0.14, 0.14), "black", r=0.05, lod=lod)


def van_far(m, b):
    for side in (1, -1):
        m.quad((side * 0.985, 0.72, -1.6), (side * 0.985, 0.72, 2.6), (side * 0.985, 1.30, 2.6), (side * 0.985, 1.12, -1.6), "art", modern.flat("magenta"), out=V(side, 0, 0))
    block(m, (0, 1.4, b.z1), (1.5, 0.08, 0.02), "light_brake")


VAN = dict(
    index=6, art=True, z0=-2.68, z1=2.72, radius=0.36, axles=(-1.665, 1.665), half_width=0.975, roof=2.46, pivot=1.3,
    top=[(-2.68, 1.10), (-2.50, 1.30), (-2.15, 1.42), (-1.85, 1.75), (-1.45, 2.18), (-1.05, 2.40), (-0.5, 2.46), (2.4, 2.45), (2.62, 2.38), (2.72, 2.22)],
    belt=[(-2.68, 1.00), (-2.15, 1.28), (-1.6, 1.34), (2.72, 1.36)],
    gtop=2.0,
    sill=[(-2.68, 0.50), (-2.35, 0.40), (2.4, 0.42), (2.72, 0.52)],
    width=[(-2.68, 0.86), (-2.3, 0.955), (-1.68, 0.978), (-0.8, 0.97), (2.72, 0.955)],
    roof_width=[(-2.68, 0.82), (-2.15, 0.87), (-1.45, 0.85), (-0.8, 0.86), (2.72, 0.85)],
    arches=((-1.665, 0.36, 0.43), (1.665, 0.36, 0.43)),
    windows=[(-1.95, -1.45, -0.72, -0.72), (-0.60, -0.60, 0.42, 0.42), (0.54, 0.54, 1.46, 1.46), (1.58, 1.58, 2.40, 2.40)],
    screen=(-2.12, -1.30), rear_screen=None,
    tail_window=[(-0.66, 1.62), (0.66, 1.62), (0.70, 1.68), (0.66, 2.10), (0.58, 2.16), (-0.58, 2.16), (-0.66, 2.10), (-0.70, 1.68)],
    face_front=[(0.45, 0.12), (0.75, 0.0), (1.0, 0.02), (1.2, 0.10)], front_reach=0.4,
    face_rear=[(0.5, 0.06), (1.0, 0.0), (1.8, 0.02), (2.4, 0.10)], rear_reach=0.35,
    end_round=(0.2, 0.09), bow=(0.15, 0.035), side_round=0.09, top_round=0.20, crown=0.035, tumble=0.04, shoulder=0.14,
    step=0.9, gap_min=0.14, arch_samples=4, arch_points=8, cladding=3, arch_width=0.07,
    creases={1: 0.5, 3: 0.55, 5: 0.65, 6: 0.6, 7: 0.6, 9: 0.5, 10: 0.3}, end_crease=0.3,
    gaps=[[(-1.92, 0.55), (-1.92, 1.28), (-1.86, 1.34)], [(-0.66, 0.55), (-0.66, 2.05)], [(0.48, 0.55), (0.48, 1.34)]],
    handles=[(-0.86, 1.22), (-0.46, 1.22)],
    cabin=(-1.80, 2.4), dash=-1.72, mirror=(-1.90, 1.42), mirror_tag="gloss",
    people=[(0.50, 1.08, -1.15, "driver", 11), (-0.5, 1.08, -1.15, "p", 25), (-0.45, 1.1, -0.1, "p", 2), (0.45, 1.1, -0.1, "p", 33),
            (0.45, 1.1, 0.9, "p", 14), (-0.45, 1.1, 1.85, "p", 41), (0.45, 1.1, 1.85, "p", 7)],
    wipers=((0.70, -2.08, 0.10, -1.85), (0.0, -2.10, -0.62, -1.88)),
    plate_front=0.75, plate_rear=1.02, lamp_at=(0.66, 1.05), arch_tag="gloss",
    front=van_front, rear=van_rear, extra=van_extra, far=van_far,
)


def matatu_new(lod):
    return car(lod, VAN)[0]


# ---------------------------------------------------------------- Twiga high-deck coach

# three made-up operators: name, destination, band colour, pinstripe colour, lettering colour and the
# upper and lower edge of the band as (z, y)
LIVERIES = (
    ("TWIGA EXPRESS", "MOMBASA", "orange", "gunmetal", "white",
     [(-5.6, 1.12), (-3.0, 1.22), (0.5, 1.30), (3.5, 1.55), (5.95, 1.90)], [(-5.6, 1.00), (-3.0, 0.92), (0.5, 0.92), (3.5, 1.05), (5.95, 1.45)]),
    ("UPEPO WA PWANI", "KISUMU", "cyan", "navy", "navy",
     [(-5.7, 1.36), (-3.6, 1.20), (-1.4, 1.38), (0.8, 1.22), (3.0, 1.40), (5.95, 1.62)], [(-5.7, 0.90), (-3.6, 0.82), (-1.4, 0.94), (0.8, 0.82), (3.0, 0.96), (5.95, 0.92)]),
    ("SAVANNA LINK", "NAKURU", "lime", "magenta", "navy",
     [(-5.7, 1.00), (-2.8, 1.30), (0.4, 1.32), (2.4, 1.36), (4.2, 1.78), (5.95, 1.95)], [(-5.7, 0.90), (-2.8, 0.90), (0.4, 0.90), (2.4, 0.90), (4.2, 0.95), (5.95, 0.95)]),
)


def coach_graphics(b, design):
    name, _, band, pin, ink, upper, lower = LIVERIES[design]
    for side in (1, -1):
        one = (side,)
        b.band("side", upper, lower, band, 0.005, sides=one)
        b.line("side", [(z, y + 0.18) for z, y in upper], 0.07, pin, 0.008, sides=one)
        if b.lod == 0:
            modern.lettering(b, side, name, -0.6, 1.11, 0.20, ink, 0.012)


def coach_front(m, b):
    lod = b.lod
    design = b.c.get("design", 0)
    b.lamp("front", [(0.56, 1.10), (0.88, 1.13), (1.12, 1.24)], [(0.60, 0.94), (0.88, 0.93), (1.10, 1.02)], "light_front",
           guides=((0.16, 0.028, "drl"), (0.64, 0.055, "main")))
    turn_strip(b, "front", [(0.72, 0.875), (1.08, 0.93)], [(0.72, 0.81), (1.06, 0.865)])
    intake(b, "front", [(-0.46, 1.10), (0.46, 1.10)], [(-0.36, 0.86), (0.36, 0.86)], bars=2, bar_tag="alloy")
    b.band("front", [(-0.95, 0.68), (0.95, 0.68)], [(-0.85, 0.50), (0.85, 0.50)], "under", 0.004, sides=(1,))
    # the destination board over the screen
    b.band("front", [(-0.72, 3.42), (0.72, 3.42)], [(-0.72, 3.22), (0.72, 3.22)], "under", 0.005, sides=(1,))
    if lod == 0:
        modern.lettering(b, 1, LIVERIES[design][1], 0.0, 3.32, 0.12, "orange", 0.008, view="front", solid=True)
        modern.emblem(b, "front", "twiga", 0.0, 1.30, 0.3, 0.02)


def coach_rear(m, b):
    lod = b.lod
    b.lamp("back", [(0.90, 1.55), (1.10, 1.52)], [(0.90, 0.95), (1.09, 0.92)], "light_brake", guides=((0.25, 0.04, "main"), (0.72, 0.055, "main")))
    turn_strip(b, "back", [(0.90, 0.87), (1.09, 0.84)], [(0.90, 0.75), (1.07, 0.72)])
    intake(b, "back", [(-0.70, 1.45), (0.70, 1.45)], [(-0.70, 0.95), (0.70, 0.95)], bars=5)
    full_bar(b, "back", [(-0.65, 3.30), (0.65, 3.30)], "light_brake", 0.04, 0.01)
    if lod == 0:
        modern.lettering(b, 1, "ASANTE", 0.0, 1.66, 0.18, "orange", 0.012, view="back")


def roof_unit(m, z0, z1, y, half, lod):
    """An air conditioner: a bevelled housing with intake grilles on top and along its sides."""
    mat, tex = look("white")
    m.rings([[V(-half, y, z), V(-half + 0.04, y + 0.09, z + dz), V(-half + 0.2, y + 0.16, z + dz), V(half - 0.2, y + 0.16, z + dz),
              V(half - 0.04, y + 0.09, z + dz), V(half, y, z)] for z, dz in ((z0, 0.22), (z1, -0.22))], mat, tex)
    if lod:
        return
    for cz in (z0 + 0.85, z1 - 0.85):
        block(m, (0, y + 0.166, cz), (1.1, 0.012, 0.9), "gunmetal")
        for i in range(6):
            block(m, (0, y + 0.176, cz - 0.36 + i * 0.145), (1.0, 0.012, 0.05), "black")
    for side in (1, -1):
        for i in range(8):
            block(m, (side * (half - 0.005), y + 0.045, z0 + 0.6 + i * 0.3), (0.03, 0.055, 0.18), "black")


def coach_extra(m, b):
    lod = b.lod
    coach_graphics(b, b.c.get("design", 0))
    roof_unit(m, -0.9, 2.5, 3.58, 0.9, lod)
    if lod == 0:
        block(m, (0, 3.66, -3.2), (0.9, 0.08, 0.9), "gunmetal", r=0.03)
        for side in (1, -1):
            # luggage bay doors
            for z in (-1.9, -0.3, 1.3):
                b.line("side", [(z, 0.55), (z, 0.90)], 0.012, sides=(side,))
                b.line("side", [(z + 0.65, 0.82), (z + 0.95, 0.82)], 0.035, "gloss", 0.006, sides=(side,))
        # the passenger door, on the kerb side
        b.line("side", [(-5.55, 0.55), (-5.55, 2.95), (-4.55, 2.95), (-4.55, 0.55)], 0.025, "gloss", 0.008, sides=(-1,))
    for side in (1, -1):
        # mirrors hung forward from the roof corners
        base, _ = b.hit("front", side * 1.10, 3.05)
        head = V(side * 1.40, 2.45, base.z - 0.42)
        tube(m, [base, V(side * 1.34, 3.05, base.z - 0.36), head + V(0, 0.22, 0)], 0.035, 6 if lod == 0 else 3, "gloss")
        modern.pod(m, head, (0.18, 0.46, 0.14), "gloss", lod)
    block(m, (0, 0.62, b.z1 - 0.06), (2.3, 0.2, 0.12), "gunmetal", r=0.05, lod=lod)


def coach_far(m, b):
    band = LIVERIES[b.c.get("design", 0)][2]
    for side in (1, -1):
        m.quad((side * 1.285, 0.95, -5.4), (side * 1.285, 0.95, 5.8), (side * 1.285, 1.45, 5.8), (side * 1.285, 1.15, -5.4), "trim", modern.flat(band), out=V(side, 0, 0))
    block(m, (0, 3.66, 0.8), (1.75, 0.13, 3.4), "white")
    block(m, (0, 1.3, b.z1), (2.0, 0.1, 0.02), "light_brake")


BAYS = [(-4.40, -4.40, -3.08, -3.08), (-2.98, -2.98, -1.62, -1.62), (-1.52, -1.52, -0.16, -0.16), (-0.06, -0.06, 1.30, 1.30),
        (1.40, 1.40, 2.76, 2.76), (2.86, 2.86, 4.22, 4.22), (4.32, 4.32, 5.20, 5.55)]

COACH = dict(
    bus=True, index=8, z0=-6.0, z1=6.02, radius=0.52, axles=(-3.2, 3.2), half_width=1.275, roof=3.60, pivot=1.9, step=1.3, gap_min=0.16, arch_samples=6, lining=1.6,
    top=[(-6.0, 3.30), (-5.7, 3.54), (-5.2, 3.60), (5.6, 3.60), (6.02, 3.42)],
    belt=[(-6.0, 1.55), (-5.2, 1.62), (-4.4, 1.95), (6.02, 2.0)],
    gtop=3.08,
    sill=[(-6.0, 0.55), (-5.6, 0.45), (5.6, 0.45), (6.02, 0.62)],
    width=[(-6.0, 1.20), (-5.5, 1.275), (6.02, 1.265)],
    roof_width=[(-6.0, 1.16), (-5.3, 1.19), (6.02, 1.18)],
    arches=((-3.2, 0.52, 0.62), (3.2, 0.52, 0.62)),
    windows=[(-5.45, -5.20, -4.50, -4.50)] + BAYS,
    screen=None, rear_screen=None, roof_from=-5.2,
    front_screen=[(-1.12, 1.55), (-0.4, 1.46), (0.4, 1.46), (1.12, 1.55), (1.14, 1.70), (1.10, 3.02), (0.98, 3.12), (-0.98, 3.12), (-1.10, 3.02), (-1.14, 1.70)],
    tail_window=[(-0.95, 2.25), (0.95, 2.25), (1.0, 2.32), (0.96, 3.00), (0.88, 3.08), (-0.88, 3.08), (-0.96, 3.00), (-1.0, 2.32)],
    face_front=[(0.7, 0.06), (1.2, 0.0), (1.6, 0.02), (3.1, 0.26), (3.6, 0.62)], front_reach=0.7,
    face_rear=[(0.8, 0.06), (1.4, 0.0), (3.0, 0.04), (3.6, 0.3)], rear_reach=0.4,
    end_round=(0.22, 0.14), bow=(0.22, 0.05), side_round=0.14, top_round=0.30, crown=0.04, tumble=0.035, shoulder=0.16,
    cladding=3, arch_width=0.10, arch_points=10,
    creases={1: 0.5, 3: 0.5, 5: 0.5, 6: 0.6, 7: 0.6, 9: 0.45, 10: 0.2}, end_crease=0.4,
    gaps=[], handles=[],
    cabin=(-5.45, 5.7), dash=-5.55, mirror=None,
    people=[(0.70, 1.55, -4.95, "driver", 71)] + [(x, 1.72, z, "p", 3) for z in (-3.6, -2.3, -1.0, 0.3, 1.6, 2.9, 4.2) for x in (-0.75, 0.75)],
    wipers=(), plate_front=0.80, plate_rear=0.80, lamp_at=(0.86, 1.03), arch_tag="gloss", belt_trim="gloss",
    front=coach_front, rear=coach_rear, extra=coach_extra, far=coach_far,
)


def coach_new(lod):
    return car(lod, COACH)[0]


def coach_upepo(lod):
    return car(lod, dict(COACH, design=1))[0]


def coach_savanna(lod):
    return car(lod, dict(COACH, design=2))[0]


def heavy_wheels(c, track, dual):
    a0, a1 = c["axles"]
    x = track / 2
    out = [dict(name="Wheel_FL", x=-x, z=a0, r=c["radius"], width=0.29, rim=0.34, style="truck"),
           dict(name="Wheel_FR", x=x, z=a0, r=c["radius"], width=0.29, rim=0.34, style="truck")]
    for name, sx in (("Wheel_RL", -1), ("Wheel_RR", 1)):
        out.append(dict(name=name, x=sx * (x - (0.15 if dual else 0.0)), z=a1, r=c["radius"], width=0.27, rim=0.34, style="truck", dual=dual))
    return out


# ---------------------------------------------------------------- Umeme electric city bus

def city_front_bus(m, b):
    lod = b.lod
    # a closed nose: one dark mask under the screen holding slim lamps, and a line of light
    b.band("front", [(-1.14, 1.06), (1.14, 1.06)], [(-1.06, 0.74), (1.06, 0.74)], "gloss", 0.005, sides=(1,))
    b.lamp("front", [(0.62, 0.99), (1.00, 1.01)], [(0.63, 0.90), (0.99, 0.91)], "light_front", guides=((0.5, 0.035, "main"),))
    full_bar(b, "front", [(-0.56, 0.99), (0.56, 0.99)], "drl", 0.028, 0.008)
    turn_strip(b, "front", [(0.66, 0.84), (0.98, 0.85)], [(0.66, 0.79), (0.96, 0.80)])
    b.band("front", [(-0.80, 3.00), (0.80, 3.00)], [(-0.80, 2.76), (0.80, 2.76)], "under", 0.005, sides=(1,))
    if lod == 0:
        modern.lettering(b, 1, "46 KAWANGWARE", 0.0, 2.88, 0.11, "lime", 0.008, view="front", solid=True)
        modern.emblem(b, "front", "umeme", 0.0, 1.22, 0.24, 0.02)


def city_rear_bus(m, b):
    lod = b.lod
    b.lamp("back", [(0.92, 1.45), (1.08, 1.43)], [(0.92, 0.95), (1.07, 0.93)], "light_brake", guides=((0.25, 0.04, "main"), (0.72, 0.05, "main")))
    turn_strip(b, "back", [(0.92, 0.88), (1.07, 0.86)], [(0.92, 0.77), (1.05, 0.75)])
    full_bar(b, "back", [(-0.75, 2.85), (0.75, 2.85)], "light_brake", 0.035, 0.01)
    intake(b, "back", [(-0.68, 1.30), (0.68, 1.30)], [(-0.68, 0.75), (0.68, 0.75)], bars=4)
    if lod == 0:
        modern.lettering(b, 1, "100 ELECTRIC", 0.0, 1.55, 0.14, "lime", 0.008, view="back", solid=True)


def city_bus_graphics(b):
    for side in (1, -1):
        one = (side,)
        b.band("side", [(-5.1, 0.98), (2.2, 0.98), (3.6, 1.45), (5.1, 2.55)], [(-5.1, 0.70), (2.2, 0.70), (3.9, 0.70), (5.1, 0.70)], "lime", 0.005, sides=one)
        b.line("side", [(-5.2, 1.07), (2.15, 1.07), (3.55, 1.55), (5.1, 2.66)], 0.07, "cyan", 0.008, sides=one)
        if b.lod == 0:
            modern.lettering(b, side, "UMEME CITY", -0.8, 0.84, 0.18, "navy", 0.012)


def city_extra(m, b):
    lod = b.lod
    city_bus_graphics(b)
    # battery and air units behind a low fairing along the roof
    block(m, (0, 3.21, 0.2), (2.0, 0.24, 6.2), "white", r=0.11, lod=lod)
    block(m, (0, 3.21, -3.75), (1.5, 0.20, 1.0), "gunmetal", r=0.08, lod=lod)
    if lod == 0:
        for z in (-1.6, 0.2, 2.0):
            block(m, (0, 3.335, z), (1.5, 0.02, 1.2), "gunmetal")
        # two wide doors on the kerb side
        for z0 in (-4.75, -0.75):
            b.line("side", [(z0, 0.45), (z0, 2.55), (z0 + 1.25, 2.55), (z0 + 1.25, 0.45)], 0.05, "gloss", 0.01, sides=(-1,))
            b.line("side", [(z0 + 0.625, 0.45), (z0 + 0.625, 2.55)], 0.035, "gloss", 0.01, sides=(-1,))
    for side in (1, -1):
        base, _ = b.hit("front", side * 1.08, 2.62)
        head = V(side * 1.40, 2.20, base.z - 0.30)
        tube(m, [base, V(side * 1.32, 2.64, base.z - 0.26), head + V(0, 0.2, 0)], 0.035, 6 if lod == 0 else 3, "gloss")
        modern.pod(m, head, (0.17, 0.40, 0.13), "gloss", lod)
    block(m, (0, 0.55, b.z1 - 0.05), (2.3, 0.18, 0.1), "gunmetal", r=0.04, lod=lod)


def city_bus_far(m, b):
    for side in (1, -1):
        m.quad((side * 1.285, 0.70, -5.1), (side * 1.285, 0.70, 5.0), (side * 1.285, 1.05, 5.0), (side * 1.285, 1.05, -5.1), "trim", modern.flat("lime"), out=V(side, 0, 0))
    block(m, (0, 3.21, 0.2), (2.0, 0.24, 6.2), "white")


CITY_BUS = dict(
    bus=True, index=9, z0=-5.4, z1=5.4, radius=0.48, axles=(-2.8, 2.8), half_width=1.275, roof=3.10, pivot=1.8, step=1.3, gap_min=0.16, arch_samples=6, lining=1.6,
    top=[(-5.4, 2.92), (-5.0, 3.07), (-4.4, 3.10), (5.0, 3.10), (5.4, 2.95)],
    belt=[(-5.4, 1.10), (-4.6, 1.14), (-4.1, 1.30), (5.4, 1.34)],
    gtop=2.62,
    sill=[(-5.4, 0.44), (-5.0, 0.34), (5.0, 0.36), (5.4, 0.52)],
    width=[(-5.4, 1.20), (-4.9, 1.275), (5.4, 1.27)],
    roof_width=[(-5.4, 1.18), (-4.8, 1.20), (5.4, 1.19)],
    arches=((-2.8, 0.48, 0.57), (2.8, 0.48, 0.57)),
    windows=[(-4.95, -4.80, -3.62, -3.62), (-3.52, -3.52, -2.02, -2.02), (-1.92, -1.92, -0.42, -0.42), (-0.32, -0.32, 1.18, 1.18), (1.28, 1.28, 2.78, 2.78), (2.88, 2.88, 4.20, 4.60)],
    screen=None, rear_screen=None, roof_from=-4.6,
    front_screen=[(-1.14, 1.16), (1.14, 1.16), (1.16, 1.30), (1.13, 2.58), (1.02, 2.68), (-1.02, 2.68), (-1.13, 2.58), (-1.16, 1.30)],
    tail_window=[(-0.95, 1.85), (0.95, 1.85), (1.0, 1.92), (0.96, 2.52), (0.88, 2.60), (-0.88, 2.60), (-0.96, 2.52), (-1.0, 1.92)],
    face_front=[(0.6, 0.06), (1.0, 0.0), (1.2, 0.01), (2.7, 0.14), (3.1, 0.40)], front_reach=0.6,
    face_rear=[(0.6, 0.05), (1.2, 0.0), (2.6, 0.03), (3.1, 0.25)], rear_reach=0.4,
    end_round=(0.24, 0.16), bow=(0.16, 0.05), side_round=0.14, top_round=0.24, crown=0.03, tumble=0.035, shoulder=0.14,
    cladding=2, arch_width=0.09, arch_points=10,
    creases={1: 0.5, 3: 0.5, 5: 0.5, 6: 0.6, 7: 0.6, 9: 0.5, 10: 0.25}, end_crease=0.4,
    gaps=[], handles=[],
    cabin=(-4.9, 5.1), dash=-4.95, mirror=None,
    people=[(0.70, 1.15, -4.35, "driver", 45)] + [(x, 1.15, z, "p", 3) for z in (-2.6, -1.3, 0.0, 1.3, 2.6, 3.9) for x in (-0.75, 0.75)],
    wipers=(), plate_front=0.60, plate_rear=0.65, lamp_at=(0.81, 0.95), arch_tag="gloss", belt_trim="gloss",
    front=city_front_bus, rear=city_rear_bus, extra=city_extra, far=city_bus_far,
)


def bus_ev(lod):
    return car(lod, CITY_BUS)[0]


VEHICLES = {
    "bus_ev": (bus_ev, dict(meta_car(CITY_BUS, 10.9, 2.55, 3.34, 13000, 2.14, 0.3, 0.34, "truck"), wheels=heavy_wheels(CITY_BUS, 2.14, True))),
    "coach_upepo": (coach_upepo, dict(meta_car(COACH, 12.1, 2.55, 3.73, 14500, 2.14, 0.3, 0.34, "truck", [-0.85, 0.5, 6.0]), wheels=heavy_wheels(COACH, 2.14, True))),
    "coach_savanna": (coach_savanna, dict(meta_car(COACH, 12.1, 2.55, 3.73, 14500, 2.14, 0.3, 0.34, "truck", [-0.85, 0.5, 6.0]), wheels=heavy_wheels(COACH, 2.14, True))),
    "coach_new": (coach_new, dict(meta_car(COACH, 12.1, 2.55, 3.73, 14500, 2.14, 0.3, 0.34, "truck", [-0.85, 0.5, 6.0]), wheels=heavy_wheels(COACH, 2.14, True))),
    "matatu_new": (matatu_new, dict(meta_car(VAN, 5.40, 1.95, 2.55, 2800, 1.70, 0.23, 0.245, "multi", [-0.6, 0.38, 2.7]), main="art")),
}
