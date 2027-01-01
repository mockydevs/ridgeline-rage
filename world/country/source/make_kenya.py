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
PL={'mai_mahiu':(36.62,-.985),'mai_mahiu_town':(36.565,-.975),'hells_gate':(36.31,-.90),'nairobi_park':(36.80,-1.35),'kisumu':(34.75,-.10)}
W={'mai_mahiu_town-kisumu':['mai_mahiu_town',(35.87,-1.09),(35.34,-.78),(35.28,-.37),'kisumu'],'mai_mahiu-nairobi_park':['mai_mahiu',(36.65,-1.11),'nairobi_park']}
res['ways']={}
for n,v in W.items():
    v=[PL.get(x,x) for x in v]; o=[list(v[0])]
    for a,b in zip(v,v[1:]): o+=path(a,b)
    o.append(list(v[-1])); print(n,round(sum(dist(a,b) for a,b in zip(o,o[1:]))),'km',len(o)); res['ways'][n]=r(simple(o,.006))
# drawn by hand: too small for that data
res['ways'].update({
	'mai_mahiu-mai_mahiu_town':[[36.62,-0.985],[36.6,-0.99],[36.585,-0.982],[36.565,-0.975]],
	'mai_mahiu_town-longonot':[[36.565,-0.975],[36.535,-0.94],[36.505,-0.905],[36.485,-0.89]],
	'longonot-naivasha':[[36.485,-0.89],[36.475,-0.86],[36.46,-0.8],[36.445,-0.765],[36.435,-0.745]],
	'mai_mahiu-kinungi':[[36.62,-0.985],[36.625,-0.94],[36.565,-0.875],[36.548,-0.835]],
	'kinungi-naivasha':[[36.548,-0.835],[36.51,-0.77],[36.47,-0.74],[36.435,-0.72],[36.435,-0.745]],
	'salama_emali-kibwezi_tsavo':[[37.38,-1.99],[37.47,-2.08],[37.62,-2.2],[37.83,-2.33],[37.965,-2.41],[38.06,-2.56],[38.17,-2.69]],
	'kibwezi_tsavo-voi_taru':[[38.17,-2.69],[38.3,-2.85],[38.46,-2.99],[38.5,-3.18],[38.57,-3.4]],
	'nairobi_park-athi_river':[[36.8,-1.35],[36.9,-1.36],[36.98,-1.45]],
	'athi_river-salama_emali':[[36.98,-1.45],[37.07,-1.53],[37.2,-1.72],[37.23,-1.81],[37.26,-1.87],[37.38,-1.99]],
	'naivasha-naivasha_town':[[36.435,-0.745],[36.447,-0.729],[36.434,-0.71]],
	'naivasha_town-nakuru':[[36.434,-0.71],[36.427,-0.69],[36.372,-0.563],[36.331,-0.538],[36.311,-0.472],[36.14,-0.33]],
	'nakuru-salgaa':[[36.14,-0.33],[36.104,-0.266],[36.075,-0.27],[36.075,-0.27],[36.014,-0.27],[36.014,-0.27],[35.956,-0.249],[35.956,-0.249],[35.832,-0.195],[35.85,-0.205]],
	'salgaa-kericho':[[35.85,-0.205],[35.832,-0.195],[35.745,-0.224],[35.692,-0.154],[35.692,-0.154],[35.655,-0.167],[35.655,-0.167],[35.609,-0.179],[35.51,-0.249],[35.44,-0.266],[35.428,-0.286],[35.329,-0.332],[35.28,-0.37]],
	'kericho-kisumu':[[35.28,-0.37],[35.263,-0.369],[35.263,-0.369],[35.234,-0.323],[35.172,-0.307],[35.143,-0.208],[35.081,-0.171],[35.081,-0.171],[35.061,-0.15],[35.007,-0.146],[34.937,-0.171],[34.937,-0.171],[34.888,-0.175],[34.797,-0.134],[34.78,-0.105],[34.747,-0.092],[34.75,-0.1]],
	'nairobi_park-nairobi':[[36.8,-1.35],[36.845,-1.33],[36.835,-1.305],[36.8222,-1.2856]],
	'nairobi-karura':[[36.8222,-1.2856],[36.834,-1.268],[36.842,-1.255],[36.831,-1.2385]],
	'nairobi-thika_road':[[36.8222,-1.2856],[36.834,-1.268],[36.888,-1.222],[36.945,-1.165]],
	'mai_mahiu-nairobi':[[36.62,-0.985],[36.635,-0.975],[36.64,-1.0],[36.64,-1.1],[36.63,-1.13],[36.64,-1.19],[36.69,-1.24],[36.79,-1.25],[36.8222,-1.2856]],
	'thika_road-thika_karatina':[[36.945,-1.165],[36.962,-1.128],[37.045,-1.07],[37.057,-1.037],[37.119,-0.921],[37.144,-0.802],[37.168,-0.756],[37.18,-0.7]],
	'thika_road-nyeri_muranga':[[36.945,-1.165],[36.962,-1.128],[37.045,-1.07],[37.057,-1.037],[37.119,-0.921],[37.141,-0.853],[37.139,-0.824],[37.135,-0.796],[37.15,-0.773],[37.157,-0.75],[37.152,-0.728],[37.099,-0.728],[37.069,-0.718],[37.0,-0.64],[36.96,-0.56],[36.938,-0.496],[36.941,-0.472],[36.958,-0.437],[36.948,-0.421]],
	'thika_karatina-nyeri_muranga':[[37.18,-0.7],[37.201,-0.653],[37.18,-0.56],[37.13,-0.48],[37.05,-0.42],[37.0,-0.385],[36.93,-0.35],[36.948,-0.421]],
	'thika_karatina-kerugoya_embu':[[37.18,-0.7],[37.201,-0.653],[37.18,-0.56],[37.13,-0.48],[37.165,-0.483],[37.225,-0.481],[37.26,-0.488],[37.295,-0.515],[37.321,-0.568],[37.364,-0.557],[37.389,-0.5475]],
	'kerugoya_embu-meru_nithi':[[37.389,-0.5475],[37.4486,-0.5452],[37.452,-0.5365],[37.49,-0.468],[37.548,-0.459],[37.618,-0.34],[37.667,-0.299],[37.647,-0.228],[37.672,-0.179],[37.655,-0.12]],
	'meru_nithi-ololokwe':[[37.655,-0.12],[37.66,-0.04],[37.64,0.04],[37.59,0.14],[37.48,0.2],[37.53,0.23],[37.58,0.36],[37.61,0.46],[37.68,0.58],[37.66,0.65],[37.6,0.72],[37.56,0.77],[37.548,0.845]],
	'salgaa-eldoret':[[35.85,-0.205],[35.74,-0.22],[35.69,-0.15],[35.65,-0.07],[35.6,-0.02],[35.55,-0.02],[35.53,0.06],[35.47,0.11],[35.46,0.14],[35.38,0.29],[35.29,0.45],[35.277,0.518],[35.282,0.512]],
	'eldoret-iten':[[35.282,0.512],[35.35,0.58],[35.44,0.635],[35.499,0.658],[35.522,0.641]],
	'nakuru-lake_baringo':[[36.14,-0.33],[36.08,-0.285],[36.06,-0.24],[36.0,-0.12],[35.965,-0.025],[35.96,0.08],[35.99,0.22],[35.985,0.35],[35.98,0.47],[35.99,0.56],[36.009,0.617]],
	'lake_baringo-bogoria':[[36.009,0.617],[35.99,0.56],[35.98,0.47],[36.01,0.42],[36.055,0.37],[36.08,0.3],[36.099,0.229]],
	'iten-kabarnet':[[35.522,0.641],[35.532,0.598],[35.57,0.55],[35.62,0.52],[35.68,0.47],[35.748,0.484]],
	'kabarnet-lake_baringo':[[35.748,0.484],[35.81,0.505],[35.87,0.47],[35.93,0.475],[35.98,0.47],[35.99,0.56],[36.009,0.617]],
	'voi_taru-mombasa':[[38.57,-3.4],[38.575,-3.388],[38.575,-3.388],[38.756,-3.561],[38.983,-3.709],[39.057,-3.742],[39.057,-3.742],[39.268,-3.796],[39.268,-3.796],[39.412,-3.792],[39.486,-3.866],[39.486,-3.866],[39.528,-3.907],[39.565,-3.982],[39.565,-3.982],[39.6,-4.02]],
	'nairobi_park-ngong_hills':[[36.8,-1.35],[36.72,-1.35],[36.66,-1.37],[36.64,-1.41]],
	'nakuru-menengai':[[36.14,-0.33],[36.08,-0.285],[36.095,-0.245],[36.079,-0.2]],
	'mai_mahiu_town-suswa':[[36.565,-0.975],[36.5,-1.03],[36.43,-1.09],[36.385,-1.12],[36.35,-1.15]],
	'ngong_hills-olorgesailie':[[36.64,-1.41],[36.6,-1.47],[36.52,-1.51],[36.45,-1.57],[36.47,-1.68],[36.428,-1.729]],
	'olorgesailie-magadi':[[36.428,-1.729],[36.37,-1.74],[36.34,-1.77],[36.28,-1.88]],
	'naivasha-hells_gate':[[36.435,-0.745],[36.41,-0.79],[36.37,-0.818],[36.335,-0.83],[36.33,-0.87],[36.31,-0.9]],
})
json.dump(res,open(out,'w'),separators=(',',':'))
print({k:len(v) for k,v in res.items()})
