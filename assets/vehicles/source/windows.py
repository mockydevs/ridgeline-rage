"""The trim round the side windows of the two player cars, as the cabin shows it.

Everything here is drawn in the side view, (z, y), and laid on the inside of the skin, so that the
frames, the pillars, the roof's edge and the sill meet without steps whatever the body's curves do.
Used by cabins.py. Axes as the game's: -Z forward, +X right.
"""
from kit import V, table

# how far inside the skin the faces the driver sees lie
FRAME, RAIL, PILLAR, PILLAR_LOW = 0.022, 0.040, 0.042, 0.064


def none(p, c, n):
    return (0.0, 0.0)


class Side:
    """The two openings of one side of a car and how to lay a point of the side view on its skin."""

    def __init__(self, shell):
        self.shell, self.c, self.spec = shell, shell.c, shell.spec
        (lf, hf, hr, lr), (lf2, hf2, hr2, lr2) = self.c["windows"]
        slim = self.spec["slim"]
        # each opening: its bottom front, top front, top rear and bottom rear corners' z
        self.front = (lf - slim, hf - slim, hr, lr)
        self.rear = (lf2, hf2, hr2, lr2)
        # where the trim of the rear pillar ends, at the roof and at the sill
        screen = self.c.get("rear_screen")
        self.end = (screen[0], screen[1]) if screen else (self.spec["rear"] + 0.02,) * 2

    def belt(self, z):
        return table(self.c["belt"], z)

    def low(self, z):
        return self.belt(z) + 0.018

    def high(self, z):
        """The top of the side glass."""
        b = self.shell.b
        y = b.section(z)[9][1]
        return b.pivot + (y - b.pivot) * b.ky if y > b.pivot else y

    def roof(self, z):
        return self.shell.height(0.0, z) or self.high(z) + 0.09

    def at(self, side, z, y, inset):
        return V(side * (self.shell.half_width(y, z) - inset), y, z)

    def _line(self, z, low_z, high_z):
        """The height of a slanting edge that leaves the sill at low_z and meets the roof at high_z."""
        if abs(high_z - low_z) < 1e-4:
            return 9.0
        run = (z - low_z) / (high_z - low_z)
        a = self.low(low_z)
        return a + (self.high(high_z) - a) * run

    def top_of(self, z, opening):
        lf, hf, hr, lr = opening
        y = self.high(z)
        if z < hf:
            y = min(y, self._line(z, lf, hf))
        if z > hr:
            y = min(y, self._line(z, lr, hr))
        return max(y, self.low(z))

    def outline(self, opening):
        """The opening's edge in (z, y), its corners rounded, without needless points."""
        lf, hf, hr, lr = opening
        z0, z1 = min(lf, hf), max(hr, lr)
        step = 0.012
        zs = [z0 + (z1 - z0) * i / int((z1 - z0) / step) for i in range(int((z1 - z0) / step) + 1)]
        # the thin tip at the foot of the screen is closed off where the frame has room to turn
        zs = [z for z in zs if self.top_of(z, opening) - self.low(z) > 0.035]
        pts = [(z, self.low(z)) for z in zs]
        a, b = pts[-1][1], self.top_of(zs[-1], opening)
        n = max(1, int((b - a) / step))
        pts += [(zs[-1], a + (b - a) * i / n) for i in range(1, n)]
        pts += [(z, self.top_of(z, opening)) for z in zs[::-1]]
        a, b = self.top_of(zs[0], opening), self.low(zs[0])
        n = max(1, int((a - b) / step))
        pts += [(zs[0], a + (b - a) * i / n) for i in range(1, n)]
        for _ in range(7):
            pts = [tuple((pts[i - 1][k] + 2 * pts[i][k] + pts[(i + 1) % len(pts)][k]) / 4 for k in range(2))
                   for i in range(len(pts))]
        return thinned(pts)


def thinned(pts, far=0.085, off=0.0015):
    """A closed outline with the points left out that a straight piece would pass close by."""
    out = [pts[0]]
    last = 0
    for i in range(2, len(pts) + 1):
        a, b = pts[last], pts[i % len(pts)]
        dz, dy = b[0] - a[0], b[1] - a[1]
        length = max((dz * dz + dy * dy) ** 0.5, 1e-6)
        worst = max((abs(dz * (p[1] - a[1]) - dy * (p[0] - a[0])) / length for p in pts[last + 1:i]), default=0.0)
        if length > far or worst > off:
            last = i - 1
            out.append(pts[last])
    return out


def sweep(m, rings, mat, closed=False):
    """A solid through rings of equally many points: round, or closed by its two ends."""
    ids = [[m.v(p) for p in ring] for ring in rings]
    n = len(rings[0])
    pairs = list(zip(range(len(rings) - 1), range(1, len(rings))))
    if closed:
        pairs.append((len(rings) - 1, 0))
    # which way the faces look is decided once, by the volume they enclose, as the sections may be hollow-sided
    faces = []
    for i, j in pairs:
        for k in range(n):
            faces.append([ids[i][k], ids[i][(k + 1) % n], ids[j][(k + 1) % n], ids[j][k]])
    if not closed:
        faces.append(ids[0][::-1])
        faces.append(ids[-1][:])
    volume = 0.0
    origin = rings[0][0]
    for f in faces:
        p = [m.verts[i] - origin for i in f]
        for k in range(1, len(p) - 1):
            volume += p[0].dot(p[k].cross(p[k + 1]))
    for f in faces:
        if volume < 0:
            f = f[::-1]
        m.faces.append((f, mat, [(0.0, 0.0)] * len(f)))


def frame(m, side_of, side, opening, mat):
    """One unbroken rubber frame round an opening; its foot is the lip on the sill."""
    pts = side_of.outline(opening)
    n = len(pts)
    mid = (sum(p[0] for p in pts) / n, sum(p[1] for p in pts) / n)
    turn = sum(pts[i - 1][0] * pts[i][1] - pts[i][0] * pts[i - 1][1] for i in range(n))
    rings = []
    for i in range(n):
        a, b = pts[i - 1], pts[(i + 1) % n]
        dz, dy = b[0] - a[0], b[1] - a[1]
        length = max((dz * dz + dy * dy) ** 0.5, 1e-6)
        out = (dy / length, -dz / length) if turn > 0 else (-dy / length, dz / length)
        z, y = pts[i]
        rings.append([side_of.at(side, z + out[0] * d, y + out[1] * d, inset) for d, inset in
                      ((-0.007, 0.006), (-0.006, FRAME - 0.003), (0.001, FRAME), (0.011, FRAME - 0.002),
                       (0.015, FRAME - 0.012), (0.012, -0.002), (-0.004, -0.002))])
    sweep(m, rings, mat, closed=True)
    return mid


def stations(z0, z1, step):
    n = max(1, int((z1 - z0) / step + 0.999))
    return [z0 + (z1 - z0) * i / n for i in range(n + 1)]


def rail_top(side_of, z):
    # slim where it comes out of the screen's post, close above the driver's eye
    full = max(0.0, min(1.0, (z - side_of.front[1]) / 0.35))
    return min(side_of.high(z) + 0.028 + 0.030 * full, side_of.roof(z) - 0.028)


def rail(m, side_of, side, mat):
    """The roof's edge: one rounded moulding from the screen's post to the rear pillar."""
    rings = []
    for z in stations(side_of.front[1] + 0.12, side_of.end[0] + 0.01, 0.07):
        y, top = side_of.high(z), rail_top(side_of, z)
        rings.append([side_of.at(side, z, h, inset) for h, inset in
                      ((y - 0.004, 0.004), (y - 0.001, RAIL - 0.012), (y + 0.010, RAIL - 0.002),
                       (top - 0.008, RAIL - 0.004), (top + 0.002, RAIL - 0.016), (top + 0.010, 0.012), (top + 0.006, 0.0), (y + 0.004, 0.0))])
    sweep(m, rings, mat)


def pillar_inset(side_of, z, y):
    """Proud of the door cards below the sill, slimmer against the glass above."""
    t = max(0.0, min(1.0, (y - side_of.belt(z) + 0.04) / 0.08))
    return PILLAR_LOW + (PILLAR - PILLAR_LOW) * t * t * (3 - 2 * t)


def b_pillar(m, side_of, side, mat):
    z0, z1 = side_of.front[2] - 0.004, side_of.rear[0] + 0.004
    mid = (z0 + z1) / 2
    half = (z1 - z0) / 2
    top = side_of.high(mid) + 0.03
    belt = side_of.belt(mid)
    foot = side_of.spec["floor"] + 0.03
    ys = stations(foot, belt - 0.06, 0.11)[:-1] + stations(belt - 0.06, belt + 0.06, 0.03)[:-1] + stations(belt + 0.06, top, 0.08)
    rings = []
    for y in ys:
        ring = []
        for u, less in ((-1.0, 0.016), (-0.86, 0.004), (-0.45, -0.004), (0.0, -0.006), (0.45, -0.004), (0.86, 0.004), (1.0, 0.016)):
            # the foot of the pillar and its head flare a little, into the sill and the roof
            flare = 1.0 + 0.28 * max(0.0, min(1.0, (y - top + 0.10) / 0.10))
            z = mid + u * half * flare
            ring.append(side_of.at(side, z, y, pillar_inset(side_of, z, y) - less))
        ring += [side_of.at(side, mid + u * half, y, 0.004) for u in (1.0, 0.0, -1.0)]
        rings.append(ring)
    sweep(m, rings, mat)


def c_pillar(m, side_of, side, mat):
    """From the rear window's frame back to the glass behind, sill to roof."""
    lf, hf, hr, lr = side_of.rear
    z_low, z_high = max(hr, lr) - 0.006, min(hr, lr) - 0.006
    end_high, end_low = side_of.end
    columns = []
    for u in (0.0, 0.08, 0.36, 0.68, 0.92, 1.0):
        foot = z_low + (end_low - z_low) * u
        head = z_high + (end_high - z_high) * u
        a = side_of.belt(foot) - 0.035
        b = side_of.high(head) + 0.025
        columns.append([(foot + (head - foot) * t, a + (b - a) * t, u) for t in (i / 9 for i in range(10))])
    rings = []
    for row in zip(*columns):
        face = [side_of.at(side, z, y, 0.020 if u in (0.0, 1.0) else 0.032) for z, y, u in row]
        back = [side_of.at(side, z, y, 0.002) for z, y, u in (row[-1], row[0])]
        rings.append(face + back)
    sweep(m, rings, mat)


def sill(m, side_of, side, opening, mat, forward=-9.0):
    """A straight ledge from the top of the door card to the foot of the glass."""
    z0 = max(min(opening[0], opening[1]) + 0.01, forward)
    z1 = max(opening[2], opening[3])
    rings = []
    for z in stations(z0, z1, 0.12):
        belt = side_of.belt(z)
        rings.append([side_of.at(side, z, h, inset) for h, inset in
                      ((belt - 0.046, 0.004), (belt - 0.040, 0.052), (belt - 0.028, 0.060), (belt - 0.012, 0.056),
                       (belt + 0.006, 0.036), (belt + 0.014, 0.018), (belt + 0.010, 0.002))])
    sweep(m, rings, mat)


def keeps(side_of):
    """Where the skin's own lining may stay on the sides: wherever one of these is nought or more. The
    trim covers the rest. Each is cut by itself, or the cuts would run ragged where two meet."""
    lf, hf = side_of.front[0], side_of.front[1]

    def ahead(p, n):
        run = max(0.0, min(1.0, (p.y - side_of.low(lf)) / max(0.05, side_of.high(hf) - side_of.low(lf))))
        return lf + (hf - lf) * run - 0.03 - p.z

    return (lambda p, n: 0.45 - abs(p.x), lambda p, n: p.y - side_of.high(p.z) - 0.022,
            lambda p, n: side_of.belt(p.z) - 0.03 - p.y, ahead, lambda p, n: p.z - side_of.end[1])


def inside_glass(side_of, p):
    """Whether a piece of the skin's trim lies along a side window, where this file's trim takes over."""
    return abs(p.x) > 0.45 and side_of.front[1] - 0.03 < p.z < side_of.end[1] and p.y > side_of.belt(p.z) - 0.05
