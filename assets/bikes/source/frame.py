"""The cast swingarm pivot plates the frame tubes and spars run into. Authored at the reference
pivot; the loader only moves them. The material is swapped for frame paint on tube frames."""
import math

from mathutils import Vector

import engine_kit
import kit
from kit import REF

P = REF.pivot
# (z, y) from the pivot.
OUTLINE = [(-0.052, 0.170), (-0.012, 0.182), (0.020, 0.160), (0.040, 0.090), (0.048, 0.015), (0.038, -0.040),
           (0.004, -0.085), (-0.045, -0.118), (-0.082, -0.108), (-0.064, -0.070), (-0.040, -0.026), (-0.044, 0.060)]
INNER, OUTER = 0.120, 0.136


def at(x, z, y):
    return Vector((P.x + x, P.y + y, P.z + z))


def inset(points, amount):
    mid = Vector((-0.012, 0.030))
    return [tuple(Vector(p) + (mid - Vector(p)).normalized() * amount) for p in points]


def plate(name, x0, x1, outline, lod, bevel):
    rings = [[tuple(at(x, z, y)) for z, y in outline] for x in (x0, x1)]
    return kit.loft(name, "frame_cast", rings, lod, True, bevel if lod == 0 else 0.0)


def pivot(lod):
    parts = []
    for s in (1.0, -1.0):
        parts.append(plate("plate", s * INNER, s * (OUTER - 0.004), OUTLINE, lod, 0.004))
        if lod < 2:
            # Raised rim and two webs: the look of a forging with pockets.
            path = [at(s * (OUTER - 0.003), z, y) for z, y in inset(OUTLINE, 0.006)]
            parts.append(kit.tube("rim", "frame_cast", path + [path[0]], 0.0052, lod, 8, 3, False))
            for a, b in [((-0.030, 0.155), (0.004, 0.030)), ((0.022, 0.130), (-0.030, 0.050)), ((0.000, -0.020), (-0.060, -0.098))]:
                parts.append(kit.tube("web", "frame_cast", [at(s * (OUTER - 0.003), *a), at(s * (OUTER - 0.003), *b)], 0.0048, lod, 8, 1, False))
        parts.append(kit.lathe("boss", "frame_cast", at(s * (INNER - 0.004), 0, 0), (s, 0, 0), [(0.0, 0.034), (0.022, 0.033), (0.027, 0.027)], lod, 30, 0.002))
        if lod < 2:
            parts.append(kit.lathe("nut", "alloy", at(s * (OUTER + 0.007), 0, 0), (s, 0, 0), [(0.0, 0.019), (0.004, 0.019), (0.005, 0.0155), (0.015, 0.0155), (0.017, 0.010), (0.022, 0.009), (0.023, 0.0)], lod, 6 if lod else 18, 0.001))
        if lod == 0:
            for z, y in [(-0.016, 0.158), (-0.058, -0.092), (0.016, -0.045)]:
                parts.append(kit.lathe("seat", "frame_cast", at(s * (OUTER - 0.005), z, y), (s, 0, 0), [(0.0, 0.0125), (0.006, 0.0115)], 0, 18, 0.001))
                parts += kit.hex_bolt(at(s * (OUTER + 0.0015), z, y), (s, 0, 0), 0.0068, 0, "alloy", True)
    # Cross tube tying the plates together below the swingarm.
    parts.append(kit.lathe("tie", "frame_cast", at(-INNER, -0.052, -0.094), (1, 0, 0), [(0.0, 0.015), (INNER * 2, 0.015)], lod, 18, 0.001))
    return parts, []


PARTS = {"frame_pivot": {"builder": engine_kit.masses_only(pivot), "size": 1024, "final": 512, "ao_distance": 0.05,
                         "mounts": {"pivot": tuple(P)}}}
