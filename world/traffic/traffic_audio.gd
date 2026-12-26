class_name TrafficAudio
extends Node3D
## What the traffic is heard to do: engines, tyres and horns, made here in code. Only the nearest
## few vehicles sound, however many there are.

const VOICES: int = 6
const RATE: int = 16000
const HEARD: float = 160.0 ## m
const SOUNDS: Array[StringName] = [&"petrol", &"small_petrol", &"diesel", &"big_diesel", &"electric", &"tyre", &"horn"]

static var _streams: Dictionary = {}

var _engines: Array[AudioStreamPlayer3D] = []
var _tyres: Array[AudioStreamPlayer3D] = []
var _horns: Array[AudioStreamPlayer3D] = []
var _whose: PackedInt32Array = PackedInt32Array()
var _since: float = INF


func _ready() -> void:
	_whose.resize(VOICES)
	_whose.fill(-1)
	for i: int in VOICES:
		_engines.append(_player(&"Engine", 7.0))
		_tyres.append(_player(&"Ground", 4.0))
		_horns.append(_player(&"Impacts", 14.0))


func _player(bus: StringName, unit: float) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.bus = bus if AudioServer.get_bus_index(bus) >= 0 else &"Master"
	player.unit_size = unit
	player.max_distance = HEARD * 1.5
	player.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(player)
	return player


func sounding() -> int:
	return _engines.filter(func(p: AudioStreamPlayer3D) -> bool: return p.playing).size()


func update(vehicles: Array, eye: Vector3, delta: float) -> void:
	_since += delta
	if _since >= 0.25 or vehicles.is_empty():
		_since = 0.0
		_choose(vehicles, eye)
	var by_id: Dictionary = {}
	for v: TrafficVehicle in vehicles:
		by_id[v.id] = v
	for i: int in VOICES:
		var v: TrafficVehicle = by_id.get(_whose[i])
		if v == null:
			_engines[i].stop()
			_tyres[i].stop()
			_horns[i].stop()
			_whose[i] = -1
			continue
		var at: Vector3 = v.position + Vector3.UP * 1.2
		_engines[i].global_position = at
		_tyres[i].global_position = at
		_horns[i].global_position = at
		# Up through the gears: the note climbs and drops back as the speed rises.
		var gear: float = fmod(v.speed, 7.0) / 7.0 if v.speed > 6.0 else v.speed / 7.0
		_engines[i].pitch_scale = 0.75 + gear * 0.7 + clampf(v.accel, 0.0, 1.5) * 0.12
		_engines[i].volume_db = -9.0 + clampf(v.accel, -1.0, 1.5) * 3.0 + v.kind.descent * 4.0
		if v.kind.engine == &"electric":
			# A motor's whine climbs with the speed, and at a standstill there is nothing at all.
			_engines[i].pitch_scale = 0.4 + v.speed / 14.0
			_engines[i].volume_db = linear_to_db(clampf(v.speed / 6.0, 0.0001, 1.0)) - 17.0 + absf(v.accel) * 2.0
		_tyres[i].volume_db = linear_to_db(clampf(v.speed / 25.0, 0.001, 1.0)) - 6.0
		_tyres[i].pitch_scale = 0.7 + v.speed / 50.0
		if v.horn > 0.0 and not _horns[i].playing:
			_horns[i].stream = _stream(&"horn")
			_horns[i].pitch_scale = 1.35 - v.kind.descent * 0.55
			_horns[i].play()
		elif v.horn <= 0.0 and _horns[i].playing:
			_horns[i].stop()


func _choose(vehicles: Array, eye: Vector3) -> void:
	var near: Array = []
	for v: TrafficVehicle in vehicles:
		var d: float = v.position.distance_to(eye)
		if d < HEARD:
			near.append([d, v])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	near.resize(mini(near.size(), VOICES))
	var wanted: Dictionary = {}
	for entry: Array in near:
		wanted[(entry[1] as TrafficVehicle).id] = entry[1]
	for i: int in VOICES:
		if wanted.has(_whose[i]):
			wanted.erase(_whose[i])
		else:
			_whose[i] = -1
			_engines[i].stop()
			_tyres[i].stop()
			_horns[i].stop()
	for i: int in VOICES:
		if _whose[i] >= 0 or wanted.is_empty():
			continue
		var v: TrafficVehicle = wanted.values()[0]
		wanted.erase(v.id)
		_whose[i] = v.id
		_engines[i].stream = _stream(v.kind.engine)
		_engines[i].play(randf() * 0.5)
		_tyres[i].stream = _stream(&"tyre")
		_tyres[i].play(randf() * 0.5)


## Works every sound out, behind the loading screen: each takes longer than a frame has.
static func warm() -> void:
	for label: StringName in SOUNDS:
		_stream(label)


static func _stream(label: StringName) -> AudioStreamWAV:
	if _streams.has(label):
		return _streams[label]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(label)
	var out := PackedFloat32Array()
	out.resize(RATE)
	match label:
		&"petrol":
			_engine(out, rng, 64.0, 0.008, 0.15, 0.25)
		&"small_petrol":
			# One small cylinder, revving high.
			_engine(out, rng, 92.0, 0.0035, 0.25, 0.3)
		&"diesel":
			_engine(out, rng, 46.0, 0.006, 0.45, 0.4)
		&"big_diesel":
			_engine(out, rng, 30.0, 0.012, 0.6, 0.5)
		&"electric":
			# Whole cycles in the second, so that it loops.
			for i: int in out.size():
				var t: float = float(i) / RATE
				out[i] = sin(TAU * 420.0 * t) + 0.35 * sin(TAU * 1260.0 * t) + 0.15 * sin(TAU * 2110.0 * t)
		&"tyre":
			var low: float = 0.0
			for i: int in out.size():
				low += (rng.randf_range(-1.0, 1.0) - low) * 0.18
				out[i] = low
		&"horn":
			for i: int in out.size():
				var t: float = float(i) / RATE
				out[i] = 0.5 * signf(sin(TAU * 370.0 * t)) + 0.5 * signf(sin(TAU * 466.0 * t))
	out = EngineSynth.master(out, -18.0 if label != &"horn" else -12.0)
	var data := PackedByteArray()
	data.resize(out.size() * 2)
	for i: int in out.size():
		data.encode_s16(i * 2, clampi(roundi(out[i] * 32767.0), -32767, 32767))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = out.size()
	stream.data = data
	_streams[label] = stream
	return stream


## A second of firing pulses, a whole number of them so that it loops: decaying knocks and the
## clatter that goes with them.
static func _engine(out: PackedFloat32Array, rng: RandomNumberGenerator, firing: float, decay: float,
		rough: float, clatter: float) -> void:
	var count: int = int(firing)
	var tone: float = 0.0
	for n: int in count:
		var start: int = n * out.size() / count
		var amp: float = 1.0 + rng.randf_range(-rough, rough) * 0.5
		for i: int in int(decay * RATE * 5.0):
			var fall: float = exp(-i / (decay * RATE))
			tone = lerpf(tone, rng.randf_range(-1.0, 1.0), 0.5)
			out[(start + i) % out.size()] += amp * fall * (sin(TAU * firing * 3.0 * i / RATE) + tone * clatter)


## A sound still playing when its player is freed is held until the mixer lets go of it.
func _exit_tree() -> void:
	for player: AudioStreamPlayer3D in _engines + _tyres + _horns:
		player.stop()
