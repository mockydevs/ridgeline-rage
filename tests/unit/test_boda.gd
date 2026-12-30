extends TestCase
## Motorcycle taxis: how they look, keep left and let others by, fall over, and wait at stages.

const DT: float = 1.0 / 60.0


func _straight(kind: String = "trunk") -> TrafficRig:
	return TrafficRig.new(self, [TrafficRig.road(kind, [[0.0, 0.0], [900.0, 0.0]])])


func _triangles(mesh: Mesh) -> int:
	var total: int = 0
	for i: int in mesh.get_surface_count():
		total += (mesh.surface_get_arrays(i)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return total


func test_every_look_is_within_budget_and_stands_on_the_ground() -> void:
	for variant: int in BodaMeshes.VARIANTS:
		for state: int in BodaMeshes.State.size():
			var look: Dictionary = BodaMeshes.look(variant, state as BodaMeshes.State)
			var what: String = "variant %d state %d" % [variant, state]
			var near: int = 0
			var materials: Dictionary = {}
			for part: String in ["Body", "Wheel_F", "Wheel_R"]:
				check(look.has(part) == (part == "Body" or state != BodaMeshes.State.FALLEN_PEOPLE), "%s: %s" % [what, part])
				if look.has(part):
					var mesh: Mesh = look[part]
					near += _triangles(mesh)
					for i: int in mesh.get_surface_count():
						materials[mesh.surface_get_material(i)] = true
			check(near > 3000 and near <= 45000, "%s: %d triangles close up" % [what, near])
			check(materials.size() <= 3, "%s: %d materials" % [what, materials.size()])
			var middle: Mesh = look["Mid"]
			check(_triangles(middle) > 500 and _triangles(middle) <= 9000, "%s: %d triangles further off" % [what, _triangles(middle)])
			var far: Mesh = look["Far"]
			check(_triangles(far) > 100 and _triangles(far) <= 1500, "%s: %d triangles far off" % [what, _triangles(far)])
			check(far.get_surface_count() == 1, "%s: more than one draw call far off" % what)
			for level: String in ["Body", "Mid", "Far"]:
				var box: AABB = (look[level] as Mesh).get_aabb()
				check(box.position.y > -0.03, "%s %s reaches %.2f m under the ground" % [what, level, box.position.y])
				check(box.end.y < 2.12, "%s %s stands %.2f m tall" % [what, level, box.end.y])
	# Someone sat on the ground is not as tall as someone astride.
	var sat: AABB = (BodaMeshes.look(0, BodaMeshes.State.FALLEN_PEOPLE)["Body"] as Mesh).get_aabb()
	check(sat.end.y < 1.15 and sat.position.y < 0.1, "people by a fallen boda: %s" % sat)


func test_parked_views_spread_a_stage_over_frames() -> void:
	var traffic := Traffic.new()
	tree.root.add_child(traffic)
	for distance: float in [200.0, 180.0, 190.0]:
		var v := TrafficVehicle.new()
		v.kind = VehicleKinds.of(&"boda")
		v.position = Vector3.RIGHT * distance
		v.stage = 1
		traffic.parked.append(v)
	var bikes: Array[TrafficVehicle] = traffic.parked
	traffic._update_parked_views(Vector3.ZERO, DT)
	check(bikes[1].view != null and bikes[0].view == null and bikes[2].view == null, "nearest first")
	traffic._update_parked_views(Vector3.RIGHT * 400.0, DT)
	check(bikes[0].view != null and bikes[2].view == null, "camera movement changes priority")
	traffic._update_parked_views(Vector3.ZERO, DT)
	check(bikes[2].view != null, "whole stage is shown")
	traffic._update_parked_views(Vector3.LEFT * 100.0, DT)
	check(bikes[0].view == null and bikes[1].view == null and bikes[2].view == null, "distant views released")
	check(traffic.parked.size() == 3, "simulation retains parked bikes")
	traffic.free()


func test_keeps_to_the_left_edge_and_lets_a_faster_vehicle_by_without_touching() -> void:
	for faster: StringName in [&"saloon", &"truck"]:
		var rig: TrafficRig = _straight()
		var lane: Dictionary = rig.lane_at(100.0, -2.2, Vector3.RIGHT)
		var boda: TrafficVehicle = rig.traffic.spawn(&"boda", lane["lane"], lane["s"], 9.0)
		boda.stop_at = -1.0
		boda.eagerness = 0.6
		for step: int in 120:
			rig.traffic.step(DT)
		# Travelling east, left is north, -Z.
		check(boda.position.z < -3.0, "%s: boda at z %.2f, not by the left edge" % [faster, boda.position.z])
		var behind: Dictionary = rig.lane_at(40.0, -2.2, Vector3.RIGHT)
		var v: TrafficVehicle = rig.traffic.spawn(faster, behind["lane"], behind["s"], 14.0)
		var hit: bool = false
		for step: int in 3000:
			rig.traffic.step(DT)
			hit = hit or TrafficRig.collide(v, boda)
			if v.position.x - boda.position.x > 30.0:
				break
		check(not hit, "%s ran into the boda" % faster)
		check(v.position.x > boda.position.x + 25.0, "%s never got by: %.0f behind %.0f" % [faster, v.position.x, boda.position.x])
		rig.close()


func test_ridden_into_it_falls_stops_and_leaves_nobody_in_the_air() -> void:
	var rig: TrafficRig = _straight()
	var lane: Dictionary = rig.lane_at(100.0, -2.2, Vector3.RIGHT)
	var boda: TrafficVehicle = rig.traffic.spawn(&"boda", lane["lane"], lane["s"], 10.0)
	boda.colour = 0
	var view := VehicleView.new()
	tree.root.add_child(view)
	view.build(boda)
	var rider := rig.bike(boda.position + Vector3(2.0, 0.0, 0.0), true) as RigidBody3D
	rider.linear_velocity = Vector3(-6.0, 0.0, 0.0)
	for step: int in 240:
		rider.global_position += rider.linear_velocity * DT
		rig.traffic.step(DT)
		view.show_vehicle(boda, 10.0, Vector3.ZERO, DT)
		if step == 1:
			check(boda.down >= 0.0, "not knocked over")
			check(view.find_child("Fallen", false, false) != null, "the riders are not on the ground at once")
	check(boda.speed < 0.1, "still doing %.1f m/s" % boda.speed)
	var bike: Node3D = view.find_child("Lean", false, false)
	check(bike.rotation.z > 1.2, "the bike is not lying down: %.2f rad" % bike.rotation.z)
	for node: Node in view.find_children("Body", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		var box: AABB = mesh.global_transform * mesh.mesh.get_aabb()
		check(box.position.y < 0.25, "something is left in the air: lowest point %.2f m" % box.position.y)
	view.free()
	rig.close()


func test_the_ones_waiting_stand_upright_clear_of_every_lane() -> void:
	var map := MaiMahiu.new()
	tree.root.add_child(map)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MaiMahiu.DATA_DIR.path_join("map.json")))
	var traffic := Traffic.new()
	traffic.drawing = false
	traffic.setup(data["roads"], Callable(map, &"height_at"), 3)
	tree.root.add_child(traffic)
	traffic.set_physics_process(false)
	BodaStages.fill(traffic)
	check(traffic.parked.size() >= 4, "only %d waiting on the whole map" % traffic.parked.size())
	for v: TrafficVehicle in traffic.parked:
		check(v.basis.y.y > 0.99 and v.speed == 0.0, "not standing upright and still")
		check_near(v.position.y, map.height_at(v.position), 0.05, "off the ground")
		for lane: RoadNet.Lane in traffic.net.lanes:
			for i: int in lane.points.size() - 1:
				var p: Vector3 = Geometry3D.get_closest_point_to_segment(v.position, lane.points[i], lane.points[i + 1])
				if p.distance_to(v.position) < 2.4:
					check(false, "a parked boda %.1f m from the middle of a lane at %s" % [p.distance_to(v.position), v.position.round()])
	traffic.free()
	map.get_parent().remove_child(map) # waits for its threads, or it is locked
	map.free()


func test_five_minutes_of_bodas_among_the_traffic_without_a_touch() -> void:
	var rig := TrafficRig.new(self, [TrafficRig.road("trunk", [[0.0, 0.0], [600.0, 0.0], [600.0, 500.0]]),
			TrafficRig.road("tertiary", [[300.0, 0.0], [300.0, 400.0]])], TrafficRig.flat, 7)
	rig.traffic.spawning = true
	rig.traffic.limit = 16
	rig.bike(Vector3(330.0, 1.0, 40.0))
	var bodas: Dictionary = {}
	var hits: PackedStringArray = []
	var off_left: int = 0
	var looks: int = 0
	for step: int in 3000:
		rig.traffic.step(0.1)
		var list: Array[TrafficVehicle] = rig.traffic.vehicles
		# The rig's roads hold few places to start from: keep a fair number of bodas on them.
		if step % 100 == 0:
			var from: Dictionary = rig.lane_at(40.0 + (step % 500), -2.2, Vector3.RIGHT)
			if not from.is_empty():
				rig.traffic.spawn(&"boda", from["lane"], from["s"], -1.0)
		for i: int in list.size():
			var v: TrafficVehicle = list[i]
			if v.kind.id != &"boda":
				continue
			bodas[v.id] = true
			var lane: RoadNet.Lane = rig.traffic.net.lanes[v.route[0]]
			if lane.node < 0 and v.passing_left <= 0.0 and v.s > 30.0 and lane.length - v.s > 30.0:
				looks += 1
				off_left += int(v.lateral > -0.2)
			for other: TrafficVehicle in list:
				if other != v and TrafficRig.collide(v, other) and hits.size() < 6:
					hits.append("%.0f s: boda and %s at %s" % [step * 0.1, other.kind.id, v.position.round()])
	check(bodas.size() >= 5, "only %d bodas rode" % bodas.size())
	check(hits.is_empty(), "%s" % [hits])
	check(looks > 100 and off_left < looks / 20, "%d of %d looks not on the left" % [off_left, looks])
	rig.close()


func test_every_stage_has_a_shade_on_level_clear_ground() -> void:
	var map := MaiMahiu.new()
	tree.root.add_child(map)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MaiMahiu.DATA_DIR.path_join("map.json")))
	var traffic := Traffic.new()
	traffic.drawing = false
	traffic.setup(data["roads"], Callable(map, &"height_at"), 3)
	traffic.bush = Callable(map, &"bush_cover")
	var lines: Array[Curve3D] = [map.trail()]
	lines.append_array(map.shortcuts())
	for line: Curve3D in lines:
		traffic.trails.append(line.get_baked_points())
		traffic.net.add_crossings(line.get_baked_points())
	tree.root.add_child(traffic)
	traffic.set_physics_process(false)
	BodaStages.fill(traffic)
	check(traffic.stages.size() >= 2, "only %d stages" % traffic.stages.size())
	var roads_at: Dictionary = {}
	for stage: Dictionary in traffic.stages:
		var roads: Array = roads_at.get_or_add(stage["anchor"], [])
		check(not stage["piece"] in roads, "two stages on one road at one junction")
		roads.append(stage["piece"])
		check(roads.size() <= 2, "%d stages at one junction" % roads.size())
	for stage: Dictionary in traffic.stages:
		var frame: Transform3D = stage["frame"]
		var where: Vector3 = frame.origin.round()
		# Past the detailed map there is no verge or plants, and the road breaks off.
		check(maxf(absf(frame.origin.x), absf(frame.origin.z)) <= MaiMahiu.HALF - 40, "a stage at the map's edge: %s" % where)
		var waiting: int = (stage["bikes"] as Array).size()
		check(waiting >= 2 and waiting <= 6, "%d bodas at %s" % [waiting, where])
		var shade: Node3D = BodaStage.build(stage["kind"], stage["paint"], frame, Callable(map, &"height_at"))
		check(shade.find_child("Solid", false, false).get_child_count() >= 6, "nothing solid at %s" % where)
		shade.free()
		for x: float in [-3.75, -1.25, 1.25, 3.75]:
			for z: float in [-1.6, 0.0, 1.6]:
				var foot: Vector3 = frame * Vector3(x, 0.0, z)
				check(absf(foot.y - map.height_at(foot)) <= 0.055,
						"floor %.2f m off the ground at %s" % [foot.y - map.height_at(foot), where])
		for x: float in [-5.2, 0.0, 5.2]:
			for z: float in [-2.15, 1.0, 4.5]:
				var p: Vector3 = frame * Vector3(x, 0.0, z)
				p.y = map.height_at(p)
				check(traffic.net.near(p, 2.4).is_empty(), "a plot reaches into a lane at %s" % where)
				for trail: PackedVector3Array in traffic.trails:
					for q: Vector3 in trail:
						if Vector2(q.x - p.x, q.z - p.z).length() < 5.5:
							check(false, "a plot on the racing line at %s" % where)
	# Nothing grows in a plot.
	var planting: MapPlanting = map.plants().planting
	map.clear_ground(BodaStages.clearings(traffic))
	for stage: Dictionary in traffic.stages:
		var frame: Transform3D = stage["frame"]
		var inverse: Transform3D = frame.affine_inverse()
		var grown: int = 0
		for big: bool in [true, false]:
			var size: int = MapPlanting.BIG_TILE if big else MapPlanting.SMALL_TILE
			for dx: float in [-6.0, 6.0]:
				for dz: float in [-6.0, 6.0]:
					var tile := Vector2i(floori((frame.origin.x + dx) / size), floori((frame.origin.z + dz) / size))
					var made: Dictionary = planting.big_tile(tile) if big else planting.small_tile(tile)
					for cell: Vector2i in made["cells"]:
						for buffer: PackedFloat32Array in (made["cells"][cell] as Dictionary).values():
							for i: int in range(0, buffer.size(), MapPlanting.STRIDE):
								var local: Vector3 = inverse * Vector3(buffer[i + 3], frame.origin.y, buffer[i + 11])
								grown += int(absf(local.x) < 5.2 and local.z > -2.15 and local.z < 4.6)
		check(grown == 0, "%d plants inside the plot at %s" % [grown, frame.origin.round()])
	traffic.free()
	map.get_parent().remove_child(map) # waits for its threads, or it is locked
	map.free()


## Would stand still for ever if the main thread only waited: the worker needs it to answer for the
## rendering server.
func test_a_ride_left_at_once_does_not_wait_for_all_the_looks() -> void:
	BodaMeshes.settle()
	BodaMeshes._looks = {}
	BodaMeshes.warm_apart()
	await physics_steps(2)
	BodaMeshes.stop()
	check(not BodaMeshes.baking(), "the worker has stopped")
	var made: int = BodaMeshes._looks.size()
	print("  %d looks made before it was stopped" % made)
	check(made < BodaMeshes.VARIANTS * BodaMeshes.UPRIGHT.size(), "stopped early")
	BodaMeshes.warm_apart()
	check(BodaMeshes.baking() or BodaMeshes._warmed(), "the next ride goes on with it")
	BodaMeshes.settle()
	check(BodaMeshes._warmed(), "and makes the rest")


func test_who_was_knocked_over_gets_up_and_rides_on() -> void:
	var rig: TrafficRig = _straight()
	var lane: Dictionary = rig.lane_at(100.0, -2.2, Vector3.RIGHT)
	var boda: TrafficVehicle = rig.traffic.spawn(&"boda", lane["lane"], lane["s"], 5.0)
	rig.traffic.knock_over(boda)
	var from: Vector3 = boda.position
	for step: int in int((Traffic.LIES - 1.0) / DT):
		rig.traffic.step(DT)
	check(boda.down >= 0.0, "up again at once")
	for step: int in int(11.0 / DT):
		rig.traffic.step(DT)
	check(boda.down < 0.0 and is_equal_approx(boda.size.y, boda.kind.height), "still lies there")
	check(boda.position.x > from.x + 10.0, "does not ride on: %.1f m" % (boda.position.x - from.x))
	rig.close()


## A driver who stops for it and waits must not keep it down for ever: twice in three long drives one did.
func test_who_was_knocked_over_gets_clear_of_who_stands_there_and_rides_on() -> void:
	for side: float in [1.2, -1.2]:
		var rig: TrafficRig = _straight()
		var lane: Dictionary = rig.lane_at(100.0, -2.2, Vector3.RIGHT)
		var boda: TrafficVehicle = rig.traffic.spawn(&"boda", lane["lane"], lane["s"], 5.0)
		rig.traffic.knock_over(boda)
		for step: int in 120:
			rig.traffic.step(DT)
		var there := rig.bike(boda.position + Vector3(0.0, 0.0, side), true) as RigidBody3D
		var from: Vector3 = boda.position
		var fell: float = boda.lateral
		var least: float = INF
		for step: int in int((Traffic.LIES + 15.0) / DT):
			var lay: bool = boda.down >= 0.0
			rig.traffic.step(DT)
			check(absf(boda.lateral - fell) <= Traffic.WALKS_MOST + 0.01 or boda.down < 0.0, "walked too far")
			if lay and boda.down < 0.0:
				least = there.global_position.distance_to(boda.position)
		check(least >= 1.95 and least < INF, "side %.1f: gets up %.2f m from who stands there" % [side, least])
		check(boda.position.x > from.x + 10.0, "side %.1f: does not ride on: %.1f m" % [side, boda.position.x - from.x])
		rig.close()


func test_who_was_knocked_over_gets_clear_of_a_car_that_waits_beside_them() -> void:
	_beside_a_car(1.45)


## The driver had rolled on until the car stood right over the place: 1.8 m to the side were not enough, and the
## road to Karatina stayed closed.
func test_who_was_knocked_over_gets_clear_of_a_car_that_stands_over_them() -> void:
	_beside_a_car(-0.19)
	_beside_a_car(-0.19, 0.17) # not quite along the road
	_beside_a_car(-0.6)


func _beside_a_car(to_the_right: float, askew: float = 0.0) -> void:
	for id: StringName in [&"pickup", &"saloon"]:
		var cars := CarRig.new(tree, id)
		cars.input.handbrake = true
		var rig: TrafficRig = _straight()
		rig.traffic.track(cars.car)
		var lane: Dictionary = rig.lane_at(100.0, -2.2, Vector3.RIGHT)
		var boda: TrafficVehicle = rig.traffic.spawn(&"boda", lane["lane"], lane["s"], 5.0)
		rig.traffic.knock_over(boda)
		rig.traffic.step(DT)
		cars.car.freeze = true
		cars.car.global_transform = Transform3D(Basis(Vector3.UP, -PI * 0.5 + askew), boda.position + Vector3(-1.0, 0.0, to_the_right))
		check(Traffic._car_touches(boda.basis, boda.position, boda.size, cars.car), "%s: the car stands against it" % id)
		var from: Vector3 = boda.position
		var half := Vector2(cars.car.spec.width, cars.car.spec.length) * 0.5
		var touches: int = 0
		for step: int in int((Traffic.LIES + 25.0) / DT):
			rig.traffic.step(DT)
			if boda.down < 0.0:
				for part: Array in TrafficRig.footprints(boda):
					touches += int(TrafficRig.overlap(part[0], part[1], cars.car.global_transform, half))
		check(boda.down < 0.0, "%s: still lies there" % id)
		check(touches == 0, "%s: rides into the car, %d steps" % [id, touches])
		check(boda.position.x > from.x + 10.0, "%s: does not ride on: %.1f m" % [id, boda.position.x - from.x])
		rig.close()
		cars.close()
