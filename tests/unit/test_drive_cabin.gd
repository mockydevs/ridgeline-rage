extends TestCase
## The view from the driver's seat.

const CARS: Array[StringName] = [&"saloon", &"pickup"]


func _drive(id: StringName) -> DriveSession:
	var drive := DriveSession.new()
	drive.car_id = id
	drive.start_map = MapCatalog.TEST_PARK
	drive.traffic_share = 0.0
	tree.root.add_child(drive)
	await physics_steps(60)
	return drive


func _done(drive: DriveSession) -> void:
	for action: StringName in [&"drive_throttle", &"drive_left", &"drive_right", &"drive_look_left", &"drive_look_right"]:
		Input.action_release(action)
	drive.free()
	await physics_steps(2)


func _tap(action: StringName) -> void:
	Input.action_press(action)
	await physics_steps(3)
	Input.action_release(action)
	await physics_steps(3)


func _to(drive: DriveSession, view: DriveSession.View) -> void:
	while drive.view != view:
		await _tap(&"drive_view")
	await tree.process_frame
	await tree.process_frame


func _nodes() -> float:
	return Performance.get_monitor(Performance.OBJECT_NODE_COUNT)


func _body_shown(drive: DriveSession) -> bool:
	return (drive.view_car.find_child("Body", true, false) as MeshInstance3D).visible


func test_round_the_views_four_times_leaves_nothing() -> void:
	for id: StringName in CARS:
		var drive: DriveSession = await _drive(id)
		check(_body_shown(drive) and drive.view_car.cabin == null, "%s: the body and no cabin outside" % id)
		var before: float = -1.0
		var orphans: float = -1.0
		var kept: CarCabin = null
		for round_: int in 4:
			await _to(drive, DriveSession.View.INSIDE)
			var cabin: CarCabin = drive.view_car.cabin
			check(cabin != null and cabin.mirrors.size() == 2, "%s: cabin and two mirrors inside" % id)
			check(not _body_shown(drive), "%s: the body with its dark glass and figure is hidden inside" % id)
			check((drive.view_car.wheels[0] as Node3D).is_visible_in_tree(), "%s: the wheels stay" % id)
			check_near(drive.get_viewport().get_camera_3d().near, 0.05, 0.001, "%s: near plane" % id)
			check(drive._hud.small_label.visible and not drive._hud.speed_label.is_visible_in_tree(), "%s: small readout" % id)
			var mirrors: Array = cabin.mirrors.duplicate()
			await _to(drive, DriveSession.View.CHASE)
			await tree.process_frame
			check(_body_shown(drive), "%s: the body is back" % id)
			# It waits outside the tree, where no viewport draws, and it is the same one each time.
			check(drive.view_car.cabin == null and not cabin.is_inside_tree(), "%s: the cabin is out of the scene" % id)
			check(mirrors.all(func(m: Node) -> bool: return not m.is_inside_tree()), "%s: a mirror still renders" % id)
			check(kept == null or kept == cabin, "%s: a second cabin was built" % id)
			kept = cabin
			check(not drive._hud.small_label.visible and drive._hud.speed_label.is_visible_in_tree(), "%s: big readout" % id)
			if before < 0.0:
				before = _nodes()
				orphans = Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
			check(_nodes() == before, "%s: %d nodes, %d after the first round" % [id, _nodes(), before])
			check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == orphans, "%s: more is left outside the tree each round" % id)
		await _done(drive)


func test_the_eye_is_in_the_cabin_on_the_right() -> void:
	for id: StringName in CARS:
		var drive: DriveSession = await _drive(id)
		await _to(drive, DriveSession.View.INSIDE)
		var camera: Camera3D = drive.get_viewport().get_camera_3d()
		var eye: Vector3 = drive.car.global_transform.affine_inverse() * camera.global_position
		check_between(eye.x, 0.3, 0.55, "%s: right of the middle" % id)
		check_between(eye.y, 1.1 if id == &"saloon" else 1.48, 1.24 if id == &"saloon" else 1.62, "%s: eye height" % id)
		check_between(eye.z, -0.6, 0.4, "%s: between screen and seat back" % id)
		check_near(camera.fov, 68.0, 4.5, "%s: field of view" % id)
		# Under a roof, over a floor, between two sides.
		var solid: Array = _triangles(drive, ["Cabin", "Fittings", "Outer", "DoorCabin", "DoorFittings", "DoorOuter"])
		for way: Array in [[Vector3.UP, 0.1, 0.45], [Vector3.DOWN, 0.6, 1.2], [Vector3(1.0, -0.8, 0.0).normalized(), 0.2, 0.75]]:
			var far: float = _cast(solid, eye, way[0])
			check_between(far, way[1], way[2], "%s: from the eye towards %s" % [id, way[0]])
		check(-camera.global_basis.z.dot(-drive.car.global_basis.z) > 0.9, "%s: looking ahead" % id)
		await _done(drive)


## Triangle meshes of the cabin's parts, each with the transform into the car's space.
func _triangles(drive: DriveSession, names: Array) -> Array:
	var out: Array = []
	for label: String in names:
		var mesh := drive.view_car.cabin.part(label) as MeshInstance3D
		out.append([mesh.mesh.generate_triangle_mesh(),
				drive.car.global_transform.affine_inverse() * mesh.global_transform])
	return out


## How far along a ray of the car's space the first surface is; INF when there is none.
func _cast(solid: Array, from: Vector3, way: Vector3) -> float:
	var best: float = INF
	for entry: Array in solid:
		var back: Transform3D = (entry[1] as Transform3D).affine_inverse()
		var hit: Dictionary = (entry[0] as TriangleMesh).intersect_ray(back * from, (back.basis * way).normalized())
		if not hit.is_empty():
			best = minf(best, ((entry[1] as Transform3D) * (hit["position"] as Vector3)).distance_to(from))
	return best


func test_the_road_ahead_is_not_covered() -> void:
	for id: StringName in CARS:
		var drive: DriveSession = await _drive(id)
		await _to(drive, DriveSession.View.INSIDE)
		var eye: Vector3 = drive.view_car.cabin.eye_at()
		var base: float = -1.02 if id == &"saloon" else -1.19
		var solid: Array = _triangles(drive, ["Cabin", "Fittings", "Outer", "DoorCabin", "DoorFittings", "DoorOuter", "SteeringWheel", "HandL", "HandR", "ArmUpperL",
				"ArmUpperR", "ArmForeL", "ArmForeR", "Screen", "MirrorCentre", "Cluster", "StalkLeft", "StalkRight", "Beads"])
		for down: float in [0.0, 2.0, 4.0, 6.0, 8.0]:
			var run: float = 0.0
			var widest: float = 0.0
			var blocked: float = 0.0
			var azimuth: float = -25.0
			while azimuth <= 25.0:
				var way: Vector3 = Basis(Vector3.UP, deg_to_rad(-azimuth)) * (Basis(Vector3.RIGHT, deg_to_rad(-down)) * Vector3.FORWARD)
				# Beyond the foot of the screen a ray has left the cabin: what it meets there is the bonnet.
				var far: float = _cast(solid, eye, way)
				if far < INF and eye.z + way.z * far > base:
					run += 0.5
					blocked += 0.5
					widest = maxf(widest, run)
				else:
					run = 0.0
				azimuth += 0.5
			check(widest <= 6.0, "%s: %.0f degrees down, something %.1f degrees wide" % [id, down, widest])
			check(blocked <= 12.0, "%s: %.0f degrees down, %.1f degrees covered" % [id, down, blocked])
		await _done(drive)


## Where a real car has its middle pillar and the edge of its roof there is something to see, on both
## sides; through the middle of each side window there is nothing.
func test_the_side_windows_have_pillars_and_a_roof_edge_round_them() -> void:
	# Points in the car's space, right side; the left is the mirror image.
	# The saloon's are read off its body's own windows: see _frames_of.
	var solid_at: Dictionary = {
		&"saloon": _frames_of(&"saloon"),
		&"pickup": [Vector3(0.80, 1.34, -0.09), Vector3(0.77, 1.47, -0.09), Vector3(0.73, 1.60, -0.09),
				Vector3(0.69, 1.72, -0.40), Vector3(0.69, 1.72, 0.30)],
	}
	var open_at: Dictionary = {
		&"saloon": [Vector3(0.68, 1.12, 0.02), Vector3(0.68, 1.15, 0.75), Vector3(-0.68, 1.12, -0.15), Vector3(-0.68, 1.15, 0.85)],
		&"pickup": [Vector3(0.75, 1.48, -0.38), Vector3(0.75, 1.48, 0.28), Vector3(-0.75, 1.48, -0.55), Vector3(-0.78, 1.46, 0.40)],
	}
	for id: StringName in CARS:
		var drive: DriveSession = await _drive(id)
		await _to(drive, DriveSession.View.INSIDE)
		var eye: Vector3 = drive.view_car.cabin.eye_at()
		var solid: Array = _triangles(drive, ["Cabin", "Fittings", "Outer", "DoorCabin", "DoorFittings", "DoorOuter"])
		for right: Vector3 in solid_at[id]:
			for side: float in [1.0, -1.0]:
				# The pickup's are mirrored; the saloon's were measured on the right side of the body.
				var point := Vector3(right.x * side, right.y, right.z)
				var far: float = _cast(solid, eye, (point - eye).normalized())
				check_near(far, eye.distance_to(point), 0.12, "%s: nothing to see at %s" % [id, point])
		# The seats may rightly stand before a window, so only the body and the door's trim are asked.
		var shell: Array = _triangles(drive, ["Cabin", "Outer", "DoorCabin", "DoorOuter"])
		for point: Vector3 in open_at[id]:
			var far: float = _cast(shell, eye, (point - eye).normalized())
			check(far > eye.distance_to(point) + 0.15, "%s: the window at %s is covered at %.2f m" % [id, point, far])
		await _done(drive)


## Points on the skin, right side, where the body has no glass though there is glass next to them: up
## the pillar between the two side windows, and just above each window along the roof. The cabin,
## built apart from the body, has to show something there.
func _frames_of(id: StringName) -> Array:
	var root: Node3D = (load("res://assets/vehicles/hero/%s.glb" % id) as PackedScene).instantiate()
	var glass := PackedVector3Array()
	var rest := PackedVector3Array()
	for label: String in ["Body", "Door_FR"]:
		var node := root.find_child(label, true, false) as MeshInstance3D
		for s: int in node.mesh.get_surface_count():
			var arrays: Array = node.mesh.surface_get_arrays(s)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for index: int in arrays[Mesh.ARRAY_INDEX]:
				if node.mesh.surface_get_name(s) == "glass":
					glass.append(node.transform * vertices[index])
				else:
					rest.append(node.transform * vertices[index])
	root.free()
	var panes := TriangleMesh.new()
	panes.create_from_faces(glass)
	var skin := TriangleMesh.new()
	skin.create_from_faces(rest)
	var out: Array = []
	for height: float in [1.03, 1.12, 1.22]:
		# Backwards along the side: front window, pillar, rear window.
		var from: float = INF
		var to: float = INF
		var z: float = 0.0
		while z < 0.8 and to == INF:
			var pane: bool = _side(panes, skin, height, z).x > 0.5
			if not pane and from == INF and _side(panes, skin, height, z - 0.005).x > 0.5:
				from = z
			elif pane and from != INF:
				to = z
			z += 0.005
		check(to - from > 0.03 and to - from < 0.2, "%s: a pillar between the windows at %.2f m" % [id, height])
		out.append(Vector3(_side(panes, skin, height, (from + to) * 0.5).y, height, (from + to) * 0.5))
	for z: float in [0.05, 0.65]:
		var top: float = 1.46
		while top > 1.0 and _side(panes, skin, top, z).x < 0.5:
			top -= 0.005
		check(top > 1.2, "%s: a window below the roof at z %.2f" % [id, z])
		out.append(Vector3(_side(panes, skin, top + 0.025, z).y, top + 0.025, z))
	return out


## What a level ray from the right meets first: (1 if glass, how far from the middle).
func _side(panes: TriangleMesh, skin: TriangleMesh, y: float, z: float) -> Vector2:
	var from := Vector3(2.0, y, z)
	var pane: Dictionary = panes.intersect_ray(from, Vector3.LEFT)
	var other: Dictionary = skin.intersect_ray(from, Vector3.LEFT)
	var pane_x: float = (pane["position"] as Vector3).x if not pane.is_empty() else -INF
	var other_x: float = (other["position"] as Vector3).x if not other.is_empty() else -INF
	return Vector2(1.0 if pane_x > other_x else 0.0, maxf(pane_x, other_x))


## What is near the eye is built of closed solids: a hole in one would show as a broken shape.
func test_the_fittings_have_no_holes() -> void:
	for id: StringName in CARS:
		var root: Node3D = CarCabin.scene_of(StringName("%s_new" % id)).instantiate()
		for label: String in ["Fittings", "DoorFittings", "SteeringWheel", "GearLever", "Handbrake", "StalkLeft", "StalkRight",
				"NeedleSpeed", "NeedleRevs"]:
			var open: int = _open_edges((root.find_child(label, true, false) as MeshInstance3D).mesh)
			check(open == 0, "%s: %s has %d open edges" % [id, label, open])
		root.free()


## Edges with a triangle on one side only, corners at the same place counting as one.
func _open_edges(mesh: Mesh) -> int:
	var points: Dictionary = {}
	var edges: Dictionary = {}
	var faces: PackedVector3Array = mesh.get_faces()
	for i: int in range(0, faces.size(), 3):
		var corner: Array[int] = []
		for k: int in 3:
			corner.append(points.get_or_add(Vector3i((faces[i + k] * 20000.0).round()), points.size()))
		for k: int in 3:
			var a: int = corner[k]
			var b: int = corner[(k + 1) % 3]
			if a != b:
				var edge := Vector2i(mini(a, b), maxi(a, b))
				edges[edge] = int(edges.get(edge, 0)) + 1
	return edges.values().count(1)


func test_needles_point_at_the_speed() -> void:
	for id: StringName in CARS:
		var drive: DriveSession = await _drive(id)
		await _to(drive, DriveSession.View.INSIDE)
		var cabin: CarCabin = drive.view_car.cabin
		var most: float = float(cabin.info["speed_max"])
		drive.car.freeze = true
		for speed: float in [0.0, 50.0, 100.0]:
			drive.car.linear_velocity = -drive.car.global_basis.z * speed / 3.6
			cabin.update(0.0)
			# 270 degrees from the lower left: zero is at 225 degrees from three o'clock.
			var want: float = 225.0 - 270.0 * speed / most
			var needle: Node3D = cabin.part("NeedleSpeed")
			var face: Node3D = cabin.part("Cluster")
			var tip: Vector3 = face.global_basis.inverse() * needle.global_basis.y
			check_near(rad_to_deg(angle_difference(deg_to_rad(want), atan2(tip.y, tip.x))), 0.0, 0.5, "%s: needle at %d km/h" % [id, speed])
		await _done(drive)


func test_the_wheel_and_the_hands_follow_the_steering() -> void:
	for id: StringName in CARS:
		var drive: DriveSession = await _drive(id)
		await _to(drive, DriveSession.View.INSIDE)
		var cabin: CarCabin = drive.view_car.cabin
		var wheel: Node3D = cabin.part("SteeringWheel")
		var radius: float = cabin.info["wheel"]["radius"]
		drive.car.freeze = true
		var lock: float = deg_to_rad(drive.car.spec.steer_lock_deg)
		drive.car.steer_angle = 0.2
		cabin.update(0.0)
		var top: Vector3 = drive.car.global_basis.inverse() * (wheel.global_transform * Vector3(0, radius, 0) - wheel.global_position)
		check(top.x > 0.05, "%s: steering right takes the top of the wheel right, %s" % [id, top])
		drive.car.steer_angle = lock
		cabin.update(0.0)
		check_near(rad_to_deg(cabin.wheel_turn), 225.0, 1.0, "%s: 450 degrees lock to lock" % id)
		for turned: float in [-90.0, 0.0, 90.0]:
			drive.car.steer_angle = lock * turned / 225.0
			cabin.update(0.0)
			for side: String in ["L", "R"]:
				var hand := cabin.part("Hand" + side) as MeshInstance3D
				var centre: Vector3 = wheel.global_position
				var axis: Vector3 = wheel.global_basis.z.normalized()
				# The nearest of the hand's own points to the middle line of the rim.
				var nearest: float = INF
				for p: Vector3 in hand.mesh.get_faces():
					var rel: Vector3 = hand.global_transform * p - centre
					var flat: Vector3 = rel - axis * rel.dot(axis)
					nearest = minf(nearest, (rel - flat.normalized() * radius).length())
				check(nearest < 0.02, "%s: %s hand %.3f m from the rim at %d" % [id, side, nearest, turned])
				check(absf(hand.global_position.distance_to(centre) - radius) < 0.02, "%s: %s grip off the rim" % [id, side])
				# The forearm ends at the wrist, on the hand: at the joint itself, 11 cm from the rim.
				var fore := cabin.part("ArmFore" + side) as Node3D
				var end: Vector3 = fore.global_transform * Vector3(0, 0, -float(cabin.info["arm"][1]))
				check(end.distance_to(hand.global_position) < 0.12, "%s: %s arm off its hand" % [id, side])
		await _done(drive)


func test_mirrors_and_looking_round() -> void:
	var drive: DriveSession = await _drive(&"saloon")
	await _to(drive, DriveSession.View.INSIDE)
	var cabin: CarCabin = drive.view_car.cabin
	for i: int in 2:
		var viewport: SubViewport = cabin.mirrors[i]
		var camera: Camera3D = viewport.get_child(0)
		check(viewport.size.x <= 256 and viewport.size.y <= 128, "small picture %s" % viewport.size)
		check(camera.far <= 120.0 and camera.cull_mask & PlantField.SMALL_LAYER == 0, "near things only, no grass")
		check((-camera.global_basis.z).dot(drive.car.global_basis.z) > 0.9, "mirror %d looks back" % i)
	# A true mirror: the picture's left edge is on the pane's right.
	var pane := cabin.part("MirrorCentre") as MeshInstance3D
	var arrays: Array = pane.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	for n: int in vertices.size():
		if absf(vertices[n].x) > 0.05:
			check((uvs[n].x < 0.5) == (vertices[n].x > 0.0), "mirror the wrong way round at %s" % vertices[n])
	Input.action_press(&"drive_look_right")
	await physics_steps(120)
	for i: int in 90:
		await tree.process_frame
	var camera: Camera3D = drive.get_viewport().get_camera_3d()
	check((-camera.global_basis.z).dot(drive.car.global_basis.x) > 0.9, "E looks right")
	Input.action_release(&"drive_look_right")
	await physics_steps(120)
	for i: int in 90:
		await tree.process_frame
	check(absf(cabin.look) < 0.01, "and eases back, %.2f" % cabin.look)
	await _done(drive)


func test_the_head_moves_very_little() -> void:
	var drive: DriveSession = await _drive(&"saloon")
	await _to(drive, DriveSession.View.INSIDE)
	var cabin: CarCabin = drive.view_car.cabin
	var rest: Transform3D = cabin.eye_transform()
	# A hard stop, a hard bend and a kerb, far beyond what the tyres can do.
	drive.car.freeze = true
	var moved: float = 0.0
	var turned: float = 0.0
	for i: int in 240:
		var right: Vector3 = drive.car.global_basis.x
		drive.car.linear_velocity = right * (i % 40) * 1.5 + Vector3.UP * (3.0 if (i / 20) % 2 == 0 else -3.0)
		cabin.update(1.0 / 60.0)
		var now: Transform3D = cabin.eye_transform()
		moved = maxf(moved, now.origin.distance_to(rest.origin))
		turned = maxf(turned, rest.basis.get_rotation_quaternion().angle_to(now.basis.get_rotation_quaternion()))
	check_between(moved, 0.004, 0.0401, "head moves")
	check(turned <= deg_to_rad(2.0) + 0.001, "head turns %.1f degrees" % rad_to_deg(turned))
	await _done(drive)


func test_the_car_can_be_emptied_and_only_the_driver_comes_back() -> void:
	for id: StringName in CARS:
		var drive: DriveSession = await _drive(id)
		var view: CarView = drive.view_car
		var driver: Person = view.driver.person
		var others := view.find_child("Body_Passengers", true, false) as MeshInstance3D
		check(driver.visible and not others.visible, "%s: a driver and no strangers" % id)
		view.set_people(false)
		check(not driver.visible and not others.visible, "%s: nobody in the parked car" % id)
		await _to(drive, DriveSession.View.INSIDE)
		await _to(drive, DriveSession.View.CHASE)
		check(not driver.visible and not others.visible, "%s: still nobody after a look inside" % id)
		view.set_people(true)
		check(driver.visible and not others.visible, "%s: the driver is back, alone" % id)
		await _to(drive, DriveSession.View.INSIDE)
		check(not driver.visible, "%s: the figure does not sit in the driver's eye" % id)
		await _done(drive)


## Out of the inside view the street sees a whole car with an empty seat; back in, the cabin is there.
func test_getting_out_of_the_inside_view() -> void:
	var drive: DriveSession = await _drive(&"saloon")
	await _to(drive, DriveSession.View.INSIDE)
	check(drive.view_car.cabin != null and not _body_shown(drive), "sits inside")
	check(drive.get_out(), "gets out")
	await tree.process_frame
	check(drive.view_car.cabin == null and _body_shown(drive), "the whole car stands there")
	check(not drive.view_car.people, "with nobody at the wheel")
	drive.get_in()
	await tree.process_frame
	check(drive.view == DriveSession.View.INSIDE and drive.view_car.cabin != null, "back to the same view")
	check(drive.view_car.people, "and the driver sits there again")
	await _done(drive)


## Building the cabin takes a tenth of a second: it is done once, and goes when the car goes.
func test_the_cabin_is_built_once_and_goes_with_the_car() -> void:
	var orphans: float = Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var drive: DriveSession = await _drive(&"saloon")
	await _to(drive, DriveSession.View.INSIDE)
	var first: CarCabin = drive.view_car.cabin
	await _to(drive, DriveSession.View.CHASE)
	check(drive.view_car.cabin == null and not first.is_inside_tree(), "the cabin is out of sight from outside")
	await _to(drive, DriveSession.View.INSIDE)
	check(drive.view_car.cabin == first, "the same cabin comes back")
	await _to(drive, DriveSession.View.CHASE)
	await _done(drive)
	check(not is_instance_valid(first), "the waiting cabin goes with the car")
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) <= orphans, "nothing is left behind")


## The strips and the marks on the switches shine after dark and are plain trim by day.
func test_the_cabin_lights_up_after_dark_only() -> void:
	for id: StringName in CARS:
		for time: StringName in [TimeOfDay.DAY, TimeOfDay.NIGHT]:
			var drive := DriveSession.new()
			drive.car_id = id
			drive.start_map = MapCatalog.TEST_PARK
			drive.start_time = time
			tree.root.add_child(drive)
			await physics_steps(3)
			await _to(drive, DriveSession.View.INSIDE)
			var found: Dictionary = {}
			for node: Node in drive.view_car.cabin.find_children("*", "MeshInstance3D", true, false):
				var mesh := node as MeshInstance3D
				for i: int in mesh.mesh.get_surface_count():
					var label: String = mesh.mesh.surface_get_material(i).resource_name
					if label in ["Ambient", "Backlight"]:
						found[label] = (mesh.get_surface_override_material(i) as StandardMaterial3D).emission_enabled
			check(found.size() == 2, "%s: only %s" % [id, found.keys()])
			for label: String in found:
				check(found[label] == (time == TimeOfDay.NIGHT), "%s, %s: %s" % [id, time, label])
			await _done(drive)


## Hand and forearm are one skin that bends: at every turn of the wheel its far end lies in the sleeve,
## the hand's own points stay where the hand is, and no edge at the wrist is torn long.
func test_the_wrists_bend_without_a_seam() -> void:
	var drive: DriveSession = await _drive(&"saloon")
	await _to(drive, DriveSession.View.INSIDE)
	var cabin: CarCabin = drive.view_car.cabin
	for turned: float in [-1.0, -0.4, 0.0, 0.4, 1.0]:
		drive.car.steer_angle = deg_to_rad(drive.car.spec.steer_lock_deg) * turned
		cabin.update(0.0)
		for side: String in ["L", "R"]:
			var hand := cabin.part("Hand" + side) as MeshInstance3D
			var skeleton := hand.get_node(hand.skeleton) as Skeleton3D
			check(skeleton != null and hand.skin != null and skeleton.get_bone_count() == 2, "%s hangs on two bones" % side)
			var arrays: Array = hand.mesh.surface_get_arrays(0)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var fore: Transform3D = skeleton.get_bone_global_pose(1) * hand.skin.get_bind_pose(1)
			var to_sleeve: Transform3D = cabin.part("ArmFore" + side).transform.affine_inverse() * hand.transform
			var bent := PackedVector3Array()
			var far: float = -INF
			for i: int in points.size():
				bent.append((points[i] * weights[i * 4]) + (fore * points[i]) * weights[i * 4 + 1])
				far = maxf(far, (to_sleeve * bent[i]).z)
			check_between(far, -0.06, 0.0, "%s at %.1f: where the skin ends in the sleeve" % [side, turned])
			var longest: float = 0.0
			var corners: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			for i: int in range(0, corners.size(), 3):
				var a: int = corners[i]
				var b: int = corners[i + 1]
				if absf(weights[a * 4] - 0.5) < 0.49:
					longest = maxf(longest, bent[a].distance_to(bent[b]))
			check_between(longest, 0.002, 0.03, "%s at %.1f: longest edge at the wrist" % [side, turned])
	await _done(drive)
