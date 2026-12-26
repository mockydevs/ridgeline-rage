"""Blender 5.3 --background --factory-startup --python assets/buildings/shop_parts.py"""
import bpy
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
# Open bay. The counter stops short of the folded leaf, leaving a clear passage.
from math import cos, sin, tau
def vessel(x,y,z,r,h,col,ratio=1.):
    start=len(verts)
    for dy,f in [(0,1),(h,ratio)]:
        for i in range(10):
            t=tau*i/10
            verts.append((x+r*f*cos(t),-z+r*f*sin(t),y+dy))
    for i in range(10):
        j=(i+1)%10
        faces.append([start+i,start+j,start+10+j,start+10+i])
    faces.append(list(range(start+10,start+20)))
    colors.extend([col]*20)

box(0,1.26,-1.32,3,2.55,.075,'bc8956')
for side in (-1,1):
    box(1.41*side,1.25,-.64,.16,2.52,1.35,'c1905d')
    box(1.32*side,1.22,-.42,.072,2.42,.86,'386461')
    for k in range(6):
        box(1.272*side,1.22,-.085-.14*k,.03,2.39,.022,'243735')
    box(1.252*side,1.15,-.75,.07,.24,.04,'d5b271')
box(0,2.47,-.65,3,.12,1.36,'825336')
box(0,.016,-.66,3,.043,1.42,'ab8f72')
box(0,2.395,-.41,1.31,.043,.13,'fff2ac')
box(.43,.49,-.29,1.52,.92,.52,'81462a')
for i in range(13):
    box(-.27+i*.115,.48,-.015,.095,.8,.042,'ac6030')
box(.43,.952,-.29,1.64,.08,.62,'e5ab61')
box(.96,1.091,-.35,.32,.22,.25,'26292e')
box(.96,1.12,-.213,.25,.078,.032,'76ad9f')
for y in (.38,.86,1.34,1.82):
    box(0,y,-1.13,2.54,.045,.33,'482d23')
for x in (-1.24,0,1.24):
    box(x,1.23,-1.11,.04,2.32,.32,'563025')
part('Room')

palette=['ac4330','e5ad39','3c8689','e4d3aa','42608a','ba6752','789755']
for trade in ('Pantry','Fabric','Footwear','Parts','Bottles'):
    for j in range(4):
        y=.403+j*.48
        for side in (-1,1):
            for k in range(4):
                x=(.175+.288*k)*side
                c=palette[(k*3+j*2+side)%7]
                h=.21+.05*((k+j+side)%4)
                if trade=='Fabric':
                    for n in range(3+(k+j)%2):
                        box(x,y+.04+.084*n,-1.088,.27,.08,.262,palette[(k+j+n+side)%7])
                elif trade=='Footwear':
                    box(x,y+.022,-1.058,.255,.044,.138,'efe0bc')
                    box(x,y+.077,-1.058,.245,.075,.131,c)
                    box(x-.066,y+.13,-1.058,.1,.057,.135,c)
                elif trade=='Parts':
                    box(x,y+.082,-1.069,.23,.165,.201,'394048')
                    box(x,y+.12,-.96,.18,.039,.026,'d8932b')
                    vessel(x,y+.16,-1.07,.071,.126,'979492')
                elif trade=='Bottles':
                    vessel(x,y,-1.056,.073,h*.78,c)
                    vessel(x,y+h*.78,-1.056,.043,.065,'f3dcba')
                else:
                    box(x,y+h/2,-1.1,.203,h,.21,c)
                    box(x,y+h*.58,-.988,.19,.079,.025,'f5e2af')
    part(trade)

for i in range(3):
    vessel(0,.165*i,0,.176,.21,palette[1+i],1.45)
    vessel(0,.165*i+.19,0,.262,.036,'b45036' if i==2 else '228f95')
part('Basins')
for x in (-.18,.16):
    vessel(x,0,0,.16,.47,'d6ba82',1.13)
    vessel(x,.47,0,.18,.17,'d6ba82',.48)
    vessel(x,.64,0,.082,.05,'794829')
    vessel(x,.69,0,.075,.065,'d6ba82',1.46)
part('Sacks')
for i in (-1,1):
    box(i*.145,.212,0,.255,.42,.282,'da9321')
    box(i*.145,.464,0,.18,.05,.06,'f2b832')
    vessel(i*.145,.42,.091,.04,.052,'af3221')
part('Cans')
for i in range(3):
    box(0,.1+i*.19,0,.68,.18,.6,palette[i+2])
    box(0,.1+i*.19,.302,.68,.018,.01,'efe6dc')
part('Pads')
for x in (-.26,.26):
    box(x,.36,0,.04,.72,.35,steel)
box(0,.75,0,.7,.055,.42,'9b5739')
box(.15,.92,0,.105,.31,.14,steel)
box(0,1.03,0,.44,.099,.13,steel)
box(-.16,.963,0,.096,.14,.12,steel)
box(-.16,.85,0,.012,.13,.012,'b6bdbd')
part('Sewing')


# A low kerb, planting and two seats inside the clock island.
vessel(0,-.45,0,3.48,.62,'a9997d')
vessel(0,.17,0,3.28,.05,'bea887')
vessel(0,.22,0,2.33,.28,'ecdfbe')
vessel(0,.50,0,2.26,.04,'664734')
for i in range(48):
    a=tau*i/48
    x,z=1.97*cos(a),1.97*sin(a)
    h=.22+.11*cos(i*17)
    vessel(x,.54,z,.24,h,['467137','698438','386338'][i%3],.77)
    for j in range(3):
        vessel(x+.09*cos(j*2),.54+h,z+.1*sin(j*2),.049,.052,'e79a32' if i%3 else 'cc4c29')
for side in (-1,1):
    for leg in (-.67,.67):
        box(leg,.43,side*2.87,.11,.46,.48,'283c33')
        box(leg,.86,side*2.65,.073,.78,.09,'283c33')
    for j in range(4):
        box(0,.68,side*(2.67+j*.134),1.89,.06,.115,'885234')
    for j in range(3):
        box(0,.86+j*.15,side*2.69,1.89,.114,.064,'955737')
part('Island')
# Washing hung on the inside of projecting balcony rails.
box(0,1.45,.76,2.57,.015,.015,steel)
for j in range(4):
    x=(j-1.5)*.57
    box(x,1.17,.76,.39,.56,.025,palette[j])
    if j%2:
        box(x,1.34,.76,.55,.19,.025,palette[j])
    else:
        box(x,1.02,.78,.39,.061,.012,trim)
    for side in [-1,1]:
        box(x+.13*side,1.45,.78,.031,.084,.022,stone)
part('Laundry')
for i,name in [(12,'K I S U M U')]:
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
