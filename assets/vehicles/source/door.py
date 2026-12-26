"""The driver's door of the two player cars: where its shut lines run, and cutting along them.

Used by duara.py (the close body) and cabins.py (what the driver sees of the same door), so that
both swing about one hinge. Axes as the game's: -Z forward, +X right.
"""
from kit import Mesh, V, table

# front and rear shut lines, the foot of the door
MODELS = {
    "saloon": dict(front=-0.97, rear=0.375, foot=0.37, handle=(0.14, 0.82)),
    "pickup": dict(front=-1.04, rear=-0.065, foot=0.64, handle=(-0.285, 1.07)),
}


def side_x(tree, y, z):
    """How far out the skin is at (y, z), seen from the driver's side; None past it."""
    hit = tree.ray_cast(V(3.0, y, z), V(-1.0, 0.0, 0.0))[0]
    return hit.x if hit else None


def hinge(name, body):
    """On the front shut line, at the skin: the door swings about the upright through here."""
    spec = MODELS[name]
    z = spec["front"] + 0.012
    y = table(body.c["belt"], z) - 0.2
    return V(side_x(body.tree, y, z) - 0.004, spec["foot"], z)


def outline(name, body):
    """The door's edge seen from the side: a convex ring of (z, y), anticlockwise in that plane.
    `body` is a built modern.Body of the car."""
    door, c = MODELS[name], body.c

    def top(z):
        y = body.section(z)[9][1]
        if y > body.pivot:
            y = body.pivot + (y - body.pivot) * body.ky
        return y + 0.032

    def belt(z):
        return table(c["belt"], z)

    low_front, high_front = c["windows"][0][:2]
    front, rear, foot = door["front"], door["rear"], door["foot"]
    points = [(front, foot), (rear, foot), (rear, top(rear)), (front, belt(front) + 0.03),
              (low_front - 0.025, belt(low_front) + 0.06), (high_front, top(high_front))]
    for i in range(1, 5):
        z = high_front + (rear - high_front) * i / 5.0
        points.append((z, top(z)))
    return hull(points)


def hull(points):
    points = sorted(set(points))

    def turn(o, a, b):
        return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])

    out = []
    for run in (points, points[::-1]):
        part = []
        for p in run:
            while len(part) >= 2 and turn(part[-2], part[-1], p) <= 0:
                part.pop()
            part.append(p)
        out += part[:-1]
    return out


def clip(poly, a, b, keep):
    """[(point, uv)] cut to one side of the line a-b in (z, y); keep 1 the inner side, -1 the outer."""
    ez, ey = b[0] - a[0], b[1] - a[1]
    d = [keep * (ez * (p.y - a[1]) - ey * (p.z - a[0])) for p, _ in poly]
    out = []
    for i, (p, uv) in enumerate(poly):
        j = (i + 1) % len(poly)
        if d[i] >= -1e-9:
            out.append((p, uv))
        if (d[i] > 1e-9 and d[j] < -1e-9) or (d[i] < -1e-9 and d[j] > 1e-9):
            t = d[i] / (d[i] - d[j])
            q, other = poly[j]
            out.append((p.lerp(q, t), (uv[0] + (other[0] - uv[0]) * t, uv[1] + (other[1] - uv[1]) * t)))
    return out


class Sorter:
    """Shares faces out between what stays and what goes with the door."""

    def __init__(self, ring, kind=Mesh):
        self.ring = ring
        self.stays, self.goes = kind(), kind()
        self._index = [{}, {}]

    def _add(self, which, poly, mat):
        mesh = (self.stays, self.goes)[which]
        index = self._index[which]
        ids, uvs = [], []
        for p, uv in poly:
            key = (round(p.x, 5), round(p.y, 5), round(p.z, 5))
            if key not in index:
                index[key] = mesh.v(p)
            if index[key] not in ids:
                ids.append(index[key])
                uvs.append(uv)
        if len(ids) >= 3:
            mesh.faces.append((ids, mat, uvs))

    def put(self, verts, face, door_side):
        """One face; `door_side` says whether it may belong to the door at all."""
        idx, mat, uvs = face
        inside = [(verts[i], uv) for i, uv in zip(idx, uvs)]
        if not door_side:
            self._add(0, inside, mat)
            return
        rest = []
        for a, b in zip(self.ring, self.ring[1:] + self.ring[:1]):
            piece = clip(inside, a, b, -1)
            inside = clip(inside, a, b, 1)
            if len(piece) >= 3:
                rest.append(piece)
            if len(inside) < 3:
                break
        if len(inside) < 3:
            self._add(0, [(verts[i], uv) for i, uv in zip(idx, uvs)], mat)
            return
        self._add(1, inside, mat)
        for piece in rest:
            self._add(0, piece, mat)


def split(mesh, ring, select, kind=Mesh):
    """(what stays, what goes with the door). `select(points)` says whether a face may be the door's."""
    sorter = Sorter(ring, kind)
    for face in mesh.faces:
        sorter.put(mesh.verts, face, select([mesh.verts[i] for i in face[0]]))
    return sorter.stays, sorter.goes


def edges_once(mesh, faces):
    """The edges only one of these faces has, as the faces run them."""
    seen = {}
    for idx, _, _ in faces:
        for a, b in zip(idx, idx[1:] + idx[:1]):
            key = (min(a, b), max(a, b))
            seen[key] = None if key in seen else (a, b)
    return [e for e in seen.values() if e]
