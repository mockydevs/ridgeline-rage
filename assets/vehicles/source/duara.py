"""Close player bodies only. Run blender -b --factory-startup -P assets/vehicles/source/duara.py."""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.dont_write_bytecode = True

import export
import hero_door
import kit
import pickup
import saloon

OUT = os.path.join(os.path.dirname(HERE), "hero")


def make(name):
    return hero_door.build(name, dict((pickup if name == "pickup" else saloon).__dict__[name.upper()]))


if __name__ == "__main__":
    kit.SHARED = True
    os.makedirs(OUT, exist_ok=True)
    export.ATLAS, export.ORM = "../vehicle_atlas.webp", "../vehicle_orm.webp"
    for name in ["saloon", "pickup"]:
        source = pickup if name == "pickup" else saloon
        export.clear()
        mesh, leaf, hinge, handle, cut = make(name)
        if name == "pickup":
            pickup.neutral(mesh)
            pickup.neutral(leaf)
        hero_door.objects(mesh, leaf, hinge, handle, cut, source.shader())
        # the lamps' clear covers, a node of their own: the game gives them their glass
        export.to_object("Covers", source.covers_mesh(kit.Mesh))
        for label, gaps in zip(("Gaps", "Gaps_Door"), source.GAPS):
            export.to_object(label, gaps)
        for label, far in zip(("Body_LOD1", "Body_LOD2"), source.far_levels(kit.Mesh)):
            if name == "pickup":
                pickup.neutral(far)
            export.to_object(label, far)
            print("DUARA", name, label, far.triangles())
        export.write(os.path.join(OUT, name + ".glb"))
        for axis, label in ((-1, "front"), (1, "rear")):
            points = [mesh.verts[i] for f in mesh.faces for i in f[0]]
            y = source.__dict__[name.upper()]["plate_" + label]
            zs = [p.z for p in points if abs(abs(p.x) - 0.26) < 1e-3 and abs(abs(p.y - y) - 0.065) < 1e-3]
            print("DUARA", name, label, "plate", sorted({round(z, 4) for z in zs}))
        print("DUARA", name, mesh.triangles(), "door", leaf.triangles())
