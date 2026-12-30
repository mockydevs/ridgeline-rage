"""Fallen clothes become a game's: panels, pictures, bones. blender -b <name>_fallen.blend --python fit.py -- <body.npz> <figure.glb> <out folder> <name>"""
import sys, os, heapq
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
TOP = bool(os.environ.get("TOP"))
if TOP:
    sys.path.insert(0, HERE)
    from slim_hips import shaped
    P = shaped(P, NAME)
exec(src[src.index("def about_y"):src.index("def mesh(name")])
Q = pose(P, W, END)
def coords(ob):
    a = np.empty(len(ob.data.vertices) * 3); ob.data.vertices.foreach_get("co", a); return a.reshape(-1, 3)
shirt, pants, body = (bpy.data.objects[n] for n in ("Shirt", "Trousers", "Body"))
for o in (shirt, pants): o.modifiers.clear(); o.vertex_groups.clear()
def own_trousers():
    """The lower piece of the figure's suit, or a skirt that is a part of its own, with the arms down as the shirt fell: an object and its weights."""
    before = set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath=FIGURE); came = [o for o in bpy.data.objects if o not in before]
    suit = next(o for part in ("Skirt", "Clothes") for o in came if o.type == "MESH" and o.name.startswith(part)); p = np.array([suit.matrix_world @ v.co for v in suit.data.vertices]); w = np.zeros((len(p), len(ORDER)))
    for v in suit.data.vertices:
        for g in v.groups: w[v.index, ORDER.index(suit.vertex_groups[g.group].name)] = g.weight
    _u, same = np.unique(np.round(p, 4), axis=0, return_inverse=True); same = same.ravel(); up = np.arange(same.max() + 1)
    def root(x):
        while up[x] != x: up[x] = up[up[x]]; x = up[x]
        return x
    faces = [list(f.vertices) for f in suit.data.polygons]
    for f in faces:
        for i in f[1:]: up[root(same[i])] = root(same[f[0]])
    of = np.array([root(k) for k in same]); lowest = of[p[:, 2].argmin()]; keep = np.nonzero(of == lowest)[0]; to = -np.ones(len(p), int); to[keep] = np.arange(len(keep))
    faces = [[int(to[i]) for i in f] for f in faces if of[f[0]] == lowest]
    for o in came: bpy.data.objects.remove(o)
    w = w[keep] / np.maximum(w[keep].sum(1, keepdims=True), 1e-9); q = pose(p[keep], w, END)
    me = bpy.data.meshes.new("Own"); me.from_pydata([tuple(x) for x in q], [], faces); me.update()
    ob = bpy.data.objects.new("Own", me); bpy.context.collection.objects.link(ob); return ob, w
if TOP:
    bpy.data.objects.remove(pants); pants, PANTS = own_trousers()
hips = HEADS[ORDER.index("Hips")]
# The shirt lies over the trousers, 6 mm at least.
def over(ob, under, least):
    bvh = BVHTree.FromObject(under, bpy.context.evaluated_depsgraph_get()); p = coords(ob); moved = 0
    for _ in range(3):
        for i in range(len(p)):
            hit = bvh.find_nearest(p[i], 0.09)
            if hit[0] is None: continue
            d = (Vector(p[i]) - hit[0]).dot(hit[1])
            # Above the waistband only its edge is near: a push that ended all at once left a shelf round the hips.
            much = min(1.0, max(0.0, 1.0 - (p[i][2] - hit[0].z - 0.004) / 0.06)) if TOP else 1.0
            if d < least and much > 0: p[i] += np.array(hit[1]) * (least - d) * much; moved += 1
    ob.data.vertices.foreach_set("co", p.ravel()); ob.data.update(); print("over", moved)
def even(v, e, rounds):
    n = len(v); c = np.zeros(n); np.add.at(c, e[:, 0], 1); np.add.at(c, e[:, 1], 1); c = np.maximum(c, 1)
    for _ in range(rounds):
        t = np.zeros_like(v); np.add.at(t, e[:, 0], v[e[:, 1]]); np.add.at(t, e[:, 1], v[e[:, 0]]); v = 0.5 * v + 0.5 * (t / (c if v.ndim == 1 else c[:, None]))
    return v
if TOP:
    HELD = np.load(os.path.join(OUT, NAME + "_held.npy")); assert len(HELD) == len(shirt.data.vertices)
    # Crushed cloth under the arms is black and tears when they swing: smooth there.
    e0 = np.array([e.vertices[:] for e in shirt.data.edges]); p0 = coords(shirt); arm0 = even(HELD[:, [i for i, b in enumerate(ORDER) if "Arm" in b]].sum(1), e0, 4)
    pit = even(np.where(p0[:, 2] < HEADS[ORDER.index("LeftUpperArm")][2] - 0.05, np.clip(5 * arm0 * (1 - arm0), 0, 1), 0), e0, 5)[:, None]
    for _ in range(60): p0 += pit * (even(p0, e0, 1) - p0)
    shirt.data.vertices.foreach_set("co", p0.ravel()); shirt.data.update()
over(shirt, pants, 0.012 if TOP else 0.007)
def hang(p, much):
    """Loose cloth hangs straight from one wide place to the next and falls plumb from the widest: it follows neither the waist nor what is under the hips."""
    body0 = 1 - np.clip(3 * arm0, 0, 1); top = HEADS[ORDER.index("LeftUpperArm")][2] - 0.13; low = p[:, 2].min()
    on = (body0 > 0.5) & (p[:, 2] < top + 0.02); mid = np.median(p[on][:, :2], axis=0); d = p[:, :2] - mid; r = np.linalg.norm(d, axis=1)
    A, Z = 48, 28; a = (np.arctan2(d[:, 1], d[:, 0]) / (2 * np.pi) % 1.0) * A; z = np.clip((p[:, 2] - low) / (top - low), 0, 1) * (Z - 1)
    wide = np.zeros((A, Z)); np.maximum.at(wide, (a[on].astype(int) % A, np.round(z[on]).astype(int)), r[on])
    for k in range(A):
        have = np.nonzero(wide[k])[0]
        if len(have): wide[k] = np.interp(np.arange(Z), have, wide[k][have])
    line = wide.copy()
    for k in range(A):
        for n in range(Z):  # the straight line over every dip
            for m in range(n):
                t = np.arange(m, n + 1); line[k, m:n + 1] = np.maximum(line[k, m:n + 1], wide[k, m] + (wide[k, n] - wide[k, m]) * (t - m) / (n - m))
        line[k] = np.maximum.accumulate(line[k][::-1])[::-1]  # never narrower further down
    grow = line / np.maximum(wide, 1e-4)
    for _ in range(3): grow = (np.roll(grow, 1, 0) + 2 * grow + np.roll(grow, -1, 0)) / 4
    k0 = np.floor(a).astype(int) % A; f = (a % 1.0)[:, None]; n0 = np.minimum(z.astype(int), Z - 2); g = z - n0
    at_z = lambda k: grow[k, n0] * (1 - g) + grow[k, n0 + 1] * g
    by = at_z(k0) * (1 - f[:, 0]) + at_z((k0 + 1) % A) * f[:, 0]
    fade = body0 * np.clip((top - p[:, 2]) / 0.08, 0, 1); out = p.copy(); out[:, :2] = mid + d * (1 + (by - 1) * much * fade)[:, None]; return out
def iron(ob, p, rounds):
    """Cloth crushed into itself is a dark spot in the picture: smooth where neighbouring faces fold back on each other."""
    me = ob.data; me.vertices.foreach_set("co", p.ravel()); me.update(); sharp = np.zeros(len(p)); by = {}
    for f in me.polygons:
        for k in f.edge_keys: by.setdefault(k, []).append(f.normal.copy())
    for k, n in by.items():
        if len(n) == 2 and n[0].dot(n[1]) < 0.35: sharp[list(k)] = 1
    print("crushed", int(sharp.sum())); sharp = np.clip(3 * even(sharp, e0, 4), 0, 1)[:, None]
    for _ in range(rounds): p = p + sharp * (even(p, e0, 1) - p)
    return p
def level(ob, p):
    """A sewn hem is an even line round the body, whatever the cloth above it does."""
    uses = {}
    for f in ob.data.polygons:
        for k in f.edge_keys: uses[k] = uses.get(k, 0) + 1
    edge = np.array(sorted({i for k, n in uses.items() if n == 1 for i in k})); edge = edge[p[edge, 2] < p[:, 2].min() + 0.16]
    mid = np.median(p[edge][:, :2], axis=0); a = np.arctan2(p[:, 1] - mid[1], p[:, 0] - mid[0]); order = edge[np.argsort(a[edge])]
    now = np.interp(a, a[order], p[order, 2], period=2 * np.pi); want = np.percentile(p[edge, 2], 35)
    near = np.clip(1 - (p[:, 2] - now) / 0.14, 0, 1); near = near * near * (3 - 2 * near) * (1 - np.clip(3 * arm0, 0, 1))
    print("hem from %.3f to %.3f, now %.3f" % (p[edge, 2].min(), p[edge, 2].max(), want)); p = p.copy(); p[:, 2] += (want - now) * near; return p
if TOP and NAME.startswith("woman"):
    band = np.percentile(coords(pants)[:, 2], 99); p0 = coords(shirt)
    there = even(np.clip(1 - np.abs(p0[:, 2] - band - 0.03) / 0.10, 0, 1) * (1 - np.clip(3 * arm0, 0, 1)), e0, 5)[:, None]
    for _ in range(40): p0 += there * (even(p0, e0, 1) - p0)  # no step where the push begins
    p0 = iron(shirt, hang(p0, 0.75), 40); p0 = iron(shirt, p0, 40)
    shirt.data.vertices.foreach_set("co", p0.ravel()); shirt.data.update(); over(shirt, pants, 0.016)
    p0 = level(shirt, coords(shirt)); shirt.data.vertices.foreach_set("co", p0.ravel()); shirt.data.update(); over(shirt, pants, 0.016)
hem = np.percentile(coords(shirt)[:, 2], 1)
def drop(ob, gone):
    bm = bmesh.new(); bm.from_mesh(ob.data); bmesh.ops.delete(bm, geom=[f for f in bm.faces if gone(f.calc_center_median())], context="FACES"); bm.to_mesh(ob.data); bm.free()
if not TOP: drop(pants, lambda c: c.z > hem + 0.075)
PARTS = (shirt,) if TOP else (shirt, pants)
tree = KDTree(len(Q))
for i, q in enumerate(Q): tree.insert(q, i)
tree.balance()
idx = lambda *n: [i for i, b in enumerate(ORDER) if any(k in b for k in n)]
def edges_of(ob): return np.array([e.vertices[:] for e in ob.data.edges])
HOLD = {}
if TOP:
    legs_tree = KDTree(len(PANTS))
    for i, q in enumerate(coords(pants)): legs_tree.insert(q, i)
    legs_tree.balance()
for ob in PARTS:
    p = coords(ob); w = np.zeros((len(p), len(ORDER)))
    for k, q in enumerate(p):
        for _c, i, d in tree.find_n(q, 5): w[k] += W[i] / (d + 0.004)
    if TOP: w = HELD.copy()
    w[:, idx("LowerArm", "Hand", "Thumb", "Index", "Middle", "Ring", "Little")] = 0
    if ob is shirt:
        torso = p[:, 2] < hips[2] + 0.02
        w[np.ix_(torso, idx("Arm"))] = 0  # an arm that hangs beside the hem does not hold it
        legs = idx("Leg", "Foot", "Toes"); held = w[:, legs].sum(1) * 0.35; w[:, legs] *= 0.65; w[:, ORDER.index("Hips")] += held
    else:
        for s, o in (("Left", 1), ("Right", -1)): w[np.ix_(p[:, 0] * o > 0.012, idx(s))] = 0
        w[:, idx("Arm", "Shoulder", "Chest", "Toes", "Foot")] = 0
    if TOP:  # what hangs over the trousers goes with them
        near = np.array([sum(PANTS[i] / (d + 0.004) for _c, i, d in legs_tree.find_n(q, 5)) for q in p]); near /= near.sum(1, keepdims=True)
        t = np.clip((hips[2] + 0.10 - p[:, 2]) / 0.08, 0, 1)[:, None]; t = t * t * (3 - 2 * t)
        w = even(w / np.maximum(w.sum(1, keepdims=True), 1e-9), edges_of(ob), 10) * (1 - t) + near * t
    w += 1e-9 * (np.arange(len(ORDER)) == ORDER.index("Hips")); w /= w.sum(1, keepdims=True); w = even(w, edges_of(ob), 1 if TOP else 6)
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
    inside = np.zeros(len(p), bool); LINE = {}
    if ob is shirt:
        for s in ("Left", "Right"):
            a, b2 = (pose(HEADS[ORDER.index(s + n)][None], np.eye(len(ORDER))[[ORDER.index(s + "UpperArm")]], END)[0] for n in ("UpperArm", "LowerArm"))
            LINE[2 + (a[0] > 0)] = (a[1] + b2[1]) / 2
            t = np.clip((p - a) @ (b2 - a) / ((b2 - a) @ (b2 - a)), 0, 1.2); d = p - (a + t[:, None] * (b2 - a)); inside |= sleeve & ((p[:, 0] < 0) == (a[0] < 0)) & (d[:, 0] * np.sign(a[0]) < 0)
    for x in me.edges:
        ls = by.get(tuple(sorted(x.vertices[:])), by.get(x.key, []))
        x.use_seam = len(set(ls)) > 1
        if x.use_seam and ob is shirt and min(ls) >= 4 and ls[0] // 2 == ls[1] // 2: x.use_seam = False
        if x.use_seam: seam[list(x.vertices)] = True
        if len(ls) == 1: rim[list(x.vertices)] = True
    if ob is shirt:  # each sleeve is open along one line on its inside, from the cuff to the armhole
        for s in (2, 3):
            mine = {i for f in me.polygons if face[f.index] // 2 == s for i in f.vertices}; near = {i: [] for i in mine}
            for a, b in e.tolist():
                if a in mine and b in mine:
                    far = np.linalg.norm(p[a] - p[b]) * (1 + 25 * float(~inside[a]) + 25 * float(~inside[b]) + 400 * (abs(p[a, 1] - LINE[s]) + abs(p[b, 1] - LINE[s])) ** 1.0 * 0.1)
                    near[a].append((b, far)); near[b].append((a, far))
            cost = {i: 0.0 for i in mine if rim[i]}; came = {}; heap = [(0.0, i) for i in cost]; heapq.heapify(heap); done = set()
            while heap:
                c0, i = heapq.heappop(heap)
                if i in done: continue
                done.add(i)
                if seam[i] and not rim[i]: break
                for j, far in near[i]:
                    if c0 + far < cost.get(j, 1e9): cost[j] = c0 + far; came[j] = i; heapq.heappush(heap, (c0 + far, j))
            path = set()
            while i in came: path.add(tuple(sorted((i, came[i])))); i = came[i]
            print("SLEEVE cut along %d edges" % len(path))
            for x in me.edges:
                if tuple(sorted(x.vertices[:])) in path: x.use_seam = True; seam[list(x.vertices)] = True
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
for ob in PARTS:
    seam, rim, line = panels(ob); p = coords(ob)
    collar = rim & (np.abs(p[:, 0]) < 0.14) & (p[:, 2] > neck[2] - 0.12) if ob is shirt else np.zeros(len(p), bool)
    marks = ob.data.color_attributes.new("Marks", "FLOAT_COLOR", "POINT")
    a = np.stack([away(ob, rim & ~collar), np.minimum(np.where(line < 0.03, line, np.maximum(away(ob, seam), 0.03)), 0.08), away(ob, collar), np.full(len(p), float(ob is pants))], 1); a[:, :3] /= 0.08
    marks.data.foreach_set("color", a.astype(np.float32).ravel())
    for i in range(len(ORDER)):
        g = ob.vertex_groups.new(name=ORDER[i])
        for v in np.nonzero(HOLD[ob.name][:, i] > 1e-4)[0]: g.add([int(v)], float(HOLD[ob.name][v, i]), "REPLACE")
bpy.ops.object.select_all(action="DESELECT")
if TOP: bpy.data.objects.remove(pants)
for ob in PARTS: ob.select_set(True)
bpy.context.view_layer.objects.active = shirt
if not TOP: bpy.ops.object.join()
low = shirt; low.name = "Clothes"
low.data.materials.clear()
high = low.copy(); high.data = low.data.copy(); high.name = "High"; bpy.context.collection.objects.link(high)
high.modifiers.new("Fine", "SUBSURF").render_levels = 2; high.modifiers["Fine"].levels = 2
bpy.ops.object.select_all(action="DESELECT"); low.select_set(True); bpy.context.view_layer.objects.active = low
bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.uv.unwrap(method="ANGLE_BASED", margin=0.004)
bpy.ops.uv.average_islands_scale(); bpy.ops.uv.pack_islands(rotate=False, margin=0.004); bpy.ops.object.mode_set(mode="OBJECT")
low.data.uv_layers[0].name = "UVMap"
m = low.modifiers.new("Few", "DECIMATE"); m.ratio = min(1.0, (6500 if TOP else 13000) / sum(len(f.vertices) - 2 for f in low.data.polygons)); m.use_collapse_triangulate = True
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
