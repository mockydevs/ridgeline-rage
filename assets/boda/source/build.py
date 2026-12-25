"""Builds everything the boda bodas are drawn with, from nothing but the code here and the project's
own body meshes (assets/rider/human_*.npz):

    blender --background --factory-startup --python assets/boda/source/build.py

writes assets/boda/boda_parts.glb, the three atlas images and boda.json (what was built, from which
sources, and where hands and feet belong). Add "-- bikes" for the motorcycles alone while modelling.
"""
import hashlib
import json
import os
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.dont_write_bytecode = True

import atlas  # noqa: E402
import bikes  # noqa: E402
import export  # noqa: E402
import extras  # noqa: E402
import folk  # noqa: E402
import kit  # noqa: E402
import people  # noqa: E402

OUT = os.path.dirname(HERE)
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
NOWHERE = Vector((0, 0, 0))


def md5(path):
    with open(path, "rb") as handle:
        return hashlib.md5(handle.read().replace(b"\r\n", b"\n") if path.endswith(".py") else handle.read()).hexdigest()


def main():
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj)
    colour, normal, orm = atlas.paint()
    export.save_image(os.path.join(OUT, "boda_colour.webp"), colour, False)
    export.save_image(os.path.join(OUT, "boda_normal.png"), normal, True)
    export.save_image(os.path.join(OUT, "boda_orm.webp"), orm, True)
    made = {}
    info = {"parts": made, "plates": atlas.PLATES, "sayings": atlas.SAYINGS,
            "plate_shift": [atlas.plate_shift(i) for i in range(atlas.PLATES)], "saying_shift": 72 / atlas.SIZE,
            "seat": list(bikes.SEAT_AT), "pillion": list(bikes.PILLION_AT), "grip": list(bikes.GRIP),
            "peg": list(bikes.PEG), "pillion_peg": list(bikes.PILLION_PEG),
            "axles": {k: [list(bikes.AXLE_F[k]), list(bikes.AXLE_R[k])] for k in "abc"}}

    def keep(name, obj):
        made[name] = export.triangles(obj)

    for kind in "abc":
        axles = (bikes.AXLE_F[kind].z, bikes.AXLE_R[kind].z)
        for lod in (0, 1):
            body = bikes.body(kind, lod)
            seat = kit.Part(lod)
            bikes.seat(seat, kind)
            front, rear = bikes.wheel(kind, True, lod), bikes.wheel(kind, False, lod)
            body = kit.cull(body, [seat])
            front, rear = kit.cull(front), kit.cull(rear)
            tree = export.occluder([(body, NOWHERE), (seat, NOWHERE), (front, bikes.AXLE_F[kind]),
                                    (rear, bikes.AXLE_R[kind])]) if lod == 0 else None
            dust = (lambda p: export.bike_dust(p, axles))
            # what turns with the handlebars is apart, so that a parked bike can stand on lock
            for name, marks in (("front", FRONT), ("cables", ("cables",))):
                label = "%s_%s_%d" % (name, kind, lod)
                keep(label, export.to_object(label, kit.take(body, marks), tree, dust))
            keep("bike_%s_%d" % (kind, lod), export.to_object("bike_%s_%d" % (kind, lod), body, tree, dust))
            keep("seat_%s_%d" % (kind, lod), export.to_object("seat_%s_%d" % (kind, lod), seat, tree, dust))
            for name, wheel, at in (("wheelf", front, bikes.AXLE_F[kind]), ("wheelr", rear, bikes.AXLE_R[kind])):
                label = "%s_%s_%d" % (name, kind, lod)
                if lod == 0:
                    keep(label, export.to_object(label, wheel, tree, export.wheel_dust, at=Vector((0, 0, 0))))
                else:  # further off the wheels are part of the body and do not turn
                    moved = kit.Part(lod)
                    moved.extend(wheel, __import__("mathutils").Matrix.Translation(at))
                    keep(label, export.to_object(label, moved))
    guard = kit.Part(0)
    bikes.leg_guard(guard)
    kit.cull(guard)
    keep("guard_0", export.to_object("guard_0", guard, None, lambda p: export.bike_dust(p, (-0.64, 0.64))))
    guard = kit.Part(1)
    bikes.leg_guard(guard)
    keep("guard_1", export.to_object("guard_1", guard))

    for lod in (0, 1):
        stand = kit.Part(lod)
        bikes.side_stand(stand)
        keep("stand_%d" % lod, export.to_object("stand_%d" % lod, stand, None, lambda p: export.bike_dust(p, (-0.64, 0.64))))

    if "bikes" not in ARGS:
        build_rest(keep, info)

    export.write_glb(os.path.join(OUT, "boda_parts.glb"))
    if "bikes" not in ARGS:
        build_riders(keep, info)
    sources = [os.path.join(HERE, f) for f in sorted(os.listdir(HERE)) if f.endswith(".py")]
    sources += folk.sources()
    root = os.path.dirname(os.path.dirname(OUT))
    info["sources"] = {os.path.relpath(p, root).replace("\\", "/"): md5(p) for p in sources}
    info["outputs"] = {f: md5(os.path.join(OUT, f)) for f in
                       ("boda_parts.glb", "boda_riders.glb", "boda_colour.webp", "boda_normal.png", "boda_orm.webp",
                        "boda_people.webp", "boda_people_normal.png")}
    with open(os.path.join(OUT, "boda.json"), "w", newline="\n") as handle:
        json.dump(info, handle, indent=1, sort_keys=True)
    for name in sorted(made):
        print("PART %-16s %6d" % (name, made[name]))


FRONT = ("fork", "handlebar", "instruments", "mirrors", "headlamp", "front_guard", "front_stays", "front_indicators")


def build_rest(keep, info):
    """Covers, what riders add, loads and everything seen far off."""
    axles = (-0.644, 0.644)
    dusty = lambda p: export.bike_dust(p, axles)
    base = kit.Part(0)
    base.extend(bikes.body("a", 0))
    bikes.seat(base, "a")
    around = export.occluder([(base, NOWHERE)])
    for lod in (0, 1):
        for kind in "abc":
            keep("cover_%s_%d" % (kind, lod), export.to_object("cover_%s_%d" % (kind, lod), extras.cover(kind, lod), around))
        for name in ("muffs", "phone", "tape", "canopy"):
            label = "%s_%d" % (name, lod)
            keep(label, export.to_object(label, getattr(extras, name)(lod)))
        for name in extras.LOADS:
            part = extras.load(name, lod)
            label = "load_%s_%d" % (name, lod)
            kit.cull(part)
            tree = export.occluder([(part, NOWHERE), (base, NOWHERE)]) if lod == 0 else None
            keep(label, export.to_object(label, part, tree, dusty))
    for kind in "abc":
        keep("far_bike_%s" % kind, export.to_object("far_bike_%s" % kind, extras.far_bike(kind)))
    keep("far_canopy", export.to_object("far_canopy", extras.far_canopy()))
    for name in extras.LOADS:
        keep("far_load_%s" % name, export.to_object("far_load_%s" % name, extras.far_load(name)))


def build_riders(keep, info):
    """The people, in a file of their own with the picture atlas they are drawn with."""
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj)
    colour, normal = folk.paint()
    export.save_image(os.path.join(OUT, "boda_people.webp"), colour, False)
    export.save_image(os.path.join(OUT, "boda_people_normal.png"), normal, True)
    base = kit.Part(0)
    base.extend(bikes.body("a", 0))
    bikes.seat(base, "a")
    feet = export.feet_dust
    info["hair_passengers"] = [i for i, spec in enumerate(people.PASSENGERS) if spec["head"] == "hair"]
    anchors = info["anchors"] = {}
    for prefix, specs, passenger, poses in (("d", people.DRIVERS, False, ("ride", "wait", "sat")),
                                            ("p", people.PASSENGERS, True, ("pillion", "sat"))):
        for i, spec in enumerate(specs):
            for pose in poses:
                anchors["%s%d_%s" % (prefix, i, pose)] = {k: [list(v) for v in found]
                                                          for k, found in people.anchors(spec, pose).items()}
                for lod in (0, 1):
                    part = people.figure(spec, passenger, pose, lod)
                    label = "%s%d_%s_%d" % (prefix, i, pose, lod)
                    tree = None
                    if lod == 0:
                        tree = export.occluder([(part, NOWHERE)] + ([] if pose == "sat" else [(base, NOWHERE)]))
                    keep(label, export.to_object(label, part, tree, feet, strength=0.55, reach=0.12, sharp=100))
        for pose in poses:
            label = "far_%s_%s" % (prefix, pose)
            keep(label, export.to_object(label, people.far_figure(specs[0], passenger, pose)))
            if passenger:  # one with her hair out, far off as close up
                bare = next(spec for spec in specs if spec["head"] == "hair" and spec["hold"] == "driver")
                label = "far_ph_%s" % pose
                keep(label, export.to_object(label, people.far_figure(bare, passenger, pose)))

    export.write_glb(os.path.join(OUT, "boda_riders.glb"))


main()
