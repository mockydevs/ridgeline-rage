class_name Trains
extends Node3D
## One train at a time on a railway's line, by turns from the coast and from Nairobi, with people or with
## containers. It comes on far from whoever is looking and goes when it is far away again.

const START: float = 1700.0 ## m along the line from the watcher at which one comes on
const START_FIRST: float = 650.0 ## the first, before anybody has looked
const AWAY: float = 2100.0 ## m at which one that is leaving is taken off
const WAIT := Vector2(35.0, 80.0) ## s between two
const SPEEDS: Dictionary = {&"passengers": 30.0, &"goods": 20.0} ## m/s
const COACHES: int = 11
const WAGONS: int = 26
const SOLID_WITHIN: float = 90.0
const HOOT_AT: float = 320.0 ## m
const LAYER: int = 2 ## as traffic

var line: PackedVector3Array = []
var length: float = 0.0
var eye: Callable ## () -> Vector3, in the line's own space; the camera when not set
var kind: StringName = &"" ## of the train that runs, empty while there is none
var way: int = 1 ## 1 from north to south
var front: float = 0.0 ## m along the line of its nose
var cars: Array[MeshInstance3D] = []

var _run: PackedFloat32Array = []
var _at: PackedFloat32Array = [] ## m behind the nose of the middle of each
var _long: PackedFloat32Array = []
var _bodies: Dictionary = {} ## index of a car -> AnimatableBody3D
var _left: float = 0.0 ## s until the next
var _count: int = 0
var _sorted: float = 0.0
var _hooted: bool = false
var _engine: AudioStreamPlayer3D
var _wheels: AudioStreamPlayer3D
var _horn: AudioStreamPlayer3D
var _lamp: SpotLight3D

static var _hoot: AudioStreamWAV


func setup(p_line: PackedVector3Array) -> void:
	line = p_line
	_run = [0.0]
	for n: int in range(1, line.size()):
		_run.append(_run[n - 1] + line[n - 1].distance_to(line[n]))
	length = _run[-1]
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


## The place on the rails so many metres along the line; it goes straight on beyond the ends.
func point(s: float) -> Vector3:
	var n: int = clampi(_run.bsearch(s), 1, line.size() - 1)
	return line[n - 1].lerp(line[n], (s - _run[n - 1]) / maxf(_run[n] - _run[n - 1], 0.001))


## How far along the line somebody is.
func nearest(at: Vector3) -> float:
	var best: int = 0
	var least: float = INF
	for n: int in line.size():
		var d: float = Vector2(line[n].x - at.x, line[n].z - at.z).length_squared()
		if d < least:
			least = d
			best = n
	return _run[best]


func _process(delta: float) -> void:
	step(minf(delta, 0.1))


func step(delta: float) -> void:
	var seen: Vector3
	if eye.is_valid():
		seen = eye.call()
	else:
		var camera: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
		if camera == null:
			return
		seen = to_local(camera.global_position)
	if kind == &"":
		_left -= delta
		if _left <= 0.0:
			_begin(nearest(seen))
		return
	front += way * float(SPEEDS[kind]) * delta
	_pose()
	_sorted -= delta
	if _sorted <= 0.0:
		_sorted = 0.2
		_solidify(seen)
		var here: float = nearest(seen)
		var tail: float = front - way * (_at[-1] + _long[-1] * 0.5)
		if (tail - here) * way > AWAY or (tail > length if way > 0 else tail < 0.0):
			stop()
			return
	_carry(delta)
	_sound(seen)


## Sets a train going towards somebody who is `here` along the line.
func _begin(here: float) -> void:
	way = 1 if _count % 2 == 0 else -1
	var made: StringName = &"passengers" if _count % 4 < 2 else &"goods"
	var from: float = START if _count > 0 else START_FIRST
	_count += 1
	start(made, way, clampf(here - way * from, 0.0, length))


func start(p_kind: StringName, p_way: int, p_front: float) -> void:
	stop()
	kind = p_kind
	way = p_way
	front = p_front
	_hooted = false
	var behind: float = 0.0
	var many: int = COACHES + 1 if kind == &"passengers" else WAGONS + 2
	for n: int in many:
		var car := MeshInstance3D.new()
		var pulls: bool = n == 0 or kind == &"goods" and n == 1
		var long: float = TrainMeshes.ENGINE_LONG if pulls else (TrainMeshes.COACH_LONG if kind == &"passengers" else TrainMeshes.WAGON_LONG)
		car.mesh = TrainMeshes.engine() if pulls else (TrainMeshes.coach() if kind == &"passengers" else TrainMeshes.wagon(n * 7 + _count + n / 5))
		add_child(car)
		cars.append(car)
		_long.append(long)
		_at.append(behind + long * 0.5)
		behind += long + 0.6
	_make_sounds()
	_pose()
	reset_physics_interpolation()


## Takes the train away and sets the time to the next.
func stop() -> void:
	for n: int in _bodies.keys():
		_unbody(n)
	for car: MeshInstance3D in cars:
		car.queue_free()
	cars.clear()
	_at.clear()
	_long.clear()
	kind = &""
	_left = randf_range(WAIT.x, WAIT.y)
	for player: Node3D in [_engine, _wheels, _horn, _lamp]:
		if player != null:
			player.queue_free()
	_engine = null
	_wheels = null
	_horn = null
	_lamp = null


## Every car stands on its two bogies.
func _pose() -> void:
	for n: int in cars.size():
		var s: float = front - way * _at[n]
		cars[n].visible = s > 0.0 and s < length
		if not cars[n].visible:
			continue
		var apart: float = _long[n] * 0.34
		var ahead: Vector3 = point(s + way * apart)
		var behind: Vector3 = point(s - way * apart)
		cars[n].transform = Transform3D(Basis.looking_at(ahead - behind), (ahead + behind) * 0.5)


func _solidify(seen: Vector3) -> void:
	for n: int in cars.size():
		var near: bool = cars[n].visible and cars[n].position.distance_to(seen) < SOLID_WITHIN
		if near and not _bodies.has(n):
			var body := AnimatableBody3D.new()
			body.collision_layer = LAYER
			body.collision_mask = 0
			body.sync_to_physics = false
			var box := BoxShape3D.new()
			box.size = Vector3(TrainMeshes.WIDE, 3.8, _long[n])
			var shape := CollisionShape3D.new()
			shape.shape = box
			shape.position.y = 2.2
			body.add_child(shape)
			body.transform = cars[n].transform
			add_child(body)
			_bodies[n] = body
		elif not near and _bodies.has(n):
			_unbody(n)


func _unbody(n: int) -> void:
	(_bodies[n] as Node).queue_free()
	_bodies.erase(n)


func _carry(_delta: float) -> void:
	for n: int in _bodies:
		var body: AnimatableBody3D = _bodies[n]
		body.transform = cars[n].transform
		body.constant_linear_velocity = -cars[n].global_basis.z * float(SPEEDS[kind])


# ----- what is heard -----

func _make_sounds() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_engine = _player(&"Engine", 26.0, 700.0, TrafficAudio._stream(&"big_diesel"))
	_engine.pitch_scale = 0.62
	_wheels = _player(&"Ground", 16.0, 420.0, TrafficAudio._stream(&"tyre"))
	_wheels.pitch_scale = 0.55
	_horn = _player(&"Impacts", 60.0, 1500.0, _hoot_stream())
	_engine.play()
	_wheels.play()
	_lamp = SpotLight3D.new()
	_lamp.light_color = Color(1.0, 0.9, 0.7)
	_lamp.light_energy = 6.0
	_lamp.spot_range = 90.0
	_lamp.spot_angle = 16.0
	_lamp.position = Vector3(0.0, 4.0, -10.6)
	cars[0].add_child(_lamp)


func _player(bus: StringName, unit: float, reach: float, stream: AudioStream) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.bus = bus if AudioServer.get_bus_index(bus) >= 0 else &"Master"
	player.unit_size = unit
	player.max_distance = reach
	player.stream = stream
	add_child(player)
	return player


func _sound(seen: Vector3) -> void:
	if _engine == null:
		return
	_engine.position = cars[0].position + Vector3.UP * 3.0
	_horn.position = _engine.position
	# The wheels are heard from the car that is nearest.
	var best: int = 0
	for n: int in cars.size():
		if cars[n].visible and cars[n].position.distance_squared_to(seen) < cars[best].position.distance_squared_to(seen):
			best = n
	_wheels.position = cars[best].position
	if not _hooted and cars[0].position.distance_to(seen) < HOOT_AT:
		_hooted = true
		_horn.play()


## Two long blasts of a horn of three trumpets.
static func _hoot_stream() -> AudioStreamWAV:
	if _hoot != null:
		return _hoot
	const RATE: int = 16000
	const SECONDS: float = 4.2
	var bytes := PackedByteArray()
	bytes.resize(int(RATE * SECONDS) * 2)
	for n: int in int(RATE * SECONDS):
		var t: float = float(n) / RATE
		var loud: float = 0.0
		for blast: Vector2 in [Vector2(0.0, 1.5), Vector2(1.95, 4.0)]:
			loud = maxf(loud, clampf((t - blast.x) / 0.08, 0.0, 1.0) * clampf((blast.y - t) / 0.25, 0.0, 1.0))
		var wave: float = 0.0
		for tone: float in [277.0, 349.0, 440.0]:
			for over: int in range(1, 6):
				wave += sin(TAU * t * tone * over) / (over * 1.3 + 0.6)
		bytes.encode_s16(n * 2, int(clampf(wave * loud * 0.13, -1.0, 1.0) * 32000.0))
	_hoot = AudioStreamWAV.new()
	_hoot.format = AudioStreamWAV.FORMAT_16_BITS
	_hoot.mix_rate = RATE
	_hoot.data = bytes
	return _hoot
