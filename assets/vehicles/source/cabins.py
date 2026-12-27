"""Builds the cabins seen from the driver's seat: one .glb per car and cabins.json.

    blender --background --factory-startup --python assets/vehicles/source/cabins.py

The outside that shows from inside (bonnet, pillars, mirrors, load bed) is cut from the very same
body as the car's model, so the two fit exactly. Every position is in the table of its model in
CABINS, in Godot axes (+X right, +Y up, -Z forward); what the game needs of it goes to cabins.json.
Three materials: "soft", "gloss" and "paint" (the game tints it); colour is per vertex.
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

import door  # noqa: E402
import kit  # noqa: E402
import modern  # noqa: E402
import modern_cars  # noqa: E402
import pickup  # noqa: E402
import saloon  # noqa: E402
import windows  # noqa: E402
from kit import Mesh, V, table  # noqa: E402

OUT = os.path.join(os.path.dirname(HERE), "cabins")
RIM = 0.0165  # the radius of the wheel's rim tube

# ---------------------------------------------------------------- the tables, one per model

SALOON = dict(
    body=dict(saloon.SALOON, density=0.6), rough=False,
    eye=(0.40, 1.17, 0.10), floor=0.30,
    firewall=-0.93, rear=1.30, back_of_glass=1.72,
    cowl=0.08, slim=0.045, headlining_from=-0.10, trim_inside=0.016,
    # the foot and head of the screen's posts, inside this body's glass
    posts=(((.722, .905, -.93), (.757, .905, -.87)), ((.532, 1.355, -.24), (.580, 1.358, -.19))),
    slim_top=0.37,
    # the dashboard: (z, y) of its top from the screen back to the driver, then down the face
    dash=dict(front=(-1.07, 0.905), crest=(-0.74, 0.945), lip=(-0.655, 0.915), knee=(-0.66, 0.68), foot=(-0.80, 0.55), half=0.80),
    wheel=dict(at=(0.40, 0.795, -0.42), radius=0.178, tilt=0.38),
    cluster=dict(at=(0.40, 0.928, -0.605), tilt=0.30, width=0.34, height=0.125, speed=(-0.088, -0.004), revs=(0.088, -0.004), dial=0.054),
    screen=dict(at=(-0.01, 0.928, -0.600), size=(0.25, 0.135), yaw=0.22, tilt=0.14),
    mirror=dict(at=(0.035, 1.300, -0.33), size=(0.19, 0.058), yaw=0.60, tilt=0.14),
    door_mirror=(0.03, 0.01, 0.16),
    stalks=dict(at=(0.40, 0.795, -0.50)),
    lever=(0.0, 0.615, -0.30), handbrake=(0.075, 0.61, -0.02), console=0.60,
    seat=(0.39, 0.475, 0.17), rear_seat=(0.50, 0.90),
    visor=(1.385, -0.06), shoulders=(0.19, 0.965, 0.19), arm=(0.31, 0.31),
    speed_max=220, revs_max=8, redline=6.4,
)

PICKUP = dict(
    body=dict(pickup.PICKUP, density=0.6, extra=lambda m, b: pickup.roll_bar(m, 1)), rough=True,
    eye=(0.42, 1.54, -0.24), floor=0.66,
    firewall=-1.10, rear=0.86, back_of_glass=0.97,
    cowl=0.0, slim=0.0,
    # the foot and head of the screen's posts, between this body's screen and side glass
    posts=(((0.766, 1.262, -1.135), (0.838, 1.222, -0.965)), ((0.622, 1.700, -0.585), (0.690, 1.700, -0.540))),
    dash=dict(front=(-1.13, 1.270), crest=(-1.00, 1.305), lip=(-0.975, 1.280), knee=(-0.975, 1.03), foot=(-1.05, 0.89), half=0.78),
    wheel=dict(at=(0.42, 1.16, -0.72), radius=0.186, tilt=0.50),
    cluster=dict(at=(0.42, 1.290, -0.930), tilt=0.34, width=0.34, height=0.125, speed=(-0.088, -0.004), revs=(0.088, -0.004), dial=0.054),
    screen=dict(at=(0.01, 1.240, -0.918), size=(0.23, 0.13), yaw=0.22, tilt=0.14),
    mirror=dict(at=(0.035, 1.645, -0.55), size=(0.19, 0.060), yaw=0.58, tilt=0.14),
    door_mirror=(0.03, 0.0, 0.15),
    stalks=dict(at=(0.42, 1.16, -0.805)),
    lever=(0.0, 1.00, -0.62), handbrake=(0.08, 0.99, -0.34), console=0.99,
    seat=(0.41, 0.87, -0.17), rear_seat=(0.36, 0.66),
    visor=(1.718, -0.43), shoulders=(0.19, 1.345, -0.16), arm=(0.31, 0.31),
    speed_max=200, revs_max=6, redline=4.6,
)

CABINS = {"saloon_cabin": SALOON, "pickup_cabin": PICKUP}

# ---------------------------------------------------------------- colours (sRGB) and finishes

COLOURS = {
    "dash": (0.20, 0.205, 0.215), "dash_low": (0.20, 0.202, 0.21), "leather": (0.45, 0.26, 0.16),
    "leather_dark": (0.30, 0.18, 0.12), "hide": (0.165, 0.165, 0.175), "seat": (0.19, 0.19, 0.20), "cloth": (0.25, 0.255, 0.265),
    "head": (0.72, 0.72, 0.70), "pillar": (0.34, 0.34, 0.345), "carpet": (0.13, 0.13, 0.135),
    "rubber": (0.09, 0.09, 0.095), "wheel": (0.11, 0.11, 0.115), "stitch": (0.78, 0.66, 0.48),
    "alloy": (0.70, 0.72, 0.74), "gun": (0.34, 0.35, 0.37), "piano": (0.045, 0.048, 0.055),
    "steel": (0.45, 0.46, 0.47), "red": (0.92, 0.12, 0.08), "green": (0.05, 0.40, 0.18),
    "white": (0.88, 0.88, 0.86), "tint": (0.02, 0.10, 0.09), "glare": (0.55, 0.57, 0.62), "grille": (0.16, 0.165, 0.175), "perf": (0.42, 0.245, 0.155), "black": (0.03, 0.03, 0.03), "yellow": (0.92, 0.68, 0.08),
    "skin": (1.0, 1.0, 1.0), "nail": (1.0, 0.94, 0.92), "sleeve": (0.16, 0.27, 0.42), "cuff": (0.20, 0.33, 0.50), "trouser": (0.40, 0.345, 0.27), "shoe": (0.13, 0.13, 0.14), "sole": (0.80, 0.78, 0.74),
    "pk_dash": (0.205, 0.20, 0.19), "pk_seat": (0.25, 0.23, 0.19), "pk_cloth": (0.34, 0.31, 0.25),
    "water": (0.30, 0.43, 0.49), "ambient": (0.6, 0.6, 0.6), "lit": (0.88, 0.88, 0.86), "dust": (0.55, 0.36, 0.23), "bead_black": (0.035, 0.035, 0.04), "bead_white": (0.93, 0.92, 0.88), "bead_red": (0.733, 0.02, 0.02), "bead_green": (0.0, 0.42, 0.20), "quilt": (0.235, 0.235, 0.24), "dust_soil": (0.34, 0.235, 0.165), "ext_dark": (0.06, 0.062, 0.07),
    "ext_grey": (0.20, 0.21, 0.22), "ext_red": (0.55, 0.03, 0.03), "ext_amber": (0.85, 0.45, 0.02),
    "paint": (1.0, 1.0, 1.0), "glass": (1.0, 1.0, 1.0),
}


def linear(c):
    return tuple(v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in c)


def paintbrush(colour):
    return lambda p, c, n: (0.0, 0.0)


class Part(Mesh):
    """A mesh whose faces carry "material:colour" in place of a material name."""

    def put(self, other, at=V(0, 0, 0), rot=None):
        base = len(self.verts)
        for p in other.verts:
            self.verts.append((rot @ p if rot else p.copy()) + at)
        for idx, mat, uvs in other.faces:
            self.faces.append(([i + base for i in idx], mat, uvs))


def none(p, c, n):
    return (0.0, 0.0)


def soft(colour):
    return "soft:" + colour


def gloss(colour):
    return "gloss:" + colour


def rx(a):
    return Matrix.Rotation(a, 3, "X")


def ry(a):
    return Matrix.Rotation(a, 3, "Y")


def rz(a):
    return Matrix.Rotation(a, 3, "Z")


# ---------------------------------------------------------------- soft shapes

def pillow(m, centre, radii, mat, e=0.35, around=14, rows=8, rot=None):
    """A superellipsoid: e near 0 is a box with fat rounded edges, 1 an egg."""
    def sp(v, p):
        return math.copysign(abs(v) ** p, v)

    q = Part()
    top, bottom = q.v((0, radii[1], 0)), q.v((0, -radii[1], 0))
    rings = []
    for j in range(1, rows):
        a = -math.pi / 2 + math.pi * j / rows
        rings.append([q.v((radii[0] * sp(math.cos(a), e) * sp(math.cos(b), e), radii[1] * sp(math.sin(a), e),
                           radii[2] * sp(math.cos(a), e) * sp(math.sin(b), e)))
                      for b in (2 * math.pi * (k + 0.5) / around for k in range(around))])
    for k in range(around):
        n = (k + 1) % around
        for ids in ([bottom, rings[0][k], rings[0][n]], [top, rings[-1][n], rings[-1][k]]):
            mid = sum((q.verts[i] for i in ids), V(0, 0, 0))
            q.face(ids, mat, none, out=mid)
        for a, b in zip(rings, rings[1:]):
            ids = [a[k], a[n], b[n], b[k]]
            mid = sum((q.verts[i] for i in ids), V(0, 0, 0))
            q.face(ids, mat, none, out=mid)
    m.put(q, V(*centre), rot)


def tube(m, points, radius, mat, sides=8):
    """A tube closed at both ends."""
    m.tube([V(*p) for p in points], radius, sides, mat, none)


def rod(m, points, radius, mat, sides=8):
    """A tube with rounded ends."""
    tube(m, points, radius, mat, sides)
    for p in (points[0], points[-1]):
        r = radius[0] if isinstance(radius, (list, tuple)) else radius
        if p is points[-1] and isinstance(radius, (list, tuple)):
            r = radius[-1]
        m.ball(V(*p), (r, r, r), sides, 4, mat, none)


def ring(m, centre, radius, thick, mat, rot=None, around=14, sides=5):
    """A torus in its own XY."""
    q = Part()
    loops = []
    for i in range(around):
        out = V(math.cos(2 * math.pi * i / around), math.sin(2 * math.pi * i / around), 0)
        loops.append([q.v(out * (radius + thick * math.cos(b)) + V(0, 0, thick * math.sin(b)))
                      for b in (2 * math.pi * k / sides for k in range(sides))])
    for i in range(around):
        a, b = loops[i], loops[(i + 1) % around]
        for k in range(sides):
            ids = [a[k], a[(k + 1) % sides], b[(k + 1) % sides], b[k]]
            mid = sum((q.verts[j] for j in ids), V(0, 0, 0)) / 4
            out = V(math.cos(2 * math.pi * (i + 0.5) / around), math.sin(2 * math.pi * (i + 0.5) / around), 0) * radius
            q.face(ids, mat, none, out=mid - out)
    m.put(q, V(*centre), rot)


def slab(m, centre, w, h, depth, round_, mat, rot=None, n=2):
    """A plate with rounded corners in its own XY, rounded off at the rim, facing +Z."""
    def outline(inset):
        r = max(round_ - inset, 0.001)
        pts = []
        for cx, cy, a0 in ((1, 1, 0), (-1, 1, 1), (-1, -1, 2), (1, -1, 3)):
            for i in range(n + 1):
                a = (a0 + i / n) * math.pi / 2
                pts.append((cx * (w / 2 - inset - r) + math.cos(a) * r, cy * (h / 2 - inset - r) + math.sin(a) * r))
        return pts

    q = Part()
    edge = min(depth * 0.45, 0.012)
    layers = [(edge, -depth / 2), (0.0, -depth / 2 + edge), (0.0, depth / 2 - edge), (edge * 0.3, depth / 2 - edge * 0.3), (edge, depth / 2)]
    q.rings([[V(x, y, z) for x, y in outline(i)] for i, z in layers], mat, none, caps=True)
    m.put(q, V(*centre), rot)


def sweep(m, xs, profile, mat_of, cap=True):
    """Closed (y, z) profiles joined along x. mat_of(j) names the finish of the strip after point j."""
    q = Part()
    ids = []
    for x in xs:
        ids.append([q.v((x, y, z)) for y, z in profile(x)])
    n = len(ids[0])
    for i in range(len(ids) - 1):
        mid = sum((q.verts[k] for k in ids[i] + ids[i + 1]), V(0, 0, 0)) / (2 * n)
        for j in range(n):
            f = [ids[i][j], ids[i][(j + 1) % n], ids[i + 1][(j + 1) % n], ids[i + 1][j]]
            c = sum((q.verts[k] for k in f), V(0, 0, 0)) / 4
            q.face(f, mat_of(j), none, out=c - mid)
    if cap:
        q.face(ids[0], mat_of(1), none, out=V(-1, 0, 0))
        q.face(ids[-1], mat_of(1), none, out=V(1, 0, 0))
    m.put(q)


def smooth(points, n=3):
    """Catmull-Rom through a closed list of (y, z)."""
    out = []
    count = len(points)
    for i in range(count):
        p0, p1, p2, p3 = (points[(i + k - 1) % count] for k in range(4))
        for s in range(n):
            t = s / n
            out.append(tuple(0.5 * (2 * p1[a] + (p2[a] - p0[a]) * t + (2 * p0[a] - 5 * p1[a] + 4 * p2[a] - p3[a]) * t * t
                                    + (3 * p1[a] - p0[a] - 3 * p2[a] + p3[a]) * t ** 3) for a in (0, 1)))
    return out


def stitches(m, a, b, mat, length=0.0055, gap=0.002, lift=(0, 0, 0)):
    """A line of little threads from a to b."""
    a, b = V(*a) + V(*lift), V(*b) + V(*lift)
    d = b - a
    n = max(1, int(d.length / (length + gap)))
    d.normalize()
    for i in range(n):
        p = a + d * (i * (length + gap))
        # a thread thick in the middle and pulled tight at both ends: closed, in six triangles
        side = d.orthogonal().normalized()
        other = d.cross(side)
        middle = p + d * (length / 2)
        ends = m.v(p), m.v(p + d * length)
        girth = [m.v(middle + (side * math.cos(t) + other * math.sin(t)) * 0.001) for t in (0.0, 2.094, 4.189)]
        for k in range(3):
            u, w = girth[k], girth[(k + 1) % 3]
            for end in ends:
                out = (m.verts[u] + m.verts[w]) / 2 - middle
                m.face([end, u, w], mat, none, out=out)


def decimate(part, ratio):
    """The same shape in fewer triangles; each keeps its finish."""
    data = bpy.data.meshes.new("dense")
    data.from_pydata([tuple(v) for v in part.verts], [], [f[0] for f in part.faces])
    mats = sorted({f[1] for f in part.faces})
    for n in mats:
        data.materials.append(bpy.data.materials.get(n) or bpy.data.materials.new(n))
    data.polygons.foreach_set("material_index", [mats.index(f[1]) for f in part.faces])
    obj = bpy.data.objects.new("dense", data)
    bpy.context.scene.collection.objects.link(obj)
    mod = obj.modifiers.new("d", "DECIMATE")
    mod.ratio = ratio
    out = obj.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    q = Part()
    q.verts = [V(*v.co) for v in out.vertices]
    q.faces = [(list(p.vertices), mats[p.material_index], [(0.0, 0.0)] * len(p.vertices)) for p in out.polygons]
    bpy.data.objects.remove(obj)
    bpy.data.meshes.remove(data)
    return q


# ---------------------------------------------------------------- the shell, from the body's numbers

class Shell:
    def __init__(self, spec):
        self.c = dict(spec["body"])
        self.spec = spec
        c = self.c
        self.b = b = c.get("body_class", modern.Body)(c, 0)
        self.detail = Mesh()
        style, cap = modern_cars.car_style(c)
        b.build(self.detail, style, cap)
        if "tail_window" in c:
            b.cut("back", c["tail_window"], "glass")
        # seen from inside the pillar is slimmer than the body's: the side glass reaches further forward
        if spec["slim"] > 0.0:
            low_front, high_front = c["windows"][0][:2]
            y0, y1 = b.section(low_front)[7][1], b.section(high_front)[9][1]
            b.cut("side", [(low_front - spec["slim"], y0 + 0.02), (low_front + 0.02, y0 + 0.02), (high_front + 0.02, y1 - 0.01),
                           (high_front - spec.get("slim_top", spec["slim"]), y1 - 0.01)], "glass", sides=(1, -1))
        if spec["cowl"] > 0.0:
            # the foot of the screen a little further forward, so that the cowl hides less road
            foot = c["screen"][0]
            w = 0.66
            b.cut("top", [(-w, foot - spec["cowl"]), (w, foot - spec["cowl"]), (w, foot + 0.09), (-w, foot + 0.09)], "glass")

    def skin(self):
        """[(points, normals, tag)] of the finished skin."""
        return [([self.b.V[i] for i in ids], [self.b.N[i] for i in ids], tag) for ids, tag in self.b.T]

    def glass_edges(self):
        """Chains of (point, normal) round every pane."""
        def key(p):
            return (round(p.x, 3), round(p.y, 3), round(p.z, 3))

        edges, where = {}, {}
        for pts, ns, tag in self.skin():
            if tag != "glass":
                continue
            for i in range(3):
                a, b = key(pts[i]), key(pts[(i + 1) % 3])
                if a == b:
                    continue
                where[a], where[b] = (pts[i], ns[i]), (pts[(i + 1) % 3], ns[(i + 1) % 3])
                e = (a, b) if a < b else (b, a)
                edges[e] = edges.get(e, 0) + 1
        near = {}
        for (a, b), n in edges.items():
            if n == 1:
                near.setdefault(a, []).append(b)
                near.setdefault(b, []).append(a)
        used, chains = set(), []
        for start in sorted(near):
            for first in near[start]:
                if (start, first) in used:
                    continue
                chain = [start, first]
                used.update({(start, first), (first, start)})
                while True:
                    at = chain[-1]
                    nxt = next((p for p in near[at] if (at, p) not in used), None)
                    if nxt is None:
                        break
                    used.update({(at, nxt), (nxt, at)})
                    chain.append(nxt)
                chains.append([where[k] for k in chain])
        return chains

    def height(self, x, z):
        """The top of the skin over (x, z), or None."""
        p, _, _, _ = self.b.tree.ray_cast(V(x, 4.0, z), V(0, -1, 0))
        return p.y if p else None

    def half_width(self, y, z, inset=0.0):
        """How far out the skin is at this height, measured from the middle."""
        p, _, _, _ = self.b.tree.ray_cast(V(0.0, y, z), V(1, 0, 0))
        return (p.x if p else 0.75) - inset


# ---------------------------------------------------------------- the outside that shows from inside

def outer(shell):
    spec, c, b = shell.spec, shell.c, shell.b
    m = Part()
    index = {}

    def vert(p):
        key = (round(p.x, 4), round(p.y, 4), round(p.z, 4))
        if key not in index:
            index[key] = m.v(p)
        return index[key]

    for pts, ns, tag in shell.skin():
        centre = (pts[0] + pts[1] + pts[2]) / 3
        normal = (ns[0] + ns[1] + ns[2]) / 3
        if tag in ("glass", "under"):
            continue
        # the nose and, on the saloon, the tail are out of sight from the seat and in the mirrors
        if centre.z < c["z0"] + 0.45 and normal.z < -0.55:
            continue
        mat = "paint:paint" if tag == "paint" else (gloss("ext_dark") if tag == "gloss" else soft("ext_dark"))
        m.face([vert(p) for p in pts], mat, none, out=normal)

    extra = Mesh()
    b.mesh = extra
    if c.get("arch_tag", "lower") is not None:
        modern_cars.arch_band(b, c, c.get("arch_width", 0.075), c.get("arch_tag", "lower"))
    c.get("shut_lines", modern_cars.shut_lines)(b, c)
    # at rest along the foot of the screen, lying flat, out of the way of the road
    base = c["screen"][0]
    for x0, _, x1, _ in c.get("wipers", ()):
        low = base - spec["cowl"] - 0.015
        blade = [b.surface("top", max(-0.46, min(0.46, x0 + (x1 - x0) * t)), low + 0.02 * t, 0.002)[0] for t in (0.0, 0.5, 1.0)]
        extra.tube(blade, 0.006, 4, "trim", none, caps=False)
    if "extra" in c:
        # the load bed and its frame show in the mirrors only: thinned hard
        behind = Mesh()
        b.mesh = behind
        c["extra"](behind, b)
        b.mesh = extra
        dense = Part()
        dense.verts, dense.faces = behind.verts, behind.faces
        thin = decimate(dense, 0.5)
        base_i = len(extra.verts)
        extra.verts.extend(thin.verts)
        extra.faces.extend(([base_i + i for i in idx], mat, uvs) for idx, mat, uvs in thin.faces)
    z, y = c["mirror"]
    for side in (1, -1):
        base, _ = b.hit("side", z, y, side)
        head = mirror_head(shell, base, side)
        extra.tube([base - V(side * 0.02, 0, 0), head - V(side * 0.07, 0.04, 0)], 0.014, 10, "trim", none)
        modern.pod(extra, head, (0.19, 0.115, 0.085), c.get("mirror_tag", "paint"), 0)
    colour = {"paint": "paint:paint", "light_brake": gloss("ext_red"), "light_turn_L": gloss("ext_amber"),
              "light_turn_R": gloss("ext_amber"), "light_front": gloss("white")}
    base_i = len(m.verts)
    m.verts.extend(extra.verts)
    for idx, mat, uvs in extra.faces:
        m.faces.append(([base_i + i for i in idx], colour.get(mat, soft("ext_dark")), uvs))
    return m


def mirror_head(shell, base, side):
    """A little further out and back than on the model, so that the pillar does not hide it."""
    dx, dy, dz = shell.spec["door_mirror"]
    return base + V(side * (0.16 + dx), 0.075 + dy, 0.015 + dz)


def mirror_places(shell):
    """The glass of the two outer mirrors: (centre, facing yaw)."""
    z, y = shell.c["mirror"]
    out = {}
    for name, side in (("MirrorRight", 1), ("MirrorLeft", -1)):
        base, _ = shell.b.hit("side", z, y, side)
        head = mirror_head(shell, base, side)
        out[name] = (head + V(0, 0, 0.064), -side * 0.22)
    return out


# ---------------------------------------------------------------- the lining and the window frames

def sunk(z, foot, deep, shallow):
    """How far inside the skin: further at the foot of the screen, sloping away without a step."""
    return deep + (shallow - deep) * max(0.0, min(1.0, (z - foot - 0.05) / 0.16))


def split(poly, f):
    """A polygon of (point, normal) cut where f passes nought: (the part at or above, the part below, the cut)."""
    above, below, cut_ = [], [], []
    for i, (p, n) in enumerate(poly):
        q, o = poly[(i + 1) % len(poly)]
        a, b = f(p, n), f(q, o)
        (above if a >= 0.0 else below).append((p, n))
        if (a >= 0.0) != (b >= 0.0):
            t = a / (a - b)
            at = (p.lerp(q, t), n.lerp(o, t).normalized())
            above.append(at)
            below.append(at)
            cut_.append(at)
    return (above if len(above) > 2 else []), (below if len(below) > 2 else []), cut_


def outside_of(poly, terms):
    """The pieces of a polygon where any term is nought or more; what has all of them below is dropped."""
    out = []
    for f in terms:
        kept, poly, _ = split(poly, f)
        if kept:
            out.append(kept)
        if not poly:
            break
    return out


def strips(segments):
    """Lines of points from loose two-point pieces that share their ends."""
    def key(p):
        return (round(p.x, 3), round(p.y, 3), round(p.z, 3))

    near, where = {}, {}
    for a, b in segments:
        i, j = key(a), key(b)
        if i != j:
            where[i], where[j] = a, b
            near.setdefault(i, set()).add(j)
            near.setdefault(j, set()).add(i)
    lines = []
    while near:
        start = min(near, key=lambda k: (len(near[k]) != 1, k))
        line = [start]
        while line[-1] in near:
            at = line[-1]
            if not near[at]:
                del near[at]
                break
            to = min(near[at])
            near[at].discard(to)
            near[to].discard(at)
            if not near[at]:
                del near[at]
            line.append(to)
        if not near.get(line[-1], True):
            del near[line[-1]]
        points = [where[k] for k in line]
        kept = [points[0]]
        for p in points[1:-1]:
            if (p - kept[-1]).length > 0.035:
                kept.append(p)
        kept.append(points[-1])
        if sum((b - a).length for a, b in zip(kept, kept[1:])) > 0.03:
            lines.append(kept)
    return lines


def lining(into, shell):
    """The skin seen from within. It is cut along clean lines, never by whole triangles, and a padded
    strip lies over the edge of the headlining."""
    m = Part()
    spec, c = shell.spec, shell.c
    gap = 0.02
    front = c["screen"][0] - 0.02
    foot = c["screen"][0] - spec["cowl"]
    index, edge = {}, []

    def vert(p):
        key = (round(p.x, 4), round(p.y, 4), round(p.z, 4))
        if key not in index:
            index[key] = m.v(p)
        return index[key]

    def belt(p):
        return table(c["belt"], p.z)

    sides = windows.Side(shell)

    def inward(p, n):
        return p - n * (gap + (sunk(p.z, foot, 0.040, gap) - gap) * max(0.0, min(1.0, (n.y - 0.2) / 0.5)))

    def add(poly, mat, normal):
        ids = [vert(inward(p, n)) for p, n in poly]
        for k in range(1, len(ids) - 1):
            if len({ids[0], ids[k], ids[k + 1]}) == 3:
                m.face([ids[0], ids[k], ids[k + 1]], mat, none, out=-normal)

    def keep_above(poly, z, far_side, f):
        """Beyond z (backwards if far_side) only what has f at or above nought stays."""
        a, b, _ = split(poly, lambda p, n: (p.z - z) * far_side)
        out = [b] if b else []
        if a:
            high = split(a, f)[0]
            if high:
                out.append(high)
        return out

    for pts, ns, tag in shell.skin():
        if tag in ("glass", "under"):
            continue
        centre = (pts[0] + pts[1] + pts[2]) / 3
        normal = (ns[0] + ns[1] + ns[2]) / 3
        poly = list(zip(pts, ns))
        for f in (lambda p, n: p.z - front, lambda p, n: spec["back_of_glass"] - p.z, lambda p, n: p.y - spec["floor"] - 0.02):
            poly = split(poly, f)[0] if poly else []
        polys = [poly] if poly else []
        # where screen and side glass meet the dash's end stands; under the screen dash and cowl close the cabin
        if abs(centre.x) > 0.45:
            polys = [r for q in polys for r in keep_above(q, c["screen"][0] + 0.30, -1, lambda p, n: p.y - belt(p) - 0.005)]
        # nothing of the skin stays out in those corners, ahead of where the pillar begins
        polys = [r for q in polys for r in keep_above(q, c["screen"][0] + 0.14, -1, lambda p, n: 0.55 - abs(p.x))]
        polys = [r for q in polys for r in keep_above(q, c["screen"][0] + 0.22, -1,
                                                      lambda p, n: max(0.55 - abs(p.x), p.y - belt(p) - 0.15))]
        # inside the screen's own outline no skin is left standing
        polys = [r for q in polys for r in keep_above(q, c["screen"][0] + 0.32, -1,
                                                      lambda p, n: max(0.55 - abs(p.x), abs(p.x) - 0.74, p.y - belt(p) - 0.17))]
        polys = [r for q in polys for r in keep_above(q, c["screen"][0] + 0.26, -1, lambda p, n: p.y - spec["dash"]["crest"][1] + 0.02)]
        # the boot lid is not part of the cabin
        polys = [r for q in polys for r in keep_above(q, spec["rear"], 1, lambda p, n: p.y - belt(p) - 0.06)]
        polys = [r for q in polys for r in outside_of(q, windows.keeps(sides))]
        for q in polys:
            roof_from = spec.get("headlining_from", -9.0)
            head, rest, cut_ = split(q, lambda p, n: min(p.y - belt(p) - 0.22, (n.y - 0.72) * 0.4, p.z - roof_from))
            if len(cut_) == 2 and not windows.inside_glass(sides, (cut_[0][0] + cut_[1][0]) / 2):
                edge.append(tuple(inward(p, n) - n * 0.004 for p, n in cut_))
            if head:
                add(head, soft("head"), normal)
            if rest:
                high, low, _ = split(rest, lambda p, n: p.y - belt(p) + 0.02)
                if high and not (abs(centre.x) > .5 and centre.z < c["windows"][0][1]+.07
                                 and centre.y < sides.high(centre.z) + 0.02):
                    add(high, soft("pillar"), normal)
                if low:
                    upper, lower, _ = split(low, lambda p, n: p.y - belt(p) + 0.16)
                    if upper:
                        add(upper, soft("pk_dash" if spec["rough"] else "dash"), normal)
                    if lower:
                        add(lower, soft("dash_low"), normal)
    for line in strips(edge):
        tube(m, line, 0.008, soft("head"), 8)
    into.put(m)


def front_posts(m, shell, lip):
    """A continuous trim from cowl to roof, with separate inboard and door weather seals."""
    truck = shell.spec["rough"]
    sides = windows.Side(shell)
    if truck:
        bottom = ((.752, 1.216, -1.125), (.829, 1.203, -.953))
        top = ((.664, 1.694, -.658), (.715, 1.694, -.598))
    else:
        bottom = ((.747, .896, -.89), (.787, .896, -.699))
        top = ((.558, 1.39, -.119), (.61, 1.395, -.083))
    bottom, top = shell.spec.get("posts", (bottom, top))
    for s in (-1, 1):
        def pair(row):
            return [V(x*s,y,z) for x,y,z in row]
        lower, upper = pair(bottom), pair(top)
        out = V(s*.032, .018, -.022)
        # One moulding from the cowl up the screen, round in one curve and back along the roof's edge to
        # the rear pillar. Past the screen it stays under the headlining all the way, so that no line
        # of the two cutting each other shows.
        def edge(z):
            return (sides.at(s, z, windows.rail_top(sides, z), windows.RAIL - 0.006) - V(0, 0.008, 0),
                    sides.at(s, z, sides.high(z) - 0.002, windows.RAIL))
        start = sides.front[1] + 0.25
        corner = edge(sides.front[1] + 0.07)
        turned = edge(start)
        bend = [lower]
        for i in range(11):
            t = i / 10.0
            bend.append([low.lerp(up, 0.68).lerp(mid, t).lerp(mid.lerp(end, t), t)
                         for low, up, mid, end in zip(lower, upper, corner, turned)])
        inward = V(s*.034, .012, 0)
        outs = [out.lerp(inward, max(0.0, i - 1) / 10.0) for i in range(len(bend))]
        for z in windows.stations(start, sides.end[0] + 0.01, 0.07)[1:]:
            bend.append(list(edge(z)))
            outs.append(inward)
        def section(a, b, o):
            d = (b-a).normalized()*.008
            return [a+o, a+o*.15, a+d, b-d, b+o*.15, b+o]
        windows.sweep(m, [section(a, b, o) for (a, b), o in zip(bend, outs)], soft("pillar"))
        # the screen's rubber runs on up past the bend into the headlining
        run = [lower[0]+out*.15,upper[0]+out*.15,upper[0]+out*.15+V(s*.012,.03,.02)]
        if "posts" in shell.spec:
            # round with the moulding: run straight on, it stands off it as a second post
            run = [row[0]+o*.15 for row, o in zip(bend[:9], outs)]
        tube(m,run,.007,soft("rubber"))
        # A moulded triangular sail closes the lower corner against the door top.
        a = lower[1]
        c = a.lerp(upper[1], .31)
        p = a + V(.018*s,.004,.125)
        tri = [a,p,c]
        m.rings([tri,[v+V(s*.024,0,0) for v in tri]],soft("rubber"),none)
        # A lip behind the glass, aligned with the mirror plane rather than the pod.
        pos, yaw = mirror_places(shell)["MirrorRight" if s>0 else "MirrorLeft"]
        rot = ry(yaw)
        slab(lip if s>0 else m,pos-rot@V(0,0,.014),.184,.111,.024,.017,soft("rubber"),rot,4)


def frames(m, shell, posts, lip):
    """Rounded rubber round every pane: it closes the edge between the skin and the lining."""
    front_posts(posts,shell,lip)
    for chain in shell.glass_edges():
        # along the foot of the screen it lies lower, out of the way of the road
        foot = shell.c["screen"][0] - shell.spec["cowl"]
        # the two cuts at the foot of the screen leave a sliver of a pane in the corner, and a step
        # in the edge: neither gets rubber of its own
        if len(chain) < 10:
            continue
        # the side windows have frames of their own
        if abs(sum(p.x for p, _ in chain)) / len(chain) > 0.4:
            continue
        screen = shell.c["screen"][0]
        chain = [(p, n) for p, n in chain if not (abs(p.x) > 0.60 and p.z <= screen + 0.045)]
        pts = [p - n * sunk(p.z, foot, 0.040, 0.011) for p, n in chain]
        thin = [pts[0]]
        for p in pts[1:-1]:
            if (p - thin[-1]).length > 0.10:
                thin.append(p)
        thin.append(pts[-1])
        # where two cuts meet the edge doubles back on itself: the rubber runs straight past
        i = 1
        while i < len(thin) - 1:
            a, b = thin[i] - thin[i - 1], thin[i + 1] - thin[i]
            if a.length < 1e-5 or b.length < 1e-5 or a.angle(b) > 1.75 and min(a.length, b.length) < 0.12:
                del thin[i]
                i = max(1, i - 1)
            else:
                i += 1
        # The door returns are moulded into the straight posts.
        span = []
        for p in thin:
            if abs(p.x) > .42 and p.z < shell.c['windows'][0][1]+.09:
                if len(span)>2:
                    tube(m,span,.007,soft('rubber'))
                span=[]
            else:
                span.append(p)
        thin=span
        if len(thin) > 2:
            m.tube(thin, 0.0105, 8, soft("rubber"), none)


def pillars(m, shell):
    """A rounded end to the dash at the foot of each front pillar, up to the glass: it covers the
    corner where the cuts of screen and side glass leave teeth in the lining."""
    spec, c = shell.spec, shell.c
    d = spec["dash"]
    z = c["screen"][0] - spec["cowl"] + 0.13
    y = table(c["belt"], z) + 0.004
    for side in (1, -1):
        on, _ = shell.b.hit("side", z, y - 0.03, side)
        # on the pickup the dash comes further back: a slimmer end, clear of the vent
        wide = 0.052 if spec["rough"] else 0.088
        pillow(m, (on.x - side * (wide - 0.013), y - 0.028, z + 0.01), (wide, 0.056 if wide > 0.06 else 0.046, 0.20), soft("pk_dash" if spec["rough"] else "dash"),
               0.7, 32, 16, ry(side * 0.42))
        for k in range(3):
            at = V(on.x - side * (0.082 + 0.004 * k), y + 0.010, z - 0.03 + 0.03 * k)
            tube(m, [tuple(at + V(-0.028, 0, -0.008)), tuple(at + V(0.028, 0, 0.008))], 0.0035, gloss("piano"), 8)


def side_trim(car, leaf, shell):
    """Window frames, pillars, roof edge and sills. The frame and sill of the driver's own window go
    with the door (`leaf`); all else stays with the car."""
    sides = windows.Side(shell)
    door_front = door.MODELS["pickup" if shell.spec["rough"] else "saloon"]["front"]
    sill_colour = soft("pk_dash" if shell.spec["rough"] else "dash")
    for s in (1, -1):
        for opening, own in ((sides.front, s > 0), (sides.rear, False)):
            part = leaf if own else car
            windows.frame(part, sides, s, opening, soft("rubber"))
            windows.sill(part, sides, s, opening, sill_colour, door_front + 0.03 if own else -9.0)
        windows.b_pillar(car, sides, s, soft("pillar"))
        windows.c_pillar(car, sides, s, soft("pillar"))


def handles_and_belts(m, shell):
    """A grab handle over each passenger door, and the front seats' belts on the middle pillars."""
    sides = windows.Side(shell)
    mid = (sides.front[2] + sides.rear[0]) / 2
    front_z = sides.front[2] - 0.28
    rear_z = (sides.rear[0] + min(sides.rear[2], sides.rear[3])) / 2 + 0.03
    for s, z in ((-1, front_z), (-1, rear_z), (1, rear_z)):
        points = []
        for dz, lift, inset in ((-0.11, 0.034, 0.030), (-0.085, 0.020, 0.072), (0.0, 0.016, 0.078),
                                (0.085, 0.020, 0.072), (0.11, 0.034, 0.030)):
            points.append(tuple(sides.at(s, z + dz, sides.high(z + dz) + lift, inset)))
        rod(m, points, 0.0095, soft("pillar"), 8)
        for end in (points[0], points[-1]):
            pillow(m, end, (0.012, 0.017, 0.028), soft("head"), 0.6, 10, 6)
    for s in (1, -1):
        high = sides.high(mid) - 0.085
        belt = sides.belt(mid)

        def on(y, proud=0.010):
            return sides.at(s, mid, y, windows.pillar_inset(sides, mid, y) + 0.006 + proud)

        # the height adjuster, the ring the belt runs through and the belt down beside the seat
        pillow(m, tuple(on(high + 0.010, -0.008)), (0.007, 0.034, 0.016), soft("rubber"), 0.35, 12, 8)
        pillow(m, tuple(on(high, -0.001)), (0.007, 0.009, 0.028), gloss("gun"), 0.5, 12, 8)
        path = [on(high - 0.006, 0.006)] + [on(high + (belt - high) * t) for t in (0.33, 0.66, 1.0)]
        foot = V(s * (spec_seat(shell) + 0.235), shell.spec["floor"] + 0.10, mid - 0.03)
        path += [on(belt - 0.09, 0.012), foot]
        width, thick = V(0, 0, 0.023), V(0.0025, 0, 0)
        windows.sweep(m, [[p - width - thick, p + width - thick, p + width + thick, p - width + thick] for p in path],
                      soft("rubber"))


def spec_seat(shell):
    return shell.spec["seat"][0]


# ---------------------------------------------------------------- the furniture

def cowl(m, shell):
    """Closes the space between the foot of the screen and the front of the dash."""
    spec, c = shell.spec, shell.c
    z = c["screen"][0] - spec["cowl"] - 0.005
    fz, fy = spec["dash"]["front"]
    near, far, lip = [], [], []
    for i in range(17):
        x = -0.78 + 1.56 * i / 16
        top = (shell.height(x, z) or fy) - 0.042
        far.append(m.v(V(x, top, z)))
        # up to the bonnet from below: without it the road shows through the slit
        lip.append(m.v(V(x, (shell.height(x, z - 0.05) or top + 0.040) - 0.002, z - 0.05)))
        drop = 0.03 * max(0.0, abs(x) / spec["dash"]["half"] - 0.55) / 0.45
        near.append(m.v(V(x, fy - drop - 0.012, fz + 0.03)))
    for i in range(16):
        m.face([far[i], far[i + 1], near[i + 1], near[i]], soft("rubber") + ":k", none, out=V(0, 1, 0))
        m.face([lip[i], lip[i + 1], far[i + 1], far[i]], soft("rubber") + ":k", none, out=V(0, 0, 1))


def dashboard(m, shell):
    spec = shell.spec
    d = spec["dash"]
    rough = spec["rough"]
    wx = spec["wheel"]["at"][0]
    half = d["half"]
    top_colour = "pk_dash" if rough else "dash"
    band = "pk_cloth" if rough else "leather"

    def profile(x):
        t = abs(x) / half
        # the corners come down with the wings of the bonnet
        drop = 0.03 * max(0.0, t - 0.55) / 0.45
        fz, fy = d["front"]
        cz, cy = d["crest"]
        lz, ly = d["lip"]
        kz, ky = d["knee"]
        oz, oy = d["foot"]
        # in front of the driver the lip is drawn back to make room for the instruments
        inset = 0.045 * max(0.0, 1.0 - (abs(x - wx) / 0.23) ** 6)
        pts = [(fy - drop - 0.05, fz), (fy - drop, fz + 0.005), (cy - drop, cz), (ly - drop * 0.7, lz - inset),
               (ly - 0.035, lz + 0.012 - inset), (ly - 0.085, lz - 0.012 - inset), (ly - 0.11, lz - 0.028 - inset * 0.6),
               (ky + 0.04, kz), (ky, kz - 0.015), (oy, oz), (oy - 0.02, oz - 0.10), (fy - 0.20, fz - 0.01)]
        return smooth(pts, 2)

    def finish(j):
        k = j // 2
        if k in (4, 5):
            return soft(band)
        if k >= 7:
            return soft("dash_low")
        return soft(top_colour)

    xs = sorted({-half + 2 * half * i / 16 for i in range(17)} | {wx - 0.23, wx - 0.19, wx + 0.19, wx + 0.23})
    sweep(m, xs, profile, finish)
    # beyond its straight end the dash goes on as far as the bodyside, so that no slit is left at the door
    for side in (1, -1):
        end = [V(side * half, y, z) for y, z in profile(side * half)]
        wall = [V(side * max(half + 0.004, shell.half_width(p.y, p.z, 0.05)), p.y, p.z) for p in end]
        near, far = [m.v(p) for p in end], [m.v(p) for p in wall]
        middle = sum(end, V(0, 0, 0)) / len(end)
        for j in range(len(end)):
            k = (j + 1) % len(end)
            flat = (end[k] - end[j]).cross(V(side, 0, 0))
            m.face([near[j], far[j], far[k], near[k]], finish(j), none, out=flat if flat.dot((end[j] + end[k]) / 2 - middle) > 0 else -flat)
        m.face(near, soft("dash_low"), none, out=V(-side, 0, 0))
        m.face(far, soft("dash_low"), none, out=V(side, 0, 0))
    lz, ly = d["lip"]
    for x0, x1 in ((-half + 0.04, wx - 0.24), (wx + 0.24, half - 0.04)):
        stitches(m, (x0, ly - 0.012, lz + 0.011), (x1, ly - 0.012, lz + 0.011), soft("stitch"))
    # a metal blade under the band, from door to door
    tube(m, [(-half + 0.03, ly - 0.105, lz - 0.014), (-0.20, ly - 0.105, lz - 0.012), (0.12, ly - 0.105, lz - 0.012)],
         0.006 if not rough else 0.011, gloss("steel" if rough else "alloy"), 6)
    # the strip of light under it, on either side of the wheel; the game lights it after dark
    for x0, x1 in ((-half + 0.03, 0.12), (wx + 0.25, half - 0.05)):
        n = 8
        tube(m, [(x0 + (x1 - x0) * i / n, ly - (0.1225 if rough else 0.1165), lz - (0.0165 if rough else 0.0145)) for i in range(n + 1)], 0.0034 if rough else 0.0028, gloss("ambient"), 6)
    # the vents
    for x in (-half + 0.11, half - (0.122 if rough else 0.085), -0.19, 0.19 if wx > 0.3 else -0.19):
        if abs(x - 0.19) < 0.01:
            continue
        vent(m, (x, ly - 0.055, lz + 0.006), rough)
    vent(m, (-0.07, ly - 0.125, lz - 0.004), rough, 0.11)
    vent(m, (0.07, ly - 0.125, lz - 0.004), rough, 0.11)
    # the glove box, its seam and handle
    kz, ky = d["knee"]
    seam = [(-0.66, ly - 0.135, lz - 0.035), (-0.22, ly - 0.135, lz - 0.035), (-0.20, ky + 0.05, kz + 0.004),
            (-0.66, ky + 0.05, kz + 0.004), (-0.66, ly - 0.135, lz - 0.035)]
    tube(m, seam, 0.0035, soft("black"), 4)
    slab(m, (-0.44, ly - 0.17, lz - 0.026), 0.12, 0.028, 0.02, 0.012, gloss("gun"))
    if rough:
        rng = random.Random(7)
        fz, fy = d["front"]
        cz, cy = d["crest"]
        # murram dust lying in the corners of the dash top
        for _ in range(130):
            x = rng.choice((-1, 1)) * (half - abs(rng.gauss(0.0, 0.22))) * 0.93
            t = rng.random() * 0.7
            y = fy + (cy - fy) * t - 0.03 * max(0.0, abs(x) / half - 0.55) / 0.45
            z = fz + (cz - fz) * t
            q = Part()
            r = rng.uniform(0.002, 0.008)
            ids = [q.v((math.cos(a) * r, 0, math.sin(a) * r)) for a in (0.3, 2.2, 3.6, 5.2)]
            q.face(ids, soft("dust"), none, out=V(0, 1, 0))
            m.put(q, V(x, y + 0.0035, z))
        # a grab handle on the passenger's side of the dash, bare metal
        rod(m, [(-0.62, ly - 0.02, lz + 0.015), (-0.60, ly - 0.02, lz + 0.05), (-0.34, ly - 0.02, lz + 0.05), (-0.32, ly - 0.02, lz + 0.015)],
            0.012, gloss("steel"))


def vent(m, at, rough, w=0.13):
    x, y, z = at
    if rough:
        z += 0.011  # clear of the leaning face
        ring(m, (x, y, z), 0.038, 0.009, gloss("gun"), around=12, sides=4)
        slab(m, (x, y, z - 0.012), 0.066, 0.066, 0.01, 0.032, soft("black"))
        for dy in (-0.016, 0.004, 0.024):
            tube(m, [(x - 0.03, y + dy - 0.004, z - 0.004), (x + 0.03, y + dy - 0.004, z - 0.004)], 0.0035, soft("rubber"), 4)
        return
    slab(m, (x, y, z - 0.008), w, 0.045, 0.02, 0.016, gloss("piano"))
    for dy in (-0.01, 0.006):
        tube(m, [(x - w * 0.4, y + dy, z + 0.003), (x + w * 0.4, y + dy, z + 0.003)], 0.0028, gloss("alloy"), 4)
    pillow(m, (x, y - 0.001, z + 0.008), (0.006, 0.010, 0.005), gloss("gun"), 0.7, 8, 6)


def instruments(m, shell):
    """The hood over the dials and the pocket they sit in."""
    spec = shell.spec
    cl = spec["cluster"]
    x, y, z = cl["at"]
    w, h = cl["width"], cl["height"]
    top = "pk_dash" if spec["rough"] else "dash"
    q = Part()
    # the back plate behind the glass
    slab(q, (0, 0, -0.012), w + 0.03, h + 0.024, 0.016, 0.04, gloss("piano"))
    m.put(q, V(x, y, z), rx(-cl["tilt"]))
    # the hood: an arch swept from over the glass back into the dash
    rows = []
    for dz, lift, shrink, thick in ((0.040, -0.002, 1.0, 0.006), (0.037, 0.008, 1.02, 0.011), (-0.02, 0.014, 1.04, 0.014), (-0.085, -0.02, 1.04, 0.010)):
        arc = []
        for i in range(21):
            a = math.pi * i / 20
            cx = math.cos(a)
            sy = math.sin(a)
            px = math.copysign(abs(cx) ** 0.55, cx) * (w / 2 + 0.022) * shrink
            py = -h * 0.30 + (abs(sy) ** 0.55) * (h * 0.86 + 0.012) + lift * sy
            arc.append((px, py, dz))
        rows.append((arc, thick))
    outer_rows = [[V(x + px, y + py, z + dz) for px, py, dz in arc] for arc, _ in rows]
    inner_rows = [[V(x + px * 0.955, y + py - t, z + dz) for px, py, dz in arc] for (arc, t) in rows]
    loops = []
    for i in range(21):
        loops.append([r[i] for r in outer_rows] + [r[i] for r in reversed(inner_rows)])
    m.rings(loops, soft(top) + ":k", none, caps=True)
    # a chrome edge to the hood
    tube(m, [outer_rows[0][i] + V(0, -0.003, 0.001) for i in range(21)], 0.0025, gloss("gun"), 5)


def screen_and_stack(m, shell):
    spec = shell.spec
    s = spec["screen"]
    w, h = s["size"]
    rot = ry(s["yaw"]) @ rx(-s["tilt"])
    at = V(*s["at"])
    slab(m, at + rot @ V(0, 0, -0.012), w + 0.018, h + 0.018, 0.018, 0.018, gloss("piano"), rot)
    rod(m, [(at.x, at.y - h * 0.45, at.z - 0.03), (at.x, at.y - h * 0.75, at.z - 0.075)], 0.016, gloss("gun"))
    # the row of switches and the two dials below the middle vents
    lz, ly = spec["dash"]["lip"]
    y = ly - 0.188
    # laid on the face of the dash as it is there, not where it was once thought to be
    face = BVHTree.FromPolygons(m.verts, [f[0] for f in m.faces if ":dash" in f[1] or ":pk_dash" in f[1]])
    at, normal, _, _ = face.ray_cast(V(-0.09, y, lz + 0.3), V(0, 0, -1))
    row = Part()
    slab(row, (0, 0, 0.001), 0.30, 0.050, 0.014, 0.022, gloss("piano"))
    for x in (-0.115, 0.115):
        ring(row, (x, 0, 0.0085), 0.0165, 0.0022, gloss("alloy"), around=28, sides=6)
        slab(row, (x, 0, 0.0125), 0.029, 0.029, 0.020, 0.0144, soft("rubber"), None, 7)
        ring(row, (x, 0, 0.0205), 0.0128, 0.0010, gloss("alloy"), around=28, sides=6)
        tube(row, [(x, 0.0045, 0.0228), (x, 0.0110, 0.0228)], 0.0010, gloss("lit"), 6)
    for i, x in enumerate((-0.072, -0.036, 0.0, 0.036, 0.072)):
        slab(row, (x, 0.002, 0.0085), 0.030, 0.026, 0.008, 0.005, gloss("red" if i == 2 else "gun"), rx(-0.10))
        tube(row, [(x - 0.006, -0.0165, 0.0083), (x + 0.006, -0.0165, 0.0083)], 0.0010, gloss("lit"), 6)
    # the triangle of the hazard lamps on the red one
    tube(row, [(0.0, 0.0095, 0.0132), (-0.0085, -0.0045, 0.0118), (0.0085, -0.0045, 0.0118), (0.0, 0.0095, 0.0132)], 0.0009, gloss("lit"), 6)
    m.put(row, V(0, y, at.z), rx(-math.asin(normal.y)))


def steering_column(m, shell):
    spec = shell.spec
    wh = spec["wheel"]
    hub = V(*wh["at"])
    axis = V(0, math.sin(wh["tilt"]), math.cos(wh["tilt"]))
    rod(m, [hub - axis * 0.045, hub - axis * 0.20], [0.045, 0.055], soft("dash_low"), 12)
    pillow(m, hub - axis * 0.085, (0.075, 0.048, 0.055), soft("dash_low"), 0.45, 16, 8, rx(-wh["tilt"]))


def console(m, shell):
    spec = shell.spec
    rough = spec["rough"]
    top = spec["console"]
    floor = spec["floor"]
    z0 = spec["dash"]["knee"][0]
    z1 = spec["seat"][2] + 0.28
    body = "pk_dash" if rough else "dash"
    mid = (z0 + z1) / 2
    pillow(m, (0, (floor + top) / 2 - 0.02, mid), (0.125, (top - floor) / 2, (z1 - z0) / 2), soft(body), 0.16, 20, 12)
    # the padded arm rest at the back of it
    pillow(m, (0, top + 0.01, z1 - 0.17), (0.105, 0.045, 0.16), soft("pk_seat" if rough else "leather"), 0.35, 18, 10)
    stitches(m, (-0.085, top + 0.054, z1 - 0.29), (-0.085, top + 0.054, z1 - 0.06), soft("stitch"))
    stitches(m, (0.085, top + 0.054, z1 - 0.29), (0.085, top + 0.054, z1 - 0.06), soft("stitch"))
    lx, ly, lz = spec["lever"]
    slab(m, (0, ly - 0.014, lz + 0.02), 0.17, 0.22, 0.014, 0.05, gloss("steel" if rough else "piano"), rx(-math.pi / 2))
    # the gaiter round the lever
    for i, r in enumerate((0.052, 0.044, 0.035, 0.027)):
        pillow(m, (lx, ly - 0.005 + i * 0.012, lz), (r, 0.012, r * 1.15), soft("rubber" if rough else "leather_dark"), 0.6, 14, 6)
    # cup holders
    for x in (-0.048, 0.048):
        ring(m, (x, ly - 0.004, lz + 0.17), 0.036, 0.006, gloss("gun"), rx(math.pi / 2), 18, 6)
        slab(m, (x, ly - 0.02, lz + 0.17), 0.064, 0.064, 0.008, 0.031, soft("black"), rx(-math.pi / 2))
    if rough:
        # a bottle of water in one of them
        bx, by, bz = -0.048, ly - 0.02, lz + 0.17
        rod(m, [(bx, by + 0.02, bz), (bx, by + 0.15, bz)], 0.031, gloss("water"), 12)
        tube(m, [(bx, by + 0.15, bz), (bx, by + 0.19, bz)], [0.031, 0.013], gloss("water"), 12)
        tube(m, [(bx, by + 0.19, bz), (bx, by + 0.215, bz)], 0.0145, soft("green"), 10)
        tube(m, [(bx, by + 0.065, bz), (bx, by + 0.11, bz)], 0.0318, soft("white"), 12)
    # a telephone left on the console before the lever, screen up, and in the saloon a cup of coffee
    under = BVHTree.FromPolygons(m.verts, [f[0] for f in m.faces])
    px, pz = 0.02, lz - 0.17
    hit, up, _, _ = under.ray_cast(V(px, ly + 0.4, pz), V(0, -1, 0))
    if hit is not None and hit.y < ly + 0.05:
        turn = rx(-math.pi / 2 + math.atan2(up.z, up.y)) @ rz(0.22)
        slab(m, tuple(hit + up * 0.005), 0.074, 0.150, 0.0085, 0.011, gloss("gun"), turn, 4)
        slab(m, tuple(hit + up * 0.0094), 0.069, 0.145, 0.0012, 0.009, gloss("piano"), turn, 4)
    if not rough:
        cx, cy, cz = 0.048, ly - 0.016, lz + 0.17
        tube(m, [(cx, cy, cz), (cx, cy + 0.095, cz)], [0.0265, 0.0345], soft("white"), 28)
        tube(m, [(cx, cy + 0.030, cz), (cx, cy + 0.070, cz)], [0.0302, 0.0334], soft("leather"), 28)
        flat = rx(-math.pi / 2)
        slab(m, (cx, cy + 0.0965, cz), 0.074, 0.074, 0.007, 0.0369, soft("ext_dark"), flat, 8)
        slab(m, (cx, cy + 0.1035, cz), 0.064, 0.064, 0.009, 0.0319, soft("ext_dark"), flat, 8)
        slab(m, (cx, cy + 0.1082, cz + 0.022), 0.012, 0.004, 0.001, 0.0019, soft("black"), flat)
    # the handbrake's gate
    hx, hy, hz = spec["handbrake"]
    pillow(m, (hx, hy - 0.012, hz + 0.02), (0.028, 0.018, 0.065), soft("rubber"), 0.5, 12, 6)


PEDAL_LEAN = 0.92  # how far the pads lie back
PEDAL_HANG = 0.17  # from a pedal's hinge down to its pad


def bulkhead(m, shell):
    """What is found under a dash: the quilted mat on the bulkhead, the heater's box with its two outlets, a
    loom of cables clipped along, and the plate the left foot rests on."""
    spec = shell.spec
    floor, z, d = spec["floor"], spec["firewall"], spec["dash"]
    top = d["foot"][1] + 0.02
    for side in (1, -1):
        x0, x1 = side * 0.17, side * (shell.half_width(floor + 0.2, z + 0.01, 0.045))
        across, up = 6, 3
        for i in range(across):
            for j in range(up):
                w, h = abs(x1 - x0) / across, (top - floor - 0.03) / up
                pillow(m, (x0 + (x1 - x0) * (i + 0.5) / across, floor + 0.03 + h * (j + 0.5), z + 0.008), (w * 0.49, h * 0.49, 0.012), soft("quilt"), 0.35, 14, 6)
        # an outlet of the heater at the side of the middle box, blowing at the feet
        slab(m, (side * 0.150, floor + (top - floor) * 0.62, z + 0.20), 0.085, 0.055, 0.012, 0.010, soft("rubber"), ry(side * math.pi / 2))
        for k in range(3):
            y = floor + (top - floor) * 0.62 + (k - 1) * 0.014
            tube(m, [(side * 0.158, y, z + 0.168), (side * 0.158, y, z + 0.232)], 0.0022, gloss("gun"), 5)
    pillow(m, (0, (floor + top) / 2 + 0.03, z + 0.17), (0.150, (top - floor) / 2 + 0.03, 0.15), soft("dash_low"), 0.25, 20, 10)
    for k, thick in enumerate((0.0065, 0.0045)):
        y = top - 0.035 - 0.018 * k
        tube(m, [(-0.64 + 1.28 * i / 24, y - 0.006 * abs(math.sin(math.pi * i / 4)), z + 0.028 + 0.004 * k) for i in range(25)], thick, soft("black"), 7)
    for i in range(7):
        slab(m, (-0.64 + 1.28 * i / 6, top - 0.044, z + 0.036), 0.014, 0.046, 0.012, 0.004, soft("ext_grey"))


def mats(m, shell):
    """Ribbed rubber mats before both front seats, with the red soil that shoes bring in."""
    spec = shell.spec
    rng = random.Random(19)
    y = spec["floor"]
    z0, z1 = spec["firewall"] + 0.30, spec["seat"][2] - 0.28
    for side in (1, -1):
        x = side * spec["seat"][0]
        wide, long_ = 0.42, z1 - z0
        slab(m, (x, y + 0.001, (z0 + z1) / 2), wide, long_, 0.010, 0.05, soft("rubber"), rx(-math.pi / 2), 5)
        for k in range(9):
            at = x - wide / 2 + 0.05 + (wide - 0.10) * k / 8
            tube(m, [(at, y + 0.006, z0 + 0.05), (at, y + 0.006, z1 - 0.05)], 0.0022, soft("rubber"), 5)
        for _ in range(420 if spec["rough"] else 110):
            # thickest where the heels stand
            r = rng.uniform(0.0007, 0.0021)
            at = V(x + max(-0.19, min(0.19, rng.gauss(0.0, 0.10))), y + 0.0087, max(z0 + 0.02, min(z1 - 0.02, rng.gauss((z0 + z1) / 2, long_ * 0.24))))
            q = Part()
            q.face([q.v((math.cos(a) * r, 0, math.sin(a) * r * 1.4)) for a in (0.3, 1.5, 2.6, 3.9, 5.2)], soft("dust_soil"), none, out=V(0, 1, 0))
            m.put(q, at, ry(rng.random() * 6.0))


def feet(spec):
    """Where the pedals and the driver's legs are, for the model and for the game alike."""
    x, floor = spec["wheel"]["at"][0], spec["floor"]
    z = spec["firewall"] + 0.17
    seat_ = spec["seat"]
    return dict(floor=floor + 0.006, pad=[floor + 0.105, z], gas=x + 0.105, brake=x - 0.020, rest=x - 0.165, hang=PEDAL_HANG, lean=PEDAL_LEAN,
                hip=[0.108, seat_[1] + 0.052, seat_[2] + (0.040 if spec["rough"] else 0.005)], splay=0.75 if spec["rough"] else 0.45,
                leg=[0.385, 0.36] if spec["rough"] else [0.40, 0.385])


def pad(m, at, w, h, bars, mat="gun"):
    """A pedal's face: a metal plate with rubber ribs standing on it."""
    turn = rx(-PEDAL_LEAN)
    slab(m, tuple(at), w, h, 0.012, 0.012, gloss(mat), turn)
    for k in range(bars):
        v = (k + 0.5) / bars - 0.5
        rod(m, [tuple(at + turn @ V(u * w * 0.36, v * h * 0.86, 0.0065)) for u in (-1, 1)], 0.0036, soft("rubber"), 8)


def pedal(spec, wide, high, bars):
    """Hung from a hinge at the origin."""
    m = Part()
    face = V(0, -PEDAL_HANG, 0.0)
    rod(m, [(-0.022, 0, 0), (0.022, 0, 0)], 0.011, gloss("gun"), 12)
    rod(m, [(0, 0, 0), (0, -0.07, -0.022), (0, -PEDAL_HANG + 0.03, -0.028), (0, -PEDAL_HANG, -0.008)], 0.0075, gloss("gun"), 10)
    pad(m, face, wide, high, bars)
    return m


def pedals(m, shell):
    """What stands still about them: the hinges' bracket and the rest for the left foot."""
    f = feet(shell.spec)
    y, z = f["pad"]
    slab(m, ((f["gas"] + f["brake"]) / 2, y + PEDAL_HANG + 0.012, z - 0.028), 0.21, 0.045, 0.050, 0.012, soft("dash_low"))
    pad(m, V(f["rest"], y, z), 0.078, 0.17, 6)
    slab(m, (f["rest"], y - 0.022, z - 0.022), 0.084, 0.18, 0.034, 0.012, soft("dash_low"), rx(-PEDAL_LEAN))


def shoe(side):
    """A low trainer, the origin at the ankle, its toe along -Z; the sole's underside at y -0.088."""
    m = Part()
    # along the foot: (z, middle of the width, half width, top of the upper)
    table_ = [(0.058, 0.000, 0.016, -0.030), (0.052, 0.000, 0.026, 0.004), (0.035, 0.000, 0.034, 0.018), (0.000, 0.000, 0.037, 0.020),
              (-0.030, 0.001, 0.038, 0.012), (-0.060, 0.003, 0.040, -0.006), (-0.095, 0.005, 0.044, -0.024), (-0.130, 0.006, 0.047, -0.037),
              (-0.160, 0.005, 0.046, -0.044), (-0.185, 0.002, 0.040, -0.049), (-0.203, -0.002, 0.030, -0.055), (-0.213, -0.004, 0.016, -0.064)]
    loops, sole = [], []
    for z, mid, half, top in table_:
        mid *= side
        low = -0.072
        ring_, under = [], []
        for k in range(28):
            a = 2 * math.pi * k / 28
            c, d = math.cos(a), math.sin(a)
            h = (top - low) / 2
            # narrower towards the top, as a foot is
            w = half * (1.0 - 0.30 * max(0.0, d) ** 1.5 * min(1.0, h / 0.040))
            ring_.append(V(mid + w * math.copysign(abs(c) ** 0.75, c), low + h + h * math.copysign(abs(d) ** 0.75, d), z))
            spring = 0.010 * ease((-z - 0.15) / 0.07)  # the toe turns up a little
            under.append(V(mid + (half + 0.0035) * math.copysign(abs(c) ** 0.6, c), -0.076 + spring + 0.012 * math.copysign(abs(d) ** 0.35, d), z * 1.012))
        loops.append(ring_)
        sole.append(under)
    m.rings(loops, soft("shoe"), none, caps=True)
    m.rings(sole, soft("sole"), none, caps=True)
    # the tongue and the laces over it
    rod(m, [(0, 0.022, -0.026), (0.002 * side, 0.002, -0.056), (0.005 * side, -0.019, -0.092)], [0.013, 0.014, 0.012], soft("shoe"), 12)
    for z, y, w in ((-0.044, 0.018, 0.021), (-0.058, 0.009, 0.022), (-0.072, 0.001, 0.023), (-0.086, -0.006, 0.024)):
        rod(m, [((0.003 * side) - w, y - 0.012, z), (0.003 * side, y + 0.003, z - 0.003), ((0.003 * side) + w, y - 0.012, z)], 0.0026, soft("sole"), 8)
    # the padded collar and the sock in it
    ring(m, (0, 0.017, 0.010), 0.036, 0.0075, soft("shoe"), rx(math.pi / 2), 28, 10)
    return m


def trouser(length, sections, hem=False):
    """A trouser leg along -Z, +Y its upper side when it lies on a seat. sections: (share of the length,
    half width, height above the bone, depth below it)."""
    m = Part()
    around, rows = 40, 40

    def at(t, k):
        a = 2 * math.pi * k / around
        c, d = math.cos(a), math.sin(a)
        wide, up, down = (table([(q[0], q[n]) for q in sections], t) for n in (1, 2, 3))
        z = -length * t
        # folds: across, deepest at both ends where the leg bends, and a pressed line along the top
        deep = 0.0008 + 0.0034 * ((2 * t - 1) ** 2)
        fold = math.sin(z * 150 + 1.7 * math.sin(a + 0.5)) * (0.55 + 0.45 * math.cos(a + 1.2)) + 0.6 * math.sin(z * 83 - 2.0 * math.cos(a + 2.0))
        grow = deep * fold + 0.0016 * math.exp(-((a - math.pi / 2) / 0.10) ** 2) * math.sin(math.pi * t)
        return V(c * (wide + grow), d * ((up if d > 0 else down) + grow), z)

    m.rings([[at(i / rows, k) for k in range(around)] for i in range(rows + 1)], soft("trouser"), none, caps=False)
    for t, sign in ((0.0, 1.0), (1.0, -1.0)):
        # a rounded end with the outline of the leg there
        edge = [at(t, k) for k in range(around)]
        mid = V(0, 0, -length * t)
        reach = table([(q[0], q[1]) for q in sections], t) * (0.35 if hem and t > 0 else 0.85)
        loops = [edge] + [[mid + (p - mid) * math.cos(b) + V(0, 0, sign * reach * math.sin(b)) for p in edge]
                          for b in (math.pi / 2 * n / 7 for n in range(1, 7))]
        m.rings(loops, soft("trouser"), none, caps=True)
    if hem:
        w, up, down = sections[-1][1:]
        m.rings([[V(math.cos(a) * (w + g), math.sin(a) * ((up if math.sin(a) > 0 else down) + g), -length * f) for a in (2 * math.pi * k / 36 for k in range(36))]
                 for f, g in ((0.945, 0.000), (0.95, 0.0035), (0.985, 0.0045), (0.995, 0.0010))], soft("trouser"), none, caps=True)
    return m


THIGH = ((0.0, 0.090, 0.078, 0.070), (0.30, 0.086, 0.075, 0.066), (0.62, 0.075, 0.069, 0.064), (0.84, 0.066, 0.064, 0.060), (1.0, 0.064, 0.064, 0.058))
# the kneecap stands out in front, the calf behind: +Y of the shin is its front
SHIN = ((0.0, 0.064, 0.066, 0.058), (0.08, 0.063, 0.067, 0.058), (0.20, 0.059, 0.055, 0.062), (0.38, 0.060, 0.050, 0.070), (0.65, 0.054, 0.047, 0.060), (1.0, 0.050, 0.050, 0.054))


def loop(m, pts, thick, mat, sides=6):
    """A closed cord through the points: piping."""
    n = len(pts)
    rings = []
    side = None
    for i in range(n):
        d = (pts[(i + 1) % n] - pts[i - 1]).normalized()
        side = d.orthogonal().normalized() if side is None else (side - d * side.dot(d)).normalized()
        other = d.cross(side)
        rings.append([m.v(pts[i] + (side * math.cos(a) + other * math.sin(a)) * thick)
                      for a in (2 * math.pi * k / sides for k in range(sides))])
    # the frame comes round turned: join the last ring to the nearest corner of the first
    turn = min(range(sides), key=lambda o: sum((m.verts[rings[-1][k]] - m.verts[rings[0][(k + o) % sides]]).length
                                               for k in range(sides)))
    rings.append([rings[0][(k + turn) % sides] for k in range(sides)])
    for i in range(n):
        for k in range(sides):
            ids = [rings[i][k], rings[i][(k + 1) % sides], rings[i + 1][(k + 1) % sides], rings[i + 1][k]]
            mid = sum((m.verts[j] for j in ids), V(0, 0, 0)) / 4
            m.face(ids, mat, none, out=mid - (pts[i] + pts[(i + 1) % n]) / 2)


def padded(m, centre, radii, mat, lean, e=0.45, creases=(), around=30, rows=16):
    """A stuffed cushion, rotated by `lean`; creases are (height, depth) folds across it, in its own y
    or, for a flat one, z."""
    q = Part()
    pillow(q, (0, 0, 0), radii, mat, e, around, rows)
    axis = 2 if radii[1] < radii[2] else 1
    for p in q.verts:
        for at, deep in creases:
            d = (p[axis] - at - 0.012 * math.sin(p.x * 31)) / 0.017
            if abs(p.x) < radii[0] * 0.85:
                p *= 1.0 - deep * math.exp(-d * d) * (1.0 - (p.x / radii[0]) ** 2)
    m.put(q, V(*centre) if not isinstance(centre, type(V(0, 0, 0))) else centre, lean)


def rounded_path(w, h, r, n=6):
    pts = []
    for cx, cy, a0 in ((1, 1, 0), (-1, 1, 1), (-1, -1, 2), (1, -1, 3)):
        for i in range(n + 1):
            a = (a0 + i / n) * math.pi / 2
            pts.append((cx * (w / 2 - r) + math.cos(a) * r, cy * (h / 2 - r) + math.sin(a) * r))
    out = []
    for i, p in enumerate(pts):
        q = pts[(i + 1) % len(pts)]
        steps = max(1, int(math.hypot(q[0] - p[0], q[1] - p[1]) / 0.06))
        out += [(p[0] + (q[0] - p[0]) * k / steps, p[1] + (q[1] - p[1]) * k / steps) for k in range(steps)]
    return [p for i, p in enumerate(out) if math.hypot(p[0] - out[i - 1][0], p[1] - out[i - 1][1]) > 1e-4]


def hump(v, at, wide):
    return math.exp(-((v - at) / wide) ** 2)


def rounded_off(u, from_):
    """1 in the middle, falling like a quarter circle to 0 at the end."""
    t = max(0.0, (abs(u) - from_) / (1.0 - from_))
    return math.sqrt(max(0.0, 1.0 - t * t))


def sculpt(m, us, vs, front, back, finish, hard):
    """One closed upholstered body: front(u, v) and back(u, v) give its two faces, finish(u, v) the front's
    material. Every face is turned the way its neighbours are, however deep the folds."""
    near = [[m.v(front(u, v)) for v in vs] for u in us]
    far = [[m.v(back(u, v)) for v in vs] for u in us]

    def across(ids):
        a, b, c, d = (m.verts[i] for i in ids)
        return (c - a).cross(d - b)

    middle = (len(us) // 2, len(vs) // 2)

    def quad(grid, i, j):
        return [grid[i][j], grid[i + 1][j], grid[i + 1][j + 1], grid[i][j + 1]]

    away = m.verts[near[middle[0]][middle[1]]] - m.verts[far[middle[0]][middle[1]]]
    turn = 1.0 if across(quad(near, *middle)).dot(away) > 0 else -1.0
    for i in range(len(us) - 1):
        for j in range(len(vs) - 1):
            ids = quad(near, i, j)
            m.face(ids, finish((us[i] + us[i + 1]) / 2, (vs[j] + vs[j + 1]) / 2), none, out=across(ids) * turn)
            ids = quad(far, i, j)
            m.face(ids, hard, none, out=across(ids) * -turn)
    edge = [(i, 0) for i in range(len(us))] + [(len(us) - 1, j) for j in range(1, len(vs))]
    edge += [(i, len(vs) - 1) for i in range(len(us) - 2, -1, -1)] + [(0, j) for j in range(len(vs) - 2, 0, -1)]
    core = (m.verts[near[middle[0]][middle[1]]] + m.verts[far[middle[0]][middle[1]]]) / 2
    for k, (i, j) in enumerate(edge):
        q, w = edge[(k + 1) % len(edge)]
        ids = [near[i][j], near[q][w], far[q][w], far[i][j]]
        c = sum((m.verts[v] for v in ids), V(0, 0, 0)) / 4
        m.face(ids, hard, none, out=c - core)


ACROSS = sorted({s * v for s in (-1, 1) for v in (0.0, 0.12, 0.24, 0.36, 0.44, 0.475, 0.492, 0.508, 0.525, 0.56, 0.62, 0.68, 0.74, 0.80,
                                                  0.85, 0.90, 0.94, 0.97, 0.99, 1.0)})
SEAM = 0.50  # where the middle of a seat is sewn to its sides, as a share of half its width


def along_seat(channels, wide):
    """Lines from 0 to 1 that catch every sewn channel at its bottom and both its lips."""
    marks = [0.0, 0.008, 0.025, 0.05, 0.09, 0.93, 0.965, 0.985, 0.996, 1.0]
    for c in channels:
        marks += [c - wide * 1.7, c - wide * 0.7, c, c + wide * 0.7, c + wide * 1.7]
    return steps(0.0, 1.0, [v for v in marks if 0 <= v <= 1], 0.045)


def seat_colours(rough):
    """sides, middle, thread, shell"""
    return ("pk_seat", "pk_cloth", "stitch", "pk_dash") if rough else ("hide", "perf", "leather", "rubber")


def seat(m, shell, side):
    spec = shell.spec
    rough = spec["rough"]
    x, y, z = spec["seat"]
    x *= side
    sides, middle, thread, hard = seat_colours(rough)
    hug = 0.6 if rough else 1.0  # how far the sides stand out

    def finish(u, v):
        return soft(middle if abs(u) < SEAM else sides)

    def relief(u, v, channels, wide, deep):
        """The sewing: the seam down each side, and the channels across the middle between fuller rolls."""
        d = -0.0065 * hump(abs(u), SEAM, 0.022)
        if abs(u) < SEAM:
            inside = ease((SEAM - abs(u)) / 0.05)
            d += inside * sum(-deep * hump(v, c, wide * 0.75) for c in channels)
            d += 0.004 * inside
        return d

    # ---- the cushion: v runs from the back forward
    length = 0.515
    cuts = (0.20, 0.36, 0.52, 0.68) if not rough else (0.30, 0.58)

    def cushion(u, v, top):
        w = (0.222 + 0.018 * v) * (1.0 if v < 0.9 else 1.0 - 0.10 * ((v - 0.9) / 0.1) ** 2)
        pz = z + 0.225 - length * v
        edge = rounded_off(u, 0.80) * rounded_off(max(0.0, v), 0.86)
        if not top:
            return V(x + u * w * 0.93, y - 0.125 + 0.022 * v, pz + (0.03 if v > 0.98 else 0.0))
        lift = -0.030 + 0.030 * v
        lift += hug * 0.040 * ease((abs(u) - SEAM) / 0.26) * (0.75 + 0.25 * math.sin(math.pi * v))
        lift += relief(u, v, cuts, 0.016, 0.0065)
        return V(x + u * w, y - 0.105 + (0.105 + lift) * edge, pz)

    sculpt(m, ACROSS, along_seat(cuts, 0.016), lambda u, v: cushion(u, v, True), lambda u, v: cushion(u, v, False), finish, soft(hard))
    # the frame it slides on, its cover and the lever at its side
    pillow(m, (x, y - 0.150, z - 0.02), (0.195, 0.040, 0.215), soft(hard), 0.22, 24, 8)
    for dx in (-0.15, 0.15):
        slab(m, (x + dx, spec["floor"] + 0.022, z - 0.02), 0.040, 0.50, 0.030, 0.006, gloss("gun"), rx(math.pi / 2))
    outer = side * 0.212
    rod(m, [(x + outer, y - 0.128, z + 0.10), (x + outer * 1.03, y - 0.120, z - 0.06)], 0.0095, soft("black"), 10)

    # ---- the back: v runs up
    lean = rx(0.20)
    foot = V(x, y - 0.055, z + 0.200)
    tall = 0.675
    ribs = (0.22, 0.34, 0.46, 0.58, 0.70) if not rough else (0.30, 0.56)

    def half(v):
        """Half the width: drawn in at the waist, full at the shoulders, tapering to the neck."""
        return table([(0.0, 0.200), (0.15, 0.206), (0.35, 0.212), (0.60, 0.226), (0.76, 0.224), (0.88, 0.196), (0.96, 0.158), (1.0, 0.128)], v)

    def rest(u, v, face):
        edge = rounded_off(u, 0.80) * rounded_off(v, 0.90)
        if not face:
            return foot + lean @ V(u * half(v) * 0.955, tall * v, 0.004 + 0.050 * edge ** 0.6)
        deep = 0.046 + 0.013 * hump(v, 0.30, 0.20) - 0.006 * hump(v, 0.62, 0.16)
        strong = table([(0.0, 0.45), (0.14, 0.95), (0.50, 1.0), (0.70, 0.62), (0.86, 0.22), (1.0, 0.0)], v)
        deep += hug * 0.062 * strong * ease((abs(u) - SEAM) / 0.27)
        deep += relief(u, v, ribs, 0.012, 0.0065) * ease((0.93 - v) / 0.05)
        return foot + lean @ V(u * half(v), tall * v, -deep * edge)

    def back_finish(u, v):
        return soft(middle if abs(u) < SEAM and v < 0.82 else sides)

    sculpt(m, ACROSS, along_seat(ribs + (0.82,), 0.012), lambda u, v: rest(u, v, True), lambda u, v: rest(u, v, False), back_finish, soft(hard))

    def sew(point, places, gap=0.0):
        """Thread along a line of (u, v), lying on the leather."""
        for a, b in zip(places, places[1:]):
            stitches(m, point(*a), point(*b), soft(thread))

    lines = [k / 16 for k in range(17)]
    for s in (-1, 1):
        for away in (0.045, ):
            u = s * (SEAM + away)
            sew(lambda u, v: cushion(u, v, True) + V(0, 0.0006, 0), [(u, 0.10 + 0.78 * t) for t in lines])
            sew(lambda u, v: rest(u, v, True) + lean @ V(0, 0, -0.0006), [(u, 0.10 + 0.76 * t) for t in lines])

    # ---- the head rest: a slim wedge close over the shoulders
    neck = foot + lean @ V(0, tall + 0.004, -0.006)
    for dx in (-0.050, 0.050):
        tube(m, [neck + lean @ V(dx, -0.05, 0.004), neck + lean @ V(dx, 0.06, 0.004)], 0.0068, gloss("alloy"), 12)

    def head(u, v, face):
        w = table([(0.0, 0.106), (0.25, 0.118), (0.7, 0.113), (1.0, 0.086)], v)
        edge = rounded_off(u, 0.62) * rounded_off(2 * v - 1, 0.55)
        deep = (0.046 + 0.012 * hump(v, 0.55, 0.35) - 0.005 * hump(abs(u), 0.66, 0.035)) if face else -0.030
        return neck + lean @ V(u * w, 0.018 + 0.150 * v, -deep * edge - 0.010 * v)

    sculpt(m, ACROSS, steps(0.0, 1.0, (0.01, 0.04, 0.10, 0.18, 0.82, 0.90, 0.96, 0.99), 0.09), lambda u, v: head(u, v, True),
           lambda u, v: head(u, v, False), lambda u, v: soft(middle if abs(u) < 0.66 else sides), soft(sides))


def rear_seat(m, shell):
    """A bench shaped for two, with a flatter place between them."""
    spec = shell.spec
    rough = spec["rough"]
    z0, z1 = spec["rear_seat"]
    y = spec["seat"][1]
    w = shell.half_width(y, z0, 0.14)
    sides, middle, thread, hard = seat_colours(rough)
    places = 0.52  # the middle of each place, as a share of half the bench
    us = steps(-1.0, 1.0, [s * v for s in (-1, 1) for v in (0.17, 0.195, 0.21, 0.225, 0.25, 0.79, 0.815, 0.83, 0.845, 0.87, 0.96, 0.985)], 0.085)

    def own(u):
        """How far from the middle of a place, 1 at its seams."""
        return abs(abs(u) - places) / 0.31

    def finish(u, v):
        return soft(middle if own(u) < 1.0 and 0.08 < v < 0.84 else sides)

    def relief(u, v, cuts):
        d = -0.006 * hump(own(u), 1.0, 0.05) + 0.026 * ease((own(u) - 0.9) / 0.5)
        if own(u) < 1.0:
            d += sum(-0.006 * hump(v, c, 0.012) for c in cuts) * ease((1.0 - own(u)) / 0.1)
        return d

    low, high = (0.30, 0.52), (0.26, 0.42, 0.58, 0.74)

    def cushion(u, v, top):
        edge = rounded_off(u, 0.93) * rounded_off(v, 0.86)
        pz = z0 + 0.26 - 0.46 * v
        if not top:
            return V(u * w, y - 0.15, pz)
        return V(u * w, y - 0.12 + (0.105 + 0.025 * v + relief(u, v, low)) * edge, pz)

    lean = rx(0.16)

    def rest(u, v, face):
        edge = rounded_off(u, 0.93) * rounded_off(v, 0.90)
        return V(0, y - 0.03, z1 - 0.07) + lean @ V(u * w, 0.60 * v, -(0.055 + 0.012 * hump(v, 0.3, 0.2) + relief(u, v, high)) * edge if face else 0.05 * edge)

    sculpt(m, us, along_seat(low, 0.016), lambda u, v: cushion(u, v, True), lambda u, v: cushion(u, v, False), finish, soft(hard))
    sculpt(m, us, along_seat(high + (0.84,), 0.012), lambda u, v: rest(u, v, True), lambda u, v: rest(u, v, False), finish, soft(hard))
    for s in (-1, 1):
        pillow(m, V(0, y - 0.03, z1 - 0.07) + lean @ V(s * places * w, 0.655, -0.012), (0.120, 0.062, 0.042), soft(sides), 0.5, 26, 12, lean)


def ease(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3.0 - 2.0 * t)


def band(v, low, high, soft_=0.014):
    """1 between low and high, easing off over `soft_` at each end."""
    return ease((v - low) / soft_ + 0.5) * ease((high - v) / soft_ + 0.5)


def moulded(m, zs, ys, x_of, mat_of, thick=0.012, y_of=lambda z, t: t):
    """A closed shell over a grid: the face at x_of(z, t) and y_of(z, t), its back `thick` behind, edges joined."""
    front = [[m.v(V(x_of(z, y), y_of(z, y), z)) for y in ys] for z in zs]
    back = [[m.v(V(x_of(z, y) + math.copysign(thick, x_of(z, y)), y_of(z, y), z)) for y in ys] for z in zs]
    inward = V(-math.copysign(1.0, x_of(zs[0], ys[0])), 0, 0)
    for i in range(len(zs) - 1):
        for j in range(len(ys) - 1):
            ids = [front[i][j], front[i + 1][j], front[i + 1][j + 1], front[i][j + 1]]
            m.face(ids, mat_of((zs[i] + zs[i + 1]) / 2, (ys[j] + ys[j + 1]) / 2), none, out=inward)
            ids = [back[i][j], back[i + 1][j], back[i + 1][j + 1], back[i][j + 1]]
            m.face(ids, soft("dash_low"), none, out=-inward)
    edge = [(i, 0) for i in range(len(zs))] + [(len(zs) - 1, j) for j in range(1, len(ys))]
    edge += [(i, len(ys) - 1) for i in range(len(zs) - 2, -1, -1)] + [(0, j) for j in range(len(ys) - 2, 0, -1)]
    mid = V(x_of(zs[len(zs) // 2], ys[len(ys) // 2]), y_of(zs[len(zs) // 2], ys[len(ys) // 2]), zs[len(zs) // 2])
    for k, (i, j) in enumerate(edge):
        p, q = edge[(k + 1) % len(edge)]
        ids = [front[i][j], front[p][q], back[p][q], back[i][j]]
        c = sum((m.verts[v] for v in ids), V(0, 0, 0)) / 4
        m.face(ids, soft("dash_low"), none, out=c - mid)


def steps(low, high, marks, fine):
    """Grid lines from low to high, no more than `fine` apart, with a line at every mark."""
    marks = sorted({low, high, *(v for v in marks if low < v < high)})
    out = [low]
    for a, b in zip(marks, marks[1:]):
        n = max(1, int(math.ceil((b - a) / fine - 1e-6)))
        out += [a + (b - a) * k / n for k in range(1, n + 1)]
    return out


def doors(m, shell):
    spec, c = shell.spec, shell.c
    rough = spec["rough"]
    eye = spec["eye"]
    hide = "pk_cloth" if rough else "leather"
    pad = "rubber" if rough else "hide"
    low_hide = "pk_seat" if rough else "leather_dark"
    plastic = "pk_dash" if rough else "dash"
    firewall = spec["firewall"]
    bottom = spec["floor"] + 0.05
    for front, z0, z1 in ((True, firewall + 0.12, eye[2] + 0.24), (False, eye[2] + 0.29, spec["rear"] - 0.10)):
        belt = table(c["belt"], (z0 + z1) / 2)
        top = belt - 0.026
        arm = belt - 0.245
        rest0, rest1 = z0 + (0.20 if front else 0.04), z1 - 0.03
        pocket = (z0 + 0.24, z0 + 0.24 + (z1 - z0) * 0.5)
        hz, hy = z0 + 0.17, belt - 0.115
        lip = bottom + 0.125

        def y_of(z, t):
            """The lines of the card sweep up towards the front, most at the arm rest."""
            up = 0.052 * ease((z0 + 0.46 - z) / 0.42) if front else 0.0
            return t + up * ease((t - bottom) / (arm - bottom)) * ease((belt - 0.06 - t) / (belt - 0.06 - arm))

        def inset(z, y):
            v = 0.040
            # a bright line set into the card over the arm rest
            v += 0.004 * band(y, arm + 0.040, arm + 0.049, 0.004)
            # the roll along the sill, the padded band under it and the groove between them
            v += 0.016 * band(y, belt - 0.062, top + 0.02, 0.02) + 0.014 * band(y, arm + 0.055, belt - 0.085, 0.022)
            v -= 0.008 * band(y, belt - 0.078, belt - 0.068, 0.008)
            # the arm rest stands out
            v += 0.075 * band(y, arm - 0.038, arm + 0.016, 0.022) * band(z, rest0, rest1, 0.09)
            # the scuff strip along the foot of the card: three ribs
            for k in range(3):
                v += 0.004 * band(y, bottom + 0.004 + 0.011 * k, bottom + 0.009 + 0.011 * k, 0.003)
            # a padded panel let into the plastic between pocket and arm rest
            v += 0.010 * band(y, lip + 0.034, arm - 0.052, 0.014) * band(z, z0 + (0.27 if front else 0.05), z1 - 0.06, 0.03)
            # the pocket: a lip that stands out, the panel drawn back above it
            v += 0.048 * band(y, bottom + 0.035, lip, 0.018) * band(z, pocket[0], pocket[1], 0.06)
            v -= 0.016 * band(y, lip + 0.008, lip + 0.075, 0.016) * band(z, pocket[0], pocket[1], 0.06)
            if front:
                v -= 0.024 * band(y, hy - 0.030, hy + 0.028, 0.014) * band(z, hz - 0.075, hz + 0.070, 0.022)
            return v

        def x_of(z, y, side=1):
            return side * shell.half_width(y_of(z, y), z, inset(z, y))

        def finish(z, y):
            if y > belt - 0.062:
                return soft("rubber")
            if y > arm + 0.05:
                return soft(hide)
            if arm + 0.040 < y < arm + 0.049:
                return gloss("gun" if rough else "alloy")
            if front and band(y, hy - 0.030, hy + 0.028) * band(z, hz - 0.075, hz + 0.070) > 0.5:
                return gloss("piano")
            if abs(y - arm) < 0.04 and rest0 + 0.02 < z < rest1:
                return soft(pad)
            if lip + 0.030 < y < arm - 0.048 and z0 + (0.26 if front else 0.04) < z < z1 - 0.05:
                return soft(low_hide)
            if y < bottom + 0.036:
                return soft("rubber")
            return soft(plastic if y > lip + 0.01 else "dash_low")

        ys = steps(bottom, top, (*(bottom + v for v in (0.003, 0.007, 0.011, 0.014, 0.018, 0.022, 0.025, 0.029, 0.033, 0.036)), lip + 0.022, lip + 0.030, lip + 0.046,
                                 arm - 0.064, arm - 0.048, lip, lip + 0.075, arm - 0.038, arm + 0.016, arm + 0.036, arm + 0.040, arm + 0.049, arm + 0.053, hy - 0.03, hy + 0.028,
                                 belt - 0.085, belt - 0.068, belt - 0.062), 0.026 if front else 0.05)
        zs = steps(z0, z1, (rest0, rest1, pocket[0], pocket[1], hz - 0.075, hz + 0.070), 0.04 if front else 0.12)
        for side in (1, -1):
            moulded(m, zs, ys, lambda z, y: x_of(z, y, side), finish, y_of=y_of)

            def near(z, y, out=0.0):
                return V(x_of(z, y, side) - side * out, y_of(z, y), z)

            for a, b in zip(zs, zs[1:]):
                stitches(m, near(a, arm + 0.068, 0.0015), near(b, arm + 0.068, 0.0015), soft("stitch"))
                stitches(m, near(a, belt - 0.095, 0.0015), near(b, belt - 0.095, 0.0015), soft("stitch"))
            # the panel's own seam, all the way round
            zi = [z for z in zs if z0 + (0.29 if front else 0.07) < z < z1 - 0.075]
            for y in (lip + 0.044, arm - 0.062):
                for a, b in zip(zi, zi[1:]):
                    stitches(m, near(a, y, 0.0015), near(b, y, 0.0015), soft("stitch"))
            # a red reflector at the door's rear edge, for whoever comes up behind it open
            slab(m, tuple(near(z1 - 0.045, bottom + 0.075, 0.003)), 0.055, 0.018, 0.006, 0.004, gloss("red"), ry(-side * math.pi / 2))
            # the strip of light goes on from the dash along the foot of the band
            tube(m, [tuple(near(z, arm + 0.0535, 0.0015)) for z in zs[1:-1]], 0.0026, gloss("ambient"), 6)
            if not front:
                continue
            # the pull handle in its recess
            rod(m, [tuple(near(hz - 0.045, hy, 0.006)), tuple(near(hz - 0.02, hy, 0.022)), tuple(near(hz + 0.048, hy - 0.002, 0.020))],
                0.0095, gloss("steel" if rough else "alloy"), 12)
            # what is carried in the pocket: papers
            pz = (pocket[0] + pocket[1]) / 2
            for k, (dz, tall, colour) in enumerate(((-0.05, 0.050, "white"), (-0.035, 0.038, "yellow" if side > 0 else "white"))):
                slab(m, tuple(near(pz + dz, lip + 0.010 + tall * 0.2, 0.006 + 0.007 * k)), 0.150, tall + 0.05, 0.003, 0.002, soft(colour), ry(-side * math.pi / 2) @ rx(-0.10) @ rz(0.05 - 0.09 * k))
                # what is printed on them, too small to read: a heading and lines
                sheet, turn = Part(), ry(-side * math.pi / 2) @ rx(-0.10) @ rz(0.05 - 0.09 * k)
                high = (tall + 0.05) / 2
                slab(sheet, (-0.030, high - 0.011, 0.0017), 0.060, 0.007, 0.0008, 0.001, soft("bead_red" if k else "bead_green"))
                for row in range(4):
                    slab(sheet, (-0.008 - 0.007 * (row % 2), high - 0.021 - 0.0065 * row, 0.0017), 0.112 - 0.014 * (row % 2), 0.0022, 0.0008, 0.0008, soft("ext_grey"))
                m.put(sheet, near(pz + dz, lip + 0.010 + tall * 0.2, 0.006 + 0.007 * k), turn)
            # the window switches on a gloss plate in the arm rest
            sz = rest0 + 0.20
            top_of = arm + 0.020
            plate = near((sz), arm, 0.0) + V(-side * 0.004, 0.022, 0)
            pillow(m, tuple(plate), (0.030, 0.008, 0.075), gloss("piano"), 0.3, 18, 8)
            for k in range(2):
                for dx in (-0.012, 0.012):
                    pillow(m, tuple(plate + V(dx, 0.010, -0.035 + k * 0.035)), (0.0075, 0.0055, 0.012), gloss("gun"), 0.45, 10, 6)
                    top_ = plate + V(dx, 0.0158, -0.035 + k * 0.035)
                    tube(m, [tuple(top_ - V(0, 0, 0.004)), tuple(top_ + V(0, 0, 0.004))], 0.0009, gloss("lit"), 6)
            # the speaker: a grille in a bezel
            sp_z, sp_y = z0 + 0.13, lip + 0.02
            centre = near(sp_z, sp_y, 0.006)
            pillow(m, tuple(centre), (0.012, 0.078, 0.078), soft("grille"), 0.9, 28, 10)
            ring(m, tuple(centre - V(side * 0.006, 0, 0)), 0.078, 0.007, gloss("gun"), ry(math.pi / 2), 36, 8)


def floor_and_walls(m, shell):
    spec = shell.spec
    floor = spec["floor"]
    z0, z1 = spec["firewall"], spec["rear"]

    def panel(pts, mat, out):
        m.face([m.v(V(*p)) for p in pts], mat, none, out=V(*out))

    n = 8
    zs = [z0 + (z1 - z0) * i / n for i in range(n + 1)]
    xs = [-1.0, -0.66, -0.33, 0.0, 0.33, 0.66, 1.0]
    for a, b in zip(zs, zs[1:]):
        wa, wb = shell.half_width(floor + 0.25, a, 0.04), shell.half_width(floor + 0.25, b, 0.04)
        for u, v in zip(xs, xs[1:]):
            panel([(u * wa, floor, a), (v * wa, floor, a), (v * wb, floor, b), (u * wb, floor, b)], soft("carpet"), (0, 1, 0))
        # the sills below the doors
        for side in (1, -1):
            panel([(side * wa, floor, a), (side * wb, floor, b), (side * shell.half_width(floor + 0.2, b, 0.035), floor + 0.2, b),
                   (side * shell.half_width(floor + 0.2, a, 0.035), floor + 0.2, a)], soft("dash_low"), (-side, 0, 0))
    # the kick panels: the corners between the end of the dash and the front doors
    for side in (1, -1):
        zs2 = [z0 + 0.20 * i / 3 for i in range(4)]
        ys2 = [floor + (table(shell.c["belt"], z0) - 0.02 - floor) * i / 4 for i in range(5)]
        for a, b in zip(zs2, zs2[1:]):
            for low, high in zip(ys2, ys2[1:]):
                panel([(side * shell.half_width(y, z, 0.055), y, z) for y, z in ((low, a), (low, b), (high, b), (high, a))],
                      soft("dash_low"), (-side, 0, 0))
    for z, facing in ((z0, 1), (z1, -1)):
        top = table(shell.c["belt"], z) - (0.06 if facing > 0 else 0.02)
        w = shell.half_width(top - 0.05, z, 0.04)
        low = shell.half_width(floor + 0.2, z, 0.04)
        ys = [floor, floor + (top - floor) * 0.5, top]
        ws = [low, w, w]
        for i in range(2):
            for u, v in zip(xs, xs[1:]):
                panel([(u * ws[i], ys[i], z), (v * ws[i], ys[i], z), (v * ws[i + 1], ys[i + 1], z), (u * ws[i + 1], ys[i + 1], z)],
                      soft("carpet"), (0, 0, facing))
    # the parcel shelf under a sloping rear window
    end = spec["back_of_glass"]
    if end - z1 > 0.2:
        y = table(shell.c["belt"], z1) - 0.02
        steps = 4
        for i in range(steps):
            a, b = z1 + (end - z1) * i / steps, z1 + (end - z1) * (i + 1) / steps
            wa, wb = shell.half_width(y - 0.03, a, 0.03), shell.half_width(y - 0.03, b, 0.03)
            ya = min(y, (shell.height(0.0, a) or 9.0) - 0.04)
            yb = min(y, (shell.height(0.0, b) or 9.0) - 0.04)
            panel([(-wa, ya, a), (wa, ya, a), (wb, yb, b), (-wb, yb, b)], soft("cloth"), (0, 1, 0))


def visor(m, shell, side, z0, z1):
    """A sun visor folded up: a pad lying along the headlining, its back sunk into it all round, so
    that no edge of it cuts through; the hinge along its front."""
    def under(x, z, deep):
        return V(side * x, shell.height(side * x, z) - deep, z)

    rings = []
    for x, short, thick in ((0.190, 0.022, 0.028), (0.198, 0.006, 0.037), (0.215, 0.0, 0.040), (0.29, 0.0, 0.040),
                            (0.38, 0.0, 0.040), (0.455, 0.0, 0.040), (0.475, 0.008, 0.037), (0.485, 0.026, 0.028)):
        a, b = z0 + short, z1 - short
        zs = [a, a + 0.010] + [a + (b - a) * k / 4 for k in (1, 2, 3)] + [b - 0.010, b]
        face = [under(x, v, thick - (0.007 if v in (a, b) else 0.0)) for v in zs]
        back = [under(x, v, 0.012) for v in (b, (a + b) / 2, a)]
        rings.append(face + back)
    windows.sweep(m, rings, soft("head"))
    rod(m, [tuple(under(x, z0 - 0.006, 0.030)) for x in (0.19, 0.29, 0.38, 0.45)], 0.005, gloss("gun"), 6)


def overhead(m, shell):
    spec = shell.spec
    y, z = spec["visor"]
    for s in (-1, 1):
        visor(m, shell, s, z - 0.02, z + 0.11)
    # the lamp and the holder of the mirror
    slab(m, (0, y + 0.005, z + 0.13), 0.16, 0.085, 0.024, 0.03, soft("pillar"), rx(math.pi / 2 - 0.1))
    slab(m, (0, y - 0.01, z + 0.13), 0.07, 0.04, 0.012, 0.016, gloss("white"), rx(math.pi / 2 - 0.1))


def beads(shell):
    """(the beaded string under the inside mirror, its upper end): a part of its own, hung from that
    point, so that the game can let it swing."""
    spec = shell.spec
    mi = spec["mirror"]
    h = mi["size"][1]
    rot = ry(mi["yaw"]) @ rx(-mi["tilt"])
    at = V(*mi["at"])
    m = Part()
    # a beaded string hanging from the arm, in the colours of the flag
    rng = random.Random(5)
    colours = ["red", "white", "black", "white", "green", "white", "yellow"]
    start = at + rot @ V(0, -h * 0.5, -0.02)
    n = 18
    for i in range(n + 1):
        t = i / n
        # a loop, so two strands meeting in a little tassel
        for side in (-1, 1):
            p = start + V(side * 0.016 * math.sin(math.pi * t) + 0.004 * side * (1 - t), -0.135 * t, 0.004 * math.sin(3 * t))
            m.ball(p, (0.0054, 0.0064, 0.0054), 5, 3, gloss(colours[(i + (side > 0) * 2) % len(colours)]), none)
    end = start + V(0, -0.145, 0)
    m.ball(end, (0.011, 0.014, 0.011), 10, 6, gloss("red"), none)
    for _ in range(9):
        tube(m, [end + V(0, -0.008, 0), end + V(rng.uniform(-0.012, 0.012), -0.045, rng.uniform(-0.012, 0.012))], 0.0016, soft("red"), 3)
    m.verts = [v - start for v in m.verts]
    return m, start


def mirror_housing(m, shell):
    """The centre mirror's shell and arm; its glass is a part of its own."""
    spec = shell.spec
    mi = spec["mirror"]
    w, h = mi["size"]
    rot = ry(mi["yaw"]) @ rx(-mi["tilt"])
    at = V(*mi["at"])
    slab(m, at + rot @ V(0, 0, -0.018), w + 0.022, h + 0.022, 0.03, 0.03, gloss("piano"), rot)
    top = spec["visor"][0]
    z = mi["at"][2]
    above = (shell.height(0.0, z - 0.04) or top + 0.04) - 0.04
    rod(m, [at + rot @ V(0, 0, -0.035), V(at.x, above, z - 0.045)], 0.0095, soft("rubber"), 8)


def flag(m, shell):
    """A small Kenyan flag stuck in the lower corner of the screen, on the passenger's side."""
    c = shell.c
    z = c["screen"][0] + 0.17
    x = -0.52
    y = (shell.height(x, z) or 1.0) - 0.03
    slope = math.atan2((shell.height(x, z + 0.04) or y) - (shell.height(x, z - 0.04) or y), 0.08)
    rot = rx(-slope)
    w, h = 0.095, 0.063
    for low, high, colour in ((0.5, 0.21, "black"), (0.21, 0.15, "white"), (0.15, -0.15, "red"), (-0.15, -0.21, "white"), (-0.21, -0.5, "green")):
        q = Part()
        ids = [q.v((-w / 2, 0, -h * low)), q.v((w / 2, 0, -h * low)), q.v((w / 2, 0, -h * high)), q.v((-w / 2, 0, -h * high))]
        q.face(ids, soft(colour), none, out=V(0, 1, 0))
        m.put(q, V(x, y, z), rot)


def windscreen(shell):
    """What the glass itself shows: a tinted strip along the top and the faint image of the dash top
    low down. The colour's alpha is the strength, fading to nothing at the edges."""
    spec, c = shell.spec, shell.c
    foot, top = c["screen"][0] - spec["cowl"], c["screen"][1]
    m = Part()

    def sheet(z0, z1, nz, colour, strength):
        nx = 20
        rows = []
        for j in range(nz + 1):
            v = j / nz
            z = z0 + (z1 - z0) * v
            run = max(0.0, min(1.0, (z - foot) / (top - foot)))
            half = 0.72 + (0.53 - 0.72) * run
            row = []
            for i in range(nx + 1):
                u = i / nx
                x = half * (2 * u - 1)
                y = (shell.height(x, z) or table(c["top"], z)) - 0.008
                fade = min(1.0, min(u, 1 - u) * 7.0)
                row.append((m.v(V(x, y, z)), round(strength(x, v) * fade * 100)))
            rows.append(row)
        for a, b in zip(rows, rows[1:]):
            for i in range(nx):
                corners = [a[i], a[i + 1], b[i + 1], b[i]]
                m.faces.append(([k for k, _ in corners], "soft:%s" % colour, [(float(s), 0.0) for _, s in corners]))

    sheet(top - 0.22, top + 0.03, 6, "tint", lambda x, v: 0.55 * min(1.0, v * 1.4))
    # the dash top, seen in the glass above it: a little brighter over the speaker and the vents
    sheet(foot + 0.04, foot + 0.46, 8, "glare",
          lambda x, v: math.sin(math.pi * v) * (0.045 + 0.018 * math.exp(-((x - 0.1) / 0.1) ** 2)
                                               + 0.014 * math.sin(x * 17.0) * math.sin(v * 9.0)))
    return m


def keep_inside(shell, *parts):
    """Pulls in whatever of the window trim has come out through the skin or stands on it."""
    depth = shell.spec.get("trim_inside")
    if depth is None:
        return
    belt = shell.c["belt"]
    screen = shell.c["screen"]
    for part in parts:
        for i, v in enumerate(part.verts):
            # the screen and its posts: above the sill, from the cowl to the roof
            if not (screen[0] - 0.1 < v.z < screen[1] + 0.25 and v.y > table(belt, v.z) - 0.04):
                continue
            eye = V(0.0, 0.80, v.z + 0.12)
            way = v - eye
            far = way.length
            way.normalize()
            hit = shell.b.tree.ray_cast(eye, way)[0]
            if hit is not None and (hit - eye).length - depth < far:
                part.verts[i] = eye + way * ((hit - eye).length - depth)


def furniture(shell):
    """(sheets, fittings, rubber): the lining and floor are open sheets; every fitting is a closed
    solid; the rubber round the panes is apart so that the door can take its share."""
    sheets, m, rubber = Part(), Part(), Part()
    lining(sheets, shell)
    floor_and_walls(sheets, shell)
    cowl(sheets, shell)
    flag(sheets, shell)
    posts, lip = Part(), Part()
    frames(rubber, shell, posts, lip)
    side_trim(posts, lip, shell)
    keep_inside(shell, posts, rubber, sheets)
    pillars(m, shell)
    dashboard(m, shell)
    instruments(m, shell)
    screen_and_stack(m, shell)
    steering_column(m, shell)
    console(m, shell)
    pedals(m, shell)
    mats(m, shell)
    bulkhead(m, shell)
    for side in (1, -1):
        seat(m, shell, side)
    rear_seat(m, shell)
    first = len(m.verts)
    doors(m, shell)
    last = len(m.verts)
    overhead(m, shell)
    mirror_housing(m, shell)
    handles_and_belts(m, shell)
    # the grains of dust lie flat on the dash: sheets too
    fittings = Part()
    fittings.verts = m.verts
    fittings.door_verts = range(first, last)
    fittings.faces = [f for f in m.faces if ":dust" not in f[1]]
    dust = Part()
    dust.verts, dust.faces = m.verts, [f for f in m.faces if ":dust" in f[1]]
    base = len(sheets.verts)
    sheets.verts.extend(dust.verts)
    sheets.faces.extend(([base + i for i in idx], mat, uvs) for idx, mat, uvs in dust.faces)
    return sheets, fittings, rubber, posts, lip


# ---------------------------------------------------------------- the moving parts, each about its own origin

def rim_at(a, r):
    """A point of the rim's middle: a circle, flattened at six o'clock to clear the knees."""
    x, y = math.cos(a) * r, math.sin(a) * r
    low = -0.88 * r
    if y < low + 0.012:
        over = min((low + 0.012 - y) / 0.024, 1.0)
        y = low + 0.012 - 0.012 * (1 - (1 - over) ** 2)
    return V(x, y, 0)


def spoke(m, stations, mat):
    """A flat arm with rounded edges through stations of (middle, across, half width, half thickness)."""
    loops = []
    for at, across, wide, thick in stations:
        across = V(*across).normalized()
        ring_ = []
        for k in range(16):
            b = 2 * math.pi * k / 16
            c, d = math.cos(b), math.sin(b)
            ring_.append(V(*at) + across * (wide * math.copysign(abs(c) ** 0.55, c))
                         + V(0, 0, thick * math.copysign(abs(d) ** 0.55, d)))
        loops.append(ring_)
    m.rings(loops, mat, none, caps=True)


def steering_wheel(spec):
    """In the plane XY, its column along +Z; +Y is twelve o'clock."""
    r = spec["wheel"]["radius"]
    rough = spec["rough"]
    m = Part()
    around, sides = 96, 16
    loops = []
    for i in range(around):
        a = 2 * math.pi * i / around
        middle = rim_at(a, r)
        out = middle.normalized()
        # swellings for the thumbs above the side spokes, where the hands do not lie
        swell = 1.0 + 0.16 * sum(math.exp(-((a - at) / 0.13) ** 2) for at in (math.radians(47), math.radians(133)))
        loops.append([middle + out * (RIM * swell * math.cos(b)) + V(0, 0, RIM * swell * math.sin(b))
                      for b in (2 * math.pi * k / sides for k in range(sides))])
    m.rings(loops + [loops[0]], soft("wheel"), none, caps=False)
    # where two lengths of the leather meet
    for a in (math.radians(68), math.radians(112), math.radians(-38), math.radians(218)):
        middle = rim_at(a, r)
        ring(m, middle, RIM + 0.0002, 0.0011, soft("black"), rz(a) @ rx(math.pi / 2), 18, 4)
    # the seam that sews the leather on, along the inside of the rim
    for i in range(110):
        a = 2 * math.pi * i / 110
        ends = []
        for turn, lift in ((-0.012, 0.0045), (0.012, -0.0045)):
            middle = rim_at(a + turn, r)
            ends.append(middle - middle.normalized() * (RIM * math.cos(lift / RIM) + 0.0002) + V(0, 0, RIM * math.sin(lift / RIM)))
        tube(m, ends, 0.0011, soft("stitch" if not rough else "black"), 3)
    metal = gloss("gun" if rough else "alloy")
    for side in (-1, 1):
        # the side arms: a dark one that carries, a bright blade over its lower edge
        spoke(m, [((side * 0.045, -0.004, -0.010), (0, 1, 0), 0.030, 0.010), ((side * 0.085, -0.004, -0.011), (0, 1, 0), 0.024, 0.009),
                  ((side * (r - 0.030), 0.002, -0.006), (0, 1, 0), 0.021, 0.008), ((side * (r - 0.006), 0.006, 0), (0, 1, 0), 0.026, 0.010)],
              soft("wheel"))
        spoke(m, [((side * 0.058, -0.031, 0.002), (0, 1, 0), 0.0050, 0.0035), ((side * 0.095, -0.029, 0.000), (0, 1, 0), 0.0045, 0.0035),
                  ((side * (r - 0.024), -0.021, 0.002), (0, 1, 0), 0.0035, 0.0030)], metal)
        # switches on a pad of their own
        slab(m, (side * 0.098, 0.001, 0.0005), 0.046, 0.034, 0.007, 0.011, gloss("piano"))
        for dy in (-0.0085, 0.0085):
            slab(m, (side * 0.092, 0.001 + dy, 0.0045), 0.026, 0.0105, 0.0042, 0.004, soft("rubber"))
            tube(m, [(side * 0.092 - 0.0028, 0.001 + dy, 0.0060), (side * 0.092 + 0.0028, 0.001 + dy, 0.0060)], 0.0008, gloss("lit"), 6)
        rod(m, [(side * 0.1135, 0.001, 0.002), (side * 0.1135, 0.001, 0.0065)], 0.0048, metal, 14)
        # the lower arm, in two
        spoke(m, [((side * 0.022, -0.045, -0.008), (1, 0, 0), 0.011, 0.007), ((side * 0.026, -0.095, -0.006), (1, 0, 0), 0.0085, 0.006),
                  ((side * 0.032, -0.88 * r + 0.004, 0), (1, 0, 0), 0.012, 0.008)], metal)
    # the cover over the air bag: a shield, a groove round it, the lid
    pillow(m, (0, -0.004, -0.010), (0.070, 0.060, 0.028), soft("rubber" if rough else "dash"), 0.42, 40, 16)
    pillow(m, (0, -0.002, 0.0095), (0.0585, 0.0475, 0.0125), soft("black"), 0.42, 40, 10)
    pillow(m, (0, -0.002, 0.0095), (0.0565, 0.0455, 0.0145), soft("pk_dash" if rough else "wheel"), 0.42, 40, 14)
    # our own mark, the V of the grilles, standing on the cover
    for s in (-1, 1):
        spoke(m, [((s * 0.0150, 0.0120, 0.0236), (1, 0, 0), 0.0036, 0.0020), ((s * 0.0082, 0.0005, 0.0240), (1, 0, 0), 0.0032, 0.0021),
                  ((s * 0.0014, -0.0110, 0.0240), (1, 0, 0), 0.0028, 0.0020)], gloss("alloy"))
    return m


def needle(spec):
    """Pointing along +Y from the origin."""
    r = spec["cluster"]["dial"]
    m = Part()
    tube(m, [(0, -0.012, 0), (0, 0.0, 0), (0, r * 0.93, 0)], [0.0028, 0.0026, 0.0013], gloss("red"), 8)
    m.ball(V(0, 0, 0.003), (0.0075, 0.0075, 0.004), 20, 8, gloss("gun"), none)
    return m


def stalk(side):
    """A lever out of the column to one side, the origin at its pivot."""
    m = Part()
    pts = [(0.045 * side, 0, 0), (0.10 * side, 0.006, 0.010), (0.165 * side, 0.016, 0.022)]
    tube(m, pts, [0.011, 0.009, 0.012], soft("wheel"), 10)
    rod(m, [pts[2], (0.182 * side, 0.020, 0.027)], 0.0128, soft("dash_low"), 10)
    ring(m, (0.168 * side, 0.018, 0.0245), 0.0125, 0.002, gloss("alloy"), ry(math.pi / 2), 14, 4)
    return m


def gear_lever(spec):
    m = Part()
    rough = spec["rough"]
    h = 0.20 if rough else 0.105
    tube(m, [(0, 0.02, 0), (0, h, 0.012)], 0.0095, gloss("steel" if rough else "alloy"), 10)
    pillow(m, (0, h + 0.025, 0.014), (0.029, 0.036, 0.035), soft("rubber" if rough else "leather_dark"), 0.6, 18, 10)
    ring(m, (0, h + 0.002, 0.012), 0.014, 0.004, gloss("alloy"), rx(math.pi / 2), 16, 6)
    return m


def handbrake(spec):
    """Lying along -Z... the grip points forward from its pivot at the back."""
    m = Part()
    rod(m, [(0, 0, 0.06), (0, 0.035, -0.06)], 0.012, gloss("gun"), 8)
    rod(m, [(0, 0.035, -0.06), (0, 0.062, -0.145)], 0.019, soft("rubber" if spec["rough"] else "leather_dark"), 12)
    pillow(m, (0, 0.066, -0.168), (0.009, 0.009, 0.008), gloss("alloy"), 0.8, 10, 6)
    return m


def rounded_glass(w, h, mat, corner, mirrored=False):
    """A flat pane facing +Z with texture coordinates over it; a mirror's run right to left."""
    m = Part()
    pts = []
    for cx, cy, a0 in ((1, 1, 0), (-1, 1, 1), (-1, -1, 2), (1, -1, 3)):
        for i in range(5):
            a = (a0 + i / 4) * math.pi / 2
            pts.append((cx * (w / 2 - corner) + math.cos(a) * corner, cy * (h / 2 - corner) + math.sin(a) * corner))

    def uv(x, y):
        u = x / w + 0.5
        return (1.0 - u if mirrored else u, y / h + 0.5)

    ids = [m.v((x, y, 0)) for x, y in pts]
    centre = m.v((0, 0, 0))
    for i in range(len(ids)):
        j = (i + 1) % len(ids)
        tri = [centre, ids[i], ids[j]]
        m.faces.append((tri, mat, [uv(m.verts[k].x, m.verts[k].y) for k in tri]))
    return m


def cloth(m, middle, z0, z1, radius, colour, creases, around=30, rows=26, close=(True, False)):
    """A length of sleeve along Z. radius(t) and creases(t), its depth of folds in m, run from 0 at z0 to 1."""
    loops = []
    for i in range(rows + 1):
        t = i / rows
        z = z0 + (z1 - z0) * t
        loop_ = []
        for k in range(around):
            a = 2 * math.pi * k / around
            # folds that run round the arm at a slant and die out on its far side
            fold = math.sin(z * 190 + 1.6 * math.sin(a + 0.6)) * (0.55 + 0.45 * math.cos(a - 1.1)) \
                + 0.6 * math.sin(z * 97 - 2.0 * math.cos(a + 2.0))
            r = radius(t) + creases(t) * fold
            loop_.append(V(middle.x + math.cos(a) * r, middle.y + math.sin(a) * r, z))
        loops.append(loop_)
    m.rings(loops, soft(colour), none, caps=False)
    for at, z, shut in ((0.0, z0, close[0]), (1.0, z1, close[1])):
        if shut:
            m.ball(V(middle.x, middle.y, z), (radius(at) * 0.995,) * 3, around, 12, soft(colour), none)


def limb(length, r0, r1, colour):
    """An upper arm in its sleeve, along -Z from the shoulder, rounded at both ends."""
    m = Part()
    cloth(m, V(0, 0, 0), 0.0, -length, lambda t: r0 + (r1 - r0) * t + 0.005 * math.sin(math.pi * min(t * 1.5, 1.0)), colour,
          lambda t: 0.0008 + 0.0024 * t * t, close=(True, True))
    return m


def mirrored(part):
    q = Part()
    q.verts = [V(-p.x, p.y, p.z) for p in part.verts]
    q.faces = [(idx[::-1], mat, uvs[::-1]) for idx, mat, uvs in part.faces]
    return q


def moving(shell, mirrors=None):
    """{name: (part, origin, rotation about (x, y) in Godot)}"""
    spec = shell.spec
    out = {}
    wh, cl, sc, mi = spec["wheel"], spec["cluster"], spec["screen"], spec["mirror"]
    out["SteeringWheel"] = (steering_wheel(spec), wh["at"], (-wh["tilt"], 0.0))
    tilt = rx(-cl["tilt"])
    out["Cluster"] = (rounded_glass(cl["width"], cl["height"], gloss("glass"), 0.03), cl["at"], (-cl["tilt"], 0.0))
    for name, key in (("NeedleSpeed", "speed"), ("NeedleRevs", "revs")):
        at = V(*cl["at"]) + tilt @ V(cl[key][0], cl[key][1], 0.006)
        out[name] = (needle(spec), tuple(at), (-cl["tilt"], 0.0))
    st = spec["stalks"]["at"]
    out["StalkRight"] = (stalk(1), st, (-wh["tilt"], 0.0))
    out["StalkLeft"] = (stalk(-1), st, (-wh["tilt"], 0.0))
    out["GearLever"] = (gear_lever(spec), spec["lever"], (0.0, 0.0))
    out["Handbrake"] = (handbrake(spec), spec["handbrake"], (0.0, 0.0))
    out["Screen"] = (rounded_glass(sc["size"][0], sc["size"][1], gloss("glass"), 0.012), sc["at"], (-sc["tilt"], sc["yaw"]))
    out["MirrorCentre"] = (rounded_glass(mi["size"][0], mi["size"][1], gloss("glass"), 0.024, True), mi["at"], (-mi["tilt"], mi["yaw"]))
    for name, (at, yaw) in (mirror_places(shell) if mirrors is None else mirrors).items():
        out[name] = (rounded_glass(0.165, 0.094, gloss("glass"), 0.014, True), tuple(at), (0.0, yaw))
    f = feet(spec)
    for name, x, wide, high, bars in (("PedalGas", f["gas"], 0.050, 0.125, 6), ("PedalBrake", f["brake"], 0.092, 0.060, 3)):
        out[name] = (pedal(spec, wide, high, bars), (x, f["pad"][0] + PEDAL_HANG, f["pad"][1]), (0.0, 0.0))
    for name, side in (("R", 1), ("L", -1)):
        out["Thigh" + name] = (trouser(f["leg"][0], THIGH), (0, 0, 0), (0.0, 0.0))
        out["Shin" + name] = (trouser(f["leg"][1], SHIN, True), (0, 0, 0), (0.0, 0.0))
        out["Shoe" + name] = (shoe(side), (0, 0, 0), (0.0, 0.0))
    string, top = beads(shell)
    out["Beads"] = (string, tuple(top), (0.0, 0.0))
    up = spec["arm"][0]
    for name in ("R", "L"):
        out["ArmUpper" + name] = (limb(up, 0.056, 0.0575, "sleeve"), (0, 0, 0), (0.0, 0.0))
    return out


# ---------------------------------------------------------------- shading, objects and files

def directions(n=24):
    out = []
    for i in range(n):
        z = 1.0 - (i + 0.5) / n
        r = math.sqrt(1.0 - z * z)
        a = i * 2.39996
        out.append(V(math.cos(a) * r, math.sin(a) * r, z))
    return out


DIRS = directions()


def occlusion(tree, p, n):
    """0 open, 1 shut in: baked into the colours, as the sky's light does not know of walls."""
    t = n.orthogonal().normalized()
    u = n.cross(t)
    start = p + n * 0.006
    hit = 0.0
    for d in DIRS:
        w = t * d.x + u * d.y + n * d.z
        where, _, _, dist = tree.ray_cast(start, w, 0.32)
        if where is not None:
            hit += 1.0 - 0.5 * dist / 0.32
    return hit / len(DIRS)


# the game gives each name a material of its own, by name
SURFACES = {
    "dash": "SoftPlastic", "dash_low": "SoftPlastic", "pk_dash": "SoftPlastic", "rubber": "SoftPlastic",
    "piano": "GlossBlack", "water": "GlossBlack", "alloy": "Metal", "gun": "Metal", "steel": "Metal",
    "leather": "Leather", "hide": "Leather", "leather_dark": "Leather", "wheel": "Leather", "perf": "Perforated",
    "seat": "Cloth", "cloth": "Cloth", "pk_seat": "Cloth", "pk_cloth": "Cloth", "sleeve": "Cloth", "cuff": "Cloth", "trouser": "Cloth", "shoe": "Leather", "sole": "SoftPlastic",
    "head": "Headlining", "pillar": "Headlining", "carpet": "Carpet", "quilt": "Cloth", "grille": "Grille",
    "tint": "Tint", "glare": "Tint", "ambient": "Ambient", "lit": "Backlight",
}


def surface(mat):
    finish, colour = mat.split(":")[:2]
    if finish in ("paint", "skin"):
        return finish
    if colour == "glass":
        return "Screen"
    return SURFACES.get(colour, "GlossBlack" if finish == "gloss" else "SoftPlastic")


def to_object(name, part, tree, spec, at=(0, 0, 0), rot=(0.0, 0.0), ao=0.55, blend=None):
    data = bpy.data.meshes.new(name)
    used = sorted({i for f in part.faces for i in f[0]})
    index = {old: new for new, old in enumerate(used)}
    verts = [(part.verts[i].x, -part.verts[i].z, part.verts[i].y) for i in used]
    data.from_pydata(verts, [], [[index[i] for i in f[0]] for f in part.faces])
    mats = sorted({surface(f[1]) for f in part.faces})
    for n in mats:
        data.materials.append(bpy.data.materials.get(n) or bpy.data.materials.new(n))
    assert len(data.polygons) == len(part.faces), name
    data.polygons.foreach_set("material_index", [mats.index(surface(f[1])) for f in part.faces])
    data.polygons.foreach_set("use_smooth", [True] * len(part.faces))
    uv = data.uv_layers.new(name="UVMap")
    flat = []
    for _, _, uvs in part.faces:
        for u, v in uvs:
            flat += [u, v]
    uv.data.foreach_set("uv", flat)
    if blend is not None:
        # how far each point goes with the second of two bones
        second = data.uv_layers.new(name="Blend")
        second.data.foreach_set("uv", [v for idx, _, _ in part.faces for i in idx for v in (blend[i], 0.0)])
    data.update()
    data.set_sharp_from_angle(angle=math.radians(55))
    normals = [V(0, 0, 0) for _ in part.verts]
    for idx, _, _ in part.faces:
        pts = [part.verts[i] for i in idx]
        n = V(0, 0, 0)
        for a, b in zip(pts, pts[1:] + pts[:1]):
            n += V((a.y - b.y) * (a.z + b.z), (a.z - b.z) * (a.x + b.x), (a.x - b.x) * (a.y + b.y))
        for i in idx:
            normals[i] += n
    shade = {}
    origin = V(*at)
    colours = []
    rng = random.Random(11)
    for fi, (idx, mat, _) in enumerate(part.faces):
        colour = mat.split(":")[1]
        base = linear(COLOURS[colour])
        for i in idx:
            f = 1.0
            if tree is not None and ao > 0:
                if i not in shade:
                    n = normals[i].normalized()
                    shade[i] = 1.0 - ao * occlusion(tree, part.verts[i] + origin, n) if n.length > 0.5 else 1.0
                f = shade[i]
            c = [v * f for v in base]
            if colour in ("pk_dash", "carpet", "dash_low", "dash") and tree is not None:
                # dust settles on what looks up, most in the footwells
                up = max(0.0, normals[i].normalized().y)
                k = up * (0.22 if colour == "carpet" else 0.05) * (1.0 if spec["rough"] else 0.3) * (0.6 + 0.4 * math.sin(part.verts[i].x * 23 + part.verts[i].z * 31))
                c = [a * (1 - k) + b * k for a, b in zip(c, linear(COLOURS["dust"]))]
            alpha = 1.0
            if colour in ("tint", "glare"):
                # these carry their strength where others carry a texture coordinate
                alpha = part.faces[fi][2][list(idx).index(i)][0] / 100.0
            colours += [c[0], c[1], c[2], alpha]
    attr = data.color_attributes.new("Color", "FLOAT_COLOR", "CORNER")
    attr.data.foreach_set("color", colours)
    obj = bpy.data.objects.new(name, data)
    obj.location = (at[0], -at[2], at[1])
    obj.rotation_euler = (rot[0], 0.0, rot[1])
    bpy.context.scene.collection.objects.link(obj)
    return sum(len(f[0]) - 2 for f in part.faces)


def tree_of(parts):
    verts, tris = [], []
    for part in parts:
        base = len(verts)
        verts.extend(part.verts)
        for idx, _, _ in part.faces:
            for i in range(1, len(idx) - 1):
                tris.append((base + idx[0], base + idx[i], base + idx[i + 1]))
    return BVHTree.FromPolygons(verts, tris)


def clear():
    for group in (bpy.data.objects, bpy.data.meshes, bpy.data.materials):
        for item in list(group):
            group.remove(item)


def doors_share(name, shell, sheets, fittings, rubber, outside):
    """Takes out of the cabin what belongs to the driver's door: {object: part}, what stays, the hinge."""
    kind = name.split("_")[0]
    ring = door.outline(kind, shell.b)
    tree = shell.b.tree

    def centre(points):
        return sum(points, V(0, 0, 0)) / len(points)

    def near_skin(points):
        at = centre(points)
        if at.x < 0.3:
            return False
        x = door.side_x(tree, at.y, at.z)
        return x is not None and at.x >= x - 0.12

    # the outer mirror goes whole, though it stands out past the door's outline
    glass = mirror_places(shell)["MirrorRight"][0]
    shell_stays, mirror = Part(), Part()
    for part, whole in ((shell_stays, False), (mirror, True)):
        part.verts = outside.verts
    for face in outside.faces:
        at = centre([outside.verts[i] for i in face[0]])
        x = door.side_x(tree, at.y, at.z)
        out = at.x > 0.3 and (at - glass).length < 0.24 and (x is None or at.x > x - 0.03)
        (mirror if out else shell_stays).faces.append(face)

    # of the lining only what is below the sill of the window goes: the pillars and the headlining are
    # the body's and stay when the door swings
    spec = door.MODELS[kind]
    belt = shell.c["belt"]
    low = door.hull([(spec["front"], spec["foot"]), (spec["rear"], spec["foot"])]
                    + [(z, table(belt, z) - 0.005) for z in (spec["front"], (spec["front"] + spec["rear"]) / 2, spec["rear"])])
    sheets_stay, sheets_go = door.split(sheets, low, near_skin, Part)
    rubber_stays, rubber_goes = door.split(rubber, ring, near_skin, Part)
    sheets_stay.put(rubber_stays)
    sheets_go.put(rubber_goes)
    outer_stays, outer_goes = door.split(shell_stays, ring, near_skin, Part)
    outer_goes.put(mirror)

    # the card of the front door on the driver's side: whole solids, so it stays closed
    card, kept = Part(), Part()
    card.verts = kept.verts = fittings.verts
    front = shell.spec["eye"][2] + 0.265  # between the front card and the rear one
    for face in fittings.faces:
        at = centre([fittings.verts[i] for i in face[0]])
        mine = face[0][0] in fittings.door_verts and at.x > 0.3 and at.z < front
        (card if mine else kept).faces.append(face)
    goes = {"DoorCabin": sheets_go, "DoorFittings": card, "DoorOuter": outer_goes}
    return goes, sheets_stay, kept, outer_stays, door.hinge(kind, shell.b)


def moved(part, by):
    out = Part()
    out.verts = [v - by for v in part.verts]
    out.faces = part.faces
    return out


def build(name, spec):
    kit.SHARED = True
    kit.TINY = 1e-10  # what is this near the eye keeps its smallest faces
    clear()
    shell = Shell(spec)
    cabin, fittings, rubber, posts, lip = furniture(shell)
    outside = outer(shell)
    parts_ = moving(shell)
    tree = tree_of([cabin, fittings, rubber, posts, lip, outside])
    goes, cabin, fittings, outside, hinge = doors_share(name, shell, cabin, fittings, rubber, outside)
    # the posts and the roof's edge are the body's; the lip behind the mirror is the door's
    cabin.put(posts)
    goes["DoorCabin"].put(lip)
    leaf = bpy.data.objects.new("Door_FR", None)
    leaf.location = (hinge.x, -hinge.z, hinge.y)
    bpy.context.scene.collection.objects.link(leaf)

    def hang(part_name, at=V(0, 0, 0)):
        obj = bpy.data.objects[part_name]
        obj.parent = leaf
        obj.location = (at.x - hinge.x, -(at.z - hinge.z), at.y - hinge.y)

    counts = {"Cabin": to_object("Cabin", cabin, tree, spec),
              "Fittings": to_object("Fittings", fittings, tree, spec),
              "Outer": to_object("Outer", outside, None, spec, ao=0.0)}
    counts["Glass"] = to_object("Glass", windscreen(shell), None, spec, ao=0.0)
    for part_name, part in goes.items():
        counts[part_name] = to_object(part_name, moved(part, hinge), None if part_name == "DoorOuter" else tree, spec,
                                      tuple(hinge), (0.0, 0.0), 0.0 if part_name == "DoorOuter" else 0.55)
        hang(part_name, hinge)
    for part_name, (part, at, rot) in parts_.items():
        arm = part_name.startswith(("Arm", "Thigh", "Shin", "Shoe", "Mirror", "Cluster", "Screen"))
        counts[part_name] = to_object(part_name, part, None if arm else tree, spec, at, rot, 0.55)
    hang("MirrorRight", V(*parts_["MirrorRight"][1]))
    path = os.path.join(OUT, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_materials="EXPORT", export_animations=False,
                              export_yup=True, export_tangents=False, export_normals=True, export_texcoords=True,
                              export_vertex_color="ACTIVE", export_active_vertex_color_when_no_material=True)
    print("BUILT %s triangles %d, %d bytes: %s" % (name, sum(counts.values()), os.path.getsize(path), counts))
    return cabin_info(spec)


def cabin_info(spec):
    wh, cl = spec["wheel"], spec["cluster"]
    sx, sy, sz = spec["shoulders"]
    ex = spec["eye"][0]
    return dict(eye=list(spec["eye"]), wheel=dict(at=list(wh["at"]), radius=wh["radius"], tilt=wh["tilt"]),
                shoulders=[[ex - sx, sy, sz], [ex + sx, sy, sz]], arm=list(spec["arm"]),
                feet=feet(spec),
                cluster=dict(width=cl["width"], height=cl["height"], speed=list(cl["speed"]), revs=list(cl["revs"]), dial=cl["dial"]),
                speed_max=spec["speed_max"], revs_max=spec["revs_max"], redline=spec["redline"])


def main():
    os.makedirs(OUT, exist_ok=True)
    info = {name.replace("_cabin", "_new"): build(name, spec) for name, spec in CABINS.items()}
    with open(os.path.join(OUT, "cabins.json"), "w", newline="\n") as handle:
        json.dump(info, handle, indent=1)


if __name__ == "__main__":
    main()
