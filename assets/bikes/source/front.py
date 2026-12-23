"""Front fender, headlight mask and hand guards."""
import math

from mathutils import Matrix, Vector

import kit
from kit import REF

# --- front fender ----------------------------------------------------------------------------

FENDER_Y = REF.clamp_bottom_y - 0.020
FENDER_AT = Vector((0.0, FENDER_Y, REF.fork_point(FENDER_Y).z))

#  along (from the mount), height, half width, edge drop
FENDER = [(-0.444, -0.067, 0.028, 0.006), (-0.432, -0.064, 0.058, 0.012), (-0.405, -0.054, 0.078, 0.021), (-0.368, -0.043, 0.085, 0.029), (-0.290, -0.017, 0.084, 0.035),
          (-0.175, 0.001, 0.098, 0.048), (-0.075, 0.005, 0.078, 0.040), (0.000, 0.006, 0.066, 0.032),
          (0.055, 0.002, 0.072, 0.034), (0.130, -0.018, 0.098, 0.048), (0.200, -0.046, 0.086, 0.040),
          (0.248, -0.078, 0.058, 0.024)]


def fender_section(w, drop, relief=1.0):
    k = relief * min(1.0, max(0.0, (w - 0.045) / 0.045))  # ribs fade out towards the ends
    """Ridge, scoop, shoulder and rolled edge, from the centre outwards as (x, dy)."""
    return [(0.0, 0.004 + 0.0065 * k), (w * 0.17, 0.003 + 0.0035 * k), (w * 0.30, -0.001), (w * 0.52, -drop * 0.34 - 0.004 * k),
            (w * 0.74, -drop * 0.34), (w * 0.95, -drop * 0.80), (w * 1.00, -drop - 0.004)]


def front_fender_high(lod):
    columns = []
    for dz, dy, w, drop in FENDER:
        # The nose itself is a smooth round arc; the ribs start behind it.
        relief = 0.0 if dz <= FENDER[1][0] else 0.3 if dz == FENDER[2][0] else 0.7 if dz == FENDER[3][0] else 1.0
        half = fender_section(w, drop, relief)
        if relief == 0.0:
            half = [(x, -drop * (x / w) ** 2 if x < w * 0.99 else h) for x, h in half]
        columns.append([(FENDER_AT.x + s * x, FENDER_Y + dy + h, FENDER_AT.z + dz) for s, x, h in
                        [(-1, x, h) for x, h in reversed(half[1:])] + [(1, x, h) for x, h in half]])
    ridge = [0.0, 0.0, 0.2, 0.6, 0.8, 0.7, 0.7, 0.75, 0.45, 0.0]
    shoulder = [0.0, 0.0, 0.15, 0.55, 0.85, 0.65, 0.6, 0.7, 0.4, 0.0]
    creases = {5: ridge, 7: ridge, 4: ridge, 8: ridge, 2: shoulder, 10: shoulder}
    shell = kit.panel("fender", "primary", columns, lod, creases, 0.45, outward=(0, 1, 0), tips={0: 0.014, -1: -0.028}, end_crease=0.0, keep=0.45)
    parts = [shell]
    if lod == 0:
        for sign in (1.0, -1.0):
            for dz in (-0.012, 0.034):
                x = sign * 0.040
                hit = kit.surface_hit(shell, (x, FENDER_Y + 0.2, FENDER_AT.z + dz), (0, -1, 0))
                if hit:
                    parts += [kit.lathe("collar", "matte", hit[0], hit[1], [(-0.001, 0.0105), (0.0012, 0.0100), (0.0016, 0.0075)], 0, 18)]
                    parts += kit.hex_bolt(hit[0] + hit[1] * 0.0012, hit[1], 0.0058, 0, "dark_metal", False)
        # Stiffening rib under the centre.
        under = [(0.0, FENDER_Y + dy - 0.002, FENDER_AT.z + dz) for dz, dy, _w, _d in FENDER[4:-1]]
        parts.append(kit.tube("spine", "trim", under, 0.006, 0, 8, 6))
    return parts, []


# --- headlight mask --------------------------------------------------------------------------

MASK_Y = REF.head_top_y - 0.008
MASK_AT = Vector((0.0, MASK_Y, REF.fork_point(MASK_Y).z)) + REF.ahead * 0.082


def at_mask(x, up, fwd):
    """A point in the mask's own frame, which leans back with the fork."""
    p = MASK_AT + REF.up_axis * up + REF.ahead * fwd + Vector((x, 0, 0))
    return (p.x, p.y, p.z)


#  height, half width, forward bulge at the centre, how far the sides sweep back
MASK = [(-0.136, 0.040, 0.004, 0.022), (-0.105, 0.070, 0.017, 0.034), (-0.058, 0.094, 0.027, 0.050),
        (-0.010, 0.108, 0.030, 0.062), (0.030, 0.104, 0.026, 0.058), (0.075, 0.108, 0.020, 0.052),
        (0.112, 0.100, 0.010, 0.042), (0.140, 0.072, -0.004, 0.028)]

LAMP = [(-0.050, -0.100), (-0.066, -0.070), (-0.074, -0.030), (-0.050, -0.012), (0.050, -0.012), (0.074, -0.030),
        (0.066, -0.070), (0.050, -0.100)]


def mask_front(up):
    return kit.interp([(m[0], m[2]) for m in MASK], up)


def lamp_prism(mat, outline, back, front, lod, scale=1.0):
    """The lamp outline extruded along the mask's forward axis."""
    cx = 0.0
    cy = -0.056
    pts = [(cx + (x - cx) * scale, cy + (y - cy) * scale) for x, y in outline]
    rings = [[at_mask(x, y, d) for x, y in pts] for d in (back, front)]
    return kit.loft("lamp_cut", mat, rings, lod, True, 0.0012 if lod == 0 else 0.0)


def headlight_mask(lod):
    columns = []
    for up, w, bulge, sweep in MASK:
        half = [(0.0, bulge), (w * 0.38, bulge - 0.002), (w * 0.66, bulge - 0.009), (w * 0.88, bulge - 0.022),
                (w * 1.0, bulge - sweep)]
        columns.append([at_mask(-x, up, f) for x, f in reversed(half[1:])] + [at_mask(x, up, f) for x, f in half])
    keel = [0.55, 0.65, 0.7, 0.5, 0.35, 0.6, 0.45]
    cuts = [lamp_prism("trim", LAMP, -0.08, 0.08, 1, 1.0)] if lod == 0 else []
    ahead = (REF.ahead.x, REF.ahead.y, REF.ahead.z)
    face = kit.panel("mask", "primary", columns, lod, {2: keel, 6: keel}, 0.6, outward=ahead, cuts=cuts)
    parts = [face]
    centre_f = mask_front(-0.056)
    if lod == 0:
        # Bezel ring, parabolic reflector, bulb and clear lens.
        for name, mat, s0, s1, d0, d1 in [("bezel", "trim", 1.10, 0.99, centre_f - 0.004, centre_f + 0.006)]:
            outer = [(x * s0, -0.056 + (y + 0.056) * s0) for x, y in LAMP]
            inner = [(x * s1 * 0.93, -0.056 + (y + 0.056) * s1 * 0.90) for x, y in LAMP]
            rings = [[at_mask(x, y, d) for x, y in pts] for pts, d in
                     [(outer, d0), (outer, d1), (inner, d1), (inner, d0), (outer, d0)]]
            parts.append(kit.loft(name, mat, rings, 0, False, 0.0015))
        bowl = []
        for s, d in [(1.0, centre_f - 0.002), (0.84, centre_f - 0.024), (0.60, centre_f - 0.038), (0.32, centre_f - 0.046),
                     (0.10, centre_f - 0.048)]:
            bowl.append([at_mask(x * s, -0.056 + (y + 0.056) * s * 0.95, d) for x, y in LAMP])
        parts.append(kit.loft("reflector", "reflector", bowl, 0, False))
        parts.append(kit.lathe("bulb", "lamp", at_mask(0.0, -0.056, centre_f - 0.042), REF.ahead,
                               [(0.0, 0.012), (0.012, 0.011), (0.020, 0.006), (0.022, 0.0)], 0, 20))
        parts.append(kit.tube("visor", "dark_metal", [at_mask(-0.03, -0.056, centre_f - 0.012), at_mask(0, -0.056, centre_f - 0.008),
                                                      at_mask(0.03, -0.056, centre_f - 0.012)], 0.0022, 0, 6, 6))
        lens_edge = [at_mask(x * 0.99, -0.056 + (y + 0.056) * 0.97, centre_f + 0.001) for x, y in LAMP]
        lens_crown = [at_mask(x * 0.55, -0.056 + (y + 0.056) * 0.55, centre_f + 0.009) for x, y in LAMP]
        lens_top = [at_mask(x * 0.12, -0.056 + (y + 0.056) * 0.12, centre_f + 0.011) for x, y in LAMP]
        lens = kit.loft("lens", "lens", [lens_edge, lens_crown, lens_top], 0, False)
        parts.append(lens)
    else:
        parts.append(lamp_prism("lamp", LAMP, centre_f - 0.012, centre_f + 0.004, lod, 1.0))

    # Number plate: a nearly flat panel standing proud on the upper half.
    plate_rows = [(0.012, 0.072, 0.032), (0.062, 0.078, 0.028), (0.112, 0.070, 0.017)]
    plate = []
    for up, w, f in plate_rows:
        plate.append([at_mask(x, up, f + d) for x, d in [(-w, -0.009), (-w * 0.6, -0.001), (0.0, 0.001), (w * 0.6, -0.001), (w, -0.009)]])
    parts.append(kit.panel("plate", "plate", plate, lod, None, 0.8, outward=ahead, levels=(2, 1, 0)))

    # Lower scoop and side wings in the dark trim colour.
    for sign in (1.0, -1.0):
        wing = [[at_mask(sign * x, up, f) for x, up, f in column] for column in
                [[(0.096, -0.066, -0.026), (0.112, -0.012, -0.030), (0.108, 0.048, -0.030)],
                 [(0.104, -0.078, -0.050), (0.122, -0.016, -0.058), (0.112, 0.056, -0.056)],
                 [(0.100, -0.056, -0.072), (0.108, -0.016, -0.080), (0.104, 0.030, -0.078)]]]
        if lod < 2:
            parts.append(kit.panel("wing", "trim", wing, lod, None, 0.6, outward=(sign, 0, 0), levels=(2, 1, 0)))
    if lod < 2:
        # Rubber straps back to the fork legs, and the housing behind.
        for sign in (1.0, -1.0):
            for up in (-0.070, 0.062):
                path = [at_mask(sign * 0.070, up, -0.020), at_mask(sign * 0.118, up, -0.060), at_mask(sign * 0.134, up, -0.084),
                        at_mask(sign * 0.112, up, -0.108), at_mask(sign * 0.088, up, -0.100)]
                parts.append(kit.tube("strap", "hose", path, 0.0052, lod, 8, 6))
        housing = [[at_mask(x * s, -0.056 + y * s, d) for x, y in
                    [(-0.070, -0.036), (-0.078, 0.014), (-0.050, 0.038), (0.050, 0.038), (0.078, 0.014), (0.070, -0.036), (0.040, -0.052), (-0.040, -0.052)]]
                   for s, d in [(1.0, centre_f - 0.022), (0.88, -0.016), (0.55, -0.030)]]
        parts.append(kit.loft("housing", "trim", housing, lod, True, 0.004))
    if lod == 0:
        for sign in (1.0, -1.0):
            hit = kit.surface_hit(face, at_mask(sign * 0.082, -0.066, 0.3), tuple(-REF.ahead))
            if hit:
                parts.append(kit.lathe("collar", "trim", hit[0], hit[1], [(-0.001, 0.009), (0.0014, 0.0085), (0.0016, 0.006)], 0, 16))
                parts += kit.hex_bolt(hit[0] + hit[1] * 0.001, hit[1], 0.0046, 0, "dark_metal", False)
    return parts, []


# --- hand guards -----------------------------------------------------------------------------

GRIP = REF.grip

#  from the grip centre: along the bar (outwards), top, bottom, forward
GUARD = [(-0.155, 0.002, -0.022, -0.096), (-0.110, 0.022, -0.036, -0.112), (-0.055, 0.036, -0.052, -0.120),
         (0.000, 0.041, -0.054, -0.116), (0.045, 0.040, -0.040, -0.101), (0.076, 0.033, -0.022, -0.073),
         (0.086, 0.024, -0.008, -0.036)]


def guard_side(lod, sign):
    def at(x, y, z):
        return (sign * (GRIP.x + x), GRIP.y + y, GRIP.z + z)
    columns = []
    for x, top, low, z in GUARD:
        # Curved section: the crown leads, top and bottom wrap back towards the hand.
        mid, half = (top + low) * 0.5, (top - low) * 0.5
        nose = 0.016 if x == GUARD[0][0] else -0.016 if x == GUARD[-1][0] else 0.0
        columns.append([at(x + nose * t * t, mid + half * t, z + 0.030 * t * t - (0.007 if abs(t) < 0.1 else 0.0)) for t in (-1.0, -0.62, 0.0, 0.62, 1.0)])
    keel = [0.2, 0.6, 0.8, 0.8, 0.6, 0.2]
    shell = kit.panel("guard", "primary", columns, lod, {2: keel}, 0.6, outward=(0, 0, -1), end_crease=0.1, keep=0.6)
    parts = [shell]
    if lod < 2:
        rod = [at(-0.168, 0.0, -0.004), at(-0.150, 0.0, -0.050), at(-0.110, -0.002, -0.088), at(-0.040, -0.002, -0.096),
               at(0.022, 0.0, -0.090), at(0.058, 0.0, -0.066), at(0.074, 0.0, -0.026), at(0.068, 0.0, -0.001)]
        parts.append(kit.tube("bar", "alloy", rod, 0.0082, lod, 12, 6))
        for x, z in [(-0.170, 0.0), (0.066, 0.0)]:
            parts.append(kit.lathe("clamp", "dark_metal", at(x - 0.009, 0, z), (sign, 0, 0),
                                   [(0.0, 0.017), (0.018, 0.017)], lod, 24, 0.002))
    if lod == 0:
        for x in (-0.110, 0.030):
            z = kit.interp([(g[0], g[3]) for g in GUARD], x)
            hit = kit.surface_hit(shell, at(x, -0.002, z - 0.2), (0, 0, 1))
            if hit:
                parts += kit.hex_bolt(hit[0], hit[1], 0.0055, 0, "alloy")
        # A moulded vent strip on each shell.
        for dy in (-0.026, 0.014):
            path = []
            for x in (-0.075, -0.030, 0.015):
                z = kit.interp([(g[0], g[3]) for g in GUARD], x)
                hit = kit.surface_hit(shell, at(x, dy, z - 0.2), (0, 0, 1))
                if hit:
                    path.append(hit[0])
            if len(path) > 1:
                parts.append(kit.tube("vent", "trim", path, 0.0036, 0, 8, 8))
    return parts


def wind_hand_guards(lod):
    return guard_side(lod, 1.0) + guard_side(lod, -1.0), []


def vec(v):
    return (v.x, v.y, v.z)


PARTS = {
    "front_fender_high": {"builder": front_fender_high, "mounts": {"fender": vec(FENDER_AT)}, "size": 1024},
    "headlight_mask": {"builder": headlight_mask,
                       "mounts": {"lamp": vec(MASK_AT), "steer": vec(REF.fork_point(REF.head_top_y)), "number_front": at_mask(0.0, 0.062, 0.0305)}, "size": 1024},
    "wind_hand_guards": {"builder": wind_hand_guards, "mounts": {"grip": vec(GRIP)}, "size": 1024, "ao_distance": 0.05},
}
