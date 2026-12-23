"""The road going family: teardrop steel tank, dual saddle, hugging mudguards and a round lamp."""
import math

from mathutils import Vector

import bodywork
import kit
from kit import REF

H = bodywork.H


def paint_uv(p):
    """Graphics run level along the tank and side covers."""
    return ((p.z + 0.45) / 1.5, 0.5 + (p.y - (H - 0.035)) / 0.30)


def tank_ring(z, low, top, wide, shoulder):
    """Ten points: tunnel floor, lower flank, belly, shoulder and crown, mirrored."""
    mid = (low + top) * 0.5
    half = [(wide * 0.45, low), (wide * 0.86, low + 0.018), (wide, mid - 0.008), (wide * shoulder, top - 0.030), (wide * 0.42, top - 0.004)]
    ring = [(x, H + y, z) for x, y in half] + [(0.0, H + top, z)] + [(-x, H + y, z) for x, y in reversed(half)] + [(0.0, H + low + 0.004, z)]
    return ring


def tank_teardrop(lod):
    #   along    bottom   top    half width, shoulder
    table = [(-0.352, -0.050, 0.014, 0.046, 0.80), (-0.322, -0.092, 0.060, 0.104, 0.82), (-0.255, -0.112, 0.100, 0.150, 0.82),
             (-0.165, -0.108, 0.104, 0.152, 0.80), (-0.075, -0.092, 0.078, 0.122, 0.78), (0.000, -0.076, 0.038, 0.090, 0.75),
             (0.072, -0.062, -0.012, 0.050, 0.70)]
    parts = [kit.blob("tank", "body", [tank_ring(*row) for row in table], lod, [(None, 1, 0.45), (None, 8, 0.45)])]
    if lod < 2:
        # Filler cap: a chrome dome with a raised key flap.
        up = (0, 1, -0.05)
        c = (0.0, H + 0.099, -0.215)
        parts.append(kit.lathe("neck", "chrome", c, up, [(-0.004, 0.044), (0.006, 0.043), (0.008, 0.036)], lod, 36, 0.001))
        parts.append(kit.lathe("cap", "chrome", c, up, [(0.006, 0.033), (0.016, 0.030), (0.022, 0.018), (0.024, 0.0)], lod, 36))
        if lod == 0:
            parts.append(kit.box("flap", "alloy", (0, H + 0.124, -0.215), (0.018, 0.005, 0.030), (0, 0, 0), 0, 0.0018))
            seam = [(0.0, H + y + 0.0015, z) for z, y in [(-0.320, 0.062), (-0.270, 0.094)]]
            parts.append(kit.tube("seam", "body", seam, 0.0030, 0, 8, 4))
    for side in (1.0, -1.0):
        if lod < 2:
            # Rubber knee grips with moulded ribs.
            grip = [[(side * x, H + y, z) for z, y, x in column] for column in
                    [[(-0.110, -0.062, 0.146), (-0.110, -0.010, 0.157), (-0.110, 0.036, 0.143)],
                     [(-0.055, -0.066, 0.134), (-0.050, -0.016, 0.140), (-0.055, 0.026, 0.125)],
                     [(0.000, -0.056, 0.105), (0.012, -0.026, 0.107), (0.000, 0.004, 0.097)]]]
            parts.append(kit.panel("knee", "trim", grip, lod, None, 0.35, thickness=0.004, outward=(side, 0, 0), levels=(2, 1, 0)))
            if lod == 0:
                for i in range(5):
                    y = H - 0.048 + i * 0.017
                    parts.append(kit.tube("rib", "trim", [(side * 0.154, y, -0.098), (side * 0.144, y - 0.002, -0.055), (side * 0.116, y - 0.006, -0.010)], 0.0028, 0, 6, 4))
                parts.append(kit.tube("flash", "chrome", [(side * 0.108, H - 0.058, -0.318), (side * 0.154, H - 0.062, -0.235), (side * 0.158, H - 0.070, -0.150),
                                                          (side * 0.134, H - 0.080, -0.075)], [0.003, 0.0055, 0.003], 0, 10, 8))
        # Rounded side cover under the saddle, with its number patch.
        cover = bodywork.cols([[(0.040, -0.180, 0.108), (0.020, -0.130, 0.128), (0.040, -0.078, 0.106)],
                               [(0.130, -0.232, 0.116), (0.125, -0.150, 0.142), (0.125, -0.074, 0.112)],
                               [(0.240, -0.212, 0.116), (0.250, -0.140, 0.142), (0.245, -0.076, 0.110)],
                               [(0.330, -0.160, 0.104), (0.360, -0.122, 0.118), (0.350, -0.084, 0.100)]], side)
        parts.append(kit.panel("cover", "body", cover, lod, None, 0.25, outward=(side, 0, 0), levels=(2, 1, 0)))
        patch = bodywork.cols([[(0.110, -0.182, 0.1440), (0.108, -0.142, 0.1470), (0.112, -0.102, 0.1350)],
                               [(0.190, -0.190, 0.1460), (0.192, -0.142, 0.1490), (0.190, -0.098, 0.1370)],
                               [(0.262, -0.174, 0.1430), (0.270, -0.140, 0.1460), (0.264, -0.104, 0.1340)]], side)
        parts.append(kit.panel("patch", "plate", patch, lod, None, 0.3, outward=(side, 0, 0), levels=(2, 1, 0)))
        if lod == 0:
            parts += kit.hex_bolt((side * 0.142, H - 0.138, 0.060), (side, 0, 0), 0.008, 0, "chrome")
    return parts, []


#  z, top, bottom, half width
BENCH = [(-0.075, -0.014, -0.066, 0.040), (-0.045, -0.002, -0.084, 0.078), (0.040, 0.004, -0.094, 0.108),
         (0.180, 0.000, -0.094, 0.118), (0.350, -0.004, -0.090, 0.128), (0.520, 0.000, -0.090, 0.130),
         (0.680, 0.006, -0.088, 0.126), (0.800, 0.008, -0.082, 0.112), (0.845, -0.004, -0.064, 0.070)]


def seat_bench(lod):
    parts, detail = bodywork.saddle(lod, BENCH, (0.0, 0.79))
    if lod == 0:
        # Passenger strap across the middle.
        path = [(x, H + y, 0.335) for x, y in [(-0.134, -0.060), (-0.122, -0.020), (-0.085, 0.001), (0.0, 0.006), (0.085, 0.001), (0.122, -0.020), (0.134, -0.060)]]
        parts.append(kit.tube("strap", "seat_piping", path, 0.0085, 0, 8, 6))
        for side in (1.0, -1.0):
            parts += kit.hex_bolt((side * 0.137, H - 0.066, 0.335), (side, 0, 0), 0.008, 0, "chrome")
    return parts, detail


def wheel_guard(name, mat, axle, radius, stations, lod, lip=True):
    """A mudguard following a wheel. stations = (angle from the top towards the rear, half width)."""
    columns = []
    for a, w in stations:
        col = []
        for t, drop, lift in [(-1.0, 0.052, 0.0), (-0.86, 0.030, 0.0), (-0.45, 0.009, 0.0), (0.0, 0.0, 0.004), (0.45, 0.009, 0.0), (0.86, 0.030, 0.0), (1.0, 0.052, 0.0)]:
            r = radius - drop * min(1.0, w / 0.07) + lift
            col.append((t * w, axle.y + math.cos(a) * r, axle.z + math.sin(a) * r))
        columns.append(col)
    ridge = [0.45] * (len(stations) - 1)
    parts = [kit.panel(name, mat, columns, lod, {1: ridge, 5: ridge}, 0.5, outward=(0, 1, 0), levels=(2, 1, 0), tips=None, end_crease=0.1)]
    if lod == 0 and lip:
        for j in (0, 6):
            parts.append(kit.tube("lip", mat, [c[j] for c in columns], 0.0036, 0, 8, 5))
    return parts


def front_fender_low(lod):
    axle = REF.front_axle
    r = REF.front_radius + 0.050
    parts = wheel_guard("guard", "primary", axle, r, [(-0.98, 0.030), (-0.90, 0.056), (-0.62, 0.070), (-0.20, 0.072), (0.25, 0.072), (0.62, 0.066), (0.80, 0.046)], lod)
    if lod < 2:
        for side in (1.0, -1.0):
            top = (side * 0.068, axle.y + math.cos(0.30) * (r - 0.02), axle.z + math.sin(0.30) * (r - 0.02))
            low = axle + REF.up_axis * 0.21 + Vector((side * 0.100, 0, 0))
            parts.append(kit.tube("stay", "chrome", [low, ((low.x + top[0]) * 0.5, top[1] - 0.03, top[2] + 0.02), top], 0.006, lod, 8, 6))
            if lod == 0:
                parts += kit.hex_bolt(top, (side, 0.3, 0), 0.0065, 0, "chrome")
    return parts, []


def tail_lamp_position():
    a = 1.20
    r = REF.rear_radius + 0.140
    return Vector((0.0, REF.rear_axle.y + math.cos(a) * r + 0.022, REF.rear_axle.z + math.sin(a) * r + 0.006))


def tail_low(lod):
    axle = REF.rear_axle
    r = REF.rear_radius + 0.140
    parts = wheel_guard("guard", "body", axle, r, [(-0.80, 0.060), (-0.62, 0.090), (-0.20, 0.098), (0.35, 0.096), (0.90, 0.088), (1.18, 0.072), (1.34, 0.044)], lod)
    at = tail_lamp_position()
    # Stepped lamp: black base, chrome collar, ribbed red lens.
    parts.append(kit.box("base", "trim", (0, at.y - 0.012, at.z - 0.014), (0.090, 0.022, 0.050), (0.55, 0, 0), lod, 0.007))
    if lod < 2:
        out = Vector((0.0, 0.30, 0.95)).normalized()
        parts.append(kit.lathe("collar", "chrome", at, out, [(-0.012, 0.034), (0.008, 0.036), (0.012, 0.031)], lod, 32, 0.001))
        lens = [(0.008, 0.031), (0.014, 0.030), (0.017, 0.028), (0.019, 0.029), (0.023, 0.025), (0.025, 0.026), (0.031, 0.017), (0.034, 0.0)]
        parts.append(kit.lathe("lens", "tail_lamp", at, out, lens, lod, 32))
    return parts, []


def round_lamp_centre():
    y = REF.head_top_y - 0.090
    return Vector((0.0, y, REF.fork_point(y).z - 0.105))


def headlight_round(lod):
    c = round_lamp_centre()
    back = Vector((0, 0, 1))
    parts = [kit.lathe("shell", "primary_metal", c, back, [(-0.040, 0.098), (-0.010, 0.099), (0.030, 0.088), (0.062, 0.064), (0.082, 0.034), (0.090, 0.0)], lod, 44)]
    parts.append(kit.lathe("bezel", "chrome", c, back, [(-0.052, 0.086), (-0.062, 0.091), (-0.060, 0.102), (-0.048, 0.106), (-0.036, 0.101), (-0.040, 0.094), (-0.052, 0.086)], lod, 44))
    # A true parabola behind the glass, so highlights slide across it.
    bowl = [(-0.050, 0.087)] + [(-0.050 + 0.052 * (1.0 - (r / 0.087) ** 2), r) for r in (0.072, 0.054, 0.036, 0.018)] + [(0.002, 0.0)]
    parts.append(kit.lathe("reflector", "reflector", c, back, bowl, lod, 44))
    if lod < 2:
        parts.append(kit.lathe("bulb", "lamp", c, back, [(-0.030, 0.0), (-0.026, 0.009), (-0.012, 0.012), (0.004, 0.009)], lod, 20))
        parts.append(kit.lathe("glass", "lens", c, back, [(-0.053, 0.088), (-0.063, 0.066), (-0.069, 0.038), (-0.072, 0.0)], lod, 44))
        for side in (1.0, -1.0):
            y = c.y - 0.008
            fork = REF.fork_point(y) + Vector((side * 0.103, 0, 0))
            parts.append(kit.tube("ear", "dark_metal", [(side * 0.097, c.y, c.z + 0.004), (side * 0.112, y, (c.z + fork.z) * 0.5), (fork.x, fork.y, fork.z - 0.028)], 0.0085, lod, 8, 5))
            parts.append(kit.lathe("fork_clamp", "chrome", fork - REF.up_axis * 0.012, REF.up_axis, [(0.0, 0.034), (0.024, 0.034)], lod, 24, 0.002))
            parts += kit.hex_bolt((side * 0.108, c.y, c.z + 0.004), (side, 0, 0), 0.0085, lod, "chrome")
            stalk = fork + Vector((side * 0.030, -0.020, -0.010))
            end = stalk + Vector((side * 0.066, 0, -0.006))
            parts.append(kit.tube("stalk", "trim", [stalk, end], 0.0065, lod, 8, 1, False))
            parts.append(kit.lathe("blinker", "amber", end, (side, 0, 0), [(-0.006, 0.012), (0.012, 0.021), (0.030, 0.019), (0.040, 0.010), (0.042, 0.0)], lod, 24))
        # Instrument: chrome cup with a black dial, tipped towards the rider.
        dial = Vector((0.0, REF.clamp_top_y + 0.066, REF.fork_point(REF.clamp_top_y).z - 0.050))
        up = Vector((0, 0.80, 0.60))
        parts.append(kit.lathe("cup", "chrome", dial, up, [(-0.040, 0.026), (-0.020, 0.043), (0.004, 0.047), (0.010, 0.043), (0.004, 0.040)], lod, 36, 0.001))
        parts.append(kit.lathe("dial", "matte", dial, up, [(-0.004, 0.040), (0.003, 0.040)], lod, 36))
        parts.append(kit.lathe("face", "lens", dial, up, [(0.006, 0.040), (0.010, 0.020), (0.011, 0.0)], lod, 36))
        if lod == 0:
            u, v, w = kit.frame_of(up)
            for i in range(11):
                a = math.radians(-135 + i * 27)
                d = u * math.sin(a) + v * math.cos(a)
                parts.append(kit.tube("tick", "plate", [dial + w * 0.0045 + d * 0.030, dial + w * 0.0045 + d * 0.036], 0.0011, 0, 4, 1, False))
            parts.append(kit.tube("needle", "amber", [dial + w * 0.0058, dial + w * 0.0058 + (u * -0.6 + v * 0.8).normalized() * 0.031], 0.0013, 0, 5, 1, False))
    return parts, []


def vec(v):
    return (v.x, v.y, v.z)


PARTS = {
    "tank_teardrop": {"builder": tank_teardrop, "mounts": bodywork.mounts({"number_side": (0.1490, H - 0.142, 0.190)}), "livery": paint_uv, "size": 1024},
    "seat_bench": {"builder": seat_bench, "mounts": bodywork.mounts(), "size": 1024},
    "front_fender_low": {"builder": front_fender_low, "mounts": {"frontaxle": vec(REF.front_axle)}, "size": 1024},
    "tail_low": {"builder": tail_low, "mounts": {"rearaxle": vec(REF.rear_axle), "lamp": vec(tail_lamp_position() + Vector((0, -0.01, -0.01)))},
                 "livery": paint_uv, "size": 1024},
    "headlight_round": {"builder": headlight_round, "mounts": {"lamp": vec(round_lamp_centre()), "steer": vec(REF.fork_point(REF.head_top_y))}, "size": 1024},
}
