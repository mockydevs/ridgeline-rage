extends TestCase
## Running into things: the car stops or turns, stays on the ground and goes through nothing.

const CENTRE: float = 2.2 ## m: the road's middle, so that the left lane for -Z is at x = 0


func _road() -> Dictionary:
	return TrafficRig.road("trunk", [[CENTRE, 300.0], [CENTRE, -400.0]])


## Drives at speed into whatever is ahead and reports how high and low the car went, and where it
## came to rest.
func _ram(rig: CarRig, speed: float, seconds: float) -> Dictionary:
	await rig.launch(speed)
	var from: float = rig.car.global_position.y
	var high: float = 0.0
	var low: float = 0.0
	var up: float = 1.0
	for i: int in roundi(seconds * CarRig.HZ):
		await tree.physics_frame
		high = maxf(high, rig.car.global_position.y - from)
		low = minf(low, rig.car.global_position.y - from)
		up = minf(up, rig.car.global_basis.y.y)
	return {"high": high, "low": low, "up": up, "speed": rig.car.linear_velocity.length()}


func test_into_a_standing_lorry_at_15_and_25_it_comes_to_rest() -> void:
	for id: StringName in CarSpec.IDS:
		for speed: float in [15.0, 25.0]:
			var rig := CarRig.new(tree, id)
			var roads := TrafficRig.new(self, [_road()])
			roads.traffic.set_physics_process(true)
			roads.traffic.track(rig.car)
			var lane: Dictionary = roads.lane_at(0.0, -60.0, Vector3.FORWARD)
			var lorry: TrafficVehicle = roads.traffic.spawn(&"lorry", lane["lane"], lane["s"], 0.0)
			lorry.halt = 1000.0
			var tail: float = lorry.position.z + lorry.kind.length * 0.5
			var went: Dictionary = await _ram(rig, speed, 6.0)
			print("     %s at %.0f m/s: rose %.2f m, rests at %.1f m/s, nose %.2f m short of the lorry's middle" % [
					id, speed, went["high"], went["speed"], rig.car.global_position.z - lorry.position.z])
			check(went["speed"] < 0.5, "%s at %.0f still doing %.1f m/s" % [id, speed, went["speed"]])
			check(went["high"] < 0.5 and went["low"] > -0.15, "%s at %.0f: up %.2f, down %.2f" % [id, speed, went["high"], went["low"]])
			check(went["up"] > 0.7, "%s at %.0f tipped" % [id, speed])
			check(rig.car.global_position.z - rig.car.spec.length * 0.5 > tail - 0.6,
					"%s at %.0f went into the lorry: %.2f past its tail" % [id, speed,
					tail - (rig.car.global_position.z - rig.car.spec.length * 0.5)])
			roads.close()
			rig.close()


func _solid(shape: Shape3D, at: Transform3D) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var node := CollisionShape3D.new()
	node.shape = shape
	body.add_child(node)
	body.transform = at
	tree.root.add_child(body)
	return body


func test_a_tree_trunk_stops_it_and_a_rock_does_not_launch_it() -> void:
	var trunk := CylinderShape3D.new()
	trunk.radius = 0.25
	trunk.height = 5.0
	var rock := SphereShape3D.new()
	rock.radius = 1.2
	for case: Array in [["trunk", trunk, Vector3(0.0, 2.5, -30.0)], ["rock", rock, Vector3(0.3, 0.2, -30.0)]]:
		for speed: float in [12.0, 25.0]:
			var rig := CarRig.new(tree, &"saloon")
			var body: StaticBody3D = _solid(case[1], Transform3D(Basis.IDENTITY, case[2]))
			var went: Dictionary = await _ram(rig, speed, 4.0)
			print("     %s at %.0f m/s: rose %.2f m, ends at z %.1f doing %.1f m/s" % [case[0], speed, went["high"],
					rig.car.global_position.z, went["speed"]])
			check(went["high"] < 0.8 and went["low"] > -0.15, "%s at %.0f: up %.2f m" % [case[0], speed, went["high"]])
			check(rig.car.global_position.z > -31.0, "%s at %.0f: went through, z %.1f" % [case[0], speed, rig.car.global_position.z])
			body.free()
			rig.close()


func test_a_guard_rail_turns_or_stops_it() -> void:
	var beam := BoxShape3D.new()
	beam.size = Vector3(0.1, 0.35, 200.0)
	# Met at a slant and then square on.
	for degrees: float in [12.0, 35.0, 80.0]:
		for speed: float in [15.0, 25.0]:
			var rig := CarRig.new(tree, &"saloon")
			var turn := Basis(Vector3.UP, deg_to_rad(degrees))
			var rail: StaticBody3D = _solid(beam, Transform3D(turn, Vector3(0.0, 0.6, -30.0)))
			var went: Dictionary = await _ram(rig, speed, 3.0)
			# Which side of the rail's line it is on: it started on the positive one.
			var side: float = (rig.car.global_position - rail.position).dot(turn.x)
			var start: float = (Vector3(0.0, 0.0, 0.0) - rail.position).dot(turn.x)
			print("     rail at %.0f degrees, %.0f m/s: rose %.2f m, %.1f m/s after, side %.1f" % [degrees, speed,
					went["high"], went["speed"], side])
			check(signf(side) == signf(start), "%.0f degrees at %.0f: through the rail" % [degrees, speed])
			check(went["high"] < 0.5 and went["up"] > 0.6, "%.0f degrees at %.0f: up %.2f" % [degrees, speed, went["high"]])
			rail.free()
			rig.close()
