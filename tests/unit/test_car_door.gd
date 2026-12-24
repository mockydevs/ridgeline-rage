extends TestCase
## The driver's door that opens, on the saloon and the pickup.

const CARS: Array[StringName] = [&"saloon", &"pickup"]
## The near bodies' bounds before the door was cut out of them.
const OUTLINE := {
	&"saloon": [Vector3(-1.0494, 0.2042, -2.4198), Vector3(1.0504, 1.45, 2.4272)],
	&"pickup": [Vector3(-1.098, 0.3782, -2.6058), Vector3(1.0995, 1.8997, 2.8)],
}


func _drive(id: StringName) -> DriveSession:
	var drive := DriveSession.new()
	drive.car_id = id
	drive.start_map = MapCatalog.TEST_PARK
	drive.traffic_share = 0.0
	tree.root.add_child(drive)
	await physics_steps(30)
	return drive


func _done(drive: DriveSession) -> void:
	drive.free()
	await physics_steps(2)


func test_shut_the_outline_is_the_old_one() -> void:
	for id: StringName in CARS:
		var root: Node3D = (load("res://assets/vehicles/hero/%s.glb" % id) as PackedScene).instantiate()
		var body := root.find_child("Body", true, false) as MeshInstance3D
		var leaf := root.find_child("Door_FR", true, false) as MeshInstance3D
		var box: AABB = (body.transform * body.mesh.get_aabb()).merge(leaf.transform * leaf.mesh.get_aabb())
		var was: Array = OUTLINE[id]
		check((box.position - (was[0] as Vector3)).abs().length() < 0.005, "%s: low corner %s" % [id, box.position])
		check((box.end - (was[1] as Vector3)).abs().length() < 0.005, "%s: high corner %s" % [id, box.end])
		root.free()


func test_the_handle_goes_out_and_forward_with_the_door() -> void:
	for id: StringName in CARS:
		var drive: DriveSession = await _drive(id)
		var view: CarView = drive.view_car
		check(view.has_door(), "%s: there is a door" % id)
		view.set_door(0.0)
		var shut: Vector3 = view.door_handle()
		check_between(shut.x, 0.8, 1.12, "%s: at the right side" % id)
		check_between(shut.y, 0.7, 1.25, "%s: at hand height" % id)
		check_between(shut.z, -0.4, 0.5, "%s: at the back of the front door" % id)
		var hinge: Vector3 = view.transform * (view._model.transform * view._door.position)
		view.set_door(1.0)
		var open: Vector3 = view.door_handle()
		check(open.x > shut.x + 0.5, "%s: outwards, %s from %s" % [id, open, shut])
		check(open.z < shut.z - 0.2, "%s: and towards the front" % id)
		check_near(open.y, shut.y, 0.001, "%s: the hinge is upright" % id)
		var from: Vector2 = Vector2(shut.x - hinge.x, shut.z - hinge.z)
		var to: Vector2 = Vector2(open.x - hinge.x, open.z - hinge.z)
		check_near(to.length(), from.length(), 0.001, "%s: the same distance from the hinge" % id)
		check_near(absf(rad_to_deg(from.angle_to(to))), 62.0, 0.1, "%s: the angle" % id)
		view.set_door(7.0)
		check(view.door_handle().is_equal_approx(open), "%s: no further than open" % id)
		# Inside, the cabin's share of the door goes with it, and the body's door is out of sight.
		view.set_door(0.6)
		view.set_inside(true)
		var leaf := view.cabin.find_child("Door_FR", true, false) as Node3D
		check(leaf != null and not view._door.visible, "%s: the cabin has a door of its own" % id)
		check_near(rad_to_deg(leaf.rotation.y), 62.0 * 0.6, 0.1, "%s: at the angle it had" % id)
		view.set_door(0.0)
		check_near(leaf.rotation.y, 0.0, 0.001, "%s: and it shuts" % id)
		view.set_inside(false)
		check(view._door.visible, "%s: the body's door is back" % id)
		await _done(drive)


## No edge of the door passes through the body, the front wing included, at any opening. What lies
## within a few centimetres of the hinge is left out: there the two are made to meet.
func test_open_it_does_not_cut_the_body() -> void:
	for id: StringName in CARS:
		var root: Node3D = (load("res://assets/vehicles/hero/%s.glb" % id) as PackedScene).instantiate()
		var body := root.find_child("Body", true, false) as MeshInstance3D
		var leaf := root.find_child("Door_FR", true, false) as MeshInstance3D
		var solid: TriangleMesh = body.mesh.generate_triangle_mesh()
		var faces: PackedVector3Array = leaf.mesh.get_faces()
		for open: float in [0.25, 0.5, 1.0]:
			var turn := Transform3D(Basis(Vector3.UP, CarView.DOOR_ANGLE * open), leaf.position)
			var cuts: int = 0
			var worst: Vector3 = Vector3.ZERO
			for i: int in range(0, faces.size(), 3):
				for k: int in 3:
					var a: Vector3 = turn * faces[i + k]
					var b: Vector3 = turn * faces[i + (k + 1) % 3]
					var hit: Dictionary = solid.intersect_segment(a, b)
					if hit.is_empty():
						continue
					var at: Vector3 = hit["position"]
					if Vector2(at.x - leaf.position.x, at.z - leaf.position.z).length() > 0.09:
						cuts += 1
						worst = at
			check(cuts == 0, "%s: at %.2f open, %d edges pass through the body, one at %s" % [id, open, cuts, worst])
		root.free()


func test_setting_it_is_cheap() -> void:
	var drive: DriveSession = await _drive(&"saloon")
	var view: CarView = drive.view_car
	var best: float = INF
	for round_: int in 5:
		var start: int = Time.get_ticks_usec()
		for i: int in 2000:
			view.set_door(float(i % 100) / 99.0)
		best = minf(best, float(Time.get_ticks_usec() - start) / 2000.0)
	check(best < 20.0, "%.1f microseconds" % best)
	await _done(drive)


func test_without_a_door_nothing_happens() -> void:
	var view := CarView.new()
	view.set_door(1.0)
	check(not view.has_door() and view.door_open == 0.0, "no door to open")
	check(view.door_handle() == Vector3.ZERO, "no handle")
	view.free()


func test_the_swing() -> void:
	check_near(CarView.swing(0.0), 0.0, 0.001, "starts shut")
	check_near(CarView.swing(1.0), 1.0, 0.001, "rests open")
	check(CarView.swing(0.1) < 0.05, "starts slowly")
	check_near(CarView.swing(0.75), 1.0, 0.001, "meets the stop")
	check_between(CarView.swing(0.875), 0.9, 0.95, "comes back once")
	check_near(CarView.swing(0.0, true), 1.0, 0.001, "shutting starts open")
	check_near(CarView.swing(1.0, true), 0.0, 0.001, "and ends shut")
	check(CarView.swing(0.9, true) - CarView.swing(1.0, true) > 0.1, "firmly: faster than the swing as a whole")
	for i: int in 100:
		check(CarView.swing((i + 1) / 100.0, true) < CarView.swing(i / 100.0, true), "shutting only shuts")
