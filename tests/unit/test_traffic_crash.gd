extends TestCase
## A real bike and a vehicle meeting: the rider comes off, the driver stops, nothing goes through
## anything.


func _rig() -> Array:
	var ride := RideHarness.new(self)
	var road: Dictionary = TrafficRig.road("trunk", [[-90.0, 0.0], [90.0, 0.0]])
	var rig := TrafficRig.new(self, [road], Callable(RideHarness.park, &"height_at"))
	rig.traffic.track(ride.bike)
	return [ride, rig]


func test_run_into_from_behind_the_bike_is_thrown_and_the_vehicle_stops() -> void:
	for kind: StringName in [&"saloon", &"lorry"]:
		var made: Array = _rig()
		var ride: RideHarness = made[0]
		var rig: TrafficRig = made[1]
		var lane: Dictionary = rig.lane_at(-40.0, -2.2, Vector3.RIGHT)
		await ride.place(-30.0, -2.2, PI * 0.5)
		var v: TrafficVehicle = rig.traffic.spawn(kind, lane["lane"], lane["s"], 16.0)
		var thrown: float = 0.0
		var deepest: int = 0
		var stopped_at: float = -1.0
		rig.traffic.set_physics_process(true)
		for step: int in 960:
			await physics_steps(1)
			thrown = maxf(thrown, ride.speed())
			if v.speed < 0.1 and stopped_at < 0.0:
				stopped_at = step * RideHarness.DT
			# The middle of the bike inside the vehicle's outline.
			if TrafficRig.hits(v, ride.bike.global_position, Vector2(0.05, 0.05)):
				deepest += 1
		check(ride.bike.is_crashed, "%s: the bike stayed up" % kind)
		check(thrown > 4.0, "%s: the bike was not thrown, %.1f m/s" % [kind, thrown])
		check(thrown < 30.0, "%s: the bike was flung at %.1f m/s" % [kind, thrown])
		check(stopped_at >= 0.0 and stopped_at < 4.0, "%s: stopped after %.1f s" % [kind, stopped_at])
		check(deepest < 60, "%s: the bike was inside the vehicle for %d steps" % [kind, deepest])
		check(ride.bike.global_position.y > RideHarness.park.height_at(ride.bike.global_position) - 0.5,
				"%s: bike under the ground: %s, ground %.1f" % [kind, ride.bike.global_position, RideHarness.park.height_at(ride.bike.global_position)])
		rig.close()
		await ride.free_bike()


func test_riding_into_a_stopped_vehicle_crashes_the_bike_and_does_not_pass_through() -> void:
	var made: Array = _rig()
	var ride: RideHarness = made[0]
	var rig: TrafficRig = made[1]
	var lane: Dictionary = rig.lane_at(0.0, -2.2, Vector3.RIGHT)
	var v: TrafficVehicle = rig.traffic.spawn(&"lorry", lane["lane"], lane["s"], 0.0)
	v.halt = 100.0
	await ride.place(v.position.x - 22.0, -2.2, PI * 0.5)
	rig.traffic.set_physics_process(true)
	await physics_steps(2)
	ride.launch(18.0)
	var furthest: float = -INF
	for step: int in 480:
		await physics_steps(1)
		furthest = maxf(furthest, ride.bike.global_position.x)
	check(ride.bike.is_crashed, "no crash")
	check(furthest < v.position.x, "went through: reached %.1f, vehicle at %.1f" % [furthest, v.position.x])
	check(v.horn > 0.0 or v.halt > 0.0, "the driver did not react")
	rig.close()
	await ride.free_bike()
