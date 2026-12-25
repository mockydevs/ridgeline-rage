"""A four-legged rig and its gaits, for any animal file (see README.md): skin weights from the
masses, legs solved so that a standing foot moves back at exactly the ground speed, and clips.

Legs move in the side view (y, z); an angle turns about +X, anticlockwise from +Y toward +Z."""
import math

import bpy
import numpy as np
from mathutils import Matrix

import kit

FPS = 120  # a galloping foot stands for only a twentieth of a second
LEGS = ("LH", "LF", "RH", "RF")


# ---- the skeleton and the skin -----------------------------------------------------------------

def make_armature(bones):
    data = bpy.data.armatures.new("rig")
    rig = bpy.data.objects.new("rig", data)
    bpy.context.scene.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    for name, (parent, head, tail) in bones.items():
        bone = data.edit_bones.new(name)
        bone.head, bone.tail = head, tail
        if parent:
            bone.parent = data.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    return rig


def skin_weights(verts, faces, masses, bones, soften=10):
    """(vertices, bones): each mass pulls the skin near it toward its own bone, then the whole is
    smoothed over the surface so that shoulders and hips fold without collapsing."""
    names = list(bones)
    x, y, z = np.abs(verts[:, 0]), verts[:, 1], verts[:, 2]
    dist = {}
    for mass in masses:
        if mass.sub:
            continue
        d = mass.dist(x, y, z)
        dist[mass.bone] = np.minimum(dist.get(mass.bone, 1e9), d)
    nearest = np.minimum.reduce(list(dist.values()))
    right = kit.smooth(-0.05, 0.05, verts[:, 0])
    weights = np.zeros((len(verts), len(names)))
    for bone, d in dist.items():
        w = np.exp(-np.maximum(d - nearest, 0) / 0.022)
        if bone in names:
            weights[:, names.index(bone)] += w
        else:
            weights[:, names.index(bone + "_R")] += w * right
            weights[:, names.index(bone + "_L")] += w * (1 - right)
    weights /= weights.sum(1, keepdims=True)
    if soften:
        weights = kit.relax(weights, kit.adjacency(faces), soften, 0.6)
    return weights


def top_four(weights):
    keep = np.argsort(weights, axis=1)[:, -4:]
    out = np.zeros_like(weights)
    rows = np.arange(len(weights))[:, None]
    out[rows, keep] = weights[rows, keep]
    out[out < 0.01] = 0
    return out / out.sum(1, keepdims=True)


def bind(obj, rig, names, weights):
    weights = top_four(weights)
    groups = [obj.vertex_groups.new(name=n) for n in names]
    for i, row in enumerate(weights):
        for b in np.nonzero(row)[0]:
            groups[b].add([i], float(row[b]), "REPLACE")
    obj.parent = rig
    mod = obj.modifiers.new("rig", "ARMATURE")
    mod.object = rig


def leg_bones(limb, side):
    """The bones of one leg, side -1 (left) or 1, for an animal's skeleton()."""
    mark = "_R" if side > 0 else "_L"
    joints, points = limb["joints"], limb["points"]
    out = {}
    for i, name in enumerate(limb["bones"]):
        head, tail = joints[points[i]], joints[points[i + 1]]
        parent = limb["parent"] if i == 0 else limb["bones"][i - 1] + mark
        out[name + mark] = (parent, (head[0] * side, head[1], head[2]), (tail[0] * side, tail[1], tail[2]))
    return out


def sole(animal, leg):
    """Where a foot's sole rests."""
    x, y, z = animal.LIMBS[leg[1]]["joints"]["sole"]
    return (-x if leg[0] == "L" else x, y, z)


def foot_bone(animal, leg):
    return animal.LIMBS[leg[1]]["bones"][-1] + "_" + leg[0]


# ---- posing ------------------------------------------------------------------------------------

def rot_x(a):
    c, s = math.cos(a), math.sin(a)
    return np.array(((1, 0, 0), (0, c, -s), (0, s, c)))


def rot_y(a):
    c, s = math.cos(a), math.sin(a)
    return np.array(((c, 0, s), (0, 1, 0), (-s, 0, c)))


def rot_z(a):
    c, s = math.cos(a), math.sin(a)
    return np.array(((c, -s, 0), (s, c, 0), (0, 0, 1)))


def turn(a, v):
    c, s = math.cos(a), math.sin(a)
    return np.array((v[0] * c - v[1] * s, v[0] * s + v[1] * c))


def angle(v):
    return math.atan2(v[1], v[0])


def wrap(a):
    return (a + math.pi) % (2 * math.pi) - math.pi


class Pose:
    """Where every bone is. `turns` are changes from rest in the world, not relative to the parent."""

    def __init__(self, bones):
        self.bones = bones
        self.turns, self.heads = {}, {}
        self.clamped = 0.0

    def place(self, name, turn_by=None, shift=(0, 0, 0)):
        parent, head, _ = self.bones[name]
        if parent is None:
            where = np.array(head, float)
            inherited = np.eye(3)
        else:
            inherited = self.turns[parent]
            where = self.heads[parent] + inherited @ (np.array(head, float) - np.array(self.bones[parent][1], float))
        self.turns[name] = inherited if turn_by is None else turn_by
        self.heads[name] = where + np.array(shift, float)

    def point(self, bone, rest):
        """Where a rest position carried by `bone` is now."""
        return self.heads[bone] + self.turns[bone] @ (np.array(rest, float) - np.array(self.bones[bone][1], float))


def two_bone(root, target, a, b, side):
    """The direction of the first bone, of length a, so that the second, of length b, ends on target."""
    d = target - root
    far = np.linalg.norm(d)
    far = min(max(far, abs(a - b) + 1e-4), a + b - 1e-4)
    bend = math.acos(max(-1.0, min(1.0, (a * a + far * far - b * b) / (2 * a * far))))
    way = angle(d) + side * bend
    return root + a * np.array((math.cos(way), math.sin(way)))


def solve_leg(pose, mark, limb, foot, flex, sway=0.0, lift=0.0, held=None):
    """foot: (y, z of the sole, hoof turn, pastern turn). flex: how far the knee or hock is folded.
    lift raises the top of the shoulder blade; held sets the blade's turn instead of letting it swing
    with the foot."""
    y, z, hoof_a, pastern_a = foot
    rest = {k: np.array(v[1:]) for k, v in limb["joints"].items()}
    bones = [name + mark for name in limb["bones"]]
    sole = np.array((y, z))
    coronet = sole + turn(hoof_a, rest["coronet"] - rest["sole"])
    fetlock = coronet + turn(pastern_a, rest["fetlock"] - rest["coronet"])
    girdle = limb["girdle"]
    upper, mid, low = limb["points"][1:4] if girdle else limb["points"][0:3]
    fold_sign = limb["bend"]
    pose.place(bones[0], shift=(0, 0, lift))  # to find its head
    if girdle:
        blade = limb["points"][0]
        top = pose.heads[bones[0]][1:]
        swing = angle(fetlock - top) - angle(rest["fetlock"] - rest[blade])
        girdle_a = angle(pose.turns[limb["parent"]][1:, 1]) + (swing * limb["swing_share"] if held is None else held)
        root = top + turn(girdle_a, rest[upper] - rest[blade])
    else:
        root = pose.heads[bones[0]][1:]
    a = np.linalg.norm(rest[mid] - rest[upper])
    bent = rest[low] - rest[mid]
    shank = rest["fetlock"] - rest[low]
    side = np.sign(np.cross(rest["fetlock"] - rest[upper], rest[mid] - rest[upper]))
    # fold the knee or hock less (or open it) if the foot is out of reach
    fold = flex
    for _ in range(40):
        v = bent + turn(fold_sign * fold, shank)
        b = np.linalg.norm(v)
        if np.linalg.norm(fetlock - root) <= a + b - 0.004 or fold <= limb["least_fold"]:
            break
        fold -= 0.035
    far = np.linalg.norm(fetlock - root)
    slide = np.zeros(2)
    if far > a + b - 0.004:  # let the shoulder or hip give
        slide = (fetlock - root) / far * (far - (a + b - 0.004))
        pose.clamped = max(pose.clamped, np.linalg.norm(slide))
    root = root + slide
    joint = two_bone(root, fetlock, a, b, side)
    upper_a = wrap(angle(joint - root) - angle(rest[mid] - rest[upper]))
    lower_a = wrap(angle(fetlock - joint) - angle(v))
    cannon_a = lower_a + fold_sign * fold
    shift = (0, slide[0], slide[1] + lift)
    turns = ([girdle_a] if girdle else []) + [upper_a, lower_a, cannon_a, pastern_a, hoof_a]
    for i, (name, a_) in enumerate(zip(bones, turns)):
        pose.place(name, rot_x(a_), shift if i == 0 else (0, 0, 0))
    given = {name: sway * share for name, share in zip(bones, limb["sway"])}
    for name, x in given.items():
        pose.heads[name] = pose.heads[name] - (x, 0, 0)


def assemble_pose(bones, animal, body, feet):
    """body: turns and shifts of the trunk, neck, head and tail. feet: for each of LEGS,
    (y, z, hoof turn, pastern turn, knee or hock fold). Bones are found by name: root, spine, chest,
    pelvis, neck1, head, and where the animal has them neck2, jaw, ear_L, ear_R, tail1, tail2, ...
    Any other bone follows its parent, turned by body["turns"][name] if given."""
    pose = Pose(bones)
    pose.place("root")
    tilt = body.get("pitch", 0.0)
    pivot = np.array(animal.PIVOT)
    whole = rot_x(tilt)
    shift = np.array(body.get("shift", (0, 0, 0)), float)

    def trunk(name, turn_by):
        start = np.array(bones[name][1], float)
        where = pivot + whole @ (start - pivot) + shift
        pose.turns[name] = turn_by
        pose.heads[name] = where

    spine_a = tilt + body.get("spine", 0.0)
    trunk("spine", rot_x(spine_a))
    pose.place("chest", rot_x(tilt + body.get("chest", 0.0)))
    trunk("pelvis", rot_x(tilt + body.get("pelvis", 0.0)))
    chest = tilt + body.get("chest", 0.0)
    yaw = body.get("look", 0.0)
    pose.place("neck1", rot_z(yaw * 0.35) @ rot_x(chest + body.get("neck1", 0.0)))
    if "neck2" in bones:
        pose.place("neck2", rot_z(yaw * 0.7) @ rot_x(chest + body.get("neck1", 0.0) + body.get("neck2", 0.0)))
    head_a = chest + body.get("neck1", 0.0) + body.get("neck2", 0.0) + body.get("head", 0.0)
    head_turn = rot_z(yaw) @ rot_x(head_a)
    pose.place("head", head_turn)
    if "jaw" in bones:
        pose.place("jaw", head_turn @ rot_x(-body.get("jaw", 0.0)))
    for mark, sign in (("_L", -1), ("_R", 1)):
        if "ear" + mark not in bones:
            continue
        turn_z, pitch = body.get("ear" + mark, (0.0, 0.0))
        pose.place("ear" + mark, head_turn @ rot_z(turn_z * sign) @ rot_x(pitch))
    i = 0
    while "tail%d" % (i + 1) in bones:
        lift = body.get("tail_lift", 0.0) * (1.0 if i == 0 else 0.35)
        sways = body.get("tail", (0.0, 0.0, 0.0))
        sway = sways[min(i, len(sways) - 1)]
        base = pose.turns["pelvis"] if i == 0 else pose.turns["tail%d" % i]
        laid = body.get("tail_world")  # or each bone's own turn, for a tail laid along the ground
        pose.place("tail%d" % (i + 1), laid[i] if laid else base @ rot_x(-lift) @ rot_y(sway))
        i += 1
    for leg in LEGS:
        mark = "_" + leg[0]
        y, z, hoof_a, pastern_a, fold = feet[leg]
        limb = animal.LIMBS[leg[1]]
        solve_leg(pose, mark, limb, (y, z, hoof_a, pastern_a), fold, shift[0],
                  body.get("lift", {}).get(leg, 0.0), body.get("girdle", {}).get(leg))
        out = body.get("splay", {}).get(leg, 0.0)
        if out:  # the whole leg swung out from the body, about its shoulder or hip
            about(pose, [name + mark for name in limb["bones"]],
                  pose.heads[limb["bones"][1 if limb["girdle"] else 0] + mark], rot_y(out if leg[0] == "L" else -out))
    for name, (parent, _, _) in bones.items():
        if name not in pose.turns:
            turned = body.get("turns", {}).get(name)
            pose.place(name, None if turned is None else pose.turns[parent] @ turned)
    if body.get("roll") or body.get("drop"):  # the whole animal rolled onto its side and let down
        middle = np.array((0.0, 0.0, animal.PIVOT[2]))
        about(pose, list(bones), middle, rot_y(body.get("roll", 0.0)))
        for name in bones:
            pose.heads[name] = pose.heads[name] - (0, 0, body.get("drop", 0.0))
    if body.get("prop"):  # lying, the forehand resting higher than the hips
        about(pose, list(bones), (0.0, 1.5 * animal.LIMBS["H"]["joints"]["hip"][1], 0.0), rot_x(body["prop"]))
    return pose


def about(pose, names, centre, turn_by):
    """Turns the named bones together about a point."""
    centre = np.array(centre, float)
    for name in names:
        pose.turns[name] = turn_by @ pose.turns[name]
        pose.heads[name] = centre + turn_by @ (pose.heads[name] - centre)


# ---- gaits -------------------------------------------------------------------------------------

def clear_ground(y, z, hoof_a, foot):
    """Lifts a turned foot so that neither its toe nor its heel goes under the ground."""
    low = min(turn(hoof_a, (end, 0.0))[1] for end in (foot["toe"], foot["heel"]))
    return y, z + max(0.0, -low) if z < foot["clear"] else z


def step_cycle(u, duty, travel, mid, lift, fold, hoof_flick, pastern_flick, shape, give=0.0):
    """A foot at phase u of its own stride: down and moving back evenly for `duty`, then swung on.
    Returns (y, z, hoof turn, pastern turn, fold)."""
    u %= 1.0
    if u < duty:
        s = u / duty
        y = mid + travel * (0.5 - s)
        return (y, 0.0, 0.0, give * math.sin(math.pi * s), 0.0)
    s = (u - duty) / (1 - duty)
    slope = -travel * (1 - duty) / duty  # leaves and lands at the ground's own speed
    h00, h10 = 2 * s ** 3 - 3 * s ** 2 + 1, s ** 3 - 2 * s ** 2 + s
    h01, h11 = -2 * s ** 3 + 3 * s ** 2, s ** 3 - s ** 2
    y = mid + h00 * (-travel / 2) + h10 * slope + h01 * (travel / 2) + h11 * slope
    z = lift * math.sin(math.pi * s ** 0.8) ** 1.4
    hoof = -hoof_flick * math.sin(math.pi * min(1.0, s * 1.25)) ** 1.5
    pastern = -pastern_flick * math.sin(math.pi * min(1.0, s * 1.2)) ** 2
    bend = fold * math.sin(math.pi * min(1.0, s * 1.12)) ** 2
    y, z = clear_ground(y, z, hoof + pastern * 0.0, shape)
    return (y, z, hoof + pastern, pastern, bend)


def bake(rig, bones, name, seconds, pose_at, every=1, once=False):
    """Keys a clip that loops: the last frame is the first again, unless it plays `once`. every: frames
    from one key to the next, for slow clips that need not be posed on every frame."""
    frames = max(2, int(round(seconds * FPS)))
    action = bpy.data.actions.new(name)
    rig.animation_data_create()
    rig.animation_data.action = action
    rest = {n: np.array(rig.data.bones[n].matrix_local) for n in bones}
    before = {}
    worst = 0.0
    keyed = sorted(set(range(0, frames, every)) | {frames})
    values = {}
    for frame in keyed:
        pose = pose_at((frame if once else frame % frames) / frames)
        worst = max(worst, pose.clamped)
        world = {}
        for n, (parent, _, _) in bones.items():
            m = np.eye(4)
            m[:3, :3] = pose.turns[n] @ rest[n][:3, :3]
            m[:3, 3] = pose.heads[n]
            world[n] = m
            if parent:
                local = np.linalg.inv(rest[parent]) @ rest[n]
                basis = np.linalg.inv(local) @ np.linalg.inv(world[parent]) @ m
            else:
                basis = np.linalg.inv(rest[n]) @ m
            basis = Matrix(basis.tolist())
            quat = basis.to_quaternion()
            if n in before:
                quat.make_compatible(before[n])
            before[n] = quat
            at = basis.to_translation()
            values.setdefault(n, []).append((tuple(at), tuple(quat)))
            if frame == 0:  # makes the curves; their other keys are added all at once below
                bone = rig.pose.bones[n]
                bone.location = at
                bone.rotation_quaternion = quat
                bone.keyframe_insert("location", frame=0)
                bone.keyframe_insert("rotation_quaternion", frame=0)
    for curve in action.layers[0].strips[0].channelbags[0].fcurves:
        n = curve.data_path.split('"')[1]
        which = 0 if curve.data_path.endswith("location") else 1
        curve.keyframe_points.add(len(keyed) - 1)
        co = np.array([(frame, values[n][i][which][curve.array_index]) for i, frame in enumerate(keyed)], np.float32)
        curve.keyframe_points.foreach_set("co", co.ravel())
        curve.keyframe_points.foreach_set("interpolation", np.ones(len(keyed), np.int32))  # linear
        curve.update()
    track = rig.animation_data.nla_tracks.new()
    track.name = name
    track.strips.new(name, 0, action)
    rig.animation_data.action = None
    for bone in rig.pose.bones:
        bone.matrix_basis = Matrix.Identity(4)
    return {"seconds": frames / FPS, "frames": frames, "slide_given": round(worst, 3)}
