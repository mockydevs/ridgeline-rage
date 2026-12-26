"""Gives a close player body its driver's door: cut from the finished body along the shut lines, with
thickness, a card inside, and an opening with its frame, seal and sill behind it, and seats and a
dash to be seen through it. Used by duara.py.
"""
import math

import bpy
from mathutils import Vector

import door
import export
import modern
import modern_cars as cars
from kit import Mesh, V, sw, table
from modern import flat, look, swatch

PAINT = look("paint")
RUBBER = ("trim", flat("gloss"))


def build(name, cfg):
    """(body mesh, door mesh, hinge, handle, how many faces of each were cut from the skin)"""
    held = {"wipers": Mesh(), "mirrors": Mesh(), "skin": None}
    was = cars.interior, modern.car_mirror, modern.wiper, modern.Body.emit

    def emit(body):
        start = len(body.mesh.faces)
        was[3](body)
        held["skin"] = (start, len(body.mesh.faces))

    cars.interior = lambda m, b, c: None
    modern.car_mirror = lambda m, b, z, y, lod, tag="paint": was[1](held["mirrors"], b, z, y, lod, tag)
    modern.wiper = lambda b, m, *args, **named: was[2](b, held["wipers"], *args, **named)
    modern.Body.emit = emit
    if "mirror_fn" in cfg:
        own = cfg["mirror_fn"]
        cfg = dict(cfg, mirror_fn=lambda m, b, z, y, lod, tag="paint": own(held["mirrors"], b, z, y, lod, tag))
    try:
        whole, b = cars.car(0, cfg)
    finally:
        cars.interior, modern.car_mirror, modern.wiper, modern.Body.emit = was
    ring = door.outline(name, b)

    def on_the_side(points):
        at = sum(points, V(0, 0, 0)) / len(points)
        if at.x < 0.3:
            return False
        x = door.side_x(b.tree, at.y, at.z)
        return x is not None and at.x >= x - 0.05

    stays, goes = door.split(whole, ring, on_the_side)
    skin = Mesh()
    skin.verts = whole.verts
    skin.faces = whole.faces[held["skin"][0]:held["skin"][1]]
    _, panel = door.split(skin, ring, on_the_side)
    cut = (len(stays.faces), len(goes.faces))

    # which way is out, at every point of the door's skin
    out = [V(0, 0, 0) for _ in panel.verts]
    for idx, _, _ in panel.faces:
        p = [panel.verts[i] for i in idx]
        n = (p[1] - p[0]).cross(p[2] - p[0])
        for i in idx:
            out[i] += n
    out = [n.normalized() for n in out]

    # A body with gaps and recesses cut into it has edges inside the door too: only those along the
    # door's own outline get walls and jambs.
    near = cfg.get("door_edge")

    def outer_edge(p, q):
        return near is None or all(off_ring(ring, v) < near for v in (p, q))

    lining(goes, panel, out, cfg, outer_edge)
    frame(stays, panel, out, ring, name, b, outer_edge, cfg.get("door_depth"))
    hinge = door.hinge(name, b)
    card(goes, name, cfg, b)
    if "leaf_fit" in cfg:
        # corners of this body's door that would catch on it as it swings
        goes.verts = [cfg["leaf_fit"](v) for v in goes.verts]
    shared = {}
    for idx, mat, uvs in held["mirrors"].faces:
        p = [held["mirrors"].verts[i] for i in idx]
        to = goes if sum(v.x for v in p) > 0 else stays
        if cfg.get("smooth_mirrors"):
            # keep the faces' shared points, or a round housing is lit as a many-sided one
            ids = []
            for i, v in zip(idx, p):
                if (i, to is goes) not in shared:
                    shared[i, to is goes] = to.v(v)
                ids.append(shared[i, to is goes])
        else:
            ids = [to.v(v) for v in p]
        to.faces.append((ids, mat, uvs))
    stays.add(held["wipers"])
    cabin(stays, b, cfg, ring, name)

    z, y = door.MODELS[name]["handle"]
    handle = V(door.side_x(b.tree, y, z) + 0.012, y, z)
    return stays, goes, hinge, handle, cut


def off_ring(ring, v):
    """How far a point is from the door's outline, seen from the side."""
    best = 9.0
    for a, b in zip(ring, ring[1:] + ring[:1]):
        dz, dy = b[0] - a[0], b[1] - a[1]
        t = max(0.0, min(1.0, ((v.z - a[0]) * dz + (v.y - a[1]) * dy) / (dz * dz + dy * dy or 1.0)))
        best = min(best, math.hypot(v.z - a[0] - dz * t, v.y - a[1] - dy * t))
    return best


def taper(most, back):
    """A thick door's depth, `back` metres behind its front edge: thin where it turns on the hinge."""
    return min(most, 0.030 + max(0.0, back - 0.08) * 0.30)


def lining(into, panel, out, cfg, outer_edge):
    """The inner side of the door's skin and glass, and the walls that make a solid of it."""
    glass, firm = [], []
    for face in panel.faces:
        (glass if face[1] == "glass" else firm).append(face)
    inner = flat("black")
    front = min(panel.verts[i].z for face in panel.faces for i in face[0])

    def deep(i):
        """A thicker door, where its table asks: thin at the window and towards the hinge."""
        if "door_depth" not in cfg:
            return 0.028
        p = panel.verts[i]
        most = cfg["door_depth"] if p.y < table(cfg["belt"], p.z) - 0.03 else 0.034
        return taper(most, p.z - front)

    def inward(i):
        """The skin's own normal for the first 28 mm; a thick door's rest goes straight across the car,
        so that the sides of a handle's recess cannot throw the lining out through the paint."""
        d = deep(i)
        if d <= 0.028:
            return out[i] * d
        return out[i] * 0.028 + V(math.copysign(d - 0.028, panel.verts[i].x), 0, 0)

    for face in panel.faces:
        idx, mat, uvs = face
        sheet = mat == "glass"
        ids = [into.v(panel.verts[i] - (out[i] * 0.004 if sheet else inward(i))) for i in idx][::-1]
        if sheet:
            into.faces.append((ids, mat, uvs[::-1]))
        else:
            into.faces.append((ids, "trim", [inner(None, None, None)] * len(ids)))
    outline = {(min(a, b), max(a, b)) for a, b in door.edges_once(panel, panel.faces)}
    for a, b in door.edges_once(panel, firm):
        p, q = panel.verts[a], panel.verts[b]
        # the foot of a window in the door is an edge too, between glass and skin
        glazed = any(a in f[0] and b in f[0] for f in glass)
        if not glazed and not outer_edge(p, q):
            continue
        away = (q - p).cross(out[a] + out[b])
        mat, tex = PAINT if (min(a, b), max(a, b)) in outline else RUBBER
        into.quad(p, q, q - inward(b), p - inward(a), mat, tex, out=away)


def loop_of(edges):
    """The longest run of these edges, as vertex numbers."""
    after = dict(edges)
    best = []
    seen = set()
    for start in after:
        run = []
        at = start
        while at in after and at not in seen:
            seen.add(at)
            run.append(at)
            at = after[at]
        if len(run) > len(best):
            best = run
    return best


def frame(into, panel, out, ring, name, b, outer_edge, thick=None):
    """The opening in the body: jambs and sill in the body's paint, the rubber seal, a step plate."""
    edges = door.edges_once(panel, panel.faces)
    middle = V(0, sum(p[1] for p in ring) / len(ring), sum(p[0] for p in ring) / len(ring))
    # the jambs run straight in towards the cabin: following the skin's curve they fold over
    deep = V(-(thick + 0.02 if thick else 0.075), 0, 0)
    edges = [(a, c) for a, c in edges if outer_edge(panel.verts[a], panel.verts[c])]
    for a, c in edges:
        p, q = panel.verts[a], panel.verts[c]
        away = middle - (p + q) / 2
        away.x = 0.0
        mat, tex = PAINT
        into.quad(p, q, q + deep, p + deep, mat, tex, out=away)
    run = loop_of(edges)
    seal = []
    for i in run:
        p = panel.verts[i] + deep * 0.6
        toward = middle - p
        toward.x = 0.0
        p = p + toward.normalized() * 0.006
        if not seal or (p - seal[-1]).length > 0.04:
            seal.append(p)
    into.tube(seal + seal[:1], 0.016 if thick else 0.010, 6, *RUBBER, caps=False)
    spec = door.MODELS[name]
    foot = spec["foot"]
    z0, z1 = spec["front"] + 0.08, spec["rear"] - 0.06
    x = door.side_x(b.tree, foot + 0.03, (z0 + z1) / 2)
    into.box((x - 0.072, foot + 0.006, (z0 + z1) / 2), (0.06, 0.008, z1 - z0), "trim", flat("alloy"), r=0.003)
    for k in (-1, 1):
        into.box((x - 0.072 + 0.014 * k, foot + 0.012, (z0 + z1) / 2), (0.008, 0.006, z1 - z0 - 0.06), "trim",
                 flat("gunmetal"), r=0.002)


def card(into, name, cfg, b):
    """The door's trim inside, in the colours of the cabin's: a moulded panel with a top roll, a
    leather band, an armrest with its switches, the handle in its recess, a pocket and a speaker."""
    spec = door.MODELS[name]
    z0, z1, foot = spec["front"] + 0.10, spec["rear"] - 0.035, spec["foot"] + 0.05

    def belt(z):
        return table(cfg["belt"], z) - 0.02

    def at(z, y, deep=0.0):
        x = door.side_x(b.tree, y, z)
        thick = taper(cfg["door_depth"], z - spec["front"]) if "door_depth" in cfg else 0.028
        return V((x if x is not None else 0.86) - (thick + 0.016) - deep, y, z)

    nz, ny = 10, 8
    rows = []
    for j in range(ny + 1):
        v = j / ny
        row = []
        for i in range(nz + 1):
            z = z0 + (z1 - z0) * i / nz
            y = foot + (belt(z) - foot) * v
            # the panel stands proud in the middle and turns in at its edges
            swell = 0.018 * math.sin(math.pi * min(max(v, 0.06), 0.94)) * math.sin(math.pi * min(max(i / nz, 0.08), 0.92))
            row.append(at(z, y, swell))
        rows.append(row)
    for j in range(ny):
        tex = swatch("seat") if j in (5, 6) else swatch("interior")
        for i in range(nz):
            into.quad(rows[j][i], rows[j][i + 1], rows[j + 1][i + 1], rows[j + 1][i], "trim", tex, out=V(-1, 0, 0))
    edge = rows[0] + [r[-1] for r in rows[1:]] + rows[-1][::-1][1:] + [r[0] for r in rows[::-1][1:-1]]
    middle = at((z0 + z1) / 2, (foot + belt(0)) / 2)
    for p, q in zip(edge, edge[1:] + edge[:1]):
        into.quad(p, q, q + V(0.018, 0, 0), p + V(0.018, 0, 0), "trim", swatch("interior"), out=(p + q) / 2 - middle)
    mid, long = (z0 + z1) / 2, z1 - z0
    top = [at(z0 + long * i / 8, belt(z0 + long * i / 8) - 0.012, 0.012) for i in range(9)]
    into.tube(top, 0.016, 6, "trim", swatch("black"), caps=True)
    waist = belt(mid)
    rest = at(mid + 0.04, waist - 0.21, 0.035)
    into.box(tuple(rest), (0.07, 0.05, long * 0.62), "trim", swatch("black"), r=0.022, seg=1)
    into.box(tuple(rest + V(-0.005, 0.03, -long * 0.20)), (0.04, 0.014, 0.11), "trim", flat("gloss"))
    for k in range(3):
        into.box(tuple(rest + V(-0.006, 0.040, -long * 0.20 - 0.032 + 0.032 * k)), (0.022, 0.008, 0.022), "trim",
                 flat("gunmetal"))
    hold = at(mid + long * 0.18, waist - 0.11, 0.024)
    into.box(tuple(hold), (0.012, 0.05, 0.14), "trim", flat("gloss"))
    into.box(tuple(hold + V(-0.014, 0, 0)), (0.016, 0.018, 0.10), "trim", flat("alloy"), r=0.007, seg=1)
    low = waist - foot
    pocket = at(mid + 0.06, foot + low * 0.17, 0.026)
    into.box(tuple(pocket), (0.034, low * 0.22, long * 0.62), "trim", swatch("interior"), r=0.014, seg=1)
    into.box(tuple(pocket + V(-0.004, low * 0.115, 0)), (0.040, 0.012, long * 0.62), "trim", swatch("black"))
    round_ = at(z0 + 0.12, foot + low * 0.22, 0.030)
    radius = min(0.085, low * 0.19)
    circle = [round_ + V(0, math.sin(a) * radius, math.cos(a) * radius) for a in (2 * math.pi * i / 12 for i in range(13))]
    into.tube(circle, 0.008, 4, "trim", flat("gunmetal"), caps=False)
    disc = [into.v(p) for p in circle[:-1]]
    into.face(disc, "trim", swatch("black"), out=V(-1, 0, 0))


def cabin(into, b, cfg, ring, name):
    """What one sees through the opening: floor and lining, seats, dash, wheel and tunnel."""
    z0, z1 = cfg["cabin"]
    inside = Mesh()
    b.inner(inside, z0, z1, gap=0.06, step=cfg.get("lining_step", 0.22), roof_from=cfg["screen"][1] + 0.12 if cfg["screen"] else None)
    stays, _ = door.split(inside, ring, lambda pts: sum(p.x for p in pts) / len(pts) > 0.3)
    into.add(stays)
    wheel_x, hips, sit = cfg["people"][0][:3]
    leather, dark, plastic = swatch("seat"), swatch("black"), swatch("interior")

    fine = cfg.get("seat_seg", 3)

    def seat(x, y, z, width, headrests):
        into.box((x, y - 0.075, z - 0.03), (width * 0.74, 0.12, 0.47), "trim", leather, r=0.05, seg=fine)
        for side in (-1, 1):
            into.box((x + side * width * 0.42, y - 0.055, z - 0.03), (width * 0.17, 0.13, 0.48), "trim", leather, r=0.045, seg=fine)
        into.box((x, y - 0.17, z - 0.02), (width * 0.82, 0.09, 0.40), "trim", dark, r=0.02)
        into.box((x, y + 0.24, z + 0.20), (width * 0.70, 0.56, 0.11), "trim", leather, r=0.05, seg=fine, pitch=0.2)
        for side in (-1, 1):
            into.box((x + side * width * 0.41, y + 0.22, z + 0.185), (width * 0.16, 0.50, 0.14), "trim", leather, r=0.05,
                     seg=fine, pitch=0.2)
        for h in headrests:
            for side in (-1, 1):
                into.tube([V(x + h + side * 0.05, y + 0.50, z + 0.255), V(x + h + side * 0.05, y + 0.60, z + 0.275)],
                          0.008, cfg.get("rod_sides", 6), "trim", flat("alloy"), caps=False)
            into.box((x + h, y + 0.65, z + 0.285), (0.23, 0.15, 0.09), "trim", leather, r=0.042, seg=fine, pitch=0.12)

    for x in (wheel_x, -wheel_x):
        seat(x, hips, sit, 0.50, (0.0,))
    back = sit + (0.80 if name == "saloon" else 0.62)
    seat(0.0, hips + (0.02 if name == "saloon" else 0.0), back, 1.28, (-0.36, 0.36))
    dz = cfg["dash"]
    belt = table(cfg["belt"], dz)
    wide = table(cfg["width"], dz) * cfg.get("dash_wide", 1.68)
    into.box((0, belt - 0.085, dz), (wide, 0.17, 0.30), "trim", plastic, r=0.07, seg=3)
    into.box((0, belt + 0.004, dz - 0.04), (wide - 0.06, 0.035, 0.24), "trim", dark, r=0.016, seg=2)
    into.box((0, belt - 0.07, dz + 0.152), (wide - 0.1, 0.045, 0.012), "trim", leather, r=0.005)
    into.box((wheel_x, belt + 0.035, dz + 0.08), (0.36, 0.085, 0.14), "trim", dark, r=0.035, seg=3)
    into.box((0.02, belt + 0.035, dz + 0.14), (0.24, 0.13, 0.025), "trim", flat("gloss"), r=0.01, seg=2)
    floor = hips - 0.22
    into.box((0, floor + 0.02, sit - 0.15), (0.24, 0.20, 1.0), "trim", plastic, r=0.06, seg=2)
    into.box((0.0, floor + 0.17, sit - 0.22), (0.05, 0.14, 0.05), "trim", flat("gunmetal"), r=0.02, seg=2)
    hub = V(wheel_x, hips + 0.25, sit - 0.40)
    tilt = 0.45
    rim = [hub + V(math.cos(a) * 0.18, math.sin(a) * 0.18 * math.cos(tilt), -math.sin(a) * 0.18 * math.sin(tilt))
           for a in (2 * math.pi * i / 28 for i in range(29))]
    into.tube(rim, 0.018, 8, "trim", dark, caps=False)
    into.tube([hub, hub + V(0, -0.08, -0.17)], 0.03, 8, "trim", dark)
    for end in (V(-0.17, 0, 0), V(0.17, 0, 0), V(0, -0.15, 0.07)):
        into.tube([hub, hub + end], 0.015, 6, "trim", dark, caps=False)
    into.box(tuple(hub), (0.11, 0.08, 0.04), "trim", plastic, r=0.018, seg=2)


def normals(obj):
    return [Vector(n.vector) for n in obj.data.corner_normals]


def objects(body, leaf, hinge, handle, cut, shade=None):
    """The two Blender objects, shaded as if the body had never been cut."""
    together = Mesh()
    index = {}
    for mesh, count in ((body, cut[0]), (leaf, cut[1])):
        for idx, mat, uvs in mesh.faces[:count]:
            ids = []
            for i in idx:
                p = mesh.verts[i]
                key = (round(p.x, 4), round(p.y, 4), round(p.z, 4))
                if key not in index:
                    index[key] = together.v(p)
                ids.append(index[key])
            together.faces.append((ids, mat, uvs))
    whole = export.to_object("Whole", together)
    smooth = normals(whole)
    bpy.data.objects.remove(whole)
    if shade is not None:
        # a body that knows its own surface says which way each point of the skin faces
        points = [together.verts[i] for idx, _, _ in together.faces for i in idx]
        for k, (p, n) in enumerate(zip(points, smooth)):
            better = shade(p, V(n.x, n.z, -n.y))
            smooth[k] = Vector((better.x, -better.z, better.y))
    made = [export.to_object("Body", body), export.to_object("Door_FR", leaf, offset=tuple(hinge))]
    start = 0
    for obj, mesh, count in ((made[0], body, cut[0]), (made[1], leaf, cut[1])):
        mine = normals(obj)
        loops = sum(len(f[0]) for f in mesh.faces[:count])
        mine[:loops] = smooth[start:start + loops]
        start += loops
        obj.data.normals_split_custom_set(mine)
    grip = bpy.data.objects.new("Handle_FR", None)
    bpy.context.scene.collection.objects.link(grip)
    grip.parent = made[1]
    d = handle - hinge
    grip.location = (d.x, -d.z, d.y)
    return made
