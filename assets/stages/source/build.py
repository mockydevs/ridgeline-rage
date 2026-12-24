"""Builds the boda boda stages from nothing but the code in this folder:

    blender --background --factory-startup --python assets/stages/source/build.py

writes assets/stages/<kind>.glb (objects Near, Mid and Far), stages.json (what can be run into,
where the lamps are, triangle counts) and the textures. Add "-- models" to leave the textures."""
import json
import math
import os
import sys

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.dont_write_bytecode = True

import atlas  # noqa: E402
import checks  # noqa: E402
import kit  # noqa: E402
import arch  # noqa: E402
import hub  # noqa: E402
import wing  # noqa: E402

OUT = os.path.dirname(HERE)
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
KINDS = {"wing": wing, "arch": arch, "hub": hub}
LODS = ("Near", "Mid", "Far")


def save(name, pixels, data):
    h, w = pixels.shape[:2]
    alpha = pixels.shape[2] == 4
    image = bpy.data.images.new("out", w, h, alpha=alpha, is_data=data)
    if alpha:
        image.alpha_mode = "STRAIGHT"
    rgba = np.ones((h, w, 4), dtype=np.float32)
    rgba[..., :pixels.shape[2]] = pixels[::-1]
    image.pixels.foreach_set(rgba.ravel())
    image.filepath_raw = os.path.join(OUT, name)
    image.file_format = "PNG"
    image.save()
    bpy.data.images.remove(image)


def to_object(label, model, anchor):
    """The pieces that stand on `anchor` (-1: on the floor), about that point."""
    verts, faces, uvs, codes, tints, mats = [], [], [], [], [], []
    names = sorted({p.mat for p in model.pieces if p.anchor == anchor})
    at = model.anchors[anchor] if anchor >= 0 else (0.0, 0.0)
    pieces = [p for p in model.pieces if p.anchor == anchor]
    if not pieces:
        return
    for piece in pieces:
        base = len(verts)
        verts += [(v.x - at[0], -(v.z - at[1]), v.y) for v in piece.verts]
        for ids, coords, tile, tint in piece.faces:
            faces.append([base + i for i in ids])
            mats.append(names.index(piece.mat))
            for u, v in coords:
                uvs += [u, 1.0 - v]
                codes += [float(tile), 1.0]
                tints += [tint[0], tint[1], tint[2], 1.0]
    data = bpy.data.meshes.new(label)
    data.from_pydata(verts, [], faces)
    assert len(data.polygons) == len(faces), label
    for name in names:
        data.materials.append(bpy.data.materials.get(name) or bpy.data.materials.new(name))
    data.polygons.foreach_set("material_index", mats)
    data.polygons.foreach_set("use_smooth", [True] * len(faces))
    data.set_sharp_from_angle(angle=math.radians(50))
    data.uv_layers.new(name="UVMap")
    data.uv_layers.new(name="codes")
    data.uv_layers["UVMap"].data.foreach_set("uv", uvs)
    data.uv_layers["codes"].data.foreach_set("uv", codes)
    colour = data.color_attributes.new(name="Col", type="FLOAT_COLOR", domain="CORNER")
    colour.data.foreach_set("color", tints)
    data.color_attributes.active_color = colour
    data.color_attributes.render_color_index = 0
    data.update()
    obj = bpy.data.objects.new(label, data)
    bpy.context.scene.collection.objects.link(obj)
    weighted = obj.modifiers.new("n", "WEIGHTED_NORMAL")
    weighted.keep_sharp = True



def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if "models" not in ARGS:
        colour, normal, orm = atlas.paint()
        save("atlas_colour.png", colour, False)
        save("atlas_normal.png", normal, True)
        save("atlas_orm.png", orm, True)
        colour, normal = atlas.paving()
        save("paving_colour.png", colour, False)
        save("paving_normal.png", normal, True)
    info = {"bikemark": [a / atlas.SIZE for a in atlas.DECALS["bikemark"]],
            "drain": [a / atlas.SIZE for a in atlas.DECALS["drain"]], "paving_metres": atlas.PAVING_METRES,
            "kinds": {}}
    bad = []
    for name, maker in KINDS.items():
        bpy.ops.wm.read_factory_settings(use_empty=True)
        models = []
        for lod in range(3):
            model = kit.Model(lod)
            maker.build(model)
            models.append(model)
        bad += checks.run(name, models)
        for label, model in zip(LODS, models):
            for anchor in range(-1, len(model.anchors)):
                to_object(label if anchor < 0 else "%s_%d" % (label, anchor), model, anchor)
        bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), export_format="GLB",
                                  export_materials="EXPORT", export_animations=False, export_yup=True,
                                  export_tangents=False, export_normals=True, export_texcoords=True, export_apply=True,
                                  export_vertex_color="ACTIVE", export_all_vertex_colors=False,
                                  export_active_vertex_color_when_no_material=True)
        info["kinds"][name] = {"anchors": models[0].anchors, "boxes": models[0].boxes, "tubes": models[0].tubes, "lamp": models[0].lamp,
                               "front_lights": models[0].front_lights,
                               "triangles": [m.triangles() for m in models]}
    with open(os.path.join(OUT, "stages.json"), "w", newline="\n") as handle:
        json.dump(info, handle, indent=1, sort_keys=True)
    print("BUILD done, %d check failures" % len(bad))


main()
