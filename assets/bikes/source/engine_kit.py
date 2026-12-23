"""Castings and hardware shared by the engine parts. Positions are relative to the crank case centre."""
import math
import time

import bpy

from mathutils import Vector

import kit
from kit import REF

E = REF.engine


def rel(x, y, z):
    return Vector((E.x + x, E.y + y, E.z + z))


def vec(v):
    return (v[0], v[1], v[2])


def bev(lod, width):
    return width if lod == 0 else 0.0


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


def grown(points, amount):
    mid = Vector((0.0, 0.0))
    for p in points:
        mid += Vector(p)
    mid /= len(points)
    out = []
    for p in points:
        d = (Vector(p) - mid).normalized()
        out.append(Vector((p[0] + d.x * amount, p[1] + d.y * amount)))
    return out


def extrude_side(name, mat, sections, lod, bevel=0.003):
    """sections = [(x, [(z, y)...])] relative to the engine: a casting lofted across the bike."""
    rings = [[tuple(rel(x, p[1], p[0])) for p in outline] for x, outline in sections]
    return kit.loft(name, mat, rings, lod, True, bev(lod, bevel))


def case(points, half, lod, mat="cast", split=True, ears=True, ribs=()):
    """A crank case and gearbox from its side outline [(z, y)], split down the middle."""
    steps = [4, 2, 1][lod]
    pts = smooth_outline(points, steps)
    parts = [extrude_side("case", mat, [(-half - 0.006, grown(pts, -0.014)), (-half, grown(pts, -0.003)), (-half + 0.012, pts),
                                        (half - 0.012, pts), (half, grown(pts, -0.003)), (half + 0.006, grown(pts, -0.014))], lod, 0.0025)]
    if lod < 2:
        for x0, x1 in [(-0.0062, -0.0006), (0.0006, 0.0062)]:
            parts.append(extrude_side("flange", mat, [(x0, grown(pts, 0.0065)), (x1, grown(pts, 0.0065))], lod, 0.0012))
    if lod == 0 and ears:
        rim = grown(pts, 0.001)
        for i in range(2, len(rim), 5):
            z, y = rim[i]
            parts.append(kit.lathe("ear", mat, rel(-0.010, y, z), (1, 0, 0), [(0.0, 0.0072), (0.020, 0.0072)], 0, 14, 0.001))
            for s in (1.0, -1.0):
                parts += kit.hex_bolt(rel(s * 0.0105, y, z), (s, 0, 0), 0.0042, 0, "alloy", True)
    if lod == 0:
        for z0, y0, z1, y1 in ribs:
            for s in (1.0, -1.0):
                parts.append(kit.tube("rib", mat, [rel(s * (half + 0.0055), y0, z0), rel(s * (half + 0.0055), y1, z1)], 0.0036, 0, 8, 1, False))
    return parts


def ring_of(radius, lod, stretch=(1.0, 1.0), lobe=None, power=2.0):
    n = [32, 14, 8][lod]
    out = []
    for i in range(n):
        a = math.tau * i / n
        r = radius
        if lobe:
            angle, amount, sharp = lobe
            r += radius * amount * max(0.0, math.cos(a - angle)) ** sharp
        c, s = math.cos(a), math.sin(a)
        if power != 2.0:
            c = math.copysign(abs(c) ** (2.0 / power), c)
            s = math.copysign(abs(s) ** (2.0 / power), s)
        out.append((c * r * stretch[0], s * r * stretch[1]))
    return out


def cover(name, mat, z, y, side, layers, lod, bevel=0.003, **shape):
    """A side cover at (z, y): layers = [(distance out, radius)], same outline scaled."""
    sections = []
    for out, radius in layers:
        sections.append((side * out, [(z + a, y + b) for a, b in ring_of(radius, lod, **shape)]))
    return extrude_side(name, mat, sections, lod, bevel)


def screws(z, y, side, out, radius, angles, lod, mat="cast", size=0.0095, stretch=(1.0, 1.0)):
    """Screw bosses on a circle, each with a bolt head seated on it."""
    parts = []
    if lod > 0:
        return parts
    for deg in angles:
        a = math.radians(deg)
        at = rel(side * out, y + math.sin(a) * radius * stretch[1], z + math.cos(a) * radius * stretch[0])
        parts.append(kit.lathe("boss", mat, at - Vector((side * 0.016, 0, 0)), (side, 0, 0),
                               [(0.0, size * 1.25), (0.015, size * 1.1), (0.017, size * 0.8)], 0, 16))
        parts += kit.hex_bolt(at + Vector((side * 0.0012, 0, 0)), (side, 0, 0), size * 0.6, 0, "alloy", True)
    return parts


class Cylinder:
    """The frame of a barrel: base at (z, y) from the engine centre, tilt positive leaning forward."""

    def __init__(s, z, y, tilt_deg):
        s.tilt = math.radians(tilt_deg)
        s.base = rel(0, y, z)
        s.up = Vector((0, math.cos(s.tilt), -math.sin(s.tilt)))
        s.fwd = Vector((0, -math.sin(s.tilt), -math.cos(s.tilt)))

    def p(s, x, along, fwd=0.0):
        return s.base + s.up * along + s.fwd * fwd + Vector((x, 0, 0))

    def ring(s, half_w, half_d, along, lod, power=4.0, fwd=0.0, x=0.0):
        n = [28, 12, 6][lod]
        out = []
        for i in range(n):
            a = math.tau * (i + 0.5) / n
            cx = math.copysign(abs(math.cos(a)) ** (2.0 / power), math.cos(a))
            cz = math.copysign(abs(math.sin(a)) ** (2.0 / power), math.sin(a))
            out.append(tuple(s.p(x + cx * half_w, along, fwd + cz * half_d)))
        return out

    def stack(s, name, mat, sections, lod, bevel=0.003, power=4.0, x=0.0):
        """sections = [(along, half width, half depth[, fwd])]."""
        rings = [s.ring(c[1], c[2], c[0], lod, power, c[3] if len(c) > 3 else 0.0, x) for c in sections]
        return kit.loft(name, mat, rings, lod, True, bev(lod, bevel))

    def fins(s, mat, lo, hi, count, width, depth, lod, thick=0.0032, power=3.0, fwd=0.0, x=0.0):
        """Cooling fins: thin cast plates; width(t) and depth(t) give half sizes up the barrel."""
        parts = []
        if lod == 2:
            return parts
        n = count if lod == 0 else max(2, count // 3)
        pitch = (hi - lo) / n
        h = thick if lod == 0 else pitch * 0.45
        for i in range(n):
            t = (i + 0.5) / n
            a = lo + pitch * (i + 0.5)
            w, d = width(t), depth(t)
            parts.append(s.stack("fin", mat, [(a - h * 0.5, w, d, fwd), (a + h * 0.5, w, d, fwd)], lod, 0.0011, power, x))
        return parts

    def bolt(s, x, along, fwd, lod, size=0.0062, mat="cast", stem=0.020):
        if lod > 0:
            return []
        parts = [kit.lathe("stud_boss", mat, s.p(x, along - stem, fwd), s.up, [(0.0, size * 1.9), (stem, size * 1.65)], 0, 14, 0.001)]
        parts += kit.hex_bolt(s.p(x, along + 0.001, fwd), s.up, size, 0, "alloy", True)
        return parts


def sprocket_cover(half, lod, mat="dark_metal", width=0.122):
    """Left side, ahead of the swingarm pivot, with the gearbox boss that carries it."""
    s = REF.pivot - E + Vector((0.0, 0.0, -0.085))
    parts = [kit.lathe("output_boss", "cast", rel(-half + 0.012, s.y, s.z), (-1, 0, 0),
                       [(0.0, 0.052), (0.092 - half + 0.012, 0.046)], lod, 24, 0.002)]
    outline = [(-0.078, 0.018), (-0.045, 0.056), (0.028, 0.054), (0.058, 0.010), (0.030, -0.046), (-0.050, -0.044)]
    at = [(s.z + z, s.y + y) for z, y in outline]
    parts.append(extrude_side("sprocket", mat, [(-0.090, at), (-width + 0.006, at), (-width, grown(at, -0.008))], lod, 0.004))
    if lod == 0:
        for z, y in [(-0.052, 0.022), (0.030, -0.022)]:
            parts += kit.hex_bolt(rel(-width - 0.0005, s.y + y, s.z + z), (-1, 0, 0), 0.0055, 0, "alloy", True)
    return parts


def gear_lever_shaft(z, y, half, lod):
    if lod > 0:
        return []
    return [kit.lathe("gear_shaft", "alloy", rel(-half, y, z), (-1, 0, 0), [(0.0, 0.010), (0.038, 0.010), (0.040, 0.007)], 0, 20, 0.001),
            kit.lathe("gear_clamp", "dark_metal", rel(-half - 0.025, y, z), (-1, 0, 0), [(0.0, 0.016), (0.012, 0.016)], 0, 20, 0.001)]


def lugs(spots, lod, mat="cast", radius=0.015):
    """Engine mounting bosses through the cases; spots = [(z, y, half width)]."""
    parts = []
    if lod == 2:
        return parts
    for z, y, half in spots:
        parts.append(kit.lathe("lug", mat, rel(-half, y, z), (1, 0, 0),
                               [(0.0, radius * 0.75), (0.004, radius), (half * 2 - 0.004, radius), (half * 2, radius * 0.75)], lod, 20, 0.0015))
        if lod == 0:
            for s in (1.0, -1.0):
                parts += kit.hex_bolt(rel(s * (half + 0.001), y, z), (s, 0, 0), 0.0075, 0, "alloy", True)
    return parts


def exhaust_port(at, out, lod, radius=0.021, neck=None):
    """A studded flange collar where a header leaves the engine; neck is the casting's side of it."""
    at, out = Vector(at), Vector(out).normalized()
    parts = []
    if neck is not None:
        parts.append(kit.tube("port_neck", "cast", [Vector(neck), at - out * 0.004], radius + 0.009, lod, 18, 1, False))
    parts.append(kit.lathe("flange", "steel", at, out, [(-0.008, radius + 0.012), (0.004, radius + 0.012), (0.006, radius + 0.005), (0.016, radius + 0.003)], lod, 30, 0.0012))
    if lod == 0:
        side = out.cross(Vector((0, 1, 0))).normalized()
        for s in (1.0, -1.0):
            ear = at + side * (s * (radius + 0.018))
            parts.append(kit.lathe("ear", "steel", ear, out, [(-0.006, 0.0095), (0.001, 0.0095)], 0, 16, 0.001))
            parts += kit.hex_bolt(ear + out * 0.002, out, 0.0058, 0, "dark_metal", True)
    return parts


def port_mounts(at, out, name="port"):
    at, out = Vector(at), Vector(out).normalized()
    return {name: vec(at + out * 0.012), name + "_out": vec(at + out * 0.072)}


def plug(at, direction, lead, lod):
    """Spark plug: hex, white insulator and the cap with its lead running along the given points."""
    parts = []
    if lod == 2:
        return parts
    at, d = Vector(at), Vector(direction).normalized()
    if lod == 0:
        parts.append(kit.lathe("plug_hex", "alloy", at, d, [(-0.008, 0.012), (0.006, 0.012)], 0, 6, 0.0008))
        parts.append(kit.lathe("insulator", "ceramic", at + d * 0.006, d, [(0.0, 0.0072), (0.004, 0.0085), (0.007, 0.0072), (0.012, 0.0085), (0.018, 0.0065)], 0, 14))
    parts.append(kit.lathe("plug_cap", "hose", at + d * 0.020, d, [(0.0, 0.0125), (0.022, 0.0135), (0.032, 0.008)], lod, 18, 0.0015))
    parts.append(kit.tube("lead", "hose", [at + d * 0.045] + [Vector(p) for p in lead], 0.0048, lod, 8, 8))
    return parts


def kickstart(z, y, out, tip_up, tip_back, lod, root=0.085):
    """Shaft boss on the right and the folded lever rising from it."""
    parts = [kit.lathe("shaft_boss", "cast", rel(root - 0.02, y, z), (1, 0, 0), [(0.0, 0.028), (0.030, 0.026), (0.038, 0.017)], lod, 26, 0.0018)]
    if lod < 2:
        parts.append(kit.lathe("shaft", "alloy", rel(root, y, z), (1, 0, 0), [(0.0, 0.011), (out - root + 0.008, 0.011), (out - root + 0.011, 0.008)], lod, 20, 0.001))
        path = [rel(out, y, z), rel(out + 0.006, y + tip_up * 0.5, z + tip_back * 0.3),
                rel(out + 0.008, y + tip_up * 0.9, z + tip_back * 0.7), rel(out + 0.006, y + tip_up, z + tip_back)]
        parts.append(kit.tube("kick_arm", "steel", path, [0.0105, 0.0085, 0.008], lod, 10, 6))
        parts.append(kit.tube("kick_peg", "hose", [rel(out + 0.006, y + tip_up, z + tip_back), rel(out + 0.038, y + tip_up + 0.002, z + tip_back + 0.004)], 0.0092, lod, 10, 1, False))
        if lod == 0:
            parts += kit.hex_bolt(rel(out + 0.012, y, z), (1, 0, 0), 0.007, 0, "alloy", True)
    return parts


def carburettor(mouth, lod, bore=0.024, filter_to=None):
    """A carburettor behind the intake port at mouth, its rubber joint and the duct to the air box."""
    m = Vector(mouth)
    back = Vector((0, 0.05, 1)).normalized()
    parts = [kit.lathe("intake_joint", "hose", m - back * 0.008, back, [(0.0, bore + 0.009), (0.008, bore + 0.010), (0.022, bore + 0.004)], lod, 26, 0.001)]
    c = m + back * 0.050
    parts.append(kit.lathe("carb_body", "alloy", m + back * 0.018, back, [(0.0, bore + 0.004), (0.004, bore + 0.008), (0.056, bore + 0.008), (0.062, bore + 0.002)], lod, 26, 0.0015))
    parts.append(kit.lathe("slide_tower", "alloy", c, (0, 1, -0.05), [(0.0, 0.024), (0.040, 0.021), (0.043, 0.024), (0.050, 0.022), (0.056, 0.010)], lod, 26, 0.0015))
    parts.append(kit.lathe("float_bowl", "alloy", c, (0, -1, 0.05), [(0.0, 0.027), (0.030, 0.030), (0.034, 0.033), (0.058, 0.030), (0.064, 0.018)], lod, 26, 0.0015))
    if lod == 0:
        parts.append(kit.lathe("drain", "brass", c + Vector((0.02, -0.058, 0)), (1, -0.3, 0), [(0.0, 0.0055), (0.018, 0.0055), (0.02, 0.003)], 0, 8))
        parts.append(kit.lathe("choke", "trim", c + Vector((0.026, 0.004, -0.012)), (1, 0.2, 0), [(0.0, 0.008), (0.018, 0.007), (0.02, 0.01), (0.028, 0.009)], 0, 12, 0.001))
        parts.append(kit.tube("fuel_line", "hose", [c + Vector((0.026, 0.012, 0.008)), c + Vector((0.052, 0.040, 0.010)), c + Vector((0.050, 0.095, 0.000)), c + Vector((0.030, 0.140, -0.020))], 0.0052, 0, 8, 8))
        parts.append(kit.tube("throttle_cable", "hose", [c + Vector((0, 0.052, 0)), c + Vector((0.01, 0.105, -0.010)), c + Vector((0.02, 0.150, -0.075)), c + Vector((0.01, 0.200, -0.140))], 0.0035, 0, 6, 8))
        for k in (0.026, 0.050):
            parts.append(kit.lathe("seam", "dark_metal", m + back * k, back, [(0.0, bore + 0.0092), (0.0022, bore + 0.0092)], 0, 26))
    end = m + back * 0.080
    to = Vector(filter_to) if filter_to else end + back * 0.05
    mid = end.lerp(to, 0.5)
    parts.append(kit.tube("duct", "hose", [end, mid, to], [bore + 0.006, bore + 0.010, bore + 0.016], lod, 20, 6))
    if lod < 2:
        parts.append(kit.lathe("clamp", "alloy", end, back, [(0.0, bore + 0.0085), (0.007, bore + 0.0085)], lod, 26, 0.0008))
    return parts


def airbox(name, mat, stations, lod, bevel=0.016):
    """stations = [(z, half width, y low, y high)] relative to the engine."""
    rings = []
    for z, half, low, high in stations:
        rings.append([tuple(rel(x * half, low if y < 0 else high, z)) for x, y in [(-1, -1), (1, -1), (1, 1), (-1, 1)]])
    return kit.loft(name, mat, rings, lod, True, bev(lod, bevel))


def hose(points, radius, lod, mat="hose", clips=True):
    parts = [kit.tube("hose", mat, points, radius, lod, 14, 8)]
    if lod == 0 and clips:
        for a, b in [(points[0], points[1]), (points[-1], points[-2])]:
            d = (Vector(b) - Vector(a)).normalized()
            parts.append(kit.lathe("clip", "alloy", Vector(a) + d * 0.012, d, [(0.0, radius + 0.0017), (0.008, radius + 0.0017)], 0, 24, 0.0006))
    return parts


def limit_bake(path, final):
    """Shrinks a saved bake to final pixels a side if it is larger. The parts built here ask for
    twice their final size, so they come out the same whether or not kit.bake halves on saving."""
    image = bpy.data.images.load(path)
    image.colorspace_settings.name = "Non-Color"
    if image.size[0] > final:
        image.scale(final, final)
        image.filepath_raw = path
        image.file_format = "PNG"
        # Another program may hold the file for a moment.
        for attempt in range(20):
            try:
                image.save()
                break
            except RuntimeError:
                if attempt == 19:
                    raise
                time.sleep(0.5)
    bpy.data.images.remove(image)


# What is left of an engine or silencer at the distant level: the masses that make its outline.
MASSES = {"case", "clutch_base", "mag_base", "ign_base", "alt_base", "primary_base", "barrel", "head", "head_core", "block",
          "pack", "motor", "sleeve", "can", "plate"}


GAME_SHARE = 0.64  # of the triangles kept in the full detail game mesh


def thin(obj, share):
    if len(obj.data.polygons) < 40:
        return
    mod = obj.modifiers.new("thin", "DECIMATE")
    mod.ratio = share
    mod.use_collapse_triangulate = True
    kit.apply_modifier(obj, mod)
    kit.sharpen(obj)


def masses_only(builder, share=GAME_SHARE):
    """Wraps a part builder so its lowest level keeps only MASSES, and its full level is thinned to
    keep whole bikes inside their triangle budget. The bake source is left alone."""
    def build(lod):
        parts, detail = builder(lod)
        if lod == 0 and share < 1 and not kit.HIGH:
            for o in parts:
                thin(o, share)
        if lod == 2:
            keep = [o for o in parts if o.name.split(".")[0] in MASSES]
            for o in parts:
                if o not in keep:
                    bpy.data.objects.remove(o, do_unlink=True)
            parts = keep
        return parts, detail
    return build
