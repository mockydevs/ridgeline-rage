extends TestCase

const FRAME_30: float = 1.0 / 30.0
const FRAME_144: float = 1.0 / 144.0


## A plain Node3D stands in for the bike; it is not physics-interpolated so tests see exact poses.
func _rig(start: Transform3D) -> Array:
	var root: Node3D = Node3D.new()
	tree.root.add_child(root)
	var bike: Node3D = Node3D.new()
	bike.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(bike)
	bike.global_transform = start
	var cam: ChaseCamera = ChaseCamera.new()
	root.add_child(cam)
	cam.target = bike
	return [root, bike, cam]


func test_distant_valley_is_in_view() -> void:
	var rig: Array = _rig(Transform3D.IDENTITY)
	var camera: ChaseCamera = rig[2]
	camera.snap()
	check(camera.is_position_in_frustum(Vector3(0, -800, -21500)), "far escarpment visible")
	check(camera.is_position_in_frustum(Vector3.UP), "near rider still visible")
	(rig[0] as Node).free()


## Exact pose at time t for constant speed on a constant-rate turn, starting at the origin heading -Z.
## Heading is (sin phi, 0, -cos phi) with phi = yaw_rate * t, so the bike's -Z axis is its heading.
func _pose_on_turn(t: float, speed: float, yaw_rate: float) -> Transform3D:
	var phi: float = yaw_rate * t
	var pos: Vector3 = Vector3(0.0, 0.0, -speed * t)
	if absf(yaw_rate) > 1e-9:
		var radius: float = speed / yaw_rate
		pos = Vector3(radius * (1.0 - cos(phi)), 0.0, -radius * sin(phi))
	return Transform3D(Basis(Vector3.UP, -phi), pos)


func _drive(cam: ChaseCamera, bike: Node3D, seconds: float, frame: float, speed: float, yaw_rate: float) -> void:
	var steps: int = int(round(seconds / frame))
	for i: int in steps:
		var t: float = (i + 1) * frame
		bike.global_transform = _pose_on_turn(t, speed, yaw_rate)
		cam.advance(frame)


func test_sits_behind_and_above_a_moving_target() -> void:
	var rig: Array = _rig(Transform3D.IDENTITY)
	var root: Node3D = rig[0]
	var bike: Node3D = rig[1]
	var cam: ChaseCamera = rig[2]
	_drive(cam, bike, 4.0, FRAME_144, 20.0, 0.0)
	var forward: Vector3 = -bike.global_transform.basis.z
	var offset: Vector3 = cam.global_position - bike.global_position
	check_between(-offset.dot(forward), 4.0, 5.2, "camera distance behind the bike")
	check_between(offset.y, 1.7, 2.1, "camera height above the bike")
	check_between(absf(offset.dot(bike.global_transform.basis.x)), 0.0, 0.05, "camera sits on the centreline")
	root.free()


func test_converges_behind_a_target_that_turns() -> void:
	var rig: Array = _rig(Transform3D.IDENTITY)
	var root: Node3D = rig[0]
	var bike: Node3D = rig[1]
	var cam: ChaseCamera = rig[2]
	cam.snap()
	_drive(cam, bike, 6.0, FRAME_144, 15.0, 0.6)
	var forward: Vector3 = -bike.global_transform.basis.z
	var offset: Vector3 = cam.global_position - bike.global_position
	var flat_offset: Vector3 = Vector3(offset.x, 0.0, offset.z).normalized()
	check_between(flat_offset.dot(-forward), 0.95, 1.0, "camera is behind the new heading after a turn")
	root.free()


func test_same_result_at_30_and_144_fps() -> void:
	var rig_a: Array = _rig(Transform3D.IDENTITY)
	var rig_b: Array = _rig(Transform3D.IDENTITY)
	_drive(rig_a[2], rig_a[1], 4.0, FRAME_30, 25.0, 0.4)
	_drive(rig_b[2], rig_b[1], 4.0, FRAME_144, 25.0, 0.4)
	var a: Vector3 = rig_a[2].global_position
	var b: Vector3 = rig_b[2].global_position
	check(a.distance_to(b) < 0.1, "30 fps and 144 fps agree within 0.1 m, off by %.3f" % a.distance_to(b))
	check_near(rig_a[2].fov, rig_b[2].fov, 0.2, "field of view agrees across frame rates")
	(rig_a[0] as Node3D).free()
	(rig_b[0] as Node3D).free()


func test_field_of_view_widens_with_speed() -> void:
	var rig_rest: Array = _rig(Transform3D.IDENTITY)
	_drive(rig_rest[2], rig_rest[1], 3.0, FRAME_144, 0.0, 0.0)
	check_near(rig_rest[2].fov, 68.0, 0.1, "field of view at rest")
	var rig_fast: Array = _rig(Transform3D.IDENTITY)
	_drive(rig_fast[2], rig_fast[1], 3.0, FRAME_144, 40.0, 0.0)
	check_near(rig_fast[2].fov, 84.0, 0.1, "field of view at 40 m/s")
	(rig_rest[0] as Node3D).free()
	(rig_fast[0] as Node3D).free()


func test_distance_grows_slightly_with_speed() -> void:
	var rig_rest: Array = _rig(Transform3D.IDENTITY)
	_drive(rig_rest[2], rig_rest[1], 3.0, FRAME_144, 0.0, 0.0)
	var rest_offset: Vector3 = rig_rest[2].global_position - rig_rest[1].global_position
	check_near(rest_offset.z, 4.2, 0.1, "distance behind at rest (behind is +Z)")
	var rig_fast: Array = _rig(Transform3D.IDENTITY)
	_drive(rig_fast[2], rig_fast[1], 4.0, FRAME_144, 40.0, 0.0)
	var fast_offset: Vector3 = rig_fast[2].global_position - rig_fast[1].global_position
	check_between(fast_offset.z, 4.6, 5.3, "distance behind at 40 m/s is a little further")
	(rig_rest[0] as Node3D).free()
	(rig_fast[0] as Node3D).free()


func test_does_not_roll_when_target_leans_45_degrees() -> void:
	var rig: Array = _rig(Transform3D.IDENTITY)
	var root: Node3D = rig[0]
	var bike: Node3D = rig[1]
	var cam: ChaseCamera = rig[2]
	bike.global_transform = Transform3D(Basis(Vector3.FORWARD, deg_to_rad(45.0)), Vector3.ZERO)
	check_near(absf(bike.global_transform.basis.y.x), sin(deg_to_rad(45.0)), 0.001, "bike really leans 45 degrees")
	for i: int in 120:
		cam.advance(FRAME_144)
	check_near(cam.global_transform.basis.x.y, 0.0, 0.01, "horizon stays level while the bike leans")
	root.free()


func test_stays_above_a_hill_behind_the_bike() -> void:
	var rig: Array = _rig(Transform3D.IDENTITY)
	var root: Node3D = rig[0]
	var cam: ChaseCamera = rig[2]
	var hill: StaticBody3D = StaticBody3D.new()
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(20.0, 3.0, 4.0)
	shape.shape = box
	hill.add_child(shape)
	hill.position = Vector3(0.0, 1.5, 4.0) ## spans z 2..6 and height 0..3, right where the camera wants to sit
	root.add_child(hill)
	await tree.physics_frame ## let the hill's collider reach the physics space
	cam.snap()
	for i: int in 60:
		cam.advance(FRAME_144)
	var p: Vector3 = cam.global_position
	var inside_hill: bool = absf(p.x) < 10.0 and p.y > 0.0 and p.y < 3.0 and p.z > 2.0 and p.z < 6.0
	check(not inside_hill, "camera must not sit inside the hill: %s" % p)
	check(p.y >= 0.5, "camera stays above the floor: y=%.2f" % p.y)
	root.free()


func test_stays_under_a_bridge_over_the_road() -> void:
	var rig: Array = _rig(Transform3D.IDENTITY)
	var root: Node3D = rig[0]
	var cam: ChaseCamera = rig[2]
	var deck: StaticBody3D = StaticBody3D.new()
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(12.0, 1.7, 80.0)
	shape.shape = box
	deck.add_child(shape)
	deck.position = Vector3(0.0, 10.0, 0.0)
	root.add_child(deck)
	await tree.physics_frame ## let the deck's collider reach the physics space
	cam.snap()
	check(cam.global_position.y < 4.0, "camera stays under the deck with the car: y=%.2f" % cam.global_position.y)
	root.free()


func test_snap_jumps_to_the_new_spot() -> void:
	var rig: Array = _rig(Transform3D.IDENTITY)
	var root: Node3D = rig[0]
	var bike: Node3D = rig[1]
	var cam: ChaseCamera = rig[2]
	_drive(cam, bike, 1.0, FRAME_144, 20.0, 0.0)
	bike.global_position = Vector3(500.0, 0.0, 0.0)
	cam.snap()
	check_near(cam.global_position.x, 500.0, 0.5, "snap puts the camera at the respawn point at once")
	root.free()


func test_freed_target_is_safe() -> void:
	var rig: Array = _rig(Transform3D.IDENTITY)
	var root: Node3D = rig[0]
	var bike: Node3D = rig[1]
	var cam: ChaseCamera = rig[2]
	bike.free()
	cam.advance(0.016)
	cam.advance(-0.016)
	check(true, "advance after target freed did not crash")
	root.free()
