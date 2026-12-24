"""A small mesh kit for the stages. Godot axes throughout: +X right, +Y up, +Z out of the front,
toward the road. Every call makes one "piece" (checked for touching its neighbours and for faces
turned inside out); texture coordinates are in metres over the tile, or straight into the atlas for
printed things."""
import math

import bmesh
import bpy
from mathutils import Matrix, Vector

import atlas

X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))
UP = Y
WHITE = (1.0, 1.0, 1.0)


def V(x, y, z):
    return Vector((x, y, z))


def linear(c):
    return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c)


class Piece:
    def __init__(self, name, mat, closed):
        self.name = name
        self.mat = mat
        self.closed = closed
        self.verts = []
        self.faces = []  # (ids, uvs, tile index or -1, tint)
        self.anchor = -1

    def volume(self):
        total = 0.0
        for ids, _, _, _ in self.faces:
            a = self.verts[ids[0]]
            for i in range(1, len(ids) - 1):
                total += a.dot(self.verts[ids[i]].cross(self.verts[ids[i + 1]]))
        return total / 6.0


class Model:
    def __init__(self, lod=0):
        self.lod = lod
        self.lean = False  # a long stage goes without the smallest things
        self.pieces = []
        # things that stand out on the plot: [x, z] each, set on the ground by the game
        self.anchors = []
        self.anchor = -1

    def piece(self, name, mat="atlas", closed=True):
        made = Piece(name, mat, closed)
        made.anchor = self.anchor
        self.pieces.append(made)
        return made

    def triangles(self):
        return sum(len(f[0]) - 2 for p in self.pieces for f in p.faces)

    def materials(self):
        return sorted({p.mat for p in self.pieces})


def _planar(points, tile, grain=None):
    """Metres over a tile, laid on the plane nearest the face; u runs with `grain`."""
    normal = Vector()
    for i in range(1, len(points) - 1):
        normal += (points[i] - points[0]).cross(points[i + 1] - points[0])
    axis = max(range(3), key=lambda a: abs(normal[a]))
    a, b = [(2, 1), (0, 2), (0, 1)][axis]
    if grain is not None and abs(grain[b]) > abs(grain[a]):
        a, b = b, a
    metres = atlas.TILES[tile][3]
    return [(p[a] / metres, -p[b] / metres) for p in points]


def _index(tile):
    return atlas.ORDER.index(tile)


def mesh(model, name, verts, faces, tile, mat="atlas", closed=True, tint=WHITE, uvs=None):
    p = model.piece(name, mat, closed)
    used = sorted({i for ids in faces for i in ids})
    new = {old: k for k, old in enumerate(used)}
    p.verts = [Vector(verts[i]) for i in used]
    for k, ids in enumerate(faces):
        coords = uvs[k] if uvs else _planar([p.verts[new[i]] for i in ids], tile)
        p.faces.append(([new[i] for i in ids], coords, _index(tile), tint))
    return p


def box(model, centre, size, tile, r=0.006, basis=None, mat="atlas", tint=WHITE, name="box", offset=None):
    """A box with bevelled edges. The grain of the tile runs along its longest side."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
    r = min(r, min(size) * 0.4)
    if r > 0.0015 and model.lod == 0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=r, segments=1, profile=0.5, affect="EDGES")
    bm.verts.index_update()
    local = [v.co.copy() for v in bm.verts]
    faces = [[v.index for v in f.verts] for f in bm.faces]
    bm.free()
    m = basis or Matrix.Identity(3)
    c = Vector(centre)
    longest = [X, Y, Z][max(range(3), key=lambda a: size[a])]
    # each box starts somewhere else on the tile, or a row of slats all show the same knots
    shift = offset if offset is not None else Vector(((c.z * 7.31) % 1.0, (c.x * 3.17 + c.z * 5.3) % 1.0, c.y * 2.9 % 1.0))
    p = model.piece(name, mat)
    p.verts = [c + m @ v for v in local]
    for ids in faces:
        p.faces.append((ids, _planar([local[i] + shift for i in ids], tile, longest), _index(tile), tint))
    return p


def sweep(model, path, profile, tile, up=None, caps=True, closed=False, mat="atlas", tint=WHITE, name="sweep"):
    """A closed profile of (u, v) points carried along a path. u runs along `side`, v along `top`."""
    path = [Vector(p) for p in path]
    area = sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(profile, profile[1:] + profile[:1]))
    if area < 0:
        profile = profile[::-1]
    n, m = len(profile), len(path)
    rings = []
    side = None
    for i in range(m):
        a = path[i - 1] if i > 0 or closed else path[i]
        b = path[(i + 1) % m] if closed or i < m - 1 else path[i]
        t = (b - a).normalized()
        if side is None:
            ref = Vector(up) if up else (UP if abs(t.y) < 0.95 else Z)
            side = ref.cross(t).normalized()
        else:
            side = (side - t * side.dot(t)).normalized()
        top = t.cross(side)
        # mitre the bend so the tube keeps its thickness
        stretch = 1.0
        if 0 < i < m - 1 or closed:
            d0, d1 = (path[i] - a).normalized(), (b - path[i]).normalized()
            stretch = 1.0 / max(0.5, math.sqrt(max(0.0, (1.0 + d0.dot(d1)) * 0.5)))
        bend = None
        if stretch > 1.001:
            bend = ((path[i] - a).normalized() - (b - path[i]).normalized()).normalized()
        ring = []
        for u, v in profile:
            off = side * u + top * v
            if bend is not None:
                off += bend * off.dot(bend) * (stretch - 1.0)
            ring.append(path[i] + off)
        rings.append(ring)
    if closed:
        rings.append(rings[0])
        caps = False
    metres = atlas.TILES[tile][3]
    around = [0.0]
    for k in range(n):
        a, b = profile[k], profile[(k + 1) % n]
        around.append(around[-1] + math.hypot(b[0] - a[0], b[1] - a[1]))
    along = [0.0]
    for i in range(1, len(rings)):
        along.append(along[-1] + (path[i % m] - path[i - 1]).length)
    p = model.piece(name, mat, caps or closed)
    for ring in rings[:m]:
        p.verts += ring
    for j in range(len(rings) - 1):
        j1 = (j + 1) % m
        for k in range(n):
            k1 = (k + 1) % n
            ids = [j * n + k, j * n + k1, j1 * n + k1, j1 * n + k]
            uvs = [(along[j] / metres, around[k] / metres), (along[j] / metres, around[k + 1] / metres),
                   (along[j + 1] / metres, around[k + 1] / metres), (along[j + 1] / metres, around[k] / metres)]
            p.faces.append((ids, uvs, _index(tile), tint))
    if caps and not closed:
        for end, order in ((0, list(range(n))[::-1]), (m - 1, list(range(n)))):
            ids = [end * n + k for k in order]
            p.faces.append((ids, _planar([p.verts[i] for i in ids], tile), _index(tile), tint))
    if p.closed and p.volume() < 0:
        p.faces = [(f[0][::-1], f[1][::-1], f[2], f[3]) for f in p.faces]
    return p


def circle(radius, sides, flat=1.0):
    return [(math.cos(2 * math.pi * k / sides) * radius, math.sin(2 * math.pi * k / sides) * radius * flat)
            for k in range(sides)]


def rounded(w, h, r, steps=2):
    """A rounded rectangle, w along u and h along v."""
    out = []
    for cx, cy, start in ((w / 2 - r, h / 2 - r, 0), (-w / 2 + r, h / 2 - r, 1), (-w / 2 + r, -h / 2 + r, 2),
                          (w / 2 - r, -h / 2 + r, 3)):
        for k in range(steps + 1):
            a = math.pi / 2 * (start + k / steps)
            out.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
    return out


def tube(model, path, radius, tile, sides=12, caps=True, closed=False, mat="atlas", tint=WHITE, name="tube"):
    if model.lod == 1:
        sides = max(5, sides // 2)
    elif model.lod == 2:
        sides = 4
    return sweep(model, path, circle(radius, sides), tile, caps=caps, closed=closed, mat=mat, tint=tint, name=name)


def square(model, path, w, h, tile, r=0.008, up=None, mat="atlas", tint=WHITE, name="square"):
    profile = rounded(w, h, r, 1) if model.lod == 0 else [(w / 2, h / 2), (-w / 2, h / 2), (-w / 2, -h / 2), (w / 2, -h / 2)]
    return sweep(model, path, profile, tile, up=up, mat=mat, tint=tint, name=name)


def arc(a, corner, b, radius, steps=5):
    """The path a-corner-b with the corner bent to a radius."""
    a, c, b = Vector(a), Vector(corner), Vector(b)
    u, v = (a - c).normalized(), (b - c).normalized()
    p0, p1 = c + u * radius, c + v * radius
    out = [a]
    for k in range(steps + 1):
        t = k / steps
        out.append(p0 * (1 - t) ** 2 + c * 2 * t * (1 - t) + p1 * t * t)
    return out + [b]


def lathe(model, origin, axis, profile, tile, segs=16, mat="atlas", tint=WHITE, name="lathe", basis=None):
    """profile: (radius, height along the axis) pairs, going up the axis; a radius of 0 closes."""
    o, a = Vector(origin), Vector(axis).normalized()
    u = a.orthogonal().normalized()
    w = a.cross(u)
    if model.lod == 1:
        segs = max(5, segs // 2)
    elif model.lod == 2:
        segs = 4
    p = model.piece(name, mat, profile[0][0] < 1e-6 and profile[-1][0] < 1e-6)
    metres = atlas.TILES[tile][3]
    for r, h in profile:
        for i in range(segs):
            t = 2 * math.pi * i / segs
            p.verts.append(o + a * h + (u * math.cos(t) + w * math.sin(t)) * r)
    for j in range(len(profile) - 1):
        r0, r1 = profile[j][0], profile[j + 1][0]
        around = 2 * math.pi * max(r0, r1) / metres
        for i in range(segs):
            k = (i + 1) % segs
            ids = [j * segs + i, j * segs + k, (j + 1) * segs + k, (j + 1) * segs + i]
            uvs = [(around * i / segs, profile[j][1] / metres), (around * (i + 1) / segs, profile[j][1] / metres),
                   (around * (i + 1) / segs, profile[j + 1][1] / metres), (around * i / segs, profile[j + 1][1] / metres)]
            if r0 < 1e-6:
                ids, uvs = ids[1:], uvs[1:]
            elif r1 < 1e-6:
                ids, uvs = ids[:3], uvs[:3]
            p.faces.append((ids, uvs, _index(tile), tint))
    if p.closed and p.volume() < 0:
        p.faces = [(f[0][::-1], f[1][::-1], f[2], f[3]) for f in p.faces]
    return p


def cylinder(model, origin, axis, radius, height, tile, bevel=0.005, segs=16, **more):
    b = min(bevel, radius * 0.4, height * 0.4)
    profile = [(0, 0), (radius - b, 0), (radius, b), (radius, height - b), (radius - b, height), (0, height)]
    if model.lod:
        profile = [(0, 0), (radius, 0), (radius, height), (0, height)]
    return lathe(model, origin, axis, profile, tile, segs, **more)


def plate(model, outline, thick, origin, u_axis, v_axis, tile, mat="atlas", tint=WHITE, name="plate"):
    """A flat shape cut from sheet: outline in (u, v) metres from origin, thickness across."""
    o, u, v = Vector(origin), Vector(u_axis).normalized(), Vector(v_axis).normalized()
    n = u.cross(v)
    if sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(outline, outline[1:] + outline[:1])) < 0:
        outline = outline[::-1]
    count = len(outline)
    metres = atlas.TILES[tile][3]
    p = model.piece(name, mat)
    for h in (-thick / 2, thick / 2):
        p.verts += [o + u * a + v * b + n * h for a, b in outline]
    front = [(a / metres, -b / metres) for a, b in outline]
    p.faces.append((list(range(count, 2 * count)), front, _index(tile), tint))
    p.faces.append((list(range(count))[::-1], front[::-1], _index(tile), tint))
    for i in range(count):
        j = (i + 1) % count
        ids = [i, j, j + count, i + count]
        p.faces.append((ids, _planar([p.verts[k] for k in ids], tile), _index(tile), tint))
    return p


def decal(model, name, centre, right, up, w, h, mat="atlas", round_=0, part=(0.0, 0.0, 1.0, 1.0)):
    """A printed face: the atlas region `name` (or part of it) stretched over a w by h rectangle, or a
    disc of `round_` sides."""
    c, r, u = Vector(centre), Vector(right).normalized(), Vector(up).normalized()
    x, y, pw, ph = atlas.DECALS[name]
    if round_:
        unit = [(math.cos(2 * math.pi * k / round_) * 0.5, math.sin(2 * math.pi * k / round_) * 0.5) for k in range(round_)]
    else:
        unit = [(-0.5, -0.5), (0.5, -0.5), (0.5, 0.5), (-0.5, 0.5)]
    p = model.piece("decal_" + name, mat, False)
    p.verts = [c + r * a * w + u * b * h for a, b in unit]
    uvs = [((x + 1 + (part[0] + (a + 0.5) * (part[2] - part[0])) * (pw - 2)) / atlas.SIZE,
            (y + 1 + (part[1] + (0.5 - b) * (part[3] - part[1])) * (ph - 2)) / atlas.SIZE) for a, b in unit]
    p.faces.append((list(range(len(unit))), uvs, -1, WHITE))
    return p


def text(model, words, centre, right, up, cap, depth, tile="letter", mat="lit", width=None, weight=0.016):
    """Raised letters, set as one line so that they are spaced as the type was drawn."""
    curve = bpy.data.curves.new("text", "FONT")
    curve.body = "H"
    curve.size = 1.0
    probe = bpy.data.objects.new("probe", curve)
    bpy.context.scene.collection.objects.link(probe)

    def made():
        bpy.context.view_layer.update()
        return bpy.data.meshes.new_from_object(probe.evaluated_get(bpy.context.evaluated_depsgraph_get()))

    cap_of_one = max(v.co.y for v in made().vertices)
    curve.body = words
    curve.size = cap / cap_of_one
    curve.align_x = "CENTER"
    curve.space_character = 1.08
    curve.resolution_u = 4 if model.lod == 0 else 1
    curve.offset = curve.size * weight
    if model.lod == 0:
        curve.extrude = depth / 2
    data = made()
    bm = bmesh.new()
    bm.from_mesh(data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0002)
    bm.verts.index_update()
    local = [v.co.copy() for v in bm.verts]
    faces = [[v.index for v in f.verts] for f in bm.faces]
    bm.free()
    bpy.data.objects.remove(probe)
    wide = max(v.x for v in local) - min(v.x for v in local)
    squeeze = min(1.0, width / wide) if width else 1.0
    r, u = Vector(right).normalized(), Vector(up).normalized()
    n = r.cross(u)
    c = Vector(centre)
    verts = [c + r * v.x * squeeze + u * (v.y - cap / 2) + n * (v.z + (depth / 2 if model.lod == 0 else 0.0))
             for v in local]
    return mesh(model, "text", verts, faces, tile, mat, closed=False)


class standing:
    """What is made inside stands at (x, z) on the plot, not on the shelter's floor."""

    def __init__(self, model, x, z):
        self.model, self.at = model, [round(x, 3), round(z, 3)]

    def __enter__(self):
        self.model.anchor = len(self.model.anchors)
        self.model.anchors.append(self.at)

    def __exit__(self, *_):
        self.model.anchor = -1
