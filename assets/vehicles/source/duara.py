"""Close player bodies only. Run blender -b --factory-startup -P assets/vehicles/source/duara.py."""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.dont_write_bytecode = True

import export
import hero_door
import kit
import modern
import modern_cars as cars
import saloon
from kit import V
from modern import look

OUT = os.path.join(os.path.dirname(HERE), "hero")


def projector(m, b, x, y, radius):
    # Concentric barrel, bright chamfer, smoked annulus and a convex optical centre.
    for side in [-1, 1]:
        p, n = b.hit("front", x, y, side)
        n = (n + V(0, 0, -2)).normalized()
        across = V(0, 1, 0).cross(n).normalized()
        up = n.cross(across)
        center = p + n * 0.013
        axis = [math.cos(t*math.pi/12)*across + math.sin(t*math.pi/12)*up for t in range(24)]
        prev = None
        for r, z, tag in [(1, -0.015, None), (1, .012, "gunmetal"), (.92, .016, "alloy"),
                          (.79, .015, "gunmetal"), (.72, .006, "chrome"), (.57, .009, "gloss"),
                          (.47, .015, "tint"), (.27, .020, "gunmetal"), (.10, .021, "light_front")]:
            ring = [center + n*z + d*(r*radius) for d in axis]
            if prev:
                for i in range(24):
                    m.quad(prev[i-1], prev[i], ring[i], ring[i-1], *look(tag), out=n if r < 1 else axis[i])
            prev = ring
        m.face([m.v(p) for p in prev], *look("light_front"), out=n)


def headlamps(m, b, pickup):
    y = .972 if pickup else .645
    x = .486 if pickup else .340
    edge = .781 if pickup else .722
    # Deep dark pocket framed by a body-coloured hood lip and a thin machined inner edge.
    top = [(x, y+.071), (edge, y+.099)]
    bottom = [(x+.015, y-.066), (edge-.009, y-.047)]
    b.band("front", top, bottom, "gloss", .006)
    outline = top + bottom[::-1] + [top[0]]
    b.line("front", outline, .013, "gunmetal", .015)
    b.line("front", top, .006, "alloy", .023)
    b.line("front", [(x+.016, y+.053), (edge-.013, y+.078)], .009, "drl", .018)
    projector(m, b, x+.085, y-.002, .051)
    projector(m, b, x+.197, y+.009, .043)
    for k in range(3):
        u = edge-.047+k*.013
        b.line("front", [(u, y+.044), (u-.007, y-.017)], .008, "turn", .019)
    # Creases separate the hood pressing from the fenders.
    z = -2.28 if pickup else -2.10
    b.line("top", [(.648, z), (.701, -1.74), (.757, -1.19)], .006, "gloss", .004)
    b.ridge("top", [(.37, z), (.48, -1.72), (.62, -1.22)], .021, .007, "paint")
    b.line("side", [(z-.06, y-.101), (z+.055, y-.152), (z+.078, y-.292)], .004)
    b.line("side", [(-.92, y+.175), (.23, y+.192), (.54, y+.2)], .009, "paint", .007)


def nose(m, b, pickup):
    headlamps(m, b, pickup)
    width, high, low = (.458, 1.065, .716) if pickup else (.31, .712, .553)
    upper = [(-width, high), (width, high)]
    lower = [(-width+.04, low), (width-.04, low)]
    cars.intake(b, "front", upper, lower, 2)
    b.ridge("front", upper + lower[::-1] + [upper[0]], .022, .022, "gunmetal", sides=(1,))
    b.line("front", upper, .009, "alloy", .026, sides=(1,))
    modern.emblem(b, "front", "duara", 0, high-.065, .098, .029, pad=True)
    y = .645 if pickup else .493
    cars.intake(b, "front", [(-.488, y), (.488, y)], [(-.421, y-.136), (.421, y-.136)], 2)
    b.ridge("front", [(-.69, y-.147), (-.43, y-.158), (.43, y-.158), (.69, y-.147)],
            .033, .026, "gunmetal", sides=(1,))
    # Brake cooling intakes and offset vanes, below the lamps.
    top = [(.545, y+.028), (.736, y+.056)]
    low = [(.51, y-.105), (.694, y-.114)]
    b.band("front", top, low, "gloss", .006)
    b.ridge("front", top + low[::-1]+[top[0]], .016, .019, "lower")
    for k in range(3):
        b.line("front", [(.55, y-.018-k*.033), (.697, y-.006-k*.033)], .009, "gunmetal", .015)


def make(pickup):
    if not pickup:
        return hero_door.build("saloon", dict(saloon.SALOON))
    cfg = dict(cars.DOUBLE)
    cfg.update(front=lambda m,b: nose(m,b,pickup), end_round=(.074,.064), bow=(.052,.032),
               side_round=.043, top_round=.056, shoulder=.063, crown=.019, end_crease=.85,
               creases={1:.85, 3:.84, 5:.9, 6:.86, 7:.83, 9:.8, 10:.55}, cap_creases=(3,5,6),
               face_front=[(.46,.045), (.57,.0), (.70,.019), (1.1,.018), (1.23,.045)] if pickup else
                          [(.29,.035), (.44,.0), (.54,.016), (.72,.023), (.85,.08)])
    cfg.update(top=[(-2.55,1.145),(-2.38,1.215)] + cfg["top"][2:])
    mesh, leaf, hinge, handle, cut = hero_door.build("pickup", cfg)
    if pickup:
        # Box section rear crossmember, step pad and the two end caps under the bed.
        cars.block(mesh,(0,.702,2.602),(1.78,.205,.216),"lower",r=.021)
        cars.block(mesh,(0,.79,2.69),(1.76,.036,.11),"gunmetal",r=.012)
        for side in (-1,1):
            cars.block(mesh,(side*.811,.715,2.691),(.194,.185,.107),"lower",r=.021)
            cars.block(mesh,(side*.811,.72,2.75),(.116,.026,.01),"light_brake",r=.004)
    return mesh, leaf, hinge, handle, cut


if __name__ == "__main__":
    kit.SHARED = True
    os.makedirs(OUT, exist_ok=True)
    export.ATLAS, export.ORM = "../vehicle_atlas.webp", "../vehicle_orm.webp"
    for name in ["saloon", "pickup"]:
        export.clear()
        mesh, leaf, hinge, handle, cut = make(name=="pickup")
        hero_door.objects(mesh, leaf, hinge, handle, cut, saloon.shader() if name == "saloon" else None)
        if name == "saloon":
            # the lamps' clear covers, a node of their own: the game gives them their glass
            export.to_object("Covers", saloon.covers_mesh(kit.Mesh))
            for label, gaps in zip(("Gaps", "Gaps_Door"), saloon.GAPS):
                export.to_object(label, gaps)
            for label, far in zip(("Body_LOD1", "Body_LOD2"), saloon.far_levels(kit.Mesh)):
                export.to_object(label, far)
        export.write(os.path.join(OUT,name+".glb"))
        for axis, label in ((-1, "front"), (1, "rear")):
            plate = [mesh.verts[i] for f in mesh.faces for i in f[0]]
            if name == "saloon":
                y = saloon.SALOON["plate_" + label]
                zs = [p.z for p in plate if abs(abs(p.x) - 0.26) < 1e-3 and abs(abs(p.y - y) - 0.065) < 1e-3]
                print("DUARA", label, "plate", sorted({round(z, 4) for z in zs}))
        print("DUARA",name,mesh.triangles(),"door",leaf.triangles())
