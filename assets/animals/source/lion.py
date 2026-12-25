"""The male lion: the lioness's cat, larger and heavier with a bigger head, and the mane.

The mane is two things. A dark volume on the neck and chest gives its bulk and moves with the neck and
head; over it lie several hundred hair cards, whose strands are painted into the top of the coat
image and cut out by its alpha. A blend shape "short" draws the cards in toward their roots and the
volume back toward the bare neck: each coat says how far, down to the thin mane of a Tsavo male."""
import math

import numpy as np

import kit
import lioness
from kit import Cone, Ell

CARD_COUNT = {"near": (610, 5), "mid": (150, 3), "far": (28, 3)}  # cards, rows of points along each


class Male(lioness.Cat):
    PARTS = lioness.Cat.PARTS
    coarse_sides = 6

    def __init__(self):
        super().__init__(k=0.980, girth=1.07, head=1.491, muzzle=1.0, paw=1.02, leg=1.12, ear=1.0, reach=0.075)
        # his ears stand a little higher, so that they show round out of the mane
        self.ek, self.ear_round = 1.06, 0.12
        self.ears(-0.024, 0.059)
        self.detail = 0.80
        self.trace = 0.10  # a grown male keeps hardly any of a cub's spots
        self._skin_hits = None
        self._roots = {}  # by level: the cards' vertices and the root each belongs to

    # ---- the mane's bulk -------------------------------------------------------------------------

    def mane_masses(self):
        at, k, h, hk, t = self.at, self.k, self.h, self.hk, self.tilt

        def ell(bone, c, r, tilt=0.0, blend=0.06):
            return Ell(bone, at(*c), tuple(a * k * 0.90 for a in r), tilt, blend * k)  # the cards add the rest

        return [ell("neck1", (0, 0.485, 0.880), (0.165, 0.180, 0.205), 0.35),
                ell("neck2", (0, 0.655, 0.950), (0.142, 0.130, 0.158), 0.35),
                ell("chest", (0, 0.465, 0.715), (0.158, 0.150, 0.215), 0.0, 0.07),
                ell("chest", (0, 0.400, 0.860), (0.140, 0.150, 0.150), 0.0, 0.08),  # the withers are left to the cards
                Cone("neck1", at(0, 0.43, 0.975), at(0, 0.69, 1.028), 0.050 * k, 0.066 * k, 1.3, 0.07 * k),
                Ell("head", h(-0.056, -0.044, 0.076), (0.066 * hk, 0.060 * hk, 0.094 * hk), t, 0.045 * hk),  # the cheek ruff
                Ell("head", h(-0.062, 0.056, 0.026), (0.046 * hk, 0.036 * hk, 0.020 * hk), t, 0.024 * hk),  # over the forehead
                Ell("head", h(-0.040, -0.128), (0.062 * hk, 0.066 * hk, 0.040 * hk), t, 0.050 * hk),  # the beard's root, under the chin
                Ell("head", h(-0.105, 0.036), (0.072 * hk, 0.062 * hk, 0.050 * hk), t, 0.04 * hk),  # behind the ears
                ]

    def masses(self):
        return super().masses() + self.mane_masses()

    # ---- where the mane grows --------------------------------------------------------------------

    def mane_weight(self, p):
        """0..1 at points (n, 3): how much of the mane is there. The face stays bare."""
        q = p / self.k
        x, y, z = np.abs(q[:, 0]), q[:, 1], q[:, 2]
        jag = kit.noise(p * 16.0, 61) * 0.12 + kit.noise(p * 41.0, 62) * 0.07
        out = np.zeros(len(p))
        for c, r in (((0, 0.52, 0.88), (0.30, 0.24, 0.30)), ((0, 0.45, 0.66), (0.26, 0.18, 0.26)),
                     ((0, 0.29, 0.89), (0.22, 0.25, 0.22)), ((0, 0.29, 0.73), (0.29, 0.23, 0.23)),  # the shoulders
                     ((0, 0.72, 0.98), (0.27, 0.17, 0.25))):  # the ruff round the face
            d = np.sqrt(((x - c[0]) / r[0]) ** 2 + ((y - c[1]) / r[1]) ** 2 + ((z - c[2]) / r[2]) ** 2)
            out = np.maximum(out, kit.smooth(1.30, 0.78, d + jag))  # a wide edge, over which it thins out
        out = out * kit.smooth(0.42, 0.55, z + 0.04 * kit.noise(p * 22, 63))  # not down the legs
        out = out * kit.smooth(0.01, 0.30, y + 0.07 * kit.noise(p * 19, 65) + 0.03 * kit.noise(p * 50, 66))  # fading out at the back
        # the face: everything in front of a ring running over the head behind the cheeks
        rel = p - self.head_at
        s, d = rel @ self.axis / self.hk, rel @ self.facing / self.hk
        edge = self.face_edge(d) + jag * 0.05
        soft = 0.018 + 0.55 * np.clip(-d - 0.065, 0, 0.045)  # under the chin it thins out, without an edge
        face = kit.smooth(edge - soft, edge + soft, s) * kit.smooth(0.27 * self.hk, 0.21 * self.hk, np.linalg.norm(rel, axis=1))
        return out * (1 - face)

    def face_edge(self, d):
        """How far down the face the mane begins at height d: just behind the mouth's corner on the cheek,
        further back on the forehead, and coming forward again to close under the chin."""
        return 0.012 - 1.30 * np.clip(d - 0.036, 0, 0.034) + 1.5 * np.clip(-d - 0.092, 0, 0.035)

    def mane_tone(self, p):
        """0 tawny round the face, through brown, to 1 dark low on the chest: one even run."""
        q = p / self.k
        ring = np.linalg.norm((q - np.array((0, 0.755, 0.96))) * np.array((0.45, 1.0, 0.85)), axis=1)  # sideways counts less
        low = kit.smooth(1.00, 0.62, q[:, 2]) * (0.35 + 0.65 * kit.smooth(0.30, 0.56, q[:, 1]))  # darkest on the chest
        return np.clip(0.62 * kit.smooth(0.14, 0.48, ring) + 0.56 * low + 0.07 * kit.noise(p * 13.0, 64), 0, 1)

    def flow_at(self, p):
        """Which way the mane hangs there: out from the face, back and down."""
        q = p / self.k
        way = q - np.array((0.0, 0.835, 1.00))
        way = way / np.maximum(np.linalg.norm(way, axis=1), 1e-6)[:, None]
        down = kit.smooth(1.02, 0.72, q[:, 2])[:, None]
        way = way * np.array((0.7, 1.0, 0.8)) + np.array((0.0, -0.45, -0.25)) + np.array((0.0, -0.1, -0.85)) * down
        back = kit.smooth(0.55, 0.30, q[:, 1])[:, None]
        way = way + np.array((0.0, -0.8, 0.0)) * back
        return way / np.maximum(np.linalg.norm(way, axis=1), 1e-6)[:, None]

    def mane_flow(self, along, p, part):
        w = self.mane_weight(p)[:, None]
        w[part == self.PARTS.index("mane")] = 1.0
        return along + (self.flow_at(p) - along) * w

    def lock_roots(self, count):
        """Points on the skin where the mane grows, evenly spread, with the way out of the skin."""
        rng = np.random.default_rng(11)
        k = self.k
        if self._skin_hits is None:
            self._skin_hits = self._cast()
        p, n = self._skin_hits
        order = rng.permutation(len(p))
        p, n = p[order], n[order]
        gap = 0.16 * k
        while True:
            taken = []
            for j in range(len(p)):
                if not taken or np.min(np.sum((p[taken] - p[j]) ** 2, 1)) > gap * gap:
                    taken.append(j)
            if len(taken) >= count or gap < 0.01:
                break
            gap *= 0.93
        taken = taken[:count]
        return p[taken], n[taken]

    def _cast(self):
        """Every place on the skin where the mane can grow, found once: rays from inside the mane."""
        masses = self.masses()
        k = self.k
        found = []
        for centre, radius, rays in (((0, 0.52, 0.91), 0.42, 2600), ((0, 0.44, 0.68), 0.36, 1500),
                                     ((0, 0.20, 0.62), 0.34, 700), ((0, 0.695, 1.02), 0.30, 900)):
            i = np.arange(rays) + 0.5
            z = 1 - 2 * i / rays
            a = i * math.pi * (3 - math.sqrt(5))
            ways = np.stack([np.sqrt(1 - z * z) * np.cos(a), np.sqrt(1 - z * z) * np.sin(a), z], 1)
            c = np.array(self.at(*centre))
            steps = np.linspace(radius * k, 0.04 * k, 70)
            points = c[None, None, :] + ways[:, None, :] * steps[None, :, None]
            inside = (self.sdf(points.reshape(-1, 3), masses) < 0).reshape(rays, -1)
            hit = inside.any(1) & ~inside[:, 0]
            first = inside.argmax(1)
            found.append(points[hit, first[hit]])
        p = np.concatenate(found)
        e = 0.004
        grad = np.stack([self.sdf(p + d, masses) - self.sdf(p - d, masses) for d in np.eye(3) * e], 1)
        n = grad / np.maximum(np.linalg.norm(grad, axis=1), 1e-9)[:, None]
        p = p - n * self.sdf(p, masses)[:, None]
        w = self.mane_weight(p)
        keep = w > 0.12
        return p[keep], n[keep]

    # ---- the hair cards --------------------------------------------------------------------------

    def _out(self, p, masses):
        """The skin's distance and its way out at points (n, 3)."""
        e = 0.004
        d = self.sdf(p, masses)
        grad = np.stack([self.sdf(p + s, masses) - self.sdf(p - s, masses) for s in np.eye(3) * e], 1)
        return d, grad / np.maximum(np.linalg.norm(grad, axis=1), 1e-9)[:, None]

    def _brow(self, p):
        """The forehead, which wears no locks: short fur only."""
        rel = p - self.head_at
        s, d = rel @ self.axis / self.hk, rel @ self.facing / self.hk
        return (d > 0.030) & (s > -0.034) & (s < 0.12) & (np.abs(p[:, 0]) < 0.064 * self.hk)

    def card_places(self, level):
        """For each card of a level: rows of points from root to tip, the skin's way out at each, the
        width, the tone and the strip of hair it wears."""
        count, rows = CARD_COUNT[level]
        rng = np.random.default_rng({"near": 5, "mid": 6, "far": 7}[level])
        masses = self.masses()
        k, hk = self.k, self.hk
        fringe = {"near": 150, "far": 12}.get(level, 0)  # short hair round the face, hiding where the mane begins
        count -= fringe
        roots, normals = self.lock_roots(int(count * 1.12))
        ear = np.array(self.ear_base) * 0.45 + np.array(self.ear_tip) * 0.55
        from_ear = roots * np.where(roots[:, :1] < 0, (-1, 1, 1), (1, 1, 1)) - ear
        ahead = from_ear @ self.axis
        from_ear = from_ear - np.outer(np.where(ahead > 0, 0.5 * ahead, 0.0), self.axis)  # hair from in front lies over an ear
        clear_of_ears = np.linalg.norm(from_ear, axis=1) > 0.052 * hk
        if level == "far":  # nothing on the crown: the shell there is smaller than the mane
            clear_of_ears &= roots[:, 2] < 1.06 * k
        clear_of_ears &= ~self._brow(roots)
        roots, normals = roots[clear_of_ears][:count], normals[clear_of_ears][:count]
        if fringe:
            p, out = self._skin_hits
            rel = p - self.head_at
            s, d = rel @ self.axis / hk, rel @ self.facing / hk
            edge = self.face_edge(d)
            ring = np.nonzero((s > edge - 0.045) & ~self._brow(p) & (d > -0.105) & (np.linalg.norm(rel, axis=1) < 0.26 * hk)
                              & (np.linalg.norm(p * np.where(p[:, :1] < 0, (-1, 1, 1), (1, 1, 1)) - ear, axis=1) > 0.048 * hk))[0]
            taken = []
            for j in ring[np.argsort(-s[ring])]:  # the foremost first, evenly spaced
                if len(taken) < fringe and (not taken or np.min(np.sum((p[taken] - p[j]) ** 2, 1)) > ((0.022 if level == "near" else 0.095) * k) ** 2):
                    taken.append(j)
            fringe = len(taken)
            roots, normals = np.concatenate([roots, p[taken]]), np.concatenate([normals, out[taken]])
        n = len(roots)
        q = roots / k
        tone = self.mane_tone(roots)
        long = (0.105 + 0.175 * tone) * k
        long *= 1.0 + 0.25 * kit.smooth(0.85, 0.60, q[:, 2]) * kit.smooth(0.30, 0.45, q[:, 1])
        long *= rng.uniform(0.8, 1.2, n)
        wide = (0.062 + 0.058 * tone) * k * rng.uniform(0.9, 1.15, n)
        if fringe:
            # the first row grows out of the face's fur: short, narrow and flat, longer further back
            rel = roots[-fringe:] - self.head_at
            behind = kit.smooth(-0.005, 0.050, self.face_edge(rel @ self.facing / hk) - rel @ self.axis / hk)
            long[-fringe:] *= 0.36 + 0.40 * behind
            wide[-fringe:] *= 0.50 + 0.25 * behind
        # toward the edge of the mane the hair gets short and thin, and on top it lies flat
        full = np.clip((self.mane_weight(roots) - 0.12) / 0.8, 0, 1)
        if fringe:
            full[-fringe:] = 1.0
        long *= 0.45 + 0.55 * full
        wide *= 0.55 + 0.45 * full
        tone = tone * full + np.minimum(tone, 0.30) * (1 - full)  # and pales toward the coat behind
        top = kit.smooth(0.3, 0.8, normals[:, 2]) * kit.smooth(0.60, 0.48, q[:, 1])
        if level == "mid":
            long, wide = long * 1.25, wide * 1.6
        if level == "far":
            long, wide = long * 1.3, wide * 2.3
        way = self.flow_at(roots)
        way = way - normals * np.einsum("ij,ij->i", way, normals)[:, None]
        way /= np.maximum(np.linalg.norm(way, axis=1), 1e-6)[:, None]
        way = way + rng.normal(0, 0.09, (n, 3)) * (1 - 0.7 * top)[:, None]
        line = [roots - normals * 0.008 * k]
        outs = [normals]
        for i in range(1, rows):
            t = i / (rows - 1)
            heading = way * (1 - 0.45 * t) + np.array((0.0, 0.0, -1.0)) * (0.20 + 0.85 * t)
            heading /= np.maximum(np.linalg.norm(heading, axis=1), 1e-6)[:, None]
            p = line[-1] + heading * (long / (rows - 1))[:, None]
            stand = (0.007 + 0.012 * t) * k * (1 - 0.6 * top) + rng.uniform(0, 0.006, n) * (1 - top)
            if fringe:
                stand[-fringe:] *= 0.25
            for _ in range(2):  # it lies on the neck, and hangs free where the neck falls away
                d, out = self._out(p, masses)
                p = p + out * np.maximum(stand - d, 0)[:, None]
            line.append(p)
            outs.append(self._out(p, masses)[1])
        line, outs = np.stack(line, 1), np.stack(outs, 1)
        # the hem is uneven and rises toward the flanks: a card that would hang below it is shorter
        hem = (0.508 + rng.uniform(0.0, 0.085, n) + 0.10 * kit.smooth(0.42, 0.16, q[:, 1])) * k
        drop = np.maximum(line[:, 0, 2] - line[:, :, 2].min(1), 1e-6)
        line = line[:, :1] + (line - line[:, :1]) * np.clip((line[:, 0, 2] - hem) / drop, 0.40, 1.0)[:, None, None]
        # none hangs so low that it would go into the ground when he lies down
        line[:, :, 2] += np.maximum(0.0, 0.508 * k - line[:, :, 2].min(1))[:, None]
        bucket = np.clip(np.floor(tone * 5 + rng.uniform(0.15, 0.85, n)), 0, 5).astype(int)
        # not the darkest strip on any card: among brown ones such a lock reads as a black slit
        bucket = np.minimum(bucket, 4)
        strip = bucket * 2 + rng.integers(0, 2, n)
        return line, outs, wide, strip

    def cards(self, level):
        """(vertices, triangles, uv) of a level's cards. Each is a very thin closed solid: its two
        sides meet all round its edge and stand a little apart in the middle."""
        line, outs, wide, strip = self.card_places(level)
        rows = line.shape[1]
        verts, faces, uvs, roots = [], [], [], []
        pad = 0.004
        for c in range(len(line)):
            pts, out, w = line[c], outs[c], wide[c]
            along = np.gradient(pts, axis=0)
            side = np.cross(along, out)
            side /= np.maximum(np.linalg.norm(side, axis=1), 1e-6)[:, None]
            left, width = strip[c] / 12 + 0.0015, 1 / 12 - 0.003
            high, deep = 1 - pad, 1 - 0.25 + pad  # root at the strip's top
            v, uv = [], []
            if level == "near":
                front = []
                for i in range(rows):
                    half = w * 0.5 * (0.62, 0.88, 1.0, 1.0, 0.92)[i]
                    row = []
                    for j, off in enumerate((-1, 0, 1)):
                        lift = 0.08 * w if j == 1 else 0.0
                        row.append(len(v))
                        v.append(pts[i] + side[i] * off * half + out[i] * lift)
                        uv.append((left + width * j / 2, high + (deep - high) * i / (rows - 1)))
                    front.append(row)
                back = [list(r) for r in front]
                for i in range(1, rows - 1):
                    back[i][1] = len(v)
                    v.append(v[front[i][1]] - out[i] * 0.003)
                    uv.append(uv[front[i][1]])
                f = []
                for grid, flip in ((front, False), (back, True)):
                    for i in range(rows - 1):
                        for j in range(2):
                            a, b, c2, d = grid[i][j], grid[i][j + 1], grid[i + 1][j + 1], grid[i + 1][j]
                            # every triangle touches an inner point, so the sides share none
                            ends = i == rows - 2
                            if (j == 0 and not ends) or (j == 1 and ends):
                                tris = [(a, b, c2), (a, c2, d)]
                            else:
                                tris = [(a, b, d), (b, c2, d)]
                            f += [t[::-1] for t in tris] if flip else tris
            else:
                for i, half in ((0, 0.34 * w), (rows - 1, 0.5 * w)):
                    for off in (-1, 1):
                        v.append(pts[i] + side[i] * off * half)
                        uv.append((left + width * (off + 1) / 2, high if i == 0 else deep))
                centre = pts.mean(0) if rows == 2 else pts[rows // 2]
                front = centre + out.mean(0) * 0.14 * w
                # the second side lies behind the first as its edge runs, so the solid is never inside out
                facing = np.cross(v[3] - v[0], v[2] - v[1])
                facing /= max(np.linalg.norm(facing), 1e-9)
                for place in (front, front - facing * 0.004):
                    v.append(place)
                    uv.append((left + width / 2, (high + deep) / 2))
                ring = (0, 1, 3, 2)
                f = []
                for i in range(4):
                    a, b = ring[i], ring[(i + 1) % 4]
                    f += [(a, b, 4), (b, a, 5)]
            base = sum(len(x) for x in verts)
            verts.append(np.array(v))
            uvs.append(np.array(uv))
            roots.append(np.tile(pts[0], (len(v), 1)))
            faces.append(np.array(f) + base)
        verts, faces = np.concatenate(verts), np.concatenate(faces)
        self._roots[level] = (verts, np.concatenate(roots))
        return verts, faces, np.concatenate(uvs)

    def card_normals(self, p):
        line = np.array([self.at(0, 0.10, 0.74), self.at(0, 0.44, 0.79), self.at(0, 0.66, 0.90), self.at(0, 0.815, 0.95)])
        best = np.full(len(p), 1e9)
        near = np.zeros_like(p)
        for a, b in zip(line[:-1], line[1:]):
            d, t = kit.segment_distance(p, a, b)
            on = d < best
            best = np.where(on, d, best)
            near[on] = a + (b - a) * t[on][:, None]
        out = p - near
        out /= np.maximum(np.linalg.norm(out, axis=1), 1e-6)[:, None]
        out = out + np.array((0.0, 0.0, 0.35))
        return out / np.linalg.norm(out, axis=1)[:, None]

    def card_strips(self, seed, tall, across):
        """(tall, across, 4): twelve locks of hair side by side, roots at the top: two of each of six
        tones from the tawny to the dark."""
        coat = MALE_SEEDS.index(seed)
        out = np.zeros((tall, across, 4), np.float32)
        wide = across // 12
        f = (np.arange(tall) / (tall - 1))[:, None]
        for s in range(12):
            x0 = s * wide
            x1 = across if s == 11 else x0 + wide
            w = x1 - x0
            rng = np.random.default_rng(1000 * coat + s)
            base = self.mane_colour(coat, np.array([(s // 2) / 5.0]))[0]
            col = np.arange(w)[None, :]
            colour = np.tile((base * 0.86).astype(np.float32), (tall, w, 1))
            alpha = np.zeros((tall, w), np.float32)
            clumps = rng.uniform(0.15, 0.85, 4)
            strands = (80, 68, 44)[coat]
            for i in range(strands):
                start = rng.uniform(0.04, 0.96)
                end = clumps[np.argmin(np.abs(clumps - start))] + rng.normal(0, 0.05)
                long = rng.uniform(0.45, 1.0)
                t = np.clip(f / long, 0, 1)
                x = (start + (end - start) * t ** 1.6 + 0.030 * np.sin(f * rng.uniform(5, 11) + rng.uniform(0, 6))) * (w - 1)
                thick = 3.4 * np.sqrt(np.clip(1 - t, 0, 1)) + 0.9
                cover = np.clip(thick / 2 + 0.5 - np.abs(col - x), 0, 1) * (f <= long)
                shade = rng.uniform(0.80, 1.22)
                hue = np.clip(base * shade, 0, 1)
                lit = (0.78 + 0.38 * np.minimum(f * 1.5, 1.0))[:, :, None]  # darker at the root
                colour += (np.clip(hue * lit, 0, 1) - colour) * cover[:, :, None]
                alpha = np.maximum(alpha, cover.astype(np.float32))
            edge = np.minimum(col, w - 1 - col) / w
            thick_root = kit.smooth(0.20, 0.07, f + 0.07 * np.sin(col * 0.21 + s) + 0.05 * np.sin(col * 0.57)) * kit.smooth(0.05, 0.22, edge)
            alpha = np.maximum(alpha, thick_root.astype(np.float32))
            out[:, x0:x1, :3] = colour
            out[:, x0:x1, 3] = alpha
        return out

    def whiskers(self, side):
        """Shorter than hers against the head, so that they stay out of the ground when he sleeps."""
        out = super().whiskers(side)
        return [(v[0] + (v - v[0]) * 0.75, f) for v, f in out]

    def paw(self, front, side, mid):
        """His toes turn up a little, so that the big paw does not dig in as it rolls off."""
        v, f = super().paw(front, side, mid)
        y = (self.front if front else self.hind)["sole"][1]
        v[:, 2] += 0.008 * self.pk * kit.smooth(*((0.012, 0.050) if front else (-0.012, 0.034)), v[:, 1] - y)
        return v, f

    def weigh(self, part, at):
        return None if part == "mane" else super().weigh(part, at)

    # ---- the blend shape ---------------------------------------------------------------------------

    def short(self, verts, part):
        """Where each vertex goes when the mane is cut short."""
        out = verts.copy()
        hair = np.nonzero(part == self.PARTS.index("mane"))[0]
        if len(hair):
            known = np.concatenate([v for v, _ in self._roots.values()])
            roots = np.concatenate([r for _, r in self._roots.values()])
            for i in hair:
                j = np.argmin(np.sum((known - verts[i]) ** 2, 1))
                out[i] = roots[j] + (verts[i] - roots[j]) * 0.45
        skin = np.nonzero(part == self.PARTS.index("body"))[0]
        bare = super().masses()
        p = verts[skin]
        gap = self.sdf(p, bare)  # how far the mane's bulk stands off the bare cat
        on = (gap > 0.004) & (self.mane_weight(p) > 0.02)
        e = 0.004
        q = p[on]
        for _ in range(3):
            d = self.sdf(q, bare)
            grad = np.stack([self.sdf(q + s, bare) - self.sdf(q - s, bare) for s in np.eye(3) * e], 1)
            grad /= np.maximum(np.linalg.norm(grad, axis=1), 1e-9)[:, None]
            q = q - grad * np.minimum(d, 0.12)[:, None] * 0.75
        p = p.copy()
        p[on] = q
        out[skin] = p
        return out

    # ---- painting ----------------------------------------------------------------------------------

    MANE_TONES = {0: ((0.690, 0.500, 0.270), (0.375, 0.235, 0.125), (0.140, 0.092, 0.060)),   # full: tawny, brown, dark
                  1: ((0.800, 0.630, 0.385), (0.620, 0.420, 0.210), (0.420, 0.255, 0.120)),   # tawny
                  2: ((0.700, 0.545, 0.350), (0.540, 0.390, 0.235), (0.400, 0.275, 0.165))}   # Tsavo: thin and pale

    def mane_colour(self, coat, tone):
        """The hair's colour at tones (n,) 0..1: one even run through the coat's three."""
        stops = np.array(self.MANE_TONES[coat])
        return np.stack([np.interp(tone, (0.0, 0.5, 1.0), stops[:, i]) for i in range(3)], 1)

    def paint_body(self, colour, p, normal, part, seed):
        coat = MALE_SEEDS.index(seed)
        locks = part == self.PARTS.index("mane")
        skin = part == self.PARTS.index("body")
        w = np.where(locks, 1.0, self.mane_weight(p) * skin)
        if coat == 2:
            w = np.where(locks, 1.0, w * 0.45)
        tone = self.mane_tone(p)
        f = self.flow_at(p)
        strand = kit.noise((p - f * (np.einsum("ij,ij->i", p, f) * 0.88)[:, None]) * 120.0, seed + 70)
        clump = kit.noise((p - f * (np.einsum("ij,ij->i", p, f) * 0.7)[:, None]) * 38.0, seed + 71)
        hair = self.mane_colour(coat, np.clip(tone + 0.10 * clump, 0, 1))
        hair = hair * (1.0 + 0.16 * strand + 0.09 * clump)[:, None]
        # the skin under the locks is as light as they are: far off it is all there is of the mane
        hair = np.where(skin[:, None], hair * (1 + 0.05 * kit.smooth(0.3, 0.9, w))[:, None], hair)
        return colour + (np.clip(hair, 0, 1) - colour) * np.clip(w, 0, 1)[:, None]

    def mane_height(self, h, p, normal, part, f):
        w = np.where(part == self.PARTS.index("mane"), 1.0, self.mane_weight(p) * (part == self.PARTS.index("body")))
        q = p - f * (np.einsum("ij,ij->i", p, f) * 0.90)[:, None]
        long = kit.noise(q * 120.0, 95) * 0.0014 + kit.noise(q * 260.0, 96) * 0.0006
        return h * (1 - 0.5 * w) + long * w

    # ---- measures --------------------------------------------------------------------------------

    def withers(self, v):
        """A lion is measured to the skin of his withers, not to the top of his mane."""
        return super().withers(v[self.sdf(v, super().masses()) < 0.012])

    def far_coarse(self, neck):
        return (neck[1], neck[3], neck[-2])

    def far_neck(self):
        """The mane far off: the outline it has near, a ruff round the face, then the face."""
        k, hk = self.k, self.hk
        out = [(*self.at(0, y, z)[1:], up * k, wide * k, lean) for y, z, up, wide, lean in (
            (0.20, 0.86, 0.11, 0.10, 0.5), (0.38, 0.79, 0.295, 0.225, 0.55), (0.61, 0.875, 0.265, 0.205, 0.45))]
        for s, d, up, wide, lean in ((-0.052, -0.025, 0.145, 0.140, 0.0), (0.014, -0.016, 0.098, 0.096, 0.4),
                                     (0.070, -0.008, 0.070, 0.060, 0.6), (0.130, -0.006, 0.056, 0.048, 0.6), (0.155, -0.006, 0.040, 0.036, 0.6)):
            p = self.h(s, d)
            out.append((p[1], p[2], up * hk, wide * hk, self.tilt * lean))
        return out

    def far_pieces(self, level):
        """The same, its outline made uneven."""
        pieces = super().far_pieces(level)
        if level == "far":
            v, f = pieces[1]  # the loft round the neck
            sides = 10
            rng = np.random.default_rng(3)
            for r in range(4):  # shoulders to the ruff
                row = v[r * sides:(r + 1) * sides]
                mid = row.mean(0)
                v[r * sides:(r + 1) * sides] = mid + (row - mid) * rng.uniform(0.92, 1.10, (sides, 1))
        return pieces


MALE_SEEDS = (31, 455, 1777)
SOURCES = ["lioness.py", "lion.py", "lion_coat.py", "lion_motion.py"]
lioness.build(globals(), Male(), "lion (male)", "lion", seeds=MALE_SEEDS,
              speeds={"walk": 1.2, "trot": 3.1, "run": 13.0, "stalk": 0.45},
              views={"scale": 0.73, "at": [0.0, 0.59, 0.02], "head": [0.0, 0.93, -0.83], "headside": [0.0, 0.93, -0.81],
                     "head_scale": 0.66, "seam": [0.0, 0.69, -0.18], "legs": [0.0, 0.30, -0.05], "sheet": [0.0, 0.58, 0.05]},
              measures={"shoulder_height": 1.00, "body_length": 1.79, "head_length": 0.38}, budget=30000)
LOW, SIT, SLEEP = lioness.LOW - 0.061, 0.305, lioness.SLEEP + 0.022  # his forearms are thick to lie on
RUMP = lioness.RUMP
PROP = 0.126  # asleep his shoulders rest on the mane, a little above the hips
JPEG_QUALITY, ROUGH_SHRINK = 82, lioness.ROUGH_SHRINK  # with his mane he must stay under 6 MB
STAGED = lioness.STAGED
APART = lioness.APART
PACK = lioness.PACK
MID_DROPS = lioness.MID_DROPS
SHORT = [0.0, 0.55, 1.0]  # how short each coat's mane is cut
morph = CAT.short
cards, card_strips, card_normals = CAT.cards, CAT.card_strips, CAT.card_normals
# the cards' triangles (32 each near, 8 farther) come out of what the rest of him is thinned to
TARGETS["near"] -= CARD_COUNT["near"][0] * 32
TARGETS["mid"] -= CARD_COUNT["mid"][0] * 8
