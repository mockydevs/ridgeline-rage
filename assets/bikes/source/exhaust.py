"""Silencers. Each lies along +Z from its inlet at the origin; the loader aims and scales it between
two points, so both are authored for LENGTH and RADIUS below."""
import math

from mathutils import Vector

import engine_kit
import kit

LENGTH, RADIUS = 0.42, 0.05
AXIS = Vector((0, 0, 1))


def oval(z, rx, ry, lod):
    n = [36, 12, 6][lod]
    return [(math.cos(math.tau * i / n) * rx, math.sin(math.tau * i / n) * ry, z) for i in range(n)]


def body(name, mat, sections, lod, tall=1.0, bevel=0.0012):
    """sections = [(z, radius)]."""
    return kit.loft(name, mat, [oval(z, r, r * tall, lod) for z, r in sections], lod, True, bevel if lod == 0 else 0.0)


def rivets(z, radius, tall, count, lod, mat="alloy"):
    parts = []
    if lod > 0:
        return parts
    for i in range(count):
        a = math.tau * (i + 0.5) / count
        out = Vector((math.cos(a), math.sin(a) / tall, 0)).normalized()
        at = Vector((math.cos(a) * radius, math.sin(a) * radius * tall, z))
        parts.append(kit.lathe("rivet", mat, at - out * 0.001, out, [(0.0, 0.0050), (0.0022, 0.0046), (0.0036, 0.0026), (0.004, 0.0)], 0, 10))
    return parts


def clamp(z, radius, tall, lod):
    """A strap round the can with a welded tab and its bolt, facing the frame (-X) and up."""
    parts = [body("strap", "black_paint", [(z - 0.014, radius + 0.0022), (z + 0.014, radius + 0.0022)], lod, tall)]
    if lod < 2:
        at = Vector((-radius * 0.55, radius * tall * 0.83, z))
        parts.append(kit.box("tab", "black_paint", at + Vector((-0.010, 0.012, 0)), (0.008, 0.040, 0.030), (0, 0, 0.6), lod, 0.002, 1))
    if lod == 0:
        parts += kit.hex_bolt((-radius * 0.55 - 0.019, radius * tall * 0.83 + 0.019, z), (-0.8, 0.6, 0), 0.0065, 0, "alloy", True)
        # The strap's pinch screw underneath.
        parts.append(kit.box("pinch", "black_paint", (0, -radius * tall - 0.008, z), (0.022, 0.012, 0.020), (0, 0, 0), 0, 0.002, 1))
        parts += kit.hex_bolt((0.0115, -radius * tall - 0.008, z), (1, 0, 0), 0.0048, 0, "alloy", True)
    return parts


def enduro(lod):
    """Short oval can: cone, sleeve, strap, riveted end cap and stub tip."""
    r, tall = RADIUS, 1.16
    parts = [body("inlet", "steel", [(-0.012, 0.0235), (0.024, 0.0235)], lod),
             kit.loft("cone", "alloy", [oval(0.016, 0.026, 0.026, lod), oval(0.040, 0.033, 0.035, lod), oval(0.078, r * 0.97, r * 0.97 * tall, lod)], lod, True, 0.001 if lod == 0 else 0.0),
             body("sleeve", "alloy", [(0.076, r), (0.312, r)], lod, tall),
             body("cap", "black_paint", [(0.310, r + 0.0025), (0.352, r + 0.0025), (0.384, r * 0.80), (0.394, r * 0.52)], lod, tall, 0.0022),
             kit.lathe("tip", "steel", (0, 0.006, 0.388), (0, 0, 1), [(0.0, 0.020), (0.030, 0.019), (0.032, 0.017), (0.030, 0.0145), (0.004, 0.0135)], lod, 24, 0.0006),
             kit.lathe("bore", "trim", (0, 0.006, 0.390), (0, 0, 1), [(0.0, 0.0142), (0.006, 0.0142)], lod, 20)]
    if lod < 2:
        parts.append(body("bead", "alloy", [(0.078, r + 0.0018), (0.090, r + 0.0018)], lod, tall))
        parts.append(body("bead", "alloy", [(0.300, r + 0.0018), (0.312, r + 0.0018)], lod, tall))
    parts += clamp(0.205, r, tall, lod)
    parts += rivets(0.102, r, tall, 9, lod, "steel")
    parts += rivets(0.330, r + 0.0025, tall, 8, lod, "alloy")
    if lod == 0:
        for k in range(3):
            a = math.tau * k / 3 + math.pi / 2
            parts += kit.hex_bolt((math.cos(a) * 0.028, math.sin(a) * 0.030 + 0.004, 0.3935), (0, 0, 1), 0.0045, 0, "alloy", True)
    return parts, []


def road(lod):
    """Long tapered chrome can of a street bike or scrambler."""
    r = RADIUS
    parts = [body("inlet", "steel", [(-0.012, 0.0235), (0.030, 0.0235)], lod),
             body("can", "steel", [(0.020, 0.025), (0.070, r * 0.80), (0.120, r * 0.88), (0.385, r)], lod, 1.0, 0.0015),
             body("seam", "steel", [(0.384, r + 0.0030), (0.396, r + 0.0030)], lod),
             body("cap", "black_paint", [(0.395, r * 0.96), (0.412, r * 0.82), (0.420, r * 0.50)], lod, 1.0, 0.002),
             kit.lathe("tip", "steel", (0, 0, 0.414), (0, 0, 1), [(0.0, 0.0185), (0.024, 0.018), (0.026, 0.016), (0.022, 0.0135), (0.004, 0.013)], lod, 24, 0.0006),
             kit.lathe("bore", "trim", (0, 0, 0.416), (0, 0, 1), [(0.0, 0.0132), (0.006, 0.0132)], lod, 20)]
    if lod < 2:
        parts.append(body("seam", "steel", [(0.114, r * 0.88 + 0.0022), (0.124, r * 0.882 + 0.0022)], lod))
    parts += clamp(0.255, r * 0.942, 1.0, lod)
    parts += rivets(0.370, r * 0.996, 1.0, 6, lod, "alloy")
    return parts, []


def _part(builder):
    return {"builder": engine_kit.masses_only(builder), "size": 1024, "final": 512, "ao_distance": 0.05,
            "mounts": {"from": (0, 0, 0), "end": (0, 0, LENGTH), "rim": (RADIUS, 0, 0)}}


PARTS = {"exhaust_enduro": _part(enduro), "exhaust_road": _part(road)}
