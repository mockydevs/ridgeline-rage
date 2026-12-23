"""Makes the bodies the riders' gear is built around: human_base.npz and human_woman.npz.

Only needed to change the body itself; build_rider.py reads the saved file. Requires the MPFB add-on
(MakeHuman for Blender, its base mesh and targets are CC0):

    blender --background --python assets/rider/make_human.py [-- woman]

The body is turned to face +Y, its arms are straightened into a T-pose, palms down, and it is scaled
so the crown of the head is HEIGHT above its soles, which sit SOLE above the ground.
"""
import gzip
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector

from bl_ext.user_default.mpfb.services.humanservice import HumanService
from bl_ext.user_default.mpfb.services import targetservice
from bl_ext.user_default.mpfb.services.targetservice import TargetService

TargetService_file = targetservice.__file__

HERE = os.path.dirname(os.path.abspath(__file__))
HEIGHT = 1.755  # barefoot, crown to ground
WOMAN = "woman" in sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else False
SOLE = 0.025  # thickness of the boot sole under the foot

BODY_MIX = {"african": 0.6, "caucasian": 0.25, "asian": 0.15}
FACE_MIX = {"african": 0.95, "caucasian": 0.05, "asian": 0.0}

# Both are shaped at the same height, which the gear is modelled for; build_rider.py brings the woman
# to her own height afterwards.
BUILD = {"gender": 1.0, "age": 0.52, "muscle": 0.68, "weight": 0.52, "proportions": 0.75, "height": 0.6}
if WOMAN:
    # An athletic adult: narrower shoulders and waist, wider hips.
    BUILD = {"gender": 0.0, "age": 0.52, "muscle": 0.62, "weight": 0.50, "proportions": 0.70, "height": 0.6,
             "cupsize": 0.45, "firmness": 0.6}

# Sculpting of the resting face, as (target under data/targets, amount): a firmer chin and jaw, lids a
# little more open, an easier brow, and enough unevenness that the two sides are not mirror images.
SCULPT = {
    "chin/chin-prominent-incr": 0.55,
    "chin/chin-bones-incr": 0.40,
    "expression/units/african/eye-left-opened-up": 0.38,
    "expression/units/african/eye-right-opened-up": 0.32,
    "expression/units/african/eyebrows-left-inner-up": 0.18,
    "expression/units/african/eyebrows-right-inner-up": 0.10,
    "expression/units/african/eyebrows-left-up": 0.12,
    "expression/units/african/mouth-corner-puller": 0.10,
    "expression/units/african/mouth-compression": 0.16,
    "asym/asym-brown-1-l": 0.35,
    "asym/asym-mouth-1-r": 0.35,
    "asym/asym-nose-2-l": 0.30,
}

if WOMAN:
    SCULPT = {k: v for k, v in SCULPT.items() if not k.startswith("chin/")}

# Parts of the base mesh that are kept, in order: their number is stored per vertex.
PARTS = [("body",), ("helper-l-eye",), ("helper-r-eye",),
         ("helper-l-eyelashes-1", "helper-l-eyelashes-2", "helper-r-eyelashes-1", "helper-r-eyelashes-2"),
         ("helper-upper-teeth",), ("helper-lower-teeth",), ("helper-tongue",)]

# Face blend shapes, mixed from the CC0 expression units bundled with the add-on.
FACES = {
    # Closing has to undo the resting lids' extra opening as well.
    "blink": {"eye-left-closure": 1.0, "eye-right-closure": 1.0, "eye-left-opened-up": -0.38,
              "eye-right-opened-up": -0.32},
    "eyes_closed": {"eye-left-closure": 1.0, "eye-right-closure": 1.0, "eye-left-opened-up": -0.38,
                    "eye-right-opened-up": -0.32, "eyebrows-left-down": 0.25,
                    "eyebrows-right-down": 0.25},
    "jaw_open": {"mouth-open": 0.9},
    "smile": {"mouth-corner-puller": 0.9, "mouth-elevation": 0.25, "eye-left-slit": 0.25, "eye-right-slit": 0.25},
    "strain": {"eyebrows-left-down": 0.9, "eyebrows-right-down": 0.9, "eye-left-slit": 0.7, "eye-right-slit": 0.7,
               "mouth-retraction": 0.6, "mouth-compression": 0.3, "nose-compression": 0.5, "neck-platysma": 0.5},
}

NAMES = {"pelvis": "Hips", "spine_01": "Spine", "spine_02": "Chest", "spine_03": "UpperChest",
         "neck_01": "Neck", "head": "Head"}
SIDED = {"clavicle": "Shoulder", "upperarm": "UpperArm", "lowerarm": "LowerArm", "hand": "Hand",
         "thigh": "UpperLeg", "calf": "LowerLeg", "foot": "Foot", "ball": "Toes",
         "thumb_01": "ThumbMetacarpal", "thumb_02": "ThumbProximal", "thumb_03": "ThumbDistal",
         "index_01": "IndexProximal", "index_02": "IndexIntermediate", "index_03": "IndexDistal",
         "middle_01": "MiddleProximal", "middle_02": "MiddleIntermediate", "middle_03": "MiddleDistal",
         "ring_01": "RingProximal", "ring_02": "RingIntermediate", "ring_03": "RingDistal",
         "pinky_01": "LittleProximal", "pinky_02": "LittleIntermediate", "pinky_03": "LittleDistal"}
for _side, _s in (("Left", "l"), ("Right", "r")):
    for _src, _dst in SIDED.items():
        NAMES[_src + "_" + _s] = _side + _dst


def generate(race):
    """A fresh MPFB character with its rig: (object, rig, evaluated mesh)."""
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob)
    macro = TargetService.get_default_macro_info_dict()
    macro.update({**BUILD, "race": race})
    body = HumanService.create_human(mask_helpers=True, detailed_helpers=True, extra_vertex_groups=True,
                                     feet_on_ground=True, scale=0.1, macro_detail_dict=macro)
    rig = HumanService.add_builtin_rig(body, "game_engine", import_weights=True)
    # The shapes are live targets; read the mixed result.
    body.modifiers.clear()
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(body.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
    return body, rig, me


def target_delta(units, count, group="expression/units/african"):
    """Sum of morph targets, in Blender axes before the turn to face +Y."""
    folder = os.path.join(os.path.dirname(TargetService_file), "..", "data", "targets", group)
    delta = np.zeros((count, 3))
    for name, amount in units.items():
        with gzip.open(os.path.join(folder, name + ".target.gz"), "rt") as handle:
            for line in handle:
                parts = line.split()
                if len(parts) == 4 and not line.startswith("#"):
                    x, y, z = (float(v) for v in parts[1:])
                    delta[int(parts[0])] += np.array([x, -z, y]) * 0.1 * amount
    return delta


def vertex_mask(me, name):
    """Samples one of the add-on's face region masks (painted in UV space) at every vertex."""
    folder = os.path.join(os.path.dirname(TargetService_file), "..", "data", "textures")
    image = bpy.data.images.load(os.path.join(folder, "mpfb_" + name + ".jpg"))
    width, height = image.size
    pixels = np.array(image.pixels[:], np.float32).reshape(height, width, 4)[..., 0]
    total = np.zeros(len(me.vertices))
    count = np.zeros(len(me.vertices))
    uvs = me.uv_layers[0].data
    for loop in me.loops:
        u, v = uvs[loop.index].uv
        total[loop.vertex_index] += pixels[int((v % 1.0) * (height - 1)), int((u % 1.0) * (width - 1))]
        count[loop.vertex_index] += 1
    return total / np.maximum(count, 1)


def main():
    _b, other_rig, other = generate(FACE_MIX)
    face_verts = np.array([v.co[:] for v in other.vertices])
    face_head = np.array(other_rig.data.bones["head"].head_local[:])
    body, rig, me = generate(BODY_MIX)
    verts = np.array([(body.matrix_world @ v.co)[:] for v in me.vertices])
    faces = [list(p.vertices) for p in me.polygons]
    group_names = [g.name for g in body.vertex_groups]
    loop_uv = np.array([d.uv[:] for d in me.uv_layers[0].data])
    face_uvs = [loop_uv[list(p.loop_indices)] for p in me.polygons]
    masks = {name: vertex_mask(me, name) for name in ("lips", "eyelids", "ears")}

    members = {}
    for i, v in enumerate(me.vertices):
        for g in v.groups:
            members.setdefault(group_names[g.group], []).append((i, g.weight))

    # The head takes its features from the face mix, fading out down the neck so the body and the
    # skeleton stay as they were.
    head = np.array(rig.data.bones["head"].head_local[:])
    neck = np.array(rig.data.bones["neck_01"].head_local[:])
    t = np.clip((verts[:, 2] - (neck[2] + 0.035)) / 0.06, 0.0, 1.0)
    fade = (t * t * (3 - 2 * t))[:, None]
    verts = verts + ((face_verts - face_head) - (verts - head)) * fade
    verts = verts + target_delta(SCULPT, len(verts), "") * fade

    bones = {}
    for bone in rig.data.bones:
        if bone.name in NAMES:
            parent = bone.parent
            while parent is not None and parent.name not in NAMES:
                parent = parent.parent
            bones[NAMES[bone.name]] = [np.array((rig.matrix_world @ bone.head_local)[:]),
                                       np.array((rig.matrix_world @ bone.tail_local)[:]),
                                       NAMES[parent.name] if parent else ""]
    missing = set(NAMES.values()) - set(bones)
    assert not missing, missing
    order = []

    def visit(name):
        order.append(name)
        for child in NAMES.values():
            if bones[child][2] == name:
                visit(child)
    visit("Hips")
    index = {n: i for i, n in enumerate(order)}

    weights = np.zeros((len(verts), len(order)))
    for source, name in NAMES.items():
        for i, w in members.get(source, []):
            weights[i, index[name]] = w
    # Anything bound only to the root goes with the hips.
    weights[weights.sum(axis=1) < 1e-6, index["Hips"]] = 1.0
    weights /= weights.sum(axis=1, keepdims=True)

    # Face +Y instead of -Y.
    turn = np.array([-1.0, -1.0, 1.0])
    verts *= turn
    for b in bones.values():
        b[0] *= turn
        b[1] *= turn

    part = -np.ones(len(verts), int)
    for number, names in enumerate(PARTS):
        for name in names:
            part[[i for i, w in members.get(name, []) if w > 0.5]] = number
        assert (part == number).any(), names
    body_only = np.nonzero(part == 0)[0]

    verts, bones = straighten(verts, weights, bones, order, index)

    ground = verts[body_only, 2].min()
    crown = verts[body_only, 2].max()
    scale = HEIGHT / (crown - ground)
    centre = np.array([0.0, bones["Hips"][0][1], ground - SOLE / scale])
    verts = (verts - centre) * scale
    for b in bones.values():
        b[0] = (b[0] - centre) * scale
        b[1] = (b[1] - centre) * scale

    keep = part >= 0
    remap = -np.ones(len(verts), int)
    remap[keep] = np.arange(keep.sum())
    chosen = [k for k, f in enumerate(faces) if all(keep[f])]
    faces_out = [remap[faces[k]] for k in chosen]
    quads = np.array([list(f) + [-1] * (4 - len(f)) for f in faces_out])
    uvs = np.array([list(face_uvs[k]) + [(0, 0)] * (4 - len(face_uvs[k])) for k in chosen])
    faces = faces_out
    shapes = {}
    for name, units in FACES.items():
        delta = target_delta(units, len(verts)) * turn * scale
        shapes["face_" + name] = delta[keep].astype(np.float32)
    np.savez_compressed(
        os.path.join(HERE, "human_woman.npz" if WOMAN else "human_base.npz"),
        verts=verts[keep].astype(np.float32), faces=quads.astype(np.int32), uvs=uvs.astype(np.float32),
        part=part[keep].astype(np.int8), weights=weights[keep].astype(np.float32), bones=np.array(order),
        parents=np.array([bones[n][2] for n in order]),
        heads=np.array([bones[n][0] for n in order]), tails=np.array([bones[n][1] for n in order]),
        **{"mask_" + k: v[keep].astype(np.float32) for k, v in masks.items()}, **shapes)
    print("saved", keep.sum(), "vertices,", len(faces), "faces")
    for n in order:
        print("  %-22s %s" % (n, np.round(bones[n][0], 3)))


def straighten(verts, weights, bones, order, index):
    """Turns the relaxed A-pose into a T-pose, palms down, moving the mesh with the bones."""
    targets = {}
    for side, s in (("Left", -1.0), ("Right", 1.0)):
        out = Vector((s, 0, 0))
        for name, child in (("UpperArm", "LowerArm"), ("LowerArm", "Hand"), ("Hand", "MiddleProximal")):
            targets[side + name] = (side + child, out)
        for finger in ("Index", "Middle", "Ring", "Little"):
            for a, b in (("Proximal", "Intermediate"), ("Intermediate", "Distal"), ("Distal", None)):
                targets[side + finger + a] = (side + finger + b if b else None, out)
    # Bring the legs in from the wide A stance to just outside the hips.
    for side, s in (("Left", -1.0), ("Right", 1.0)):
        for name, child, x in ((side + "UpperLeg", side + "LowerLeg", 0.125),
                               (side + "LowerLeg", side + "Foot", 0.142)):
            span = bones[child][0] - bones[name][0]
            want_x = s * (x - (0.110 if child.endswith("LowerLeg") else 0.125))
            rest = math.sqrt(span @ span - want_x * want_x - span[1] ** 2)
            targets[name] = (child, Vector((want_x, span[1], -rest)).normalized())
    moved = {}
    for name in order:
        head, tail, parent = bones[name]
        m = moved.get(parent, Matrix.Identity(4))
        if name.endswith("Foot"):
            # Undo the leg's swing so the sole stays flat on the ground.
            pivot = Matrix.Translation(m @ Vector(head))
            m = pivot @ m.to_quaternion().inverted().to_matrix().to_4x4() @ pivot.inverted() @ m
        if name in targets:
            child, want = targets[name]
            end = bones[child][0] if child else tail
            now = (m.to_3x3() @ Vector(end - head)).normalized()
            turn = now.rotation_difference(want)
            if name.endswith("Hand"):
                # Roll the flattened hand until the knuckle line is level: palm down.
                side = name[:-4]
                line = turn @ (m.to_3x3() @ Vector(bones[side + "IndexProximal"][0]
                                                   - bones[side + "LittleProximal"][0]))
                line = line - want * line.dot(want)
                level = Vector((0, 1, 0))
                turn = line.normalized().rotation_difference(level) @ turn
            pivot = Matrix.Translation(m @ Vector(head))
            m = pivot @ turn.to_matrix().to_4x4() @ pivot.inverted() @ m
        moved[name] = m
    posed = dual_quaternion_skin(verts, weights, [moved[n] for n in order])
    out = {}
    for name in order:
        head, tail, parent = bones[name]
        out[name] = [np.array(moved[name] @ Vector(head)), np.array(moved[name] @ Vector(tail)), parent]
    return posed, out


def dual_quaternion_skin(v, weights, matrices):
    quats = np.zeros((len(matrices), 4))
    duals = np.zeros((len(matrices), 4))
    for i, m in enumerate(matrices):
        q = m.to_quaternion()
        t = m.to_translation()
        quats[i] = q[:]
        duals[i] = np.array((Quaternion((0, t.x, t.y, t.z)) @ q)[:]) * 0.5
    lead = quats[np.argmax(weights, axis=1)]
    signed = np.where(lead @ quats.T < 0, -1.0, 1.0) * weights
    q = signed @ quats
    d = signed @ duals
    length = np.linalg.norm(q, axis=1)[:, None]
    q, d = q / length, d / length
    w, r = q[:, :1], q[:, 1:]
    dw, dr = d[:, :1], d[:, 1:]
    return v + 2 * np.cross(r, np.cross(r, v) + w * v) + 2 * (w * dr - dw * r + np.cross(r, dr))


main()
