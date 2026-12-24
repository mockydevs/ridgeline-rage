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
        "folder": "P01", "skin": "designed_male", "shoes": ("sneakers_white", (0.90, 0.90, 0.89)), "middle": (0.0566, 1.6216), "scale": 1.5, "eyes": (537, 603), "level": 417,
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
        "folder": "P02", "skin": "designed_female", "shoes": ("sneakers_cream", (0.86, 0.81, 0.72)), "waves": 0.013, "middle": (0.0332, 1.5179), "scale": 1.485, "eyes": (525, 690), "level": 420,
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
    "woman2": {
        "folder": "P04", "skin": "designed_dark", "tail": True, "middle": (0.0377, 1.5068), "scale": 1.49, "eyes": (527, 612), "level": 393,
        "front": [
            ((400, 393), (369, 612), (685, 612)), ((437, 397), (440, 629), (613, 629)), ((357, 392), (300, 614), (750, 612)),
            ((400, 378), (369, 585), (685, 585)), ((400, 408), (369, 640), (685, 640)), ((437, 505), (425, 775), (632, 775)),
            ((500, 534), (529, 808)), ((500, 398), (528, 605)), ((418, 598), (405, 934), (652, 932)), ((500, 604), (530, 920)),
            ((500, 567), (530, 857)), ((500, 652), (530, 987)), ((500, 752), (528, 1145)), ((333, 683), (238, 985), (787, 1000)),
            ((400, 735), (340, 1090), (720, 1090)), ((268, 565), (203, 850), (835, 850)), ((205, 430), (120, 625), (912, 630)),
            ((217, 399), (135, 590), (895, 587)), ((237, 568), (190, 850), (848, 852)), ((243, 402), (170, 600), (860, 600)),
            ((241, 320), (150, 480), (880, 480)), ((500, 37), (520, 70)), ((360, 790), (246, 1180), (782, 1180), "still"),
        ],
        "side": [
            ((147, 508, 500), (40, 745)), ((170, 545, 500), (85, 785)), ((207, 390, 500), (130, 610)), ((204, 320, 500), (119, 520)),
            ((240, 215, 500), (155, 395)), ((300, 150, 500), (225, 335)), ((161, 578, 500), (53, 845)), ((180, 602, 500), (75, 872)),
            ((208, 596, 418), (130, 877)), ((167, 625, 500), (55, 900)), ((210, 700, 500), (88, 975)), ((255, 758, 500), (150, 1035)),
            ((375, 770, 500), (310, 1030)), ((270, 395, 357), (238, 615)), ((250, 392, 400), (172, 617)), ((225, 500, 437), (138, 745)),
            ((555, 398, 217), (605, 600)), ((525, 568, 237), (530, 815)), ((600, 465, 205), (657, 650)), ((512, 500, 262), (530, 715)),
            ((540, 37, 500), (600, 190)), ((854, 300, 500), (968, 500)), ((733, 600, 500), (755, 870)), ((430, 850, 500), (355, 1200)),
            ((735, 830, 500), (780, 1200)),
        ],
        "forward": [(215, 0.0), (320, -0.002), (390, 0.0), (508, 0.0), (578, 0.0005), (625, 0.002), (700, 0.005), (758, 0.004), (850, 0.0)],
    },
    "woman3": {
        "folder": "P06", "skin": "designed_olive", "middle": (0.0377, 1.5486), "scale": 1.6, "eyes": (522, 660), "level": 411,
        "front": [
            ((400, 411), (360, 658), (679, 658)), ((438, 414), (437, 680), (609, 680)), ((354, 410), (293, 662), (752, 662)),
            ((400, 395), (360, 628), (679, 628)), ((400, 427), (360, 692), (679, 692)), ((445, 535), (433, 855), (617, 855)),
            ((500, 558), (525, 893)), ((500, 416), (524, 670)), ((417, 617), (402, 1000), (645, 1000)), ((500, 624), (526, 998)),
            ((500, 600), (526, 950)), ((500, 662), (526, 1052)), ((500, 751), (525, 1217)), ((340, 685), (240, 1090), (790, 1085)),
            ((400, 735), (370, 1185), (680, 1185)), ((280, 574), (182, 920), (848, 920)), ((211, 430), (58, 700), (967, 700)),
            ((225, 400), (90, 655), (940, 655)), ((245, 571), (160, 930), (865, 930)), ((253, 404), (165, 660), (858, 660)),
            ((256, 320), (150, 520), (875, 520)), ((500, 37), (520, 90)), ((335, 810), (248, 1250), (775, 1250), "still"),
        ],
        "side": [
            ((148, 515, 500), (50, 840)), ((190, 562, 500), (118, 905)), ((208, 410, 500), (170, 680)), ((208, 320, 500), (163, 550)),
            ((240, 200, 500), (190, 420)), ((310, 118, 500), (250, 290)), ((183, 604, 500), (105, 960)), ((202, 623, 500), (125, 998)),
            ((238, 614, 417), (215, 1007)), ((193, 642, 500), (110, 1030)), ((219, 700, 500), (133, 1135)), ((262, 743, 500), (195, 1210)),
            ((390, 750, 500), (385, 1207)), ((270, 413, 354), (308, 670)), ((253, 412, 400), (245, 672)), ((215, 540, 445), (200, 850)),
            ((560, 397, 225), (790, 673)), ((530, 573, 245), (715, 958)), ((605, 470, 211), (876, 770)), ((522, 510, 265), (710, 810)),
            ((530, 37, 500), (690, 95)), ((851, 330, 500), (1180, 540)), ((742, 650, 500), (950, 1200)), ((455, 870, 500), (470, 1400)),
            ((765, 830, 500), (960, 1330)),
        ],
        "forward": [(200, 0.0), (320, -0.0025), (410, 0.0), (515, 0.0), (604, 0.0), (642, 0.002), (700, 0.005), (743, 0.004), (830, 0.0)],
    },
    "man2": {
        "folder": "P07", "skin": "designed_brown", "middle": (0.0494, 1.5823), "scale": 1.6, "eyes": (526, 625), "level": 397,
        "front": [
            ((397, 397), (360, 625), (692, 625)), ((432, 400), (437, 640), (616, 640)), ((357, 396), (300, 627), (752, 627)),
            ((397, 384), (360, 603), (692, 603)), ((397, 410), (360, 650), (692, 650)), ((445, 535), (415, 830), (640, 830)),
            ((500, 558), (526, 855)), ((500, 402), (526, 635)), ((415, 630), (392, 984), (660, 984)), ((500, 636), (526, 976)),
            ((500, 605), (526, 925)), ((500, 684), (526, 1037)), ((500, 782), (526, 1237)), ((300, 690), (228, 1084), (818, 1084)),
            ((400, 768), (370, 1195), (680, 1195)), ((268, 555), (178, 895), (862, 895)), ((212, 420), (64, 660), (960, 660)),
            ((232, 372), (90, 608), (940, 608)), ((250, 551), (155, 903), (880, 903)), ((255, 375), (160, 640), (870, 640)),
            ((254, 320), (140, 520), (905, 520)), ((500, 37), (526, 75)), ((335, 790), (198, 1280), (830, 1280), "still"),
        ],
        "side": [
            ((132, 530, 500), (38, 765)), ((172, 562, 500), (88, 808)), ((198, 400, 500), (138, 625)), ((185, 320, 500), (122, 565)),
            ((200, 215, 500), (155, 460)), ((255, 140, 500), (205, 360)), ((163, 615, 500), (62, 865)), ((185, 634, 500), (90, 896)),
            ((207, 629, 415), (138, 900)), ((166, 660, 500), (68, 925)), ((183, 720, 500), (90, 1030)), ((235, 783, 500), (150, 1090)),
            ((365, 815, 500), (305, 1095)), ((243, 400, 357), (225, 632)), ((222, 398, 397), (185, 630)), ((188, 543, 445), (148, 772)),
            ((548, 371, 232), (600, 598)), ((505, 553, 250), (535, 832)), ((592, 440, 212), (663, 680)), ((512, 480, 258), (535, 725)),
            ((550, 37, 500), (600, 195)), ((868, 310, 500), (965, 600)), ((720, 710, 500), (800, 960)), ((415, 900, 500), (362, 1250)),
            ((790, 870, 500), (808, 1250)),
        ],
        "forward": [(215, 0.0), (320, -0.002), (400, 0.0), (530, 0.0), (615, 0.0), (660, 0.001), (720, 0.002), (783, 0.002), (880, 0.0)],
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

    def wave(self, p):
        """A tail of hair behind the head, fuller and in waves."""
        back = smoothstep(-p[:, 1], 0.070, 0.100)
        tie = p[p[:, 1] < -0.09, 2].max() - 0.02
        down = np.maximum(tie - p[:, 2], 0)
        t = back * smoothstep(down, 0.01, 0.12)
        size = self.d["waves"]
        out = p.copy()
        out[:, 0] += p[:, 0] * 0.45 * t + size * t * np.sin(down * 2 * np.pi / 0.115 + p[:, 1] * 25)
        out[:, 1] += -0.012 * t + size * 0.8 * t * np.cos(down * 2 * np.pi / 0.115 + p[:, 0] * 30)
        return out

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
    first = first * (1 - eyes[:, None]) + tint * [0.90, 0.84, 0.82] * eyes[:, None]
    a = lit_front * ends
    b = lit_side * ends * (1 - a)
    rest = np.clip(1 - a - b, 0, 1)
    out = whole.copy()
    out[known] = first * a[:, None] + second * b[:, None] + under * rest[:, None]
    return out


def spans(picture):
    """Of trousers laid flat: the rows they fill, the row where the legs part, and both legs' edges by row."""
    ground = picture[8, 8]
    on = np.abs(picture - ground).max(axis=2) > 0.12
    rows = np.nonzero(on.mean(axis=1) > 0.15)[0]
    top, end = rows[0], rows[-1]
    first = np.array([np.nonzero(r)[0][0] if r.any() else 0 for r in on])
    last = np.array([np.nonzero(r)[0][-1] if r.any() else 0 for r in on])
    middle = int(np.median((first + last)[rows]) / 2)
    gap = np.array([not on[r, middle - 6:middle + 7].any() for r in range(len(on))])
    crotch = next(r for r in range(top + (end - top) // 8, end) if gap[r:r + 12].all())
    inner = np.zeros((len(on), 2)) + middle
    for r in range(crotch, end + 1):
        empty = ~on[r]
        a = b = middle
        while a > 0 and empty[a]:
            a -= 1
        while b < on.shape[1] - 1 and empty[b]:
            b += 1
        inner[r] = a, b
    return top, crotch, end, first, last, inner


def paint_jeans(base, folder, points, faces, corners):
    """Trousers of the design wrapped round the legs: the front picture round the front half, the other behind."""
    where, _look, known = spread(points, faces, corners, base.shape[0])
    p = where[known]
    used = points[np.unique([i for f in faces for i in f])]
    low, high = used[:, 2].min(), used[:, 2].max()
    parts = used[np.abs(used[:, 0]) < 0.012, 2].min()
    steps = np.linspace(low, high, 60)

    def middles(some):
        """The middle of a tube at each height."""
        out = []
        for z in steps:
            ring = some[np.abs(some[:, 2] - z) < 0.03]
            out.append((ring[:, :2].min(axis=0) + ring[:, :2].max(axis=0)) / 2 if len(ring) > 3 else [np.nan, np.nan])
        out = np.array(out)
        for k in (0, 1):
            good = ~np.isnan(out[:, k])
            out[:, k] = np.interp(steps, steps[good], out[good, k])
        return out
    whole = middles(used)
    legs = [middles(used[(used[:, 0] > 0) & (used[:, 2] < parts + 0.02)]), middles(used[(used[:, 0] <= 0) & (used[:, 2] < parts + 0.02)])]
    blend = smoothstep(p[:, 2], parts - 0.06, parts + 0.05)
    which = np.where(p[:, 0] > 0, 0, 1)

    def round_(tube, q):
        x, y = q[:, 0] - np.interp(q[:, 2], steps, tube[:, 0]), q[:, 1] - np.interp(q[:, 2], steps, tube[:, 1])
        front = np.arctan2(y, x) / np.pi
        return front
    hip = round_(whole, p)
    leg = np.where(which == 0, round_(legs[0], p), round_(legs[1], p))
    on_leg = blend < 0.5
    ahead = np.where(on_leg, leg, hip) >= 0
    out = np.zeros_like(p)
    for behind, name in ((False, "jeans_front.png"), (True, "jeans_back.png")):
        picture = load(os.path.join(folder, name))
        top, crotch, end, first, last, inner = spans(picture)
        take = ahead != behind
        q = p[take]
        z = q[:, 2]
        row = np.where(z > parts, crotch - (z - parts) / (high - parts) * (crotch - top - 3), crotch + (parts - z) / (parts - low) * (end - crotch - 3))
        r = np.clip(row.astype(int), top + 2, end - 2)

        def share(turn):
            # From the picture's left to its right; seen from behind that is the other way round.
            u = np.where(turn < 0, 1 + turn, 1.0) if behind else np.clip(turn, 0, 1)
            return np.clip(u, 0.0, 1.0)
        u_hip, u_leg = share(hip[take]), share(leg[take])
        inset = 7.0
        a, b = first[r] + inset, last[r] - inset
        x_hip = a + (b - a) * u_hip
        left = (which[take] == 0) != behind
        la, lb = np.where(left, a, inner[r, 1] + inset * (r > crotch)), np.where(left, inner[r, 0] - inset * (r > crotch), b)
        x_leg = la + (lb - la) * u_leg
        t = blend[take]
        out[take] = sample(picture, np.stack([x_hip * t + x_leg * (1 - t), row], axis=1))
    done = base.copy()
    done[known] = out
    return done
