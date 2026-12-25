"""Turns kit Parts into Blender meshes with atlas coordinates, palette and lamp codes, ambient shade and
dust, and writes them all into one .glb."""
import json
import math
import re
import struct

import bpy
import numpy as np
from mathutils import Vector, noise
from mathutils.bvhtree import BVHTree

import atlas

TILE_METRES = 0.4
FLAT = ("paint", "gloss", "chrome", "mirror", "glass_dark")
RAYS = []
for _i in range(22):
    _r, _a = math.sqrt((_i + 0.5) / 22), _i * 2.399963
    RAYS.append((_r * math.cos(_a), _r * math.sin(_a), math.sqrt(max(0.0, 1 - _r * _r))))


def occluder(parts_at, ground=True):
    """BVH of (part, offset) pairs, in Godot axes."""
    verts, faces = [], []
    for part, at in parts_at:
        base = len(verts)
        verts += [v + at for v in part.verts]
        faces += [[base + i for i in f[0]] for f in part.faces if f[6] != "lens"]
    if ground:
        base = len(verts)
        verts += [Vector((-9, -0.004, -9)), Vector((9, -0.004, -9)), Vector((9, -0.004, 9)), Vector((-9, -0.004, 9))]
        faces.append([base, base + 1, base + 2, base + 3])
    return BVHTree.FromPolygons(verts, faces)


def bike_dust(p, axles):
    """How much murram lies at a point of a motorcycle: low down, and thrown up behind the wheels."""
    d = max(0.0, min(1.0, (0.50 - p.y) / 0.44)) ** 1.8 * 0.28
    for z in axles:
        along = p.z - z - 0.30
        d += 0.11 * math.exp(-(along / 0.20) ** 2) * max(0.0, min(1.0, (0.80 - p.y) / 0.45))
    broad = noise.noise(Vector((p.x * 6.0, p.y * 7.0, p.z * 5.0)))
    fine = noise.noise(Vector((p.x * 23.0, p.y * 27.0, p.z * 19.0)))
    return max(0.0, min(0.45, d * (0.9 + 0.55 * broad + 0.3 * fine)))


def wheel_dust(p):
    r = math.hypot(p.y, p.z)
    fine = noise.noise(Vector((p.x * 40.0, p.y * 17.0, p.z * 17.0)))
    return max(0.0, min(0.35, (0.09 if r < 0.11 else 0.05) + 0.08 * fine))


def feet_dust(p):
    return max(0.0, min(0.5, (0.42 - p.y) / 0.35 * 0.38 + 0.08 * noise.noise(p * 14.0)))


def to_object(name, part, tree=None, dust=None, at=Vector((0, 0, 0)), strength=0.62, reach=0.22, sharp=75):
    """at: where the part's origin lies in bike space, for shade and dust. sharp: the angle in degrees
    above which an edge stays hard."""
    data = bpy.data.meshes.new(name)
    used = sorted({i for f in part.faces for i in f[0]})
    index = {old: new for new, old in enumerate(used)}
    faces = [f for f in part.faces if len(set(f[0])) == len(f[0])]
    data.from_pydata([(part.verts[i].x, -part.verts[i].z, part.verts[i].y) for i in used], [],
                     [[index[i] for i in f[0]] for f in faces])
    assert len(data.polygons) == len(faces), name
    mats = sorted({f[6] for f in faces})
    for m in mats:
        data.materials.append(bpy.data.materials.get(m) or bpy.data.materials.new(m))
    data.polygons.foreach_set("material_index", [mats.index(f[6]) for f in faces])
    data.polygons.foreach_set("use_smooth", [True] * len(faces))
    # A tube of five sides turns 72 degrees at each corner and must still read as round: only real
    # edges (a right angle, a cap) stay sharp. Bevels carry the rest.
    data.set_sharp_from_angle(angle=math.radians(sharp))
    data.update()
    obj = bpy.data.objects.new(name, data)
    bpy.context.scene.collection.objects.link(obj)
    mod = obj.modifiers.new("n", "WEIGHTED_NORMAL")
    mod.keep_sharp = True
    uv1 = data.uv_layers.new(name="UVMap")
    uv2 = data.uv_layers.new(name="codes")
    uv_flat, code_flat, colour_flat = [], [], []
    normals = [Vector(n.vector) for n in data.corner_normals]
    normals = [Vector((n.x, n.z, -n.y)) for n in normals]
    cache = {}
    corner = 0
    rise = getattr(part, "rise", {})
    # how far above the seat: 10..110 on a driver, 120..220 on a passenger, sent where the lamp code goes
    base = 120 if getattr(part, "passenger", False) else 10
    for ids, tile, slot, lamp, uvs, tint, mat in faces:
        pts = [part.verts[i] for i in ids]
        if mat == "lens":
            coords = [(0.5, 0.5)] * len(ids)
        elif uvs is None and tile in FLAT:
            # an even tile: one point of it will do, and neighbouring faces can then share corners
            coords = [atlas.uv(tile, 0.5, 0.5)] * len(ids)
        elif uvs is not None:
            coords = uvs
        else:
            n = Vector()
            for i in range(1, len(pts) - 1):
                n += (pts[i] - pts[0]).cross(pts[i + 1] - pts[0])
            k = max(range(3), key=lambda a: abs(n[a]))
            a, b = [(2, 1), (0, 2), (0, 1)][k]
            # the tile runs to and fro, so that it has no seam and a corner's place in it follows from
            # where the corner is: faces share their corners, and the file stays small
            to_fro = lambda t: 1.0 - abs(t % 2.0 - 1.0)
            coords = [atlas.uv(tile, to_fro(p[a] / TILE_METRES), to_fro(-p[b] / TILE_METRES)) for p in pts]
        for i, p, (u, v) in zip(ids, pts, coords):
            uv_flat += [u, 1.0 - v]
            code = base + round(rise[i] * 100) if i in rise and not lamp else lamp
            code_flat += [float(slot), 1.0 - float(code)]
            shade, mud = 1.0, 0.0
            q = p + at
            nrm = normals[corner]
            if tree is not None and mat != "lens" and not lamp:
                key = (round(q.x, 3), round(q.y, 3), round(q.z, 3), round(nrm.x, 1), round(nrm.y, 1), round(nrm.z, 1))
                shade = cache.get(key)
                if shade is None:
                    side = nrm.orthogonal().normalized()
                    other = nrm.cross(side)
                    start = q + nrm * 0.004
                    hit = 0.0
                    for x, y, z in RAYS:
                        found, _, _, dist = tree.ray_cast(start, side * x + other * y + nrm * z, reach)
                        if found is not None:
                            hit += 1.0 - 0.5 * dist / reach
                    shade = cache[key] = 1.0 - strength * hit / len(RAYS)
            if dust and mat != "lens" and not lamp :
                mud = dust(q) * (0.6 if tile in ("rubber", "tyre", "vinyl") else (0.5 if tile in ("skin",) else 1.0))
            colour = tint[ids.index(ids[0])] if False else (tint or (1.0, 1.0, 1.0))
            colour_flat += [colour[0] * shade, colour[1] * shade, colour[2] * shade, mud]
            corner += 1
    uv1 = data.uv_layers["UVMap"]
    uv1.data.foreach_set("uv", uv_flat)
    data.uv_layers["codes"].data.foreach_set("uv", code_flat)
    col = data.color_attributes.new(name="Col", type="FLOAT_COLOR", domain="CORNER")
    col.data.foreach_set("color", colour_flat)
    data.color_attributes.active_color = col
    data.color_attributes.render_color_index = 0
    return obj


def triangles(obj):
    obj.data.calc_loop_triangles()
    return len(obj.data.loop_triangles)


def save_image(path, rgb, data):
    h, w = rgb.shape[:2]
    alpha = rgb.shape[2] == 4
    image = bpy.data.images.new("out", w, h, alpha=alpha, is_data=data)
    rgba = np.ones((h, w, 4), dtype=np.float32)
    rgba[..., :rgb.shape[2]] = rgb[::-1]
    image.pixels.foreach_set(rgba.ravel())
    image.filepath_raw = path
    image.file_format = "PNG" if path.endswith(".png") else "WEBP"
    image.save(quality=90)
    bpy.data.images.remove(image)


def write_glb(path):
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_materials="EXPORT", export_animations=False,
                              export_yup=True, export_tangents=False, export_normals=True, export_texcoords=True,
                              export_apply=True, export_vertex_color="ACTIVE", export_all_vertex_colors=False,
                              export_active_vertex_color_when_no_material=True)
    compact(path)


def compact(path):
    """Stores the model's numbers no more finely than they are needed: normals as 16 bit, atlas
    coordinates as 16 bit, palette and lamp codes and vertex colours as bytes. Godot reads all of it
    back to floats on import."""
    with open(path, "rb") as handle:
        raw = handle.read()
    length = struct.unpack_from("<I", raw, 12)[0]
    doc = json.loads(raw[20:20 + length])
    data = raw[28 + length:]
    kinds = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
    widths = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}
    roles, coarse = {}, set()
    for mesh in doc["meshes"]:
        for prim in mesh["primitives"]:
            roles.update({i: name for name, i in prim["attributes"].items()})
            # cloth and skin, matt all over, are not told apart with 8 bit normals
            if re.match(r"(d|p)\d|far", mesh.get("name", "")):
                coarse.add(prim["attributes"]["NORMAL"])
    blob, views = bytearray(), []
    for i, acc in enumerate(doc["accessors"]):
        view = doc["bufferViews"][acc["bufferView"]]
        width = widths[acc["type"]]
        assert "byteStride" not in view
        values = np.frombuffer(data, kinds[acc["componentType"]], acc["count"] * width,
                               view.get("byteOffset", 0) + acc.get("byteOffset", 0)).reshape(-1, width)
        role = roles.get(i, "")
        normalized = acc.get("normalized", False)
        if role == "NORMAL" and i in coarse:
            values, normalized = np.round(np.clip(values, -1, 1) * 127).astype(np.int8), True
            acc["componentType"] = 5120
        elif role == "NORMAL":
            values, normalized = np.round(np.clip(values, -1, 1) * 32767).astype(np.int16), True
            acc["componentType"] = 5122
        elif role == "TEXCOORD_0":
            values, normalized = np.round(np.clip(values, 0, 1) * 65535).astype(np.uint16), True
            acc["componentType"] = 5123
        elif role == "TEXCOORD_1":
            assert values.min() > -0.5 and values.max() < 255.5, (values.min(), values.max())
            values, normalized = np.round(values).astype(np.uint8), False
            acc["componentType"] = 5121
        elif role == "COLOR_0" and acc["componentType"] == 5123:
            values = np.round(values / 257.0).astype(np.uint8)
            acc["componentType"] = 5121
        if normalized:
            acc["normalized"] = True
        new = {"buffer": 0, "byteOffset": len(blob), "target": view.get("target", 34962)}
        each = values.dtype.itemsize * width
        if role and each % 4:  # vertex data steps in fours
            padded = np.zeros((len(values), (each + 3) // 4 * 4), np.uint8)
            padded[:, :each] = np.frombuffer(values.tobytes(), np.uint8).reshape(-1, each)
            values = padded
            new["byteStride"] = padded.shape[1]
        chunk = values.tobytes()
        new["byteLength"] = len(chunk)
        blob += chunk + b"\0" * (-len(chunk) % 4)
        views.append(new)
        acc["bufferView"], acc["byteOffset"] = i, 0
    doc["bufferViews"] = views
    doc["buffers"] = [{"byteLength": len(blob)}]
    # (Godot reads these types without being told; it refuses a file that names the extension as required)
    doc["extensionsUsed"] = sorted(set(doc.get("extensionsUsed", []) + ["KHR_mesh_quantization"]))
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    with open(path, "wb") as handle:
        handle.write(struct.pack("<III", 0x46546C67, 2, 28 + len(text) + len(blob)))
        handle.write(struct.pack("<II", len(text), 0x4E4F534A) + text)
        handle.write(struct.pack("<II", len(blob), 0x004E4942) + bytes(blob))
