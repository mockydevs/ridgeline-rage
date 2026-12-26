"""Blender 5.3 --background --factory-startup --python assets/buildings/shop_parts.py"""
import bpy, json
from pathlib import Path
root = Path(__file__).resolve().parent
bpy.ops.wm.read_factory_settings(use_empty=True)
verts, faces, colors = [], [], []
steel, trim, glass, shade, stone = '293236','e6debc','27404b','141d21','998d78'

# Model in metres, frontage is three metres wide. Blender -Y faces the street.
def box(x,y,z,w,h,d,col):
    offset=len(verts)
    for j in (-1,1):
        for a,b in ((-1,-1),(1,-1),(1,1),(-1,1)):
            verts.append((x+a*w/2,-z-b*d/2,y+j*h/2))
    for face in ((0,1,2,3),(7,6,5,4),(1,0,4,5),(2,1,5,6),(3,2,6,7),(0,3,7,4)):
        faces.append([i+offset for i in face])
    colors.extend([col]*8)

def part(name):
    m=bpy.data.meshes.new(name)
    m.from_pydata(verts,[],faces)
    c=m.color_attributes.new(name='Color',type='BYTE_COLOR',domain='POINT')
    for v,s in zip(c.data,colors):
        v.color_srgb=tuple(bytes.fromhex(s)[i]/255 for i in range(3))+(1,)
    m.update()
    bpy.context.collection.objects.link(bpy.data.objects.new(name,m))
    verts.clear()
    faces.clear()
    colors.clear()

for style in ('Display','Shut','Half','Timber'):
    box(0,1.25,.023,2.76,2.5,.04,shade)
    for x in (-1.36,1.36):
        box(x,1.27,.104,.095,2.54,.19,steel)
        box(x,1.27,.205,.023,2.54,.018,'778281')
    box(0,2.48,.12,2.78,.14,.22,steel)
    box(0,.045,.18,2.72,.09,.35,stone)
    if style in ('Display','Half'):
        for i in range(3):
            x=(i-1)*.865
            box(x,1.2,.064,.84,2.2,.036,glass if i!=1 else '192d35')
            for y in (.18,2.02,2.36):
                box(x,y,.097,.86,.065,.06,trim)
            box(x-.42,1.22,.099,.048,2.32,.06,trim)
            if i!=1:
                if style=='Display':
                    for y in (.39,.99):
                        box(x,y,.091,.8,.032,.018,'93714c')
                        for j in range(5):
                            h=.14+.039*((j+2*i)%4)
                            box(x+(j-2)*.146,y+h/2,.09,.115,h,.012,
                                ['774437','85703f','38605f','77584c','586a77'][j])
                            box(x+(j-2)*.146,y+h*.6,.099,.09,.037,.01,'ad9774')
                for k in range(5):
                    box(x+(k-2)*.157,1.1,.14,.016,1.8,.016,steel)
                for y in (.66,1.55):
                    box(x,y,.14,.86,.025,.025,steel)
            else:
                box(x+.31,1.12,.16,.035,.38,.092,'d4b578')
        box(0,2.41,.18,2.65,.14,.16,'85877c')
    if style in ('Shut','Half'):
        n=31 if style=='Shut' else 11
        box(0,2.42-n*.0375,.135,2.62,n*.075,.04,'666d69')
        for k in range(n):
            box(0,2.39-k*.075,.165,2.62,.057,.028,'969c92')
        box(0,2.42-n*.075,.18,2.62,.065,.052,steel)
        box(0,2.45-n*.075,.21,.22,.13,.038,'493d2d')
        if style=='Shut':
            for x in (-.83,.83):
                box(x,.58,.196,.24,.042,.06,steel)
                for k in (-1,1):
                    box(x+k*.11,.61,.19,.03,.11,.07,steel)
    if style=='Timber':
        for k in range(16):
            box((k-7.5)*.16,1.24,.08,.151,2.33,.075,['854827','985834','784022'][k%3])
        for x in (-.65,.65):
            for y in (.25,1.05,2.19):
                box(x,y,.14,1.26,.135,.061,'613821')
            box(x*.13,1.13,.19,.04,.26,.07,'dbc088')
    part(style)

for style in ('Bars','Louvre','Balcony'):
    box(0,1.62,.034,2.12,1.66,.05,shade)
    for i in (-1,0,1):
        box(.65*i,1.62,.07,.615,1.46,.034,glass if i else '385058')
    for i in (-1,1):
        box(1.05*i,1.62,.126,.105,1.76,.22,trim)
        box(0,1.62+.81*i,.132,2.16,.105,.23,trim)
    box(0,2.55,.31,2.49,.115,.61,stone)
    box(0,.74,.19,2.28,.112,.37,stone)
    for i in range(4):
        box((i-1.5)*.652,1.62,.106,.046,1.57,.06,steel)
    if style=='Louvre':
        for k in range(13):
            box(0,.92+.116*k,.152,1.99,.084,.103,'8e9c96')
    else:
        for k in range(13):
            box((k-6)*.15,1.62,.173,.019,1.54,.021,steel)
        for h in (1.14,2.01):
            box(0,h,.17,2.03,.032,.04,steel)
    if style=='Balcony':
        box(0,.04,.51,2.97,.16,1.02,stone)
        for i in range(17):
            box((i-8)*.17,.61,.95,.032,1,.035,steel)
        for x in (-1.4,1.4):
            for j in range(6):
                box(x,.61,.08+.155*j,.035,1,.035,steel)
        for y in (.22,1.1):
            box(0,y,.95,2.86,.055,.056,steel)
            for x in (-1.4,1.4):
                box(x,y,.48,.055,.055,.95,steel)
    part(style)

box(0,0,0,1,1,1,'ffffff')
part('Plaster')
for i,name in enumerate(json.loads((root.parents[1]/'data/names/kisumu_shops.json').read_text())+['K I S U M U']):
    font=bpy.data.curves.new('Letters','FONT')
    font.body=name
    font.align_x='CENTER'
    font.align_y='CENTER'
    font.resolution_u=2
    obj=bpy.data.objects.new('Letters%02d'%i,font)
    bpy.context.collection.objects.link(obj)
    bpy.context.view_layer.objects.active=obj
    obj.select_set(True)
    bpy.ops.object.convert(target='MESH')
    obj=bpy.context.object
    for v in obj.data.vertices:
        v.co=(v.co.x,0,v.co.y)
    obj.select_set(False)
bpy.ops.export_scene.gltf(filepath=str(root/'shop_parts.glb'),export_vertex_color='ACTIVE',export_materials='NONE',export_yup=True)
