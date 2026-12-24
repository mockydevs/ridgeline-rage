"""Makes the everyday people: assets/people/<name>.glb and their pictures.

    blender --background --python assets/people/source/build_people.py -- <assets> [name ...]

<assets> is the unpacked "MakeHuman system assets" (CC0, makehumancommunity.org). Requires the MPFB
add-on, as assets/rider/make_human.py does, whose body, face and bones are used here: everybody has
the rider's bones, stands in a T-pose with the soles on the ground and faces -z in the game.
"""
import os
import sys

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.dirname(HERE)
RIDER = os.path.join(OUT, "..", "rider", "make_human.py")
ARGS = sys.argv[sys.argv.index("--") + 1:]
ASSETS = ARGS[0]

# Name: body, height in m without shoes, skin, then [what, folder, asset, largest picture]
MAN = {"gender": 1.0, "age": 0.50, "muscle": 0.56, "weight": 0.50, "proportions": 0.70, "height": 0.6}
WOMAN = {"gender": 0.0, "age": 0.50, "muscle": 0.50, "weight": 0.52, "proportions": 0.72, "height": 0.6, "cupsize": 0.5, "firmness": 0.6}
FACE = [["Eyes", "eyes", "low-poly", 512], ["Brows", "eyebrows", "eyebrow001", 512], ["Lashes", "eyelashes", "eyelashes01", 512],
        ["Teeth", "teeth", "teeth_base", 512]]
# Cropped hair is in the picture of the skin.
HAIR = {"woman": "afro01", "woman2": "braid01", "woman3": "long01", "woman5": "ponytail01", "woman6": "braid01", "woman7": "afro01"}
# PARTY is the short top of the tracksuit over the skirt, cut to a mini.
PARTY = "party"
JEANS, SHORTS, SKIRT, TRACKSUIT = "female_casualsuit01", "female_casualsuit02", "female_elegantsuit01", "female_sportsuit01"
PEOPLE = {
    "man": [MAN, 1.75, "young_african_male", "male_casualsuit04", 2048, "shoes04"],
    "man2": [dict(MAN, age=0.62, weight=0.60, muscle=0.5), 1.71, "middleage_african_male", "male_casualsuit03", 1024, "shoes04"],
    "man3": [dict(MAN, age=0.72, weight=0.86, muscle=0.45, proportions=0.45), 1.70, "old_african_male", "male_casualsuit04", 1024, "shoes03"],
    # Grown women of all shapes: middling, full all over, curved, slender, athletic.
    "woman": [WOMAN, 1.65, "young_african_female", JEANS, 2048, "shoes01"],
    "woman2": [dict(WOMAN, age=0.64, weight=0.84, muscle=0.45, cupsize=0.72, firmness=0.4), 1.62, "middleage_african_female", SKIRT, 1024, "shoes03"],
    "woman3": [dict(WOMAN, age=0.54, weight=0.60, cupsize=0.80, firmness=0.6), 1.66, "young_african_female", JEANS, 1024, "shoes03"],
    "woman4": [dict(WOMAN, weight=0.30, muscle=0.45, cupsize=0.18, firmness=0.7), 1.75, "young_african_female", SHORTS, 1024, "shoes01"],
    "woman5": [dict(WOMAN, age=0.53, weight=0.48, muscle=0.80, cupsize=0.38, firmness=0.75), 1.70, "young_african_female", TRACKSUIT, 1024, "shoes04"],
    "woman6": [dict(WOMAN, age=0.53, weight=0.64, cupsize=0.68, firmness=0.6), 1.67, "young_african_female", PARTY, 1024, "shoes03"],
    "woman7": [dict(WOMAN, age=0.52, weight=0.42, cupsize=0.45, firmness=0.7), 1.70, "young_african_female", PARTY, 1024, "shoes03"],
}
# Further shaping: targets of MakeHuman and how much of each.
SHAPES = {
    "woman2": {"hip/hip-scale-horiz-incr": 0.35, "buttocks/buttocks-volume-incr": 0.4},
    "woman3": {"hip/hip-scale-horiz-incr": 0.55, "buttocks/buttocks-volume-incr": 0.75, "torso/measure-waist-circ-decr": 0.35,
               "legs/measure-thigh-circ-incr": 0.35},
    "woman4": {"hip/hip-scale-horiz-decr": 0.25},
    "woman6": {"hip/hip-scale-horiz-incr": 0.45, "buttocks/buttocks-volume-incr": 0.6, "torso/measure-waist-circ-decr": 0.25},
    "woman5": {"torso/torso-vshape-incr": 0.2, "buttocks/buttocks-volume-incr": 0.25},
}
# What makes each face its own.
FACES = {
    "man2": {"head/head-square": 0.45, "nose/nose-width2-incr": 0.35, "chin/chin-width-incr": 0.4},
    "man3": {"head/head-round": 0.6, "nose/nose-volume-incr": 0.4, "cheek/l-cheek-volume-incr": 0.5, "cheek/r-cheek-volume-incr": 0.5},
    "woman": {"head/head-oval": 0.4, "mouth/mouth-lowerlip-volume-incr": 0.25},
    "woman2": {"head/head-round": 0.6, "cheek/l-cheek-volume-incr": 0.5, "cheek/r-cheek-volume-incr": 0.5, "nose/nose-width2-incr": 0.25},
    "woman3": {"head/head-diamond": 0.35, "mouth/mouth-upperlip-volume-incr": 0.35, "mouth/mouth-lowerlip-volume-incr": 0.35, "nose/nose-width2-decr": 0.3},
    "woman4": {"head/head-oval": 0.7, "cheek/l-cheek-bones-incr": 0.6, "cheek/r-cheek-bones-incr": 0.6, "forehead/forehead-nubian-incr": 0.3},
    "woman5": {"head/head-rectangular": 0.3, "chin/chin-bones-incr": 0.3, "nose/nose-volume-decr": 0.35},
    "woman6": {"head/head-round": 0.35, "mouth/mouth-scale-horiz-incr": 0.35, "nose/nose-point-width-incr": 0.25},
    "woman7": {"head/head-diamond": 0.5, "nose/nose-width3-decr": 0.4, "chin/chin-width-decr": 0.35, "mouth/mouth-upperlip-volume-incr": 0.25},
}
SMILE = {"expression/units/african/mouth-corner-puller": 0.22}
# How the face moves in the game: a shape key each, 0 to 1.
UNIT = "expression/units/african/"
MOVES = {
    "Talk": {UNIT + "mouth-open": 0.55, UNIT + "mouth-part-later": 0.3},
    "Blink": {UNIT + "eye-left-closure": 1.0, UNIT + "eye-right-closure": 1.0},
    "Smile": {UNIT + "mouth-corner-puller": 0.75, UNIT + "eye-left-slit": 0.25, UNIT + "eye-right-slit": 0.25},
}
# Shirt, trim, and a printed pattern or none.
DYES = {
    "man": [(0.72, 0.70, 0.64), (0.10, 0.20, 0.32), ""], "man_b": [(0.50, 0.10, 0.08), (0.85, 0.80, 0.70), ""],
    "man2": [(0.12, 0.28, 0.20), (0.70, 0.60, 0.30), ""], "man2_b": [(0.75, 0.42, 0.08), (0.12, 0.10, 0.30), "kitenge"],
    "woman": [(0.80, 0.46, 0.06), (0.08, 0.12, 0.34), "kitenge"], "woman_b": [(0.42, 0.10, 0.28), (0.85, 0.80, 0.72), ""],
    "woman2": [(0.78, 0.74, 0.66), (0.52, 0.10, 0.10), "kitenge"], "woman2_b": [(0.10, 0.22, 0.34), (0.60, 0.62, 0.66), ""],
    "woman3": [(0.55, 0.07, 0.12), (0.08, 0.07, 0.07), ""], "woman3_b": [(0.10, 0.36, 0.42), (0.85, 0.55, 0.10), "kitenge"],
    "woman4": [(0.76, 0.74, 0.70), (0.80, 0.40, 0.10), ""], "woman4_b": [(0.24, 0.42, 0.20), (0.80, 0.76, 0.62), ""],
    "woman5": [(0.07, 0.08, 0.10), (0.75, 0.10, 0.08), ""], "woman5_b": [(0.62, 0.64, 0.66), (0.10, 0.30, 0.55), ""],
    "woman6": [(0.05, 0.05, 0.06), (0.70, 0.52, 0.14), ""], "woman6_b": [(0.80, 0.78, 0.74), (0.62, 0.30, 0.05), ""],
    "woman7": [(0.70, 0.50, 0.12), (0.05, 0.05, 0.06), ""], "woman7_b": [(0.46, 0.08, 0.30), (0.80, 0.70, 0.74), ""],
    "man3": [(0.16, 0.24, 0.40), (0.70, 0.66, 0.56), ""], "man3_b": [(0.30, 0.42, 0.10), (0.80, 0.70, 0.20), "kitenge"],
}
# The mini skirts; "" is the printed cloth.
MINIS = {"woman6": (0.50, 0.05, 0.08), "woman6_b": "", "woman7": (0.045, 0.045, 0.055), "woman7_b": (0.10, 0.15, 0.27)}
# On the pack's own pictures, in 512ths from the top left: the maker's sign on the shirt (x, y, x, y) and
# how far to the side plain cloth lies that covers it; the trousers, which keep their colour.
SUITS = {
    # A striped shirt without a sign: its stripes only change colour.
    "male_casualsuit03": [None, 0, (28, 0, 408, 304)],
    "male_casualsuit04": [(248, 48, 322, 124), -194, (0, 207, 405, 512)],
    "female_casualsuit01": [(360, 74, 452, 162), -262, (0, 214, 384, 512)],
    "female_sportsuit01": [(360, 74, 452, 162), -262, (0, 220, 384, 512)],
    # Here the box is the skirt, which takes the pattern or the trim.
    "female_elegantsuit01": [None, 0, (0, 85, 405, 283)],
    "female_casualsuit02": [(360, 74, 452, 162), -262, (0, 207, 378, 512)],
}


def read_obj(path):
    points, uvs, faces, corners = [], [], [], []
    with open(path) as handle:
        for line in handle:
            part = line.split()
            if not part:
                continue
            if part[0] == "v":
                points.append([float(x) for x in part[1:4]])
            elif part[0] == "vt":
                uvs.append([float(x) for x in part[1:3]])
            elif part[0] == "f":
                pairs = [p.split("/") for p in part[1:]]
                faces.append([int(p[0]) - 1 for p in pairs])
                corners.append([int(p[1]) - 1 for p in pairs])
    return np.array(points), np.array(uvs), faces, corners


def read_mhclo(path):
    """What an asset is tied to on the base mesh: (indices, shares, offsets, scales, hidden vertices)."""
    ties, shares, offsets, scales, hidden = [], [], [], {}, []
    state = ""
    with open(path, encoding="utf-8", errors="replace") as handle:
        for line in handle:
            part = line.split()
            if not part or part[0].startswith("#"):
                continue
            if part[0] in ("x_scale", "y_scale", "z_scale"):
                scales[part[0][0]] = (int(part[1]), int(part[2]), float(part[3]))
            elif part[0] == "verts":
                state = "verts"
            elif part[0] == "delete_verts":
                state = "delete"
            elif state == "delete" and part[0][0].isdigit():
                i = 0
                while i < len(part):
                    if i + 2 < len(part) and part[i + 1] == "-":
                        hidden += range(int(part[i]), int(part[i + 2]) + 1)
                        i += 3
                    else:
                        hidden.append(int(part[i]))
                        i += 1
            elif state == "verts" and part[0].lstrip("-").isdigit():
                if len(part) == 1:
                    ties.append([int(part[0])] * 3)
                    shares.append([1.0, 0.0, 0.0])
                    offsets.append([0.0, 0.0, 0.0])
                else:
                    ties.append([int(x) for x in part[:3]])
                    shares.append([float(x) for x in part[3:6]])
                    offsets.append([float(x) for x in part[6:9]] if len(part) >= 9 else [0.0, 0.0, 0.0])
    return np.array(ties), np.array(shares), np.array(offsets), scales, hidden


def fit(verts, clo):
    """Where an asset's vertices lie on this body; verts in Blender axes before the turn."""
    ties, shares, offsets, scales, _ = clo
    size = np.ones(3)
    for axis, blender in (("x", 0), ("y", 2), ("z", 1)):
        if axis in scales:
            a, b, whole = scales[axis]
            size["xyz".index(axis)] = abs(verts[a, blender] - verts[b, blender]) / whole
    moved = offsets * size
    return (verts[ties] * shares[:, :, None]).sum(axis=1) + np.stack([moved[:, 0], -moved[:, 2], moved[:, 1]], axis=1)


def picture(source, name, size, colour=True, solid=False):
    image = bpy.data.images.load(source)
    if max(image.size) > size:
        share = size / max(image.size)
        image.scale(int(image.size[0] * share), int(image.size[1] * share))
    alpha = not solid and colour and image.channels == 4 and np.array(image.pixels[:], np.float32)[3::4].min() < 0.9
    scene = bpy.context.scene
    scene.view_settings.view_transform = "Standard"
    settings = scene.render.image_settings
    settings.file_format = "PNG" if alpha else "JPEG"
    settings.color_mode = "RGBA" if alpha else "RGB"
    settings.quality = 90
    path = os.path.join(OUT, name + (".png" if alpha else ".jpg"))
    if not colour:
        image.colorspace_settings.name = "Non-Color"
        scene.view_settings.view_transform = "Raw"
    image.save_render(path, scene=scene)
    bpy.data.images.remove(image)
    print("  picture", os.path.basename(path), os.path.getsize(path) // 1000, "kB")


def printed(x, y, ground, petals):
    """Rings of petals in rows, every other row shifted, with dots between. x, y in 512ths."""
    base = np.ones(x.shape + (3,), np.float32) * ground
    cell = 34.0
    row = np.floor(y / cell)
    px = (x + (row % 2) * cell / 2) % cell - cell / 2
    py = y % cell - cell / 2
    r, a = np.hypot(px, py), np.arctan2(py, px)
    base[r < 11.5 + 3.2 * np.cos(8 * a)] = petals
    base[r < 7.5] = np.array([0.88, 0.84, 0.72])
    base[r < 4.0] = np.array([0.55, 0.09, 0.07])
    base[np.hypot(np.abs(px) - cell / 2, py) < 2.4] = np.array([0.88, 0.84, 0.72])
    return base


def paint_eyes(source, name, size):
    """Brown as brown eyes are, and whites that are not lit from within."""
    image = bpy.data.images.load(source)
    image.scale(size, size)
    rgb = np.array(image.pixels[:], np.float32).reshape(size, size, -1)[..., :3].copy()
    bpy.data.images.remove(image)
    iris = rgb[..., 0] > rgb[..., 2] * 1.7
    light = rgb.max(axis=2, keepdims=True)
    rgb[iris] = (light * np.array([0.62, 0.36, 0.20]))[iris]
    rgb[~iris] *= np.array([0.86, 0.82, 0.76])
    picture(save_pixels(rgb, name), name, size)


def darken(source, name, size):
    """Hair, black whatever colour the pack gave it, with its own cut-out."""
    image = bpy.data.images.load(source)
    image.scale(size, size)
    pixels = np.array(image.pixels[:], np.float32).reshape(-1, 4)
    light = pixels[:, :3] @ np.array([0.3, 0.5, 0.2])
    light *= 0.10 / max(np.median(light[pixels[:, 3] > 0.5]), 0.01)
    pixels[:, :3] = np.clip(light, 0.0, 0.35)[:, None] * np.array([1.0, 0.90, 0.82])
    image.pixels[:] = pixels.ravel()
    image.filepath_raw = os.path.join(ASSETS, "made_%s.png" % name)
    image.file_format = "PNG"
    image.save()
    bpy.data.images.remove(image)
    picture(os.path.join(ASSETS, "made_%s.png" % name), name, size)


def dye(source, suit, colours, name, size):
    """The pack's cloth in other colours, without its maker's sign and address."""
    image = bpy.data.images.load(source)
    image.scale(size, size)
    rgb = np.array(image.pixels[:], np.float32).reshape(size, size, -1)[::-1, :, :3].copy()
    bpy.data.images.remove(image)
    unit = size / 512.0
    sign, aside, trousers = SUITS[suit]
    rgb[int(490 * unit):, int(420 * unit):] = rgb[int(480 * unit), int(509 * unit)]
    if suit == "female_elegantsuit01":
        shirt, trim, pattern = [np.array(c) if not isinstance(c, str) else c for c in colours]
        y, x = np.mgrid[0:size, 0:size] / unit
        skirt = (x < trousers[2]) & (y >= trousers[1]) & (y < trousers[3])
        weave = (rgb @ np.array([0.3, 0.5, 0.2]))
        weave = np.clip(weave / np.median(weave[skirt]), 0.7, 1.3)[..., None]
        stripes = np.clip((rgb[..., :1] - 0.16) / 0.5, 0, 1)
        cloth = shirt * (1 - stripes) + trim * stripes
        rgb[~skirt] = cloth[~skirt]
        rgb[skirt] = ((printed(x, y, shirt * 0 + (0.62, 0.30, 0.05), np.array([0.08, 0.14, 0.34])) if pattern else np.ones_like(rgb) * (0.06, 0.07, 0.09)) * weave)[skirt]
        picture(save_pixels(rgb[::-1], name), name, size)
        return
    if sign is None:
        if name.split("_")[1] == "b":
            y, x = np.mgrid[0:size, 0:size] / unit
            worn = ~((x >= trousers[0]) & (x < trousers[2]) & (y < trousers[3]))
            rgb[worn] = rgb[worn][:, [2, 1, 0]] * np.array([0.9, 1.1, 1.0])
        picture(save_pixels(rgb[::-1], name), name, size)
        return
    x0, y0, x1, y1 = sign
    box = [int(v * unit) for v in (x0, y0, x1, y1)]
    shift = int(aside * unit)
    rgb[box[1]:box[3], box[0]:box[2]] = rgb[box[1]:box[3], box[0] + shift:box[2] + shift]
    y, x = np.mgrid[0:size, 0:size] / unit
    worn = ~((x >= trousers[0]) & (x < trousers[2]) & (y >= trousers[1]))
    light = rgb @ np.array([0.3, 0.5, 0.2])
    orange = worn & (rgb[..., 0] > rgb[..., 2] * 1.5)
    blue = worn & (rgb[..., 2] > rgb[..., 0] * 1.35)
    cloth = blue & (light > np.median(light[blue]) * 0.72)
    collar = blue & ~cloth
    shirt, trim, pattern = [np.array(c) if not isinstance(c, str) else c for c in colours]
    base = printed(x, y, shirt, trim) if pattern else np.ones((size, size, 3), np.float32) * shirt
    shade = light / np.median(light[cloth])
    for where, colour, level in ((cloth, base, shade), (collar, trim[None, None] * np.ones_like(base), light / max(np.median(light[collar]), 0.01)),
                                 (orange, trim[None, None] * np.ones_like(base), light / max(np.median(light[orange]), 0.01))):
        rgb[where] = (colour * np.clip(level, 0.4, 1.5)[..., None])[where]
    picture(save_pixels(rgb[::-1], name), name, size)


def crease(source, suit, name, size, seed):
    """The pack's folds in the trousers, with folds and the weave of cotton added to the shirt."""
    def load(path, to):
        image = bpy.data.images.load(path)
        image.colorspace_settings.name = "Non-Color"
        image.scale(to, to)
        values = np.array(image.pixels[:], np.float32).reshape(to, to, -1)[::-1, :, :3] * 2 - 1
        bpy.data.images.remove(image)
        return values
    given = load(source, size)
    if suit == "female_elegantsuit01":
        picture(save_pixels(given[::-1] * 0.5 + 0.5, name), name, size, False)
        return
    y, x = np.mgrid[0:size, 0:size] / (size / 512.0)
    rng = np.random.default_rng(seed)
    height = np.zeros((size, size))
    for _ in range(26):  # soft folds, mostly slanting down
        cx, cy, a = rng.uniform(0, 512), rng.uniform(0, 512), rng.normal(0.9, 0.5) * rng.choice([-1, 1])
        along, over = (x - cx) * np.cos(a) + (y - cy) * np.sin(a), -(x - cx) * np.sin(a) + (y - cy) * np.cos(a)
        over = over + 6 * np.sin(along / 23 + cx)
        height += rng.uniform(1.0, 2.4) * np.exp(-(along / rng.uniform(40, 85)) ** 2 - (over / rng.uniform(4, 8)) ** 2)
    dy, dx = np.gradient(height, 512.0 / size)
    weave = load(os.path.join(ASSETS, "cotton_jersey_nor_gl_1k.jpg"), size // 8)
    weave = np.tile(weave, (8, 8, 1))
    trousers = SUITS[suit][2]
    shirt = ~((x >= trousers[0]) & (x < trousers[2]) & (y >= trousers[1]) & (y < trousers[3]))
    made = np.stack([-dx * 1.1 + weave[..., 0] * 0.55, dy * 1.1 + weave[..., 1] * 0.55, np.ones_like(dx)], axis=2)
    made /= np.linalg.norm(made, axis=2, keepdims=True)
    given[shirt] = made[shirt]
    picture(save_pixels(given[::-1] * 0.5 + 0.5, name), name, size, False)


MADE = []


def save_pixels(rgb, name):
    size = rgb.shape[0]
    image = bpy.data.images.new(name, size, size)
    image.pixels.foreach_set(np.concatenate([np.clip(rgb, 0, 1), np.ones((size, size, 1))], axis=2).astype(np.float32).ravel())
    path = os.path.join(ASSETS, "made_%s_%d.png" % (name, os.getpid()))
    image.filepath_raw, image.file_format = path, "PNG"
    image.save()
    bpy.data.images.remove(image)
    MADE.append(path)
    return path


def paint_jacket(size=1024):
    """Orange nylon in stitched pads, two belts with buckles, a zip and bright tape. Front left, back right."""
    v, u = np.mgrid[0:size, 0:size] / (size - 1.0)
    front = u < 0.5
    x = np.where(front, u * 4 - 1, u * 4 - 3)  # -1 to 1 across the chest or the back
    rng = np.random.default_rng(4)
    colour = np.zeros((size, size, 3)) + np.array([0.80, 0.15, 0.012])
    weave = 0.96 + 0.04 * np.sin(u * size * 1.6) * np.sin(v * size * 1.6)
    height = np.zeros((size, size))
    seams = [np.abs(v - s) for s in (0.30, 0.55, 0.80)] + [np.abs(np.abs(x) - 0.36) * 0.35 + 9 * ~front]
    for seam in seams:
        height -= np.exp(-(seam / 0.012) ** 2)
        colour *= (1 - 0.35 * np.exp(-(seam / 0.006) ** 2))[..., None]
    height += 0.25 * np.sin(x * 9 + 3 * np.sin(v * 14)) * np.exp(-((np.min(seams, axis=0)) / 0.05) ** 2)
    zip_ = front & (np.abs(x) < 0.028)
    colour[zip_] = np.array([0.05, 0.05, 0.055]) * (1 + 1.5 * (np.sin(v[zip_] * size * 0.9) > 0))[:, None]
    for low in (0.20, 0.47):
        belt = np.abs(v - low) < 0.022
        colour[belt] = np.array([0.03, 0.03, 0.035])
        height[belt] += 0.7
        buckle = front & (np.abs(v - low) < 0.034) & (np.abs(x) < 0.12)
        colour[buckle] = np.array([0.012, 0.012, 0.014])
        height[buckle] += 1.4
    tape = (np.abs(v - 0.90) < 0.028) & (np.abs(np.abs(x) - 0.42) < 0.2)
    colour[tape] = np.array([0.72, 0.74, 0.74])
    colour *= weave[..., None]
    grime = np.zeros((size, size))
    for step in (8, 16, 32, 64):
        coarse = rng.random((step + 1, step + 1))
        at_v, at_u = v * step * 0.999, u * step * 0.999
        i, j = at_v.astype(int), at_u.astype(int)
        fv, fu = at_v - i, at_u - j
        grime += (coarse[i, j] * (1 - fv) * (1 - fu) + coarse[i + 1, j] * fv * (1 - fu) + coarse[i, j + 1] * (1 - fv) * fu + coarse[i + 1, j + 1] * fv * fu) / 4
    colour *= (0.72 + 0.5 * grime)[..., None]
    dy, dx = np.gradient(height)
    normal = np.stack([-dx * 6, -dy * 6, np.ones_like(height)], axis=2)
    normal /= np.linalg.norm(normal, axis=2, keepdims=True)
    picture(save_pixels(colour ** (1 / 2.2), "jacket"), "jacket", 1024)
    picture(save_pixels(normal * 0.5 + 0.5, "jacket_normal"), "jacket_normal", 1024, False)


def jacket(points, faces, weights, tall):
    """A life jacket padded out from the chest: (vertices, faces, corner uvs, weights)."""
    low, high = 0.60 * tall, 0.822 * tall
    middle = np.array([points[f].mean(axis=0) for f in faces])
    front_dip = 0.822 - 0.050 * np.exp(-(middle[:, 0] / (0.05 * tall)) ** 2)
    chosen = [f for f, m, dip in zip(faces, middle, front_dip) if low < m[2] < (dip * tall if m[1] > 0 else high) and abs(m[0]) < 0.100 * tall]
    used = np.unique(np.concatenate(chosen))
    remap = {int(i): k for k, i in enumerate(used)}
    faces = [[remap[int(i)] for i in f] for f in chosen]
    base = points[used]
    normals = np.zeros_like(base)
    for f in faces:
        n = np.cross(base[f[1]] - base[f[0]], base[f[2]] - base[f[0]])
        normals[f] += n
    normals /= np.maximum(np.linalg.norm(normals, axis=1), 1e-9)[:, None]
    if (normals[:, 1] * base[:, 1]).sum() < 0:
        normals = -normals
        faces = [f[::-1] for f in faces]
    edges = {}
    for f in faces:
        for a, b in zip(f, f[1:] + f[:1]):
            edges[(a, b)] = True
    rim = [(a, b) for a, b in edges if (b, a) not in edges]
    links = [[] for _ in base]
    for a, b in rim:
        links[a].append(b)
        links[b].append(a)
    edge = np.array([bool(k) for k in links])
    for _ in range(12):  # an even hem
        base = np.array([base[i] * 0.5 + base[links[i]].mean(axis=0) * 0.5 if links[i] else base[i] for i in range(len(base))])
    for _ in range(3):
        blurred = normals.copy()
        for f in faces:
            blurred[f] += normals[f].mean(axis=0)
        normals = blurred / np.linalg.norm(blurred, axis=1)[:, None]
    count = len(base)
    # A flat pad: thinner where the chest stands out, and straight across and down from there.
    front = np.clip(normals[:, 1] * 2.0, 0, 1)
    ahead = base[:, 1][normals[:, 1] > 0.3]
    usual, peak = np.median(ahead), ahead.max()
    out = np.clip((base[:, 1] - usual) / max(peak - usual, 0.03), 0, 1)
    outer = base + normals * (np.where(edge, 0.033, 0.042) * (1 - 0.62 * out * front))[:, None]
    ridge = base[base[:, 1].argmax(), 2]
    # How far the pad hangs in front at each height: all of it at the ridge, less above, a little less below.
    fall = np.where(base[:, 2] < ridge, 1 - 0.28 * np.clip((ridge - base[:, 2]) / 0.16, 0, 1), 1 - np.clip((base[:, 2] - ridge) / 0.15, 0, 1) ** 1.3)
    across = np.sqrt(np.clip(1 - (base[:, 0] / (0.105 * tall)) ** 2, 0, 1)) ** 0.6
    sheet = usual + (peak + 0.012 - usual) * fall * across
    outer[:, 1] = np.where(front > 0.2, np.maximum(outer[:, 1], sheet * front + outer[:, 1] * (1 - front)), outer[:, 1])
    inner = base + normals * 0.006
    quads = [[a + count, b + count, b, a][::-1] for a, b in rim]
    verts = np.concatenate([outer, inner])
    def uv(i, back):
        p = verts[i]
        return ((0.75 if back else 0.25) + np.clip(p[0] / (0.125 * tall), -0.98, 0.98) * 0.25, np.clip((p[2] - low) / (high - low), 0, 1))
    out_faces = faces + quads
    corners = [[uv(i, verts[f][:, 1].mean() < 0) for i in f] for f in out_faces]
    return verts, out_faces, corners, np.concatenate([weights[used]] * 2)


def add_mesh(name, verts, faces, corner_uvs, weights, order, armature, moves=None):
    used = np.unique(np.concatenate([np.array(f) for f in faces]))
    remap = -np.ones(len(verts), int)
    remap[used] = np.arange(len(used))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([tuple(v) for v in verts[used]], [], [[int(remap[i]) for i in f] for f in faces])
    layer = mesh.uv_layers.new(name="UVMap")
    layer.data.foreach_set("uv", np.concatenate([np.array(c, float) for c in corner_uvs]).ravel())
    mesh.shade_smooth()
    mesh.materials.append(bpy.data.materials.get(name) or bpy.data.materials.new(name))
    ob = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(ob)
    if moves and any(np.abs(by[used]).max() > 1e-5 for by in moves.values()):
        ob.shape_key_add(name="Basis")
        for move, by in moves.items():
            key = ob.shape_key_add(name=move)
            key.data.foreach_set("co", (verts[used] + by[used]).astype(np.float32).ravel())
            key.value = 0.0
    kept = weights[used].copy()
    # Four bones at most for each point.
    low = np.sort(kept, axis=1)[:, -4][:, None]
    kept[kept < low] = 0.0
    kept /= kept.sum(axis=1, keepdims=True)
    for b, bone in enumerate(order):
        group = ob.vertex_groups.new(name=bone)
        for i in np.nonzero(kept[:, b] > 0.004)[0]:
            group.add([int(i)], float(kept[i, b]), "REPLACE")
    ob.modifiers.new("skin", "ARMATURE").object = armature
    ob.parent = armature
    print("  %-8s %d vertices, %d faces" % (name, len(used), len(faces)))
    return ob


def main_parts(faces, keep):
    """Of the faces `keep` those that hang together in large pieces."""
    root = {}

    def top(i):
        while root.setdefault(i, i) != i:
            root[i] = root[root[i]]
            i = root[i]
        return i
    for k in keep:
        for i in faces[k][1:]:
            root[top(i)] = top(faces[k][0])
    piece = np.array([top(faces[k][0]) for k in keep])
    names, counts = np.unique(piece, return_counts=True)
    large = names[counts > counts.max() * 0.15]
    return [k for k, p in zip(keep, piece) if p in large]


def cut(what, box, body, points, faces, corners, covers):
    """Of a suit the top alone, or its skirt cut short, with the skin that still lies under it."""
    middle = np.array([np.asarray(c)[:, :2].mean(axis=0) for c in corners]) * 512
    below = (middle[:, 0] < box[2]) & (512 - middle[:, 1] >= box[1]) & (512 - middle[:, 1] < box[3])
    keep = main_parts(faces, np.nonzero(below if what == "Skirt" else ~below)[0])
    used = np.unique(np.concatenate([faces[k] for k in keep]))
    low, high = points[used, 2].min(), points[used, 2].max()
    if what == "Skirt":
        low = high - (high - low) * 0.66
        keep = [k for k in keep if (points[faces[k], 2] > low + 1e-5).any()]
        points[used, 2] = np.maximum(points[used, 2], low)
    level = body[covers, 2]
    wide = np.abs(points[used, 0]).max()
    covers = covers[(level > low + 0.03) & ((what != "Skirt") | ((level < high - 0.03) & (np.abs(body[covers, 0]) < wide)))]
    return [faces[k] for k in keep], [corners[k] for k in keep], covers


def paint_mini(source, colour, name, size):
    image = bpy.data.images.load(source)
    image.scale(size, size)
    rgb = np.array(image.pixels[:], np.float32).reshape(size, size, -1)[::-1, :, :3].copy()
    bpy.data.images.remove(image)
    y, x = np.mgrid[0:size, 0:size] / (size / 512.0)
    weave = rgb @ np.array([0.3, 0.5, 0.2])
    weave = np.clip(weave / np.median(weave[size // 4:size // 2, :size // 2]), 0.7, 1.3)[..., None]
    cloth = printed(x, y, np.array([0.62, 0.30, 0.05]), np.array([0.08, 0.14, 0.34])) if colour == "" else np.ones_like(rgb) * colour
    picture(save_pixels((cloth * weave)[::-1], name), name, size)


def asset_name(path):
    return os.path.basename(path)


def fresh(name):
    """Pictures that several people share are made once; delete them to make them anew."""
    return not any(os.path.exists(os.path.join(OUT, name + end)) for end in (".jpg", ".png"))


def build(name):
    build_, height, skin, suit, sharp, shoes = PEOPLE[name]
    party = suit == PARTY
    wear = [["Clothes", "clothes", TRACKSUIT if party else suit, sharp]] + ([["Skirt", "clothes", SKIRT, 512]] if party else []) + [["Shoes", "clothes", shoes, 1024]]
    print("PERSON", name)
    # The rider's own body maker, without its last line, which would write the rider's body.
    maker = {"__file__": RIDER, "__name__": "maker"}
    with open(RIDER) as handle:
        exec(compile(handle.read().rsplit("main()", 1)[0], RIDER, "exec"), maker)
    maker["BUILD"].clear()
    maker["BUILD"].update(build_)
    other_body, other_rig, other = maker["generate"](maker["FACE_MIX"])
    face = np.array([v.co[:] for v in other.vertices])
    face_head = np.array(other_rig.data.bones["head"].head_local[:])
    body, rig, me = maker["generate"](maker["BODY_MIX"])
    verts = np.array([(body.matrix_world @ v.co)[:] for v in me.vertices])
    faces = [list(p.vertices) for p in me.polygons]
    loop_uv = np.array([d.uv[:] for d in me.uv_layers[0].data])
    face_uvs = [loop_uv[list(p.loop_indices)] for p in me.polygons]
    groups = [g.name for g in body.vertex_groups]
    names = maker["NAMES"]
    head = np.array(rig.data.bones["head"].head_local[:])
    neck = np.array(rig.data.bones["neck_01"].head_local[:])
    t = np.clip((verts[:, 2] - (neck[2] + 0.035)) / 0.06, 0.0, 1.0)
    fade = (t * t * (3 - 2 * t))[:, None]
    verts = verts + ((face - face_head) - (verts - head)) * fade
    verts = verts + maker["target_delta"]({**SHAPES.get(name, {}), **FACES.get(name, {}), **SMILE}, len(verts), "")
    calm = {k: v for k, v in maker["SCULPT"].items() if "opened-up" not in k and (name.startswith("man") or not k.startswith("chin/"))}
    verts = verts + maker["target_delta"](calm, len(verts), "") * fade

    bones = {}
    for bone in rig.data.bones:
        if bone.name in names:
            parent = bone.parent
            while parent is not None and parent.name not in names:
                parent = parent.parent
            bones[names[bone.name]] = [np.array((rig.matrix_world @ bone.head_local)[:]), np.array((rig.matrix_world @ bone.tail_local)[:]),
                                       names[parent.name] if parent else ""]
    order = []

    def visit(bone):
        order.append(bone)
        for child in names.values():
            if bones[child][2] == bone:
                visit(child)
    visit("Hips")
    index = {n: i for i, n in enumerate(order)}
    weights = np.zeros((len(verts), len(order)))
    in_body = np.zeros(len(verts), bool)
    tights = np.zeros(len(verts), bool)
    for i, v in enumerate(me.vertices):
        for g in v.groups:
            group = groups[g.group]
            if group in names:
                weights[i, index[names[group]]] = g.weight
            elif group == "body" and g.weight > 0.5:
                in_body[i] = True
            elif group == "helper-tights" and g.weight > 0.5:
                tights[i] = True

    # What is worn, on the body as MakeHuman stands it.
    pieces = []
    hidden = np.zeros(len(verts), bool)
    hair = [["Hair", "hair", HAIR[name], 1024]] if name in HAIR else []
    for what, folder, asset, size in FACE + hair + wear:
        if what == "Brows":
            asset = "eyebrow010" if name.startswith("woman") else asset
        path = os.path.join(ASSETS, folder, asset)
        if not os.path.isdir(path):
            print("  missing", folder, asset)
            continue
        clo_file = [f for f in os.listdir(path) if f.endswith(".mhclo")][0]
        clo = read_mhclo(os.path.join(path, clo_file))
        points, uvs, asset_faces, asset_corners = read_obj(os.path.join(path, [f for f in os.listdir(path) if f.endswith(".obj")][0]))
        assert len(points) == len(clo[0]), (asset, len(points), len(clo[0]))
        worn, corners = fit(verts, clo), [uvs[c] for c in asset_corners]
        covers = np.array(clo[4], int)
        if party and what in ("Clothes", "Skirt"):
            asset_faces, corners, covers = cut(what, SUITS[asset][2], verts, worn, asset_faces, corners, covers)
        if what == "Shoes" and name.startswith("woman") and suit != SHORTS:
            # No socks: they show through narrow trousers, and nobody wears them with a skirt.
            rim = worn[:, 2].min() + 0.105
            low_faces = [k for k, f in enumerate(asset_faces) if worn[f, 2].min() < rim]
            asset_faces, corners = [asset_faces[k] for k in low_faces], [corners[k] for k in low_faces]
            if suit in (PARTY, SKIRT):
                covers = covers[verts[covers, 2] < rim - 0.015]
        pieces.append([what, worn, asset_faces, corners, clo[0], np.abs(clo[1]), path, size])
        hidden[covers] = True

    moved = {move: maker["target_delta"](units, len(verts), "") for move, units in MOVES.items()}

    # Helper points, on which much of the clothing hangs, take the weights of the nearest skin.
    from mathutils.kdtree import KDTree
    skin_points = np.nonzero(in_body & (weights.sum(axis=1) > 1e-6))[0]
    tree = KDTree(len(skin_points))
    for i in skin_points:
        tree.insert(verts[i], int(i))
    tree.balance()
    for i in np.nonzero(weights.sum(axis=1) < 1e-6)[0]:
        near = tree.find_n(verts[i], 4)
        weights[i] = sum(weights[j] / (d + 1e-4) for _p, j, d in near)
    weights /= weights.sum(axis=1, keepdims=True)
    stacked = [verts]
    stacked_weights = [weights]
    for piece in pieces:
        stacked.append(piece[1])
        w = (weights[piece[4]] * piece[5][:, :, None]).sum(axis=1)
        if piece[0] in ("Eyes", "Brows", "Lashes", "Teeth", "Hair"):
            w[:] = 0.0
            w[:, index["Head"]] = 1.0
        stacked_weights.append(w / w.sum(axis=1, keepdims=True))
    everything = np.concatenate(stacked)
    all_weights = np.concatenate(stacked_weights)
    turn = np.array([-1.0, -1.0, 1.0])
    everything *= turn
    for b in bones.values():
        b[0] *= turn
        b[1] *= turn
    everything, bones = maker["straighten"](everything, all_weights, bones, order, index)
    skin_only = np.nonzero(in_body)[0]
    ground = everything[skin_only, 2].min()
    scale = height / (everything[skin_only, 2].max() - ground)
    centre = np.array([0.0, bones["Hips"][0][1], ground])
    lift = np.array([0.0, 0.0, 0.0])
    everything = (everything - centre) * scale
    moved = {move: by * turn * scale for move, by in moved.items()}
    # The shoes stand on the ground.
    lift[2] = -everything[:, 2].min() if not len(pieces) else 0.0
    start = len(verts)
    for piece in pieces:
        end = start + len(piece[1])
        if piece[0] == "Shoes":
            lift[2] = -everything[start:end, 2].min()
        piece.append((start, end))
        start = end
    everything += lift
    for b in bones.values():
        b[0] = (b[0] - centre) * scale + lift
        b[1] = (b[1] - centre) * scale + lift

    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob)
    data = bpy.data.armatures.new("Armature")
    armature = bpy.data.objects.new("Armature", data)
    bpy.context.collection.objects.link(armature)
    bpy.context.view_layer.objects.active = armature
    bpy.ops.object.mode_set(mode="EDIT")
    for bone in order:
        edit = data.edit_bones.new(bone)
        edit.head, edit.tail = bones[bone][0], bones[bone][1]
        if bones[bone][2]:
            edit.parent = data.edit_bones[bones[bone][2]]
    bpy.ops.object.mode_set(mode="OBJECT")

    chosen = [k for k, f in enumerate(faces) if in_body[f].all() and not hidden[f].all()]
    add_mesh("Skin", everything[:len(verts)], [faces[k] for k in chosen], [face_uvs[k] for k in chosen], weights, order, armature, moved)
    for what, _p, asset_faces, corners, hangs, shares, path, size, (start, end) in pieces:
        with_face = None
        if what in ("Brows", "Lashes", "Teeth"):
            with_face = {move: (by[hangs] * shares[:, :, None]).sum(axis=1) for move, by in moved.items()}
        add_mesh(what, everything[start:end], asset_faces, corners, all_weights[start:end], order, armature, with_face)
        if what == "Eyes":
            if fresh("eyes"):
                paint_eyes(os.path.join(ASSETS, "eyes", "materials", "brown_eye.png"), "eyes", size)
            continue
        shots = [f for f in sorted(os.listdir(path)) if f.lower().endswith((".png", ".jpg", ".jpeg"))]
        for f in shots:
            kind = "_normal" if "normal" in f.lower() else ("" if "diffuse" in f.lower() or len(shots) == 1 else None)
            if what == "Skirt":
                if kind == "":
                    for style in (name, name + "_b"):
                        paint_mini(os.path.join(path, f), MINIS[style], style + "_skirt", size)
                continue
            if what == "Clothes" and kind == "":
                for style in (name, name + "_b"):
                    dye(os.path.join(path, f), os.path.basename(path), DYES[style], style + "_clothes", size if style == name else 1024)
            elif not fresh((asset_name(path)) + kind if kind is not None else ""):
                continue
            elif what == "Hair" and kind == "":
                darken(os.path.join(path, f), asset_name(path), size)
            elif what == "Clothes" and kind == "_normal":
                crease(os.path.join(path, f), asset_name(path), asset_name(path) + kind, 1024, len(asset_name(path)))
            elif kind is not None:
                picture(os.path.join(path, f), asset_name(path) + kind, size if not kind else min(size, 1024), kind == "")
    crown = everything[skin_only, 2].max()
    # It hangs from the trunk and does not lift with the arms.
    trunk = weights.copy()
    for bone, i in index.items():
        if any(part in bone for part in ("Arm", "Hand")):
            trunk[:, i] = 0.0
        elif "Shoulder" in bone:
            trunk[:, i] *= 0.3
    trunk[:, index["UpperChest"]] += 1e-3
    trunk /= trunk.sum(axis=1, keepdims=True)
    add_mesh("Jacket", *jacket(everything[:len(verts)], [f for f in faces if tights[f].all()], trunk, crown), order, armature)
    paint_jacket()
    folder = os.path.join(ASSETS, "skins", skin)
    if fresh(skin):
        picture(os.path.join(folder, [f for f in os.listdir(folder) if f.endswith(".png")][0]), skin, 2048)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), export_format="GLB", use_selection=True, export_yup=True,
                              export_skins=True, export_animations=False, export_materials="PLACEHOLDER", export_tangents=True, export_def_bones=False,
                              export_morph=True, export_morph_normal=False, export_morph_tangent=False)
    print("  saved", os.path.getsize(os.path.join(OUT, name + ".glb")) // 1000, "kB")


for one in ARGS[1:] or PEOPLE:
    build(one)
for one in set(MADE):
    os.remove(one)
