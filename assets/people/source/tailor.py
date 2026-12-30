"""Cuts a loose shirt and trousers round a body with the arms down, and lets them fall: blender -b --python tailor.py -- <body.npz> <out folder> <name>
TOP=1: the shirt only, over the trousers the figure has. Bodies come from build_people.py with BODIES set."""
import sys, os, time
import bpy, bmesh
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree
BODY, OUT, NAME = sys.argv[sys.argv.index("--") + 1:][:3]
os.makedirs(OUT, exist_ok=True)
D = np.load(BODY); ORDER = [str(o) for o in D["order"]]; PAR = [str(p) for p in D["parents"]]; HEADS = D["heads"]
F = [[int(i) for i in f if i >= 0] for f in D["faces"]]
used = np.unique([i for f in F for i in f]); new = -np.ones(len(D["points"]), int); new[used] = np.arange(len(used))
P = D["points"][used]; W = D["weights"][used]; F = [[int(new[i]) for i in f] for f in F]
TOP = bool(os.environ.get("TOP"))
if TOP:
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    from slim_hips import shaped
    P = shaped(P, NAME)
at = lambda b: HEADS[ORDER.index(b)]

CELL = float(os.environ.get("CELL", 0.0145)); STIFF = float(os.environ.get("STIFF", 0.5)); GROW = float(os.environ.get("GROW", 0.02)); FRAMES = int(os.environ.get("FRAMES", 70))

def about_y(a):
    c, s = np.cos(a), np.sin(a); return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])
def about_x(a):
    c, s = np.cos(a), np.sin(a); return np.array([[1, 0, 0], [0, c, -s], [0, s, c]])
def matrices(arm, leg, knee=0.0, elbow=0.0):
    a, l, k, e = np.radians([arm, leg, knee, elbow])
    own = {"LeftUpperArm": about_y(-a), "RightUpperArm": about_y(a), "LeftUpperLeg": about_y(l) @ about_x(k * 0.5), "RightUpperLeg": about_y(-l) @ about_x(k * 0.5),
           "LeftLowerLeg": about_x(-k), "RightLowerLeg": about_x(-k), "LeftLowerArm": rot_z(-e), "RightLowerArm": rot_z(e)}
    done = {}
    for i, b in enumerate(ORDER):
        up = done.get(PAR[i], np.eye(4)); m = np.eye(4)
        if b in own: m[:3, :3] = own[b]; m[:3, 3] = HEADS[i] - own[b] @ HEADS[i]
        done[b] = up @ m
    return np.stack([done[b] for b in ORDER])
def rot_z(a):
    c, s = np.cos(a), np.sin(a); return np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])
START, BENT, END = matrices(42, 8), matrices(60, 6, 55, 40), matrices(74, 4, 0, 14)
def pose(p, w, M=START, back=False):
    m = np.einsum("vb,bij->vij", w, M)
    if back: m = np.linalg.inv(m)
    return np.einsum("vij,vj->vi", m, np.c_[p, np.ones(len(p))])[:, :3]
def mesh(name, p, f):
    me = bpy.data.meshes.new(name); me.from_pydata([tuple(q) for q in p], [], [list(x) for x in f]); me.update()
    ob = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(ob); return ob
def coords(ob):
    a = np.empty(len(ob.data.vertices) * 3); ob.data.vertices.foreach_get("co", a); return a.reshape(-1, 3)
def normals(ob):
    a = np.empty(len(ob.data.vertices) * 3); ob.data.vertices.foreach_get("normal", a); return a.reshape(-1, 3)
bpy.ops.wm.read_factory_settings(use_empty=True)
Q = pose(P, W); body = mesh("Body", Q, F)
for e in body.data.polygons: e.use_smooth = True
SIDE = {s: [i for i, b in enumerate(ORDER) if b.startswith(s) and any(k in b for k in ("Arm", "Hand", "Thumb", "Index", "Middle", "Ring", "Little"))] for s in ("Left", "Right")}
tree = KDTree(len(Q))
for i, q in enumerate(Q): tree.insert(q, i)
tree.balance()
def weights_at(points, n=6):
    out = np.zeros((len(points), W.shape[1]))
    for k, p in enumerate(points):
        for _c, i, d in tree.find_n(p, n): out[k] += W[i] / (d + 0.004)
    return out / out.sum(1, keepdims=True)
elbow = {s: pose(at(s + "LowerArm")[None], np.eye(len(ORDER))[[ORDER.index(s + "UpperArm")]])[0] for s in SIDE}
shoulder = {s: at(s + "UpperArm") for s in SIDE}
def smooth_step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def grown(ease, legs=False):
    p = Q + normals(body) * ease[:, None]
    if legs: p = straight(p)
    ob = mesh("grown", p, F); me = ob.data; me.remesh_voxel_size = CELL; me.remesh_voxel_adaptivity = 0
    bpy.context.view_layer.objects.active = ob; ob.select_set(True)
    bpy.ops.object.voxel_remesh(); return ob
def straight(p):
    """Trouser legs are tubes: from the knee down they do not follow the calf."""
    p = p.copy()
    for s in SIDE:
        k, f = (pose(at(s + b)[None], np.eye(len(ORDER))[[ORDER.index(s + b)]])[0] for b in ("LowerLeg", "Foot"))
        mine = (p[:, 0] < 0) == (k[0] < 0); t = np.clip((p[:, 2] - f[2]) / (k[2] - f[2]), -1, 1.6)
        mid = f + (k - f) * t[:, None]; d = p - mid; d[:, 2] = 0; r = np.linalg.norm(d, axis=1)
        want = np.maximum(r, 0.068 + 0.012 * np.clip(t, 0, 1)); mix = smooth_step(1.5, 0.9, t) if False else 1 - smooth_step(0.95, 1.5, t)
        by = np.where(mine, 1 + (want / np.maximum(r, 1e-4) - 1) * mix, 1)
        p[:, :2] = np.where(mine[:, None], mid[:, :2] + d[:, :2] * by[:, None], p[:, :2])
    return p
def relax(ob, rounds):
    bm = bmesh.new(); bm.from_mesh(ob.data)
    for _ in range(rounds): bmesh.ops.smooth_vert(bm, verts=[v for v in bm.verts if not v.is_boundary], factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    bm.to_mesh(ob.data); bm.free()
def cut(ob, where, normal, gone):
    """A straight cut, and away with the faces beyond it for which gone(middles) is true."""
    bm = bmesh.new(); bm.from_mesh(ob.data); n = Vector(normal).normalized(); w = Vector(where)
    bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=w, plane_no=n, dist=CELL * 0.12)
    c = np.array([f.calc_center_median()[:] for f in bm.faces]); far = (c - np.array(w)) @ np.array(n) > 0; far &= gone(c)
    bmesh.ops.delete(bm, geom=[f for f, x in zip(list(bm.faces), far) if x], context="FACES"); bm.to_mesh(ob.data); bm.free()
def off_line(c, a, way):
    n = way / np.linalg.norm(way); d = c - a
    return np.linalg.norm(d - (d @ n)[:, None] * n, axis=1)
def biggest(ob):
    bm = bmesh.new(); bm.from_mesh(ob.data); left = set(bm.verts); best = []
    while left:
        s = [left.pop()]; part = list(s)
        while s:
            for e in s.pop().link_edges:
                for v in e.verts:
                    if v in left: left.remove(v); s.append(v); part.append(v)
        if len(part) > len(best): best = part
    keep = set(best); bmesh.ops.delete(bm, geom=[v for v in bm.verts if v not in keep], context="VERTS")
    bmesh.ops.dissolve_degenerate(bm, dist=CELL * 0.2, edges=bm.edges[:]); bm.normal_update(); bm.to_mesh(ob.data); bm.free()
def fall(ob, pins, grow, frames, stiff, bend):
    g = ob.vertex_groups.new(name="Pin")
    for i in np.nonzero(pins > 0)[0]: g.add([int(i)], float(pins[i]), "REPLACE")
    m = ob.modifiers.new("Cloth", "CLOTH"); s = m.settings; c = m.collision_settings
    s.quality = 8; s.mass = 0.18; s.tension_stiffness = s.compression_stiffness = stiff; s.shear_stiffness = stiff * 0.35; s.bending_stiffness = bend
    s.tension_damping = s.compression_damping = 8; s.shear_damping = 5; s.bending_damping = 0.5; s.air_damping = 2
    s.vertex_group_mass = "Pin"; s.pin_stiffness = 1.0; s.shrink_min = -grow
    c.use_collision = True; c.distance_min = 0.003; c.collision_quality = 4; c.use_self_collision = True; c.self_distance_min = 0.003
    m.point_cache.frame_start = 1; m.point_cache.frame_end = frames
    t = time.time()
    for f in range(1, frames + 1): bpy.context.scene.frame_set(f)
    dg = bpy.context.evaluated_depsgraph_get(); me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    ob.modifiers.clear(); ob.vertex_groups.clear(); ob.data = me
    print("FELL %s: %d corners, %.0f s" % (ob.name, len(me.vertices), time.time() - t))
def finish(ob, rounds):
    """Irons out the smallest creases and runs the hems straight, but never into the body."""
    n = len(ob.data.vertices); e = np.array([x.vertices[:] for x in ob.data.edges]); uses = np.zeros(len(e), int); key = {tuple(sorted(x)): i for i, x in enumerate(e.tolist())}
    for f in ob.data.polygons:
        for k in f.edge_keys: uses[key[tuple(sorted(k))]] += 1
    rim = e[uses == 1]; on = np.zeros(n, bool); on[rim.ravel()] = True; p = coords(ob)
    def mean(p, e):
        t = np.zeros((n, 3)); c = np.zeros(n)
        for a, b in ((0, 1), (1, 0)): np.add.at(t, e[:, a], p[e[:, b]]); np.add.at(c, e[:, a], 1)
        return t / np.maximum(c, 1)[:, None]
    for _ in range(14): p[on] = p[on] * 0.4 + mean(p, rim)[on] * 0.6
    for _ in range(rounds):
        for k in (0.5, -0.52): m = mean(p, e); p[~on] += k * (m - p)[~on]
    bvh = BVHTree.FromPolygons([tuple(x) for x in Q], F)
    for i in range(n):
        c, nn, _f, _d = bvh.find_nearest(p[i])
        d = (Vector(p[i]) - c).dot(nn)
        if d < 0.004: p[i] = np.array(Vector(p[i]) + nn * (0.004 - d))
    ob.data.vertices.foreach_set("co", p.ravel()); ob.data.update()
body.shape_key_add(name="Basis")
def key(name, M, frames):
    k = body.shape_key_add(name=name); k.data.foreach_set("co", pose(P, W, M).ravel())
    for f, v in frames: k.value = v; k.keyframe_insert("value", frame=f)
key("Bent", BENT, ((6, 0), (FRAMES * 0.33, 1), (FRAMES * 0.62, 0))); key("End", END, ((FRAMES * 0.33, 0), (FRAMES * 0.62, 1)))
def stands():
    """The body as it stands in the end."""
    global Q; Q = pose(P, W, END); bpy.context.scene.frame_set(FRAMES)
body.modifiers.new("Hit", "COLLISION"); body.collision.thickness_outer = 0.003; body.collision.cloth_friction = float(os.environ.get("RUB", 1 if NAME.startswith("woman") else 12))  # on wider hips cloth that grips piles up
hips, neck, chest = at("Hips"), at("Neck"), at("UpperChest")
arms = W[:, SIDE["Left"] + SIDE["Right"]].sum(1)
# The shirt.
low = smooth_step(neck[2] - 0.12, hips[2], Q[:, 2])
ease = 0.007 + float(os.environ.get("LOOSE", 0.030)) * smooth_step(0, 1, np.clip((neck[2] - 0.12 - Q[:, 2]) / (neck[2] - 0.12 - hips[2]), 0, 1))
ease = ease * (1 - arms) + 0.021 * arms
shirt = grown(ease); shirt.name = "Shirt"
for s, sign in (("Left", -1), ("Right", 1)):
    way = elbow[s] - shoulder[s]
    cut(shirt, shoulder[s] + way * 0.80, way, lambda c, s=s, way=way: off_line(c, shoulder[s], way) < 0.15)
cut(shirt, (0, 0, hips[2] - float(os.environ.get("LONG", 0.03 if NAME in ("woman6", "woman7") else 0.075))), (0, 0, -1), lambda c: np.ones(len(c), bool))
cut(shirt, (0, 0, neck[2] - 0.012), (0, 0.42, 1), lambda c: np.abs(c[:, 0]) < 0.115)
biggest(shirt); relax(shirt, 25)
p = coords(shirt); HELD = weights_at(p)  # by which bones, while the arms are still away from the sides
near_neck = np.array([1.0 if (abs(q[0]) < 0.12 and q[2] + 0.42 * q[1] > neck[2] - 0.022) else 0.0 for q in p])
# The trousers.
z = Q[:, 2]; ease = 0.010 + 0.017 * smooth_step(hips[2] - 0.05, hips[2] - 0.35, z) if False else 0.006 + 0.016 * np.clip((hips[2] - z) / 0.45, 0, 1)
ease = np.where(z < 0.12, 0.034, ease)
pants = grown(ease, True); pants.name = "Trousers"
cut(pants, (0, 0, hips[2] + 0.055), (0, 0, 1), lambda c: np.ones(len(c), bool))
cut(pants, (0, 0, 0.088), (0, 0, -1), lambda c: np.ones(len(c), bool))
biggest(pants); relax(pants, 25)
q = coords(pants); waist = (q[:, 2] > hips[2] + 0.025).astype(float)
body_only = body
shirt.hide_viewport = True
if not TOP: fall(pants, waist, GROW * 1.8, FRAMES, 40, 1.1 * STIFF)
shirt.hide_viewport = False
# The shirt falls over hips that wear trousers already.
body.modifiers.clear(); bpy.context.scene.frame_set(1); nn = normals(body)
over = 0.016 * (1 - smooth_step(hips[2] + 0.055, hips[2] + 0.10, Q[:, 2])) * (arms < 0.5)
wide = body.copy(); wide.data = body.data.copy(); wide.name = "Wide"; bpy.context.collection.objects.link(wide)
# Without the cleft: cloth that gets in there is caught and gathers into a knot.
EDGES = np.array([e.vertices[:] for e in body.data.edges]); many = np.maximum(np.bincount(EDGES.ravel(), minlength=len(Q)), 1)[:, None]
hip = ((1 - smooth_step(hips[2] + 0.09, hips[2] + 0.16, Q[:, 2])) * smooth_step(hips[2] - 0.34, hips[2] - 0.22, Q[:, 2]) * (arms < 0.5))[:, None]
def plain(a):
    for _ in range(60):
        t = np.zeros_like(a); np.add.at(t, EDGES[:, 0], a[EDGES[:, 1]]); np.add.at(t, EDGES[:, 1], a[EDGES[:, 0]])
        a = a + hip * (t / many - a) * 0.5
    return a
nn = plain(nn); nn /= np.maximum(np.linalg.norm(nn, axis=1, keepdims=True), 1e-6)
for k in wide.data.shape_keys.key_blocks:
    a = np.empty(len(Q) * 3, np.float32); k.data.foreach_get("co", a); a = a.reshape(-1, 3).astype(float); b = plain(a)
    k.data.foreach_set("co", (b + nn * (over + 0.008 * hip[:, 0])[:, None]).astype(np.float32).ravel())
wide.modifiers.new("Hit", "COLLISION"); wide.collision.thickness_outer = 0.003; wide.collision.cloth_friction = 8
fall(shirt, near_neck, GROW, FRAMES, 25, 0.9 * STIFF)
pants.modifiers.clear(); bpy.data.objects.remove(wide)
stands()
for ob in (shirt, pants):
    finish(ob, 3)
    for e in ob.data.polygons: e.use_smooth = True
np.save(os.path.join(OUT, NAME + "_held.npy"), HELD)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, NAME + "_fallen.blend"))
if TOP: sys.exit()
for ob in (shirt, pants):
    ob.modifiers.new("Fine", "SUBSURF").render_levels = 2
# A plain look.
sc = bpy.context.scene; sc.render.engine = "CYCLES"; sc.cycles.samples = 24; sc.cycles.use_denoising = True
try:
    pr = bpy.context.preferences.addons["cycles"].preferences; pr.compute_device_type = "OPTIX"; pr.get_devices()
    for d in pr.devices: d.use = True
    sc.cycles.device = "GPU"
except Exception as e: print("cpu", e)
def mat(name, c, ob):
    m = bpy.data.materials.new(name); m.use_nodes = True; b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED"); b.inputs["Base Color"].default_value = (*c, 1); b.inputs["Roughness"].default_value = 0.85; ob.data.materials.clear(); ob.data.materials.append(m)
mat("skin", (0.16, 0.085, 0.055), body); mat("shirt", (0.55, 0.52, 0.46), shirt); mat("pants", (0.07, 0.10, 0.17), pants)
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; w.node_tree.nodes["Background"].inputs[0].default_value = (0.5, 0.55, 0.62, 1); w.node_tree.nodes["Background"].inputs[1].default_value = 0.5
s = bpy.data.lights.new("s", "SUN"); s.energy = 4.5; s.angle = 0.1; so = bpy.data.objects.new("s", s); so.rotation_euler = (np.radians(-48), np.radians(25), 0); sc.collection.objects.link(so)
cam = bpy.data.cameras.new("c"); cam.lens = 70; co = bpy.data.objects.new("c", cam); sc.collection.objects.link(co); sc.camera = co
sc.render.resolution_x, sc.render.resolution_y = 560, 900
for n, a in (("front", 20), ("back", 200)):
    v = Vector((np.sin(np.radians(a)) * 4.6, np.cos(np.radians(a)) * 4.6, 1.15)); co.location = v
    co.rotation_euler = (Vector((0, 0, 0.88)) - v).to_track_quat("-Z", "Y").to_euler()
    sc.render.filepath = os.path.join(OUT, "%s_%s.png" % (NAME, n)); bpy.ops.render.render(write_still=True)
print("TAILORED", NAME)
