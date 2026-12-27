"""2020s tractor units (our own makes, Kifaru and Nyati) and their curtain-side and flatbed trailers."""
import math

import atlas
import modern
import parts
from goods import T_AXLES, T_FRONT, T_REAR, chassis, cylinder_x, flap, mudguard, pair, trailer_gear, trailer_meta
from kit import Mesh, V, region, sw, table
from modern import Body, look


def slab(m, rings, tag, caps=True):
    mat, tex = look(tag)
    m.rings([[V(*p) for p in ring] for ring in rings], mat, tex, caps=caps)


def block(m, centre, size, tag, r=0.0, lod=0, pitch=0.0, yaw=0.0):
    mat, tex = look(tag)
    m.box(centre, size, mat, tex, r=r if lod == 0 else 0, seg=2 if lod == 0 and r > 0.03 else 1, pitch=pitch, yaw=yaw)


def tail_cluster(m, lod, x, y, z, w=0.42):
    """A slim LED cluster: indicator outboard, brake bar inboard, on a gloss housing."""
    for side in (1, -1):
        turn = "light_turn_R" if side > 0 else "light_turn_L"
        block(m, (side * (x - w * 0.5 + 0.1), y, z - 0.03), (w + 0.05, 0.13, 0.05), "gloss", r=0.02, lod=lod)
        parts.lens(m, (side * (x + 0.02), y, z - 0.005), 1, 0.13, 0.09, turn, atlas.AMBER, depth=0.02, bezel=False, n=8 if lod == 0 else 4)
        parts.lens(m, (side * (x - 0.2), y, z - 0.005), 1, 0.25, 0.09, "light_brake", atlas.BRAKE, depth=0.022, bezel=False, n=10 if lod == 0 else 4)
        if lod == 0:
            block(m, (side * (x - 0.2), y + 0.012, z + 0.022), (0.2, 0.012, 0.008), "light_brake")


# ---------------------------------------------------------------- tractor units

KIFARU = dict(
    z0=-3.12, z1=-0.74, half_width=1.245, roof=3.89,
    top=[(-3.12, 3.81), (-2.88, 3.88), (-2.35, 3.89), (-0.74, 3.89)],
    gtop=3.08,
    belt=[(-3.12, 2.10), (-2.7, 2.14), (-0.74, 2.18)],
    sill=[(-3.12, 0.98), (-2.8, 0.92), (-0.74, 0.92)],
    width=[(-3.12, 1.20), (-2.75, 1.245), (-0.74, 1.245)],
    roof_width=[(-3.12, 1.13), (-2.6, 1.17), (-0.74, 1.17)],
    windows=[(-2.84, -2.58, -1.78, -1.74)],
    arches=((-1.95, 0.52, 0.64),),
    face_front=[(0.9, 0.05), (1.3, 0.0), (2.1, 0.03), (2.2, 0.07), (3.08, 0.19), (3.4, 0.21), (3.9, 0.24)], front_reach=0.9,
    bow=(0.048, 0.0), end_round=(0.075, 0.06), side_round=0.075, top_round=0.065, crown=0.01, tumble=0.035, shoulder=0.105,
    step=0.3, end_crease=0.92, cap_creases=(7, 9, 10),
    creases={1: .65, 3: .6, 5: .68, 6: .75, 7: .75, 9: .7, 10: .91, 11: .88},
)

NYATI = dict(KIFARU,
    z0=-3.12, roof=3.80,
    top=[(-3.12, 3.67), (-2.83, 3.77), (-2.2, 3.80), (-0.74, 3.80)],
    gtop=3.02,
    belt=[(-3.12, 2.02), (-2.4, 2.12), (-0.74, 2.22)],
    width=[(-3.12, 1.20), (-2.7, 1.235), (-0.74, 1.235)],
    roof_width=[(-3.12, 1.135), (-2.5, 1.165), (-0.74, 1.165)],
    windows=[(-2.78, -2.50, -1.95, -1.70)],
    face_front=[(0.9, 0.10), (1.4, 0.0), (2.0, 0.02), (2.2, 0.09), (3.0, 0.217), (3.3, 0.24), (3.8, 0.31)], front_reach=1.0,
    bow=(0.064, 0.0), end_round=(0.09, 0.08), top_round=0.084, tumble=0.041,
)


def pressed_panels(m, b, side, z0, z1, y, accent):
    # Folded return on the door pressing. Four cross sections follow the
    # actual cab side, tapering both ends into the skin beside the shut lines.
    ribs = []
    for t, lift in [(0, 0), (.13, .019), (.85, .019), (1, 0)]:
        z = z0 + (z1-z0)*t
        h = y + .032*t
        p, _ = b.hit("side", z, h, side)
        ribs.append([(p.x + side*(.004+d), h+v, z) for v,d in
                     ((.035,0), (.009,lift), (-.006,lift), (-.028,0))])
    for a, end in zip(ribs, ribs[1:]):
        for i, tag in enumerate(("paint", accent, "gunmetal")):
            m.quad(a[i], end[i], end[i+1], a[i+1], *look(tag), out=V(side,0,0))


def cab_style(two_tone):
    def style(zl, zh, k):
        if k <= 1:
            return "under"
        if two_tone and k <= 3:
            return "gunmetal"
        if k <= 2:
            return "lower"
        if k in (7, 8):
            for a, b, c, d in KIFARU_WINDOWS[two_tone]:
                if a < zl < d:
                    return "glass"
        return "paint"

    def cap(front, k, across):
        if front:
            if k <= 3:
                return "gunmetal" if two_tone else "paint"
        elif k <= 2:
            return "lower"
        return "paint"
    return style, cap


KIFARU_WINDOWS = {False: KIFARU["windows"], True: NYATI["windows"]}


def grille(b, outline, slats, alloy_top):
    """A deep grille: a gloss frame standing proud, horizontal slats set within it, radar behind."""
    lod = b.lod
    upper, lower = outline
    b.band("front", upper, lower, "under", 0.004, sides=(1,))
    if lod:
        return
    b.ridge("front", list(upper) + list(lower)[::-1] + [upper[0]], 0.05, 0.045, "gloss", sides=(1,))
    if len(slats) == 3:
        # Spine behind the horizontal blades and narrow radiator fins.
        for i in range(-6, 7):
            x = .071*i
            p, _ = b.hit("front", x, 1.635)
            block(b.mesh, (x, 1.635, p.z-.011), (.014, .365, .012), "gunmetal")
    tall = len(slats) == 3
    for y, x0, x1, dip in slats:
        b.ridge("front", [(x0, y), (x0 * 0.3, y - dip), (x1 * 0.3, y - dip), (x1, y)], .054 if tall else .03, .039 if tall else .028, "gunmetal", sides=(1,))
        b.line("front", [(x0, y), (x0 * 0.3, y - dip), (x1 * 0.3, y - dip), (x1, y)], .013 if tall else .009, "alloy", .042 if tall else .031, sides=(1,))
    b.band("front", [(-0.13, alloy_top), (0.13, alloy_top)], [(-0.13, alloy_top - 0.13), (0.13, alloy_top - 0.13)], "gloss", 0.02, sides=(1,))
    b.line("front", [(-0.07, alloy_top - 0.065), (0.07, alloy_top - 0.065)], 0.03, "gunmetal", 0.022, sides=(1,))


def screen(b, outline):
    """The windscreen cut into the face, with a black band all round."""
    b.cut("front", outline, "glass")


def screen_band(b, outline):
    if b.lod == 0:
        b.ridge("front", outline + [outline[0]], 0.065, 0.012, "gloss", sides=(1,))


def front_kifaru(m, b, lod):
    """Kifaru: a square-shouldered face, a deep slatted grille and L-shaped daylight lamps."""
    grille(b, ([(-0.90, 1.99), (0.90, 1.99)], [(-0.76, 1.36), (0.76, 1.36)]),
           ((1.85, -0.83, 0.83, -0.025), (1.69, -0.79, 0.79, -0.02), (1.53, -0.76, 0.76, -0.015)), 1.62)
    if lod == 0:
        modern.emblem(b, "front", "kifaru", 0.0, 2.09, 0.17, 0.016)
    b.lamp("front", [(0.66, 1.25), (1.04, 1.28), (1.13, 1.34)], [(0.68, 1.11), (1.04, 1.12), (1.13, 1.16)], "light_front",
           guides=((0.14, 0.028, "drl"), (0.62, 0.045, "main")))
    b.band("front", [(0.86, 1.07), (1.11, 1.085)], [(0.87, 1.02), (1.10, 1.035)], "turn", 0.008)
    if lod == 0:
        b.line("front", [(1.10, 1.38), (1.10, 1.74)], 0.028, "drl", 0.01)
        b.band("front", [(-0.56, 1.22), (0.56, 1.22)], [(-0.48, 1.04), (0.48, 1.04)], "under", 0.004, sides=(1,))
        b.ridge("front", [(-0.56, 1.22), (0.56, 1.22), (0.48, 1.04), (-0.48, 1.04), (-0.56, 1.22)], 0.03, 0.02, "gunmetal", sides=(1,))


def front_nyati(m, b, lod):
    """Nyati: a stepped header, a tapered intake and crescent lamps."""
    grille(b, ([(-0.82, 1.86), (-0.4, 1.91), (0.4, 1.91), (0.82, 1.86)], [(-0.50, 1.44), (-0.3, 1.34), (0.3, 1.34), (0.50, 1.44)]),
           ((1.78, -0.68, 0.68, 0.05), (1.65, -0.60, 0.60, 0.055), (1.52, -0.52, 0.52, 0.05)), 1.72)
    if lod == 0:
        modern.emblem(b, "front", "nyati", 0.0, 2.02, 0.17, 0.016)
        b.line("front", [(-1.02, 2.11), (-0.6, 2.13), (0.6, 2.13), (1.02, 2.11)], 0.035, "alloy", 0.008, sides=(1,))
    b.lamp("front", [(0.64, 1.30), (0.84, 1.40), (0.98, 1.56), (1.02, 1.72)], [(0.66, 1.18), (0.92, 1.21), (1.05, 1.38), (1.07, 1.70)], "light_front",
           guides=((0.14, 0.03, "drl"), (0.6, 0.05, "main")))
    b.band("front", [(0.70, 1.12), (1.0, 1.14)], [(0.72, 1.06), (0.98, 1.08)], "turn", 0.008)
    if lod == 0:
        b.line("front", [(-0.45, 1.12), (0.0, 1.09), (0.45, 1.12)], 0.06, "gloss", 0.006, sides=(1,))


SCREENS = {
    False: [(-1.02, 2.24), (1.02, 2.24), (1.045, 2.32), (1.0, 2.98), (0.94, 3.05), (-0.94, 3.05), (-1.0, 2.98), (-1.045, 2.32)],
    True: [(-0.94, 2.27), (-0.5, 2.21), (0.5, 2.21), (0.94, 2.27), (0.88, 2.90), (0.62, 3.02), (-0.62, 3.02), (-0.88, 2.90)],
}


def visor(m, b, vy, half):
    """A sun visor growing out of the roof above the screen, on a bracket at each end."""
    if b.lod:
        return
    rings = []
    for i in range(9):
        x = -half + 2 * half * i / 8
        p, _ = b.hit("front", x, vy)
        rings.append([(x, vy + 0.075, p.z + 0.05), (x, vy + 0.035, p.z - 0.17), (x, vy - 0.005, p.z - 0.175), (x, vy - 0.02, p.z + 0.05)])
    slab(m, rings, "gloss")
    for side in (1, -1):
        p, _ = b.hit("front", side * (half + 0.015), vy - 0.16)
        q, _ = b.hit("front", side * (half + 0.015), vy + 0.04)
        mat, tex = look("gloss")
        m.tube([V(p.x, p.y, p.z + 0.02), V(p.x, vy, p.z - 0.11), V(q.x, q.y, q.z + 0.02)], 0.022, 6, mat, tex)


def deflector(m, b, side):
    """A curved wind deflector that starts on the skin and follows the back edge of the cab."""
    rings = []
    levels = 9 if b.lod == 0 else 4
    for i in range(levels):
        y = 1.25 + (3.48 - 1.25) * i / (levels - 1)
        # the skin just ahead of the back of the cab: the deflector's root is buried in it
        skin = abs(b.hit("side", -1.05, y, side)[0].x)
        x = min(1.238, skin + 0.03)
        reach = 0.40 if y < 3.0 else 0.40 - (y - 3.0) * 0.45
        # outer face: from inside the skin, flush past the corner, curving in
        rings.append([(side * (skin - 0.03), y, -0.99), (side * (skin + 0.012), y, -0.95), (side * x, y, -0.66),
                      (side * (x - 0.04), y, -0.74 + reach), (side * (x - 0.075), y, -0.75 + reach), (side * (x - 0.07), y, -0.70),
                      (side * (skin - 0.07), y, -0.99)])
    slab(m, rings, "paint")


def tractor(lod, spec, two_tone, index):
    m = Mesh()
    b = Body(spec, lod)
    style, cap = cab_style(two_tone)
    b.build(m, style, cap)
    wb_front, rear1, rear2 = -1.95, 1.30, 2.60
    if lod == 2:
        b.emit()
        corners = [b.surface("front", x, y, 0.03)[0] for x, y in ((-0.96, 2.26), (0.96, 2.26), (0.94, 2.98), (-0.94, 2.98))]
        m.quad(*corners, "trim", sw("window"), out=V(0, 0, -1))
        block(m, (0, 0.95, 1.2), (1.0, 0.3, 4.2), "black")
        for side in (1, -1):
            block(m, (side * 1.16, 2.45, -0.55), (0.06, 2.6, 0.4), "paint")
            block(m, (side * 1.12, 0.72, -0.15), (0.12, 0.65, 2.0), "paint")
            block(m, (side * 0.9, 1.12, 1.95), (0.55, 0.06, 2.2), "black")
        return m
    screen(b, SCREENS[two_tone])
    screen_band(b, SCREENS[two_tone])
    (front_nyati if two_tone else front_kifaru)(m, b, lod)
    y0 = 0.82
    bumper_tag = "gunmetal" if two_tone else "paint"
    # the deep front bumper stands a little proud under the face
    path = [(-1.20, -2.66), (-1.19, -2.98), (-0.95, -3.14), (-0.45, -3.21), (0.45, -3.21), (0.95, -3.14), (1.19, -2.98), (1.20, -2.66)]
    rings = []
    for x, z in path:
        inx, inz = x * 0.9, z + 0.14
        rings.append([(inx, y0 - 0.22, inz), (x, y0 - 0.2, z), (x * 1.01, y0, z - 0.03), (x, y0 + 0.19, z), (inx, y0 + 0.2, inz)])
    slab(m, rings, bumper_tag)
    under = [[(x * 0.9, y0 - 0.34, z + 0.16), (x * 1.008, y0 - 0.3, z + 0.01), (x * 1.014, y0 - 0.14, z - 0.035), (x * 0.9, y0 - 0.14, z + 0.14)] for x, z in path]
    slab(m, under, "gloss")
    if lod == 0:
        mat, tex = look("alloy")
        m.tube([(x * 1.012, y0 - 0.12, z - 0.028) for x, z in path[1:-1]], 0.018, 4, mat, tex, caps=False)
        for side in (1, -1):
            parts.lens(m, (side * 0.86, y0 - 0.02, -3.188), -1, 0.22, 0.07, "light_front", atlas.HEAD, depth=0.015, bezel=True, n=8)
    parts.plate(m, (0, y0 + 0.02, -3.258), -1, index, False)
    # wipers, mirrors and the sun visor
    if lod == 0:
        for x0, x1 in ((0.85, 0.12), (-0.05, -0.8)):
            modern.wiper(b, m, x0, 2.30, x1, 2.58)
        b.line("front", [(-0.01, 2.22), (-0.01, 2.27)], 0.03, sides=(1,))
    visor(m, b, 3.13 if not two_tone else 3.11, 1.08 if not two_tone else 1.04)
    for side in (1, -1):
        base, _ = b.hit("side", -2.86, 2.34, side)
        head = V(side * 1.47, 2.62, -2.98)
        mat, tex = look("gloss")
        for dy in (-0.32, 0.4):
            m.tube([V(base.x, 2.34 + dy * 0.9, -2.84), head + V(-side * 0.04, dy * 0.6, 0)], 0.022, 5 if lod == 0 else 3, mat, tex, caps=False)
        modern.pod(m, head + V(0, 0.04, 0), (0.17, 0.52, 0.13), "gloss" if two_tone else "paint", lod)
        modern.pod(m, head + V(0, -0.34, 0.01), (0.17, 0.19, 0.12), "gloss", lod)
        if lod == 0:
            c = head + V(0, 0.04, 0.068)
            m.quad(c + V(-0.062, -0.23, 0), c + V(0.062, -0.23, 0), c + V(0.062, 0.23, 0), c + V(-0.062, 0.23, 0), "trim", sw("chrome"), out=V(0, 0, 1))
    # Pressed wheel lips and the cab steps are separate from the sprung wheels.
    for side in (-1, 1):
        edge = []
        for n in range(13 if lod == 0 else 7):
            angle = math.radians(11 + 158 * n / (12 if lod == 0 else 6))
            edge.append([(side*x, .52 + r*math.sin(angle), wb_front + r*math.cos(angle))
                         for x, r in ((1.124, .58), (1.241, .58), (1.248, .616), (1.17, .64))])
        slab(m, edge, "gunmetal")
        if lod == 0:
            pressed_panels(m, b, side, -2.61, -1.68, 1.63 if two_tone else 1.51,
                           "alloy" if two_tone else "paint")
            # Bright edge and shadow reveal of the service compartment.
            for y, tag in ((1.376, "gunmetal"), (1.395, "paint")):
                p, _ = b.hit("side", -1.195, y, side)
                block(m, (p.x+side*.009, y, -1.195), (.014, .017, .535), tag)
            # Raised door pull and a second tread close to the front edge.
            block(m, (side*1.228, 2.02, -1.824), (.045, .024, .154), "alloy")
            for y in (.51, .735):
                block(m, (side*1.117, y, -2.723), (.209, .051, .26), "gunmetal")
                block(m, (side*1.222, y+.014, -2.723), (.016, .019, .233), "alloy")
            for z in (-.71, -.04, .45):
                block(m, (side*1.244, .568, z), (.015, .035, .123), "orange")
    # door: shut lines, flush handle, window surround
    if lod == 0:
        door0, door1 = (-2.66 if two_tone else -2.80), -1.62
        b.line("side", [(door0, 1.30), (door0, 2.14), (-2.52, 3.14), (door1, 3.14), (door1, 1.30), (door1 - 0.25, 1.12)], 0.014)
        wa, wb_, wc, wd = spec["windows"][0]
        b.line("side", [(wa, 2.17), (wb_, 3.09), (wc, 3.09), (wd, 2.19), (wa, 2.17)], 0.045, "gloss", 0.004)
        b.line("side", [(-1.93, 2.02), (-1.72, 2.02)], 0.05, "gloss", 0.008)
        b.line("side", [(door1 + 0.34, 3.72), (door1 + 0.34, 1.0)], 0.012)
        if two_tone:
            swoop = [(-3.05, 1.55), (-2.2, 1.42), (-1.2, 1.52), (-0.76, 1.78)]
            b.band("side", swoop, [(x, y - 0.17) for x, y in swoop], "gunmetal", 0.006, n=16)
            b.line("side", [(x, y + 0.03) for x, y in swoop], 0.03, "alloy", 0.008)
        else:
            b.line("side", [(-2.45, 3.41), (-2.0, 3.44), (-1.05, 3.49)], 0.05, "gunmetal", 0.006)
            b.line("side", [(-2.95, 1.36), (-2.6, 1.34)], 0.05, "gunmetal", 0.006)
        # Recessed vertical corner intakes with a bright rolled lip at the edge.
        for i in range(3):
            y = (1.78 if two_tone else 1.49) + i*.058
            b.line("front", [(.94, y), (1.065, y+.018)], .029, "gloss", .014)
        b.line("front", [(.055, 2.168), (.75, 2.168), (1.07, 2.142)], .014, "gloss", .012)
        b.line("side", [(-2.74, 1.885), (-2.50, 1.811), (-1.67, 1.811)], .018, "gunmetal", .008)
        # Recessed sleeper locker with a flush latch, intake louvres and drip rail.
        b.line("side", [(-1.49, 1.35), (-1.49, 1.92), (-.92, 1.92), (-.92, 1.35), (-1.49, 1.35)], .012)
        b.line("side", [(-1.31, 1.81), (-1.12, 1.81)], .047, "gloss", .01)
        b.line("side", [(-2.71, 3.23), (-.88, 3.23)], .025, "gunmetal", .007)
        for i in range(5):
            y = 2.52 + i * .062
            b.line("side", [(-1.31, y), (-.91, y)], .029, "gloss", .006)
        for x in (-.42, -.21, .21, .42):
            block(m, (x, .892, -3.222), (.127, .055, .014), "gloss")
        # roof marker lamps
        for x in (-0.72, -0.36, 0.0, 0.36, 0.72):
            p, _ = b.hit("front", x, 3.42)
            block(m, (x, 3.42, p.z - 0.006), (0.1, 0.028, 0.025), "drl" if abs(x) == 0.72 else "gunmetal", r=0.008)
        # interior
        b.inner(m, -2.30, -0.86, gap=0.09)
        block(m, (0, 2.02, -2.66), (2.2, 0.2, 0.42), "interior", r=0.07)
        block(m, (0.62, 2.16, -2.56), (0.42, 0.1, 0.08), "gloss", r=0.02)
        parts.driver(m, (0.62, 1.86, -2.05), 91 + index)
    for side in (1, -1):
        deflector(m, b, side)
    # steps, skirts, tank and catwalk
    chassis(m, 0.46, 0.90, -2.9, 3.28, lod, 5)
    for side in (1, -1):
        for y, x in ((0.50, 1.10), (0.74, 1.04)):
            block(m, (side * x, y, -1.16), (0.28, 0.07, 0.30), "gunmetal", r=0.02, lod=lod)
            if lod == 0:
                block(m, (side * (x + 0.02), y + 0.042, -1.16), (0.2, 0.012, 0.22), "alloy")
        # side skirt with a black lower edge
        prof = [(-0.98, 0.52, 1.02), (-0.8, 0.40, 1.08), (0.45, 0.40, 1.08), (0.66, 0.62, 1.04)]
        rings = [[(side * 1.235, lo + 0.1, z), (side * 1.245, hi - 0.05, z), (side * 1.19, hi, z), (side * 1.14, hi, z), (side * 1.14, lo + 0.1, z)] for z, lo, hi in prof]
        slab(m, rings, "paint")
        rings = [[(side * 1.225, lo, z), (side * 1.235, lo + 0.1, z), (side * 1.17, lo + 0.1, z), (side * 1.17, lo, z)] for z, lo, _ in prof]
        slab(m, rings, "lower")
        if lod == 0:
            for z in (-.69, -.174, .343):
                block(m, (side*1.245, .934, z), (.014, .021, .48), "gunmetal")
            for z in (-0.55, 0.2):
                m.box((side * 1.249, 0.78, z), (0.006, 0.42, 0.012), *look("gloss"))
        cylinder_x(m, (side * 0.82, 0.70, -0.2), 0.34, 1.35, 18 if lod == 0 else 8, *look("alloy"), axis="z")
        for z in (rear1, rear2):
            mudguard(m, side * 0.95, 0.58, z, 0.52, 0.60, lod, *look("gloss"))
        flap(m, side * 0.93, 0.60, 3.20, 0.58, 0.56)
    block(m, (0, 1.05, -0.32), (1.5, 0.04, 0.85), "gunmetal", r=0.01, lod=lod)
    if lod == 0:
        for i in range(8):
            block(m, (0, 1.074, -0.68 + i * 0.1), (1.4, 0.012, 0.035), "alloy")
        for x, tag in ((0.3, "red"), (0.48, "orange"), (-0.4, "black")):
            mat, tex = look(tag)
            m.tube([(x, 1.62, -0.76), (x + 0.04, 1.2, -0.62), (x + 0.05, 1.1, -0.15), (x, 1.2, 0.3), (x, 1.14, 0.9)], 0.016, 4, mat, tex, caps=False)
            block(m, (x, 1.62, -0.755), (0.07, 0.07, 0.04), "gunmetal")
    # fifth wheel
    block(m, (0, 1.12, 1.75), (1.0, 0.1, 0.9), "black", r=0.04, lod=lod)
    block(m, (0, 1.21, 1.75), (0.8, 0.07, 0.72), "gunmetal", r=0.03, lod=lod)
    block(m, (0, 0.96, 3.27), (1.7, 0.2, 0.09), "gloss", r=0.03, lod=lod)
    tail_cluster(m, lod, 0.86, 0.96, 3.34, 0.44)
    parts.plate(m, (0, 0.96, 3.35), 1, index, True, 0.46)
    # indicator repeaters on the cab corners
    b.band("side", [(-2.98, 1.34), (-2.80, 1.34)], [(-2.98, 1.29), (-2.80, 1.29)], "turn", 0.012, n=2)
    b.emit()
    return m


def kifaru(lod):
    return tractor(lod, KIFARU, False, 8)


def nyati(lod):
    return tractor(lod, NYATI, True, 9)


def tractor_meta(spec, height, wheel_style, mass):
    def duals(name, z):
        return [dict(w, style=wheel_style) for w in pair(name, z, 2.14, 0.52, 0.26, 0.34, True)]
    wheels = [dict(w, style=wheel_style) for w in pair("F", -1.95, 2.10, 0.52, 0.275, 0.34, False)] + duals("R", 1.30) + duals("R2", 2.60)
    return dict(length=6.62, width=2.50, height=height, wheelbase=3.9, track=2.10, wheel_radius=0.52, mass=mass,
                axles=[-1.95, 1.30, 2.60], wheels=wheels, headlights=[[-0.88, 1.19, -3.12], [0.88, 1.19, -3.12]],
                exhaust=[-0.9, 0.5, 0.75], empties={"Fifth": (0.0, 1.25, 1.75)}, glass=0.82)


# ---------------------------------------------------------------- trailers

def curtain(lod):
    m = Mesh()
    y0, y1 = 1.36, 3.9
    mid = (T_FRONT + T_REAR) / 2
    if lod == 2:
        m.box((0, (y0 + y1) / 2, mid), (2.5, y1 - y0, T_REAR - T_FRONT), "cargo", sw("white"))
        m.box((0, 1.2, -3.6), (1.2, 0.25, 12.0), "trim", sw("chassis"))
        return m
    trailer_gear(m, lod, 3)
    z0, z1 = T_FRONT + 0.1, T_REAR - 0.1
    lo, hi = y0 + 0.14, y1 - 0.2
    bays = 14 if lod == 0 else 4
    white = ("cargo", sw("white"))
    for side in (1, -1):
        # the curtain hangs in soft folds between its straps, drawn in at the foot
        cols = []
        for i in range(bays * 2 + 1):
            z = z0 + (z1 - z0) * i / (bays * 2)
            puff = 0.028 if i % 2 else 0.0
            cols.append([(side * (1.205 + puff * 0.4), lo, z), (side * (1.218 + puff), lo + 0.5, z), (side * (1.218 + puff * 0.7), hi - 0.4, z), (side * 1.215, hi, z)])
        for a, b in zip(cols, cols[1:]):
            for j in range(3):
                m.quad(a[j], b[j], b[j + 1], a[j + 1], *white, out=V(side, 0, 0))
        for i in range(bays + 1):
            z = z0 + (z1 - z0) * i / bays
            if lod == 0:
                m.box((side * 1.225, (lo + hi) / 2, z), (0.008, hi - lo, 0.045), *look("gunmetal"))
                m.box((side * 1.228, lo - 0.02, z), (0.02, 0.1, 0.06), *look("alloy"))
        # our own livery: two bold angled bands
        for tag, za, zb, lean in (("orange", -5.4, -3.6, 1.5), ("navy", -3.3, -0.6, 1.5)):
            x = side * 1.252
            m.quad((x, lo + 0.06, za), (x, lo + 0.06, zb), (x, hi - 0.04, zb + lean), (x, hi - 0.04, za + lean), *("cargo", modern.flat(tag)), out=V(side, 0, 0))
        block(m, (side * 1.19, y1 - 0.11, mid), (0.12, 0.2, T_REAR - T_FRONT), "alloy", r=0.04, lod=lod)
        block(m, (side * 1.19, y0 + 0.06, mid), (0.11, 0.13, T_REAR - T_FRONT), "gunmetal", r=0.02, lod=lod)
        for z in (T_FRONT + 0.06, T_REAR - 0.06):
            block(m, (side * 1.19, (y0 + y1) / 2, z), (0.12, y1 - y0, 0.12), "alloy", r=0.03, lod=lod)
    m.box((0, (y0 + y1) / 2 - 0.05, T_FRONT + 0.05), (2.4, y1 - y0 - 0.1, 0.05), *white)
    m.box((0, y1 - 0.04, mid), (2.34, 0.05, T_REAR - T_FRONT - 0.1), *white)
    m.box((0, y0 + 0.02, mid), (2.34, 0.06, z1 - z0), "trim", sw("chassis"))
    m.box((0, (y0 + y1) / 2 - 0.05, T_REAR - 0.08), (2.34, y1 - y0 - 0.14, 0.04), *white)
    for x in (-0.7, -0.25, 0.25, 0.7):
        m.tube([(x, y0 + 0.1, T_REAR - 0.04), (x, y1 - 0.15, T_REAR - 0.04)], 0.018, 5 if lod == 0 else 3, *look("alloy"), caps=False)
    m.box((0, (y0 + y1) / 2, T_REAR - 0.055), (0.02, y1 - y0 - 0.2, 0.02), *look("gloss"))
    return m


def flatbed(lod):
    """A flat deck with a 40 ft box twist-locked on it."""
    m = Mesh()
    deck = 1.40
    y0, y1 = 1.44, 3.9
    z0, z1 = -9.6, 2.56
    box = ("cargo", sw("red"))
    mid = (T_FRONT + T_REAR) / 2
    if lod == 2:
        m.box((0, (y0 + y1) / 2, (z0 + z1) / 2), (2.44, y1 - y0, z1 - z0), *box)
        m.box((0, 1.25, mid), (2.5, 0.22, T_REAR - T_FRONT), "cargo", sw("black"))
        return m
    trailer_gear(m, lod, 5)
    block(m, (0, deck - 0.03, mid), (2.36, 0.05, T_REAR - T_FRONT - 0.04), "gunmetal")
    for side in (1, -1):
        block(m, (side * 1.20, deck - 0.09, mid), (0.1, 0.17, T_REAR - T_FRONT), "gloss", r=0.02, lod=lod)
    for z in (T_FRONT + 0.05, T_REAR - 0.05):
        block(m, (0, deck - 0.09, z), (2.4, 0.17, 0.1), "gloss")
    ribs = 34 if lod == 0 else 9
    w, lo, hi = 1.195, y0 + 0.1, y1 - 0.1
    for side in (1, -1):
        pts = []
        pitch = (z1 - z0 - 0.2) / ribs
        for i in range(ribs):
            a = z0 + 0.1 + i * pitch
            pts += [(a, 0.0), (a + pitch * 0.35, 0.0), (a + pitch * 0.5, -0.032), (a + pitch * 0.85, -0.032)]
        pts.append((z1 - 0.1, 0.0))
        for (za, da), (zb, db) in zip(pts, pts[1:]):
            m.quad((side * (w + da), lo, za), (side * (w + db), lo, zb), (side * (w + db), hi, zb), (side * (w + da), hi, za), *box,
                   out=V(side, 0, (da - db) * side))
        for y in (y0 + 0.06, y1 - 0.06):
            block(m, (side * 1.185, y, (z0 + z1) / 2), (0.11, 0.12, z1 - z0), "red", r=0.015, lod=lod)
        for z in (z0 + 0.06, z1 - 0.06):
            block(m, (side * 1.18, (y0 + y1) / 2, z), (0.12, y1 - y0, 0.12), "red", r=0.015, lod=lod)
            if lod == 0:
                for y in (y0 + 0.05, y1 - 0.05):
                    block(m, (side * 1.195, y, z), (0.135, 0.1, 0.135), "rust")
        if lod == 0:
            x = side * 1.205
            sign = (atlas.SIGNS[0], atlas.SIGNS[1] + 140, atlas.SIGNS[2], 80)
            block(m, (side * 1.2, 2.85, -3.7), (0.008, 0.66, 4.6), "white")
            x = side * 1.208
            m.quad((x, 2.6, -5.9), (x, 2.6, -1.5), (x, 3.1, -1.5), (x, 3.1, -5.9), "trim",
                   lambda p, cc, nn, side=side: region(sign, (-1.5 - p.z) / 4.4 if side > 0 else (p.z + 5.9) / 4.4, (3.1 - p.y) / 0.5), out=V(side, 0, 0))
    for y in (y0 + 0.06, y1 - 0.06):
        for z in (z0 + 0.06, z1 - 0.06):
            m.box((0, y, z), (2.3, 0.11, 0.11), *box)
    m.box((0, (lo + hi) / 2, z0 + 0.05), (2.36, hi - lo, 0.04), *box)
    m.box((0, y1 - 0.07, (z0 + z1) / 2), (2.34, 0.06, z1 - z0 - 0.1), *box)
    m.box((0, (lo + hi) / 2, z1 - 0.09), (2.32, hi - lo, 0.04), *box)
    for x in (-0.82, -0.34, 0.34, 0.82):
        m.tube([(x, y0 + 0.08, z1 - 0.045), (x, y1 - 0.08, z1 - 0.045)], 0.02, 6 if lod == 0 else 3, *look("alloy"), caps=False)
    m.box((0, (lo + hi) / 2, z1 - 0.062), (0.022, hi - lo, 0.02), *look("gloss"))
    return m


def refrigerated(lod):
    """Insulated cold chain trailer with a recessed condenser inside the kingpin envelope."""
    m = Mesh()
    front, rear = T_FRONT + .34, T_REAR - .08
    mid, span = (front + rear) / 2, rear - front
    m.box((0, 2.63, mid), (2.436, 2.54, span), "cargo", sw("white"))
    m.box((0, 2.97, T_FRONT + .17), (1.64, 1.58, .34), "trim", sw("white"))
    if lod == 2:
        m.box((0, 1.2, -3.6), (1.2, .25, 12), "trim", sw("chassis"))
        return m
    trailer_gear(m, lod, 4)
    block(m, (0, 3.32, T_FRONT), (1.41, .6, .025), "gloss")
    for side in (-1, 1):
        x = side * 1.225
        for y in (1.42, 3.84):
            block(m, (x, y, mid), (.05, .12, span), "alloy")
        for z in (front + .055, rear - .055):
            block(m, (x, 2.63, z), (.05, 2.36, .11), "alloy")
        for tag, y, height in (("cyan", 1.94, .12), ("navy", 1.71, .27)):
            m.box((side * 1.22, y, mid), (.006, height, span - .18), "cargo", modern.flat(tag))
        if lod == 0:
            painted_name(m, side, "LAKE FRESH", mid, 2.88, .67, "navy")
            for i in range(12):
                block(m, (side * 1.25, 1.42, front + .46 + .99*i), (.006, .052, .31), "orange")
            for y in (1.62, 2.28, 2.99, 3.65):
                block(m, (side * 1.075, y, rear + .022), (.26, .074, .044), "alloy")
        for x in (.26, .84):
            m.tube([(side*x, 1.43, rear+.04), (side*x, 3.84, rear+.04)], .021, 6, *look("alloy"))
            block(m, (side*(x-.091), 1.96, rear+.061), (.21, .046, .024), "gunmetal")
    block(m, (0, 2.63, rear+.006), (.026, 2.49, .016), "gloss")
    if lod == 0:
        for i in range(10):
            block(m, (0, 3.06+i*.057, T_FRONT-.012), (1.35, .018, .022), "gunmetal")
        block(m, (0, 2.53, T_FRONT), (1.18, .21, .03), "gunmetal")
    return m




def covered(lod):
    """A flat deck stacked with sacks under one canvas, roped down to the rails as it is done on the A104."""
    m = Mesh()
    deck, crown = 1.40, 3.78
    mid = (T_FRONT + T_REAR) / 2
    z0, z1 = T_FRONT + 0.14, T_REAR - 0.14
    ropes = 12
    pitch = (z1 - z0) / ropes
    canvas, sisal = ("cargo", sw("canvas")), ("cargo", sw("sisal"))

    def ring_at(z, around):
        """The canvas across the load at z: from the left rail over the top to the right one."""
        between = abs(math.sin(math.pi * (z - z0) / pitch))
        end = max(0.0, 1.0 - min(z - z0, z1 - z) / 0.55)
        # the stack is highest behind the cab and settles towards the tail
        top = crown - 0.10 - 0.16 * modern_ease((z - z0) / (z1 - z0)) + 0.05 * math.sin(z * 2.3) - 0.34 * end * end
        pts = []
        for k in range(around + 1):
            a = math.pi * k / around
            c, s = math.cos(a), math.sin(a)
            x = math.copysign(abs(c) ** 0.34, c) * 1.165
            y = deck - 0.02 + (top - deck) * abs(s) ** 0.36
            # sacks show as bulges, and every rope draws the cloth in
            sack = 0.022 * math.sin(z * 9.7 + k * 1.9) * math.sin(k * 2.1 + z * 3.1)
            swell = 0.052 * between + sack
            low = min(1.0, max(0.0, (y - deck) / 0.5))
            pts.append(V(x + math.copysign(swell * low, c) * (abs(c) > 0.2), y + swell * 0.8 * s * low, z))
        return pts

    if lod == 2:
        rows = [ring_at(z, 6) for z in (z0, z0 + 0.6, mid, z1 - 0.6, z1)]
        m.rings(rows, *canvas)
        m.box((0, 1.25, mid), (2.5, 0.22, T_REAR - T_FRONT), "cargo", sw("black"))
        return m
    trailer_gear(m, lod, 7)
    block(m, (0, deck - 0.03, mid), (2.36, 0.05, T_REAR - T_FRONT - 0.04), "gunmetal")
    for side in (1, -1):
        block(m, (side * 1.20, deck - 0.09, mid), (0.1, 0.17, T_REAR - T_FRONT), "gloss", r=0.02, lod=lod)
    for z in (T_FRONT + 0.05, T_REAR - 0.05):
        block(m, (0, deck - 0.09, z), (2.4, 0.17, 0.1), "gloss")
    around = 26 if lod == 0 else 10
    per = 5 if lod == 0 else 2
    m.rings([ring_at(z0 + pitch * i / per, around) for i in range(ropes * per + 1)], *canvas)
    if lod == 0:
        for i in range(1, ropes):
            # over the top, and at each end down to a hook under the rail
            z = z0 + pitch * i
            line = [p + V(math.copysign(0.012, p.x) if abs(p.x) > 1.0 else 0.0, 0.012, 0) for p in ring_at(z, 26)]
            line = [V(1.262, deck - 0.12, z), V(1.262, deck + 0.02, z)] + line[2:-2] + [V(-1.262, deck + 0.02, z), V(-1.262, deck - 0.12, z)]
            m.tube(line, 0.011, 5, *sisal)
        for side in (1, -1):
            # the second rope, laced to and fro between the hem's eyelets and the rail
            row = []
            for i in range(ropes * 2 + 1):
                z = z0 + pitch * i / 2
                at = ring_at(z, 26)
                p = at[3] if side > 0 else at[-4]
                row.append(V(p.x + side * 0.016, p.y, z) if i % 2 else V(side * 1.262, deck - 0.10, z))
            m.tube(row, 0.009, 4, *sisal)
            for i in range(ropes + 1):
                block(m, (side * 1.262, deck - 0.12, z0 + pitch * i), (0.03, 0.05, 0.04), "alloy")
        # the end of the canvas, folded over like a parcel and tied across the tail
        tail = ring_at(z1, 26)
        for y in (deck + 0.45, deck + 1.15):
            m.tube([V(-1.14, y, z1 + 0.012), V(-0.4, y - 0.05, z1 + 0.03), V(0.4, y - 0.05, z1 + 0.03), V(1.14, y, z1 + 0.012)], 0.011, 5, *sisal)
        high = max(p.y for p in tail)
        for side in (1, -1):
            m.quad((side * 1.12, deck + 0.05, z1 + 0.008), (side * 0.10, deck + 0.05, z1 + 0.020), (side * 0.62, high - 0.25, z1 + 0.020), (side * 1.08, high - 0.25, z1 + 0.008), *canvas, out=V(0, 0, 1))
    return m


def modern_ease(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3.0 - 2.0 * t)


VEHICLES = {
    "trailer_cold": (refrigerated, trailer_meta(20500, 3.90)),
    "tractor_kifaru": (kifaru, tractor_meta(KIFARU, 3.90, "truck", 8900)),
    "tractor_nyati": (nyati, tractor_meta(NYATI, 3.82, "truck", 8600)),
    "trailer_curtain": (curtain, trailer_meta(19000, 3.90)),
    "trailer_flat": (flatbed, trailer_meta(22000, 3.90)),
    "trailer_covered": (covered, trailer_meta(23000, 3.80)),
}


# ---------------------------------------------------------------- medium box truck and 8x4 tipper

def rigid_cab(m, spec, lod, index, lift=0.0):
    """A modern cab-over day cab; lift raises the lamps and bumper of the taller heavy chassis."""
    b = Body(spec, lod)

    def style(zl, zh, k):
        if k <= 1:
            return "under"
        if k <= 2:
            return "lower"
        if k in (7, 8):
            for a, _, _, d in spec["windows"]:
                if a < zl < d:
                    return "glass"
        return "paint"

    def cap(front, k, across):
        return "lower" if k <= 2 else "paint"

    b.build(m, style, cap)
    z0 = spec["z0"]
    y = spec["sill"][-1][1]
    if lod == 2:
        b.emit()
        corners = [b.surface("front", x, yy, 0.03)[0] for x, yy in ((-0.9, 1.9 + lift), (0.9, 1.9 + lift), (0.88, 2.5 + lift), (-0.88, 2.5 + lift))]
        m.quad(*corners, "trim", sw("window"), out=V(0, 0, -1))
        return b
    # Flat pressed header with a shallow visor above the windscreen.
    block(m, (0, 2.657 + lift, z0 + .113), (2.16, .052, .162), "gunmetal", r=.013, lod=lod)
    screen(b, [(px, py + lift) for px, py in ((-0.98, 1.84), (0.98, 1.84), (1.0, 1.92), (0.95, 2.52), (0.88, 2.60), (-0.88, 2.60), (-0.95, 2.52), (-1.0, 1.92))])
    screen_band(b, [(px, py + lift) for px, py in ((-0.98, 1.84), (0.98, 1.84), (1.0, 1.92), (0.95, 2.52), (0.88, 2.60), (-0.88, 2.60), (-0.95, 2.52), (-1.0, 1.92))])
    grille(b, ([(-0.72, 1.62 + lift), (0.72, 1.62 + lift)], [(-0.60, 1.20 + lift), (0.60, 1.20 + lift)]),
           ((1.51 + lift, -0.64, 0.64, -0.015), (1.36 + lift, -0.60, 0.60, -0.01)), 1.47 + lift)
    b.lamp("front", [(0.66, 1.16 + lift), (0.84, 1.19 + lift), (1.00, 1.25 + lift)], [(0.68, 1.02 + lift), (0.84, 1.03 + lift), (0.99, 1.07 + lift)],
           "light_front", guides=((0.16, 0.028, "drl"), (0.64, 0.045, "main")))
    b.band("front", [(0.70, 0.98 + lift), (0.98, 1.02 + lift)], [(0.70, 0.93 + lift), (0.97, 0.97 + lift)], "turn", 0.008)
    if lod == 0:
        modern.emblem(b, "front", "kifaru", 0.0, 1.73 + lift, 0.16, 0.016)
    # bumper and steps
    by = 0.74 + lift
    path = [(-1.14, z0 + 0.45), (-1.13, z0 + 0.12), (-0.9, z0 - 0.02), (-0.4, z0 - 0.08), (0.4, z0 - 0.08), (0.9, z0 - 0.02), (1.13, z0 + 0.12), (1.14, z0 + 0.45)]
    slab(m, [[(x * 0.9, by - 0.18, z + 0.14), (x, by - 0.16, z), (x * 1.01, by, z - 0.03), (x, by + 0.15, z), (x * 0.9, by + 0.16, z + 0.14)] for x, z in path], "gunmetal")
    parts.plate(m, (0, by, z0 - 0.125), -1, index, False)
    for side in (1, -1):
        block(m, (side * 1.02, by - 0.20, z0 + 0.85), (0.3, 0.07, 0.34), "gunmetal", r=0.02, lod=lod)
        if lod == 0:
            # Keep the rain rail level above the door.
            b.line("side", [(z0 + .26, 2.795 + lift), (spec["z1"] - .13, 2.795 + lift)],
                   .018, "gunmetal", .005, sides=(side,))
        base, _ = b.hit("side", z0 + 0.22, 2.0 + lift, side)
        head = V(side * 1.36, 2.22 + lift, z0 + 0.08)
        for dy in (-0.26, 0.32):
            m.tube([V(base.x, 2.05 + lift + dy, z0 + 0.25), head + V(-side * 0.04, dy * 0.6, 0)], 0.02, 5 if lod == 0 else 3, *look("gloss"), caps=False)
        modern.pod(m, head, (0.16, 0.46, 0.12), "gloss", lod)
    if lod == 0:
        z1 = spec["z1"]
        b.line("side", [(z0 + 0.34, 1.12 + lift), (z0 + 0.34, 1.80 + lift), (z0 + 0.55, 2.60 + lift), (z1 - 0.30, 2.60 + lift), (z1 - 0.30, 1.05 + lift), (z0 + 0.34, 1.12 + lift)], 0.012)
        b.line("side", [(z1 - 0.62, 1.68 + lift), (z1 - 0.44, 1.68 + lift)], 0.045, "gloss", 0.008)
        for x0, x1 in ((0.8, 0.12), (-0.05, -0.75)):
            modern.wiper(b, m, x0, 1.90 + lift, x1, 2.14 + lift)
        b.inner(m, z0 + 0.60, z1 - 0.1, gap=0.09, step=0.6)
        block(m, (0, 1.72 + lift, z0 + 0.45), (2.0, 0.18, 0.4), "interior", r=0.07)
        parts.driver(m, (0.55, 1.55 + lift, z0 + 0.95), 40 + index)
        for x in (-0.66, -0.33, 0.0, 0.33, 0.66):
            p, _ = b.hit("front", x, 2.76 + lift)
            block(m, (x, 2.76 + lift, p.z - 0.005), (0.09, 0.028, 0.025), "drl" if abs(x) == 0.66 else "gunmetal", r=0.008)
    b.emit()
    return b


def day_cab(z0, z1, lift):
    return dict(
        z0=z0, z1=z1, half_width=1.18, roof=2.98 + lift, pivot=1.9 + lift,
        top=[(z0, 2.955 + lift), (z0 + 0.12, 2.973 + lift), (z0 + 0.42, 2.98 + lift), (z1, 2.98 + lift)],
        gtop=2.55 + lift, belt=[(z0, 1.78 + lift), (z1, 1.80 + lift)],
        sill=[(z0, 0.88 + lift), (z0 + 0.35, 0.82 + lift), (z1, 0.82 + lift)],
        width=[(z0, 1.167), (z0 + 0.2, 1.18), (z1, 1.175)], roof_width=[(z0, 1.126), (z0 + 0.24, 1.138), (z1, 1.138)],
        windows=[(z0 + 0.42, z0 + 0.55, z1 - 0.44, z1 - 0.40)],
        face_front=[(0.8 + lift, 0.04), (1.2 + lift, 0.0), (1.75 + lift, 0.018), (2.62 + lift, 0.137), (3.0 + lift, 0.18)], front_reach=0.6,
        bow=(0.032, 0.0), end_round=(0.075, 0.05), side_round=0.054, top_round=0.048, crown=0.009, tumble=0.031, shoulder=0.084,
        step=0.45, gap_min=0.1, end_crease=0.93, cap_creases=(7, 9, 10),
        creases={1: .6, 3: .55, 5: .7, 6: .75, 7: .75, 9: .74, 10: .94, 11: .90},
    )


def rigid_running_gear(m, lod, axles, z_end, index, frame_y=0.95):
    """Frame, mudguards, tank, side guards and tail lamps of a rigid truck."""
    z0 = axles[0] - 0.7
    chassis(m, 0.45, frame_y, z0, z_end - 0.1, lod, 5)
    for side in (1, -1):
        for z in axles[1:] if len(axles) < 4 else axles[2:]:
            mudguard(m, side * 0.95, 0.56, z, 0.52, 0.60, lod, *look("gloss"))
        flap(m, side * 0.93, 0.62, z_end - 0.14, 0.56, 0.56)
    mid = (axles[0] + axles[-1]) / 2 - (0.0 if len(axles) < 4 else 0.0)
    a = axles[0] + 0.75 if len(axles) < 4 else axles[1] + 0.72
    z = a + 0.6
    cylinder_x(m, (0.88, 0.74, z), 0.23, 0.66, 14 if lod == 0 else 8, *look("alloy"), axis="z")
    block(m, (-0.86, 0.74, z), (0.42, 0.44, 0.8), "gunmetal", r=0.05, lod=lod)
    block(m, (0, 0.88, z_end - 0.08), (2.2, 0.16, 0.09), "gloss", r=0.03, lod=lod)
    tail_cluster(m, lod, 0.98, 0.88, z_end - 0.02, 0.42)
    parts.plate(m, (0, 0.66, z_end - 0.01), 1, index, True, 0.46)


BOX_CAB = day_cab(-3.55, -1.62, 0.0)


# three made-up hauliers: name, then two slanted bands (colour, z from, z to) and the lettering colour
HAULIERS = (
    ("GREEN VALLEY FRESH", (("lime", 2.45, 2.95), ("navy", 2.15, 2.32)), "navy"),
    ("BEBA SALAMA", (("orange", 2.35, 2.95), ("magenta", 2.05, 2.22)), "navy"),
    ("RIFT PARCEL", (("navy", 1.9, 2.5), ("cyan", 2.65, 2.9)), "magenta"),
)


def painted_name(m, side, words, z, y, height, tag):
    """Solid stroke lettering on the flat flank of a box, reading left to right from outside."""
    unit = height / 6.0
    total = (len(words) * 5.6 - 1.6) * unit
    mat, tex = "trim", modern.flat(tag)
    run = -side
    start = -total / 2
    x = side * 1.222
    for ch in words:
        for stroke in atlas.GLYPHS.get(ch, "").split("|") if ch != " " else []:
            pts = [(z + run * (start + float(a) * unit + (6 - float(b)) * unit * 0.2), y + height / 2 - float(b) * unit)
                   for a, b in (part.split(",") for part in stroke.split())]
            for (az, ay), (bz, by) in zip(pts, pts[1:]):
                d = math.hypot(bz - az, by - ay) or 1.0
                uz, uy = (bz - az) / d * height * 0.09, (by - ay) / d * height * 0.09
                m.quad((x, ay - uy + uz, az - uz - uy), (x, by + uy + uz, bz + uz - uy), (x, by + uy - uz, bz + uz + uy),
                       (x, ay - uy - uz, az - uz + uy), mat, tex, out=V(side, 0, 0))
        start += 5.6 * unit


def fleet_detail(m, b, design):
    """Details within a few metres of the driver, fitted after the base skin."""
    trim = ("gunmetal", "gloss", "alloy")[design]
    # Raised intake blades and a radiator visible in the gaps.
    for y, half in ((1.302, .598), (1.45, .63), (1.577, .656)):
        for side in (-1, 1):
            p, _ = b.hit("front", side*half*.5, y)
            block(m, (side*half*.5, y, p.z-.033), (half, .026, .049), trim, pitch=.23)
    for i in range(-7, 8):
        x = i*.076
        p, _ = b.hit("front", x, 1.417)
        block(m, (x, 1.417, p.z-.009), (.013, .347, .012), "gunmetal")
    for side in (-1, 1):
        # Two recessed reflector bowls inside the existing headlight bezel.
        for x, y, r in ((.758, 1.094, .054), (.902, 1.129, .062)):
            p, n = b.hit("front", side*x, y)
            for offset, depth, size, material in ((.017, .009, r, "gloss"), (.026, .005, r*.83, "alloy"),
                                                   (.031, .004, r*.67, "gunmetal"), (.035, .004, r*.47, "light_front")):
                m.tube([p + n*offset, p + n*(offset+depth)], size, 12, *look(material))
        # Lip around the tyre, step tread and door pull.
        edge = []
        for i in range(13):
            a = math.radians(12 + i*13)
            edge.append([(side*x, .52 + r*math.sin(a), -2.2 + r*math.cos(a))
                         for x, r in ((1.083, .567), (1.183, .567), (1.19, .608), (1.14, .624))])
        slab(m, edge, "gunmetal")
        for level in (.536, .674):
            block(m, (side*1.083, level, -2.868), (.23, .038, .292), "gunmetal")
            block(m, (side*1.198, level+.01, -2.868), (.015, .023, .266), "alloy")
        block(m, (side*1.167, 1.679, -2.148), (.045,.023,.154), trim)
        for dz in (-.84,.94):
            block(m, (side*1.08, .722, .5+dz), (.056,.625,.059), "gunmetal")
        for z in (-.43, .21, .86, 1.47):
            block(m, (side*1.151, .666, z), (.014,.046,.126), "orange")
        for y in (1.604, 2.202, 2.806, 3.154):
            block(m, (side*1.108, y, 3.626), (.126,.068,.037), "alloy")
        block(m, (side*1.16, 2.253, 3.624), (.034,1.954,.038), "gunmetal")
        pressed_panels(m, b, side, -2.94, -2.08, 1.384, trim)
        # Coach line below the shoulder of the door on the two higher trims.
        if design:
            for y, tag in ((1.54, "navy"), (1.49, "orange" if design == 1 else "cyan")):
                p, _ = b.hit("side", -2.52, y, side)
                block(m, (p.x+side*.009, y, -2.52), (.013, .035, .942), tag)


def box_truck(lod, design=0):
    m = Mesh()
    name, bands, ink = HAULIERS[design]
    cab = rigid_cab(m, BOX_CAB, lod, 5)
    if lod == 0:
        fleet_detail(m, cab, design)
    z0, z1, y0, y1 = -1.45, 3.60, 1.18, 3.30
    mid = (z0 + z1) / 2
    white = ("trim", sw("white"))
    if lod == 2:
        m.box((0, (y0 + y1) / 2, mid), (2.45, y1 - y0, z1 - z0), *white)
        m.box((0, 0.95, 0.4), (1.0, 0.3, 6.0), "trim", sw("chassis"))
        return m
    # a smooth insulated body with alloy edges, our own livery and a roll-up door
    m.box((0, (y0 + y1) / 2, mid), (2.42, y1 - y0, z1 - z0), *white)
    for side in (1, -1):
        for y in (y0 + 0.04, y1 - 0.04):
            block(m, (side * 1.20, y, mid), (0.07, 0.10, z1 - z0 + 0.03), "alloy", r=0.02, lod=lod)
        for z in (z0 + 0.02, z1 - 0.02):
            block(m, (side * 1.20, (y0 + y1) / 2, z), (0.07, y1 - y0, 0.07), "alloy", r=0.02, lod=lod)
        for tag, a, c in bands:
            lean = 0.55
            x = side * 1.216
            m.quad((x, y0 + 0.14, a), (x, y0 + 0.14, c), (x, y1 - 0.12, c + lean), (x, y1 - 0.12, a + lean), "trim", modern.flat(tag), out=V(side, 0, 0))
        if lod == 0:
            painted_name(m, side, name, 0.35, (y0 + y1) / 2 + 0.1, 0.19 if len(name) > 13 else 0.28, ink)
            for i in range(9):
                block(m, (side * 1.215, y0 - 0.06, z0 + 0.35 + i * 0.55), (0.02, 0.05, 0.11), "orange")
        block(m, (side * 1.12, 0.66, 0.5), (0.05, 0.1, 2.0), "alloy")
        block(m, (side * 1.12, 0.45, 0.5), (0.05, 0.1, 2.0), "alloy")
    if lod == 0:
        for i in range(10):
            block(m, (0, y0 + 0.2 + i * 0.19, z1 + 0.012), (2.2, 0.008, 0.008), "gunmetal")
        block(m, (0, y0 + 0.14, z1 + 0.02), (0.3, 0.06, 0.03), "gloss", r=0.01)
    rigid_running_gear(m, lod, (-2.20, 2.20), 3.66, 5)
    return m


TIP_CAB = day_cab(-4.12, -2.12, 0.22)
TIP_AXLES = (-2.95, -1.50, 2.25, 3.65)


def tipper(lod):
    m = Mesh()
    rigid_cab(m, TIP_CAB, lod, 6, 0.22)
    z0, z1 = -1.80, 4.55
    orange = ("trim", modern.flat("orange"))
    # the steel body: sloped front, ribbed sides, heavy top rail and a load of murram
    prof = [(1.14, 1.38), (1.23, 1.55), (1.25, 2.72)]
    for side in (1, -1):
        for (xa, ya), (xb, yb) in zip(prof, prof[1:]):
            m.quad((side * xa, ya, z0 + 0.1), (side * xa, ya, z1), (side * xb, yb, z1), (side * xb, yb, z0), *orange, out=V(side, 0, 0))
        m.quad((side * 1.19, 2.72, z0), (side * 1.19, 2.72, z1), (side * 1.13, 1.55, z1), (side * 1.13, 1.55, z0 + 0.1), "trim", sw("rust"), out=V(-side, 0.2, 0))
        block(m, (side * 1.225, 2.74, (z0 + z1) / 2), (0.1, 0.1, z1 - z0 + 0.04), "gunmetal", r=0.025, lod=lod)
        if lod < 2:
            for i in range(6 if lod == 0 else 3):
                z = z0 + 0.45 + i * (1.08 if lod == 0 else 2.6)
                block(m, (side * 1.262, 2.12, z), (0.05, 1.12, 0.10), "orange", r=0.015, lod=lod)
    for z, facing in ((z0, -1), (z1, 1)):
        low = 1.38
        m.quad((-1.25, 2.74, z), (1.25, 2.74, z), (1.14, low, z + (0.1 if facing < 0 else 0)), (-1.14, low, z + (0.1 if facing < 0 else 0)), *orange, out=V(0, 0, facing))
    m.quad((-1.14, 1.40, z0 + 0.1), (1.14, 1.40, z0 + 0.1), (1.14, 1.40, z1), (-1.14, 1.40, z1), "trim", sw("chassis"), out=V(0, -1, 0))
    # the cab guard reaching forward from the headboard
    block(m, (0, 2.84, z0 + 0.0), (2.3, 0.2, 0.10), "orange", r=0.03, lod=lod)
    m.ball((0, 2.36, 1.4), (1.12, 0.55, 2.9), 14 if lod == 0 else 8, 6 if lod == 0 else 4, "trim", sw("rust"), lumps=0.12 if lod == 0 else 0.0, seed=11, flat=0.4)
    if lod == 2:
        m.box((0, 0.95, 0.4), (1.0, 0.3, 7.5), "trim", sw("chassis"))
        return m
    rigid_running_gear(m, lod, TIP_AXLES, 4.62, 6, 1.02)
    block(m, (0, 1.24, 1.2), (1.1, 0.22, 5.4), "black")
    for side in (1, -1):
        m.tube([(side * 0.7, 1.05, -1.55), (side * 0.5, 2.3, -1.72)], 0.07, 8 if lod == 0 else 4, *look("alloy"))
    return m


def rigid_meta(length, height, mass, spec, lamp_y, axles, names, duals, exhaust):
    wheels = []
    for name, z, dual in zip(names, axles, duals):
        wheels += [dict(w, style="fleet" if spec is BOX_CAB else "truck") for w in pair(name, z, 2.14 if dual else 2.10, 0.52, 0.26 if dual else 0.275, 0.34, dual)]
    half = (sum(z for n, z in zip(names, axles) if n.startswith("R")) / sum(n.startswith("R") for n in names) - axles[0]) / 2
    return dict(length=length, width=2.50, height=height, wheelbase=half * 2, track=2.10, wheel_radius=0.52, mass=mass,
                axles=list(axles), wheels=wheels, headlights=[[-0.84, lamp_y, spec["z0"]], [0.84, lamp_y, spec["z0"]]], exhaust=exhaust, glass=0.82)


def box_beba(lod):
    return box_truck(lod, 1)


def box_rift(lod):
    return box_truck(lod, 2)


for _kind, _make in (("box_truck_beba", box_beba), ("box_truck_rift", box_rift)):
    VEHICLES[_kind] = (_make, rigid_meta(7.30, 3.30, 9000, BOX_CAB, 1.10, (-2.20, 2.20), ("F", "R"), (False, True), [-0.9, 0.5, 0.4]))
VEHICLES["box_truck"] = (box_truck, rigid_meta(7.30, 3.30, 9000, BOX_CAB, 1.10, (-2.20, 2.20), ("F", "R"), (False, True), [-0.9, 0.5, 0.4]))
VEHICLES["tipper"] = (tipper, rigid_meta(8.85, 3.20, 14000, TIP_CAB, 1.32, TIP_AXLES, ("F", "F2", "R", "R2"), (False, False, True, True), [-0.9, 0.55, 0.2]))
