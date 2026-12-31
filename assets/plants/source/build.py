"""Builds every plant and rock: textures, then one .glb per kind with near, mid and far.

    blender --background --factory-startup --python assets/plants/source/build.py
    blender ... --python assets/plants/source/build.py -- grass_straw boulder_a    (only these)

The textures are always repainted; a partial build keeps the other models and far tiles.
"""
import json
import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.dont_write_bytecode = True

import bpy  # noqa: E402
import numpy as np  # noqa: E402

import impostor  # noqa: E402
import plants  # noqa: E402
import rocks  # noqa: E402
import textures  # noqa: E402
from common import Builder, read_png, write_png  # noqa: E402

OUT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# level ranges in metres: near ends, middle ends, far ends
DISTANCES = {
    "tree": (45.0, 130.0, 900.0),
    "shrub": (20.0, 48.0, 300.0),
    "grass": (22.0, 42.0, 95.0),
    "bush": (18.0, 34.0, 450.0),
    "ground": (20.0, 38.0, 70.0),
    "wood": (25.0, 55.0, 130.0),
    "crop": (30.0, 80.0, 600.0),
    "rock": (40.0, 140.0, 900.0),
}


# How much of the bush country each kind makes up, for the canopy map.
CANOPY = {"bush_sand_olive": 3, "bush_croton": 3, "bush_searsia": 4, "bush_wild_olive": 2, "climber": 1,
          "leleshwa_a": 1, "tree_round_a": 0.6}


# These get two more far crowns each, in tiles of their own (see impostor.place).
SHAPED = ["leleshwa_a", "bush_sand_olive", "bush_croton", "bush_searsia", "bush_wild_olive", "climber",
          "tree_round_a", "tree_round_b"]


def to_blender(points):
    a = np.array(points, dtype=float)
    return np.stack((a[:, 0], -a[:, 2], a[:, 1]), axis=1)


def material(name):
    return bpy.data.materials.get(name) or bpy.data.materials.new(name)


def make_object(name, builder):
    positions, normals, uvs, uv2s, colours, faces, slots = [], [], [], [], [], [], []
    mesh = bpy.data.meshes.new(name)
    for slot, (key, surface) in enumerate(sorted(builder.surfaces.items())):
        base = len(positions)
        positions += surface.position
        normals += surface.normal
        uvs += surface.uv
        uv2s += surface.uv2
        colours += surface.colour
        faces += [tuple(i + base for i in f) for f in surface.faces]
        slots += [slot] * len(surface.faces)
        mesh.materials.append(material(key))
    mesh.from_pydata(to_blender(positions).tolist(), [], faces)
    mesh.polygons.foreach_set("material_index", slots)
    mesh.polygons.foreach_set("use_smooth", [True] * len(faces))
    loops = np.zeros(len(mesh.loops), int)
    mesh.loops.foreach_get("vertex_index", loops)
    for layer_name, data in (("UVMap", uvs), ("UV2", uv2s)):
        layer = mesh.uv_layers.new(name=layer_name)
        flat = np.array(data, dtype=np.float32)[loops]
        flat[:, 1] = 1.0 - flat[:, 1]  # the exporter flips V back
        layer.data.foreach_set("uv", flat.ravel())
    attribute = mesh.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
    attribute.data.foreach_set("color", np.array(colours, dtype=np.float32).ravel())
    mesh.color_attributes.active_color = attribute
    mesh.normals_split_custom_set_from_vertices(to_blender(normals).tolist())
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def export(kind, levels):
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj)
    for mesh in list(bpy.data.meshes):
        bpy.data.meshes.remove(mesh)
    for name, builder in zip(("near", "mid", "far"), levels):
        make_object(name, builder)
    bpy.ops.export_scene.gltf(
        filepath=os.path.join(OUT, kind + ".glb"), export_format="GLB", export_tangents=True,
        export_vertex_color="ACTIVE", export_materials="EXPORT", export_animations=False, export_yup=True)


def describe(kind, levels, category, density, collision):
    """Small stones stop being drawn long before boulders do."""
    low, high = levels[0].bounds()
    return {
        "kind": kind,
        "category": category,
        "height": round(float(high[1]), 3),
        "radius": round(float(max(abs(low[0]), abs(high[0]), abs(low[2]), abs(high[2]))), 3),
        "triangles": [b.triangles() for b in levels],
        "distances": list((28.0, 60.0, 160.0) if category == "rock" and float(high[1]) < 0.55
                          else DISTANCES[category]),
        "density": density,
        "collision": collision,
    }


def main():
    start = time.time()
    wanted = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    unknown = [k for k in wanted if k not in plants.PLANTS and k not in rocks.ROCKS]
    if unknown:
        raise SystemExit("unknown kinds: " + ", ".join(unknown))
    painted = textures.paint_all(OUT)
    print("textures %.1fs" % (time.time() - start))
    built = {}
    far_path = os.path.join(OUT, "tex_far.png")
    json_path = os.path.join(OUT, "plants.json")
    previous = None
    if wanted:
        with open(json_path) as handle:
            before = json.load(handle)
        built = {entry["kind"]: entry for entry in before["kinds"]}
        canopy_before = before["canopy"]
        previous = read_png(far_path)
        rows = impostor.ROWS * impostor.TILE
        if previous.shape[0] < rows:  # more rows since: the old tiles stay where they are
            previous = np.vstack((previous, np.zeros((rows - previous.shape[0],) + previous.shape[1:])))
        if previous.shape[0] != rows:
            raise SystemExit("tex_far.png has another layout: run a full build")
    if impostor.place(len(plants.PLANTS) - 1) >= impostor.COLUMNS * impostor.ROWS or 2 * len(SHAPED) > impostor.SHAPES:
        raise SystemExit("tex_far.png has no room for more")
    sheet = impostor.Sheet(painted, previous)
    for slot, (kind, spec) in enumerate(plants.PLANTS.items()):
        if wanted and kind not in wanted:
            continue
        _, _, category, _, radius, density = spec
        near, mid = plants.grow(kind, 0), plants.grow(kind, 1)
        # Ground cover lies flat, where upright far cards would show nothing.
        billboard = None
        if category == "ground":
            far = plants.grow(kind, 2)
        else:
            far, billboard = sheet.far(Builder, near, category, slot)
            billboard["soil"] = 0.22 if category == "grass" else 0.0
            if kind in SHAPED:
                first = 2 * SHAPED.index(kind)
                billboard["more"] = [sheet.far(Builder, near, category, -1 - first - i, i + 1)[1] for i in range(2)]
            billboard["shrink"] = [68.0, 97.0] if category == "grass" else (
                [DISTANCES[category][2] * 0.8, DISTANCES[category][2]] if category != "tree" else [0.0, 0.0])
        levels = [near, mid, far]
        collision = {"type": "none"}
        if radius > 0.0:
            top = float(near.bounds()[1][1])
            collision = {"type": "cylinder", "radius": radius, "height": round(min(top * 0.6, 6.0), 2)}
        export(kind, levels)
        built[kind] = describe(kind, levels, category, density, collision)
        if billboard:
            built[kind]["billboard"] = billboard
        print(kind, built[kind]["triangles"], built[kind]["height"], built[kind]["radius"])
    for kind, spec in rocks.ROCKS.items():
        if wanted and kind not in wanted:
            continue
        levels = [rocks.grow(kind, lod) for lod in range(3)]
        export(kind, levels)
        built[kind] = describe(kind, levels, "rock", spec[3], {"type": spec[2]})
        print(kind, built[kind]["triangles"], built[kind]["height"], built[kind]["radius"])
    write_png(far_path, sheet.image)
    if wanted and not set(wanted) & set(CANOPY):  # nothing in the canopy has changed
        mean = canopy_before["colour"]
    else:
        grown = {name: (plants.grow(name, 0), weight) for name, weight in CANOPY.items()}
        means = []
        for suffix, seed in (("", 77), ("_b", 1201)):
            colour_map, normal_map, mean = impostor.canopy(painted, grown, seed)
            write_png(os.path.join(OUT, "tex_canopy%s.png" % suffix), colour_map)
            write_png(os.path.join(OUT, "tex_canopy%s_normal.png" % suffix), normal_map)
            means.append(mean)
        mean = [round(sum(m[i] for m in means) / len(means), 4) for i in range(3)]
    meta = [built[kind] for kind in list(plants.PLANTS) + list(rocks.ROCKS) if kind in built]
    with open(json_path, "w", newline="\n") as handle:
        json.dump({"kinds": meta, "canopy": {
            "tile_metres": impostor.CANOPY_METRES, "height_metres": impostor.CANOPY_HEIGHT,
            "colour": mean}}, handle, indent=1)
    print("total %.1fs" % (time.time() - start))


main()
