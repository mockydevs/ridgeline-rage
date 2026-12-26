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

static func selected(a: Vector2, b: Vector2) -> bool:
	var mid := (a+b)*0.5
	var near := Geometry2D.get_closest_point_to_segment(mid,Vector2(57,196),Vector2(2,78))
	return mid.distance_to(Vector2(-735,485))<30.0 or mid.distance_to(near)<34.0 or mid.distance_to(Vector2(-45,-23))<64.0

func setup(map: CityMap, yards: TownYards) -> void:
	var scene := (load("res://assets/buildings/shop_parts.glb") as PackedScene).instantiate()
	for node in scene.get_children():
		if node is MeshInstance3D:
			parts[String(node.name)] = node.mesh
	scene.free()
	parts["Mural"] = parts["Plaster"]
	layout(map,yards)
	var mural := ShaderMaterial.new()
	mural.shader = preload("res://world/city/pier_paint.gdshader")
	var enamel := ShaderMaterial.new()
	enamel.shader = preload("res://world/city/shop_joinery.gdshader")
	var plaster := ShaderMaterial.new()
	plaster.shader = preload("res://world/city/shop_plaster.gdshader")
	for key: String in batches:
		var group: Array = batches[key]
		var label := key.get_slice("/",0)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = parts[label]
		mm.instance_count = group.size()
		for i in group.size():
			mm.set_instance_transform(i,group[i][0])
			mm.set_instance_color(i,group[i][1])
		var draw := MultiMeshInstance3D.new()
		draw.multimesh = mm
		draw.material_override = mural if label=="Mural" else (plaster if label=="Plaster" else enamel)
		add_child(draw)
	batches.clear()

func _put(label: String, frame: Transform3D, pos: Vector3, size: Vector3, tint: Color = Color.WHITE) -> void:
	var pose := frame * Transform3D(Basis.from_scale(size),pos)
	var key := "%s/%d/%d" % [label,floori(pose.origin.x/100.),floori(pose.origin.z/100.)]
	if not batches.has(key):
		batches[key] = []
	batches[key].append([pose,tint])

func _front(row: Array, info: Dictionary, yards: TownYards, map: CityMap) -> void:
	var a: Vector2 = row[0]
	var b: Vector2 = row[1]
	var n: Vector2 = row[2]
	var mid := (a+b)*.5
	var span := a.distance_to(b)
	var cells := CityMap.bays(span)
	var width := (span-.8)/cells
	var basis := Basis(Vector3(n.y,0,-n.x),Vector3.UP,Vector3(n.x,0,n.y))
	var frame := Transform3D(basis,Vector3(mid.x,row[4],mid.y))
	var number := int(info.seed) ^ (int(info.seed) >> 5)
	var floors := int(info.floors)
	var coat := Color(COATS[number%COATS.size()]).srgb_to_linear()
	var pale := Color(UPPER[(number/7)%UPPER.size()]).srgb_to_linear()
	var cream := Color("f3e5bf").srgb_to_linear()
	var awning: bool = row[3]>0
	count += 1
	_put("Plaster",frame,Vector3(0,1.88,.008),Vector3(span,3.84,.014),coat)
	if floors>1:
		_put("Plaster",frame,Vector3(0,3.8+1.6*(floors-1),.008),Vector3(span,3.2*(floors-1),.014),pale)
	_put("Plaster",frame,Vector3(0,3.76,.11),Vector3(span,.14,.24),cream)
	if awning:
		_put("Plaster",frame,Vector3(0,2.69,1.697),Vector3(span,.135,.09),coat)
	for i in cells:
		var x := (i-(cells-1)*.5)*width
		var anchor := mid+Vector2(n.y,-n.x)*x
		var clear := true
		for k in [-.45,0.,.45]:
			if yards.house_at(anchor+Vector2(n.y,-n.x)*float(k)*width+n*.24,row[5])>=0:
				clear = false
		if not clear:
			continue
		bays_built += 1
		var door: String = DOORS[(number+i*3)%4] if i!=number%cells else "Display"
		_put(door,frame,Vector3(x,0,.012),Vector3(width/3.,1,1))
		_put("Plaster",frame,Vector3(x,2.98,.105),Vector3(width-.05,.14,.19),cream)
		if not awning:
			# Fit the threshold to the slope. Leave TownYards' covered platforms alone.
			var rise := float(row[4])-map.ground_at(anchor+n*.65)
			var steps := clampi(ceili(rise/.18),1,5)
			var run := .30*steps
			if door!="Shut" and yards.is_free(anchor+n*run,.74,row[5]):
				for k in steps:
					var depth := run-.3*k
					var h := rise*(k+1)/steps
					_put("Plaster",frame,Vector3(x,h*.5-rise-.06,depth*.5),Vector3(1.48,h+.12,depth),Color(.32,.28,.22))
			_put("Plaster",frame,Vector3(x,3.035,.4),Vector3(width,.115,.82),pale)
		for level in range(1,floors):
			var y := 3.8+(level-1)*3.2
			var kind: String = WINDOWS[(number/3+i/2+level)%3]
			if kind=="Balcony" and not yards.is_free(anchor+n, .15,row[5]):
				kind = "Bars"
			_put(kind,frame,Vector3(x,y,.012),Vector3(width/3.,1,1))
	# A second, painted fascia above the small boards already placed by TownYards.
	var chunks := maxi(1,roundi(span/7.))
	for j in chunks:
		var w := span/chunks
		var x := (j-(chunks-1)*.5)*w
		var label := "Letters%02d" % ((number+5*j)%12)
		var bounds: AABB = parts[label].get_aabb()
		var scale_by := minf((w-.55)/bounds.size.x,.39/bounds.size.y)
		_put("Plaster",frame,Vector3(x,3.39,.061),Vector3(w-.09,.59,.086),coat*.62)
		_put(label,frame,Vector3(x,3.39,.111)-bounds.get_center()*scale_by,Vector3.ONE*scale_by,cream)



func layout(map: CityMap, yards: TownYards) -> void:
	count = 0
	bays_built = 0
	batches.clear()
	for row: Array in yards._fronts:
		var info: Dictionary = map.buildings()[row[5]]
		if info.kind == "shops" and int(info.floors)<=3 and selected(row[0],row[1]):
			_front(row,info,yards,map)
			if int(info.seed)==56750:
				_pier(info,row[4],map)


func _pier(info: Dictionary, floor_y: float, map: CityMap) -> void:
	# West end of the warehouse row. The street entrance stays on the long face.
	var ring := PackedVector2Array()
	for p: Array in info.shape:
		ring.append(Vector2(p[0],p[1]))
	var n := CityMap.outward(ring,3)
	var at := (ring[3]+ring[0])*.5
	var w := ring[3].distance_to(ring[0])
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
