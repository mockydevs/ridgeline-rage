"""What a boda boda's model must get right before it is judged by eye: nothing floats, the wheels
and the fork turn free, the sizes are those of the class, no surface is inside out, and the triangles
are within budget.

    blender --background --factory-startup --python assets/boda/source/checks.py -- a b c
"""
import math
import os
import sys

from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bikes  # noqa: E402
import extras  # noqa: E402
import kit  # noqa: E402
import people  # noqa: E402

TOUCH = 0.002
# the motorcycle alone; with two people of 9000 and 1800 this keeps every look within the game's
# 45000 and 9000
NEAR_BUDGET, MID_BUDGET, FAR_BUDGET = 25000, 5000, 1200
PERSON_BUDGET, PERSON_MID_BUDGET, LOAD_BUDGET = 9000, 1800, 2000
# the class: wheelbase, length, seat height, tank length, handlebar height, rake in degrees
CLASS = {"a": (1.285, 2.016, 0.80, 0.50, 1.045, 26.5), "b": (1.29, 2.03, 0.81, 0.50, 1.045, 26.5),
         "c": (1.285, 2.016, 0.80, 0.50, 1.045, 26.5)}
STEERED = ("fork", "handlebar", "mirrors", "headlamp", "front_guard", "front_indicators", "instruments", "front_stays")


class Piece:
    def __init__(self, name, verts, faces):
        self.name = name
        used = sorted({i for f in faces for i in f})
        index = {old: new for new, old in enumerate(used)}
        self.verts = [verts[i] for i in used]
        self.faces = [[index[i] for i in f] for f in faces]
        self.tree = BVHTree.FromPolygons(self.verts, self.faces)
        self.low = Vector([min(v[k] for v in self.verts) for k in range(3)])
        self.high = Vector([max(v[k] for v in self.verts) for k in range(3)])

    def near(self, other):
        return all(self.low[k] <= other.high[k] + TOUCH and other.low[k] <= self.high[k] + TOUCH for k in range(3))

    def touches(self, other):
        if not self.near(other):
            return False
        if self.tree.overlap(other.tree):
            return True
        for a, b in ((self, other), (other, self)):
            if any(b.tree.find_nearest(v, TOUCH)[0] is not None for v in a.verts):
                return True
        return False

    def centre(self):
        return "(%.2f %.2f %.2f)" % tuple((self.low + self.high) / 2)


def pieces(part, default="?"):
    """The separate shells of a part, each with the name of what made it."""
    weld, ids = {}, []
    for v in part.verts:
        ids.append(weld.setdefault((round(v.x, 4), round(v.y, 4), round(v.z, 4)), len(weld)))
    parent = list(range(len(weld)))

    def find(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i

    for f in part.faces:
        for i in f[0][1:]:
            parent[find(ids[i])] = find(ids[f[0][0]])
    marks = getattr(part, "marks", [])
    groups = {}
    for k, f in enumerate(part.faces):
        name = default
        for label, first in marks:
            if k >= first:
                name = label
        groups.setdefault((find(ids[f[0][0]]), name), []).append(f[0])
    return [Piece(name, part.verts, faces) for (_, name), faces in groups.items()]


def floating(all_pieces):
    """Groups of pieces that are further than 2 mm from the rest."""
    parent = list(range(len(all_pieces)))

    def find(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i

    for i, a in enumerate(all_pieces):
        for j in range(i + 1, len(all_pieces)):
            if find(i) != find(j) and a.touches(all_pieces[j]):
                parent[find(i)] = find(j)
    found = {}
    for i, piece in enumerate(all_pieces):
        found.setdefault(find(i), []).append(piece)
    out = []
    for loose in sorted(found.values(), key=len, reverse=True)[1:]:
        names = sorted({p.name for p in loose})
        out.append("floating: %d piece(s) of %s at %s" % (len(loose), "+".join(names), loose[0].centre()))
    return sorted(out)


def samples(piece, step=0.012):
    """Points over a piece's surface, close enough together that nothing slips between them."""
    for f in piece.faces:
        for k in range(1, len(f) - 1):
            a, b, c = piece.verts[f[0]], piece.verts[f[k]], piece.verts[f[k + 1]]
            n = max(1, min(40, int(max((b - a).length, (c - a).length, (c - b).length) / step) + 1))
            for i in range(n + 1):
                for j in range(n + 1 - i):
                    yield a + (b - a) * (i / n) + (c - a) * (j / n)


def wheel_room(kind, body_pieces):
    """Nothing but the wheel itself may be where the tyre and spokes sweep round."""
    out = []
    for label, axle, half in (("front", bikes.AXLE_F[kind], 0.036), ("rear", bikes.AXLE_R[kind], 0.045)):
        radius = axle.y
        hit = {}
        for piece in body_pieces:
            if piece.low.z > axle.z + radius or piece.high.z < axle.z - radius or piece.low.y > axle.y + radius + 0.01:
                continue
            for p in samples(piece):
                if abs(p.x) < half + 0.004:
                    r = math.hypot(p.y - axle.y, p.z - axle.z)
                    if 0.092 < r < radius + 0.008:
                        hit[piece.name] = "(%.2f %.2f %.2f)" % tuple(p)
                        break
        out += ["%s wheel fouled by %s at %s" % (label, name, at) for name, at in sorted(hit.items())]
    return out


def full_lock(kind, body_pieces, front_wheel, degrees=36.0):
    """Turns everything steered to either stop and looks for what it would strike."""
    low = Vector((0, 0.76, bikes.fork_z(kind, 0.76) + 0.045))
    high = Vector((0, 0.95, bikes.fork_z(kind, 0.95) + 0.045))
    axis = (high - low).normalized()
    fixed = [p for p in body_pieces if p.name not in STEERED and p.name != "cables"]
    moving = [p for p in body_pieces if p.name in STEERED]
    moving += [Piece("front_wheel", [v + bikes.AXLE_F[kind] for v in p.verts], p.faces) for p in front_wheel]
    best = {}
    for turn in (-degrees, degrees):
        m = Matrix.Translation(low) @ Matrix.Rotation(math.radians(turn), 4, axis) @ Matrix.Translation(-low)
        for piece in moving:
            verts = [m @ v for v in piece.verts]
            tree = BVHTree.FromPolygons(verts, piece.faces)
            for other in fixed:
                if (piece.name, other.name) in best:
                    continue
                for _, i in tree.overlap(other.tree):
                    at = sum((other.verts[k] for k in other.faces[i]), Vector()) / len(other.faces[i])
                    d = at - low
                    if (d - axis * d.dot(axis)).length > 0.075:
                        best[(piece.name, other.name)] = "at full lock %s strikes %s near (%.2f %.2f %.2f)" % (
                            (piece.name, other.name) + tuple(at))
                        break
    return sorted(best.values())


def inside_out(all_pieces):
    """Shells whose faces disagree with their neighbours, or closed ones turned inside out."""
    out = {}
    for piece in all_pieces:
        edges, volume = {}, 0.0
        for f in piece.faces:
            pts = [piece.verts[i] for i in f]
            for k in range(1, len(pts) - 1):
                volume += pts[0].dot(pts[k].cross(pts[k + 1])) / 6.0
            for a, b in zip(f, f[1:] + f[:1]):
                edges[(a, b)] = edges.get((a, b), 0) + 1
        clash = sum(1 for n in edges.values() if n > 1)
        closed = all((b, a) in edges for a, b in edges)
        if clash > len(piece.faces) * 0.05:
            out.setdefault((piece.name, "faces wound against each other"), piece)
        elif closed and volume < -2e-7:
            out.setdefault((piece.name, "inside out"), piece)
    return ["normals: %s %s at %s" % (name, what, p.centre()) for (name, what), p in sorted(out.items())]


def sizes(kind, body, seat, front, rear):
    wheelbase, length, seat_height, tank, bar, rake = CLASS[kind]
    z = [v.z for v in body.verts] + [v.z + bikes.AXLE_F[kind].z for v in front.verts] \
        + [v.z + bikes.AXLE_R[kind].z for v in rear.verts]
    seat_top = max(v.y for v in seat.verts if abs(v.z - 0.085) < 0.05 and abs(v.x) < 0.04)
    tank_z = [v.z for p in pieces(body) if p.name == "tank" for v in p.verts] or [0.0]
    found = [("wheelbase", bikes.AXLE_R[kind].z - bikes.AXLE_F[kind].z, wheelbase, 0.02),
             ("length", max(z) - min(z), length, 0.02),
             ("seat height", seat_top, seat_height, 0.02),
             ("tank length", max(tank_z) - min(tank_z), tank, 0.08),
             ("handlebar height", bikes.GRIP.y, bar, 0.03),
             ("rake", math.degrees(math.atan2(bikes.fork_z(kind, 0.9) - bikes.fork_z(kind, 0.4), 0.5)), rake, 0.06),
             ("front tyre radius", max(math.hypot(v.y, v.z) for v in front.verts), 0.288, 0.02),
             ("rear tyre radius", max(math.hypot(v.y, v.z) for v in rear.verts), 0.298, 0.04)]
    return ["size: %s %.3f, class %.3f" % (name, have, want) for name, have, want, give in found
            if abs(have - want) > want * give]


def model(kind, lod=0):
    body = bikes.body(kind, lod)
    seat = kit.Part(lod)
    bikes.seat(seat, kind)
    front, rear = bikes.wheel(kind, True, lod), bikes.wheel(kind, False, lod)
    guard = kit.Part(lod)
    if kind != "c":
        bikes.leg_guard(guard)
    return body, seat, front, rear, guard


def ground(kind):
    """Both tyres touch y = 0 at every level of detail, the side stand reaches it, nothing else goes
    under it, and the wheels turn about the hubs the game is told of."""
    out = []
    for lod in (0, 1, 2):
        for label, front, axle in (("front", True, bikes.AXLE_F[kind]), ("rear", False, bikes.AXLE_R[kind])):
            wheel = bikes.wheel(kind, front, lod)
            used = [wheel.verts[i] for f in wheel.faces for i in f[0]]
            low = axle.y + min(v.y for v in used)
            if abs(low) > 0.006:
                out.append("ground: %s tyre of level %d at %.3f" % (label, lod, low))
            off = math.hypot(max(v.y for v in used) + min(v.y for v in used),
                             max(v.z for v in used) + min(v.z for v in used)) / 2
            if off > 0.003:
                out.append("ground: %s wheel of level %d is %.3f m off its hub" % (label, lod, off))
    far = extras.far_bike(kind)
    for label, axle in (("front", bikes.AXLE_F[kind]), ("rear", bikes.AXLE_R[kind])):
        low = min(v.y for v in far.verts if abs(v.z - axle.z) < 0.03 and abs(v.x) < 0.06)
        if abs(low) > 0.006:
            out.append("ground: far %s tyre at %.3f" % (label, low))
    stand = kit.Part(0)
    bikes.side_stand(stand)
    lean = bikes.STAND_LEAN
    foot = min(v.x * math.sin(lean) + v.y * math.cos(lean) for v in stand.verts)
    if abs(foot) > 0.01:
        out.append("ground: leaning on its stand, the stand ends at %.3f" % foot)
    body, seat, _, _, guard = model(kind)
    low = min(v.y for part in (body, seat, guard, far) for v in part.verts)
    if low < -0.001:
        out.append("ground: something reaches %.3f m under it" % -low)
    return out


def check(kind):
    """Every fault found on one motorcycle, and its triangle counts."""
    body, seat, front, rear, guard = model(kind)
    body_pieces = pieces(body) + pieces(seat, "seat") + pieces(guard, "leg_guard")
    found = floating(body_pieces)
    for label, wheel in (("front", front), ("rear", rear)):
        found += ["%s wheel: %s" % (label, line) for line in floating(pieces(wheel, "wheel"))]
    found += wheel_room(kind, body_pieces)
    found += full_lock(kind, body_pieces, pieces(front, "wheel"))
    found += inside_out(body_pieces + pieces(front, "front_wheel") + pieces(rear, "rear_wheel"))
    found += sizes(kind, body, seat, front, rear)
    found += ground(kind)
    # with whichever seat is bigger, the plain one or the cover
    for part in (front, rear, guard):
        kit.cull(part)
    kit.cull(body, [seat])
    near = sum(p.triangles() for p in (body, front, rear, guard)) \
        + max(seat.triangles(), extras.cover(kind, 0).triangles())
    mid = model(kind, 1)
    kit.cull(mid[0], [mid[1]])
    for part in mid[2:]:
        kit.cull(part)
    middle = sum(p.triangles() for p in mid) - mid[1].triangles() \
        + max(mid[1].triangles(), extras.cover(kind, 1).triangles())
    far = extras.far_bike(kind).triangles()
    for name, have, most in (("near", near, NEAR_BUDGET), ("middle", middle, MID_BUDGET), ("far", far, FAR_BUDGET)):
        if have > most:
            found.append("budget: %s %d triangles, allowed %d" % (name, have, most))
    return found, {"near": near, "middle": middle, "far": far}


def check_people_and_loads():
    """The budgets of everything a motorcycle carries."""
    found, counts = [], {}
    for prefix, specs, passenger, poses in (("d", people.DRIVERS, False, ("ride", "wait", "sat")),
                                            ("p", people.PASSENGERS, True, ("pillion", "sat"))):
        for i, spec in enumerate(specs):
            for pose in poses:
                for lod, most in ((0, PERSON_BUDGET), (1, PERSON_MID_BUDGET)):
                    name = "%s%d_%s_%d" % (prefix, i, pose, lod)
                    figure = people.figure(spec, passenger, pose, lod)
                    low = min(figure.verts[k].y for f in figure.faces for k in f[0])
                    if low < -0.01 or (pose == "wait" and low > 0.01):
                        found.append("ground: %s soles at %.3f" % (name, low))
                    counts[name] = figure.triangles()
                    if counts[name] > most:
                        found.append("budget: %s %d triangles, allowed %d" % (name, counts[name], most))
    for load in extras.LOADS:
        counts[load] = kit.cull(extras.load(load, 0)).triangles()
        if counts[load] > LOAD_BUDGET:
            found.append("budget: load %s %d triangles, allowed %d" % (load, counts[load], LOAD_BUDGET))
    return found, counts


if __name__ == "__main__":
    for kind in (sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else "abc"):
        found, counts = check(kind)
        print("CHECK %s: %d fault(s), triangles %s" % (kind, len(found), counts))
        for line in found:
            print("CHECK %s:   %s" % (kind, line))
    found, counts = check_people_and_loads()
    print("CHECK people and loads: %d fault(s), triangles %s" % (len(found), counts))
    for line in found:
        print("CHECK people and loads:   %s" % line)
