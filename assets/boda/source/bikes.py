"""The motorcycles. "a" is the workhorse commuter, "b" the newer, sharper one, and "c" an older
chrome-laden trim of "a" with wire wheels. Original shapes,
invented badges. Godot axes, metres, ground at y = 0, front at -Z.

Both share where their riders touch them, so that one set of posed people fits either."""
import math

from mathutils import Matrix, Vector

import atlas
import kit
from kit import (ACCENT, HEAD, LEFT, PAINT, PIPING, PLAIN, PLATE, RIGHT, SAYING, SEAT, TAIL, Part, ball, box, lathe,
                 loft, plate, shell, tube)

V = Vector
SIDES = (-1.0, 1.0)

# Where people and loads touch.
SEAT_AT = V((0.0, 0.800, 0.085))
PILLION_AT = V((0.0, 0.827, 0.440))
GRIP = V((0.305, 1.045, -0.252))       # middle of the right hand grip
PEG = V((0.235, 0.315, -0.050))        # top of the rider's right peg
PILLION_PEG = V((0.225, 0.405, 0.430))
LOAD_TOP = 0.830                       # where a load's underside rests, a few mm into the seat
GRAB = V((0.182, 0.800, 0.700))        # the grab rail beside the passenger, right side
AXLE_F = {"a": V((0.0, 0.286, -0.643)), "b": V((0.0, 0.288, -0.645)), "c": V((0.0, 0.286, -0.643))}
AXLE_R = {"a": V((0.0, 0.294, 0.643)), "b": V((0.0, 0.306, 0.645)), "c": V((0.0, 0.294, 0.643))}


def fork_z(kind, y):
    """The steering line: z of the fork at a height."""
    a = AXLE_F[kind]
    return a.z + (y - a.y) * 0.50


def tinted(p, first, colour):
    """Colours the faces added since there were `first` of them (linear RGB)."""
    for k in range(first, len(p.faces)):
        f = p.faces[k]
        p.faces[k] = f[:5] + (colour, f[6])


SPRING = {"a": (0.80, 0.16, 0.0), "b": (0.45, 0.005, 0.005), "c": None}


def rot_x(a):
    return Matrix.Rotation(a, 3, "X")


# ----- wheels ------------------------------------------------------------------------------------

def wheel(kind, front, lod):
    """A wheel about its own axle."""
    p = Part(lod)
    r = (AXLE_F if front else AXLE_R)[kind].y
    w = 0.072 if front else 0.090
    rim = r - (0.064 if front else 0.074)
    o, x = V((0, 0, 0)), V((1, 0, 0))
    half = w / 2
    # tyre: from one bead over the crown to the other
    # the beads and the inside are never seen: the walls start where the rim ends
    tyre = [(rim + 0.002, -half * 0.70), (rim + 0.030, -half), (r - 0.015, -half * 0.87), (r - 0.003, -half * 0.52),
            (r, 0.0), (r - 0.003, half * 0.52), (r - 0.015, half * 0.87), (rim + 0.030, half), (rim + 0.002, half * 0.70)]
    if lod:
        tyre = [(rim, -half * 0.7), (r - 0.018, -half), (r, -half * 0.4), (r, half * 0.4), (r - 0.018, half), (rim, half * 0.7)]
    segs = p.seg(60) if lod == 0 else (24 if lod == 1 else 12)
    start = len(p.faces)
    lathe(p, o, x, tyre, "rubber", segs=42 if lod == 0 else (44 if lod == 1 else 40))
    tread_tyre(p, start, r)
    cast = kind != "c"
    if lod == 2:
        lathe(p, o, x, [(rim, -0.014), (rim - 0.03, 0.0), (rim, 0.014)], {"a": "black", "b": "alu", "c": "steel"}[kind], segs=40)
        lathe(p, o, x, [(0.0, -0.05), (0.05, -0.05), (0.05, 0.05), (0.0, 0.05)], "alu", segs=18)
        return p
    metal = {"a": "black", "b": "alu", "c": "chrome"}[kind]
    # rim: a rounded channel
    section = [(rim + 0.004, -half * 0.68), (rim - 0.016, -half * 0.62), (rim - 0.028, -half * 0.22),
               (rim - 0.028, half * 0.22), (rim - 0.016, half * 0.62), (rim + 0.004, half * 0.68)]
    if lod:
        section = [(rim + 0.004, -half * 0.66), (rim - 0.028, 0.0), (rim + 0.004, half * 0.66)]
    lathe(p, o, x, section, metal, segs=44 if lod == 0 else 36)
    drum = 0.078 if (not front or kind != "b") else 0.052
    hub_w = 0.052 if front else 0.058
    hub = [(0.0, -hub_w), (drum * 0.62, -hub_w), (drum, -hub_w * 0.78), (drum, -hub_w * 0.40), (drum * 0.55, -hub_w * 0.15),
           (drum, hub_w * 0.40), (drum, hub_w * 0.78), (drum * 0.62, hub_w), (0.0, hub_w)]
    lathe(p, o, x, hub, "black" if kind == "a" else "alu", segs=18)
    if lod == 0 and (not front or kind != "b"):
        # the drum's brake plate, cooling ribs and cam arm
        lathe(p, o, x, [(drum * 0.95, hub_w * 0.72), (drum * 0.86, hub_w + 0.006), (drum * 0.3, hub_w + 0.008)], "alu", segs=22)
    if lod == 0:
        lathe(p, o, x, [(0.0, -0.075), (0.013, -0.075), (0.013, 0.075), (0.0, 0.075)], "steel", segs=10)
        # valve stem
        tube(p, [(0.0, -(rim - 0.026), 0.0), (0.0, -(rim - 0.043), 0.0)], 0.0045, "black", sides=5)
    if cast:
        spokes = 5 if kind == "a" else 6
        out = rim - 0.024
        for k in range(spokes):
            a = 2 * math.pi * k / spokes
            def at(radius, turn, side=0.0):
                return V((side, math.cos(a + turn) * radius, math.sin(a + turn) * radius))
            line = [at(drum * 0.72, 0.0), at(drum + (out - drum) * 0.45, 0.03), at(out, 0.05)]
            tube(p, line, [0.033, 0.023, 0.030], metal, sides=6, flat=0.50, up=(1, 0, 0), per=2, caps=False)
            if lod == 0:
                # a raised rib along each spoke
                for side in (-0.0135, 0.0135):
                    tube(p, [q + V((side, 0, 0)) for q in line], 0.0042, "alu" if kind == "a" else "chrome", sides=3,
                         per=2, caps=False)
    else:
        spokes = 36 if lod == 0 else 14
        for k in range(spokes):
            a = 2 * math.pi * k / spokes
            side = 1.0 if k % 2 else -1.0
            lead = 0.62 if (k // 2) % 2 else -0.62
            inner = V((side * hub_w * 0.66, math.cos(a + lead) * drum * 0.93, math.sin(a + lead) * drum * 0.93))
            outer = V((side * 0.006, math.cos(a) * (rim - 0.024), math.sin(a) * (rim - 0.024)))
            tube(p, [inner, outer], 0.0021 if lod == 0 else 0.0032, "chrome", sides=3 if lod else 4, caps=False)
    if front and kind == "b":
        # disc brake, left side
        lathe(p, o, x, [(0.070, -0.050), (0.122, -0.050), (0.122, -0.055), (0.070, -0.055)], "steel", segs=32)
        for k in range(6):
            a = 2 * math.pi * k / 6 + 0.3
            tube(p, [(-0.050, math.cos(a) * 0.035, math.sin(a) * 0.035), (-0.0525, math.cos(a + 0.25) * 0.08,
                                                                          math.sin(a + 0.25) * 0.08)], 0.007,
                 "black", sides=4, flat=0.4, up=(1, 0, 0))
    if not front:
        # sprocket, left side, on its carrier
        # (the sprocket itself is shut inside the chain case)
        lathe(p, o, x, [(0.048, -0.040), (0.040, -0.093), (0.022, -0.094)], "black", segs=14)
    return p


def tread_tyre(p, start, r):
    """Maps the tyre's faces onto the tread tile: across the tyre in u, round it in v."""
    for k in range(start, len(p.faces)):
        ids, _, slot, lamp, _, tint, mat = p.faces[k]
        pts = [p.verts[i] for i in ids]
        angles = [math.atan2(v.z, v.y) for v in pts]
        angles = [a + 2 * math.pi if a < angles[0] - math.pi else (a - 2 * math.pi if a > angles[0] + math.pi else a)
                  for a in angles]
        turns = [a / (2 * math.pi) * 14.0 for a in angles]
        base = math.floor(min(turns) + 1e-6)
        uvs = [atlas.uv("tyre", min(1.0, max(0.0, 0.5 + v.x / 0.095)), min(1.0, max(0.0, t - base)))
               for v, t in zip(pts, turns)]
        p.faces[k] = (ids, "tyre", slot, lamp, uvs, tint, mat)


# ----- common running gear --------------------------------------------------------------------

def fork(p, kind):
    lod = p.lod
    a = AXLE_F[kind]
    for s in SIDES:
        x = s * 0.084
        at = lambda y: V((x, y, fork_z(kind, y)))
        tube(p, [at(a.y - 0.04), at(a.y + 0.21)], 0.027, "black" if kind == "b" else "alu", sides=14)
        tube(p, [at(a.y + 0.20), at(0.99)], 0.0165, "chrome", sides=10, caps=False)
        if lod == 0:
            tube(p, [at(a.y + 0.205), at(a.y + 0.225)], 0.031, "rubber", sides=14)
            tube(p, [at(0.982), at(1.000)], 0.022, "black", sides=10)
        if kind == "b" and lod == 0:
            # gaiters: a bellows over the sliding part
            y0, y1 = a.y + 0.225, a.y + 0.43
            n = 8 if lod == 0 else 3
            profile = []
            n = 5
            for i in range(n):
                t = (i + 0.0) / n
                profile += [(0.022, t * (y1 - y0)), (0.031, (t + 0.5 / n) * (y1 - y0))]
            profile.append((0.022, y1 - y0))
            axis = (at(y1) - at(y0)).normalized()
            lathe(p, at(y0), axis, profile, "rubber", segs=11)
        # axle nut
        lathe(p, V((x + s * 0.028, a.y, a.z)), (s, 0, 0), [(0.016, -0.004), (0.016, 0.014), (0.008, 0.02), (0.0, 0.02)],
              "steel", segs=10)
    for y, h in ((0.955, 0.028), (0.775, 0.034)):
        box(p, (0, y, fork_z(kind, y) + 0.006), (0.215, h, 0.062), "alu" if kind == "a" else "black", r=0.012,
            basis=rot_x(math.atan(0.5)))
    # steering head
    tube(p, [V((0, 0.76, fork_z(kind, 0.76) + 0.045)), V((0, 0.95, fork_z(kind, 0.95) + 0.045))], 0.031, "gloss",
         sides=16)


def handlebar(p, kind):
    lod = p.lod
    z = fork_z(kind, 0.97)
    bar = [(0.0, 0.990, z + 0.010), (0.09, 0.992, z + 0.012), (0.17, 1.042, GRIP.z - 0.014), (0.235, 1.046, GRIP.z - 0.004),
           (0.37, GRIP.y, GRIP.z + 0.004)]
    for s in SIDES:
        tube(p, [V((s * x, y, zz)) for x, y, zz in bar], 0.0115, "chrome" if kind == "a" else "black", sides=10, per=4)
        grip_in, grip_out = V((s * 0.245, 1.046, GRIP.z - 0.003)), V((s * 0.372, GRIP.y, GRIP.z + 0.004))
        tube(p, [grip_in, grip_out], 0.0175, "rubber", sides=14)
        if lod:
            continue
        lathe(p, grip_in, (s, 0, 0), [(0.022, -0.006), (0.022, 0.004), (0.017, 0.006)], "black", segs=12)
        lathe(p, grip_out, (s, 0, 0), [(0.019, 0.0), (0.016, 0.012), (0.0, 0.014)], "chrome", segs=12)
        # switch housing, lever with its perch
        box(p, (s * 0.222, 1.043, GRIP.z - 0.006), (0.040, 0.042, 0.046), "black", r=0.009)
        tube(p, [(s * 0.232, 1.040, GRIP.z - 0.030), (s * 0.265, 1.036, GRIP.z - 0.062), (s * 0.355, 1.030, GRIP.z - 0.050)],
             [0.0075, 0.0058, 0.0048], "alu", sides=8, per=4)
        ball(p, (s * 0.358, 1.030, GRIP.z - 0.049), (0.0075, 0.0075, 0.0075), "alu", segs=8, rows=4)
    # clamps
    for s in SIDES:
        box(p, (s * 0.05, 0.975, z + 0.008), (0.028, 0.045, 0.036), "alu", r=0.007)


def mirrors(p, kind):
    for s in SIDES:
        base = V((s * 0.215, 1.052, GRIP.z - 0.010))
        head = V((s * 0.318, 1.238 if kind != "b" else 1.215, GRIP.z - 0.030))
        tube(p, [base, V((s * 0.232, 1.14, GRIP.z - 0.030)), head - V((s * 0.028, 0.040 if kind != "b" else 0.028, 0))], 0.0055,
             "chrome" if kind == "c" else "black", sides=7, per=4)
        wide, high = (0.052, 0.046) if kind != "b" else (0.060, 0.036)
        shell_tile = "chrome" if kind == "c" else "black"
        first = len(p.verts)
        profile = [(0.0, -0.023), (wide * 0.56, -0.020), (wide * 0.88, -0.011), (wide, 0.001),
                   (wide * 0.96, 0.012), (wide * 0.87, 0.017), (wide * 0.83, 0.0145), (0.0, 0.0165)]
        if p.lod:
            profile = [profile[i] for i in (0, 3, 6, 7)]
        lathe(p, head, (0, 0, 1), profile, [shell_tile] * (len(profile) - 2) + ["mirror"], segs=20)
        for q in p.verts[first:]:
            dx, dy = (q.x - head.x) / wide, (q.y - head.y) / wide
            if kind == "b":  # squared off
                big = max(abs(dx), abs(dy), 1e-9)
                k = math.hypot(dx, dy) / (abs(dx) ** 3.2 + abs(dy) ** 3.2) ** (1 / 3.2) if big > 1e-6 else 1.0
                dx, dy = dx * k, dy * k
            q.x, q.y = head.x + dx * wide, head.y + dy * high


def cables(p, kind):
    if p.lod:
        return
    z = fork_z(kind, 0.97)
    runs = [[(0.235, 1.035, GRIP.z - 0.035), (0.13, 0.99, z - 0.10), (0.06, 0.86, z - 0.08), (0.10, 0.62, -0.47),
             (0.088, 0.40, -0.58)],
            [(-0.235, 1.035, GRIP.z - 0.035), (-0.12, 0.96, z - 0.08), (-0.06, 0.84, -0.33), (-0.10, 0.60, -0.24),
             (-0.12, 0.42, -0.14)],
            [(0.20, 1.03, GRIP.z - 0.02), (0.09, 0.93, -0.33), (0.075, 0.78, -0.30), (0.05, 0.62, -0.14)],
            [(-0.02, 1.01, z - 0.06), (-0.045, 0.82, z - 0.04), (-0.085, 0.55, -0.50), (-0.085, 0.32, -0.62)]]
    for run in runs:
        tube(p, run, 0.0038, "gloss", sides=4, per=5, caps=False)


def lamp_lens(p, centre, rim_points, bulge, slot=PLAIN):
    """A clear cover over an opening: the lens material, domed."""
    c = V(centre)
    rings = []
    steps = 2 if p.lod == 0 else 1
    for k in range(steps + 1):
        t = k / steps
        scale = 1.0 - t * t * 0.92
        rings.append([c + (V(q) - c) * scale + V((0, 0, -bulge * t)) for q in rim_points])
    loft(p, rings, "flat_lens", slot, HEAD, caps=(False, True), mat="lens")


def superellipse(cx, cy, z, rx, ry, power, n):
    out = []
    for i in range(n):
        a = 2 * math.pi * i / n
        c, s = math.cos(a), math.sin(a)
        out.append(V((cx + math.copysign(abs(c) ** power, c) * rx, cy + math.copysign(abs(s) ** power, s) * ry, z)))
    return out


def lamp_mount(p, kind, cy, front):
    """The cheeks and brackets by which the fork carries the lamp's cowl."""
    for s in SIDES:
        tube(p, [(s * 0.104, cy - 0.038, front + 0.068), (s * 0.106, cy - 0.035, fork_z(kind, cy - 0.035)),
                 (s * 0.106, cy + 0.045, fork_z(kind, cy + 0.045)), (s * 0.102, cy + 0.050, front + 0.068)], 0.008,
             "gloss", sides=7, per=3)
        for dy in ((-0.035, 0.045) if p.lod == 0 else ()):
            tube(p, [(s * 0.106, cy + dy, fork_z(kind, cy + dy)), (s * 0.084, cy + dy, fork_z(kind, cy + dy)),
                     (s * 0.055, cy + dy, front + 0.100)], 0.009, "black", sides=8)


def cowl(p, rings_at, n):
    """A painted shell through (z, scale, lift) keys of one smooth outline, resampled along its depth."""
    keys = [k[0] for k in rings_at]
    steps = 7 if p.lod == 0 else (3 if p.lod == 1 else 2)
    zs = [keys[0] + (keys[-1] - keys[0]) * (i / steps) for i in range(steps + 1)]
    got = kit.pchip(keys, [(k, dy) for _, k, dy in rings_at], zs)
    return [(z, float(k), float(dy)) for z, (k, dy) in zip(zs, got)]


def headlamp_a(p, kind):
    """A large round lamp with a faceted reflector in a close painted cowl that carries a smoked screen."""
    n = 38 if p.lod == 0 else (14 if p.lod == 1 else 8)
    cy, front = 0.876, -0.540
    shape = [(-0.072, 0.128), (0.0, 0.134), (0.072, 0.128), (0.116, 0.080), (0.118, 0.0), (0.100, -0.072),
             (0.055, -0.112), (0.0, -0.118), (-0.055, -0.112), (-0.100, -0.072), (-0.118, 0.0), (-0.116, 0.080)]
    closed = [V((q.x, q.y, 0)) for q in kit.smooth_path([V((x, y, 0)) for x, y in shape[-1:] + shape + shape[:2]],
                                                        4)[4:-5]]
    around = []
    for i in range(n):
        a = math.pi / 2 - 2 * math.pi * i / n
        d = V((math.cos(a), math.sin(a), 0))
        # where this direction leaves the outline
        best = 0.1
        for q0, q1 in zip(closed, closed[1:] + closed[:1]):
            e = q1 - q0
            det = d.x * -e.y + d.y * e.x
            if abs(det) > 1e-9:
                t = (q0.x * -e.y + q0.y * e.x) / det
                u = (d.x * q0.y - d.y * q0.x) / det
                if t > 0 and -1e-6 <= u <= 1 + 1e-6:
                    best = t
        around.append((d, best))
    ring = lambda z, r, dy=0.0: [V((d.x * r, cy + dy + d.y * r, z)) for d, _ in around]
    hug = lambda z, k, dy=0.0: [V((d.x * r * k, cy + dy + d.y * r * k, z)) for d, r in around]
    back = cowl(p, [(front + 0.024, 0.97, 0.0), (front + 0.050, 1.0, 0.0), (front + 0.080, 0.965, 0.002),
                    (front + 0.104, 0.87, 0.006), (front + 0.124, 0.70, 0.010), (front + 0.135, 0.52, 0.012),
                    (front + 0.141, 0.28, 0.013)], n)
    loft(p, [ring(front + 0.004, 0.102), hug(front + 0.012, 0.935)] + [hug(z, k, dy) for z, k, dy in back], "paint", PAINT,
         caps=(False, True), wound=True, flip=True)
    loft(p, [ring(front + 0.004, 0.102), ring(front - 0.005, 0.100), ring(front - 0.007, 0.0925),
             ring(front + 0.004, 0.088)] if p.lod == 0 else
         [ring(front + 0.004, 0.102), ring(front - 0.008, 0.096), ring(front + 0.004, 0.088)], "chrome",
         caps=(False, False), wound=True)
    # the reflector: flat facets, so that each catches the light on its own
    facets = 12 if p.lod == 0 else 8
    lod = p.lod
    p.lod = 0
    start = len(p.faces)
    lathe(p, (0, cy, front + 0.064), (0, 0, -1), [(0.0, 0.0), (0.040, 0.008), (0.068, 0.026), (0.089, 0.062)], "reflector",
          segs=facets, lamp=HEAD)
    p.lod = lod
    # seen from inside, so turned about
    facing = 0.0
    for f in p.faces[start:]:
        pts = [p.verts[i] for i in f[0]]
        facing += sum((pts[i] - pts[0]).cross(pts[i + 1] - pts[0]).z for i in range(1, len(pts) - 1))
    if facing > 0:
        for k in range(start, len(p.faces)):
            p.faces[k] = (p.faces[k][0][::-1],) + p.faces[k][1:]
    if p.lod == 0:
        ball(p, (0, cy, front + 0.046), (0.010, 0.010, 0.017), "led", lamp=HEAD, segs=10, rows=6)  # the bulb in its bowl
    lamp_lens(p, (0, cy, front - 0.001), ring(front - 0.001, 0.0915), 0.022)
    if p.lod < 2:
        def screen(u, v):
            # the top corners come round
            side = abs(2 * u - 1)
            x = (u - 0.5) * (0.180 - 0.075 * v * v - 0.012 * v ** 6)
            lift = 0.150 * v * (1.0 - 0.24 * side ** 2 - 0.05 * side ** 6)
            z = front + 0.032 + 0.092 * v + 2.6 * x * x
            return V((x, cy + 0.128 - 1.6 * x * x * (1 - v) + lift, z)), V((x * 4, 0.45, -1))

        shell(p, screen, 11, 5, 0.004, "gloss")
        for s in SIDES:
            box(p, (s * 0.118, cy + 0.004, front + 0.055), (0.006, 0.022, 0.052), "amber", r=0.002)
    lamp_mount(p, kind, cy, front)


def headlamp_b(p, kind):
    """A tall angular lamp of clear multi-reflector glass, a slim bright strip and a small dark visor."""
    cy, front = 0.882, -0.545

    octagon = [(-0.050, 0.122), (0.050, 0.122), (0.104, 0.062), (0.096, -0.052), (0.040, -0.116), (-0.040, -0.116),
               (-0.096, -0.052), (-0.104, 0.062)]
    shape = kit.by_length(kit.round_outline(octagon, 0.034, 5), 30 if p.lod == 0 else (14 if p.lod == 1 else 8))

    def ring(z, k, dy=0.0):
        return [V((x * k, cy + dy + y * k, z)) for x, y in shape]

    back = cowl(p, [(front + 0.010, 0.99, 0.0), (front + 0.032, 1.11, 0.004), (front + 0.062, 1.12, 0.007),
                    (front + 0.095, 1.02, 0.010), (front + 0.122, 0.85, 0.011), (front + 0.140, 0.62, 0.012),
                    (front + 0.148, 0.30, 0.012)], 0)
    loft(p, [ring(z, k, dy) for z, k, dy in back], "paint", PAINT, caps=(False, True))
    loft(p, [ring(front + 0.010, 0.99), ring(front - 0.004, 0.91), ring(front + 0.010, 0.84)], "gloss", caps=(False, False), wound=True)
    # a flat mirrored back with two bowls in it
    loft(p, [ring(front + 0.010, 0.84), ring(front + 0.050, 0.72)], "reflector", PLAIN, HEAD, caps=(False, True), wound=True)
    if p.lod == 0:
        for dy, r in ((0.026, 0.050), (-0.052, 0.034)):
            lathe(p, (0, cy + dy, front + 0.046), (0, 0, -1), [(0.012, 0.002), (r * 0.7, 0.012), (r, 0.028)], "chrome",
                  segs=14)
            ball(p, (0, cy + dy, front + 0.040), (0.012, 0.012, 0.012), "led", lamp=HEAD, segs=10, rows=5)
    lamp_lens(p, (0, cy, front + 0.002), ring(front + 0.002, 0.87), 0.016)
    for s in SIDES:
        tube(p, [(s * 0.008, cy + 0.134, front + 0.020), (s * 0.058, cy + 0.133, front + 0.022),
                 (s * 0.108, cy + 0.076, front + 0.040)], 0.005, "led", lamp=HEAD, sides=8, flat=0.55)
    if p.lod < 2:
        def visor(u, v):
            x = (u - 0.5) * (0.17 - 0.09 * v)
            return V((x, cy + 0.138 + 0.075 * v - 1.2 * x * x, front + 0.040 + 0.075 * v + 1.6 * x * x)), V((x * 3, 0.7, -0.8))

        shell(p, visor, 8, 4, 0.004 if p.lod == 0 else 0.0, "gloss")
    lamp_mount(p, kind, cy, front)


def indicator(p, root, end, s, kind, facing):
    """One on a stalk: a rounded black body closed by a domed bulb. facing: -1 forward, 1 back."""
    lamp = LEFT if s < 0 else RIGHT
    root, end = V(root), V(end)
    tube(p, [root, end], 0.0075, "rubber", sides=6, caps=False)
    if kind != "b":
        c = end + V((s * 0.012, 0, 0))
        lathe(p, c, (0, 0, facing), [(0.0, -0.032), (0.018, -0.027), (0.027, -0.014), (0.029, 0.0), (0.0245, 0.003)],
              "black", segs=14)
        lathe(p, c, (0, 0, facing), [(0.0255, 0.001), (0.0245, 0.013), (0.018, 0.024), (0.009, 0.030), (0.0, 0.031)],
              "amber", segs=14, lamp=lamp)
    else:
        ball(p, end + V((s * 0.022, 0, -facing * 0.004)), (0.042, 0.017, 0.018), "black", segs=12, rows=5, power=0.7)
        ball(p, end + V((s * 0.024, 0, facing * 0.010)), (0.037, 0.014, 0.014), "amber", lamp=lamp, segs=12, rows=5,
             power=0.7)


def mudguard(p, centre, radius, a0, a1, half_width, tile="paint", slot=PAINT, droop=0.028, thick=0.006, n=19):
    """An arc of pressed sheet over a wheel, round in section, its edges rolled into a lip. Angles from
    straight up, positive towards the back."""
    c = V(centre)
    hw = half_width
    edge = -droop
    if p.lod == 0:
        outer = [(hw * s, -droop * abs(s) ** 2.4) for s in (-1.0, -0.76, -0.36, 0.0, 0.36, 0.76, 1.0)]
        lip_r = [(hw + 0.0042, edge - 0.0030), (hw + 0.0030, edge - 0.0078), (hw - 0.0015, edge - 0.0090)]
        under = [(hw * s, -droop * abs(s) ** 2.4 - thick) for s in (0.55, -0.55)]  # hardly ever seen
    else:
        outer = [(hw * s, -droop * abs(s) ** 2.4) for s in (-1.0, -0.55, 0.0, 0.55, 1.0)]
        lip_r = [(hw + 0.002, edge - 0.008)]
        under = [(0.0, -thick)]
        outer = [outer[0], outer[2], outer[4]]
        n = 7
    lip_l = [(-x, y) for x, y in reversed(lip_r)]
    section = outer + lip_r + under + lip_l
    under_from = len(outer) + len(lip_r) - 1
    under_to = under_from + len(under) + 1
    rings = []
    for j in range(n + 1):
        v = j / n
        a = a0 + (a1 - a0) * v
        # the ends come round in plan
        d = max(0.0, 1.0 - min(v, 1.0 - v) * abs(a1 - a0) * radius / 0.060)
        wide = 0.70 + 0.30 * math.sqrt(max(0.0, 1.0 - d * d))
        up = V((0, math.cos(a), math.sin(a)))
        rings.append([c + up * (radius + y) + V((x * wide, 0, 0)) for x, y in section])
        if j in (0, n):
            turn = (-0.0035 if j == 0 else 0.0035) / radius
            out = V((0, math.cos(a + turn), math.sin(a + turn)))
            shut = [c + out * (radius - droop * min(1.0, abs(x) / hw) ** 2.4 - thick / 2) + V((x * wide, 0, 0))
                    for x, _ in section]
            rings.insert(0 if j == 0 else len(rings), shut)
    n = len(rings) - 1
    start = len(p.faces)
    loft(p, rings, tile, slot, caps=(False, False), wound=True)
    # which way round depends on the arc: make the top face outwards
    f = p.faces[start + len(outer) // 2 - 1]
    pts = [p.verts[i] for i in f[0]]
    if (pts[2] - pts[0]).cross(pts[3] - pts[1]).dot(pts[0] - c) < 0:
        for k in range(start, len(p.faces)):
            p.faces[k] = (p.faces[k][0][::-1],) + p.faces[k][1:]
    m = len(section)
    for k in range(start, start + n * m):
        if under_from <= (k - start) % m < under_to:
            f = p.faces[k]
            p.faces[k] = (f[0], "black", PLAIN) + f[3:]


def shock(p, low, high, s, colour):
    low, high = V(low), V(high)
    d = high - low
    tube(p, [low, low + d * 0.55], 0.0085, "chrome", sides=8, caps=False)
    tube(p, [low + d * 0.48, high], 0.022, "black", sides=12)
    for end in (low, high):
        lathe(p, end - V((0.018, 0, 0)), (1, 0, 0), [(0.0, 0), (0.019, 0), (0.019, 0.036), (0.0, 0.036)], "steel", segs=8)
    if p.lod == 2:
        return
    u = d.normalized()
    a = u.cross(V((1, 0, 0))).normalized()
    b = u.cross(a)
    if p.lod:  # further off the coils are one sleeve of their colour
        first = len(p.faces)
        tube(p, [low + d * 0.10, low + d * 0.84], 0.031, "chrome" if colour is None else "paint", sides=14, caps=False)
        if colour is not None:
            tinted(p, first, colour)
        for t in (0.09, 0.86):
            tube(p, [low + d * t, low + d * (t + 0.025)], 0.037, "black", sides=12)
        return
    turns = 9
    per = 7  # nine turns of seven steps: a dense spring
    pts = []
    for i in range(turns * per + 1):
        t = i / (turns * per)
        ang = 2 * math.pi * turns * t
        pts.append(low + d * (0.10 + 0.74 * t) + a * math.cos(ang) * 0.030 + b * math.sin(ang) * 0.030)
    first = len(p.faces)
    tube(p, pts, 0.0065, "chrome" if colour is None else "paint", sides=4, caps=False)
    if colour is not None:
        tinted(p, first, colour)
    for t in (0.09, 0.86):
        tube(p, [low + d * t, low + d * (t + 0.025)], 0.037, "black", sides=13)


def bolt(p, at, out, r=0.0065):
    if p.lod:
        return
    lathe(p, at, out, [(r * 1.45, -0.002), (r * 1.35, 0.0015), (r, 0.006), (0.0, 0.0065)], "steel", segs=5)


def cover_disc(p, s, x, y, z, r, tile, bolts):
    """A domed engine cover with a joint flange, its bolts and a cap."""
    profile = [(r * 1.04, -0.012), (r * 1.03, 0.006), (r * 0.93, 0.012), (r * 0.87, 0.034), (r * 0.70, 0.049),
               (r * 0.48, 0.056), (0.0, 0.062)]
    if p.lod:
        profile = [profile[i] for i in (0, 2, 4, 6)]
    lathe(p, (s * x, y, z), (s, 0, 0), profile, tile, segs=28)
    for k in range(bolts):
        a = 2 * math.pi * k / bolts + 0.3
        bolt(p, (s * (x + 0.006), y + math.cos(a) * r * 0.975, z + math.sin(a) * r * 0.975), (s, 0, 0), 0.0058)


def engine(p, kind):
    lod = p.lod
    case_tile = "engine" if kind == "b" else "alu"
    # crankcase in two halves with the joint between them
    case = [(-0.180, 0.405), (-0.135, 0.315), (0.000, 0.282), (0.120, 0.300), (0.178, 0.385), (0.150, 0.465), (0.040, 0.505),
            (-0.070, 0.492), (-0.135, 0.470)]
    for s in SIDES:
        plate(p, case, 0.090, (s * 0.047, 0, 0), (0, 0, 1), (0, 1, 0), case_tile, bevel=0.016)
    if lod == 0:
        plate(p, case, 0.008, (0, 0, 0), (0, 0, 1), (0, 1, 0), "steel", bevel=0.0)
        for z, y in case[1::3]:
            for s in SIDES:
                bolt(p, (s * 0.092, y + (0.014 if y < 0.39 else -0.014), z * 0.90), (s, 0, 0), 0.005)
    # clutch on the right, generator and sprocket covers on the left
    cover_disc(p, 1.0, 0.100, 0.392, 0.030, 0.108, case_tile, 5)
    cover_disc(p, -1.0, 0.098, 0.400, -0.048, 0.094, case_tile, 5)
    plate(p, [(0.030, 0.345), (0.150, 0.340), (0.172, 0.385), (0.140, 0.430), (0.040, 0.420)], 0.030, (-0.104, 0, 0),
          (0, 0, 1), (0, 1, 0), "black", bevel=0.010)
    if lod == 0:
        lathe(p, (0.160, 0.392, 0.030), (1, 0, 0), [(0.030, -0.002), (0.028, 0.006), (0.010, 0.008), (0.0, 0.008)], "chrome",
              segs=18)
        lathe(p, (-0.158, 0.400, -0.048), (-1, 0, 0), [(0.026, -0.002), (0.024, 0.006), (0.0, 0.007)], "chrome", segs=6)
        # oil filler on the clutch cover's shoulder
        lathe(p, (0.118, 0.488, 0.075), (0.35, 1, 0.2), [(0.018, -0.010), (0.018, 0.008), (0.022, 0.010), (0.021, 0.022),
                                                         (0.0, 0.024)], "black", segs=12)
    # barrel and head with real fins, leaning forward
    tilt = rot_x(-0.26)
    foot = V((0.0, 0.462, -0.052))
    axis = tilt @ V((0, 1, 0))
    u, v = V((1, 0, 0)), tilt @ V((0, 0, 1))

    def fin(at, wide, deep, thick, tile):
        a, b = wide / 2, deep / 2
        if tile == "alu" and p.lod == 0:  # the thin outer edges, their corners round
            outline = kit.round_outline([(-a, -b), (a, -b), (a, b), (-a, b)], min(a, b) * 0.55, 2)
        else:
            outline = [(-a * 0.62, -b), (a * 0.62, -b), (a, -b * 0.55), (a, b * 0.55), (a * 0.62, b), (-a * 0.62, b),
                       (-a, b * 0.55), (-a, -b * 0.55)]
        plate(p, outline, thick, at, u, v, tile, bevel=0.0)

    tube(p, [foot - axis * 0.02, foot + axis * 0.150], 0.060, "engine", sides=8, caps=False)
    fins = 7 if lod == 0 else 3
    for i in range(fins):
        t = i / (fins - 1)
        wide = 0.176 + 0.034 * t
        at = foot + axis * (0.008 + 0.108 * t)
        fin(at, wide - 0.010, wide - 0.008, 0.0078 if lod == 0 else 0.018, "engine")
        if lod == 0:
            fin(at, wide, wide + 0.002, 0.0028, "alu")
    head = foot + axis * 0.150
    box(p, head, (0.140, 0.052, 0.150), "engine", r=0.010, basis=tilt)
    if lod == 0:
        for dy in (-0.014, 0.010):
            fin(head + axis * dy, 0.200, 0.196, 0.0034, "alu")
    top = foot + axis * 0.192
    box(p, top, (0.118, 0.034, 0.124), "engine" if kind == "b" else "alu", r=0.015, basis=tilt)
    if lod < 2:
        for dz in (-0.040, 0.040):
            cap = top + tilt @ V((0, 0.014, dz))
            box(p, cap, (0.070, 0.020, 0.032), "alu", r=0.008, basis=tilt)
            for dx in (-0.044, 0.044):
                bolt(p, top + tilt @ V((dx, 0.016, dz)), axis, 0.0055)
        # cam chain tunnel up the right side
        tube(p, [(0.066, 0.470, -0.030), (0.072, 0.545, -0.052), (0.066, 0.625, -0.084)], 0.020, case_tile, sides=10, flat=1.5,
             up=(0, 0, 1))
        # plug, its cap and lead on the left
        plug = head + V((-0.108, 0.004, -0.012))
        tube(p, [head + V((-0.060, 0, -0.008)), plug], 0.011, "steel", sides=8)
        tube(p, [plug + V((0.012, 0, 0)), plug + V((-0.014, 0.004, 0))], 0.0165, "black", sides=10)
        tube(p, [plug + V((-0.010, 0.004, 0)), plug + V((-0.014, 0.052, 0.030)), (-0.050, 0.700, -0.020), (-0.02, 0.705, 0.02)],
             0.0048, "gloss", sides=6, per=5)
        # exhaust flange
        for dx in (-0.024, 0.024):
            bolt(p, (0.035 + dx, 0.628, -0.174), (0, 0, -1), 0.007)
        box(p, (0.035, 0.622, -0.168), (0.066, 0.040, 0.016), "steel", r=0.006)
        # intake, carburettor with float bowl and slide cap, the duct to the air box and the fuel hose
        tube(p, [(0, 0.615, -0.040), (0, 0.628, 0.022), (0, 0.600, 0.062)], 0.022, "steel", sides=10, per=3)
        lathe(p, (0.0, 0.586, 0.082), (0, 1, 0), [(0.0, -0.078), (0.032, -0.074), (0.035, -0.038), (0.022, -0.028),
                                                  (0.033, -0.010), (0.033, 0.030), (0.022, 0.040), (0.018, 0.058),
                                                  (0.0, 0.060)], "alu", segs=14)
        tube(p, [(0.026, 0.590, 0.082), (0.060, 0.590, 0.082)], 0.008, "steel", sides=8)
        tube(p, [(0, 0.590, 0.100), (0, 0.592, 0.168)], 0.030, "rubber", sides=14)
        tube(p, [(-0.050, 0.722, -0.045), (-0.072, 0.660, 0.020), (-0.046, 0.575, 0.075), (-0.022, 0.560, 0.082)], 0.0052,
             "gloss", sides=6, per=6)
        tube(p, [(0.02, 0.52, 0.085), (0.082, 0.49, 0.06), (0.105, 0.40, -0.01)], 0.0045, "gloss", sides=6, per=5)
    # air box, battery box and the inner guard: the space behind the engine is full, as it should be
    box(p, (0.0, 0.610, 0.232), (0.176, 0.150, 0.152), "black", r=0.026)
    box(p, (0.0, 0.520, 0.248), (0.150, 0.120, 0.135), "black", r=0.022)
    if lod < 2:
        plate(p, [(0.150, 0.470), (0.300, 0.470), (0.360, 0.600), (0.300, 0.660), (0.170, 0.640)], 0.165, (0, 0, 0),
              (0, 0, 1), (0, 1, 0), "black", bevel=0.020)


def exhaust(p, kind):
    lod = p.lod
    head = V((0.035, 0.625, -0.163))
    tube(p, [head, (0.062, 0.585, -0.228), (0.112, 0.400, -0.242), (0.140, 0.262, -0.170), (0.150, 0.250, 0.020),
             (0.158, 0.285, 0.240)], 0.0185, {"a": "gloss", "b": "gloss", "c": "chrome"}[kind], sides=11, per=7,
         caps=False)
    a, b = V((0.156, 0.281, 0.215)), V((0.176, 0.370, 0.880))
    u = (b - a).normalized()
    length = (b - a).length
    body = [(0.018, 0.0), (0.034, 0.05), (0.040, 0.14), (0.047, length - 0.05), (0.044, length - 0.008), (0.030, length),
            (0.016, length + 0.001)]
    pipe = "chrome" if kind == "c" else "gloss"
    lathe(p, a, u, body, [pipe, pipe, pipe, pipe, "chrome", "black"], segs=20)
    lathe(p, b + u * 0.001, u, [(0.016, 0.0), (0.014, -0.03), (0.0, -0.03)], "black", segs=12)
    if lod == 2:
        return
    # heat shield: half a sleeve on the outer side, slotted
    side = u.cross(V((0, 1, 0))).normalized()
    if side.x < 0:
        side = -side
    up = side.cross(u).normalized()
    if up.y < 0:
        up = -up

    def shield(uu, vv):
        ang = -0.55 + uu * 1.75
        n = side * math.cos(ang) + up * math.sin(ang)
        return a + u * (0.17 + vv * (length - 0.25)) + n * (0.052 + 0.001 * vv * 8), n

    shell(p, shield, 7, 5, 0.004, "black" if kind == "b" else "chrome")
    if lod == 0:
        for k in range(5):
            t = 0.25 + k * 0.075
            c, n = shield(0.45, (t - 0.17) / (length - 0.25))
            box(p, c + n * 0.001, (0.004, 0.012, 0.040), "black", r=0.0,
                basis=Matrix((n, u.cross(n), u)).transposed())
        for t in (0.04, 0.96):
            c, n = shield(0.3, t)
            tube(p, [c - n * 0.028, c], 0.007, "steel", sides=6)
            ball(p, c + n * 0.002, (0.008, 0.008, 0.008), "chrome", segs=8, rows=4)


def drivetrain(p, kind):
    lod = p.lod
    ax = AXLE_R[kind]
    pivot = V((0, 0.385, 0.150))
    for s in SIDES:
        tube(p, [(s * 0.082, pivot.y, pivot.z), (s * 0.090, (pivot.y + ax.y) / 2 - 0.004, 0.40), (s * 0.092, ax.y, ax.z + 0.035)],
             0.022, "gloss", sides=8, per=2, flat=1.35, up=(1, 0, 0))
        lathe(p, (s * 0.105, ax.y, ax.z), (s, 0, 0), [(0.015, -0.008), (0.015, 0.012), (0.007, 0.018), (0.0, 0.018)],
              "steel", segs=10)
    tube(p, [(-0.11, pivot.y, pivot.z), (0.11, pivot.y, pivot.z)], 0.018, "steel", sides=10)

    # the chain case: round the front sprocket, back round the rear one
    def stadium(c1, r1, c2, r2, n):
        out = []
        d = math.atan2(c2[1] - c1[1], c2[0] - c1[0])
        for i in range(n + 1):
            a = d + math.pi / 2 + math.pi * i / n
            out.append((c1[0] + math.cos(a) * r1, c1[1] + math.sin(a) * r1))
        for i in range(n + 1):
            a = d - math.pi / 2 + math.pi * i / n
            out.append((c2[0] + math.cos(a) * r2, c2[1] + math.sin(a) * r2))
        return out

    n = 9 if lod == 0 else 3
    outline = stadium((0.095, 0.375), 0.062, (ax.z, ax.y), 0.108, n)
    plate(p, outline, 0.034, (-0.107, 0, 0), (0, 0, 1), (0, 1, 0), "black" if kind == "b" else "gloss", bevel=0.012)
    if lod == 0:
        tube(p, [(-0.126, 0.405, 0.16), (-0.126, 0.375, 0.50)], 0.008, "gloss", sides=6)
        lathe(p, (-0.124, ax.y, ax.z), (-1, 0, 0), [(0.030, 0.0), (0.028, 0.006), (0.0, 0.007)], "black", segs=14)
    # shocks
    for s in SIDES:
        shock(p, (s * 0.128, ax.y + 0.038, ax.z - 0.060), (s * 0.128, 0.668, 0.535), s, SPRING[kind])
    # rear drum: its arm and brake rod
    if lod == 0:
        tube(p, [(0.10, ax.y - 0.01, ax.z), (0.105, ax.y - 0.085, ax.z - 0.03)], 0.009, "steel", sides=8)
        tube(p, [(0.105, ax.y - 0.085, ax.z - 0.03), (0.135, 0.235, 0.10), (0.175, 0.245, -0.02)], 0.0045, "steel", sides=6)
        tube(p, [(0.175, 0.245, -0.02), (0.205, 0.265, -0.145)], 0.012, "steel", sides=8)
        box(p, (0.212, 0.268, -0.150), (0.052, 0.014, 0.030), "rubber", r=0.004)
        # gear lever, left
        tube(p, [(-0.12, 0.33, -0.05), (-0.185, 0.305, -0.13), (-0.185, 0.305, -0.175)], 0.008, "steel", sides=6)
        tube(p, [(-0.155, 0.305, -0.175), (-0.225, 0.305, -0.175)], 0.011, "rubber", sides=8)
    # kick start, right
    tube(p, [(0.120, 0.395, 0.070), (0.176, 0.400, 0.072), (0.188, 0.50, 0.135), (0.188, 0.545, 0.172)], 0.0105,
         "chrome", sides=8, per=3)
    tube(p, [(0.160, 0.548, 0.178), (0.232, 0.548, 0.178)], 0.0135, "rubber", sides=10)


STAND_LEAN = math.radians(9.5)


def side_stand(p):
    """Let down on the left while the bike is parked. It is drawn for a bike leaning STAND_LEAN to the
    left, so that its foot then lies flat on the ground (y = 0)."""
    foot = V((-0.235, 0.235 * math.tan(STAND_LEAN), 0.130))
    up = V((math.sin(STAND_LEAN), math.cos(STAND_LEAN), 0.0))
    tube(p, [(-0.090, 0.272, 0.110), (-0.145, 0.220, 0.118), foot + up * 0.010], 0.0115, "black", sides=8)
    lathe(p, foot, up, [(0.0, 0.0), (0.030, 0.0), (0.029, 0.007), (0.012, 0.012), (0.0, 0.013)], "black", segs=14)


def pegs(p):
    for s in SIDES:
        tube(p, [(0.0, 0.272, PEG.z), (s * 0.20, 0.298, PEG.z)], 0.012, "black", sides=8)
        tube(p, [(s * 0.185, 0.298, PEG.z), (s * 0.285, 0.298, PEG.z)], 0.017, "rubber", sides=12)
        tube(p, [(s * 0.098, 0.556, 0.362), (s * 0.150, 0.430, 0.425), (s * 0.19, 0.390, PILLION_PEG.z)], 0.011, "black",
             sides=8, per=3)
        tube(p, [(s * 0.170, 0.390, PILLION_PEG.z), (s * 0.275, 0.390, PILLION_PEG.z)], 0.016, "rubber", sides=10)


def frame(p, kind):
    lod = p.lod
    h = fork_z(kind, 0.85) + 0.05
    tube(p, [(0, 0.90, h), (0, 0.80, -0.165), (0, 0.69, 0.02), (0, 0.66, 0.20), (0, 0.665, 0.52)], 0.028, "gloss",
         sides=7, per=3, caps=False)
    tube(p, [(0, 0.80, h - 0.03), (0, 0.55, -0.262), (0, 0.305, -0.158), (0, 0.268, -0.02), (0, 0.29, 0.115),
             (0, 0.40, 0.165), (0, 0.66, 0.20)], 0.022, "gloss", sides=7, per=3, caps=False)
    for s in SIDES:
        tube(p, [(s * 0.035, 0.66, 0.18), (s * 0.100, 0.672, 0.33), (s * 0.110, 0.678, 0.55), (s * 0.085, 0.686, 0.86)],
             0.017, "gloss", sides=6, per=3, caps=False)
        tube(p, [(s * 0.072, 0.40, 0.165), (s * 0.106, 0.59, 0.42), (s * 0.110, 0.678, 0.54)], 0.015, "gloss", sides=8,
             per=3)
    if lod == 0:
        tube(p, [(0, 0.475, 0.11), (0, 0.40, 0.165)], 0.012, "gloss", sides=8)
        # horn
        lathe(p, (0, 0.735, h - 0.085), (0, 0, -1), [(0.0, -0.012), (0.042, -0.006), (0.048, 0.016), (0.030, 0.012),
                                                     (0.0, 0.020)], "black", segs=14)
        # battery and tool box behind the covers
        box(p, (0.0, 0.565, 0.285), (0.150, 0.120, 0.085), "black", r=0.014)
        # centre stand, up
        tube(p, [(-0.09, 0.27, 0.11), (-0.11, 0.205, 0.215), (0.11, 0.205, 0.215), (0.09, 0.27, 0.11)], 0.012, "black",
             sides=8)
        tube(p, [(-0.092, 0.270, 0.110), (0.092, 0.270, 0.110)], 0.012, "black", sides=8)
        for s in SIDES:
            bolt(p, (s * 0.095, 0.270, 0.110), (s, 0, 0))


# The seat: z, height of the top on the middle line, half width, thickness. Its lower edge is one
# nearly straight line (0.684 under the rider, rising over the tail shell); the top dips for the
# rider and rises gently for the passenger.
SEAT_FRONT = [(-0.070, 0.905, 0.050, 0.030), (-0.030, 0.868, 0.080, 0.070), (0.025, 0.818, 0.108, 0.114),
              (0.085, 0.801, 0.122, 0.117)]
SEAT_KEYS = {
    "a": SEAT_FRONT + [(0.17, 0.795, 0.129, 0.111), (0.28, 0.799, 0.142, 0.115), (0.37, 0.815, 0.153, 0.126),
                       (0.45, 0.827, 0.160, 0.133), (0.57, 0.832, 0.163, 0.129), (0.70, 0.835, 0.162, 0.122),
                       (0.82, 0.837, 0.158, 0.115), (0.925, 0.833, 0.148, 0.105)],
    "b": SEAT_FRONT + [(0.19, 0.796, 0.126, 0.112), (0.255, 0.801, 0.134, 0.117), (0.335, 0.832, 0.150, 0.146),
                       (0.45, 0.838, 0.160, 0.144), (0.57, 0.838, 0.162, 0.135), (0.72, 0.842, 0.160, 0.128),
                       (0.82, 0.842, 0.156, 0.120), (0.925, 0.838, 0.146, 0.108)],
}
SEAT_Z = (-0.070, 0.924)
SEAT_PIPE, SEAT_HEM = 3, 6             # where along a section the piping and the hem run
END_FRONT, END_BACK = 0.022, 0.058     # over which the ends come round
GROOVES = (0.230, 0.325, 0.420, 0.515, 0.610, 0.705, 0.800)


def seat_shape(z, kind):
    """Top, half width and thickness at a station, ends rounded off."""
    keys = SEAT_KEYS["b" if kind == "b" else "a"]
    h, w, t = (float(v) for v in kit.pchip([k[0] for k in keys], [k[1:] for k in keys], [z])[0])
    for d, reach, dw, dh, dt in ((z - SEAT_Z[0], END_FRONT, 0.018, 0.006, 0.010),
                                 (SEAT_Z[1] - z, END_BACK, 0.050, 0.026, 0.046)):
        k = max(0.0, min(1.0, 1.0 - d / reach))
        f = 1.0 - math.sqrt(max(0.0, 1.0 - k * k))
        w, h, t = w - dw * f, h - dh * f, t - min(dt, t * 0.55) * f
    return h, w, t


def seat_section(z, kind, lod, grow=0.0, groove=0.0):
    """One ring of the mattress: a rounded top, soft sides and a flat lower edge. The point order: the
    right half from the middle of the top down to the middle of the underside, then the left half back."""
    h, w, t = seat_shape(z, kind)
    h, w, t = h + grow, w + grow, t + grow * 2
    r = min(0.040, t * 0.38, w * 0.38)
    cy = h - 0.007 - r
    arc = lambda a: (w - r + r * math.cos(math.radians(a)), cy + r * math.sin(math.radians(a)))
    low = h - t
    if lod == 0:
        half = [(0.0, h), (w * 0.48, h - 0.0022), arc(90), arc(55), arc(18), (w - 0.0005, low + (cy - low) * 0.45),
                (w - 0.002, low + 0.006), (w - 0.013, low), (0.0, low + 0.004)]
        deep = [1.0, 1.0, 1.0, 0.8, 0.4, 0.1]
    else:
        half = [(0.0, h), (w * 0.62, h - 0.005), arc(60), arc(10), (w - 0.002, low + 0.008), (w - 0.016, low),
                (0.0, low + 0.004)]
        deep = [1.0, 1.0, 0.7, 0.2]
    if lod == 2:
        half = [half[0], half[2], half[3], half[5], half[6]]
        deep = []
    pts = []
    for i, (x, y) in enumerate(half):
        g = groove * (deep[i] if i < len(deep) else 0.0)
        pts.append(V((x - g * 0.5 * (x / w) ** 3, y - g, z)))
    return pts + [V((-q.x, q.y, q.z)) for q in pts[-2:0:-1]]


def seat_stations(lod, ribbed):
    """(z, depth of the stitched groove there)."""
    z0, z1 = SEAT_Z
    if lod:
        inner = 5 if lod == 1 else 4
        zs = [z0, z0 + END_FRONT] + [z0 + (z1 - END_BACK - z0) * i / inner for i in range(1, inner + 1)] \
            + [z1 - END_BACK * 0.3, z1]
        return [(z, 0.0) for z in sorted(zs)]
    found = {}
    for a in (0, 35, 90):                                           # the front's rounding
        found[z0 + END_FRONT * (1 - math.cos(math.radians(a)))] = 0.0
    for a in (0, 30, 55, 74, 90):                                   # and the back's
        found[z1 - END_BACK * (1 - math.sin(math.radians(a)))] = 0.0
    taken = list(GROOVES) if ribbed else []
    z = z0 + 0.028
    while z < z1 - END_BACK - 0.01:
        if not taken or not taken[0] - 0.030 < z < taken[-1] + 0.030:
            found[z] = 0.0
        z += 0.028 if z < 0.15 else 0.050
    # low round ribs, like foam under vinyl: a soft hollow at each stitch, a gentle crown between
    for g in taken:
        for dz, depth in ((-0.019, -0.0002), (0.0, 0.0024), (0.019, -0.0002)):
            found[g + dz] = depth
    for a, b in zip(taken, taken[1:]):
        found[(a + b) / 2] = -0.0010
    return sorted(found.items())


def seat_rings(kind, lod, grow=0.0, ribbed=True):
    stations = seat_stations(lod, ribbed)
    rings = [seat_section(z, kind, lod, grow, d) for z, d in stations]
    # close the ends softly: rings drawing in towards the middle
    for end, way in ((0, -1.0), (-1, 1.0)):
        ring = rings[end]
        mid = sum(ring, V()) / len(ring)
        extra = [[mid + (q - mid) * k + V((0, 0, way * dz)) for q in ring]
                 for k, dz in (((0.74, 0.0050), (0.40, 0.0072)) if lod == 0 else ((0.6, 0.005),))]
        rings = extra[::-1] + rings if end == 0 else rings + extra
    return rings


def seat_line(rings, index, side):
    """A line along the seat through the same point of every ring; index counts down the right half."""
    n = len(rings[0])
    return [r[index if side > 0 else (n - index) % n] for r in rings]


def open_underneath(p, rings):
    """The middle of a seat's floor rests on the frame and tail shell: no face is spent on it."""
    n = len(rings[0])
    half = n // 2
    first = len(p.verts) - n * len(rings)
    floor = {half - 1, half, half + 1}
    p.faces = [f for f in p.faces if not (f[2] in (PLAIN, kit.SEAT) and len(f[0]) == 4
               and all(i >= first and (i - first) % n in floor for i in f[0]))]


def seat(p, kind):
    """The standard seat, one long mattress stitched across: flat (a), or stepped for the passenger (b)."""
    rings = seat_rings(kind, p.lod)
    loft(p, rings, "vinyl", PLAIN, wound=False)
    open_underneath(p, rings)
    if p.lod == 2:
        return
    if p.lod:
        return
    extra = 2
    for s in SIDES:
        # piping along the upper edge, and a lighter one that draws the flat lower edge
        line = seat_line(rings[extra:-extra], SEAT_PIPE if p.lod == 0 else 2, s)
        tube(p, [q + V((s * 0.0012, 0.0008, 0)) for q in line], 0.0038, "black", sides=3, caps=False)
        if p.lod == 0:
            line = seat_line(rings[extra:-extra:2], SEAT_HEM, s)
            first = len(p.faces)
            tube(p, [q + V((s * 0.0010, 0.0, 0)) for q in line], 0.0036, "vinyl", sides=3, caps=False)
            tinted(p, first, (2.6, 2.6, 2.6))


def grab_x(z, kind="a"):
    return seat_shape(z, kind)[1] + 0.020


def carrier(p, kind):
    """A slim grab rail round the back of the seat, a short lip for luggage, and its stays."""
    tile = "chrome" if kind == "c" else ("alu" if kind == "b" else "steel")
    y = GRAB.y
    side = [(grab_x(0.645) - 0.004, y - 0.004, 0.645), (grab_x(0.700), y, 0.700), (grab_x(0.780), y, 0.780),
            (grab_x(0.850), y, 0.850), (0.163, y, 0.912), (0.130, y + 0.001, 0.940), (0.070, y + 0.002, 0.949)]
    path = [(x, yy, z) for x, yy, z in side] + [(-x, yy, z) for x, yy, z in side[::-1]]
    tube(p, path, 0.0062, tile, sides=6, per=3, caps=False)
    # the lip
    tube(p, [(0.100, y + 0.001, 0.945), (0.092, y + 0.002, 0.990), (0.066, y + 0.003, 1.008), (-0.066, y + 0.003, 1.008),
             (-0.092, y + 0.002, 0.990), (-0.100, y + 0.001, 0.945)], 0.0058, tile, sides=6, per=3)
    for s in SIDES:
        tube(p, [(s * (grab_x(0.645) - 0.004), y - 0.004, 0.645), (s * 0.160, 0.735, 0.612), (s * 0.110, 0.678, 0.575)],
             0.0062, tile, sides=6, per=3)
        tube(p, [(s * grab_x(0.835), y, 0.835), (s * 0.140, 0.722, 0.835), (s * 0.088, 0.686, 0.825)], 0.0062, tile,
             sides=6, per=3)


# The bodywork under the back of the seat: z, half width, top, bottom, how square the section is.
TAIL_A = [(0.385, 0.092, 0.692, 0.640, 0.75), (0.440, 0.112, 0.698, 0.636, 0.65), (0.600, 0.116, 0.708, 0.648, 0.62),
          (0.760, 0.114, 0.718, 0.652, 0.62), (0.875, 0.106, 0.732, 0.658, 0.66), (0.940, 0.096, 0.744, 0.664, 0.72),
          (0.975, 0.080, 0.740, 0.670, 0.80), (0.992, 0.058, 0.728, 0.680, 0.90), (1.000, 0.032, 0.716, 0.692, 1.0)]
TAIL_B = [(0.385, 0.092, 0.692, 0.640, 0.75), (0.440, 0.114, 0.698, 0.636, 0.65), (0.620, 0.126, 0.712, 0.648, 0.62),
          (0.780, 0.116, 0.720, 0.662, 0.62), (0.890, 0.100, 0.740, 0.684, 0.68), (0.950, 0.076, 0.752, 0.702, 0.75),
          (0.984, 0.054, 0.752, 0.708, 0.85), (1.000, 0.028, 0.744, 0.718, 1.0)]


def tail_shell(p, keys):
    """One rounded shell from under the seat out to the lamp."""
    n = 20 if p.lod == 0 else 8
    steps = 13 if p.lod == 0 else (4 if p.lod == 1 else 3)
    z0, z1 = keys[0][0], keys[-1][0]
    zs = [z0 + (z1 - z0) * (i / steps if p.lod else math.sin(math.pi / 2 * i / steps) * 0.55 + i / steps * 0.45)
          for i in range(steps + 1)]
    got = kit.pchip([k[0] for k in keys], [k[1:] for k in keys], zs)
    loft(p, [superellipse(0, (hi + lo) / 2, z, half, (hi - lo) / 2, float(power), n)
             for z, (half, hi, lo, power) in zip(zs, got)], "paint", PAINT)


def tail(p, kind):
    """Rear mudguard, tail lamp, indicators, plate and mud flap."""
    ax = AXLE_R[kind]
    if kind != "b":
        guard = ("chrome", PLAIN) if kind == "c" else ("paint", PAINT)
        mudguard(p, (0, ax.y, ax.z), ax.y + 0.062, -0.55, 1.27, 0.082, guard[0], guard[1], droop=0.040)
        box(p, (0, 0.655, 0.640), (0.070, 0.040, 0.075), "black", r=0.008)
        for s in SIDES:
            tube(p, [(s * 0.070, 0.620, 0.560), (s * 0.108, 0.678, 0.545)], 0.010, "gloss", sides=8)
            tube(p, [(s * 0.072, 0.560, 0.880), (s * 0.088, 0.686, 0.840)], 0.008, "gloss", sides=8)
        tail_shell(p, TAIL_A)
        ball(p, (0, 0.704, 0.976), (0.058, 0.033, 0.028), "red", lamp=TAIL, segs=16, rows=8, power=0.75)
    else:
        mudguard(p, (0, ax.y, ax.z), ax.y + 0.060, -0.45, 1.15, 0.070, "black", PLAIN, droop=0.032, n=15)
        box(p, (0, 0.660, 0.648), (0.060, 0.040, 0.075), "black", r=0.008)
        tail_shell(p, TAIL_B)
        ball(p, (0, 0.727, 0.986), (0.042, 0.023, 0.024), "red", lamp=TAIL, segs=18, rows=8, power=0.7)
        if p.lod < 2:
            tube(p, [(-0.040, 0.704, 0.985), (0, 0.698, 0.998), (0.040, 0.704, 0.985)], 0.006, "red", lamp=TAIL, sides=8)
    for s in SIDES:
        indicator(p, (s * (0.035 if kind == "b" else 0.075), 0.715 if kind == "b" else 0.665, 0.930),
                  (s * 0.155, 0.715 if kind == "b" else 0.665, 0.950), s, kind, 1.0)
    # number plate on its bracket, tipped back
    tilt = rot_x(-0.24)
    centre = V((0, 0.555, 1.024))
    tube(p, [(0, 0.705, 0.920), (0, 0.598, 1.011)], 0.016, "black", sides=8, flat=2.4, up=(0, 0, 1))
    up, right = tilt @ V((0, 1, 0)), V((1, 0, 0))
    outline = [(-0.090, -0.056), (0.090, -0.056), (0.090, 0.056), (-0.090, 0.056)]
    plate(p, outline, 0.006, centre, right, up, "black", bevel=0.002,
          uv_box=atlas.uv("plate", 0, 0) + atlas.uv("plate", 1, 1) + ("plate", PLATE))
    if p.lod < 2:
        box(p, (0, 0.497, 1.035), (0.036, 0.016, 0.010), "red", r=0.003, lamp=TAIL)


def mud_flap(p, kind):
    """Rubber flaps under both guards; the rear one carries a saying."""
    ax = AXLE_R[kind]
    up = rot_x(-0.14) @ V((0, 1, 0))
    outline = [(-0.105, -0.062), (0.105, -0.062), (0.096, 0.048), (-0.096, 0.048)]
    uv = atlas.uv("saying", 0, 0) + atlas.uv("saying", 1, 1) + ("saying", SAYING)
    centre = V((0, 0.370, 1.046))
    plate(p, outline, 0.008, centre, (1, 0, 0), up, "rubber", bevel=0.002)
    face = centre + V((1, 0, 0)).cross(up) * 0.0048
    plate(p, [(-0.092, -0.014), (0.092, -0.014), (0.092, 0.014), (-0.092, 0.014)], 0.001, face - up * 0.012, (1, 0, 0), up,
          "rubber", bevel=0.0, uv_box=uv)
    end_y, end_z = (0.465, 0.955) if kind == "b" else (0.408, 0.954)
    for s in SIDES:
        tube(p, [(s * 0.05, 0.425, 1.044), (s * 0.05, end_y, end_z)], 0.008, "black", sides=6)
    a = AXLE_F[kind]
    plate(p, [(-0.062, -0.050), (0.062, -0.050), (0.056, 0.040), (-0.056, 0.040)], 0.006,
          (0, a.y + 0.072, a.z + 0.318), (1, 0, 0), rot_x(-0.28) @ V((0, 1, 0)), "rubber", bevel=0.002)


def instruments(p, kind):
    z = fork_z(kind, 1.0) - 0.028
    tilt = rot_x(0.75)
    c = V((0, 1.012, z - 0.012))
    box(p, c, (0.170 if kind == "b" else 0.150, 0.052, 0.090), "black", r=0.020, basis=tilt)
    for s in SIDES:
        tube(p, [(s * 0.052, 0.940, fork_z(kind, 0.94) + 0.012), (s * 0.040, c.y, c.z)], 0.010, "black", sides=8)
    face = c + tilt @ V((0, 0.0266, 0))
    u, v = V((1, 0, 0)), tilt @ V((0, 0, -1))
    w = 0.048 if kind == "b" else 0.040
    plate(p, [(-w, -w * 0.82), (w, -w * 0.82), (w, w * 0.82), (-w, w * 0.82)], 0.002, face, u, v, "black", bevel=0.0,
          uv_box=atlas.uv("speedo", 0, 0) + atlas.uv("speedo", 1, 1) + ("speedo", PLAIN))


def leg_guard(p, width=0.335, tile="gloss"):
    """The guard round the front of the engine, with a rest for tired feet on each side."""
    for s in SIDES:
        tube(p, [(s * 0.012, 0.605, -0.288), (s * 0.190, 0.585, -0.315), (s * width, 0.500, -0.318),
                 (s * width, 0.360, -0.288), (s * 0.215, 0.300, -0.245), (s * 0.015, 0.310, -0.185)], 0.014, tile,
             sides=9, per=5, caps=False)
        tube(p, [(s * (width - 0.008), 0.405, -0.300), (s * (width + 0.055), 0.405, -0.300)], 0.0155, "rubber", sides=10)


def side_badge(p, name, s, centre, out, w, h):
    """A badge facing out of one side, reading the right way there."""
    u = V((0, 0, -s))
    n = V((s, 0, 0))
    plate(p, [(-w / 2, -h / 2), (w / 2, -h / 2), (w / 2, h / 2), (-w / 2, h / 2)], 0.004,
          V(centre) + n * out, u, n.cross(u), "black", bevel=0.001,
          uv_box=atlas.uv(name, 0, 0) + atlas.uv(name, 1, 1) + (name, PLAIN))


# ----- the two bikes ----------------------------------------------------------------------------

# z, floor, top of the knee recess, crease, shoulder, top, half widths: recess, crease, shoulder
TANK_A = [(-0.300, 0.802, 0.836, 0.858, 0.884, 0.900, 0.022, 0.030, 0.022),
          (-0.266, 0.770, 0.820, 0.860, 0.905, 0.925, 0.040, 0.052, 0.040),
          (-0.222, 0.737, 0.815, 0.862, 0.916, 0.942, 0.059, 0.081, 0.061),
          (-0.165, 0.722, 0.805, 0.860, 0.920, 0.945, 0.100, 0.134, 0.094),
          (-0.095, 0.718, 0.795, 0.854, 0.916, 0.942, 0.078, 0.134, 0.096),
          (-0.025, 0.715, 0.780, 0.840, 0.892, 0.914, 0.070, 0.117, 0.085),
          (0.045, 0.712, 0.755, 0.790, 0.812, 0.822, 0.070, 0.096, 0.066),
          (0.174, 0.718, 0.735, 0.752, 0.764, 0.770, 0.050, 0.062, 0.042)]


TANK_NOSE = (-0.312, 0.815, 0.832, 0.853, 0.873, 0.885, 0.009, 0.013, 0.009)
# two more sections, so that the tank swells round in plan and has no corner
TANK_ROWS = sorted([TANK_NOSE] + TANK_A + [(-0.195, 0.728, 0.810, 0.861, 0.919, 0.945, 0.081, 0.111, 0.078),
                                           (-0.130, 0.719, 0.800, 0.857, 0.919, 0.944, 0.090, 0.139, 0.099)])


def tank_at(z):
    """The keys of the section at any station, smoothly."""
    return [z] + [float(v) for v in kit.pchip([k[0] for k in TANK_ROWS], [k[1:] for k in TANK_ROWS], [z])[0]]


def tank_half(k):
    """The control points of the right half of a section from the top middle round to the floor."""
    z, lo, rec, mid, sh, hi, wr, wm, ws = k
    return [(0.0, hi), (ws * 0.55, hi - (hi - sh) * 0.12), (ws, sh + (hi - sh) * 0.30), (wm * 0.96, mid + (sh - mid) * 0.40),
            (wm, mid), (wm * 0.93, mid - 0.011), (wr, rec), (wr * 0.92, lo + 0.012), (wr * 0.6, lo), (0.0, lo)]


def stations(z0, z1, n):
    """Stations along a tank, closer together at its ends where it comes round."""
    return [z0 + (z1 - z0) * (t * 0.6 + 0.4 * (1 - math.cos(math.pi * t)) / 2) for t in (i / n for i in range(n + 1))]


def tank_grid(lod):
    """The smooth surface of tank "a": stations and, at each, the right half section."""
    if lod not in GRIDS:
        zs = stations(TANK_NOSE[0], TANK_A[-1][0], (25, 8, 5)[lod])
        halves = []
        for z in zs:
            half = tank_half(tank_at(z))
            if lod == 1:
                half = [half[i] for i in (0, 2, 4, 6, 9)]
            if lod == 2:
                half = [half[i] for i in (0, 2, 4, 6, 8, 9)]
            counts = [3, 2, 2, 2, 2, 1, 1, 1, 1] if lod == 0 else [1] * (len(half) - 1)
            halves.append(kit.smooth_half(half, counts))
        GRIDS[lod] = (zs, halves)
    return GRIDS[lod]


GRIDS = {}


def tank_x(z, y, lod=0):
    """How far out the flank of the built surface is at a height."""
    zs, halves = tank_grid(lod)
    j = max(0, min(len(zs) - 2, next((i for i in range(1, len(zs)) if z <= zs[i]), len(zs) - 1) - 1))
    t = max(0.0, min(1.0, (z - zs[j]) / (zs[j + 1] - zs[j])))
    half = halves[j] * (1 - t) + halves[j + 1] * t
    best = 0.0
    for (x0, y0), (x1, y1) in zip(half, half[1:]):
        if min(y0, y1) <= y <= max(y0, y1) and abs(y1 - y0) > 1e-7:
            best = max(best, x0 + (x1 - x0) * (y - y0) / (y1 - y0))
    return float(best)


def tank_a(p):
    zs, halves = tank_grid(p.lod)
    # (the stations and the steps are spent on the top and the flanks, little on the floor nobody sees)
    loft(p, [kit.mirrored(half, z) for z, half in zip(zs, halves)], "paint", PAINT)
    if p.lod == 2:
        return
    # filler cap with its hinge and key flap
    lathe(p, (0, 0.944, -0.190), V((0, 1, 0.02)), [(0.050, -0.004), (0.048, 0.008), (0.040, 0.013), (0.0, 0.015)],
          "chrome", segs=24)
    box(p, (0, 0.961, -0.182), (0.018, 0.006, 0.034), "black", r=0.002)
    # ribbons sweeping back along the crease, and the badge above them
    lift = 0.0032 if p.lod == 0 else 0.0045
    for s in SIDES:
        for dy, slot, width, colour in ((0.004, ACCENT, 0.018, None), (-0.016, PLAIN, 0.010, (0.85, 0.52, 0.01)),
                                        (-0.030, PLAIN, 0.005, None)):
            def stripe(u, v, dy=dy, width=width):
                z = -0.268 + u * 0.338
                k = tank_at(z)
                y = k[3] + dy + (v - 0.5) * width * (0.30 + 0.8 * math.sin(math.pi * min(1.0, u * 0.9))) - 0.022 * math.sin(math.pi * u) + 0.010 * u
                y = min(y, k[4] - 0.002)
                return V((s * (tank_x(z, y, p.lod) + lift), y, z)), V((s, 0, 0))

            first = len(p.faces)
            shell(p, stripe, 17 if p.lod == 0 else 10, 3 if p.lod == 0 else 2, 0.0,
                  "chrome" if slot == PLAIN and colour is None else "paint", slot)
            if colour is not None:
                first_slot(p, first, PLAIN, colour)
        curved_badge(p, "badge_a", s, -0.180, 0.895, 0.110, 0.022, lambda z, y: tank_x(z, y, p.lod) + lift + 0.0003)


def curved_badge(p, name, s, z, y, w, h, x_at):
    """A badge lying on a curved flank, reading the right way on its side."""
    def fn(u, v):
        zz, yy = z - s * w * (u - 0.5), y + h * (0.5 - v)
        return V((s * x_at(zz, yy), yy, zz)), V((s, 0, 0))

    shell(p, fn, 10, 4, 0.0, name,
          uv_box=atlas.uv(name, 0, 0) + atlas.uv(name, 1, 1))


def panel(p, s, outline, x, bulge, roll, radius, tile="paint", slot=PAINT, back=0.006, points=24):
    """A pressed side panel on side s: an outline in (z, y) with rounded corners, a face bulging out to
    x + bulge in the middle, and an edge rolled back towards the frame. Returns x of the face at (z, y)."""
    rough = kit.round_outline(outline, radius, 6)
    n = points if p.lod == 0 else (11 if p.lod == 1 else 8)
    edge = kit.by_length(rough, n)
    cz = sum(q[0] for q in edge) / n
    cy = sum(q[1] for q in edge) / n
    area = sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(edge, edge[1:] + edge[:1]))
    inward = []
    for i in range(n):
        (az, ay), (bz, by) = edge[i - 1], edge[(i + 1) % n]
        tz, ty = bz - az, by - ay
        length = math.hypot(tz, ty) or 1.0
        way = 1.0 if area > 0 else -1.0
        inward.append((-ty / length * way, tz / length * way))
    inner = [(z + d[0] * roll, y + d[1] * roll) for (z, y), d in zip(edge, inward)]

    def face_x(z, y):
        # how far from the middle towards the face's own edge
        dz, dy = z - cz, y - cy
        rho = 0.0
        if abs(dz) + abs(dy) > 1e-9:
            for (az, ay), (bz, by) in zip(inner, inner[1:] + inner[:1]):
                ez, ey = bz - az, by - ay
                det = dz * -ey + dy * ez
                if abs(det) < 1e-12:
                    continue
                t = ((az - cz) * -ey + (ay - cy) * ez) / det
                u = (dz * (ay - cy) - dy * (az - cz)) / det
                if t > 0 and -1e-6 <= u <= 1 + 1e-6:
                    rho = max(rho, 1.0 / t)
        return x + bulge * (1.0 - min(1.0, rho) ** 2.2)

    def ring(xx, inset):
        return [V((s * xx, y + d[1] * inset, z + d[0] * inset)) for (z, y), d in zip(edge, inward)]

    rings = [ring(x - roll - back, roll * 0.35)]
    angles = (0, 30, 62, 90) if p.lod == 0 else (0, 90)
    for a in angles:
        rings.append(ring(x - roll * (1 - math.sin(math.radians(a))), roll * (1 - math.cos(math.radians(a)))))
    for k in ((0.74, 0.40) if p.lod == 0 else ()):
        rings.append([V((s * face_x(cz + (z - cz) * k, cy + (y - cy) * k), cy + (y - cy) * k, cz + (z - cz) * k))
                      for z, y in inner])
    rings.append([V((s * (x + bulge), cy, cz))] * n)
    start = len(p.faces)
    loft(p, rings, tile, slot, caps=(True, False), wound=True)
    # turn the lot if the face looks inwards
    if sum(v.x for v in facing(p, start)) * s < 0:
        for k in range(start, len(p.faces)):
            p.faces[k] = (p.faces[k][0][::-1],) + p.faces[k][1:]
    return face_x


def facing(p, start):
    """The area normals of the quarter of a loft's faces nearest its far end."""
    out = []
    for f in p.faces[-max(1, (len(p.faces) - start) // 6) - 1:-1]:
        q = [p.verts[i] for i in f[0]]
        out += [(q[i] - q[0]).cross(q[i + 1] - q[0]) for i in range(1, len(q) - 1)]
    return out


def band(p, s, face_x, line, width, slot, colour, lift=0.0016):
    """A painted stripe along a panel, following its face. line: (z, y) points."""
    path = kit.smooth_path([V((z, y, 0)) for z, y in line], 8)
    lift = lift if p.lod == 0 else 0.004

    def fn(u, v):
        f = u * (len(path) - 1)
        i = min(int(f), len(path) - 2)
        q = path[i].lerp(path[i + 1], f - i)
        d = (path[i + 1] - path[i]).normalized()
        w = width * (0.55 + 0.45 * math.sin(math.pi * (0.12 + 0.76 * u)))
        z, y = q.x - d.y * (v - 0.5) * w, q.y + d.x * (v - 0.5) * w
        return V((s * (face_x(z, y) + lift), y, z)), V((s, 0, 0))

    first = len(p.faces)
    shell(p, fn, 11 if p.lod == 0 else 8, 2, 0.0, "chrome" if slot == PLAIN and colour is None else "paint", slot)
    if colour is not None:
        tinted(p, first, colour)


def tank_b(p):
    """Creased shoulders, softly, with a shroud that runs forward and down."""
    keys = [  # z, then the right half from the top middle round to the bottom: (x, y)
        (-0.300, [(0.0, 0.884), (0.009, 0.880), (0.014, 0.862), (0.012, 0.838), (0.0, 0.828)]),
        (-0.288, [(0.0, 0.900), (0.021, 0.894), (0.032, 0.866), (0.029, 0.824), (0.020, 0.806)]),
        (-0.222, [(0.0, 0.925), (0.056, 0.912), (0.100, 0.862), (0.086, 0.790), (0.062, 0.745)]),
        (-0.160, [(0.0, 0.938), (0.082, 0.922), (0.150, 0.860), (0.104, 0.775), (0.070, 0.718)]),
        (-0.060, [(0.0, 0.922), (0.080, 0.908), (0.134, 0.856), (0.082, 0.778), (0.062, 0.718)]),
        (0.040, [(0.0, 0.868), (0.058, 0.856), (0.098, 0.818), (0.072, 0.762), (0.055, 0.715)]),
        (0.175, [(0.0, 0.772), (0.036, 0.772), (0.050, 0.756), (0.044, 0.736), (0.034, 0.722)])]
    rows = []
    for z, half in keys:
        a, b, c, d, e = (V((x, y, 0)) for x, y in half)
        before = c + (b - c).normalized() * min(0.018, (b - c).length * 0.45)
        after = c + (d - c).normalized() * min(0.018, (d - c).length * 0.45)
        pts = [a, b, before, (before + c * 2 + after) / 4, after, d, e, V((0.0, e.y - 0.001, 0))]
        rows.append([v for q in pts for v in (q.x, q.y)])
    zs = stations(keys[0][0], keys[-1][0], (19, 6, 5)[p.lod])
    got = kit.pchip([k[0] for k in keys], rows, zs)
    counts = [3, 2, 2, 2, 2, 1, 1] if p.lod == 0 else [1] * 7
    rings = []
    for z, row in zip(zs, got):
        half = [(row[i], row[i + 1]) for i in range(0, len(row), 2)]
        if p.lod:
            half = [half[i] for i in (0, 1, 3, 5, 7)]
        rings.append(kit.mirrored(kit.smooth_half(half, counts[:len(half) - 1]), z))
    loft(p, rings, "paint", PAINT)
    for s in SIDES:
        # the side extension in two pieces: painted blade and black vent behind it
        blade = [(-0.305, 0.792), (-0.245, 0.866), (-0.155, 0.862), (-0.078, 0.800), (-0.185, 0.744), (-0.312, 0.698)]
        face_x = panel(p, s, blade, 0.140, 0.012, 0.009, 0.026, back=0.016, points=20)
        if p.lod == 2:
            continue
        panel(p, s, [(-0.300, 0.718), (-0.185, 0.764), (-0.082, 0.786), (-0.130, 0.718), (-0.275, 0.668)], 0.134, 0.006,
              0.006, 0.018, "black", PLAIN, back=0.010, points=14)
        band(p, s, face_x, [(-0.272, 0.800), (-0.232, 0.832), (-0.140, 0.812)], 0.013, ACCENT, None)
        band(p, s, face_x, [(-0.270, 0.779), (-0.232, 0.806), (-0.140, 0.790)], 0.008, PLAIN, None)
        curved_badge(p, "badge_b", s, -0.205, 0.764, 0.096, 0.019, lambda z, y: face_x(z, y) + 0.002)
    if p.lod < 2:
        lathe(p, (0, 0.934, -0.185), (0, 1, 0), [(0.046, -0.004), (0.044, 0.008), (0.030, 0.016), (0.0, 0.017)], "alu",
              segs=16)


def first_slot(p, first, slot, colour):
    for k in range(first, len(p.faces)):
        f = p.faces[k]
        p.faces[k] = (f[0], f[1], slot, f[3], f[4], colour, f[6])


def side_covers(p, kind):
    for s in SIDES:
        if kind != "b":
            outline = [(0.035, 0.706), (0.200, 0.694), (0.468, 0.696), (0.405, 0.622), (0.298, 0.540), (0.138, 0.536),
                       (0.052, 0.618)]
        else:
            outline = [(0.035, 0.706), (0.230, 0.690), (0.575, 0.706), (0.440, 0.646), (0.305, 0.566), (0.165, 0.530),
                       (0.072, 0.628)]
        face_x = panel(p, s, outline, 0.124, 0.012, 0.010, 0.032, back=0.008)
        if p.lod < 2:
            for dy, slot, width, colour in ((0.0, ACCENT, 0.020, None), (-0.022, PLAIN, 0.011, (0.85, 0.52, 0.01)),
                                            (-0.037, PLAIN, 0.007, None)):
                band(p, s, face_x, [(0.075, 0.668 + dy), (0.200, 0.648 + dy), (0.385, 0.670 + dy)], width, slot, colour)
            if kind != "b":
                lathe(p, (s * (face_x(0.245, 0.575) - 0.001), 0.575, 0.245), (s, 0, 0),
                      [(0.010, 0.0), (0.009, 0.004), (0.0, 0.005)], "chrome", segs=12)


def body(kind, lod):
    """Everything of the bike but its wheels, its seat and, on a, its leg guard."""
    p = Part(lod)
    p.marks = []
    mark = lambda name: p.marks.append((name, len(p.faces)))
    mark("fork")
    fork(p, kind)
    mark("handlebar")
    handlebar(p, kind)
    mark("frame")
    frame(p, kind)
    mark("engine")
    engine(p, kind)
    mark("exhaust")
    exhaust(p, kind)
    mark("drivetrain")
    drivetrain(p, kind)
    mark("pegs")
    pegs(p)
    mark("carrier")
    carrier(p, kind)
    if kind == "c":
        # the guards as standard
        leg_guard(p, tile="chrome")
    mark("tail")
    tail(p, kind)
    mark("mud_flap")
    mud_flap(p, kind)
    mark("side_covers")
    side_covers(p, kind)
    mark("instruments")
    instruments(p, kind)
    mark("cables")
    cables(p, kind)
    if lod < 2:
        mark("mirrors")
        mirrors(p, kind)
    a = AXLE_F[kind]
    if kind != "b":
        mark("headlamp")
        headlamp_a(p, kind)
        mark("tank")
        tank_a(p)
        mark("front_guard")
        if kind == "c":
            mudguard(p, (0, a.y, a.z), a.y + 0.045, -0.80, 1.22, 0.064, "chrome", PLAIN, droop=0.030)
        else:
            mudguard(p, (0, a.y, a.z), a.y + 0.045, -0.80, 1.22, 0.064, droop=0.030)
    else:
        mark("headlamp")
        headlamp_b(p, kind)
        mark("tank")
        tank_b(p)
        mark("front_guard")
        mudguard(p, (0, a.y, a.z), a.y + 0.045, -0.95, 0.75, 0.066, droop=0.031, n=15)
        if lod == 0:
            mudguard(p, (0, a.y, a.z), a.y + 0.047, 0.60, 1.25, 0.056, "black", PLAIN, droop=0.022, n=8)
        mark("front_stays")
        # brake caliper and hose
        box(p, (-0.078, a.y + 0.075, a.z + 0.080), (0.040, 0.082, 0.052), "alu", r=0.014, basis=rot_x(0.75))
        mark("belly_pan")
        # belly pan under the engine
        if lod < 2:
            plate(p, [(-0.215, 0.305), (-0.140, 0.232), (0.090, 0.228), (0.120, 0.268), (-0.120, 0.285)], 0.130, (0, 0, 0),
                  (0, 0, 1), (0, 1, 0), "black", bevel=0.020)
    mark("front_stays")
    for y in (a.y + 0.19,):
        for s in SIDES:
            tube(p, [(s * 0.06, y + 0.15, fork_z(kind, y) - 0.02), (s * 0.084, y, fork_z(kind, y))], 0.008, "black", sides=6)
    for s in SIDES:
        # short brackets from the sliders to the guard: long stays across the wheel read as loose spokes
        low = a.y + 0.17
        for angle in (-0.45, 0.62):
            r = a.y + 0.040 - 0.012
            end = V((s * 0.050, a.y + math.cos(angle) * r, a.z + math.sin(angle) * r))
            tube(p, [(s * 0.088, low, fork_z(kind, low)), end], 0.006, "chrome" if kind == "c" else "black", sides=6)
        bolt(p, (s * 0.1105, low, fork_z(kind, low)), (s, 0, 0))
    mark("front_indicators")
    for s in SIDES:
        indicator(p, (s * 0.095, 0.835, fork_z(kind, 0.835) - 0.01), (s * 0.180, 0.835, -0.428), s, kind, -1.0)
    return p
