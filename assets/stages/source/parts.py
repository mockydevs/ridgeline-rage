"""What stands at every stage: benches, boards, helmets, bins, the lamp post, the road sign and the
bollards. model.lod: 0 close up, 1 middle, 2 far off."""
import math

from mathutils import Matrix, Vector

import kit
from kit import V, X, Y, Z

HELMETS = [(0.80, 0.07, 0.05), (0.07, 0.24, 0.55), (0.95, 0.72, 0.05), (0.92, 0.92, 0.90)]


def solid_box(model, centre, size):
    model.boxes.append([round(a, 3) for a in (*centre, *size)] + [model.anchor])


def solid_tube(model, a, b, radius):
    model.tubes.append([round(c, 3) for c in (*a, *b, radius)])


def bolt(model, at, axis=Y, r=0.014):
    if model.lod or (model.lean and r < 0.01):
        return
    a = Vector(axis).normalized()
    kit.lathe(model, Vector(at) - a * 0.002, a, [(r, 0), (r, 0.015), (0, 0.019)], "steel", 6, name="bolt")


def base_plate(model, x, z, w, d, y=0.0, tile="charcoal"):
    """A plate on the paving with its bolts, and the footing that carries it down into the ground."""
    if model.lod == 2:
        return
    kit.box(model, V(x, y + 0.012, z), V(w, 0.018, d), tile, 0.005 if w > 0.2 else 0.0, name="base")
    if model.lod == 0:
        for sx in (-1, 1):
            for sz in (-1, 1):
                bolt(model, V(x + sx * (w / 2 - 0.035), y + 0.02, z + sz * (d / 2 - 0.035)))
    kit.box(model, V(x, y - 0.12, z), V(w - 0.03, 0.25, d - 0.03), "concrete", 0.0, name="footing")


def bench(model, cx, width, front, back):
    """Timber slats on a steel frame, with a back that leans and two armrests. Seat top at 0.45."""
    seat_back = front - 0.45
    if model.lod == 2:
        return
    solid_box(model, (cx, 0.24, front - 0.21), (width, 0.48, 0.44))
    solid_box(model, (cx, 0.68, back + 0.08), (width, 0.45, 0.12))
    if model.lod == 1:
        kit.box(model, V(cx, 0.43, front - 0.22), V(width, 0.045, 0.43), "timber", name="seat")
        kit.box(model, V(cx, 0.76, back + 0.095), V(width, 0.3, 0.035), "timber", name="backrest")
        for s in (-1, 1):
            kit.box(model, V(cx + s * (width / 2 - 0.16), 0.2, front - 0.22), V(0.05, 0.42, 0.34), "charcoal", name="frame")
        return
    for k in range(4):
        kit.box(model, V(cx, 0.431, front - 0.047 - k * 0.11), V(width, 0.038, 0.094), "timber", 0.008, name="slat")
    lean = Matrix.Rotation(-0.16, 3, "X")
    for k, y in enumerate((0.64, 0.755, 0.87)):
        kit.box(model, V(cx, y, back + 0.115 - 0.017 * k), V(width, 0.095, 0.03), "timber", 0.008, basis=lean, name="slat")
    for s in (-1, 1):
        x = cx + s * (width / 2 - 0.16)
        for k in range(4):  # bolt heads through the slats into the frame
            bolt(model, V(x, 0.45, front - 0.047 - k * 0.11), r=0.006)
        # frame: front leg, seat bearer, rear leg running up as the back's upright
        kit.square(model, [V(x, -0.1, front - 0.06), V(x, 0.392, front - 0.06)], 0.05, 0.05, "charcoal", up=Z)
        kit.square(model, kit.arc(V(x, -0.1, back + 0.13), V(x, 0.40, back + 0.12), V(x, 0.93, back + 0.055), 0.12),
                   0.05, 0.05, "charcoal", up=X)
        kit.square(model, [V(x, 0.39, back + 0.1), V(x, 0.39, front - 0.03)], 0.05, 0.045, "charcoal")
        for z in (front - 0.06, back + 0.13):
            base_plate(model, x, z, 0.11, 0.11)
    for s in (-1, 1):
        x = cx + s * (width / 2 - 0.035)
        kit.tube(model, kit.arc(V(x, 0.42, front - 0.07), V(x, 0.66, front - 0.07), V(x, 0.66, back + 0.1), 0.08),
                 0.019, "charcoal", 8, name="arm")
        kit.box(model, V(x, 0.69, seat_back + 0.21), V(0.062, 0.028, 0.34), "timber", 0.009, name="armrest")
        kit.square(model, [V(x - s * 0.13, 0.385, front - 0.07), V(x + s * 0.01, 0.405, front - 0.07)], 0.03, 0.03,
                   "charcoal", up=Y)


def board(model, name, x, y, z, w, h, frame="alu"):
    """A printed board on the wall, facing +Z, its back at z."""
    if model.lod == 2:
        return
    if model.lod == 0:
        kit.box(model, V(x, y, z + 0.012), V(w + 0.05, h + 0.05, 0.024), frame, 0.006, name="board")
        kit.decal(model, name, V(x, y, z + 0.0252), X, Y, w, h)
        for sx in (-1, 1):
            for sy in (-1, 1):
                bolt(model, V(x + sx * (w / 2 + 0.008), y + sy * (h / 2 + 0.008), z + 0.02), Z, 0.006)
    else:
        kit.box(model, V(x, y, z + 0.012), V(w + 0.05, h + 0.05, 0.024), frame, name="board")
        kit.decal(model, name, V(x, y, z + 0.027), X, Y, w, h)


def clock(model, x, y, z):
    if model.lod:
        return
    kit.lathe(model, V(x, y, z), Z, [(0, 0), (0.165, 0), (0.17, 0.01), (0.17, 0.04), (0.16, 0.05), (0.145, 0.05),
                                     (0.14, 0.038), (0, 0.038)], "charcoal", 28, name="clock")
    kit.decal(model, "clock", V(x, y, z + 0.0395), X, Y, 0.28, 0.28, round_=28)


def mirror(model, x, y, z):
    if model.lod:
        return
    kit.box(model, V(x, y, z + 0.012), V(0.23, 0.37, 0.024), "charcoal", 0.008, name="mirror")
    kit.box(model, V(x, y, z + 0.022), V(0.19, 0.33, 0.008), "mirror", 0.002, name="glass")


def first_aid(model, x, y, z):
    if model.lod == 2:
        return
    kit.box(model, V(x, y, z + 0.05), V(0.26, 0.26, 0.1), "white", 0.012, name="firstaid")
    kit.decal(model, "firstaid", V(x, y, z + 0.1015), X, Y, 0.18, 0.18)
    if model.lod == 0:
        kit.box(model, V(x + 0.11, y, z + 0.102), V(0.012, 0.05, 0.008), "steel", 0.003, name="latch")


def sockets(model, cx, y, z):
    """A shelf to charge phones on, with its sockets above and two phones left there."""
    if model.lod == 2:
        return
    kit.box(model, V(cx, y, z + 0.08), V(0.84, 0.032, 0.17), "timber", 0.006, name="shelf")
    kit.box(model, V(cx, y + 0.12, z + 0.015), V(0.6, 0.17, 0.03), "charcoal", 0.008, name="socketplate")
    kit.decal(model, "sockets", V(cx, y + 0.12, z + 0.0312), X, Y, 0.52, 0.13)
    if model.lod:
        return
    for s in (-0.34, 0.34):
        kit.plate(model, [(0, 0), (0.13, 0), (0, -0.11)], 0.012, V(cx + s, y - 0.014, z + 0.005), Z, Y, "charcoal",
                  name="bracket")
    for px, turn in ((cx - 0.22, 0.25), (cx + 0.19, -0.4)):
        spin = Matrix.Rotation(turn, 3, "Y")
        kit.box(model, V(px, y + 0.021, z + 0.09), V(0.075, 0.01, 0.145), "black", 0.004, basis=spin, name="phone")
        kit.box(model, V(px, y + 0.0265, z + 0.09), V(0.066, 0.002, 0.132), "solar", 0.0, basis=spin, name="screen")
        kit.tube(model, [V(px, y + 0.02, z + 0.03), V(px + 0.02, y + 0.03, z + 0.012), V(px + 0.03, y + 0.1, z + 0.033)],
                 0.004, "black", 6, name="cable")


def tea(model, x, z):
    """A thermos and two enamel cups on a bench, whose seat is at 0.45."""
    y = 0.45
    kit.lathe(model, V(x, y, z), Y, [(0, 0), (0.052, 0), (0.056, 0.012), (0.056, 0.22), (0.045, 0.245), (0, 0.245)],
              "red", 12, name="thermos")
    kit.lathe(model, V(x, y + 0.243, z), Y, [(0, 0), (0.036, 0), (0.036, 0.048), (0.028, 0.058), (0, 0.058)], "steel", 10,
              name="thermoscap")
    kit.tube(model, [V(x - 0.052, y + 0.19, z), V(x - 0.095, y + 0.17, z), V(x - 0.095, y + 0.08, z),
                     V(x - 0.052, y + 0.06, z)], 0.009, "black", 6, name="handle")
    for dx, dz in ((0.14, 0.04), (0.23, -0.05)):
        kit.lathe(model, V(x + dx, y, z + dz), Y, [(0, 0), (0.028, 0), (0.035, 0.075), (0.03, 0.075), (0.025, 0.012),
                                                   (0, 0.012)], "white", 10, name="cup")
        kit.tube(model, [V(x + dx + 0.03, y + 0.06, z + dz), V(x + dx + 0.058, y + 0.043, z + dz),
                         V(x + dx + 0.029, y + 0.022, z + dz)], 0.005, "white", 5, name="handle")


def newspaper(model, x, z):
    """Folded once and left on a bench."""
    spin = Matrix.Rotation(0.3, 3, "Y")
    kit.box(model, V(x, 0.456, z), V(0.38, 0.013, 0.27), "white", 0.004, basis=spin, name="newspaper")
    # a headline, a picture and columns
    for u, v, w, d, tile in ((0.0, -0.095, 0.33, 0.035, "black"), (-0.085, 0.02, 0.15, 0.13, "stone")):
        kit.box(model, V(x, 0.463, z) + spin @ V(u, 0, v), V(w, 0.002, d), tile, 0.0, basis=spin, name="print")
    for k in range(6):
        kit.box(model, V(x, 0.463, z) + spin @ V(0.085, 0, -0.045 + k * 0.026), V(0.15 - (k % 3) * 0.018, 0.002, 0.007),
                "charcoal", 0.0, basis=spin, name="print")


def water(model, x, z):
    """A yellow jerrycan and a bucket behind the stage."""
    if model.lod == 2:
        return
    solid_box(model, (x, 0.21, z), (0.3, 0.42, 0.17))
    solid_box(model, (x + 0.45, 0.14, z + 0.03), (0.3, 0.28, 0.3))
    kit.box(model, V(x, 0.182, z), V(0.29, 0.37, 0.17), "yellow", 0.035, name="jerrycan")
    kit.tube(model, [V(x - 0.09, 0.355, z), V(x - 0.085, 0.425, z), V(x + 0.035, 0.425, z), V(x + 0.04, 0.355, z)], 0.017,
             "yellow", 8, name="jerryhandle")
    kit.lathe(model, V(x + 0.1, 0.36, z), Y, [(0, 0), (0.028, 0), (0.028, 0.045), (0, 0.045)], "red", 10, name="jerrycap")
    at = V(x + 0.45, 0.0, z + 0.03)
    kit.lathe(model, at, Y, [(0, 0), (0.115, 0), (0.15, 0.27), (0.158, 0.285), (0.14, 0.285), (0.11, 0.02), (0, 0.02)],
              "green", 14, name="bucket")
    kit.tube(model, [at + V(-0.148, 0.265, 0), at + V(-0.09, 0.30, 0.11), at + V(0.09, 0.30, 0.11), at + V(0.148, 0.265, 0)],
             0.005, "steel", 5, name="bail")


def helmet(model, at, colour, turn):
    """A full-face shell drawn ring by ring, longer than wide, with a chin that comes forward and a
    dark visor let into it."""
    spin = Matrix.Rotation(turn, 3, "Y")
    c = Vector(at)
    tint = kit.linear(colour)
    # height, half width, half depth, how far the middle sits forward
    rings = [(0.012, 0.092, 0.105, 0.012), (0.03, 0.112, 0.138, 0.016), (0.07, 0.126, 0.153, 0.012),
             (0.105, 0.131, 0.150, 0.004), (0.15, 0.129, 0.146, -0.004), (0.19, 0.114, 0.132, -0.01),
             (0.225, 0.084, 0.100, -0.012), (0.245, 0.046, 0.055, -0.012)]
    n = 16 if model.lod == 0 else 8
    verts = [c + spin @ V(math.sin(math.tau * k / n) * w, y, fwd + math.cos(math.tau * k / n) * d)
             for y, w, d, fwd in rings for k in range(n)]
    verts += [c + spin @ V(0, 0.253, -0.012), c + spin @ V(0, 0.012, 0.012)]
    top, bottom = len(verts) - 2, len(verts) - 1
    shell, visor = [], []
    for j in range(len(rings) - 1):
        for k in range(n):
            face = [j * n + k, j * n + (k + 1) % n, (j + 1) * n + (k + 1) % n, (j + 1) * n + k]
            middle = math.cos(math.tau * (k + 0.5) / n)
            (visor if j in (2, 3) and middle > 0.45 else shell).append(face)
    last = (len(rings) - 1) * n
    shell += [[last + k, last + (k + 1) % n, top] for k in range(n)]
    shell += [[(k + 1) % n, k, bottom] for k in range(n)]
    made = kit.mesh(model, "helmet", verts, shell, "white", tint=tint, closed=False)
    kit.mesh(model, "helmet", [verts[i] + (verts[i] - c - V(0, verts[i].y - c.y, 0)) * 0.012 for i in range(len(verts))],
             visor, "visor", closed=False)
    if model.lod == 0:
        ring = [c + spin @ V(math.sin(math.tau * k / 12) * 0.101, 0.014, 0.012 + math.cos(math.tau * k / 12) * 0.118)
                for k in range(12)]
        kit.tube(model, ring, 0.011, "black", 4, closed=True, name="rim")
    return made


def helmet_rack(model, x0, x1, y, z):
    """A rail shelf on the wall with four helmets on it."""
    if model.lod == 2:
        return
    cx, wide = (x0 + x1) / 2, x1 - x0
    for dz in (0.06, 0.2):
        kit.tube(model, [V(x0, y, z + dz), V(x1, y, z + dz)], 0.012, "steel", 8, name="rail")
    for x in (x0 + 0.02, cx, x1 - 0.02):
        kit.square(model, [V(x, y - 0.016, z), V(x, y - 0.016, z + 0.215)], 0.022, 0.012, "charcoal")
        if model.lod == 0:
            kit.square(model, [V(x, y - 0.13, z), V(x, y - 0.018, z + 0.13)], 0.016, 0.016, "charcoal")
    for k in range(4):
        x = x0 + wide * (k + 0.5) / 4
        helmet(model, V(x, y + 0.008, z + 0.135), HELMETS[k], (-0.35, 0.2, -0.1, 0.4)[k])


def extinguisher(model, x, y, z):
    """Hanging on the face of a post at z."""
    if model.lod:
        return
    c = V(x, y, z + 0.085)
    kit.lathe(model, c, Y, [(0, 0), (0.062, 0.004), (0.072, 0.02), (0.072, 0.33), (0.06, 0.37), (0.028, 0.395),
                            (0, 0.398)], "red", 16, name="extinguisher")
    kit.decal(model, "extlabel", c + V(0, 0.19, 0.0732), X, Y, 0.08, 0.13)
    kit.cylinder(model, c + V(0, 0.39, 0), Y, 0.022, 0.05, "steel", segs=10, name="valve")
    kit.box(model, c + V(0, 0.455, 0.02), V(0.026, 0.014, 0.1), "black", 0.004, name="lever")
    kit.tube(model, [c + V(0, 0.415, 0), c + V(0.07, 0.42, 0.01), c + V(0.095, 0.3, 0.02), c + V(0.083, 0.14, 0.03)],
             0.009, "black", 8, name="hose")
    kit.box(model, V(x, y + 0.27, z + 0.012), V(0.1, 0.035, 0.026), "charcoal", 0.004, name="clip")


def bin_(model, x, z, tile, part):
    if model.lod == 2:
        return
    solid_box(model, (x, 0.42, z), (0.38, 0.84, 0.38))
    for dx in (-0.205, 0.205):
        kit.square(model, [V(x + dx, -0.1, z), V(x + dx, 0.78, z)], 0.04, 0.04, "charcoal", up=Z)
        base_plate(model, x + dx, z, 0.09, 0.14)
    kit.lathe(model, V(x, 0.12, z), Y, [(0, 0), (0.15, 0.0), (0.162, 0.015), (0.178, 0.6), (0.188, 0.61), (0.188, 0.64),
                                        (0, 0.64)], tile, 18, name="bin")
    kit.lathe(model, V(x, 0.758, z), Y, [(0, 0), (0.198, 0), (0.198, 0.028), (0.15, 0.075), (0.07, 0.098), (0, 0.102)],
              "black", 18, name="lid")
    for dx in (-0.19, 0.19):
        kit.square(model, [V(x + dx * 1.1, 0.55, z), V(x + dx * 0.88, 0.55, z)], 0.035, 0.035, "steel", up=Y)
    if model.lod == 0:
        kit.decal(model, "binlabel", V(x, 0.5, z + 0.1765), X, V(0, 1, 0.0), 0.15, 0.15, part=part)


def lamp_post(model, x, z):
    """A slim post with its own panel and a lamp that looks over the stage."""
    top = 4.1
    if model.lod == 2:
        kit.square(model, [V(x, -0.2, z), V(x, top, z)], 0.09, 0.09, "charcoal")
        kit.box(model, V(x, top + 0.18, z), V(0.7, 0.04, 0.5), "solar", name="panel")
        return
    solid_box(model, (x, 1.5, z), (0.16, 3.0, 0.16))
    base_plate(model, x, z, 0.3, 0.3)
    kit.lathe(model, V(x, 0.02, z), Y, [(0, 0), (0.1, 0), (0.1, 0.03), (0.072, 0.09), (0.07, 0.62), (0.058, 0.66),
                                        (0.045, top - 0.05), (0.048, top), (0, top + 0.015)], "charcoal", 14, name="post")
    # the arm and the lamp, reaching forward and a little inward
    head = V(x - 0.42, top - 0.2, z + 0.52)
    kit.tube(model, kit.arc(V(x, top - 0.6, z), V(x, top - 0.14, z), head + V(0, 0.06, 0), 0.3), 0.028, "charcoal", 10,
             name="arm")
    turn = Matrix.Rotation(math.atan2(-0.42, 0.52), 3, "Y")
    kit.box(model, head + V(0, 0.035, 0), V(0.22, 0.075, 0.42), "charcoal", 0.025, basis=turn, name="lamphead")
    kit.box(model, head + V(0, -0.006, 0), V(0.16, 0.014, 0.32), "lens", 0.004, basis=turn, mat="lit", name="lamplens")
    model.lamp = [round(a, 3) for a in (head.x, head.y - 0.08, head.z)]
    tilt = Matrix.Rotation(0.3, 3, "X")
    at = V(x, top + 0.17, z)
    kit.box(model, at, V(0.66, 0.035, 0.5), "charcoal", 0.006, basis=tilt, name="panelframe")
    kit.box(model, at + tilt @ V(0, 0.02, 0), V(0.62, 0.008, 0.46), "solar", 0.0, basis=tilt, name="panel")
    kit.tube(model, [V(x, top, z), at + V(0, -0.015, 0)], 0.022, "charcoal", 8, name="panelpost")
    if model.lod == 0:
        board(model, "route", x, 2.25, z + 0.055, 0.46, 0.23, "charcoal")
        kit.box(model, V(x, 2.25, z + 0.05), V(0.12, 0.05, 0.035), "steel", 0.006, name="bracket")


def road_sign(model, x, z):
    """Ahead of the stage, facing the traffic that comes along the near side (from -X)."""
    if model.lod == 2:
        return
    solid_box(model, (x, 1.1, z), (0.12, 2.2, 0.12))
    base_plate(model, x, z, 0.2, 0.2)
    kit.tube(model, [V(x, 0.0, z), V(x, 2.42, z)], 0.038, "steel", 12, name="signpost")
    cy, w, h = 2.05, 0.6, 0.75
    kit.plate(model, kit.rounded(w, h, 0.04, 2), 0.022, V(x - 0.048, cy, z), Z, Y, "alu", name="signplate")
    kit.decal(model, "sign", V(x - 0.0602, cy, z), Z, Y, w - 0.02, h - 0.02)
    if model.lod == 0:
        for y in (cy - 0.22, cy + 0.22):
            kit.box(model, V(x - 0.02, y, z), V(0.06, 0.045, 0.1), "steel", 0.006, name="clamp")


def bollard(model, x, z):
    if model.lod == 2:
        return
    solid_box(model, (x, 0.42, z), (0.13, 0.84, 0.13))
    kit.lathe(model, V(x, -0.15, z), Y, [(0, 0), (0.056, 0), (0.056, 0.83), (0.059, 0.84), (0, 0.84)], "charcoal", 14,
              name="bollard")
    kit.lathe(model, V(x, 0.69, z), Y, [(0, 0), (0.0575, 0), (0.0575, 0.11), (0, 0.11)], "reflect", 14, name="band")
    kit.lathe(model, V(x, 0.8, z), Y, [(0, 0), (0.056, 0), (0.056, 0.09), (0.06, 0.1), (0.055, 0.125), (0.03, 0.145),
                                       (0, 0.15)], "yellow", 12, name="cap")
    if model.lod == 0:
        kit.lathe(model, V(x, 0.02, z), Y, [(0, 0), (0.085, 0), (0.085, 0.015), (0.062, 0.03), (0, 0.03)], "steel", 14,
                  name="collar")


def street(model, lamp_x=4.62, sign_x=4.92, bollard_x=5.02):
    """What every stage has out on its plot: the lamp post first (the game takes it for the first
    anchor), the sign ahead of the stage and the bollards at both ends."""
    with kit.standing(model, lamp_x, -1.45):
        lamp_post(model, lamp_x, -1.45)
    with kit.standing(model, -sign_x, 3.75):
        road_sign(model, -sign_x, 3.75)
    for x in (-bollard_x, bollard_x):
        for z in (3.15, 4.2):
            with kit.standing(model, x, z):
                bollard(model, x, z)
