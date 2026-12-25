"""Drivers and passengers: the everyday people of assets/people (folk.py), posed on the motorcycle
and thinned, with the waistcoats and jackets the riders wear cut for each of them and a helmet on."""
import math

import bmesh
import numpy as np
from mathutils import Matrix, Quaternion, Vector
from mathutils.bvhtree import BVHTree

import bikes
import folk
import shoes
import kit
from kit import HELMET, P_BOTTOM, P_HAIR, P_HELMET, P_SHOES, P_SKIN, P_TOP, PLAIN, SHIRT, SHOES, SKIN, HAIR, TROUSERS, VEST, Part

V = Vector
SIZE = 0.965  # the figures are tall for a boda's class: a helmet would reach over it

# who: a figure of folk.WEARS. head: a helmet ("open") or bare ("hair"). A driver wears a waistcoat
# or a jacket. lap: one hand rests on the thigh while he waits.
DRIVERS = [
    dict(who="man", head="open", wear="vest", feet="shoe_black"),
    dict(who="man2", head="open", wear="leather", lap=1, feet="boot_brown"),
    dict(who="man3", head="open", wear="vest", lap=1, feet="sandal"),
    dict(who="man_b", head="open", wear="padded", feet="boot_strap"),
    dict(who="man2_b", head="open", wear="vest", feet="shoe_brown"),
]
PASSENGERS = [
    dict(who="woman", head="open", wear="", hold="driver", feet="trainer_white"),
    dict(who="man3_b", head="hair", wear="", hold="carrier", feet="trainer_dark"),
    dict(who="woman3", head="hair", wear="", hold="driver", feet="trainer_blue"),
    dict(who="woman5", head="open", wear="", hold="driver", feet="trainer_white"),
    dict(who="man_b", head="hair", wear="", hold="carrier", feet="trainer_blue"),
]
# triangles of each thing near and in the middle distance
TRIANGLES = {0: dict(clothes=2350, head=1800, hands=1300, arms=360, shoes=520, hair=800),
             1: dict(clothes=480, head=240, hands=200, arms=60, shoes=130, hair=80)}
# how a picture is lit, sent to the game in the slot code
CLOTH, SKIN_KIND, SHOE, LEATHER, EYE, WAISTCOAT, HAIR_KIND = range(7)
# how far up from the seat a bone is: 0 at the hips and below, 1 at the head; the hands stay on what
# they hold
RISE = {"Spine": 0.18, "Chest": 0.40, "UpperChest": 0.62, "Neck": 0.85, "Head": 1.0, "LeftShoulder": 0.68,
        "RightShoulder": 0.68, "LeftUpperArm": 0.52, "RightUpperArm": 0.52, "LeftLowerArm": 0.24, "RightLowerArm": 0.24}


def close_holes(mesh):
    """Fills the little holes a suit has, or thinning leaves, which show as dark specks."""
    corner = {}
    for f, uvs in zip(mesh.faces, mesh.uvs):
        for i, uv in zip(f, uvs):
            corner.setdefault(i, uv)
    faces, uvs = list(mesh.faces), list(mesh.uvs)
    for loop in open_loops(mesh.faces):
        points = mesh.verts[loop]
        if 3 <= len(loop) <= 12 and np.ptp(points, axis=0).max() < 0.07:
            for k in range(1, len(loop) - 1):
                faces.append([loop[0], loop[k + 1], loop[k]])
                uvs.append([corner[loop[0]]] * 3)
    return folk.Mesh(mesh.verts, faces, uvs, mesh.weights)


class Body:
    def __init__(self, who):
        look = folk.WEARS[who]
        made = folk.load(look[0])
        self.who, self.wears = who, look
        self.bones = made["bones"]
        self.index = {b: i for i, b in enumerate(self.bones)}
        self.heads = {name: head * SIZE for name, head in made["heads"].items()}
        self.meshes = {name: folk.Mesh(m.verts * SIZE, m.faces, m.uvs, m.weights) for name, m in made["meshes"].items()}
        cloth = self.meshes["Clothes"]
        self.verts, self.weights = cloth.verts, cloth.weights
        h = self.heads
        self.size = 1.0
        self.wrist = h["RightHand"].x
        self.shoulder = h["RightUpperArm"].x
        self.waist = h["Spine"].y - 0.005
        self.neck = h["Neck"].y + 0.015
        self.ankle = h["RightFoot"].y
        self.axis_z = h["Spine"].z
        dominant = lambda mesh: np.array(self.bones)[np.argmax(mesh.weights, axis=1)]
        self.dominant = dominant
        skin = self.meshes["Skin"]
        head = skin.verts[dominant(skin) == "Head"]
        eyes = self.meshes["Eyes"].verts
        self.eye = V((float(np.abs(eyes[:, 0]).mean()), float(eyes[:, 1].mean()), float(eyes[:, 2].min())))
        self.crown = float(head[:, 1].max())
        self.head_mid = V((0, self.crown - 0.118, (head[:, 2].min() + head[:, 2].max()) / 2 + 0.004))
        above = head[head[:, 1] > self.eye.y]
        self.head_half = float(np.abs(above[:, 0]).max())
        self.head_deep = float((above[:, 2].max() - above[:, 2].min()) / 2)
        front = head[(head[:, 2] < self.head_mid.z - 0.045) & (np.abs(head[:, 0]) < 0.02) & (head[:, 1] > self.neck)]
        self.chin = V((0, float(front[:, 1].min()), float(front[front[:, 1].argmin(), 2])))
        self._skin = {}

    def skin_of(self, names):
        """(points, weights) of the skin that moves with these bones most of all."""
        key = tuple(names)
        if key not in self._skin:
            skin = self.meshes["Skin"]
            mine = np.isin(self.dominant(skin), names)
            self._skin[key] = (skin.verts[mine], skin.weights[mine])
        return self._skin[key]

    def weights_near(self, points, source):
        """The bone weights of the nearest points of the source (verts, weights)."""
        verts, weights = source
        out = np.zeros((len(points), len(self.bones)))
        for n, p in enumerate(points):
            d = np.linalg.norm(verts - p, axis=1)
            near = np.argpartition(d, 4)[:4]
            w = 1.0 / (d[near] + 0.004)
            out[n] = w @ weights[near] / w.sum()
        return out


def vertex_normals(v, faces):
    n = np.zeros_like(v)
    for f in faces:
        p = v[f]
        c = np.cross(p[2] - p[0], p[(3 if len(f) > 3 else 1)] - p[1 if len(f) > 3 else 0])
        if len(f) == 3:
            c = np.cross(p[1] - p[0], p[2] - p[0])
        n[f] += c
    length = np.linalg.norm(n, axis=1)[:, None]
    n = n / np.maximum(length, 1e-12)
    # the converted bodies keep their faces outward; turn over if not
    centre = v[sorted({i for f in faces for i in f})].mean(axis=0)
    if np.sum(n * (v - centre)) < 0:
        n = -n
    return n


def open_loops(faces):
    """The open edges of a shell, as chains of vertex numbers, each with the face's direction."""
    directed = {(a, b) for f in faces for a, b in zip(f, f[1:] + f[:1])}
    follow = {a: b for a, b in directed if (b, a) not in directed}
    loops = []
    while follow:
        start, nxt = follow.popitem()
        loop = [start]
        while nxt != start and nxt in follow:
            loop.append(nxt)
            nxt = follow.pop(nxt)
        loops.append(loop)
    return loops


class Figure:
    """One person in one pose: everything is made on the standing body, then moved with its bones."""

    def __init__(self, spec, lod, passenger):
        self.spec = spec
        self.lod = lod
        self.body = Body(spec["who"])
        self.body.feet = spec["feet"]
        self.passenger = passenger
        self.part = Part(lod)
        self.part.rise = {}  # vertex: how far above the seat, 0..1
        self.part.passenger = passenger
        self.pose = {}
        self.seated = False  # on the ground beside a fallen bike
        self.budget = dict(TRIANGLES[min(lod, 1)])

    def slot(self, name):
        d = {"top": (SHIRT, P_TOP), "bottom": (TROUSERS, P_BOTTOM), "shoes": (SHOES, P_SHOES), "head": (HELMET, P_HELMET),
             "skin": (SKIN, P_SKIN), "hair": (HAIR, P_HAIR)}
        return d[name][1 if self.passenger else 0]

    def lift(self, index, value):
        if not self.seated:
            self.part.rise[index] = value

    def add(self, verts, faces, uvs, weights, picture, kind):
        """A piece made on the standing body, posed, with its place in the atlas."""
        b = self.body
        points = dual_quaternion(np.asarray(verts, float), weights, [self.pose[n] for n in b.bones])
        rise = weights @ np.array([RISE.get(n, 0.0) for n in b.bones])
        base = len(self.part.verts)
        for i, value in enumerate(rise):
            self.lift(base + i, float(value))
        self.part.verts += [V(tuple(p)) for p in points]
        tile = "skin" if kind in (SKIN_KIND, EYE) else ("leather" if kind == SHOE else "fabric")
        for f, corners in zip(faces, uvs):
            self.part.faces.append(([base + i for i in f], tile, kind, 0, [folk.uv(picture, u, v) for u, v in corners],
                                    None, "people"))

    def put(self, mesh, target, picture, kind, out=0.0):
        if not mesh.faces:
            return
        mesh = folk.thin(mesh, target)
        if kind == CLOTH:
            mesh = close_holes(mesh)
        if out:  # thinning cuts corners: cloth is stood off and skin drawn in, or an arm shows through a sleeve
            mesh.verts = mesh.verts + vertex_normals(mesh.verts, mesh.faces) * out
        self.add(mesh.verts, mesh.faces, mesh.uvs, mesh.weights, picture, kind)

    def solved(self, pose_name):
        """The pose, solved once for each person and pose: the fingers take a while."""
        key = (self.spec["who"], self.spec.get("lap", 0), self.spec.get("hold", ""), self.passenger, pose_name)
        if key not in _cache:
            args = pose_for(self, pose_name)
            args = dict(args)
            flat = []  # the hands that hold nothing lie on something
            if pose_name == "wait" and self.spec.get("lap"):
                flat = ["Right"]
            if pose_name == "pillion" and self.spec["hold"] == "driver":
                tree = driver_backs()
                args["rest_on"] = {"Left": tree, "Right": tree}
            elif flat:
                first = solve(self.body, **{k: v for k, v in args.items() if k not in ("holds", "rest_on")})
                cloth = self.body.meshes["Clothes"]
                _, arm = self.trunk_tree()
                pts = dual_quaternion(cloth.verts, cloth.weights, [first[n] for n in self.body.bones])
                tree = BVHTree.FromPolygons([V(tuple(p)) for p in pts], [f for f in cloth.faces if not arm[f].any()])
                args["rest_on"] = {side: tree for side in flat}
                h = self.body.heads
                hip, knee = first["RightUpperLeg"] @ h["RightUpperLeg"], first["RightLowerLeg"] @ h["RightLowerLeg"]
                point = hip.lerp(knee, 0.55) + V((0.0, 0.070, 0.0))
                along = (knee - hip).normalized()
                f = (along + V((-0.35, -0.10, 0.0))).normalized()
                n = V((0.0, -1.0, 0.0))
                hands = dict(args["hands"])
                hands["Right"] = (point - f * 0.07 - n * 0.02, f, n, V((0.8, -0.2, 0.5)))
                args["hands"] = hands
            _cache[key] = solve(self.body, **args)
        return _cache[key]

    # ----- what is worn over the clothes ----------------------------------------------------------

    def angle(self, p):
        return math.degrees(math.atan2(p[0], -(p[2] - self.body.axis_z)))

    def height(self, share):
        b = self.body
        return b.waist + share * (b.neck - b.waist)

    def trunk_tree(self):
        b = self.body
        cloth = b.meshes["Clothes"]
        name = b.dominant(cloth)
        arm = np.array([("Arm" in n or "Hand" in n) and "Shoulder" not in n for n in name])
        faces = [f for f in cloth.faces if not arm[f].any()]
        return BVHTree.FromPolygons([V(tuple(p)) for p in cloth.verts], faces), arm

    def wrap(self, columns, rows, top, strap, offset, picture, kind, low=-0.06):
        """A shell round the trunk, cut by smooth curves: each column runs from the hem at `low` to
        top(angle), and the columns of the shoulder straps go on over to the back."""
        b = self.body
        tree, _ = self.trunk_tree()
        angles = sorted({a for c in columns for a in (c, -c) if -180 < a <= 180})
        n = len(angles)
        radius = np.full((n, rows + 1), np.nan)
        heights = np.zeros((n, rows + 1))
        for c, a in enumerate(angles):
            d = V((math.sin(math.radians(a)), 0, -math.cos(math.radians(a))))
            for r in range(rows + 1):
                y = self.height(low + (top(a) - low) * r / rows)
                heights[c, r] = y
                start, gone = V((0, y, b.axis_z)), 0.0
                while gone < 0.32:  # the outermost cloth along the ray
                    hit, _, _, dist = tree.ray_cast(start + d * gone, d, 0.32 - gone)
                    if hit is None:
                        break
                    gone += dist + 0.002
                    radius[c, r] = gone - 0.002
        for r in range(rows + 1):
            row = radius[:, r]
            have = ~np.isnan(row)
            if not have.any():
                radius[:, r] = radius[:, r - 1]
                continue
            x = np.array(angles, float)
            radius[:, r] = np.interp(x, x[have], row[have], period=360)
        for _ in range(4):  # pulled smooth: never inside what it covers
            mean = (np.roll(radius, 1, axis=0) + np.roll(radius, -1, axis=0)) / 2
            mean[:, 1:-1] = (mean[:, 1:-1] * 2 + radius[:, :-2] + radius[:, 2:]) / 4
            radius = np.maximum(radius, mean)
        span = folk.PICTURE_HIGH - folk.PICTURE_LOW
        deep = 1.0 if kind == WAISTCOAT else 0.75
        uv_at = lambda a, share: (0.5 + a / 360.0, (folk.PICTURE_HIGH - share) / span * deep)
        verts, faces, uvs = [], [], []
        for c, a in enumerate(angles):
            for r in range(rows + 1):
                far = radius[c, r] + offset
                verts.append((far * math.sin(math.radians(a)), heights[c, r], b.axis_z - far * math.cos(math.radians(a))))
        at = lambda c, r: c * (rows + 1) + r
        for c in range(n):
            d = (c + 1) % n
            a0, a1 = angles[c], angles[d] if d else angles[d] + 360
            for r in range(rows):
                faces.append([at(c, r), at(c, r + 1), at(d, r + 1), at(d, r)])
                s = lambda a, rr: uv_at(a, low + (top(min(a, 360 - a)) - low) * rr / rows)
                uvs.append([s(a0, r), s(a0, r + 1), s(a1, r + 1), s(a1, r)])
        # the straps go over the shoulders
        steps = 8 if self.lod == 0 else 4
        arcs = {}
        for c, a in enumerate(angles):
            if not strap[0] <= abs(a) <= strap[1]:
                continue
            back = math.copysign(180 - abs(a), a)
            if back not in angles:
                continue
            p0, p1 = V(verts[at(c, rows)]), V(verts[at(angles.index(back), rows)])
            line = [at(c, rows)]
            low_y = min(p0.y, p1.y) - 0.01
            for k in range(1, steps):
                t = k / steps
                x = p0.x + (p1.x - p0.x) * t
                d = V((0, math.sin(math.pi * t), -math.cos(math.pi * t)))
                far = 0.0
                for dx in (-0.015, 0.0, 0.015):  # over the highest of what is under the strap
                    start, gone = V((x + dx, low_y, b.axis_z)), 0.0
                    while gone < 0.3:
                        hit, _, _, dist = tree.ray_cast(start + d * gone, d, 0.3 - gone)
                        if hit is None:
                            break
                        gone += dist + 0.002
                        far = max(far, gone - 0.002)
                far = far or 0.12
                p = V((x, low_y, b.axis_z)) + d * (far + offset + 0.004)
                line.append(len(verts))
                verts.append((p.x, p.y, p.z))
            line.append(at(angles.index(back), rows))
            arcs[a] = line
        for one, two in zip(angles, angles[1:]):
            if one in arcs and two in arcs and one * two > 0:
                for k in range(steps):
                    faces.append([arcs[one][k], arcs[one][k + 1], arcs[two][k + 1], arcs[two][k]])
                    share = min(top(abs(one)), top(abs(two))) - 0.10
                    uvs.append([uv_at(one, share)] * 2 + [uv_at(two, share)] * 2)
        self.shell(np.array(verts), faces, uvs, picture, kind)

    def shell(self, verts, faces, uvs, picture, kind, fold=True):
        """Adds a worn shell, its open edges folded over in a hem of a centimetre."""
        b = self.body
        cloth = b.meshes["Clothes"]
        verts, faces, uvs = np.asarray(verts, float), [list(f) for f in faces], [list(u) for u in uvs]
        if fold and self.lod == 0:
            normals = vertex_normals(verts, faces)
            inward = np.zeros_like(verts)
            count = np.zeros(len(verts))
            corner = {}
            for f, u in zip(faces, uvs):
                centre = verts[f].mean(axis=0)
                for i, t in zip(f, u):
                    inward[i] += centre - verts[i]
                    count[i] += 1
                    corner[i] = t
            directed = {(i, j) for f in faces for i, j in zip(f, f[1:] + f[:1])}
            open_ = [(i, j) for i, j in directed if (j, i) not in directed]
            moved, extra = {}, []
            for i in sorted({i for edge in open_ for i in edge}):
                d = inward[i] / max(count[i], 1)
                d = d / max(np.linalg.norm(d), 1e-9)
                moved[i] = len(verts) + len(extra)
                extra.append(verts[i] - normals[i] * 0.005 + d * 0.010)
            for i, j in sorted(open_):
                faces.append([j, i, moved[i], moved[j]])
                uvs.append([corner[j], corner[i], corner[i], corner[j]])
            verts = np.vstack([verts, extra])
        self.add(verts, faces, uvs, b.weights_near(verts, (cloth.verts, cloth.weights)), picture, kind)

    def covered(self, points, top, low=-0.06):
        """Which of these points of the trunk a garment covers well inside its edges."""
        b = self.body
        out = np.zeros(len(points), bool)
        for n, p in enumerate(points):
            upper = self.height(top(abs(self.angle(p)))) - 0.035
            out[n] = self.height(low) + 0.03 < p[1] < upper and abs(p[0]) < b.shoulder - 0.02
        return out

    def waistcoat(self):
        lime_or_orange = "vest_lime"  # the game moves along to the orange one
        if self.lod == 0:
            columns = [0, 6, 12, 18, 24, 30, 36, 42, 48, 58, 70, 82, 90, 98, 110, 122, 132, 138, 144, 150, 156, 162, 168,
                       174, 180]
        else:
            columns = [0, 24, 48, 90, 132, 156, 180]
        self.wrap(columns, 9 if self.lod == 0 else 3, folk.vest_top, (24, 48), 0.008, lime_or_orange, WAISTCOAT)
        return folk.vest_top

    def jacket(self, wear):
        """A jacket is the shirt stood off the body and smoothed, cut straight at the hem, with a
        collar drawn up from its neck and sleeves to the wrists."""
        b = self.body
        offset = 0.020 if wear == "padded" else 0.012
        cloth = b.meshes["Clothes"]
        hem = b.waist - 0.065
        name = b.dominant(cloth)
        leg = np.array(["Leg" in n or "Foot" in n or "Toes" in n for n in name])
        trunk = cloth.keep(lambda c, f: c[1] > hem - 0.05 and not leg[f].any())
        verts, faces = trunk.verts, trunk.faces
        normals = vertex_normals(verts, faces)
        pairs = np.array(sorted({(min(i, j), max(i, j)) for f in faces for i, j in zip(f, f[1:] + f[:1])}))

        def mean(values):
            total, count = np.zeros_like(values), np.zeros(len(values))
            for k in (0, 1):
                np.add.at(total, pairs[:, k], values[pairs[:, 1 - k]])
                np.add.at(count, pairs[:, k], 1)
            return total / np.maximum(count, 1)[:, None]

        for _ in range(3):
            normals = mean(normals) + normals
            normals /= np.maximum(np.linalg.norm(normals, axis=1), 1e-9)[:, None]
        shell = verts + normals * offset
        for _ in range(4):  # filled out: smoothed, but never drawn back into what it covers
            shell = shell * 0.5 + mean(shell) * 0.5
            lift = np.sum((shell - verts) * normals, axis=1)
            shell += normals * np.maximum(offset * 0.85 - lift, 0.0)[:, None]
        made = folk.thin(folk.Mesh(shell, faces, [[(0, 0)] * len(f) for f in faces], trunk.weights),
                         1300 if self.lod == 0 else 300)
        # the cuts: a level hem, and the shirt's own sleeves ended above the elbow
        bm = bmesh.new()
        corners = [bm.verts.new(tuple(p)) for p in made.verts]
        for face in made.faces:
            try:
                bm.faces.new([corners[i] for i in face])
            except ValueError:
                pass
        for co, no in (((0, hem, 0), (0, -1, 0)), ((b.shoulder + 0.10, 0, 0), (1, 0, 0)),
                       ((-b.shoulder - 0.10, 0, 0), (-1, 0, 0))):
            bmesh.ops.bisect_plane(bm, geom=list(bm.verts) + list(bm.edges) + list(bm.faces), plane_co=co, plane_no=no,
                                   dist=1e-5, clear_outer=True)
        bm.verts.index_update()
        verts = np.array([v.co[:] for v in bm.verts])
        faces = [[v.index for v in face.verts] for face in bm.faces]
        bm.free()
        used = sorted({i for face in faces for i in face})
        index = {old: new for new, old in enumerate(used)}
        verts, faces = verts[used], [[index[i] for i in face] for face in faces]
        span = folk.PICTURE_HIGH - folk.PICTURE_LOW

        def uvs_of(face):
            points = verts[face]
            if np.abs(points[:, 0]).mean() > b.shoulder + 0.01:  # a sleeve's cloth
                return [(0.5 + p[2], 0.82) for p in points]
            angles = [self.angle(p) for p in points]
            if max(angles) - min(angles) > 180:
                angles = [a + 360 if a < 0 else a for a in angles]
            return [(0.5 + a / 360.0, (folk.PICTURE_HIGH - (p[1] - b.waist) / (b.neck - b.waist)) / span * 0.75)
                    for a, p in zip(angles, points)]

        self.add(verts, faces, [uvs_of(face) for face in faces], b.weights_near(verts, (cloth.verts, cloth.weights)),
                 wear, LEATHER)
        # the collar stands up from the neck of the shell, open at the throat
        for loop in open_loops([list(face) for face in faces]):
            ring = verts[loop]
            if len(loop) < 8 or ring[:, 1].mean() < b.neck - 0.12 or np.abs(ring[:, 0]).mean() > 0.11:
                continue
            n = len(loop)
            inward = -ring + ring.mean(axis=0)
            inward[:, 1] = 0
            inward /= np.maximum(np.linalg.norm(inward, axis=1), 1e-9)[:, None]
            up = ring + inward * 0.006 + np.array((0, 0.026, 0))
            both = np.vstack([ring, up])
            collar = [[i, n + i, n + (i + 1) % n, (i + 1) % n] for i in range(n)
                      if not (abs(ring[i, 0]) < 0.022 and ring[i, 2] < b.axis_z)]
            self.add(both, collar, [[(0.3, 0.1), (0.3, 0.12), (0.32, 0.12), (0.32, 0.1)]] * len(collar),
                     b.weights_near(both, (cloth.verts, cloth.weights)), wear, LEATHER)
        # sleeves, from inside the shirt's to the wrist
        arms = [b.meshes["Skin"], cloth]
        points = np.vstack([m.verts for m in arms])
        weights = np.vstack([m.weights for m in arms])
        sides, rings = (12, 11) if self.lod == 0 else (6, 4)
        for side, name_ in ((1.0, "Right"), (-1.0, "Left")):
            elbow = b.heads[name_ + "LowerArm"]
            start = V((side * (b.shoulder + 0.045), 0, 0))
            upper = b.heads[name_ + "UpperArm"]
            start.y, start.z = upper.y - 0.008, upper.z
            path = [start, elbow, b.heads[name_ + "Hand"] + V((-side * 0.012, 0, 0))]
            first, second = abs(path[1].x - path[0].x), abs(path[2].x - path[1].x)
            mine = points[points[:, 0] * side > b.shoulder]
            out, sleeve, uvs = [], [], []
            for i in range(rings):
                t = i / (rings - 1)
                along = t * (first + second)
                c = path[0].lerp(path[1], along / first) if along < first else path[1].lerp(path[2], (along - first) / second)
                near = mine[np.abs(mine[:, 0] - c.x) < 0.03]
                reach = np.percentile(np.hypot(near[:, 1] - c.y, near[:, 2] - c.z), 90) if len(near) else 0.04
                reach = min(0.058, max(0.034, reach)) + offset * (1.0 - 0.25 * t)
                if i == rings - 1:
                    reach -= 0.005  # the cuff is drawn in
                for k in range(sides):
                    a = 2 * math.pi * k / sides
                    out.append((c.x, c.y + reach * math.cos(a), c.z + reach * math.sin(a)))
            for i in range(rings - 1):
                for k in range(sides):
                    q = [i * sides + k, i * sides + (k + 1) % sides, (i + 1) * sides + (k + 1) % sides, (i + 1) * sides + k]
                    u = [(k / sides, 0.75 + 0.25 * i / (rings - 1)), ((k + 1) / sides, 0.75 + 0.25 * i / (rings - 1)),
                         ((k + 1) / sides, 0.75 + 0.25 * (i + 1) / (rings - 1)), (k / sides, 0.75 + 0.25 * (i + 1) / (rings - 1))]
                    sleeve.append(q if side > 0 else q[::-1])
                    uvs.append(u if side > 0 else u[::-1])
            self.add(out, sleeve, uvs, b.weights_near(np.array(out), (points, weights)), wear, LEATHER)

    # ----- the person ------------------------------------------------------------------------------

    def dress(self):
        b, s, t = self.body, self.spec, self.budget
        wear = s["wear"]
        under = None
        if wear == "vest":
            under, low = self.waistcoat(), -0.06
        elif wear:
            self.jacket(wear)
        cloth = b.meshes["Clothes"]
        name = b.dominant(cloth)
        hidden = self.covered(cloth.verts, under, low) if under else np.zeros(len(cloth.verts), bool)
        jacket = wear in ("leather", "padded")
        if jacket:  # nothing of the shirt shows under it but the collar
            collar = (np.abs(cloth.verts[:, 0]) < 0.085) & (cloth.verts[:, 1] > b.neck - 0.07)
            leg = np.array(["Leg" in n or "Foot" in n or "Toes" in n for n in name])
            hidden |= (cloth.verts[:, 1] > b.waist - 0.03) & ~collar & ~leg
        clothes = t["clothes"] + (t.get("more", 585 if self.lod == 0 else 0) if self.passenger and not self.seated else 0)
        stand = 0.004 if self.passenger else 0.002
        self.put(cloth.keep(lambda c, f: not hidden[f].all()), clothes, b.who + "_clothes", CLOTH, stand)

        skin = b.meshes["Skin"]
        picture = b.wears[1]
        eye, mid = b.eye, b.head_mid
        helmet = s["head"] == "open"
        neck = b.neck - 0.06

        def in_helmet(c):
            return helmet and (c[1] > eye.y + 0.074 or (c[2] > mid.z + 0.012 and c[1] > eye.y - 0.02))

        head = folk.thin(skin.keep(lambda c, f: c[1] > neck and abs(c[0]) < 0.14), t["head"])
        head = head.keep(lambda c, f: not in_helmet(c))
        self.add(head.verts, head.faces, head.uvs, head.weights, picture, SKIN_KIND)
        self.put(skin.keep(lambda c, f: abs(c[0]) > b.wrist - 0.04), t["hands"], picture, SKIN_KIND)
        # bare arms below the sleeves, and a bare waist below a short top
        bare = skin.keep(lambda c, f: b.waist - 0.12 < c[1] < neck + 0.01 and abs(c[0]) < b.wrist - 0.02
                         and not (jacket and abs(c[0]) > 0.12))
        waist = lambda c: c[1] < b.waist + 0.27 and abs(c[0]) < 0.2
        middle = bare.keep(lambda c, f: waist(c))
        spent = t["arms"] // 4 if middle.faces else 0  # of the same triangles
        self.put(bare.keep(lambda c, f: not waist(c)), t["arms"] - spent, picture, SKIN_KIND, -0.003)
        # nobody shows a bare middle: what a short top leaves takes the colour of the top
        if middle.faces:
            middle = folk.thin(middle, spent)
            shirt = b.meshes["Clothes"]
            chest = np.array((0.09, b.waist + 0.2, b.axis_z - 0.12))
            near = min(range(len(shirt.faces)), key=lambda k: np.linalg.norm(shirt.verts[shirt.faces[k]].mean(axis=0) - chest))
            self.add(middle.verts, middle.faces, [[shirt.uvs[near][0]] * len(f) for f in middle.faces], middle.weights,
                     b.who + "_clothes", CLOTH)
        if t["shoes"]:
            worn, bare_feet = shoes.footwear(b, t.get("shoe_lod", self.lod))
            self.add(worn.verts, worn.faces, worn.uvs, worn.weights, b.feet, SHOE)
            if bare_feet:
                self.add(bare_feet.verts, bare_feet.faces, bare_feet.uvs, bare_feet.weights, picture, SKIN_KIND)
        if self.lod == 0:
            self.put(b.meshes["Eyes"], t.get("eyes", 200), "eyes", EYE)
            if "Brows" in b.meshes:  # or they are in the picture of the skin
                self.put(b.meshes["Brows"], t.get("brows", 96), b.wears[4], HAIR_KIND)
        if b.wears[3]:
            hair = b.meshes["Hair"]
            if helmet:  # only what hangs out below it
                hair = hair.keep(lambda c, f: c[1] < eye.y - 0.07 and c[2] > mid.z)
            self.put(hair, t["hair"], b.wears[3], HAIR_KIND)
        if helmet:
            self.helmet()

    def helmet(self):
        b = self.body
        eye, mid = b.eye, b.head_mid
        slot = self.slot("head")
        h = Part(self.lod)
        centre = V((0, eye.y + 0.028, mid.z + 0.006))
        # as big as the head inside it, and no bigger than it must be
        radii = V((max(0.112, b.head_half + 0.026), max(0.125, b.crown - centre.y + 0.022), max(0.132, b.head_deep + 0.026)))

        def at(theta, phi, grow=0.0):
            """theta round from the front, phi up from level."""
            d = V((math.sin(theta) * math.cos(phi), math.sin(phi), -math.cos(theta) * math.cos(phi)))
            p = V((d.x * (radii.x + grow), d.y * (radii.y + grow), d.z * (radii.z + grow)))
            return centre + p, V((d.x / radii.x, d.y / radii.y, d.z / radii.z)).normalized()

        def rim(theta):
            a = abs(theta)
            if a < 0.95:
                return 0.19
            if a < 1.45:
                t = (a - 0.95) / 0.5
                return 0.19 + (-0.66 - 0.19) * (t * t * (3 - 2 * t))
            return -0.66 + 0.26 * min(1.0, (a - 1.45) / 1.6)

        shell_fn = lambda u, v: at((u - 0.5) * 2 * math.pi, rim((u - 0.5) * 2 * math.pi) * (1 - v) + 1.555 * v)
        # one skin: nobody sees inside a helmet, the rubber rim closes its edge
        kit.shell(h, shell_fn, 29, 10, 0.0, "paint", slot)
        round_ = 28 if self.lod == 0 else 14
        edge = [at((i / round_ - 0.5) * 2 * math.pi, rim((i / round_ - 0.5) * 2 * math.pi), -0.006)[0] for i in range(round_)]
        kit.tube(h, edge, 0.0095, "rubber", PLAIN, sides=5, closed=True)
        if self.lod == 0:
            # a ridge over the crown, and the visor pivots with a raised short visor
            for side in (-1.0, 1.0):
                p, n = at(side * 1.22, 0.16, 0.002)
                kit.lathe(h, p, n, [(0.019, -0.002), (0.017, 0.006), (0.0, 0.008)], "black", PLAIN, segs=12)
            visor = lambda u, v: at((u - 0.5) * 2.45, 0.22 + 0.30 * v, 0.008 + 0.004 * (1 - v))
            kit.shell(h, visor, 11, 3, 0.004, "gloss", PLAIN)
            # the strap: from over each ear down the jaw and under the chin
            chin = b.chin
            for side in (-1.0, 1.0):
                a = at(side * 1.5, -0.55, -0.01)[0]
                kit.tube(h, [a, V((side * 0.056, chin.y + 0.022, chin.z + 0.050)), V((side * 0.028, chin.y - 0.002, chin.z + 0.022)),
                             V((0, chin.y - 0.006, chin.z + 0.018))], 0.006, "black", PLAIN, sides=5, flat=0.35, per=4,
                         up=(1, 0, 0))
        # a helmet rides on the head bone alone
        points = self.pose["Head"]
        base = len(self.part.verts)
        for i in range(len(h.verts)):
            self.lift(base + i, 1.0)
        self.part.verts += [points @ v for v in h.verts]
        self.part.faces += [([base + i for i in f[0]],) + f[1:] for f in h.faces]


# ----- posing --------------------------------------------------------------------------------------

def about(point, rotation):
    return Matrix.Translation(point) @ rotation.to_matrix().to_4x4() @ Matrix.Translation(-V(point))


def two_bone(start, target, a, b, pole):
    """The middle joint of a limb of lengths a and b."""
    line = target - start
    d = min(max(line.length, abs(a - b) + 1e-4), a + b - 1e-4)
    u = line.normalized()
    x = (a * a - b * b + d * d) / (2 * d)
    h = math.sqrt(max(a * a - x * x, 0.0))
    side = V(pole) - u * V(pole).dot(u)
    return start + u * x + side.normalized() * h, start + u * d


def frame(forward, normal):
    f = V(forward).normalized()
    n = V(normal) - f * f.dot(V(normal))
    n.normalize()
    return Matrix((f, n, f.cross(n))).transposed()


def solve(body, lean, hips, hands, feet, head_up=0.0, foot_yaw=0.12, curl=1.0, turn=0.0, holds=None, rest_on=None):
    """lean: forward tilt of the back. hands: {side: (wrist, fingers, palm normal, elbow pole)}.
    feet: {side: (ankle, knee pole)}. holds: {side: (end, end, radius)} of a bar the hand closes round.
    rest_on: {side: BVHTree} of what the hand lies on and must not go into."""
    h = body.heads
    pose = {}
    tilt = lambda a: Quaternion((1, 0, 0), -a)
    pose["Hips"] = Matrix.Translation(V(hips) - h["Hips"]) @ about(h["Hips"], tilt(lean * 0.35))
    for name, parent, share in (("Spine", "Hips", 0.3), ("Chest", "Spine", 0.25), ("UpperChest", "Chest", 0.1)):
        pose[name] = pose[parent] @ about(h[name], tilt(lean * share))
    pose["Neck"] = pose["UpperChest"] @ about(h["Neck"], tilt(-lean * 0.45))
    pose["Head"] = pose["Neck"] @ about(h["Head"], tilt(-lean * 0.55 - head_up) @ Quaternion((0, 1, 0), turn))

    def aim(name, parent_matrix, child, want_end):
        now = parent_matrix @ h[name]
        direction = parent_matrix.to_3x3() @ (h[child] - h[name])
        q = direction.rotation_difference(want_end - now)
        return about(now, q) @ parent_matrix

    for side, s in (("Left", -1.0), ("Right", 1.0)):
        pose[side + "Shoulder"] = pose["UpperChest"].copy()
        wrist, fingers, palm, pole = hands[side]
        wrist, n = V(wrist), V(palm).normalized()
        shoulder = pose[side + "Shoulder"] @ h[side + "UpperArm"]
        a = (h[side + "LowerArm"] - h[side + "UpperArm"]).length
        b = (h[side + "Hand"] - h[side + "LowerArm"]).length
        rest_f = (h[side + "MiddleProximal"] - h[side + "Hand"]).normalized()
        turn_to = frame(fingers, palm) @ frame(rest_f, (0, -1, 0)).inverted()

        def reach(wrist):
            elbow, at = two_bone(shoulder, wrist, a, b, pole)
            pose[side + "UpperArm"] = aim(side + "UpperArm", pose[side + "Shoulder"], side + "LowerArm", elbow)
            pose[side + "LowerArm"] = aim(side + "LowerArm", pose[side + "UpperArm"], side + "Hand", at)
            pose[side + "Hand"] = Matrix.Translation(at) @ turn_to.to_4x4() @ Matrix.Translation(-h[side + "Hand"])
            # fingers curl towards the palm
            axis = rest_f.cross(V((0, -1, 0))).normalized()
            for finger in ("Index", "Middle", "Ring", "Little"):
                parent = side + "Hand"
                for seg, angle in (("Proximal", 0.85), ("Intermediate", 1.25), ("Distal", 0.8)):
                    name = side + finger + seg
                    pose[name] = pose[parent] @ about(h[name], Quaternion(axis, angle * curl))
                    parent = name
            parent = side + "Hand"
            thumb = (h[side + "ThumbProximal"] - h[side + "ThumbMetacarpal"]).normalized()
            under = thumb.cross(V((0, -1, 0))).normalized()
            for seg, angle in (("Metacarpal", 0.45), ("Proximal", 0.4), ("Distal", 0.35)):
                name = side + "Thumb" + seg
                pose[name] = pose[parent] @ about(h[name], Quaternion(under, angle * curl))
                parent = name
            return axis, under

        axis, under = reach(wrist)
        if holds and side in holds:
            p0, p1, radius = V(holds[side][0]), V(holds[side][1]), holds[side][2]
            line = p1 - p0

            def clear(names):
                """How far from the bar's middle the nearest skin of these bones is."""
                v, w = body.skin_of(names)
                if not len(v):
                    return 9.0
                pts = dual_quaternion(v, w, [pose.get(b, pose["Hips"]) for b in body.bones])
                t = np.clip((pts - np.array(p0)) @ np.array(line) / line.length_squared, 0.0, 1.0)
                return float(np.linalg.norm(pts - (np.array(p0) + t[:, None] * np.array(line)), axis=1).min())

            palm_bones = [side + "Hand"]
            for _ in range(3):  # the palm lies on the bar
                axis, under = reach(wrist)
                wrist = wrist + n * max(-0.02, min(0.02, clear(palm_bones) - radius - 0.001))
            axis, under = reach(wrist)
            chains = [(finger, ("Proximal", "Intermediate", "Distal"), axis, (1.5, 1.7, 1.2))
                      for finger in ("Index", "Middle", "Ring", "Little")]
            chains.append(("Thumb", ("Metacarpal", "Proximal", "Distal"), under, (0.7, 0.9, 0.9)))
            for finger, segs, about_axis, most in chains:
                names = [side + finger + seg for seg in segs]
                angles = [0.0, 0.0, 0.0]

                def set_(angles):
                    parent = side + "Hand"
                    for name, angle in zip(names, angles):
                        pose[name] = pose[parent] @ about(h[name], Quaternion(about_axis, angle))
                        parent = name

                for k in range(3):  # each joint closes until what is beyond it touches
                    while angles[k] < most[k]:
                        angles[k] += 0.08
                        set_(angles)
                        if clear(names[k:]) < radius - 0.001:
                            angles[k] -= 0.08
                            break
                    set_(angles)
        elif rest_on and side in rest_on:
            tree = rest_on[side]
            names = [side + "Hand"] + [side + f + s for f in ("Index", "Middle", "Ring", "Little")
                                       for s in ("Proximal", "Intermediate", "Distal")]
            v, w = body.skin_of(names)
            for _ in range(8):
                reach(wrist)
                pts = dual_quaternion(v, w, [pose.get(b, pose["Hips"]) for b in body.bones])
                deep, out = 0.0, None
                for q in pts[::2]:
                    at, normal, _, dist = tree.find_nearest(V(tuple(q)))
                    if at is not None and dist < 0.08 and (V(tuple(q)) - at).dot(normal) < 0 and dist > deep:
                        deep, out = dist, normal
                if out is None:
                    break
                wrist = wrist + out * (deep + 0.002)
            reach(wrist)

        ankle, knee_pole = feet[side]
        hip = pose["Hips"] @ h[side + "UpperLeg"]
        a = (h[side + "LowerLeg"] - h[side + "UpperLeg"]).length
        b = (h[side + "Foot"] - h[side + "LowerLeg"]).length
        knee, ankle = two_bone(hip, V(ankle), a, b, knee_pole)
        pose[side + "UpperLeg"] = aim(side + "UpperLeg", pose["Hips"], side + "LowerLeg", knee)
        pose[side + "LowerLeg"] = aim(side + "LowerLeg", pose[side + "UpperLeg"], side + "Foot", ankle)
        yaw = Quaternion((0, 1, 0), -s * foot_yaw)
        pose[side + "Foot"] = Matrix.Translation(ankle) @ yaw.to_matrix().to_4x4() @ Matrix.Translation(-h[side + "Foot"])
        pose[side + "Toes"] = pose[side + "Foot"].copy()
    return pose


def dual_quaternion(v, weights, matrices):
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


def grip_hand(body, s, point, fingers=(0.05, -0.25, -1.0), palm=(0.0, -1.0, 0.25), radius=0.0175):
    """A hand over a bar: the wrist that puts the palm on it. The elbow hangs out and down."""
    f = V((fingers[0] * s, fingers[1], fingers[2])).normalized()
    n = V((palm[0] * s, palm[1], palm[2]))
    n = (n - f * f.dot(n)).normalized()
    wrist = V(point) - f * 0.072 * body.size - n * (radius + 0.015)
    # elbows hang close to the body: a boda is narrow between the matatus
    return (wrist, f, n, V((s * 0.30, -0.75, 0.35)))


def anchors(spec, pose_name):
    """Where hands and feet belong: {"hands": [left, right], "feet": [left, right]} in bike space."""
    out = {"hands": [], "feet": []}
    for s in (-1.0, 1.0):
        mirror = lambda p: V((s * p[0], p[1], p[2]))
        if pose_name in ("ride", "wait"):
            if not (pose_name == "wait" and s > 0 and spec.get("lap")):  # that one rests on the thigh
                out["hands"].append(mirror(bikes.GRIP))
        elif pose_name == "pillion":
            out["hands"].append(V((s * 0.168, 1.045, 0.105)) if spec["hold"] == "driver"
                                else V((s * bikes.GRAB.x, bikes.GRAB.y, bikes.GRAB.z)))
        if pose_name == "ride":
            out["feet"].append(mirror(bikes.PEG))
        elif pose_name == "wait":
            up = s > 0 and spec.get("lap")
            out["feet"].append(mirror(bikes.PEG) if up else V((s * 0.33, 0.0, -0.10)))
        elif pose_name == "pillion":
            out["feet"].append(mirror(bikes.PILLION_PEG))
    return out


def sit_height(figure, seat_y, pose_args):
    """Lowers or raises the hips until the seat of the trousers rests on the seat."""
    body = figure.body
    hips = V(pose_args["hips"])
    used = [i for i in range(len(body.verts)) if body.waist - 0.22 < body.verts[i, 1] < body.waist
            and abs(body.verts[i, 0]) < 0.12]
    for _ in range(3):
        pose = solve(body, **{k: v for k, v in pose_args.items() if k not in ("holds", "rest_on")})
        pts = dual_quaternion(body.verts[used], body.weights[used], [pose[b] for b in body.bones])
        near = pts[(np.abs(pts[:, 0]) < 0.11) & (np.abs(pts[:, 2] - hips.z) < 0.07)]
        hips.y += seat_y - 0.016 - near[:, 1].min()
        pose_args["hips"] = hips
    return pose_args


def pose_for(figure, name):
    b, spec = figure.body, figure.spec
    ankle_up = b.ankle - float(b.meshes["Shoes"].verts[:, 1].min()) + 0.001  # the soles, not the ankle's height
    sides = (("Left", -1.0), ("Right", 1.0))
    spread = 0.012 if not figure.passenger else 0.0
    bar = lambda s: ((s * 0.245, 1.046, bikes.GRIP.z - 0.003), (s * 0.372, bikes.GRIP.y, bikes.GRIP.z + 0.004), 0.0175)
    if name in ("ride", "wait"):
        seat = bikes.SEAT_AT
        hands = {side: grip_hand(b, s, (s * bikes.GRIP.x, bikes.GRIP.y, bikes.GRIP.z)) for side, s in sides}
        holds = {side: bar(s) for side, s in sides}
        if name == "ride":
            feet = {side: ((s * (bikes.PEG.x + spread), bikes.PEG.y + ankle_up, bikes.PEG.z + 0.055),
                           (s * 0.22, 0.35, -1.0)) for side, s in sides}
            args = dict(lean=0.20, hips=(0, seat.y + 0.1, seat.z + 0.015), hands=hands, feet=feet, holds=holds)
        else:
            # no wider than a short leg can reach with the boot flat on the ground
            # (the right one a little wider: the brake pedal came through the shin)
            feet = {side: ((s * (0.328 if side == "Right" else 0.300), ankle_up, -0.045), (s * 0.55, 0.3, -1.0)) for side, s in sides}
            if int(spec.get("lap", 0)):
                # one hand off the bar, resting on the thigh
                point = V((0.135, seat.y + 0.150, seat.z - 0.200))
                f = V((-0.25, -0.35, -1.0)).normalized()
                n = V((0.0, -1.0, 0.3)).normalized()
                hands["Right"] = (point - f * 0.06 - n * 0.02, f, n, V((0.8, -0.2, 0.5)))
                del holds["Right"]
                # and that foot up on its peg, the knee bent: the other holds the bike up
                feet["Right"] = ((bikes.PEG.x + spread, bikes.PEG.y + ankle_up, bikes.PEG.z + 0.055), (0.45, 0.35, -1.0))
            # sat back and slumped a little, at their ease
            args = dict(lean=0.21, hips=(0, seat.y + 0.1, seat.z + 0.015), hands=hands, feet=feet, foot_yaw=0.26,
                        turn=0.45, holds=holds, curl=0.3)
        return sit_height(figure, seat.y, args)
    if name == "pillion":
        seat = bikes.PILLION_AT
        hands, holds = {}, {}
        for side, s in sides:
            if spec["hold"] == "driver":
                # flat on the driver's sides above the hips
                point = V((s * 0.168, 1.045, 0.105))
                f = V((-s * 0.30, -0.05, -1.0)).normalized()
                n = V((-s, 0.0, 0.15)).normalized()
                hands[side] = (point - f * 0.07 - n * 0.02, f, n, V((s, -0.35, 0.3)))
            else:
                # the palm lies on the outside of the rail, so that no finger curls into the seat
                point = V((s * (bikes.GRAB.x + 0.023), bikes.GRAB.y, bikes.GRAB.z))
                f = V((s * 0.35, -0.90, 0.55)).normalized()
                n = V((-s * 0.75, -0.3, 0.2)).normalized()
                hands[side] = (point - f * 0.066 - n * 0.026, f, n, V((s * 0.8, 0.15, 0.6)))
                rail = (s * bikes.GRAB.x, bikes.GRAB.y, bikes.GRAB.z)
                holds[side] = ((rail[0], rail[1], rail[2] - 0.07), (rail[0], rail[1], rail[2] + 0.07), 0.012)
        feet = {side: ((s * (bikes.PILLION_PEG.x + 0.012), bikes.PILLION_PEG.y + ankle_up, bikes.PILLION_PEG.z + 0.05),
                       (s * 0.55, 0.35, -1.0)) for side, s in sides}
        args = dict(lean=0.13 if spec["hold"] == "driver" else -0.02, hips=(0, seat.y + 0.1, seat.z + 0.02),
                    hands=hands, feet=feet, turn=-0.3 if spec["hold"] == "carrier" else 0.0, curl=0.45 if spec["hold"] == "driver" else 0.28,
                    holds=holds)
        return sit_height(figure, seat.y + 0.008, args)
    # sat on the ground, getting their breath back: knees up, forearms resting on them
    hands = {side: ((s * 0.17, 0.47, -0.27), V((-s * 0.3, -0.4, -1.0)).normalized(), V((-s * 0.4, -1, 0.3)),
                    V((s, -0.5, 0.3))) for side, s in sides}
    feet = {side: ((s * 0.20, ankle_up, -0.52), (s * 0.2, 1.0, -0.15)) for side, s in sides}
    args = dict(lean=0.22, hips=(0, 0.11, 0), hands=hands, feet=feet, curl=0.35, turn=0.25)
    return sit_height(figure, 0.0 + 0.012, args)


def driver_backs():
    """The trunks of every driver as he rides, for a passenger's hands to lie on."""
    if "backs" not in _cache:
        verts, faces = [], []
        for spec in DRIVERS:
            f = Figure(spec, 0, False)
            pose = f.solved("ride")
            cloth = f.body.meshes["Clothes"]
            _, arm = f.trunk_tree()
            pts = dual_quaternion(cloth.verts, cloth.weights, [pose[n] for n in f.body.bones])
            # a jacket stands this far off the shirt
            grow = vertex_normals(pts, cloth.faces) * {"padded": 0.022, "leather": 0.013}.get(spec["wear"], 0.008)
            base = len(verts)
            verts += [V(tuple(p)) for p in pts + grow]
            faces += [[base + i for i in face] for face in cloth.faces if not arm[face].any()]
        _cache["backs"] = BVHTree.FromPolygons(verts, faces)
    return _cache["backs"]


_cache = {}


def figure(spec, passenger, pose_name, lod):
    """A Part of one person in a pose."""
    f = Figure(spec, lod, passenger)
    if pose_name == "sat":  # only seen beside a fallen bike: fewer triangles keep the file small
        f.budget = {k: int(n * 0.40) for k, n in f.budget.items()}
    f.seated = pose_name == "sat"
    f.pose = f.solved(pose_name)
    f.dress()
    if pose_name in ("wait", "sat"):  # what rests on the ground is pressed flat on it, never through it
        low = min(f.part.verts[k].y for face in f.part.faces for k in face[0])
        if pose_name == "wait" and 0.0 < low < 0.07:  # thinning takes a sole's lowest points: set it down
            for v in f.part.verts:
                if v.y < 0.09:
                    v.y -= low * (0.09 - v.y) / (0.09 - low)
        for v in f.part.verts:
            v.y = max(v.y, 0.001)
    return f.part


def far_figure(spec, passenger, pose_name):
    """A few hundred triangles: limbs as prisms between the joints."""
    f = Figure(spec, 2, passenger)
    pose = f.solved(pose_name)
    h = f.body.heads
    j = {n: pose[n] @ h[n] for n in f.body.bones}
    p = Part(0)
    top, bottom, skin, shoes, head = (f.slot(k) for k in ("top", "bottom", "skin", "shoes", "head"))
    if spec["head"] == "hair":
        head = f.slot("hair")
    torso = VEST if not passenger else top
    chest = j["UpperChest"]
    across = V((1, 0, 0))

    def limb(points, radii, tile, slot, sides=5, flat=1.0, caps=True):
        rings = []
        for k, (q, r) in enumerate(zip(points, radii)):
            a, b = points[max(k - 1, 0)], points[min(k + 1, len(points) - 1)]
            t = (b - a).normalized()
            x = (across - t * across.dot(t)).normalized()
            y = x.cross(t)
            rings.append([q + x * (math.cos(2 * math.pi * i / sides) * r)
                          + y * (math.sin(2 * math.pi * i / sides) * r * flat) for i in range(sides)])
        kit.loft(p, rings, tile, slot, caps=(caps, caps))

    limb([j["Hips"] + V((0, -0.06, 0)), j["Spine"] + V((0, 0.02, 0))], [0.140, 0.125], "fabric", bottom, 6, 0.75)
    limb([j["Spine"], j["Chest"], chest + V((0, 0.06, 0)), j["Neck"]], [0.135, 0.162, 0.185, 0.07], "fabric", torso, 8, 0.66)
    for side in ("Left", "Right"):
        limb([j[side + "UpperArm"], j[side + "LowerArm"], j[side + "Hand"]], [0.070, 0.052, 0.036], "fabric", top, 5,
             caps=False)
        limb([j[side + "Hand"], j[side + "MiddleProximal"] + (j[side + "MiddleProximal"] - j[side + "Hand"]) * 0.4],
             [0.034, 0.022], "skin", skin, 4)
        limb([j[side + "UpperLeg"], j[side + "LowerLeg"], j[side + "Foot"]], [0.100, 0.064, 0.047],
             "fabric", bottom, 6, caps=False)
        limb([j[side + "Foot"] + V((0, -0.02, 0.03)), j[side + "Toes"] + V((0, -0.01, -0.06))], [0.050, 0.040], "leather",
             shoes, 5, 0.7)
    centre = pose["Head"] @ V((0, f.body.eye.y + 0.02, f.body.head_mid.z))
    helmet = spec["head"] == "open"
    kit.ball(p, centre, (0.113, 0.122, 0.132) if helmet else (0.088, 0.115, 0.098), "paint" if helmet else "hair", head,
             segs=8, rows=6)
    front = pose["Head"].to_3x3() @ V((0, 0, -1))
    kit.ball(p, centre + front * (0.095 if helmet else 0.062) + V((0, -0.035, 0)), (0.060, 0.062, 0.040), "skin", skin,
             segs=6, rows=4)
    for v in p.verts:
        v.y = max(v.y, 0.001)
    # far off the whole of each rider rides up with its height above the seat
    low, high = j["Hips"].y, centre.y
    p.rise = {i: max(0.0, min(1.0, (v.y - low) / (high - low))) for i, v in enumerate(p.verts)}
    p.passenger = passenger
    if pose_name == "sat":
        p.rise = {}
    return p
