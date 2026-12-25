"""The boda bodas' shared textures: colour, normal and roughness/metal, all made here by code.
Tiles are near white where the game colours them by palette slot."""
import numpy as np

GLYPHS = {
    "A": "0,6 0,2 2,0 4,2 4,6|0,4 4,4", "B": "0,0 0,6 3,6 4,5 4,4 3,3 0,3|0,0 3,0 4,1 4,2 3,3",
    "C": "4,1 3,0 1,0 0,1 0,5 1,6 3,6 4,5", "D": "0,0 0,6 2,6 4,4 4,2 2,0 0,0", "E": "4,0 0,0 0,6 4,6|0,3 3,3",
    "F": "4,0 0,0 0,6|0,3 3,3", "G": "4,1 3,0 1,0 0,1 0,5 1,6 3,6 4,5 4,3 2,3", "H": "0,0 0,6|4,0 4,6|0,3 4,3",
    "I": "1,0 3,0|2,0 2,6|1,6 3,6", "J": "4,0 4,5 3,6 1,6 0,5", "K": "0,0 0,6|4,0 0,3 4,6",
    "L": "0,0 0,6 4,6", "M": "0,6 0,0 2,3 4,0 4,6", "N": "0,6 0,0 4,6 4,0", "O": "1,0 3,0 4,1 4,5 3,6 1,6 0,5 0,1 1,0",
    "P": "0,6 0,0 3,0 4,1 4,2 3,3 0,3", "Q": "1,0 3,0 4,1 4,5 3,6 1,6 0,5 0,1 1,0|2,4 4,6",
    "R": "0,6 0,0 3,0 4,1 4,2 3,3 0,3|2,3 4,6", "S": "4,1 3,0 1,0 0,1 0,2 1,3 3,3 4,4 4,5 3,6 1,6 0,5",
    "T": "0,0 4,0|2,0 2,6", "U": "0,0 0,5 1,6 3,6 4,5 4,0", "V": "0,0 2,6 4,0", "W": "0,0 1,6 2,3 3,6 4,0",
    "X": "0,0 4,6|4,0 0,6", "Y": "0,0 2,3 4,0|2,3 2,6", "Z": "0,0 4,0 0,6 4,6",
    "0": "1,0 3,0 4,1 4,5 3,6 1,6 0,5 0,1 1,0", "1": "1,1 2,0 2,6|1,6 3,6", "2": "0,1 1,0 3,0 4,1 4,2 0,6 4,6",
    "3": "0,0 4,0 2,3 3,3 4,4 4,5 3,6 1,6 0,5", "4": "3,6 3,0 0,4 4,4", "5": "4,0 0,0 0,3 3,3 4,4 4,5 3,6 0,6",
    "6": "3,0 1,0 0,2 0,5 1,6 3,6 4,5 4,4 3,3 0,3", "7": "0,0 4,0 1,6", "8": "1,0 3,0 4,1 4,2 3,3 1,3 0,2 0,1 1,0|1,3 0,4 0,5 1,6 3,6 4,5 4,4 3,3",
    "9": "4,3 1,3 0,2 0,1 1,0 3,0 4,1 4,4 3,6 1,6", "-": "1,3 3,3", "!": "2,0 2,4|2,6 2,6",
}

SIZE = 2048
TILE = 256
PLATES = 12
SAYINGS = ["POLE POLE NDIO MWENDO", "HARAKA HAINA BARAKA", "MUNGU NI MWEMA", "SAFARI NJEMA",
           "AMANI KWANZA", "KAZI NI KAZI", "TUKO PAMOJA", "ASANTE MAMA"]
# tile: (colour as sRGB, roughness, metallic, height pattern, pattern depth, colour variation)
TILES = {
    "paint": ((0.96, 0.96, 0.96), 0.16, 0.15, "flat", 0.0, 0.01),
    "gloss": ((0.035, 0.035, 0.04), 0.18, 0.1, "flat", 0.0, 0.1),
    "black": ((0.075, 0.075, 0.08), 0.55, 0.0, "grain", 0.5, 0.06),
    "rubber": ((0.06, 0.06, 0.062), 0.82, 0.0, "grain", 0.8, 0.12),
    "tyre": ((0.075, 0.072, 0.07), 0.86, 0.0, "tread", 7.0, 0.15),
    "chrome": ((0.71, 0.72, 0.73), 0.17, 1.0, "flat", 0.0, 0.02),
    "alu": ((0.65, 0.65, 0.66), 0.31, 1.0, "brush", 0.2, 0.02),
    "steel": ((0.56, 0.55, 0.54), 0.34, 1.0, "brush", 0.2, 0.04),
    "engine": ((0.13, 0.13, 0.135), 0.45, 0.6, "grain", 0.6, 0.08),
    "vinyl": ((0.075, 0.072, 0.07), 0.6, 0.0, "leather", 0.22, 0.03),
    "cover": ((0.93, 0.93, 0.93), 0.52, 0.0, "leather", 0.45, 0.04),
    "fabric": ((0.90, 0.90, 0.90), 0.88, 0.0, "weave", 1.0, 0.07),
    "denim": ((0.88, 0.88, 0.90), 0.90, 0.0, "twill", 1.2, 0.12),
    "knit": ((0.90, 0.90, 0.90), 0.95, 0.0, "knit", 2.0, 0.09),
    "leather": ((0.90, 0.88, 0.86), 0.42, 0.0, "leather", 1.0, 0.08),
    "skin": ((0.97, 0.96, 0.95), 0.56, 0.0, "grain", 0.35, 0.035),
    "hair": ((0.85, 0.85, 0.85), 0.8, 0.0, "curl", 3.0, 0.3),
    "reflect": ((0.72, 0.74, 0.76), 0.28, 0.55, "beads", 0.6, 0.06),
    "amber": ((1.0, 0.56, 0.05), 0.08, 0.0, "ribs", 1.5, 0.02),
    "red": ((0.66, 0.035, 0.02), 0.08, 0.0, "ribs", 1.5, 0.02),
    "mirror": ((0.74, 0.76, 0.78), 0.06, 1.0, "flat", 0.0, 0.0),
    "reflector": ((0.73, 0.74, 0.73), 0.16, 1.0, "flutes", 2.5, 0.0),
    "led": ((0.74, 0.70, 0.58), 0.15, 0.6, "beads", 0.5, 0.0),
    "leso": ((0.92, 0.92, 0.92), 0.85, 0.0, "weave", 0.8, 0.02),
    "canopy": ((0.92, 0.92, 0.92), 0.7, 0.0, "weave", 0.6, 0.05),
    "wood": ((0.56, 0.39, 0.21), 0.8, 0.0, "brush", 1.5, 0.22),
    "can": ((0.94, 0.94, 0.94), 0.34, 0.0, "grain", 0.2, 0.03),
    "sack": ((0.72, 0.62, 0.43), 0.95, 0.0, "weave", 3.0, 0.2),
    "ticking": ((0.86, 0.84, 0.80), 0.92, 0.0, "weave", 1.0, 0.05),
    "card": ((0.64, 0.47, 0.28), 0.88, 0.0, "grain", 0.6, 0.08),
    "bread": ((0.80, 0.55, 0.24), 0.65, 0.0, "grain", 2.0, 0.22),
    "glass_dark": ((0.10, 0.05, 0.02), 0.06, 0.0, "flat", 0.0, 0.0),
}
ORDER = list(TILES)


def region(name):
    """(x, y, w, h) in pixels from the top left."""
    if name in TILES:
        i = ORDER.index(name)
        return (i % 8 * TILE, i // 8 * TILE, TILE, TILE)
    if name.startswith("plate"):
        return (0, 1280, 192, 120)
    if name.startswith("saying"):
        return (512, 1280, 512, 72)
    if name == "speedo":
        return (1088, 1280, 256, 256)
    if name == "badge_a":
        return (1344, 1280, 384, 80)
    if name == "badge_b":
        return (1344, 1376, 384, 80)
    raise KeyError(name)


def uv(name, u, v):
    """Godot/glTF texture coordinates of a point of a region, v downward, kept off its edges."""
    x, y, w, h = region(name)
    m = 3.0 if name in TILES else 0.5
    return ((x + m + u * (w - 2 * m)) / SIZE, (y + m + v * (h - 2 * m)) / SIZE)


class Canvas:
    def __init__(self):
        self.rgb = np.zeros((SIZE, SIZE, 3))
        self.rgb[:] = 0.5
        self.rough = np.full((SIZE, SIZE), 0.6)
        self.metal = np.zeros((SIZE, SIZE))
        self.height = np.zeros((SIZE, SIZE))

    def mask(self, box, inside, colour):
        x, y, w, h = box
        gx, gy = np.meshgrid(np.arange(w) + 0.5, np.arange(h) + 0.5)
        self.rgb[y:y + h, x:x + w][inside(gx, gy)] = colour

    def rect(self, box, colour, rough=None, metal=None):
        x, y, w, h = box
        self.rgb[y:y + h, x:x + w] = colour
        if rough is not None:
            self.rough[y:y + h, x:x + w] = rough
        if metal is not None:
            self.metal[y:y + h, x:x + w] = metal

    def stroke(self, box, points, width, colour):
        def inside(gx, gy):
            m = np.zeros(gx.shape, bool)
            for (ax, ay), (bx, by) in zip(points, points[1:]):
                dx, dy = bx - ax, by - ay
                t = np.clip(((gx - ax) * dx + (gy - ay) * dy) / max(dx * dx + dy * dy, 1e-6), 0, 1)
                m |= (gx - ax - t * dx) ** 2 + (gy - ay - t * dy) ** 2 <= (width * 0.5) ** 2
            return m
        self.mask(box, inside, colour)

    def text(self, box, words, cx, cy, height, colour, weight=0.15):
        unit = height / 6.0
        x = cx - (len(words) * 5.6 - 1.6) * unit / 2
        for ch in words:
            for line in GLYPHS.get(ch, "").split("|") if ch != " " else []:
                pts = [tuple(map(float, p.split(","))) for p in line.split()]
                self.stroke(box, [(x + px * unit, cy - height / 2 + py * unit) for px, py in pts], height * weight, colour)
            x += 5.6 * unit


def noise(n, cells, seed):
    rng = np.random.default_rng(seed)
    grid = rng.random((cells, cells))
    x = np.arange(n) * cells / n
    x0 = x.astype(int)
    f = x - x0
    f = f * f * (3 - 2 * f)
    x1 = (x0 + 1) % cells
    top = grid[np.ix_(x0, x0)] * (1 - f) + grid[np.ix_(x0, x1)] * f
    low = grid[np.ix_(x1, x0)] * (1 - f) + grid[np.ix_(x1, x1)] * f
    return top + (low - top) * f[:, None]


def pattern(kind, seed):
    """Height over one tile, 0..1, repeating."""
    n = TILE
    y, x = np.mgrid[0:n, 0:n] / n
    s = lambda f: np.sin(2 * np.pi * f)
    if kind == "grain":
        return noise(n, 96, seed) * 0.7 + noise(n, 32, seed + 1) * 0.3
    if kind == "brush":
        return noise(n, 128, seed)[:, (np.arange(n) // 24)] * 0.6 + noise(n, 64, seed + 1) * 0.1
    if kind == "leather":
        return np.clip(noise(n, 40, seed) * 1.3 + noise(n, 90, seed + 1) * 0.5 - 0.4, 0, 1)
    if kind == "weave":
        return 0.5 + 0.25 * s(x * 48) * s(y * 48) + 0.2 * noise(n, 64, seed)
    if kind == "twill":
        return 0.5 + 0.3 * s((x + y) * 40) + 0.25 * noise(n, 80, seed)
    if kind == "knit":
        return 0.5 + 0.3 * np.abs(s(x * 16 + 0.25 * np.abs(s(y * 24)))) + 0.15 * noise(n, 64, seed)
    if kind == "curl":
        return noise(n, 44, seed) * 0.65 + noise(n, 100, seed + 1) * 0.35
    if kind == "beads":
        return 0.5 + 0.5 * s(x * 40) * s(y * 40)
    if kind == "ribs":
        return 0.5 + 0.5 * s(y * 14)
    if kind == "flutes":
        return 0.5 + 0.5 * s(x * 12)
    if kind == "tread":
        # zigzag grooves round the tyre and short slots off them: u across, v round
        zig = np.abs(((y * 6) % 1.0) - 0.5) * 0.06
        groove = (np.abs(x - 0.36 - zig) < 0.022) | (np.abs(x - 0.64 + zig) < 0.022)
        slot = (((y * 6 + x * 1.2) % 1.0) < 0.14) & ((x < 0.34) | (x > 0.66)) & (x > 0.12) & (x < 0.88)
        return np.where(groove | slot, 0.0, 1.0)
    return np.zeros((n, n))


def paint():
    c = Canvas()
    for k, name in enumerate(ORDER):
        colour, rough, metal, kind, depth, vary = TILES[name]
        x, y, w, h = region(name)
        c.rect((x, y, w, h), colour, rough, metal)
        hgt = pattern(kind, 11 + k * 3)
        shade = 1.0 + vary * ((noise(TILE, 12, 300 + k) - 0.5) + (hgt - 0.5) * (0.8 if kind != "flat" else 0.0))
        c.rgb[y:y + h, x:x + w] *= shade[..., None]
        c.height[y:y + h, x:x + w] = hgt * depth
        if kind == "tread":
            c.rgb[y:y + h, x:x + w][hgt < 0.5] *= 0.30
    # a printed cloth: bands, dots and diamonds, coloured by the palette as a whole
    x, y, w, h = region("leso")
    gy, gx = np.mgrid[0:h, 0:w]
    cloth = c.rgb[y:y + h, x:x + w]
    cloth[((np.abs((gx % 64) - 32) + np.abs((gy % 64) - 32)) < 18)] = (0.98, 0.86, 0.35)
    cloth[((np.abs((gx % 64) - 32) + np.abs((gy % 64) - 32)) < 9)] = (0.25, 0.20, 0.20)
    cloth[(((gx + 32) % 64 - 32) ** 2 + ((gy + 32) % 64 - 32) ** 2) < 60] = (1.0, 1.0, 1.0)
    cloth[(gy % 128) < 10] = (0.3, 0.28, 0.28)
    x, y, w, h = region("ticking")
    c.rgb[y:y + h, x:x + w][:, (np.arange(w) % 32) < 8] = (0.30, 0.40, 0.62)
    x, y, w, h = region("cover")
    seam = c.height[y:y + h, x:x + w]
    seam[(np.arange(h) % 64) < 4] = -1.5
    c.rgb[y:y + h, x:x + w][(np.arange(h) % 64) < 4] *= 0.8

    # number plates: yellow, two lines, one under another in the atlas
    for i in range(PLATES):
        px, py = (i % 2) * 192, 1280 + (i // 2) * 120
        box = (px, py, 192, 120)
        c.rect(box, (0.95, 0.74, 0.05), 0.3, 0.0)
        c.stroke(box, [(5, 5), (187, 5), (187, 115), (5, 115), (5, 5)], 5, (0.04, 0.04, 0.04))
        c.text(box, "KRR", 96, 34, 40, (0.03, 0.03, 0.03), 0.18)
        c.text(box, "00%d%s" % ((i + 3) % 10, "ABCDEFGHJKLM"[i]), 96, 85, 40, (0.03, 0.03, 0.03), 0.18)
    for i, words in enumerate(SAYINGS):
        box = (512, 1280 + i * 72, 512, 72)
        c.rect(box, (0.05, 0.05, 0.06), 0.75, 0.0)
        c.stroke(box, [(6, 6), (506, 6), (506, 66), (6, 66), (6, 6)], 3, (0.85, 0.66, 0.1))
        c.text(box, words, 256, 36, min(30.0, 470 / (len(words) * 0.93)), (0.96, 0.95, 0.9), 0.16)
    box = region("speedo")
    c.rect(box, (0.03, 0.03, 0.035), 0.2, 0.0)
    for cx, cy, r in ((128, 118, 104),):
        c.mask(box, lambda gx, gy: (np.hypot(gx - cx, gy - cy) < r) & (np.hypot(gx - cx, gy - cy) > r - 7), (0.7, 0.72, 0.75))
        for k in range(13):
            a = np.radians(135 + k * 22.5)
            c.stroke(box, [(cx + np.cos(a) * 72, cy + np.sin(a) * 72), (cx + np.cos(a) * 90, cy + np.sin(a) * 90)], 5, (0.92, 0.92, 0.9))
        c.stroke(box, [(cx, cy), (cx - 52, cy + 30)], 6, (0.9, 0.12, 0.05))
        c.text(box, "KM-H", cx, 160, 20, (0.8, 0.8, 0.8))
        c.text(box, "0 2 4 7", 128, 232, 18, (0.3, 0.9, 0.4))
    for name, word in (("badge_a", "TUMAINI 150"), ("badge_b", "KASI 150")):
        box = region(name)
        c.rect(box, (0.05, 0.05, 0.06), 0.2, 0.4)
        c.stroke(box, [(4, 68), (380, 68)], 5, (0.75, 0.12, 0.08))
        c.text(box, word, 192, 36, 34, (0.86, 0.88, 0.9), 0.19)

    gy, gx = np.gradient(c.height)
    normal = np.stack([-gx * 0.9, gy * 0.9, np.ones_like(gx)], axis=2)
    normal /= np.linalg.norm(normal, axis=2)[..., None]
    normal = normal * 0.5 + 0.5
    orm = np.stack([np.ones_like(c.rough), c.rough, c.metal], axis=2)
    return np.clip(c.rgb, 0, 1), normal, orm


def plate_shift(i):
    """What the game adds to the texture coordinates of plate 0 to show plate i."""
    return ((i % 2) * 192 / SIZE, (i // 2) * 120 / SIZE)
