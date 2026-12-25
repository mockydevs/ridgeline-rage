"""What a built animal must get right before it is judged by eye. Reads the .glb back, so it checks
what the game will get.

    blender --background --factory-startup --python assets/animals/source/checks.py -- <kind> [clip ...]

With clips named, only those are played (for runs that may not be long); the rest is checked each time."""
import importlib
import json
import os
import sys

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
MOST_BYTES = 12000000  # a kind's model, images and json together
sys.path.insert(0, HERE)
sys.dont_write_bytecode = True
from uvlayout import uv_hash  # noqa: E402

NAME = sys.argv[sys.argv.index("--") + 1]
ONLY = sys.argv[sys.argv.index("--") + 2:]
OUT = os.path.dirname(HERE)
failed = []


def check(ok, message):
    print("CHECK %s %s" % ("ok  " if ok else "FAIL", message), flush=True)
    if not ok:
        failed.append(message)


def mesh_arrays(obj, evaluated=False):
    if evaluated:
        source = obj.evaluated_get(bpy.context.evaluated_depsgraph_get())
        data = source.to_mesh()
    else:
        data = obj.data
    v = np.empty(len(data.vertices) * 3, np.float32)
    data.vertices.foreach_get("co", v)
    data.calc_loop_triangles()
    f = np.array([t.vertices for t in data.loop_triangles], int)
    world = np.array(obj.matrix_world)
    v = v.reshape(-1, 3) @ world[:3, :3].T + world[:3, 3]
    if evaluated:
        source.to_mesh_clear()
    return v, f


def closed(name, v, f):
    """Welds by place (the file splits vertices at seams), then every edge must join two faces that
    run it opposite ways, and every shell must hold a volume the right way out."""
    _, weld = np.unique(np.round(v, 5), axis=0, return_inverse=True)
    w = weld.reshape(-1)[f]
    w = w[(w[:, 0] != w[:, 1]) & (w[:, 1] != w[:, 2]) & (w[:, 2] != w[:, 0])]
    edges = np.concatenate([w[:, [0, 1]], w[:, [1, 2]], w[:, [2, 0]]])
    pairs, count = np.unique(np.sort(edges, 1), axis=0, return_counts=True)
    open_edges = int((count % 2).sum())
    directed = edges[:, 0].astype(np.int64) * (weld.max() + 1) + edges[:, 1]
    back = edges[:, 1].astype(np.int64) * (weld.max() + 1) + edges[:, 0]
    a, na = np.unique(directed, return_counts=True)
    b, nb = np.unique(back, return_counts=True)
    unmatched = len(np.setxor1d(a, b))
    check(open_edges == 0 and unmatched == 0, "%s: closed and wound one way (%d open, %d one-way edges)" % (name, open_edges, unmatched))
    # shells by joined vertices
    parent = np.arange(weld.max() + 1)
    while True:
        low = parent.copy()
        np.minimum.at(low, edges[:, 0], parent[edges[:, 1]])
        np.minimum.at(low, edges[:, 1], parent[edges[:, 0]])
        low = low[low]
        if np.array_equal(low, parent):
            break
        parent = low
    pos = np.zeros((weld.max() + 1, 3))
    pos[weld.reshape(-1)] = v
    shell = parent[w[:, 0]]
    volumes = []
    for s in np.unique(shell):
        t = pos[w[shell == s]]
        t = t - t.reshape(-1, 3).mean(0)
        volumes.append(np.einsum("ij,ij->i", t[:, 0], np.cross(t[:, 1], t[:, 2])).sum() / 6)
    check(min(volumes) > 0, "%s: none of %d shells is inside out" % (name, len(volumes)))


def main():
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj)
    bpy.context.scene.render.fps = 120
    bpy.ops.import_scene.gltf(filepath=os.path.join(OUT, NAME + ".glb"))
    animal = importlib.import_module(NAME)
    with open(os.path.join(OUT, NAME + ".json")) as handle:
        info = json.load(handle)
    rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    meshes = {o.name.split("_")[-1].split(".")[0]: o for o in bpy.data.objects if o.type == "MESH" and o.name.startswith(NAME + "_")}
    BUDGETS = animal.BUDGETS
    files = [NAME + ".glb", NAME + ".json", NAME + "_normal.jpg", NAME + "_rough.jpg"] + info["coats"]
    size = sum(os.path.getsize(os.path.join(OUT, file)) for file in files)
    laid = uv_hash(os.path.join(OUT, NAME + ".glb"))
    check(info.get("painted") == laid, "the pictures were painted for this unwrap (%s, model %s)" % (str(info.get("painted"))[:8], laid[:8]))
    check(size <= MOST_BYTES, "files %.2f MB of %.0f" % (size / 1e6, MOST_BYTES / 1e6))
    check(sorted(meshes) == sorted(BUDGETS), "four detail levels: %s" % sorted(meshes))
    # Blender's importer makes a second copy (.001) for the level that carries vertex colours
    check(len({m.name.split(".")[0] for o in meshes.values() for m in o.data.materials}) == 1, "one material")
    check(animal.BONES[0] <= len(rig.data.bones) <= animal.BONES[1], "%d bones" % len(rig.data.bones))
    rig.data.pose_position = "REST"
    bpy.context.view_layer.update()
    for name, budget in BUDGETS.items():
        v, f = mesh_arrays(meshes[name])
        check(len(f) <= budget, "%s: %d triangles of %d" % (name, len(f), budget))
        closed(name, v, f)

    # proportions, from the near mesh as it stands (the importer turns it back to Blender's axes)
    v, _ = mesh_arrays(meshes["near"])
    group = [meshes["near"].vertex_groups[max(p.groups, key=lambda g: g.weight).group].name for p in meshes["near"].data.vertices]
    no_tail = v[np.array([not g.startswith("tail") for g in group])]
    measured = animal.measure(v, no_tail)
    for key, want in animal.MEASURES.items():
        check(abs(measured[key] - want) <= 0.04 * want, "%s %.3f m, a real one %.2f" % (key, measured[key], want))

    # the clips
    rig.data.pose_position = "POSE"
    actions = {a.name.replace("_rig", ""): a for a in bpy.data.actions}
    check(sorted(actions) == sorted(info["clips"]), "clips: %s" % sorted(actions))
    body = meshes["near"]
    rest, _ = mesh_arrays(body)
    sole = {}
    for leg, at in info["soles"].items():
        want = np.array((at[0], -at[2], at[1]))
        flat = (rest[:, 2] < 0.004) & (np.linalg.norm(rest[:, :2] - want[:2], axis=1) < animal.SOLE_RADIUS)
        sole[leg] = np.nonzero(flat)[0]
        check(len(sole[leg]) >= 6, "%s: sole found" % leg)
    if rig.animation_data:
        for track in list(rig.animation_data.nla_tracks):
            rig.animation_data.nla_tracks.remove(track)
    else:
        rig.animation_data_create()
    for name, clip in info["clips"].items():
        if ONLY and name not in ONLY:
            continue
        action = actions[name]
        rig.animation_data.action = action
        if action.slots:
            rig.animation_data.action_slot = action.slots[0]
        frames = clip["frames"]
        first_frame = int(round(action.frame_range[0]))
        shots = []
        step = max(1, frames // 64)  # up to about 64 moments of each clip, and its end
        taken = list(range(0, frames, step)) + [frames]
        for frame in taken:
            bpy.context.scene.frame_set(first_frame + frame)
            shots.append(mesh_arrays(body, True)[0])
        shots = np.array(shots)
        if clip.get("once"):  # ends where the next clip begins
            after = actions[clip["into"]]
            rig.animation_data.action = after
            if after.slots:
                rig.animation_data.action_slot = after.slots[0]
            bpy.context.scene.frame_set(int(round(after.frame_range[0])))
            goal, what = mesh_arrays(body, True)[0], "ends in the first pose of " + clip["into"]
        else:
            goal, what = shots[0], "loop closes"
        loop = float(np.linalg.norm(goal - shots[-1], axis=1).max())
        check(loop < 0.003, "%s: %s (%.1f mm)" % (name, what, loop * 1000))
        low = float(shots[:, :, 2].min())
        check(low > -0.01, "%s: nothing under the ground (lowest %.1f mm)" % (name, low * 1000))
        worst = 0.0
        for leg, (at, duty) in clip["stance"].items():
            # world place of the sole while it stands: the body moves on at the stated speed
            held = []
            for i, frame in enumerate(taken[:-1]):
                since = (frame / frames - at) % 1.0
                if duty >= 1.0 or since <= duty - 0.5 / frames:
                    centre = shots[i][sole[leg]].mean(0)
                    centre[1] += clip["speed"] * since * clip["seconds"]
                    held.append(centre)
            held = np.array(held)
            if len(held) > 1:
                worst = max(worst, float(np.linalg.norm(held[:, None] - held[None], axis=2).max()))
        check(worst < 0.02, "%s: standing feet move %.1f mm at %.1f m/s" % (name, worst * 1000, clip["speed"]))
        up = [sum(int(shot[sole[leg], 2].min() > 0.02) for leg in sole) for shot in shots[:-1]]
        if clip.get("flight"):
            lifted = [n == 4 for n in up]
            check(sum(lifted) >= 1, "%s: all four off the ground in %d of %d moments" % (name, sum(lifted), len(lifted)))
        if "most_up" in clip:
            check(max(up) <= clip["most_up"], "%s: never more than %d feet up (%d)" % (name, clip["most_up"], max(up)))
    print("CHECK %d failed" % len(failed))
    sys.exit(1 if failed else 0)


main()
