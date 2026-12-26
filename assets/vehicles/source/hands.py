"""Builds the driver's hands and forearms for the inside view: assets/vehicles/cabins/hands.glb.

    blender --background --factory-startup --python assets/vehicles/source/hands.py [-- <folder of man.glb>]

The skin and its finger bones are those of the game's people (assets/people, MakeHuman, CC0), cut at
the elbow. Hand and forearm are one skin, which the game bends at the wrist: how far a point goes with
the hand stands in its second texture coordinate. The fingers are closed round the steering wheel's rim here, once, by turning the finger
joints until they lie on it. Frames as the game places them: a hand has its origin on the rim's
middle line, +X outward, +Y up the rim at three o'clock, +Z to the driver; a forearm runs from its
elbow along -Z.
"""
import json
import math
import os
import random
import sys

import bpy
from mathutils import Matrix
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.dont_write_bytecode = True

import cabins  # noqa: E402
import kit  # noqa: E402
from cabins import Part, RIM, V  # noqa: E402

PEOPLE = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else os.path.join(HERE, "..", "..", "people")
BODIES = ("man", "woman")
FINGERS = ("Index", "Middle", "Ring", "Little")
JOINTS = ("Proximal", "Intermediate", "Distal")
THUMB = ("ThumbMetacarpal", "ThumbProximal", "ThumbDistal")
SWING = math.radians(-50)  # the knuckles to the outer side, the wrist back towards the driver
CLOSED = RIM + 0.0085  # the middle of a finger from the middle of the rim
FORE = 0.31  # elbow to wrist, as the cabin's table has it
PAST = 0.016  # how far into the hand the forearm's end reaches


def read(path):
    """(verts, normals unused, [(corner indices, uvs)], [{bone: weight}], {bone: (head, tail)})"""
    for group in (bpy.data.objects, bpy.data.meshes, bpy.data.armatures, bpy.data.materials):
        for item in list(group):
            group.remove(item)
    bpy.ops.import_scene.gltf(filepath=path)
    skin = bpy.data.objects["Skin"]
    rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    names = [g.name for g in skin.vertex_groups]
    verts = [V(*(skin.matrix_world @ v.co)) for v in skin.data.vertices]
    weights = []
    for v in skin.data.vertices:
        total = sum(g.weight for g in v.groups) or 1.0
        weights.append({names[g.group]: g.weight / total for g in v.groups if g.weight > 0.0})
    uv = skin.data.uv_layers.active.data
    faces = [(list(p.vertices), [tuple(uv[i].uv) for i in p.loop_indices]) for p in skin.data.polygons]
    bones = {b.name: (V(*(rig.matrix_world @ b.head_local)), V(*(rig.matrix_world @ b.tail_local))) for b in rig.data.bones}
    return verts, faces, weights, bones


def about(point, rotation):
    return Matrix.Translation(point) @ rotation.to_4x4() @ Matrix.Translation(-point)


def chain(bones, names, turns):
    """The matrices of a finger's bones, each turned about its own head, carried by the one before."""
    out, carried = {}, Matrix.Identity(4)
    for name, turn in zip(names, turns):
        carried = carried @ about(bones[name][0], turn)
        out[name] = carried
    return out


def joints(bones, names, matrices):
    points = [matrices[n] @ bones[n][0] for n in names]
    points.append(matrices[names[-1]] @ bones[names[-1]][1])
    return points


def off_axis(p, centre):
    """From the rim's middle line, which runs along the bind pose's Y."""
    return math.hypot(p.x - centre.x, p.z - centre.z)


def close_finger(bones, finger, centre):
    names = ["Right" + finger + j for j in JOINTS]
    angles = [0.0, 0.0, 0.0]
    for k in range(3):
        def miss(deg):
            trial = angles[:k] + [deg] + [deg] * (2 - k)
            pts = joints(bones, names, chain(bones, names, [Matrix.Rotation(math.radians(a), 3, "Y") for a in trial]))
            seg = [(pts[k] + pts[k + 1]) / 2, pts[k + 1]]
            return sum((off_axis(p, centre) - CLOSED) ** 2 for p in seg)
        angles[k] = min(range(0, 101, 2), key=miss)
    return chain(bones, names, [Matrix.Rotation(math.radians(a), 3, "Y") for a in angles])


def swung(p, back=False):
    """Bind pose offsets from the rim's middle to the hand's frame, or back."""
    a = -SWING if back else SWING
    return V(math.cos(a) * p.x - math.sin(a) * p.z, p.y, math.sin(a) * p.x + math.cos(a) * p.z)


def lay_thumb(bones, centre):
    """The thumb hooked round the near side of the rim, its tip over the inner edge."""
    names = ["Right" + n for n in THUMB]
    head = bones[names[0]][0]
    a = math.radians(158)
    goal = centre + swung(V(math.cos(a) * (CLOSED + 0.002), 0.0, math.sin(a) * (CLOSED + 0.002)), True)
    goal.y = head.y + 0.024
    rng = random.Random(4)

    def turns(q):
        return [Matrix.Rotation(q[0], 3, "X") @ Matrix.Rotation(q[1], 3, "Y") @ Matrix.Rotation(q[2], 3, "Z"),
                Matrix.Rotation(q[3], 3, "Y") @ Matrix.Rotation(q[4], 3, "Z"),
                Matrix.Rotation(q[5], 3, "Y") @ Matrix.Rotation(q[6], 3, "Z")]

    def miss(q):
        pts = joints(bones, names, chain(bones, names, turns(q)))
        total = (pts[3] - goal).length_squared * 4.0
        for p in (pts[2], (pts[2] + pts[3]) / 2):
            total += (off_axis(p, centre) - CLOSED - 0.003) ** 2
        # neither joint rises over the tip: the thumb goes round the rim, it does not point up
        for p in pts[1:3]:
            total += max(0.0, p.y - goal.y) ** 2 * 3.0
        return total + sum(v * v for v in q) * 0.00002

    best = [0.0] * 7
    score = miss(best)
    for step in range(6000):
        size = 0.5 * (1.0 - step / 6000) + 0.02
        trial = [max(-m, min(m, v + rng.gauss(0.0, size) * (rng.random() < 0.4))) for v, m in zip(best, (0.95,) * 3 + (1.25,) * 4)]
        s = miss(trial)
        if s < score:
            best, score = trial, s
    for p in joints(bones, names, chain(bones, names, turns(best))):
        q = swung(p - centre)
        print("BUILT thumb x %.3f y %.3f z %.3f off %.3f" % (q.x, q.y, q.z, off_axis(p, centre)))
    q = swung(goal - centre)
    print("BUILT thumb goal %.3f %.3f %.3f turns %s" % (q.x, q.y, q.z, [round(v, 2) for v in best]))
    return chain(bones, names, turns(best))


def dominant(weight):
    return max(weight, key=weight.get)


def cut(faces, keep, verts, weights, place, mat="skin:skin"):
    """The faces of which a corner passes `keep`, their points moved by `place(index)`, which also draws
    those beyond the cut back onto it, so that the edge is even."""
    out, index = Part(), {}
    for ids, uvs in faces:
        if not any(keep(i) for i in ids):
            continue
        for i in ids:
            if i not in index:
                index[i] = out.v(place(i))
        out.faces.append(([index[i] for i in ids], mat, uvs))
    return out


def mush(rest, moved, faces, strength, rounds=14):
    """The moved skin with its folds ironed out: both skins are smoothed alike, and what the smoothing
    took from the one at rest is given back to the moved one. strength(i) from 0 to 1 says where."""
    weld, own = {}, []
    for p in rest:
        own.append(weld.setdefault((round(p.x, 5), round(p.y, 5), round(p.z, 5)), len(weld)))
    n = len(weld)
    first = [None] * n
    for i, k in enumerate(own):
        first[k] = i if first[k] is None else first[k]
    corners = [[own[i] for i in ids] for ids in faces]
    near = [set() for _ in range(n)]
    for ids in corners:
        for a, b in zip(ids, ids[1:] + ids[:1]):
            if a != b:
                near[a].add(b)
                near[b].add(a)
    near = [sorted(k) for k in near]

    def smooth(values):
        for _ in range(rounds):
            values = [values[k].lerp(sum((values[j] for j in near[k]), V(0, 0, 0)) / len(near[k]), 0.5) if near[k] else values[k] for k in range(n)]
        return values

    def axes(points):
        up = [V(0, 0, 0) for _ in range(n)]
        for ids in corners:
            normal = (points[ids[1]] - points[ids[0]]).cross(points[ids[2]] - points[ids[0]])
            for k in ids:
                up[k] += normal
        out = []
        for k in range(n):
            z = up[k].normalized()
            x = points[near[k][0]] - points[k] if near[k] else V(1, 0, 0)
            x = (x - z * x.dot(z)).normalized()
            out.append(Matrix((x, z.cross(x), z)).transposed())
        return out

    a, b = [rest[i] for i in first], [moved[i] for i in first]
    even_a, even_b = smooth(a), smooth(b)
    from_, to = axes(even_a), axes(even_b)
    much = [0.0] * n
    for i, k in enumerate(own):
        much[k] = max(much[k], strength(i))
    for _ in range(6):
        much = [(much[k] + sum(much[j] for j in near[k]) / len(near[k])) / 2 if near[k] else much[k] for k in range(n)]
    new = [b[k].lerp(even_b[k] + to[k] @ (from_[k].transposed() @ (a[k] - even_a[k])), min(1.0, much[k])) for k in range(n)]
    return [new[k] for k in own]


def oval(m, centre, wide, deep, thick, mat, around=28, sides=6):
    loops = []
    for i in range(around):
        a = 2 * math.pi * i / around
        out = V(math.cos(a), math.sin(a), 0)
        at = centre + V(out.x * wide, out.y * deep, 0)
        loops.append([m.v(at + out * thick * math.cos(b) + V(0, 0, thick * math.sin(b)))
                      for b in (2 * math.pi * k / sides for k in range(sides))])
    for i in range(around):
        a, b = loops[i], loops[(i + 1) % around]
        for k in range(sides):
            ids = [a[k], a[(k + 1) % sides], b[(k + 1) % sides], b[k]]
            mid = sum((m.verts[j] for j in ids), V(0, 0, 0)) / 4
            m.face(ids, mat, cabins.none, out=mid - centre)


# The bracelet in the colours of Kenya's flag, as the Maasai weave it: a solid band 19 mm wide of tiny
# glass beads, their rows running round the wrist. The flag's stripes stand 6:1:6:1:6, here in rows of
# beads 3:1:3:1:3, with the white shield and its two crossed spears in the middle.
BEAD = 0.00175
STRIPES = "KKKWRRRWGGG"
SHIELD = ("W.........W",
          ".W..WWW..W.",
          "..WWWRWWW..",
          "...WRRRW...",
          "...WKRKW...",
          "...WKWKW...",
          "...WKRKW...",
          "...WRRRW...",
          "..WWWRWWW..",
          ".W..WWW..W.",
          "W.........W")
GLASS = {"K": "bead_black", "W": "bead_white", "R": "bead_red", "G": "bead_green"}


def flag_bracelet(band, surface_at):
    """surface_at(angle, along the arm, lift) is a point over the skin; the shield lies on the back of the
    wrist, turned a little to the driver's eye, and black, the top of the flag, towards the hand."""
    rows = len(STRIPES)
    fine = 180
    # how far the skin is from the arm's middle, evened out: a woven band spans the hollows
    along = [(r - (rows - 1) / 2) * BEAD for r in range(rows)]
    middle = sum((surface_at(2 * math.pi * k / fine, 0.0, 0.0) for k in range(fine)), V(0, 0, 0)) / fine
    reach = []
    for dz in along:
        line = [(surface_at(2 * math.pi * k / fine, dz, 0.0) - middle).xy.length for k in range(fine)]
        reach.append([max(line[(k + d) % fine] for d in range(-5, 6)) for k in range(fine)])
    reach = [[sum(line[(k + d) % fine] for d in range(-5, 6)) / 11 for k in range(fine)] for line in reach]

    def at(row, angle, lift):
        k = (angle / (2 * math.pi) * fine) % fine
        low = int(k) % fine
        r = reach[row][low] + (reach[row][(low + 1) % fine] - reach[row][low]) * (k - int(k)) + lift
        # the points the skin was measured at lie round its own middle line, not quite round this one
        base = surface_at(angle, 0.0, 0.0) - middle
        a = math.atan2(base.y, base.x)
        return V(middle.x + math.cos(a) * r, middle.y + math.sin(a) * r, middle.z + along[row])

    # the thread and the cloth behind the beads: one closed strap
    loops = []
    for k in range(60):
        a = 2 * math.pi * k / 60
        top = [at(r, a, 0.0007) for r in (0, 3, 7, rows - 1)]
        low = [at(r, a, -0.0008) for r in (rows - 1, 0)]
        loops.append([band.v(p) for p in top + low])
    for k in range(60):
        one, two = loops[k], loops[(k + 1) % 60]
        for c in range(6):
            ids = [one[c], one[(c + 1) % 6], two[(c + 1) % 6], two[c]]
            centre = sum((band.verts[i] for i in one + two), V(0, 0, 0)) / 12
            band.face(ids, cabins.soft("black"), cabins.none, out=sum((band.verts[i] for i in ids), V(0, 0, 0)) / 4 - centre)
    # equal steps round the wrist, one bead to each
    path = [at(rows // 2, 2 * math.pi * k / 720, 0.001) for k in range(721)]
    gone = [0.0]
    for p, q in zip(path, path[1:]):
        gone.append(gone[-1] + (q - p).length)
    count = round(gone[-1] / (BEAD * 1.03))
    angles, k = [], 0
    for c in range(count):
        want = gone[-1] * c / count
        while gone[k + 1] < want:
            k += 1
        angles.append(2 * math.pi * (k + (want - gone[k]) / (gone[k + 1] - gone[k])) / 720)
    front = min(range(count), key=lambda c: abs(angles[c] - math.radians(122)))
    rng = random.Random(8)
    wide = len(SHIELD[0])
    for c, angle in enumerate(angles):
        for r in range(rows):
            key = STRIPES[r]
            col = c - front + wide // 2
            if 0 <= col < wide and SHIELD[r][col] != ".":
                key = SHIELD[r][col]
            foot, tip = at(r, angle, 0.0003), at(r, angle, 0.0013)
            up = (tip - foot).normalized()
            side_ = V(0, 0, 1).cross(up).normalized()
            size = BEAD * 0.5 * rng.uniform(0.95, 1.04)
            # what shows of a bead: from its waist up to the crown
            rings_ = [[band.v(foot + up * (h * size) + (side_ * math.cos(b) + V(0, 0, 1) * math.sin(b)) * (w * size))
                       for b in (2 * math.pi * n / 6 for n in range(6))] for h, w in ((0.0, 0.92), (0.75, 1.0), (1.45, 0.62))]
            colour = cabins.gloss(GLASS[key])
            for one, two in zip(rings_, rings_[1:]):
                for n in range(6):
                    ids = [one[n], one[(n + 1) % 6], two[(n + 1) % 6], two[n]]
                    band.face(ids, colour, cabins.none, out=sum((band.verts[i] for i in ids), V(0, 0, 0)) / 4 - foot - up * size * 0.7)
            band.face(rings_[-1], colour, cabins.none, out=up)
    print("BUILT bracelet: %d beads round, %d rows, %.1f mm wide" % (count, rows, rows * BEAD * 1000))


def hand_and_arm(path):
    verts, faces, weights, bones = read(path)
    wrist = bones["RightHand"][0]
    knuckle = bones["RightMiddleProximal"][0]
    elbow = bones["RightLowerArm"][0]
    centre = V(knuckle.x - 0.004, (bones["RightIndexProximal"][0].y + bones["RightRingProximal"][0].y) / 2,
               knuckle.z - CLOSED - 0.001)
    moves = {}
    for finger in FINGERS:
        moves.update(close_finger(bones, finger, centre))
    moves.update(lay_thumb(bones, centre))

    back = elbow.x + 0.015  # where the skin ends, inside the sleeve

    def still(i):
        p = verts[i].copy()
        p.x = max(p.x, back)
        return p

    source = []

    def posed(i):
        source.append(i)
        p = still(i)
        q = V(0, 0, 0)
        for bone, w in weights[i].items():
            q += (moves[bone] @ p if bone in moves else p) * w
        # the skin of the wrist stays where it is, however far the thumb goes
        q = p.lerp(q, cabins.ease((p.x - wrist.x) / 0.034))
        return swung(q - centre)

    def of_hand(i):
        return dominant(weights[i]).startswith("Right") and verts[i].x > back

    hand = cut(faces, of_hand, verts, weights, posed)
    # the ball of the thumb is folded by so wide a turn of its bones
    hand.verts = mush([swung(still(i) - centre) for i in source], hand.verts, [f[0] for f in hand.faces],
                      lambda k: min(1.0, 2.5 * sum(w for bone, w in weights[source[k]].items() if "Thumb" in bone)))
    # 1 goes with the hand, 0 with the forearm
    blend = [cabins.ease((verts[i].x - wrist.x + 0.028) / 0.056) for i in source]
    # the forearm: along -Z from the elbow, its end a little inside the hand
    stretch = FORE / (wrist.x - elbow.x)

    lean = (wrist - elbow) / (wrist.x - elbow.x)

    def to_fore(p):
        """From the body to the forearm's own frame: the elbow at its origin, the wrist straight ahead."""
        p = p - elbow
        return V(-(p.y - lean.y * p.x), p.z - lean.z * p.x, -p.x * stretch)

    def along(i):
        p = verts[i].copy()
        p.x = min(max(p.x, elbow.x + 0.015), wrist.x + PAST)
        return to_fore(p)

    def of_arm(i):
        d = dominant(weights[i])
        side = d.startswith("Right") and verts[i].x < wrist.x + PAST
        return side and (d in ("RightLowerArm", "RightUpperArm", "RightHand")) and verts[i].x > elbow.x + 0.015

    bare = cut(faces, of_arm, verts, weights, along)  # to measure on; the skin that shows is the hand's
    fore = Part()
    # a sleeve rolled up to below the elbow
    far = [p for p in bare.verts if -0.10 < p.z < -0.07]
    radius = max(math.hypot(p.x - 0.0, p.y) for p in far) + 0.009
    mid = V(sum(p.x for p in far) / len(far), sum(p.y for p in far) / len(far), 0)
    print("BUILT sleeve radius %.4f" % radius)
    cabins.cloth(fore, mid, 0.012, -0.085, lambda t: radius + 0.002 - 0.001 * t, "sleeve", lambda t: 0.0026 * (1 - 0.6 * t), rows=20)
    # turned up twice, the edge of each turn rolled
    for z, r, thick in ((-0.060, radius + 0.0015, 0.0052), (-0.071, radius + 0.0022, 0.0062), (-0.083, radius + 0.0016, 0.0056)):
        cabins.ring(fore, tuple(mid + V(0, 0, z)), r, thick, cabins.soft("cuff"), around=36, sides=10)
    # a band where hand and forearm meet: a watch on one wrist, the flag bracelet on the other
    # up the arm from the joint, clear of where the hand overlaps it, and lying on the skin itself
    z = -FORE + 0.040
    near = [p for p in bare.verts if abs(p.z - z) < 0.02]
    mid = V(sum(p.x for p in near) / len(near), sum(p.y for p in near) / len(near), z)
    skin = BVHTree.FromPolygons(bare.verts, [f[0] for f in bare.faces])

    def surface_at(a, dz, lift):
        out = V(math.cos(a), math.sin(a), 0)
        from_ = mid + V(0, 0, dz)
        hit = skin.ray_cast(from_ + out * 0.12, -out)[0]
        return (hit if hit else from_ + out * 0.028) + out * lift

    bands = {}
    for side in ("R", "L"):
        band = Part()
        # worked out for the right arm; the left one is mirrored afterwards
        if side == "L":
            around = 40
            # a strap of one piece: (along the arm, out from the skin)
            section = ((-0.009, -0.001), (-0.009, 0.0022), (-0.006, 0.0032), (0.006, 0.0032), (0.009, 0.0022), (0.009, -0.001))
            loops = [[band.v(surface_at(2 * math.pi * i / around, dz, lift)) for dz, lift in section] for i in range(around)]
            for i in range(around):
                a, b = loops[i], loops[(i + 1) % around]
                for k in range(len(section)):
                    ids = [a[k], a[(k + 1) % len(section)], b[(k + 1) % len(section)], b[k]]
                    middle = sum((band.verts[j] for j in ids), V(0, 0, 0)) / 4
                    band.face(ids, cabins.soft("rubber"), cabins.none, out=middle - (mid + V(0, 0, middle.z - mid.z)))
            face = surface_at(math.pi / 2, 0.0, 0.0050)
            cabins.slab(band, face, 0.034, 0.034, 0.008, 0.016, cabins.gloss("alloy"), cabins.rx(-math.pi / 2), 4)
            cabins.slab(band, face + V(0, 0.0045, 0), 0.027, 0.027, 0.002, 0.0132, cabins.gloss("piano"), cabins.rx(-math.pi / 2), 4)
        else:
            flag_bracelet(band, surface_at)
        bands[side] = band
    at = swung(wrist + V(PAST, 0, 0) - centre)
    # the forearm's frame as seen from the hand's while both are at rest: its rows and its origin
    origin = to_fore(swung(V(0, 0, 0), True) + centre)
    ways = [to_fore(swung(way, True) + centre) - origin for way in (V(1, 0, 0), V(0, 1, 0), V(0, 0, 1))]
    bind = [[round(v, 5) for v in way] for way in ways + [origin]]
    joint = [round(v, 4) for v in swung(wrist - centre)]
    return hand, fore, at, bands, blend, bind, joint


def main():
    kit.TINY = 1e-10
    path = os.path.join(cabins.OUT, "hands.glb")
    made, wrists, binds, middles = [], {}, {}, {}
    for body in BODIES:
        hand, fore, at, bands, blend, binds[body], middles[body] = hand_and_arm(os.path.join(PEOPLE, body + ".glb"))
        made.append((body, hand, fore, bands, blend))
        wrists[body] = [round(v, 4) for v in at]
    cabins.clear()
    for body, hand, fore, bands, blend in made:
        for side, turn in (("R", lambda p: p), ("L", cabins.mirrored)):
            cabins.to_object("%sHand%s" % (body.title(), side), turn(hand), None, cabins.SALOON, ao=0.0, blend=blend)
            arm = Part()
            arm.put(fore)
            arm.put(bands[side])
            cabins.to_object("%sFore%s" % (body.title(), side), turn(arm), None, cabins.SALOON, ao=0.0)
        print("BUILT hands %s: hand %d, forearm %d triangles, wrist %s" % (body, hand.triangles(), fore.triangles(), wrists[body]))
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_materials="EXPORT", export_animations=False,
                              export_yup=True, export_tangents=False, export_normals=True, export_texcoords=True,
                              export_vertex_color="ACTIVE", export_active_vertex_color_when_no_material=True)
    with open(os.path.join(cabins.OUT, "hands.json"), "w", newline="\n") as handle:
        json.dump({"wrist": wrists, "joint": middles, "bind": binds}, handle, indent=1)
    print("BUILT %s %d bytes" % (path, os.path.getsize(path)))


main()
