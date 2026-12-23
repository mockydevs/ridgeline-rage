"""A water cooled 450 class single: cases, covers, cylinder, head and the plumbing round them."""
import math
import random

from mathutils import Matrix, Vector

import engine_kit
import kit
from kit import REF

E = REF.engine
TILT = math.radians(9.0)  # the cylinder leans forward
BASE = E + Vector((0.0, 0.078, -0.048))
UP = Vector((0.0, math.cos(TILT), -math.sin(TILT)))
FWD = Vector((0.0, -math.sin(TILT), -math.cos(TILT)))


def rel(x, y, z):
    """Relative to the crank case centre."""
    return (E.x + x, E.y + y, E.z + z)


def cyl(x, along, fwd):
    """In the leaning cylinder's frame."""
    p = BASE + UP * along + FWD * fwd + Vector((x, 0, 0))
    return (p.x, p.y, p.z)


def smooth_outline(points, steps):
    """Closed Catmull-Rom through (z, y) points."""
    n = len(points)
    out = []
    for i in range(n):
        p0, p1, p2, p3 = (Vector(points[(i + k - 1) % n]) for k in range(4))
        for s in range(steps):
            t = s / steps
            out.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (-p0 + 3 * p1 - 3 * p2 + p3) * t * t * t))
    return out


CASE = [(-0.190, 0.005), (-0.170, 0.072), (-0.110, 0.098), (-0.010, 0.092), (0.090, 0.090), (0.175, 0.062),
        (0.205, 0.000), (0.178, -0.062), (0.090, -0.102), (-0.030, -0.130), (-0.125, -0.118), (-0.178, -0.066)]


def case_outline(lod, grow=0.0):
    pts = smooth_outline(CASE, [4, 2, 1][lod])
    out = []
    for p in pts:
        d = Vector((p.x - 0.0, p.y + 0.015))
        d.normalize()
        out.append((E.z + p.x + d.x * grow, E.y + p.y + d.y * grow))
    return out


def shaped_side(name, mat, centre, axis_sign, layers, lod, bevel=0.004):
    """A cover made of stacked outlines: layers = [(distance out, [(z, y), ...])]."""
    rings = [[(centre[0] + axis_sign * d, centre[1] + y, centre[2] + z) for z, y in outline] for d, outline in layers]
    return kit.loft(name, mat, rings, lod, True, bevel if lod == 0 else 0.0)


def ring_of(radius, lod, stretch=(1.0, 1.0), shift=(0.0, 0.0), lobe=None):
    n = [28, 14, 7][lod]
    out = []
    for i in range(n):
        a = math.tau * i / n
        r = radius
        if lobe:
            angle, amount, sharp = lobe
            r += radius * amount * max(0.0, math.cos(a - angle)) ** sharp
        out.append((shift[0] + math.cos(a) * r * stretch[0], shift[1] + math.sin(a) * r * stretch[1]))
    return out


def bosses(centre, sign, spots, lod, depth, radius=0.0095):
    """Screw bosses with a countersunk head on each."""
    parts = []
    if lod > 0:
        return parts
    for z, y in spots:
        at = Vector((centre[0] + sign * depth, centre[1] + y, centre[2] + z))
        parts.append(kit.lathe("boss", "dark_metal", at - Vector((sign * 0.014, 0, 0)), (sign, 0, 0),
                               [(0.0, radius * 1.25), (0.012, radius * 1.1), (0.0145, radius * 0.8)], 0, 16))
        parts += kit.hex_bolt(at + Vector((sign * 0.0008, 0, 0)), (sign, 0, 0), radius * 0.6, 0, "alloy", True)
    return parts


def crankcase(lod):
    parts = []
    w = 0.092
    rings = []
    for x, shrink in [(-w - 0.006, -0.016), (-w, -0.004), (-w + 0.012, 0.0), (w - 0.012, 0.0), (w, -0.004), (w + 0.006, -0.016)]:
        rings.append([(x, y, z) for z, y in case_outline(lod, shrink)])
    parts.append(kit.loft("case", "cast", rings, lod, True, 0.0025 if lod == 0 else 0.0))
    if lod < 2:
        # Split line: the two case halves meet on a raised gasket face.
        for x0, x1, mat in [(-0.0062, -0.0006, "cast"), (0.0006, 0.0062, "cast")]:
            parts.append(kit.loft("flange", mat, [[(x, y, z) for z, y in case_outline(lod, 0.0065)] for x in (x0, x1)], lod, True, 0.0012 if lod == 0 else 0.0))
    if lod == 0:
        outline = case_outline(0, 0.001)
        for i in range(2, len(outline), 5):
            z, y = outline[i]
            parts.append(kit.lathe("ear", "cast", (-0.010, y, z), (1, 0, 0), [(0.0, 0.0072), (0.020, 0.0072)], 0, 14, 0.001))
            for s in (1.0, -1.0):
                parts += kit.hex_bolt((s * 0.0105, y, z), (s, 0, 0), 0.0042, 0, "alloy", True)
        # Stiffening ribs under the front of the case and along the gearbox.
        for s in (1.0, -1.0):
            for k, (z0, y0, z1, y1) in enumerate([(-0.165, -0.040, -0.085, -0.100), (-0.150, -0.010, -0.070, -0.082),
                                                  (0.075, -0.082, 0.165, -0.038), (0.070, -0.055, 0.150, -0.012),
                                                  (0.085, 0.072, 0.165, 0.040)]):
                parts.append(kit.tube("rib", "cast", [rel(s * (w + 0.0055), y0, z0), rel(s * (w + 0.0055), y1, z1)], 0.0036, 0, 8, 1, False))
        # Engine mounting lugs.
        for z, y in [(-0.160, 0.070), (0.180, 0.045), (0.175, -0.055), (-0.150, -0.102)]:
            parts.append(kit.lathe("lug", "cast", rel(-0.098, y, z), (1, 0, 0), [(0.0, 0.012), (0.004, 0.017), (0.192, 0.017), (0.196, 0.012)], 0, 20, 0.0015))
            for s in (1.0, -1.0):
                parts += kit.hex_bolt(rel(s * 0.099, y, z), (s, 0, 0), 0.008, 0, "alloy", True)
    return parts


def clutch_side(lod):
    """Right side: the clutch cover, its domed cap, oil window, water pump and kick shaft."""
    parts = []
    c = (E.x, E.y - 0.012, E.z + 0.010)
    outer = ring_of(0.106, lod, lobe=(math.radians(205), 0.24, 3))
    parts.append(shaped_side("clutch_base", "cast", c, 1.0, [(0.086, outer), (0.104, outer), (0.112, ring_of(0.099, lod, lobe=(math.radians(205), 0.22, 3)))], lod, 0.0028))
    parts.append(shaped_side("clutch_cover", "dark_metal", c, 1.0, [
        (0.110, ring_of(0.082, lod)), (0.128, ring_of(0.079, lod)), (0.139, ring_of(0.066, lod))], lod, 0.004))
    parts.append(kit.lathe("clutch_cap", "magnesium", (c[0] + 0.137, c[1], c[2]), (1, 0, 0),
                           [(0.0, 0.056), (0.004, 0.055), (0.009, 0.048), (0.007, 0.044), (0.0075, 0.030), (0.012, 0.022), (0.013, 0.0)], lod, 48, 0.001))
    spots = [(math.cos(a) * 0.092, math.sin(a) * 0.092) for a in [math.radians(x) for x in (20, 75, 130, 185, 250, 315)]]
    parts += bosses(c, 1.0, spots, lod, 0.114)
    if lod == 0:
        for a in range(6):
            t = math.radians(a * 60 + 25)
            parts += kit.hex_bolt((c[0] + 0.1395, c[1] + math.sin(t) * 0.066, c[2] + math.cos(t) * 0.066), (1, 0, 0), 0.0042, 0, "alloy", True)
        # Oil sight glass.
        glass = rel(0.104, -0.076, -0.092)
        parts.append(kit.lathe("sight_ring", "alloy", glass, (1, 0, 0), [(-0.012, 0.0175), (0.006, 0.0170), (0.008, 0.0125), (0.003, 0.0115)], 0, 24))
        parts.append(kit.lathe("sight", "oil", glass, (1, 0, 0), [(0.0, 0.0115), (0.0055, 0.008), (0.0065, 0.0)], 0, 24))
        # Filler cap.
        cap = rel(0.106, 0.070, 0.070)
        parts.append(kit.lathe("oil_cap", "hose", cap, (1, 0.35, 0), [(-0.010, 0.016), (0.012, 0.016), (0.015, 0.012), (0.016, 0.0)], 0, 24, 0.001))
        parts.append(kit.box("oil_grip", "hose", (cap[0] + 0.017, cap[1] + 0.006, cap[2]), (0.008, 0.007, 0.028), (0, 0, 0.35), 0, 0.002, 1))
    # Water pump, low on the front of the cover.
    pump = rel(0.090, -0.050, -0.118)
    parts.append(kit.lathe("pump", "cast", pump, (1, 0, 0), [(0.0, 0.050), (0.030, 0.049), (0.040, 0.042), (0.048, 0.024), (0.050, 0.0)], lod, 36, 0.002))
    if lod == 0:
        for a in (40, 160, 280):
            t = math.radians(a)
            parts.append(kit.lathe("pump_ear", "cast", (pump[0], pump[1] + math.sin(t) * 0.050, pump[2] + math.cos(t) * 0.050), (1, 0, 0),
                                   [(0.014, 0.0085), (0.034, 0.0085)], 0, 14, 0.001))
            parts += kit.hex_bolt((pump[0] + 0.035, pump[1] + math.sin(t) * 0.050, pump[2] + math.cos(t) * 0.050), (1, 0, 0), 0.0045, 0, "alloy", True)
    # Kickstart shaft boss and folded lever behind the cover.
    shaft = rel(0.098, -0.012, 0.135)
    parts.append(kit.lathe("shaft_boss", "cast", shaft, (1, 0, 0), [(-0.01, 0.030), (0.012, 0.028), (0.018, 0.018)], lod, 28, 0.0018))
    if lod < 2:
        parts.append(kit.lathe("shaft", "alloy", shaft, (1, 0, 0), [(0.0, 0.011), (0.052, 0.011), (0.055, 0.008)], lod, 20, 0.001))
        parts.append(kit.tube("kick_arm", "alloy", [rel(0.146, -0.012, 0.135), rel(0.150, 0.045, 0.150), rel(0.152, 0.098, 0.172),
                                                     rel(0.150, 0.112, 0.200)], [0.010, 0.0085, 0.008], lod, 10, 6))
        parts.append(kit.tube("kick_peg", "hose", [rel(0.150, 0.112, 0.200), rel(0.180, 0.114, 0.204)], 0.0095, lod, 10, 1, False))
    return parts


def ignition_side(lod):
    """Left side: the ignition cover and the countershaft sprocket guard."""
    parts = []
    c = (E.x, E.y - 0.008, E.z - 0.050)
    base = ring_of(0.096, lod, lobe=(math.radians(150), 0.30, 3))
    parts.append(shaped_side("ign_base", "cast", c, -1.0, [(0.086, base), (0.104, base), (0.110, ring_of(0.090, lod, lobe=(math.radians(150), 0.27, 3)))], lod, 0.0028))
    parts.append(shaped_side("ign_cover", "magnesium", c, -1.0, [(0.108, ring_of(0.074, lod)), (0.130, ring_of(0.068, lod)), (0.137, ring_of(0.052, lod))], lod, 0.004))
    parts.append(kit.lathe("ign_cap", "dark_metal", (c[0] - 0.136, c[1], c[2]), (-1, 0, 0),
                           [(0.0, 0.032), (0.004, 0.030), (0.003, 0.018), (0.008, 0.014), (0.009, 0.0)], lod, 36, 0.001))
    spots = [(math.cos(a) * 0.085, math.sin(a) * 0.085) for a in [math.radians(x) for x in (30, 100, 215, 290)]]
    parts += bosses(c, -1.0, spots, lod, 0.112)
    # Countershaft sprocket cover, ahead of the swingarm pivot.
    s = REF.pivot + Vector((0.0, 0.0, -0.085))
    outline = [(-0.078, 0.018), (-0.045, 0.056), (0.028, 0.054), (0.058, 0.010), (0.030, -0.046), (-0.050, -0.044)]
    parts.append(shaped_side("sprocket", "dark_metal", (0.0, s.y, s.z), -1.0,
                             [(0.090, outline), (0.116, outline), (0.122, [(z * 0.88, y * 0.86) for z, y in outline])], lod, 0.004))
    if lod == 0:
        for z, y in [(-0.052, 0.022), (0.030, -0.022)]:
            parts += kit.hex_bolt((-0.1225, s.y + y, s.z + z), (-1, 0, 0), 0.0055, 0, "alloy", True)
        parts.append(kit.lathe("gear_shaft", "alloy", rel(-0.092, -0.070, 0.055), (-1, 0, 0), [(0.0, 0.010), (0.040, 0.010), (0.042, 0.007)], 0, 20, 0.001))
        parts.append(kit.lathe("gear_clamp", "dark_metal", rel(-0.118, -0.070, 0.055), (-1, 0, 0), [(0.0, 0.016), (0.012, 0.016)], 0, 20, 0.001))
    return parts


def barrel_ring(half_w, half_d, along, lod, power=4.0, fwd=0.0):
    n = [28, 14, 7][lod]
    out = []
    for i in range(n):
        a = math.tau * (i + 0.5) / n
        cx = math.copysign(abs(math.cos(a)) ** (2.0 / power), math.cos(a))
        cz = math.copysign(abs(math.sin(a)) ** (2.0 / power), math.sin(a))
        out.append(cyl(cx * half_w, along, fwd + cz * half_d))
    return out


def stack(name, mat, sections, lod, bevel=0.003):
    """sections = [(along, half width, half depth)]."""
    rings = [barrel_ring(w, d, a, lod) for a, w, d in sections]
    return kit.loft(name, mat, rings, lod, True, bevel if lod == 0 else 0.0)


def top_end(lod):
    parts = [stack("base_flange", "cast", [(-0.010, 0.074, 0.084), (0.012, 0.074, 0.084)], lod, 0.002),
             stack("barrel", "cast", [(0.008, 0.063, 0.070), (0.040, 0.060, 0.066), (0.100, 0.062, 0.068), (0.122, 0.070, 0.078)], lod),
             stack("head_joint", "alloy", [(0.121, 0.074, 0.083), (0.128, 0.074, 0.083)], lod, 0.001),
             stack("head", "cast", [(0.127, 0.072, 0.080), (0.150, 0.078, 0.090), (0.196, 0.076, 0.088), (0.208, 0.068, 0.082)], lod, 0.004),
             stack("cam_gasket", "hose", [(0.207, 0.066, 0.080), (0.214, 0.066, 0.080)], lod, 0.001),
             stack("cam_cover", "magnesium", [(0.213, 0.064, 0.078), (0.232, 0.062, 0.076), (0.250, 0.050, 0.064), (0.258, 0.030, 0.044)], lod, 0.004)]
    if lod == 0:
        for x in (-0.066, 0.066):
            for d in (-0.074, 0.074):
                parts.append(kit.lathe("stud_boss", "cast", cyl(x, 0.008, d), UP, [(0.0, 0.0105), (0.016, 0.0095)], 0, 16, 0.001))
                parts += kit.hex_bolt(cyl(x, 0.025, d), UP, 0.0065, 0, "alloy", True)
                parts.append(kit.lathe("head_boss", "cast", cyl(x, 0.186, d * 1.03), UP, [(0.0, 0.012), (0.022, 0.011)], 0, 16, 0.001))
                parts += kit.hex_bolt(cyl(x, 0.209, d * 1.03), UP, 0.0062, 0, "alloy", True)
        for x, d in [(-0.040, 0.050), (0.040, 0.050), (-0.040, -0.050), (0.040, -0.050)]:
            parts.append(kit.lathe("cc_boss", "magnesium", cyl(x, 0.236, d), UP, [(0.0, 0.0105), (0.016, 0.0095), (0.018, 0.007)], 0, 16, 0.001))
            parts += kit.hex_bolt(cyl(x, 0.2545, d), UP, 0.0048, 0, "alloy", True)
        # Cast ribs on the barrel and head flanks.
        for s in (1.0, -1.0):
            for along in (0.038, 0.060, 0.082):
                parts.append(kit.box("fin", "cast", cyl(s * 0.062, along, 0.0), (0.012, 0.0055, 0.112), (-TILT, 0, 0), 0, 0.0018, 1))
            for along in (0.150, 0.170):
                parts.append(kit.box("fin", "cast", cyl(s * 0.077, along, 0.0), (0.009, 0.0055, 0.098), (-TILT, 0, 0), 0, 0.0016, 1))
        # Cam chain tensioner at the back of the barrel.
        parts.append(kit.lathe("tensioner", "cast", cyl(0.030, 0.080, -0.064), -FWD, [(0.0, 0.020), (0.018, 0.019), (0.022, 0.011), (0.034, 0.010), (0.036, 0.0)], 0, 20, 0.0012))
        parts += kit.hex_bolt(cyl(0.030, 0.080, -0.101), -FWD, 0.0075, 0, "alloy", True)
    # Spark plug cap and lead, on the left of the head.
    if lod < 2:
        plug = cyl(-0.078, 0.166, 0.020)
        parts.append(kit.lathe("plug_cap", "hose", plug, (-1, 0.4, 0), [(-0.006, 0.014), (0.022, 0.015), (0.034, 0.010)], lod, 20, 0.0015))
        parts.append(kit.tube("lead", "hose", [cyl(-0.108, 0.178, 0.020), cyl(-0.124, 0.215, 0.000), cyl(-0.100, 0.265, -0.050),
                                               cyl(-0.050, 0.275, -0.085)], 0.0052, lod, 8, 8))
    # Exhaust port: flange collar and two studs where the header leaves the head.
    port = Vector((E.x + 0.04, E.y + 0.23, E.z - 0.15))
    out = Vector((0.05, -0.02, -0.06)).normalized()
    parts.append(kit.tube("port_neck", "cast", [Vector(cyl(0.030, 0.165, 0.060)), port - out * 0.006], 0.030, lod, 20, 1, False))
    parts.append(kit.lathe("flange", "steel", port, out, [(-0.008, 0.033), (0.004, 0.033), (0.006, 0.026), (0.016, 0.024)], lod, 32, 0.0012))
    if lod == 0:
        u, v, _w = kit.frame_of(out)
        side = out.cross(Vector((0, 1, 0))).normalized()
        for s in (1.0, -1.0):
            at = port + side * (s * 0.040)
            parts.append(kit.lathe("ear", "steel", at, out, [(-0.006, 0.0095), (0.001, 0.0095)], 0, 16, 0.001))
            parts += kit.hex_bolt(at + out * 0.002, out, 0.0062, 0, "dark_metal", True)
    return parts


def intake(lod):
    """Throttle body, rubber boot and airbox behind the head."""
    parts = []
    a = Vector(cyl(0.0, 0.165, -0.082))
    b = a + Vector((0.0, 0.012, 0.062))
    c = b + Vector((0.0, 0.010, 0.058))
    d = (b - a).normalized()
    parts.append(kit.lathe("manifold", "hose", a, d, [(0.0, 0.036), (0.022, 0.033), (0.024, 0.036)], lod, 32, 0.001))
    parts.append(kit.lathe("throttle", "alloy", a + d * 0.022, d, [(0.0, 0.031), (0.004, 0.034), (0.036, 0.034), (0.042, 0.030)], lod, 32, 0.0012))
    e = (c - b).normalized()
    ribs = []
    for i in range(6):
        t = i * 0.011
        ribs += [(t, 0.035), (t + 0.004, 0.041), (t + 0.007, 0.041), (t + 0.010, 0.035)]
    parts.append(kit.lathe("boot", "hose", b, e, ribs if lod == 0 else [(0.0, 0.037), (0.064, 0.040)], lod, 32))
    if lod < 2:
        parts.append(kit.lathe("clamp", "alloy", b + e * 0.002, e, [(0.0, 0.0425), (0.008, 0.0425)], lod, 32, 0.0008))
        parts.append(kit.lathe("injector", "dark_metal", a + d * 0.04 + Vector((0, 0.028, 0)), (0, 1, 0.35), [(0.0, 0.012), (0.026, 0.011), (0.03, 0.007), (0.042, 0.007)], lod, 16, 0.001))
        parts.append(kit.tube("fuel", "hose", [a + d * 0.04 + Vector((0, 0.068, 0.014)), a + Vector((0.03, 0.10, 0.05)), a + Vector((0.035, 0.12, 0.12))], 0.0055, lod, 8, 6))
        parts.append(kit.lathe("tps", "trim", a + d * 0.045 + Vector((0.032, 0, 0)), (1, 0, 0), [(0.0, 0.017), (0.016, 0.016), (0.019, 0.01)], lod, 20, 0.0015))
    box = []
    for z, half_w, low, high in [(E.z + 0.160, 0.052, 0.170, 0.250), (E.z + 0.190, 0.080, 0.130, 0.300), (E.z + 0.255, 0.084, 0.135, 0.355), (E.z + 0.300, 0.066, 0.200, 0.350)]:
        box.append([(x * half_w, E.y + (low if y < 0 else high), z) for x, y in [(-1, -1), (1, -1), (1, 1), (-1, 1)]])
    parts.append(kit.loft("airbox", "matte", box, lod, True, 0.018 if lod == 0 else 0.0))
    return parts


def plumbing(lod):
    """Coolant hoses with clamps, starter motor, breather and clutch cable."""
    parts = []
    hoses = [
        # Water pump up to the cylinder.
        [rel(0.142, -0.048, -0.130), rel(0.150, -0.010, -0.185), rel(0.118, 0.060, -0.205), rel(0.066, 0.130, -0.165), rel(0.040, 0.150, -0.130)],
        # Head outlet forward to the radiator.
        [cyl(0.040, 0.200, 0.078), cyl(0.060, 0.245, 0.120), (0.082, E.y + 0.305, E.z - 0.215), (0.090, E.y + 0.330, E.z - 0.230)],
    ]
    for i, path in enumerate(hoses):
        parts.append(kit.tube("coolant", "hose", path, 0.0155, lod, 14, 8))
        if lod == 0:
            for a, b in [(path[0], path[1]), (path[-1], path[-2])]:
                d = (Vector(b) - Vector(a)).normalized()
                parts.append(kit.lathe("clip", "alloy", Vector(a) + d * 0.012, d, [(0.0, 0.0172), (0.008, 0.0172)], 0, 24, 0.0006))
                parts += kit.hex_bolt(Vector(a) + d * 0.016 + Vector((0.0178, 0, 0)), (1, 0, 0), 0.0036, 0, "alloy", False)
    # Starter motor lying across the top of the cases behind the barrel.
    motor = rel(-0.070, 0.112, 0.060)
    parts.append(kit.lathe("starter", "dark_metal", motor, (1, 0, 0), [(0.0, 0.028), (0.006, 0.036), (0.105, 0.036), (0.112, 0.030)], lod, 32, 0.002))
    parts.append(kit.lathe("starter_end", "alloy", (motor[0] + 0.108, motor[1], motor[2]), (1, 0, 0), [(0.0, 0.030), (0.024, 0.029), (0.03, 0.018), (0.032, 0.0)], lod, 32, 0.0015))
    parts.append(kit.loft("starter_seat", "cast", [[(x, E.y + y, E.z + z) for y, z in [(0.070, 0.030), (0.100, 0.035), (0.100, 0.090), (0.070, 0.100)]] for x in (-0.060, 0.064)], lod, True, 0.004 if lod == 0 else 0.0))
    if lod == 0:
        for x in (-0.055, 0.030):
            parts.append(kit.lathe("band", "alloy", (x, motor[1], motor[2]), (1, 0, 0), [(0.0, 0.0372), (0.006, 0.0372)], 0, 32, 0.0006))
        parts.append(kit.tube("power_lead", "hose", [rel(-0.072, 0.118, 0.062), rel(-0.092, 0.160, 0.080), rel(-0.085, 0.190, 0.150), rel(-0.070, 0.180, 0.220)], 0.006, 0, 8, 8))
        parts.append(kit.tube("breather", "hose", [cyl(0.030, 0.240, -0.070), cyl(0.070, 0.230, -0.110), rel(0.085, 0.180, 0.075), rel(0.080, 0.030, 0.150)], 0.0065, 0, 8, 8))
        # Clutch arm and cable on the right of the cases.
        parts.append(kit.tube("clutch_cable", "hose", [rel(0.104, 0.085, -0.075), rel(0.135, 0.175, -0.120), rel(0.100, 0.330, -0.190), rel(0.040, 0.440, -0.260)], 0.004, 0, 7, 8))
        parts.append(kit.box("clutch_arm", "alloy", rel(0.106, 0.080, -0.072), (0.012, 0.012, 0.050), (0.45, 0, 0), 0, 0.003, 1))
    return parts


def engine_single(lod):
    parts = crankcase(lod) + clutch_side(lod) + ignition_side(lod) + top_end(lod) + intake(lod)
    # Too thin to see from where the lowest level is used.
    parts += plumbing(lod) if lod < 2 else []
    return parts, []


def vec(v):
    return (v.x, v.y, v.z)


def mounts():
    port = Vector((E.x + 0.04, E.y + 0.23, E.z - 0.15))
    out = Vector((0.05, -0.02, -0.06)).normalized()
    found = {"engine": vec(E), "cylinder": vec(BASE), "seat": (0, REF.seat_height, E.z), "top": (0, E.y + 0.335, E.z),
             "port": vec(port + out * 0.012), "port_out": vec(port + out * 0.072)}
    for name, (z, y, half) in [("lug_front", (-0.160, 0.070, 0.098)), ("lug_low", (-0.150, -0.102, 0.098)),
                               ("lug_rear", (0.180, 0.045, 0.098)), ("lug_head", (-0.040, 0.292, 0.064))]:
        found[name] = (half, E.y + y, E.z + z)
    return found


PARTS = {"engine_single": {"builder": engine_kit.masses_only(engine_single), "size": 2048, "final": 1024, "ao_distance": 0.07, "mounts": mounts()}}
