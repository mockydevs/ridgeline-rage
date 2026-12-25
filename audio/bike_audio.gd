class_name BikeAudio
extends Node3D
## Everything one bike is heard to do: engine or motor, tyres, chain, suspension, wind, crashes.
## One per bike; add it anywhere and call setup. It only reads the bike, so it works for riders
## driven by physics and for riders placed from BikeState.

enum Detail { FULL, LOW, OFF } ## as BikeVisual: 0 is nearest. LOW is engine and crash only; OFF silent

const DIR: String = "res://assets/audio/"
const BUSES: Array[StringName] = [&"Engine", &"Ground", &"Impacts", &"Wind"]
const RPM_LAG: float = 0.05 ## seconds the sound trails the drivetrain
const THROTTLE_LAG: float = 0.06
const LIMITER_AT: float = 0.985 ## share of redline
const LIMITER_HZ: float = 15.0
const SILENT: float = 0.002
## Which loop each surface rolls with, and how loud it is.
const ROLLING: Dictionary = {
	&"hardpack": [&"tyre_dirt", 0.35], &"dry_rock": [&"tyre_dirt", 0.22], &"wet_rock": [&"tyre_dirt", 0.18],
	&"dry_murram": [&"tyre_dirt", 0.75], &"loose_dirt": [&"tyre_dirt", 0.9], &"gravel": [&"tyre_gravel", 0.9],
	&"grass": [&"tyre_grass", 0.6], &"wet_murram": [&"tyre_mud", 0.6], &"mud": [&"tyre_mud", 1.0],
	&"snow": [&"tyre_snow", 0.8],
	# Road: the quiet hum of the smoothest dirt loop, and a squeal when it slides.
	&"tarmac": [&"tyre_dirt", 0.2],
}
const HARD: Array[StringName] = [&"hardpack", &"dry_rock", &"wet_rock", &"tarmac"]

static var _streams: Dictionary = {} ## file path -> cached AudioStream

var kind: StringName = &"single"
var detail: int = Detail.FULL
var rpm: float = 0.0 ## what the engine sounds like it is doing now
var throttle: float = 0.0
var engine_off: bool = false ## parked

var _bike: Bike
var _voices: Dictionary = {} ## loop name -> AudioStreamPlayer3D
var _gains: Dictionary = {} ## loop name -> current linear gain
var _targets: Dictionary = {}
var _pitches: Dictionary = {}
var _shots: Array[AudioStreamPlayer3D] = []
var _next_shot: int = 0
var _shot_counts: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _gear: int = 1
var _cut_left: float = 0.0
var _limiter_phase: float = 0.0
var _engine_level: float = 1.0
var _pop_left: float = 0.0
var _airborne: float = 0.0
var _clunk_wait: float = 0.0
var _rough: float = 0.0
var _was_crashed: bool = false


func setup(bike: Bike, look: BikeLook) -> void:
	ensure_buses()
	_bike = bike
	kind = engine_kind(bike.spec, look)
	rpm = bike.drivetrain.rpm
	_gear = bike.drivetrain.gear
	_was_crashed = bike.is_crashed
	_rng.seed = bike.get_instance_id()
	for i: int in 3:
		var shot := _player(&"Impacts", 6.0, 160.0)
		_shots.append(shot)


func set_detail(level: int) -> void:
	detail = clampi(level, Detail.FULL, Detail.OFF)
	if detail == Detail.OFF:
		for name: StringName in _voices:
			(_voices[name] as AudioStreamPlayer3D).stop()
		_gains.clear()


static func ensure_buses() -> void:
	for bus: StringName in BUSES:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			var index: int = AudioServer.bus_count - 1
			AudioServer.set_bus_name(index, bus)
			AudioServer.set_bus_send(index, &"Master")


static func engine_kind(spec: BikeSpec, look: BikeLook) -> StringName:
	if look.engine == "electric":
		return &"electric"
	if look.engine == "parallel_twin" or look.engine == "v_twin":
		return StringName(look.engine)
	if look.exhaust == "expansion":
		return &"two_stroke"
	var torque: float = 0.0
	for point: Vector2 in spec.torque_curve:
		torque = maxf(torque, point.y)
	# 125 and 150 cc singles make far less than any bigger one.
	return &"small_single" if torque < 16.0 else &"single"


## Which two rendered engine speeds to play for rpm: [lower index, its gain, next one's gain].
## The gains keep the summed power constant.
static func rpm_mix(at_rpm: float) -> Array:
	var anchors: Array[float] = EngineSynth.ANCHORS
	var last: int = anchors.size() - 1
	if not is_finite(at_rpm) or at_rpm <= anchors[0]:
		return [0, 1.0, 0.0]
	if at_rpm >= anchors[last]:
		return [last - 1, 0.0, 1.0]
	var i: int = 0
	while at_rpm >= anchors[i + 1]:
		i += 1
	# Each loop is used alone near its own speed; they overlap in the middle.
	var t: float = smoothstep(0.2, 0.8, log(at_rpm / anchors[i]) / log(anchors[i + 1] / anchors[i]))
	return [i, cos(t * PI * 0.5), sin(t * PI * 0.5)]


## Current gain of one loop, by file name without extension.
func voice_gain(name: StringName) -> float:
	return _gains.get(name, 0.0)


func voice_pitch(name: StringName) -> float:
	return _pitches.get(name, 1.0)


## How often a one-shot has been played: clunk, thump, crash or pop.
func shot_count(name: StringName) -> int:
	return _shot_counts.get(name, 0)


## Share of the engine's loudness left by a gear change or the limiter.
func engine_level() -> float:
	return _engine_level


func _process(delta: float) -> void:
	update(delta)


func update(delta: float) -> void:
	if _bike == null or not is_instance_valid(_bike) or delta <= 0.0:
		return
	if is_inside_tree() and _bike.is_inside_tree():
		global_position = _bike.global_transform * Vector3(0.0, 0.55, 0.0)
	_targets.clear()
	var speed: float = _bike.linear_velocity.length()
	if not engine_off:
		_update_engine(delta)
	_update_impacts(delta)
	if detail == Detail.FULL:
		_update_ground(delta, speed)
	_apply(delta)


func _update_engine(delta: float) -> void:
	var spec: BikeSpec = _bike.spec
	var wanted: float = 0.0
	if _bike.is_crashed:
		wanted = 0.0
	elif _bike.input != null and not _bike.freeze:
		wanted = clampf(_bike.input.throttle, 0.0, 1.0)
	else:
		# A remote rider's bike is not simulated; BikeState brought its throttle.
		wanted = clampf(_bike.throttle, 0.0, 1.0)
	throttle = lerpf(throttle, wanted, 1.0 - exp(-delta / THROTTLE_LAG))
	rpm = lerpf(rpm, _bike.drivetrain.rpm, 1.0 - exp(-delta / RPM_LAG))

	if kind == &"electric":
		var spin: float = absf(_bike.rear_wheel.spin)
		var moving: float = smoothstep(0.5, 8.0, spin)
		var pitch: float = clampf(spin / 60.0, 0.15, 2.6)
		_engine_level = 1.0
		_want(&"electric_motor", moving * (0.18 + 0.55 * throttle), pitch)
		if detail == Detail.FULL:
			_want(&"electric_gears", moving * (0.3 + 0.2 * throttle), pitch)
		return

	_cut_left = maxf(_cut_left - delta, 0.0)
	if _bike.drivetrain.gear != _gear:
		_gear = _bike.drivetrain.gear
		_cut_left = maxf(spec.shift_time, 0.06)
	_engine_level = 1.0
	if _cut_left > 0.0:
		_engine_level = 0.3
	if wanted > 0.5 and _bike.drivetrain.rpm >= LIMITER_AT * spec.redline_rpm:
		_limiter_phase = fposmod(_limiter_phase + delta * LIMITER_HZ, 1.0)
		if _limiter_phase > 0.5:
			_engine_level = 0.25
	else:
		_limiter_phase = 0.0

	var mix: Array = rpm_mix(rpm)
	var first: int = mix[0]
	var anchors: Array = [[first, mix[1]], [first + 1, mix[2]]]
	if detail == Detail.LOW:
		var near: int = first if float(mix[1]) >= float(mix[2]) else first + 1
		anchors = [[near, 1.0]]
	var on: float = sin(throttle * PI * 0.5)
	var off: float = cos(throttle * PI * 0.5)
	for pair: Array in anchors:
		var anchor: int = pair[0]
		var gain: float = float(pair[1]) * _engine_level
		var pitch: float = clampf(rpm / EngineSynth.ANCHORS[anchor], 0.6, 1.8)
		for is_on: bool in [true, false]:
			var name: StringName = StringName(EngineSynth.file_name(kind, anchor, is_on).get_basename())
			_want(name, gain * (on * 0.95 if is_on else off * 0.75), pitch)

	_pop_left -= delta
	if detail == Detail.FULL and wanted < 0.08 and not _bike.is_crashed and rpm > 0.55 * spec.redline_rpm:
		if _pop_left <= 0.0:
			_pop_left = _rng.randf_range(0.07, 0.45)
			_shot("pop_%d" % _rng.randi_range(0, 2), &"pop", _rng.randf_range(0.2, 0.55), &"Engine",
					_rng.randf_range(0.85, 1.2))
	else:
		_pop_left = maxf(_pop_left, 0.12)


func _update_impacts(delta: float) -> void:
	if _bike.is_crashed and not _was_crashed and detail != Detail.OFF:
		_shot("crash", &"crash", 1.0, &"Impacts", _rng.randf_range(0.92, 1.08))
	_was_crashed = _bike.is_crashed
	_clunk_wait = maxf(_clunk_wait - delta, 0.0)
	var touching: bool = false
	var closing: float = 0.0
	for wheel: WheelProbe in [_bike.front_wheel, _bike.rear_wheel]:
		if not _contact(wheel):
			continue
		touching = true
		closing = maxf(closing, wheel.compression_velocity)
		if detail == Detail.FULL and wheel.compression >= 0.93 * wheel.travel \
				and wheel.compression_velocity > 0.7 and _clunk_wait <= 0.0:
			_clunk_wait = 0.2
			_shot("clunk", &"clunk", clampf(wheel.compression_velocity / 3.0, 0.35, 1.0), &"Impacts",
					_rng.randf_range(0.9, 1.1))
	if touching:
		if _airborne > 0.2 and detail == Detail.FULL:
			_shot("thump", &"thump", clampf(maxf(closing / 3.5, _airborne), 0.3, 1.0), &"Impacts",
					_rng.randf_range(0.9, 1.1))
		_airborne = 0.0
	else:
		_airborne += delta


func _update_ground(delta: float, speed: float) -> void:
	var roughness: float = 0.0
	for wheel: WheelProbe in [_bike.front_wheel, _bike.rear_wheel]:
		if not _contact(wheel):
			continue
		roughness = maxf(roughness, absf(wheel.compression_velocity))
		var row: Array = ROLLING.get(wheel.surface_id, ROLLING[&"hardpack"])
		var name: StringName = row[0]
		var slip: float = absf(wheel.spin * wheel.radius - _bike.forward_speed()) \
				+ absf(sin(wheel.slip_angle)) * speed
		var roll: float = float(row[1]) * smoothstep(0.5, 18.0, speed) * 0.7
		var spray: float = 0.0
		if slip > 1.5:
			var sliding: float = smoothstep(1.5, 9.0, slip)
			if HARD.has(wheel.surface_id):
				_want(&"tyre_skid", maxf(_targets.get(&"tyre_skid", 0.0), sliding * 0.7),
						0.85 + 0.3 * sliding)
			else:
				spray = sliding * float(row[1])
		var gain: float = clampf(roll + spray * 0.8, 0.0, 1.0)
		if wheel.front:
			gain *= 0.6
		_want(name, maxf(_targets.get(name, 0.0), gain), clampf(0.75 + speed / 45.0 + spray * 0.25, 0.7, 1.6))
	_rough = lerpf(_rough, roughness, 1.0 - exp(-delta / 0.12))
	var rattle: float = smoothstep(0.2, 1.4, _rough) * smoothstep(1.0, 10.0, speed)
	if kind != &"electric":
		_want(&"chain", rattle * (0.55 - 0.2 * throttle), 0.9 + speed / 80.0)
	else:
		_want(&"chain", rattle * 0.3, 1.0)
	_want(&"wind", pow(smoothstep(6.0, 45.0, speed), 1.3) * 0.8, 0.8 + speed / 90.0)


func _want(name: StringName, gain: float, pitch: float) -> void:
	_targets[name] = gain
	_pitches[name] = pitch


func _apply(delta: float) -> void:
	if detail == Detail.OFF:
		return
	var follow: float = 1.0 - exp(-delta / 0.035)
	for name: StringName in _targets:
		if not _gains.has(name) and float(_targets[name]) > SILENT:
			_gains[name] = 0.0
	for name: StringName in _gains.keys():
		var target: float = _targets.get(name, 0.0)
		# The gear cut and limiter are quicker than the ordinary fades.
		var rate: float = 1.0 - exp(-delta / 0.008) if String(name).begins_with("engine_") else follow
		var gain: float = lerpf(_gains[name], target, rate)
		var voice: AudioStreamPlayer3D = _voices.get(name)
		if gain <= SILENT and target <= SILENT:
			_gains.erase(name)
			if voice != null:
				voice.stop()
			continue
		_gains[name] = gain
		if voice == null:
			voice = _loop_voice(name)
			_voices[name] = voice
		voice.volume_db = linear_to_db(maxf(gain, SILENT))
		voice.pitch_scale = maxf(_pitches.get(name, 1.0), 0.05)
		if not voice.playing and voice.is_inside_tree() and voice.stream != null:
			voice.play(_rng.randf() * voice.stream.get_length())


func _loop_voice(name: StringName) -> AudioStreamPlayer3D:
	var text: String = String(name)
	var voice: AudioStreamPlayer3D
	if text.begins_with("engine_") or text.begins_with("electric_"):
		voice = _player(&"Engine", 6.0, 260.0)
	elif text == "wind":
		# Only the ears on this bike should hear its wind.
		voice = _player(&"Wind", 6.0, 14.0)
	else:
		voice = _player(&"Ground", 5.0, 70.0)
	var stream: AudioStreamWAV = _load_stream(DIR + text + ".wav") as AudioStreamWAV
	if stream != null and stream.loop_mode != AudioStreamWAV.LOOP_FORWARD:
		stream.loop_end = roundi(stream.get_length() * stream.mix_rate)
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	voice.stream = stream
	return voice


static func _load_stream(path: String) -> AudioStream:
	if _streams.has(path):
		return _streams[path] as AudioStream
	var stream: AudioStream = load(path) as AudioStream
	_streams[path] = stream
	return stream


func _player(bus: StringName, unit_size: float, max_distance: float) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.bus = bus
	player.unit_size = unit_size
	player.max_distance = max_distance
	player.max_db = 2.0
	player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	player.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_IDLE_STEP
	add_child(player)
	return player


func _shot(file: String, counter: StringName, gain: float, bus: StringName, pitch: float) -> void:
	_shot_counts[counter] = shot_count(counter) + 1
	var player: AudioStreamPlayer3D = _shots[_next_shot]
	_next_shot = (_next_shot + 1) % _shots.size()
	player.stream = _load_stream(DIR + file + ".wav")
	player.bus = bus
	player.volume_db = linear_to_db(gain)
	player.pitch_scale = pitch
	if player.is_inside_tree():
		player.play()


## A remote rider's bike is not simulated, so its wheels report no contact; its springs still do.
func _contact(wheel: WheelProbe) -> bool:
	return wheel.contact or (_bike.freeze and wheel.compression > 0.005)
