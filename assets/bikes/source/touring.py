"""The big travellers: adventure and rally tanks, noses, screens, stepped saddle and alloy cases."""
import math

from mathutils import Vector

import bodywork
import classic
import front
import kit
from kit import REF

H = bodywork.H
paint_uv = classic.paint_uv


def mirror_panel(name, mat, table, lod, side, creases=None, edge=0.6, thickness=0.0028, levels=(2, 1, 0), corners=()):
    return kit.panel(name, mat, bodywork.cols(table, side), lod, creases, edge, outward=(side, 0, 0), thickness=thickness,
                     levels=levels, corners=corners)


def bolts_on(obj, spots, side, lod, mat="body"):
    parts = []
    for z, dy in spots:
        parts += kit.recessed_bolt(obj, z, H + dy, side, lod, mat)
    return parts


def crown(table, lod, name="crown", mat="body", creases=None):
    """A symmetric tank top from (z, top, half width, edge drop)."""
    columns = []
    for z, top, w, drop in table:
        half = [(0.0, top), (w * 0.34, top - drop * 0.02), (w * 0.62, top - drop * 0.10), (w * 0.90, top - drop * 0.32), (w, top - drop)]
        columns.append([(-x, H + dy, z) for x, dy in reversed(half[1:])] + [(x, H + dy, z) for x, dy in half])
    fade = [0.35] + [0.75] * (len(table) - 3) + [0.25]
    return kit.panel(name, mat, columns, lod, creases if creases is not None else {2: fade, 6: fade}, 0.5, outward=(0, 1, 0), levels=(2, 1, 0))


def side_cover(lod, side, back=0.56, plate=True):
    """Cover under the saddle with its number panel, shared shape for the travellers."""
    cover = mirror_panel("cover", "body", [
        [(0.040, -0.215, 0.128), (0.030, -0.140, 0.150), (0.030, -0.062, 0.116)],
        [(0.160, -0.245, 0.132), (0.160, -0.145, 0.158), (0.160, -0.066, 0.120)],
        [(0.320, -0.190, 0.134), (0.330, -0.128, 0.156), (0.330, -0.062, 0.120)],
        [(back, -0.110, 0.118), (back + 0.02, -0.086, 0.130), (back + 0.04, -0.062, 0.112)]], lod, side, {1: [0.8, 0.8, 0.3]})
    parts = [cover]
    if plate:
        parts.append(mirror_panel("patch", "plate", [
            [(0.135, -0.200, 0.1600), (0.132, -0.142, 0.1630), (0.136, -0.090, 0.1520)],
            [(0.232, -0.202, 0.1610), (0.232, -0.138, 0.1640), (0.234, -0.086, 0.1530)],
            [(0.330, -0.164, 0.1590), (0.340, -0.122, 0.1620), (0.345, -0.086, 0.1520)]], lod, side, edge=0.7))
    return parts + bolts_on(cover, [(0.080, -0.090), (0.430, -0.092)], side, lod)


# --- adventure -------------------------------------------------------------------------------

def tank_adventure(lod):
    top = crown([(-0.385, 0.072, 0.096, 0.130), (-0.300, 0.138, 0.160, 0.175), (-0.200, 0.158, 0.176, 0.180),
                 (-0.110, 0.122, 0.160, 0.165), (-0.030, 0.045, 0.125, 0.130), (0.060, -0.040, 0.092, 0.060)], lod, mat="primary")
    parts = [top]
    if lod < 2:
        c, up = (0.0, H + 0.155, -0.205), (0, 1, -0.05)
        parts.append(kit.lathe("neck", "matte", c, up, [(-0.012, 0.058), (0.004, 0.056), (0.008, 0.048)], lod, 36, 0.001))
        parts.append(kit.lathe("cap", "chrome", c, up, [(0.006, 0.038), (0.014, 0.036), (0.018, 0.022), (0.019, 0.0)], lod, 36, 0.001))
    for side in (1.0, -1.0):
        wing = mirror_panel("wing", "primary", [
            [(-0.430, -0.120, 0.150), (-0.460, -0.030, 0.165), (-0.430, 0.040, 0.135), (-0.385, 0.070, 0.105)],
            [(-0.355, -0.235, 0.178), (-0.362, -0.095, 0.226), (-0.345, 0.050, 0.196), (-0.300, 0.110, 0.140)],
            [(-0.250, -0.225, 0.178), (-0.235, -0.100, 0.210), (-0.215, 0.030, 0.194), (-0.205, 0.098, 0.150)],
            [(-0.135, -0.165, 0.166), (-0.105, -0.085, 0.178), (-0.105, 0.000, 0.168), (-0.110, 0.066, 0.140)]], lod, side,
            {1: [0.95, 0.95, 0.7], 2: [0.6, 0.7, 0.5]}, corners=[(0, 1, 0.6)])
        parts.append(wing)
        parts += bolts_on(wing, [(-0.385, -0.040), (-0.160, -0.060), (-0.300, -0.180)], side, lod, "grey")
        parts.append(mirror_panel("belly", "grey", [
            [(-0.405, -0.150, 0.146), (-0.385, -0.240, 0.150), (-0.360, -0.315, 0.138)],
            [(-0.300, -0.225, 0.170), (-0.300, -0.285, 0.172), (-0.295, -0.350, 0.142)],
            [(-0.140, -0.160, 0.158), (-0.165, -0.250, 0.156), (-0.190, -0.325, 0.134)]], lod, side, {1: [0.8, 0.8]}, edge=0.85, thickness=0.004))
        parts.append(mirror_panel("knee", "grey", [
            [(-0.160, -0.170, 0.140), (-0.125, -0.060, 0.158), (-0.120, 0.050, 0.132)],
            [(-0.050, -0.150, 0.126), (-0.020, -0.070, 0.142), (-0.030, 0.005, 0.116)],
            [(0.050, -0.115, 0.112), (0.070, -0.080, 0.116), (0.050, -0.045, 0.098)]], lod, side, edge=0.4))
        if lod == 0:
            for i in range(3):
                parts.append(kit.tube("vent", "matte", [(side * 0.2180, H - 0.130 - i * 0.026, -0.340 + i * 0.012),
                                                        (side * 0.2050, H - 0.120 - i * 0.026, -0.245 + i * 0.012)], 0.0055, 0, 8, 1, False))
        parts += side_cover(lod, side)
    return parts, []


def beak(lod):
    """A short bill that carries the nose's lines forward, well below the lamps, dark underneath."""
    y = front.FENDER_Y + 0.040
    z = front.FENDER_AT.z
    #  along, height, half width, edge drop
    table = [(-0.185, -0.006, 0.026, 0.010), (-0.145, 0.004, 0.056, 0.020), (-0.090, 0.012, 0.080, 0.028),
             (-0.030, 0.018, 0.094, 0.032), (0.030, 0.022, 0.096, 0.032)]
    columns, under = [], []
    for dz, dy, w, drop in table:
        half = [(0.0, 0.016), (w * 0.34, 0.012), (w * 0.62, 0.000), (w * 0.86, -drop * 0.35), (w, -drop * 0.75)]
        columns.append([(s * x, y + dy + h, z + dz) for s, x, h in [(-1, x, h) for x, h in reversed(half[1:])] + [(1, x, h) for x, h in half]])
        low = [(-w * 0.96, -drop * 0.80), (-w * 0.5, -drop * 0.98), (0.0, -drop * 0.90), (w * 0.5, -drop * 0.98), (w * 0.96, -drop * 0.80)]
        under.append([(x, y + dy + h - 0.004, z + dz + 0.006) for x, h in low])
    ridge = [0.7, 0.9, 0.9, 0.9]
    parts = [kit.panel("beak", "primary", columns, lod, {2: ridge, 6: ridge, 3: ridge, 5: ridge}, 0.7, outward=(0, 1, 0), tips={0: 0.020}, end_crease=0.3)]
    parts.append(kit.panel("chin", "grey", under, lod, None, 0.7, outward=(0, -1, 0), levels=(1, 1, 0), tips={0: 0.020}))
    return parts, []


STEPPED = [(-0.075, -0.014, -0.066, 0.042), (-0.040, -0.006, -0.082, 0.078), (0.050, -0.004, -0.092, 0.106),
           (0.160, -0.002, -0.094, 0.128), (0.255, 0.012, -0.086, 0.130), (0.315, 0.078, -0.072, 0.112),
           (0.420, 0.094, -0.062, 0.098), (0.590, 0.092, -0.050, 0.096), (0.720, 0.090, -0.040, 0.088), (0.775, 0.070, -0.020, 0.052)]


def seat_stepped(lod):
    return bodywork.saddle(lod, STEPPED, (0.0, 0.73))


def travel_tail(lod):
    #  z, top, half width, flank depth
    table = [(0.300, -0.090, 0.104, 0.066), (0.440, -0.066, 0.124, 0.080), (0.600, -0.046, 0.142, 0.096),
             (0.740, -0.030, 0.138, 0.096), (0.860, -0.012, 0.116, 0.072), (0.950, -0.006, 0.086, 0.046), (1.005, -0.012, 0.056, 0.026)]
    columns = []
    for z, top, w, depth in table:
        half = [(0.0, top), (w * 0.42, top - 0.002), (w * 0.72, top - 0.006), (w * 0.95, top - 0.016), (w * 1.05, top - depth * 0.55), (w * 0.95, top - depth)]
        columns.append([(-x, H + dy, z) for x, dy in reversed(half[1:])] + [(x, H + dy, z) for x, dy in half])
    edge = [0.4, 0.7, 0.85, 0.85, 0.6, 0.2]
    shell = kit.panel("tail", "body", columns, lod, {2: edge, 8: edge}, 0.6, outward=(0, 1, 0), tips={-1: -0.035}, end_crease=0.15)
    parts = [shell]
    for side in (1.0, -1.0):
        parts += bolts_on(shell, [(0.620, -0.095)], side, lod)
        if lod < 2:
            # Cast alloy grab handle along each flank.
            path = [(side * 0.120, H - 0.040, 0.520), (side * 0.172, H - 0.020, 0.640), (side * 0.170, H - 0.008, 0.790), (side * 0.118, H - 0.006, 0.900)]
            parts.append(kit.tube("handle", "alloy", path, 0.0105, lod, 10, 8))
    liner = [[(x * s, H + dy, z) for s, x, dy in [(-1, w, a), (-1, w * 0.6, b), (1, 0.0, b), (1, w * 0.6, b), (1, w, a)]]
             for z, w, a, b in [(0.56, 0.104, -0.152, -0.100), (0.72, 0.104, -0.128, -0.072), (0.86, 0.082, -0.080, -0.038), (0.965, 0.050, -0.050, -0.026)]]
    parts.append(kit.panel("liner", "trim", liner, lod, None, 0.6, outward=(0, -1, 0), levels=(1, 1, 0), tips={-1: -0.02}))
    if lod < 2:
        parts.append(kit.loft("lens", "tail_lamp", [
            [(x, H - 0.046 + dy, z) for x, dy in [(-0.044, -0.020), (0.044, -0.020), (0.050, 0.0), (0.036, 0.014), (-0.036, 0.014), (-0.050, 0.0)]]
            for z in (0.940, 0.982)], lod, True, 0.005))
    return parts, []


def fork_frame(below, ahead):
    """A point ahead of the fork, so far below the steering head: (y, z)."""
    y = REF.head_top_y - below
    return y, REF.fork_point(y).z - ahead


NOSE_Y, NOSE_Z = fork_frame(0.040, 0.135)
STEER = (0.0, REF.head_top_y, REF.fork_point(REF.head_top_y).z)


def lamp_unit(parts, c, radius, lod):
    """Bezel, parabolic reflector, bulb and domed glass, facing forward."""
    back = Vector((0, 0, 1))
    r = radius
    if lod < 2:
        parts.append(kit.lathe("bezel", "trim", c, back, [(0.012, r * 1.02), (-0.010, r * 1.06), (-0.012, r * 1.22), (0.016, r * 1.30), (0.040, r * 1.10)], lod, 36))
    bowl = [(-0.004, r)] + [(-0.004 + 0.034 * (1.0 - f * f), r * f) for f in (0.82, 0.62, 0.40, 0.20)] + [(0.031, 0.0)]
    parts.append(kit.lathe("reflector", "reflector", c, back, bowl, lod, 36))
    if lod < 2:
        parts.append(kit.lathe("bulb", "lamp", c, back, [(-0.002, 0.0), (0.002, r * 0.14), (0.020, r * 0.18), (0.030, r * 0.12)], lod, 16))
        parts.append(kit.lathe("glass", "lens", c, back, [(-0.008, r), (-0.017, r * 0.72), (-0.022, r * 0.40), (-0.024, 0.0)], lod, 36))


def headlight_twin(lod):
    y, z = NOSE_Y, NOSE_Z
    lamp_y = y - 0.028
    parts = []
    # The brow: a hard edged hood over the lamps.
    table = [(0.006, 0.094, 0.000, 0.034), (0.026, 0.100, -0.008, 0.042), (0.052, 0.086, -0.038, 0.040), (0.074, 0.058, -0.062, 0.028)]
    columns = []
    for dy, w, f, sweep in table:
        half = [(0.0, f), (w * 0.40, f - 0.002), (w * 0.72, f - 0.006), (w * 0.94, f - 0.020), (w, f - sweep)]
        columns.append([(-x, y + dy, z - d) for x, d in reversed(half[1:])] + [(x, y + dy, z - d) for x, d in half])
    keel = [0.85, 0.9, 0.9]
    parts.append(kit.panel("brow", "primary", columns, lod, {2: keel, 6: keel}, 0.7, outward=(0, 0.5, -1)))
    # One dark housing for both lamps, set back under the brow.
    outer = [(-0.098, 0.034), (0.098, 0.034), (0.104, 0.000), (0.074, -0.042), (-0.074, -0.042), (-0.104, 0.000)]
    inner = [(x * 0.90, v * 0.82 - 0.001) for x, v in outer]
    rings = [[(x, lamp_y + v, z + d) for x, v in pts] for pts, d in [(outer, 0.050), (outer, 0.006), (inner, 0.006), (inner, 0.046)]]
    parts.append(kit.loft("housing", "trim", rings, lod, False, 0.0016 if lod == 0 else 0.0))
    parts.append(kit.prism("back", "matte", [(x, lamp_y + v) for x, v in outer], "z", z + 0.046, z + 0.064, lod))
    for side in (1.0, -1.0):
        lamp_unit(parts, Vector((side * 0.042, lamp_y - 0.003, z + 0.026)), 0.026, lod)
    if lod < 2:
        glass = [[(x, lamp_y + v, z + 0.004 - 0.008 * (1.0 - (x / 0.1) ** 2)) for x, v in [(px, -0.034), (px, 0.028)]] for px in (-0.090, -0.045, 0.0, 0.045, 0.090)]
        parts.append(kit.panel("cover", "lens", glass, lod, None, 0.6, thickness=0.0, outward=(0, 0, -1), levels=(1, 0, 0)))
    for side in (1.0, -1.0):
        # Nose sides run back from the brow and step down onto the tank.
        cheek = kit.panel("cheek", "primary", [[(side * px, py, pz) for pz, py, px in column] for column in [
            [(z + 0.038, y - 0.092, 0.092), (z + 0.026, y - 0.028, 0.110), (z + 0.036, y + 0.030, 0.102)],
            [(z + 0.120, y - 0.140, 0.138), (z + 0.105, y - 0.050, 0.156), (z + 0.098, y + 0.012, 0.122)],
            [(z + 0.215, y - 0.228, 0.150), (z + 0.225, y - 0.120, 0.180), (z + 0.180, y - 0.052, 0.142)]]],
            lod, {1: [0.9, 0.9]}, 0.75, outward=(side, 0, 0))
        parts.append(cheek)
        if lod < 2:
            parts.append(kit.tube("stay", "dark_metal", [(side * 0.052, y - 0.13, z + 0.17), (side * 0.095, y - 0.06, z + 0.09), (side * 0.088, y + 0.04, z + 0.08)], 0.010, lod, 8, 5))
        if lod == 0:
            parts += kit.hex_bolt((side * 0.160, y - 0.082, z + 0.135), (side, 0, 0), 0.0065, 0, "dark_metal")
    # The duct under the lamps: a dark mouth that the beak's lines run out of.
    parts.append(kit.prism("duct", "matte", [(-0.066, lamp_y - 0.046), (0.066, lamp_y - 0.046), (0.048, lamp_y - 0.082), (-0.048, lamp_y - 0.082)], "z", z + 0.030, z + 0.070, lod))
    if lod == 0:
        for side in (1.0, -1.0):
            parts.append(kit.tube("vane", "grey", [(side * 0.022, lamp_y - 0.048, z + 0.026), (side * 0.017, lamp_y - 0.080, z + 0.028)], 0.0042, 0, 6, 1, False))
    return parts, []


def headlight_tower(lod):
    y, z = NOSE_Y, NOSE_Z
    table = [(-0.160, 0.052, 0.000, 0.030), (-0.105, 0.078, 0.014, 0.040), (-0.020, 0.092, 0.018, 0.052), (0.055, 0.096, 0.010, 0.052), (0.122, 0.080, -0.012, 0.038)]
    columns = []
    for dy, w, f, sweep in table:
        half = [(0.0, f), (w * 0.40, f - 0.003), (w * 0.72, f - 0.009), (w * 0.93, f - 0.022), (w, f - sweep)]
        columns.append([(-x, y + dy, z - d) for x, d in reversed(half[1:])] + [(x, y + dy, z - d) for x, d in half])
    keel = [0.6, 0.7, 0.7, 0.6]
    parts = [kit.panel("tower", "body", columns, lod, {2: keel, 6: keel}, 0.6, outward=(0, 0, -1))]
    lamp_unit(parts, Vector((0, y + 0.042, z - 0.030)), 0.038, lod)
    lamp_unit(parts, Vector((0, y - 0.060, z - 0.028)), 0.034, lod)
    for side in (1.0, -1.0):
        cheek = kit.panel("cheek", "secondary", [[(side * px, py, pz) for pz, py, px in column] for column in [
            [(z + 0.040, y - 0.150, 0.066), (z + 0.022, y - 0.020, 0.108), (z + 0.038, y + 0.120, 0.088)],
            [(z + 0.120, y - 0.240, 0.128), (z + 0.105, y - 0.060, 0.150), (z + 0.085, y + 0.105, 0.110)],
            [(z + 0.215, y - 0.262, 0.138), (z + 0.230, y - 0.120, 0.168), (z + 0.165, y + 0.020, 0.130)]]],
            lod, {1: [0.9, 0.9]}, 0.65, outward=(side, 0, 0))
        parts.append(cheek)
        if lod < 2:
            parts.append(kit.tube("leg", "dark_metal", [(side * 0.050, y - 0.16, z + 0.17), (side * 0.085, y - 0.02, z + 0.06), (side * 0.070, y + 0.14, z + 0.055)], 0.009, lod, 8, 5))
        if lod == 0:
            for dz, dy in [(0.070, -0.100), (0.160, -0.170)]:
                parts += kit.hex_bolt((side * 0.155, y + dy, z + dz), (side, 0, 0), 0.007, 0, "dark_metal")
    # Road book holder and instruments behind the screen.
    parts.append(kit.box("roadbook", "trim", (0, y + 0.135, z + 0.060), (0.150, 0.060, 0.038), (-0.6, 0, 0), lod, 0.012))
    if lod == 0:
        parts.append(kit.box("glass", "lens", (0, y + 0.1565, z + 0.0705), (0.118, 0.006, 0.026), (-0.6, 0, 0), lod, 0.001))
        for side in (1.0, -1.0):
            parts.append(kit.lathe("knob", "alloy", (side * 0.075, y + 0.135, z + 0.060), (side, 0, 0), [(0.0, 0.012), (0.014, 0.012), (0.016, 0.006)], 0, 16, 0.001))
    return parts, []


def screen(lod, y, z, tall, wide):
    """A curved tinted sheet with a rounded top edge, rubber trim and two stays."""
    columns = []
    for t, shrink in [(0.0, 1.0), (0.3, 0.96), (0.6, 0.90), (0.82, 0.76), (0.95, 0.54), (1.0, 0.30)]:
        half = wide * 0.5 * shrink
        cz = z + tall * (0.30 * t + 0.25 * t * t)
        drop = 0.065 * (1.0 - 0.35 * t)
        columns.append([(half * s, y + tall * t - 0.012 * s * s * t, cz + drop * s * s) for s in (-1.0, -0.62, 0.0, 0.62, 1.0)])
    parts = [kit.panel("screen", "screen", columns, lod, None, 0.2, thickness=0.0032, outward=(0, 0.3, -1), levels=(3, 1, 0))]
    if lod < 2:
        edge = [c[0] for c in columns] + [columns[-1][2]] + [c[-1] for c in reversed(columns)]
        parts.append(kit.tube("gasket", "hose", edge, 0.0048, lod, 8, 5))
        for side in (0, -1):
            hold = Vector(columns[1][side])
            sign = 1.0 if hold.x > 0 else -1.0
            parts.append(kit.tube("stay", "dark_metal", [hold, (sign * 0.085, y - 0.045, z + 0.085)], 0.0095, lod, 8, 1, False))
            parts += kit.hex_bolt(hold + Vector((sign * 0.006, 0, -0.002)), (sign, 0, -0.6), 0.0075, lod, "alloy")
    return parts


def screen_full_screen(lod):
    y = REF.head_top_y + 0.040
    z = REF.fork_point(REF.head_top_y).z - 0.130
    return screen(lod, y, z, 0.31, 0.32), []


def screen_rally_screen(lod):
    y = REF.head_top_y + 0.090
    z = REF.fork_point(REF.head_top_y).z - 0.110
    return screen(lod, y, z, 0.19, 0.21), []


# --- rally -----------------------------------------------------------------------------------

def tank_rally(lod):
    parts = [crown([(-0.350, 0.040, 0.076, 0.100), (-0.280, 0.100, 0.130, 0.130), (-0.180, 0.108, 0.140, 0.130),
                    (-0.070, 0.050, 0.118, 0.100), (0.050, -0.050, 0.080, 0.050)], lod)]
    if lod < 2:
        parts.append(kit.lathe("cap", "alloy", (0.0, H + 0.106, -0.225), (0, 1, -0.1), [(-0.006, 0.040), (0.010, 0.040), (0.016, 0.030), (0.017, 0.0)], lod, 32, 0.001))
    for side in (1.0, -1.0):
        saddle_tank = mirror_panel("side_tank", "body", [
            [(-0.415, -0.170, 0.160), (-0.440, -0.070, 0.178), (-0.420, 0.010, 0.160), (-0.370, 0.052, 0.120)],
            [(-0.350, -0.345, 0.162), (-0.360, -0.120, 0.214), (-0.335, 0.020, 0.192), (-0.295, 0.090, 0.130)],
            [(-0.220, -0.360, 0.164), (-0.210, -0.130, 0.208), (-0.200, 0.000, 0.190), (-0.195, 0.078, 0.140)],
            [(-0.080, -0.215, 0.160), (-0.070, -0.110, 0.176), (-0.085, -0.020, 0.160), (-0.095, 0.048, 0.124)],
            [(0.050, -0.135, 0.132), (0.075, -0.085, 0.140), (0.050, -0.052, 0.128), (0.030, -0.015, 0.100)]], lod, side,
            {1: [0.9, 0.9, 0.7, 0.3], 2: [0.5, 0.6, 0.5, 0.2]})
        parts.append(saddle_tank)
        parts += bolts_on(saddle_tank, [(-0.380, -0.050), (-0.120, -0.070), (-0.290, -0.300)], side, lod)
        parts.append(mirror_panel("skid", "trim", [
            [(-0.392, -0.205, 0.168), (-0.385, -0.262, 0.172), (-0.366, -0.310, 0.152)],
            [(-0.300, -0.285, 0.190), (-0.295, -0.352, 0.184), (-0.290, -0.384, 0.150)],
            [(-0.175, -0.262, 0.184), (-0.180, -0.322, 0.176), (-0.190, -0.350, 0.146)]], lod, side, {1: [0.6, 0.6]}, thickness=0.005))
        if lod == 0:
            parts.append(kit.lathe("filler", "alloy", (side * 0.204, H - 0.100, -0.265), (side, 0.25, 0), [(-0.008, 0.022), (0.008, 0.021), (0.012, 0.012), (0.012, 0.0)], 0, 24, 0.001))
            for i in range(3):
                parts.append(kit.tube("vent", "matte", [(side * 0.205, H - 0.170 - i * 0.028, -0.320 + i * 0.010), (side * 0.196, H - 0.160 - i * 0.028, -0.230 + i * 0.010)], 0.0055, 0, 8, 1, False))
        parts += side_cover(lod, side, 0.62)
    return parts, []


def rally_tail(lod):
    parts, detail = travel_tail(lod)
    for side in (1.0, -1.0):
        if lod < 2:
            # Tool roll strapped to each flank.
            parts.append(kit.tube("roll", "matte", [(side * 0.176, H - 0.075, 0.56), (side * 0.178, H - 0.062, 0.76)], 0.034, lod, 14, 1, False))
            for t in (0.60, 0.72):
                parts.append(kit.tube("strap", "hose", [(side * 0.176, H - 0.075 + (t - 0.56) * 0.065, t - 0.008), (side * 0.176, H - 0.075 + (t - 0.56) * 0.065, t + 0.008)], 0.037, lod, 14, 1, False))
    return parts, detail


# --- alloy cases -----------------------------------------------------------------------------

def rounded_ring(x, y0, y1, z0, z1, r):
    pts = [(y0 + r, z0), (y1 - r, z0), (y1, z0 + r), (y1, z1 - r), (y1 - r, z1), (y0 + r, z1), (y0, z1 - r), (y0, z0 + r)]
    return [(x, y, z) for y, z in pts]


def case(lod, side):
    cx, cy, cz = side * 0.305, H - 0.250, REF.rear_axle.z - 0.015
    w, h, d = 0.170, 0.290, 0.370
    y0, y1, z0, z1 = cy - h / 2, cy + h / 2, cz - d / 2, cz + d / 2
    radius = 0.028

    def shell(name, mat, lo, hi, grow, bevel):
        rings = [rounded_ring(cx + side * (-w / 2 - grow), lo, hi, z0 - grow, z1 + grow, radius),
                 rounded_ring(cx + side * (w / 2 + grow), lo, hi, z0 - grow, z1 + grow, radius)]
        return kit.loft(name, mat, rings, lod, True, bevel if lod == 0 else 0.0)

    parts = [shell("box", "alloy", y0, y1, 0.0, 0.010), shell("lid", "alloy", y1 + 0.003, y1 + 0.034, 0.008, 0.008)]
    if lod < 2:
        parts.append(shell("seal", "hose", y1 - 0.001, y1 + 0.005, 0.002, 0.001))
        for yy in (-0.055, 0.050):
            parts.append(kit.box("rib", "alloy", (cx + side * (w / 2 + 0.002), cy + yy, cz), (0.008, 0.022, d - 0.085), (0, 0, 0), lod, 0.0035, 1))
        parts.append(kit.box("flash", "primary", (cx + side * (w / 2 + 0.0035), cy - 0.002, cz), (0.004, 0.040, d - 0.085), (0, 0, 0), lod, 0.0012, 1))
        for zz in (z0 + 0.012, z1 - 0.012):
            for yy in (y0 + 0.022, y1 - 0.022):
                parts.append(kit.box("corner", "trim", (cx + side * (w / 2 - 0.004), yy, zz), (0.018, 0.046, 0.030), (0, 0, 0), lod, 0.008, 1))
        for zz in (cz - 0.095, cz + 0.095):
            parts.append(kit.box("latch", "dark_metal", (cx + side * (w / 2 + 0.012), y1 + 0.002, zz), (0.014, 0.046, 0.030), (0, 0, 0), lod, 0.004, 1))
            parts.append(kit.box("tongue", "chrome", (cx + side * (w / 2 + 0.021), y1 - 0.008, zz), (0.006, 0.026, 0.016), (0, 0, 0), lod, 0.002, 1))
        parts.append(kit.box("reflector", "tail_lamp", (cx + side * 0.02, cy - 0.095, z1 + 0.003), (0.070, 0.030, 0.008), (0, 0, 0), lod, 0.003, 1))
    if lod == 0:
        for zz in [cz + k * 0.070 for k in (-2, -1, 0, 1, 2)]:
            for yy in (y0 + 0.012, y1 - 0.012):
                parts.append(kit.lathe("rivet", "chrome", (cx + side * (w / 2), yy, zz), (side, 0, 0), [(0.0, 0.0048), (0.0022, 0.0042), (0.0032, 0.0)], 0, 10))
        parts.append(kit.tube("handle", "dark_metal", [(cx, y1 + 0.034, z0 + 0.09), (cx, y1 + 0.056, z0 + 0.11), (cx, y1 + 0.056, z1 - 0.11), (cx, y1 + 0.034, z1 - 0.09)], 0.0065, 0, 8, 4))
    return parts


def luggage_panniers(lod):
    return case(lod, 1.0) + case(lod, -1.0), []


def vec(v):
    return (v.x, v.y, v.z)


NOSE_MOUNTS = {"steer": STEER}

PARTS = {
    "tank_adventure": {"builder": tank_adventure, "mounts": bodywork.mounts({"number_side": (0.1648, H - 0.141, 0.232)}), "livery": paint_uv, "size": 1024},
    "tank_rally": {"builder": tank_rally, "mounts": bodywork.mounts({"number_side": (0.1648, H - 0.141, 0.232)}), "livery": paint_uv, "size": 1024},
    "front_fender_beak": {"builder": beak, "mounts": {"fender": vec(front.FENDER_AT)}, "size": 1024},
    "seat_stepped": {"builder": seat_stepped, "mounts": bodywork.mounts(), "size": 1024},
    "tail_beak": {"builder": travel_tail, "mounts": bodywork.mounts({"lamp": (0.0, H - 0.046, 0.975)}), "livery": paint_uv, "size": 1024},
    "tail_rally": {"builder": rally_tail, "mounts": bodywork.mounts({"lamp": (0.0, H - 0.046, 0.975)}), "livery": paint_uv, "size": 1024},
    "headlight_twin": {"builder": headlight_twin, "mounts": NOSE_MOUNTS, "size": 1024},
    "headlight_tower": {"builder": headlight_tower, "mounts": NOSE_MOUNTS, "size": 1024},
    "screen_full_screen": {"builder": screen_full_screen, "mounts": NOSE_MOUNTS, "size": 512},
    "screen_rally_screen": {"builder": screen_rally_screen, "mounts": NOSE_MOUNTS, "size": 512},
    "luggage_panniers": {"builder": luggage_panniers, "mounts": {"luggage": (0.0, H, REF.rear_axle.z)}, "size": 1024, "ao_distance": 0.06},
}
