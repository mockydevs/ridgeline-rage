class_name CarAudio
extends Node
## What the driver of a car hears of it: the engine by its revs and load, the tyres rolling and
## sliding, the wind, the horn and the dull bang of running into something. The loops are the bikes'
## and the horn the traffic's; every gain eases, so that nothing clicks.

const SILENT: float = 0.002
const FOLLOW: float = 0.035 ## s for a gain to get most of the way
## Which of the engine sounds a car has, and how its revs map onto theirs.
const ENGINE: Dictionary = {&"saloon": [&"parallel_twin", 1.25, 0.75], &"pickup": [&"v_twin", 1.15, 0.9]}

var horn: bool = false ## held by the driver
var crashes: int = 0
var running: bool = true ## the engine

var _car: Car
var _voices: Dictionary = {} # name -> AudioStreamPlayer
var _gains: Dictionary = {}
var _targets: Dictionary = {}
var _pitches: Dictionary = {}
var _rpm: float = 0.0
var _load: float = 0.0
var _gear: int = 1
var _cut: float = 0.0
var _bang: AudioStreamPlayer


func setup(car: Car) -> void:
	BikeAudio.ensure_buses()
	_car = car
	_rpm = car.drivetrain.rpm
	_gear = car.drivetrain.gear
	_bang = _player(&"Impacts")
	_bang.stream = BikeAudio._load_stream(BikeAudio.DIR + "thump.wav")


func voice_gain(name: StringName) -> float:
	return _gains.get(name, 0.0)


## strength 0 to 1.
func crash(strength: float) -> void:
	crashes += 1
	if _bang == null:
		return
	_bang.volume_db = linear_to_db(clampf(0.4 + strength * 0.6, 0.0, 1.0))
	_bang.pitch_scale = 0.62
	if _bang.is_inside_tree():
		_bang.play()


func _process(delta: float) -> void:
	update(delta)


func update(delta: float) -> void:
	if _car == null or not is_instance_valid(_car) or delta <= 0.0:
		return
	_targets.clear()
	var speed: float = _car.linear_velocity.length()
	if running:
		_engine(delta)
	_tyres(speed)
	_want(&"wind", pow(smoothstep(8.0, 45.0, speed), 1.3) * 0.45, 0.7 + speed / 100.0)
	var horn_type: int = _car.spec.equipment[2]
	_want(&"horn", (0.57 if horn_type == 2 else 0.8) if horn else 0.0, 1.0 if horn_type == 0 else .64)
	if horn_type == 2:
		_want(&"second_horn", .41 if horn else 0.0, .80)
	_apply(delta)


func _engine(delta: float) -> void:
	var row: Array = ENGINE.get(_car.spec.id, ENGINE[&"saloon"])
	var pedal: float = _car.drivetrain.drive_pedal
	_load = lerpf(_load, clampf(pedal, 0.0, 1.0), 1.0 - exp(-delta / 0.08))
	_rpm = lerpf(_rpm, _car.drivetrain.rpm, 1.0 - exp(-delta / 0.07))
	_cut = maxf(_cut - delta, 0.0)
	if _car.drivetrain.gear != _gear:
		_gear = _car.drivetrain.gear
		_cut = _car.spec.shift_time
	var at: float = _rpm * float(row[1])
	var mix: Array = BikeAudio.rpm_mix(at)
	var on: float = sin(_load * PI * 0.5)
	var off: float = cos(_load * PI * 0.5)
	# Quieter than a bike's: it is heard from inside a shell.
	var level: float = float(row[2]) * (0.6 if _cut > 0.0 else 1.0)
	for pair: Array in [[mix[0], mix[1]], [int(mix[0]) + 1, mix[2]]]:
		var anchor: int = pair[0]
		var pitch: float = clampf(at / EngineSynth.ANCHORS[anchor], 0.5, 1.8)
		for is_on: bool in [true, false]:
			var name := StringName(EngineSynth.file_name(row[0], anchor, is_on).get_basename())
			_want(name, float(pair[1]) * level * (on * 0.8 if is_on else off * 0.6), pitch)


func _tyres(speed: float) -> void:
	for wheel: WheelProbe in _car.wheels:
		if not wheel.contact:
			continue
		var row: Array = BikeAudio.ROLLING.get(wheel.surface_id, BikeAudio.ROLLING[&"hardpack"])
		var name: StringName = row[0]
		var slip: float = absf(wheel.spin * wheel.radius - _car.forward_speed()) + absf(sin(wheel.slip_angle)) * speed
		var gain: float = float(row[1]) * smoothstep(0.5, 22.0, speed) * 0.7
		if slip > 2.0:
			var sliding: float = smoothstep(2.0, 10.0, slip)
			if BikeAudio.HARD.has(wheel.surface_id):
				_want(&"tyre_skid", maxf(_targets.get(&"tyre_skid", 0.0), sliding * 0.6), 0.75 + 0.25 * sliding)
			else:
				gain += sliding * float(row[1]) * 0.7
		_want(name, maxf(_targets.get(name, 0.0), clampf(gain, 0.0, 1.0)), clampf(0.65 + speed / 55.0, 0.6, 1.5))


func _want(name: StringName, gain: float, pitch: float) -> void:
	_targets[name] = gain
	_pitches[name] = pitch


func _apply(delta: float) -> void:
	var follow: float = 1.0 - exp(-delta / FOLLOW)
	for name: StringName in _targets:
		if not _gains.has(name) and float(_targets[name]) > SILENT:
			_gains[name] = 0.0
	for name: StringName in _gains.keys():
		var target: float = _targets.get(name, 0.0)
		var gain: float = lerpf(_gains[name], target, follow)
		var voice: AudioStreamPlayer = _voices.get(name)
		if gain <= SILENT and target <= SILENT:
			_gains.erase(name)
			if voice != null:
				voice.stop()
			continue
		_gains[name] = gain
		if voice == null:
			voice = _loop(name)
			_voices[name] = voice
		voice.volume_db = linear_to_db(maxf(gain, SILENT))
		voice.pitch_scale = maxf(_pitches.get(name, 1.0), 0.05)
		if not voice.playing and voice.is_inside_tree() and voice.stream != null:
			voice.play()


func _loop(name: StringName) -> AudioStreamPlayer:
	var text: String = String(name)
	if name == &"horn" or name == &"second_horn":
		var horn_voice: AudioStreamPlayer = _player(&"Impacts")
		horn_voice.stream = TrafficAudio._stream(&"horn")
		return horn_voice
	var voice: AudioStreamPlayer = _player(&"Engine" if text.begins_with("engine_")
			else (&"Wind" if text == "wind" else &"Ground"))
	var stream: AudioStreamWAV = BikeAudio._load_stream(BikeAudio.DIR + text + ".wav") as AudioStreamWAV
	if stream != null and stream.loop_mode != AudioStreamWAV.LOOP_FORWARD:
		stream.loop_end = roundi(stream.get_length() * stream.mix_rate)
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	voice.stream = stream
	return voice


func _player(bus: StringName) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.bus = bus
	add_child(player)
	return player


## A sound still playing when its player is freed is held until the mixer lets go of it.
func _exit_tree() -> void:
	for voice: Node in get_children():
		(voice as AudioStreamPlayer).stop()
	_gains.clear()
