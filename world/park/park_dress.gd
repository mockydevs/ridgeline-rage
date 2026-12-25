class_name ParkDress
extends Node3D
## What makes the plains Nairobi National Park: the city on the horizon, the railway on its pillars, the
## gate on the highway side, and the animals. Told where by "park" in the place's place.json.

const LAIR: float = 24.0 ## m, how far round a pride the grass is worn: over the track beside it

var life: ParkLife ## null until setup, and where the place names no animals


## The dress of a map that has one, or null.
static func of(map: RideMap) -> ParkDress:
	return map.node.get_node_or_null(^"ParkDress") as ParkDress


## Puts everything up on a map that is in the tree. Does nothing on a place without a park.
static func put_on(map: RideMap) -> ParkDress:
	var region := map.node as RegionMap
	if region == null or region.park().is_empty():
		return null
	var dress := ParkDress.new()
	dress.name = "ParkDress"
	region.add_child(dress)
	dress.setup(map)
	return dress


func setup(map: RideMap) -> void:
	var region := map.node as RegionMap
	var rules: Dictionary = region.park()
	var ground: Callable = func(x: float, z: float) -> float: return region.height_far(x, z)
	var skyline := ParkSkyline.new()
	add_child(skyline)
	skyline.build(ground)
	var bridge := ParkViaduct.new()
	add_child(bridge)
	bridge.build(ParkViaduct.profile(ParkSkyline.data()["rail"], ground), ground, region.roads())
	var gate := ParkGate.new()
	add_child(gate)
	var at := Vector3(rules["gate"][0], 0.0, rules["gate"][1])
	at.y = map.height_at(at)
	gate.build(at, Vector3(rules["gate"][2], 0.0, rules["gate"][3]).normalized(), float(rules["gate"][4]), ground, region.roads())
	# Where a pride lies all day the grass is worn and pressed down, and they can be seen from a car.
	var lairs: PackedVector3Array = []
	for group: Dictionary in rules["animals"]:
		if group["kind"] == "pride":
			lairs.append(Vector3(group["at"][0], group["at"][1], LAIR))
	region.wear_ground(lairs)
	life = ParkLife.new()
	life.name = "Life"
	add_child(life)
	life.setup(map, rules["animals"], int(rules["seed"]))
