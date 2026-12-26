extends Node3D
## Street-facing bays share the positions of TownYards' stalls, steps and sign boards.
const COATS = ["107978","9d4031","d08a28","315e87","628447","be5432","48636a","92596c"]
const UPPER = ["ebe0bf","dfc69d","d4d5c4","f1d6b5","c3d5cc"]
const DOORS = ["Display","Shut","Half","Timber"]
const WINDOWS = ["Bars","Louvre","Balcony"]
var batches: Dictionary = {}
var parts: Dictionary = {}
var count := 0
var bays_built := 0

## Heights in metres. The transom clears existing veranda roofs.
const GROUND: float = 3.8
const LINTEL: float = 2.51
const PANEL: float = 3.0 ## Model space bay width.
const JAMB: float = .4 ## Match TownYards setback at each end.
const STEP: float = .18
const TREAD: float = .30
const MAIN_START := Vector2(57,196)
const MAIN_END := Vector2(2,78)
const MAIN_WIDTH: float = 34.0 ## Include shops behind broad pavements.
const CLOCK := Vector2(-45,-23)
const CLOCK_RADIUS: float = 64.
const PIER := Vector2(-735,485)
const PIER_WALL := Vector2(-759,480) ## Lake-facing end of the pier block.
const QUAY_RADIUS: float = 30.
const SHOP_DATA: String = "res://data/names/kisumu_shops.json"
const SIGN_COUNT: int = 60
const ADVERT: int = 60 ## Last atlas cell follows the shops.
var names: Array = JSON.parse_string(FileAccess.get_file_as_string(SHOP_DATA))
var signs: Dictionary = {}
var openings: int = 0
var advert_placed: bool = false


## Share the same boundary between the cut wall, the sign system and the kit.
static func serves(info: Dictionary, a: Vector2, b: Vector2) -> bool:
	if info.kind != "shops" or int(info.floors)>3 or CityMap.bays(a.distance_to(b))==0:
		return false
	var mid := (a+b)*.5
	var near := Geometry2D.get_closest_point_to_segment(mid,MAIN_START,MAIN_END)
	return mid.distance_to(PIER)<QUAY_RADIUS or mid.distance_to(near)<MAIN_WIDTH or mid.distance_to(CLOCK)<CLOCK_RADIUS


## One shared mesh per part and street cell, including one atlas for all lettering.
func setup(map: CityMap, yards: TownYards) -> void:
	var scene := (load("res://assets/buildings/shop_parts.glb") as PackedScene).instantiate()
	for node in scene.get_children():
		if node is MeshInstance3D:
			parts[String(node.name)] = node.mesh
	scene.free()
	parts["Mural"] = parts["Plaster"]
	parts["Sign"] = parts["Plaster"]
	layout(map,yards)
	var lettering := ShaderMaterial.new()
	lettering.shader = preload("res://world/city/fascia.gdshader")
	lettering.set_shader_parameter("signs",preload("res://assets/buildings/fascia.png"))
	var mural := ShaderMaterial.new()
	mural.shader = preload("res://world/city/pier_paint.gdshader")
	var enamel := ShaderMaterial.new()
	enamel.shader = preload("res://world/city/shop_joinery.gdshader")
	var glass := enamel.duplicate() as ShaderMaterial
	glass.set_shader_parameter("glazed",true)
	var plaster := ShaderMaterial.new()
	plaster.shader = preload("res://world/city/shop_plaster.gdshader")
	for key: String in batches:
		var group: Array = batches[key]
		var label := key.get_slice("/",0)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = label=="Sign"
		mm.mesh = parts[label]
		mm.instance_count = group.size()
		for i in group.size():
			mm.set_instance_transform(i,group[i][0])
			mm.set_instance_color(i,group[i][1])
			if label=="Sign":
				mm.set_instance_custom_data(i,Color(group[i][2],0,0,1))
		var draw := MultiMeshInstance3D.new()
		draw.multimesh = mm
		draw.material_override = mural if label=="Mural" else (plaster if label=="Plaster" else enamel)
		if label=="Sign":
			draw.material_override = lettering
		elif label in ["Display","Half","Bars","Balcony"]:
			draw.material_override = glass
		add_child(draw)
	batches.clear()


## Group by part and 100 metre cell for frustum culling.
func _put(label: String, frame: Transform3D, pos: Vector3, size: Vector3, tint: Color = Color.WHITE, tile: int = 0) -> void:
	var pose := frame * Transform3D(Basis.from_scale(size),pos)
	var key := "%s/%d/%d" % [label,floori(pose.origin.x/100.),floori(pose.origin.z/100.)]
	if not batches.has(key):
		batches[key] = []
	batches[key].append([pose,tint,tile])


## Align entrances with the market grid and front elevation.
func _front(row: Array, info: Dictionary, yards: TownYards, map: CityMap) -> void:
	var a: Vector2 = row[0]
	var b: Vector2 = row[1]
	var n: Vector2 = row[2]
	var mid := (a+b)*.5
	var span := a.distance_to(b)
	var cells := CityMap.bays(span)
	var width := (span-JAMB*2)/cells
	var basis := Basis(Vector3(n.y,0,-n.x),Vector3.UP,Vector3(n.x,0,n.y))
	var floor_y: float = map.floor_of(row[5])
	var frame := Transform3D(basis,Vector3(mid.x,floor_y,mid.y))
	var number := int(info.seed) ^ (int(info.seed) >> 5)
	var floors := int(info.floors)
	var coat := Color(COATS[number%COATS.size()]).srgb_to_linear()
	var pale := Color(UPPER[(number/7)%UPPER.size()]).srgb_to_linear()
	var cream := Color("f3e5bf").srgb_to_linear()
	var awning: bool = row[3]>0
	count += 1
	_sides(info,row,map,coat,pale)
	var base: float = maxf(.5,floor_y-minf(map.ground_at(a),map.ground_at(b))+.45)
	_wall(frame,0,-base,span,base,Color(.24,.177,.117))
	_wall(frame,0,LINTEL,span,GROUND-LINTEL,coat)
	for side: int in [-1,1]:
		_wall(frame,side*(span-JAMB)*.5,0,JAMB,LINTEL,coat)
	var upper: float = CityMap.FLOOR*(floors-1)
	_wall(frame,0,GROUND,span,upper+.75 if floors==3 else upper,pale)
	_put("Plaster",frame,Vector3(0,GROUND-.04,.11),Vector3(span,.14,.24),cream)
	if awning:
		_put("Plaster",frame,Vector3(0,2.69,1.697),Vector3(span,.135,.09),coat)
	# Two to three bays under one proprietor. Keep names unique within the street.
	var shops: int = maxi(1,cells/2)
	var index: int = 0
	var section: int = -1
	for i in cells:
		var group: int = mini(i/2,shops-1)
		if group!=section:
			section = group
			var length: int = cells-i if group==shops-1 else 2
			index = _sign(frame,number+group*13,(i+length*.5-cells*.5)*width,length*width)
		var x := (i-(cells-1)*.5)*width
		var anchor := mid+Vector2(n.y,-n.x)*x
		var clear := true
		for k: float in [-.45,0.,.45]:
			if yards.house_at(anchor+Vector2(n.y,-n.x)*k*width+n*.24,row[5])>=0:
				clear = false
		if not clear:
			_wall(frame,x,0,width,LINTEL,coat)
			continue
		bays_built += 1
		var door: String = "Room" if i%2==0 else ("Display" if i==1 else DOORS[(number+i*3)%4])
		var scale_by := Vector3(width/PANEL,1,1)
		_put(door,frame,Vector3(x,0,.012),scale_by)
		if door=="Room":
			openings += 1
			var trade: String = names[index].trade
			var products: String = _stock(trade)
			_put(products,frame,Vector3(x,0,.012),scale_by)
			if products=="Fabric" or products=="Pantry":
				_put("Pads" if products=="Fabric" else "Cans",frame,Vector3(x+.23,1.,-.26),Vector3(.65,.52,.62))
			var goods_at: Vector2 = anchor+Vector2(n.y,-n.x)*.89+n*.73
			if awning and yards.is_free(goods_at,.43,row[5]) and _unoccupied(yards,goods_at):
				_put(_goods(trade),frame,Vector3(x+.89,0,.73),Vector3.ONE)
		else:
			_wall(frame,x,0,width,LINTEL,coat)
			if i==1 and count==1:
				_put("Plaster",frame,Vector3(x-width*.476,.32,.022),Vector3(.1,.64,.018),pale)
		_put("Plaster",frame,Vector3(x,2.98,.105),Vector3(width-.05,.14,.19),cream)
		if not awning:
			# Fit the threshold to the slope. Leave TownYards' covered platforms alone.
			var rise := floor_y-map.ground_at(anchor+n*.65)
			var steps := clampi(ceili(rise/STEP),1,5)
			var run := TREAD*steps
			if door!="Shut" and yards.is_free(anchor+n*run,.74,row[5]):
				for k in steps:
					var depth := run-TREAD*k
					var h := rise*(k+1)/steps
					_put("Plaster",frame,Vector3(x,h*.5-rise-.06,depth*.5),Vector3(1.48,h+.12,depth),Color(.32,.28,.22))
			_put("Plaster",frame,Vector3(x,3.035,.4),Vector3(width,.115,.82),pale)
		for level in range(1,floors):
			var y := GROUND+(level-1)*CityMap.FLOOR
			var kind: String = WINDOWS[(number/3+i/2+level)%3]
			if kind=="Balcony" and not yards.is_free(anchor+n, .15,row[5]):
				kind = "Bars"
			_put(kind,frame,Vector3(x,y,.012),Vector3(width/PANEL,1,1))



## Each room occupies an actual gap, with masonry only above and beside it.
func _wall(frame: Transform3D, x: float, y: float, w: float, h: float, paint: Color) -> void:
	if h>0:
		_put("Plaster",frame,Vector3(x,y+h*.5,.008),Vector3(w,h,.014),paint)


## Preserve the spaces reserved for traders by TownYards.
func _unoccupied(yards: TownYards, at: Vector2) -> bool:
	for post: Dictionary in yards.posts:
		var p: Vector3 = post.at
		if at.distance_to(Vector2(p.x,p.z))<.86:
			return false
	return true


func _stock(trade: String) -> String:
	match trade:
		"cloth","tailor": return "Fabric"
		"shoes": return "Footwear"
		"spares","hardware","radio repair","phone repair","printing","cyber": return "Parts"
		"salon","chemist","barber","hoteli": return "Bottles"
	return "Pantry"


func _goods(trade: String) -> String:
	match trade:
		"cloth","shoes": return "Pads"
		"tailor": return "Sewing"
		"general store","posho mill": return "Sacks"
		"hardware","spares","radio repair","phone repair": return "Cans"
	return "Basins"


## Linear probing keeps the chosen shop stable and avoids repeated neighbours.
func _sign(frame: Transform3D, seed_value: int, x: float, w: float) -> int:
	var index: int = seed_value%SIGN_COUNT
	while signs.has(index) and signs.size()<SIGN_COUNT:
		index = (index+1)%SIGN_COUNT
	signs[index] = true
	_put("Sign",frame,Vector3(x,3.42,.20),Vector3(w-.04,.64,.40),Color.WHITE,index)
	return index


## Keep the original window positions visible above the painted dado.
func _sides(info: Dictionary, row: Array, map: CityMap, coat: Color, pale: Color) -> void:
	var ring := PackedVector2Array()
	for p: Array in info.shape:
		ring.append(Vector2(p[0],p[1]))
	var floor_y: float = map.floor_of(row[5])
	for i in ring.size():
		var a: Vector2 = ring[i]
		var b: Vector2 = ring[(i+1)%ring.size()]
		var mid := (a+b)*.5
		if a==row[0] or mid.distance_to(PIER_WALL)<5.:
			continue
		var n := CityMap.outward(ring,i)
		var frame := Transform3D(Basis(Vector3(n.y,0,-n.x),Vector3.UP,Vector3(n.x,0,n.y)),Vector3(mid.x,floor_y,mid.y))
		var width := a.distance_to(b)
		_wall(frame,0,0,width,.68,coat)
		_wall(frame,0,GROUND-.55,width,.55,pale)
		if not advert_placed and mid.distance_to(Vector2(60,136))<6. and width>10:
			_wall(frame,0,.68,width,GROUND-1.23,coat)
			_put("Sign",frame,Vector3(0,1.98,.05),Vector3(width*.72,2.31,.04),Color.WHITE,ADVERT)
			advert_placed = true


## Separate layout from GPU upload so headless tests see the real transforms.
func layout(map: CityMap, yards: TownYards) -> void:
	count = 0
	openings = 0
	signs.clear()
	advert_placed = false
	bays_built = 0
	batches.clear()
	for row: Array in yards.trading_fronts():
		var info: Dictionary = map.buildings()[row[5]]
		if serves(info,row[0],row[1]):
			_front(row,info,yards,map)
			if (Vector2(row[0])+Vector2(row[1])).distance_to(PIER*2)<QUAY_RADIUS*2:
				_pier(info,map.floor_of(row[5]),map)


func _pier(info: Dictionary, floor_y: float, map: CityMap) -> void:
	# West end of the warehouse row. The street entrance stays on the long face.
	var ring := PackedVector2Array()
	for p: Array in info.shape:
		ring.append(Vector2(p[0],p[1]))
	var side: int = 0
	var best: float = INF
	for i in ring.size():
		var mid: Vector2 = (ring[i]+ring[(i+1)%ring.size()])*.5
		if mid.distance_to(PIER_WALL)<best:
			side = i
			best = mid.distance_to(PIER_WALL)
	var n := CityMap.outward(ring,side)
	var end: Vector2 = ring[(side+1)%ring.size()]
	var at := (ring[side]+end)*.5
	var w := ring[side].distance_to(end)
	var frame := Transform3D(Basis(Vector3(n.y,0,-n.x),Vector3.UP,Vector3(n.x,0,n.y)),Vector3(at.x,floor_y,at.y))
	var ivory := Color("f1deaf").srgb_to_linear()
	var jade := Color("127472").srgb_to_linear()
	var depth := maxf(1.,floor_y-map.ground_at(at)+.48)
	_put("Mural",frame,Vector3(0,-depth*.5,.031),Vector3(w,depth,.052))
	_put("Plaster",frame,Vector3(0,5.39,.012),Vector3(w,10.78,.021),ivory)
	for level in 3:
		var y := .6+level*3.2
		_put("Plaster",frame,Vector3(0,y-.25,.19),Vector3(w,.33,.41),jade)
		for j in 5:
			var x := (j-2)*w/5.
			var style := "Balcony" if (level>0 and j%2==1) else "Bars"
			_put(style,frame,Vector3(x,y,.02),Vector3(w/15.,1,1))
	for i in [-1,1]:
		for j in 3:
			_put("Plaster",frame,Vector3(i*(w*.5-.18-.17*j),5.36,.23),Vector3(.12,10.7,.48),jade)
	_put("Plaster",frame,Vector3(0,10.51,.26),Vector3(w,1.4,.55),jade)
	_put("Plaster",frame,Vector3(0,11.26,.34),Vector3(w+.15,.15,.73),ivory)
	var bounds: AABB = parts["Letters12"].get_aabb()
	var size := .91/bounds.size.y
	_put("Letters12",frame,Vector3(0,10.51,.55)-bounds.get_center()*size,Vector3.ONE*size,ivory)
