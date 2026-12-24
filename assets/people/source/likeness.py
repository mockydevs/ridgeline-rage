"""A head made like a designed one: its shape moved until it has the proportions of the design, and the
pictures of the design (front and left side) laid on its skin.

Points of the face are given in views of the model as it is without this (1000 px = 0.28 m, middle at MIDDLE)
and in the pictures of the design. Those with two places in the design are pairs; the second is on the right."""
import os

import bpy
import numpy as np

PX = 0.28 / 1000
DESIGNS = {
    "man": {
        "folder": "P01", "skin": "designed_male", "middle": (0.0566, 1.6216), "scale": 1.5, "eyes": (537, 603), "level": 417,
        "front": [
            ((392, 417), (363, 601), (701, 604)), ((440, 419), (443, 613), (628, 616)), ((348, 417), (293, 603), (785, 608)),
            ((392, 402), (363, 574), (701, 578)), ((392, 432), (363, 625), (701, 628)), ((437, 552), (425, 780), (646, 780)),
            ((500, 581), (536, 818)), ((500, 420), (536, 605)), ((412, 649), (398, 953), (678, 953)), ((500, 656), (538, 947)),
            ((500, 622), (538, 888)), ((500, 703), (538, 1012)), ((500, 832), (538, 1222)), ((325, 730), (245, 1080), (822, 1060)),
            ((400, 795), (350, 1170), (735, 1165)), ((272, 590), (177, 880), (865, 880)), ((207, 440), (67, 690), (956, 690)),
            ((225, 392), (100, 617), (930, 620)), ((245, 578), (155, 887), (885, 887)), ((250, 400), (165, 640), (880, 640)),
            ((250, 330), (150, 480), (890, 480)), ((500, 37), (536, 60)), ((312, 780), (195, 1250), (835, 1250), "still"),
        ],
        # The third number is where the point lies across the face in the front view.
        "side": [
            ((122, 548, 500), (25, 745)), ((160, 590, 500), (85, 803)), ((200, 430, 500), (135, 605)), ((183, 330, 500), (118, 490)),
            ((205, 220, 500), (180, 345)), ((262, 140, 500), (245, 215)), ((152, 630, 500), (52, 875)), ((172, 655, 500), (65, 903)),
            ((206, 648, 412), (158, 912)), ((163, 680, 500), (57, 940)), ((190, 770, 500), (78, 1060)), ((240, 808, 500), (150, 1148)),
            ((380, 832, 500), (325, 1130)), ((252, 418, 348), (255, 603)), ((215, 420, 392), (190, 605)), ((207, 545, 437), (158, 765)),
            ((560, 391, 225), (672, 570)), ((525, 580, 245), (607, 815)), ((608, 465, 207), (738, 660)), ((505, 500, 260), (595, 690)),
            ((540, 37, 500), (650, 95)), ((878, 330, 500), (985, 470)), ((780, 690, 500), (880, 940)), ((425, 930, 500), (390, 1290)),
            ((800, 850, 500), (910, 1150)),
        ],
        # m forwards, at heights of the front view
        "forward": [(330, 0.0), (548, 0.0), (630, 0.0025), (680, 0.0045), (770, 0.006), (832, 0.004), (900, 0.0)],
    },
    "woman": {
        "folder": "P02", "skin": "designed_female", "middle": (0.0332, 1.5179), "scale": 1.485, "eyes": (525, 690), "level": 420,
        "front": [
            ((400, 420), (375, 688), (674, 692)), ((440, 424), (447, 710), (601, 710)), ((357, 417), (300, 686), (750, 690)),
            ((400, 404), (375, 660), (674, 664)), ((400, 436), (375, 718), (674, 720)), ((443, 543), (437, 860), (616, 860)),
            ((500, 565), (527, 897)), ((500, 425), (524, 700)), ((416, 625), (403, 998), (650, 998)), ((500, 632), (527, 1000)),
            ((500, 604), (527, 948)), ((500, 675), (527, 1062)), ((500, 760), (530, 1195)), ((335, 690), (285, 1075), (757, 1078)),
            ((400, 738), (385, 1160), (665, 1160)), ((272, 585), (230, 890), (820, 890)), ((203, 440), (138, 690), (897, 690)),
            ((215, 414), (158, 643), (880, 641)), ((245, 582), (215, 896), (832, 893)), ((245, 415), (185, 650), (850, 650)),
            ((243, 330), (170, 520), (868, 520)), ((500, 37), (527, 120)), ((340, 780), (287, 1200), (750, 1200), "still"),
        ],
        "side": [
            ((147, 522, 500), (36, 845)), ((182, 567, 500), (85, 893)), ((203, 430, 500), (122, 700)), ((207, 330, 500), (105, 550)),
            ((240, 215, 500), (140, 440)), ((315, 118, 500), (245, 290)), ((174, 606, 500), (62, 955)), ((195, 628, 500), (80, 990)),
            ((224, 624, 416), (158, 994)), ((182, 655, 500), (67, 1022)), ((211, 715, 500), (100, 1100)), ((260, 763, 500), (150, 1170)),
            ((380, 768, 500), (325, 1153)), ((268, 425, 357), (240, 705)), ((248, 420, 400), (180, 712)), ((210, 545, 443), (148, 855)),
            ((555, 414, 215), (665, 650)), ((525, 583, 245), (595, 902)), ((598, 480, 203), (728, 740)), ((503, 520, 262), (570, 800)),
            ((540, 37, 500), (560, 160)), ((855, 330, 500), (880, 480)), ((733, 690, 500), (800, 1080)), ((445, 870, 500), (410, 1330)),
            ((760, 850, 500), (830, 1300)),
        ],
        "forward": [(215, 0.0), (330, 0.0025), (430, 0.0), (522, 0.0), (606, 0.002), (655, 0.0034), (715, 0.0048), (763, 0.003), (830, 0.0)],
    },
}


class Bend:
    """A smooth map of the plane that takes some points exactly to others (thin plate spline)."""

    def __init__(self, a, b, soft=0.0):
        self.a = np.asarray(a, float)
        b = np.asarray(b, float)
        self.unit = np.ptp(self.a, axis=0).max()
        self.a = self.a / self.unit
        n = len(self.a)
        p = np.concatenate([np.ones((n, 1)), self.a], axis=1)
        k = self.kernel(self.a) + np.eye(n) * soft
        m = np.block([[k, p], [p.T, np.zeros((3, 3))]])
        self.w = np.linalg.solve(m, np.concatenate([b, np.zeros((3, b.shape[1]))]))

    def kernel(self, q):
        d = ((q[:, None] - self.a[None]) ** 2).sum(axis=2)
        return d * np.log(np.maximum(d, 1e-12)) * 0.5

    def __call__(self, q):
        q = np.asarray(q, float) / self.unit
        out = []
        for part in np.array_split(q, max(1, len(q) // 100000)):
            out.append(self.kernel(part) @ self.w[:-3] + self.w[-3] + part @ self.w[-2:])
        return np.concatenate(out)


def smoothstep(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


class Likeness:
    def __init__(self, name):
        self.d = DESIGNS[name]
        self.cy, self.cz = self.d["middle"]
        a, b = [], []
        for one in self.d["front"]:
            (x, y), places = one[0], [p for p in one[1:] if p != "still"]
            goal = np.mean([[(p[0] - self.d["eyes"][0]) * s, p[1] - self.d["eyes"][1]] for p, s in zip(places, (1, -1))], axis=0) / self.d["scale"]
            goal = np.array([500 + goal[0], self.d["level"] + goal[1]])
            if len(places) == 1:
                goal[0] = 500
            if one[-1] == "still":
                goal = np.array([x, y], float)
            a.append((x, y))
            b.append(goal - (x, y))
            if len(places) == 2:
                a.append((1000 - x, y))
                b.append((goal - (x, y)) * (-1, 1))
        self.field = Bend(a, b, 0.002)
        self.a = a

    def front(self, p):
        return np.stack([500 - p[:, 0] / PX, 500 - (p[:, 2] - self.cz) / PX], axis=1)

    def side(self, p):
        return np.stack([500 - (p[:, 1] - self.cy) / PX, 500 - (p[:, 2] - self.cz) / PX], axis=1)

    def shift(self, p):
        """How far each point (m, as the figure stands) moves."""
        at = self.front(p)
        by = self.field(np.stack([at[:, 0], np.clip(at[:, 1], 0, 900)], axis=1))
        low = self.d["front"][-1][0][1]
        fade = 1 - smoothstep(at[:, 1], low - 40, low + 70)
        heights, forward = zip(*self.d["forward"])
        ahead = np.interp(at[:, 1], heights, forward) * smoothstep(self.side(p)[:, 0], 480, 280)
        return np.stack([-by[:, 0] * PX * fade, ahead, -by[:, 1] * PX * fade], axis=1)

    def move(self, p, what):
        by = self.shift(p)
        if what == "Eyes":
            # They stay round.
            for one in (p[:, 0] < 0, p[:, 0] >= 0):
                by[one] = self.shift((p[one].min(axis=0) + p[one].max(axis=0))[None] / 2)
        return p + by

    def points(self):
        """Landmarks in both views of the moved head, and in the pictures."""
        a, b = [], []
        for one in self.d["front"]:
            (x, y), places = one[0], [p for p in one[1:] if p != "still"]
            for k, place in enumerate(places):
                a.append(((500 - (x if k == 0 else 1000 - x)) * PX, self.cy + 0.09, self.cz + (500 - y) * PX))
                b.append(place)
        a = np.array(a)
        front = self.front(a + self.shift(a)), np.array(b, float)
        a = np.array([((500 - x) * PX, self.cy + (500 - y) * PX, self.cz + (500 - z) * PX) for (y, z, x), _ in self.d["side"]])
        return front, (self.side(a + self.shift(a)), np.array([p for _, p in self.d["side"]], float))


def load(path):
    image = bpy.data.images.load(path)
    rgb = np.array(image.pixels[:], np.float32).reshape(image.size[1], image.size[0], -1)[::-1, :, :3].copy()
    bpy.data.images.remove(image)
    return rgb


def sample(rgb, at):
    h, w = rgb.shape[:2]
    x, y = np.clip(at[:, 0], 0, w - 1.001), np.clip(at[:, 1], 0, h - 1.001)
    i, j = x.astype(int), y.astype(int)
    u, v = (x - i)[:, None], (y - j)[:, None]
    return (rgb[j, i] * (1 - u) + rgb[j, i + 1] * u) * (1 - v) + (rgb[j + 1, i] * (1 - u) + rgb[j + 1, i + 1] * u) * v


def spread(points, faces, corners, size):
    """Where on the figure each point of the skin's picture lies, and which way it looks there."""
    normals = np.zeros_like(points)
    for f in faces:
        normals[f] += np.cross(points[f[1]] - points[f[0]], points[f[-1]] - points[f[0]])
    normals /= np.maximum(np.linalg.norm(normals, axis=1), 1e-12)[:, None]
    where, look = np.zeros((size, size, 3), np.float32), np.zeros((size, size, 3), np.float32)
    known = np.zeros((size, size), bool)
    for f, uv in zip(faces, corners):
        uv = np.asarray(uv) * size - 0.5
        for k in range(1, len(f) - 1):
            t = uv[[0, k, k + 1]]
            x0, y0 = np.maximum(np.floor(t.min(axis=0)).astype(int) - 1, 0)
            x1, y1 = np.minimum(np.ceil(t.max(axis=0)).astype(int) + 2, size)
            e, g = t[1] - t[0], t[2] - t[0]
            area = e[0] * g[1] - e[1] * g[0]
            if abs(area) < 1e-9 or x1 <= x0 or y1 <= y0:
                continue
            y, x = np.mgrid[y0:y1, x0:x1]
            px, py = x - t[0][0], y - t[0][1]
            b = (px * g[1] - py * g[0]) / area
            c = (e[0] * py - e[1] * px) / area
            slack = 0.8 / max(abs(area) ** 0.5, 0.8)
            inside = (b > -slack) & (c > -slack) & (b + c < 1 + slack)
            exact = (b >= 0) & (c >= 0) & (b + c <= 1)
            put = inside & (exact | ~known[y0:y1, x0:x1])
            if not put.any():
                continue
            share = np.stack([1 - b - c, b, c], axis=2)[put]
            ids = [f[0], f[k], f[k + 1]]
            where[y0:y1, x0:x1][put] = share @ points[ids]
            look[y0:y1, x0:x1][put] = share @ normals[ids]
            known[y0:y1, x0:x1] |= put
    look /= np.maximum(np.linalg.norm(look, axis=2), 1e-9)[..., None]
    return where, look, known


def seen(at, depth):
    """Not behind something else, as an ear is before the neck."""
    cell = np.clip((at / 4).astype(int), 0, 299)
    nearest = np.full((300, 300), -1e9)
    np.maximum.at(nearest, (cell[:, 1], cell[:, 0]), depth)
    return smoothstep(depth - nearest[cell[:, 1], cell[:, 0]], -0.010, -0.005)


def paint(like, base, folder, points, faces, corners, outward):
    """`base` (rows from the bottom, as Blender has them) with the design's face on it."""
    size = base.shape[0]
    where, look, known = spread(points, faces, corners, size)
    look *= outward
    p, n = where[known], look[known]
    under = base[known]
    (fa, fb), (sa, sb) = like.points()
    front, side = load(os.path.join(folder, "head_front.png")), load(os.path.join(folder, "head_left.png"))
    at_front, at_side = like.front(p), like.side(p)
    in_front, in_side = Bend(fa, fb)(at_front), Bend(sa, sb)(at_side)
    first, second = sample(front, in_front), sample(side, in_side)
    grey = np.array([0.3, 0.5, 0.2])

    def there(picture, at):
        """1 on the head, 0 on the grey ground, a little in from its edge."""
        ground = picture[8, 8]
        off = (np.abs(picture - ground).max(axis=2) > 0.10).astype(np.float32)
        for axis in (0, 1):
            total = np.cumsum(np.pad(off, [(9, 8) if a == axis else (0, 0) for a in (0, 1)], mode="edge"), axis=axis)
            off = (np.take(total, range(17, total.shape[axis]), axis=axis) - np.take(total, range(0, total.shape[axis] - 17), axis=axis)) / 17
        return smoothstep(sample(np.repeat(off[..., None], 3, axis=2), at)[:, 0], 0.75, 1.0)

    lit_front = smoothstep(n[:, 1], 0.30, 0.72) * seen(at_front, p[:, 1]) * there(front, in_front)
    ends = smoothstep(at_side[:, 1], 940, 800)
    lit_side = smoothstep(np.abs(n[:, 0]), 0.12, 0.5) * there(side, in_side)
    for one in (p[:, 0] < 0, p[:, 0] >= 0):
        lit_side[one] *= seen(at_side[one], np.abs(p[one, 0]))
    # The same brightness where both see the skin.
    both = (lit_front > 0.3) & (lit_side > 0.3) & (first @ grey > 0.25) & (second @ grey > 0.25)
    second = second * (np.median(first[both], axis=0) / np.median(second[both], axis=0))
    bare = (lit_front > 0.9) & (first @ grey > 0.3)
    tint = np.median(first[bare], axis=0)
    skin = np.median(under[bare], axis=0)
    print("  design's skin", tint.round(3), "ours", skin.round(3), "both", int(both.sum()))
    gain = tint / skin
    whole = base * gain
    # Hair in the old picture keeps its own colour.
    dark = smoothstep(base @ grey, 0.10, 0.26)[..., None]
    whole = np.clip(whole * dark + base * (1 - dark), 0, 1)
    under = whole[known]
    # The eyes of the picture are not skin; what is there are the edges of the lids.
    eyes = np.zeros(len(p))
    marks = [m for m in like.d["front"][:5]]
    for k in (1, 2):
        inner, outer, up, down = (np.array(marks[i][k], float) for i in (1, 2, 3, 4))
        middle, wide = (inner + outer) / 2, abs(inner[0] - outer[0]) / 2
        tall = (down[1] - up[1]) / 2
        q = (in_front - [middle[0], (up[1] + down[1]) / 2]) / [wide * 1.02, tall * 1.05]
        eyes = np.maximum(eyes, 1 - smoothstep((np.abs(q) ** [1.6, 2.0]).sum(axis=1), 0.75, 1.1))
    first = first * (1 - eyes[:, None]) + tint * [0.72, 0.62, 0.60] * eyes[:, None]
    a = lit_front * ends
    b = lit_side * ends * (1 - a)
    rest = np.clip(1 - a - b, 0, 1)
    out = whole.copy()
    out[known] = first * a[:, None] + second * b[:, None] + under * rest[:, None]
    return out
