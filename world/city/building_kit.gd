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
const CELL: float = 100.0 ## Block size in metres.
const DETAIL_END: float = 65.0 ## Dither starts ten metres earlier.
const CLOCK := Vector2(-45.3,-23.3)
const CLOCK_RADIUS: float = 115.0 ## Include the east office block beyond the island.
var towers: Dictionary = {}
var parapets: Dictionary = {} ## Same roof choice as CityMap, including irregular four-sided shops.
var _landmark: bool = false
var _bench := Transform3D.IDENTITY
var _customer: Person
var _check_view: float = 0.
const PIER_WALL := Vector2(-759,480) ## Lake-facing end of the pier block.
const SHOP_DATA: String = "res://data/names/kisumu_shops.json"
const SIGN_COUNT: int = 60
const ADVERT: int = 60 ## Last atlas cell follows the shops.
var names: Array = JSON.parse_string(FileAccess.get_file_as_string(SHOP_DATA))
var signs: Dictionary = {}
var _last_sign: Dictionary = {}
var openings: int = 0
var advert_placed: bool = false


## Share the same boundary between the cut wall, the sign system and the kit.
static func serves(info: Dictionary, a: Vector2, b: Vector2) -> bool:
	return info.kind == "shops" and CityMap.bays(a.distance_to(b))>0


## Use the same paint on the single distant wall and the detailed bays.
static func distant_colour(value: int) -> Color:
	var number: int = value ^ (value >> 5)
	var colour := Color(COATS[number%COATS.size()]).srgb_to_linear()
	colour.a = float(number%127)/127.
	return colour


## One shared mesh per part and street cell, including one atlas for all lettering.
func setup(map: CityMap, yards: TownYards) -> void:
	var scene := (load("res://assets/buildings/shop_parts.glb") as PackedScene).instantiate()
	for node in scene.get_children():
		if node is MeshInstance3D:
			parts[String(node.name)] = node.mesh
	scene.free()
	parts["Mural"] = parts["Plaster"]
	parts["Sign"] = parts["Plaster"]
	parts["Tower"] = parts["Plaster"]
	parts["Dial"] = parts["Plaster"]
	_face.shader = preload("res://world/city/clock_face.gdshader")
	_process(0.)
	var tower := ShaderMaterial.new()
	tower.shader = preload("res://world/city/tower_glass.gdshader")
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
		mm.use_custom_data = label in ["Sign","Tower"]
		mm.mesh = parts[label]
		mm.instance_count = group.size()
		for i in group.size():
			mm.set_instance_transform(i,group[i][0])
			mm.set_instance_color(i,group[i][1])
			if mm.use_custom_data:
				mm.set_instance_custom_data(i,Color(group[i][2],0,0,1))
		var draw := MultiMeshInstance3D.new()
		draw.multimesh = mm
		draw.material_override = mural if label=="Mural" else (plaster if label=="Plaster" else enamel)
		if label=="Sign":
			draw.material_override = lettering
		elif label in ["Display","Half","Bars","Balcony"]:
			draw.material_override = glass
		if label=="Dial":
			draw.material_override = _face
		if label=="Tower":
			draw.material_override = tower
		if key.ends_with("/hero"):
			draw.set_instance_shader_parameter("landmark",1.0)
			draw.visibility_range_end = 400.
		else:
			# Range tests use the batch centre. Include the half-diagonal and roof height.
			draw.visibility_range_end = DETAIL_END+minf(CELL*.93,mm.get_aabb().size.length()*.5+2.)
		add_child(draw)
	batches.clear()
	if _bench != Transform3D.IDENTITY:
		_customer = Person.new()
		add_child(_customer)
		_customer.setup(14)
		_customer.transform = _bench.rotated_local(Vector3.UP,PI)
		_customer.seat = .46
		_customer.sitting = true
		_customer.pose(0.)
	var body := StaticBody3D.new()
	var hit := CollisionShape3D.new()
	var cylinder := CylinderShape3D.new()
	cylinder.radius = 2.27
	cylinder.height = 9.9
	hit.shape = cylinder
	body.position = Vector3(CLOCK.x,map.ground_at(CLOCK)+5.,CLOCK.y)
	body.add_child(hit)
	add_child(body)


## Group by part and 100 metre cell for frustum culling.
func _put(label: String, frame: Transform3D, pos: Vector3, size: Vector3, tint: Color = Color.WHITE, tile: int = 0) -> void:
	var pose := frame * Transform3D(Basis.from_scale(size),pos)
	var key := "%s/%d/%d" % [label,floori(pose.origin.x/CELL),floori(pose.origin.z/CELL)]
	if _landmark:
		key += "/hero"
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
	var parapet: float = parapets[row[5]]
	_wall(frame,0,GROUND,span,upper+parapet,pale)
	_put("Plaster",frame,Vector3(0,GROUND-.04,.11),Vector3(span,.14,.24),cream)
	if awning:
		for j in cells+1:
			var foot: float = (span-.16)*(float(j)/cells-.5)
			_put("Plaster",frame,Vector3(foot,.105,1.58),Vector3(.18,.23,.18),Color(.23,.19,.15))
		_put("Plaster",frame,Vector3(0,2.69,1.697),Vector3(span,.135,.09),coat)
	# Two to three bays under one proprietor. Keep names unique within the street.
	var shops: int = maxi(1,cells/2)
	var index: int = 0
	var section: int = -1
	var goods: int = 0
	# One customer at the fabric row, beside the entry and clear of the stairs.
	if awning and mid.distance_to(Vector2(47,134))<3. and cells>=4:
		var local := Vector3(width*.5*(cells-1)-.51,0,.78)
		var seat: Vector3 = frame*local
		if _unoccupied(yards,Vector2(seat.x,seat.z)):
			_bench = frame*Transform3D(Basis.IDENTITY,local)
			_put("Plaster",_bench,Vector3(0,.43,0),Vector3(1.28,.065,.43),Color(.31,.12,.044))
			for side: int in [-1,1]:
				_put("Plaster",_bench,Vector3(side*.54,.2,0),Vector3(.09,.42,.35),Color(.06,.08,.068))
			goods += 1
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
			# Without a veranda the goods stand between two doors, off the steps of both and of the house.
			var beside: float = .89 if awning else width*.5
			var on_steps: bool = not awning and yards.door_steps.get(row[5],0)>0 and absf(x+beside)<1.72
			var goods_at: Vector2 = anchor+Vector2(n.y,-n.x)*beside+n*.73
			if goods<3 and not on_steps and yards.is_free(goods_at,.43,row[5]) and _unoccupied(yards,goods_at):
				goods += 1
				var display := Vector3(x+beside,0. if awning else map.ground_at(goods_at)-floor_y,.73)
				if trade=="hardware":
					for broom in 3:
						var point := display+Vector3((broom-1)*.18,0,0)
						_put("Plaster",frame,point+Vector3.UP*.72,Vector3(.032,1.35,.032),Color(.27,.12,.038))
						_put("Plaster",frame,point+Vector3.UP*.13,Vector3(.16,.26,.14),Color(.67,.42,.09))
				else:
					_put(_goods(trade),frame,display,Vector3.ONE)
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
			_put("Plaster",frame,Vector3(x,2.99,.31),Vector3(width,.115,.63),pale)
		if towers.has(row[5]):
			continue
		for level in range(1,floors):
			var y := GROUND+(level-1)*CityMap.FLOOR
			var rhythm: int = number%3
			var kind: String = WINDOWS[(rhythm+level+(i if rhythm==0 else i/2))%3]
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


## Avoid repeating the same shop name within the next sixty metres.
func _sign(frame: Transform3D, seed_value: int, x: float, w: float) -> int:
	var index: int = seed_value%SIGN_COUNT
	var centre: Vector3 = frame * Vector3(x,0,0)
	for probe in SIGN_COUNT:
		if not _last_sign.has(index) or centre.distance_squared_to(_last_sign[index])>3600.:
			break
		index = (index+1)%SIGN_COUNT
	_last_sign[index] = centre
	signs[centre] = index
	_put("Sign",frame,Vector3(x,3.46,.28),Vector3(w-.04,.58,.56),Color.WHITE,index%SIGN_COUNT)
	return index%SIGN_COUNT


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
	_bench = Transform3D.IDENTITY
	signs.clear()
	_last_sign.clear()
	advert_placed = false
	bays_built = 0
	batches.clear()
	towers.clear()
	var all: Array = map.buildings()
	var fitted: Dictionary = {}
	var modelled := map.landmark_buildings()
	for index in all.size():
		var building: Dictionary = all[index]
		if int(building.floors)<4 or modelled.has(index):
			continue
		var centre := Vector2.ZERO
		for p: Array in building.shape:
			centre += Vector2(p[0],p[1])/building.shape.size()
		if centre.distance_to(CLOCK)<CLOCK_RADIUS:
			towers[index] = true
	for row: Array in yards.trading_fronts():
		var info: Dictionary = all[row[5]]
		if serves(info,row[0],row[1]):
			fitted[row[5]] = true
			_front(row,info,yards,map)
			for p: Array in info.shape:
				if Vector2(p[0],p[1]).distance_to(PIER_WALL)<9.:
					_landmark = true
					_pier(info,map.floor_of(row[5]),map)
					_landmark = false
					break
	_clock(map)
	for index: int in towers:
		_tower(map,index,all[index],fitted.has(index))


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


## Around the traffic island the tall blocks keep their skyline and their service doors.
## Projecting floor slabs throw real shade across the ribbon windows.
func _tower(map: CityMap, index: int, info: Dictionary, fitted: bool) -> void:
	var ring := PackedVector2Array()
	for p: Array in info.shape:
		ring.append(Vector2(p[0],p[1]))
	var floor_y: float = map.floor_of(index)
	var first: float = GROUND if fitted else CityMap.FLOOR
	var levels: int = int(info.floors)-1
	var h: float = CityMap.FLOOR*levels
	var roof: float = first+h
	var jade := Color("256463").srgb_to_linear()
	var clay := Color("ac5635").srgb_to_linear()
	var ivory := Color("f3e5c9").srgb_to_linear()
	var accent: Color = jade if levels%2==0 else clay
	var vertical: bool = levels>=7 or levels==3
	var named: bool = not fitted
	var front: int = map.shop_side(index) if fitted else map.front_of(index)
	_landmark = true
	for edge in ring.size():
		var a: Vector2 = ring[edge]
		var b: Vector2 = ring[(edge+1)%ring.size()]
		var n := CityMap.outward(ring,edge)
		var mid := (a+b)*.5
		var frame := Transform3D(Basis(Vector3(n.y,0,-n.x),Vector3.UP,Vector3(n.x,0,n.y)),Vector3(mid.x,floor_y,mid.y))
		var w := a.distance_to(b)
		if w<.35:
			continue
		if fitted and edge!=front and w>5.8 and n.dot((CLOCK-mid).normalized())>-.18:
			_arcade(frame,w,index+edge,first,accent)
		# Recessed strip glazing sits behind vertical concrete fins or horizontal brise-soleil.
		var field: Color = accent if vertical else ivory
		if w>2.8:
			_put("Tower",frame,Vector3(0,first+h*.5,.041),Vector3(w,h,.05),field,index)
		else:
			_wall(frame,0,first,w,h,accent)
		_put("Plaster",frame,Vector3(0,roof+.39,.06),Vector3(w,.78,.14),accent)
		_put("Plaster",frame,Vector3(0,roof+.79,.21),Vector3(w+.12,.16,.63),ivory)
		_put("Plaster",frame,Vector3(0,first+.07,.32),Vector3(w,.25,.72),accent)
		if w<2.8:
			continue
		for j in levels:
			var y: float = first+(j+.85)*CityMap.FLOOR
			var reach: float = .34 if vertical else .76
			_put("Plaster",frame,Vector3(0,y,reach*.5),Vector3(w,.135,reach),ivory)
			if j>0 and j%3==1 and w>11. and not named:
				for offset in [-.32,.32]:
					var unit := Vector3(offset*w,first+j*CityMap.FLOOR,.25)
					_put("Balcony",frame,unit,Vector3(1.17,1,1))
					if offset>0:
						_put("Laundry",frame,unit,Vector3.ONE)
			if not vertical:
				_put("Plaster",frame,Vector3(0,y-.19,.26),Vector3(w,.066,.51),accent)
		var bays: int = maxi(1,roundi(w/(2.68 if vertical else 5.3)))
		for j in bays+1:
			var x: float = (float(j)/bays-.5)*(w-.21)
			var fin: float = .65 if vertical else .31
			_put("Plaster",frame,Vector3(x,first+h*.5,.5*fin),Vector3(.19,h+.18,fin),ivory if vertical else accent)
		if w>9:
			# Centre a screened stairwell between two raised pilasters.
			var stair: float = w*.22 if vertical else -w*.23
			_put("Plaster",frame,Vector3(stair,first+h*.5+.63,.245),Vector3(2.36,h+1.26,.42),accent)
			for j in 6:
				_put("Plaster",frame,Vector3(stair+(j-2.5)*.39,first+h*.5+.68,.49),Vector3(.115,h+1.36,.4),ivory)
			_put("Plaster",frame,Vector3(stair,roof+1.4,.38),Vector3(2.65,.17,.88),ivory)
		if named and w>6.:
			_put("Plaster",frame,Vector3(0,first-.035,.54),Vector3(w,.15,1.1),ivory)
	_landmark = false

## The game exposes lighting periods, not a calendar. Advance with simulation time
## from the representative hour of each period, including after waiting or resting.
const HOURS = {&"day": 16.0, &"dusk": 18.5, &"night": 21.0}
var _period: StringName = &""
var _seconds: float = 0.0
var _last_minute: int = -1
var _face := ShaderMaterial.new()


func _process(delta: float) -> void:
	if _customer != null:
		_check_view -= delta
		if _check_view<=0.:
			_check_view = .25
			var camera: Camera3D = get_viewport().get_camera_3d()
			_customer.visible = camera!=null and camera.global_position.distance_squared_to(_customer.global_position)<DETAIL_END*DETAIL_END
		if _customer.visible:
			_customer.pose(delta)
	if _period != TimeOfDay.current:
		_period = TimeOfDay.current
		_seconds = float(HOURS.get(_period,16.))*3600.
	_seconds += delta
	var minute: int = floori(_seconds/60.)
	if minute != _last_minute:
		_face.set_shader_parameter("minutes",float(minute))
		_last_minute = minute


## The mission marker is on the approach. Keep all furniture within the traffic island.
func _clock(map: CityMap) -> void:
	var frame := Transform3D(Basis(Vector3.UP,PI*.25),Vector3(CLOCK.x,map.ground_at(CLOCK)+CityMap.KERB,CLOCK.y))
	# As the real one: white, narrowing in steps, red lines up its sides, a grey box on top.
	var white := Color("ece7da").srgb_to_linear()
	var red := Color("a8402f").srgb_to_linear()
	var dark := Color("22241f").srgb_to_linear()
	_landmark = true
	_put("Island",frame,Vector3.ZERO,Vector3.ONE)
	for tier: Array in [[.42,.30,3.,white],[.72,2.30,2.5,white],[3.02,.14,2.62,white],[3.16,2.70,2.05,white],[5.86,2.20,1.82,white],[8.06,1.,1.58,white],[9.06,.25,.5,red],[9.31,1.22,1.22,Color("9b9b98").srgb_to_linear()]]:
		var w: float = tier[2]
		_put("Plaster",frame,Vector3(0,tier[0]+tier[1]*.5,0),Vector3(w,tier[1],w),tier[3])
	for i in 4:
		var face := frame*Transform3D(Basis(Vector3.UP,i*PI*.5),Vector3.ZERO)
		_put("Plaster",face,Vector3(0,7.2,.93),Vector3(1.42,1.42,.1),white)
		_put("Dial",face,Vector3(0,7.2,.99),Vector3(1.24,1.24,.05))
		for side in [-1,1]:
			for piece: Array in [[3.16,2.7,1.025],[5.86,.6,.91],[7.93,.13,.91],[8.06,1.,.79]]:
				_put("Plaster",face,Vector3(side*.36,piece[0]+piece[1]*.5,piece[2]),Vector3(.1,piece[1],.05),red)
		_put("Plaster",face,Vector3(0,1.5,1.25),Vector3(1.16,1.56,.06),red)
		_put("Plaster",face,Vector3(0,1.46,1.265),Vector3(.94,1.44,.06),dark)
		for k in 6:
			_put("Plaster",face,Vector3(lerpf(-.38,.38,k/5.),1.46,1.29),Vector3(.035,1.44,.05),white)
		_put("Plaster",face,Vector3(0,2.64,1.25),Vector3(1.16,.44,.04),red)
		_put("Plaster",face,Vector3(0,2.64,1.26),Vector3(1.04,.32,.04),white)
	_landmark = false


## The service entrance stays on the map front. Turn glazed display bays around
## the retail corner rather than moving traders or their collision planes.
func _arcade(frame: Transform3D, w: float, seed_value: int, level: float, colour: Color) -> void:
	var bays: int = maxi(1,roundi(w/3.45))
	_wall(frame,0,0,w,level,colour)
	for i in bays:
		var x: float = (i+.5-bays*.5)*w/bays
		_put("Half" if i%3==1 else "Display",frame,Vector3(x,0,.025),Vector3(w/bays/PANEL,1,1))
		if i%2==0:
			var span: int = mini(2,bays-i)
			_sign(frame,seed_value+i,x+.5*(span-1)*w/bays,w*span/bays)
		if i%3!=1:
			_put("Balcony",frame,Vector3(x,level,.048),Vector3(w/bays/PANEL,1,1))
			if i%4==0:
				_put("Laundry",frame,Vector3(x,level,.048),Vector3(w/bays/PANEL,1,1))
