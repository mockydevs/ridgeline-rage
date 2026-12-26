"""From the grey parts to the finished animal: unwrap, paint, rig, the further levels, clips, export.
What it is making comes from the animal's file, its coat and its movement."""
import hashlib
import importlib
import json
import math
import os
import pickle
import struct
import tempfile
import time
from concurrent.futures import ThreadPoolExecutor

import bmesh
import bpy
import numpy as np
from mathutils.kdtree import KDTree

import build
import far
import kit
import rig
import uvlayout

OUT = build.OUT
SIZE = 2048
CHART = 0.25  # the share of the texture, at the bottom, holding the side view the far levels wear
CARDS = 0.25  # the share at the top holding the hair of a kind that wears hair cards
SHARED = ["assemble.py", "build.py", "checks.py", "far.py", "kit.py", "rig.py", "uvlayout.py"]


def side_uv(animal, p):
    back, foot, tall = animal.SIDE
    scale = CHART * SIZE / tall  # pixels per metre
    return np.stack([(p[:, 1] - back) * scale / SIZE, (p[:, 2] - foot) * scale / SIZE], 1)


def lying_over(uv, corners, grid=1536):
    """The triangles (rows of three corners) whose place in the texture another one already has."""
    taken = np.full((grid, grid), -1, np.int32)
    p = uv[corners] * grid
    a, b, c = p[:, 0], p[:, 1], p[:, 2]
    area = (b[:, 0] - a[:, 0]) * (c[:, 1] - a[:, 1]) - (b[:, 1] - a[:, 1]) * (c[:, 0] - a[:, 0])
    found = []
    for i in np.argsort(-np.abs(area)):  # the large ones stay where they are
        if abs(area[i]) < 1e-6:
            continue
        low = np.maximum(np.floor(p[i].min(0)).astype(int), 0)
        high = np.minimum(np.ceil(p[i].max(0)).astype(int) + 1, grid)
        x, y = np.meshgrid(np.arange(low[0], high[0]) + 0.5, np.arange(low[1], high[1]) + 0.5)
        u = ((x - a[i, 0]) * (c[i, 1] - a[i, 1]) - (y - a[i, 1]) * (c[i, 0] - a[i, 0])) / area[i]
        v = ((b[i, 0] - a[i, 0]) * (y - a[i, 1]) - (b[i, 1] - a[i, 1]) * (x - a[i, 0])) / area[i]
        inside = (u > 0.01) & (v > 0.01) & (u + v < 0.99)
        here = taken[low[1]:high[1], low[0]:high[0]]
        if (inside & (here >= 0)).any():
            found.append(i)
        else:
            here[inside] = i
    return np.array(found, int)


def lay_apart(data):
    """Where the skin folds, one piece of the unwrap can lie over another, and shows the other's colours:
    such triangles get a place of their own. Returns how many there were."""
    uv = np.zeros(len(data.loops) * 2, np.float32)
    data.uv_layers[0].data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2)
    corners = np.array([tuple(f.loop_indices) for f in data.polygons], int)
    over = lying_over(uv, corners)
    vertex = np.zeros(len(data.loops), int)
    data.loops.foreach_get("vertex_index", vertex)
    piece = {int(i): int(i) for i in over}

    def root(i):
        while piece[i] != i:
            i = piece[i]
        return i
    at = {}
    for i in over:  # neighbours stay together
        for l in corners[i]:
            other = at.setdefault((int(vertex[l]), *np.round(uv[l], 5).tolist()), int(i))
            piece[root(int(i))] = root(other)
    places = {r: n for n, r in enumerate(sorted({root(int(i)) for i in over}))}
    for i in over:
        uv[corners[i], 0] += 2.0 + 1.5 * places[root(int(i))]
    data.uv_layers[0].data.foreach_set("uv", uv.ravel())
    return len(over)


def fatten(data, thin=1.0):
    """A triangle thinner in the texture than one texel is never painted itself and shows whatever lies
    beside it: it gets the place of its largest neighbour. Returns how many there were."""
    uv = np.zeros(len(data.loops) * 2, np.float32)
    data.uv_layers[0].data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2)
    corners = np.array([tuple(f.loop_indices) for f in data.polygons], int)
    vertex = np.zeros(len(data.loops), int)
    data.loops.foreach_get("vertex_index", vertex)
    p = uv[corners] * SIZE
    ab, ac = p[:, 1] - p[:, 0], p[:, 2] - p[:, 0]
    area = np.abs(ab[:, 0] * ac[:, 1] - ab[:, 1] * ac[:, 0])
    longest = np.max([np.linalg.norm(p[:, i] - p[:, i - 1], axis=1) for i in range(3)], axis=0)
    sliver = area < thin * np.maximum(longest, 1e-9)
    edges = {}
    for i, corner in enumerate(vertex[corners]):
        for k in range(3):
            edges.setdefault(tuple(sorted((int(corner[k]), int(corner[k - 1])))), []).append(i)
    moved, waiting = 0, [int(i) for i in np.nonzero(sliver)[0]]
    for _ in range(6):  # slivers beside slivers wait for their neighbour's turn
        left, done = [], []
        for i in waiting:
            mine = [int(v) for v in vertex[corners[i]]]
            beside = {j for k in range(3) for j in edges[tuple(sorted((mine[k], mine[k - 1])))] if not sliver[j]}
            if not beside:
                left.append(i)
                continue
            j = max(beside, key=lambda n: area[n])
            place = {int(vertex[l]): uv[l].copy() for l in corners[j]}
            across = next((place[int(vertex[l])] for l in corners[j] if int(vertex[l]) not in mine), uv[corners[j][0]])
            for l in corners[i]:
                uv[l] = place.get(int(vertex[l]), across)
            area[i] = area[j]
            done.append(i)
        sliver[done] = False
        moved += len(done)
        waiting = left
        if not left or not done:
            break
    data.uv_layers[0].data.foreach_set("uv", uv.ravel())
    print("PART %d triangles thinner than a texel, %d left" % (moved, len(waiting)), flush=True)


def unwrap(animal, obj, verts):
    """Smart projection, with the head and legs given more of the texture than their size."""
    data = obj.data
    big = animal.unwrap_boost(verts)
    data.vertices.foreach_set("co", big.astype(np.float32).ravel())
    data.update()
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(68), island_margin=0.0)
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.average_islands_scale()
    # packing by the islands' true outlines takes a minute where there are many small ones; "AABB" is quick
    bpy.ops.uv.pack_islands(margin_method="FRACTION", margin=0.0025, rotate=True,
                            shape_method=getattr(animal, "PACK", "CONCAVE"))
    bpy.ops.object.mode_set(mode="OBJECT")
    for _ in range(3 if getattr(animal, "APART", False) else 0):
        over = lay_apart(data)
        print("PART %d triangles lay over others" % over, flush=True)
        if over == 0:
            break
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.select_all(action="SELECT")
        bpy.ops.uv.pack_islands(margin_method="FRACTION", margin=0.0025, rotate=True,
                                shape_method=getattr(animal, "PACK", "CONCAVE"))
        bpy.ops.object.mode_set(mode="OBJECT")
    data.vertices.foreach_set("co", verts.astype(np.float32).ravel())
    data.update()
    uv = np.zeros(len(data.loops) * 2, np.float32)
    data.uv_layers[0].data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2)
    top = CARDS if hasattr(animal, "card_strips") else 0.0
    uv[:, 1] = CHART + 0.004 + uv[:, 1] * (1 - top - CHART - 0.006)
    data.uv_layers[0].data.foreach_set("uv", uv.ravel())
    fatten(data)


def loop_data(obj, part):
    """Per triangle corner: uv, and [position, normal, part, tangent, sign]."""
    data = obj.data
    data.calc_tangents()
    n = len(data.loops)
    uv = np.array([l.uv for l in data.uv_layers[0].data], float)
    attr = np.zeros((n, 11))
    for loop in data.loops:
        v = loop.vertex_index
        attr[loop.index, 0:3] = data.vertices[v].co
        attr[loop.index, 3:6] = loop.normal
        attr[loop.index, 6] = part[v]
        attr[loop.index, 7:10] = loop.tangent
        attr[loop.index, 10] = loop.bitangent_sign
    corners = np.array([list(p.loop_indices) for p in data.polygons])
    return uv[corners], attr[corners]


def texels(animal, uv, attr):
    where, got = kit.rasterise(uv, attr, (SIZE, SIZE))
    # the side chart: right-hand side, nearest to the eye first
    flat = attr.copy()
    order = np.argsort(-flat[:, :, 0].mean(1))
    side = side_uv(animal, flat[order][:, :, 0:3].reshape(-1, 3)).reshape(-1, 3, 2)
    where2, got2 = kit.rasterise(side, flat[order], (SIZE, SIZE))
    low = where2 >= int(SIZE * (1 - CHART)) * SIZE
    return np.concatenate([where, where2[low]]), np.concatenate([got, got2[low]])


def save(path, rgb, data, quality=93):
    h, w = rgb.shape[:2]
    cut = rgb.shape[2] == 4  # cut-out hair needs its alpha kept: WebP
    image = bpy.data.images.new("out", w, h, alpha=cut, is_data=data)
    rgba = np.ones((h, w, 4), dtype=np.float32)
    rgba[..., :rgb.shape[2]] = rgb[::-1]
    image.pixels.foreach_set(rgba.ravel())
    image.filepath_raw = path
    image.file_format = "WEBP" if cut else "JPEG"
    image.save(quality=quality)
    bpy.data.images.remove(image)


def picture(where, values, rounds=20):
    image = np.zeros((SIZE * SIZE, values.shape[1]), np.float32)
    image[where] = values
    covered = np.zeros(SIZE * SIZE, bool)
    covered[where] = True
    return kit.bleed(image.reshape(SIZE, SIZE, -1), covered.reshape(SIZE, SIZE), rounds)


def whole(paint, arrays, *more):
    return paint(*arrays, *more)


def spread(paint, arrays, *more, piece=60000):
    """paint(*arrays, *more) on a few threads, a piece of the texels at a time. Painting looks only at
    where each texel is, so the pieces join into what painting them all at once would give."""
    cuts = [slice(i, i + piece) for i in range(0, len(arrays[0]), piece)]
    with ThreadPoolExecutor(min(4, os.cpu_count() or 1)) as pool:
        got = list(pool.map(lambda cut: paint(*(a[cut] for a in arrays), *more), cuts))
    if isinstance(got[0], tuple):
        return tuple(np.concatenate(each) for each in zip(*got))
    return np.concatenate(got)


def textures(animal, coat, uv, attr, only=None):
    """only: paint just that coat (counted from 1); the first brings the normal and roughness maps."""
    quality = getattr(animal, "JPEG_QUALITY", 93)
    where, got = texels(animal, uv, attr)
    print("PART texels %d at %.0f s" % (len(where), time.process_time()), flush=True)
    p, normal = got[:, 0:3], got[:, 3:6]
    normal = normal / np.maximum(np.linalg.norm(normal, axis=1), 1e-9)[:, None]
    part = np.round(got[:, 6]).astype(int)
    tangent = got[:, 7:10]
    tangent = tangent - normal * np.einsum("ij,ij->i", tangent, normal)[:, None]
    tangent /= np.maximum(np.linalg.norm(tangent, axis=1), 1e-9)[:, None]
    bitangent = np.cross(normal, tangent) * np.sign(got[:, 10])[:, None]
    run_paint = spread if getattr(animal, "STAGED", False) or getattr(animal, "SCULPT", False) else whole
    for i, seed in enumerate(animal.SEEDS):
        if only and i + 1 != only:
            continue
        colour, rough, height = run_paint(coat.paint, (p, normal, part), seed)
        if getattr(animal, "SCULPT", False):
            if i == 0 or only:
                masses, skin = animal.masses(), np.nonzero(part == 0)[0]
                fine, shade = spread(lambda at, way: (kit.slope(at, masses), kit.hollow(at, way, masses)), (p[skin], normal[skin]))
                fine = np.where((np.einsum("ij,ij->i", fine, normal[skin]) > 0.25)[:, None], fine, normal[skin])
                print("PART sculpt at %.0f s" % time.process_time(), flush=True)
            colour[skin] *= (0.50 + 0.50 * shade)[:, None]
        painted = picture(where, colour)
        cards = hasattr(animal, "card_strips")
        rows = int(SIZE * CARDS)
        if cards:
            painted = np.dstack([painted, np.ones((SIZE, SIZE), np.float32)])
            painted[:rows] = animal.card_strips(seed, rows, SIZE)
        save(os.path.join(OUT, coat_file(animal, i)), painted, False, quality)
        if i == 0:
            e = 0.0016
            du = (run_paint(coat.hair_height, (p + tangent * e, normal, part)) - height) / e
            dv = (run_paint(coat.hair_height, (p + bitangent * e, normal, part)) - height) / e
            n = np.stack([-du, -dv, np.ones(len(p))], 1)
            if getattr(animal, "SCULPT", False):
                # what the triangles are too coarse for: the sculpted skin's own slope against theirs
                up = np.einsum("ij,ij->i", fine, normal[skin])
                n[skin, 0] += np.einsum("ij,ij->i", fine, tangent[skin]) / up
                n[skin, 1] += np.einsum("ij,ij->i", fine, bitangent[skin]) / up
            n /= np.linalg.norm(n, axis=1)[:, None]
            flat = picture(where, n * 0.5 + 0.5)
            flat[flat.sum(2) == 0] = (0.5, 0.5, 1.0)
            if cards:
                flat[:rows] = (0.5, 0.5, 1.0)
            save(os.path.join(OUT, animal.NAME + "_normal.jpg"), flat, True, quality)
            shine = picture(where, np.repeat(rough[:, None], 3, 1))
            if cards:
                shine[:rows] = 0.82
            less = getattr(animal, "ROUGH_SHRINK", 1)  # a near flat map can be far smaller
            shine = shine.reshape(SIZE // less, less, SIZE // less, less, 3).mean((1, 3))
            save(os.path.join(OUT, animal.NAME + "_rough.jpg"), shine, True, quality)


def coat_file(animal, i):
    return "%s_coat%d.%s" % (animal.NAME, i + 1, "webp" if hasattr(animal, "card_strips") else "jpg")


def add_cards(animal, obj, level):
    """Joins a level's hair cards onto it, with the places on the hair strips they wear."""
    if not hasattr(animal, "cards"):
        return
    v, f, uv = animal.cards(level)
    cards = build.make_object("cards", v, f)
    layer = cards.data.uv_layers.new(name=obj.data.uv_layers[0].name)
    layer.data.foreach_set("uv", uv[f].astype(np.float32).ravel())
    bpy.ops.object.select_all(action="DESELECT")
    cards.select_set(True)
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.join()


def bend(path, animal):
    """Lights the hair cards as one soft mass: their normals, in the finished file, point out from
    the animal's own middle line there (animal.card_normals), whatever way each card faces."""
    with open(path, "rb") as handle:
        data = bytearray(handle.read())
    length = struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(bytes(data[20:20 + length]))
    base = 28 + length

    def place(index, key="bufferView", source=None):
        a = source or doc["accessors"][index]
        view = doc["bufferViews"][a["bufferView"]]
        assert view.get("byteStride", 0) in (0, 12, 8, 16)
        return base + view.get("byteOffset", 0) + a.get("byteOffset", 0)

    def read(index, wide):
        a = doc["accessors"][index]
        return np.frombuffer(data, np.float32, a["count"] * wide, place(index)).reshape(-1, wide)

    for mesh in doc["meshes"]:
        for p in mesh["primitives"]:
            attrs = p["attributes"]
            uv = read(attrs["TEXCOORD_0"], 2)
            on = np.nonzero(uv[:, 1] < CARDS)[0]  # the file's images count from the top
            if not len(on):
                continue
            pos = read(attrs["POSITION"], 3)[on].astype(float)
            n = animal.card_normals(np.stack([pos[:, 0], -pos[:, 2], pos[:, 1]], 1))
            n = np.stack([n[:, 0], n[:, 2], -n[:, 1]], 1)
            normals = read(attrs["NORMAL"], 3).copy()
            normals[on] = n
            start = place(attrs["NORMAL"])
            data[start:start + normals.size * 4] = normals.astype(np.float32).tobytes()
            if "TANGENT" in attrs:
                tangents = read(attrs["TANGENT"], 4).copy()
                t = np.cross(n, (0.0, 1.0, 0.0))
                t /= np.maximum(np.linalg.norm(t, axis=1), 1e-6)[:, None]
                tangents[on, :3] = t
                start = place(attrs["TANGENT"])
                data[start:start + tangents.size * 4] = tangents.astype(np.float32).tobytes()
            for target in p.get("targets", []):  # a shorter cut keeps the same light
                index = target.get("NORMAL")
                if index is None:
                    continue
                a = doc["accessors"][index]
                if "bufferView" in a:
                    delta = read(index, 3).copy()
                    delta[on] = 0
                    start = place(index)
                    data[start:start + delta.size * 4] = delta.astype(np.float32).tobytes()
                if "sparse" in a:
                    sparse, count = a["sparse"], a["sparse"]["count"]
                    kind = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32}[sparse["indices"]["componentType"]]
                    where = np.frombuffer(bytes(data), kind, count, place(0, source=sparse["indices"]))
                    start = place(0, source=sparse["values"])
                    delta = np.frombuffer(bytes(data), np.float32, count * 3, start).reshape(-1, 3).copy()
                    delta[np.isin(where, on)] = 0
                    data[start:start + delta.size * 4] = delta.astype(np.float32).tobytes()
    with open(path, "wb") as handle:
        handle.write(data)


def part_weights(animal, verts, faces, part, bones):
    """Body from the masses; each made piece by the animal's own rule, or as the skin under it."""
    names = list(bones)
    body = part == 0
    index = np.cumsum(body) - 1
    body_faces = index[faces[body[faces[:, 0]]]]
    weights = np.zeros((len(verts), len(names)))
    weights[body] = rig.skin_weights(verts[body], body_faces, animal.masses(), bones)
    tree = KDTree(int(body.sum()))
    body_ids = np.nonzero(body)[0]
    for i, v in enumerate(verts[body]):
        tree.insert(v, i)
    tree.balance()
    for i in np.nonzero(~body)[0]:
        rule = animal.weigh(animal.PARTS[part[i]], verts[i])
        if rule is None:
            found = tree.find_n(verts[i], 6)
            weights[i] = sum(weights[body_ids[k]] / (d + 0.01) for _, k, d in found)
            weights[i] /= weights[i].sum()
        else:
            for name, share in rule:
                weights[i, names.index(name)] += share
    return weights


def transfer(verts, source_verts, source_weights):
    tree = KDTree(len(source_verts))
    for i, v in enumerate(source_verts):
        tree.insert(v, i)
    tree.balance()
    out = np.zeros((len(verts), source_weights.shape[1]))
    for i, v in enumerate(verts):
        found = tree.find_n(v, 4)
        for _, k, d in found:
            out[i] += source_weights[k] / (d + 0.004)
    return out / out.sum(1, keepdims=True)


def add_shape(animal, obj, near_verts, near_part):
    """The blend shape "short": animal.morph(vertices, piece of each) says where they go."""
    v = np.array([p.co for p in obj.data.vertices], float)
    tree = KDTree(len(near_verts))
    for i, at in enumerate(near_verts):
        tree.insert(at, i)
    tree.balance()
    part = np.array([near_part[tree.find(at)[1]] for at in v])
    moved = animal.morph(v, part)
    obj.shape_key_add(name="Basis", from_mix=False)
    key = obj.shape_key_add(name="short", from_mix=False)
    key.data.foreach_set("co", moved.astype(np.float32).ravel())
    key.value = 0.0


def only(obj, mask):
    """A copy of obj with only the vertices where mask is true."""
    copy = obj.copy()
    copy.data = obj.data.copy()
    bpy.context.scene.collection.objects.link(copy)
    if mask.all():
        return copy
    mesh = bmesh.new()
    mesh.from_mesh(copy.data)
    mesh.verts.ensure_lookup_table()
    bmesh.ops.delete(mesh, geom=[v for v in mesh.verts if not mask[v.index]], context="VERTS")
    mesh.to_mesh(copy.data)
    mesh.free()
    return copy


def middle(animal, near, faces, part):
    """The middle level keeps the near one's unwrap. Pieces too small for decimating to leave closed
    or too fine to be seen from further off are dropped (MID_DROPS), or kept whole, one in every so many (MID_WHOLE)."""
    drops = [animal.PARTS.index(n) for n in getattr(animal, "MID_DROPS", ())]
    whole = {animal.PARTS.index(n): every for n, every in getattr(animal, "MID_WHOLE", {}).items()}
    aside = np.zeros(len(part), bool)
    count = 0
    if whole:
        # number the shells of each such piece by their lowest vertex
        label = np.arange(len(part))
        pairs = kit.adjacency(faces)
        while True:
            low = label.copy()
            np.minimum.at(low, pairs[:, 0], label[pairs[:, 1]])
            low = low[low]
            if np.array_equal(low, label):
                break
            label = low
        for number, every in whole.items():
            shells = np.unique(label[part == number])
            aside |= np.isin(label, shells[::every])
        count = int(aside[faces[:, 0]].sum())
    rest = ~np.isin(part, drops + list(whole))
    mid = only(near, rest)
    mod = mid.modifiers.new("d", "DECIMATE")
    mod.ratio = (animal.TARGETS["mid"] - count) / int(rest[faces[:, 0]].sum())
    bpy.context.view_layer.objects.active = mid
    bpy.ops.object.modifier_apply(modifier=mod.name)
    if count:
        extra = only(near, aside)
        bpy.ops.object.select_all(action="DESELECT")
        extra.select_set(True)
        mid.select_set(True)
        bpy.context.view_layer.objects.active = mid
        bpy.ops.object.join()
    mid.name = animal.NAME + "_mid"
    return mid


def join(animal, pieces):
    verts, faces, part = [], [], []
    base = 0
    for name, v, f in pieces:
        verts.append(v)
        faces.append(f + base)
        part.append(np.full(len(v), animal.PARTS.index(name)))
        base += len(v)
    return np.concatenate(verts), np.concatenate(faces), np.concatenate(part)


def fur_colours(animal, coat, obj, part):
    """What the game's fur and eyes need, on the near level alone (see fur.gdshader). COLOR: r how long
    the hair is (coat.fur_length, 0 to 1), g 1 on the eyeballs, b and a which way the hair lies in the
    corner's own tangent space, as x * 0.5 + 0.5. A second set of places (UV2) holds, on the eyeballs,
    each corner against its eye (coat.eye_frame: toward the outer corner and up, in eyeball radii)."""
    uv, attr = loop_data(obj, part)
    corners = np.array([list(f.loop_indices) for f in obj.data.polygons]).ravel()
    flat = np.zeros((len(corners), attr.shape[2]))
    at = np.zeros((len(corners), 2))
    flat[corners] = attr.reshape(-1, attr.shape[2])
    at[corners] = uv.reshape(-1, 2)
    p, normal, tangent, sign = flat[:, 0:3], flat[:, 3:6], flat[:, 7:10], flat[:, 10]
    piece = np.round(flat[:, 6]).astype(int)
    eye = piece == animal.PARTS.index("eye") if "eye" in animal.PARTS else np.zeros(len(p), bool)

    long = np.zeros(len(p))
    if hasattr(coat, "fur_length"):
        long = np.clip(coat.fur_length(p, normal, piece), 0, 1)
        long[eye] = 0
        if hasattr(animal, "card_strips"):
            long[at[:, 1] >= 1 - CARDS] = 0  # the hair cards
    if hasattr(coat, "fur_flow"):
        lies = coat.fur_flow(p, normal)
    elif hasattr(coat, "flow"):
        lies = coat.flow(p, normal, piece)
    else:
        lies = np.tile((0.0, -0.9, -0.45), (len(p), 1))
    lies = lies - normal * np.einsum("ij,ij->i", lies, normal)[:, None]
    lies = lies / np.maximum(np.linalg.norm(lies, axis=1), 1e-9)[:, None]
    other = np.cross(normal, tangent) * np.sign(sign)[:, None]

    if eye.any() and hasattr(coat, "eye_frame"):
        # on the eyes b and a hold instead the way to the outer corner (the ball's normal holds the rest)
        u, v, _ = coat.eye_frame(p)
        outward = np.stack([coat.eye_frame(p + e)[0] - u for e in np.eye(3) * 0.001], 1)
        lies[eye] = outward[eye] / np.linalg.norm(outward[eye], axis=1)[:, None]

    colour = np.zeros((len(p), 4), np.float32)
    colour[:, 0] = long
    colour[:, 1] = eye
    colour[:, 2] = np.einsum("ij,ij->i", lies, tangent) * 0.5 + 0.5
    colour[:, 3] = np.einsum("ij,ij->i", lies, other) * 0.5 + 0.5
    made = obj.data.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    made.data.foreach_set("color", colour.ravel())
    obj.data.color_attributes.active_color = made

    if eye.any() and hasattr(coat, "eye_frame"):
        places = np.zeros((len(p), 2), np.float32)
        places[eye, 0] = u[eye]
        places[eye, 1] = v[eye]
        places[:, 1] = 1.0 - places[:, 1]  # the file counts from the top
        layer = obj.data.uv_layers.new(name="UVMap2")
        layer.data.foreach_set("uv", places.ravel())
        obj.data.uv_layers.active_index = 0


def run(animal, everything):
    start = time.time()
    coat = importlib.import_module(getattr(animal, "COAT", animal.NAME + "_coat"))
    motion = importlib.import_module(getattr(animal, "MOTION", animal.NAME + "_motion"))
    # where one run may not be long: "keep rig" stops with all made and saved, "export" writes it out
    held = os.path.join(tempfile.gettempdir(), "rr_animals", animal.NAME + "_rigged")
    if "export" in build.ARGS:
        with open(held + ".pickle", "rb") as handle:
            state = pickle.load(handle)
        sources = {f: md5(os.path.join(build.HERE, f)) for f in sorted(SHARED + animal.SOURCES)}
        assert state["sources"] == sources, "the sources changed since the rig stage"
        bpy.ops.wm.open_mainfile(filepath=held + ".blend")
        finish(animal, motion, state, start)
        return
    verts, faces, part = join(animal, everything)
    near = build.make_object(animal.NAME + "_near", verts, faces)
    print("PART joined at %.0f s" % time.perf_counter(), flush=True)
    unwrap(animal, near, verts)
    print("PART unwrapped at %.0f s" % time.perf_counter(), flush=True)
    uv, attr = loop_data(near, part)
    # "coat=2" paints that one alone and stops, where a run may not be long; "keep" then does the rest
    only = next((int(a[5:]) for a in build.ARGS if a.startswith("coat=")), None)
    laid = hashlib.md5(np.round(uv, 4).tobytes()).hexdigest()
    noted = os.path.join(os.path.dirname(held), animal.NAME + "_painted.json")
    marks = {}
    if os.path.exists(noted):
        with open(noted) as handle:
            marks = json.load(handle)
    if "keep" not in build.ARGS:  # while working on movement: the painted images stay
        textures(animal, coat, uv, attr, only)
        marks.update({str(i + 1): laid for i in range(len(animal.SEEDS)) if not only or i + 1 == only})
        os.makedirs(os.path.dirname(noted), exist_ok=True)
        with open(noted, "w") as handle:
            json.dump(marks, handle)
    painted_here = all(marks.get(str(i + 1)) == laid for i in range(len(animal.SEEDS)))
    print("PART painted in %.0f s, unwrap %s" % (time.time() - start, laid[:8]))
    if only:
        return

    mid = middle(animal, near, faces, part)
    add_cards(animal, near, "near")
    if hasattr(animal, "cards"):
        add_cards(animal, mid, "mid")
        verts, faces = build.arrays(near)
        part = np.concatenate([part, np.full(len(verts) - len(part), animal.PARTS.index("mane"))])
    fur_colours(animal, coat, near, part)

    bones = animal.skeleton()
    armature = rig.make_armature(bones)
    weights = part_weights(animal, verts, faces, part, bones)
    material = bpy.data.materials.new(animal.NAME + "_coat")

    levels = {"near": near, "mid": mid}
    for name in ("far", "vfar"):
        v, f = far.make(animal, name)
        obj = build.make_object(animal.NAME + "_" + name, v, f)
        uvs = side_uv(animal, v)
        layer = obj.data.uv_layers.new(name="UVMap")
        layer.data.foreach_set("uv", uvs[f].astype(np.float32).ravel())
        if name == "far":
            add_cards(animal, obj, name)
        levels[name] = obj

    counts = {}
    for name, obj in levels.items():
        obj.data.materials.clear()
        obj.data.materials.append(material)
        v = np.array([p.co for p in obj.data.vertices], float)
        w = weights if name == "near" else transfer(v, verts, weights)
        rig.bind(obj, armature, list(bones), w)
        obj.data.calc_loop_triangles()
        counts[name] = len(obj.data.loop_triangles)
        print("PART %s %d at %.0f s" % (name, counts[name], time.time() - start), flush=True)

    if hasattr(animal, "morph"):  # a shape a coat can ask for, such as a mane cut short
        for name, obj in levels.items():
            add_shape(animal, obj, verts, part)

    bpy.context.scene.render.fps = rig.FPS
    every = getattr(motion, "KEY_EVERY", None)  # frames between keys, by clip, where a file must stay small
    once = getattr(motion, "ONCE", {})  # clips that do not loop: the clip whose first pose each ends in
    clips = {}
    for name, (seconds, speed, pose) in motion.clips().items():
        def at(t, pose=pose):
            body, feet = pose(t)
            return rig.assemble_pose(bones, animal, body, feet)
        info = rig.bake(armature, bones, name, seconds, at, (every or {}).get(name, 1), name in once)
        info.update({"speed": speed, "stride": round(speed * info["seconds"], 4), "stance": motion.stance(name)})
        if name in motion.FLIGHT:
            info["flight"] = True
        if name in motion.MOST_UP:
            info["most_up"] = motion.MOST_UP[name]
        if name in once:
            info["once"], info["into"] = True, once[name]
        clips[name] = info
        print("PART clip %-7s %.2f s, shoulder or hip gave at most %.3f m, at %.0f s" % (name, info["seconds"], info["slide_given"], time.time() - start), flush=True)

    state = {"painted_here": painted_here, "counts": counts, "bones": len(bones), "clips": clips, "body": verts[part == 0],
             "sources": {f: md5(os.path.join(build.HERE, f)) for f in sorted(SHARED + animal.SOURCES)}}
    if "rig" in build.ARGS:
        bpy.ops.wm.save_as_mainfile(filepath=held + ".blend", compress=False)
        with open(held + ".pickle", "wb") as handle:
            pickle.dump(state, handle)
        print("PART done in %.0f s, rigged and saved" % (time.time() - start))
        return
    finish(animal, motion, state, start)


def finish(animal, motion, state, start):
    """Writes the finished .glb and its json."""
    every = getattr(motion, "KEY_EVERY", None)
    path = os.path.join(OUT, animal.NAME + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True, export_materials="EXPORT",
                              export_animations=True, export_animation_mode="NLA_TRACKS", export_force_sampling=True,
                              export_optimize_animation_size=True, export_tangents=True, export_normals=True,
                              export_texcoords=True, export_apply=False, export_skins=True, export_all_influences=False,
                              export_def_bones=False, export_anim_slide_to_zero=True,
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False)
    if hasattr(animal, "cards"):
        bend(path, animal)
    if every:
        thin(path, every)
    steps = getattr(animal, "KEY_STEP", {})  # clip: a slow one needs fewer than rig.FPS keys a second
    if steps:
        thin_keys(path, steps)

    body = state["body"]
    info = {"animal": animal.LABEL, "levels": state["counts"], "budgets": animal.BUDGETS, "bones": state["bones"],
            "clips": state["clips"],
            "coats": [coat_file(animal, i) for i in range(len(animal.SEEDS))],
            "sizes": animal.sizes(body), "views": animal.VIEWS,
            # each foot's bone, and where its sole rests in Godot's axes
            "feet": {leg: rig.foot_bone(animal, leg) for leg in rig.LEGS},
            "soles": {leg: godot(rig.sole(animal, leg)) for leg in rig.LEGS}}
    if hasattr(animal, "card_strips"):
        info["cutout"] = True
    if hasattr(animal, "SHORT"):
        info["short"] = animal.SHORT
    if hasattr(animal, "CARRY"):  # for hunting: where a hand takes hold, and how high the back stands
        info["carry"], info["standing_height"] = godot(animal.CARRY), animal.STANDING_HEIGHT
    info["sources"] = state["sources"]
    # the unwrap the pictures were painted for; where this build knows of none, what was written stays
    described = os.path.join(OUT, animal.NAME + ".json")
    if state["painted_here"]:
        info["painted"] = uvlayout.uv_hash(path)
    elif os.path.exists(described):
        with open(described) as handle:
            info["painted"] = json.load(handle).get("painted")
    with open(described, "w", newline="\n") as handle:
        json.dump(info, handle, indent=1, sort_keys=True)
    print("PART done in %.0f s" % (time.time() - start))


def thin(path, steps):
    """The exporter keys every bone on every frame. A slow clip needs far fewer: each clip named in
    `steps` keeps one key in that many, and a bone that never moves keeps one at each end."""
    with open(path, "rb") as handle:
        data = handle.read()
    length = struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20:20 + length])
    blob = data[28 + length:]
    views, accessors = doc["bufferViews"], doc["accessors"]
    wide = {"SCALAR": 1, "VEC3": 3, "VEC4": 4}

    def values(index):
        a = accessors[index]
        assert a["componentType"] == 5126
        start = views[a["bufferView"]].get("byteOffset", 0) + a.get("byteOffset", 0)
        n = wide[a["type"]]
        return np.frombuffer(blob, np.float32, a["count"] * n, start).reshape(-1, n)

    fresh, dropped, made = [], set(), {}

    def put(kind, array):
        key = (kind, array.tobytes())
        if key not in made:
            a = {"componentType": 5126, "type": kind, "count": len(array), "bufferView": -1 - len(fresh)}
            if kind == "SCALAR":
                a["min"], a["max"] = [float(array.min())], [float(array.max())]
            fresh.append(array.astype(np.float32).tobytes())
            made[key] = len(accessors)
            accessors.append(a)
        return made[key]

    for animation in doc.get("animations", []):
        step = steps.get(animation["name"], 1)
        for sampler in animation["samplers"]:
            assert sampler.get("interpolation", "LINEAR") != "CUBICSPLINE"
            times, out = values(sampler["input"]), values(sampler["output"])
            keep = sorted(set(range(0, len(times), step)) | {len(times) - 1})
            if np.abs(out - out[0]).max() < 1e-5:
                keep = [0, len(times) - 1]
            dropped |= {accessors[sampler["input"]]["bufferView"], accessors[sampler["output"]]["bufferView"]}
            sampler["input"] = put("SCALAR", times[keep])
            sampler["output"] = put(accessors[sampler["output"]]["type"], out[keep])
    # the old keys' accessors go, and every other view is copied over in order
    used = set()
    for mesh in doc["meshes"]:
        for p in mesh["primitives"]:
            used |= set(p["attributes"].values()) | {p["indices"]}
            for target in p.get("targets", []):
                used |= set(target.values())
    used |= {s["inverseBindMatrices"] for s in doc.get("skins", [])}
    for animation in doc.get("animations", []):
        for sampler in animation["samplers"]:
            used |= {sampler["input"], sampler["output"]}
    order = sorted(used)
    index = {old: new for new, old in enumerate(order)}
    out_views, chunks, at, seen = [], [], 0, {}

    def view(source):
        nonlocal at
        if source not in seen:
            if source < 0:
                body, extra = fresh[-1 - source], {}
            else:
                v = views[source]
                start = v.get("byteOffset", 0)
                body = blob[start:start + v["byteLength"]]
                extra = {k: v[k] for k in ("byteStride", "target") if k in v}
            seen[source] = len(out_views)
            out_views.append(dict(buffer=0, byteOffset=at, byteLength=len(body), **extra))
            chunks.append(body + b"\0" * (-len(body) % 4))
            at += len(chunks[-1])
        return seen[source]

    kept = []
    for old in order:
        a = accessors[old]
        if "bufferView" in a:
            a["bufferView"] = view(a["bufferView"])
        for piece in (a.get("sparse", {}).get("indices"), a.get("sparse", {}).get("values")):
            if piece:
                piece["bufferView"] = view(piece["bufferView"])
        kept.append(a)
    for mesh in doc["meshes"]:
        for p in mesh["primitives"]:
            p["attributes"] = {k: index[v] for k, v in p["attributes"].items()}
            p["indices"] = index[p["indices"]]
            p["targets"] = [{k: index[v] for k, v in t.items()} for t in p.get("targets", [])]
            if not p["targets"]:
                del p["targets"]
    for s in doc.get("skins", []):
        s["inverseBindMatrices"] = index[s["inverseBindMatrices"]]
    for animation in doc.get("animations", []):
        for sampler in animation["samplers"]:
            sampler["input"], sampler["output"] = index[sampler["input"]], index[sampler["output"]]
    doc["accessors"], doc["bufferViews"], doc["buffers"] = kept, out_views, [{"byteLength": at}]
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    with open(path, "wb") as handle:
        handle.write(struct.pack("<III", 0x46546C67, 2, 28 + len(text) + at))
        handle.write(struct.pack("<II", len(text), 0x4E4F534A) + text)
        handle.write(struct.pack("<II", at, 0x004E4942) + b"".join(chunks))


def thin_keys(path, steps):
    """Keeps every steps[clip]-th key of a clip in a .glb (all of one not named), and always the last,
    so that loops still close."""
    with open(path, "rb") as handle:
        raw = handle.read()
    length = struct.unpack_from("<I", raw, 12)[0]
    doc = json.loads(raw[20:20 + length])
    blob = raw[20 + length + 8:]
    accessors, views = doc["accessors"], doc["bufferViews"]
    keyed, copies = {}, {}
    for clip in doc["animations"]:
        step = steps.get(clip["name"].replace("_rig", ""), 1)
        for sampler in clip["samplers"]:
            for end in ("input", "output"):
                i = sampler[end]
                if keyed.setdefault(i, step) != step:  # shared with a clip thinned otherwise: its own copy
                    if (i, step) not in copies:
                        copies[i, step] = len(accessors)
                        views.append(dict(views[accessors[i]["bufferView"]]))
                        accessors.append(dict(accessors[i], bufferView=len(views) - 1))
                        keyed[copies[i, step]] = step
                    sampler[end] = copies[i, step]
    assert len({a["bufferView"] for a in accessors}) == len(accessors), "one accessor to a view"
    out, moved = bytearray(), []
    for i, accessor in enumerate(accessors):
        view = views[accessor["bufferView"]]
        data = blob[view.get("byteOffset", 0):view.get("byteOffset", 0) + view["byteLength"]]
        count = accessor["count"]
        step = keyed.get(i, 1)
        if step > 1 and count > 2:
            wide = len(data) // count
            kept = sorted(set(range(0, count, step)) | {count - 1})
            data = b"".join(data[k * wide:(k + 1) * wide] for k in kept)
            accessor["count"] = len(kept)
        if i in keyed and "min" in accessor and accessor["type"] == "SCALAR":
            times = struct.unpack("<%df" % accessor["count"], data[:4 * accessor["count"]])
            accessor["min"], accessor["max"] = [min(times)], [max(times)]
        moved.append((view, len(out) + (-len(out) % 4), data))
        out += bytes(-len(out) % 4) + data
    for view, offset, data in moved:  # only now: a copy still reads where its original lay
        view["byteOffset"], view["byteLength"] = offset, len(data)
    out += bytes(-len(out) % 4)
    doc["buffers"][0]["byteLength"] = len(out)
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    with open(path, "wb") as handle:
        handle.write(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(out)))
        handle.write(struct.pack("<I4s", len(text), b"JSON") + text + struct.pack("<I4s", len(out), b"BIN\0") + bytes(out))


def godot(p):
    return [p[0], p[2], -p[1]]


def md5(path):
    with open(path, "rb") as handle:
        return hashlib.md5(handle.read().replace(b"\r\n", b"\n")).hexdigest()
