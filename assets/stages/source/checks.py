"""What the build refuses: more triangles or materials than the budget, faces turned inside out and
parts that touch nothing that stands on the ground."""
from mathutils import Vector
from mathutils.bvhtree import BVHTree

BUDGET = (22000, 6000, 500)  # near, middle, far
MATERIALS = {"atlas", "glass", "lit"}  # the paving, the fourth, is made by the game
REACH = 0.012  # m two parts may stand apart and still count as joined


def _samples(piece):
    """Its corners, and points along its edges and faces, so that a long beam is found mid-span."""
    out = list(piece.verts)
    for ids, _, _, _ in piece.faces:
        pts = [piece.verts[i] for i in ids]
        out.append(sum(pts, Vector()) / len(pts))
        for a, b in zip(pts, pts[1:] + pts[:1]):
            steps = min(60, int((b - a).length / 0.04))
            out += [a.lerp(b, k / steps) for k in range(1, steps)]
    return out


def floating(model):
    pieces = [p for p in model.pieces if p.faces]
    trees = [BVHTree.FromPolygons(p.verts, [f[0] for f in p.faces]) for p in pieces]
    lows = [Vector([min(v[i] for v in p.verts) - REACH for i in range(3)]) for p in pieces]
    highs = [Vector([max(v[i] for v in p.verts) + REACH for i in range(3)]) for p in pieces]
    samples = {}

    def touch(i, j):
        if trees[i].overlap(trees[j]):
            return True
        for a, b in ((i, j), (j, i)):
            if a not in samples:
                samples[a] = _samples(pieces[a])
            for v in samples[a]:
                if all(lows[b][k] <= v[k] <= highs[b][k] for k in range(3)) and trees[b].find_nearest(v, REACH)[0]:
                    return True
        return False

    seen = [p.name in ("footing",) or min(v.y for v in p.verts) < 0.02 for p in pieces]
    queue = [i for i, s in enumerate(seen) if s]
    while queue:
        i = queue.pop()
        for j in range(len(pieces)):
            if seen[j] or any(lows[i][k] > highs[j][k] or lows[j][k] > highs[i][k] for k in range(3)):
                continue
            if touch(i, j):
                seen[j] = True
                queue.append(j)
    return ["%s at %s" % (p.name, tuple(round(a, 2) for a in sum(p.verts, Vector()) / len(p.verts)))
            for p, s in zip(pieces, seen) if not s]


def inside_out(model):
    return ["%s at %s" % (p.name, tuple(round(a, 2) for a in p.verts[0]))
            for p in model.pieces if p.closed and p.volume() <= 0]


def run(name, models):
    bad = []
    for lod, model in enumerate(models):
        tris = model.triangles()
        if lod == 0:
            by = {}
            for p in model.pieces:
                by[p.name] = by.get(p.name, 0) + sum(len(f[0]) - 2 for f in p.faces)
            print("CHECK", name, sorted(by.items(), key=lambda a: -a[1])[:18])
        print("CHECK %s lod %d: %d triangles (at most %d), materials %s" % (name, lod, tris, BUDGET[lod], model.materials()))
        if tris > BUDGET[lod]:
            bad.append("lod %d: %d triangles" % (lod, tris))
        if set(model.materials()) - MATERIALS:
            bad.append("lod %d: materials %s" % (lod, model.materials()))
        bad += ["lod %d inside out: %s" % (lod, b) for b in inside_out(model)]
    bad += ["floating: %s" % b for b in floating(models[0])]
    for line in bad[:40]:
        print("CHECK FAIL", name, line)
    return bad
