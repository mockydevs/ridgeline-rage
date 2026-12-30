"""Blender -b --factory-startup -P assets/vehicles/source/simba.py
Heavy-haul grille, high roof and side fairings on the Nyati chassis.
Metres in Godot space. Only the player and dealer instantiate this trim.
"""
from pathlib import Path
import bpy

bpy.ops.wm.read_factory_settings(use_empty=True)
verts, faces, ids = [], [], []


def wedge(x, y, z, w, h, d, finish, taper=0., rake=0., sweep=0.):
    # Front and back sections, positive rake lays the upper edge back.
    k = len(verts)
    for depth in [0, d]:
        for sx, sy in [(-1,-1),(1,-1),(1,1),(-1,1)]:
            px = x + sx*(w + sy*taper)*.5
            pz = z + depth + sy*rake*.5 + sx*sweep*.5
            verts.append((px, -pz, y + sy*h*.5))
    for quad in [(3,2,1,0),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)]:
        faces.append([k+i for i in quad])
        ids.append(finish)


# Tapered intake with separate folded blades, inset dark fins and polished edges.
wedge(0,1.735,-3.215,1.57,.714,.201,0,.19,.034)
wedge(0,2.072,-3.218,1.85,.149,.21,1,.035,.016)
wedge(0,2.136,-3.226,1.86,.019,.043,2)
for i in range(4):
    y = 1.459+i*.144
    width = 1.319+i*.086
    wedge(0,y,-3.268,width,.082,.098,3,.018,.036)
    wedge(0,y+.027,-3.259,width,.012,.033,2)
for i in range(-5,6):
    wedge(i*.119,1.69,-3.229,.017,.533,.073,3)
# A split copper crest, never a manufacturer's logo.
for side in [-1,1]:
    wedge(side*.055,2.074,-3.244,.081,.088,.03,4,.041)
    wedge(side*.119,2.094,-3.243,.039,.047,.026,4,.015)
    wedge(side*.44,2.05,-3.231,.47,.009,.022,2)
    # Side blades and polished lower sill below the locking handle.
    wedge(side*1.246,1.424,-2.668,.03,.144,1.021,3)
    wedge(side*1.265,1.49,-2.648,.014,.014,.979,4)
    wedge(side*1.244,3.365,-2.44,.044,.136,1.56,3)
    wedge(side*1.265,3.313,-2.433,.009,.014,1.55,4)
    wedge(side*1.186,3.81,-2.24,.071,.323,1.32,1,-.039,.32)
# High roof air guide, swept brow and paired leading edge vents.
wedge(0,3.833,-2.422,2.338,.318,1.482,1,-.068,.39)
wedge(0,3.838,-2.438,2.182,.117,.091,0,-.035,.142)
for s in [-1,1]:
    wedge(s*.575,3.832,-2.454,.949,.025,.033,2,0,.029)
    wedge(s*1.108,3.776,-2.54,.068,.297,.32,3,0,.36)
mesh=bpy.data.meshes.new("Simba")
mesh.from_pydata(verts, [], faces)
for name, colour, metallic, rough in [
        ("Rubber",(.009,.012,.017),0,.66), ("paint",(.18,.28,.31),.28,.39),
        ("Aluminium",(.49,.54,.59),.87,.23), ("Slate",(.042,.057,.071),.51,.36),
        ("Copper",(.79,.39,.129),.8,.28)]:
    mat=bpy.data.materials.new(name)
    mat.use_nodes=True
    shader = mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (*colour, 1)
    shader.inputs["Metallic"].default_value = metallic
    shader.inputs["Roughness"].default_value = rough
    mat.diffuse_color=(*colour,1)
    mat.metallic=metallic
    mat.roughness=rough
    mesh.materials.append(mat)
for face, slot in zip(mesh.polygons, ids):
    face.material_index=slot
obj=bpy.data.objects.new("Simba",mesh)
bpy.context.collection.objects.link(obj)
assert len(faces)*2 + 24289 <= 25000
print("Simba trim triangles",len(faces)*2)
bpy.ops.export_scene.gltf(filepath=str(Path(__file__).resolve().parents[1]/"simba_trim.glb"),
                          export_format="GLB",export_animations=False)
