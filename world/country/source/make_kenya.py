# Makes world/country/kenya.json from Natural Earth (public domain). args: folder of the downloads, out file
import json,sys,math,heapq
d,out=sys.argv[1:3]
def load(n): return json.load(open(f'{d}/{n}',encoding='utf-8'))['features']
def lines(g):
    c,t=g['coordinates'],g['type']
    if t=='LineString': return [c]
    if t=='MultiPolygon': return [p[0] for p in c]
    if t=='Polygon': return [c[0]]
    return c
def simple(p,e):
    if len(p)<3: return p
    (x0,y0),(x1,y1)=p[0][:2],p[-1][:2]; L=math.hypot(x1-x0,y1-y0); b=0;k=0
    for i in range(1,len(p)-1):
        x,y=p[i][:2]; q=abs((x1-x0)*(y0-y)-(x0-x)*(y1-y0))/L if L>1e-9 else math.hypot(x-x0,y-y0)
        if q>b: b,k=q,i
    return [p[0],p[-1]] if b<e else simple(p[:k+1],e)[:-1]+simple(p[k:],e)
def r(p): return [[round(x[0],3),round(x[1],3)] for x in p]
def near(p,m=0.6): return any(33.9-m<x[0]<41.95+m and -4.75-m<x[1]<5.1+m for x in p)
res={'source':'Natural Earth, public domain, naturalearthdata.com'}
f=[f for f in load('c10.geojson') if f['properties']['ADMIN']=='Kenya'][0]
res['outline']=r(simple(max(lines(f['geometry']),key=len),.008))
res['neighbours']=[r(simple(p,.02)) for f in load('c10.geojson') if f['properties']['ADMIN'] in('Uganda','United Republic of Tanzania','Ethiopia','Somalia','South Sudan') for p in lines(f['geometry'])if near(p) and len(p)>40]
res['lakes']=[r(simple(p,.012)) for f in load('l10.geojson') for p in lines(f['geometry']) if near(p,0) and len(p)>25]
roads=[[q[:2] for q in p] for f in load('roads.geojson') if f['geometry'] for p in lines(f['geometry']) if near(p,.2)]
res['roads']=[r(simple(p,.01)) for p in roads]
# the way along those roads between joined places
g={}
def key(p): return (round(p[0],2),round(p[1],2))
def dist(a,b): return math.hypot((a[0]-b[0]),a[1]-b[1])*111.2
for p in roads:
    for a,b in zip(p,p[1:]):
        a,b=key(a),key(b)
        if a!=b: g.setdefault(a,{})[b]=dist(a,b); g.setdefault(b,{})[a]=dist(a,b)
def path(a,b):
    s=min(g,key=lambda n:dist(n,a)); e=min(g,key=lambda n:dist(n,b)); print('  snap',round(dist(s,a),1),round(dist(e,b),1),end=' ')
    D={s:0};P={};h=[(0,s)]
    while h:
        c,n=heapq.heappop(h)
        if n==e: break
        if c>D[n]: continue
        for m,w in g[n].items():
            if c+w<D.get(m,1e9): D[m]=c+w;P[m]=n;heapq.heappush(h,(c+w,m))
    if e not in D: print('NONE'); return [a,b]
    o=[e]
    while o[-1]!=s: o.append(P[o[-1]])
    return [list(q) for q in o[::-1]]
PL={'mai_mahiu':(36.59,-.98),'hells_gate':(36.31,-.90),'nairobi_park':(36.80,-1.35),'kisumu':(34.75,-.10)}
W={'mai_mahiu-kisumu':['mai_mahiu',(35.87,-1.09),(35.34,-.78),(35.28,-.37),'kisumu'],'mai_mahiu-nairobi_park':['mai_mahiu',(36.65,-1.11),'nairobi_park']}
res['ways']={}
for n,v in W.items():
    v=[PL.get(x,x) for x in v]; o=[list(v[0])]
    for a,b in zip(v,v[1:]): o+=path(a,b)
    o.append(list(v[-1])); print(n,round(sum(dist(a,b) for a,b in zip(o,o[1:]))),'km',len(o)); res['ways'][n]=r(simple(o,.006))
res['ways']['mai_mahiu-hells_gate']=[[36.59,-.98],[36.555,-.915],[36.51,-.85],[36.46,-.78],[36.43,-.735],[36.39,-.775],[36.36,-.83],[36.33,-.87],[36.31,-.9]]
json.dump(res,open(out,'w'),separators=(',',':'))
print({k:len(v) for k,v in res.items()})
