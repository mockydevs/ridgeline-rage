"""The Wing: four pairs of steel legs leaning out in a V, a thin roof that lifts toward the road,
a laser-cut wall behind and everything a stage has. Origin at the middle of the floor, +Z is the
road."""
import math

from mathutils import Matrix, Vector

import kit
import parts
from kit import V, X, Y, Z

HALF = 3.9  # of the roof, along the road
BACK, FRONT = -1.6, 1.75  # its edges
UNDER_BACK, UNDER_FRONT = 2.42, 2.78  # height of its underside at those edges
SLOPE = (UNDER_FRONT - UNDER_BACK) / (FRONT - BACK)
LEGS = (-3.3, -1.1, 1.1, 3.3)
WALL = -1.36  # z of the back panels
FOOT = -0.5


def under(z):
    """Height of the roof's underside."""
    return UNDER_BACK + (z - BACK) * SLOPE


def legs(model, xs=LEGS, trimmed=True):
    """trimmed: with the welds, flanges and gussets, which a longer roof cannot afford."""
    lod = model.lod
    for x in xs:
        for foot_z, top_z in ((FOOT + 0.07, 0.95), (FOOT - 0.07, -1.16)):
            a, b = V(x, 0.0, foot_z), V(x, under(top_z) - 0.06, top_z)
            kit.tube(model, [a, b], 0.057, "paint", 16 if trimmed else 12, name="leg")
            parts.solid_tube(model, a, b, 0.057) if lod == 0 else None
            if lod or not trimmed:
                continue
            way = (b - a).normalized()
            # the weld where the tube meets its plate
            ring = [a + way * 0.022 + (X * math.cos(t) + way.cross(X) * math.sin(t)) * 0.058
                    for t in [math.tau * k / 12 for k in range(12)]]
            kit.tube(model, ring, 0.007, "paint", 4, closed=True, name="weld")
            # a flange where it meets the rafter
            flange = a + way * ((b - a).length - 0.075)
            kit.cylinder(model, flange, way, 0.075, 0.016, "paint", segs=12, name="flange")
        if lod == 2:
            continue
        parts.base_plate(model, x, FOOT, 0.3, 0.36)
        if lod == 0 and trimmed:
            for s in (-1, 1):
                for side in (-1, 1):
                    kit.plate(model, [(0.0, 0.0), (0.085, 0.0), (0.02, 0.15), (0.0, 0.15)], 0.012,
                              V(x + side * 0.03, 0.02, FOOT + s * 0.082), X * side, Y, "paint", name="gusset")
            # a collar that ties the two legs where they spring apart
            kit.square(model, [V(x, 0.17, FOOT - 0.13), V(x, 0.17, FOOT + 0.13)], 0.075, 0.03, "paint", up=Y)


def roof(model, half=HALF, xs=LEGS):
    lod = model.lod
    angle = math.atan(SLOPE)
    turn = Matrix.Rotation(-angle, 3, "X")
    mid = (BACK + FRONT) / 2
    long = (FRONT - BACK) / math.cos(angle)
    base = V(0, under(mid), mid)

    def at(x, up, z):
        return base + turn @ V(x, up, z)

    end = long / 2
    if lod == 2:
        kit.box(model, at(0, 0.09, 0), V(half * 2, 0.16, long - 0.05), "roof", basis=turn, name="roof")
    else:
        # ceiling: timber slats with shadow gaps, two light strips let in
        lights = (-0.72, 0.72)
        if lod == 1:
            kit.box(model, at(0, 0.012, 0), V(half * 2 - 0.16, 0.022, long - 0.1), "timber", basis=turn, name="ceiling")
        else:
            z = -end + 0.09
            while z < end - 0.06:
                if all(abs(z - light) > 0.09 for light in lights):
                    kit.box(model, at(0, 0.012, z), V(half * 2 - 0.16, 0.022, 0.096), "timber", 0.005, basis=turn,
                            name="ceiling")
                z += 0.114
            kit.box(model, at(0, 0.035, 0), V(half * 2 - 0.12, 0.028, long - 0.08), "charcoal", 0.0, basis=turn,
                    name="backing")
        for light in lights:
            y = -0.004 if lod == 1 else 0.012
            kit.box(model, at(0, y, light), V(half * 2 - 1.2, 0.016, 0.085), "lens", 0.004, basis=turn, mat="lit", name="strip")
            if lod == 0:
                for s in (-1, 1):
                    kit.box(model, at(0, 0.004, light + s * 0.056), V(half * 2 - 1.14, 0.02, 0.022), "alu", 0.004, basis=turn,
                            name="trim")
                    kit.box(model, at(s * (half - 0.57), 0.004, light), V(0.03, 0.02, 0.134), "alu", 0.004, basis=turn,
                            name="trim")
        kit.box(model, at(0, 0.095, 0), V(half * 2 - 0.02, 0.095, long - 0.04), "charcoal", 0.0, basis=turn, name="core")
        # standing seam sheet
        kit.box(model, at(0, 0.15, 0), V(half * 2 + 0.01, 0.02, long + 0.02), "roof", 0.004, basis=turn, name="sheet")
        if lod == 0:
            x = -half + 0.05
            while x < half:
                kit.box(model, at(x, 0.175, 0), V(0.018, 0.034, long + 0.02), "roof", 0.0, basis=turn, name="seam")
                x += 0.433
    # a slim charcoal edge all round under a light metal lip; only behind the name is it deeper
    front_y = under(FRONT) + 0.09
    thin_y = under(FRONT) + 0.0975
    kit.box(model, V(0, thin_y, FRONT + 0.012), V(half * 2 + 0.08, 0.135, 0.05), "charcoal", 0.009, name="fascia")
    kit.box(model, V(0.1, front_y, FRONT + 0.012), V(3.3, 0.21, 0.054), "charcoal", 0.009, name="nameplate")
    kit.box(model, V(0, under(BACK) + 0.105, BACK - 0.012), V(half * 2 + 0.08, 0.13, 0.05), "charcoal", 0.009,
            name="fascia")
    # the ends are cut like a wing: fine at the back, a little deeper at the lifted edge
    belly = [(BACK - 0.035, under(BACK) + 0.03), (-0.5, under(-0.5) - 0.002), (0.6, under(0.6) - 0.006),
             (FRONT + 0.037, under(FRONT) + 0.012)]
    outline = belly + [(FRONT + 0.037, under(FRONT) + 0.175), (BACK - 0.035, under(BACK) + 0.175)]
    for s in (-1, 1):
        kit.plate(model, outline, 0.055, V(s * (half + 0.02), 0, 0), Z, Y, "charcoal", name="fascia")
        if lod < 2:
            # a line of the stage's colour follows the belly, the metal lip the top
            kit.square(model, [V(s * (half + 0.02), y - 0.004, z) for z, y in belly], 0.062, 0.02, "paint", 0.005)
            kit.square(model, [V(s * (half + 0.02), under(z) + 0.179, z) for z in (BACK - 0.035, FRONT + 0.037)], 0.07,
                       0.018, "alu", 0.004, name="lip")
    if lod < 2:
        for z, up in ((FRONT + 0.016, under(FRONT) + 0.179), (BACK - 0.016, under(BACK) + 0.179)):
            kit.box(model, V(0, up, z), V(half * 2 + 0.11, 0.018, 0.07), "alu", 0.004, name="lip")
    if lod == 2:
        kit.box(model, V(0, front_y, FRONT + 0.042), V(3.0, 0.12, 0.008), "letter", mat="lit", name="name")
        return
    # a line of the stage's colour under the edge
    kit.box(model, V(0, thin_y - 0.0675 - 0.011, FRONT + 0.012), V(half * 2 + 0.08, 0.026, 0.056), "paint", 0.006,
            name="colourline")
    # two lamps on short arms off the front beam, over the bays
    for x in (-2.2, 2.2):
        y = under(FRONT) + 0.02
        kit.square(model, [V(x, y, FRONT + 0.02), V(x, y, FRONT + 0.2)], 0.035, 0.025, "charcoal", 0.004, name="lamparm")
        kit.box(model, V(x, y - 0.012, FRONT + 0.25), V(0.36, 0.045, 0.13), "charcoal", 0.012, name="lamphead")
        kit.box(model, V(x, y - 0.038, FRONT + 0.25), V(0.3, 0.012, 0.09), "lens", 0.003, mat="lit", name="lamplens")
    face = FRONT + 0.0395
    kit.text(model, "BODA BODA STAGE", V(-0.36, front_y, face), X, Y, 0.152, 0.016, weight=0.022)
    kit.text(model, "KARIBU", V(1.34, front_y - 0.033, face), X, Y, 0.086, 0.009, weight=0.02)
    kit.box(model, V(0.93, front_y, face), V(0.028, 0.17, 0.008), "yellow", 0.003, name="rule")
    if lod == 0:
        # the gutter along the low edge and its down pipe
        gy, gz = under(BACK) - 0.035, BACK - 0.085
        outline = [(math.cos(a) * 0.065, math.sin(a) * 0.065) for a in [math.pi + math.pi * k / 8 for k in range(9)]]
        inner = [(u * 0.8, v * 0.8) for u, v in reversed(outline)]
        kit.sweep(model, [V(-half - 0.04, gy + 0.02, gz), V(half + 0.04, gy + 0.02, gz)], outline + inner, "charcoal",
                  up=Y, name="gutter")
        for x in (1.7 - half, 0.0, half - 1.7):
            kit.box(model, V(x, gy + 0.03, gz + 0.04), V(0.04, 0.03, 0.09), "charcoal", 0.004, name="gutterclip")
        px, pz = xs[-1] + 0.075, WALL - 0.04
        pipe = [V(half - 0.3, gy - 0.02, gz), V(half - 0.3, gy - 0.12, gz), V(px, gy - 0.3, pz), V(px, 0.2, pz), V(px, 0.07, pz - 0.14)]
        kit.tube(model, pipe, 0.032, "charcoal", 10, name="downpipe")
        for y in (0.55, 1.5):
            kit.box(model, V(px - 0.04, y, pz), V(0.08, 0.035, 0.085), "steel", 0.004, name="pipeclip")
    # rafters in the stage's colour, one over each pair of legs
    for x in xs:
        kit.square(model, [V(x, under(BACK + 0.08) - 0.052, BACK + 0.08), V(x, under(FRONT - 0.04) - 0.052, FRONT - 0.04)],
                   0.075, 0.11, "paint", 0.012)
    # solar panels on rails
    panels = int(half * 2 / 1.7)
    for i in range(panels):
        x = (i - (panels - 1) / 2) * 1.7
        if lod == 1:
            kit.box(model, at(x, 0.24, -0.1), V(1.55, 0.04, 2.3), "solar", basis=turn, name="panel")
            kit.box(model, at(x, 0.19, -0.1), V(0.2, 0.08, 1.6), "alu", basis=turn, name="rail")
            continue
        for s in (-1, 1):
            kit.box(model, at(x + s * 0.55, 0.19, -0.1), V(0.04, 0.062, 2.24), "alu", 0.005, basis=turn, name="rail")
        kit.box(model, at(x, 0.238, -0.1), V(1.6, 0.038, 2.3), "charcoal", 0.008, basis=turn, name="panelframe")
        kit.box(model, at(x, 0.259, -0.1), V(1.54, 0.008, 2.24), "solar", 0.0, basis=turn, name="panel")


def wall(model, xs=LEGS):
    lod = model.lod
    top = under(WALL) - 0.1
    for x in xs:
        if lod < 2:
            kit.square(model, [V(x, -0.2, WALL), V(x, top, WALL)], 0.07, 0.07, "charcoal", up=Z)
            parts.base_plate(model, x, WALL, 0.15, 0.15)
    if lod == 0:
        parts.solid_box(model, (0.0, 1.05, WALL), (xs[-1] - xs[0] + 0.08, 2.1, 0.09))
    bottom, high = 0.28, 2.04
    for a, b in zip(xs, xs[1:]):
        cx, wide = (a + b) / 2, b - a - 0.15
        if lod == 2:
            kit.box(model, V(cx, (bottom + high) / 2, WALL), V(wide, high - bottom, 0.02), "paint", name="panel")
            continue
        for y in (bottom, high):
            kit.square(model, [V(a, y, WALL), V(b, y, WALL)], 0.045, 0.045, "charcoal")
        for x in (a + 0.075, b - 0.075):
            kit.square(model, [V(x, bottom, WALL), V(x, high, WALL)], 0.04, 0.04, "charcoal", up=Z)
        # the sheet's cut-outs are in the tile, so it is one flat piece
        kit.plate(model, [(-wide / 2, -(high - bottom) / 2), (wide / 2, -(high - bottom) / 2),
                          (wide / 2, (high - bottom) / 2), (-wide / 2, (high - bottom) / 2)], 0.008,
                  V(cx, (bottom + high) / 2, WALL), X, Y, "lasercut", name="panel")


def things(model):
    front = WALL + 0.004
    for cx, wide in ((-2.2, 1.88), (0.0, 1.84), (2.2, 1.88)):
        parts.bench(model, cx, wide, -0.76, -1.27)
    parts.board(model, "fares", -2.74, 1.46, front, 0.6, 0.75)
    parts.sockets(model, -1.78, 1.12, front)
    parts.mirror(model, -0.78, 1.5, front)
    parts.board(model, "notices", 0.0, 1.47, front, 0.9, 0.72, "timber")
    parts.clock(model, 0.0, 2.12, WALL + 0.02) if model.lod == 0 else None
    parts.first_aid(model, 0.76, 1.42, front)
    parts.helmet_rack(model, 1.25, 2.52, 1.12, front)
    parts.board(model, "rules", 2.89, 1.52, front, 0.52, 0.65)
    parts.extinguisher(model, -3.3, 0.72, WALL + 0.036)
    parts.bin_(model, 3.66, -0.95, "green", (0.0, 0.0, 0.5, 1.0))
    parts.bin_(model, 3.66, -0.45, "charcoal", (0.5, 0.0, 1.0, 1.0))
    parts.street(model)
    # what the riders have about them
    if model.lod == 0:
        parts.tea(model, 1.75, -1.0)
        parts.newspaper(model, -0.45, -0.98)
    with kit.standing(model, -2.5, -1.72):
        parts.water(model, -2.5, -1.72)


def build(model):
    model.boxes, model.tubes, model.lamp = [], [], None
    legs(model)
    roof(model)
    wall(model)
    things(model)
    # where the warm light of the two front lamps is cast from: a little out, so riders' faces catch it
    model.front_lights = [[x, 2.75, 3.0] for x in (-2.2, 2.2)]
