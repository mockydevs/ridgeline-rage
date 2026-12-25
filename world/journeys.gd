class_name Journeys
extends RefCounted
## The roads that join the places of the world. Each way leaves one place at a road that really goes there
## and comes in at another; the country between is left out, with the hours it takes.
## Positions are on the map of the place, x and z in metres.

const WARN: float = 260.0 ## m before the end of the road at which the journey is announced
const REACH: float = 110.0 ## m to either side of the road's end that still count as leaving by it
const EDGE: float = 45.0 ## m inside the map's edge: well before the sessions turn anybody round
const INWARD: float = 150.0 ## m along the road from its end, where one arrives
const LANE: float = 1.9 ## m left of the middle: Kenya drives on the left
const START: StringName = &"mai_mahiu"

## by: the way by which one arrives.
const WAYS: Dictionary = {
	&"mai_mahiu_west": {"from": &"mai_mahiu", "end": Vector2(-2047.0, 490.0), "to": &"kisumu", "by": &"kisumu_road",
		"road": "The road to Narok and Kisumu", "km": 290},
	&"mai_mahiu_north": {"from": &"mai_mahiu", "end": Vector2(1658.0, -2048.0), "to": &"hells_gate", "by": &"hells_gate_east",
		"road": "The highway to Naivasha and Hell's Gate", "km": 50},
	&"mai_mahiu_east": {"from": &"mai_mahiu", "end": Vector2(2047.0, 40.0), "to": &"nairobi_park", "by": &"nairobi_park_gate",
		"road": "The highway to Nairobi and its national park", "km": 65},
	# One comes in short of the gate, so that it stands ahead.
	&"nairobi_park_gate": {"from": &"nairobi_park", "end": Vector2(2047.0, -596.0), "inward": 70.0, "to": &"mai_mahiu", "by": &"mai_mahiu_east",
		"road": "The highway to Limuru and Mai Mahiu", "km": 65},
	&"hells_gate_east": {"from": &"hells_gate", "end": Vector2(2047.0, -809.0), "to": &"mai_mahiu", "by": &"mai_mahiu_north",
		"road": "The road to Naivasha and the escarpment", "km": 50},
	# A dual carriageway: one comes in on the other side of it, from the first point of "in" towards the second.
	&"kisumu_road": {"from": &"kisumu", "end": Vector2(1024.0, 371.0), "in": [Vector2(947.5, 293.0), Vector2(924.4, 265.0)], "to": &"mai_mahiu", "by": &"mai_mahiu_west",
		"road": "The road to Narok and Mai Mahiu", "km": 290},
}
const TITLES: Dictionary = {&"mai_mahiu": "Mai Mahiu", &"hells_gate": "Hell's Gate", &"nairobi_park": "Nairobi National Park",
	&"kisumu": "Kisumu",
	&"homa_bay": "Homa Bay", &"mbita": "Mbita"}


static func known(place: StringName) -> bool:
	return TITLES.has(place)


static func title(place: StringName) -> String:
	return TITLES.get(place, "")


## Places by the lake are walked and sailed in.
static func by_the_lake(place: StringName) -> bool:
	return Landings.ALL.has(place)


## The way somebody at `at` who moves with `velocity` is about to leave by, or &"".
static func ahead(place: StringName, at: Vector3, velocity: Vector3) -> StringName:
	var flat := Vector2(at.x, at.z)
	var going := Vector2(velocity.x, velocity.z)
	for way: StringName in WAYS:
		if WAYS[way]["from"] != place:
			continue
		var end: Vector2 = WAYS[way]["end"]
		if flat.distance_to(end) < WARN and going.dot(outward(end)) > 1.5:
			return way
	return &""


## Whether that one has come to the end of the road.
static func leaves(way: StringName, at: Vector3, half_extent: float) -> bool:
	var end: Vector2 = WAYS[way]["end"]
	var out: Vector2 = outward(end)
	var flat := Vector2(at.x, at.z)
	return flat.dot(out) > half_extent - EDGE and absf((flat - end).dot(out.orthogonal())) < REACH


## Straight off the map at the edge this end lies on.
static func outward(end: Vector2) -> Vector2:
	return Vector2(signf(end.x), 0.0) if absf(end.x) > absf(end.y) else Vector2(0.0, signf(end.y))


## Where one comes in by a way: [position, heading], in the left lane and towards the middle of the map.
static func arrival(map: RideMap, way: StringName) -> Array[Vector3]:
	var line: PackedVector2Array = []
	var left: float = WAYS[way].get("inward", INWARD)
	if WAYS[way].has("in"):
		line = PackedVector2Array(WAYS[way]["in"])
		left = 0.0
	else:
		line = _road_at(map, WAYS[way]["end"])
	for n: int in line.size() - 1:
		var step: Vector2 = line[n + 1] - line[n]
		if step.length() < 0.01:
			continue
		if step.length() >= left:
			var heading: Vector2 = step.normalized()
			var at: Vector2 = line[n] + heading * left + Vector2(heading.y, -heading.x) * LANE
			return [map.node.to_global(Vector3(at.x, 0.0, at.y)), Vector3(heading.x, 0.0, heading.y)]
		left -= step.length()
	var spawn: Transform3D = map.spawn_transform()
	return [spawn.origin, -spawn.basis.z]


## The road that ends there, from its end inwards.
static func _road_at(map: RideMap, end: Vector2) -> PackedVector2Array:
	var roads: Array = map.node.call(&"roads")
	for road: Dictionary in roads:
		var points: Array = (road["points"] as Array).duplicate()
		var last: Array = points[-1]
		if Vector2(last[0], last[1]).distance_to(end) < 8.0:
			points.reverse()
		var first: Array = points[0]
		if Vector2(first[0], first[1]).distance_to(end) < 8.0:
			var line: PackedVector2Array = []
			for point: Array in points:
				line.append(Vector2(point[0], point[1]))
			return line
	return []
