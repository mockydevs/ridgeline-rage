"""Air cooled singles (utility 125/150, 240 trail, trials, 650) and the V-twin."""
import math

from mathutils import Vector

import kit
import engine_kit as ek
from engine_kit import E, rel, vec


def mounts_for(port, out, lug_front, lug_low, lug_rear, lug_head, top):
    """Lugs are (z, y, half width) from the engine centre."""
    m = {"engine": vec(E), "top": vec(rel(0, top, 0))}
    m.update(ek.port_mounts(port, out))
    for name, l in [("lug_front", lug_front), ("lug_low", lug_low), ("lug_rear", lug_rear), ("lug_head", lug_head)]:
        m[name] = vec(rel(l[2], l[1], l[0]))
    return m


# --- utility 125 / 150 -----------------------------------------------------------------------

SMALL_CASE = [(-0.135, 0.000), (-0.115, 0.050), (-0.050, 0.072), (0.050, 0.068), (0.130, 0.055), (0.168, 0.005),
              (0.145, -0.055), (0.070, -0.082), (-0.030, -0.092), (-0.108, -0.070)]
SMALL = ek.Cylinder(-0.045, 0.052, 16.0)
SMALL_PORT = (SMALL.p(0.020, 0.140, 0.085), (0.18, -0.55, -0.80))


def small_air(lod):
    c = SMALL
    parts = ek.case(SMALL_CASE, 0.070, lod, "cast", ribs=[(-0.11, -0.03, -0.05, -0.078), (0.07, -0.062, 0.13, -0.03)])
    # Clutch side: one big round cover with a small inspection cap, the way commuter engines look.
    parts.append(ek.cover("clutch_base", "cast", 0.030, -0.006, 1.0, [(0.066, 0.088), (0.092, 0.088), (0.099, 0.082)], lod, 0.003, lobe=(math.radians(185), 0.34, 4)))
    parts.append(ek.cover("clutch_dome", "alloy", 0.040, -0.006, 1.0, [(0.097, 0.066), (0.110, 0.062), (0.118, 0.046), (0.121, 0.018)], lod, 0.003))
    parts += ek.screws(0.030, -0.006, 1.0, 0.0995, 0.079, (25, 80, 140, 220, 285, 340), lod, "cast", 0.0082)
    parts.append(ek.cover("oil_cap", "trim", -0.070, 0.028, 1.0, [(0.090, 0.017), (0.111, 0.017), (0.115, 0.012)], lod, 0.002))
    # Magneto cover, left.
    parts.append(ek.cover("mag_base", "cast", -0.028, -0.006, -1.0, [(0.066, 0.084), (0.092, 0.084), (0.097, 0.078)], lod, 0.003, lobe=(math.radians(20), 0.28, 4)))
    parts.append(ek.cover("mag_dome", "alloy", -0.032, -0.006, -1.0, [(0.095, 0.066), (0.108, 0.060), (0.116, 0.040), (0.118, 0.012)], lod, 0.003))
    parts += ek.screws(-0.028, -0.006, -1.0, 0.098, 0.075, (60, 150, 240, 320), lod, "cast", 0.0082)
    parts += ek.sprocket_cover(0.070, lod, "dark_metal", 0.115)
    parts += ek.gear_lever_shaft(0.045, -0.055, 0.075, lod)
    parts += ek.kickstart(0.092, 0.004, 0.128, 0.155, 0.080, lod, 0.070)
    # Barrel with many thin fins, then the finned head and rounded rocker cover.
    parts.append(c.stack("flange", "cast", [(-0.012, 0.054, 0.062), (0.012, 0.054, 0.062)], lod, 0.002))
    parts.append(c.stack("barrel", "cast", [(0.008, 0.038, 0.042), (0.112, 0.038, 0.042)], lod, 0.002, 2.4))
    parts += c.fins("cast", 0.012, 0.108, 9, lambda t: 0.060 + 0.010 * t, lambda t: 0.064 + 0.012 * t, lod, 0.0034)
    parts.append(c.stack("head_gasket", "hose", [(0.108, 0.050, 0.056), (0.113, 0.050, 0.056)], lod, 0.001))
    parts.append(c.stack("head_core", "cast", [(0.112, 0.048, 0.055), (0.172, 0.050, 0.058)], lod, 0.003))
    parts += c.fins("cast", 0.116, 0.168, 5, lambda t: 0.070 - 0.006 * t, lambda t: 0.080 - 0.008 * t, lod, 0.0036, 3.5)
    parts.append(c.stack("rocker", "alloy", [(0.170, 0.050, 0.064), (0.186, 0.050, 0.064), (0.202, 0.044, 0.056), (0.212, 0.026, 0.036)], lod, 0.004, 3.2))
    for x in (-0.034, 0.034):
        for d in (-0.046, 0.046):
            parts += c.bolt(x, 0.193, d, lod, 0.0055, "alloy", 0.018)
    if lod < 2:
        for d in (-0.030, 0.030):
            parts.append(kit.lathe("tappet", "alloy", c.p(0.0, 0.196, d * 1.25), c.up + c.fwd * math.copysign(0.45, d), [(0.0, 0.018), (0.012, 0.018), (0.018, 0.012), (0.019, 0.0)], lod, 8, 0.0015))
    # Pushrod tunnel up the right of the barrel.
    parts.append(kit.tube("pushrod", "cast", [c.p(0.058, 0.004, -0.030), c.p(0.060, 0.170, -0.030)], 0.012, lod, 14, 1, False))
    parts += ek.plug(c.p(-0.068, 0.140, 0.012), (-1, 0.25, -0.15), [c.p(-0.105, 0.19, -0.02), c.p(-0.07, 0.23, -0.07), c.p(-0.03, 0.235, -0.11)], lod)
    parts += ek.exhaust_port(SMALL_PORT[0], SMALL_PORT[1], lod, 0.017, c.p(0.012, 0.145, 0.045))
    # Carburettor and pressed air box.
    mouth = c.p(0.0, 0.138, -0.070)
    parts += ek.carburettor(mouth, lod, 0.019, rel(0, 0.150, 0.150))
    parts.append(ek.airbox("airbox", "black_paint", [(0.140, 0.040, 0.100, 0.190), (0.165, 0.062, 0.080, 0.230), (0.245, 0.064, 0.090, 0.240), (0.270, 0.045, 0.120, 0.220)], lod, 0.022))
    if lod == 0:
        parts += kit.hex_bolt(rel(0.066, 0.160, 0.205), (1, 0, 0), 0.008, 0, "alloy", True)
        parts.append(kit.tube("breather", "hose", [rel(0.03, 0.07, 0.10), rel(0.05, 0.11, 0.13), rel(0.045, 0.13, 0.15)], 0.006, 0, 8, 6))
        parts.append(kit.tube("clutch_cable", "hose", [rel(0.085, 0.075, -0.045), rel(0.110, 0.150, -0.110), rel(0.070, 0.270, -0.165), rel(0.030, 0.360, -0.220)], 0.004, 0, 7, 8))
        parts.append(kit.box("clutch_arm", "steel", rel(0.090, 0.072, -0.042), (0.012, 0.012, 0.048), (0.45, 0, 0), 0, 0.003, 1))
    parts += ek.lugs([(-0.118, 0.052, 0.078), (-0.092, -0.074, 0.074), (0.150, 0.038, 0.076)], lod)
    return parts, []


# --- 240 trail -------------------------------------------------------------------------------

TRAIL_CASE = [(-0.160, 0.000), (-0.140, 0.062), (-0.070, 0.085), (0.050, 0.080), (0.140, 0.062), (0.180, 0.008),
              (0.155, -0.060), (0.080, -0.095), (-0.040, -0.108), (-0.125, -0.085)]
TRAIL = ek.Cylinder(-0.050, 0.062, 13.0)
TRAIL_PORT = (TRAIL.p(0.030, 0.165, 0.098), (0.28, -0.30, -0.90))


def trail_air(lod):
    c = TRAIL
    parts = ek.case(TRAIL_CASE, 0.080, lod, "black_paint", ribs=[(-0.14, -0.03, -0.07, -0.090), (-0.12, -0.005, -0.06, -0.070), (0.07, -0.078, 0.14, -0.042)])
    parts.append(ek.cover("clutch_base", "black_paint", 0.020, -0.010, 1.0, [(0.076, 0.100), (0.102, 0.100), (0.110, 0.092)], lod, 0.003, lobe=(math.radians(195), 0.30, 4)))
    parts.append(ek.cover("clutch_cover", "alloy", 0.032, -0.012, 1.0, [(0.108, 0.072), (0.124, 0.070), (0.130, 0.056)], lod, 0.004))
    parts.append(ek.cover("clutch_boss", "alloy", 0.032, -0.012, 1.0, [(0.128, 0.030), (0.139, 0.026), (0.141, 0.012)], lod, 0.002))
    parts += ek.screws(0.020, -0.010, 1.0, 0.1105, 0.089, (20, 75, 130, 190, 250, 320), lod, "black_paint")
    parts += ek.screws(0.032, -0.012, 1.0, 0.131, 0.043, (90, 210, 330), lod, "alloy", 0.0072)
    parts.append(ek.cover("mag_base", "black_paint", -0.040, -0.006, -1.0, [(0.076, 0.094), (0.100, 0.094), (0.106, 0.086)], lod, 0.003, lobe=(math.radians(30), 0.30, 4)))
    parts.append(ek.cover("mag_cover", "alloy", -0.044, -0.006, -1.0, [(0.104, 0.068), (0.122, 0.064), (0.128, 0.048)], lod, 0.004))
    parts.append(ek.cover("timing_cap", "dark_metal", -0.044, -0.006, -1.0, [(0.126, 0.022), (0.135, 0.020), (0.137, 0.008)], lod, 0.002))
    parts += ek.screws(-0.040, -0.006, -1.0, 0.107, 0.083, (55, 145, 235, 320), lod, "black_paint")
    parts += ek.sprocket_cover(0.080, lod, "dark_metal")
    parts += ek.gear_lever_shaft(0.050, -0.066, 0.084, lod)
    parts += ek.kickstart(0.110, 0.000, 0.138, 0.165, 0.075, lod, 0.080)
    # Squared, deep finned barrel and head in black with the fin edges picked out by the light.
    parts.append(c.stack("flange", "black_paint", [(-0.012, 0.066, 0.074), (0.012, 0.066, 0.074)], lod, 0.002))
    parts.append(c.stack("barrel", "black_paint", [(0.008, 0.048, 0.052), (0.130, 0.048, 0.052)], lod, 0.002, 3.0))
    parts += c.fins("dark_metal", 0.014, 0.126, 8, lambda t: 0.070 + 0.018 * t, lambda t: 0.080 + 0.020 * t, lod, 0.0046, 4.5)
    parts.append(c.stack("head_gasket", "alloy", [(0.126, 0.064, 0.072), (0.132, 0.064, 0.072)], lod, 0.001))
    parts.append(c.stack("head_core", "black_paint", [(0.131, 0.062, 0.070), (0.200, 0.064, 0.074)], lod, 0.003))
    parts += c.fins("dark_metal", 0.138, 0.196, 4, lambda t: 0.086 - 0.012 * t, lambda t: 0.102 - 0.016 * t, lod, 0.0055, 4.5)
    parts.append(c.stack("cam_cover", "black_paint", [(0.198, 0.060, 0.072), (0.216, 0.058, 0.070), (0.236, 0.046, 0.058), (0.244, 0.028, 0.036)], lod, 0.004, 3.4))
    for x in (-0.042, 0.042):
        for d in (-0.052, 0.052):
            parts += c.bolt(x, 0.228, d, lod, 0.0058, "black_paint", 0.020)
    parts.append(kit.lathe("cam_end", "alloy", c.p(-0.060, 0.180, 0.0), (-1, 0, 0), [(0.0, 0.040), (0.018, 0.038), (0.026, 0.026), (0.027, 0.0)], lod, 30, 0.0015))
    if lod == 0:
        for d in (-0.028, 0.028):
            parts += kit.hex_bolt(c.p(-0.0868, 0.180, d), (-1, 0, 0), 0.005, 0, "alloy", True)
    parts.append(kit.tube("cam_chain", "black_paint", [c.p(-0.060, 0.004, -0.008), c.p(-0.062, 0.172, -0.006)], 0.018, lod, 16, 1, False))
    parts += ek.plug(c.p(0.082, 0.160, -0.010), (1, 0.45, -0.2), [c.p(0.105, 0.22, -0.05), c.p(0.06, 0.27, -0.09), c.p(0.02, 0.27, -0.14)], lod)
    parts += ek.exhaust_port(TRAIL_PORT[0], TRAIL_PORT[1], lod, 0.019, c.p(0.018, 0.165, 0.055))
    parts += ek.carburettor(c.p(0.0, 0.165, -0.086), lod, 0.023, rel(0, 0.185, 0.160))
    parts.append(ek.airbox("airbox", "matte", [(0.145, 0.045, 0.125, 0.235), (0.175, 0.074, 0.100, 0.285), (0.255, 0.076, 0.110, 0.320), (0.295, 0.056, 0.170, 0.310)], lod, 0.02))
    if lod == 0:
        parts.append(kit.tube("clutch_cable", "hose", [rel(0.096, 0.085, -0.060), rel(0.125, 0.170, -0.125), rel(0.090, 0.310, -0.185), rel(0.040, 0.420, -0.250)], 0.004, 0, 7, 8))
        parts.append(kit.box("clutch_arm", "steel", rel(0.100, 0.080, -0.058), (0.012, 0.012, 0.050), (0.45, 0, 0), 0, 0.003, 1))
    parts += ek.lugs([(-0.140, 0.062, 0.088), (-0.108, -0.092, 0.084), (0.160, 0.045, 0.086)], lod)
    return parts, []


# --- trials ----------------------------------------------------------------------------------

TRIALS_CASE = [(-0.130, 0.005), (-0.108, 0.062), (-0.040, 0.078), (0.055, 0.072), (0.122, 0.048), (0.135, -0.010),
               (0.100, -0.055), (0.030, -0.076), (-0.050, -0.080), (-0.108, -0.055)]
TRIALS = ek.Cylinder(-0.050, 0.058, 22.0)
TRIALS_PORT = (TRIALS.p(0.022, 0.120, 0.078), (0.30, -0.45, -0.84))


def trials(lod):
    c = TRIALS
    parts = ek.case(TRIALS_CASE, 0.062, lod, "black_paint", ribs=[(-0.10, -0.02, -0.04, -0.068), (0.04, -0.062, 0.10, -0.030)])
    # Narrow magnesium covers, hugging the case so a foot can sit beside them.
    parts.append(ek.cover("clutch_base", "bronze", 0.012, -0.006, 1.0, [(0.058, 0.078), (0.082, 0.078), (0.088, 0.070)], lod, 0.003, lobe=(math.radians(190), 0.36, 4)))
    parts.append(ek.cover("clutch_cover", "bronze", 0.022, -0.008, 1.0, [(0.087, 0.052), (0.099, 0.048), (0.103, 0.034)], lod, 0.003))
    parts.append(ek.cover("clutch_cap", "alloy", 0.022, -0.008, 1.0, [(0.102, 0.018), (0.109, 0.016), (0.110, 0.006)], lod, 0.0015))
    parts += ek.screws(0.012, -0.006, 1.0, 0.0885, 0.068, (30, 100, 165, 235, 310), lod, "bronze", 0.0075)
    parts.append(ek.cover("mag_base", "bronze", -0.034, -0.004, -1.0, [(0.058, 0.072), (0.080, 0.072), (0.086, 0.064)], lod, 0.003, lobe=(math.radians(20), 0.30, 4)))
    parts.append(ek.cover("mag_cover", "bronze", -0.036, -0.004, -1.0, [(0.085, 0.048), (0.096, 0.042), (0.099, 0.022)], lod, 0.003))
    parts += ek.screws(-0.034, -0.004, -1.0, 0.0865, 0.063, (70, 180, 300), lod, "bronze", 0.0075)
    parts += ek.sprocket_cover(0.062, lod, "black_paint", 0.108)
    parts += ek.gear_lever_shaft(0.040, -0.050, 0.066, lod)
    parts += ek.kickstart(0.082, 0.010, 0.102, 0.135, 0.085, lod, 0.062)
    # Short barrel with a few shallow fins and a squat head.
    parts.append(c.stack("flange", "black_paint", [(-0.012, 0.052, 0.060), (0.012, 0.052, 0.060)], lod, 0.002))
    parts.append(c.stack("barrel", "black_paint", [(0.008, 0.042, 0.047), (0.090, 0.044, 0.049)], lod, 0.003, 2.6))
    parts += c.fins("black_paint", 0.016, 0.088, 6, lambda t: 0.054 + 0.012 * t, lambda t: 0.060 + 0.014 * t, lod, 0.0036, 2.6)
    parts.append(c.stack("head_gasket", "alloy", [(0.088, 0.055, 0.064), (0.094, 0.055, 0.064)], lod, 0.001))
    parts.append(c.stack("head", "dark_metal", [(0.093, 0.054, 0.063), (0.118, 0.060, 0.072), (0.150, 0.056, 0.068), (0.160, 0.046, 0.056)], lod, 0.005, 3.2))
    parts.append(c.stack("cam_cover", "bronze", [(0.158, 0.046, 0.056), (0.172, 0.044, 0.052), (0.182, 0.026, 0.032)], lod, 0.004, 2.8))
    for x in (-0.040, 0.040):
        for d in (-0.050, 0.050):
            parts += c.bolt(x, 0.160, d, lod, 0.0052, "dark_metal", 0.020)
    parts += ek.plug(c.p(-0.058, 0.128, 0.020), (-1, 0.3, -0.3), [c.p(-0.095, 0.16, -0.02), c.p(-0.06, 0.20, -0.07), c.p(-0.02, 0.20, -0.10)], lod)
    parts += ek.exhaust_port(TRIALS_PORT[0], TRIALS_PORT[1], lod, 0.017, c.p(0.010, 0.122, 0.040))
    parts += ek.carburettor(c.p(0.0, 0.118, -0.066), lod, 0.019, rel(0, 0.130, 0.130))
    parts.append(ek.airbox("airbox", "matte", [(0.120, 0.030, 0.085, 0.165), (0.145, 0.050, 0.070, 0.200), (0.205, 0.046, 0.085, 0.195), (0.230, 0.028, 0.105, 0.170)], lod, 0.016))
    if lod == 0:
        parts.append(kit.tube("clutch_cable", "hose", [rel(0.074, 0.070, -0.045), rel(0.095, 0.140, -0.095), rel(0.060, 0.250, -0.140), rel(0.030, 0.340, -0.200)], 0.0038, 0, 7, 8))
    parts += ek.lugs([(-0.112, 0.052, 0.070), (-0.090, -0.068, 0.066), (0.118, 0.034, 0.068)], lod, "black_paint", 0.013)
    return parts, []


# --- big air / oil cooled 650 ----------------------------------------------------------------

BIG_CASE = [(-0.185, 0.005), (-0.168, 0.075), (-0.100, 0.102), (0.000, 0.096), (0.110, 0.084), (0.180, 0.045),
            (0.195, -0.020), (0.160, -0.075), (0.080, -0.110), (-0.040, -0.128), (-0.135, -0.108), (-0.178, -0.060)]
BIG = ek.Cylinder(-0.062, 0.078, 7.0)
BIG_PORT = (BIG.p(0.036, 0.228, 0.122), (0.28, -0.25, -0.92))


def big_air(lod):
    c = BIG
    parts = ek.case(BIG_CASE, 0.096, lod, "cast", ribs=[(-0.17, -0.03, -0.09, -0.100), (-0.15, 0.000, -0.07, -0.082), (0.08, -0.092, 0.17, -0.045), (0.09, 0.066, 0.165, 0.035)])
    parts.append(ek.cover("clutch_base", "cast", 0.022, -0.016, 1.0, [(0.092, 0.122), (0.118, 0.122), (0.127, 0.112)], lod, 0.004, lobe=(math.radians(200), 0.26, 3)))
    parts.append(ek.cover("clutch_cover", "black_paint", 0.030, -0.018, 1.0, [(0.125, 0.094), (0.142, 0.090), (0.150, 0.074)], lod, 0.005))
    parts.append(ek.cover("clutch_cap", "alloy", 0.030, -0.018, 1.0, [(0.148, 0.050), (0.155, 0.048), (0.157, 0.040), (0.152, 0.030), (0.160, 0.020)], lod, 0.0012))
    parts += ek.screws(0.022, -0.016, 1.0, 0.128, 0.108, (15, 65, 115, 165, 220, 280, 330), lod)
    parts += ek.screws(0.030, -0.018, 1.0, 0.151, 0.064, (45, 135, 225, 315), lod, "black_paint", 0.008)
    # Oil filter cap on the front of the right side.
    parts.append(ek.cover("filter", "black_paint", -0.128, -0.010, 1.0, [(0.092, 0.046), (0.122, 0.044), (0.130, 0.032)], lod, 0.003))
    parts += ek.screws(-0.128, -0.010, 1.0, 0.123, 0.036, (20, 140, 260), lod, "black_paint", 0.0072)
    parts.append(ek.cover("mag_base", "cast", -0.050, -0.010, -1.0, [(0.092, 0.110), (0.116, 0.110), (0.124, 0.100)], lod, 0.004, lobe=(math.radians(25), 0.28, 3)))
    parts.append(ek.cover("mag_cover", "black_paint", -0.054, -0.010, -1.0, [(0.122, 0.082), (0.140, 0.076), (0.148, 0.058)], lod, 0.005))
    parts.append(ek.cover("timing_cap", "alloy", -0.054, -0.010, -1.0, [(0.146, 0.022), (0.154, 0.020), (0.156, 0.008)], lod, 0.002))
    parts += ek.screws(-0.050, -0.010, -1.0, 0.125, 0.096, (50, 130, 220, 315), lod)
    parts += ek.sprocket_cover(0.096, lod, "black_paint", 0.130)
    parts += ek.gear_lever_shaft(0.060, -0.076, 0.100, lod)
    # A tall, wide jug with deep round edged fins: the bulk of the machine.
    parts.append(c.stack("flange", "cast", [(-0.014, 0.084, 0.092), (0.014, 0.084, 0.092)], lod, 0.002))
    parts.append(c.stack("barrel", "dark_metal", [(0.010, 0.064, 0.068), (0.182, 0.064, 0.068)], lod, 0.002, 2.6))
    parts += c.fins("cast", 0.018, 0.176, 11, lambda t: 0.090 + 0.024 * math.sin(t * 2.0), lambda t: 0.098 + 0.028 * math.sin(t * 2.0), lod, 0.0046, 3.0)
    parts.append(c.stack("head_gasket", "hose", [(0.176, 0.082, 0.090), (0.183, 0.082, 0.090)], lod, 0.001))
    parts.append(c.stack("head_core", "cast", [(0.182, 0.078, 0.086), (0.266, 0.080, 0.092)], lod, 0.004))
    parts += c.fins("cast", 0.190, 0.262, 5, lambda t: 0.110 - 0.016 * t, lambda t: 0.124 - 0.022 * t, lod, 0.0056, 3.2)
    parts.append(c.stack("rocker", "black_paint", [(0.263, 0.074, 0.090), (0.284, 0.072, 0.088), (0.308, 0.058, 0.072), (0.316, 0.036, 0.046)], lod, 0.005, 3.4))
    for x in (-0.052, 0.052):
        for d in (-0.064, 0.064):
            parts += c.bolt(x, 0.300, d, lod, 0.0065, "black_paint", 0.022)
    if lod < 2:
        for d in (-0.050, 0.050):
            parts.append(kit.lathe("valve_cap", "alloy", c.p(0.0, 0.300, d * 1.15), c.up + c.fwd * math.copysign(0.55, d), [(0.0, 0.030), (0.016, 0.030), (0.022, 0.022), (0.023, 0.0)], lod, 24, 0.002))
    parts += ek.plug(c.p(-0.118, 0.215, 0.000), (-1, 0.35, -0.1), [c.p(-0.15, 0.29, -0.04), c.p(-0.09, 0.34, -0.09), c.p(-0.03, 0.34, -0.14)], lod)
    parts += ek.exhaust_port(BIG_PORT[0], BIG_PORT[1], lod, 0.023, c.p(0.022, 0.228, 0.070))
    parts += ek.carburettor(c.p(0.0, 0.226, -0.108), lod, 0.028, rel(0, 0.250, 0.165))
    parts.append(ek.airbox("airbox", "matte", [(0.150, 0.055, 0.170, 0.290), (0.180, 0.084, 0.130, 0.350), (0.260, 0.086, 0.135, 0.385), (0.300, 0.064, 0.200, 0.370)], lod, 0.022))
    # Electric starter across the cases behind the barrel.
    parts.append(kit.lathe("starter", "dark_metal", rel(-0.076, 0.118, 0.070), (1, 0, 0), [(0.0, 0.028), (0.006, 0.036), (0.118, 0.036), (0.126, 0.030)], lod, 30, 0.002))
    parts.append(kit.lathe("starter_end", "alloy", rel(0.046, 0.118, 0.070), (1, 0, 0), [(0.0, 0.030), (0.022, 0.029), (0.028, 0.016), (0.030, 0.0)], lod, 30, 0.0015))
    parts.append(ek.airbox("starter_seat", "cast", [(0.040, 0.066, 0.070, 0.095), (0.100, 0.066, 0.070, 0.095)], lod, 0.004))
    if lod == 0:
        parts.append(kit.tube("clutch_cable", "hose", [rel(0.122, 0.090, -0.070), rel(0.150, 0.180, -0.130), rel(0.110, 0.340, -0.195), rel(0.040, 0.450, -0.265)], 0.004, 0, 7, 8))
        parts.append(kit.box("clutch_arm", "steel", rel(0.124, 0.085, -0.068), (0.012, 0.012, 0.052), (0.45, 0, 0), 0, 0.003, 1))
    parts += ek.lugs([(-0.170, 0.070, 0.104), (-0.142, -0.112, 0.100), (0.176, 0.055, 0.102)], lod, "cast", 0.017)
    return parts, []


# --- V-twin ----------------------------------------------------------------------------------

V_CASE = [(-0.140, 0.000), (-0.118, 0.066), (-0.050, 0.096), (0.050, 0.096), (0.130, 0.064), (0.175, 0.000),
          (0.150, -0.062), (0.070, -0.100), (-0.040, -0.108), (-0.115, -0.075)]
V_FRONT = ek.Cylinder(-0.038, 0.062, 40.0)
V_REAR = ek.Cylinder(0.028, 0.068, -28.0)
V_PORT = (V_FRONT.p(0.045, 0.155, 0.095), (0.5, -0.2, -0.85))
V_PORT2 = (V_REAR.p(0.082, 0.160, -0.030), (0.9, -0.3, 0.35))


def v_twin(lod):
    parts = ek.case(V_CASE, 0.092, lod, "black_paint", ribs=[(-0.11, -0.03, -0.05, -0.088), (0.07, -0.082, 0.13, -0.045)])
    parts.append(ek.cover("primary_base", "black_paint", 0.030, -0.006, 1.0, [(0.088, 0.096), (0.114, 0.096), (0.122, 0.088)], lod, 0.004, lobe=(math.radians(185), 0.40, 3)))
    parts.append(ek.cover("primary_cover", "polished", 0.040, -0.006, 1.0, [(0.120, 0.068), (0.138, 0.062), (0.146, 0.042), (0.148, 0.012)], lod, 0.004))
    parts += ek.screws(0.030, -0.006, 1.0, 0.123, 0.085, (20, 80, 140, 220, 285, 335), lod, "black_paint")
    parts.append(ek.cover("mag_base", "black_paint", -0.036, -0.006, -1.0, [(0.088, 0.092), (0.112, 0.092), (0.118, 0.084)], lod, 0.004))
    parts.append(ek.cover("mag_cover", "polished", -0.036, -0.006, -1.0, [(0.116, 0.070), (0.132, 0.064), (0.140, 0.040)], lod, 0.004))
    parts += ek.screws(-0.036, -0.006, -1.0, 0.119, 0.081, (45, 135, 225, 315), lod, "black_paint")
    parts += ek.sprocket_cover(0.092, lod, "black_paint", 0.126)
    parts += ek.gear_lever_shaft(0.060, -0.066, 0.096, lod)
    for c, tag in [(V_FRONT, 1.0), (V_REAR, -1.0)]:
        parts.append(c.stack("flange", "black_paint", [(-0.012, 0.064, 0.064), (0.012, 0.064, 0.064)], lod, 0.002))
        parts.append(c.stack("barrel", "black_paint", [(0.008, 0.050, 0.050), (0.112, 0.050, 0.050)], lod, 0.002, 2.2))
        parts += c.fins("dark_metal", 0.012, 0.108, 8, lambda t: 0.068 + 0.016 * t, lambda t: 0.068 + 0.012 * t, lod, 0.0042, 2.4)
        parts.append(c.stack("head_gasket", "alloy", [(0.108, 0.062, 0.062), (0.113, 0.062, 0.062)], lod, 0.001))
        parts.append(c.stack("head_core", "black_paint", [(0.112, 0.060, 0.060), (0.172, 0.062, 0.062)], lod, 0.003, 3.0))
        parts += c.fins("dark_metal", 0.118, 0.168, 4, lambda t: 0.086 - 0.012 * t, lambda t: 0.078 - 0.008 * t, lod, 0.005, 3.0)
        parts.append(c.stack("rocker", "polished", [(0.170, 0.058, 0.060), (0.188, 0.056, 0.058), (0.206, 0.042, 0.044), (0.212, 0.022, 0.024)], lod, 0.004, 3.0))
        for x in (-0.038, 0.038):
            for d in (-0.040, 0.040):
                parts += c.bolt(x, 0.200, d, lod, 0.0055, "polished", 0.018)
        parts += ek.plug(c.p(-0.082, 0.148, 0.0), (-1, 0.2, 0), [c.p(-0.11, 0.20, 0.0), c.p(-0.05, 0.22, 0.0)], lod)
    parts += ek.exhaust_port(V_PORT[0], V_PORT[1], lod, 0.019, V_FRONT.p(0.030, 0.150, 0.040))
    parts += ek.exhaust_port(V_PORT2[0], V_PORT2[1], lod, 0.019, V_REAR.p(0.045, 0.155, -0.010))
    # Round air cleaner in the V, on the right.
    parts.append(kit.lathe("throttle", "alloy", rel(-0.040, 0.215, 0.000), (1, 0, 0), [(0.0, 0.026), (0.110, 0.030)], lod, 24, 0.002))
    parts.append(kit.lathe("cleaner", "polished", rel(0.084, 0.215, 0.000), (1, 0, 0), [(0.0, 0.052), (0.008, 0.062), (0.040, 0.062), (0.050, 0.050), (0.054, 0.020), (0.055, 0.0)], lod, 40, 0.0015))
    if lod == 0:
        parts += kit.hex_bolt(rel(0.1405, 0.215, 0.000), (1, 0, 0), 0.010, 0, "black_paint", True)
    parts += ek.lugs([(-0.128, 0.062, 0.100), (-0.100, -0.092, 0.096), (0.150, 0.048, 0.098)], lod, "black_paint", 0.016)
    return parts, []


def _part(builder, mounts, share=ek.GAME_SHARE):
    return {"builder": ek.masses_only(builder, share), "size": 2048, "final": 1024, "ao_distance": 0.07, "mounts": mounts}


_big = mounts_for(BIG_PORT[0], BIG_PORT[1], (-0.170, 0.070, 0.104), (-0.142, -0.112, 0.100), (0.176, 0.055, 0.102), (-0.094, 0.370, 0.070), 0.400)
# Where the oil lines leave the cases for the cooler.
_big["oil_a"] = vec(rel(0.062, -0.070, -0.170))
_big["oil_b"] = vec(rel(0.092, 0.045, -0.165))

PARTS = {
    "engine_small_air": _part(small_air, mounts_for(SMALL_PORT[0], SMALL_PORT[1], (-0.118, 0.052, 0.078), (-0.092, -0.074, 0.074), (0.150, 0.038, 0.076), (-0.085, 0.255, 0.050), 0.275)),
    "engine_trail_air": _part(trail_air, mounts_for(TRAIL_PORT[0], TRAIL_PORT[1], (-0.140, 0.062, 0.088), (-0.108, -0.092, 0.084), (0.160, 0.045, 0.086), (-0.092, 0.290, 0.060), 0.310)),
    "engine_trials": _part(trials, mounts_for(TRIALS_PORT[0], TRIALS_PORT[1], (-0.112, 0.052, 0.070), (-0.090, -0.068, 0.066), (0.118, 0.034, 0.068), (-0.105, 0.205, 0.046), 0.230)),
    "engine_big_air": _part(big_air, _big),
}
_v = mounts_for(V_PORT[0], V_PORT[1], (-0.128, 0.062, 0.100), (-0.100, -0.092, 0.096), (0.150, 0.048, 0.098), (-0.185, 0.235, 0.050), 0.265)
_v.update(ek.port_mounts(V_PORT2[0], V_PORT2[1], "port2"))
PARTS["engine_v_twin"] = _part(v_twin, _v)
