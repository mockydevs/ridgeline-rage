"""Builds the road vehicles: the shared atlas, one .glb per vehicle and vehicles.json.

    blender --background --factory-startup --python assets/vehicles/source/build.py
    blender ... --python assets/vehicles/source/build.py -- saloon matatu    (only these)
"""
import importlib
import json
import os
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.dont_write_bytecode = True

import atlas  # noqa: E402
import export  # noqa: E402
import kit  # noqa: E402
import modern  # noqa: E402
import parts  # noqa: E402
from kit import Mesh, V  # noqa: E402

OUT = os.path.dirname(HERE)

VEHICLES = {}
for name in ("cars", "vans", "goods", "modern_trucks", "modern_cars", "modern_buses"):
    if os.path.exists(os.path.join(HERE, name + ".py")):
        VEHICLES.update(importlib.import_module(name).VEHICLES)

def remap(mesh, lod, main):
    """Far levels share fewer materials; their looks already come from the texture."""
    keep = {1: (main, "light_brake"), 2: (main,)}.get(lod)
    if keep is None:
        return
    other = "trim" if lod == 1 else main
    # a trailer's far level is its load, which is never tinted
    mesh.faces = [(i, m if m in keep and (lod == 1 or m == main) else other, uv) for i, m, uv in mesh.faces]


def overhang_fit(mesh, meta):
    """A function of z that draws the ends in until the near level is exactly as long as the vehicle.

    Bumpers, lamps and plates stand off the body shells; only what lies beyond the wheel arches moves.
    """
    zs = [p.z for p in mesh.verts]
    reach = meta["wheel_radius"] + 0.09
    front, rear = meta["axles"][0] - reach, meta["axles"][-1] + reach
    low, high = min(zs), max(zs)
    excess = (high - low) - meta["length"]
    a, b = front - low, high - rear
    if "empties" in meta and excess < 0.05 or a <= 0 or b <= 0:
        return lambda z: z
    k = 1.0 - excess / (a + b)
    return lambda z: front + (z - front) * k if z < front else (rear + (z - rear) * k if z > rear else z)


# The sitters are no longer part of the models: the game seats real people (assets/traffic_people).
# These two keep theirs until their people are nodes of their own, which the game hides.
SITTER = parts.person
KEEP_SITTERS = ("saloon_new", "pickup_new")


def build(kind):
    make, meta = VEHICLES[kind]
    parts.person = SITTER if kind in KEEP_SITTERS else lambda *args, **kwargs: None
    kit.SHARED = make.__module__.startswith("modern_")
    export.clear()
    main = meta.get("main", "paint")
    triangles = []
    for lod, name in enumerate(("Body", "Body_LOD1", "Body_LOD2")):
        mesh = make(lod)
        if lod == 2:
            for w in meta["wheels"]:
                parts.far_wheel(mesh, (w["x"], w["r"], w["z"]), w["r"], w["width"] * (2.1 if w.get("dual") else 1.0),
                                1 if w["x"] >= 0 else -1, main)
        remap(mesh, lod, main)
        if lod == 0:
            fit = overhang_fit(mesh, meta)
        for p in mesh.verts:
            p.z = fit(p.z)
        export.to_object(name, mesh)
        for apart, extra in getattr(mesh, "extra", {}).items():
            for p in extra.verts:
                p.z = fit(p.z)
            export.to_object(apart, extra)
        triangles.append(mesh.triangles())
    wheel_triangles = 0
    wheel_data = {}
    for w in meta["wheels"]:
        # divisible by four, with a tread block at the very bottom
        segments = 16 if w["r"] < 0.25 else (24 if w["r"] < 0.4 else 32)
        side = 1 if w["x"] >= 0 else -1
        if "style" in w:
            mesh = modern.wheel(w["r"], w["width"], w["rim"], side, w["style"], w.get("dual", False))
        else:
            mesh = parts.wheel(w["r"], w["width"], w["rim"], side, segments, w.get("dual", False))
        wheel_triangles += mesh.triangles()
        # Multiple axles share geometry. Keep one transform per wheel for suspension and spin.
        key = (side, w["r"], w["width"], w["rim"], w.get("style"), w.get("dual", False))
        obj = export.to_object(w["name"], mesh, offset=(0, 0, 0))
        obj.data = wheel_data.setdefault(key, obj.data)
        obj.location = (w["x"], -w["z"], w["r"])
    for name, at in meta.get("empties", {}).items():
        export.empty(name, at)
    meta["headlights"] = [[p[0], p[1], round(fit(p[2]), 3)] for p in meta["headlights"]]
    if meta["exhaust"]:
        meta["exhaust"] = [meta["exhaust"][0], meta["exhaust"][1], round(fit(meta["exhaust"][2]), 3)]
    export.write(os.path.join(OUT, kind + ".glb"), meta.get("glass", 0.66))
    print("BUILT %s body %s wheels %d" % (kind, triangles, wheel_triangles))


def main():
    start = time.time()
    wanted = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    colour, orm = atlas.paint()
    export.save_webp(os.path.join(OUT, export.ATLAS), colour, 2048)
    export.save_webp(os.path.join(OUT, export.ORM), orm, 1024)
    for kind in VEHICLES:
        if not wanted or kind in wanted:
            build(kind)
    path = os.path.join(OUT, "vehicles.json")
    info = {}
    if wanted and os.path.exists(path):
        with open(path) as handle:
            info = json.load(handle)
    for kind, (_, meta) in VEHICLES.items():
        if wanted and kind not in wanted:
            continue
        info[kind] = {key: meta[key] for key in ("length", "width", "height", "wheelbase", "track", "wheel_radius", "mass",
                                                 "axles", "headlights", "exhaust")}
        if "empties" in meta:
            for name, at in meta["empties"].items():
                info[kind][name.lower()] = list(at)
    with open(path, "w", newline="\n") as handle:
        json.dump(info, handle, indent=1)
    print("total %.1fs" % (time.time() - start))


main()
