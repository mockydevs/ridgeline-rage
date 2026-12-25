"""The two far levels are lofted by hand from each animal's own far shapes, so that thin legs stay
legs. They wear the side view in the bottom of the texture. These are the tools for those shapes."""
import numpy as np

import kit


def ring(y, z, up, wide, sides, tilt=0.0):
    a = np.arange(sides) * 2 * np.pi / sides + np.pi / 2
    across = np.cos(a) * wide
    rise = np.sin(a) * up
    return np.stack([across, y - rise * np.sin(tilt), z + rise * np.cos(tilt)], 1)


def triangle_caps(rings):
    """A closed tube with three sides, its ends single triangles."""
    n = 3
    verts, faces = kit.loft(rings, False, False)
    faces = faces.tolist()
    last = (len(rings) - 1) * n
    edges = {(f[i], f[(i + 1) % 3]) for f in faces for i in range(3)}
    for base in (0, last):
        tri = [base, base + 1, base + 2]
        if (tri[0], tri[1]) in edges:
            tri.reverse()
        faces.append(tri)
    faces = np.array(faces)
    tri = verts[faces] - verts.mean(0)
    if np.einsum("ij,ij->i", tri[:, 0], np.cross(tri[:, 1], tri[:, 2])).sum() < 0:
        faces = faces[:, ::-1]
    return verts, faces


def make(animal, level):
    """level: "far" or "vfar"."""
    verts, faces, base = [], [], 0
    for v, f in animal.far_pieces(level):
        verts.append(v)
        faces.append(f + base)
        base += len(v)
    return np.concatenate(verts), np.concatenate(faces)
