class_name CoralHouses
extends RefCounted
## The houses of an old island town: walls of coral stone under white or grey lime, and roofs that are flat behind a
## parapet or of palm thatch, steep and high. RegionHouses draws the walls and asks here for the rest.
## The place's "coral": {flat: share with a flat roof, thatch: share with one of palm leaves}; the others have iron sheets.

enum {IRON, FLAT, THATCH}

const PAINTS: Array[Color] = [Color(0.90, 0.88, 0.82), Color(0.86, 0.83, 0.75), Color(0.93, 0.91, 0.87), Color(0.78, 0.74, 0.67),
	Color(0.88, 0.85, 0.79), Color(0.70, 0.66, 0.60), Color(0.91, 0.86, 0.74), Color(0.84, 0.80, 0.73)]
const PARAPET: float = 0.85 ## m it stands above the roof
const THICK: float = 0.32 ## m
const OVER: float = 0.6 ## m the thatch reaches over the wall
const PITCH: float = 0.8 ## m up for a metre in
const RISE_MOST: float = 4.6 ## m


static func kind(house: RegionHouses.House, rules: Dictionary) -> int:
	var roll: float = float(house.number / 13 % 1000) / 1000.0
	if roll < float(rules.get("flat", 0.0)):
		return FLAT
	return THATCH if roll < float(rules.get("flat", 0.0)) + float(rules.get("thatch", 0.0)) else IRON


static func paint(house: RegionHouses.House) -> Color:
	return PAINTS[house.number % PAINTS.size()].darkened(float(house.number / 7 % 10) * 0.014)


## A floor of lime behind a low wall.
static func flat_roof(tool: SurfaceTool, house: RegionHouses.House, middle: Vector2) -> void:
	var outer: PackedVector2Array = house.corners()
	var inner: PackedVector2Array = house.corners(-THICK)
	var top: float = house.roof()
	var colour: Color = paint(house)
	var at := func(p: Vector2, y: float) -> Vector3: return Vector3(p.x - middle.x, y, p.y - middle.y)
	_quad(tool, [at.call(inner[0], top), at.call(inner[1], top), at.call(inner[2], top), at.call(inner[3], top)], Vector3.UP, colour.darkened(0.14))
	for i: int in 4:
		var k: int = (i + 1) % 4
		var out: Vector2 = [house.out, -house.along, -house.out, house.along][i]
		var away := Vector3(out.x, 0.0, out.y)
		_quad(tool, [at.call(outer[i], top), at.call(outer[k], top), at.call(outer[k], top + PARAPET), at.call(outer[i], top + PARAPET)], away, colour)
		_quad(tool, [at.call(inner[i], top), at.call(inner[k], top), at.call(inner[k], top + PARAPET), at.call(inner[i], top + PARAPET)], -away, colour.darkened(0.06))
		_quad(tool, [at.call(outer[i], top + PARAPET), at.call(outer[k], top + PARAPET), at.call(inner[k], top + PARAPET), at.call(inner[i], top + PARAPET)], Vector3.UP, colour.darkened(0.1))


## Two steep slopes of palm leaves along the longer side; the gables are plastered.
static func thatch_roof(straw: SurfaceTool, plaster: SurfaceTool, house: RegionHouses.House, middle: Vector2) -> void:
	var ring: PackedVector2Array = house.corners()
	if house.long < house.deep:
		ring = PackedVector2Array([ring[1], ring[2], ring[3], ring[0]])
	for i: int in 4:
		ring[i] -= middle
	var along: Vector2 = (ring[1] - ring[0]).normalized()
	var over: Vector2 = (ring[3] - ring[0]).normalized()
	var half: float = ring[0].distance_to(ring[3]) * 0.5
	var rise: float = minf(half * PITCH, RISE_MOST)
	var pitch: float = rise / half
	var top: float = house.roof()
	var eave: float = top - OVER * pitch + 0.1
	var ridge: float = top + rise + 0.1
	var long: float = ring[0].distance_to(ring[1]) + OVER * 2.0
	var slant: float = (half + OVER) * sqrt(1.0 + pitch * pitch)
	for side: int in 2:
		var to_ridge: Vector2 = over if side == 0 else -over
		var a: Vector2 = (ring[0] if side == 0 else ring[2]) - (along if side == 0 else -along) * OVER
		var b: Vector2 = (ring[1] if side == 0 else ring[3]) + (along if side == 0 else -along) * OVER
		var low_a: Vector2 = a - to_ridge * OVER
		var low_b: Vector2 = b - to_ridge * OVER
		var high_a: Vector2 = a + to_ridge * half
		var high_b: Vector2 = b + to_ridge * half
		var away := Vector3(-to_ridge.x * pitch, 1.0, -to_ridge.y * pitch).normalized()
		for corner: Array in [[low_a, eave, 0.0, 0.0], [low_b, eave, long, 0.0], [high_b, ridge, long, slant], [low_a, eave, 0.0, 0.0], [high_b, ridge, long, slant], [high_a, ridge, 0.0, slant],
				[low_a, eave - 0.25, 0.0, -0.25], [low_b, eave - 0.25, long, -0.25], [low_b, eave, long, 0.0], [low_a, eave - 0.25, 0.0, -0.25], [low_b, eave, long, 0.0], [low_a, eave, 0.0, 0.0]]:
			straw.set_normal(away)
			straw.set_uv(Vector2(corner[2], corner[3]))
			straw.add_vertex(Vector3(corner[0].x, corner[1], corner[0].y))
	plaster.set_color(paint(house))
	for gable: Array in [[ring[3], ring[0], -along], [ring[1], ring[2], along]]:
		var under: Vector2 = (gable[0] + gable[1]) * 0.5
		plaster.set_normal(Vector3(gable[2].x, 0.0, gable[2].y))
		for corner: Vector3 in _facing([Vector3(gable[0].x, top, gable[0].y), Vector3(gable[1].x, top, gable[1].y), Vector3(under.x, top + rise, under.y)], Vector3(gable[2].x, 0.0, gable[2].y)):
			plaster.add_vertex(corner)


static func _quad(tool: SurfaceTool, corners: Array, away: Vector3, colour: Color) -> void:
	tool.set_color(colour)
	tool.set_normal(away)
	for three: Array in [[corners[0], corners[1], corners[2]], [corners[0], corners[2], corners[3]]]:
		for corner: Vector3 in _facing(three, away):
			tool.add_vertex(corner)


## The three corners in the order in which they are seen from that side.
static func _facing(three: Array, away: Vector3) -> Array:
	var turned: bool = ((three[1] - three[0]) as Vector3).cross(three[2] - three[0]).dot(away) > 0.0
	return [three[0], three[2], three[1]] if turned else three
