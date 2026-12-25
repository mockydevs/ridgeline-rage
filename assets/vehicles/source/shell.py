"""A vehicle body lofted from cross-sections along its length.

The right half of a section has 14 points, bottom centre to top centre. Segment k joins point k and
k+1: 0-2 underside, 3-5 the side below the waist, 6 the window sill, 7-8 side glass, 9-10 the roof
edge (and screen pillars), 11-12 the roof or bonnet.
"""
import math

from kit import Mesh, V, paint, sw, table

SIDE_GLASS = (7, 8)
TOP = (11, 12)


class Shell:
    def __init__(self, z0, z1, top, belt, sill, width, roof_width, arches=(), top_round=0.11,
                 side_round=0.10, crown=0.035, end_round=(0.13, 0.11), bow=(0.07, 0.04), tumble=0.05):
        self.z0, self.z1 = z0, z1
        self.top, self.belt, self.sill, self.width, self.roof_width = top, belt, sill, width, roof_width
        self.arches = arches  # (axle z, axle height, arch radius)
        self.top_round, self.side_round, self.crown = top_round, side_round, crown
        self.end_round, self.bow, self.tumble = end_round, bow, tumble

    def arch(self, z):
        y = -1.0
        for az, ay, r in self.arches:
            if abs(z - az) < r:
                y = max(y, ay + math.sqrt(r * r - (z - az) ** 2))
        return y

    def section(self, z, arches=True):
        top, belt, sill = table(self.top, z), table(self.belt, z), table(self.sill, z)
        w, wt = table(self.width, z), table(self.roof_width, z)
        belt = min(belt, top - 0.015)
        rb = self.side_round
        r = min(self.top_round, max((top - belt) * 0.55, 0.012))
        wb = max(w - self.tumble, wt)
        side_top = max(top - r, belt + 0.012)
        mid = (sill + rb + belt) * 0.5
        crown = self.crown
        pts = [(0.0, sill), (w - rb, sill), (w - rb * 0.3, sill + rb * 0.3), (w - 0.008, sill + rb),
               (w, mid), (w - 0.008, belt - 0.07), (w - 0.028, belt - 0.005), (wb, belt + 0.012),
               (wb + (wt - wb) * 0.5 + 0.008, belt + 0.012 + (side_top - belt - 0.012) * 0.55), (wt, side_top),
               (wt - r * 0.3, top - r * 0.28), (wt - r, top), (wt * 0.5, top + crown * 0.75), (0.0, top + crown)]
        floor = self.arch(z) if arches else -1.0
        pts = [[x, max(y, floor) if i < 7 else y] for i, (x, y) in enumerate(pts)]
        # round off the two ends
        d0, d1 = z - self.z0, self.z1 - z
        d, rr = (d0, self.end_round[0]) if d0 < d1 else (d1, self.end_round[1])
        if d < rr:
            inset = rr - math.sqrt(max(0.0, rr * rr - (rr - d) ** 2))
            ymid = (sill + top) * 0.5
            hh = max((top - sill) * 0.5, 0.05)
            for p in pts:
                p[0] *= max(0.0, w - inset) / w
                p[1] = ymid + (p[1] - ymid) * (1.0 - inset * 0.6 / hh)
        return pts

    def stations(self, breaks, step, arch_samples):
        zs = {self.z0, self.z1}
        for rows in (self.top, self.belt, self.sill, self.width, self.roof_width):
            if not isinstance(rows, (int, float)):
                zs.update(z for z, _ in rows)
        zs.update(breaks)
        for az, _, r in self.arches:
            for i in range(arch_samples + 1):
                zs.add(az - r * math.cos(math.pi * i / arch_samples))
        for end, rr, sign in ((self.z0, self.end_round[0], 1), (self.z1, self.end_round[1], -1)):
            for t in ((0.06, 0.3, 0.65, 1.0) if step < 0.5 else (0.5,)):
                zs.add(end + sign * rr * t)
        zs = sorted(z for z in zs if self.z0 - 1e-6 <= z <= self.z1 + 1e-6)
        out = [zs[0]]
        for z in zs[1:]:
            gap = z - out[-1]
            if gap < 0.004:
                continue
            n = max(1, int(math.ceil(gap / step)))
            a = out[-1]
            out += [a + gap * (i + 1) / n for i in range(n)]
        return out

    def x_at(self, z, y):
        """The half width of the skin at height y."""
        pts = self.section(z, False)
        for i in range(1, len(pts) - 1):
            a, b = pts[i], pts[i + 1]
            if a[1] <= y <= b[1] and b[1] > a[1]:
                return a[0] + (b[0] - a[0]) * (y - a[1]) / (b[1] - a[1])
        return table(self.width, z)

    def end_z(self, front, x, y):
        """z of the front or back face at (x, y)."""
        z = self.z0 if front else self.z1
        half = max(self.x_at(z, y), 0.05)
        bow = self.bow[0 if front else 1] * max(0.0, 1.0 - (x / half) ** 2)
        return z - bow if front else z + bow

    def skin_z(self, front, y):
        """The outermost z at which the roof or nose reaches height y."""
        z, step = (self.z0, 0.02) if front else (self.z1, -0.02)
        for _ in range(200):
            if self.section(z)[13][1] >= y:
                break
            z += step
        return z

    def point(self, z, k, side, out=0.0):
        """A point on the skin: fractional section index k, side +1 right / -1 left, lifted by out."""
        pts = self.section(z)
        i = max(0, min(int(k), len(pts) - 2))
        f = k - i
        a, b = pts[i], pts[i + 1]
        x, y = a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f
        tx, ty = b[0] - a[0], b[1] - a[1]
        length = math.hypot(tx, ty) or 1.0
        nx, ny = ty / length, -tx / length
        return V(side * (x + nx * out), y + ny * out, z)

    def build(self, mesh, style, breaks=(), step=0.2, arch_samples=12, keys=None, columns=(-1, -0.72, -0.38, 0, 0.38, 0.72, 1), caps=True):
        """style(z, segment, side) -> (material, texture); side 0 is the end faces ('front'/'back')."""
        zs = self.stations(breaks, step, arch_samples) if arch_samples else sorted(set(breaks) | {self.z0, self.z1})
        keys = keys or list(range(14))
        rings = [self.section(z) for z in zs]
        for side in (1, -1):
            ids = [[mesh.v(V(side * ring[k][0], ring[k][1], z)) for k in keys] for ring, z in zip(rings, zs)]
            for i in range(len(zs) - 1):
                zm = (zs[i] + zs[i + 1]) * 0.5
                for j in range(len(keys) - 1):
                    k = keys[j]
                    # with a coarse section a face takes the look of the segment at its middle
                    probe = (keys[j] + keys[j + 1] - 1) // 2
                    mat, tex = style(zm, probe, side)
                    f = [ids[i][j], ids[i][j + 1], ids[i + 1][j + 1], ids[i + 1][j]]
                    mesh.face(f if side > 0 else f[::-1], mat, tex)
        if not caps:
            return
        for end, z, ring in (("front", self.z0, rings[0]), ("back", self.z1, rings[-1])):
            front = end == "front"
            bow = self.bow[0 if front else 1]
            sign = -1 if front else 1
            grid = [[mesh.v(V(f * ring[k][0], ring[k][1], z + sign * bow * (1 - f * f))) for f in columns] for k in keys]
            for j in range(len(keys) - 1):
                probe = (keys[j] + keys[j + 1] - 1) // 2
                mat, tex = style(end, probe, 0)
                for i in range(len(columns) - 1):
                    f = [grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]]
                    mesh.face(f[::-1] if front else f, mat, tex)

    # ------------------------------------------------------------ things laid on the skin

    def line_along(self, mesh, k, z0, z1, width, mat, tex, sides=(1, -1), out=0.004, step=0.2):
        n = max(1, int((z1 - z0) / step))
        for side in sides:
            rows = []
            for i in range(n + 1):
                z = z0 + (z1 - z0) * i / n
                p = self.point(z, k, side, out)
                up = (self.point(z, min(k + 0.3, 13), side, out) - self.point(z, max(k - 0.3, 0), side, out))
                up.normalize()
                rows.append((mesh.v(p - up * width * 0.5), mesh.v(p + up * width * 0.5)))
            for a, b in zip(rows, rows[1:]):
                mesh.face([a[0], a[1], b[1], b[0]], mat, tex, out=V(side, 0.3, 0))

    def line_up(self, mesh, z, k0, k1, width, mat, tex, sides=(1, -1), out=0.004, slant=0.0):
        """A strip running up the section; slant moves z per unit of k."""
        ks = [k0] + [k for k in range(int(k0) + 1, int(math.ceil(k1))) if k0 < k < k1] + [k1]
        for side in sides:
            rows = []
            for k in ks:
                zz = z + slant * (k - k0)
                a = self.point(zz - width * 0.5, k, side, out)
                b = self.point(zz + width * 0.5, k, side, out)
                rows.append((mesh.v(a), mesh.v(b)))
            for a, b in zip(rows, rows[1:]):
                mesh.face([a[0], a[1], b[1], b[0]], mat, tex, out=V(side, 0.3, 0))

    def inner(self, mesh, z0, z1, mat="trim", gap=0.035, step=0.35, ceiling=True, plain=None):
        """The dark inside of the cab: floor, walls to the waist, roof lining and both bulkheads."""
        n = max(2, int((z1 - z0) / step))
        zs = [z0 + (z1 - z0) * i / n for i in range(n + 1)]
        low, high, wall = [0, 1, 3, 6], [9, 11, 13], [6, 9]
        interior = sw("interior")
        for side in (1, -1):
            # `plain`: the roof lining and, seen only from across the cabin, walls beside the windows
            for keys in ([low, high] if ceiling else [low]) + ([wall] if plain else []):
                rows = []
                for z in zs:
                    pts = self.section(z)
                    floor = self.arch(z)
                    row = []
                    for k in keys:
                        x, y = max(0.0, pts[k][0] - gap), pts[k][1]
                        y = y - gap if k >= 9 else max(y + (gap if k < 2 else 0.0), floor + gap)
                        row.append(mesh.v(V(side * x, y, z)))
                    rows.append(row)
                for a, b in zip(rows, rows[1:]):
                    for j in range(len(keys) - 1):
                        f = [a[j], b[j], b[j + 1], a[j + 1]]
                        mesh.face(f if side > 0 else f[::-1], mat, interior if keys is low else sw(plain or "interior"))
        for z, facing in ((z0, 1), (z1, -1)):
            pts = self.section(z)
            sill = max(pts[0][1], self.arch(z)) + gap
            belt = pts[6][1] - 0.01
            x = pts[6][0] - gap
            mesh.quad(V(-x, sill, z), V(x, sill, z), V(x, belt, z), V(-x, belt, z), mat, interior, out=V(0, 0, facing))
            if plain and facing < 0:
                # and above it to the top of the lining, seen from the front only
                up = [(max(0.0, pts[k][0] - gap), pts[k][1] - gap) for k in (9, 11, 13)]
                ring = [(x, belt)] + up + [(-px, py) for px, py in reversed(up) if px > 0.01] + [(-x, belt)]
                mesh.face([mesh.v(V(px, py, z)) for px, py in ring], mat, sw(plain), out=V(0, 0, facing))
