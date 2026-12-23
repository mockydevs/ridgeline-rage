"""Weathered volcanic rocks: displaced, facetted icospheres with split edges."""
import math

import numpy as np

from common import Builder, noise3, seeded

# name: (kind, size in metres, collision, density per 100 m2)
ROCKS = {
    "boulder_a": ("boulder", 0.4, "none", 2.0),
    "boulder_b": ("boulder", 0.8, "convex", 1.0),
    "boulder_c": ("boulder", 1.5, "convex", 0.6),
    "boulder_d": ("boulder", 2.5, "convex", 0.25),
    "boulder_e": ("boulder", 4.0, "convex", 0.1),
    "rock_slab": ("slab", 2.6, "convex", 0.3),
    "stones": ("stones", 1.4, "none", 3.0),
    "outcrop": ("outcrop", 8.0, "trimesh", 0.02),
}


def icosphere(level):
    t = (1 + 5 ** 0.5) / 2
    verts = [(-1, t, 0), (1, t, 0), (-1, -t, 0), (1, -t, 0), (0, -1, t), (0, 1, t), (0, -1, -t), (0, 1, -t),
             (t, 0, -1), (t, 0, 1), (-t, 0, -1), (-t, 0, 1)]
    verts = [np.array(p, float) / np.linalg.norm(p) for p in verts]
    faces = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2),
             (10, 7, 6), (7, 1, 8), (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5),
             (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)]
    for _ in range(level):
        cache = {}

        def middle(a, b):
            key = (min(a, b), max(a, b))
            if key not in cache:
                m = verts[a] + verts[b]
                verts.append(m / np.linalg.norm(m))
                cache[key] = len(verts) - 1
            return cache[key]

        new = []
        for a, b, c in faces:
            ab, bc, ca = middle(a, b), middle(b, c), middle(c, a)
            new += [(a, ab, ca), (b, bc, ab), (c, ca, bc), (ab, bc, ca)]
        faces = new
    return np.array(verts), faces


def low_sphere(around=8, rows=4):
    verts = [(0.0, -1.0, 0.0)]
    for r in range(1, rows):
        a = math.pi * r / rows - math.pi / 2
        for k in range(around):
            b = 2 * math.pi * k / around
            verts.append((math.cos(a) * math.cos(b), math.sin(a), math.cos(a) * math.sin(b)))
    verts.append((0.0, 1.0, 0.0))
    faces = []
    top = len(verts) - 1
    for k in range(around):
        n = (k + 1) % around
        faces.append((0, 1 + k, 1 + n))
        for r in range(rows - 2):
            a, b = 1 + r * around, 1 + (r + 1) * around
            faces.append((a + k, b + k, b + n))
            faces.append((a + k, b + n, a + n))
        base = 1 + (rows - 2) * around
        faces.append((base + k, top, base + n))
    return np.array(verts), faces


def shape(directions, scale, seed, cuts, rough):
    """Turns unit directions into a rock surface. The same function at every level."""
    rng = np.random.default_rng(seed)
    radius = 1.0 + 0.32 * noise3(directions, 1.3, seed, 2)
    points = directions * radius[:, None]
    for _ in range(cuts):  # flat fracture faces
        n = rng.normal(size=3)
        n /= np.linalg.norm(n)
        limit = rng.uniform(0.66, 0.9)
        over = points @ n - limit
        points -= np.clip(over, 0, None)[:, None] * n * 0.92
    points += directions * (rough * noise3(directions, 4.5, seed + 1, 3))[:, None]
    points[:, 1] = np.where(points[:, 1] < -0.45, -0.45 + (points[:, 1] + 0.45) * 0.15, points[:, 1])
    return points * np.array(scale)


def add_mesh(surface, points, faces, ao, sharp=math.radians(38)):
    """Adds triangles, smoothing only across edges flatter than `sharp`."""
    faces = np.array(faces)
    normals = np.cross(points[faces[:, 1]] - points[faces[:, 0]], points[faces[:, 2]] - points[faces[:, 0]])
    lengths = np.linalg.norm(normals, axis=1, keepdims=True)
    unit = normals / np.maximum(lengths, 1e-12)
    touching = [[] for _ in points]
    for f, face in enumerate(faces):
        for i in face:
            touching[i].append(f)
    limit = math.cos(sharp)
    cache = {}
    for f, face in enumerate(faces):
        corner = []
        for i in face:
            group = tuple(g for g in touching[i] if unit[g] @ unit[f] > limit)
            key = (int(i), group)
            if key not in cache:
                n = normals[list(group) or [f]].sum(axis=0)
                n = n / max(np.linalg.norm(n), 1e-12)
                p = points[i]
                cache[key] = surface.vertex(p, n, (p[0], p[2]), (0.0, 0.0), (0.0, 0.0, 0.0, float(ao[i])))
            corner.append(cache[key])
        surface.faces.append(tuple(corner))


def occlusion(points, directions, seed, height):
    ground = np.clip((points[:, 1] + 0.1 * height) / (0.45 * height), 0, 1)
    crevice = np.clip(0.75 + 0.6 * noise3(directions, 4.5, seed + 1, 3), 0, 1)
    return np.clip((0.4 + 0.6 * ground) * (0.55 + 0.45 * crevice), 0, 1)


def block(surface, level, centre, scale, seed, cuts, rough, yaw=0.0):
    if level == -2:
        directions, faces = low_sphere(4, 2)
    else:
        directions, faces = low_sphere() if level < 0 else icosphere(level)
    points = shape(directions, scale, seed, cuts, rough if level >= 2 else rough * 0.4)
    c, s = math.cos(yaw), math.sin(yaw)
    points = points @ np.array(((c, 0, -s), (0, 1, 0), (s, 0, c)))
    ao = occlusion(points, directions, seed, scale[1] * 2)
    add_mesh(surface, points + np.array(centre), faces, ao)


def grow(name, lod):
    """lod 0, 1, 2 = near, middle, far."""
    kind, size, _, _ = ROCKS[name]
    r = seeded(name)
    builder = Builder()
    surface = builder.surface("rock")
    half = size / 2
    if kind == "boulder":
        scale = (half * r.uniform(0.95, 1.15), half * r.uniform(0.7, 0.85), half * r.uniform(0.85, 1.0))
        block(surface, (3, 2, -1)[lod], (0, scale[1] * 0.34, 0), scale, r.randrange(1 << 30), 9, 0.085)
    elif kind == "slab":
        scale = (half * 1.1, half * 0.3, half * 0.75)
        block(surface, (3, 2, -1)[lod], (0, scale[1] * 0.25, 0), scale, r.randrange(1 << 30), 10, 0.07)
    elif kind == "stones":
        for i in range(14):
            radius = math.sqrt((i + 0.4) / 14) * half
            angle = i * 2.39996
            s = r.uniform(0.07, 0.19) * (1.2 - radius / size)
            seed = r.randrange(1 << 30)
            if lod == 2 and i != 1:  # one stands for the cluster from far away
                continue
            block(surface, (1, 0, -1)[lod], (math.cos(angle) * radius, s * 0.25, math.sin(angle) * radius),
                  (s * r.uniform(1.0, 1.4), s * r.uniform(0.6, 0.9), s), seed, 6, 0.05, angle)
    else:  # a tall broken face of columns and ledges for the escarpment wall
        pieces = [((0.0, 2.0, 0.0), (3.4, 2.9, 2.0)), ((-2.6, 1.0, 0.6), (1.9, 1.9, 1.6)),
                  ((2.7, 1.4, 0.4), (1.8, 2.4, 1.5)), ((-0.8, 4.6, -0.2), (2.2, 2.2, 1.6)),
                  ((1.4, 5.6, -0.4), (1.6, 2.3, 1.3)), ((-0.4, 6.9, -0.4), (1.3, 1.2, 1.1)),
                  ((1.0, 0.4, 1.7), (1.5, 0.9, 1.1))]
        for i, (centre, scale) in enumerate(pieces):
            seed = r.randrange(1 << 30)
            block(surface, (3 if i == 0 else 2, 1, -2)[lod], centre, scale, seed, 11, 0.08, r.uniform(-0.3, 0.3))
    return builder
