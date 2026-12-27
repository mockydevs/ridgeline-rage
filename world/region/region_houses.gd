class_name RegionHouses
extends Node3D
## The houses of a place in the country, on the ground plan of the real ones: plastered walls (the shader
## of the towns by the lake), roofs of iron sheets, and shops with a canopy where one stands at a road.
## source/bake.js finds their rectangles and keeps them off roads, trails and water. Which house has
## which paint is made up. Drawn in big squares, built on the other cores while the place loads.

const CELL: float = 512.0 ## m, the squares they are drawn in
const FLOOR: float = 3.0 ## m from floor to floor
const EAVES: float = 0.5 ## m a roof reaches over the wall
const SILL: float = 0.18 ## m the floor stands over the ground in front of the door
const RISE_MOST: float = 2.6 ## m
const CANOPY: float = 1.7 ## m a shop's canopy reaches out
const WALLS_TO: float = 1500.0 ## m
const SHADOWS: bool = true

## One house, from its line in map.json.
class House extends RefCounted:
	var at: Vector2
	var out: Vector2 ## from its middle to its front
	var along: Vector2 ## to the right of somebody who looks at its front
	var long: float ## m of its front
	var deep: float
	var floors: int
	var shop: bool
	var number: int
	var low: float ## m, the lowest ground under its corners
	var inside: float ## m, its floor

	func _init(line: Array, height: Callable, n: int) -> void:
		at = Vector2(line[0], line[1])
		out = Vector2(sin(line[2]), cos(line[2]))
		along = Vector2(out.y, -out.x)
		long = line[3]
		deep = line[4]
		floors = int(line[5])
		shop = int(line[6]) == 1
		number = absi(hash(Vector3i(roundi(at.x * 10.0), roundi(at.y * 10.0), n)))
		low = INF
		var front: float = -INF
		for corner: Vector2 in corners():
			var y: float = height.call(Vector3(corner.x, 0.0, corner.y))
			low = minf(low, y)
			if (corner - at).dot(out) > 0.0:
				front = maxf(front, y)
		inside = front + RegionHouses.SILL

	## Front right, front left, back left, back right, seen from the front.
	func corners(more: float = 0.0) -> PackedVector2Array:
		var a: Vector2 = along * (long * 0.5 + more)
		var b: Vector2 = out * (deep * 0.5 + more)
		return PackedVector2Array([at + a + b, at - a + b, at - a - b, at + a - b])

	func roof() -> float:
		return inside + RegionHouses.FLOOR * floors


var houses: Array[House] = []


## `lines` as in map.json; `height` may be called from other threads.
func setup(lines: Array, height: Callable) -> void:
	name = "Houses"
	var cells: Dictionary = {} # cell -> Array of House
	for n: int in lines.size():
		var house := House.new(lines[n], height, n)
		houses.append(house)
		var cell := Vector2i((house.at / CELL).floor())
		if not cells.has(cell):
			cells[cell] = []
		(cells[cell] as Array).append(house)
	for cell: Vector2i in cells:
		_make_solid(cells[cell])
	if DisplayServer.get_name() == "headless":
		return
	var work: Array[Callable] = []
	for cell: Vector2i in cells:
		work.append(_draw.bind(cells[cell], (Vector2(cell) + Vector2(0.5, 0.5)) * CELL))
	var walls := ShaderMaterial.new()
	walls.shader = load("res://world/city/house_wall.gdshader")
	walls.set_shader_parameter(&"storey", FLOOR)
	var sheets: StandardMaterial3D = CityMap.sheet_material()
	for made: Array in Workers.together(work):
		for part: int in 2:
			var instance := MeshInstance3D.new()
			instance.name = "Roofs" if part == 1 else "Walls"
			instance.mesh = (made[part] as SurfaceTool).commit()
			instance.material_override = sheets if part == 1 else walls
			instance.position = Vector3(made[2].x, 0.0, made[2].y)
			if part == 0:
				instance.visibility_range_end = WALLS_TO + CELL * 0.71
			add_child(instance, true)


func _make_solid(list: Array) -> void:
	var body := StaticBody3D.new()
	for house: House in list:
		var box := BoxShape3D.new()
		var tall: float = house.roof() + 0.5 - house.low + 1.0
		box.size = Vector3(house.long, tall, house.deep)
		var owner_id: int = body.create_shape_owner(self)
		body.shape_owner_set_transform(owner_id, Transform3D(Basis(Vector3.UP, atan2(house.out.x, house.out.y)),
				Vector3(house.at.x, house.low - 1.0 + tall * 0.5, house.at.y)))
		body.shape_owner_add_shape(owner_id, box)
	add_child(body, true)


## On another thread: [walls, roofs, middle].
static func _draw(list: Array, middle: Vector2) -> Array:
	var walls := SurfaceTool.new()
	var roofs := SurfaceTool.new()
	walls.begin(Mesh.PRIMITIVE_TRIANGLES)
	roofs.begin(Mesh.PRIMITIVE_TRIANGLES)
	for house: House in list:
		_add_walls(walls, house, middle)
		_add_roof(roofs, house, middle)
	roofs.generate_tangents()
	return [walls, roofs, middle]


static func _add_walls(tool: SurfaceTool, house: House, middle: Vector2) -> void:
	var paint: Color = CityMap.PAINTS[house.number % CityMap.PAINTS.size()].darkened(float(house.number / 7 % 10) * 0.022)
	var ring: PackedVector2Array = house.corners()
	var top: float = house.roof()
	var foot: float = house.low - 0.4
	for i: int in 4:
		# Seen from outside, from b on the left to a on the right.
		var a: Vector2 = ring[i] - middle
		var b: Vector2 = ring[(i + 1) % 4] - middle
		var long: float = a.distance_to(b)
		var out: Vector2 = [house.out, -house.along, -house.out, house.along][i]
		paint.a = float(house.number % 120) / 255.0 + (133.0 / 255.0 if i == 0 and house.shop else 0.0)
		tool.set_normal(Vector3(out.x, 0.0, out.y))
		tool.set_color(paint)
		tool.set_uv2(Vector2(-long if i == 0 else long, top - house.inside))
		for corner: Array in [[b, top, 0.0], [a, top, long], [a, foot, long], [b, top, 0.0], [a, foot, long], [b, foot, 0.0]]:
			tool.set_uv(Vector2(corner[2], corner[1] - house.inside))
			tool.add_vertex(Vector3(corner[0].x, corner[1], corner[0].y))


static func _add_roof(tool: SurfaceTool, house: House, middle: Vector2) -> void:
	var at: PackedVector2Array = house.corners()
	if house.long < house.deep:
		at = PackedVector2Array([at[1], at[2], at[3], at[0]])
	for i: int in 4:
		at[i] -= middle
	# From 0 to 1 is a long side.
	var along: Vector2 = (at[1] - at[0]).normalized()
	var over: Vector2 = (at[3] - at[0]).normalized()
	var wide: float = at[0].distance_to(at[3]) + EAVES * 2.0
	var rise: float = minf(wide * 0.5 * (0.30 + 0.12 * float(house.number % 5) / 4.0), RISE_MOST)
	var top: float = house.roof()
	var eave: float = top - EAVES * rise / (wide * 0.5) + 0.06
	var points: Array[Vector3] = []
	for corner: Vector2 in [at[0] - (along + over) * EAVES, at[1] + (along - over) * EAVES,
			at[2] + (along + over) * EAVES, at[3] + (over - along) * EAVES]:
		points.append(Vector3(corner.x, eave, corner.y))
	var up := Vector3(0.0, rise, 0.0)
	var one: Vector3 = (points[0] + points[3]) * 0.5 + up
	var two: Vector3 = (points[1] + points[2]) * 0.5 + up
	var sheet: Color = CityMap.SHEETS[house.number / 11 % CityMap.SHEETS.size()].darkened(float(house.number % 4) * 0.05)
	tool.set_color(sheet)
	CityMap.slope(tool, [points[0], points[1], two, one])
	CityMap.slope(tool, [points[2], points[3], one, two])
	for side: Array in [[at[3], at[0]], [at[1], at[2]]]:
		var under: Vector2 = (side[0] + side[1]) * 0.5
		CityMap.slope(tool, [Vector3(side[0].x, top, side[0].y), Vector3(side[1].x, top, side[1].y), Vector3(under.x, eave + rise - 0.05, under.y)])
	if house.shop:
		var ring: PackedVector2Array = house.corners()
		var right: Vector2 = ring[0] - middle
		var left: Vector2 = ring[1] - middle
		var reach: Vector2 = house.out * CANOPY
		var y: float = house.inside + 2.75
		CityMap.slope(tool, [Vector3(right.x + reach.x, y - 0.3, right.y + reach.y), Vector3(left.x + reach.x, y - 0.3, left.y + reach.y),
				Vector3(left.x, y, left.y), Vector3(right.x, y, right.y)])
