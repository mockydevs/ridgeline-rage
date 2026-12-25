"""The people inside the traffic's cars, matatus, lorries and buses, made as the boda riders are (from
the figures of assets/people, by the code in assets/boda/source) and drawn with the riders' pictures.

    blender --background --factory-startup --python assets/traffic_people/source/build.py

writes traffic_people.glb and people.json. Each person is posed once, about the place its hips rest
(the seat point of the vehicle sources), facing -z. Run it again when assets/people changes, after
assets/boda/source/build.py, which paints the pictures."""
import json
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
BODA = os.path.join(HERE, "..", "..", "boda", "source")
sys.path.insert(0, BODA)
sys.dont_write_bytecode = True

import bpy  # noqa: E402
import numpy as np  # noqa: E402
from mathutils import Vector as V  # noqa: E402
from mathutils.bvhtree import BVHTree  # noqa: E402

import export  # noqa: E402
import folk  # noqa: E402
import kit  # noqa: E402
import people  # noqa: E402

OUT = os.path.dirname(HERE)
SIDES = (("Left", -1.0), ("Right", 1.0))
# triangles near and in the middle distance; the far one is made of prisms
BUDGET = {0: dict(clothes=930, head=740, hands=360, arms=130, shoes=1, shoe_lod=1, hair=140, eyes=56, brows=20, more=0),
          1: dict(clothes=225, head=125, hands=56, arms=28, shoes=0, hair=28, more=0)}
MOST = {0: 2500, 1: 500, 2: 60}
FLOOR = -0.36  # under the seat point: what the feet are on

# name: who, how they sit. Those who drive or sit beside the driver wear a belt.
SPECS = {
    "wheel_0": dict(who="man", pose="wheel", belt=1),
    "wheel_1": dict(who="man2", pose="wheel", belt=1),
    "wheel_2": dict(who="man3", pose="wheel", belt=1),
    "wheel_3": dict(who="woman", pose="wheel", belt=1),
    "wheel_4": dict(who="man_b", pose="wheel", belt=1),
    "bars_0": dict(who="man2_b", pose="bars"),
    "bars_1": dict(who="man3_b", pose="bars"),
    "front_0": dict(who="woman3", pose="lap", belt=-1),
    "front_1": dict(who="man2", pose="lap", belt=-1, turn=0.35),
    "front_2": dict(who="woman5", pose="lap", belt=-1, lean=-0.02),
    "lap_0": dict(who="man", pose="lap"),
    "lap_1": dict(who="woman3", pose="lap", turn=-0.6),
    "lap_2": dict(who="man3_b", pose="lap", turn=0.15, lean=0.14),
    "lap_3": dict(who="man_b", pose="window"),
    "lap_4": dict(who="woman", pose="lap", turn=0.55, lean=-0.01),
    "hold_0": dict(who="woman5", pose="hold"),
    "hold_1": dict(who="man2_b", pose="hold", turn=0.25),
    "hold_2": dict(who="man3", pose="hold"),
}
FEET = {"man": "shoe_black", "man_b": "shoe_brown", "man2": "boot_brown", "man2_b": "shoe_brown", "man3": "shoe_black",
        "man3_b": "sandal", "woman": "trainer_white", "woman3": "trainer_blue", "woman5": "trainer_dark"}


def cloth_tree(f, pose, grow=0.0):
    """The posed trunk and legs, for hands and belts to lie on."""
    cloth = f.body.meshes["Clothes"]
    _, arm = f.trunk_tree()
    pts = people.dual_quaternion(cloth.verts, cloth.weights, [pose[n] for n in f.body.bones])
    if grow:
        pts = pts + people.vertex_normals(pts, cloth.faces) * grow
    return BVHTree.FromPolygons([V(tuple(p)) for p in pts], [face for face in cloth.faces if not arm[face].any()])


def sit(f, spec):
    b = f.body
    ankle_up = b.ankle - float(b.meshes["Shoes"].verts[:, 1].min()) + 0.001
    pose = spec["pose"]
    feet = {side: ((s * 0.12, FLOOR + ankle_up, -0.47), (s * 0.12, 1.0, -0.6)) for side, s in SIDES}
    lean = spec.get("lean", {"wheel": 0.04, "bars": 0.14, "hold": 0.16, "window": 0.02}.get(pose, 0.05))
    args = dict(lean=lean, hips=(0, 0.11, 0.02), hands={}, feet=feet, turn=spec.get("turn", 0.0), curl=0.35, holds={})
    hands, holds = args["hands"], args["holds"]
    if pose == "wheel":
        # the wheel of the vehicle sources: 0.18 m, tipped, its middle 0.25 up and 0.40 ahead
        args["curl"] = 0.6
        for side, s in SIDES:
            a, t = 0.28, 0.45
            rim = V((s * math.cos(a) * 0.18, 0.25 + math.sin(a) * 0.18 * math.cos(t), -0.40 - math.sin(a) * 0.18 * math.sin(t)))
            along = V((-s * math.sin(a), math.cos(a) * math.cos(t), -math.cos(a) * math.sin(t)))
            f_ = V((-s * 0.30, 0.25, -1.0)).normalized()
            n = V((-s * 1.0, 0.0, -0.15))
            n = (n - f_ * f_.dot(n)).normalized()
            hands[side] = (rim - f_ * 0.068 - n * 0.031, f_, n, V((s * 0.55, -0.8, 0.2)))
            holds[side] = (tuple(rim - along * 0.07), tuple(rim + along * 0.07), 0.016)
    elif pose == "bars":
        args["curl"] = 0.6
        for side, s in SIDES:
            at = (s * 0.215, 0.31, -0.41)
            hands[side] = people.grip_hand(b, s, at, radius=0.016)
            holds[side] = ((s * 0.17, 0.31, -0.41), (s * 0.27, 0.31, -0.41), 0.016)
    elif pose == "hold":
        args["curl"] = 0.55
        for side, s in SIDES:
            at = V((s * 0.15, 0.40, -0.50))
            hands[side] = people.grip_hand(b, s, at, fingers=(-0.1, -0.15, -1.0), palm=(0.0, -1.0, 0.1), radius=0.02)
            holds[side] = (tuple(at - V((0.07, 0, 0))), tuple(at + V((0.07, 0, 0))), 0.02)
    else:
        for side, s in SIDES:
            hands[side] = ((s * 0.14, 0.2, -0.2), V((-s * 0.3, -0.25, -1.0)).normalized(),
                           V((0.0, -1.0, 0.2)).normalized(), V((s * 0.9, -0.4, 0.3)))
    args = people.sit_height(f, 0.0, args)
    if pose in ("lap", "window"):
        first = people.solve(b, **{k: v for k, v in args.items() if k not in ("holds", "rest_on")})
        h = b.heads
        for side, s in SIDES:
            hip = first[side + "UpperLeg"] @ h[side + "UpperLeg"]
            knee = first[side + "LowerLeg"] @ h[side + "LowerLeg"]
            point = hip.lerp(knee, 0.58 if side == "Left" else 0.50) + V((-s * 0.01, 0.075, 0.0))
            along = (knee - hip).normalized()
            wrist = point - along * 0.07
            args["hands"][side] = (wrist, along + V((-s * 0.25, -0.1, 0)), V((0.0, -1.0, 0.0)), V((s * 0.9, -0.4, 0.4)))
        if pose == "window":  # an elbow up on the sill, the head to the view
            args["hands"]["Right"] = ((0.34, 0.34, -0.22), V((0.1, 0.3, -1.0)).normalized(), V((-0.2, -1.0, 0.0)),
                                      V((1.0, -0.5, 0.3)))
            args["turn"] = -0.5
        tree = cloth_tree(f, first)
        args["rest_on"] = {"Left": tree} if pose == "window" else {"Left": tree, "Right": tree}
    return people.solve(b, **args)


def belt(f, side):
    """A belt from the outer shoulder across the chest to the inner hip, and over the lap."""
    b = f.body
    h = b.heads
    tree = cloth_tree(f, f.pose, 0.016 if f.spec["wear"] else 0.009)
    top = f.pose["UpperChest"] @ h["RightUpperArm" if side > 0 else "LeftUpperArm"]
    hips = f.pose["Hips"] @ h["Hips"]
    runs = [(V((side * 0.125, top.y + 0.03, 0)), V((-side * 0.12, hips.y + 0.07, 0)), V((0, 0, 1))),
            (V((side * 0.17, hips.y + 0.04, 0)), V((-side * 0.15, hips.y + 0.04, 0)), V((0, -0.55, 1)).normalized())]
    for start, end, toward in runs:
        line = []
        for k in range(9):
            p = start.lerp(end, k / 8)
            hit, normal, _, _ = tree.ray_cast(p - toward * 0.8, toward, 1.6)
            if hit is not None:
                line.append(hit - toward * 0.008)
        if len(line) < 3:
            continue
        across = (line[-1] - line[0]).cross(toward).normalized() * 0.024
        verts, faces, uvs = [], [], []
        for p in line:
            verts += [p - across, p + across]
        for k in range(len(line) - 1):
            i = 2 * k
            face = [i, i + 1, i + 3, i + 2]
            normal = (verts[face[1]] - verts[face[0]]).cross(verts[face[2]] - verts[face[0]])
            if normal.dot(toward) > 0:
                face = face[::-1]
            faces.append(face)
            uvs.append([folk.uv("boot_strap", 0.45, 0.5)] * 4)
        base = len(f.part.verts)
        rise = 0.45
        for i, p in enumerate(verts):
            f.part.verts.append(p)
            f.lift(base + i, max(0.0, min(0.8, (p.y - hips.y) / (top.y - hips.y + 0.001) * 0.62)))
        for face, corners in zip(faces, uvs):
            f.part.faces.append(([base + i for i in face], "leather", people.LEATHER, 0, corners, None, "people"))


def figure(name, spec, lod, pose_of, share=1.0):
    full = dict(who=spec["who"], head="hair", wear=spec.get("wear", ""), feet=FEET[spec["who"]], hold="")
    passenger = spec["pose"] not in ("wheel", "bars")
    f = people.Figure(full, lod, passenger)
    f.budget = {k: (int(n * share) if k in ("clothes", "head", "hands", "arms", "hair") else n)
                for k, n in BUDGET[lod].items()}
    if name not in pose_of:
        pose_of[name] = sit(f, spec)
    f.pose = pose_of[name]
    f.dress()
    if spec.get("belt"):
        belt(f, spec["belt"])
    # thinning stops short on some bodies and hair: then everything is thinned a little more
    have = sum(len(face[0]) - 2 for face in f.part.faces)
    if have > MOST[lod] and share > 0.4:
        return figure(name, spec, lod, pose_of, share * MOST[lod] / have * 0.98)
    return f


def prism(p, a, b, r0, r1, slot, sides=3):
    t = (b - a).normalized()
    x = t.orthogonal().normalized()
    y = x.cross(t)
    rings = [[q + x * (math.cos(2 * math.pi * i / sides) * r) + y * (math.sin(2 * math.pi * i / sides) * r)
              for i in range(sides)] for q, r in ((a, r0), (b, r1))]
    kit.loft(p, rings, "fabric", slot, caps=(False, False))


def far(name, spec, f):
    """Sixty triangles: a trunk, a head, arms and thighs, in the average colours the game gives them."""
    h = f.body.heads
    j = {n: f.pose[n] @ h[n] for n in f.body.bones}
    p = kit.Part(0)
    # the palette slots of a boda's rider: shirt, trousers, skin
    passenger = f.passenger
    top, bottom, skin = (f.slot(k) for k in ("top", "bottom", "skin"))
    low, high = j["Hips"], j["Neck"]
    rings = [[V((x, q.y, q.z + z)) for x, z in ((-w, -0.09), (w, -0.09), (w, 0.09), (-w, 0.09))]
             for q, w in ((low, 0.14), (high, 0.18))]
    kit.loft(p, rings, "fabric", top, caps=(False, False))
    head = j["Head"] + V((0, 0.07, -0.01))
    prism(p, head + V((0, -0.11, 0)), head, 0.04, 0.10, skin, 4)
    prism(p, head, head + V((0, 0.12, 0)), 0.10, 0.03, skin, 4)
    for side in ("Left", "Right"):
        prism(p, j[side + "UpperArm"], j[side + "LowerArm"], 0.055, 0.045, top)
        prism(p, j[side + "LowerArm"], j[side + "Hand"], 0.04, 0.028, skin)
        prism(p, j[side + "UpperLeg"], j[side + "LowerLeg"], 0.09, 0.06, bottom)
    base, tall = low.y, head.y
    p.rise = {i: max(0.0, min(1.0, (v.y - base) / (tall - base))) for i, v in enumerate(p.verts)}
    p.passenger = passenger
    return p


def main():
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj)
    wanted = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    made, info = {}, {}
    poses = {}
    for name, spec in SPECS.items():
        if wanted and name not in wanted:
            continue
        for lod in (0, 1, 2):
            f = figure(name, spec, min(lod, 1), poses) if lod < 2 else f
            part = f.part if lod < 2 else far(name, spec, f)
            tree = export.occluder([(part, V((0, 0, 0)))], ground=False) if lod == 0 else None
            obj = export.to_object("%s_%d" % (name, lod), part, tree, strength=0.5, reach=0.10, sharp=100)
            made["%s_%d" % (name, lod)] = export.triangles(obj)
            if lod == 0:
                top = max(v.y for v in part.verts)
                info[name] = {"top": round(top, 3), "pose": spec["pose"], "who": spec["who"]}
    export.write_glb(os.path.join(OUT, "traffic_people.glb"))
    over = {k: n for k, n in made.items() if n > MOST[int(k[-1])]}
    for lod in (0, 1, 2):
        counts = [n for k, n in made.items() if k.endswith("_%d" % lod)]
        print("PEOPLE lod %d: %d to %d triangles" % (lod, min(counts), max(counts)))
    with open(os.path.join(OUT, "people.json"), "w", newline="\n") as handle:
        json.dump(info, handle, indent=1, sort_keys=True)
    assert not over, "over budget: %s" % over


main()
