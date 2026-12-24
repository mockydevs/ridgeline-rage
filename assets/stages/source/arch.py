"""The Arch: bent steel ribs every 1.2 m under a curved clear roof, open ends, a low wall of dressed
stone with one long timber seat, and planters of grass and aloe. Origin at the middle of the floor,
+Z is the road."""
import math
import random

from mathutils import Matrix, Vector

import kit
import parts
from kit import V, X, Y, Z

HALF = 3.6
RIBS = [-3.6 + 1.2 * i for i in range(7)]
DEPTH = 1.45  # z of the posts, front and back
SPRING, RISE = 2.3, 1.15  # where the bend begins and how far it rises
EAVE = math.asin((2.68 - SPRING) / RISE)  # the angle where the roof begins
WALL = -DEPTH  # z of the back posts


def arc(t, out=0.0):
    """(z, y) on the roof's curve at angle t (0 at the road side), `out` metres off it."""
    z, y = DEPTH * math.cos(t), SPRING + RISE * math.sin(t)
    nz, ny = math.cos(t) / DEPTH, math.sin(t) / RISE
    k = out / math.hypot(nz, ny)
    return z + nz * k, y + ny * k


def curve(x, t0, t1, steps, out=0.0):
    return [V(x, y, z) for z, y in (arc(t0 + (t1 - t0) * i / steps, out) for i in range(steps + 1))]


def ribs(model):
    lod = model.lod
    xs = RIBS if lod < 2 else [RIBS[0], RIBS[2], RIBS[4], RIBS[6]]
    for x in xs:
        path = ([V(x, -0.1, DEPTH), V(x, 1.2, DEPTH)] + curve(x, 0.0, math.pi, (20, 10, 4)[lod])
                + [V(x, 1.2, -DEPTH), V(x, -0.1, -DEPTH)])
        kit.tube(model, path, 0.045, "paint", 12, name="rib")
        if lod == 2:
            continue
        for z in (DEPTH, -DEPTH):
            parts.base_plate(model, x, z, 0.24, 0.24)
            if lod == 0:
                parts.solid_tube(model, V(x, 0.0, z), V(x, SPRING, z), 0.05)
                # a sleeve and a weld where the post meets its plate
                kit.lathe(model, V(x, 0.015, z), Y, [(0, 0), (0.064, 0), (0.064, 0.09), (0.048, 0.12), (0, 0.12)],
                          "paint", 8, name="sleeve")


def roof(model):
    lod = model.lod
    steps = (16, 7, 5)[lod]
    bays = list(zip(RIBS, RIBS[1:])) if lod < 2 else [(-HALF, HALF)]
    for a, b in bays:
        rows = curve(0.0, EAVE, math.pi - EAVE, steps, 0.082)
        verts = [V(a + 0.012, p.y, p.z) for p in rows] + [V(b - 0.012, p.y, p.z) for p in rows]
        n = steps + 1
        faces = [[i, n + i, n + i + 1, i + 1] for i in range(steps)]
        kit.mesh(model, "glazing", verts, faces, "white", mat="glass", closed=False)
    if lod < 2:
        for x in RIBS:  # the aluminium bars the sheets are held by
            kit.square(model, curve(x, EAVE, math.pi - EAVE, steps, 0.062), 0.055, 0.032, "alu", 0.005, up=X,
                       name="bar")
        for t in (EAVE, math.pi * 0.31, math.pi * 0.5, math.pi * 0.69, math.pi - EAVE):
            z, y = arc(t, 0.058)
            kit.square(model, [V(-HALF - 0.04, y, z), V(HALF + 0.04, y, z)], 0.04, 0.036, "alu", 0.005, name="purlin")
        # the gutter along the back eave and its down pipe
        z, y = arc(math.pi - EAVE, 0.09)
        kit.box(model, V(0, y - 0.035, z - 0.025), V(HALF * 2 + 0.12, 0.075, 0.09), "charcoal", 0.02, name="gutter")
        kit.tube(model, [V(HALF - 0.09, y - 0.05, z - 0.02), V(HALF - 0.09, y - 0.35, -DEPTH - 0.075),
                         V(HALF - 0.09, 0.2, -DEPTH - 0.075), V(HALF - 0.09, 0.06, -DEPTH - 0.2)], 0.03, "charcoal", 10,
                 name="downpipe")
    # the board along the front eave that bears the name
    y, face = 2.62, DEPTH + 0.015
    kit.box(model, V(0, y, face), V(HALF * 2 + 0.14, 0.22, 0.05), "charcoal", 0.012, name="fascia")
    if lod == 2:
        kit.box(model, V(0, y, face + 0.03), V(2.8, 0.1, 0.008), "letter", mat="lit", name="name")
        return
    kit.box(model, V(0, y + 0.119, face), V(HALF * 2 + 0.17, 0.018, 0.068), "alu", 0.004, name="lip")
    kit.box(model, V(0, y - 0.122, face), V(HALF * 2 + 0.14, 0.026, 0.056), "paint", 0.006, name="colourline")
    front = face + 0.026
    kit.text(model, "BODA BODA STAGE", V(-0.36, y, front), X, Y, 0.125, 0.014, weight=0.022)
    kit.text(model, "KARIBU", V(1.08, y - 0.027, front), X, Y, 0.072, 0.008, weight=0.02)
    kit.box(model, V(0.75, y, front), V(0.024, 0.14, 0.008), "yellow", 0.003, name="rule")
    for x in (-2.2, 2.2):
        kit.box(model, V(x, y - 0.155, face + 0.05), V(0.36, 0.045, 0.12), "charcoal", 0.012, name="lamphead")
        kit.box(model, V(x, y - 0.181, face + 0.05), V(0.3, 0.012, 0.085), "lens", 0.003, mat="lit", name="lamplens")
    # a strip of light under the crown
    top = SPRING + RISE
    kit.box(model, V(0, top - 0.064, 0), V(HALF * 2, 0.042, 0.11), "alu", 0.006, name="housing")
    kit.box(model, V(0, top - 0.089, 0), V(HALF * 2 - 0.2, 0.014, 0.08), "lens", 0.003, mat="lit", name="strip")


def seat(model):
    lod = model.lod
    wide = HALF * 2
    z = -DEPTH + 0.17
    kit.box(model, V(0, 0.11, z), V(wide, 0.5, 0.36), "stone", 0.015, name="wall")
    if lod == 2:
        kit.box(model, V(0, 0.425, z + 0.05), V(wide, 0.05, 0.45), "timber", name="seat")
        return
    parts.solid_box(model, (0.0, 0.24, -1.2), (wide, 0.48, 0.52))
    parts.solid_box(model, (0.0, 0.78, -DEPTH + 0.05), (wide, 0.34, 0.08))
    kit.box(model, V(0, 0.38, z), V(wide + 0.08, 0.042, 0.41), "concrete", 0.014, name="coping")
    for i in range(13):
        x = -3.54 + i * 0.59
        kit.box(model, V(x, 0.406, -1.16), V(0.05, 0.016, 0.44), "charcoal", 0.0, name="bearer")
    if lod == 1:
        kit.box(model, V(0, 0.431, -1.16), V(wide, 0.038, 0.42), "timber", name="seat")
        kit.box(model, V(0, 0.79, -DEPTH + 0.055), V(wide, 0.26, 0.03), "timber", name="backrest")
        return
    # one long seat in two lengths, with a back on the posts
    for half in (-1, 1):
        for k in range(4):
            kit.box(model, V(half * 1.8, 0.431, -1.0 - k * 0.11), V(3.59, 0.038, 0.094), "timber", 0.008, name="slat")
        for y in (0.71, 0.855):
            kit.box(model, V(half * 1.8, y, -DEPTH + 0.056), V(3.59, 0.11, 0.03), "timber", 0.008, name="slat")
    for x in (-3.54, -1.2, 1.2, 3.54):
        kit.tube(model, kit.arc(V(x, 0.40, -1.0), V(x, 0.66, -1.0), V(x, 0.66, -DEPTH), 0.08), 0.019, "charcoal", 8,
                 name="arm")
        kit.box(model, V(x, 0.69, -1.17), V(0.062, 0.028, 0.34), "timber", 0.009, name="armrest")


def things(model):
    lod = model.lod
    front = -DEPTH + 0.03
    if lod < 2:
        for y in (1.14, 1.96):
            kit.square(model, [V(-HALF, y, WALL), V(HALF, y, WALL)], 0.04, 0.045, "charcoal", name="boardrail")
    parts.board(model, "fares", -2.5, 1.5, front, 0.6, 0.75)
    parts.sockets(model, -1.72, 1.14, front)
    parts.mirror(model, -1.2, 1.55, WALL + 0.045)
    parts.board(model, "notices", 0.05, 1.55, front, 0.9, 0.72, "timber")
    if lod == 0:
        parts.clock(model, 0.0, 2.11, front)
    parts.first_aid(model, 1.2, 1.55, WALL + 0.045)
    parts.helmet_rack(model, 1.32, 2.56, 1.14, front)
    parts.board(model, "rules", 3.02, 1.48, front, 0.52, 0.65)
    parts.extinguisher(model, -3.6, 0.95, WALL + 0.045)
    # the boards are seen from behind too: a metal sheet in its frame, on two brackets over the rails
    for x, y, w, h in ((-2.5, 1.5, 0.65, 0.8), (0.05, 1.55, 0.95, 0.77), (3.02, 1.48, 0.57, 0.7)):
        if lod < 2:
            kit.box(model, V(x, y, front - 0.004), V(w, h, 0.008), "alu", 0.0, name="boardback")
        if lod == 0:
            for s in (-1, 1):
                kit.box(model, V(x, y + s * (h / 2 - 0.018), front - 0.012), V(w, 0.036, 0.012), "charcoal", 0.0, name="boardframe")
                kit.box(model, V(x + s * (w / 2 - 0.018), y, front - 0.012), V(0.036, h - 0.072, 0.012), "charcoal", 0.0,
                        name="boardframe")
                kit.box(model, V(x + s * w * 0.27, 1.55, WALL - 0.028), V(0.045, 0.87, 0.014), "steel", 0.0, name="bracket")


def aloe(model, x, y, z, rng):
    for k in range(11):
        turn = k * 2.4 + rng.uniform(-0.2, 0.2)
        rise = 0.35 + 0.95 * k / 11
        long = rng.uniform(0.36, 0.5)
        out = V(math.cos(turn), 0, math.sin(turn))
        side = V(-out.z, 0, out.x) * 0.055
        root = V(x, y, z)
        mid = root + out * math.cos(rise) * long * 0.55 + Y * math.sin(rise) * long * 0.55
        tip = mid + out * math.cos(rise + 0.45) * long * 0.45 + Y * math.sin(rise + 0.45) * long * 0.45
        under = -Y * 0.022
        verts = [root - side, root + side, root + under, mid - side * 0.6, mid + side * 0.6, mid + under * 0.8, tip]
        faces = [[0, 1, 4, 3], [1, 2, 5, 4], [2, 0, 3, 5], [3, 4, 6], [4, 5, 6], [5, 3, 6], [2, 1, 0]]
        kit.mesh(model, "aloe", verts, faces, "leaf", closed=False, tint=(0.75, 0.95, 0.85))


def grass(model, x, y, z, rng, blades):
    for _ in range(blades):
        turn = rng.uniform(0, math.tau)
        lean = V(math.cos(turn), 0, math.sin(turn))
        side = V(-lean.z, 0, lean.x) * 0.011
        root = V(x, y, z) + lean * rng.uniform(0.0, 0.07)
        high = rng.uniform(0.25, 0.58)
        tip = root + lean * high * rng.uniform(0.15, 0.6) + Y * high
        tint = rng.choice(((1.0, 1.0, 0.9), (1.5, 1.3, 0.7), (0.85, 1.05, 0.8)))
        kit.mesh(model, "blade", [root - side, root + side, tip], [[0, 1, 2], [2, 1, 0]], "leaf", closed=False,
                 tint=tint)


def planter(model, x, z):
    """A box of dressed stone, its soil, grass and an aloe."""
    lod = model.lod
    if lod == 2:
        return
    w, d, high = 0.52, 1.5, 0.42
    parts.solid_box(model, (x, high / 2, z), (w, high, d))
    for s in (-1, 1):
        kit.box(model, V(x + s * (w / 2 - 0.045), 0.15, z), V(0.09, 0.54, d), "stone", 0.014, name="planter")
        kit.box(model, V(x, 0.15, z + s * (d / 2 - 0.045)), V(w - 0.17, 0.54, 0.09), "stone", 0.014, name="planter")
    kit.box(model, V(x, 0.34, z), V(w - 0.16, 0.05, d - 0.16), "rubber", 0.0, tint=(2.4, 1.5, 0.9), name="soil")
    rng = random.Random(int(x * 100) + 7)
    aloe(model, x, 0.36, z, rng) if lod == 0 else None
    for dz in (-0.5, -0.28, 0.3, 0.52):
        grass(model, x + rng.uniform(-0.07, 0.07), 0.355, z + dz, rng, 26 if lod == 0 else 5)


def build(model):
    model.boxes, model.tubes, model.lamp = [], [], None
    ribs(model)
    roof(model)
    seat(model)
    things(model)
    parts.street(model)
    for x in (-4.2, 4.2):
        with kit.standing(model, x, -0.45):
            planter(model, x, -0.45)
    with kit.standing(model, 4.15, 0.95):
        parts.bin_(model, 4.15, 0.95, "green", (0.0, 0.0, 0.5, 1.0))
    with kit.standing(model, 4.62, 0.95):
        parts.bin_(model, 4.62, 0.95, "charcoal", (0.5, 0.0, 1.0, 1.0))
    if model.lod == 0:
        parts.tea(model, 2.3, -1.12)
        parts.newspaper(model, -0.6, -1.14)
    with kit.standing(model, -2.5, -1.82):
        parts.water(model, -2.5, -1.82)
    model.front_lights = [[x, 2.42, 2.9] for x in (-2.2, 2.2)]
