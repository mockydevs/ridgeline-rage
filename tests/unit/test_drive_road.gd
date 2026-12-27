extends TestCase
## A drive on Mai Mahiu: where it starts, the controls, the lamps and views, and getting back on the
## road.

const DT: float = 1.0 / 120.0


func _drive(id: StringName = &"saloon", traffic: float = 0.0) -> DriveSession:
	var drive := DriveSession.new()
	drive.car_id = id
	drive.traffic_share = traffic
	tree.root.add_child(drive)
	await physics_steps(60)
	return drive


func _done(drive: DriveSession) -> void:
	for action: StringName in [&"drive_throttle", &"drive_brake", &"drive_left", &"drive_right", &"drive_handbrake"]:
		Input.action_release(action)
	drive.free()
	await physics_steps(2)


func _tap(action: StringName) -> void:
	Input.action_press(action)
	await physics_steps(3)
	Input.action_release(action)
	await physics_steps(3)


## The road lane under the car that runs its way, or an empty one.
func _lane_here(drive: DriveSession) -> Dictionary:
	var forward: Vector3 = -drive.car.global_basis.z
	for found: Dictionary in drive.traffic.net.near(drive.car.global_position, 3.0):
		var lane: RoadNet.Lane = drive.traffic.net.lanes[found["lane"]]
		if lane.node < 0 and lane.heading(found["s"]).dot(forward) > 0.9:
			return found
	return {}


func _check_on_the_left(drive: DriveSession, what: String) -> void:
	var found: Dictionary = _lane_here(drive)
	check(not found.is_empty() and absf(found["lateral"]) < 0.4, "%s: not in a lane going its way, %s" % [what, found])
	if found.is_empty():
		return
	# The lane the other way is to the right: traffic keeps left.
	var lane: RoadNet.Lane = drive.traffic.net.lanes[found["lane"]]
	var other: Dictionary = drive.traffic.net.project(lane.twin, drive.car.global_position)
	var to: Vector3 = drive.traffic.net.lanes[lane.twin].point(other["s"]) - drive.car.global_position
	check(to.dot(drive.car.global_basis.x) > 2.0, "%s: the other lane is not on the right" % what)
	check(drive.map.surface_at(drive.car.global_position).id == &"tarmac", what + ": not on tarmac")
	check(drive.car.global_basis.y.y > 0.95, what + ": not upright")


func test_starts_in_the_left_lane_of_the_tarmac_away_from_the_trail() -> void:
	for id: StringName in CarSpec.IDS:
		var drive: DriveSession = await _drive(id, 1.0)
		_check_on_the_left(drive, "%s start" % id)
		var at: Vector3 = drive.car.global_position
		var trail: Curve3D = drive.map.trail()
		check(trail.get_closest_point(at).distance_to(at) > 30.0, "%s starts on the race trail" % id)
		for v: TrafficVehicle in drive.traffic.vehicles:
			check(v.position.distance_to(at) > 10.0, "%s starts in a vehicle" % id)
		check(drive.car.wheels_on_ground() == 4 and drive.car.linear_velocity.length() < 1.5, "%s does not sit still" % id)
		await _done(drive)


func test_from_its_roof_the_car_is_put_back_on_the_road() -> void:
	var drive: DriveSession = await _drive()
	var car: Car = drive.car
	var way: Vector3 = -car.global_basis.z
	var over := Transform3D(Basis(way, PI) * car.global_basis, car.global_position + car.global_basis.x * 4.0 + Vector3.UP * 2.2)
	car.global_transform = over
	car.reset_physics_interpolation()
	await physics_steps(360)
	check(car.is_rolled_over(), "on its roof")
	var hint: bool = false
	for label: Node in drive.find_children("*", "Label", true, false):
		hint = hint or ((label as Label).text == DriveSession.HINT and (label as Label).visible)
	check(hint, "told how to get back")
	await _tap(&"drive_reset")
	await physics_steps(120)
	_check_on_the_left(drive, "after the reset")
	check((-car.global_basis.z).dot(way) > 0.9, "facing the way it went")
	check(drive.respawns == 1, "once")
	await _done(drive)


func test_under_the_ground_and_off_the_map_it_comes_back_by_itself() -> void:
	var drive: DriveSession = await _drive()
	var car: Car = drive.car
	car.global_position += Vector3.DOWN * 40.0
	car.reset_physics_interpolation()
	await physics_steps(120)
	check(drive.respawns == 1 and car.global_position.y > drive.map.height_at(car.global_position) - 0.5, "from below")
	_check_on_the_left(drive, "from below")
	var edge: float = drive.map.info.half_extent
	car.global_position = Vector3(edge - 3.0, 900.0, 0.0)
	car.reset_physics_interpolation()
	await physics_steps(120)
	check(drive.respawns == 2 and drive.map.inside(car.global_position, DriveSession.EDGE), "from the edge")
	await _done(drive)


func test_is_never_put_back_into_a_vehicle_and_a_knock_is_heard() -> void:
	var drive: DriveSession = await _drive(&"saloon", 1.0)
	drive.traffic.spawning = false
	drive.traffic.clear()
	var here: Dictionary = _lane_here(drive)
	var lorry: TrafficVehicle = drive.traffic.spawn(&"lorry", here["lane"], here["s"], 0.0)
	check(lorry != null, "a lorry where the car was")
	if lorry == null:
		await _done(drive)
		return
	lorry.halt = 1000.0
	# The car is taken well away first, so that the lorry is not cleared as for a teleport.
	drive.respawn()
	var apart: float = drive.car.global_position.distance_to(lorry.position)
	check(drive.traffic.vehicles.has(lorry) and apart > lorry.back + 3.0, "put back %.1f m from the lorry" % apart)
	for part: Array in TrafficRig.footprints(lorry):
		check(not TrafficRig.overlap(part[0], part[1], drive.car.global_transform, Vector2(0.92, 2.4)), "not in it")
	await _done(drive)

	drive = await _drive(&"saloon", 1.0)
	drive.traffic.spawning = false
	drive.traffic.clear()
	here = _lane_here(drive)
	lorry = drive.traffic.spawn(&"lorry", here["lane"], float(here["s"]) + 25.0, 0.0)
	lorry.halt = 1000.0
	await physics_steps(2)
	drive.car.linear_velocity = -drive.car.global_basis.z * 14.0
	await physics_steps(360)
	check(drive.audio.crashes == 1, "%d bangs for one crash" % drive.audio.crashes)
	await _done(drive)


func test_starts_with_a_long_road_ahead_and_says_when_the_map_ends() -> void:
	var drive: DriveSession = await _drive()
	var found: Dictionary = _lane_here(drive)
	check(not found.is_empty(), "no lane under the start")
	if not found.is_empty():
		var lane: RoadNet.Lane = drive.traffic.net.lanes[found["lane"]]
		check(lane.length - float(found["s"]) > 1500.0, "only %.0f m of road ahead" % (lane.length - float(found["s"])))
	check(not drive.nearing_edge(), "warned at the start")
	var edge: float = drive.map.info.half_extent
	var at := Vector3(edge - 60.0, 0.0, 0.0)
	at.y = drive.map.height_at(at) + 1.0
	drive.car.place(Transform3D(Basis(Vector3.UP, -PI * 0.5), at))
	drive.car.linear_velocity = Vector3(15.0, 0.0, 0.0)
	await physics_steps(1)
	check(drive.nearing_edge() and drive._hint.visible and drive._hint.text == DriveSession.EDGE_HINT, "no warning at the edge")
	drive.car.linear_velocity = Vector3(-15.0, 0.0, 0.0)
	await physics_steps(1)
	check(not drive.nearing_edge() and not drive._hint.visible, "warned when driving back")
	await _done(drive)


## A driver who has been touched stops and looks, but in a queue he is not held for as long as somebody leans on him.
func test_a_queue_goes_on_with_a_car_against_the_one_before_it() -> void:
	var drive: DriveSession = await _drive(&"saloon", 1.0)
	drive.traffic.spawning = false
	drive.traffic.clear()
	var here: Dictionary = _lane_here(drive)
	var lane: RoadNet.Lane = drive.traffic.net.lanes[here["lane"]]
	for id: StringName in [&"saloon", &"lorry"]:
		var ahead: TrafficVehicle = drive.traffic.spawn(id, here["lane"], here["s"] + 16.0, 0.0)
		var car: Car = drive.car
		var heading: Vector3 = ahead.forward()
		var at: Vector3 = ahead.position - heading * (ahead.back + car.spec.length * 0.5 + 0.05)
		at.y = drive.map.height_at(at) + 0.3
		car.global_transform = Transform3D(Basis.looking_at(heading), at)
		car.linear_velocity = Vector3.ZERO
		car.reset_physics_interpolation()
		var from: Vector3 = ahead.position
		var stopped: float = 0.0
		var gone: float = -1.0
		for step: int in roundi(12.0 / DT):
			await physics_steps(1)
			stopped = maxf(stopped, ahead.halt)
			if gone < 0.0 and ahead.position.distance_to(from) > 10.0:
				gone = step * DT
		check(stopped > 3.0, "%s: the driver stops when he is touched" % id)
		check(gone > 3.0, "%s: and goes on after a while: gone %.1f, %s" % [id, gone, lane.kind])
		drive.traffic.remove(ahead)
	await _done(drive)


## A car that has run into the side of a trailer and rests there does not hold the lorry for ever.
func test_a_lorry_drives_on_with_a_car_against_its_trailer() -> void:
	var drive: DriveSession = await _drive(&"pickup", 1.0)
	drive.traffic.spawning = false
	drive.traffic.clear()
	var here: Dictionary = _lane_here(drive)
	var lorry: TrafficVehicle = drive.traffic.spawn(&"truck", here["lane"], here["s"] + 40.0, 0.0)
	await physics_steps(2)
	var car: Car = drive.car
	var side: Vector3 = -lorry.trailer_basis.x
	var tail: Vector3 = lorry.trailer_position
	var at: Vector3 = tail + side * (lorry.trailer.width * 0.5 + car.spec.length * 0.5 + 0.05)
	at.y = drive.map.height_at(at) + 0.3
	car.global_transform = Transform3D(Basis.looking_at(-side), at)
	car.linear_velocity = Vector3.ZERO
	car.reset_physics_interpolation()
	Input.action_press(&"drive_throttle", 0.4)
	var from: Vector3 = lorry.position
	var stopped: float = 0.0
	var gone: float = -1.0
	for step: int in roundi(30.0 / DT):
		await physics_steps(1)
		stopped = maxf(stopped, lorry.halt)
		if gone < 0.0 and lorry.position.distance_to(from) > 15.0:
			gone = step * DT
			break
	check(stopped > 3.0, "the driver stops when the trailer is touched")
	print("AGAINST A TRAILER: free after %.1f s" % gone)
	check(gone > 3.0, "and drives on after a while: gone %.1f, halt %.1f" % [gone, lorry.halt])
	await _done(drive)


## Beside the edge of the map a driver who follows the route is not told to turn round; anybody else is.
func test_the_route_along_the_edge_brings_no_warning() -> void:
	var drive: DriveSession = await _drive(&"saloon")
	check(drive.guidance != null, "the car is led on this map")
	drive.car.global_position = Vector3(drive.map.info.half_size.x - 60.0, drive.car.global_position.y, drive.car.global_position.z)
	drive.car.linear_velocity = Vector3(20.0, 0.0, 0.0)
	check(drive.warns_of_edge(), "warned without a route")
	drive.guidance.route = Route.new()
	drive.guidance.route.valid = true
	drive.guidance.progress = Route.Progress.new()
	drive.guidance.progress.off_route = false
	check(not drive.warns_of_edge(), "not warned on the route")
	drive.guidance.progress.off_route = true
	check(drive.warns_of_edge(), "warned once off it")
	drive.guidance.clear()
	await _done(drive)
