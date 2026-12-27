class_name ParkDress
extends Node3D
## What makes the plains Nairobi National Park: the city on the horizon, the railway on its pillars, the
## gate on the highway side, and the animals. Told where by "park" in the place's place.json. Elsewhere
## "wild" names herds by the road and "shore" what lives along the water.

const LAIR: float = 24.0 ## m, how far round a pride the grass is worn: over the track beside it

var life: ParkLife ## null until setup
var shore: ShoreLife ## null where no water with life in it is named


## The dress of a map that has one, or null.
static func of(map: RideMap) -> ParkDress:
	return map.node.get_node_or_null(^"ParkDress") as ParkDress


## Puts everything up on a map that is in the tree. Does nothing on a place without a park or animals.
static func put_on(map: RideMap) -> ParkDress:
	var region := map.node as RegionMap
	if region == null or region.park().is_empty() and region.wild().is_empty() and region.shore().is_empty() and region.blackspots().is_empty():
		return null
	var dress := ParkDress.new()
	dress.name = "ParkDress"
	region.add_child(dress)
	dress.setup(map)
	return dress


func setup(map: RideMap) -> void:
	var region := map.node as RegionMap
	if not region.park().is_empty():
		_build_park(map, region)
	var herds: Array = region.park().get("animals", []) + region.wild()
	life = ParkLife.new()
	life.name = "Life"
	add_child(life)
	life.setup(map, herds, int(region.park().get("seed", 71)))
	_put_up_signs(region, herds)
	if not region.shore().is_empty():
		shore = ShoreLife.new()
		shore.name = "Shore"
		add_child(shore)
		shore.setup(map, region.shore())


func _put_up_signs(region: RegionMap, herds: Array) -> void:
	var ground: Callable = func(x: float, z: float) -> float: return region.height_far(x, z)
	var warned: Array = [] # [where, with an elephant, words, metres before it]
	for herd: Dictionary in herds:
		if herd.has("crosses"):
			warned.append([(Vector2(herd["at"][0], herd["at"][1]) + Vector2(herd["crosses"][0], herd["crosses"][1])) * 0.5, herd["kind"] == "elephant", "", HerdSign.BEFORE])
	for spot: Dictionary in region.blackspots():
		warned.append([Vector2(spot["at"][0], spot["at"][1]), false, "BLACK SPOT\nSLOW DOWN", float(spot["before"])])
	for one: Array in warned:
		var middle: Vector2 = one[0]
		var best := PackedVector2Array()
		var least: float = 30.0
		for road: Dictionary in region.roads():
			if road["kind"] != "trunk":
				continue
			var line: PackedVector2Array = []
			for point: Array in road["points"]:
				line.append(Vector2(point[0], point[1]))
			for at: Vector2 in line:
				if at.distance_to(middle) < least:
					least = at.distance_to(middle)
					best = line
		if not best.is_empty():
			HerdSign.put_up(self, best, middle, one[1], ground, one[2], one[3])


## Who the animals and birds look out for.
func watch(visitors: Callable) -> void:
	life.watch = visitors
	if shore != null:
		shore.watch = visitors


func _build_park(map: RideMap, region: RegionMap) -> void:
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
