extends TestCase
## Traffic and the player's car: it brakes behind it, keeps off it and goes round it.

const CENTRE: float = 2.2
const SECONDS: float = 30.0


## A car standing in the left lane for -Z, traffic coming up behind it and, if asked, the other way.
func _standing(id: StringName, angle: float, oncoming: bool) -> Dictionary:
	var rig := CarRig.new(tree, id)
	rig.car.global_transform = Transform3D(Basis(Vector3.UP, angle), Vector3.ZERO)
	rig.car.reset_physics_interpolation()
	rig.input.handbrake = true
	var roads := TrafficRig.new(self, [TrafficRig.road("trunk", [[CENTRE, 500.0], [CENTRE, -500.0]])])
	roads.traffic.set_physics_process(true)
	roads.traffic.track(rig.car)
	await rig.seconds(1.0)
	var behind: Array[TrafficVehicle] = []
	var z: float = 70.0
	for kind: StringName in [&"lorry", &"saloon", &"matatu", &"boda", &"truck"]:
		var lane: Dictionary = roads.lane_at(0.0, z, Vector3.FORWARD)
		behind.append(roads.traffic.spawn(kind, lane["lane"], lane["s"], 14.0))
		z += 45.0
	if oncoming:
		for k: int in 8:
			var lane: Dictionary = roads.lane_at(CENTRE * 2.0, -60.0 - k * 55.0, Vector3.BACK)
			roads.traffic.spawn(&"saloon", lane["lane"], lane["s"], 15.0)
	var start: Vector3 = rig.car.global_position
	var half := Vector2(rig.car.spec.width, rig.car.spec.length) * 0.5
	var touches: int = 0
	var nearest: float = INF
	for i: int in roundi(SECONDS * CarRig.HZ):
		await tree.physics_frame
		for v: TrafficVehicle in roads.traffic.vehicles:
			for part: Array in TrafficRig.footprints(v):
				touches += int(TrafficRig.overlap(part[0], part[1], rig.car.global_transform, half))
		nearest = minf(nearest, behind[0].position.z - behind[0].front - rig.car.global_position.z)
	var result: Dictionary = {"touches": touches, "moved": rig.car.global_position.distance_to(start),
			"first": behind[0], "passed": behind.filter(func(v: TrafficVehicle) -> bool: return v.position.z < -10.0).size(),
			"nearest": nearest}
	roads.close()
	rig.close()
	return result


func test_stops_behind_a_standing_car_and_never_touches_it() -> void:
	for id: StringName in CarSpec.IDS:
		var got: Dictionary = await _standing(id, 0.0, true)
		check(got["touches"] == 0, "%s: %d steps of touching" % [id, got["touches"]])
		check(got["moved"] < 0.3, "%s was shoved %.2f m" % [id, got["moved"]])
		check(got["nearest"] > 1.0 or got["passed"] > 0, "%s: the lorry came within %.2f m" % [id, got["nearest"]])


func test_gives_a_car_across_the_lane_its_whole_length() -> void:
	var got: Dictionary = await _standing(&"pickup", PI * 0.5, true)
	check(got["touches"] == 0 and got["moved"] < 0.3, "%d touches, shoved %.2f m" % [got["touches"], got["moved"]])


func test_goes_round_a_standing_car_when_the_other_lane_is_clear() -> void:
	var got: Dictionary = await _standing(&"saloon", 0.0, false)
	check(got["passed"] >= 1, "nobody got past in %.0f s" % SECONDS)
	check(got["touches"] == 0, "%d steps of touching while passing" % got["touches"])


func test_vehicles_near_the_car_are_solid() -> void:
	var rig := CarRig.new(tree, &"saloon")
	var roads := TrafficRig.new(self, [TrafficRig.road("trunk", [[CENTRE, 200.0], [CENTRE, -200.0]])])
	roads.traffic.set_physics_process(true)
	roads.traffic.track(rig.car)
	var lane: Dictionary = roads.lane_at(0.0, -30.0, Vector3.FORWARD)
	var near: TrafficVehicle = roads.traffic.spawn(&"matatu", lane["lane"], lane["s"], 0.0)
	lane = roads.lane_at(0.0, -150.0, Vector3.FORWARD)
	var far: TrafficVehicle = roads.traffic.spawn(&"matatu", lane["lane"], lane["s"], 0.0)
	await rig.seconds(0.2)
	check(near.body != null and far.body == null, "bodies where the car could reach them")
	roads.close()
	rig.close()
