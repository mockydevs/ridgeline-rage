class_name CarView
extends Node3D
## How a car looks from outside: the road vehicle's model, its wheels turning, steering and riding
## their springs, its lamps lit. A child of the Car it shows. Looks only.

const LOD_NEAR: float = 45.0
const LOD_FAR: float = 130.0
const DOOR_ANGLE: float = deg_to_rad(62.0) ## how far the driver's door stands open
## How coarse the ground is under the tyres: 1 a good road.
const ROUGH: Dictionary = {&"tarmac": 1.0}
const ROUGH_ELSE: float = 3.0
## Where the reversing lamps sit, the right one of the two: the models have none of their own.
const REVERSE_LAMP: Dictionary = {&"saloon_new": Vector3(0.47, 0.948, 2.351), &"pickup_new": Vector3(0.79, 0.910, 2.650)}
## How far in from the physics' track each wheel is drawn, so the tyres stand inside the arches.
const HUB_IN: Dictionary = {&"saloon_new": 0.045, &"pickup_new": 0.06}

var wheels: Array[Node3D] = [] ## in the order of Car.wheels
var headlamps: bool = false ## headlamps and tail lamps
var left: bool = false ## the indicators, lit just now
var right: bool = false
var braking: bool = false ## as shown
var reversing: bool = false ## as shown
var cabin: CarCabin ## while the view is from inside, else null
var _kept: CarCabin ## the same, waiting outside the tree for the next look inside
var _kept_for: Array = [] ## the lamps, skin and body it was built with
var people: bool = true ## the driver sits in it; a car's passengers are never shown
var driver: CarDriver ## the person at the wheel; the flat one of the model shows without it
var door_open: float = 0.0 ## the driver's door: 0 shut, 1 open

## The body over the car's own physics: the grain of the road and the tremble of the engine, too fine for the
## terrain. Dive, roll and every real bump come from the car itself.
var shake := Transform3D.IDENTITY

var _car: Car
var _springs: BodySprings
var _shaken: int = -1 ## the drawn frame that shake is for
var _driven: float = 0.0 ## m
const Equipment = preload("res://car/truck_equipment.gd")
var equipment: Equipment
var _model: Node3D
var _rear_lamps := false
var tandem: Array[Node3D] = []
var calipers: Array[Node3D] = []
var _caliper_rest: Array[Basis] = []
var _rest: Array[Transform3D] = []
var _lamps: Dictionary = {} # label -> Array of [mesh instance, surface, material when dark]
var _levels: Dictionary = {} # label -> level shown, as VehicleView has them
var _reverse: Array[MeshInstance3D] = []
var _daylight: OmniLight3D ## inside, for whoever looks in
var _door: MeshInstance3D ## the driver's door, on its hinge, where the model has one
var _grip: Vector3 ## its outer handle, in the door's own space


static func fit_series(root: Node3D, id: StringName) -> void:
	if id != &"simba_660":
		return
	var pack := load("res://assets/vehicles/simba_trim.glb") as PackedScene
	var kit := pack.instantiate()
	root.add_child(kit)
	for part: MeshInstance3D in kit.find_children("*", "MeshInstance3D", true, false):
		part.visibility_range_end = LOD_NEAR


func build(car: Car) -> void:
	_car = car
	_springs = BodySprings.new(VehicleKinds.of(car.spec.model), 1)
	shake = Transform3D.IDENTITY
	# One render pose for the shell, cabin, door, wheels and driver. The camera uses it too.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	# Out of the car's own space, or the engine smooths it once more and draws it behind the car.
	top_level = true
	if is_inside_tree():
		global_transform = car.global_transform
	var path: String = VehicleKinds.DIR.path_join("%s.glb" % car.spec.model)
	var model: Node3D = (load(path) as PackedScene).instantiate()
	add_child(model)
	_model = model
	fit_series(model, car.spec.id)
	wheels.clear()
	_rest.clear()
	_lamps = {&"light_front": [], &"light_brake": [], &"light_turn_L": [], &"light_turn_R": []}
	_levels.clear()
	for label: String in ["Wheel_FL", "Wheel_FR", "Wheel_RL", "Wheel_RR"]:
		var wheel: Node3D = model.find_child(label, true, false) as Node3D
		# Set every drawn frame from the car's own state: interpolating them again would lag.
		wheel.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		wheels.append(wheel)
		var rest: Transform3D = wheel.transform
		rest.origin.x -= signf(rest.origin.x) * float(HUB_IN.get(car.spec.model, 0.0))
		wheel.transform = rest
		_rest.append(rest)
	if car.spec.id in CarSpec.HAULERS:
		tandem.assign([model.get_node("Wheel_R2L"), model.get_node("Wheel_R2R")])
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
					if car.spec.id in CarSpec.TRUCKS:
						painted = CarSpec.enamel(material, car.spec.paint)
					else:
						painted = material.duplicate() as StandardMaterial3D
						painted.albedo_color = car.spec.paint
				mesh.set_surface_override_material(i, painted)
			elif _lamps.has(label):
				var dark: Material = VehicleView._lens(material) if car.spec.model in VehicleView.DULL_LAMPS else null
				mesh.set_surface_override_material(i, dark)
				_lamps[label].append([mesh, i, dark])
	if car.spec.equipment.slice(0, 4) != [0, 0, 0, 0]:
		equipment = Equipment.new()
		equipment.fit(car.spec.equipment, car.spec.id in CarSpec.HAULERS, car.spec.id == &"nyati_460")
		model.add_child(equipment)
	for wheel in wheels + tandem:
		preload("res://car/close_wheel.gd").fit(wheel as MeshInstance3D, car.spec.model)
		if wheel.has_meta("caliper"):
			calipers.append(wheel.get_meta("caliper"))
			_caliper_rest.append(Basis.from_scale(calipers.back().scale))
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
		global_transform = _car.get_global_transform_interpolated() * feel()
		refresh()


## The shake of this drawn frame, whoever asks first.
func feel() -> Transform3D:
	var frame: int = Engine.get_process_frames()
	if frame == _shaken:
		return shake
	_shaken = frame
	# Nothing trembles in a car that stands parked with nobody in it.
	if _car.freeze or not people:
		shake = Transform3D.IDENTITY
		return shake
	var delta: float = get_process_delta_time()
	var speed: float = absf(_car.forward_speed())
	_driven += speed * delta
	_springs.step(delta, speed, 0.0, 0.0, _driven, _roughness())
	shake = _springs.place(_car.spec.wheel_radius * 1.5)
	return shake


func _roughness() -> float:
	var most: float = 0.0
	for probe: WheelProbe in _car.wheels:
		if probe.contact:
			most = maxf(most, ROUGH.get(probe.surface_id, ROUGH_ELSE))
	return most


## Shows the car as it is now.
func refresh() -> void:
	var lag := 0.0
	if is_inside_tree() and get_tree().physics_interpolation and not Engine.is_in_physics_frame():
		lag = (1.0 - Engine.get_physics_interpolation_fraction()) / Engine.physics_ticks_per_second
	var steady: Transform3D = shake.affine_inverse()
	for i: int in wheels.size():
		var probe: WheelProbe = _car.wheels[i]
		var up: float = clampf(probe.compression, 0.0, probe.travel) - _car.static_sag(i)
		# Positive steer is to the right and forward rolling turns the top of the wheel forwards:
		# both are negative turns about Godot's axes.
		var turned := Basis(Vector3.UP, -_car.wheel_angles[i]) * Basis(Vector3.RIGHT, -probe.spin_angle + probe.spin * lag)
		# The wheels stay on the road while the body moves over them.
		wheels[i].transform = steady * Transform3D(turned * _rest[i].basis, _rest[i].origin + Vector3.UP * up)
		if i < calipers.size():
			calipers[i].position = wheels[i].position
			calipers[i].basis = steady.basis * Basis(Vector3.UP,signf(_rest[i].origin.x)*PI*.5-_car.wheel_angles[i]) * _caliper_rest[i]
		if i >= 2 and not tandem.is_empty():
			tandem[i-2].transform = wheels[i].transform.translated(steady.basis.z * 1.3)
	if _car.trailer != null and _rear_lamps != _car.trailer.coupled:
		if _car.trailer.coupled:
			_link_trailer()
		else:
			_unlink_trailer()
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


## The driver's door, a node of its own with its origin on the hinge, comes to this view's model.
## `painted` is the body's own paint, which the door wears too.
func take_door(leaf: MeshInstance3D, painted: Material) -> void:
	_door = leaf
	var grip := leaf.get_node("Handle_FR") as Node3D
	_grip = grip.position
	leaf.owner = null
	grip.owner = null
	leaf.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	leaf.visibility_range_end = LOD_NEAR
	_model.add_child(leaf)
	for i: int in leaf.mesh.get_surface_count():
		var label := StringName(leaf.mesh.surface_get_material(i).resource_name)
		if label == &"paint":
			leaf.set_surface_override_material(i, painted)
		elif _lamps.has(label):
			_lamps[label].append([leaf, i, null])
			_levels.erase(label)
	leaf.visible = cabin == null
	set_door(door_open)


func has_door() -> bool:
	return _door != null


## Holds the driver's door at `open`, from 0 shut to 1 open. See swing() for how it gets there.
func set_door(open: float) -> void:
	if _door == null:
		return
	door_open = clampf(open, 0.0, 1.0)
	var turn := Basis(Vector3.UP, DOOR_ANGLE * door_open)
	_door.transform = Transform3D(turn, _door.position)
	if cabin != null:
		cabin.set_door(door_open)


## The door's outer handle, in the car's space, where it is now. Zero without a door.
func door_handle() -> Vector3:
	if _door == null:
		return Vector3.ZERO
	return (_model.transform * (_door.transform * _grip))


## The line it hangs on, at its foot.
func door_hinge() -> Vector3:
	return (_model.transform * _door.position)


## Which way the outside of the door faces now.
func door_way() -> Vector3:
	return (_model.transform.basis * _door.transform.basis.x)


## The pull on its inner side, a hand's breadth in front of the outer handle.
func door_pull() -> Vector3:
	return (_model.transform * (_door.transform * (_grip + Vector3(-0.12, -0.02, -0.34))))


## The height of the roof's edge over the door.
func roof() -> float:
	return door_hinge().y + _door.mesh.get_aabb().end.y


## How far open the door is at time `t`, 0 to 1, of a swing with its own weight. Opening starts
## slowly, meets its stop with some speed, comes back a little and rests. Shutting gathers way and
## ends firmly, so the figure runs from 1 down to 0.
static func swing(t: float, shutting: bool = false) -> float:
	t = clampf(t, 0.0, 1.0)
	if shutting:
		return 1.0 - t * t * (1.6 - 0.6 * t)
	if t < 0.75:
		var u: float = t / 0.75
		return u * u * (2.0 - u)
	return 1.0 - 0.07 * sin(PI * (t - 0.75) / 0.25)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_let_go()


func _let_go() -> void:
	if is_instance_valid(_kept):
		_kept.free()
	_kept = null


## The body as seen from outside gives way to the cabin, which brings its own shell, or comes back.
## The wheels stay. The cabin is built once and then kept: building it anew at each look would stall
## the drive.
func set_inside(on: bool, lamps: CarLamps = null, skin: Color = Color(0.3, 0.2, 0.15),
		body: String = "man") -> void:
	on = on and CarCabin.has(_car.spec.model)
	if equipment != null:
		equipment.visible = not on
	if on == (cabin != null):
		return
	for node: Node in _model.find_children("*", "MeshInstance3D", true, false):
		if node.name in [&"Body", &"Simba"] or node == _door or String(node.name).begins_with("Body_LOD"):
			(node as MeshInstance3D).visible = not on
	if on:
		if _kept != null and _kept_for == [lamps, skin, body]:
			cabin = _kept
			_kept = null
			add_child(cabin)
			cabin.wake()
		else:
			_let_go()
			cabin = CarCabin.new()
			add_child(cabin)
			cabin.build(_car, lamps, skin, body)
			_kept_for = [lamps, skin, body]
		cabin.set_door(door_open)
	else:
		remove_child(cabin)
		_kept = cabin
		cabin = null
	set_people(people)


func _link_trailer() -> void:
	_rear_lamps = true
	var body := _car.trailer.find_child("Body", true, false) as MeshInstance3D
	for i in body.mesh.get_surface_count():
		var mat := body.mesh.surface_get_material(i)
		var label := StringName(mat.resource_name)
		if _lamps.has(label):
			_lamps[label].append([body, i, mat])
			_levels.erase(label)
		elif label == &"paint":
			var paint := CarSpec.enamel(mat, _car.spec.paint)
			body.set_surface_override_material(i, paint)
	for lamp in _reverse:
		lamp.reparent(_car.trailer, false)
		lamp.position.z = 2.61


func _unlink_trailer() -> void:
	_rear_lamps = false
	for label in _lamps:
		var entries: Array = _lamps[label]
		for entry: Array in entries.duplicate():
			if _car.trailer.is_ancestor_of(entry[0]):
				entry[0].set_surface_override_material(entry[1], entry[2])
				entries.erase(entry)
	for lamp in _reverse:
		lamp.reparent(self, false)
		lamp.position.z = _car.spec.length * 0.5
