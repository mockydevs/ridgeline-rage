"""The everyday people of assets/people, as the riders are made from them: their meshes and bones in
bike space, thinned, and the one picture atlas they are all drawn with (their own faces, skins,
clothes, shoes and hair, and the riders' waistcoats and jackets, painted here)."""
import os
import re

import bpy
import numpy as np
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
PEOPLE = os.path.join(os.path.dirname(os.path.dirname(HERE)), "people")



def _game():
    """What the game's people wear, read from world/people/person.gd, so that new hair comes along
    when this is run again."""
    path = os.path.join(os.path.dirname(os.path.dirname(PEOPLE)), "world", "people", "person.gd")
    with open(path, encoding="utf-8") as handle:
        text = handle.read()
    table = text[text.index("const WEARS"):text.index("const TINTS")]
    worn = {name: dict(re.findall(r'"(\w+)": "(\w+)"', row)) for name, row in re.findall(r'"(\w+)": \{([^{}]*)\}', table)}
    return worn


GAME = _game()
# Who travels here is Kenyan. Of the pictures of skin of assets/people the deeper ones are worn, most
# of them taken deeper still, one a little lighter: (picture, how much of its red, green and blue is left, in linear
# light). No face is new. One in nine, woman5, keeps a lighter skin as it was painted.
SKINS = {
    "man": ("designed_male", (0.31, 0.27, 0.27)),
    "man2": ("designed_brown", (0.43, 0.38, 0.36)),
    "man3": ("designed_bearded", (0.27, 0.19, 0.15)),
    "woman": ("designed_umber", (1.01, 0.82, 0.84)),
    "woman3": ("designed_dark", (0.46, 0.40, 0.36)),
    "woman5": ("designed_female", None),
}
SKIN_TONES = {picture: tone for picture, tone in SKINS.values() if tone}
# the folds of the cloth each wears
FOLDS = {"man": "male_casualsuit04", "man2": "male_casualsuit03", "man3": "male_casualsuit04", "woman": "female_casualsuit01",
         "woman3": "female_casualsuit01", "woman5": "female_sportsuit01"}
# name: (model, skin, folds of the cloth, hair, brows); name_b is the same one in other clothes
WEARS = {}
for _name in ("man", "man_b", "man2", "man2_b", "man3", "man3_b", "woman", "woman3", "woman5"):
    _who = _name.replace("_b", "")
    WEARS[_name] = (_who, SKINS[_who][0], FOLDS[_who], GAME[_who].get("Hair"),
                    "eyebrow010" if _who.startswith("woman") else "eyebrow001")
HAIRS = sorted({w[3] for w in WEARS.values() if w[3]})
# Hair is left as it grows, nearly black.
HAIR_TINTS = {}

# ----- the atlas ------------------------------------------------------------------------------------

WIDE, HIGH = 2048, 3072
CLOTHES = ["man", "man2", "man3", "man_b", "man2_b", "man3_b", "woman", "woman3", "woman5"]
BIG = [n + "_clothes" for n in CLOTHES] + ["vest_lime", "vest_orange", "leather", "padded"] + sorted({w[1] for w in WEARS.values()})
SHOES = ["shoe_black", "boot_brown", "boot_strap", "shoe_brown", "sandal", "trainer_white", "trainer_blue", "trainer_dark"]
SMALL = SHOES + HAIRS + ["eyes", "eyebrow001", "eyebrow010"]
LAYOUT = {}
for _i, _name in enumerate(BIG):  # 512 squares, four in a row
    LAYOUT[_name] = (_i % 4 * 512, _i // 4 * 512, 512)
_under = (len(BIG) + 3) // 4 * 512
for _i, _name in enumerate(SMALL):  # 256 squares, eight in a row
    LAYOUT[_name] = (_i % 8 * 256, _under + _i // 8 * 256, 256)
assert _under + ((len(SMALL) + 7) // 8) * 256 <= HIGH
VEST_SHIFT = 512.0 / WIDE  # from the lime waistcoat to the orange one


def uv(name, u, v):
    """Atlas coordinates of a point of a picture, v downward, kept off its edges."""
    x, y, s = LAYOUT[name]
    return ((x + 1.0 + min(1.0, max(0.0, u)) * (s - 2.0)) / WIDE, (y + 1.0 + min(1.0, max(0.0, v)) * (s - 2.0)) / HIGH)


def _read(path, size):
    """A picture scaled to a square: rows from the top, RGBA."""
    image = bpy.data.images.load(path)
    image.colorspace_settings.name = "Non-Color"
    image.scale(size, size)
    pixels = np.array(image.pixels[:], np.float32).reshape(size, size, -1)[::-1].copy()
    bpy.data.images.remove(image)
    if pixels.shape[2] == 3:
        pixels = np.dstack([pixels, np.ones((size, size), np.float32)])
    return pixels


def _picture(name):
    for end in (".jpg", ".png"):
        path = os.path.join(PEOPLE, name + end)
        if os.path.exists(path):
            return path
    raise KeyError(name)


def _noise(size, step, seed):
    rng = np.random.default_rng(seed)
    coarse = rng.random((step + 1, step + 1))
    at = np.arange(size) * step / size
    i = at.astype(int)
    f = at - i
    rows = coarse[i] * (1 - f)[:, None] + coarse[i + 1] * f[:, None]
    return rows[:, i] * (1 - f) + rows[:, i + 1] * f


# The waistcoat's picture and outline share these: angle round the body from the front (degrees) and
# height as a share of the way from the waist (0) to the neck (1).
BANDS = ((0.14, 0.24), (0.33, 0.43))
V_BOTTOM = 0.66
STRAP = 0.80  # where the shoulder straps start to go over
ARMPIT = 0.50
BACK_NECK = 0.90
PICTURE_LOW, PICTURE_HIGH = -0.10, 1.05  # the heights a waistcoat's or jacket's picture spans


def vest_top(angle):
    """The upper edge: a V neck, round arm holes, a round back neck. angle 0 to 180 from the front."""
    a = abs(angle)
    if a <= 24:
        return V_BOTTOM + (STRAP - V_BOTTOM) * (a / 24.0)
    if a < 48:
        return STRAP
    if a <= 132:
        t = (a - 90.0) / 42.0
        return STRAP - (STRAP - ARMPIT) * float(np.sqrt(max(0.0, 1.0 - t * t)))
    if a < 156:
        return STRAP
    return STRAP + (BACK_NECK - STRAP) * float(np.sin((a - 156.0) / 24.0 * np.pi / 2))


def _vest_picture(colour, size=512):
    y, x = np.mgrid[0:size, 0:size] / (size - 1.0)
    angle = (x - 0.5) * 360.0
    height = PICTURE_HIGH - y * (PICTURE_HIGH - PICTURE_LOW)
    top = np.vectorize(vest_top)(angle[0])[None, :]
    rgb = np.ones((size, size, 3)) * colour
    rgb *= (0.93 + 0.12 * _noise(size, 24, 2) + 0.05 * _noise(size, 128, 3))[..., None] * 0.97
    for low, high in BANDS:
        band = (height > low) & (height < high)
        rgb[band] = np.array([0.74, 0.76, 0.77]) * (0.94 + 0.12 * _noise(size, 256, 5))[band][:, None]
        rgb[(np.abs(height - low) < 0.006) | (np.abs(height - high) < 0.006)] *= 0.72
    # the bound edges and the line of stitches inside them
    edge = (top - height < 0.035) | (height < 0.035)
    rgb[edge] *= 0.60
    stitch = ((np.abs(top - height - 0.052) < 0.005) | (np.abs(height - 0.052) < 0.005)) & (np.sin(x * size * 1.3) > -0.2)
    rgb[stitch] *= 0.55
    # the zip, closed, from the point of the V to the hem
    zip_ = (np.abs(angle) < 3.2) & (height < V_BOTTOM - 0.01)
    rgb[zip_] = (np.array([0.10, 0.10, 0.11]) * (1.0 + 2.2 * (np.sin(y * size * 0.9) > 0.2)[..., None]))[zip_]
    pull = (np.abs(angle) < 2.0) & (np.abs(height - (V_BOTTOM - 0.05)) < 0.022)
    rgb[pull] = (0.55, 0.56, 0.58)
    return np.dstack([np.clip(rgb, 0, 1), np.ones((size, size))])


def _jacket_picture(padded, size=512):
    """The body over the upper three quarters, a sleeve's cloth below."""
    y, x = np.mgrid[0:size, 0:size] / (size - 1.0)
    base = np.array([0.075, 0.105, 0.180]) if padded else np.array([0.165, 0.098, 0.058])
    grain = 0.80 + 0.30 * _noise(size, 96, 11) + 0.20 * _noise(size, 12, 12)
    rgb = np.ones((size, size, 3)) * base * grain[..., None]
    body = y < 0.75
    if padded:  # stitched rolls, lit on top and dark in the seam
        roll = np.where(body, y / 0.75 * 8.0, (y - 0.75) / 0.25 * 2.0) % 1.0
        rgb *= (0.55 + 0.75 * np.sin(np.pi * np.clip(roll, 0.02, 0.98)) ** 0.6)[..., None]
    else:  # seams of a leather jacket: yoke, side panels, elbow
        angle = (x - 0.5) * 360.0
        seam = body & ((np.abs(y - 0.20) < 0.004) | (np.abs(np.abs(angle) - 38.0) < 0.8) | (np.abs(np.abs(angle) - 142.0) < 0.8))
        seam |= (~body) & (np.abs(x - 0.5) < 0.004)
        rgb[seam] *= 0.45
        for dx in (-1, 1):  # worn light beside the seams
            rgb[np.roll(seam, dx * 3, axis=1)] *= 1.35
        pocket = body & (np.abs(y - 0.55 - (np.abs(angle) - 30) * 0.0016) < 0.006) & (np.abs(np.abs(angle) - 30) < 11)
        rgb[pocket] = (0.30, 0.29, 0.27)
    zip_ = body & (np.abs((x - 0.5) * 360.0) < 2.6)
    rgb[zip_] = (np.array([0.06, 0.06, 0.065]) * (1.0 + 3.0 * (np.sin(y * size * 0.9) > 0.3)[..., None]))[zip_]
    band = body & (np.abs(y - 0.735) < 0.016)  # the waistband
    rgb[band] *= 0.6
    return np.dstack([np.clip(rgb, 0, 1), np.ones((size, size))])


def paint():
    """(colour RGBA, normals RGB at half size), rows from the top."""
    colour = np.zeros((HIGH, WIDE, 4), np.float32)
    colour[..., :3] = 0.3
    colour[..., 3] = 1.0
    normal = np.zeros((HIGH // 2, WIDE // 2, 3), np.float32)
    normal[:] = (0.5, 0.5, 1.0)
    bumps = {w[2]: [] for w in WEARS.values()}
    for name in CLOTHES:
        bumps[WEARS[name][2]].append(name + "_clothes")
    for name, (x, y, s) in LAYOUT.items():
        if name.startswith("vest"):
            made = _vest_picture(np.array([0.80, 0.93, 0.06]) if name == "vest_lime" else np.array([0.98, 0.40, 0.03]))
        elif name in SHOES:
            import shoes
            made = shoes.picture(name, s)
        elif name in ("leather", "padded"):
            made = _jacket_picture(name == "padded")
        else:
            made = _read(_picture(name), s)
            if name not in HAIRS + ["eyebrow001", "eyebrow010"]:
                made[..., 3] = 1.0
            if name in HAIR_TINTS:  # the game multiplies in linear light
                made[..., :3] = np.clip(made[..., :3] * np.array(HAIR_TINTS[name], np.float32) ** (1 / 2.2), 0.0, 1.0)
        if name in SKIN_TONES:
            made[..., :3] = np.clip(made[..., :3] * np.array(SKIN_TONES[name], np.float32) ** (1 / 2.2), 0.0, 1.0)
        colour[y:y + s, x:x + s] = made
    for folds, names in bumps.items():
        made = _read(os.path.join(PEOPLE, folds + "_normal.jpg"), 256)[..., :3]
        for name in names:
            x, y, s = LAYOUT[name]
            normal[y // 2:(y + s) // 2, x // 2:(x + s) // 2] = made
    return colour, normal


def sources():
    """Every file of assets/people that goes into the riders."""
    found = {os.path.join(PEOPLE, WEARS[n][0] + ".glb") for n in WEARS}
    found |= {_picture(n) for n in LAYOUT if not n.startswith("vest") and n not in SHOES + ["leather", "padded"]}
    found |= {os.path.join(PEOPLE, w[2] + "_normal.jpg") for w in WEARS.values()}
    return sorted(found)


# ----- the models -----------------------------------------------------------------------------------

_loaded = {}


class Mesh:
    """verts (N,3), faces (lists of vertex numbers), uvs (per face, per corner, v downward), weights (N,B)."""

    def __init__(self, verts, faces, uvs, weights):
        self.verts, self.faces, self.uvs, self.weights = verts, faces, uvs, weights

    def keep(self, pick):
        """The faces pick(centre, vertex numbers) says yes to, with only the vertices they use."""
        chosen = [k for k, f in enumerate(self.faces) if pick(self.verts[f].mean(axis=0), f)]
        used = sorted({i for k in chosen for i in self.faces[k]})
        index = {old: new for new, old in enumerate(used)}
        return Mesh(self.verts[used], [[index[i] for i in self.faces[k]] for k in chosen], [self.uvs[k] for k in chosen],
                    self.weights[used])


def load(model):
    """{"bones": [names], "heads": {name: Vector}, "meshes": {name: Mesh}} of one person, T-posed, facing -z."""
    if model in _loaded:
        return _loaded[model]
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(PEOPLE, model + ".glb"))
    new = [o for o in bpy.data.objects if o not in before]
    rig = next(o for o in new if o.type == "ARMATURE")
    turn = lambda p: (p[0], p[2], -p[1])
    bones = [b.name for b in rig.data.bones]
    heads = {b.name: Vector(turn(rig.matrix_world @ b.head_local)) for b in rig.data.bones}
    index = {b: i for i, b in enumerate(bones)}
    meshes = {}
    for obj in new:
        if obj.type != "MESH" or not obj.vertex_groups:
            continue
        data = obj.data
        # the file splits points at picture seams: welded again, or thinning would open them
        weld, ids, points, weights = {}, [], [], []
        groups = [g.name for g in obj.vertex_groups]
        for v in data.vertices:
            p = turn(obj.matrix_world @ v.co)
            key = tuple(round(c, 5) for c in p)
            if key not in weld:
                weld[key] = len(points)
                points.append(p)
                row = np.zeros(len(bones))
                for g in v.groups:
                    if groups[g.group] in index:
                        row[index[groups[g.group]]] = g.weight
                weights.append(row / max(row.sum(), 1e-9))
            ids.append(weld[key])
        layer = data.uv_layers[0].data
        faces, uvs = [], []
        for poly in data.polygons:
            f = [ids[i] for i in poly.vertices]
            if len(set(f)) == len(f):
                faces.append(f)
                uvs.append([(layer[i].uv[0], 1.0 - layer[i].uv[1]) for i in poly.loop_indices])
        meshes[obj.name.split(".")[0]] = Mesh(np.array(points), faces, uvs, np.array(weights))
    for obj in new:
        data = obj.data
        bpy.data.objects.remove(obj)
        if isinstance(data, bpy.types.Mesh):
            bpy.data.meshes.remove(data)
    _loaded[model] = {"bones": bones, "heads": heads, "meshes": meshes}
    return _loaded[model]


def thin(mesh, target):
    """The mesh in about `target` triangles, keeping its picture coordinates and bone weights."""
    have = sum(len(f) - 2 for f in mesh.faces)
    if have <= target:
        return mesh
    data = bpy.data.meshes.new("thin")
    data.from_pydata([tuple(p) for p in mesh.verts], [], mesh.faces)
    layer = data.uv_layers.new(name="UVMap")
    layer.data.foreach_set("uv", [c for face in mesh.uvs for u, v in face for c in (u, 1.0 - v)])
    obj = bpy.data.objects.new("thin", data)
    bpy.context.scene.collection.objects.link(obj)
    used = [b for b in range(mesh.weights.shape[1]) if mesh.weights[:, b].max() > 0.004]
    for b in used:
        group = obj.vertex_groups.new(name=str(b))
        for i in np.nonzero(mesh.weights[:, b] > 0.004)[0]:
            group.add([int(i)], float(mesh.weights[i, b]), "REPLACE")
    mod = obj.modifiers.new("d", "DECIMATE")
    mod.ratio = target / have
    mod.use_collapse_triangulate = True
    out = bpy.data.meshes.new_from_object(obj.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    out.calc_loop_triangles()
    verts = np.array([p.co[:] for p in out.vertices])
    weights = np.zeros((len(verts), mesh.weights.shape[1]))
    for i, v in enumerate(out.vertices):
        for g in v.groups:
            weights[i, used[g.group]] = g.weight
    weights /= np.maximum(weights.sum(axis=1), 1e-9)[:, None]
    layer = out.uv_layers[0].data
    faces = [list(t.vertices) for t in out.loop_triangles]
    uvs = [[(layer[i].uv[0], 1.0 - layer[i].uv[1]) for i in t.loops] for t in out.loop_triangles]
    bpy.data.objects.remove(obj)
    bpy.data.meshes.remove(data)
    bpy.data.meshes.remove(out)
    return Mesh(verts, faces, uvs, weights)
