"""Turns meshes into Blender objects, writes one .glb per vehicle and points it at the shared atlas."""
import json
import math
import os
import struct

import bpy

import atlas

ATLAS = "vehicle_atlas.webp"
ORM = "vehicle_orm.webp"


def save_webp(path, rgb, size):
    import numpy as np
    h, w = rgb.shape[:2]
    step = h // size
    if step > 1:
        rgb = rgb.reshape(size, step, size, step, 3).mean(axis=(1, 3))
    image = bpy.data.images.new("out", size, size, alpha=False)
    image.colorspace_settings.name = "sRGB"
    rgba = np.ones((size, size, 4), dtype=np.float32)
    rgba[..., :3] = rgb[::-1]
    image.pixels.foreach_set(rgba.ravel())
    image.filepath_raw = path
    image.file_format = "WEBP"
    image.save(quality=92)
    bpy.data.images.remove(image)


def to_object(name, mesh, offset=(0, 0, 0)):
    data = bpy.data.meshes.new(name)
    used = sorted({i for f in mesh.faces for i in f[0]})
    index = {old: new for new, old in enumerate(used)}
    ox, oy, oz = offset
    verts = [(mesh.verts[i].x - ox, -(mesh.verts[i].z - oz), mesh.verts[i].y - oy) for i in used]
    data.from_pydata(verts, [], [[index[i] for i in f[0]] for f in mesh.faces])
    names = sorted({f[1] for f in mesh.faces})
    for n in names:
        data.materials.append(bpy.data.materials.get(n) or bpy.data.materials.new(n))
    uv = data.uv_layers.new(name="UVMap")
    flat = []
    for _, _, uvs in mesh.faces:
        for u, v in uvs:
            flat += [u / atlas.SIZE, 1.0 - v / atlas.SIZE]
    assert len(data.polygons) == len(mesh.faces), name
    uv.data.foreach_set("uv", flat)
    data.polygons.foreach_set("material_index", [names.index(f[1]) for f in mesh.faces])
    data.polygons.foreach_set("use_smooth", [True] * len(mesh.faces))
    data.update()
    data.set_sharp_from_angle(angle=math.radians(52))
    obj = bpy.data.objects.new(name, data)
    obj.location = (ox, -oz, oy)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def clear():
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj)
    for m in list(bpy.data.meshes):
        bpy.data.meshes.remove(m)
    for m in list(bpy.data.materials):
        bpy.data.materials.remove(m)


def empty(name, at):
    obj = bpy.data.objects.new(name, None)
    obj.location = (at[0], -at[2], at[1])
    bpy.context.scene.collection.objects.link(obj)


def write(path, glass=0.66):
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_materials="EXPORT", export_animations=False,
                              export_yup=True, export_tangents=False, export_normals=True, export_texcoords=True)
    patch(path, glass)


def patch(path, glass):
    """Gives every material the shared atlas, referred to by file name so it is stored only once."""
    with open(path, "rb") as handle:
        raw = handle.read()
    length = struct.unpack("<I", raw[12:16])[0]
    doc = json.loads(raw[20:20 + length])
    rest = raw[20 + length:]
    doc["images"] = [{"uri": ATLAS, "mimeType": "image/webp", "name": "vehicle_atlas"},
                     {"uri": ORM, "mimeType": "image/webp", "name": "vehicle_orm"}]
    doc["samplers"] = [{"magFilter": 9729, "minFilter": 9987, "wrapS": 33071, "wrapT": 33071}]
    doc["textures"] = [{"sampler": 0, "extensions": {"EXT_texture_webp": {"source": i}}} for i in (0, 1)]
    doc.setdefault("extensionsUsed", [])
    if "EXT_texture_webp" not in doc["extensionsUsed"]:
        doc["extensionsUsed"].append("EXT_texture_webp")
    doc["extensionsRequired"] = ["EXT_texture_webp"]
    for material in doc["materials"]:
        name = material["name"]
        material.clear()
        material["name"] = name
        material["pbrMetallicRoughness"] = {"baseColorTexture": {"index": 0}, "metallicRoughnessTexture": {"index": 1},
                                            "metallicFactor": 1.0, "roughnessFactor": 1.0}
        if name == "glass":
            material["pbrMetallicRoughness"]["baseColorFactor"] = [1.0, 1.0, 1.0, glass]
            material["alphaMode"] = "BLEND"
    body = json.dumps(doc, separators=(",", ":")).encode()
    body += b" " * (-len(body) % 4)
    total = 12 + 8 + len(body) + len(rest)
    with open(path, "wb") as handle:
        handle.write(b"glTF" + struct.pack("<II", 2, total) + struct.pack("<I4s", len(body), b"JSON") + body + rest)
