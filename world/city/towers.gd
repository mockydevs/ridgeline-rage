class_name CityTowers
extends Node3D
## The tall buildings of a big city, on their real outlines and as high as they are: walls by tower_wall.gdshader, a parapet,
## awnings and canopies over the shops, and on the roof what stands there: the head of the stairs and lifts, water tanks, masts on the highest.
## Everything is gathered in squares, each one mesh, so that what is out of sight costs nothing.

const LEAST: int = 2 ## floors from which a building is one of these
const CELL: float = 240.0 ## m
const GROUND: float = 4.4 ## m, the ground floor; the shader has the same
const STOREY: float = 3.3 ## m, where nobody has measured
const PARAPET: float = 1.1 ## m
const BAY: float = 4.2 ## m, about as wide as a shop; the shader has the same
const SIGNS: int = 60 ## boards in nairobi_signs.png; board n has the trade n % 12
const AWNING: float = 1.25 ## m an awning comes out from the wall
const CANOPY: float = 1.9 ## m, and a canopy of concrete along the whole house
const CANVAS: Array[Color] = [Color(0.55, 0.10, 0.09), Color(0.08, 0.26, 0.17), Color(0.10, 0.18, 0.38), Color(0.72, 0.42, 0.06), Color(0.36, 0.09, 0.22)]
const COATS: Array[Color] = [Color(0.80, 0.76, 0.68), Color(0.72, 0.70, 0.66), Color(0.86, 0.82, 0.74), Color(0.66, 0.60, 0.52), Color(0.78, 0.68, 0.54),
		Color(0.88, 0.87, 0.84), Color(0.62, 0.62, 0.61), Color(0.74, 0.58, 0.46), Color(0.70, 0.74, 0.74), Color(0.83, 0.75, 0.60)]

static var _look: ShaderMaterial
static var _lit: float = 0.0 ## kept, as night may fall before the towers stand


static func is_one(building: Dictionary) -> bool:
	return int(building["floors"]) >= LEAST


## The map gives colours as names, which are far too loud for paint in the sun.
static func _weathered(paint: Color) -> Color:
	paint.s = minf(paint.s * 0.75, 0.42)
	paint.v = clampf(paint.v, 0.25, 0.88)
	return paint


## Metres from the pavement to the roof.
static func height_of(building: Dictionary) -> float:
	return float(building["high"]) if building.has("high") else GROUND + STOREY * (int(building["floors"]) - 1)


static func light(part: float) -> void:
	_lit = part
	if _look != null:
		_look.set_shader_parameter(&"evening", part)


## which: numbers of the buildings to draw.
func build(map: CityMap, which: PackedInt32Array) -> void:
	name = "Towers"
	if _look == null:
		_look = ShaderMaterial.new()
		_look.shader = preload("res://world/city/tower_wall.gdshader")
		_look.set_shader_parameter(&"signs", preload("res://assets/buildings/nairobi_signs.png"))
		_look.set_shader_parameter(&"windows", preload("res://assets/buildings/shop_windows.jpg"))
		light(_lit)
	var cells: Dictionary[Vector2i, Array] = {}
	for index: int in which:
		var first: Array = map.buildings()[index]["shape"][0]
		(cells.get_or_add(Vector2i((Vector2(first[0], first[1]) / CELL).floor()), []) as Array).append(index)
	var work: Array[Callable] = []
	for cell: Vector2i in cells:
		work.append(_draw.bind(map, cells[cell], Vector3((cell.x + 0.5) * CELL, 0.0, (cell.y + 0.5) * CELL)))
	var stuff := StandardMaterial3D.new()
	stuff.vertex_color_use_as_albedo = true
	stuff.roughness = 0.9
	for made: Array in Workers.together(work):
		var mesh: ArrayMesh = (made[0] as SurfaceTool).commit()
		mesh.surface_set_material(0, _look)
		mesh = (made[1] as SurfaceTool).commit(mesh)
		mesh.surface_set_material(1, stuff)
		var shown := MeshInstance3D.new()
		shown.mesh = mesh
		shown.position = made[2]
		add_child(shown)
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var faces := ConcavePolygonShape3D.new()
		faces.set_faces(made[3])
		shape.shape = faces
		body.add_child(shape)
		body.position = made[2]
		add_child(body)


## On another thread: [walls, the rest, where, faces to run into].
static func _draw(map: CityMap, some: Array, home: Vector3) -> Array:
	var walls := SurfaceTool.new()
	walls.begin(Mesh.PRIMITIVE_TRIANGLES)
	walls.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	walls.set_custom_format(1, SurfaceTool.CUSTOM_RG_FLOAT)
	var rest := SurfaceTool.new()
	rest.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	for index: int in some:
		var building: Dictionary = map.buildings()[index]
		var ring := PackedVector2Array()
		var low: float = INF
		var high: float = -INF
		var middle := Vector2.ZERO
		for corner: Array in building["shape"]:
			ring.append(Vector2(corner[0], corner[1]))
			var ground: float = map._land(corner[0], corner[1])
			low = minf(low, ground)
			high = maxf(high, ground)
		for corner: Vector2 in ring:
			middle += corner / ring.size()
		var number: int = building["seed"]
		var floors: int = building["floors"]
		var tall: float = height_of(building)
		var paint: Color = _weathered(Color(String(building["paint"]))).srgb_to_linear() if building.has("paint") else COATS[number % COATS.size()].srgb_to_linear()
		var style: int = _style(building, number)
		var front: int = map.front_of(index)
		# The ground floor is level with the pavement before its front.
		var before: Vector2 = (ring[front] + ring[(front + 1) % ring.size()]) * 0.5
		var foot: float = clampf(map._land(before.x, before.y), low, high) + CityMap.KERB
		var roof: float = foot + tall
		var top: float = roof + PARAPET
		for i: int in ring.size():
			var a: Vector2 = ring[i]
			var b: Vector2 = ring[(i + 1) % ring.size()]
			var long: float = a.distance_to(b)
			var out: Vector2 = CityMap.outward(ring, i)
			var shops: bool = i == front or out.dot(CityMap.outward(ring, front)) > -0.2 or _on_a_street(map, (a + b) * 0.5, out)
			var rise := Vector2(_rise(map, a + out, foot, tall), _rise(map, b + out, foot, tall))
			walls.set_custom(1, Color(rise.x, rise.y, 0.0))
			walls.set_normal(Vector3(b.y - a.y, 0.0, a.x - b.x).normalized())
			walls.set_color(paint)
			walls.set_uv2(Vector2(long, tall + PARAPET))
			walls.set_custom(0, Color((tall - GROUND) / maxi(floors - 1, 1), style, float(number % 997) / 997.0, 1.0 + i % 40 if shops else 0.0))
			if shops and long > 2.2:
				_shade(rest, map, a, b, out, foot, home, number, 1 + i % 40, paint, rise)
			for corner: Vector3 in [Vector3(b.x, top, b.y), Vector3(a.x, top, a.y), Vector3(a.x, low - 0.3, a.y),
					Vector3(b.x, top, b.y), Vector3(a.x, low - 0.3, a.y), Vector3(b.x, low - 0.3, b.y)]:
				walls.set_uv(Vector2(long if corner.x == b.x and corner.z == b.y else 0.0, corner.y - foot))
				walls.add_vertex(corner - home)
				faces.append(corner - home)
			_parapet(rest, a, b, top, home, paint)
		rest.set_normal(Vector3.UP)
		rest.set_color(Color(0.17, 0.165, 0.155))
		for i: int in Geometry2D.triangulate_polygon(ring):
			var p := Vector3(ring[i].x, roof, ring[i].y) - home
			rest.add_vertex(p)
			faces.append(p)
		if Geometry2D.is_point_in_polygon(middle, ring):
			_on_the_roof(rest, ring, Vector3(middle.x, roof, middle.y) - home, floors, number, paint)
	return [walls, rest, home, faces]


## The shop in a bay of a wall this long: x the first of its bays, y how many, z its board, w 1 if its shutter is down.
## side: which side of the house, from 1 on.
static func shop_at(number: int, side: int, bay: int, many: int) -> Vector4i:
	var own: int = number % 997
	var pair: int = bay / 2
	var both: bool = (own * 7 + pair * 13 + side * 5) % 5 < 2 and pair * 2 + 1 < many
	var shop: int = pair * 2 + (0 if both else bay % 2) + side * 23
	return Vector4i(pair * 2 if both else bay, 2 if both else 1, (own * 11 + shop * 7) % SIGNS, int((own * 3 + shop * 17) % 9 == 0))


## On a hill: how far the floor of a shop lies over that of its house, level with the pavement at its higher end.
static func floor_of(rise: Vector2, shop: Vector4i, many: int) -> float:
	return maxf(lerpf(rise.x, rise.y, float(shop.x) / many), lerpf(rise.x, rise.y, float(shop.x + shop.y) / many))


static func _rise(map: CityMap, at: Vector2, foot: float, tall: float) -> float:
	return clampf(map._land(at.x, at.y) + CityMap.KERB - foot, -2.0, maxf(tall - GROUND, 0.0))


## Whether people pass before the middle of a wall; the fields of the map reach only 4 m.
static func _on_a_street(map: CityMap, middle: Vector2, out: Vector2) -> bool:
	for far: float in [2.0, 6.0, 10.0, 14.0]:
		var at: Vector2 = middle + out * far
		if map.street_clearance(Vector3(at.x, 0.0, at.y)) < 3.5:
			return true
	return false


## What keeps sun and rain off those who look into the windows.
static func _shade(rest: SurfaceTool, map: CityMap, a: Vector2, b: Vector2, out: Vector2, foot: float, home: Vector3, number: int, side: int, paint: Color, rise: Vector2) -> void:
	var long: float = a.distance_to(b)
	var along := Vector3(b.x - a.x, 0.0, b.y - a.y) / long
	var away := Vector3(out.x, 0.0, out.y)
	var corner: Vector3 = Vector3(a.x, foot, a.y) - home
	if number % 4 == 0 and long > 8.0 and absf(rise.x - rise.y) < 0.3 and _is_free(map, a, b, out, foot, CANOPY):
		var turned := Basis(along, Vector3.UP, along.cross(Vector3.UP))
		ParkMesh.box(rest, corner + along * long * 0.5 + away * CANOPY * 0.5 + Vector3.UP * (4.27 + maxf(rise.x, rise.y)), Vector3(long, 0.2, CANOPY), paint.lightened(0.08), turned)
		return
	var many: int = maxi(floori(long / BAY + 0.3), 1)
	var wide: float = long / many
	var bay: int = 0
	while bay < many:
		var shop: Vector4i = shop_at(number, side, bay, many)
		var from: float = shop.x * wide + 0.12
		var to: float = (shop.x + shop.y) * wide - 0.12
		bay += shop.y
		if (number + shop.z) % 5 > 1 or not _is_free(map, a.lerp(b, from / long), a.lerp(b, to / long), out, foot + floor_of(rise, shop, many), AWNING):
			continue
		# Canvas in stripes, a skirt hanging down in front of it, and both ends closed.
		var canvas: Color = CANVAS[shop.z % CANVAS.size()]
		var stripes: int = maxi(roundi((to - from) / 0.42), 3) | 1
		var high: float = floor_of(rise, shop, many)
		var up: Vector3 = Vector3.UP * (high + 3.14)
		var down: Vector3 = Vector3.UP * (high + 2.58) + away * AWNING
		var slant: Vector3 = (away * 0.56 + Vector3.UP * AWNING).normalized()
		for n: int in stripes:
			var left: Vector3 = corner + along * lerpf(from, to, float(n) / stripes)
			var right: Vector3 = corner + along * lerpf(from, to, float(n + 1) / stripes)
			var colour: Color = canvas if n % 2 == 0 or shop.z % 3 == 0 else Color(0.66, 0.63, 0.55)
			for face: float in [1.0, -1.0]:
				var push: Vector3 = slant * 0.004 * face
				ParkMesh.quad(rest, left + up + push, right + up + push, right + down + push, left + down + push, slant * face, colour if face > 0.0 else colour.darkened(0.45))
				push = away * 0.004 * face
				ParkMesh.quad(rest, left + down + push, right + down + push, right + down + push + Vector3.DOWN * 0.2, left + down + push + Vector3.DOWN * 0.2, away * face, colour if face > 0.0 else colour.darkened(0.45))
		for end: float in [from, to]:
			var at: Vector3 = corner + along * end
			for face: float in [1.0, -1.0]:
				ParkMesh.triangle(rest, at + up + along * 0.004 * face, at + down + along * 0.004 * face, at + away * 0.02 + Vector3.UP * (high + 2.58) + along * 0.004 * face, along * face, canvas)


## Room for something `far` out of the wall: over the pavement and not over the road, and over the heads.
static func _is_free(map: CityMap, a: Vector2, b: Vector2, out: Vector2, foot: float, far: float) -> bool:
	for part: float in [0.0, 0.5, 1.0]:
		var at: Vector2 = a.lerp(b, part) + out * far
		if map.road_clearance(Vector3(at.x, 0.0, at.y)) < 0.4 or map._land(at.x, at.y) > foot + 0.2:
			return false
	return true


## 0 a frame of concrete, 1 bands of windows, 2 fins, 3 glass, 4 plaster with windows.
static func _style(building: Dictionary, number: int) -> int:
	if building["kind"] == "flats":
		return 4 if number % 3 > 0 else 0
	var floors: int = building["floors"]
	if floors < 5:
		return [4, 4, 0, 1][number % 4]
	return [0, 1, 2, 3, 1, 0, 3, 2][number % 8] if floors >= 12 else [0, 1, 4, 0, 2, 1, 4, 3][number % 8]


## The inner side and the coping of the low wall round a roof.
static func _parapet(rest: SurfaceTool, a: Vector2, b: Vector2, top: float, home: Vector3, paint: Color) -> void:
	var inward: Vector2 = Vector2(a.y - b.y, b.x - a.x).normalized() * 0.25
	var out := Vector3(inward.x, 0.0, inward.y).normalized()
	var a1 := Vector3(a.x, top, a.y) - home
	var b1 := Vector3(b.x, top, b.y) - home
	var in_ := Vector3(inward.x, 0.0, inward.y)
	ParkMesh.quad(rest, a1, b1, b1 + in_, a1 + in_, Vector3.UP, paint.lightened(0.12))
	ParkMesh.quad(rest, a1 + in_, b1 + in_, b1 + in_ + Vector3.DOWN * PARAPET, a1 + in_ + Vector3.DOWN * PARAPET, out, paint.darkened(0.15))


static func _on_the_roof(rest: SurfaceTool, ring: PackedVector2Array, at: Vector3, floors: int, number: int, paint: Color) -> void:
	var long: Vector2 = Vector2.RIGHT
	var area: float = 0.0
	for i: int in ring.size():
		var side: Vector2 = ring[(i + 1) % ring.size()] - ring[i]
		area += ring[i].cross(ring[(i + 1) % ring.size()]) * 0.5
		if side.length() > long.length():
			long = side
	area = absf(area)
	var turned := Basis.looking_at(Vector3(long.x, 0.0, long.y).normalized())
	var size: float = clampf(sqrt(area) * 0.32, 2.5, 11.0)
	var high: float = 3.0 if floors < 12 else 5.5
	ParkMesh.box(rest, at + Vector3.UP * high * 0.5, Vector3(size * 0.8, high, size * 1.2), paint.darkened(0.08), turned)
	ParkMesh.box(rest, at + Vector3.UP * (high + 0.1), Vector3(size * 0.8 + 0.5, 0.2, size * 1.2 + 0.5), paint.lightened(0.1), turned)
	if floors < 4 and number % 3 > 0:
		return
	for n: int in 1 + number % 3:
		var tank: Vector3 = at + turned * Vector3(size * 0.4 - 1.2 * n, high + 0.2, 0.0)
		ParkMesh.post(rest, tank, 1.5, 0.62, 0.55, 10, Color(0.02, 0.02, 0.022))
	if floors >= 14 and number % 2 == 0:
		ParkMesh.post(rest, at + Vector3.UP * high, 7.0 + number % 9, 0.12, 0.03, 6, Color(0.45, 0.10, 0.07))
