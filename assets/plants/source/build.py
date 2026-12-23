"""Builds every plant and rock: textures, then one .glb per kind with near, mid and far.

    blender --background --factory-startup --python assets/plants/source/build.py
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
from common import Builder, write_png  # noqa: E402

OUT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# level ranges in metres: near ends, middle ends, far ends
DISTANCES = {
    "tree": (45.0, 130.0, 900.0),
    "shrub": (30.0, 80.0, 400.0),
    "grass": (25.0, 55.0, 120.0),
    "wood": (30.0, 80.0, 250.0),
    "crop": (30.0, 80.0, 600.0),
    "rock": (40.0, 140.0, 900.0),
}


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
    low, high = levels[0].bounds()
    return {
        "kind": kind,
        "category": category,
        "height": round(float(high[1]), 3),
        "radius": round(float(max(abs(low[0]), abs(high[0]), abs(low[2]), abs(high[2]))), 3),
        "triangles": [b.triangles() for b in levels],
        "distances": list(DISTANCES[category]),
        "density": density,
        "collision": collision,
    }


def main():
    start = time.time()
    painted = textures.paint_all(OUT)
    print("textures %.1fs" % (time.time() - start))
    sheet = impostor.Sheet(painted)
    meta = []
    for kind, spec in plants.PLANTS.items():
        _, _, category, _, radius, density = spec
        near, mid = plants.grow(kind, 0), plants.grow(kind, 1)
        far = sheet.far(Builder, near, category)
        levels = [near, mid, far]
        collision = {"type": "none"}
        if radius > 0.0:
            top = float(near.bounds()[1][1])
            collision = {"type": "cylinder", "radius": radius, "height": round(min(top * 0.6, 6.0), 2)}
        export(kind, levels)
        meta.append(describe(kind, levels, category, density, collision))
        print(kind, meta[-1]["triangles"], meta[-1]["height"], meta[-1]["radius"])
    for kind, spec in rocks.ROCKS.items():
        levels = [rocks.grow(kind, lod) for lod in range(3)]
        export(kind, levels)
        meta.append(describe(kind, levels, "rock", spec[3], {"type": spec[2]}))
        print(kind, meta[-1]["triangles"], meta[-1]["height"], meta[-1]["radius"])
    write_png(os.path.join(OUT, "tex_far.png"), sheet.image)
    with open(os.path.join(OUT, "plants.json"), "w", newline="\n") as handle:
        json.dump({"kinds": meta}, handle, indent=1)
    print("far cells used", sheet.used, "total %.1fs" % (time.time() - start))


main()
