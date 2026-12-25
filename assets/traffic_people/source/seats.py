"""Where people sit in each vehicle, taken from the vehicle sources themselves: each is built once in
memory and the seats it puts in are written down, with the room above them.

    blender --background --factory-startup --python assets/traffic_people/source/seats.py

writes assets/traffic_people/seats.json: kind -> [[x, y, z, what, room]] in the vehicle's space, what
being "wheel", "bars", "front" (beside the driver, belted) or "seat" ("hold" where there is a seat in
front to hold on to)."""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
VEHICLES = os.path.join(HERE, "..", "..", "vehicles", "source")
sys.dont_write_bytecode = True

from mathutils import Vector  # noqa: E402
from mathutils.bvhtree import BVHTree  # noqa: E402

# the vehicle builder without its last line, which builds them all
source = open(os.path.join(VEHICLES, "build.py"), encoding="utf-8").read().rstrip()
assert source.endswith("main()")
builder = {"__file__": os.path.join(VEHICLES, "build.py"), "__name__": "vehicles"}
sys.path.insert(0, VEHICLES)
exec(compile(source[:-len("main()")], "build.py", "exec"), builder)
parts, modern = builder["parts"], builder["modern"]

found = []


def person(m, seat, seed, hands=None, lean=0.02):
    what = "seat"
    if hands:
        what = "wheel" if abs(hands[0][0] - seat[0]) < 0.2 else "bars"
    found.append([float(seat[0]), float(seat[1]), float(seat[2]), what])


def seat(m, at, width=0.46, back=0.55):
    if width < 0.8:  # a bench has its own sitters
        found.append([float(at[0]), float(at[1]), float(at[2]), "seat"])


parts.person, parts.seat = person, seat

# A modern cabin with many seats draws only their backs: the seats are taken from its own list.
cars = sys.modules["modern_cars"]
drawn = cars.interior


def interior(m, b, c):
    drawn(m, b, c)
    found.extend([float(x), float(y), float(z), "seat"] for x, y, z, kind, _ in c["people"][1:])


cars.interior = interior


def room(tree, at):
    """From the seat point to what is over the head."""
    best = 2.0
    for dz in (-0.05, 0.05):
        hit, _, _, dist = tree.ray_cast(Vector((at[0], at[1] + 0.45, at[2] + dz)), Vector((0, 1, 0)), 1.5)
        if hit is not None:
            best = min(best, dist + 0.45)
    return best


def main():
    out = {}
    for kind, (make, meta) in builder["VEHICLES"].items():
        builder["kit"].SHARED = make.__module__.startswith("modern_")
        found.clear()
        mesh = make(0)
        if not found:
            continue
        fit = builder["overhang_fit"](mesh, meta)
        tree = BVHTree.FromPolygons(mesh.verts, [f[0] for f in mesh.faces])
        seats = []
        # a sitter and the seat under him are one; who is sitting says what it is
        for x, y, z, what in sorted(found, key=lambda s: s[3] == "seat"):
            if any(abs(x - s[0]) < 0.25 and abs(z - s[2]) < 0.3 and abs(y - s[1]) < 0.3 for s in seats):
                continue
            seats.append([x, y, z, what, room(tree, (x, y, z))])
        driver = next((s for s in seats if s[3] in ("wheel", "bars")), None)
        for s in seats:
            if s[3] != "seat" or driver is None:
                continue
            if driver[3] == "wheel" and abs(s[2] - driver[2]) < 0.3:
                s[3] = "front"
            elif any(o is not s and o[3] != "bars" and abs(o[0] - s[0]) < 0.3 and 0.6 < s[2] - o[2] < 0.95 for o in seats):
                s[3] = "hold"
        out[kind] = [[round(s[0], 3), round(s[1], 3), round(fit(s[2]), 3), s[3], round(s[4], 3)] for s in seats]
        print("SEATS %-16s %s" % (kind, " ".join("%s:%.2f" % (s[3][0], s[4]) for s in out[kind])))
    with open(os.path.join(os.path.dirname(HERE), "seats.json"), "w", newline="\n") as handle:
        json.dump(out, handle, sort_keys=True)


main()
