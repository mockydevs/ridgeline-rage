# The three boda boda shades. Run from this folder:
#   blender --background --factory-startup --python make_shades.py
# Makes shade_county.glb, shade_curved.glb and shade_home.glb. Each has "Near" (one surface for
# each material) and "Far" (one surface). The floor is at 0, the front faces -Y here (+Z in Godot),
# and posts and slab reach down past the floor so that they stand on uneven ground.
import math
import os
import random

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
WIDE = 7.0  # along the road
DEEP = 2.7
COLOURS = {  # name: (sRGB, roughness, metallic)
    "paint": ((0.10, 0.42, 0.22), 0.55, 0.0),  # the game repaints this one
    "iron": ((0.56, 0.58, 0.60), 0.42, 0.55),
    "rust": ((0.42, 0.20, 0.09), 0.8, 0.25),
    "concrete": ((0.43, 0.41, 0.37), 0.95, 0.0),
    "wood": ((0.36, 0.24, 0.13), 0.9, 0.0),
    "board": ((0.86, 0.85, 0.79), 0.7, 0.0),
    "ink": ((0.07, 0.07, 0.08), 0.6, 0.0),
    "trim": ((0.93, 0.72, 0.07), 0.5, 0.0),
}


def linear(c):
    return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c)


def material(name):
    found = bpy.data.materials.get(name)
    if found:
        return found
    colour, rough, metal = COLOURS[name]
    made = bpy.data.materials.new(name)
    made.use_nodes = True
    made.use_backface_culling = False
    shader = made.node_tree.nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = linear(colour) + (1.0,)
    shader.inputs["Roughness"].default_value = rough
    shader.inputs["Metallic"].default_value = metal
    return made


parts = []


def add(name, verts, faces, mat):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([Vector(v) for v in verts], [], faces)
    mesh.materials.append(material(mat))
    thing = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(thing)
    parts.append(thing)
    return thing


def box(size, at, mat, turn=None, soft=0.0):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=size, verts=bm.verts)
    if soft > 0.0:
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=soft, segments=1, affect="EDGES")
    if turn:
        bmesh.ops.rotate(bm, matrix=turn, verts=bm.verts)
    bmesh.ops.translate(bm, vec=at, verts=bm.verts)
    bm.verts.ensure_lookup_table()
    verts = [v.co.copy() for v in bm.verts]
    faces = [[v.index for v in f.verts] for f in bm.faces]
    bm.free()
    return add("box", verts, faces, mat)


def pole(a, b, r0, r1, mat, around=8, rough=0.0):
    a, b = Vector(a), Vector(b)
    way = (b - a).normalized()
    side = way.orthogonal().normalized()
    other = way.cross(side)
    rings = 2 if rough == 0.0 else 5
    verts = []
    for i in range(rings):
        t = i / (rings - 1)
        bend = Vector((random.uniform(-1, 1), random.uniform(-1, 1), 0)) * rough if 0 < i < rings - 1 else Vector()
        r = r0 + (r1 - r0) * t
        for k in range(around):
            angle = math.tau * k / around
            verts.append(a.lerp(b, t) + bend + (side * math.cos(angle) + other * math.sin(angle)) * r)
    faces = []
    for i in range(rings - 1):
        for k in range(around):
            j = (k + 1) % around
            faces.append([i * around + k, i * around + j, (i + 1) * around + j, (i + 1) * around + k])
    faces.append([k for k in range(around)][::-1])
    faces.append([(rings - 1) * around + k for k in range(around)])
    return add("pole", verts, faces, mat)


def sheet(x0, x1, profile, mat, ripple=0.028, pitch=0.19):
    """Corrugated iron: `profile` is (y, z) points from front to back, the ribs running with it."""
    steps = max(2, int(round((x1 - x0) / (pitch / 4.0))))
    verts = []
    for i in range(steps + 1):
        x = x0 + (x1 - x0) * i / steps
        lift = ripple * math.sin(math.tau * (x - x0) / pitch)
        for y, z in profile:
            verts.append((x, y, z + lift))
    n = len(profile)
    faces = []
    for i in range(steps):
        for k in range(n - 1):
            a = i * n + k
            faces.append([a, a + n, a + n + 1, a + 1])
    return add("sheet", verts, faces, mat)


def lettering(text, centre, height, mat, width=None, wobble=0.0):
    """Upright, facing the front; each letter a little off, as a sign writer leaves them."""
    letters = []
    for letter in text:
        curve = bpy.data.curves.new("l", "FONT")
        curve.body = letter
        curve.size = height / 0.72
        curve.align_x = "CENTER"
        curve.resolution_u = 2
        curve.offset = height * 0.035
        thing = bpy.data.objects.new("l", curve)
        bpy.context.collection.objects.link(thing)
        bpy.context.view_layer.update()
        mesh = bpy.data.meshes.new_from_object(thing.evaluated_get(bpy.context.evaluated_depsgraph_get()))
        wide = (max(v.co.x for v in mesh.vertices) - min(v.co.x for v in mesh.vertices)) if mesh.vertices else height * 0.45
        letters.append((mesh, wide))
        bpy.data.objects.remove(thing)
    gap = height * 0.16
    total = sum(w for _, w in letters) + gap * (len(letters) - 1)
    squeeze = min(1.0, width / total) if width else 1.0
    x = -total * 0.5
    for mesh, wide in letters:
        if mesh.vertices:
            turn = Matrix.Rotation(random.uniform(-wobble, wobble), 4, "Z")
            size = 1.0 + random.uniform(-wobble, wobble)
            verts = []
            for v in mesh.vertices:
                p = turn @ (v.co * size)
                verts.append((centre[0] + (x + wide * 0.5 + p.x) * squeeze, centre[1], centre[2] - height * 0.5 + p.y))
            add("letter", verts, [list(p.vertices) for p in mesh.polygons], mat)
        x += wide + gap


def disc(x, centre_y, centre_z, radius, thick, mat, around=36):
    pole((x - thick * 0.5, centre_y, centre_z), (x + thick * 0.5, centre_y, centre_z), radius, radius, mat, around)


def ring(x, centre_y, centre_z, radius, tube_r, mat, around=36):
    verts, faces = [], []
    for i in range(around):
        a = math.tau * i / around
        for k in range(8):
            b = math.tau * k / 8
            r = radius + tube_r * math.cos(b)
            verts.append((x + tube_r * math.sin(b), centre_y + r * math.cos(a), centre_z + r * math.sin(a)))
    for i in range(around):
        j = (i + 1) % around
        for k in range(8):
            m = (k + 1) % 8
            faces.append([i * 8 + k, j * 8 + k, j * 8 + m, i * 8 + m])
    add("ring", verts, faces, mat)


def slab(width, depth):
    box((width, depth, 0.31), (0, 0, -0.145), "concrete", soft=0.025)


def bench(y, width, seat_mat, leg_mat):
    for k in range(3):
        box((width, 0.11, 0.045), (0, y - 0.13 + 0.13 * k, 0.47), seat_mat, soft=0.008)
    for i in range(5):
        x = -width * 0.5 + 0.12 + (width - 0.24) * i / 4
        box((0.07, 0.36, 0.68), (x, y, 0.11), leg_mat)


def county():
    front, back = -DEEP * 0.5, DEEP * 0.5
    slab(WIDE + 0.5, DEEP + 0.5)
    for i in range(4):
        x = -WIDE * 0.5 + 0.1 + (WIDE - 0.2) * i / 3
        pole((x, front + 0.1, -0.25), (x, front + 0.1, 2.44), 0.045, 0.045, "paint", 10)
        pole((x, back - 0.1, -0.25), (x, back - 0.1, 2.12), 0.045, 0.045, "paint", 10)
        pole((x, front + 0.1, 2.40), (x, back - 0.1, 2.08), 0.03, 0.03, "paint", 8)
    for y, z in ((front + 0.1, 2.42), (back - 0.1, 2.10)):
        pole((-WIDE * 0.5, y, z), (WIDE * 0.5, y, z), 0.035, 0.035, "paint", 8)
    sheet(-WIDE * 0.5 - 0.3, WIDE * 0.5 + 0.3, [(front - 0.35, 2.54), (back + 0.25, 2.13)], "iron")
    # The fascia board with its name.
    box((WIDE + 0.62, 0.035, 0.38), (0, front - 0.37, 2.40), "paint")
    box((4.3, 0.012, 0.29), (0, front - 0.393, 2.40), "board")
    lettering("BODA BODA SHADE", (0, front - 0.403, 2.40), 0.19, "ink", width=4.0, wobble=0.04)
    # Half wall at the back and a little way round the ends, capped.
    box((WIDE, 0.07, 0.95), (0, back - 0.05, 0.47), "paint")
    box((WIDE + 0.08, 0.11, 0.05), (0, back - 0.05, 0.97), "trim")
    for side in (-1, 1):
        box((0.07, 1.0, 0.95), (side * (WIDE * 0.5 - 0.05), back - 0.55, 0.47), "paint")
        box((0.11, 1.04, 0.05), (side * (WIDE * 0.5 - 0.05), back - 0.55, 0.97), "trim")
    bench(back - 0.42, WIDE - 0.7, "wood", "paint")


def curved():
    front, back = -DEEP * 0.5, DEEP * 0.5
    slab(WIDE + 0.6, DEEP + 0.4)
    arch = []
    for i in range(13):
        t = i / 12
        arch.append((front - 0.3 + (DEEP + 0.55) * t, 2.34 + 0.52 * math.sin(math.pi * t)))
    sheet(-WIDE * 0.5, WIDE * 0.5, arch, "iron", 0.022, 0.19)
    for x in (-WIDE * 0.5 + 0.05, -WIDE / 6, WIDE / 6, WIDE * 0.5 - 0.05):
        for i in range(12):
            a, b = arch[i], arch[i + 1]
            pole((x, a[0], a[1] - 0.05), (x, b[0], b[1] - 0.05), 0.028, 0.028, "paint", 8)
    for y in (front + 0.12, back - 0.12):
        for x in (-WIDE / 6, WIDE / 6):
            pole((x, y, -0.25), (x, y, 2.45), 0.045, 0.045, "paint", 10)
        pole((-WIDE * 0.5, y, 2.42), (WIDE * 0.5, y, 2.42), 0.035, 0.035, "paint", 8)
    for side in (-1, 1):
        x = side * (WIDE * 0.5 + 0.04)
        disc(x, 0.0, 1.36, 1.36, 0.11, "trim")
        ring(x, 0.0, 1.36, 1.37, 0.06, "paint")
        ring(x + side * 0.06, 0.0, 1.36, 0.95, 0.025, "paint")
    box((4.0, 0.03, 0.34), (0, front - 0.05, 2.22), "board")
    lettering("BODABODA STAGE", (0, front - 0.07, 2.22), 0.19, "ink", width=3.7, wobble=0.04)
    box((WIDE - 0.2, 0.05, 0.62), (0, back - 0.08, 0.72), "paint")
    bench(back - 0.45, WIDE - 0.9, "wood", "paint")


def home():
    front, back = -DEEP * 0.5, DEEP * 0.5
    for i in range(4):
        x = -WIDE * 0.5 + 0.15 + (WIDE - 0.3) * i / 3
        for y, top in ((front + 0.12, 2.36), (back - 0.12, 2.05)):
            lean = (random.uniform(-0.04, 0.04), random.uniform(-0.04, 0.04))
            pole((x, y, -0.25), (x + lean[0], y + lean[1], top), 0.075, 0.055, "wood", 8, 0.015)
        pole((x, front - 0.2, 2.36), (x, back + 0.1, 2.05), 0.045, 0.04, "wood", 6, 0.01)
    for y, z in ((front + 0.12, 2.39), (back - 0.12, 2.09)):
        pole((-WIDE * 0.5 - 0.15, y, z), (WIDE * 0.5 + 0.15, y, z), 0.05, 0.045, "wood", 7, 0.012)
    # Roof sheets of different ages, laid unevenly.
    x = -WIDE * 0.5 - 0.3
    n = 0
    while x < WIDE * 0.5 + 0.2:
        wide = random.uniform(0.8, 0.95)
        lift = random.uniform(0.0, 0.035)
        sheet(x, x + wide, [(front - 0.38 - random.uniform(0, 0.12), 2.50 + lift),
                            (back + 0.22 + random.uniform(0, 0.08), 2.11 + lift + (n % 2) * 0.012)],
              "iron" if n in (2, 6) else "rust")
        x += wide - 0.06
        n += 1
    # Back wall of old sheets, ribs upright.
    x = -WIDE * 0.5
    n = 0
    while x < WIDE * 0.5 - 0.1:
        wide = min(random.uniform(0.75, 0.9), WIDE * 0.5 - x)
        steps = max(4, int(wide / 0.048))
        top = 1.45 + random.uniform(-0.12, 0.1)
        verts = []
        for i in range(steps + 1):
            px = x + wide * i / steps
            d = 0.022 * math.sin(math.tau * (px - x) / 0.19)
            verts += [(px, back - 0.04 + d, 0.12), (px, back - 0.04 + d, top)]
        add("wall", verts, [[i * 2, i * 2 + 2, i * 2 + 3, i * 2 + 1] for i in range(steps)],
            "iron" if n == 4 else "rust")
        x += wide
        n += 1
    # A plank bench on stumps, and the name on a nailed-up board.
    for k in range(2):
        box((WIDE - 1.0, 0.15, 0.05), (random.uniform(-0.05, 0.05), back - 0.55 + 0.16 * k, 0.44), "wood",
            soft=0.012)
    for i in range(4):
        x = -WIDE * 0.5 + 0.7 + (WIDE - 1.4) * i / 3
        pole((x, back - 0.47, -0.2), (x, back - 0.47, 0.42), 0.09, 0.08, "wood", 8, 0.006)
    tilt = Matrix.Rotation(0.012, 3, "Y")
    box((3.5, 0.04, 0.36), (0, front - 0.03, 2.17), "board", turn=tilt, soft=0.008)
    lettering("BODA BODA STAGE", (0, front - 0.06, 2.17), 0.19, "ink", width=3.2, wobble=0.09)


def far_shape(kind):
    main = {"county": "paint", "curved": "iron", "home": "rust"}[kind]
    front, back = -DEEP * 0.5, DEEP * 0.5
    mine = []
    start = len(parts)
    if kind == "curved":
        arch = [(front - 0.3, 2.34), (-0.6, 2.80), (0.6, 2.80), (back + 0.25, 2.34)]
        sheet(-WIDE * 0.5, WIDE * 0.5, arch, main, 0.0, 14.0)
        # Dark, or far off the round ends shine like pale discs against the hills.
        for side in (-1, 1):
            disc(side * (WIDE * 0.5 + 0.04), 0.0, 1.36, 1.38, 0.1, "paint", 10)
    else:
        sheet(-WIDE * 0.5 - 0.3, WIDE * 0.5 + 0.3, [(front - 0.38, 2.52), (back + 0.24, 2.12)], main, 0.0, 14.0)
        box((WIDE, 0.08, 1.2), (0, back - 0.05, 0.6), main)
    for x in (-WIDE * 0.5 + 0.15, WIDE * 0.5 - 0.15):
        for y in (front + 0.12, back - 0.12):
            box((0.09, 0.09, 2.6), (x, y, 1.05), main)
    mine = parts[start:]
    del parts[start:]
    return mine


def join(things, name):
    bpy.ops.object.select_all(action="DESELECT")
    for thing in things:
        thing.select_set(True)
    bpy.context.view_layer.objects.active = things[0]
    bpy.ops.object.join()
    things[0].name = name
    things[0].data.name = name
    return things[0]


for kind, make in (("county", county), ("curved", curved), ("home", home)):
    random.seed(7)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    parts.clear()
    make()
    near = join(list(parts), "Near")
    parts.clear()
    far = join(far_shape(kind), "Far")
    bpy.ops.export_scene.gltf(filepath=os.path.join(HERE, "shade_%s.glb" % kind), export_format="GLB",
                              export_apply=True, export_texcoords=False)
    for thing in (near, far):
        thing.data.calc_loop_triangles()
        print("SHADE", kind, thing.name, len(thing.data.loop_triangles), "triangles",
              len(thing.data.materials), "materials")
