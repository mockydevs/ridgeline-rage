class_name CarView
extends Node3D
## How a car looks from outside: the road vehicle's model, its wheels turning, steering and riding
## their springs, its brake lamps lit. A child of the Car it shows. Looks only.

const LOD_NEAR: float = 45.0
const LOD_FAR: float = 130.0

var wheels: Array[Node3D] = [] ## in the order of Car.wheels
var braking: bool = false ## as shown

var _car: Car
var _rest: Array[Transform3D] = []
var _lamps: Array = [] # [mesh instance, surface]
var _brake_material: StandardMaterial3D


func build(car: Car) -> void:
	_car = car
	var path: String = VehicleKinds.DIR.path_join("%s.glb" % car.spec.model)
	var model: Node3D = (load(path) as PackedScene).instantiate()
	add_child(model)
	wheels.clear()
	_rest.clear()
	_lamps.clear()
	for label: String in ["Wheel_FL", "Wheel_FR", "Wheel_RL", "Wheel_RR"]:
		var wheel: Node3D = model.find_child(label, true, false) as Node3D
		# Set every drawn frame from the car's own state: interpolating them again would lag.
		wheel.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		wheels.append(wheel)
		_rest.append(wheel.transform)
	_brake_material = StandardMaterial3D.new()
	_brake_material.albedo_color = Color(1.0, 0.08, 0.04)
	_brake_material.emission_enabled = true
	_brake_material.emission = _brake_material.albedo_color
	_brake_material.emission_energy_multiplier = 3.0
	var painted: StandardMaterial3D
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.name.ends_with("_LOD2"):
			mesh.visibility_range_begin = LOD_FAR
		elif mesh.name.ends_with("_LOD1"):
			mesh.visibility_range_begin = LOD_NEAR
			mesh.visibility_range_end = LOD_FAR
		elif mesh.name == &"Body":
			mesh.visibility_range_end = LOD_NEAR
		else:
			mesh.visibility_range_end = LOD_FAR
		for i: int in mesh.mesh.get_surface_count():
			var material: Material = mesh.mesh.surface_get_material(i)
			var label: String = material.resource_name if material != null else ""
			if label == "paint" and material is StandardMaterial3D:
				if painted == null:
					painted = material.duplicate() as StandardMaterial3D
					painted.albedo_color = car.spec.paint
				mesh.set_surface_override_material(i, painted)
			elif label == "light_brake":
				_lamps.append([mesh, i])


func _process(_delta: float) -> void:
	if _car != null:
		refresh()


## Shows the car as it is now.
func refresh() -> void:
	for i: int in wheels.size():
		var probe: WheelProbe = _car.wheels[i]
		var up: float = clampf(probe.compression, 0.0, probe.travel) - _car.static_sag(i)
		# Positive steer is to the right and forward rolling turns the top of the wheel forwards:
		# both are negative turns about Godot's axes.
		var turned := Basis(Vector3.UP, -_car.wheel_angles[i]) * Basis(Vector3.RIGHT, -probe.spin_angle)
		wheels[i].transform = Transform3D(turned * _rest[i].basis, _rest[i].origin + Vector3.UP * up)
	if _car.braking != braking:
		braking = _car.braking
		for entry: Array in _lamps:
			(entry[0] as MeshInstance3D).set_surface_override_material(entry[1], _brake_material if braking else null)
