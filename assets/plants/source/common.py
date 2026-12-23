"""Shared helpers: PNG writing, periodic noise and a mesh builder.

All geometry here uses Godot axes (+Y up, -Z forward); the conversion to
Blender axes happens only when the objects are created.
"""
import math
import random
import struct
import zlib

import numpy as np


def write_png(path, image):
    """image: float array (h, w, 3 or 4) in 0..1."""
    data = (np.clip(image, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8)
    height, width, channels = data.shape
    raw = b"".join(b"\x00" + data[y].tobytes() for y in range(height))

    def chunk(tag, body):
        return struct.pack(">I", len(body)) + tag + body + struct.pack(">I", zlib.crc32(tag + body))

    kind = 6 if channels == 4 else 2
    with open(path, "wb") as handle:
        handle.write(b"\x89PNG\r\n\x1a\n")
        handle.write(chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, kind, 0, 0, 0)))
        handle.write(chunk(b"IDAT", zlib.compress(raw, 9)))
        handle.write(chunk(b"IEND", b""))


def read_png(path):
    """Reads back a PNG written by write_png (unfiltered rows only)."""
    with open(path, "rb") as handle:
        data = handle.read()
    at, body, header = 8, b"", None
    while at < len(data):
        length = struct.unpack(">I", data[at:at + 4])[0]
        tag, chunk = data[at + 4:at + 8], data[at + 8:at + 8 + length]
        if tag == b"IHDR":
            header = struct.unpack(">IIBBBBB", chunk)
        elif tag == b"IDAT":
            body += chunk
        at += 12 + length
    width, height, channels = header[0], header[1], 4 if header[3] == 6 else 3
    rows = np.frombuffer(zlib.decompress(body), np.uint8).reshape(height, width * channels + 1)
    return rows[:, 1:].reshape(height, width, channels) / 255.0


# ---------------------------------------------------------------- noise

def value_noise(width, height, cells_x, cells_y, seed):
    """Tileable 2D value noise in 0..1."""
    rng = np.random.default_rng(seed)
    grid = rng.random((cells_y, cells_x))
    x = np.arange(width) * cells_x / width
    y = np.arange(height) * cells_y / height
    x0 = x.astype(int)
    y0 = y.astype(int)
    fx = x - x0
    fy = y - y0
    fx = fx * fx * (3 - 2 * fx)
    fy = fy * fy * (3 - 2 * fy)
    x1 = (x0 + 1) % cells_x
    y1 = (y0 + 1) % cells_y
    a = grid[np.ix_(y0, x0)]
    b = grid[np.ix_(y0, x1)]
    c = grid[np.ix_(y1, x0)]
    d = grid[np.ix_(y1, x1)]
    top = a + (b - a) * fx[None, :]
    bottom = c + (d - c) * fx[None, :]
    return top + (bottom - top) * fy[:, None]


def fbm(width, height, cells_x, cells_y, octaves, seed, gain=0.5):
    total = np.zeros((height, width))
    amplitude = 1.0
    norm = 0.0
    for i in range(octaves):
        total += amplitude * value_noise(width, height, cells_x << i, cells_y << i, seed + i * 31)
        norm += amplitude
        amplitude *= gain
    return total / norm


def noise3(points, scale, seed, octaves=1):
    """3D value noise in -1..1 for an (n, 3) array."""
    rng = np.random.default_rng(seed)
    table = rng.random(4096)
    total = np.zeros(len(points))
    amplitude = 1.0
    norm = 0.0
    for o in range(octaves):
        p = points * scale * (2 ** o) + 101.3 * o
        base = np.floor(p).astype(np.int64)
        f = p - base
        f = f * f * (3 - 2 * f)
        value = np.zeros(len(points))
        for corner in range(8):
            off = np.array([corner & 1, (corner >> 1) & 1, (corner >> 2) & 1])
            k = base + off
            index = (k[:, 0] * 73856093 ^ k[:, 1] * 19349663 ^ k[:, 2] * 83492791) % 4096
            weight = np.prod(np.where(off == 1, f, 1 - f), axis=1)
            value += table[index] * weight
        total += amplitude * (value * 2 - 1)
        norm += amplitude
        amplitude *= 0.5
    return total / norm


# ---------------------------------------------------------------- vectors

def v(x, y, z):
    return np.array((x, y, z), dtype=float)


UP = v(0, 1, 0)


def norm(a):
    length = np.linalg.norm(a)
    return a / length if length > 1e-9 else v(0, 1, 0)


def lerp(a, b, t):
    return a + (b - a) * t


def side_of(direction):
    """A unit vector at right angles to direction."""
    ref = UP if abs(direction[1]) < 0.95 else v(1, 0, 0)
    return norm(np.cross(direction, ref))


def rotate(vector, axis, angle):
    axis = norm(axis)
    return (vector * math.cos(angle) + np.cross(axis, vector) * math.sin(angle)
            + axis * np.dot(axis, vector) * (1 - math.cos(angle)))


def bezier(p0, p1, p2, p3, count):
    out = []
    for i in range(count):
        t = i / (count - 1)
        s = 1 - t
        out.append(p0 * s ** 3 + p1 * 3 * s * s * t + p2 * 3 * s * t * t + p3 * t ** 3)
    return out


def path_at(points, t):
    """Point and direction at fraction t of a polyline."""
    f = max(0.0, min(0.9999, t)) * (len(points) - 1)
    i = int(f)
    return lerp(points[i], points[i + 1], f - i), norm(points[i + 1] - points[i])


# ---------------------------------------------------------------- mesh

SOLID_COLUMNS = 8
LEAF_COLUMNS = 4
LEAF_ROWS = 7


class Surface:
    def __init__(self):
        self.position = []
        self.normal = []
        self.uv = []
        self.uv2 = []
        self.colour = []
        self.faces = []

    def vertex(self, position, normal, uv, uv2, colour):
        self.position.append(position)
        self.normal.append(normal)
        self.uv.append(uv)
        self.uv2.append(uv2)
        self.colour.append(colour)
        return len(self.position) - 1

    def triangles(self):
        return sum(len(f) - 2 for f in self.faces)


class Builder:
    """Collects a plant's triangles, one Surface per material."""

    def __init__(self, bend=0.0):
        self.surfaces = {}
        self.bend = bend  # how much the bike can push this plant aside

    def surface(self, name):
        if name not in self.surfaces:
            self.surfaces[name] = Surface()
        return self.surfaces[name]

    def triangles(self):
        return sum(s.triangles() for s in self.surfaces.values())

    def bounds(self):
        points = np.concatenate([np.array(s.position) for s in self.surfaces.values() if s.position])
        return points.min(axis=0), points.max(axis=0)

    def tube(self, points, radii, sides, column, wind=None, phase=0.0, v_scale=0.5,
             repeats=1, ao=None, ribs=0.0, rib_count=4, cap=True):
        """A bark or succulent tube. wind: per point (trunk, branch) weights."""
        surface = self.surface("solid")
        count = len(points)
        direction = norm(points[1] - points[0])
        side = side_of(direction)
        rings = []
        length = 0.0
        for i in range(count):
            if i > 0:
                length += np.linalg.norm(points[i] - points[i - 1])
            ahead = points[min(i + 1, count - 1)] - points[max(i - 1, 0)]
            direction = norm(ahead)
            side = norm(side - direction * np.dot(side, direction))
            other = np.cross(direction, side)
            trunk, branch = wind[i] if wind else (0.0, 0.0)
            occlusion = ao[i] if ao else 1.0
            ring = []
            for r in range(repeats):
                column_ring = []
                for k in range(sides + 1):
                    angle = 2 * math.pi * (r + k / sides) / repeats
                    radial = side * math.cos(angle) + other * math.sin(angle)
                    radius = radii[i]
                    if ribs > 0.0:
                        wave = math.cos(angle * rib_count)
                        radius *= 1.0 - ribs + ribs * 2.0 * max(wave, 0.0) ** 2
                    u = (column + 0.01 + 0.98 * k / sides) / SOLID_COLUMNS
                    column_ring.append(surface.vertex(
                        points[i] + radial * radius, radial, (u, length * v_scale),
                        (phase, self.bend), (trunk, branch, 0.0, occlusion)))
                ring.append(column_ring)
            rings.append(ring)
        for i in range(count - 1):
            for r in range(repeats):
                a = rings[i][r]
                b = rings[i + 1][r]
                for k in range(sides):
                    surface.faces.append((a[k], a[k + 1], b[k + 1], b[k]))
        if cap and radii[-1] > 0.004:
            trunk, branch = wind[-1] if wind else (0.0, 0.0)
            tip = surface.vertex(points[-1] + direction * radii[-1] * 0.8, direction,
                                 ((column + 0.5) / SOLID_COLUMNS, length * v_scale),
                                 (phase, self.bend), (trunk, branch, 0.0, ao[-1] if ao else 1.0))
            for r in range(repeats):
                last = rings[-1][r]
                for k in range(sides):
                    surface.faces.append((last[k], last[k + 1], tip))

    def card(self, base, along, across, length, width, cell, normal, wind=(0.0, 0.0, 0.0),
             phase=0.0, ao=1.0, segments=1, droop=0.0, material="foliage", region=(0, 0, 1, 1)):
        """A leaf card. The texture's bottom edge sits at base and it grows along 'along'.

        wind = (trunk, branch, flutter) at the tip; droop bends the card down.
        region = (u0, v0, u1, v1) inside the cell.
        """
        surface = self.surface(material)
        cx, cy = cell % LEAF_COLUMNS, cell // LEAF_COLUMNS
        along = norm(along)
        across = norm(across)
        inset = 0.004
        rows = []
        position = np.array(base, dtype=float)
        direction = along.copy()
        for s in range(segments + 1):
            t = s / segments
            if s > 0:
                direction = norm(direction - UP * droop / segments)
                position = position + direction * (length / segments)
            row = []
            for k in (0, 1):
                u = region[0] + (region[2] - region[0]) * k
                tv = region[3] - (region[3] - region[1]) * t
                u = min(max(u, inset), 1 - inset)
                tv = min(max(tv, inset), 1 - inset)
                point = position + across * width * (k - 0.5)
                n = normal(point) if callable(normal) else normal
                row.append(surface.vertex(
                    point, n, ((cx + u) / LEAF_COLUMNS, (cy + tv) / LEAF_ROWS), (phase, self.bend),
                    (wind[0], wind[1] * (0.6 + 0.4 * t), wind[2] * t, ao)))
            rows.append(row)
        for s in range(segments):
            a, b = rows[s], rows[s + 1]
            surface.faces.append((a[0], a[1], b[1], b[0]))

    def grid(self, rows, normals, uvs, colours, material="foliage", uv2=None):
        """A sheet from rows of points (all rows the same length)."""
        surface = self.surface(material)
        index = []
        for r, row in enumerate(rows):
            line = []
            for k, point in enumerate(row):
                line.append(surface.vertex(point, normals[r][k], uvs[r][k],
                                           uv2 if uv2 else (0.0, self.bend), colours[r][k]))
            index.append(line)
        for r in range(len(rows) - 1):
            for k in range(len(rows[r]) - 1):
                surface.faces.append((index[r][k], index[r][k + 1], index[r + 1][k + 1], index[r + 1][k]))


def seeded(name, extra=0):
    return random.Random(zlib.crc32(name.encode()) + extra)
