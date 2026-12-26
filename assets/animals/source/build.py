"""Builds the animals from nothing but the code here:

    blender --background --factory-startup --python assets/animals/source/build.py -- <kind> [options]

<kind> is the name of an animal file here (see README.md). Writes assets/animals/<kind>.glb, its
images and <kind>.json. Options: "keep" leaves the painted images as they are; "shape <file.glb>"
stops after a plain grey model, for judging the outline."""
import hashlib
import importlib
import math
import os
import pickle
import tempfile
import sys
import time

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.dont_write_bytecode = True

import kit  # noqa: E402

OUT = os.path.dirname(HERE)
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


def make_object(name, verts, faces):
    data = bpy.data.meshes.new(name)
    data.from_pydata(verts.tolist(), [], faces.tolist())
    data.polygons.foreach_set("use_smooth", [True] * len(data.polygons))
    data.update()
    obj = bpy.data.objects.new(name, data)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def arrays(obj):
    data = obj.data
    verts = np.array([v.co for v in data.vertices], float)
    faces = np.array([p.vertices for p in data.polygons], int)
    return verts, faces


def decimate(verts, faces, triangles, keep=None):
    """keep: a weight per vertex, 1 where the triangles must stay small."""
    obj = make_object("tmp", verts, faces)
    mod = obj.modifiers.new("d", "DECIMATE")
    mod.ratio = min(1.0, triangles / len(faces))
    mod.use_collapse_triangulate = True
    if keep is not None:
        group = obj.vertex_groups.new(name="k")
        for i in range(len(verts)):
            group.add([i], float(keep[i]), "REPLACE")
        mod.vertex_group = group.name
        mod.invert_vertex_group = True
        mod.vertex_group_factor = 0.7
    graph = bpy.context.evaluated_depsgraph_get()
    made = bpy.data.meshes.new_from_object(obj.evaluated_get(graph))
    v = np.array([p.co for p in made.vertices], float)
    f = np.array([p.vertices for p in made.polygons], int)
    bpy.data.objects.remove(obj)
    bpy.data.meshes.remove(made)
    return v, f


def skin(animal):
    """The body as one closed surface."""
    step = animal.VOXEL
    f, origin = kit.field(animal.masses(), animal.BOUNDS[0], animal.BOUNDS[1], step)
    verts, faces = kit.mesh_field(f, origin, step)
    verts, faces = kit.largest_shell(verts, faces)
    verts = kit.relax(verts, kit.adjacency(faces), animal.RELAX, (0.55, -0.57))
    if hasattr(animal, "refine"):
        verts = animal.refine(verts, faces)
    global FIELD
    FIELD = (f, origin, step)
    return verts, faces




def TOP(y, z, out):
    """The skin under or over a place on the neck's midline, found along `out` in the field."""
    f, origin, step = FIELD
    reach = np.arange(0.22, -0.22, -0.003)
    points = np.array((0.0, y, z)) + out[None] * reach[:, None]
    ids = np.clip(np.round((points - origin) / step).astype(int), 0, np.array(f.shape) - 1)
    inside = f[ids[:, 0], ids[:, 1], ids[:, 2]] < 0
    h = reach[np.argmax(inside)] if inside.any() else 0.0
    return y + out[1] * h, z + out[2] * h


def cached(animal):
    """Where the shaped pieces are kept between the runs of one staged build: the name changes with
    any of the files that shape them."""
    mark = hashlib.md5()
    for name in sorted(["build.py", "kit.py"] + [s for s in animal.SOURCES if "coat" not in s and "motion" not in s]):
        with open(os.path.join(HERE, name), "rb") as handle:
            mark.update(handle.read())
    folder = os.path.join(tempfile.gettempdir(), "rr_animals")
    os.makedirs(folder, exist_ok=True)
    return os.path.join(folder, "%s_%s.pickle" % (animal.NAME, mark.hexdigest()[:12]))


def shape(animal):
    """[(piece, vertices, faces)], the skin first."""
    cat = getattr(animal, "CAT", None)
    store = cached(animal) if getattr(animal, "STAGED", False) else None
    if store and os.path.exists(store):
        with open(store, "rb") as handle:
            everything, kept = pickle.load(handle)
        for name, value in kept.items():
            setattr(cat, name, value)
        print("PART shape as built before", flush=True)
        return everything
    verts, faces = skin(animal)
    print("PART skin %d at %.0f s" % (len(faces), time.process_time()), flush=True)
    made = animal.parts(False, TOP)
    spent = sum(len(p[2]) for p in made)
    near_v, near_f = decimate(verts, faces, animal.TARGETS["near"] - spent, animal.dense_places(verts))
    print("PART parts %d body %d at %.0f s" % (spent, len(near_f), time.process_time()), flush=True)
    everything = [("body", near_v, near_f)] + made
    # what making the pieces leaves behind in the animal for later steps
    kept = {name: getattr(cat, name) for name in getattr(cat, "KEPT", ())}
    if store:
        with open(store, "wb") as handle:
            pickle.dump((everything, kept), handle)
    return everything


def main():
    animal = importlib.import_module(ARGS[0])
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj)
    everything = shape(animal)
    if "shape" in ARGS:
        for i, (name, v, f) in enumerate(everything):
            make_object("%s%d" % (name, i), v, f)
        bpy.ops.export_scene.gltf(filepath=os.path.join(ARGS[-1]), export_format="GLB", export_yup=True)
        print("PART sizes %s" % animal.sizes(everything[0][1]))
        return
    sys.modules["build"] = sys.modules[__name__]
    import assemble
    assemble.run(animal, everything)


main()
