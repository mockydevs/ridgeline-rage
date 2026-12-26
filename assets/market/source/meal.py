"""Fried tilapia with ugali and greens on two enamel plates, at five steps of being eaten, and one fish
for the pan. Everything is worked out here, nothing is photographed or downloaded:
blender --background --factory-startup --python assets/market/source/meal.py -- [folder for the result]
One picture sheet for all: the left half is the fish (crust, flesh, fins), the right half all the rest."""
import bpy, math, os, sys
import numpy as np

OUT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else os.path.join(os.path.dirname(__file__), "..", "..", "meal")
W, H = 2048, 1024
rng = np.random.default_rng(7)
colour = np.zeros((H, W, 3), np.float32) + 0.5
normal = np.zeros((H, W, 3), np.float32) + np.array([0.5, 0.5, 1.0], np.float32)
rough = np.zeros((H, W), np.float32) + 0.7


def smooth(a, b, x):
    k = np.clip((x - a) / (b - a), 0.0, 1.0)
    return k * k * (3.0 - 2.0 * k)


def mix(a, b, k):
    return a + (np.asarray(b, np.float32) - a) * k[..., None]


def noise(shape, cells, octaves=4, wrap=(False, False), seed=0, keep=0.5):
    """Soft noise from 0 to 1 over an array; cells: how many bumps along each side."""
    r = np.random.default_rng(seed + 1000)
    total = np.zeros(shape, np.float32)
    weight, much = 1.0, 0.0
    for o in range(octaves):
        n = (max(int(cells[0] * 2 ** o), 1), max(int(cells[1] * 2 ** o), 1))
        grid = r.random((n[0] + 1, n[1] + 1)).astype(np.float32)
        if wrap[0]: grid[-1] = grid[0]
        if wrap[1]: grid[:, -1] = grid[:, 0]
        y = np.linspace(0, n[0], shape[0], endpoint=False); x = np.linspace(0, n[1], shape[1], endpoint=False)
        i, j = y.astype(int), x.astype(int)
        fy, fx = (y - i), (x - j)
        fy = (fy * fy * (3 - 2 * fy))[:, None]; fx = (fx * fx * (3 - 2 * fx))[None, :]
        i, j = i[:, None], j[None, :]
        total += weight * ((grid[i, j] * (1 - fx) + grid[i, j + 1] * fx) * (1 - fy) + (grid[i + 1, j] * (1 - fx) + grid[i + 1, j + 1] * fx) * fy)
        much += weight; weight *= keep
    return total / much


def unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)


def blur(a, times=1):
    for _ in range(times):
        p = np.pad(a, 1, mode="edge")
        a = (p[:-2, 1:-1] + p[2:, 1:-1] + p[1:-1, :-2] + p[1:-1, 2:] + 4 * p[1:-1, 1:-1]) / 8
    return a


def flat_relief(at, high, scale):
    """Normals of a tile seen from above, from its heights in pixels."""
    y, x, h, w = at
    dy, dx = np.gradient(high * scale)
    normal[y:y + h, x:x + w] = unit(np.stack([-dx, -dy, np.ones_like(dx)], -1)) * 0.5 + 0.5


# ---------------------------------------------------------------- the fish
LONG = 0.212  # m from the lips to the root of the tail
NS, NT = 1024, 448
CRUST, FLESH, FINS = 576, 128, 0  # rows from below where each part of the picture begins
s = np.linspace(0, 1, NS)[None, :].repeat(NT, 0)
t = np.linspace(0, 1, NT, endpoint=False)[:, None].repeat(NS, 1)
a = 2 * math.pi * t
MARKS = [0, .03, .08, .17, .30, .45, .62, .80, .92, 1]
top = np.interp(s, MARKS, [.034, .078, .136, .212, .268, .276, .226, .132, .086, .078])
low = np.interp(s, MARKS, [-.036, -.066, -.100, -.150, -.200, -.210, -.172, -.100, -.070, -.064])
thick = np.interp(s, MARKS, [.030, .046, .064, .088, .102, .100, .078, .044, .026, .016])
for _ in range(60):  # no corners where the marks are
    for k in (top, low, thick):
        k[:, 1:-1] = (k[:, :-2] + 2 * k[:, 1:-1] + k[:, 2:]) / 4
mid, half = (top + low) / 2, (top - low) / 2
ca, sa = np.cos(a), np.sin(a)
Y = mid + half * ca
# The back is thick, the belly thin; it lies on one side, which is flatter.
Z = thick * np.sign(sa) * np.abs(sa) ** 0.82 * (1.0 + 0.20 * ca - 0.10 * ca * ca)
Z = np.where(Z < 0, Z * 0.72, Z)
X = s.copy()
up_side = Z > 0


def fish(taken):
    """Positions, colour, roughness and which part is flesh, on the fine grid."""
    fine = noise((NT, NS), (9, 20), 5, (True, False), 3)
    lumps = noise((NT, NS), (5, 9), 3, (True, False), 5)
    pits = noise((NT, NS), (34, 78), 3, (True, False), 8)
    grain = noise((NT, NS), (90, 210), 2, (True, False), 9)
    blister = smooth(.60, .80, noise((NT, NS), (22, 48), 2, (True, False), 11))
    out = (lumps - .5) * .018 + (fine - .5) * .010 + (pits - .5) * .0045 + (grain - .5) * .0016 + blister * .0045
    head = 1 - smooth(.25, .32, s + .9 * (Y - .03) ** 2)
    out = np.where(head > .5, out * .55, out)
    # Shrunken skin draws folds along the body.
    out += .0035 * np.sin((Y + .12 * s + .02 * fine) * 95) * smooth(.3, .5, s) * (1 - smooth(.85, 1, s)) * (1 - head)
    c = np.zeros((NT, NS, 3), np.float32) + np.array([.47, .245, .075], np.float32)
    c = mix(c, [.74, .45, .15], smooth(.42, .68, fine) * .85)
    c = mix(c, [.27, .115, .035], smooth(.54, .78, lumps) * .55)
    c = mix(c, [.13, .055, .022], smooth(.55, .72, pits * .5 + fine * .5) * .60)
    edge = smooth(.52, .98, np.abs(ca))
    c = mix(c, [.135, .055, .022], edge * .82)
    c = mix(c, [.17, .078, .035], head * (.50 + .35 * lumps))
    c = mix(c, [.12, .05, .02], smooth(.80, 1.0, s) * .7)
    c = mix(c, [.74, .49, .20], blister * .35 * (1 - edge) * (1 - head))
    c *= (.82 + .36 * grain)[..., None]
    r = .50 - .20 * smooth(.45, .7, fine) + .18 * blister + .12 * (pits - .5)
    # The gill cover stands out and ends in a gap; a smaller plate lies before it.
    for at, deep, wide in ((.285, .0165, .013), (.215, .0065, .010)):
        off = s - (at - 1.15 * (Y - .012) ** 2 * (1 if at > .25 else .6))
        inside = (np.abs(Y - .005) < (.150 if at > .25 else .100))
        out += inside * (deep * smooth(-.07, -.012, off) * (1 - smooth(-.006, .006, off)) - deep * .55 * np.exp(-((off - .007) / wide) ** 2))
        c = mix(c, [.045, .018, .010], inside * np.exp(-((off - .006) / (wide * .62)) ** 2) * .90)
    # Eye: sunken, boiled dull white, no ring.
    eye = np.sqrt((s - .135) ** 2 + (Y - .062) ** 2)
    out += -.020 * np.exp(-(eye / .026) ** 2) + .017 * np.sqrt(np.clip(1 - (eye / .0165) ** 2, 0, 1))
    k = 1 - smooth(.0125, .0175, eye)
    c = mix(c, [.60, .55, .46], k * (.88 + .12 * grain)); r = r * (1 - k) + .30 * k
    c = mix(c, [.09, .035, .018], np.exp(-((eye - .023) / .008) ** 2) * .55)
    # Nostril and the corner of the mouth.
    out -= .006 * np.exp(-(((s - .062) / .006) ** 2 + ((Y - .058) / .005) ** 2))
    jaw = np.exp(-((Y + .008 + .30 * s) / .0065) ** 2) * (1 - smooth(.065, .095, s))
    out -= .013 * jaw; c = mix(c, [.05, .02, .01], jaw * .8)
    # Three cuts, each its own way: burst wedges with pale flesh in the depth and a dark curled lip.
    for x, y, lean, tall, wide in ((.420, .050, .34, .150, .0190), (.555, .030, .18, .165, .0240), (.695, .022, .40, .100, .0150)):
        along = (Y - y) / tall
        off = s - x - lean * (Y - y) - .006 * np.sin(along * 7 + x * 40) + .004 * (fine - .5)
        w = wide * np.sqrt(np.clip(1 - along ** 2, 0, 1)) * (.85 + .3 * lumps) + 1e-5
        inside = (np.abs(along) < 1)
        wedge = inside * np.clip(1 - np.abs(off) / w, 0, 1)
        lip = inside * np.exp(-((np.abs(off) - w * 1.25) / .0055) ** 2)
        out += -.040 * wedge ** .8 * (w / wide) + .0075 * lip
        c = mix(c, [.075, .03, .014], lip * .80)
        strands = .5 + .5 * np.sin(Y * 420 + 9 * fine)
        c = mix(c, [.80, .67, .47], smooth(.12, .50, wedge) * (.80 + .20 * strands))
        c = mix(c, [.42, .24, .10], np.exp(-((wedge - .14) / .10) ** 2) * inside * .5)
        r = r + .15 * smooth(.2, .5, wedge)
    skin_c, skin_r = c, r
    # Eaten: the flesh of the upper side is pulled away down to the bones, from the gills to the tail.
    m = np.zeros_like(s)
    if taken > 0:
        far = .335 + .60 * taken + .050 * (noise((NT, NS), (12, 1), 3, (True, False), 21) - .5) + .05 * (lumps - .5)
        m = (s < far) * (s > .325 + .02 * (lumps - .5) - .9 * (Y - .012) ** 2) * (Z > 0) * (np.abs(ca) < .93)
    z = Z * (1 + 0)
    base = np.stack([X, Y, Z], -1)
    ds = np.gradient(base, axis=1); dt = np.gradient(np.concatenate([base[-1:], base, base[:1]]), axis=0)[1:-1]
    N = unit(np.cross(dt, ds)); N = np.where((np.sum(N * np.stack([X * 0, Y - mid, Z], -1), -1) < 0)[..., None], -N, N)
    P = base + N * out[..., None]
    spine = np.exp(-((Y - mid * 1.1 - .006) / .013) ** 2)
    rib = smooth(.55, .92, np.sin((s + .30 * np.abs(Y - mid)) * 150)) * (np.abs(Y - mid) < half * .80)
    flake = np.abs(np.sin((s + .55 * np.abs(Y - mid * 1.1)) * 74 + 3 * lumps))
    deep = -.004 + .016 * spine + .0065 * rib + .010 * flake * smooth(.3, .6, lumps) + .004 * (pits - .5) + .003 * spine * np.sin(s * 300)
    # Shreds stay at the edge.
    mb = blur(m.astype(np.float32), 6)
    P[..., 2] = np.where(m > .5, np.minimum(P[..., 2], deep + .75 * np.maximum(P[..., 2], 0) * (1 - smooth(.55, 1.0, mb))), P[..., 2])
    f = np.zeros_like(skin_c) + np.array([.86, .79, .68], np.float32)
    f = mix(f, [.95, .91, .84], flake * .8)
    f = mix(f, [.70, .56, .38], smooth(.55, .8, fine) * .45)
    f = mix(f, [.80, .70, .52], rib * .7)
    f = mix(f, [.52, .33, .20], spine * (.55 + .3 * np.sin(s * 300)))
    f *= (.90 + .2 * grain)[..., None]
    return P, skin_c, np.clip(skin_r, .2, .95), f, m


def bend(p):
    """As it curled in the hot oil: tail and head up a little, and sideways."""
    x = p[..., 0]
    q = p.copy()
    q[..., 2] += .050 * (x - .45) ** 2 * smooth(.45, 1.3, x) * 1.6 + .10 * np.clip(.18 - x, 0, 1) ** 2
    q[..., 1] += .10 * (x - .5) ** 2
    return q * LONG


SI = np.round(np.linspace(0, NS - 1, 89)).astype(int)
TI = np.round(np.linspace(0, NT, 57)).astype(int)


def baked(P, row):
    """The fine shape against the coarse one, as a picture of normals."""
    whole = np.concatenate([P, P[:1]], 0)
    coarse = whole[np.ix_(TI, SI)]
    grid = lambda A: np.stack([np.stack([np.interp(np.arange(NS), SI, A[i, :, k]) for i in range(len(TI))]) for k in range(3)], -1)
    def full(A):
        B = grid(A); idx = np.arange(NT)
        return np.stack([np.stack([np.interp(idx, TI, B[:, j, k]) for j in range(NS)], 1) for k in range(3)], -1)
    ds = np.gradient(coarse, axis=1)
    wrap = np.concatenate([coarse[-2:-1], coarse, coarse[1:2]], 0)
    dt = np.gradient(wrap, axis=0)[1:-1]
    n = unit(np.cross(ds, dt)); T, B, N = unit(full(ds)), unit(full(dt)), unit(full(n))
    hs = np.gradient(P, axis=1); hw = np.concatenate([P[-1:], P, P[:1]], 0); ht = np.gradient(hw, axis=0)[1:-1]
    n = unit(np.cross(hs, ht))
    v = np.stack([np.sum(n * T, -1), np.sum(n * B, -1), np.sum(n * N, -1)], -1)
    v[..., 2] = np.maximum(v[..., 2], .25)
    normal[row:row + NT, 0:NS] = unit(v) * .5 + .5


P0, crust, crust_r, flesh, _ = fish(0.0)
baked(bend(P0), CRUST)
cavity = np.clip((P0[..., 2] * np.sign(Z) - blur(P0[..., 2] * np.sign(Z), 40)) * 28, -.5, .3)
colour[CRUST:CRUST + NT, 0:NS] = np.clip(crust * (1 + cavity)[..., None], 0, 1); rough[CRUST:CRUST + NT, 0:NS] = crust_r
Pf, _, _, flesh, _ = fish(1.0)
baked(bend(Pf), FLESH)
colour[FLESH:FLESH + NT, 0:NS] = np.clip(flesh, 0, 1); rough[FLESH:FLESH + NT, 0:NS] = .42
# Fins: rays from the root (left) to the ragged end (right), burnt towards the end.
fh, fw = 128, 1024
v, u = np.mgrid[0:fh, 0:fw] / np.array([fh, fw])[:, None, None]
ray = .5 + .5 * np.cos(v * 2 * math.pi * 8)
f = np.zeros((fh, fw, 3), np.float32) + np.array([.23, .105, .045], np.float32)
f = mix(f, [.60, .42, .24], ray ** 3 * .75); f = mix(f, [.07, .03, .015], smooth(.45, 1, u + .3 * noise((fh, fw), (6, 14), 3, seed=31) - .15) * .8)
colour[FINS:FINS + fh, 0:fw] = f; rough[FINS:FINS + fh, 0:fw] = .55
flat_relief((FINS, 0, fh, fw), ray * 3, .8)

# ---------------------------------------------------------------- meshes: lists of points, places in the picture, triangles


class Shape:
    def __init__(self): self.v, self.uv, self.f = [], [], []

    def add(self, v, uv, f):
        n = sum(len(k) for k in self.v)
        self.v.append(np.array(v, float).reshape(-1, 3)); self.uv.append(np.asarray(uv, float).reshape(-1, 2)); self.f.append(np.asarray(f, int).reshape(-1, 3) + n)

    def grid(self, v, uv, keep=None):
        """v: rows x columns x 3."""
        r, c = v.shape[:2]
        i = np.arange(r * c).reshape(r, c)
        q = np.stack([i[:-1, :-1], i[:-1, 1:], i[1:, 1:], i[1:, :-1]], -1)
        if keep is not None: q = q[keep]
        q = q.reshape(-1, 4)
        self.add(v, uv, np.concatenate([q[:, [0, 1, 2]], q[:, [0, 2, 3]]]))

    def join(self, other, turn=0.0, at=(0, 0, 0), size=1.0):
        c, d = math.cos(turn), math.sin(turn)
        v = np.concatenate(other.v) * size
        self.add(np.stack([v[:, 0] * c - v[:, 1] * d, v[:, 0] * d + v[:, 1] * c, v[:, 2]], -1) + np.array(at), np.concatenate(other.uv), np.concatenate(other.f))


def px(x, y):
    x, y = np.broadcast_arrays(np.asarray(x, float) / W, np.asarray(y, float) / H)
    return np.stack([x, y], -1)


def fin(shape, roots, tips, ragged, seed, lift=0.0, rows=5):
    """Rays between two lines, torn between them near the ends."""
    r = np.random.default_rng(seed)
    n = len(roots)
    rows_v, rows_uv = [], []
    for k in range(n):
        long = 1.0 if k % 2 == 0 else 1.0 - ragged * r.uniform(.35, 1.0)
        line = []
        for i in range(rows):
            q = i / (rows - 1) * long
            p = np.array(roots[k]) * (1 - q) + np.array(tips[k]) * q
            p[2] += lift * q * q + r.uniform(-.0008, .0008) * i + (.0011 if k % 2 == 0 else -.0009)
            line.append(p)
        rows_v.append(line)
        rows_uv.append([px(6 + 1010 * i / (rows - 1) * long, FINS + 4 + 120 * ((k * .0625 * 1.0) % 1.0)) for i in range(rows)])
    for k in range(n - 1):
        va = [((k * .0625) % .9375) + .0, ((k * .0625) % .9375) + .0625]
        v = np.array([rows_v[k], rows_v[k + 1]])
        uv = np.array([[px(6 + 1010 * i / (rows - 1), FINS + 4 + 120 * w) for i in range(rows)] for w in va])
        shape.grid(v, uv)


def whole_fish(taken):
    shape = Shape()
    P, _, _, _, m = fish(taken)
    P = bend(P)
    full = np.concatenate([P, P[:1]], 0)[np.ix_(TI, SI)]
    uv = px(np.broadcast_to(SI[None, :] + .5, (len(TI), len(SI))), np.broadcast_to(TI[:, None], (len(TI), len(SI))) * (NT - 1) / NT + .5)
    gone = np.concatenate([m, m[:1]], 0)[np.ix_(np.minimum(TI + 4, NT), np.minimum(SI + 5, NS - 1))][:-1, :-1] > .5
    shape.grid(full, uv + np.array([0, CRUST / H]), ~gone)
    if gone.any(): shape.grid(full, uv + np.array([0, FLESH / H]), gone)
    # Inside the open mouth, dark.
    rim = full[:, 0]
    middle = rim.mean(0)
    inner = np.stack([rim, middle + (rim - middle) * .80 + np.array([.004, 0, 0]), middle + (rim - middle) * .45 + np.array([.016, 0, 0]), np.broadcast_to(middle + np.array([.019, 0, 0]), rim.shape)], 1)
    shape.grid(inner[::-1], np.broadcast_to(px(1040, 1010), inner.shape[:2] + (2,)))
    # A closed root of the tail.
    end = full[:, -1]
    shape.grid(np.stack([end, np.broadcast_to(end.mean(0), end.shape)], 1), np.broadcast_to(px(1000, CRUST + 60), (len(TI), 2, 2)))
    line = lambda q, edge: np.array([np.interp(q, s[0], P[(0 if edge > 0 else NT // 2), :, k]) for k in range(3)])
    q = np.linspace(.27, .93, 35)
    tall = lambda x: .118 * smooth(.25, .33, np.array(x)) * (1 - .42 * smooth(.60, .95, np.array(x))) * LONG
    fin(shape, [line(x, 1) - np.array([0, .004, 0]) for x in q], [line(x, 1) + np.array([.030 * LONG + .05 * LONG * (x > .75), float(tall(x)) * (1 + .12 * math.sin(i * 2.3)), .002]) for i, x in enumerate(q)], .34, 41)
    q = np.linspace(.60, .93, 17)
    fin(shape, [line(x, -1) + np.array([0, .004, 0]) for x in q], [line(x, -1) + np.array([.075 * LONG, -.085 * LONG * (1 - .3 * i / 16) * (1 + .15 * math.sin(i * 1.7)), .001]) for i, x in enumerate(q)], .32, 42)
    q = np.linspace(-1, 1, 21)
    root = bend(np.array([[.99, .006 + .060 * k, .0] for k in q]))
    tips = bend(np.array([[1.235 - .030 * (1 - abs(k)) + .016 * math.sin(k * 23), .006 + .150 * k, .012 * math.sin(k * 6)] for k in q]))
    fin(shape, root, tips, .45, 43, .004)
    # The fin on the flank and the one at the belly.
    if taken <= 0:
        base = bend(np.array([.335, -.030, .112]))
        q = np.linspace(-1, 1, 11)
        fin(shape, [base + np.array([0, .007 * k, .000]) for k in q], [base + np.array([.050 - .008 * abs(k), .022 * k - .010, .0035]) for k in q], .4, 44, .003)
    q = np.linspace(0, 1, 9)
    fin(shape, [line(.36 + .05 * k, -1) + np.array([0, .003, 0]) for k in q], [line(.36 + .05 * k, -1) + np.array([.030 + .010 * k, -.018 + .010 * k, .001]) for k in q], .4, 45)
    # It lies on its flat side, the head to -X.
    v = np.concatenate(shape.v); lowest = np.percentile(v[:, 2], 2)
    for part in shape.v:
        part[:, 2] -= lowest
        part[:, 0] -= .55 * LONG
        part[:, 2] = np.maximum(part[:, 2], .0004)
    return shape


# ---------------------------------------------------------------- pictures of all the rest
def tile(y, x, h, w): return np.mgrid[0:h, 0:w] / np.array([h, w])[:, None, None]


UG, TOM, LIME, PEEL, ONION, LEAF = (0, 1024, 512, 512), (0, 1536, 256, 256), (0, 1792, 256, 256), (256, 1536, 256, 256), (256, 1792, 256, 256), (512, 1024, 256, 512)


def put(at, c, r, high, scale=1.0):
    y, x, h, w = at
    colour[y:y + h, x:x + w] = np.clip(c, 0, 1); rough[y:y + h, x:x + w] = r
    flat_relief(at, high, scale)


plain = lambda at, c: np.zeros((at[2], at[3], 3), np.float32) + np.array(c, np.float32)
# Ugali: white maize flour, matt, grainy, with faint cracks.
g1, g2, g3 = noise((512, 512), (4, 4), 4, seed=51), noise((512, 512), (120, 120), 2, seed=52), noise((512, 512), (7, 7), 5, seed=53)
crack = 1 - smooth(0, .016, np.abs(g3 - .5)); crack *= smooth(.45, .62, g1)
c = mix(plain(UG, [.90, .875, .80]), [.83, .79, .69], smooth(.4, .7, g1) * .55); c = mix(c, [.62, .57, .46], crack * .55); c = mix(c, [.97, .955, .90], smooth(.68, .85, g2) * .5)
put(UG, c, .93, g2 * 1.6 + g1 * 9 - crack * 3.0)
# A slice of tomato: skin, walls, wet seeds.
v, u = tile(*TOM); dx, dy = u - .5, v - .5; rad = np.hypot(dx, dy) * 2; ang = np.arctan2(dy, dx)
wob = noise((256, 256), (6, 6), 3, seed=61)
wall = np.maximum(smooth(.70, .78, rad), np.maximum(1 - smooth(.16, .24, rad), 1 - smooth(.05, .13, np.abs(np.sin(ang * 2.5 + .6 * wob)) * rad * 1.3)))
c = mix(plain(TOM, [.62, .16, .05]), [.80, .20, .12], wall); c = mix(c, [.62, .05, .03], smooth(.92, .97, rad))
seeds = smooth(.70, .80, noise((256, 256), (22, 22), 1, seed=62)) * (1 - wall); c = mix(c, [.86, .72, .42], seeds * .85); c = mix(c, [.90, .42, .30], smooth(.5, .8, wob) * wall * .4)
put(TOM, c, .16, wall * 5 + seeds * 4 + wob * 3, .8)
# A cut lime and its peel.
seg = np.abs(np.sin(ang * 4.5)); pulp = (rad < .80) * smooth(.10, .20, seg * rad * 1.6)
vesicle = noise((256, 256), (26, 9), 2, seed=71)
c = mix(plain(LIME, [.88, .88, .70]), [.70, .74, .26], pulp * (.75 + .25 * vesicle)); c = mix(c, [.30, .46, .08], smooth(.93, .97, rad))
put(LIME, c, .22, pulp * vesicle * 5, .8)
pore = noise((256, 256), (40, 40), 1, seed=72); c = mix(plain(PEEL, [.24, .42, .06]), [.46, .56, .12], noise((256, 256), (4, 4), 3, seed=73)); put(PEEL, c, .34, -smooth(.6, .8, pore) * 3)
# Red onion: white flesh, purple at the edge.
v, u = tile(*ONION); line = .5 + .5 * np.sin(u * 60 + 4 * noise((256, 256), (3, 3), 2, seed=81))
c = mix(plain(ONION, [.90, .84, .88]), [.78, .64, .76], line * .4); c = mix(c, [.46, .12, .32], np.maximum(smooth(.80, .95, v), 1 - smooth(.03, .10, v)) * .9); put(ONION, c, .22, line * 1.5)
# Sukuma, fried: dark wet green, a light stalk along the middle and veins.
v, u = tile(*LEAF); n1 = noise((256, 512), (6, 12), 4, seed=91)
c = mix(plain(LEAF, [.055, .15, .025]), [.13, .29, .045], smooth(.35, .7, n1)); c = mix(c, [.025, .075, .015], smooth(.6, .8, noise((256, 512), (14, 30), 3, seed=92)) * .7)
vein = np.exp(-(((v * 8 + .5 * np.sin(u * 9)) % 1 - .5) / .06) ** 2); c = mix(c, [.30, .42, .14], vein * .5)
put(LEAF, c, .20, n1 * 10 + vein * 2, .9)
# Plain colours, 64 pixels each, in the row above: x from 1024.
PLAIN = {}
for n, (name, c, r) in enumerate([("dark", [.035, .014, .008], .8), ("enamel", [.80, .81, .79], .13), ("rim", [.035, .070, .25], .14), ("stalk", [.50, .60, .27], .25), ("oil", [.60, .42, .12], .05), ("chilli", [.60, .05, .02], .2), ("coriander", [.12, .34, .05], .4), ("crumb", [.86, .82, .72], .95)]):
    x = 1024 + 64 * n; colour[768:832, x:x + 64] = c; rough[768:832, x:x + 64] = r; PLAIN[name] = px(x + 32, 800)
colour[960:1024, 1024:1088] = [.035, .014, .008]; rough[960:1024, 1024:1088] = .8


def spot(at, u, v, rim=3):
    y, x, h, w = at
    return px(x + rim + (w - 2 * rim) * np.asarray(u), y + rim + (h - 2 * rim) * np.asarray(v))


# ---------------------------------------------------------------- the things on the plates
def turned(line, uv, around=56):
    q = np.linspace(0, 2 * math.pi, around + 1)
    v = np.array([[[r * math.cos(k), r * math.sin(k), z] for r, z in line] for k in q])
    return v, np.broadcast_to(uv, v.shape[:2] + (2,)) if np.asarray(uv).ndim == 1 else uv


def plate(shape, at, wide):
    face = [(0, .0052), (.42, .0052), (.66, .0056), (.74, .0085), (.80, .0125), (.90, .0165), (.955, .0190)]
    edge = [(.955, .0190), (.985, .0204), (1.0, .0202), (1.004, .0190), (.99, .0178)]
    under = [(.99, .0178), (.80, .0095), (.68, .0010), (0, .0010)]
    for line, name in ((face, "enamel"), (edge, "rim"), (under, "enamel")):
        v, uv = turned([(r * wide, z) for r, z in line], PLAIN[name])
        shape.grid(v + np.array(at), uv)


def ugali(shape, at, gone):
    """Turned out of a bowl: a low dome with a soft edge; pinched away from its right side."""
    left = 1 - gone / 4
    if left <= 0: return
    na, nr = 64, 20
    ang = np.linspace(0, 2 * math.pi, na + 1)[:, None]; k = np.linspace(0, 1, nr)[None, :]
    turn = k * math.pi / 2 * 1.10
    r = .058 * np.sin(np.minimum(turn, math.pi / 2)) ** .80 * (1 + .025 * np.sin(ang * 2 + .5) + .015 * np.sin(ang * 5))
    z = .043 * np.clip(np.cos(np.minimum(turn, math.pi / 2)), 0, 1) ** .62
    z = z * (1 + .03 * np.sin(ang * 3 + 1)) + .0012 * np.sin(ang * 9 + k * 9) * np.sin(k * math.pi)
    x, y = r * np.cos(ang), r * np.sin(ang); z = np.broadcast_to(z, x.shape).copy()
    face = np.interp(left, [0, .25, .5, .75, 1], [-.05, -.026, -.002, .026, .2]) + .0032 * np.sin(y * 105 + 1) + .0016 * np.sin(z * 210 + y * 60) - .35 * (z - .02)
    cut = x > face
    x = np.where(cut, face + .10 * (x - face), x)
    uv = spot(UG, .5 + x / .125, .5 + y / .125 + z * .6)
    shape.grid(np.stack([x, y, z], -1) + np.array(at), uv)
    r_ = np.random.default_rng(90 + gone)
    for n in range(5 + gone * 4):
        q, d = r_.uniform(-1.0, 1.0), r_.uniform(.060, .078)
        ball(shape, np.array(at) + [d * math.cos(q), d * math.sin(q), .001], r_.uniform(.0008, .0022), UG, r_, 5, 4)
    if gone > 0:
        for n in range(2):
            ball(shape, np.array(at) + [.030 + .024 * n - .012 * gone, -.052 + .012 * n, .007], .0095 - .001 * n, UG, r_, 12, 8, .22)


def ball(shape, at, size, picture, r, na=8, nb=6, rough_=.3):
    q = np.linspace(0, 2 * math.pi, na + 1)[:, None]; p = np.linspace(0, math.pi, nb)[None, :]
    o = r.uniform(0, 6, 4); b = 1 + rough_ * .5 * np.sin(q * 2 + o[0]) * np.sin(p) + rough_ * .4 * np.sin(q * 3 + o[1]) * np.sin(p * 2 + o[2])
    v = np.stack([np.cos(q) * np.sin(p) * b * size, np.sin(q) * np.sin(p) * b * size, np.broadcast_to(np.cos(p), b.shape) * b * size * .85], -1)
    uv = spot(picture, .5 + .2 * v[..., 0] / size, .5 + .2 * v[..., 1] / size)
    shape.grid(v + np.array(at), uv)


def shred(shape, at, long, wide, r, uv_at, curl=1.0):
    """A strip cut from a leaf, lying as it fell."""
    n = 6
    q = np.linspace(-1, 1, n); turn, roll, bow, twist = r.uniform(0, 6.3), r.uniform(-.7, .7), r.uniform(-.8, .8) * long * .5, r.uniform(-1.3, 1.3) * curl
    rise = r.uniform(-.25, .55) * long
    v, uv = [], []
    y0, x0, h, w = uv_at
    vv = r.uniform(0, .85); uu = r.uniform(0, .6)
    for side in (-1, 1):
        row, ruv = [], []
        for k in q:
            ang = roll + twist * k
            half = wide * (1 - .35 * k * k) * (1 + .25 * math.sin(k * 7 + turn))
            p = np.array([k * long, bow * (1 - k * k) + side * half * math.cos(ang), rise * (1 - k * k) * .6 + side * half * math.sin(ang)])
            row.append([p[0] * math.cos(turn) - p[1] * math.sin(turn), p[0] * math.sin(turn) + p[1] * math.cos(turn), p[2]])
            ruv.append(spot(uv_at, uu + .35 * (k + 1) / 2, vv + .12 * (side + 1) / 2) if uv_at is not None else 0)
        v.append(row); uv.append(ruv)
    v = np.array(v) + np.array(at); v[..., 2] = np.maximum(v[..., 2], .0056)
    shape.grid(v, np.array(uv))


def greens(shape, at, gone):
    r = np.random.default_rng(17)
    left = 1 - gone / 4
    for n in range(330):
        q, d, k = r.uniform(0, 6.3), math.sqrt(r.uniform(0, 1)), r.uniform(0, 1)
        long, wide = r.uniform(.009, .021), r.uniform(.0020, .0046)
        x, y = .036 * d * math.cos(q), .056 * d * math.sin(q)
        stays = left > 0 and (n % 100) / 100 < .10 + .90 * left and (gone == 0 or y < -.056 + .112 * left + .02 * k or n % 17 == 0) or (left <= 0 and n % 24 == 0)
        z = .006 + .021 * (1 - d * d) * max(left, .15) ** .5 * k
        state = r.bit_generator.state
        if stays: shred(shape, np.array(at) + [x, y, z], long, wide, r, LEAF)
        r.bit_generator.state = state; r.uniform(0, 1, 9)
        if stays and n % 9 == 0:
            shred(shape, np.array(at) + [x * .9, y * .9, z + .003], .010, .0013, np.random.default_rng(n), (768, 1024 + 64 * 3 + 8, 48, 48), .2)
        if stays and n % 13 == 0:
            arc(shape, np.array(at) + [x, y, z + .004], .007, .0017, n * 1.3, 2.2, ONION)
        if stays and n % 16 == 0:
            ball(shape, np.array(at) + [x * .8, y * .95, z + .002], .0036, TOM, np.random.default_rng(n), 7, 5, .5)


def arc(shape, at, size, wide, turn, much, picture, lean=.5):
    """Part of a ring of onion."""
    q = np.linspace(0, much, 9) + turn
    r = np.random.default_rng(int(turn * 100) + 3); a1, a2 = r.uniform(-lean, lean), r.uniform(-lean, lean)
    rows, uvs = [], []
    for (dr, dz), v in zip([(0, 0), (.0011, .0002), (.0011, 1), (0, 1), (0, 0)], [0, .2, .9, .98, .5]):
        rr = size + dr; zz = dz * wide * 2 if dz in (0, 1) else dz
        x, y = rr * np.cos(q), rr * np.sin(q) * .85
        rows.append(np.stack([x, y, zz + a1 * x + a2 * y + size * .3], -1)); uvs.append(spot(picture, (q - turn) / 7, np.full_like(q, v)))
    v = np.array(rows) + np.array(at); v[..., 2] = np.maximum(v[..., 2], .0056)
    shape.grid(v, np.array(uvs))


def slice_(shape, at, size, turn, lean, picture=TOM, much=math.pi, thick=.0032):
    """A half-moon of tomato."""
    q = np.linspace(0, much, 15); rad = np.linspace(0, 1, 4)
    basis = lambda p: np.stack([p[..., 0] * math.cos(turn) - p[..., 1] * math.sin(turn), p[..., 0] * math.sin(turn) + p[..., 1] * math.cos(turn), p[..., 2] + lean * p[..., 1] + size * abs(lean) * .3], -1)
    flat = lambda z: np.stack([rad[None, :] * size * np.cos(q)[:, None], rad[None, :] * size * np.sin(q)[:, None], np.full((15, 4), z)], -1)
    uv = spot(picture, .5 + .5 * rad[None, :] * np.cos(q)[:, None], .5 + .5 * rad[None, :] * np.sin(q)[:, None], 6)
    for z in (0.0, thick): shape.grid(basis(flat(z)) + np.array(at), uv)
    edge = np.concatenate([np.stack([size * np.cos(q), size * np.sin(q)], -1), [[0, 0], [size, 0]]]) if much < 6 else np.stack([size * np.cos(q), size * np.sin(q)], -1)
    ring = np.stack([np.concatenate([edge, np.full((len(edge), 1), z)], -1) for z in (0.0, thick)], 1)
    shape.grid(basis(ring) + np.array(at), np.broadcast_to(spot(picture, .985, .5, 0), ring.shape[:2] + (2,)))


def lime(shape, at, size, turn):
    """A quarter, lying on its peel."""
    q = np.linspace(-math.pi / 4, math.pi / 4, 9); p = np.linspace(0, math.pi, 15)
    v = np.array([[[size * 1.12 * math.cos(b), size * math.sin(b) * math.sin(k), -size * math.sin(b) * math.cos(k)] for b in p] for k in q])
    c, d = math.cos(turn), math.sin(turn)
    go = lambda v: np.stack([v[..., 0] * c - v[..., 1] * d, v[..., 0] * d + v[..., 1] * c, v[..., 2] + size], -1) + np.array(at)
    shape.grid(go(v), spot(PEEL, (q[:, None] + 1) / 2, p[None, :] / math.pi * np.ones((9, 1))))
    for k in (q[0], q[-1]):
        rows = np.array([[[j * size * 1.12 * math.cos(b), j * size * math.sin(b) * math.sin(k), -j * size * math.sin(b) * math.cos(k)] for b in p] for j in (0, .5, 1)])
        uv = np.array([[spot(LIME, .5 + .485 * j * math.cos(b), .5 + .485 * j * math.sin(b)) for b in p] for j in (0, .5, 1)])
        shape.grid(go(rows), uv)


def kachumbari(shape, at, gone):
    left = 1 - gone / 4
    r = np.random.default_rng(23)
    for n in range(9):
        x, y, z, turn, lean = r.uniform(-.034, .034), r.uniform(-.014, .014), .006 + .0022 * (n % 4), r.uniform(0, 6.3), r.uniform(-.30, .30)
        if n / 9 < left: slice_(shape, np.array(at) + [x, y, z], r.uniform(.014, .019), turn, lean)
    for n in range(22):
        x, y, z = r.uniform(-.036, .036), r.uniform(-.017, .017), .007 + .004 * r.uniform(0, 2)
        size, much = r.uniform(.006, .013), r.uniform(2.2, 5.5)
        if n / 22 < left + .06: arc(shape, np.array(at) + [x, y, z], size, .0014, n * 1.9, much, ONION, .35)
    for n in range(26):
        x, y = r.uniform(-.040, .040), r.uniform(-.020, .020)
        if n / 26 < left + .1: shred(shape, np.array(at) + [x, y, .011 + .004 * r.uniform(0, 1)], .0045, .0016, np.random.default_rng(300 + n), (768, 1024 + 64 * 6 + 8, 48, 48))


def drops(shape, at, seed, many, far, round_=.0045):
    r = np.random.default_rng(seed)
    for n in range(many):
        q, d, size = r.uniform(0, 6.3), far * math.sqrt(r.uniform(.2, 1)), round_ * r.uniform(.3, 1)
        v, uv = turned([(size, 0.0), (size * .8, .0004), (0, .0006)], PLAIN["oil"], 14)
        shape.grid(v[:, ::-1] * [1.3, .9, 1] + np.array(at) + [d * math.cos(q), d * math.sin(q), .0054], uv)


def omena(shape, at, gone):
    """A heap of small fried fish, each bent its own way."""
    r = np.random.default_rng(29)
    left = 1 - gone / 4
    for n in range(74):
        q, d, k = r.uniform(0, 6.3), math.sqrt(r.uniform(0, 1)), r.uniform(0, 1)
        turn, long, bow, lean, shade = r.uniform(0, 6.3), r.uniform(.022, .031), r.uniform(-.006, .006), r.uniform(-.18, .18), r.uniform(.1, .75)
        if n / 74 >= left: continue
        a_, b_ = np.linspace(0, 2 * math.pi, 9)[:, None], np.linspace(0, 1, 11)[None, :]
        half = np.interp(b_, [0, .08, .25, .5, .8, .86, 1], [.0008, .0030, .0046, .0043, .0014, .0012, .0060])
        flat = np.interp(b_, [0, .08, .25, .5, .8, 1], [.0008, .0026, .0034, .0030, .0010, .0004])
        x, y, z = np.broadcast_to((b_ - .5) * 2 * long, (9, 11)), half * np.cos(a_) + bow * (1 - (2 * b_ - 1) ** 2), flat * np.sin(a_)
        z = z + lean * x + .0095 + .026 * (1 - d * d) * k * left ** .5
        v = np.stack([x * math.cos(turn) - y * math.sin(turn), x * math.sin(turn) + y * math.cos(turn), np.maximum(z, .0056)], -1)
        uv = px(420 + 330 * b_ * np.ones((9, 1)), CRUST + 30 + 110 * shade + 40 * a_ / 6.3)
        shape.grid(v + np.array(at) + [.078 * d * math.cos(q), .055 * d * math.sin(q), 0], uv)


def meal(gone, small=False):
    """Blender's axes: whoever eats sits at -Y."""
    shape = Shape()
    left, right = np.array([-.170, -.010, 0]), np.array([.118, 0, 0])
    plate(shape, left, .120); plate(shape, right, .152)
    ugali(shape, left + [-.040, .004, .0054], gone)
    greens(shape, left + [.050, -.002, 0], gone)
    if small: omena(shape, right + [0, .022, 0], gone)
    else: shape.join(whole_fish(gone / 4), -.10, right + [0, .018, .0060])
    kachumbari(shape, right + [.046, -.086, 0], gone)
    lime(shape, right + [-.050, -.088, .0060], .0185, .5)
    drops(shape, right, 5, 16, .120); drops(shape, left, 6, 5, .080, .003)
    return shape


def give(name, shape):
    mesh = bpy.data.meshes.new(name)
    v, uv, f = np.concatenate(shape.v), np.concatenate(shape.uv), np.concatenate(shape.f)
    mesh.from_pydata(v.tolist(), [], f.tolist())
    layer = mesh.uv_layers.new(name="UVMap")
    loops = np.empty(len(mesh.loops), int); mesh.loops.foreach_get("vertex_index", loops)
    layer.data.foreach_set("uv", uv[loops].astype(np.float32).ravel())
    mesh.shade_smooth(); mesh.validate()
    bpy.context.collection.objects.link(bpy.data.objects.new(name, mesh))
    print("MESH", name, len(f), "triangles", np.round(v.max(0) - v.min(0), 3))


def save(name, data, grey=False):
    image = bpy.data.images.new(name, W, H, alpha=False)
    image.colorspace_settings.name = "Non-Color"
    if grey: data = data[..., None].repeat(3, -1)
    image.pixels.foreach_set(np.concatenate([np.clip(data, 0, 1), np.ones((H, W, 1), np.float32)], -1).astype(np.float32).ravel())
    image.filepath_raw = os.path.abspath(os.path.join(OUT, name)); image.file_format = "WEBP"
    settings = bpy.context.scene.render.image_settings; settings.file_format = "WEBP"; settings.quality = 92
    image.save(quality=92)


bpy.ops.object.select_all(action="SELECT"); bpy.ops.object.delete()
os.makedirs(OUT, exist_ok=True)
for n in range(5):
    give("tilapia_%d" % n, meal(n)); give("omena_%d" % n, meal(n, True))
leaves = Shape(); greens(leaves, [0, 0, 0], 0); give("greens", leaves)
give("fish", whole_fish(0))
save("meal_colour.webp", colour); save("meal_normal.webp", normal); save("meal_rough.webp", rough, True)
bpy.ops.export_scene.gltf(filepath=os.path.abspath(os.path.join(OUT, "meal.glb")), export_materials="NONE", export_yup=True, export_tangents=False)
print("DONE")
