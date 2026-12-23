"""The 300 two stroke, the two parallel twins and the electric drive."""
import math

from mathutils import Vector

import kit
import engine_kit as ek
from engine_kit import E, rel, vec
from engine_air import mounts_for, _part
from kit import REF


# --- 300 two stroke --------------------------------------------------------------------------

STROKE_CASE = [(-0.125, 0.005), (-0.108, 0.058), (-0.050, 0.078), (0.045, 0.072), (0.135, 0.058), (0.170, 0.005),
               (0.150, -0.055), (0.075, -0.082), (-0.020, -0.098), (-0.095, -0.075)]
STROKE = ek.Cylinder(-0.040, 0.056, 9.0)
STROKE_PORT = (STROKE.p(0.026, 0.078, 0.092), (0.30, -0.22, -0.93))


def two_stroke(lod):
    c = STROKE
    parts = ek.case(STROKE_CASE, 0.072, lod, "cast", ribs=[(-0.09, -0.02, -0.04, -0.075), (0.07, -0.064, 0.13, -0.030)])
    parts.append(ek.cover("clutch_base", "cast", 0.038, -0.012, 1.0, [(0.068, 0.100), (0.094, 0.100), (0.102, 0.092)], lod, 0.004, lobe=(math.radians(190), 0.30, 3)))
    parts.append(ek.cover("clutch_cover", "magnesium", 0.048, -0.014, 1.0, [(0.100, 0.072), (0.118, 0.068), (0.124, 0.054)], lod, 0.004))
    parts.append(ek.cover("clutch_dome", "magnesium", 0.048, -0.014, 1.0, [(0.122, 0.044), (0.132, 0.040), (0.135, 0.020)], lod, 0.003))
    parts += ek.screws(0.038, -0.012, 1.0, 0.103, 0.089, (20, 80, 140, 210, 280, 330), lod)
    parts.append(ek.cover("ign_base", "cast", -0.030, -0.010, -1.0, [(0.068, 0.082), (0.090, 0.082), (0.097, 0.074)], lod, 0.003, lobe=(math.radians(25), 0.25, 3)))
    parts.append(ek.cover("ign_cover", "black_paint", -0.032, -0.010, -1.0, [(0.096, 0.060), (0.110, 0.056), (0.115, 0.042)], lod, 0.004))
    parts += ek.screws(-0.030, -0.010, -1.0, 0.098, 0.072, (60, 180, 300), lod)
    parts += ek.sprocket_cover(0.072, lod, "black_paint", 0.118)
    parts += ek.gear_lever_shaft(0.050, -0.058, 0.076, lod)
    parts += ek.kickstart(0.112, 0.006, 0.134, 0.170, 0.075, lod, 0.072)
    # Plain water jacketed barrel with exhaust duct and transfer bulges, no fins.
    parts.append(c.stack("base_flange", "cast", [(-0.012, 0.070, 0.078), (0.012, 0.070, 0.078)], lod, 0.002))
    parts.append(c.stack("barrel", "cast", [(0.008, 0.052, 0.058), (0.035, 0.064, 0.068), (0.085, 0.066, 0.070), (0.132, 0.058, 0.062), (0.146, 0.064, 0.070)], lod, 0.004, 2.8))
    if lod < 2:
        for s in (-1.0, 1.0):
            parts.append(kit.tube("transfer", "cast", [c.p(s * 0.052, 0.008, -0.020), c.p(s * 0.064, 0.050, -0.024), c.p(s * 0.052, 0.098, -0.020)], [0.012, 0.020, 0.010], lod, 16, 6))
    if lod == 0:
        for x in (-0.054, 0.054):
            for d in (-0.060, 0.060):
                parts += c.bolt(x, 0.026, d, lod, 0.0062, "cast", 0.020)
    # Head: squat, ribbed, with the plug standing in the middle of it.
    parts.append(c.stack("head_gasket", "brass", [(0.145, 0.065, 0.071), (0.150, 0.065, 0.071)], lod, 0.0008, 2.8))
    parts.append(c.stack("head", "cast", [(0.149, 0.064, 0.070), (0.166, 0.064, 0.070), (0.186, 0.048, 0.052), (0.198, 0.028, 0.030)], lod, 0.004, 2.4))
    if lod == 0:
        for k in range(6):
            a = math.radians(k * 60 + 30)
            parts += c.bolt(math.cos(a) * 0.052, 0.178, math.sin(a) * 0.056, lod, 0.0062, "cast", 0.022)
        for x in (-0.028, 0.0, 0.028):
            parts.append(kit.box("head_rib", "cast", c.p(x, 0.180, 0.0), (0.0052, 0.020, 0.094), (-c.tilt, 0, 0), 0, 0.0018, 1))
    parts += ek.plug(c.p(0.0, 0.200, 0.0), c.up, [c.p(0.0, 0.275, -0.012), c.p(-0.035, 0.285, -0.07), c.p(-0.035, 0.26, -0.13)], lod)
    # Power valve cover on the right front, over the exhaust port.
    parts.append(kit.lathe("valve_cover", "black_paint", c.p(0.050, 0.092, 0.048), Vector((1, 0, 0)) + c.fwd * 0.55, [(-0.010, 0.030), (0.018, 0.029), (0.027, 0.020), (0.029, 0.0)], lod, 28, 0.003))
    if lod == 0:
        d = (Vector((1, 0, 0)) + c.fwd * 0.55).normalized()
        base = c.p(0.050, 0.092, 0.048) + d * 0.030
        parts += kit.hex_bolt(base + c.up * 0.010, d, 0.0046, 0, "alloy", True)
        parts += kit.hex_bolt(base - c.up * 0.010, d, 0.0046, 0, "alloy", True)
    parts += ek.exhaust_port(STROKE_PORT[0], STROKE_PORT[1], lod, 0.022, c.p(0.012, 0.078, 0.050))
    # Reed valve block at the back of the barrel, then carburettor and air box.
    parts.append(c.stack("reed_block", "cast", [(0.004, 0.042, 0.022, -0.070), (0.052, 0.038, 0.024, -0.074), (0.072, 0.030, 0.016, -0.066)], lod, 0.004))
    if lod == 0:
        for x in (-0.030, 0.030):
            parts += kit.hex_bolt(c.p(x, 0.030, -0.097), -c.fwd, 0.0055, 0, "alloy", True)
    parts += ek.carburettor(c.p(0.0, 0.040, -0.092) + Vector((0, 0.02, 0)), lod, 0.026, rel(0, 0.135, 0.165))
    parts.append(ek.airbox("airbox", "matte", [(0.150, 0.045, 0.100, 0.200), (0.180, 0.074, 0.080, 0.270), (0.260, 0.078, 0.095, 0.320), (0.298, 0.056, 0.160, 0.305)], lod, 0.02))
    # Water pump and hoses.
    pump = (-0.094, -0.040)
    parts.append(ek.cover("pump", "black_paint", pump[0], pump[1], 1.0, [(0.070, 0.034), (0.100, 0.033), (0.108, 0.020)], lod, 0.003))
    parts += ek.screws(pump[0], pump[1], 1.0, 0.101, 0.028, (90, 210, 330), lod, "black_paint", 0.006)
    if lod < 2:
        parts += ek.hose([rel(0.100, -0.040, -0.108), rel(0.102, 0.010, -0.142), rel(0.075, 0.060, -0.130), rel(0.040, 0.078, -0.095)], 0.0135, lod)
        parts += ek.hose([c.p(0.030, 0.180, 0.050), c.p(0.052, 0.215, 0.085), rel(0.085, 0.285, -0.190), rel(0.090, 0.320, -0.215)], 0.0135, lod)
    if lod == 0:
        parts.append(kit.tube("clutch_cable", "hose", [rel(0.085, 0.070, -0.030), rel(0.125, 0.180, -0.130), rel(0.095, 0.320, -0.185), rel(0.040, 0.420, -0.245)], 0.004, 0, 7, 8))
    parts += ek.lugs([(-0.108, 0.050, 0.080), (-0.085, -0.082, 0.076), (0.150, 0.042, 0.078)], lod)
    return parts, []


# --- parallel twins --------------------------------------------------------------------------

TWIN_CASE = [(-0.170, 0.005), (-0.150, 0.068), (-0.085, 0.095), (0.020, 0.092), (0.0980, 0.078), (0.1560, 0.025),
             (0.170, -0.050), (0.100, -0.100), (-0.020, -0.122), (-0.120, -0.105), (-0.165, -0.055)]
RETRO = ek.Cylinder(-0.050, 0.072, 9.0)
RETRO_PORTS = [(RETRO.p(x, 0.190, 0.098), (x * 0.9, -0.42, -0.9)) for x in (-0.048, 0.064)]


def twin_retro(lod):
    c = RETRO
    parts = ek.case(TWIN_CASE, 0.112, lod, "black_paint", ears=False, ribs=[(-0.13, -0.03, -0.06, -0.095), (0.09, -0.088, 0.16, -0.045)])
    # Big polished teardrop covers: clutch on the right, alternator on the left.
    parts.append(ek.cover("clutch_base", "black_paint", 0.040, -0.012, 1.0, [(0.1080, 0.114), (0.1280, 0.114), (0.1350, 0.108)], lod, 0.004, lobe=(math.radians(188), 0.34, 4)))
    parts.append(ek.cover("clutch_cover", "polished", 0.042, -0.012, 1.0, [(0.1330, 0.104), (0.1440, 0.100), (0.1580, 0.084), (0.1650, 0.056), (0.1670, 0.022)], lod, 0.003, lobe=(math.radians(188), 0.30, 4)))
    parts.append(ek.cover("clutch_badge", "black_paint", 0.042, -0.012, 1.0, [(0.1650, 0.030), (0.1690, 0.028), (0.1705, 0.012)], lod, 0.001))
    parts += ek.screws(0.040, -0.012, 1.0, 0.136, 0.108, (30, 90, 150, 225, 285, 335), lod, "black_paint", 0.0085)
    parts.append(ek.cover("alt_base", "black_paint", -0.040, -0.010, -1.0, [(0.1080, 0.106), (0.1280, 0.106), (0.1350, 0.100)], lod, 0.004, lobe=(math.radians(10), 0.28, 4)))
    parts.append(ek.cover("alt_cover", "polished", -0.042, -0.010, -1.0, [(0.1330, 0.096), (0.1460, 0.092), (0.1590, 0.072), (0.1640, 0.044), (0.1650, 0.016)], lod, 0.003))
    parts += ek.screws(-0.040, -0.010, -1.0, 0.136, 0.099, (60, 140, 220, 310), lod, "black_paint", 0.0085)
    parts += ek.sprocket_cover(0.112, lod, "black_paint", 0.120)
    parts += ek.gear_lever_shaft(0.075, -0.072, 0.118, lod)
    # Two finned barrels in one block with a slot of air between them, finned head, rounded cam cover.
    parts.append(c.stack("flange", "black_paint", [(-0.014, 0.108, 0.078), (0.012, 0.108, 0.078)], lod, 0.002))
    for x in (-0.056, 0.056):
        parts.append(c.stack("barrel", "black_paint", [(0.008, 0.046, 0.052), (0.150, 0.046, 0.052)], lod, 0.002, 2.2, x))
    parts += c.fins("alloy", 0.014, 0.146, 12, lambda t: 0.106 + 0.012 * t, lambda t: 0.076 + 0.014 * t, lod, 0.0028, 3.6)
    parts.append(c.stack("head_core", "black_paint", [(0.146, 0.096, 0.066), (0.226, 0.098, 0.070)], lod, 0.004))
    parts += c.fins("alloy", 0.152, 0.222, 7, lambda t: 0.122 - 0.008 * t, lambda t: 0.100 - 0.012 * t, lod, 0.0032, 3.6)
    parts.append(c.stack("cam_cover", "polished", [(0.224, 0.100, 0.066), (0.240, 0.098, 0.064), (0.266, 0.090, 0.050), (0.278, 0.076, 0.028)], lod, 0.006, 3.0))
    for x in (-0.058, 0.058):
        parts.append(kit.lathe("cam_hump", "polished", c.p(x, 0.262, 0.0), c.up, [(0.0, 0.040), (0.014, 0.036), (0.022, 0.024), (0.024, 0.0)], lod, 32, 0.002))
        for d in (-0.040, 0.040):
            parts += c.bolt(x * 0.45, 0.276, d, lod, 0.006, "polished", 0.020)
    parts.append(kit.lathe("filler", "black_paint", c.p(0.0, 0.272, 0.010), c.up, [(0.0, 0.022), (0.014, 0.021), (0.018, 0.012), (0.019, 0.0)], lod, 24, 0.002))
    for s in (-1.0, 1.0):
        parts += ek.plug(c.p(s * 0.114, 0.180, -0.012), (s, 0.35, 0), [c.p(s * 0.140, 0.245, -0.04), c.p(s * 0.10, 0.29, -0.09), c.p(s * 0.04, 0.28, -0.12)], lod)
    for (at, out), x in zip(RETRO_PORTS, (-0.048, 0.064)):
        parts += ek.exhaust_port(at, out, lod, 0.020, c.p(x * 0.9, 0.190, 0.050))
    # A carburettor behind each port.
    for x in (-0.052, 0.052):
        parts += ek.carburettor(c.p(x, 0.188, -0.082), lod, 0.022, rel(x * 0.6, 0.200, 0.160))
    parts.append(ek.airbox("airbox", "black_paint", [(0.150, 0.070, 0.140, 0.240), (0.175, 0.096, 0.115, 0.275), (0.250, 0.098, 0.125, 0.285), (0.285, 0.072, 0.170, 0.270)], lod, 0.028))
    parts += ek.lugs([(-0.158, 0.064, 0.120), (-0.130, -0.108, 0.116), (0.165, 0.052, 0.118)], lod, "black_paint", 0.018)
    return parts, []


MODERN = ek.Cylinder(-0.055, 0.062, 26.0)
MODERN_PORTS = [(MODERN.p(x, 0.170, 0.102), (x * 0.9, -0.62, -0.78)) for x in (-0.048, 0.064)]


def twin_modern(lod):
    c = MODERN
    parts = ek.case(TWIN_CASE, 0.112, lod, "black_paint", ribs=[(-0.14, -0.02, -0.07, -0.095), (-0.11, 0.010, -0.05, -0.070), (0.09, -0.088, 0.16, -0.045), (0.08, 0.060, 0.15, 0.030)])
    # Faceted covers with a raised inner face.
    parts.append(ek.cover("clutch_base", "black_paint", 0.035, -0.012, 1.0, [(0.1030, 0.116), (0.1280, 0.116), (0.1360, 0.108)], lod, 0.004, lobe=(math.radians(200), 0.28, 3)))
    parts.append(ek.cover("clutch_cover", "magnesium", 0.044, -0.014, 1.0, [(0.1340, 0.084), (0.1500, 0.080), (0.1580, 0.062)], lod, 0.006, power=2.0, lobe=(math.radians(30), 0.18, 6)))
    parts.append(ek.cover("clutch_inlay", "black_paint", 0.044, -0.014, 1.0, [(0.1560, 0.044), (0.1640, 0.040), (0.1660, 0.026)], lod, 0.002))
    parts += ek.screws(0.035, -0.012, 1.0, 0.137, 0.104, (15, 65, 120, 180, 245, 310), lod, "black_paint")
    parts += ek.screws(0.044, -0.014, 1.0, 0.159, 0.052, (30, 150, 270), lod, "magnesium", 0.0075)
    parts.append(ek.cover("alt_base", "black_paint", -0.045, -0.008, -1.0, [(0.1030, 0.108), (0.1260, 0.108), (0.1340, 0.098)], lod, 0.004, lobe=(math.radians(15), 0.30, 3)))
    parts.append(ek.cover("alt_cover", "magnesium", -0.050, -0.008, -1.0, [(0.1320, 0.076), (0.1480, 0.070), (0.1560, 0.052)], lod, 0.006, lobe=(math.radians(150), 0.18, 6)))
    parts += ek.screws(-0.045, -0.008, -1.0, 0.135, 0.094, (55, 135, 225, 320), lod, "black_paint")
    parts.append(ek.cover("pump", "cast", -0.130, -0.048, 1.0, [(0.1030, 0.044), (0.1340, 0.043), (0.1440, 0.024)], lod, 0.003))
    parts += ek.screws(-0.130, -0.048, 1.0, 0.135, 0.037, (90, 210, 330), lod, "cast", 0.007)
    parts += ek.sprocket_cover(0.112, lod, "black_paint", 0.120)
    parts += ek.gear_lever_shaft(0.080, -0.072, 0.118, lod)
    # Smooth water jacketed block, steeply inclined, with a wide low cam cover.
    parts.append(c.stack("flange", "black_paint", [(-0.014, 0.104, 0.078), (0.014, 0.104, 0.078)], lod, 0.002))
    parts.append(c.stack("block", "black_paint", [(0.010, 0.094, 0.064), (0.045, 0.098, 0.068), (0.130, 0.102, 0.070), (0.142, 0.110, 0.078)], lod, 0.005, 5.0))
    parts.append(c.stack("head_joint", "alloy", [(0.141, 0.112, 0.080), (0.147, 0.112, 0.080)], lod, 0.001))
    parts.append(c.stack("head", "black_paint", [(0.146, 0.110, 0.078), (0.170, 0.116, 0.090), (0.212, 0.114, 0.088), (0.224, 0.104, 0.080)], lod, 0.005, 5.0))
    parts.append(c.stack("cam_gasket", "hose", [(0.223, 0.100, 0.078), (0.230, 0.100, 0.078)], lod, 0.001, 5.0))
    parts.append(c.stack("cam_cover", "magnesium", [(0.229, 0.098, 0.076), (0.248, 0.096, 0.074), (0.268, 0.082, 0.056), (0.274, 0.058, 0.034)], lod, 0.006, 4.0))
    for x in (-0.060, 0.060):
        for d in (-0.046, 0.046):
            parts += c.bolt(x, 0.265, d, lod, 0.0058, "magnesium", 0.024)
    if lod == 0:
        for x in (-0.054, 0.0, 0.054):
            parts.append(kit.box("web", "black_paint", c.p(x, 0.076, 0.070), (0.012, 0.118, 0.012), (-c.tilt, 0, 0), 0, 0.003, 1))
        for x in (-0.038, 0.038):
            parts.append(kit.lathe("coil", "hose", c.p(x, 0.268, 0.0), c.up, [(0.0, 0.016), (0.020, 0.015), (0.026, 0.008)], 0, 16, 0.001))
            parts.append(kit.tube("coil_lead", "hose", [c.p(x, 0.290, 0.0), c.p(x * 1.4, 0.305, -0.05), c.p(x * 0.6, 0.27, -0.12)], 0.0045, 0, 8, 8))
    for (at, out), x in zip(MODERN_PORTS, (-0.048, 0.064)):
        parts += ek.exhaust_port(at, out, lod, 0.021, c.p(x * 0.9, 0.170, 0.055))
    for x in (-0.060, 0.060):
        a = c.p(x, 0.192, -0.084)
        parts.append(kit.lathe("throttle", "alloy", a, -c.fwd, [(-0.004, 0.028), (0.002, 0.032), (0.040, 0.032), (0.046, 0.027)], lod, 26, 0.0015))
        parts.append(kit.tube("boot", "hose", [a - c.fwd * 0.046, rel(x * 0.75, 0.210, 0.110), rel(x * 0.6, 0.210, 0.160)], [0.030, 0.034, 0.036], lod, 20, 6))
    parts.append(ek.airbox("airbox", "matte", [(0.150, 0.075, 0.150, 0.260), (0.175, 0.100, 0.120, 0.300), (0.250, 0.100, 0.130, 0.310), (0.285, 0.075, 0.180, 0.290)], lod, 0.02))
    if lod < 2:
        parts += ek.hose([rel(0.128, -0.046, -0.158), rel(0.138, 0.020, -0.200), rel(0.115, 0.100, -0.215), rel(0.090, 0.150, -0.185)], 0.0165, lod)
        parts += ek.hose([c.p(0.090, 0.205, 0.060), c.p(0.115, 0.250, 0.110), rel(0.100, 0.330, -0.230)], 0.0165, lod)
    parts += ek.lugs([(-0.158, 0.064, 0.120), (-0.130, -0.108, 0.116), (0.165, 0.052, 0.118)], lod, "black_paint", 0.018)
    return parts, []


# --- electric --------------------------------------------------------------------------------

MOTOR = (0.105, -0.045)  # z, y from the engine centre: just ahead of the swingarm pivot


def pack_ring(z, half, low, high, lod, x=0.0, chamfer=0.022):
    pts = [(-half, low + chamfer), (-half + chamfer, low), (half - chamfer, low), (half, low + chamfer),
           (half, high - chamfer), (half - chamfer, high), (-half + chamfer, high), (-half, high - chamfer)]
    return [tuple(rel(x + a, b, z)) for a, b in pts]


def electric(lod):
    parts = []
    # Sealed battery case: fills where the tank and engine would sit.
    stations = [(-0.205, 0.060, 0.050, 0.245), (-0.165, 0.094, -0.035, 0.335), (-0.060, 0.098, -0.075, 0.370), (0.030, 0.098, -0.050, 0.372),
                (0.060, 0.092, 0.020, 0.366), (0.105, 0.078, 0.075, 0.300)]
    parts.append(kit.loft("pack", "pack", [pack_ring(z, h, lo, hi, lod) for z, h, lo, hi in stations], lod, True, ek.bev(lod, 0.008)))
    if lod < 2:
        # Lid joint and its clamp screws.
        lid = [(-0.170, 0.0995), (0.030, 0.1025), (0.058, 0.097)]
        for s in (-1.0, 1.0):
            parts.append(kit.tube("lid_joint", "alloy", [rel(s * (h - 0.002), 0.292, z) for z, h in lid], 0.0055, lod, 8, 4, False))
            if lod == 0:
                for z, h in [(-0.140, 0.0975), (-0.080, 0.099), (-0.020, 0.100), (0.040, 0.098)]:
                    parts += kit.hex_bolt(rel(s * (h + 0.003), 0.278, z), (s, 0, 0), 0.0055, 0, "alloy", True)
                # Vertical cooling ribs.
                for i in range(7):
                    z = -0.135 + 0.027 * i
                    parts.append(kit.box("pack_rib", "pack", rel(s * 0.0985, 0.135, z), (0.012, 0.230, 0.008), (0, 0, 0), 0, 0.0028, 1))
                parts.append(kit.box("rib_cap", "alloy", rel(s * 0.103, 0.258, -0.054), (0.006, 0.010, 0.180), (0, 0, 0), 0, 0.002, 1))
                parts.append(kit.box("warn", "orange", rel(s * 0.1065, 0.0, -0.110), (0.0025, 0.034, 0.036), (0, 0, 0), 0, 0.0015, 1))
    # Motor controller with deep fins on the front of the case.
    parts.append(kit.loft("controller", "black_paint", [pack_ring(z, h, lo, hi, lod, 0, 0.010) for z, h, lo, hi in
                                                        [(-0.262, 0.064, 0.085, 0.215), (-0.205, 0.070, 0.080, 0.225)]], lod, True, ek.bev(lod, 0.004)))
    if lod < 2:
        for i in range(9 if lod == 0 else 4):
            x = -0.056 + (0.014 if lod == 0 else 0.0373) * i
            parts.append(kit.box("fin", "alloy", rel(x, 0.150, -0.272), (0.0042, 0.120, 0.022), (0, 0, 0), lod, 0.0012, 1))
    # Motor: finned can lying across the frame, end bells and the reduction case on the left.
    mz, my = MOTOR
    parts.append(kit.lathe("motor", "dark_metal", rel(-0.082, my, mz), (1, 0, 0), [(0.0, 0.074), (0.006, 0.082), (0.158, 0.082), (0.164, 0.074)], lod, 40, 0.002))
    if lod < 2:
        for i in range(9 if lod == 0 else 3):
            x = -0.062 + (0.0155 if lod == 0 else 0.055) * i
            parts.append(kit.lathe("motor_fin", "alloy", rel(x, my, mz), (1, 0, 0), [(0.0, 0.092), (0.0055, 0.092)], lod, 40, 0.0012))
    parts.append(kit.lathe("end_bell", "alloy", rel(0.082, my, mz), (1, 0, 0), [(0.0, 0.080), (0.016, 0.076), (0.022, 0.052), (0.020, 0.040), (0.030, 0.032), (0.032, 0.0)], lod, 40, 0.002))
    parts.append(kit.lathe("gear_case", "cast", rel(-0.108, my, mz), (1, 0, 0), [(0.0, 0.070), (0.006, 0.084), (0.028, 0.086)], lod, 40, 0.003))
    if lod == 0:
        for k in range(6):
            a = math.radians(60 * k + 30)
            parts += kit.hex_bolt(rel(0.1005, my + math.sin(a) * 0.064, mz + math.cos(a) * 0.064), (1, 0, 0), 0.0058, 0, "alloy", True)
            parts += kit.hex_bolt(rel(-0.1090, my + math.sin(a) * 0.062, mz + math.cos(a) * 0.062), (-1, 0, 0), 0.0058, 0, "dark_metal", True)
    parts += ek.sprocket_cover(0.096, lod, "dark_metal", 0.124)
    # Belly cradle plates tying the pack to the motor.
    parts.append(ek.airbox("belly", "black_paint", [(-0.130, 0.060, -0.098, -0.060), (-0.020, 0.072, -0.118, -0.055), (0.060, 0.070, -0.108, -0.040)], lod, 0.01))
    # Orange high voltage cables with their glands.
    for x, z0 in [(0.040, -0.150), (0.064, -0.120)]:
        path = [rel(x, -0.070, z0), rel(x + 0.048, -0.105, z0 + 0.075), rel(x + 0.060, -0.118, 0.010), rel(x + 0.052, -0.112, 0.085), rel(0.070, -0.085, 0.135)]
        path = [rel(x, -0.030, z0), rel(x + 0.052, -0.075, z0 + 0.050), rel(x + 0.058, -0.105, 0.000), rel(x + 0.046, -0.100, 0.060), rel(0.078, -0.092, 0.088)]
        parts.append(kit.tube("hv", "orange", path, 0.0105, lod, 12, 8))
        if lod == 0:
            d = (path[1] - path[0]).normalized()
            parts.append(kit.lathe("gland", "black_paint", path[0], d, [(-0.010, 0.0155), (0.014, 0.0155), (0.022, 0.012)], 0, 8, 0.0012))
    if lod < 2:
        parts.append(kit.tube("hv_front", "orange", [rel(0.050, 0.105, -0.255), rel(0.085, 0.030, -0.245), rel(0.078, -0.030, -0.205), rel(0.052, -0.045, -0.150)], 0.0095, lod, 12, 8))
    return parts, []


def electric_mounts():
    m = {"engine": vec(E), "top": vec(rel(0, 0.385, 0))}
    for name, l in [("lug_front", (-0.172, 0.300, 0.092)), ("lug_low", (-0.040, -0.100, 0.072)), ("lug_rear", (0.130, -0.005, 0.090)), ("lug_head", (-0.090, 0.372, 0.050))]:
        m[name] = vec(rel(l[2], l[1], l[0]))
    return m


def _twin_mounts(ports, top, head_z):
    m = mounts_for(ports[1][0], ports[1][1], (-0.158, 0.064, 0.120), (-0.130, -0.108, 0.116), (0.165, 0.052, 0.118), (head_z, 0.345, 0.070), top)
    m.update(ek.port_mounts(ports[0][0], ports[0][1], "port2"))
    return m


PARTS = {
    "engine_two_stroke": _part(two_stroke, mounts_for(STROKE_PORT[0], STROKE_PORT[1], (-0.108, 0.050, 0.080), (-0.085, -0.082, 0.076), (0.150, 0.042, 0.078), (-0.068, 0.240, 0.040), 0.285)),
    "engine_twin_retro": _part(twin_retro, _twin_mounts(RETRO_PORTS, 0.360, -0.100)),
    "engine_twin_modern": _part(twin_modern, _twin_mounts(MODERN_PORTS, 0.345, -0.170)),
    "engine_electric": _part(electric, electric_mounts()),
}
