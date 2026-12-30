"""Makes the everyday people: assets/people/<name>.glb and their pictures.

    blender --background --python assets/people/source/build_people.py -- <assets> [name ...]

<assets> is the unpacked "MakeHuman system assets" (CC0, makehumancommunity.org). Requires the MPFB
add-on, as assets/rider/make_human.py does, whose body, face and bones are used here: everybody has
the rider's bones, stands in a T-pose with the soles on the ground and faces -z in the game.
With BODIES=<folder> only the whole bodies are written there, for tailor.py.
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
FACE = [["Eyes", "eyes", "low-poly", 1024], ["Brows", "eyebrows", "eyebrow001", 512], ["Lashes", "eyelashes", "eyelashes01", 512],
        ["Teeth", "teeth", "teeth_base", 512]]
# Cropped hair is in the picture of the skin.
HAIR = {"woman": "ponytail01", "woman2": "braid01", "woman3": "long01", "woman5": "ponytail01", "woman6": "long01", "woman7": "bob02"}
# PARTY is the short top of the tracksuit over the skirt, cut to a mini.
PARTY = "party"
JEANS, SHORTS, SKIRT, TRACKSUIT = "female_casualsuit01", "female_casualsuit02", "female_elegantsuit01", "female_sportsuit01"
PEOPLE = {
    "man": [MAN, 1.75, "mixed_male", "male_casualsuit04", 2048, "shoes04"],
    "man2": [dict(MAN, age=0.62, weight=0.60, muscle=0.5), 1.71, "brown_male", "male_casualsuit03", 1024, "shoes04"],
    "man3": [dict(MAN, age=0.72, weight=0.86, muscle=0.45, proportions=0.45), 1.70, "fair_male", "male_casualsuit04", 1024, "shoes03"],
    # Men mixed from the three above, see mixing.py: tall and dark, an elder, a slim young one, a broad bald one.
    "man4": [dict(MAN, age=0.52, muscle=0.66, weight=0.46), 1.81, "", "male_casualsuit04", 1024, "shoes04"],
    "man5": [dict(MAN, age=0.80, weight=0.62, muscle=0.42), 1.69, "", "male_casualsuit03", 1024, "shoes03"],
    "man6": [dict(MAN, age=0.52, weight=0.40, muscle=0.46), 1.73, "", "male_casualsuit04", 1024, "shoes04"],
    "man7": [dict(MAN, age=0.62, weight=0.78, muscle=0.66), 1.79, "", "male_casualsuit03", 1024, "shoes03"],
    # Grown women of all shapes: middling, full all over, curved, slender, athletic.
    "woman": [WOMAN, 1.65, "tan_female", JEANS, 2048, "shoes01"],
    "woman2": [dict(WOMAN, age=0.64, weight=0.84, muscle=0.45, cupsize=0.72, firmness=0.4), 1.62, "middleage_african_female", SKIRT, 1024, "shoes03"],
    "woman3": [dict(WOMAN, age=0.54, weight=0.60, cupsize=0.80, firmness=0.6), 1.66, "olive_female", JEANS, 1024, "shoes03"],
    "woman4": [dict(WOMAN, weight=0.30, muscle=0.45, cupsize=0.18, firmness=0.7), 1.75, "young_african_female", SHORTS, 1024, "shoes01"],
    "woman5": [dict(WOMAN, age=0.53, weight=0.48, muscle=0.80, cupsize=0.38, firmness=0.75), 1.70, "fair_female", TRACKSUIT, 1024, "shoes04"],
    "woman6": [dict(WOMAN, age=0.53, weight=0.64, cupsize=0.68, firmness=0.6), 1.67, "asian_female", PARTY, 1024, "shoes03"],
    "woman7": [dict(WOMAN, age=0.52, weight=0.42, cupsize=0.45, firmness=0.7), 1.70, "tan_female", PARTY, 1024, "shoes03"],
}
# Skins that are mixed out of two of the pack's: the first, the second, how much of the second. The
# cropped hair is always the first one's.
SKINS = {
    "mixed_male": ("young_african_male", "young_caucasian_male", 0.38),  # under the designed face
    "brown_male": ("middleage_african_male", "middleage_asian_male", 0.40),
    "fair_male": ("old_african_male", "old_caucasian_male", 0.85), "tan_female": ("young_african_female", "young_caucasian_female", 0.40),
    "olive_female": ("young_african_female", "young_caucasian_female2", 0.60), "fair_female": ("young_african_female", "young_caucasian_female2", 0.88),
    "asian_female": ("young_african_female", "young_asian_female", 0.75),
}
# Whose features a face has.
ORIGINS = {
    "man": {"african": 0.45, "caucasian": 0.50, "asian": 0.05}, "man2": {"african": 0.15, "caucasian": 0.45, "asian": 0.40},
    "man3": {"african": 0.0, "caucasian": 1.0, "asian": 0.0}, "woman": {"african": 0.40, "caucasian": 0.50, "asian": 0.10},
    "woman3": {"african": 0.15, "caucasian": 0.70, "asian": 0.15}, "woman5": {"african": 0.0, "caucasian": 1.0, "asian": 0.0},
    "woman6": {"african": 0.0, "caucasian": 0.25, "asian": 0.75}, "woman7": {"african": 0.55, "caucasian": 0.35, "asian": 0.10},
}
# Further shaping: targets of MakeHuman and how much of each.
# Of a man who works out, by how much: a broad back and chest, round shoulders, strong arms, a firm waist,
# and hips and legs that carry it: much of it only above the belt made them stand on a narrow base.
def built(much, waist=0.3, chest=1.0):
    shapes = {"torso/torso-vshape-incr": 0.40 * much, "torso/torso-muscle-pectoral-incr": 0.8 * much * chest, "torso/torso-muscle-dorsi-incr": 0.7 * much,
              "torso/measure-shoulder-dist-incr": 0.25 * much, "torso/measure-waist-circ-decr": 0.45 * waist, "hip/hip-scale-horiz-incr": 0.22 + 0.20 * much, "neck/measure-neck-circ-incr": 0.35 * much,
              "stomach/stomach-tone-incr": 0.7 * much, "buttocks/buttocks-volume-incr": 0.45 * much, "legs/measure-thigh-circ-incr": 0.30 + 0.20 * much, "legs/measure-calf-circ-incr": 0.30 + 0.20 * much,
              "legs/measure-knee-circ-incr": 0.25}
    for side in "lr":
        shapes.update({"arms/%s-upperarm-muscle-incr" % side: 0.9 * much, "arms/%s-upperarm-shoulder-muscle-incr" % side: 0.8 * much,
                       "arms/%s-lowerarm-muscle-incr" % side: 0.6 * much, "legs/%s-upperleg-muscle-incr" % side: 0.9 * much, "legs/%s-lowerleg-muscle-incr" % side: 0.8 * much})
    return shapes


# Of a grown woman with a figure: a narrow waist over round hips, firm legs, an upright back.
def curved(much, waist=0.5, thighs=0.3):
    return {"hip/hip-scale-horiz-incr": 0.6 * much, "buttocks/buttocks-volume-incr": 0.8 * much, "torso/measure-waist-circ-decr": waist,
            "torso/measure-underbust-circ-decr": 0.2 * much, "stomach/stomach-tone-incr": 0.5, "legs/measure-thigh-circ-incr": thighs, "legs/measure-calf-circ-incr": 0.2 * thighs}


SHAPES = {
    "man": built(0.75), "man2": built(0.55, 0.35), "man3": built(0.7, 0.55), "man4": built(1.0), "man5": built(0.3, 0.3), "man6": built(0.7, 0.1), "man7": built(1.0, 0.5),
    "woman": curved(0.75),
    "woman2": curved(0.8, 0.6, 0.15), "woman3": curved(1.0, 0.6, 0.4), "woman4": curved(0.45, 0.25, 0.25), "woman6": curved(0.9, 0.55), "woman7": curved(0.8, 0.45, 0.35),
    "woman5": dict(curved(0.65, 0.35, 0.35), **{"torso/torso-vshape-incr": 0.25}),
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
    "Blink": {UNIT + "eye-left-closure": 1.1, UNIT + "eye-right-closure": 1.1},
    "Smile": {UNIT + "mouth-corner-puller": 0.75, UNIT + "eye-left-slit": 0.25, UNIT + "eye-right-slit": 0.25},
    "Kiss": {UNIT + "mouth-pursing": 0.30, UNIT + "mouth-protusion": 0.32, UNIT + "mouth-open": -0.16},
    "Warm": {UNIT + "eyebrows-left-inner-up": 0.45, UNIT + "eyebrows-right-inner-up": 0.45},
}
# Colour of the short hairs where long hair begins, as Person.TINTS makes the rest.
HAIRLINES = {"woman": (0.16, 0.13, 0.115), "woman3": (0.13, 0.115, 0.10), "woman5": (0.27, 0.125, 0.075), "woman6": (0.22, 0.155, 0.12)}
# Cropped hair that stands off the scalp: its length in m.
CROPPED = {"man": 0.0085, "man2": 0.0035, "man3": 0.0030, "man4": 0.0060, "man5": 0.0030, "man6": 0.0050, "woman4": 0.0065}
SHELLS = 10
# Shirt, trim, and a printed pattern or none.
DYES = {
    "man": [(0.17, 0.30, 0.36), (0.14, 0.26, 0.31), ""], "man_b": [(0.06, 0.07, 0.08), (0.45, 0.46, 0.48), ""],
    "man2": [(0.46, 0.52, 0.42), (0.46, 0.52, 0.42), ""], "man2_b": [(0.60, 0.40, 0.10), (0.80, 0.80, 0.78), ""],
    "man3": [(0.07, 0.08, 0.17), (0.05, 0.06, 0.13), ""], "man3_b": [(0.36, 0.38, 0.36), (0.10, 0.10, 0.11), ""],
    "man4": [(0.66, 0.64, 0.60), (0.60, 0.58, 0.54), ""], "man4_b": [(0.50, 0.13, 0.09), (0.10, 0.10, 0.11), ""],
    "man5": [(0.42, 0.50, 0.60), (0.42, 0.50, 0.60), ""], "man5_b": [(0.52, 0.42, 0.30), (0.52, 0.42, 0.30), ""],
    "man6": [(0.72, 0.52, 0.12), (0.12, 0.12, 0.13), ""], "man6_b": [(0.12, 0.30, 0.20), (0.70, 0.70, 0.66), ""],
    "man7": [(0.13, 0.13, 0.15), (0.13, 0.13, 0.15), ""], "man7_b": [(0.36, 0.11, 0.12), (0.36, 0.11, 0.12), ""],
    "woman": [(0.62, 0.28, 0.22), (0.54, 0.23, 0.18), ""], "woman_b": [(0.80, 0.78, 0.75), (0.08, 0.09, 0.12), ""],
    "woman2": [(0.78, 0.54, 0.08), (0.72, 0.49, 0.06), ""], "woman2_b": [(0.10, 0.22, 0.34), (0.60, 0.62, 0.66), ""],
    "woman3": [(0.08, 0.18, 0.25), (0.07, 0.16, 0.22), ""], "woman3_b": [(0.42, 0.05, 0.08), (0.36, 0.04, 0.07), ""],
    "woman4": [(0.76, 0.74, 0.70), (0.80, 0.40, 0.10), ""], "woman4_b": [(0.62, 0.52, 0.70), (0.80, 0.78, 0.76), ""],
    "woman5": [(0.17, 0.20, 0.12), (0.13, 0.16, 0.09), ""], "woman5_b": [(0.62, 0.64, 0.66), (0.10, 0.30, 0.55), ""],
    "woman6": [(0.52, 0.18, 0.10), (0.45, 0.15, 0.08), ""], "woman6_b": [(0.80, 0.78, 0.74), (0.20, 0.20, 0.22), ""],
    "woman7": [(0.70, 0.50, 0.12), (0.05, 0.05, 0.06), ""], "woman7_b": [(0.46, 0.08, 0.30), (0.80, 0.70, 0.74), ""],
}
# Trousers and skirts in the colours of the designs; those not named keep the cloth of the pack.
TROUSERS = {"man2_b": (0.15, 0.21, 0.32), "man5_b": (0.10, 0.11, 0.13), "man7_b": (0.15, 0.21, 0.32), "man5": (0.24, 0.22, 0.20), "man6": (0.12, 0.12, 0.13), "man7": (0.36, 0.31, 0.24), "man2": (0.50, 0.42, 0.31), "man3": (0.25, 0.26, 0.17), "woman2": (0.16, 0.25, 0.38), "woman3": (0.08, 0.18, 0.25), "woman5": (0.13, 0.14, 0.13)}
# The mini skirts; "" is the printed cloth.
MINIS = {"woman6": (0.52, 0.18, 0.10), "woman6_b": (0.10, 0.15, 0.27), "woman7": (0.045, 0.045, 0.055), "woman7_b": (0.30, 0.30, 0.32)}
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

# Corners of the shirt that lie in the box of the trousers, and the label on the waistband, which gets
# plain leather.
SLEEVES = {"female_casualsuit01": 368, "female_sportsuit01": 368, "female_casualsuit02": 373}
LABELS = {"male_casualsuit04": (259, 215, 295, 235), "female_casualsuit01": (246, 227, 285, 249)}

sys.path.insert(0, HERE)
import likeness  # noqa: E402  the heads made after designs
import mixing  # noqa: E402  the heads made after designs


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
    y, x = np.mgrid[0:size, 0:size]
    # One iris at the top right, one at the bottom left (the picture's rows run upwards).
    away = np.full((size, size), 9.0)
    for part in (y > x, y <= x) if (iris & (y > x)).sum() > iris.sum() * 0.3 else (x > size / 2, x <= size / 2):
        mine = iris & part
        away = np.minimum(away, np.hypot(y - np.median(y[mine]), x - np.median(x[mine])) / np.sqrt(mine.sum() / np.pi))
    light = rgb.max(axis=2, keepdims=True)
    rgb[iris] = (light * np.array([0.95, 0.56, 0.31]))[iris]
    rgb[~iris] *= np.array([0.80, 0.75, 0.69])
    # A dark ring round the iris that runs out softly, and whites that darken towards the lids.
    rgb *= (1 - 0.45 * np.exp(-((away - 1.0) / 0.10) ** 2))[..., None]
    rgb *= (1 - 0.30 * np.clip((away - 1.3) / 1.2, 0, 1))[..., None]
    picture(save_pixels(rgb, name), name, size)


def hang(worn, w, index):
    """A narrow skirt is one tube: at each height all of it goes along with the legs as much, and the middle with
    both alike, so that the hem stays a line when the legs part."""
    left, right = index["LeftUpperLeg"], index["RightUpperLeg"]
    x, z = worn[:, 0] - np.median(worn[:, 0]), worn[:, 2]
    legs = w[:, left] + w[:, right]
    leans = np.sign((x * (w[:, right] - w[:, left])).sum())
    wide = np.abs(x).max()
    levels = np.linspace(z.min(), z.max(), 16)
    step = levels[1] - levels[0]
    share = []
    for level in levels:
        at = (np.abs(z - level) < step) & (np.abs(x) > wide * 0.25)
        share.append(np.percentile(legs[at], 92) if at.any() else np.nan)
    share = np.array(share)
    good = ~np.isnan(share)
    share = np.interp(z, levels[good], share[good])
    side = likeness.smoothstep(x * leans, -wide * 0.26, wide * 0.26)
    new = w.copy()
    rest = np.delete(np.arange(w.shape[1]), [left, right])
    others = w[:, rest].sum(axis=1)
    new[:, index["Hips"]] += np.where(others < 1e-3, 1e-3, 0)
    others = new[:, rest].sum(axis=1)
    new[:, rest] *= ((1 - share) / others)[:, None]
    new[:, right] = share * side
    new[:, left] = share * (1 - side)
    # The waistband stays with the hips.
    top = likeness.smoothstep(z, z.min() + 0.35 * np.ptp(z), z.min() + 0.70 * np.ptp(z))[:, None]
    return w * top + new * (1 - top)


def flat_sole(p, faces):
    """Trainers stand on all of their sole, without the heel of a leather shoe."""
    down = np.zeros(len(p))
    for f in faces:
        n = np.cross(p[f[1]] - p[f[0]], p[f[-1]] - p[f[0]])
        down[f] += n[2] / max(np.linalg.norm(n), 1e-12)
    low = p[:, 2].min()
    tall = np.ptp(p[:, 2])
    under = (p[:, 2] < low + 0.030) & (down < -0.8)
    ahead = p[:, 1].max() - p[:, 1]
    p = p.copy()
    # The toes stay a little off the ground.
    p[under, 2] = low + 0.010 * likeness.smoothstep(0.045 - ahead[under], 0.0, 0.045)
    print("  sole", int(under.sum()), "of", len(p), "tall %.3f" % tall)
    return p


def hairline(rgb, points, faces, corners, hair, colour, eyes):
    """Short hairs on the skin where the hair begins, each as long as it likes, so that it does not end like a cap.
    hair: points on it that are not cut out. eyes: their height; lower down hair only hangs over the skin."""
    from mathutils.kdtree import KDTree
    tree = KDTree(len(hair))
    for i, p in enumerate(hair):
        tree.insert(p, i)
    tree.balance()
    size = rgb.shape[0]
    where, _look, known = likeness.spread(points, faces, corners, size)
    low, high = hair.min(axis=0), hair.max(axis=0)
    near = known & (where[..., 2] > eyes - 0.012) & (where > low - 0.03).all(axis=2) & (where < high + 0.03).all(axis=2)
    away = np.full((size, size), 1.0)
    half = near.reshape(size // 2, 2, size // 2, 2).any(axis=(1, 3))
    middle = where.reshape(size // 2, 2, size // 2, 2, 3).sum(axis=(1, 3)) / np.maximum(known.reshape(size // 2, 2, size // 2, 2).sum(axis=(1, 3)), 1)[..., None]
    coarse = np.full(half.shape, 1.0)
    coarse[half] = [tree.find(p)[2] for p in middle[half]]
    away = blurred(np.repeat(np.repeat(coarse, 2, axis=0), 2, axis=1).clip(0, 0.05), 1)
    p = where[near]
    far = away[near]
    # Round the face, from ear to ear over the forehead.
    turn = np.arctan2(p[:, 0], p[:, 2] - eyes + 0.01)
    rng = np.random.default_rng(len(hair))
    cover = np.zeros(len(p))
    for layer in range(5):
        count = 900 + 130 * layer
        at = (turn + 0.10 * (layer - 2) * far / 0.02 + 0.02 * np.sin(far * 400 + layer)) / (2 * np.pi) * count + layer * 0.37
        cell = np.floor(at).astype(int) % count
        long = 0.0035 + 0.0125 * rng.random(count) ** 1.8
        thick = 0.25 + 0.55 * rng.random(count)
        across = np.abs(at % 1.0 - 0.5) * 2
        left = np.clip(1 - far / long[cell], 0, 1)
        cover = np.maximum(cover, thick[cell] * np.clip(left * 2.2, 0, 1) * np.clip((0.35 + 0.65 * left - across) / 0.35, 0, 1))
    # The scalp under the hair is in its shade.
    cover = np.maximum(cover, 0.75 * np.clip(1 - far / 0.0045, 0, 1)) * likeness.smoothstep(p[:, 2], eyes - 0.012, eyes + 0.012)
    rgb = rgb.copy()
    rgb[near] = rgb[near] * (1 - cover[:, None]) + np.array(colour) * cover[:, None]
    return rgb


def on_hair(points, faces, corners, source):
    """Points all over the hair where its picture is not cut out."""
    image = bpy.data.images.load(source)
    wide, high = image.size
    alpha = np.array(image.pixels[:], np.float32).reshape(high, wide, 4)[..., 3]
    bpy.data.images.remove(image)
    shares = np.array([(a, b, 8 - a - b) for a in range(9) for b in range(9 - a)], float) / 8
    found = []
    for f, uv in zip(faces, corners):
        uv = np.asarray(uv)[:, :2]
        for k in range(1, len(f) - 1):
            at = shares @ uv[[0, k, k + 1]]
            solid = alpha[np.clip(at[:, 1] % 1.0 * high, 0, high - 1).astype(int), np.clip(at[:, 0] % 1.0 * wide, 0, wide - 1).astype(int)] > 0.4
            found.append((shares @ points[[f[0], f[k], f[k + 1]]])[solid])
    return np.concatenate(found)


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
        rgb[skirt] = ((printed(x, y, shirt * 0 + (0.62, 0.30, 0.05), np.array([0.08, 0.14, 0.34])) if pattern else np.ones_like(rgb) * TROUSERS.get(name[:-8], (0.06, 0.07, 0.09))) * weave)[skirt]
        picture(save_pixels(rgb[::-1], name), name, size)
        return
    def one_colour(where, colour, folds):
        """One colour; what was printed or washed on it stays only as faint shade."""
        grey = rgb @ np.array([0.3, 0.5, 0.2])
        level = 1 + (np.clip(grey / max(np.median(grey[where]), 0.01), 0.3, 1.8) - 1) * folds
        rgb[where] = (np.array(colour) * level[..., None])[where]
    legs = TROUSERS.get(name[:-8])
    if sign is None and legs:
        y, x = np.mgrid[0:size, 0:size] / unit
        below = (x >= trousers[0]) & (x < trousers[2]) & (y < trousers[3])
        one_colour(below, legs, 0.35)
        one_colour(~below, colours[0], 0.08)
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
    if suit in SLEEVES:
        worn |= (x > SLEEVES[suit]) & (y > 310) | (x < 50) & (y < 218) | (x > 270) & (x < 310) & (y < 210)
    if suit in LABELS:
        x0, y0, x1, y1 = LABELS[suit]
        near = (x > x0) & (x < x1) & (y > y0) & (y < y1)
        leather = near & (rgb[..., 0] > rgb[..., 2] * 1.05)
        plain = np.median(rgb[leather], axis=0)
        # The letters are darker than the leather and lie inside its box.
        rows, columns = np.nonzero(leather)
        inside = near & (np.mgrid[0:size, 0:size][0] > np.percentile(rows, 4)) & (np.mgrid[0:size, 0:size][0] < np.percentile(rows, 96)) \
            & (np.mgrid[0:size, 0:size][1] > np.percentile(columns, 4)) & (np.mgrid[0:size, 0:size][1] < np.percentile(columns, 96))
        grain = np.random.default_rng(5).normal(1.0, 0.03, (size, size, 1))
        rgb[leather | inside] = (plain * grain)[leather | inside]
    light = rgb @ np.array([0.3, 0.5, 0.2])
    orange = worn & (rgb[..., 0] > rgb[..., 2] * 1.5)
    blue = worn & (rgb[..., 2] > rgb[..., 0] * 1.35)
    cloth = blue & (light > np.median(light[blue]) * 0.72)
    collar = blue & ~cloth
    shirt, trim, pattern = [np.array(c) if not isinstance(c, str) else c for c in colours]
    # Seams reach a little past the cut of the cloth: there is shirt there too, not the picture's ground.
    ground = rgb[int(3 * unit), int(3 * unit)].copy()
    bare = worn & (np.abs(rgb - ground).max(axis=2) < 0.03)
    rgb[bare] = shirt
    base = printed(x, y, shirt, trim) if pattern else np.ones((size, size, 3), np.float32) * shirt
    shade = light / np.median(light[cloth])
    for where, colour, level in ((cloth, base, shade), (collar, trim[None, None] * np.ones_like(base), light / max(np.median(light[collar]), 0.01)),
                                 (orange, trim[None, None] * np.ones_like(base), light / max(np.median(light[orange]), 0.01))):
        rgb[where] = (colour * np.clip(level, 0.4, 1.5)[..., None])[where]
    if legs:
        one_colour(~worn, legs, 0.35)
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


def smooth(verts, faces, corners, weights, moves, chosen=None):
    """One step of Catmull and Clark's subdivision of the chosen faces; the others only take in the new
    points on their edges, so that nothing gapes."""
    moves = moves or {}
    values = np.concatenate([verts] + [moves[m] for m in moves] + [weights], axis=1)
    chosen = np.ones(len(faces), bool) if chosen is None else chosen
    edges, rest = {}, set()
    for k, f in enumerate(faces):
        for a, b in zip(f, f[1:] + f[:1]):
            key = (min(a, b), max(a, b))
            if chosen[k]:
                edges.setdefault(key, []).append(k)
            else:
                rest.add(key)
    middles = {k: values[faces[k]].mean(axis=0) for k in np.nonzero(chosen)[0]}
    made = list(values)
    at_edge, at_face = {}, {}
    ends, rims, fixed, around = {}, {}, set(), {}
    for (a, b), sides in edges.items():
        half = (values[a] + values[b]) / 2
        inside = len(sides) == 2 and (a, b) not in rest
        at_edge[(a, b)] = len(made)
        made.append((half * 2 + middles[sides[0]] + middles[sides[1]]) / 4 if inside else half)
        for one, other in ((a, b), (b, a)):
            ends.setdefault(one, []).append(half)
            if (a, b) in rest or len(sides) > 2:
                fixed.add(one)
            elif not inside:
                rims.setdefault(one, []).append(other)
    for k in middles:
        at_face[k] = len(made)
        made.append(middles[k])
        for i in faces[k]:
            around.setdefault(i, []).append(middles[k])
    for i, halves in ends.items():
        if i in fixed:
            continue
        if i in rims:
            if len(rims[i]) == 2:
                made[i] = values[i] * 0.75 + (values[rims[i][0]] + values[rims[i][1]]) * 0.125
            continue
        n = len(halves)
        made[i] = (np.mean(around[i], axis=0) + 2 * np.mean(halves, axis=0) + (n - 3) * values[i]) / n
    new_faces, new_corners, came = [], [], []
    for k, f in enumerate(faces):
        uv = np.asarray(corners[k], float)
        n = len(f)
        cuts = [at_edge.get((min(f[i], f[(i + 1) % n]), max(f[i], f[(i + 1) % n]))) for i in range(n)]
        if chosen[k]:
            for i in range(n):
                new_faces.append([f[i], cuts[i], at_face[k], cuts[i - 1]])
                new_corners.append(np.array([uv[i], (uv[i] + uv[(i + 1) % n]) / 2, uv.mean(axis=0), (uv[i] + uv[i - 1]) / 2]))
                came.append(k)
            continue
        ring, ring_uv = [], []
        for i in range(n):
            ring.append(f[i])
            ring_uv.append(uv[i])
            if cuts[i] is not None:
                ring.append(cuts[i])
                ring_uv.append((uv[i] + uv[(i + 1) % n]) / 2)
        new_faces.append(ring)
        new_corners.append(np.array(ring_uv))
        came.append(k)
    made = np.array(made)
    out_moves = {m: made[:, 3 + 3 * i:6 + 3 * i] for i, m in enumerate(moves)}
    return made[:, :3], new_faces, new_corners, made[:, 3 + 3 * len(moves):], out_moves


def cells(count, size, seed):
    """Distances to the nearest and the second nearest of scattered points, in cells, on a tile that repeats,
    and a random number for the nearest."""
    rng = np.random.default_rng(seed)
    spots, lot = rng.random((count, count, 2)), rng.random((count, count))
    y, x = np.mgrid[0:size, 0:size] / size * count
    cy, cx = np.floor(y).astype(int), np.floor(x).astype(int)
    first, second, whose = np.full((size, size), 9.0), np.full((size, size), 9.0), np.zeros((size, size))
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            iy, ix = (cy + dy) % count, (cx + dx) % count
            d = np.hypot(cy + dy + spots[iy, ix, 0] - y, cx + dx + spots[iy, ix, 1] - x)
            nearer = d < first
            second = np.where(nearer, first, np.minimum(second, d))
            whose = np.where(nearer, lot[iy, ix], whose)
            first = np.where(nearer, d, first)
    return first, second, whose


def bumps(height, strength):
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * 0.5
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * 0.5
    normal = np.stack([-dx * strength, -dy * strength, np.ones_like(height)], axis=2)
    return normal / np.linalg.norm(normal, axis=2, keepdims=True) * 0.5 + 0.5


def blurred(values, reach):
    for axis in (0, 1):
        for _ in range(3):
            total = np.cumsum(np.concatenate([np.repeat(np.take(values, [0], axis), reach + 1, axis), values, np.repeat(np.take(values, [-1], axis), reach, axis)], axis), axis)
            n = values.shape[axis]
            values = (np.take(total, np.arange(2 * reach + 1, n + 2 * reach + 1), axis) - np.take(total, np.arange(0, n), axis)) / (2 * reach + 1)
    return values


def paint_pores():
    """A tile of skin seen close: small plates with creases between them and a pore here and there."""
    a, b, lot = cells(38, 512, 1)
    c, d, _ = cells(17, 512, 2)
    height = np.clip((b - a) / 0.35, 0, 1) * 0.6 + np.clip((d - c) / 0.22, 0, 1) * 0.5 - (lot > 0.6) * np.exp(-(a / 0.22) ** 2) * 1.1
    picture(save_pixels(bumps(height, 2.2), "pores_normal"), "pores_normal", 512, False)


def paint_curls():
    """A tile of curls seen from above, out of a design: how high each stands is its alpha."""
    size = 1024
    image = bpy.data.images.load(os.path.join(ASSETS, "designs", "P01", "hair.png"))
    image.scale(size, size)
    rgb = np.array(image.pixels[:], np.float32).reshape(size, size, -1)[..., :3]
    bpy.data.images.remove(image)
    light = rgb @ np.array([0.3, 0.5, 0.2], np.float32)
    mound = blurred(light, 7)
    high = mound / np.std(mound) + 0.45 * (light - blurred(light, 3)) / np.std(light)
    order = np.empty(size * size)
    order[np.argsort(high.ravel())] = np.linspace(0, 1, size * size)
    high = order.reshape(size, size) ** 0.6
    image = bpy.data.images.new("curls", size, size, alpha=True)
    image.pixels.foreach_set(np.concatenate([rgb, (0.5 + 0.5 * high)[..., None]], axis=2).astype(np.float32).ravel())
    image.filepath_raw, image.file_format = os.path.join(OUT, "curls.png"), "PNG"
    image.save()
    bpy.data.images.remove(image)


def paint_sneakers(source, name, colour, folder, points, faces, corners):
    """The shoe with the trainers of the design on it; stitches and laces also catch the light."""
    size = 1024
    image = bpy.data.images.load(source)
    image.scale(size, size)
    rgb = np.array(image.pixels[:], np.float32).reshape(size, size, -1)[..., :3].copy()
    bpy.data.images.remove(image)
    light = rgb @ np.array([0.3, 0.5, 0.2], np.float32)
    upper = light[int(0.05 * size):int(0.65 * size), int(0.05 * size):int(0.5 * size)]
    level = np.clip(light / np.median(upper[upper > 0.05]), 0.0, 1.6)
    shade = 0.80 + 0.16 * np.clip(level, 0.2, 1.25)
    y, x = np.mgrid[0:size, 0:size] / float(size)
    y = 1 - y
    # The opening stays dark inside.
    hole = np.clip(1.25 - np.hypot((x - 0.645) / 0.115, (y - 0.64) / 0.095), 0, 0.25) * 4
    shade = shade * (1 - hole * 0.55)
    socks = (x > 0.83) & (y < 0.27)
    out = np.where(socks[..., None], rgb, np.array(colour) * shade[..., None])
    out, height = likeness.paint_shoes(out, folder, points, faces, corners, colour)
    picture(save_pixels(out, name), name, size)
    slope = np.stack([-np.gradient(height, axis=1) * 5, -np.gradient(height, axis=0) * 5, np.ones_like(height)], axis=2)
    slope /= np.linalg.norm(slope, axis=2)[..., None]
    picture(save_pixels(slope * 0.5 + 0.5, name + "_normal"), name + "_normal", size, False)


def soft_weights(faces, weights, rounds):
    """Cloth at the shoulders passes from one bone to the next gradually, so that it does not fold sharply."""
    pairs = np.array([(a, b) for f in faces for a, b in zip(f, list(f[1:]) + [f[0]])])
    pairs = np.concatenate([pairs, pairs[:, ::-1]])
    count = np.maximum(np.bincount(pairs[:, 0], minlength=len(weights)), 1)[:, None]
    for _ in range(rounds):
        near = np.zeros_like(weights)
        np.add.at(near, pairs[:, 0], weights[pairs[:, 1]])
        weights = weights * 0.5 + near / count * 0.5
    return weights / weights.sum(axis=1, keepdims=True)


def cropped_top(box, body, points, faces, corners, covers):
    """The shirt cut off above the waist, with the skin that then shows."""
    middle = np.array([np.asarray(c)[:, :2].mean(axis=0) for c in corners]) * 512
    trousers = (middle[:, 0] < box[2]) & (512 - middle[:, 1] >= box[1] + 7) & (512 - middle[:, 1] < box[3]) & ~((middle[:, 0] > 368) & (512 - middle[:, 1] > 292))
    lower = np.unique([i for k in np.nonzero(trousers)[0] for i in faces[k]])
    shirt = np.setdiff1d(np.unique([i for k in np.nonzero(~trousers)[0] for i in faces[k]]), lower)
    waist = points[lower, 2].max()
    hem = waist + 0.065
    keep = [k for k, f in enumerate(faces) if trousers[k] or (points[f, 2] > hem + 1e-5).any()]
    print("  waist %.3f hem %.3f shirt from %.3f" % (waist, hem, points[shirt, 2].min()))
    points[shirt, 2] = np.maximum(points[shirt, 2], hem)
    # Both edges stand a little off the skin, which would come through them otherwise.
    axis = points[lower, :2].mean(axis=0)
    for some, edge, off in ((shirt, hem, 0.011), (lower, waist, 0.007)):
        out = points[some, :2] - axis
        near = np.clip(1 - np.abs(points[some, 2] - edge) / 0.09, 0, 1)[:, None]
        points[some, :2] += out / np.maximum(np.linalg.norm(out, axis=1), 1e-6)[:, None] * off * near
    level = body[covers, 2]
    # Over round hips the edge dips in front, by up to 3 cm.
    covers = covers[(level < waist - 0.060) | (level > hem + 0.03)]
    return [faces[k] for k in keep], [corners[k] for k in keep], covers


# Places of the face on the picture of the skin, which all skins share: u, v from the top, half sizes.
LIPS, NOSE, BROW = (0.908, 0.512, 0.026, 0.045), (0.868, 0.512, 0.024, 0.026), (0.790, 0.512, 0.032, 0.085)


def paint_skin(source, name):
    """What the picture of the skin shows as fine shadow made into relief, and how each place shines."""
    size = 2048
    image = bpy.data.images.load(source)
    image.scale(size, size)
    rgb = np.array(image.pixels[:], np.float32).reshape(size, size, -1)[..., :3]
    bpy.data.images.remove(image)
    light = rgb @ np.array([0.3, 0.5, 0.2], np.float32)
    hair = np.clip((0.19 - blurred(light, 5)) / 0.08, 0, 1)
    fine = light - blurred(light, 6)
    picture(save_pixels(bumps(np.clip(fine, -0.05, 0.05) * (1 - hair), 26.0), name + "_normal"), name + "_normal", 1024, False)
    v, u = np.mgrid[0:size, 0:size] / (size - 1.0)
    v = 1 - v
    rough = np.full((size, size), 0.60)
    for (x, y, wide, tall), to in ((BROW, 0.50), (NOSE, 0.44), (LIPS, 0.38)):
        near = np.exp(-(((u - x) / wide) ** 2 + ((v - y) / tall) ** 2) ** 2)
        rough = rough * (1 - near) + to * near
    rough += np.clip(-fine * 2.5, -0.06, 0.12)
    rough = rough * (1 - hair) + 0.97 * hair
    picture(save_pixels(np.repeat(rough[..., None], 3, axis=2), name + "_rough"), name + "_rough", 1024, False)


def skin_file(skin):
    folder = os.path.join(ASSETS, "skins", skin)
    return os.path.join(folder, [f for f in os.listdir(folder) if f.endswith(".png")][0])


def mix_skin(name):
    first, second, share = SKINS[name]
    size = 2048
    both = []
    for skin in (first, second):
        image = bpy.data.images.load(skin_file(skin))
        image.scale(size, size)
        both.append(np.array(image.pixels[:], np.float32).reshape(size, size, -1)[..., :3])
        bpy.data.images.remove(image)
    light = both[0] @ np.array([0.3, 0.5, 0.2], np.float32)
    v, u = np.mgrid[0:size, 0:size] / (size - 1.0)
    t = 1 - v
    scalp = (u > 0.62) & (u < 0.90) & (t > 0.17) & (t < 0.86)
    face = np.clip((u - 0.77) / 0.02, 0, 1) * np.clip(1 - (np.abs(t - 0.51) - 0.10) / 0.05, 0, 1)
    hair = np.clip((0.21 - blurred(light, 3)) / 0.09, 0, 1) * scalp * (1 - face)
    keep = (share * (1 - hair))[..., None]
    return save_pixels(both[0] * (1 - keep) + both[1] * keep, name)


def swept(hair, skin, eyes):
    """A fringe that hung over one eye, combed to the side; and no ear through the hair."""
    out = hair.copy()
    middle, front = eyes.mean(axis=0), eyes[:, 1].max()
    low = 1 - likeness.smoothstep(out[:, 2], middle[2] + 0.030, middle[2] + 0.085)
    ahead = likeness.smoothstep(out[:, 1], front - 0.065, front - 0.035)
    much = low * ahead
    # Everything between the parting and the temple goes to the temple, the nearer ones further.
    temple = 0.066
    across = out[:, 0] > -0.035
    x = np.where(across, out[:, 0] + np.maximum(temple - out[:, 0], 0) * 0.88 * much, out[:, 0])
    # Round the head, not straight out in front of it.
    round_ = front - 0.070 + 0.092 * np.sqrt(np.clip(1 - (x / 0.088) ** 2, 0, 1))
    y = np.where(across & (much > 0), np.minimum(out[:, 1], out[:, 1] * (1 - much) + round_ * much), out[:, 1])
    out[:, 0], out[:, 1] = x, y
    ear = skin[(np.abs(skin[:, 2] - middle[2]) < 0.05) & (skin[:, 1] < front - 0.06) & (skin[:, 1] > front - 0.14)]
    for side in (-1, 1):
        edge = (ear[:, 0] * side).max() + 0.004
        here = (np.abs(out[:, 2] - middle[2] + 0.005) < 0.055) & (out[:, 1] < front - 0.05) & (out[:, 1] > front - 0.15) & (out[:, 0] * side > 0.055)
        out[here, 0] = side * np.maximum(out[here, 0] * side, edge)
    return out


def under_the_hem(points, faces, corners, suit):
    """Trousers or a skirt that came through the shirt over them go 5 mm under it."""
    from mathutils.bvhtree import BVHTree
    box = SUITS[suit][2]
    middle = np.array([np.asarray(c)[:, :2].mean(axis=0) for c in corners]) * 512
    down = 512 - middle[:, 1]
    below = (middle[:, 0] >= box[0]) & (middle[:, 0] < box[2]) & (down >= box[1]) & (down < box[3])
    shirt = [list(f) for f, b in zip(faces, below) if not b]
    tree = BVHTree.FromPolygons([tuple(p) for p in points], shirt)
    worn_above = {i for f in shirt for i in f}
    out, moved = points.copy(), 0
    axis = points[list(worn_above)].mean(axis=0)
    for i in sorted({i for f, b in zip(faces, below) if b for i in f} - worn_above):
        at, normal, _face, far = tree.find_nearest(tuple(points[i]))
        if at is None or far > 0.025:
            continue
        at, normal = np.array(at), np.array(normal)
        if normal[:2] @ (at - axis)[:2] < 0:
            normal = -normal
        off = points[i] - at
        high = normal @ off
        if high > -0.005 and np.linalg.norm(off - high * normal) < 0.003:
            out[i] = at - normal * 0.005
            moved += 1
    print("  under the hem", moved)
    return out


def hanging_together(faces):
    """The parts of a mesh, each a list of numbers of its faces."""
    root = {}

    def top(i):
        while root.setdefault(i, i) != i:
            root[i] = root[root[i]]
            i = root[i]
        return i
    for f in faces:
        for i in f[1:]:
            root[top(i)] = top(f[0])
    parts = {}
    for k, f in enumerate(faces):
        parts.setdefault(top(f[0]), []).append(k)
    return list(parts.values())


def under_the_waist(skin, weights, points, faces, held):
    """Trousers are coarser than the body in them, and the belly came through below their upper edge,
    where one does not see into them and the skin was drawn in only a little. There it goes at least
    6 mm inside the cloth and moves as the cloth does."""
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    from mathutils.geometry import barycentric_transform
    both = sorted(hanging_together(faces), key=len)[-2:]
    lower = [faces[k] for k in min(both, key=lambda part: max(points[faces[k], 2].max() for k in part))]
    triangles = [[f[0], f[k], f[k + 1]] for f in lower for k in range(1, len(f) - 1)]
    tree = BVHTree.FromPolygons([tuple(p) for p in points], triangles)
    used = np.unique(np.concatenate(lower))
    high = points[used, 2].max()
    middle = points[used][points[used, 2] > high - 0.08][:, 1].mean()
    out, moving, moved = skin.copy(), weights.copy(), 0
    for i in np.nonzero((skin[:, 2] > high - 0.09) & (skin[:, 2] < high))[0]:
        away = np.array([skin[i, 0], skin[i, 1] - middle])
        far = np.linalg.norm(away)
        if far < 1e-4:
            continue
        away /= far
        ray = Vector((away[0], away[1], 0.0))
        at, _normal, face, reach = tree.ray_cast(Vector((0.0, middle, skin[i, 2])), ray)
        # Only where the cloth reaches higher still; an arm hanging by the hip is far outside it.
        if at is None or tree.ray_cast(Vector((0.0, middle, skin[i, 2] + 0.002)), ray)[0] is None or not -0.006 < far - reach < 0.03:
            continue
        out[i, :2] = np.array([0.0, middle]) + away * (reach - 0.006)
        corners = [Vector(points[k]) for k in triangles[face]]
        shares = barycentric_transform(at, *corners, Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1)))
        shares = np.clip(np.array(shares), 0.0, 1.0)
        moving[i] = (shares / shares.sum()) @ held[triangles[face]]
        moved += 1
    print("  under the waist", moved)
    return out, moving


def close_slit(points, faces, weights):
    """The slit at the back of the long skirt showed a leg through a ragged opening: its two edges meet."""
    sides = {}
    for f in faces:
        for a, b in zip(f, list(f[1:]) + [f[0]]):
            key = (min(a, b), max(a, b))
            sides[key] = sides.get(key, 0) + 1
    edge = np.array(sorted({i for key, n in sides.items() if n == 1 for i in key}))
    # The back is towards -y; the slit ends 76 cm up.
    slit = edge[(np.abs(points[edge, 0]) < 0.013) & (points[edge, 1] < 0) & (points[edge, 2] < 0.76) & (points[edge, 2] > 0.3)]
    out, held = points.copy(), weights.copy()
    for i in slit:
        other = slit[np.linalg.norm(points[slit] - points[i] * (-1, 1, 1), axis=1).argmin()]
        out[i] = (0.0, (points[i, 1] + points[other, 1]) / 2, (points[i, 2] + points[other, 2]) / 2)
        held[i] = (weights[i] + weights[other]) / 2
    print("  slit", len(slit))
    return out, held


def tame_palms(source, faces, uvs, weights, order, size=2048):
    """Palms are lighter than arms, but on the dark skins they came out all but white: what is more than
    1.3 times as light as the forearm is drawn in towards twice as light at the most."""
    def of(*names):
        bones = [k for k, bone in enumerate(order) if any(n in bone for n in names)]
        chosen = weights[:, bones].sum(axis=1) > 0.5
        mask = np.zeros((size, size), bool)
        for f, uv in zip(faces, uvs):
            if not chosen[f].all():
                continue
            q = np.asarray(uv) * (size - 1)
            for k in range(1, len(q) - 1):
                a, b, c = q[0], q[k], q[k + 1]
                area = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
                if abs(area) < 1e-9:
                    continue
                lo = np.clip(np.floor(np.min((a, b, c), axis=0)).astype(int) - 2, 0, size - 1)
                hi = np.clip(np.ceil(np.max((a, b, c), axis=0)).astype(int) + 3, 0, size)
                y, x = np.mgrid[lo[1]:hi[1], lo[0]:hi[0]]
                inside = np.ones(x.shape, bool)
                for first, second in ((a, b), (b, c), (c, a)):
                    step = second - first
                    far = (step[0] * (y - first[1]) - step[1] * (x - first[0])) * np.sign(area) / max(np.hypot(*step), 1e-9)
                    inside &= far > -1.5  # a little past the edge, so that no light seam stays
                mask[y[inside], x[inside]] = True
        return mask
    image = bpy.data.images.load(source)
    image.scale(size, size)
    rgb = np.array(image.pixels[:], np.float32).reshape(size, size, -1)[..., :3]
    bpy.data.images.remove(image)
    linear = np.where(rgb <= 0.04045, rgb / 12.92, ((rgb + 0.055) / 1.055) ** 2.4)
    light = linear @ np.array([0.2126, 0.7152, 0.0722], np.float32)
    arm = np.median(light[of("ForeArm", "Forearm", "LowerArm")])
    if arm >= 0.19:
        return source
    hand = of("Hand", "Thumb", "Index", "Middle", "Ring", "Little", "Pinky")
    times = np.maximum(light / arm, 1e-4)
    most = np.where(times > 1.3, 1.3 + 0.7 * (1 - np.exp(-(times - 1.3) / 0.7)), times)
    linear[hand] *= (most / times)[hand][:, None]
    print("  palms: arm %.3f, lightest hand %.3f" % (arm, np.percentile(light[hand], 95)), "->",
          "%.3f" % np.percentile((light * most / times)[hand], 95))
    back = np.where(linear <= 0.0031308, linear * 12.92, 1.055 * np.maximum(linear, 0) ** (1 / 2.4) - 0.055)
    return save_pixels(back.astype(np.float32), "tamed")  # the rows as they were read


def under_the_shirt(points, faces, weights, corner_uvs):
    """A suit is a shirt over trousers or a skirt, two parts that do not hang together. Whatever of the
    lower one lies under the shirt, or within 2 cm below its hem, goes at least 7 mm inside it, and
    there it moves as the shirt over it does, so that it stays inside however the body is held."""
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    from mathutils.geometry import barycentric_transform
    root = {}

    def top(i):
        while root.setdefault(i, i) != i:
            root[i] = root[root[i]]
            i = root[i]
        return i
    for f in faces:
        for i in f[1:]:
            root[top(i)] = top(f[0])
    parts = {}
    for f in faces:
        parts.setdefault(top(f[0]), []).append(list(f))
    if len(parts) < 2:
        return points, weights
    # The two large parts, the shirt the one that reaches higher; a button is left where it is.
    both = sorted(parts.values(), key=len)[-2:]
    lower, shirt = sorted(both, key=lambda part: max(points[f, 2].max() for f in part))
    triangles = [[f[0], f[k], f[k + 1]] for f in shirt for k in range(1, len(f) - 1)]
    tree = BVHTree.FromPolygons([tuple(p) for p in points], triangles)
    used = np.unique(np.concatenate(shirt))
    hem = points[used, 2].min()
    middle = points[used][points[used, 2] < hem + 0.12][:, 1].mean()
    out, held, moved = points.copy(), weights.copy(), 0
    for i in np.unique(np.concatenate(lower)):
        p = points[i]
        if p[2] < hem - 0.04:
            continue
        away = np.array([p[0], p[1] - middle])
        far = np.linalg.norm(away)
        if far < 1e-4:
            continue
        away /= far
        # The shirt over this point, or just over it where the point hangs out below the hem.
        for level in (p[2], hem + 0.004, hem + 0.012, hem + 0.025, hem + 0.045):
            if level < p[2]:
                continue
            at, _normal, face, reach = tree.ray_cast(Vector((0.0, middle, level)), Vector((away[0], away[1], 0.0)))
            if at is not None:
                break
        if at is None:
            continue
        # From 4 cm below the hem upwards it comes to move as the shirt does.
        much = np.clip((p[2] - (hem - 0.04)) / 0.02, 0.0, 1.0)
        corners = [Vector(points[k]) for k in triangles[face]]
        shares = barycentric_transform(at, *corners, Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1)))
        shares = np.clip(np.array(shares), 0.0, 1.0)
        held[i] = weights[i] * (1 - much) + much * (shares / shares.sum()) @ weights[triangles[face]]
        near = 0.007 * np.clip((p[2] - (hem - 0.02)) / 0.01, 0.0, 1.0)
        # Below the hem the hips may well stand out further than the shirt: only what all but
        # touches it is taken in there.
        hangs_out = level > p[2] and far > reach + 0.006
        if p[2] > hem - 0.02 and far > reach - near and not hangs_out:
            out[i, :2] = np.array([0.0, middle]) + away * (reach - near)
            moved += 1
    # A button goes with the cloth it sits on, or the cloth comes through it, and it takes that
    # cloth's colour: the picture has a pink spot where it lies.
    on = np.unique(np.concatenate(lower))
    painted = {i: uv for f, uvs_of in zip(faces, corner_uvs) for i, uv in zip(f, uvs_of) if i in set(on)}
    for k, f in enumerate(faces):
        if top(f[0]) in (top(lower[0][0]), top(shirt[0][0])):
            continue
        nearest = [on[np.linalg.norm(points[on] - points[i], axis=1).argmin()] for i in f]
        for i, j in zip(f, nearest):
            held[i] = held[j]
        corner_uvs[k] = np.array([painted[j] for j in nearest])
    print("  under the shirt", moved)
    return out, held


def mixed_skin(how, base):
    def rows(path):
        image = bpy.data.images.load(path)
        image.scale(2048, 2048)
        rgb = np.array(image.pixels[:], np.float32).reshape(2048, 2048, -1)[::-1, :, :3].copy()
        bpy.data.images.remove(image)
        return rgb
    return save_pixels(mixing.mix(how, rows(os.path.join(OUT, base + ".jpg")), lambda name: rows(skin_file(name)))[::-1], how["skin"])


def paint_strands(name):
    """Relief of single strands out of the picture of the hair."""
    image = bpy.data.images.load(os.path.join(OUT, name + ".png"))
    size = image.size[0]
    pixels = np.array(image.pixels[:], np.float32).reshape(size, size, 4)
    bpy.data.images.remove(image)
    light = pixels[..., :3].mean(axis=2)
    fine = light - blurred(light, 4)
    fine /= max(np.std(fine[pixels[..., 3] > 0.5]), 1e-4)
    picture(save_pixels(bumps(np.clip(fine, -2.0, 2.0), 0.28), name + "_normal"), name + "_normal", size, False)


def crop(verts, faces, corners, weights, skin, long):
    """Short hair: layers over the scalp, each a little further out and with fewer hairs left in it."""
    image = bpy.data.images.load(os.path.join(OUT, skin + ".jpg"))
    size = 512
    image.scale(size, size)
    light = np.array(image.pixels[:], np.float32).reshape(size, size, -1)[..., :3] @ np.array([0.3, 0.5, 0.2])
    bpy.data.images.remove(image)
    light = blurred(light, 3)
    thick, count = np.zeros(len(verts)), np.zeros(len(verts))
    for f, uv in zip(faces, corners):
        for i, (u, v) in zip(f, uv):
            t = 1 - v
            hair = np.clip((0.27 - light[int(np.clip(v, 0, 1) * (size - 1)), int(np.clip(u, 0, 1) * (size - 1))]) / 0.10, 0, 1)
            if u < 0.62 or t < 0.17 or t > 0.86 or u > 0.90:
                hair = 0.0
            elif u < 0.735:
                hair = 1.0
            hair *= 1 - np.clip((u - 0.77) / 0.02, 0, 1) * np.clip(1 - (abs(t - 0.51) - 0.10) / 0.05, 0, 1)
            thick[i] += hair
            count[i] += 1
    thick /= np.maximum(count, 1)
    keep = [k for k, f in enumerate(faces) if (thick[f] > 0.02).all()]
    normals = np.zeros_like(verts)
    for f in faces:
        normals[f] += np.cross(verts[f[1]] - verts[f[0]], verts[f[-1]] - verts[f[0]])
    normals /= np.maximum(np.linalg.norm(normals, axis=1), 1e-12)[:, None]
    middle = verts[np.unique(np.concatenate([faces[k] for k in keep]))].mean(axis=0)
    if (normals * (verts - middle))[np.unique(np.concatenate([faces[k] for k in keep]))].sum() < 0:
        normals = -normals
    out, out_faces, out_corners, colours = [], [], [], []
    for shell in range(SHELLS):
        t = (shell + 0.5) / SHELLS
        out.append(verts + normals * (long * t * (0.35 + 0.65 * thick))[:, None])
        needs = 0.5 + 0.5 * np.clip(t + (1 - thick) * 0.9, 0, 1)
        shade = np.full(len(verts), 0.45 + 0.75 * t)
        colours.append(np.stack([shade, shade, shade, 0.5 / needs], axis=1))
        for k in keep:
            out_faces.append([i + shell * len(verts) for i in faces[k]])
            out_corners.append(corners[k])
    return np.concatenate(out), out_faces, out_corners, np.concatenate([weights] * SHELLS), np.concatenate(colours)


def add_mesh(name, verts, faces, corner_uvs, weights, order, armature, moves=None, colours=None):
    used = np.unique(np.concatenate([np.array(f) for f in faces]))
    remap = -np.ones(len(verts), int)
    remap[used] = np.arange(len(used))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([tuple(v) for v in verts[used]], [], [[int(remap[i]) for i in f] for f in faces])
    layer = mesh.uv_layers.new(name="UVMap")
    layer.data.foreach_set("uv", np.concatenate([np.array(c, float) for c in corner_uvs]).ravel())
    if name == "Skin":
        second = mesh.uv_layers.new(name="UVClose")
        second.data.foreach_set("uv", np.concatenate([np.array(c, float) for c in corner_uvs]).ravel())
    if colours is not None:
        paint = mesh.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
        paint.data.foreach_set("color", colours[used].astype(np.float32).ravel())
        mesh.color_attributes.active_color = paint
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
    """Pictures that several people share are made once; delete them, or name them in REPAINT with commas
    between, to make them anew."""
    if name in os.environ.get("REPAINT", "").split(","):
        return True
    return not any(os.path.exists(os.path.join(OUT, name + end)) for end in (".jpg", ".png"))


def tuck(skin, faces, cloths):
    """Skin that lies under cloth drawn in by up to 14 mm, so that it does not come through where a joint
    bends; nothing changes at the hems, where one sees in."""
    from mathutils.kdtree import KDTree
    normals = np.zeros_like(skin)
    for f in faces:
        normals[f] += np.cross(skin[f[1]] - skin[f[0]], skin[f[-1]] - skin[f[0]])
    normals /= np.maximum(np.linalg.norm(normals, axis=1), 1e-12)[:, None]
    middle = skin[np.unique(np.concatenate(faces))].mean(axis=0)
    if (normals * (skin - middle)).sum() < 0:
        normals = -normals
    deep = np.zeros(len(skin))
    for points, cloth in cloths:
        sides = {}
        for f in cloth:
            for a, b in zip(f, f[1:] + f[:1]):
                key = (min(a, b), max(a, b))
                sides[key] = sides.get(key, 0) + 1
        rim = sorted({i for key, n in sides.items() if n == 1 for i in key})
        near, hem = KDTree(len(points)), KDTree(len(rim))
        for i in {i for f in cloth for i in f}:
            near.insert(points[i], i)
        for i in rim:
            hem.insert(points[i], i)
        near.balance()
        hem.balance()
        for i in np.unique(np.concatenate(faces)):
            away = near.find(skin[i])[2]
            if away < 0.035:
                deep[i] = max(deep[i], np.clip((hem.find(skin[i])[2] - 0.015) / 0.05, 0, 1) if rim else 1.0)
    return skin - normals * (0.014 * deep)[:, None]


def gaze(eyes):
    """Both eyes turned about their own middles: 0.35 rad to their left, 0.25 rad up."""
    moves = {"LookLeft": np.zeros_like(eyes), "LookUp": np.zeros_like(eyes)}
    for side in (eyes[:, 0] < 0, eyes[:, 0] >= 0):
        middle = (eyes[side].min(axis=0) + eyes[side].max(axis=0)) / 2
        p = eyes[side] - middle
        a, b = 0.35, 0.25
        moves["LookLeft"][side] = np.stack([p[:, 0] * np.cos(a) - p[:, 1] * np.sin(a), p[:, 0] * np.sin(a) + p[:, 1] * np.cos(a), p[:, 2]], axis=1) - p
        moves["LookUp"][side] = np.stack([p[:, 0], p[:, 1] * np.cos(b) - p[:, 2] * np.sin(b), p[:, 1] * np.sin(b) + p[:, 2] * np.cos(b)], axis=1) - p
    return moves


def build(name):
    build_, height, skin, suit, sharp, shoes = PEOPLE[name]
    party = suit == PARTY
    mixed = mixing.MIXES.get(name)
    origin = mixed["base"] if mixed else name
    wear = [["Clothes", "clothes", TRACKSUIT if party else suit, sharp]] + ([["Skirt", "clothes", SKIRT, 512]] if party else []) + [["Shoes", "clothes", shoes, 1024]]
    print("PERSON", name)
    # The rider's own body maker, without its last line, which would write the rider's body.
    maker = {"__file__": RIDER, "__name__": "maker"}
    with open(RIDER) as handle:
        exec(compile(handle.read().rsplit("main()", 1)[0], RIDER, "exec"), maker)
    maker["BUILD"].clear()
    maker["BUILD"].update(build_)
    other_body, other_rig, other = maker["generate"](ORIGINS.get(origin, maker["FACE_MIX"]))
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
    verts = verts + maker["target_delta"]({**SHAPES.get(name, {}), **FACES.get(origin, {}), **SMILE}, len(verts), "")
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
    like = likeness.Likeness(origin) if origin in likeness.DESIGNS else None
    if mixed:
        like.d = {k: v for k, v in like.d.items() if k not in ("shoes", "tail", "waves")}
        like.d["skin"] = mixed["skin"]
    for what, folder, asset, size in FACE + hair + wear:
        if what == "Brows" and like:
            continue  # they are in the picture of the skin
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
        if name == "woman" and what == "Clothes":
            asset_faces, corners, covers = cropped_top(SUITS[asset][2], verts, worn, asset_faces, corners, covers)
        if what == "Shoes" and name.startswith("woman") and suit != SHORTS:
            # No socks: they show through narrow trousers, and nobody wears them with a skirt.
            rim = worn[:, 2].min() + 0.105
            low_faces = [k for k, f in enumerate(asset_faces) if worn[f, 2].min() < rim]
            asset_faces, corners = [asset_faces[k] for k in low_faces], [corners[k] for k in low_faces]
            if suit in (PARTY, SKIRT):
                covers = covers[verts[covers, 2] < rim - 0.015]
        if what == "Hair" and like and like.d.get("tail"):
            # Her rows of braids are on the scalp already; only what hangs from them is a shape of its own.
            crown = worn[:, 2].max()
            skull = verts[verts[:, 2] > crown - 0.12, 1].max()
            loose = [k for k, f in enumerate(asset_faces) if worn[f, 1].min() > skull - 0.012 or worn[f, 2].max() < crown - 0.24]
            # The braid grows from the head, where the hair that is left out held it before.
            gap = 0.026  # m, read from pictures: the head gets its new shape only later
            worn = worn.copy()
            worn[:, 1] -= gap * np.clip((worn[:, 2] - (crown - 0.42)) / 0.18, 0, 1)
            print("  tail", len(loose), "of", len(asset_faces), "gap %.3f" % gap)
            asset_faces, corners = [asset_faces[k] for k in loose], [corners[k] for k in loose]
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
        if piece[0] == "Clothes":
            w = soft_weights(piece[2], w, 5)
        if piece[0] == "Skirt":
            w = w / w.sum(axis=1, keepdims=True)
            used = np.unique([i for f in piece[2] for i in f])  # the rest is the suit it was cut from
            w[used] = hang(piece[1][used], w[used], index)
            print("  skirt", len(used), "of", len(w), "high %.2f" % np.ptp(piece[1][used, 2]))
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
    if like and "shoes" in like.d:
        for piece in pieces:
            if piece[0] == "Shoes":
                everything[piece[-1][0]:piece[-1][1]] = flat_sole(everything[piece[-1][0]:piece[-1][1]], piece[2])
    everything += lift
    for b in bones.values():
        b[0] = (b[0] - centre) * scale + lift
        b[1] = (b[1] - centre) * scale + lift

    if mixed:
        # Another body stands elsewhere: the views are found again by the eyes.
        start, end = [p for p in pieces if p[0] == "Eyes"][0][-1]
        eyes = everything[start:end]
        like.cy = eyes[:, 1].max() - (500 - 212) * likeness.PX
        like.cz = (eyes[:, 2].min() + eyes[:, 2].max()) / 2 - (500 - like.d["level"]) * likeness.PX
        print("  middle %.4f %.4f" % (like.cy, like.cz), "of the base", like.d["middle"])
    if like:
        everything[:len(verts)] = like.move(everything[:len(verts)], "Skin")
        for piece in pieces:
            if piece[0] in ("Eyes", "Lashes", "Teeth", "Hair"):
                start, end = piece[-1]
                everything[start:end] = like.move(everything[start:end], piece[0])
                if piece[0] == "Hair" and "waves" in like.d:
                    everything[start:end] = like.wave(everything[start:end])
    if HAIR.get(name) == "bob02":
        start, end = [p for p in pieces if p[0] == "Hair"][0][-1]
        eyes = [p for p in pieces if p[0] == "Eyes"][0][-1]
        everything[start:end] = swept(everything[start:end], everything[:len(verts)][in_body], everything[eyes[0]:eyes[1]])
    if mixed:
        after = maker["target_delta"](mixed["after"], len(verts), "") * turn * scale
        everything[:len(verts)] += after
        for piece in pieces:
            if piece[0] in ("Eyes", "Lashes", "Teeth"):
                by = (after[piece[4]] * piece[5][:, :, None]).sum(axis=1)
                start, end = piece[-1]
                if piece[0] == "Eyes":
                    for one in (everything[start:end, 0] < 0, everything[start:end, 0] >= 0):
                        by[one] = by[one].mean(axis=0)  # they stay round
                everything[start:end] += by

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

    if os.environ.get("BODIES"):
        whole = [f for f in faces if in_body[f].all()]
        np.savez(os.path.join(os.environ["BODIES"], name + "_body.npz"), points=everything[:len(verts)], faces=np.array([f + [-1] * (4 - len(f)) for f in whole]),
                 weights=weights, order=np.array(order), heads=np.array([bones[b][0] for b in order]), tails=np.array([bones[b][1] for b in order]), parents=np.array([bones[b][2] for b in order]))
        print("  body saved", len(whole))
        return
    chosen = [k for k, f in enumerate(faces) if in_body[f].all() and not hidden[f].all()]
    # What is seen from close by gets four faces for each: the head and the hands.
    fingers = np.array([any(part in bone for part in ("Hand", "Thumb", "Index", "Middle", "Ring", "Little")) for bone in order])
    fine = (everything[:len(verts), 2] > bones["Neck"][0][2] - 0.02) & (np.abs(everything[:len(verts), 0]) < 0.12) | (weights[:, fingers].sum(axis=1) > 0.5)
    cloths = [(everything[p[-1][0]:p[-1][1]], [list(f) for f in p[2]]) for p in pieces if p[0] in ("Clothes", "Skirt")]
    tucked, drawn = tuck(everything[:len(verts)], [faces[k] for k in chosen], cloths), weights
    for what, _p, asset_faces, _c, _h, _s, _path, _size, (start, end) in pieces:
        if what == "Clothes" and name.startswith("woman") and suit != SKIRT and not party:
            tucked, drawn = under_the_waist(tucked, drawn, everything[start:end], asset_faces, all_weights[start:end])
    points, sides, side_uvs, holds, moves_now = smooth(tucked, [faces[k] for k in chosen], [face_uvs[k] for k in chosen], drawn, moved,
                                                       np.array([fine[faces[k]].all() for k in chosen]))
    add_mesh("Skin", points, sides, side_uvs, holds, order, armature, moves_now)
    source = mixed_skin(mixed, likeness.DESIGNS[origin]["skin"]) if mixed else mix_skin(skin) if skin in SKINS else skin_file(skin)
    if like and not mixed and (fresh(like.d["skin"]) or fresh(like.d["skin"] + "_rough")):
        above = [k for k, f in enumerate(sides) if points[f, 2].min() > bones["Neck"][0][2] - 0.06 and np.abs(points[f, 0]).max() < 0.13]
        base = bpy.data.images.load(source)
        base.scale(2048, 2048)
        rgb = np.array(base.pixels[:], np.float32).reshape(2048, 2048, -1)[..., :3]
        bpy.data.images.remove(base)
        rgb = likeness.paint(like, rgb, os.path.join(ASSETS, "designs", like.d["folder"]), points, [list(sides[k]) for k in above],
                             [side_uvs[k] for k in above], 1.0)
        if name in HAIRLINES:
            mane = [p for p in pieces if p[0] == "Hair"][0]
            eyes = [p for p in pieces if p[0] == "Eyes"][0][-1]
            cut_out = [f for f in sorted(os.listdir(mane[6])) if f.lower().endswith(".png") and "normal" not in f.lower()][0]
            solid = on_hair(everything[mane[-1][0]:mane[-1][1]], mane[2], mane[3], os.path.join(mane[6], cut_out))
            rgb = hairline(rgb, points, [list(sides[k]) for k in above], [side_uvs[k] for k in above], solid, HAIRLINES[name], everything[eyes[0]:eyes[1], 2].mean())
        source = save_pixels(rgb, like.d["skin"])
    skin = like.d["skin"] if like else skin
    if fresh(skin):
        picture(tame_palms(source, sides, side_uvs, holds, order), skin, 2048)
    if not (mixed and "relief" in mixed) and fresh(skin + "_rough"):
        paint_skin(source, skin)
    if name in CROPPED:
        scalp = [k for k, f in enumerate(sides) if points[f, 2].min() > bones["Neck"][0][2]]
        layers = crop(points, [sides[k] for k in scalp], [side_uvs[k] for k in scalp], holds, likeness.DESIGNS[origin]["skin"] if mixed else skin, CROPPED[name])
        add_mesh("Crop", *layers[:4], order, armature, colours=layers[4])
    for what, _p, asset_faces, corners, hangs, shares, path, size, (start, end) in pieces:
        with_face = None
        if what in ("Brows", "Lashes", "Teeth"):
            with_face = {move: (by[hangs] * shares[:, :, None]).sum(axis=1) for move, by in moved.items()}
        worn, held = everything[start:end], all_weights[start:end]
        if what == "Clothes" and os.path.basename(path) == "female_elegantsuit01":
            worn = under_the_hem(worn, asset_faces, corners, os.path.basename(path))
        if what == "Teeth":
            with_face["Kiss"] = with_face["Kiss"] + np.array([0.0, -0.010, 0.0])  # out of sight
        if what == "Eyes":
            with_face = gaze(worn)
            with_face["Blink"] = np.tile([0.0, -0.005, 0.0], (len(worn), 1))  # behind the lids
        if what in ("Eyes", "Hair"):
            worn, asset_faces, corners, held, with_face = smooth(worn, [list(f) for f in asset_faces], corners, held, with_face)
        if what == "Clothes":
            # The pictures are painted on the suit as it was fitted; only the model's is mended.
            inside, moving = under_the_shirt(worn, asset_faces, held, corners)
            if os.path.basename(path) == "female_elegantsuit01":
                inside, moving = close_slit(inside, asset_faces, moving)
            add_mesh(what, inside, asset_faces, corners, moving, order, armature, with_face)
        else:
            add_mesh(what, worn, asset_faces, corners, held, order, armature, with_face)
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
                    if style in ("man2", "man2_b", "woman2", "woman2_b") or mixed and os.path.basename(path) == "male_casualsuit03":
                        # Bits of the shoulder and the collar lie among the trousers or on the skirt in the picture.
                        made = bpy.data.images.load(os.path.join(OUT, style + "_clothes.jpg"))
                        rgb = np.array(made.pixels[:], np.float32).reshape(made.size[1], made.size[0], -1)[..., :3]
                        bpy.data.images.remove(made)
                        at, _look, on = likeness.spread(worn, [list(q) for q in asset_faces], corners, rgb.shape[0])
                        box = [v / 512 * rgb.shape[0] for v in SUITS[os.path.basename(path)][2]]
                        row, column = np.mgrid[0:rgb.shape[0], 0:rgb.shape[0]]
                        row = rgb.shape[0] - 1 - row
                        lost = on & (at[..., 2] > worn[:, 2].min() + 0.62 * np.ptp(worn[:, 2])) & (column >= box[0]) & (column < box[2]) & (row >= box[1]) & (row < box[3])
                        print("  mended", int(lost.sum()))
                        rgb[lost] = DYES[style][0]
                        picture(save_pixels(rgb, style + "_clothes"), style + "_clothes", size)
                    if like and "shoes" in like.d and style == name:
                        box = SUITS[os.path.basename(path)][2]
                        middle = np.array([np.asarray(c)[:, :2].mean(axis=0) for c in corners]) * 512
                        legs = np.nonzero((middle[:, 0] < box[2]) & (512 - middle[:, 1] >= box[1]))[0]
                        made = bpy.data.images.load(os.path.join(OUT, style + "_clothes.jpg"))
                        rgb = np.array(made.pixels[:], np.float32).reshape(made.size[1], made.size[0], -1)[..., :3]
                        bpy.data.images.remove(made)
                        rgb = likeness.paint_jeans(rgb, os.path.join(ASSETS, "designs", like.d["folder"]), worn, [list(asset_faces[k]) for k in legs], [corners[k] for k in legs])
                        picture(save_pixels(rgb, style + "_clothes"), style + "_clothes", size)
            elif what == "Shoes" and like and "shoes" in like.d:
                if kind == "":
                    paint_sneakers(os.path.join(path, f), like.d["shoes"][0], like.d["shoes"][1], os.path.join(ASSETS, "designs", like.d["folder"]),
                                   worn, [list(q) for q in asset_faces], corners)
            elif not fresh((asset_name(path)) + kind if kind is not None else ""):
                continue
            elif what == "Hair" and kind == "":
                darken(os.path.join(path, f), asset_name(path), size)
                paint_strands(asset_name(path))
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
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), export_format="GLB", use_selection=True, export_yup=True,
                              export_skins=True, export_animations=False, export_materials="PLACEHOLDER", export_tangents=True, export_def_bones=False,
                              export_morph=True, export_morph_normal=True, export_morph_tangent=False)
    print("  saved", os.path.getsize(os.path.join(OUT, name + ".glb")) // 1000, "kB")


if fresh("pores_normal"):
    paint_pores()
if fresh("curls"):
    paint_curls()
for one in ARGS[1:] or PEOPLE:
    build(one)
for one in set(MADE):
    os.remove(one)
