"""The lion (Panthera leo), built here as the lioness; lion.py and cub.py are the same cat in other
proportions. Cat holds the shape, so that each of them is one Cat with its own numbers.

Metres; +Y forward, +Z up, +X its right. All places below are a grown lioness's; a Cat scales them."""
import math
import sys

import bpy
import numpy as np

import far
import kit
import rig
from kit import Cone, Ell


def _unit(v):
    v = np.array(v, float)
    return v / np.linalg.norm(v)


def shell(masses, low, high, step, triangles, rounds=6):
    """A small closed piece of its own, from its own masses (centred on x = 0), thinned to `triangles`."""
    f, origin = kit.field(masses, low, high, step)
    verts, faces = kit.mesh_field(f, origin, step)
    verts, faces = kit.largest_shell(verts, faces)
    verts = kit.relax(verts, kit.adjacency(faces), rounds, (0.55, -0.57))
    data = bpy.data.meshes.new("piece")
    data.from_pydata(verts.tolist(), [], faces.tolist())
    obj = bpy.data.objects.new("piece", data)
    bpy.context.scene.collection.objects.link(obj)
    mod = obj.modifiers.new("d", "DECIMATE")
    mod.ratio = min(1.0, triangles / len(faces))
    mod.use_collapse_triangulate = True
    made = bpy.data.meshes.new_from_object(obj.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    v = np.array([p.co for p in made.vertices], float)
    f = np.array([p.vertices for p in made.polygons], int)
    bpy.data.objects.remove(obj)
    bpy.data.meshes.remove(made)
    bpy.data.meshes.remove(data)
    return v, f


# The head's plan. It is drawn once, in the male's head units (s along the face, d toward the forehead,
# x out from the middle): his cheekbones are W = 0.178 units apart and his eyes lie at s = 0.050. A cat
# with a narrower head scales d and x, and may set its eyes further back (a longer muzzle).
PLAN_W, PLAN_EYE, NOSE_S, BACK_S = 0.178, 0.050, 0.156, -0.103
REACH = 0.002  # how far the nose tip stands before the plan's

# cross sections of the skull and upper muzzle: s, then the right half's outline from the middle of the
# top to the middle of the underside: top d, then (x, d) five or six times, then the underside's d
SKULL = [
    (-0.103, 0.020, (0.008, 0.021), (0.018, 0.018), (0.030, 0.008), (0.034, -0.010), (0.030, -0.028), (0.016, -0.038), -0.040),
    (-0.085, 0.040, (0.009, 0.042), (0.028, 0.040), (0.048, 0.030), (0.057, 0.000), (0.050, -0.040), (0.026, -0.066), -0.070),
    (-0.048, 0.0612, (0.010, 0.0625), (0.036, 0.062), (0.064, 0.050), (0.077, 0.012), (0.071, -0.048), (0.042, -0.094), -0.100),
    (-0.012, 0.0682, (0.010, 0.0695), (0.034, 0.070), (0.067, 0.056), (0.086, 0.012), (0.081, -0.048), (0.050, -0.102), -0.110),
    (0.022, 0.0668, (0.009, 0.0680), (0.030, 0.069), (0.064, 0.056), (0.088, 0.010), (0.082, -0.046), (0.052, -0.096), -0.104),
    (0.043, 0.0617, (0.008, 0.0629), (0.023, 0.064), (0.052, 0.054), (0.081, 0.010), (0.074, -0.042), (0.051, -0.084), -0.092),
    (0.056, 0.0572, (0.008, 0.0583), (0.0195, 0.0595), (0.033, 0.048), (0.066, 0.006), (0.066, -0.034), (0.052, -0.074), -0.079),
    (0.068, 0.0526, (0.008, 0.0536), (0.0190, 0.055), (0.030, 0.042), (0.052, 0.006), (0.060, -0.030), (0.050, -0.055), -0.057),
    (0.095, 0.0430, (0.008, 0.0440), (0.0205, 0.0445), (0.031, 0.032), (0.048, 0.004), (0.054, -0.026), (0.044, -0.046), -0.047),
    (0.126, 0.0350, (0.008, 0.0360), (0.0235, 0.0365), (0.035, 0.025), (0.049, 0.002), (0.055, -0.024), (0.044, -0.044), -0.045),
    (0.146, 0.030, (0.008, 0.032), (0.022, 0.032), (0.033, 0.021), (0.047, 0.000), (0.052, -0.023), (0.041, -0.042), -0.043),
    (0.160, 0.026, (0.008, 0.028), (0.020, 0.028), (0.030, 0.018), (0.043, -0.002), (0.047, -0.022), (0.036, -0.038), -0.039),
    (0.176, 0.022, (0.008, 0.024), (0.019, 0.024), (0.029, 0.015), (0.041, -0.003), (0.045, -0.022), (0.034, -0.037), -0.038)]

# the lower jaw, the same way: its top lies well inside the upper lip, so that no gap opens; its lower
# edge runs level from the chin to under the eye and turns up to the angle under the ear
JAW = [
    (-0.030, -0.045, (0.008, -0.045), (0.022, -0.046), (0.033, -0.052), (0.038, -0.064), (0.034, -0.084), (0.018, -0.094), -0.096),
    (-0.002, -0.040, (0.008, -0.040), (0.028, -0.041), (0.040, -0.052), (0.046, -0.076), (0.041, -0.097), (0.022, -0.105), -0.106),
    (0.030, -0.034, (0.008, -0.034), (0.030, -0.035), (0.042, -0.048), (0.049, -0.076), (0.043, -0.096), (0.024, -0.104), -0.105),
    (0.058, -0.032, (0.008, -0.031), (0.034, -0.032), (0.050, -0.044), (0.055, -0.068), (0.045, -0.090), (0.024, -0.099), -0.100),
    (0.095, -0.027, (0.008, -0.026), (0.030, -0.027), (0.044, -0.038), (0.049, -0.058), (0.040, -0.080), (0.022, -0.090), -0.091),
    (0.130, -0.025, (0.008, -0.024), (0.027, -0.025), (0.039, -0.036), (0.044, -0.055), (0.037, -0.074), (0.021, -0.083), -0.084),
    (0.152, -0.026, (0.007, -0.026), (0.021, -0.027), (0.031, -0.038), (0.035, -0.055), (0.029, -0.072), (0.017, -0.080), -0.081),
    (0.176, -0.027, (0.007, -0.027), (0.019, -0.029), (0.028, -0.038), (0.031, -0.054), (0.026, -0.069), (0.015, -0.076), -0.077)]


def lip_line(s):
    """Where the lips meet, along the plan's face: from the chin's front back to the mouth's corner."""
    return np.interp(s, (0.030, 0.056, 0.095, 0.128, 0.165), (-0.068, -0.062, -0.049, -0.045, -0.041))


def rounded(rows, keep=2, parts=4):
    """An outline with its corners rounded off between the given points, but for the bridge's edge."""
    n = rows.shape[1]
    before = np.concatenate([rows[:, :1] * (-1, 1) + 0, rows[:, :-1]], 1)
    before[:, 0] = rows[:, 1] * (-1, 1)
    after = np.concatenate([rows[:, 1:], rows[:, -2:-1] * (-1, 1)], 1)
    tangent = (after - before) * 0.5
    into, out_of = tangent.copy(), tangent.copy()
    into[:, keep] = rows[:, keep] - rows[:, keep - 1]
    out_of[:, keep] = rows[:, keep + 1] - rows[:, keep]
    made = []
    for j in range(n - 1):
        p0, p1, m0, m1 = rows[:, j], rows[:, j + 1], out_of[:, j], into[:, j + 1]
        for i in range(parts):
            t = i / parts
            made.append((2 * t ** 3 - 3 * t ** 2 + 1) * p0 + (t ** 3 - 2 * t ** 2 + t) * m0
                        + (-2 * t ** 3 + 3 * t ** 2) * p1 + (t ** 3 - t ** 2) * m1)
    made.append(rows[:, -1])
    out = np.stack(made, 1)
    out[:, :, 0] = np.maximum(out[:, :, 0], 0.0)
    return out


class Loft:
    """A mass drawn as cross sections along the head: flat planes and edges where they are wanted, which
    blended balls cannot make. Works like kit's masses (right side only, mirrored)."""

    def __init__(self, cat, bone, stations, k, front, round_=0.009):
        self.cat, self.bone, self.k, self.sub = cat, bone, k, False
        # the front end stands upright in the world, though the face is tipped down: it reaches `front`
        # at d = 0 and further the lower it is
        self.front, self.round = front, round_
        self.s0, self.s1 = stations[0][0], stations[-1][0]
        at = np.array([st[0] for st in stations])
        rows = np.array([[(0.0, st[1])] + list(st[2:-1]) + [(0.0, st[-1])] for st in stations], float)
        # monotone-enough smooth run between the sections (Catmull-Rom on uneven steps)
        rows = rounded(rows)
        slope = np.zeros_like(rows)
        for i in range(len(at)):
            a, b = max(i - 1, 0), min(i + 1, len(at) - 1)
            slope[i] = (rows[b] - rows[a]) / (at[b] - at[a])
        self.line = np.linspace(self.s0, self.s1, 500)
        i = np.clip(np.searchsorted(at, self.line, "right") - 1, 0, len(at) - 2)
        h = (at[i + 1] - at[i])[:, None, None]
        t = ((self.line - at[i]) / (at[i + 1] - at[i]))[:, None, None]
        self.table = ((2 * t ** 3 - 3 * t ** 2 + 1) * rows[i] + (t ** 3 - 2 * t ** 2 + t) * h * slope[i]
                      + (-2 * t ** 3 + 3 * t ** 2) * rows[i + 1] + (t ** 3 - t ** 2) * h * slope[i + 1])

    def dist(self, x, y, z):
        cat = self.cat
        x, y, z = np.broadcast_arrays(x, y, z)
        ry, rz = y - cat.head_at[1], z - cat.head_at[2]
        s = cat.plan_s((ry * cat.axis[1] + rz * cat.axis[2]) / cat.hk)
        unit = cat.hk * cat.wr
        d = (ry * cat.facing[1] + rz * cat.facing[2]) / unit
        px = np.abs(x) / unit
        index = np.clip(np.round((s - self.s0) / (self.s1 - self.s0) * 499).astype(int), 0, 499)
        best = np.full(px.shape, 1e9)
        inside = np.zeros(px.shape, bool)
        a = self.table[index, 0]
        for j in range(1, self.table.shape[1]):
            b = self.table[index, j]
            ex, ed = b[..., 0] - a[..., 0], b[..., 1] - a[..., 1]
            wx, wd = px - a[..., 0], d - a[..., 1]
            t = np.clip((wx * ex + wd * ed) / np.maximum(ex * ex + ed * ed, 1e-12), 0.0, 1.0)
            best = np.minimum(best, (wx - ex * t) ** 2 + (wd - ed * t) ** 2)
            crosses = (a[..., 1] > d) != (b[..., 1] > d)
            at_x = a[..., 0] + ex * (d - a[..., 1]) / np.where(np.abs(ed) < 1e-12, 1e-12, ed)
            inside ^= crosses & (px < at_x)
            a = b
        across = np.where(inside, -np.sqrt(best), np.sqrt(best))
        along = np.maximum(self.s0 - s, s - (self.front - 0.31 * d)) / cat.wr
        r = self.round
        u, v = across + r, along + r
        return (np.hypot(np.maximum(u, 0), np.maximum(v, 0)) + np.minimum(np.maximum(u, v), 0) - r) * unit

    def box(self):
        cat = self.cat
        wide = self.table[:, :, 0].max() * cat.wr
        low, high = self.table[:, :, 1].min() * cat.wr, self.table[:, :, 1].max() * cat.wr
        corners = np.array([cat.h(cat.smap(s), d, x) for s in (self.s0, self.s1) for d in (low, high) for x in (-wide, wide)])
        return corners.min(0), corners.max(0)


class Cat:
    coarse_sides = 4  # round the neck, farthest off
    # the order is what the coat knows the pieces by
    PARTS = ["body", "ear", "eye", "lid", "nose", "jaw", "teeth", "tongue", "paw", "tail", "whisker", "mane", "cheek"]

    def __init__(self, k=1.0, girth=1.0, head=1.0, muzzle=1.0, paw=1.0, leg=1.0, ear=1.0, long=1.0, reach=0.0, fuller=False,
                 cheeks=0.26, face=0.57):
        """k: size; girth: how heavy the trunk and neck; head, paw, leg, ear: those against the rest;
        muzzle: how long the face is in front of the eyes; long: the trunk's length;
        cheeks: the width across the cheekbones in metres; face: eye to nose tip, against that width."""
        # reach: how much further than a lioness's the neck carries the head; fuller: her fuller face, broader
        # flatter skull and thicker neck
        self.reach, self.fuller = reach, fuller
        self.k, self.g, self.hk, self.mz, self.pk, self.lg, self.ek, self.ly = k, girth, k * head, muzzle, k * paw, leg, ear, long
        self.front = {n: self.at(*p) for n, p in {
            "scap": (0.085, 0.300, 0.900), "shoulder": (0.134, 0.450, 0.715), "elbow": (0.140, 0.280, 0.520),
            "knee": (0.132, 0.355, 0.180), "fetlock": (0.132, 0.385, 0.078), "coronet": (0.132, 0.425, 0.048),
            "sole": (0.132, 0.435, 0.0)}.items()}
        self.hind = {n: self.at(*p) for n, p in {
            "hip": (0.110, -0.500, 0.790), "stifle": (0.145, -0.315, 0.555), "hock": (0.130, -0.665, 0.320),
            "fetlock": (0.125, -0.595, 0.076), "coronet": (0.125, -0.552, 0.048), "sole": (0.125, -0.542, 0.0)}.items()}
        self.limbs = {
            "F": {"joints": self.front, "points": ("scap", "shoulder", "elbow", "knee", "fetlock", "coronet", "sole"),
                  "bones": ("scap", "humerus", "forearm", "cannon_f", "pastern_f", "hoof_f"), "parent": "chest",
                  "girdle": True, "swing_share": 0.55, "bend": -1.0, "least_fold": -0.10,
                  "sway": (0.15, 0.35, 0.65, 0.9, 1.0, 1.0)},
            "H": {"joints": self.hind, "points": ("hip", "stifle", "hock", "fetlock", "coronet", "sole"),
                  "bones": ("femur", "tibia", "cannon_h", "pastern_h", "hoof_h"), "parent": "pelvis",
                  "girdle": False, "swing_share": 0.0, "bend": 1.0, "least_fold": -0.40,
                  "sway": (0.2, 0.55, 0.85, 1.0, 1.0)}}
        self.foot = {"toe": 0.075 * self.pk, "heel": -0.060 * self.pk, "clear": 0.14 * k}
        self.pivot = self.at(0, -0.10, 0.75)
        self.mid_back = self.at(0, -0.12, 0.80)
        self.chest = self.at(0, 0.20, 0.80)
        self.neck_base, self.neck_mid = self.at(0, 0.44, 0.82), self.at(0, 0.555 + 0.5 * reach, 0.885)
        self.poll = self.at(0, 0.645 + reach, 0.945)
        # the head's own frame: s along the face, d toward the forehead, x to the side
        self.head_at = np.array(self.poll) + np.array((0.0, 0.072, 0.040)) * self.hk
        self.axis = _unit((0.0, 0.955, -0.297))
        self.facing = np.array((0.0, -self.axis[2], self.axis[1]))
        self.tilt = math.atan2(self.axis[2], self.axis[1])
        self.head_length = 0.259 * self.hk  # nose to the back of the skull: 36 cm on the male
        self.tail = [self.at(*p) for p in ((0, -0.705, 0.820), (0, -0.815, 0.655), (0, -0.850, 0.455),
                                           (0, -0.885, 0.305), (0, -0.985, 0.262))]
        self.wide = cheeks / self.hk  # W in head units
        self.wr = self.wide / PLAN_W
        self.eye_s = NOSE_S - face * self.wide
        self.ek = ear
        self.ears(-0.030, 0.056)
        self.detail = 1.0  # how finely the small pieces are made
        self.eye_r = 0.071 * self.wide * self.hk  # the opening is 0.115 W wide
        self._eye = None

    # ---- places ----------------------------------------------------------------------------------

    def at(self, x, y, z):
        return (x * self.k, y * self.k * (self.ly if y < 0.3 else 1.0) + (0.3 * self.k * (self.ly - 1) if y >= 0.3 else 0.0), z * self.k)

    def h(self, s, d=0.0, x=0.0):
        """A place on the head. The face in front of the eyes (s > 0.09) is as long as `muzzle` says."""
        if s > 0.085:
            s = 0.085 + (s - 0.085) * self.mz
        return tuple(self.head_at + (self.axis * s + self.facing * d + np.array((x, 0.0, 0.0))) * self.hk)

    def smap(self, s):
        """A place along the plan's face, on this cat's."""
        return np.interp(s, (BACK_S, PLAN_EYE, NOSE_S), (BACK_S, self.eye_s, NOSE_S + REACH)) + np.maximum(s - NOSE_S, 0) + np.minimum(s - BACK_S, 0)

    def plan_s(self, s):
        return np.interp(s, (BACK_S, self.eye_s, NOSE_S + REACH), (BACK_S, PLAN_EYE, NOSE_S)) + np.maximum(s - NOSE_S - REACH, 0) + np.minimum(s - BACK_S, 0)

    def q(self, s, d=0.0, x=0.0):
        """A place on the head, given in the plan's units."""
        return self.h(float(self.smap(s)), d * self.wr, x * self.wr)

    def ears(self, s, d):
        """Round ears on the upper corners of the skull, 0.30 W high, their middles 0.75 W apart."""
        self.ear_base = self.q(s, d, 0.069)
        self.ear_tip = self.q(s - 0.002, d + 0.026 * self.ek, 0.087)

    def sdf(self, points, masses=None):
        """The body's surface function at points (n, 3): negative inside."""
        x, y, z = np.abs(points[:, 0]), points[:, 1], points[:, 2]
        out = np.full(len(points), 0.5)
        for m in masses or self.masses():
            d = m.dist(x, y, z)
            out = -kit.smin(-out, d, m.k) if m.sub else kit.smin(out, d, m.k)
        return out

    def surface_along(self, start, way):
        """Where a ray from outside first meets the face's skin, coming back along `way`."""
        steps = np.arange(0.12, -0.08, -0.001) * self.hk
        points = np.array(start) + np.outer(steps, way)
        inside = self.sdf(points, self.head_masses(False)) < 0
        return points[np.argmax(inside)]

    def surface_s(self, d, x):
        """How far down the face the skin is, seen from the front, at (d, x)."""
        steps = np.arange(0.30, -0.02, -0.0015)
        points = np.array([self.h(s, d, x) for s in steps])
        inside = self.sdf(points, self.head_masses(False)) < 0
        return float(steps[np.argmax(inside)])

    def eye(self):
        """The middle of the right eyeball and the way it looks: forward, 18 degrees out."""
        if self._eye is None:
            out = math.radians(18)
            flat = self.axis + self.facing * 0.14
            flat = _unit(flat)
            look = _unit(flat * math.cos(out) + np.array((math.sin(out), 0, 0)))
            self._eye = (np.array(self.q(PLAN_EYE, 0.036, 0.0400)), look)
        return self._eye

    # ---- bones and masses ------------------------------------------------------------------------

    def skeleton(self):
        bones = {"root": (None, (0, 0, 0), (0, 0.3 * self.k, 0)),
                 "spine": ("root", self.mid_back, self.chest), "chest": ("spine", self.chest, self.neck_base),
                 "pelvis": ("root", self.mid_back, self.at(0, -0.60, 0.82)),
                 "neck1": ("chest", self.neck_base, self.neck_mid), "neck2": ("neck1", self.neck_mid, self.poll),
                 "head": ("neck2", self.poll, self.h(0.16)),
                 "jaw": ("head", self.q(-0.006, -0.056), self.q(0.140, -0.066))}
        for i in range(4):
            bones["tail%d" % (i + 1)] = ("pelvis" if i == 0 else "tail%d" % i, self.tail[i], self.tail[i + 1])
        centre, _ = self.eye()
        for side, mark in ((-1, "_L"), (1, "_R")):
            def at(p, side=side):
                return (p[0] * side, p[1], p[2])
            bones["ear" + mark] = ("head", at(self.ear_base), at(self.ear_tip))
            bones["lid" + mark] = ("head", at(centre), at(centre + (0, 0.02 * self.hk, 0)))
            bones.update(rig.leg_bones(self.limbs["F"], side))
            bones.update(rig.leg_bones(self.limbs["H"], side))
        return bones

    def head_masses(self, carved=True):
        """A lion's head after the plan: nose tip at s 0.156, back of the skull at -0.103; the forehead
        low and flat with a shallow groove, the bridge of the nose broad and flat with edges, the eyes on
        the front of the face, two whisker pads, the muzzle short and square."""
        h, q, hk, t, w = self.h, self.q, self.hk, self.tilt, self.wr

        def r(x, s, d):
            return (x * hk * w, s * hk, d * hk * w)

        m = [Loft(self, "head", SKULL, 0.020 * hk, 0.159, 0.016),
             Ell("head", q(0.137, -0.016, 0.0265), r(0.0275, 0.024, 0.026), tilt=t, k=0.004 * hk),  # the whisker pads
             Ell("head", q(0.036, 0.052, 0.042), r(0.020, 0.018, 0.009), tilt=t, k=0.012 * hk),  # the brow over the eye
             Ell("head", q(-0.030, -0.078), r(0.050, 0.060, 0.034), tilt=t, k=0.026 * hk),  # throat
             Cone("head", q(-0.040, 0.046, 0.050), q(-0.034, 0.058, 0.064), 0.020 * hk * w, 0.012 * hk * w, k=0.018 * hk)]  # ear root
        if carved:
            centre, look = self.eye()
            er = self.eye_r
            across = _unit(np.cross(look, (0, 0, 1)))
            up = np.cross(across, look)
            # nothing of the face stands before the eye
            for u, v, fore, size in ((0.0, 0.0, 1.45, 0.92), (-0.55, -0.12, 1.30, 0.62), (0.55, 0.08, 1.30, 0.62)):
                m.append(Ell("head", tuple(centre + (look * fore + across * u + up * v) * er), (er * size,) * 3, k=0.004 * hk, sub=True))
            # the opening is a touch smaller than the eyeball, which fills it: no gap to see into
            m.append(Ell("head", tuple(centre), (er * 0.96,) * 3, k=0.0020 * hk, sub=True))
            front = centre + look * er * 0.50
            thick = er / hk / 0.0125
            # the lids: a nearly straight upper one, low and heavy, and the lower one; inner corners low
            for row, rad in ((((-1.35, -0.25), (-0.10, 0.72), (1.20, 0.62)), 0.0034), (((-1.35, -0.45), (0.0, -0.98), (1.20, 0.30)), 0.0026)):
                a, b, c = (front + across * er * u + up * er * v for u, v in row)
                rad *= thick * hk
                m += [Cone("head", tuple(a), tuple(b), rad * 0.75, rad, k=0.0025 * hk),
                      Cone("head", tuple(b), tuple(c), rad, rad * 0.75, k=0.0025 * hk)]
        return m

    def masses(self):
        k, g, lg, at = self.k, self.g, self.lg, self.at

        n, f = self.reach, self.fuller

        def ell(bone, c, r, tilt=0.0, blend=0.05, wide=1.0):
            return Ell(bone, at(*c), (r[0] * k * wide, r[1] * k * self.ly, r[2] * k), tilt, blend * k)

        def cone(bone, a, b, ra, rb, flat=1.0, blend=0.03, thick=1.0):
            return Cone(bone, at(*a), at(*b), ra * k * thick, rb * k * thick, flat, blend * k)

        m = [  # ---- trunk: long, level-backed, deep in the chest, the belly a little loose
            ell("spine", (0, 0.09, 0.722), (0.190, 0.34, 0.243), blend=0.05, wide=g),
            ell("chest", (0, 0.31, 0.695), (0.188, 0.22, 0.245), 0.12, 0.08, wide=g),  # deep, to under the elbows
            ell("chest", (0, 0.45, 0.715), (0.145, 0.125, 0.155), blend=0.07, wide=g),  # breast
            ell("spine", (0, -0.14, 0.718), (0.166, 0.29, 0.180), 0.10, 0.09, g),  # belly, rising to the groin
            ell("spine", (0, -0.32, 0.778), (0.138, 0.19, 0.132), 0.20, 0.08, g),  # flank, tucked up
            cone("spine", (0, 0.24, 0.890), (0, -0.44, 0.860), 0.074, 0.068, 1.45, 0.09, g),  # back
            ell("pelvis", (0, -0.50, 0.772), (0.152, 0.21, 0.152), -0.15, 0.08, wide=g),
            cone("pelvis", (0, -0.45, 0.850), (0, -0.68, 0.798), 0.070, 0.050, 1.5, 0.07, g),
            # ---- thigh and hind leg
            ell("pelvis", (0.108, -0.47, 0.685), (0.088, 0.165, 0.205), 0.35, 0.06),
            ell("femur", (0.132, -0.375, 0.610), (0.074, 0.118, 0.130), 0.55, 0.05),
            cone("femur", (0.100, -0.650, 0.720), (0.115, -0.600, 0.525), 0.076, 0.040, 0.85, 0.06),
            cone("femur", (0.122, -0.490, 0.650), (0.128, -0.590, 0.450), 0.078, 0.028, 0.80, 0.040),  # the thigh runs on into the shank
            cone("tibia", (0.140, -0.350, 0.550), (0.130, -0.640, 0.325), 0.088, 0.043, 0.76, 0.036, lg),
            cone("tibia", (0.128, -0.570, 0.440), (0.130, -0.694, 0.320), 0.026, 0.019, 0.8, 0.034, lg),
            ell("cannon_h", (0.130, -0.672, 0.308), (0.033, 0.050, 0.042), blend=0.018),
            cone("cannon_h", (0.128, -0.660, 0.290), (0.125, -0.600, 0.092), 0.041, 0.041, 0.90, 0.026, lg),
            cone("pastern_h", (0.125, -0.600, 0.085), (0.125, -0.552, 0.060), 0.046, 0.047, 1.0, 0.016, lg),
            # ---- shoulder and fore leg: heavy, thick-wristed
            ell("scap", (0.098, 0.335, 0.800), (0.072, 0.125, 0.190), -0.55, 0.055, wide=g),
            ell("humerus", (0.134, 0.425, 0.712), (0.082, 0.105, 0.125), -0.6, 0.055),
            ell("humerus", (0.130, 0.325, 0.625), (0.076, 0.105, 0.140), 0.45, 0.05),
            ell("forearm", (0.140, 0.285, 0.525), (0.046, 0.056, 0.060), blend=0.030),
            cone("forearm", (0.140, 0.318, 0.535), (0.132, 0.357, 0.200), 0.090, 0.047, 0.94, 0.036, lg),
            cone("forearm", (0.138, 0.305, 0.490), (0.133, 0.345, 0.310), 0.074, 0.050, 0.95, 0.040, lg),  # the heavy forearm
            ell("cannon_f", (0.132, 0.354, 0.185), (0.043, 0.046, 0.050), blend=0.040),
            cone("cannon_f", (0.132, 0.358, 0.175), (0.132, 0.388, 0.085), 0.045, 0.048, 0.95, 0.034, lg),
            cone("pastern_f", (0.132, 0.388, 0.080), (0.132, 0.422, 0.057), 0.050, 0.049, 1.0, 0.030, lg),
            # ---- neck: short, thick, running smoothly off the shoulders
            cone("neck1", (0, 0.34, 0.780), (0, 0.565 + 0.5 * n, 0.888), 0.190, 0.142 if f else 0.134, 0.88, 0.09, g),
            cone("neck2", (0, 0.545 + 0.5 * n, 0.888), (0, 0.665 + n, 0.955), 0.142 if f else 0.134, 0.104 if f else 0.108, 0.93, 0.05, g),
            # ---- what shows under the skin
            ell("scap", (0.092, 0.285, 0.894), (0.040, 0.066, 0.100), -0.55, 0.045),  # the shoulder blade
            ell("humerus", (0.160, 0.335, 0.668), (0.048, 0.080, 0.105), 0.55, 0.040),  # triceps
            ell("humerus", (0.172, 0.462, 0.712), (0.040, 0.054, 0.066), -0.5, 0.022),  # the point of the shoulder
            ell("forearm", (0.152, 0.250, 0.548), (0.031, 0.040, 0.044), blend=0.016),  # the point of the elbow
            cone("femur", (0.138, -0.615, 0.765), (0.172, -0.430, 0.500), 0.052, 0.028, 0.70, 0.024),  # the long thigh muscle
            cone("femur", (0.150, -0.350, 0.720), (0.166, -0.305, 0.570), 0.048, 0.038, 0.70, 0.024),  # front of the thigh
            cone("tibia", (0.128, -0.575, 0.465), (0.130, -0.705, 0.322), 0.022, 0.016, 0.72, 0.026),  # the heel tendon
            Ell("tibia", at(0.170, -0.625, 0.405), (0.022 * k, 0.026 * k, 0.050 * k), -0.6, 0.016 * k, sub=True),  # hollow before it
            cone("spine", (0.080, -0.150, 0.580), (0.122, -0.345, 0.645), 0.034, 0.022, 0.65, 0.040),  # loose skin at the flank
            cone("neck1", (0, 0.44, 0.625 if f else 0.660), (0, 0.615 + n, 0.805 if f else 0.840), 0.088 if f else 0.072, 0.070 if f else 0.052, 0.8, 0.07),  # loose skin under the throat
            cone("neck1", (0, 0.30, 0.885), (0, 0.615 + n, 0.975 if f else 0.995), 0.064, 0.042 if f else 0.048, 0.9, 0.07)]  # nape
        return m + self.head_masses()

    # ---- pieces made on purpose ------------------------------------------------------------------

    def ear(self, side, rows, n):
        """Small and round, thick-rimmed, cupped toward the front."""
        base = np.array(self.ear_base) * (side, 1, 1)
        tip = np.array(self.ear_tip) * (side, 1, 1)
        up = _unit(tip - base)
        front = _unit((0.38 * side, 1.0, 0.0))
        front = _unit(front - up * (front @ up))
        across = np.cross(up, front)
        length = float(np.linalg.norm(tip - base))
        rings = []
        for j in range(rows + 1):
            t = j / rows
            # a full half round at the top
            top = getattr(self, "ear_round", 0.35)  # from here up it is a half round
            wide = 0.160 * self.wide * self.hk * self.ek * (1.0 if t < top else math.sqrt(max(0.05, 1 - ((t - top) / (1.05 - top)) ** 2)))
            deep = wide * 0.85  # thick, a cup
            c = base - up * 0.022 * self.hk * (1 - t) + up * length * t
            pts = []
            for i in range(n):
                a = 2 * math.pi * i / n
                x, y = math.cos(a), math.sin(a)
                forward = y * deep if y <= 0 else deep * y * (0.50 - 0.85 * max(0.0, 1 - x * x) * (1 - 0.55 * t))
                pts.append(c + across * x * wide + front * forward)
            rings.append(np.array(pts))
        return kit.loft(rings)

    def eyeball(self, side, n):
        centre, _ = self.eye()
        return kit.sphere(centre * (side, 1, 1), self.eye_r, n, max(5, n * 2 // 3))

    def lid(self, side, n, rows):
        """A cap over the eyeball, tipped back out of sight; turned down about the eye it shuts it."""
        centre, look = self.eye()
        look = look * (side, 1, 1)
        centre = centre * (side, 1, 1)
        across = _unit(np.cross(look, (0, 0, 1)))
        up = np.cross(across, look)
        tip = 2.75  # how far it lies back when open: nothing of the eye under it
        axis = look * math.cos(tip) + up * math.sin(tip)
        v = np.cross(across, axis)
        rings = []
        for j in range(rows + 1):
            a = 0.12 + (0.95 - 0.12) * j / rows  # the angle from the cap's middle
            rr = self.eye_r * 1.045
            rings.append(kit.ring(centre + axis * math.cos(a) * rr, across, v, math.sin(a) * rr, math.sin(a) * rr, n))
        return kit.loft(rings)

    def nose(self, mid):
        """The leather of the nose: a wide triangle with rounded corners on the upper front edge of the
        muzzle, leaning a little back."""
        hk, w = self.hk, self.wr
        lean = math.radians(22)
        out = self.axis * math.cos(lean) + self.facing * math.sin(lean)
        up = self.facing * math.cos(lean) - self.axis * math.sin(lean)
        middle = np.array(self.q(0.1520, 0.0160, 0.0))
        n = 9 if mid else 18
        # the outline's right half, from the middle of the top round to the point below
        half = np.array([(0.0, 0.0115), (0.010, 0.0122), (0.019, 0.0110), (0.0238, 0.0060), (0.0215, -0.0005),
                         (0.0135, -0.0070), (0.0060, -0.0125), (0.0, -0.0145)])
        line = np.concatenate([half, half[-2:0:-1] * (-1, 1)])
        along = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(np.concatenate([line, line[:1]]), axis=0), axis=1))])
        closed_ = np.concatenate([line, line[:1]])
        at = np.linspace(0, along[-1], n, endpoint=False)
        outline = np.stack([np.interp(at, along, closed_[:, 0]), np.interp(at, along, closed_[:, 1])], 1) * w * hk
        outline = outline[::-1]
        rings = []
        for depth, size in ((-0.022, 0.70), (-0.009, 0.98), (0.000, 1.0), (0.004, 0.86), (0.0058, 0.55)):
            c = middle + out * depth * hk
            rings.append(np.array([c + np.array((x * size, 0, 0)) + up * y * size for x, y in outline]))
        return kit.loft(rings)

    def jaw(self, mid):
        hk, t = self.hk, self.tilt
        masses = [Loft(self, "jaw", JAW, 0.016 * hk, 0.143, 0.016),
                  Ell("jaw", self.q(0.014, -0.076), (0.036 * hk * self.wr, 0.040 * hk, 0.021 * hk * self.wr), t, 0.020 * hk)]
        boxes = [m.box() for m in masses]
        lo = np.min([b[0] for b in boxes], axis=0) - 0.02 * hk
        hi = np.max([b[1] for b in boxes], axis=0) + 0.02 * hk
        return shell(masses, (-0.12 * hk, lo[1], lo[2]), (0.12 * hk, hi[1], hi[2]), 0.0045 * hk, 170 if mid else int(960 * self.detail), 4)

    def _fang(self, base, tip, radius, n=6):
        base, tip = np.array(base), np.array(tip)
        way = _unit(tip - base)
        u = _unit(np.cross(way, (0, 0, 1) if abs(way[2]) < 0.9 else (0, 1, 0)))
        v = np.cross(way, u)
        return kit.loft([kit.ring(base + (tip - base) * t, u, v, radius * r, radius * r, n) for t, r in ((0, 1.0), (0.55, 0.62), (1.0, 0.08))])

    def teeth(self):
        q, hk = self.q, self.hk
        out = []
        for side in (-1, 1):
            out.append(("upper",) + self._fang(q(0.130, -0.020, 0.019 * side), q(0.134, -0.058, 0.020 * side), 0.0060 * hk))
            out.append(("lower",) + self._fang(q(0.142, -0.052, 0.012 * side), q(0.145, -0.014, 0.013 * side), 0.0050 * hk))
        return out

    def tongue(self, mid):
        hk = self.hk
        rings = []
        for s, wide, d in ((0.020, 0.013, -0.062), (0.060, 0.017, -0.050), (0.100, 0.016, -0.042), (0.120, 0.011, -0.041), (0.131, 0.004, -0.044)):
            n = 6 if mid else 10
            rings.append(kit.ring(self.q(s, d), (1, 0, 0), self.facing, wide * hk * self.wr, 0.0045 * hk, n))
        return kit.loft(rings)

    def whiskers(self, side):
        hk = self.hk
        out = []
        for i, (s, d, x) in enumerate(((0.146, 0.000, 0.042), (0.136, -0.006, 0.048), (0.148, -0.010, 0.040),
                                       (0.140, -0.014, 0.047), (0.126, -0.012, 0.050))):
            root = np.array(self.q(s, d, x * side))
            tip = root + (np.array((0.075 * side, 0.010 - 0.006 * i, 0.012 - 0.006 * i))) * hk * 0.55
            out.append(self._fang(root - (0.006 * side * hk, 0, 0), tip, 0.0009 * hk, 3))
        return out

    def cheek(self, side):
        """The skin at the mouth's corner, from the upper lip to the lower: hidden while the mouth is
        shut, drawn out when it opens."""
        rings = []
        for s in np.linspace(0.000, 0.068, 7):
            lip = float(lip_line(s))
            drop = [0.011 - 0.034 * j / 5 for j in range(6)]
            loop = [self.q(s, lip + d, 0.0300 * side) for d in drop] + [self.q(s, lip + d, 0.0280 * side) for d in drop[::-1]]
            rings.append(np.array(loop))
        return kit.loft(rings)

    def paw(self, front, side, mid):
        """Big and round with four toes, the claws sheathed."""
        p = self.pk * (1.0 if front else 0.90)
        x, y, _ = (self.front if front else self.hind)["sole"]

        def ell(c, r, blend):
            return Ell("paw", (c[0] * p, c[1] * p, c[2] * p), (r[0] * p, r[1] * p, r[2] * p), k=blend * p)

        masses = [ell((0, -0.010, 0.036), (0.062, 0.070, 0.044), 0.03),
                  ell((0, -0.046, 0.056), (0.046, 0.046, 0.046), 0.04),
                  ell((0.018, 0.040, 0.025), (0.0205, 0.040, 0.026), 0.012),  # the toes, parted only a little
                  ell((0.045, 0.022, 0.024), (0.0190, 0.037, 0.025), 0.012)]
        v, f = shell(masses, (-0.1 * p, -0.12 * p, -0.03 * p), (0.1 * p, 0.11 * p, 0.12 * p), 0.0055 * p, 130 if mid else int(560 * self.detail), 3)
        v[:, 2] = np.where(v[:, 2] < 0.009 * p, 0.0, v[:, 2])
        v[:, 0] *= 1.25  # broad, spreading paws
        return v + (x * side, y, 0.0), f

    def tail_piece(self, rows, n):
        line = np.array(self.tail)
        line = np.concatenate([[line[0] + np.array((0, 0.07, -0.02)) * self.k], line])
        along = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))])
        rng = np.random.default_rng(5)
        rings = []
        for j in range(rows + 1):
            t = j / rows
            s = t * along[-1]
            c = np.array([np.interp(s, along, line[:, i]) for i in range(3)])
            ahead = np.array([np.interp(s + 0.02, along, line[:, i]) - np.interp(s - 0.02, along, line[:, i]) for i in range(3)])
            ahead = _unit(ahead)
            u = np.array((1.0, 0, 0))
            v = np.cross(ahead, u)
            r = np.interp(t, [0, 0.10, 0.30, 0.76, 0.81, 0.87, 0.93, 0.97, 1.0], [0.056, 0.042, 0.028, 0.019, 0.025, 0.034, 0.030, 0.017, 0.003]) * self.k * self.lg
            a = np.arange(n) * 2 * math.pi / n
            ragged = 1.0 + (rng.random(n) - 0.5) * 0.22 if t > 0.80 else np.ones(n)
            rings.append(c + np.outer(np.cos(a) * r * ragged, u) + np.outer(np.sin(a) * r * ragged, v))
        return kit.loft(rings)

    def parts(self, mid, top):
        out = []
        for side in (-1, 1):
            out.append(("ear",) + self.ear(side, 4 if mid else int(9 * self.detail), 8 if mid else int(18 * self.detail) // 2 * 2))
            out.append(("eye",) + self.eyeball(side, 7 if mid else int(16 * self.detail ** 0.5)))
            out.append(("lid",) + self.lid(side, 6 if mid else 12, 2 if mid else 4))
            if not mid:
                out.append(("cheek",) + self.cheek(side))
            for front in (True, False):
                out.append(("paw",) + self.paw(front, side, mid))
            if not mid:
                out += [("whisker",) + w for w in self.whiskers(side)]
        out.append(("nose",) + self.nose(mid))
        out.append(("jaw",) + self.jaw(mid))
        out.append(("tongue",) + self.tongue(mid))
        out += [("teeth", v, f) for _, v, f in self.teeth()]
        out.append(("tail",) + self.tail_piece(10 if mid else int(40 * self.detail), 6 if mid else int(12 * self.detail ** 0.5)))
        return out

    # ---- which bones move them -------------------------------------------------------------------

    def weigh(self, part, at):
        x, y, z = at
        mark = "_R" if x > 0 else "_L"
        if part == "eye":
            return [("head", 1.0)]
        if part == "lid":
            return [("lid" + mark, 1.0)]
        if part in ("nose", "whisker"):
            return [("head", 1.0)]
        if part in ("jaw", "tongue"):
            return [("jaw", 1.0)]
        if part == "cheek":
            rel = (np.array(at) - self.head_at) / self.hk
            s, d = float(self.plan_s(rel @ self.axis)), float(rel @ self.facing) / self.wr
            share = float(kit.smooth(0.004, -0.017, d - lip_line(s)))
            return [("jaw", share), ("head", 1 - share)]
        if part == "teeth":
            # the upper fangs are rooted high and reach down; the lower ones stand further forward
            base, tip = np.array(self.q(0.142, -0.052, 0.012)), np.array(self.q(0.145, -0.014, 0.013))
            gap, _ = kit.segment_distance(np.abs(np.array([at])) * 1.0, np.abs(base), tip)
            return [("jaw", 1.0)] if gap[0] < 0.0056 * self.hk else [("head", 1.0)]
        if part == "ear":
            t = float(kit.smooth(0.0, 0.03 * self.hk, z - self.ear_base[2]))
            return [("ear" + mark, t), ("head", 1 - t)]
        if part == "paw":
            fore = y > 0
            joints = self.front if fore else self.hind
            kind = "_f" if fore else "_h"
            t = float(kit.smooth(-0.045 * self.pk, 0.015 * self.pk, y - joints["coronet"][1]))
            return [("hoof" + kind + mark, t), ("pastern" + kind + mark, 1 - t)]
        if part == "tail":
            share, left = [], 1.0
            names = ["pelvis", "tail1", "tail2", "tail3", "tail4"]
            line = np.array(self.tail)
            along = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))])
            best, where = 1e9, 0.0
            for i in range(4):
                ab = line[i + 1] - line[i]
                t = float(np.clip((np.array(at) - line[i]) @ ab / (ab @ ab), 0 if i else -0.6, 1.0))
                gap = float(np.linalg.norm(np.array(at) - line[i] - ab * t))
                if gap < best:
                    best, where = gap, along[i] + t * (along[i + 1] - along[i])
            for i in range(4):
                t = float(kit.smooth(along[i] - 0.07 * self.k, along[i] + 0.07 * self.k, where))
                share.append((names[i], left * (1 - t)))
                left *= t
            share.append((names[4], left))
            return share
        return None

    # ---- texture and triangles -------------------------------------------------------------------

    def head_centre(self):
        return np.array(self.h(0.045, -0.01))

    def unwrap_boost(self, verts):
        big = verts.copy()
        c = self.head_centre()
        near = kit.smooth(0.27 * self.hk, 0.19 * self.hk, np.linalg.norm(verts - c, axis=1))
        big += (verts - c) * (near * 1.0)[:, None]
        return big

    def dense_places(self, verts):
        k = self.k
        keep = np.zeros(len(verts))
        keep = np.maximum(keep, kit.smooth(0.26 * self.hk, 0.17 * self.hk, np.linalg.norm(verts - self.head_centre(), axis=1)) * 0.7)
        mirrored = verts * np.where(verts[:, :1] < 0, (-1, 1, 1), (1, 1, 1))
        for s in (0.06, 0.09, 0.12, 0.15):  # the lips, so that they stay together
            lips = np.array(self.q(s, float(lip_line(s)), 0.038))
            keep = np.maximum(keep, kit.smooth(0.045 * self.hk, 0.022 * self.hk, np.linalg.norm(mirrored - lips, axis=1)) * 0.9)
        centre, _ = self.eye()
        keep = np.maximum(keep, kit.smooth(0.065 * self.hk, 0.030 * self.hk, np.linalg.norm(mirrored - centre, axis=1)))
        keep = np.maximum(keep, kit.smooth(0.45 * k, 0.20 * k, verts[:, 2]) * 0.3)
        return keep

    # ---- measures --------------------------------------------------------------------------------

    def withers(self, v):
        k = self.k
        return float(v[(v[:, 1] > 0.20 * k) & (v[:, 1] < 0.40 * k) & (np.abs(v[:, 0]) < 0.20 * k)][:, 2].max())

    def measured_head(self, v):
        rel = v - self.head_at
        near = (np.linalg.norm(rel, axis=1) < 0.36 * self.hk) & (rel @ self.axis > 0)
        near &= rel @ self.facing > 0.0  # to the nose tip: the chin below is not the head's length
        back = 0.103 * self.hk  # the back of the skull behind the head's origin
        return float((rel[near] @ self.axis).max() + back)

    def sizes(self, v):
        k = self.k
        return {"shoulder_height": round(self.withers(v), 3), "body_length": round(float(v[:, 1].max() - v[:, 1].min()), 3),
                "head_length": round(self.measured_head(v), 3),
                "belly_height": round(float(v[(np.abs(v[:, 0]) < 0.05 * k) & (np.abs(v[:, 1] + 0.05 * k) < 0.15 * k)][:, 2].min()), 3)}

    def measure(self, v, no_tail):
        return {"shoulder_height": self.withers(v), "body_length": float(no_tail[:, 1].max() - no_tail[:, 1].min()),
                "head_length": self.measured_head(v)}

    # ---- the far levels --------------------------------------------------------------------------

    TRUNK = [(-0.74, 0.74, 0.84, 0.06), (-0.62, 0.62, 0.92, 0.16), (-0.42, 0.63, 0.93, 0.15), (-0.18, 0.55, 0.95, 0.17),
             (0.08, 0.48, 0.97, 0.19), (0.30, 0.47, 0.99, 0.18), (0.48, 0.55, 0.94, 0.13), (0.58, 0.70, 0.88, 0.07)]

    def far_neck(self):
        """(y, z, half height, half width, lean) from the shoulders to the nose."""
        # the first ring lies inside the trunk, so that the neck grows out of the shoulders without a step
        out = [(*self.at(0, 0.28, 0.80)[1:], 0.165 * self.k, 0.135 * self.k, 0.3),
               (*self.at(0, 0.47, 0.82)[1:], 0.165 * self.k, 0.130 * self.k, 0.6),
               (*self.at(0, 0.62 + self.reach, 0.93)[1:], 0.135 * self.k, 0.108 * self.k, 0.5)]
        for s, d, up, wide in ((0.00, -0.020, 0.084, 0.084), (0.062, -0.008, 0.070, 0.060), (0.125, -0.006, 0.056, 0.048), (0.154, -0.006, 0.040, 0.036)):
            p = self.h(s, d)
            out.append((p[1], p[2], up * self.hk, wide * self.hk, self.tilt * 0.6))
        return out

    def far_leg(self, front, side, fine, sides):
        j = self.front if front else self.hind
        x = j["sole"][0]
        k, lg = self.k, self.lg
        top = (j["scap" if front else "hip"][1] + (0.06 if front else 0.04) * k, (0.78 if front else 0.76) * k)
        if front:
            path = [(top[0], top[1], 0.095), (self.at(0, 0.31, 0)[1], 0.52 * k, 0.078), (j["knee"][1], j["knee"][2], 0.046 * lg),
                    (j["fetlock"][1], j["fetlock"][2], 0.050 * lg), (j["sole"][1] + 0.02 * k, 0.0, 0.065)]
        else:
            path = [(top[0], top[1], 0.12), (j["stifle"][1] - 0.04 * k, j["stifle"][2], 0.082), (j["hock"][1], j["hock"][2], 0.040 * lg),
                    (j["fetlock"][1], j["fetlock"][2], 0.042 * lg), (j["sole"][1] + 0.02 * k, 0.0, 0.062)]
        if not fine:
            path = [path[0], path[2], path[-1]]
        return [np.array([(side * (x + r * k * np.cos(2 * np.pi * i / sides + 0.5)), y + r * k * np.sin(2 * np.pi * i / sides + 0.5), z)
                          for i in range(sides)]) for y, z, r in path]

    def far_coarse(self, neck):
        """The three rings of the farthest level's neck."""
        return (neck[0], neck[3], neck[-1])

    def far_pieces(self, level):
        fine = level == "far"
        k, g = self.k, self.g
        trunk = [(self.at(0, y, 0)[1], (lo + hi) / 2 * k, (hi - lo) / 2 * k, w * k * g) for y, lo, hi, w in self.TRUNK]
        if self.fuller:  # the back runs on into the neck: no notch behind the shoulders
            y, z, u, w = trunk[6]
            trunk[6] = (y, z + 0.022 * k, u + 0.022 * k, w)
        neck = self.far_neck()
        pieces = []
        if fine:
            pieces.append(kit.loft([far.ring(y, z, u, w, 12) for y, z, u, w in trunk]))
            pieces.append(kit.loft([far.ring(y, z, u, w, 10, t) for y, z, u, w, t in neck]))
        else:
            pieces.append(kit.loft([far.ring(*trunk[i], 6) for i in (0, 2, 5, 7)]))
            pieces.append(kit.loft([far.ring(y, z, u, w, self.coarse_sides, t) for y, z, u, w, t in self.far_coarse(neck)]))
        for side in (-1, 1):
            for front in (True, False):
                rings = self.far_leg(front, side, fine, 6 if fine else 3)
                pieces.append(kit.loft(rings) if fine else far.triangle_caps(rings))
            if fine:  # the near ear itself in three rings of four: the same side outline, round on top
                pieces.append(self.ear(side, 2, 4))
        n = 5 if fine else 3
        radii = (0.032, 0.020, 0.016, 0.015, 0.027)
        rings = [np.array([(r * k * np.cos(2 * np.pi * i / n), y, z + r * k * np.sin(2 * np.pi * i / n)) for i in range(n)])
                 for (_, y, z), r in zip(self.tail, radii)]
        pieces.append(kit.loft(rings) if fine else far.triangle_caps([rings[0], rings[2], rings[4]]))
        return pieces


def build(namespace, cat, label, name, seeds, speeds, views, measures, voxel=0.0062, budget=14000):
    """Fills a kind's module with what the shared tools ask of it (see README.md)."""
    k = cat.k
    top = 1.45 * k + 0.25 * cat.hk
    namespace.update({
        "CAT": cat, "NAME": name, "LABEL": label, "PARTS": cat.PARTS, "COAT": "lion_coat", "MOTION": "lion_motion",
        "BUDGETS": {"near": budget, "mid": 4000, "far": 900, "vfar": 180},
        "TARGETS": {"near": budget - 60, "mid": 3900}, "BONES": (30, 45), "SEEDS": seeds, "SPEEDS": speeds,
        "VIEWS": views, "MEASURES": measures, "VOXEL": voxel, "RELAX": 14,
        "BOUNDS": ((-0.38 * k - 0.1, -1.25 * k * cat.ly, -0.02), (0.38 * k + 0.1, 1.05 * k * cat.ly + 0.2 * cat.hk, top)),
        "SIDE": (-1.30 * k * cat.ly, -0.02, top), "LIMBS": cat.limbs, "FOOT": cat.foot,
        "SOLE_RADIUS": 0.110 * cat.pk, "PIVOT": cat.pivot})
    for method in ("skeleton", "masses", "parts", "weigh", "unwrap_boost", "dense_places", "sizes", "measure", "far_pieces"):
        namespace[method] = getattr(cat, method)


SOURCES = ["lioness.py", "lion_coat.py", "lion_motion.py"]
LOW, SIT, SLEEP = 0.462, 0.305, 0.548  # how far the body comes down lying, sitting and asleep
JPEG_QUALITY, ROUGH_SHRINK = 86, 2  # a kind must stay under 6 MB
STAGED = True  # one run would be too long: built in stages (see README.md)
APART = True  # nothing of the unwrap over anything else
PACK = "AABB"  # so that a build stage stays short
RUMP = 0.17  # lying, her right hind leg splays a little more: the hock stays out of the ground
PROP = 0.086  # asleep her shoulders lie a little high, so that the whiskers clear the ground
MID_DROPS = ("whisker", "teeth", "cheek")
# 0.882: her withers at 0.90 m; her head a tenth larger than the body's size would give
build(globals(), Cat(k=0.893, long=1.04, head=1.555, fuller=True, cheeks=0.225, face=0.59), "lioness", "lioness", seeds=(21, 340, 1201),
      speeds={"walk": 1.2, "trot": 3.2, "run": 14.0, "stalk": 0.45},
      views={"scale": 0.66, "at": [0.0, 0.52, 0.02], "head": [0.0, 0.83, -0.74], "headside": [0.0, 0.83, -0.72],
             "head_scale": 0.55, "seam": [0.0, 0.62, -0.10], "legs": [0.0, 0.27, -0.05], "sheet": [0.0, 0.52, 0.05]},
      measures={"shoulder_height": 0.90, "body_length": 1.60, "head_length": 0.36})
