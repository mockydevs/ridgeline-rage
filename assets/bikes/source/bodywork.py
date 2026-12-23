"""Tank cover, radiator shrouds, side panels, tail and seat: one flowing enduro design."""
import math

from mathutils import Vector

import kit
from kit import REF

H = REF.seat_height

# The character line the graphics follow, as (z, height against the seat, how far out it runs).
GUIDE = [(-0.45, -0.085, 0.176), (-0.25, -0.070, 0.202), (0.0, -0.080, 0.166), (0.2, -0.125, 0.156), (0.42, -0.110, 0.146),
         (0.74, -0.070, 0.136), (1.03, -0.010, 0.074)]
RUN = 1.6  # metres of that line across the full width of the livery
BAND = 0.26  # metres across it


def arc_to(z):
    """Distance along the guide line to the station z."""
    total = 0.0
    for a, b in zip(GUIDE, GUIDE[1:]):
        length = math.dist(a, b)
        if z <= b[0]:
            return total + length * max(0.0, (z - a[0]) / (b[0] - a[0]))
        total += length
    return total


def livery(p):
    height = kit.interp([(g[0], g[1]) for g in GUIDE], p.z)
    out = kit.interp([(g[0], g[2]) for g in GUIDE], p.z)
    # Where a panel turns in over the top, the distance inwards counts as distance across.
    across = p.y - H - height + max(0.0, out - abs(p.x) - 0.012)
    return (arc_to(p.z) / RUN, 0.5 + across / BAND)


def cols(table, sign=1.0):
    """Table columns of (z, dy, x) rows, relative to the seat height."""
    return [[(sign * x, H + dy, z) for z, dy, x in column] for column in table]


def both(objects):
    return objects + [kit.mirrored(o) for o in objects]


def slot(z0, y0, z1, y1, width, x0=0.08, x1=0.3):
    """A rounded end slot running from (z0, y0) to (z1, y1), cut straight through from the side."""
    a, b = Vector((z0, y0)), Vector((z1, y1))
    d = (b - a).normalized() * width * 0.5
    n = Vector((-d.y, d.x))
    outline = [a + n, a - d * 0.7 + n * 0.5, a - d * 0.7 - n * 0.5, a - n, b - n, b + d * 0.7 - n * 0.5,
               b + d * 0.7 + n * 0.5, b + n]
    return kit.prism("slot", "matte", [(p.x, p.y) for p in outline], "x", x0, x1)


# --- tank and shrouds ------------------------------------------------------------------------

#   bottom edge          lower crease          character line        upper crease          top edge
SHROUD = [
    [(-0.392, -0.185, 0.148), (-0.415, -0.140, 0.166), (-0.452, -0.058, 0.176), (-0.432, -0.022, 0.167), (-0.398, 0.000, 0.146)],
    [(-0.362, -0.245, 0.146), (-0.368, -0.186, 0.176), (-0.374, -0.062, 0.204), (-0.362, -0.006, 0.183), (-0.338, 0.042, 0.132)],
    [(-0.314, -0.290, 0.142), (-0.300, -0.224, 0.173), (-0.272, -0.068, 0.206), (-0.266, 0.014, 0.176), (-0.258, 0.066, 0.116)],
    [(-0.240, -0.262, 0.141), (-0.215, -0.190, 0.168), (-0.180, -0.070, 0.192), (-0.178, 0.010, 0.162), (-0.175, 0.052, 0.104)],
    [(-0.110, -0.172, 0.148), (-0.085, -0.135, 0.164), (-0.052, -0.074, 0.172), (-0.072, -0.018, 0.146), (-0.090, 0.020, 0.098)],
    [(0.040, -0.140, 0.148), (0.045, -0.126, 0.154), (0.095, -0.090, 0.157), (0.052, -0.058, 0.142), (0.030, -0.036, 0.104)],
]

# The lower lip of the shroud: it follows the shroud's own edge across a shadow gap, stepped in,
# and thins away towards the rear.
LIP_DEPTH = [0.030, 0.044, 0.032, 0.020, 0.008]
SPOILER = []
for column, depth in zip(SHROUD[:5], LIP_DEPTH):
    z, dy, x = column[0]
    SPOILER.append([(z, dy - 0.004, x - 0.004), (z + 0.006, dy - 0.004 - depth * 0.55, x - 0.001), (z + 0.016, dy - 0.004 - depth, x - 0.012)])


def radiator_tops(lod):
    """What shows between the shrouds beside the steering head: header tanks, cap and hose."""
    parts = []
    if lod > 1:
        return parts
    for side in (1.0, -1.0):
        parts.append(kit.box("header_tank", "alloy", (side * 0.090, H + 0.006, -0.292), (0.072, 0.026, 0.046), (0.25, 0, 0), lod, 0.008))
        parts.append(kit.tube("rad_hose", "hose", [(side * 0.070, H + 0.012, -0.284), (side * 0.048, H + 0.030, -0.270),
                                                   (side * 0.030, H + 0.012, -0.240), (side * 0.028, H - 0.045, -0.215)], 0.011, lod, 10, 6))
        if lod == 0:
            parts.append(kit.lathe("clip", "alloy", (side * 0.066, H + 0.015, -0.282), (-side, 0.8, 0.6), [(0.0, 0.0124), (0.007, 0.0124)], 0, 20, 0.0005))
    parts.append(kit.lathe("rad_cap", "alloy", (0.096, H + 0.020, -0.296), (0, 1, 0.25), [(-0.004, 0.015), (0.008, 0.015), (0.011, 0.009), (0.012, 0.0)], lod, 24, 0.001))
    return parts


def shroud(lod):
    creases = {2: [0.9, 0.95, 0.85, 0.6, 0.2], 1: [0.0, 0.35, 0.55, 0.7, 0.35], 3: [0.45, 0.6, 0.6, 0.3, 0.0]}
    cuts = [slot(-0.292, H - 0.150, -0.238, H - 0.112, 0.020), slot(-0.262, H - 0.180, -0.212, H - 0.144, 0.018),
            slot(-0.230, H - 0.204, -0.190, H - 0.176, 0.015)] if lod == 0 else []
    obj = kit.panel("shroud", "body", cols(SHROUD), lod, creases, 0.6,
                    corners=[(0, 2, 0.8), (-1, 2, 0.7), (2, 0, 0.6), (0, 4, 0.3)], cuts=cuts)
    parts = [obj]
    for z, dy in [(-0.372, -0.030), (-0.135, -0.092), (-0.300, -0.262)]:
        parts += kit.recessed_bolt(obj, z, H + dy, 1.0, lod, "body")
    return parts


def radiator_side(lod):
    """Dark intake parts behind the shroud: louvres seen through the vents and ahead of the engine."""
    parts = []
    if lod < 2:
        parts.append(kit.prism("duct", "matte", [(-0.368, H - 0.235), (-0.180, H - 0.215), (-0.140, H - 0.075),
                                                 (-0.230, H - 0.040), (-0.355, H - 0.055)], "x", 0.128, 0.140, lod, 0.004))
    if lod == 0:
        for i in range(7):
            y = H - 0.215 + i * 0.026
            parts.append(kit.box("louvre", "trim", (0.146, y, -0.285 + i * 0.004), (0.012, 0.006, 0.13),
                                 (0.55, 0.0, 0.0), lod, 0.0015, 1))
    return parts


def tank_cap(lod):
    """The centre cover over the tank, from behind the steering head down under the seat."""
    stations = [(-0.318, 0.000, 0.078), (-0.288, 0.052, 0.104), (-0.240, 0.078, 0.116), (-0.180, 0.062, 0.116),
                (-0.110, 0.022, 0.108), (-0.030, -0.030, 0.100), (0.050, -0.060, 0.085)]
    columns = []
    for z, top, w in stations:
        half = [(0.0, top), (w * 0.34, top - 0.002), (w * 0.62, top - 0.012), (w * 0.9, top - 0.024), (w * 1.12, top - 0.056)]
        row = [(-x, H + dy, z) for x, dy in reversed(half[1:])] + [(x, H + dy, z) for x, dy in half]
        columns.append(row)
    fade = [0.3, 0.65, 0.75, 0.6, 0.3, 0.0]
    return [kit.panel("cap", "body", columns, lod, {2: fade, 6: fade}, 0.45, outward=(0, 1, 0), levels=(2, 1, 0))]


def filler(lod):
    """Fuel cap: a knurled alloy ring, black screw top and breather hose."""
    centre = (0.0, H + 0.0785, -0.232)
    up = (0.0, 0.975, -0.22)
    parts = [kit.lathe("neck", "matte", centre, up, [(-0.012, 0.044), (0.004, 0.043), (0.006, 0.036)], lod, 36),
             kit.lathe("cap", "dark_metal", centre, up, [(0.0, 0.034), (0.017, 0.034), (0.022, 0.028), (0.022, 0.012),
                                                          (0.026, 0.009), (0.026, 0.0)], lod, 36)]
    if lod == 0:
        u, v, w = kit.frame_of(up)
        for i in range(16):
            a = math.tau * i / 16
            out = u * math.cos(a) + v * math.sin(a)
            base = Vector(centre) + out * 0.0338
            parts.append(kit.tube("knurl", "dark_metal", [base + w * 0.003, base + w * 0.016], 0.0028, 0, 6, 1, False))
        parts.append(kit.tube("breather", "hose", [Vector(centre) + w * 0.026, Vector(centre) + w * 0.045 + Vector((0, 0, -0.012)),
                                                   (0.012, H + 0.085, -0.30), (0.035, H + 0.04, -0.335), (0.05, H - 0.03, -0.33)],
                              0.0042, 0, 8, 8))
    return parts


# --- side panels -----------------------------------------------------------------------------

SIDE = [
    [(0.062, -0.182, 0.132), (0.052, -0.135, 0.148), (0.050, -0.068, 0.120)],
    [(0.128, -0.268, 0.130), (0.122, -0.150, 0.156), (0.120, -0.072, 0.122)],
    [(0.222, -0.226, 0.138), (0.232, -0.142, 0.158), (0.232, -0.070, 0.124)],
    [(0.335, -0.178, 0.136), (0.350, -0.122, 0.156), (0.345, -0.066, 0.124)],
    [(0.452, -0.140, 0.124), (0.475, -0.103, 0.140), (0.500, -0.068, 0.120)],
    [(0.520, -0.105, 0.116), (0.545, -0.086, 0.126), (0.570, -0.070, 0.114)],
]

PLATE = [
    [(0.128, -0.196, 0.1585), (0.128, -0.142, 0.1615), (0.132, -0.088, 0.1530)],
    [(0.232, -0.202, 0.1610), (0.232, -0.140, 0.1630), (0.236, -0.084, 0.1540)],
    [(0.340, -0.160, 0.1590), (0.352, -0.122, 0.1610), (0.360, -0.084, 0.1520)],
]


def side_panel(lod):
    obj = kit.panel("side", "body", cols(SIDE), lod, {1: [0.8, 0.85, 0.75, 0.45, 0.0]}, 0.6,
                    corners=[(0, 0, 0.3), (0, 2, 0.3), (-1, 1, 0.4)], levels=(2, 1, 0))
    plate = kit.panel("plate", "plate", cols(PLATE), lod, None, 0.75, corners=[(0, 0, 0.25), (-1, 0, 0.25)], levels=(2, 1, 0))
    parts = [obj, plate]
    parts += kit.recessed_bolt(obj, 0.082, H - 0.092, 1.0, lod, "body")
    parts += kit.recessed_bolt(obj, 0.455, H - 0.100, 1.0, lod, "body")
    if lod == 0:
        # Air filter cover: a black moulded panel with ribs below the side panel.
        parts.append(kit.panel("airbox_side", "trim", cols([
            [(0.020, -0.250, 0.104), (0.020, -0.200, 0.118), (0.030, -0.140, 0.106)],
            [(0.100, -0.262, 0.108), (0.100, -0.215, 0.126), (0.105, -0.165, 0.112)],
            [(0.200, -0.235, 0.106), (0.210, -0.200, 0.122), (0.220, -0.160, 0.108)]]), lod, None, 0.7))
        for i in range(4):
            parts.append(kit.box("rib", "matte", (0.126, H - 0.192 - i * 0.014, 0.102), (0.006, 0.0045, 0.075),
                                 (0.16, 0.0, 0.0), lod, 0.0014, 1))
    return parts


def tank_slim(lod):
    sides = shroud(lod) + [kit.panel("spoiler", "secondary", cols(SPOILER), lod, {1: [0.5, 0.7, 0.6, 0.3]}, 0.75, levels=(2, 1, 0))]
    sides += radiator_side(lod) + side_panel(lod)
    extra = radiator_tops(lod)
    if lod == 0:
        sides += kit.hex_bolt((0.160, H - 0.262, -0.352), (1, 0, 0), 0.0048, 0)
    centre = tank_cap(lod) + (filler(lod) if lod < 2 else [])
    detail = []
    return both(sides) + centre + extra, detail


# --- tail ------------------------------------------------------------------------------------

#  z, top, half width, flank depth, lip height beside the seat
TAIL = [(0.300, -0.080, 0.104, 0.070, 0.004), (0.420, -0.062, 0.116, 0.080, 0.018), (0.560, -0.052, 0.130, 0.090, 0.028),
        (0.690, -0.036, 0.132, 0.096, 0.030), (0.800, -0.006, 0.118, 0.086, 0.008), (0.900, 0.014, 0.100, 0.064, 0.004),
        (0.970, 0.022, 0.082, 0.046, 0.002), (1.025, 0.022, 0.062, 0.028, 0.000)]


def tail_shell(lod):
    columns = []
    for z, top, w, depth, lip in TAIL:
        half = [(0.0, top), (w * 0.40, top - 0.002), (w * 0.66, top - 0.004), (w * 0.79, top + lip), (w * 0.97, top + lip * 0.5 - 0.010),
                (w * 1.05, top - depth * 0.55), (w * 0.94, top - depth)]
        columns.append([(-x, H + dy, z) for x, dy in reversed(half[1:])] + [(x, H + dy, z) for x, dy in half])
    edge = [0.3, 0.6, 0.8, 0.85, 0.85, 0.6, 0.2]
    ridge = [0.0, 0.3, 0.6, 0.7, 0.6, 0.3, 0.0]
    return kit.panel("tail", "body", columns, lod, {2: ridge, 10: ridge, 3: edge, 9: edge, 1: ridge, 11: ridge},
                     0.6, outward=(0, 1, 0), tips={-1: -0.045}, end_crease=0.15, keep=0.65)


def tail_high(lod):
    shell = tail_shell(lod)
    parts = [shell]
    for side in (1.0, -1.0):
        parts += kit.recessed_bolt(shell, 0.60, H - 0.098, side, lod, "body")
    # The fender's underside: a black inner guard over the wheel, carrying the lamp.
    liner = [[(x * s, H + dy, z) for s, x, dy in [(-1, w, a), (-1, w * 0.62, b), (1, 0.0, b), (1, w * 0.62, b), (1, w, a)]]
             for z, w, a, b in [(0.47, 0.100, -0.150, -0.098), (0.62, 0.110, -0.138, -0.084), (0.76, 0.100, -0.104, -0.058),
                                (0.88, 0.078, -0.056, -0.024), (0.975, 0.052, -0.026, -0.004)]]
    parts.append(kit.panel("liner", "trim", liner, lod, None, 0.6, outward=(0, -1, 0), levels=(1, 1, 0), tips={-1: -0.02}))
    if lod < 2:
        parts.append(kit.loft("lens", "tail_lamp", [
            [(x, H - 0.016 + dy, z) for x, dy in [(-0.032, -0.016), (0.032, -0.016), (0.036, 0.0), (0.026, 0.012), (-0.026, 0.012), (-0.036, 0.0)]]
            for z in (0.952, 0.990)], lod, True, 0.004))
    if lod == 0:
        # Moulded grip rails under the tail's flanks.
        for side in (1.0, -1.0):
            parts.append(kit.tube("rail", "trim", [(side * 0.116, H - 0.136, 0.56), (side * 0.124, H - 0.122, 0.68),
                                                   (side * 0.108, H - 0.080, 0.81), (side * 0.082, H - 0.040, 0.91)], 0.0058, 0, 10))
    return parts, []


# --- seat ------------------------------------------------------------------------------------

#  z, top, bottom, half width
SEAT = [(-0.172, 0.034, 0.012, 0.020), (-0.140, 0.036, -0.006, 0.044), (-0.075, 0.022, -0.048, 0.056),
        (0.030, 0.003, -0.066, 0.064), (0.160, -0.002, -0.070, 0.073), (0.320, 0.000, -0.064, 0.086),
        (0.480, 0.006, -0.056, 0.092), (0.610, 0.016, -0.042, 0.088), (0.690, 0.022, -0.028, 0.070),
        (0.715, 0.018, -0.018, 0.040)]


def seat_section(top, bottom, w):
    """Half cross section from the crown centre to the bottom centre: (x, dy)."""
    t = top - bottom
    return [(0.0, top), (w * 0.42, top - t * 0.03), (w * 0.72, top - t * 0.13), (w * 0.93, top - t * 0.32),
            (w * 1.04, top - t * 0.62), (w * 0.98, bottom + t * 0.08), (w * 0.62, bottom), (0.0, bottom)]


def seat_columns(rows, table):
    return [[(x, H + dy, z) for x, dy in seat_section(top, bottom, w)[rows]] for z, top, bottom, w in table]


def seat_flat(lod):
    return saddle(lod, SEAT, (-0.12, 0.66))


def saddle(lod, table, ribbed):
    """Gripper top, sides, closed ends, piping seam and baked ribs from (z, top, bottom, half width)."""
    top = [[(-x, y, z) for x, y, z in reversed(col[1:])] + col for col in seat_columns(slice(0, 4), table)]
    parts = [kit.panel("gripper", "seat_top", top, lod, None, 0.3, thickness=0.0, outward=(0, 1, 0), levels=(2, 1, 0))]
    for sign in (1.0, -1.0):
        side = [[(sign * x, y, z) for x, y, z in col] for col in seat_columns(slice(3, 8), table)]
        parts.append(kit.panel("seat_side", "seat", side, lod, None, 0.3, thickness=0.0,
                               outward=(sign, -0.2, 0)))
    # Ends closed so the foam never looks hollow.
    for index in (0, -1):
        z, t, b, w = table[index]
        half = seat_section(t, b, w)
        ring = [(x, H + dy, z) for x, dy in half] + [(-x, H + dy, z) for x, dy in reversed(half[1:-1])]
        parts.append(kit.new_object("end", ring, [tuple(range(len(ring)))], "seat", True))
        kit.recalc_outward(parts[-1])
    if lod == 0:
        for sign in (1.0, -1.0):
            seam = []
            for z, t, b, w in table:
                x, dy = seat_section(t, b, w)[3]
                seam.append((sign * (x * 0.975), H + dy - 0.0012, z))
            parts.append(kit.tube("seam", "seat_piping", seam, 0.0030, 0, 8, 10))
    detail = []
    if lod == 0:
        # Gripper ribs across the top, only in the bake.
        z = ribbed[0]
        while z < ribbed[1]:
            top_y = kit.interp([(s[0], s[1]) for s in table], z)
            w = kit.interp([(s[0], s[3]) for s in table], z)
            thick = top_y - kit.interp([(s[0], s[2]) for s in table], z)
            path = [(x, H + dy + 0.0004, z) for x, dy in
                    [(-w * 0.70, top_y - thick * 0.14), (-w * 0.40, top_y - thick * 0.035), (0.0, top_y - 0.0004),
                     (w * 0.40, top_y - thick * 0.035), (w * 0.70, top_y - thick * 0.14)]]
            detail.append(kit.tube("rib", "seat_top", path, 0.0021, 0, 6, 6))
            z += 0.0155
    return parts, detail


def mounts(extra=None):
    out = {"head": (0, H, REF.steer_point(H).z), "seat_front": (0, H, REF.seat_front_z),
           "pivot": (0, H, REF.pivot.z), "axle": (0, H, REF.rear_axle.z), "seat": (0, H, 0.16)}
    out.update(extra or {})
    return out


PARTS = {
    "tank_slim": {"builder": tank_slim, "mounts": mounts({"number_side": (0.1648, H - 0.141, 0.236)}),
                  "livery": livery, "size": 2048},
    "tail_high": {"builder": tail_high, "mounts": mounts({"lamp": (0.0, H - 0.016, 0.972)}), "livery": livery, "size": 1024},
    "seat_flat": {"builder": seat_flat, "mounts": mounts(), "size": 1024},
}
