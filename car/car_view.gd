class_name CarView
extends Node3D
## How a car looks from outside: the road vehicle's model, its wheels turning, steering and riding
## their springs, its lamps lit. A child of the Car it shows. Looks only.

const LOD_NEAR: float = 45.0
const LOD_FAR: float = 130.0
## Where the reversing lamps sit, the right one of the two: the models have none of their own.
const REVERSE_LAMP: Dictionary = {&"saloon_new": Vector3(0.42, 0.74, 2.365), &"pickup_new": Vector3(0.66, 0.84, 2.665)}

var wheels: Array[Node3D] = [] ## in the order of Car.wheels
var headlamps: bool = false ## headlamps and tail lamps
var left: bool = false ## the indicators, lit just now
var right: bool = false
var braking: bool = false ## as shown
var reversing: bool = false ## as shown
var cabin: CarCabin ## while the view is from inside, else null
var people: bool = true ## the driver sits in it; a car's passengers are never shown
var driver: CarDriver ## the person at the wheel; the flat one of the model shows without it

var _car: Car
var _model: Node3D
var _rest: Array[Transform3D] = []
var _lamps: Dictionary = {} # label -> Array of [mesh instance, surface, material when dark]
var _levels: Dictionary = {} # label -> level shown, as VehicleView has them
var _reverse: Array[MeshInstance3D] = []
var _daylight: OmniLight3D ## inside, for whoever looks in


func build(car: Car) -> void:
	_car = car
	var path: String = VehicleKinds.DIR.path_join("%s.glb" % car.spec.model)
	var model: Node3D = (load(path) as PackedScene).instantiate()
	add_child(model)
	_model = model
	# Loaded with the car: the first look inside must not stall the drive.
	if CarCabin.has(car.spec.model):
		CarCabin.scene_of(car.spec.model)
	wheels.clear()
	_rest.clear()
	_lamps = {&"light_front": [], &"light_brake": [], &"light_turn_L": [], &"light_turn_R": []}
	_levels.clear()
	for label: String in ["Wheel_FL", "Wheel_FR", "Wheel_RL", "Wheel_RR"]:
		var wheel: Node3D = model.find_child(label, true, false) as Node3D
		# Set every drawn frame from the car's own state: interpolating them again would lag.
		wheel.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		wheels.append(wheel)
		_rest.append(wheel.transform)
	var painted: StandardMaterial3D
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.name.ends_with("_LOD2"):
			mesh.visibility_range_begin = LOD_FAR
		elif mesh.name.ends_with("_LOD1"):
			mesh.visibility_range_begin = LOD_NEAR
			mesh.visibility_range_end = LOD_FAR
		elif mesh.name in [&"Body", &"Body_Driver", &"Body_Passengers"]:
			mesh.visibility_range_end = LOD_NEAR
		else:
			mesh.visibility_range_end = LOD_FAR
		for i: int in mesh.mesh.get_surface_count():
			var material: Material = mesh.mesh.surface_get_material(i)
			var label := StringName(material.resource_name if material != null else "")
			if label == &"paint" and material is StandardMaterial3D:
				if painted == null:
					painted = material.duplicate() as StandardMaterial3D
					painted.albedo_color = car.spec.paint
				mesh.set_surface_override_material(i, painted)
			elif _lamps.has(label):
				var dark: Material = VehicleView._lens(material) if car.spec.model in VehicleView.DULL_LAMPS else null
				mesh.set_surface_override_material(i, dark)
				_lamps[label].append([mesh, i, dark])
	set_people(people)
	_reverse.clear()
	var at: Vector3 = REVERSE_LAMP.get(car.spec.model, Vector3(car.spec.width * 0.3, 0.8, car.spec.length * 0.5))
	for side: float in [-1.0, 1.0]:
		var lens := BoxMesh.new()
		lens.size = Vector3(0.13, 0.065, 0.02)
		var lamp := MeshInstance3D.new()
		lamp.name = "Reverse"
		lamp.mesh = lens
		lamp.position = Vector3(at.x * side, at.y, at.z)
		lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lamp.material_override = VehicleView._plain("car_reverse_unlit", Color(0.7, 0.72, 0.74), 0.15)
		add_child(lamp)
		_reverse.append(lamp)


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
	braking = _car.braking
	_light(&"light_front", 2 if headlamps else 0)
	_light(&"light_brake", 2 if braking else (1 if headlamps else 0))
	_light(&"light_turn_L", 2 if left else 0)
	_light(&"light_turn_R", 2 if right else 0)
	var back: bool = _car.drivetrain.gear < 0
	if back != reversing:
		reversing = back
		for lamp: MeshInstance3D in _reverse:
			lamp.material_override = VehicleView._lamp(&"light_front", 2) if back \
					else VehicleView._plain("car_reverse_unlit", Color(0.7, 0.72, 0.74), 0.15)


## How brightly a kind of lamp shows: 0 dark, 1 as a tail lamp, 2 full.
func level(label: StringName) -> int:
	return _levels.get(label, 0)


func _light(label: StringName, to: int) -> void:
	if level(label) == to:
		return
	_levels[label] = to
	for entry: Array in _lamps[label]:
		(entry[0] as MeshInstance3D).set_surface_override_material(entry[1],
				VehicleView._lamp(label, to) if to > 0 else entry[2])


## Puts a real person at the wheel in place of the model's own flat one. body: "man" or "woman".
func seat(lamps: CarLamps, body: String) -> void:
	if driver != null or not CarCabin.has(_car.spec.model):
		return
	driver = CarDriver.new()
	driver.sit(self, _car, lamps, body)
	# The light that comes in by all the windows; the sky alone leaves a black hole under the roof.
	if not TimeOfDay.is_dark():
		var lamp := OmniLight3D.new()
		lamp.name = "Daylight"
		lamp.light_color = Color(0.93, 0.96, 1.0)
		lamp.light_energy = 0.55
		lamp.light_specular = 0.0
		lamp.omni_range = 1.5
		lamp.omni_attenuation = 0.7
		var eye: Array = CarCabin.info_of(_car.spec.model)["eye"]
		lamp.position = Vector3(eye[0] + 0.12, eye[1] + 0.05, eye[2] - 0.62)
		add_child(lamp)
		_daylight = lamp
	set_people(people)


## Seats the driver or empties the car, as when its player gets out and walks. The models' other
## people are strangers, for traffic only.
func set_people(shown: bool) -> void:
	people = shown
	for node: Node in _model.find_children("Body_*", "MeshInstance3D", true, false):
		if node.name == &"Body_Driver":
			(node as MeshInstance3D).visible = people and cabin == null and driver == null
		elif node.name == &"Body_Passengers":
			(node as MeshInstance3D).visible = false
	if driver != null:
		driver.person.visible = people and cabin == null
	if _daylight != null:
		_daylight.visible = cabin == null


## The body as seen from outside gives way to the cabin, which brings its own shell, or comes back.
## The wheels stay.
func set_inside(on: bool, lamps: CarLamps = null, skin: Color = Color(0.3, 0.2, 0.15),
		body: String = "man") -> void:
	on = on and CarCabin.has(_car.spec.model)
	if on == (cabin != null):
		return
	for node: Node in _model.find_children("*", "MeshInstance3D", true, false):
		if node.name == &"Body" or String(node.name).begins_with("Body_LOD"):
			(node as MeshInstance3D).visible = not on
	if on:
		cabin = CarCabin.new()
		add_child(cabin)
		cabin.build(_car, lamps, skin, body)
	else:
		remove_child(cabin)
		cabin.queue_free()
		cabin = null
	set_people(people)
