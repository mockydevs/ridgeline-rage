extends TestCase
## The table of what drives: the mix it gives, how weight and power tell on hills, and the swerve.

const DT: float = 1.0 / 60.0


func _kind(id: StringName, weight: float, modern: bool) -> VehicleKinds.Kind:
	return VehicleKinds.from_row(id, {"class": &"car", "share": {&"trunk": weight}, "modern": modern,
			"size": [4.0, 1.7, 1.5, 2.5, 1.5, 0.3], "mass": 1000})


func test_modern_rows_take_the_highway() -> void:
	var old: Array = [_kind(&"a", 30, false), _kind(&"b", 10, false)]
	var alone: Dictionary = VehicleKinds.mix(&"trunk", old)
	check_near(alone[&"a"], 0.75, 0.001, "old kinds by weight")
	var mixed: Dictionary = VehicleKinds.mix(&"trunk", old + [_kind(&"c", 1, true), _kind(&"d", 1, true)])
	check_near(mixed[&"c"] + mixed[&"d"], 1.0, 0.001, "modern share")
	check_near(mixed[&"a"] + mixed[&"b"], 0.0, 0.001, "old kinds stay at home")


func test_the_real_table_brings_modern_traffic_to_every_road() -> void:
	for expected: Array in [[&"trunk", 1.0], [&"unclassified", 1.0], [&"high_street", 1.0]]:
		var shares: Dictionary = VehicleKinds.mix(expected[0])
		var modern: float = 0.0
		var total: float = 0.0
		for id: StringName in shares:
			total += shares[id]
			if VehicleKinds.of(id).modern:
				modern += shares[id]
		check_near(modern, expected[1], 0.001, "modern share on %s" % expected[0])
		check_near(total, 1.0, 0.001, "shares on %s" % expected[0])


## At night the highway is left to the long distance lorries and coaches; nothing disappears altogether.
func test_freight_and_coaches_have_the_highway_at_night() -> void:
	var by_class: Array[Dictionary] = []
	for hour: StringName in [TimeOfDay.DAY, TimeOfDay.NIGHT]:
		var classes: Dictionary = {}
		var total: float = 0.0
		var shares: Dictionary = VehicleKinds.mix(&"trunk", [], hour)
		for id: StringName in shares:
			var group: StringName = VehicleKinds.of(id).group
			classes[group] = classes.get(group, 0.0) + shares[id]
			total += shares[id]
		check_near(total, 1.0, 0.001, "shares at %s" % hour)
		by_class.append(classes)
	var day: Dictionary = by_class[0]
	var night: Dictionary = by_class[1]
	check(night.size() == day.size(), "a class is missing at night")
	check(night[&"tractor"] > 0.4 and night[&"tractor"] > day[&"tractor"] * 1.8, "tractors %.2f by day, %.2f at night" % [day[&"tractor"], night[&"tractor"]])
	check(night[&"coach"] > day[&"coach"], "coaches %.2f by day, %.2f at night" % [day[&"coach"], night[&"coach"]])
	check(night[&"car"] < day[&"car"] * 0.6, "cars %.2f by day, %.2f at night" % [day[&"car"], night[&"car"]])
	check(VehicleKinds.taxi_share(&"trunk", TimeOfDay.NIGHT) < VehicleKinds.taxi_share(&"trunk", TimeOfDay.DAY) * 0.5, "bodas on the highway at night")


func test_every_model_has_a_row_and_drives_or_is_towed() -> void:
	var models: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(VehicleKinds.DIR + "/vehicles.json"))
	var towed: Array = []
	var driving: Array = []
	for road: StringName in VehicleKinds.PACE:
		for id: StringName in VehicleKinds.mix(road):
			driving.append(id)
			towed.append_array(VehicleKinds.of(id).tows)
	for model: String in models:
		var id := StringName(model)
		check(VehicleKinds.TABLE.has(id), "%s has no row" % model)
		check(id in driving or id in towed, "%s never appears" % model)


func test_every_kind_that_drives_has_a_model() -> void:
	var rng := RandomNumberGenerator.new()
	for road: StringName in VehicleKinds.PACE:
		for id: StringName in VehicleKinds.mix(road):
			var kind: VehicleKinds.Kind = VehicleKinds.of(id)
			for part: StringName in [id] + kind.tows:
				check(ResourceLoader.exists(VehicleKinds.DIR.path_join("%s.glb" % part)), "no model of %s" % part)
		check(VehicleKinds.pick(road, rng) != null, "nothing picked for %s" % road)


func test_a_loaded_lorry_crawls_up_the_escarpment_while_a_car_does_not() -> void:
	var climb: float = 0.09
	var speeds: Dictionary = {}
	for id: StringName in [&"saloon", &"truck", &"lorry"]:
		var rig := TrafficRig.new(self, [TrafficRig.road("trunk", [[0.0, 0.0], [900.0, 0.0]])],
				func(at: Vector3) -> float: return at.x * climb)
		var lane: Dictionary = rig.lane_at(40.0, -2.2, Vector3.RIGHT)
		var v: TrafficVehicle = rig.traffic.spawn(id, lane["lane"], lane["s"], 16.0)
		for step: int in 1500:
			rig.traffic.step(DT)
		speeds[id] = v.speed
		rig.close()
	check_between(speeds[&"truck"] * 3.6, 15.0, 40.0, "loaded tractor on a 9 in 100 climb, km/h")
	check_between(speeds[&"lorry"] * 3.6, 15.0, 50.0, "lorry, km/h")
	check(speeds[&"saloon"] * 3.6 > 60.0, "car at %.0f km/h" % (speeds[&"saloon"] * 3.6))


func test_eases_towards_the_verge_round_somebody_at_the_edge_of_the_way() -> void:
	var rig := TrafficRig.new(self, [TrafficRig.road("trunk", [[0.0, 0.0], [700.0, 0.0]])])
	var lane: Dictionary = rig.lane_at(40.0, -2.2, Vector3.RIGHT)
	var v: TrafficVehicle = rig.traffic.spawn(&"saloon", lane["lane"], lane["s"], 15.0)
	# Right of the car's way by enough that a little to the left clears them.
	var at := Vector3(150.0, 0.0, -0.9)
	rig.bike(at)
	var slowest: float = INF
	var furthest: float = 0.0
	var hit: bool = false
	for step: int in 900:
		rig.traffic.step(DT)
		if v.position.x < at.x + 10.0:
			slowest = minf(slowest, v.speed)
		furthest = minf(furthest, v.position.z + 2.2)
		hit = hit or TrafficRig.hits(v, at, Vector2(1.1, 0.4))
	check(not hit, "touched the bike")
	check(slowest > 4.0, "stopped instead of going by: %.1f m/s" % slowest)
	check_between(furthest, -1.0, -0.3, "eased left, m")
	check_near(v.position.z, -2.2, 0.2, "back in its lane")
	rig.close()


## Loaded as they are in truth, lorries crawl up the escarpment and cars do not.
func test_the_heavy_ones_crawl_uphill() -> void:
	for id: StringName in [&"tractor_kifaru", &"tractor_nyati"]:
		var kind: VehicleKinds.Kind = VehicleKinds.of(id)
		check_between(TrafficDriver.wanted(kind, &"trunk", 1000.0, 0.06) * 3.6, 25.0, 42.0, "%s up 6%%" % id)
		check_between(TrafficDriver.wanted(kind, &"trunk", 1000.0, 0.0) * 3.6, 55.0, 70.0, "%s on the level" % id)
	check(TrafficDriver.wanted(VehicleKinds.of(&"saloon_new"), &"trunk", 1000.0, 0.06) * 3.6 > 80.0, "a car does not notice")


## Every modern lorry and every trailer that one of them draws has its red and yellow boards.
func test_lorries_and_trailers_carry_their_marks() -> void:
	for id: StringName in VehicleKinds.TABLE:
		var kind: VehicleKinds.Kind = VehicleKinds.of(id)
		if not (kind.group == &"trailer" or kind.group == &"lorry" and kind.modern):
			continue
		var marks: MeshInstance3D = SafetyMarks.of(id)
		check(marks != null, "%s has none" % id)
		if marks != null:
			check(marks.mesh.get_aabb().size.x <= kind.width + 0.06, "%s: they stick out" % id)
			marks.free()
	check(SafetyMarks.of(&"saloon_new") == null, "a car has none")
	var band: MeshInstance3D = SafetyMarks.of(&"matatu_new")
	check(band != null, "a matatu has its yellow band")
	if band != null:
		check_near(SafetyMarks.BAND, 0.15, 0.001, "of the width the law asks for")
		check(band.mesh.get_aabb().size.x <= VehicleKinds.of(&"matatu_new").width + 0.06, "that does not stick out")
		band.free()


## Everything modern on four wheels or more has two headlights, low in its nose and one on each side.
func test_all_have_headlights_where_they_belong() -> void:
	for id: StringName in VehicleKinds.TABLE:
		var kind: VehicleKinds.Kind = VehicleKinds.of(id)
		if not kind.modern or kind.group in [&"trailer", &"tuktuk"]:
			continue
		var model: Node3D = (load(VehicleKinds.DIR.path_join("%s.glb" % id)) as PackedScene).instantiate()
		var lamps := PackedVector3Array()
		for node: Node in model.find_children("Body*", "MeshInstance3D", true, false):
			if lamps.is_empty():
				lamps = Headlights.lamps_of((node as MeshInstance3D).mesh)
		model.free()
		check(lamps.size() == 2, "%s has %d" % [id, lamps.size()])
		if lamps.size() == 2:
			check(lamps[0].x * lamps[1].x < 0.0 and absf(lamps[0].x + lamps[1].x) < 0.1, "%s: one on each side, %s" % [id, lamps])
			check(lamps[0].y > 0.4 and lamps[0].y < 1.4 and lamps[0].z < -kind.length * 0.3, "%s: in the nose, %s" % [id, lamps])
