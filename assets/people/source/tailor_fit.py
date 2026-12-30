"""Fallen clothes become a game's: panels, pictures, bones. blender -b <name>_fallen.blend --python fit.py -- <body.npz> <figure.glb> <out folder> <name>"""
import sys, os, runpy
import bpy, bmesh
import numpy as np
from mathutils import Vector
from mathutils.kdtree import KDTree
from mathutils.bvhtree import BVHTree
BODY, FIGURE, OUT, NAME = sys.argv[sys.argv.index("--") + 1:][:4]
HERE = os.path.dirname(os.path.abspath(__file__)); SIZE = 2048
src = open(os.path.join(HERE, "tailor.py"), encoding="utf8").read()
D = np.load(BODY); ORDER = [str(o) for o in D["order"]]; PAR = [str(p) for p in D["parents"]]; HEADS = D["heads"]
F = [[int(i) for i in f if i >= 0] for f in D["faces"]]
used = np.unique([i for f in F for i in f]); new = -np.ones(len(D["points"]), int); new[used] = np.arange(len(used))
P = D["points"][used]; W = D["weights"][used]; F = [[int(new[i]) for i in f] for f in F]
exec(src[src.index("def about_y"):src.index("def mesh(name")])
Q = pose(P, W, END)
def coords(ob):
    a = np.empty(len(ob.data.vertices) * 3); ob.data.vertices.foreach_get("co", a); return a.reshape(-1, 3)
shirt, pants, body = (bpy.data.objects[n] for n in ("Shirt", "Trousers", "Body"))
for o in (shirt, pants): o.modifiers.clear(); o.vertex_groups.clear()
hips = HEADS[ORDER.index("Hips")]
# The shirt lies over the trousers, 6 mm at least.
def over(ob, under, least):
    bvh = BVHTree.FromObject(under, bpy.context.evaluated_depsgraph_get()); p = coords(ob); moved = 0
    for _ in range(3):
        for i in range(len(p)):
            hit = bvh.find_nearest(p[i], 0.09)
            if hit[0] is None: continue
            d = (Vector(p[i]) - hit[0]).dot(hit[1])
            if d < least: p[i] += np.array(hit[1]) * (least - d); moved += 1
    ob.data.vertices.foreach_set("co", p.ravel()); ob.data.update(); print("over", moved)
over(shirt, pants, 0.007)
hem = np.percentile(coords(shirt)[:, 2], 1)
def drop(ob, gone):
    bm = bmesh.new(); bm.from_mesh(ob.data); bmesh.ops.delete(bm, geom=[f for f in bm.faces if gone(f.calc_center_median())], context="FACES"); bm.to_mesh(ob.data); bm.free()
drop(pants, lambda c: c.z > hem + 0.075)
tree = KDTree(len(Q))
for i, q in enumerate(Q): tree.insert(q, i)
tree.balance()
idx = lambda *n: [i for i, b in enumerate(ORDER) if any(k in b for k in n)]
def edges_of(ob): return np.array([e.vertices[:] for e in ob.data.edges])
def even(v, e, rounds):
    n = len(v); c = np.zeros(n); np.add.at(c, e[:, 0], 1); np.add.at(c, e[:, 1], 1); c = np.maximum(c, 1)
    for _ in range(rounds):
        t = np.zeros_like(v); np.add.at(t, e[:, 0], v[e[:, 1]]); np.add.at(t, e[:, 1], v[e[:, 0]]); v = 0.5 * v + 0.5 * (t / (c if v.ndim == 1 else c[:, None]))
    return v
HOLD = {}
for ob in (shirt, pants):
    p = coords(ob); w = np.zeros((len(p), len(ORDER)))
    for k, q in enumerate(p):
        for _c, i, d in tree.find_n(q, 5): w[k] += W[i] / (d + 0.004)
    w[:, idx("LowerArm", "Hand", "Thumb", "Index", "Middle", "Ring", "Little")] = 0
    if ob is shirt:
        torso = p[:, 2] < hips[2] + 0.02
        w[np.ix_(torso, idx("Arm"))] = 0  # an arm that hangs beside the hem does not hold it
        legs = idx("Leg", "Foot", "Toes"); held = w[:, legs].sum(1) * 0.35; w[:, legs] *= 0.65; w[:, ORDER.index("Hips")] += held
    else:
        for s, o in (("Left", 1), ("Right", -1)): w[np.ix_(p[:, 0] * o > 0.012, idx(s))] = 0
        w[:, idx("Arm", "Shoulder", "Chest", "Toes", "Foot")] = 0
    w += 1e-9 * (np.arange(len(ORDER)) == ORDER.index("Hips")); w /= w.sum(1, keepdims=True); w = even(w, edges_of(ob), 6)
    top = np.argsort(-w, axis=1)[:, 4:]; np.put_along_axis(w, top, 0, axis=1); HOLD[ob.name] = w / w.sum(1, keepdims=True)
# Panels: front and back, sleeves; seams where they meet.
def panels(ob):
    p = coords(ob); e = edges_of(ob); me = ob.data
    if ob is shirt:
        arm = even(HOLD["Shirt"][:, idx("UpperArm")].sum(1), e, 14); sleeve = arm > 0.62
        field = even(p[:, 1] - np.interp(p[:, 2], [0.8, 1.2, 1.45], [0.02, 0.03, 0.012]), e, 40); front = field > 0
        axis = np.where(sleeve, 2 + (p[:, 0] > 0), front.astype(int))
        # a sleeve is open along its inside
        inner = even(np.where(p[:, 0] > 0, 1, -1) * p[:, 0] - (0.2 + (1.41 - p[:, 2]) * 0.32), e, 6)
        lab = axis * 2 + np.where(sleeve, (front & sleeve).astype(int), 0)
    else:
        field = even(p[:, 1] - np.interp(p[:, 2], [0.0, 0.5, 0.95], [0.03, 0.02, 0.02]), e, 40); front = field > 0
        lab = front.astype(int) * 2 + (p[:, 0] > 0)
    face = np.array([np.bincount(lab[list(f.vertices)]).argmax() for f in me.polygons]); by = {}
    for f in me.polygons:
        for k in f.edge_keys: by.setdefault(k, []).append(face[f.index])
    seam = np.zeros(len(p), bool); rim = np.zeros(len(p), bool)
    inside = np.zeros(len(p), bool)
    if ob is shirt:
        for s in ("Left", "Right"):
            a, b2 = (pose(HEADS[ORDER.index(s + n)][None], np.eye(len(ORDER))[[ORDER.index(s + "UpperArm")]], END)[0] for n in ("UpperArm", "LowerArm"))
            t = np.clip((p - a) @ (b2 - a) / ((b2 - a) @ (b2 - a)), 0, 1.2); d = p - (a + t[:, None] * (b2 - a)); inside |= sleeve & ((p[:, 0] < 0) == (a[0] < 0)) & (d[:, 0] * np.sign(a[0]) < 0)
    for x in me.edges:
        ls = by.get(tuple(sorted(x.vertices[:])), by.get(x.key, []))
        x.use_seam = len(set(ls)) > 1
        if x.use_seam and ob is shirt and min(ls) >= 4 and ls[0] // 2 == ls[1] // 2: x.use_seam = bool(inside[list(x.vertices)].all())
        if x.use_seam: seam[list(x.vertices)] = True
        if len(ls) == 1: rim[list(x.vertices)] = True
    # how far from the line, measured along the cloth: the field over its slope
    n = len(p); g = np.zeros(n); c = np.zeros(n); d = np.abs(field[e[:, 0]] - field[e[:, 1]]) / np.maximum(np.linalg.norm(p[e[:, 0]] - p[e[:, 1]], axis=1), 1e-5)
    for k in (0, 1): np.maximum.at(g, e[:, k], d)
    line = np.abs(field) / np.maximum(even(g, e, 4), 0.25)
    if ob is shirt:
        line = np.where(sleeve & ~inside, 1.0, line); line = np.minimum(line, np.abs(arm - 0.62) / 0.62 * 0.09)
    return seam, rim, line
def away(ob, marks, most=0.08):
    p = coords(ob); out = np.full(len(p), most); ids = np.nonzero(marks)[0]
    if not len(ids): return out
    t = KDTree(len(ids)); [t.insert(p[i], int(i)) for i in ids]; t.balance()
    return np.minimum([t.find(q)[2] for q in p], most)
neck = HEADS[ORDER.index("Neck")]
for ob in (shirt, pants):
    seam, rim, line = panels(ob); p = coords(ob)
    collar = rim & (np.abs(p[:, 0]) < 0.14) & (p[:, 2] > neck[2] - 0.12) if ob is shirt else np.zeros(len(p), bool)
    marks = ob.data.color_attributes.new("Marks", "FLOAT_COLOR", "POINT")
    a = np.stack([away(ob, rim & ~collar), np.minimum(np.where(line < 0.03, line, np.maximum(away(ob, seam), 0.03)), 0.08), away(ob, collar), np.full(len(p), float(ob is pants))], 1); a[:, :3] /= 0.08
    marks.data.foreach_set("color", a.astype(np.float32).ravel())
    for i in range(len(ORDER)):
        g = ob.vertex_groups.new(name=ORDER[i])
        for v in np.nonzero(HOLD[ob.name][:, i] > 1e-4)[0]: g.add([int(v)], float(HOLD[ob.name][v, i]), "REPLACE")
bpy.ops.object.select_all(action="DESELECT")
for ob in (shirt, pants): ob.select_set(True)
bpy.context.view_layer.objects.active = shirt; bpy.ops.object.join(); low = shirt; low.name = "Clothes"
low.data.materials.clear()
high = low.copy(); high.data = low.data.copy(); high.name = "High"; bpy.context.collection.objects.link(high)
high.modifiers.new("Fine", "SUBSURF").render_levels = 2; high.modifiers["Fine"].levels = 2
bpy.ops.object.select_all(action="DESELECT"); low.select_set(True); bpy.context.view_layer.objects.active = low
bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.uv.unwrap(method="ANGLE_BASED", margin=0.004)
bpy.ops.uv.average_islands_scale(); bpy.ops.uv.pack_islands(rotate=False, margin=0.004); bpy.ops.object.mode_set(mode="OBJECT")
low.data.uv_layers[0].name = "UVMap"
m = low.modifiers.new("Few", "DECIMATE"); m.ratio = min(1.0, 13000 / sum(len(f.vertices) - 2 for f in low.data.polygons)); m.use_collapse_triangulate = True
bpy.ops.object.modifier_apply(modifier="Few")
for f in low.data.polygons: f.use_smooth = True
print("CLOTHES %d triangles" % len(low.data.polygons))
# Pictures.
sc = bpy.context.scene; sc.render.engine = "CYCLES"; sc.cycles.samples = 48
pr = bpy.context.preferences.addons["cycles"].preferences
try:
    pr.compute_device_type = "OPTIX"; pr.get_devices(); [setattr(d, "use", True) for d in pr.devices]; sc.cycles.device = "GPU"
except Exception as e: print("cpu", e)
mat = bpy.data.materials.new("bake"); mat.use_nodes = True; nt = mat.node_tree; low.data.materials.append(mat); hm = bpy.data.materials.new("high"); hm.use_nodes = True; high.data.materials.append(hm)
node = nt.nodes.new("ShaderNodeTexImage"); nt.nodes.active = node
att = hm.node_tree.nodes.new("ShaderNodeAttribute"); att.attribute_name = "Marks"; em = hm.node_tree.nodes.new("ShaderNodeEmission"); outn = next(n for n in hm.node_tree.nodes if n.type == "OUTPUT_MATERIAL"); old = outn.inputs[0].links[0].from_socket
bk = sc.render.bake; bk.use_selected_to_active = True; bk.cage_extrusion = 0.010; bk.max_ray_distance = 0.025; bk.margin = 12
body.hide_render = True
if NAME: body.modifiers.clear()
high.select_set(True); low.select_set(True); bpy.context.view_layer.objects.active = low; got = {}
def bake(what, kind):
    im = bpy.data.images.new(what, SIZE, SIZE, alpha=True, float_buffer=True); im.colorspace_settings.name = "Non-Color"; node.image = im
    bpy.ops.object.bake(type=kind); a = np.empty(SIZE * SIZE * 4, np.float32); im.pixels.foreach_get(a); got[what] = a.reshape(SIZE, SIZE, 4)
bake("normal", "NORMAL"); bake("ao", "AO")
hm.node_tree.links.new(att.outputs["Color"], em.inputs[0]); hm.node_tree.links.new(em.outputs[0], outn.inputs[0]); sc.cycles.samples = 4; bake("marks", "EMIT")
c2 = hm.node_tree.links.new(att.outputs["Alpha"], em.inputs[0]); bake("which", "EMIT")
np.savez_compressed(os.path.join(OUT, NAME + "_bakes.npz"), **{k: v[..., :3].astype(np.float16) for k, v in got.items()})
# Back to the pose of the figure, on its bones.
order = [g.name for g in low.vertex_groups]; w = np.zeros((len(low.data.vertices), len(ORDER)))
for v in low.data.vertices:
    for g in v.groups: w[v.index, ORDER.index(order[g.group])] = g.weight
w /= np.maximum(w.sum(1, keepdims=True), 1e-9)
flat = pose(coords(low), w, END, back=True); low.data.vertices.foreach_set("co", flat.ravel()); low.data.update()
if "Marks" in low.data.color_attributes: low.data.color_attributes.remove(low.data.color_attributes["Marks"])
low.data.materials.clear()
for o in list(bpy.data.objects):
    if o is not low: bpy.data.objects.remove(o)
bpy.ops.import_scene.gltf(filepath=FIGURE)
arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
for o in list(bpy.data.objects):
    if o.type == "MESH" and o is not low: bpy.data.objects.remove(o)
low.name = "Clothes"; low.data.name = "Clothes"; low.parent = arm; low.modifiers.new("Armature", "ARMATURE").object = arm
bpy.ops.object.select_all(action="DESELECT"); low.select_set(True); arm.select_set(True)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, NAME + ".glb"), export_format="GLB", use_selection=True, export_yup=True, export_skins=True, export_animations=False, export_materials="NONE", export_tangents=True, export_def_bones=False)
print("FITTED", NAME, os.path.getsize(os.path.join(OUT, NAME + ".glb")) // 1000, "kB")
