extends RigidBody3D
## The origin is at the middle axle. The solver transfers pin load, braking
## and cornering forces between the two bodies in both directions.
var tractor: Car
var fifth: Vector3
var pin: Vector3
var tyres: Array[CarWheel] = []
var rims: Array[Node3D] = []
var joint: Generic6DOFJoint3D
var coupled := false
var legs := Node3D.new()
var tick := 0
const SAG := 0.11


func attach(car: Car) -> void:
	tractor = car
	var id: StringName = CarSpec.TRAILERS[car.spec.id]
	var kind := VehicleKinds.of(id)
	mass = CarSpec.trailer_mass(car.spec.id, car.spec.equipment)
	fifth = VehicleKinds.of(car.spec.model).coupling
	pin = kind.coupling
	top_level = true
	can_sleep = false
	collision_layer = 2
	collision_mask = 3
	linear_damp_mode = DAMP_MODE_REPLACE
	angular_damp_mode = DAMP_MODE_REPLACE
	angular_damp = 0.08
	center_of_mass_mode = CENTER_OF_MASS_MODE_CUSTOM
	var cargo: float = CarSpec.PAYLOAD[car.spec.equipment[5] if car.spec.equipment.size() > 5 else 0]
	# Cargo sits over the long deck. Dense freight is stacked lower than parcels.
	var cargo_height := 1.82 if cargo > 12000 else 2.24
	center_of_mass = Vector3(0, 1.29, -3.18).lerp(Vector3(0, cargo_height, -3.9), cargo / mass)
	var hull := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(kind.width, kind.height - 1.18, kind.length)
	hull.shape = box
	hull.position = Vector3(0, 1.18 + box.size.y / 2, pin.z - 1.2 + kind.length / 2)
	add_child(hull)
	# Below the cargo floor, leave the tractor swing area clear.
	var bogie := CollisionShape3D.new()
	var frame := BoxShape3D.new()
	frame.size = Vector3(2.32, 0.79, 4.22)
	bogie.shape = frame
	bogie.position = Vector3(0, 0.785, 0.32)
	add_child(bogie)
	var model := (load(VehicleKinds.DIR.path_join("%s.glb" % id)) as PackedScene).instantiate()
	add_child(model)
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if "_LOD" in String(mesh.name):
			mesh.hide()
		elif mesh.name.begins_with("Wheel_"):
			preload("res://car/close_wheel.gd").fit(mesh, id)
			rims.append(mesh)
			tyres.append(CarWheel.new(false, 0.52, 0.32, mesh.position - Vector3.UP * SAG))
	car.add_child(self)
	align()
	add_child(legs)
	for side in [-1.0, 1.0]:
		for foot in [false, true]:
			var leg := MeshInstance3D.new()
			var shape := BoxMesh.new()
			shape.size = Vector3(.31, .055, .32) if foot else Vector3(.14, 1.2, .14)
			leg.mesh = shape
			leg.material_override = VehicleView._plain("landing_gear", Color("#32383b"), .5)
			leg.position = Vector3(side * .93, .028 if foot else .62, -6.34)
			legs.add_child(leg)
	_lock()


func _lock() -> void:
	coupled = true
	legs.hide()
	freeze = false
	var car := tractor
	joint = Generic6DOFJoint3D.new()
	joint.position = fifth
	for axis in ["x", "y", "z"]:
		var limit := deg_to_rad(float({"x": 15, "y": 76, "z": 5}[axis]))
		joint.set("linear_limit_" + axis + "/enabled", true)
		joint.set("angular_limit_" + axis + "/enabled", true)
		joint.set("angular_limit_" + axis + "/lower_angle", -limit)
		joint.set("angular_limit_" + axis + "/upper_angle", limit)
	car.add_child(joint)
	joint.node_a = joint.get_path_to(car)
	joint.node_b = joint.get_path_to(self)


func toggle_hitch() -> String:
	if tractor.linear_velocity.length() > 0.25 or linear_velocity.length() > 0.25:
		return "Stop before operating the fifth wheel"
	if tractor.wheels_on_ground() < 4 or global_basis.y.dot(Vector3.UP) < .985:
		return "Find level ground for the landing legs"
	if coupled:
		joint.free()
		coupled = false
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO
		freeze = true
		legs.show()
		return "Trailer parked   /   Landing legs down"
	var offset := tractor.to_local(global_transform * pin) - fifth
	var hint := alignment_hint(offset)
	if not hint.is_empty():
		return hint
	global_position = tractor.global_transform * fifth - global_basis * pin
	for tyre in tyres:
		tyre.clear()
		tyre.compression = SAG
	reset_physics_interpolation()
	_lock()
	return "Fifth wheel locked   /   %.1f t gross" % ((mass + tractor.mass) / 1000.0)


func align() -> void:
	global_transform = tractor.global_transform.translated_local(fifth - pin)
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	for tyre in tyres:
		tyre.clear()
		tyre.compression = SAG
	reset_physics_interpolation()


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	tick += 1
	var pose := state.transform
	var up := pose.basis.y
	var brake := tractor.drivetrain.brake_pedal
	if tractor.input != null and tractor.input.handbrake:
		brake = 1.0
	var spring := mass * 9.81 * (1.0 - center_of_mass.z / pin.z) / (6.0 * SAG)
	for i in tyres.size():
		var tyre := tyres[i]
		var hub := pose * tyre.hub
		if (i + tick) % 2 == 0 or not tyre.follow(hub, up, state.step):
			tyre.sense(state.get_space_state(), hub, up, -pose.basis.z, state.step)
		if not tyre.contact:
			continue
		var arm := tyre.point - pose.origin
		var speed := state.linear_velocity + state.angular_velocity.cross(arm - pose.basis * center_of_mass)
		var side := pose.basis.x.slide(tyre.normal).normalized()
		var forward := tyre.normal.cross(side)
		var along := speed.dot(forward)
		var load_n := clampf(spring * tyre.compression + 25500.0 * sqrt(mass / 20500.0) * tyre.compression_velocity, 0, mass * 3.5)
		var lateral := -speed.dot(side) / maxf(1.5, absf(along) * 0.14)
		var drag := -(0.009 + brake * 0.84) * clampf(along / 0.35, -1, 1)
		var grip := tractor._surface(tyre.point).grip
		var friction := (side * lateral + forward * drag).limit_length(0.86 * grip)
		state.apply_force((tyre.normal + friction) * load_n, arm)
		tyre.spin_angle = wrapf(tyre.spin_angle + along * state.step / tyre.radius, -PI, PI)
		rims[i].position.y = tyre.hub.y + tyre.compression
		rims[i].rotation.x = -tyre.spin_angle


func alignment_hint(offset: Vector3) -> String:
	if absf(offset.x) > .23 or absf(offset.z) > .36 or absf(offset.y) > .32:
		return "Align fifth wheel   /   %.2f m %s   /   %.2f m %s" % [
			absf(offset.z), "back" if offset.z > 0 else "forward",
			absf(offset.x), "right" if offset.x > 0 else "left"]
	if tractor.global_basis.z.angle_to(global_basis.z) > deg_to_rad(18):
		return "Straighten the tractor before coupling"
	return ""
