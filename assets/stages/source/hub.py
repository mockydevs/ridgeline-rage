"""The Hub, for towns and big junctions: a Wing roof half as long again, a cabinet of batteries for
electric bodas at one end, a kiosk at the other, a water tap and two rails to lean on. Origin at the
middle of the floor, +Z is the road."""
from mathutils import Matrix

import kit
import parts
import wing
from kit import V, X, Y, Z

HALF = 5.85  # of the roof, along the road
LEGS = (-5.25, -3.15, -1.05, 1.05, 3.15, 5.25)
WALL = wing.WALL
FRONT = WALL + 0.004  # the face things on the wall stand against


def cabinet(model, x0, x1):
    """Eight doors, each with its battery's light."""
    lod = model.lod
    if lod == 2:
        kit.box(model, V((x0 + x1) / 2, 0.9, -0.98), V(x1 - x0, 1.8, 0.6), "white", name="cabinet")
        return
    cx, wide = (x0 + x1) / 2, x1 - x0
    z, face = -0.98, -0.68
    parts.solid_box(model, (cx, 0.9, z), (wide, 1.8, 0.6))
    kit.box(model, V(cx, -0.02, z), V(wide + 0.06, 0.2, 0.66), "concrete", 0.012, name="plinth")
    kit.box(model, V(cx, 0.9, z), V(wide, 1.68, 0.58), "charcoal", 0.018, name="cabinet")
    kit.box(model, V(cx, 1.77, z + 0.03), V(wide + 0.1, 0.07, 0.68), "alu", 0.014, name="hood")
    w, h = (wide - 0.1) / 4, 0.6
    for col in range(4):
        for row in range(2):
            x, y = x0 + 0.05 + w * (col + 0.5), 0.45 + row * (h + 0.04)
            kit.box(model, V(x, y, face - 0.012), V(w - 0.025, h, 0.024), "white", 0.006, name="door")
            if lod:
                continue
            kit.box(model, V(x + w * 0.28, y - 0.03, face + 0.004), V(0.022, 0.11, 0.016), "steel", 0.004, name="pull")
            lamp = "led_green" if (col + row * 3) % 4 else "lens"
            kit.box(model, V(x - w * 0.24, y + h / 2 - 0.07, face + 0.002), V(0.045, 0.025, 0.008), lamp, 0.0, mat="lit",
                    name="status")
            for k in range(4):  # the vents
                kit.box(model, V(x - 0.02, y - h / 2 + 0.07 + k * 0.028, face + 0.001), V(w * 0.55, 0.008, 0.004), "black",
                        0.0, name="vent")
    kit.box(model, V(cx, 1.98, face - 0.04), V(0.36, 0.36, 0.03), "charcoal", 0.008, name="chargesign")
    kit.decal(model, "charge", V(cx, 1.98, face - 0.0245), X, Y, 0.32, 0.32)
    for x in (cx - 0.12, cx + 0.12):
        kit.box(model, V(x, 1.83, face - 0.04), V(0.025, 0.07, 0.02), "charcoal", 0.0, name="signleg")


def kiosk(model, x0, x1):
    """A booth of sheet steel in the stage's colour: a counter, a rolled shutter, a few things for sale."""
    lod = model.lod
    cx, wide = (x0 + x1) / 2, x1 - x0
    back, face, top = -1.27, -0.35, 2.3
    deep = face - back
    if lod == 2:
        kit.box(model, V(cx, top / 2, (back + face) / 2), V(wide, top, deep), "paint", name="kiosk")
        return
    parts.solid_box(model, (cx, top / 2, (back + face) / 2), (wide, top, deep))
    mid = (back + face) / 2
    kit.box(model, V(cx, -0.02, mid), V(wide + 0.06, 0.16, deep + 0.06), "concrete", 0.012, name="plinth")
    kit.box(model, V(cx, 1.17, back + 0.03), V(wide, 2.26, 0.06), "paint", 0.01, name="kioskback")
    for x in (x0 + 0.03, x1 - 0.03):
        kit.box(model, V(x, 1.17, mid), V(0.06, 2.26, deep), "paint", 0.01, name="kioskside")
    kit.box(model, V(cx, 0.52, face - 0.03), V(wide, 0.96, 0.06), "paint", 0.01, name="kioskfront")
    kit.box(model, V(cx, 2.13, face - 0.03), V(wide, 0.34, 0.06), "paint", 0.01, name="kioskhead")
    kit.box(model, V(cx, top, mid), V(wide + 0.1, 0.06, deep + 0.12), "charcoal", 0.012, name="kioskroof")
    kit.box(model, V(cx, 1.02, face + 0.05), V(wide + 0.06, 0.045, 0.28), "timber", 0.012, name="counter")
    kit.box(model, V(cx, 1.45, back + 0.07), V(wide - 0.12, 0.8, 0.02), "black", 0.0, name="inside")
    if lod == 1:
        return
    # the shutter, rolled up into its box, and the runners it comes down
    kit.lathe(model, V(x0 + 0.06, 1.92, face - 0.07), X, [(0, 0), (0.07, 0), (0.07, wide - 0.12), (0, wide - 0.12)],
              "alu", 12, name="shutter")
    for k in range(3):
        kit.box(model, V(cx, 1.84 - k * 0.03, face - 0.012), V(wide - 0.14, 0.026, 0.014), "alu", 0.0, name="shutterslat")
    for x in (x0 + 0.075, x1 - 0.075):
        kit.box(model, V(x, 1.5, face - 0.012), V(0.03, 0.94, 0.03), "alu", 0.004, name="runner")
    for y in (1.3, 1.62):
        kit.box(model, V(cx, y, back + 0.17), V(wide - 0.1, 0.022, 0.2), "timber", 0.004, name="kioskshelf")
    for k in range(14):
        x = x0 + 0.17 + (k % 7) * (wide - 0.34) / 6
        y = 1.311 if k < 7 else 1.631
        tile = ("red", "yellow", "white", "green", "steel")[(k * 3) % 5]
        high = 0.13 + 0.07 * ((k * 5) % 3) / 2
        kit.lathe(model, V(x, y, back + 0.17), Y, [(0, 0), (0.04, 0), (0.04, high * 0.7), (0.018, high), (0, high)], tile,
                  6, name="goods")
    for x, tile in ((x0 + 0.3, "yellow"), (x0 + 0.56, "red")):
        kit.lathe(model, V(x, 1.04, face + 0.05), Y, [(0, 0), (0.07, 0), (0.078, 0.14), (0.045, 0.17), (0, 0.17)], tile, 10,
                  name="jar")


def tap(model, x, z):
    """A standpipe with a basin."""
    if model.lod == 2:
        return
    parts.solid_box(model, (x, 0.45, z), (0.42, 0.9, 0.42))
    parts.base_plate(model, x, z, 0.2, 0.2)
    kit.tube(model, [V(x, 0.0, z), V(x, 1.12, z), V(x, 1.18, z + 0.04), V(x, 1.18, z + 0.19), V(x, 1.1, z + 0.19)], 0.024,
             "steel", 10, name="tap")
    kit.box(model, V(x, 1.21, z + 0.1), V(0.09, 0.018, 0.022), "red", 0.004, name="taphandle")
    kit.lathe(model, V(x, 0.7, z + 0.16), Y, [(0, 0), (0.1, 0.0), (0.2, 0.13), (0.21, 0.15), (0.185, 0.15), (0.09, 0.03),
                                              (0, 0.03)], "steel", 16, name="basin")
    kit.tube(model, [V(x, 0.72, z + 0.16), V(x, 0.62, z + 0.02)], 0.022, "charcoal", 8, name="waste")


def rail(model, x, z):
    """To lean on while standing: a padded bar at the small of the back."""
    if model.lod == 2:
        return
    parts.solid_box(model, (x, 0.5, z), (0.86, 1.0, 0.1))
    for dx in (-0.38, 0.38):
        kit.tube(model, [V(x + dx, -0.1, z), V(x + dx, 0.93, z)], 0.03, "paint", 12, name="railpost")
        parts.base_plate(model, x + dx, z, 0.13, 0.13)
    kit.tube(model, [V(x - 0.43, 0.95, z), V(x + 0.43, 0.95, z)], 0.048, "timber", 12, name="leanbar")


def things(model):
    lod = model.lod
    for cx in (-2.1, 0.0):
        parts.bench(model, cx, 1.84, -0.76, -1.27)
    parts.board(model, "fares", -2.1, 1.46, FRONT, 0.6, 0.75)
    parts.board(model, "notices", 0.0, 1.47, FRONT, 0.9, 0.72, "timber")
    if lod == 0:
        parts.clock(model, 0.0, 2.12, WALL + 0.02)
    parts.mirror(model, -1.05, 1.5, WALL + 0.036)
    parts.first_aid(model, 1.05, 1.5, WALL + 0.036)
    parts.board(model, "rules", 1.55, 1.52, FRONT, 0.52, 0.65)
    parts.sockets(model, 2.55, 1.12, FRONT)
    parts.helmet_rack(model, 1.95, 3.1, 1.58, FRONT)
    parts.extinguisher(model, 3.15, 0.72, WALL + 0.036)
    cabinet(model, -5.1, -3.35)
    kiosk(model, 3.35, 5.1)
    for x in (1.55, 2.6):
        rail(model, x, -0.6)
    with kit.standing(model, -5.95, -0.75):
        tap(model, -5.95, -0.75)
    with kit.standing(model, 6.1, -0.85):
        parts.bin_(model, 6.1, -0.85, "green", (0.0, 0.0, 0.5, 1.0))
    with kit.standing(model, 6.1, -0.35):
        parts.bin_(model, 6.1, -0.35, "charcoal", (0.5, 0.0, 1.0, 1.0))


def build(model):
    model.boxes, model.tubes, model.lamp = [], [], None
    model.lean = True
    wing.legs(model, LEGS, trimmed=False)
    wing.roof(model, HALF, LEGS)
    wing.wall(model, LEGS)
    parts.street(model, 6.6, 6.95, 7.02)
    things(model)
    model.front_lights = [[x, 2.75, 3.0] for x in (-3.4, 3.4)]
