"""Shared tools for the sculpted bike parts. Run through build.py.

Everything is authored in Godot bike space (-Z forward, +X right, +Y up, metres) and converted to
Blender space only where a vertex is written. Each part is built three times (lod 0, 1, 2).
"""
import math
import os

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree


def B(p):
    """Godot bike space to Blender."""
    return Vector((p[0], -p[2], p[1]))


def G(v):
    """Blender to Godot bike space."""
    return Vector((v.x, v.z, -v.y))


class Ref:
    """The layout the parts are authored for: the Savanna 450. Mirrors BikeLayout."""
    wheelbase, front_radius, rear_radius = 1.48, 0.34, 0.33
    rake = math.radians(27.0)
    seat_height, front_travel, fork_offset = 0.94, 0.30, 0.028
    bar_width, bar_rise = 0.81, 0.09

    def __init__(s):
        s.up_axis = Vector((0, math.cos(s.rake), math.sin(s.rake)))
        s.ahead = Vector((0, math.sin(s.rake), -math.cos(s.rake)))
        s.front_axle = Vector((0, s.front_radius, -s.wheelbase * 0.5))
        s.rear_axle = Vector((0, s.rear_radius, s.wheelbase * 0.5))
        clamp_min = 2.0 * s.front_radius + s.front_travel + 0.044
        s.head_top_y = max(s.seat_height + 0.085, clamp_min + 0.168)
        s.head_bottom_y = s.head_top_y - 0.15
        s.clamp_top_y = s.head_top_y + 0.018
        s.clamp_bottom_y = s.head_bottom_y - 0.018
        s.head_z = s.fork_point((s.head_top_y + s.head_bottom_y) * 0.5).z + s.fork_offset
        arm = s.wheelbase * 0.385
        s.pivot = Vector((0, s.rear_radius + 0.075, s.rear_axle.z - arm))
        fork_top = s.fork_point(s.clamp_top_y)
        s.grip = Vector((s.bar_width * 0.5 - 0.062, s.clamp_top_y + 0.02 + s.bar_rise, fork_top.z + 0.05))
        s.seat_front_z = (s.head_z + s.pivot.z) * 0.5
        s.engine = Vector((0, max(s.rear_radius + 0.085, 0.36), s.pivot.z - 0.22))

    def fork_point(s, y):
        return s.front_axle + s.up_axis * ((y - s.front_radius) / math.cos(s.rake))

    def steer_point(s, y):
        return s.fork_point(y) - s.ahead * s.fork_offset + s.up_axis * (s.fork_offset * math.tan(s.rake))


REF = Ref()

# The bake source is built with finer curves than the game mesh.
HIGH = False


def segments_for(full, least=6):
    return max(least, round(full if HIGH else full * 0.45))


def interp(table, z):
    """Piecewise linear lookup in [(z, value)] sorted by z."""
    if z <= table[0][0]:
        return table[0][1]
    for (a, va), (b, vb) in zip(table, table[1:]):
        if z <= b:
            return va + (vb - va) * (z - a) / (b - a)
    return table[-1][1]


# --- materials and objects -------------------------------------------------------------------

def material(name):
    mat = bpy.data.materials.get(name)
    if mat is None:
        mat = bpy.data.materials.new(name)
        mat.use_nodes = True
    return mat


def new_object(name, verts, faces, mat, smooth=True):
    """verts in Godot space."""
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([B(v) for v in verts], [], faces)
    mesh.validate()
    mesh.update()
    mesh.materials.append(material(mat))
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    for p in mesh.polygons:
        p.use_smooth = smooth
    return obj


def activate(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def apply_modifier(obj, mod):
    activate(obj)
    bpy.ops.object.modifier_apply(modifier=mod.name)


def recalc_outward(obj):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(obj.data)
    bm.free()


def sharpen(obj, angle=38.0):
    """Hard edges where faces meet sharply, smooth elsewhere."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    limit = math.radians(angle)
    for e in bm.edges:
        e.smooth = len(e.link_faces) == 2 and e.calc_face_angle(0.0) < limit
    for f in bm.faces:
        f.smooth = True
    bm.to_mesh(obj.data)
    bm.free()


def bevel(obj, width, segments=2, angle=35.0):
    mod = obj.modifiers.new("bevel", "BEVEL")
    mod.width = width
    mod.segments = segments
    mod.limit_method = "ANGLE"
    mod.angle_limit = math.radians(angle)
    mod.harden_normals = False
    mod.use_clamp_overlap = True
    apply_modifier(obj, mod)


def weighted_normals(obj):
    mod = obj.modifiers.new("wn", "WEIGHTED_NORMAL")
    mod.keep_sharp = True
    mod.weight = 60
    apply_modifier(obj, mod)


def finish(obj, lod, bevel_width=0.0, segments=2):
    if bevel_width > 0.0 and lod == 0:
        bevel(obj, bevel_width, segments)
    sharpen(obj)
    if lod == 0:
        weighted_normals(obj)
    return obj


def boolean(obj, cutter, operation="DIFFERENCE"):
    mod = obj.modifiers.new("bool", "BOOLEAN")
    mod.operation = operation
    mod.object = cutter
    mod.solver = "EXACT"
    apply_modifier(obj, mod)
    bpy.data.objects.remove(cutter, do_unlink=True)


def mirrored(obj):
    """A copy reflected across the bike's mid plane."""
    copy = obj.copy()
    copy.data = obj.data.copy()
    bpy.context.collection.objects.link(copy)
    bm = bmesh.new()
    bm.from_mesh(copy.data)
    for v in bm.verts:
        v.co.x = -v.co.x
    bmesh.ops.reverse_faces(bm, faces=bm.faces)
    bm.to_mesh(copy.data)
    bm.free()
    return copy


# --- shapes ----------------------------------------------------------------------------------

def panel(name, mat, columns, lod, creases=None, edge_crease=0.55, corners=(), thickness=0.0026,
          outward=(1.0, 0.0, 0.0), levels=(2, 1, 0), cuts=(), tips=None, end_crease=None, keep=1.0):
    """A moulded plastic panel from a control grid: columns[i][j] = (x, y, z), j across the panel.

    creases maps a row j to one value per column segment, so a character line can fade out.
    cuts are slot prisms subtracted at full detail.
    """
    nc, nr = len(columns), len(columns[0])
    if tips:
        # Pull the edges of an end column back so the panel finishes in a round nose, not a point.
        columns = [list(c) for c in columns]
        for i, amount in tips.items():
            for j in range(nr):
                s = abs(2.0 * j / (nr - 1) - 1.0)
                x, y, z = columns[i][j]
                columns[i][j] = (x, y, z + amount * s ** 2.2)
    if end_crease is None:
        end_crease = edge_crease
    verts = [p for col in columns for p in col]
    faces = []
    for i in range(nc - 1):
        for j in range(nr - 1):
            a = i * nr + j
            faces.append((a, a + nr, a + nr + 1, a + 1))
    obj = new_object(name, verts, faces, mat)
    me = obj.data
    # Face the normals the way the panel is meant to be seen.
    total = Vector()
    for p in me.polygons:
        total += p.normal * p.area
    if total.dot(B(outward)) < 0.0:
        me.flip_normals()
    edge_index = {tuple(sorted(e.vertices)): e.index for e in me.edges}
    crease = me.attributes.new("crease_edge", "FLOAT", "EDGE")
    values = [0.0] * len(me.edges)

    def mark(a, b, value):
        values[edge_index[tuple(sorted((a, b)))]] = value

    for i in range(nc - 1):
        mark(i * nr, (i + 1) * nr, edge_crease)
        mark(i * nr + nr - 1, (i + 1) * nr + nr - 1, edge_crease)
    for j in range(nr - 1):
        mark(j, j + 1, end_crease)
        mark((nc - 1) * nr + j, (nc - 1) * nr + j + 1, end_crease)
    for row, list_ in (creases or {}).items():
        for i, value in enumerate(list_):
            mark(i * nr + row, (i + 1) * nr + row, value)
    crease.data.foreach_set("value", values)
    if corners:
        vc = me.attributes.new("crease_vert", "FLOAT", "POINT")
        cv = [0.0] * len(me.vertices)
        for i, j, value in corners:
            cv[(i % nc) * nr + (j % nr)] = value
        vc.data.foreach_set("value", cv)
    level = levels[lod] + (1 if HIGH else 0)
    if level > 0:
        sub = obj.modifiers.new("sub", "SUBSURF")
        sub.levels = sub.render_levels = level
        sub.use_creases = True
        apply_modifier(obj, sub)
    if thickness > 0.0 and lod < 2:
        solid = obj.modifiers.new("solid", "SOLIDIFY")
        solid.thickness = thickness
        solid.offset = -1.0
        solid.use_even_offset = False
        solid.thickness_clamp = 1.0
        apply_modifier(obj, solid)
    if lod == 0:
        for cutter in cuts:
            boolean(obj, cutter)
    if keep < 1.0 and lod == 0 and not HIGH:
        # The baked normals carry the curves, so the game mesh can do with fewer faces.
        mod = obj.modifiers.new("thin", "DECIMATE")
        mod.ratio = keep
        apply_modifier(obj, mod)
    finish(obj, lod, 0.0007 if thickness > 0.0 else 0.0, 1)
    return obj


def prism(name, mat, outline, axis, lo, hi, lod=0, bevel_width=0.0, segments=2):
    """A polygon extruded along an axis. axis 'x': outline is (z, y); 'y': (x, z); 'z': (x, y)."""
    def place(p, t):
        if axis == "x":
            return (t, p[1], p[0])
        if axis == "y":
            return (p[0], t, p[1])
        return (p[0], p[1], t)
    n = len(outline)
    verts = [place(p, lo) for p in outline] + [place(p, hi) for p in outline]
    faces = [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))]
    faces += [(i, i + n, (i + 1) % n + n, (i + 1) % n) for i in range(n)]
    obj = new_object(name, verts, faces, mat)
    recalc_outward(obj)
    return finish(obj, lod, bevel_width, segments)


def loft(name, mat, rings, lod=0, caps=True, bevel_width=0.0):
    n = len(rings[0])
    verts = [p for r in rings for p in r]
    faces = []
    for k in range(len(rings) - 1):
        for i in range(n):
            a, b = k * n + i, k * n + (i + 1) % n
            faces.append((a, b, b + n, a + n))
    if caps:
        faces.append(tuple(range(n)))
        faces.append(tuple(range(len(rings) * n - 1, (len(rings) - 1) * n - 1, -1)))
    obj = new_object(name, verts, faces, mat)
    recalc_outward(obj)
    return finish(obj, lod, bevel_width)


def frame_of(axis):
    w = Vector(axis).normalized()
    u = w.cross(Vector((0, 1, 0)) if abs(w.y) < 0.9 else Vector((0, 0, 1))).normalized()
    return u, w.cross(u), w


def lathe(name, mat, centre, axis, profile, lod=0, segments=40, bevel_width=0.0):
    """Solid of revolution; profile is a list of (distance along axis, radius)."""
    n = [segments_for(segments), max(6, segments // 3), 6][lod]
    u, v, w = frame_of(axis)
    c = Vector(centre)
    rings = []
    for i in range(n):
        a = math.tau * i / n
        radial = u * math.cos(a) + v * math.sin(a)
        rings.append([c + w * d + radial * max(r, 0.0002) for d, r in profile])
    m = len(profile)
    verts = [p for ring in rings for p in ring]
    faces = []
    for i in range(n):
        for k in range(m - 1):
            a = i * m + k
            d = ((i + 1) % n) * m + k
            faces.append((a, a + 1, d + 1, d))
    faces.append(tuple(i * m for i in range(n)))
    faces.append(tuple(i * m + m - 1 for i in range(n - 1, -1, -1)))
    obj = new_object(name, verts, faces, mat)
    recalc_outward(obj)
    return finish(obj, lod, bevel_width)


def catmull(points, steps):
    pts = [Vector(p) for p in points]
    out = []
    for i in range(len(pts) - 1):
        p0, p1 = pts[max(i - 1, 0)], pts[i]
        p2, p3 = pts[i + 1], pts[min(i + 2, len(pts) - 1)]
        for s in range(steps):
            t = s / steps
            out.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t
                              + (-p0 + 3 * p1 - 3 * p2 + p3) * t * t * t))
    out.append(pts[-1])
    return out


def tube(name, mat, points, radius, lod=0, sides=12, steps=6, smooth_path=True):
    path = catmull(points, [steps if HIGH else max(3, round(steps * 0.6)), 2, 1][lod]) if smooth_path else [Vector(p) for p in points]
    n = [segments_for(sides), 5, 4][lod]
    radii = radius if isinstance(radius, (list, tuple)) else [radius]
    rings = []
    side = None
    for i, p in enumerate(path):
        d = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
        if side is None:
            side = d.cross(Vector((0, 1, 0)) if abs(d.y) < 0.9 else Vector((1, 0, 0)))
        side = (side - d * side.dot(d)).normalized()
        other = d.cross(side)
        t = i / max(1, len(path) - 1) * (len(radii) - 1)
        k = min(int(t), len(radii) - 2) if len(radii) > 1 else 0
        r = radii[0] if len(radii) == 1 else radii[k] + (radii[k + 1] - radii[k]) * (t - k)
        rings.append([p + (side * math.cos(math.tau * j / n) + other * math.sin(math.tau * j / n)) * r for j in range(n)])
    return loft(name, mat, rings, lod)


def box(name, mat, centre, size, rot=(0.0, 0.0, 0.0), lod=0, bevel_width=0.004, segments=2):
    """rot is (about x, y, z) in Godot space, radians."""
    h = Vector(size) * 0.5
    basis = Matrix.Rotation(rot[1], 3, "Y") @ Matrix.Rotation(rot[0], 3, "X") @ Matrix.Rotation(rot[2], 3, "Z")
    c = Vector(centre)
    verts = [c + basis @ Vector((sx * h.x, sy * h.y, sz * h.z)) for sx in (-1, 1) for sy in (-1, 1) for sz in (-1, 1)]
    faces = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
    obj = new_object(name, verts, faces, mat)
    recalc_outward(obj)
    return finish(obj, lod, bevel_width, segments)


def hex_bolt(at, axis, radius=0.006, lod=0, mat="alloy", washer=True):
    """A hex head on a washer; returns the objects."""
    if lod > 0:
        return []
    u, v, w = frame_of(axis)
    at = Vector(at)
    out = []
    if washer:
        out.append(lathe("washer", mat, at, w, [(-0.001, radius * 1.45), (0.0012, radius * 1.45), (0.0018, radius * 1.2)], 0, 10))
    out.append(lathe("head", mat, at, w, [(0.0, radius), (radius * 0.75, radius), (radius * 0.9, radius * 0.72)], 0, 6))
    return out


def surface_hit(obj, origin, direction):
    """Where a ray in Godot space first meets obj, with the normal; None when it misses."""
    bvh = BVHTree.FromObject(obj, bpy.context.evaluated_depsgraph_get())
    hit, normal, _i, _d = bvh.ray_cast(B(origin), B(direction).normalized())
    if hit is None:
        return None
    return G(hit), G(normal).normalized()


def recessed_bolt(obj, z, y, side, lod, mat):
    """A panel fixing: moulded collar, dark recess and a bolt head, found on the panel by ray."""
    if lod > 0:
        return []
    hit = surface_hit(obj, (side * 0.6, y, z), (-side, 0, 0))
    if hit is None:
        print("WARNING: bolt missed the panel at", z, y)
        return []
    p, n = hit
    collar = lathe("collar", mat, p, n, [(-0.001, 0.0125), (0.0016, 0.0118), (0.002, 0.0102), (0.0004, 0.0088)], 0, 14)
    well = lathe("well", "matte", p, n, [(-0.001, 0.009), (0.0006, 0.009)], 0, 14)
    head = lathe("head", "dark_metal", p, n, [(0.0004, 0.0062), (0.0028, 0.0062), (0.0034, 0.0045), (0.0018, 0.0028), (0.0018, 0.0002)], 0, 8)
    return [collar, well, head]


# --- assembly, baking and export -------------------------------------------------------------

def join(objects, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objects:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    if len(objects) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    obj.name = obj.data.name = name
    return obj


def add_uvs(obj, livery, unwrap):
    me = obj.data
    while me.uv_layers:
        me.uv_layers.remove(me.uv_layers[0])
    me.uv_layers.new(name="bake")
    if unwrap:
        activate(obj)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.smart_project(angle_limit=math.radians(62), island_margin=0.003)
        bpy.ops.object.mode_set(mode="OBJECT")
    layer = me.uv_layers.new(name="livery")
    for loop in me.loops:
        p = G(me.vertices[loop.vertex_index].co)
        u, v = livery(p) if livery else (0.0, 0.0)
        layer.data[loop.index].uv = (u, 1.0 - v)
    me.uv_layers.active_index = 0
    me.uv_layers[0].active_render = True


def triangles(obj):
    obj.data.calc_loop_triangles()
    return len(obj.data.loop_triangles)


def split_off(obj, mat_name):
    """Moves the faces of one material into an object of their own, or returns None."""
    index = [i for i, m in enumerate(obj.data.materials) if m.name == mat_name]
    if not index:
        return None
    activate(obj)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="DESELECT")
    obj.active_material_index = index[0]
    bpy.ops.object.material_slot_select()
    bpy.ops.mesh.separate(type="SELECTED")
    bpy.ops.object.mode_set(mode="OBJECT")
    others = [o for o in bpy.context.selected_objects if o != obj]
    return others[0] if others else None


def bake(low, high, size, path, ao_distance=0.12, extrusion=0.0025):
    """Normal and ambient occlusion of high onto low, packed as RG = normal xy, B = occlusion."""
    # A number plate can be taken away in the game, so it must leave no shadow baked under it.
    plates = split_off(high, "plate")
    if plates:
        plates.visible_shadow = plates.visible_diffuse = plates.visible_glossy = False
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.use_denoising = False
    if scene.world is None:
        scene.world = bpy.data.worlds.new("w")
    scene.world.light_settings.distance = ao_distance
    images = {}
    for kind in ("NORMAL", "AO"):
        image = bpy.data.images.new(kind, size, size, alpha=False, float_buffer=False)
        image.colorspace_settings.name = "Non-Color"
        fill = (0.5, 0.5, 1.0, 1.0) if kind == "NORMAL" else (1.0, 1.0, 1.0, 1.0)
        image.generated_color = fill
        for mat in low.data.materials:
            nodes = mat.node_tree.nodes
            node = nodes.get("bake") or nodes.new("ShaderNodeTexImage")
            node.name = "bake"
            node.image = image
            nodes.active = node
        bpy.ops.object.select_all(action="DESELECT")
        high.select_set(True)
        if plates:
            plates.hide_set(False)
            plates.select_set(True)
        low.select_set(True)
        bpy.context.view_layer.objects.active = low
        scene.cycles.samples = 4 if kind == "NORMAL" else 48
        bpy.ops.object.bake(type=kind, use_selected_to_active=True, cage_extrusion=extrusion,
                            max_ray_distance=extrusion * 3.0, margin=6, use_clear=False, normal_space="TANGENT")
        pixels = np.empty(size * size * 4, dtype=np.float32)
        image.pixels.foreach_get(pixels)
        images[kind] = pixels.reshape(size, size, 4)
    out = bpy.data.images.new("packed", size, size, alpha=False)
    out.colorspace_settings.name = "Non-Color"
    packed = np.ones((size, size, 4), dtype=np.float32)
    packed[..., 0:2] = images["NORMAL"][..., 0:2]
    # Occlusion is lifted a little: thin shells otherwise go black where panels overlap.
    packed[..., 2] = 0.25 + 0.75 * images["AO"][..., 0]
    out.pixels.foreach_set(packed.ravel())
    out.scale(size // 2, size // 2)
    out.filepath_raw = path
    out.file_format = "PNG"
    out.save()


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def build_part(name, builder, mounts, out_dir, livery=None, size=1024, ao_distance=0.12):
    """builder(lod) returns (game objects, extra high detail objects)."""
    global HIGH
    clear_scene()
    lods = []
    for lod in range(3):
        if lod == 0:
            clear_scene()
            HIGH = True
            source, detail = builder(0)
            high = join(source + detail, "high")
            high.name = "high"
            high.hide_set(True)
            HIGH = False
        objects, _detail = builder(lod)
        # Only the bake needs the fine extras.
        for o in _detail:
            bpy.data.objects.remove(o, do_unlink=True)
        low = join(objects, "lod%d" % lod)
        activate(low)
        mod = low.modifiers.new("tri", "TRIANGULATE")
        mod.keep_custom_normals = True
        apply_modifier(low, mod)
        add_uvs(low, livery, lod == 0)
        if lod == 0:
            for o in bpy.context.scene.objects:
                o.hide_render = o not in (low, high)
            high.hide_set(False)
            bake(low, high, size, os.path.join(out_dir, name + "_bake.png"), ao_distance)
            for o in [o for o in bpy.context.scene.objects if o.name.startswith("high")]:
                bpy.data.objects.remove(o, do_unlink=True)
        low.hide_set(True)
        low.hide_render = True
        lods.append(low)
    for o in lods:
        o.hide_set(False)
    for mount, at in mounts.items():
        empty = bpy.data.objects.new("mount_" + mount, None)
        empty.location = B(at)
        bpy.context.collection.objects.link(empty)
    # The bake image nodes must not travel with the file.
    for mat in bpy.data.materials:
        node = mat.node_tree.nodes.get("bake")
        if node:
            mat.node_tree.nodes.remove(node)
    bpy.ops.export_scene.gltf(filepath=os.path.join(out_dir, name + ".glb"), export_format="GLB",
                              export_yup=True, export_tangents=False, export_materials="EXPORT",
                              export_normals=True, export_texcoords=True, export_animations=False)
    print("PART %s: %s triangles" % (name, [triangles(o) for o in lods]))


def blob(name, mat, rings, lod, creases=(), levels=(2, 1, 0), bevel_width=0.0):
    """A smooth closed body from a coarse cage of rings, for steel tanks, boxes and lamp shells.

    creases lists (ring index or None for all, point index, value) for edges running front to back.
    """
    n = len(rings[0])
    verts = [p for r in rings for p in r]
    faces = []
    for k in range(len(rings) - 1):
        for i in range(n):
            a, b = k * n + i, k * n + (i + 1) % n
            faces.append((a, b, b + n, a + n))
    faces.append(tuple(range(n)))
    faces.append(tuple(range(len(rings) * n - 1, (len(rings) - 1) * n - 1, -1)))
    obj = new_object(name, verts, faces, mat)
    recalc_outward(obj)
    me = obj.data
    if creases:
        index = {tuple(sorted(e.vertices)): e.index for e in me.edges}
        attr = me.attributes.new("crease_edge", "FLOAT", "EDGE")
        values = [0.0] * len(me.edges)
        for ring, point, value in creases:
            for k in range(len(rings) - 1) if ring is None else []:
                values[index[tuple(sorted((k * n + point, (k + 1) * n + point)))]] = value
            if ring is not None:
                for i in range(n):
                    values[index[tuple(sorted((ring % len(rings) * n + i, ring % len(rings) * n + (i + 1) % n)))]] = value
        attr.data.foreach_set("value", values)
    level = levels[lod] + (1 if HIGH else 0)
    if level > 0:
        sub = obj.modifiers.new("sub", "SUBSURF")
        sub.levels = sub.render_levels = level
        sub.use_creases = True
        apply_modifier(obj, sub)
    finish(obj, lod, bevel_width)
    return obj
