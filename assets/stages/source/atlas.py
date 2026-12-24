"""The stages' textures, all made here by code: one atlas (colour with a cut-out in alpha, normal, and
paint mask / roughness / metal) and the block paving's own repeating pair.

The atlas is 2048 square. Its top three rows are 24 tiles of 256 px that repeat seamlessly (the
game's shader wraps them), the rest holds printed things used once."""
import numpy as np

SIZE = 2048
TILE = 256
PAVING = 1024
PAVING_METRES = 1.6
MASK = 1.0  # the red of the third image: painted in the stage's colour

# name: (colour, roughness, metal, metres one tile covers, paint mask)
TILES = {
    "paint": ((0.93, 0.93, 0.93), 0.42, 0.0, 0.45, MASK),
    "charcoal": ((0.155, 0.165, 0.175), 0.46, 0.0, 0.45, 0.0),
    "white": ((0.90, 0.90, 0.87), 0.40, 0.0, 0.45, 0.0),
    "alu": ((0.70, 0.71, 0.72), 0.36, 0.85, 0.5, 0.0),
    "timber": ((0.60, 0.38, 0.20), 0.62, 0.0, 0.8, 0.0),
    "endgrain": ((0.48, 0.30, 0.17), 0.75, 0.0, 0.14, 0.0),
    "stone": ((0.52, 0.47, 0.40), 0.85, 0.0, 1.2, 0.0),
    "lasercut": ((0.92, 0.92, 0.92), 0.45, 0.0, 0.6, MASK),
    "rubber": ((0.075, 0.075, 0.08), 0.85, 0.0, 0.3, 0.0),
    "roof": ((0.34, 0.37, 0.40), 0.40, 0.5, 1.2, 0.0),
    "steel": ((0.60, 0.61, 0.62), 0.27, 1.0, 0.4, 0.0),
    "solar": ((0.045, 0.07, 0.15), 0.12, 0.25, 0.66, 0.0),
    "concrete": ((0.56, 0.54, 0.50), 0.9, 0.0, 0.8, 0.0),
    "red": ((0.66, 0.05, 0.035), 0.28, 0.0, 0.4, 0.0),
    "green": ((0.07, 0.36, 0.18), 0.5, 0.0, 0.4, 0.0),
    "yellow": ((0.95, 0.70, 0.04), 0.45, 0.0, 0.4, 0.0),
    "black": ((0.055, 0.055, 0.06), 0.55, 0.0, 0.3, 0.0),
    "reflect": ((0.86, 0.88, 0.90), 0.18, 0.6, 0.12, 0.0),
    "mirror": ((0.90, 0.93, 0.95), 0.03, 1.0, 0.3, 0.0),
    "leaf": ((0.30, 0.44, 0.16), 0.7, 0.0, 0.2, 0.0),
    "lens": ((0.98, 0.93, 0.80), 0.3, 0.0, 0.3, 0.0),
    "letter": ((0.97, 0.96, 0.92), 0.35, 0.0, 0.3, 0.0),
    "led_green": ((0.15, 0.95, 0.35), 0.3, 0.0, 0.1, 0.0),
    "led_amber": ((1.0, 0.62, 0.08), 0.3, 0.0, 0.1, 0.0),
}
ORDER = list(TILES)

# printed things: (x, y, w, h) in pixels from the top left
DECALS = {
    "fares": (0, 768, 512, 640),
    "rules": (512, 768, 512, 640),
    "notices": (1024, 768, 640, 512),
    "route": (1664, 768, 384, 192),
    "clock": (1664, 960, 256, 256),
    "sockets": (1664, 1216, 384, 96),
    "firstaid": (0, 1408, 192, 192),
    "extlabel": (192, 1408, 128, 192),
    "sign": (320, 1408, 512, 640),
    "binlabel": (832, 1408, 256, 128),
    "bikemark": (1088, 1408, 256, 256),
    "drain": (1344, 1408, 256, 256),
    "charge": (1600, 1408, 256, 256),
}

GLYPHS = {
    "A": "0,6 0,2 1,0 3,0 4,2 4,6|0,4 4,4", "B": "0,0 0,6 3,6 4,5 4,4 3,3 0,3|0,0 3,0 4,1 4,2 3,3",
    "C": "4,1 3,0 1,0 0,1 0,5 1,6 3,6 4,5", "D": "0,0 0,6 2.5,6 4,4.5 4,1.5 2.5,0 0,0", "E": "4,0 0,0 0,6 4,6|0,3 3,3",
    "F": "4,0 0,0 0,6|0,3 3,3", "G": "4,1 3,0 1,0 0,1 0,5 1,6 3,6 4,5 4,3 2,3", "H": "0,0 0,6|4,0 4,6|0,3 4,3",
    "I": "1,0 3,0|2,0 2,6|1,6 3,6", "J": "4,0 4,5 3,6 1,6 0,5", "K": "0,0 0,6|4,0 0,3.5|1.4,2.6 4,6",
    "L": "0,0 0,6 4,6", "M": "0,6 0,0 2,3 4,0 4,6", "N": "0,6 0,0 4,6 4,0", "O": "1,0 3,0 4,1 4,5 3,6 1,6 0,5 0,1 1,0",
    "P": "0,6 0,0 3,0 4,1 4,2 3,3 0,3", "Q": "1,0 3,0 4,1 4,5 3,6 1,6 0,5 0,1 1,0|2,4 4,6",
    "R": "0,6 0,0 3,0 4,1 4,2 3,3 0,3|2,3 4,6", "S": "4,1 3,0 1,0 0,1 0,2 1,3 3,3 4,4 4,5 3,6 1,6 0,5",
    "T": "0,0 4,0|2,0 2,6", "U": "0,0 0,5 1,6 3,6 4,5 4,0", "V": "0,0 2,6 4,0", "W": "0,0 1,6 2,3 3,6 4,0",
    "X": "0,0 4,6|4,0 0,6", "Y": "0,0 2,3 4,0|2,3 2,6", "Z": "0,0 4,0 0,6 4,6",
    "0": "1,0 3,0 4,1 4,5 3,6 1,6 0,5 0,1 1,0", "1": "1,1 2,0 2,6|1,6 3,6", "2": "0,1 1,0 3,0 4,1 4,2 0,6 4,6",
    "3": "0,0 4,0 2,2.6 3,2.6 4,3.6 4,5 3,6 1,6 0,5", "4": "3,6 3,0 0,4 4,4", "5": "4,0 0,0 0,3 3,3 4,4 4,5 3,6 0,6",
    "6": "3,0 1,0 0,2 0,5 1,6 3,6 4,5 4,4 3,3 0,3", "7": "0,0 4,0 1,6",
    "8": "1,0 3,0 4,1 4,2 3,3 1,3 0,2 0,1 1,0|1,3 0,4 0,5 1,6 3,6 4,5 4,4 3,3",
    "9": "4,3 1,3 0,2 0,1 1,0 3,0 4,1 4,4 3,6 1,6", "-": "0.5,3 3.5,3", ".": "2,5.8 2,6", ":": "2,1.8 2,2|2,4.8 2,5",
    "/": "0,6 4,0", "+": "2,1 2,5|0,3 4,3", ",": "2,5.6 1.4,7",
}


def noise(n, cells, seed, cells_y=None):
    """Smooth value noise over an n by n square that repeats at its edges."""
    cells_y = cells_y or cells
    grid = np.random.default_rng(seed).random((cells_y, cells))

    def axis(c):
        x = np.arange(n) * c / n
        i = x.astype(int)
        f = x - i
        return i % c, (i + 1) % c, f * f * (3 - 2 * f)

    x0, x1, fx = axis(cells)
    y0, y1, fy = axis(cells_y)
    top = grid[np.ix_(y0, x0)] * (1 - fx) + grid[np.ix_(y0, x1)] * fx
    low = grid[np.ix_(y1, x0)] * (1 - fx) + grid[np.ix_(y1, x1)] * fx
    return top + (low - top) * fy[:, None]


def speck(n, share, seed, cells):
    """Sparse soft dots, 0 to 1."""
    return np.clip((noise(n, cells, seed) - (1.0 - share)) / max(share, 1e-3) * 1.6, 0, 1)


def mix(a, b, t):
    return a * (1 - t[..., None]) + np.asarray(b) * t[..., None]


def tile(name, seed):
    """colour (n,n,3), height, roughness, metal, alpha."""
    n = TILE
    colour, rough, metal, metres, _ = TILES[name]
    y, x = np.mgrid[0:n, 0:n] / n
    rgb = np.zeros((n, n, 3)) + colour
    h = np.zeros((n, n))
    r = np.zeros((n, n)) + rough
    m = np.zeros((n, n)) + metal
    alpha = np.ones((n, n))
    broad = noise(n, 4, seed) - 0.5
    fine = noise(n, 128, seed + 1) - 0.5
    dust = (0.62, 0.50, 0.38)
    if name in ("paint", "charcoal", "white", "red", "green", "yellow", "black"):
        # powder coat: a fine orange peel, a little dust lying in its hollows
        peel = noise(n, 72, seed + 2) * 0.7 + noise(n, 36, seed + 3) * 0.3
        h = peel * 0.42
        rgb *= (1.0 + broad * 0.05 + (peel - 0.5) * 0.045 + fine * 0.02)[..., None]
        d = speck(n, 0.20, seed + 4, 100) * 0.20 + np.clip(noise(n, 6, seed + 5) - 0.55, 0, 1) * 0.22
        rgb = mix(rgb, dust, d * (0.5 if name in ("paint", "white") else 0.8))
        r += d * 0.35 + (peel - 0.5) * 0.08
    elif name in ("alu", "steel", "roof"):
        brush = noise(n, 3, seed + 2, 180) - 0.5
        h = brush * (0.25 if name != "roof" else 0.1)
        rgb *= (1.0 + brush * 0.12 + broad * 0.07 + fine * 0.03)[..., None]
        r += brush * 0.14 + broad * 0.1
        if name == "roof":
            streak = np.clip(noise(n, 48, seed + 6, 3) - 0.55, 0, 1)
            rgb = mix(rgb, dust, streak * 0.45 + speck(n, 0.25, seed + 7, 90) * 0.18)
            r += streak * 0.4
    elif name == "timber":
        # planks run along u: long grain, a few knots, open pores
        warp = (noise(n, 3, seed + 2) - 0.5) * 0.09 + (noise(n, 9, seed + 3) - 0.5) * 0.02
        rings = np.abs(((y + warp) * 17 + noise(n, 5, seed + 4, 17) * 1.6) % 1.0 - 0.5) * 2
        late = np.clip((rings - 0.55) / 0.4, 0, 1)
        pores = speck(n, 0.22, seed + 5, 150) * (noise(n, 16, seed + 6, 128) > 0.45)
        tone = noise(n, 2, seed + 7, 9) - 0.5
        rgb *= (1.0 + tone * 0.34 + fine * 0.07)[..., None]
        rgb = mix(rgb, (0.34, 0.18, 0.08), late * 0.55)
        rgb = mix(rgb, (0.25, 0.13, 0.06), pores * 0.45)
        for kx, ky, kr in ((0.22, 0.31, 0.030), (0.73, 0.78, 0.022)):
            d = np.hypot((x - kx) / 2.2, y - ky)
            rgb = mix(rgb, (0.24, 0.12, 0.05), np.clip((kr - d) / kr * 2.2, 0, 1) * 0.9)
        h = -late * 0.35 - pores * 0.5 + fine * 0.1
        r += pores * 0.2 + late * -0.08
    elif name == "endgrain":
        d = np.hypot(x - 0.3, y - 1.25) + (noise(n, 8, seed + 2) - 0.5) * 0.03
        rings = np.abs((d * 14) % 1.0 - 0.5) * 2
        rgb *= (1.0 - 0.34 * np.clip((rings - 0.5) / 0.4, 0, 1) + fine * 0.18)[..., None]
        h = fine * 0.5 - rings * 0.2
    elif name == "stone":
        # dressed stone in four courses, joints struck in mortar, each stone its own tone
        rng = np.random.default_rng(seed)
        course = (y * 4).astype(int) % 4
        edge = np.full((n, n), 1.0)
        tone = np.zeros((n, n))
        hue = np.zeros((n, n))
        wobble_x = (noise(n, 24, seed + 2) - 0.5) * 0.008
        wobble_y = (noise(n, 24, seed + 3) - 0.5) * 0.014
        for c in range(4):
            cuts = np.sort((np.arange(3) / 3 + rng.random(3) * 0.14 + c * 0.17) % 1.0)
            here = course == c
            xx = (x + wobble_x) % 1.0
            index = np.searchsorted(cuts, xx) % 3
            gap = np.min(np.abs(((xx[..., None] - cuts + 0.5) % 1.0) - 0.5), axis=2)
            tone[here] = (rng.random(3) - 0.5)[index][here]
            hue[here] = (rng.random(3) - 0.5)[index][here]
            edge[here] = np.minimum(gap * 1.0, np.abs(((y * 4 + wobble_y * 4 + 0.5) % 1.0) - 0.5) / 4)[here]
        joint = 1.0 - np.clip((edge - 0.004) / 0.006, 0, 1)
        pit = speck(n, 0.2, seed + 4, 90)
        face = noise(n, 14, seed + 5) - 0.5
        rgb *= (1.0 + tone * 0.34 + face * 0.22 + fine * 0.16 - pit * 0.18)[..., None]
        rgb[..., 0] *= 1.0 + hue * 0.10
        rgb[..., 2] *= 1.0 - hue * 0.10
        rgb = mix(rgb, (0.66, 0.62, 0.55), joint * 0.85)
        rgb = mix(rgb, dust, np.clip(noise(n, 5, seed + 6) - 0.55, 0, 1) * 0.4)
        h = face * 2.2 + fine * 0.9 - pit * 0.8 + np.clip((edge - 0.004) / 0.03, 0, 1) * 2.4
    elif name == "lasercut":
        # our own pattern: a lattice of diamonds, a smaller diamond in each, pairs of triangles between
        u, v = (x * 4) % 1.0 - 0.5, (y * 4) % 1.0 - 0.5
        diamond = np.abs(u) + np.abs(v)
        odd = ((x * 4).astype(int) + (y * 4).astype(int)) % 2
        hole = (diamond < 0.17) | ((diamond > 0.27) & (diamond < 0.37) & (odd == 0))
        corner_u, corner_v = 0.5 - np.abs(u), 0.5 - np.abs(v)
        hole |= (corner_u + corner_v < 0.34) & (np.abs(corner_u - corner_v) > 0.035)
        alpha = np.where(hole, 0.0, 1.0)
        peel = noise(n, 72, seed + 2)
        h = peel * 0.3
        rgb *= (1.0 + broad * 0.05 + (peel - 0.5) * 0.04)[..., None]
        rgb = mix(rgb, dust, speck(n, 0.2, seed + 4, 100) * 0.15)
    elif name in ("rubber", "concrete"):
        grain = noise(n, 90, seed + 2)
        pit = speck(n, 0.16, seed + 3, 110)
        h = grain * 1.1 - pit * 0.8
        rgb *= (1.0 + (grain - 0.5) * 0.22 + broad * 0.14 - pit * 0.22)[..., None]
        if name == "concrete":
            rgb = mix(rgb, dust, np.clip(noise(n, 5, seed + 5) - 0.5, 0, 1) * 0.35)
    elif name == "solar":
        u, v = (x * 4) % 1.0, (y * 4) % 1.0
        gap = (np.minimum(u, 1 - u) < 0.025) | (np.minimum(v, 1 - v) < 0.025) | ((u + v < 0.14) | (2 - u - v < 0.14))
        bus = (np.abs((u * 3) % 1.0 - 0.5) < 0.022) & ~gap
        finger = (np.abs((v * 20) % 1.0 - 0.5) < 0.09) & ~gap
        rgb *= (1.0 + (noise(n, 4, seed + 2) - 0.5) * 0.35 + fine * 0.05)[..., None]
        rgb[finger] = mix(rgb, (0.35, 0.40, 0.52), np.full((n, n), 0.25))[finger]
        rgb[bus] = (0.55, 0.58, 0.64)
        rgb[gap] = (0.62, 0.64, 0.68)
        rgb = mix(rgb, dust, np.clip(noise(n, 6, seed + 5) - 0.45, 0, 1) * 0.16)
        r[gap] = 0.45
        h = np.where(gap, 0.4, 0.0)
    elif name == "reflect":
        bead = 0.5 + 0.5 * np.sin(2 * np.pi * x * 18) * np.sin(2 * np.pi * y * 18)
        rgb *= (0.9 + bead * 0.14)[..., None]
        h = bead * 0.8
    elif name == "leaf":
        rgb *= (1.0 + broad * 0.5 + fine * 0.3)[..., None]
        rgb = mix(rgb, (0.55, 0.52, 0.22), np.clip(noise(n, 10, seed + 2) - 0.55, 0, 1))
        h = fine * 0.5
    elif name in ("lens", "letter"):
        rgb *= (1.0 + fine * 0.015)[..., None]
    return rgb, h, r, m, alpha


class Canvas:
    def __init__(self):
        self.rgb = np.zeros((SIZE, SIZE, 3)) + 0.5
        self.rough = np.full((SIZE, SIZE), 0.55)
        self.metal = np.zeros((SIZE, SIZE))
        self.mask = np.zeros((SIZE, SIZE))
        self.height = np.zeros((SIZE, SIZE))
        self.alpha = np.ones((SIZE, SIZE))

    def view(self, box):
        x, y, w, h = box
        return self.rgb[y:y + h, x:x + w]

    def rect(self, box, x0, y0, x1, y1, colour):
        self.view(box)[int(y0):int(y1), int(x0):int(x1)] = colour

    def stroke(self, box, points, width, colour):
        """A round-ended line through the points, its edges smoothed."""
        view = self.view(box)
        h, w = view.shape[:2]
        half = width * 0.5
        cover = np.zeros((h, w))
        for (ax, ay), (bx, by) in zip(points, points[1:]):
            x0, x1 = max(0, int(min(ax, bx) - half - 2)), min(w, int(max(ax, bx) + half + 3))
            y0, y1 = max(0, int(min(ay, by) - half - 2)), min(h, int(max(ay, by) + half + 3))
            if x1 <= x0 or y1 <= y0:
                continue
            gy, gx = np.mgrid[y0:y1, x0:x1] + 0.5
            dx, dy = bx - ax, by - ay
            t = np.clip(((gx - ax) * dx + (gy - ay) * dy) / max(dx * dx + dy * dy, 1e-6), 0, 1)
            d = np.hypot(gx - ax - t * dx, gy - ay - t * dy)
            cover[y0:y1, x0:x1] = np.maximum(cover[y0:y1, x0:x1], np.clip(half + 0.5 - d, 0, 1))
        view[:] = view * (1 - cover[..., None]) + np.asarray(colour) * cover[..., None]

    def disc(self, box, cx, cy, radius, colour, inner=0.0):
        view = self.view(box)
        h, w = view.shape[:2]
        gy, gx = np.mgrid[0:h, 0:w] + 0.5
        d = np.hypot(gx - cx, gy - cy)
        cover = np.clip(radius + 0.5 - d, 0, 1) * np.clip(d - inner + 0.5, 0, 1)
        view[:] = view * (1 - cover[..., None]) + np.asarray(colour) * cover[..., None]

    def text(self, box, words, x, y, height, colour, weight=0.15, centre=True, width=None):
        """y is the middle of the line."""
        unit = height / 6.0
        total = (len(words) * 5.7 - 1.7) * unit
        squeeze = min(1.0, width / total) if width else 1.0
        if centre:
            x -= total * squeeze / 2
        for ch in words:
            for line in GLYPHS.get(ch, "").split("|") if ch != " " else []:
                pts = [tuple(map(float, p.split(","))) for p in line.split()]
                self.stroke(box, [(x + px * unit * squeeze, y - height / 2 + py * unit) for px, py in pts],
                            height * weight, colour)
            x += 5.7 * unit * squeeze


def motorcycle(c, box, cx, cy, s, colour):
    """A plain pictogram of a motorcycle and rider, s pixels long, facing right."""
    w = s * 0.055
    for dx in (-0.32, 0.32):
        c.disc(box, cx + dx * s, cy + 0.14 * s, 0.17 * s, colour, 0.17 * s - w)
    line = lambda pts, k=1.0: c.stroke(box, [(cx + a * s, cy + b * s) for a, b in pts], w * k, colour)
    line([(-0.32, 0.14), (-0.10, -0.02), (0.12, -0.02), (0.22, -0.16), (0.32, 0.14)], 1.2)
    line([(-0.10, -0.02), (0.02, 0.14), (0.12, -0.02)], 1.6)
    line([(-0.30, -0.08), (-0.04, -0.08)], 1.8)
    line([(0.22, -0.16), (0.16, -0.24), (0.26, -0.24)])
    line([(-0.14, -0.12), (-0.06, -0.36), (0.18, -0.23)], 1.5)
    line([(-0.14, -0.12), (0.06, -0.07), (0.05, 0.11)], 1.4)
    c.disc(box, cx + 0.0 * s, cy - 0.47 * s, 0.085 * s, colour)


def decals(c):
    ink = (0.10, 0.11, 0.12)
    paper = (0.93, 0.92, 0.88)
    deep = (0.06, 0.20, 0.34)
    amber = (0.96, 0.70, 0.05)
    for name, box in DECALS.items():
        x, y, w, h = box
        c.rough[y:y + h, x:x + w] = 0.35

    def board(name, title, rows, numbers=None):
        box = DECALS[name]
        _, _, w, h = box
        c.rect(box, 0, 0, w, h, paper)
        c.rect(box, 0, 0, w, 112, deep)
        c.rect(box, 0, 112, w, 126, amber)
        c.text(box, title, w / 2, 58, 56, (1, 1, 1), 0.16, width=w - 60)
        top, step = 176, (h - 210) / len(rows)
        for i, row in enumerate(rows):
            yy = top + i * step + step * 0.2
            if numbers:
                c.text(box, row, 36, yy, 30, ink, 0.15, False, 320)
                c.text(box, numbers[i], w - 130, yy, 30, deep, 0.19, False, 100)
                c.rect(box, 30, yy + step * 0.45, w - 30, yy + step * 0.45 + 3, (0.72, 0.72, 0.68))
            else:
                c.disc(box, 46, yy, 17, amber)
                c.text(box, "%d" % (i + 1), 46, yy, 20, ink, 0.19)
                for k, part in enumerate(row.split("|")):
                    c.text(box, part, 84, yy + k * 34 - (row.count("|") * 14), 24, ink, 0.15, False, w - 116)

    board("fares", "FARES", ["TOWN CENTRE", "MARKET", "STATION", "HOSPITAL", "SCHOOL ROAD", "UPPER VILLAGE", "AFTER DARK"],
          ["100", "70", "80", "120", "60", "150", "+50"])
    board("rules", "STAGE RULES", ["HELMETS FOR RIDER|AND PASSENGER", "ONE PASSENGER ONLY", "NO PHONE WHILE|RIDING",
                                   "WAIT YOUR TURN", "KEEP THE STAGE CLEAN"])

    box = DECALS["notices"]
    _, _, w, h = box
    rng = np.random.default_rng(5)
    c.rect(box, 0, 0, w, h, (0.64, 0.46, 0.27))
    c.view(box)[:] *= (1.0 + (noise(1024, 200, 8)[:h, :w] - 0.5) * 0.35)[..., None]
    papers = [(30, 34, 190, 250, (0.95, 0.94, 0.90), "MEETING"), (246, 24, 170, 200, (0.97, 0.87, 0.42), "TRAINING"),
              (440, 44, 170, 230, (0.72, 0.85, 0.93), "SAFETY"), (44, 308, 250, 170, (0.93, 0.76, 0.72), "LOST KEYS"),
              (320, 256, 150, 220, (0.95, 0.94, 0.90), "WATER"), (486, 300, 130, 170, (0.78, 0.90, 0.70), "SACCO")]
    for px, py, pw, ph, col, title in papers:
        c.rect(box, px + 6, py + 7, px + pw + 6, py + ph + 7, (0.36, 0.25, 0.14))
        c.rect(box, px, py, px + pw, py + ph, col)
        c.text(box, title, px + pw / 2, py + 32, 22, ink, 0.17, width=pw - 24)
        for k in range(int((ph - 80) / 19)):
            yy = py + 66 + k * 19
            xx = px + 14
            while xx < px + pw - 24:
                run = min(rng.integers(9, 34), px + pw - 14 - xx)
                c.rect(box, xx, yy, xx + run, yy + 5, (0.36, 0.36, 0.38))
                xx += run + 7
                if rng.random() < 0.07:
                    break
        c.disc(box, px + pw / 2, py + 9, 8, (0.75, 0.10, 0.08))

    box = DECALS["route"]
    _, _, w, h = box
    c.rect(box, 0, 0, w, h, (0.05, 0.28, 0.16))
    c.rect(box, 8, 8, w - 8, 11, (1, 1, 1))
    c.rect(box, 8, h - 11, w - 8, h - 8, (1, 1, 1))
    c.text(box, "STAGE 07", w / 2, 68, 58, (1, 1, 1), 0.17)
    c.text(box, "TOWN - MARKET", w / 2, 142, 30, amber, 0.16, width=w - 40)

    box = DECALS["clock"]
    c.rect(box, 0, 0, 256, 256, (0.96, 0.96, 0.93))
    for k in range(60):
        a = k / 60 * 2 * np.pi
        r0 = 92 if k % 5 == 0 else 106
        c.stroke(box, [(128 + np.sin(a) * r0, 128 - np.cos(a) * r0), (128 + np.sin(a) * 116, 128 - np.cos(a) * 116)],
                 9 if k % 5 == 0 else 3, ink)
    c.stroke(box, [(128, 128), (84, 100)], 13, ink)
    c.stroke(box, [(128, 128), (176, 56)], 9, ink)
    c.stroke(box, [(128, 128), (150, 214)], 3, (0.8, 0.1, 0.08))
    c.disc(box, 128, 128, 10, ink)

    box = DECALS["sockets"]
    c.rect(box, 0, 0, 384, 96, (0.20, 0.21, 0.23))
    for k in range(4):
        cx = 48 + k * 96
        c.rect(box, cx - 36, 10, cx + 36, 86, (0.90, 0.90, 0.88))
        for dx, dy in ((0, -18), (-18, 14), (18, 14)):
            c.rect(box, cx + dx - 5, 48 + dy - 10, cx + dx + 5, 48 + dy + 10, (0.08, 0.08, 0.09))

    box = DECALS["firstaid"]
    c.rect(box, 0, 0, 192, 192, (0.05, 0.45, 0.24))
    c.rect(box, 74, 34, 118, 158, (1, 1, 1))
    c.rect(box, 34, 74, 158, 118, (1, 1, 1))

    box = DECALS["extlabel"]
    c.rect(box, 0, 0, 128, 192, (0.92, 0.91, 0.86))
    c.rect(box, 0, 0, 128, 40, ink)
    c.text(box, "FIRE", 64, 20, 22, (1, 1, 1), 0.19)
    for k in range(3):
        c.disc(box, 34, 72 + k * 40, 13, (0.85, 0.45, 0.08) if k == 0 else (0.1, 0.35, 0.6))
        for j in range(3):
            c.rect(box, 58, 63 + k * 40 + j * 9, 114 - j * 9, 68 + k * 40 + j * 9, ink)

    box = DECALS["sign"]
    c.rect(box, 0, 0, 512, 640, (0.05, 0.26, 0.55))
    c.stroke(box, [(22, 22), (490, 22), (490, 618), (22, 618), (22, 22)], 12, (1, 1, 1))
    motorcycle(c, box, 256, 250, 340, (1, 1, 1))
    c.text(box, "BODA BODA", 256, 438, 62, (1, 1, 1), 0.17, width=440)
    c.text(box, "STAGE", 256, 540, 70, (1, 1, 1), 0.17)

    box = DECALS["binlabel"]
    c.rect(box, 0, 0, 128, 128, (0.07, 0.36, 0.18))
    c.text(box, "BOTTLES", 64, 96, 18, (1, 1, 1), 0.18, width=112)
    c.stroke(box, [(52, 36), (52, 24), (58, 16), (70, 16), (76, 24), (76, 36), (80, 48), (80, 70), (48, 70), (48, 48), (52, 36)],
             5, (1, 1, 1))
    c.rect(box, 128, 0, 256, 128, (0.20, 0.21, 0.23))
    c.text(box, "OTHER", 192, 96, 18, (1, 1, 1), 0.18)
    c.stroke(box, [(172, 30), (178, 72), (206, 72), (212, 30), (172, 30)], 5, (1, 1, 1))

    box = DECALS["bikemark"]
    c.rect(box, 0, 0, 256, 256, (0, 0, 0))
    motorcycle(c, box, 128, 150, 230, (1, 1, 1))

    box = DECALS["drain"]
    c.rect(box, 0, 0, 256, 256, (0.17, 0.16, 0.15))
    for k in range(8):
        c.rect(box, 34 + k * 24, 30, 46 + k * 24, 226, (0.02, 0.02, 0.02))
    c.stroke(box, [(14, 14), (242, 14), (242, 242), (14, 242), (14, 14)], 8, (0.30, 0.28, 0.25))
    x, y, w, h = box
    c.metal[y:y + h, x:x + w] = 0.7
    c.rough[y:y + h, x:x + w] = 0.55

    box = DECALS["charge"]
    c.rect(box, 0, 0, 256, 256, (0.07, 0.08, 0.09))
    c.disc(box, 128, 128, 110, (0.15, 0.85, 0.40), 96)
    c.stroke(box, [(146, 48), (96, 138), (132, 138), (108, 208), (164, 110), (126, 110), (146, 48)], 14, (0.15, 0.85, 0.40))


def normal_of(height, strength, wrap=False):
    if wrap:
        gx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * 0.5
        gy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * 0.5
    else:
        gy, gx = np.gradient(height)
    n = np.stack([-gx * strength, gy * strength, np.ones_like(gx)], axis=2)
    n /= np.linalg.norm(n, axis=2)[..., None]
    return n * 0.5 + 0.5


def paint():
    """colour (RGBA), normal, orm, all with the first row at the top."""
    c = Canvas()
    normal = np.zeros((SIZE, SIZE, 3)) + (0.5, 0.5, 1.0)
    for k, name in enumerate(ORDER):
        rgb, h, r, m, alpha = tile(name, 40 + k * 11)
        x, y = k % 8 * TILE, k // 8 * TILE
        s = (slice(y, y + TILE), slice(x, x + TILE))
        c.rgb[s] = rgb
        c.rough[s] = r
        c.metal[s] = m
        c.mask[s] = TILES[name][4]
        c.alpha[s] = alpha
        normal[s] = normal_of(h, 0.9, True)
    decals(c)
    colour = np.dstack([np.clip(c.rgb, 0, 1), c.alpha])
    orm = np.stack([c.mask, np.clip(c.rough, 0.02, 1), c.metal], axis=2)
    return colour, normal, orm


def paving():
    """Interlocking blocks laid herringbone, grey: the game tints the two zones. Colour, normal."""
    n = PAVING
    units = 16  # across the tile; a block is 2 by 1 of them, 200 by 100 mm
    y, x = np.mgrid[0:n, 0:n] * (units / n)
    wob_x = (noise(n, 90, 61) - 0.5) * 0.05
    wob_y = (noise(n, 90, 62) - 0.5) * 0.05
    x, y = x + wob_x, y + wob_y
    i, j = np.floor(x).astype(int), np.floor(y).astype(int)
    k = (i - j) % 4
    fx, fy = x - i, y - j
    # k 0,1: the two halves of a block lying along x; 2,3: of one standing along y
    ci = np.where(k == 1, i - 1, i)
    cj = np.where(k == 2, j - 1, j)  # the upper square of a standing block is found one row on
    left = np.where(k == 1, 9.0, fx)
    right = np.where(k == 0, 9.0, 1 - fx)
    top = np.where(k == 2, 9.0, fy)
    low = np.where(k == 3, 9.0, 1 - fy)
    edge = np.minimum(np.minimum(left, right), np.minimum(top, low)) * (PAVING_METRES / units)  # metres
    ids = ((ci % units) * 31 + (cj % units) * 7 + (k >= 2) * 3) % 251
    rng = np.random.default_rng(9)
    tone = rng.random(251)[ids] - 0.5
    lift = rng.random(251)[ids] - 0.5
    grain = noise(n, 400, 63)
    pit = speck(n, 0.13, 64, 300)
    stain = noise(n, 6, 65)
    value = 0.74 + tone * 0.20 + (grain - 0.5) * 0.20 - pit * 0.16 + (noise(n, 40, 66) - 0.5) * 0.10
    joint = 1.0 - np.clip((edge - 0.0028) / 0.0022, 0, 1)
    rgb = np.stack([value, value * 0.985, value * 0.96], axis=2)
    rgb = mix(rgb, (0.52, 0.41, 0.30), joint * 0.85 + np.clip(stain - 0.55, 0, 1) * 0.35)
    round_ = np.clip((edge - 0.002) / 0.008, 0, 1)
    h = round_ * 2.2 + grain * 0.7 - pit * 0.6 + lift * 0.9 * round_
    return np.clip(rgb, 0, 1), normal_of(h, 0.8, True)
