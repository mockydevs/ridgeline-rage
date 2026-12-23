"""Makes the body the rider's gear is built around and saves it to human_base.npz.

Only needed to change the body itself; build_rider.py reads the saved file. Requires the MPFB add-on
(MakeHuman for Blender, its base mesh and targets are CC0):

    blender --background --python assets/rider/make_human.py

The body is turned to face +Y, its arms are straightened into a T-pose, palms down, and it is scaled
so the crown of the head is HEIGHT above its soles, which sit SOLE above the ground.
"""
import math
import os

import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector

from bl_ext.user_default.mpfb.services.humanservice import HumanService
from bl_ext.user_default.mpfb.services.targetservice import TargetService

HERE = os.path.dirname(os.path.abspath(__file__))
HEIGHT = 1.755  # barefoot, crown to ground
SOLE = 0.025  # thickness of the boot sole under the foot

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


def main():
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob)
    macro = TargetService.get_default_macro_info_dict()
    macro.update({"gender": 1.0, "age": 0.52, "muscle": 0.68, "weight": 0.52, "proportions": 0.75,
                  "height": 0.6, "race": {"african": 0.6, "caucasian": 0.25, "asian": 0.15}})
    body = HumanService.create_human(mask_helpers=True, detailed_helpers=True, extra_vertex_groups=True,
                                     feet_on_ground=True, scale=0.1, macro_detail_dict=macro)
    rig = HumanService.add_builtin_rig(body, "game_engine", import_weights=True)

    # The shapes are live targets; read the mixed result.
    body.modifiers.clear()
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(body.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
    verts = np.array([(body.matrix_world @ v.co)[:] for v in me.vertices])
    faces = [list(p.vertices) for p in me.polygons]
    group_names = [g.name for g in body.vertex_groups]

    members = {}
    for i, v in enumerate(me.vertices):
        for g in v.groups:
            members.setdefault(group_names[g.group], []).append((i, g.weight))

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

    groups = {k: np.array([i for i, w in members.get(k, []) if w > 0.5], int)
              for k in ("body", "helper-l-eye", "helper-r-eye")}
    assert all(len(v) for v in groups.values()), {k: len(v) for k, v in groups.items()}

    verts, bones = straighten(verts, weights, bones, order, index)

    ground = verts[groups["body"], 2].min()
    crown = verts[groups["body"], 2].max()
    scale = HEIGHT / (crown - ground)
    centre = np.array([0.0, bones["Hips"][0][1], ground - SOLE / scale])
    verts = (verts - centre) * scale
    for b in bones.values():
        b[0] = (b[0] - centre) * scale
        b[1] = (b[1] - centre) * scale

    is_body = np.zeros(len(verts), bool)
    is_body[groups["body"]] = True
    eye = np.zeros(len(verts), int)
    eye[groups["helper-l-eye"]] = 1
    eye[groups["helper-r-eye"]] = 2
    keep = is_body | (eye > 0)
    remap = -np.ones(len(verts), int)
    remap[keep] = np.arange(keep.sum())
    faces = [remap[f] for f in faces if all(keep[f])]
    quads = np.array([list(f) + [-1] * (4 - len(f)) for f in faces])
    np.savez_compressed(
        os.path.join(HERE, "human_base.npz"),
        verts=verts[keep].astype(np.float32), faces=quads.astype(np.int32), eye=eye[keep].astype(np.int8),
        weights=weights[keep].astype(np.float32), bones=np.array(order),
        parents=np.array([bones[n][2] for n in order]),
        heads=np.array([bones[n][0] for n in order]), tails=np.array([bones[n][1] for n in order]))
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
