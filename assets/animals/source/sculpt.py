"""What shows through an animal's skin: muscles, tendons, veins and folds, laid over the blended masses
as a small push in or out. Every animal draws its own lines in the side view; this is what they share."""
import numpy as np

import kit


def lines(side, drawn):
    """(metres) The push at points of the side view (n, 2) of [(points (y, z), width, depth)], each line
    fading toward its ends."""
    out = np.zeros(len(side))
    for points, width, depth in drawn:
        d, t = kit.polyline(side, points)
        out += depth * kit.smooth(width, 0.0, d) * np.sin(np.pi * np.clip(t, 0.10, 0.90)) ** 0.7
    return out


def crooked(q, much, seed):
    """The side view of points q, a little wandering, so that no line is drawn with a ruler."""
    return q[:, 1:] + np.stack([kit.noise(q * 9.0, seed), kit.noise(q * 9.0, seed + 1)], 1) * much


def normals(v, faces):
    n = np.zeros_like(v)
    tri = v[faces]
    face = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
    for i in range(3):
        for axis in range(3):
            n[:, axis] += np.bincount(faces[:, i], weights=face[:, axis], minlength=len(v))
    return n / np.maximum(np.linalg.norm(n, axis=1), 1e-12)[:, None]


def push(v, faces, relief):
    return v + normals(v, faces) * relief(v)[:, None]
