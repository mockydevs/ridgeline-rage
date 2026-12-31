class_name CarAudio
extends Node
## What the driver of a car hears of it: the four cylinder engine by its revs and load, the turbo of
## the diesel, the tyres rolling, squealing and sliding, the wind, the horn and the dull bang of
## running into something. From the seat the engine, the road and the wind come through the shell:
## quieter, without their top, over the low boom of the cabin. Every gain eases, so nothing clicks.

const SILENT: float = 0.002
const FOLLOW: float = 0.035 ## s for a gain to get most of the way
const ENGINE_FOLLOW: float = 0.012 ## quicker for the engine, so that a change of gear is heard
## Which engine a car has and how loud it is.
const ENGINE: Dictionary = {&"saloon": [&"petrol", 0.72], &"pickup": [&"diesel", 0.8]}
const SHELL_TIME: float = 0.18 ## s for the sound to change when the view does
## The shell heard from the seat: each bus of the car, the bus it sends to, the low-pass cut-off in Hz
## and the share of the loudness that is left.
const SHELL: Dictionary = {
	&"CarEngine": [&"Engine", 1100.0, 0.55],
	&"CarGround": [&"Ground", 750.0, 0.6],
	&"CarWind": [&"Wind", 650.0, 0.4],
}
const OPEN_HZ: float = 16000.0 ## the cut-off as the change begins and ends
const START_QUIET: float = 0.55 ## s the starter turns before the engine is heard
const TURBO_UP: float = 0.6 ## s for the turbo to spool up
const TURBO_DOWN: float = 0.3
## Slip as a share of what gives most grip: where rubber begins to murmur, to sing, and to drag.
const MURMUR_FROM: float = 0.8
const MURMUR_FULL: float = 1.15
const SQUEAL_FROM: float = 1.05
const SQUEAL_FULL: float = 1.7
const SCRUB_FROM: float = 1.7
const SCRUB_FULL: float = 3.2

static var _names: Dictionary = {} ## engine -> loop names, on and off load of each speed
static var _buses: Dictionary = {} ## loop name -> its bus

var horn: bool = false ## held by the driver
var crashes: int = 0
var running: bool = true ## the engine
var inside: float = 0.0: ## 1 when heard from the seat, 0 from outside
	set(value):
		inside = value
		_moved()
var starts: int = 0 ## times the starter has been heard

var _car: Car
var _voices: Dictionary = {} # name -> AudioStreamPlayer
var _gains: Dictionary = {}
var _targets: Dictionary = {}
var _pitches: Dictionary = {}
var _rpm: float = 0.0
var _load: float = 0.0
var _gear: int = 1
var _cut: float = 0.0
var _boost: float = 0.0
var _clock: float = 0.0 ## for what wavers
var _sung: float = 0.0 ## s the tyres have been at it
var _shell: float = 0.0 ## inside, eased
var _shaped: float = -1.0 ## what the filters are set to
var _starting: float = 0.0
var _was_running: bool = true
var _bang: AudioStreamPlayer
var _starter: AudioStreamPlayer


func setup(car: Car) -> void:
	BikeAudio.ensure_buses()
	ensure_shell()
	_car = car
	_rpm = car.drivetrain.rpm
	_gear = car.drivetrain.gear
	_shell = _within()
	_bang = _player(&"Impacts")
	_bang.stream = BikeAudio._load_stream(BikeAudio.DIR + "thump.wav")
	_starter = _player(&"CarEngine")
	_starter.stream = BikeAudio._load_stream(BikeAudio.DIR + "car_start.wav")
	_shaped = -1.0
	_shape_shell()


## The car's own buses, each with a low-pass that is off until somebody sits inside.
static func ensure_shell() -> void:
	for bus: StringName in SHELL:
		if AudioServer.get_bus_index(bus) >= 0:
			continue
		AudioServer.add_bus()
		var index: int = AudioServer.bus_count - 1
		AudioServer.set_bus_name(index, bus)
		AudioServer.set_bus_send(index, SHELL[bus][0])
		var filter := AudioEffectLowPassFilter.new()
		filter.cutoff_hz = OPEN_HZ
		filter.resonance = 0.6
		AudioServer.add_bus_effect(index, filter)
		AudioServer.set_bus_effect_enabled(index, 0, false)


static func shell_cutoff(bus: StringName, share: float) -> float:
	return OPEN_HZ * pow(float(SHELL[bus][1]) / OPEN_HZ, share)


func shell() -> float:
	return _shell


func voice_gain(name: StringName) -> float:
	return _gains.get(name, 0.0)


func voice_pitch(name: StringName) -> float:
	return _pitches.get(name, 1.0)


## Which two loops to play for rpm: [lower index, its gain, next one's gain], the summed power even.
static func rpm_mix(kind: StringName, at_rpm: float) -> Array:
	var anchors: Array = CarSynth.ANCHORS[kind]
	var last: int = anchors.size() - 1
	if not is_finite(at_rpm) or at_rpm <= float(anchors[0]):
		return [0, 1.0, 0.0]
	if at_rpm >= float(anchors[last]):
		return [last - 1, 0.0, 1.0]
	var i: int = 0
	while at_rpm >= float(anchors[i + 1]):
		i += 1
	var t: float = smoothstep(0.2, 0.8, log(at_rpm / float(anchors[i])) / log(float(anchors[i + 1]) / float(anchors[i])))
	return [i, cos(t * PI * 0.5), sin(t * PI * 0.5)]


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
	_clock += delta
	var speed: float = _car.linear_velocity.length()
	_shell = move_toward(lerpf(_shell, _within(), 1.0 - exp(-delta / SHELL_TIME)), _within(), delta * 0.05)
	_shape_shell()
	_start(delta)
	if running:
		_engine(delta)
	else:
		_boost = 0.0
		_load = 0.0
	_tyres(speed, delta)
	_want(&"wind", pow(smoothstep(8.0, 42.0, speed), 1.3) * 0.55, 0.7 + speed / 100.0)
	var drum: float = smoothstep(2.0, 30.0, speed) * 0.22 + (0.07 + 0.1 * _load if running else 0.0)
	_want(&"car_boom", _shell * drum, 0.9 + speed / 160.0)
	_horn()
	_apply(delta)


func _horn() -> void:
	_want(&"horn", 0.8 if horn else 0.0, 1.0)


## The listener has got in or out.
func _moved() -> void:
	pass


## How much of the car's shell is round the listener.
func _within() -> float:
	return clampf(inside, 0.0, 1.0)


func _starter_pitch() -> float:
	return 0.85 if ENGINE.get(_car.spec.id, ENGINE[&"saloon"])[0] == &"diesel" else 1.0


## The starter is heard when an engine that was off is run again, and the engine after it.
func _start(delta: float) -> void:
	_starting = maxf(_starting - delta, 0.0)
	if running and not _was_running:
		starts += 1
		_starting = START_QUIET
		_rpm = _car.spec.idle_rpm * 1.6 # it flares as it catches
		if _starter != null:
			_starter.pitch_scale = _starter_pitch()
			if _starter.is_inside_tree():
				_starter.play()
	elif not running:
		_starting = 0.0
		if _starter != null:
			_starter.stop()
	_was_running = running


func _engine(delta: float) -> void:
	if _starting > 0.0:
		return
	var row: Array = ENGINE.get(_car.spec.id, ENGINE[&"saloon"])
	var kind: StringName = row[0]
	_cut = maxf(_cut - delta, 0.0)
	if _car.drivetrain.gear != _gear:
		_gear = _car.drivetrain.gear
		_cut = _car.spec.shift_time
	# The pedal is let go of for the moment of the change.
	var pedal: float = 0.0 if _cut > 0.0 else clampf(_car.drivetrain.drive_pedal, 0.0, 1.0)
	_load = lerpf(_load, pedal, 1.0 - exp(-delta / 0.08))
	_rpm = lerpf(_rpm, _car.drivetrain.rpm, 1.0 - exp(-delta / 0.07))
	var mix: Array = rpm_mix(kind, _rpm)
	var on: float = sin(_load * PI * 0.5)
	var off: float = cos(_load * PI * 0.5)
	var level: float = float(row[1]) * (0.6 if _cut > 0.0 else 1.0)
	for pair: Array in [[mix[0], mix[1]], [int(mix[0]) + 1, mix[2]]]:
		var anchor: int = pair[0]
		var pitch: float = clampf(_rpm / float(CarSynth.ANCHORS[kind][anchor]), 0.7, 1.45)
		for is_on: bool in [true, false]:
			var name: StringName = loop_name(kind, anchor, is_on)
			_want(name, float(pair[1]) * level * (on * 0.85 if is_on else off * 0.6), pitch)
	if kind == &"diesel":
		# Exhaust gas drives the turbo: it needs both load and revs, and time to spin up.
		var wanted: float = _load * smoothstep(1100.0, 2800.0, _rpm)
		_boost = lerpf(_boost, wanted, 1.0 - exp(-delta / (TURBO_UP if wanted > _boost else TURBO_DOWN)))
		# Very quiet, and it breathes.
		var breath: float = 1.0 + 0.2 * sin(_clock * 5.3) + 0.1 * sin(_clock * 12.7)
		_want(&"car_turbo", 0.05 * _boost * _boost * breath, 0.6 + 0.7 * _boost + 0.02 * sin(_clock * 3.1))


func _tyres(speed: float, delta: float) -> void:
	var murmur: float = 0.0
	var squeal: float = 0.0
	var scrub: float = 0.0
	var most: float = 0.0
	for wheel: WheelProbe in _car.wheels:
		if not wheel.contact:
			continue
		var ground: SurfaceSpec = Surfaces.get_surface(wheel.surface_id)
		var scale: float = ground.slip_scale if ground != null else 1.0
		# How far past its grip the tyre is, 1 at the limit, and how fast the rubber rubs.
		var amount: float = Vector2(wheel.slip_ratio / (_car.spec.peak_slip_ratio * scale),
				wheel.slip_angle / (deg_to_rad(_car.spec.peak_slip_angle_deg) * scale)).length()
		var rub: float = absf(wheel.slip_ratio) * maxf(speed, absf(wheel.spin * wheel.radius)) \
				+ absf(sin(wheel.slip_angle)) * speed
		var real: float = smoothstep(0.6, 2.0, rub)
		var sliding: float = smoothstep(SCRUB_FROM, SCRUB_FULL, amount) * real
		var tarmac: bool = wheel.surface_id == &"tarmac"
		if tarmac:
			murmur = maxf(murmur, smoothstep(MURMUR_FROM, MURMUR_FULL, amount) * real)
			squeal = maxf(squeal, smoothstep(SQUEAL_FROM, SQUEAL_FULL, amount) * real)
			most = maxf(most, amount * real)
		if BikeAudio.HARD.has(wheel.surface_id):
			scrub = maxf(scrub, sliding)
		var row: Array = [&"car_road", 0.5] if tarmac else BikeAudio.ROLLING.get(wheel.surface_id,
				BikeAudio.ROLLING[&"hardpack"])
		var name: StringName = row[0]
		var gain: float = float(row[1]) * (pow(smoothstep(0.5, 34.0, speed), 0.8) if tarmac
				else smoothstep(0.5, 22.0, speed) * 0.7)
		if not BikeAudio.HARD.has(wheel.surface_id):
			gain += smoothstep(2.0, 10.0, rub) * float(row[1]) * 0.7
		var pitch: float = 0.75 + speed / 90.0 if tarmac else clampf(0.65 + speed / 55.0, 0.6, 1.5)
		_want(name, maxf(_targets.get(name, 0.0), clampf(gain, 0.0, 1.0)), pitch)
	# A tyre does not hold one note: it sings in waves, and settles a little when held there.
	_sung = clampf(_sung + (delta if squeal > 0.1 else -2.0 * delta), 0.0, 2.0)
	var waver: float = 0.72 + 0.18 * sin(_clock * 7.3) + 0.1 * sin(_clock * 17.9 + 1.3)
	var bend: float = 1.0 + 0.035 * sin(_clock * 4.1) + 0.018 * sin(_clock * 11.3 + 0.7)
	_want(&"car_murmur", murmur * 0.28 * (1.0 - 0.5 * squeal), 0.9 + 0.15 * smoothstep(MURMUR_FROM, 2.0, most))
	_want(&"car_squeal", squeal * 0.42 * waver * (1.0 - 0.15 * _sung) * (1.0 - 0.4 * scrub),
			(0.88 + 0.22 * smoothstep(SQUEAL_FROM, 2.4, most)) * bend)
	_want(&"car_scrub", scrub * 0.55, 0.8 + 0.3 * smoothstep(3.0, 25.0, speed))


func _want(name: StringName, gain: float, pitch: float) -> void:
	_targets[name] = gain
	_pitches[name] = pitch


func _apply(delta: float) -> void:
	for name: StringName in _targets:
		if not _gains.has(name) and float(_targets[name]) > SILENT:
			_gains[name] = 0.0
	for name: StringName in _gains.keys():
		var bus: StringName = _bus(name)
		var through: float = lerpf(1.0, float(SHELL[bus][2]), _shell) if SHELL.has(bus) else 1.0
		var target: float = float(_targets.get(name, 0.0)) * through
		var time: float = ENGINE_FOLLOW if bus == &"CarEngine" else FOLLOW
		var gain: float = lerpf(_gains[name], target, 1.0 - exp(-delta / time))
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


static func loop_name(kind: StringName, anchor: int, on: bool) -> StringName:
	if not _names.has(kind):
		var names: Array[StringName] = []
		for i: int in CarSynth.ANCHORS[kind].size():
			for load_on: bool in [false, true]:
				names.append(StringName(CarSynth.file_name(kind, i, load_on).get_basename()))
		_names[kind] = names
	return _names[kind][anchor * 2 + int(on)]


func _bus(name: StringName) -> StringName:
	return bus_of(name)


static func bus_of(name: StringName) -> StringName:
	if not _buses.has(name):
		_buses[name] = _bus_for(String(name))
	return _buses[name]


static func _bus_for(text: String) -> StringName:
	if text == "horn":
		return &"Impacts"
	if text == "car_boom": # it is the shell itself that sounds
		return &"Engine"
	if text.begins_with("car_petrol") or text.begins_with("car_diesel") or text == "car_turbo":
		return &"CarEngine"
	return &"CarWind" if text == "wind" else &"CarGround"


func _shape_shell() -> void:
	if _shell == _shaped:
		return
	_shaped = _shell
	for bus: StringName in SHELL:
		var index: int = AudioServer.get_bus_index(bus)
		if index < 0:
			continue
		var filter := AudioServer.get_bus_effect(index, 0) as AudioEffectLowPassFilter
		filter.cutoff_hz = shell_cutoff(bus, _shell)
		AudioServer.set_bus_effect_enabled(index, 0, _shell > 0.01)


func _loop(name: StringName) -> AudioStreamPlayer:
	var player: AudioStreamPlayer = _player(_bus(name))
	if name == &"horn":
		player.stream = TrafficAudio._stream(&"horn")
		return player
	var stream: AudioStreamWAV = BikeAudio._load_stream(BikeAudio.DIR + String(name) + ".wav") as AudioStreamWAV
	if stream != null and stream.loop_mode != AudioStreamWAV.LOOP_FORWARD:
		stream.loop_end = roundi(stream.get_length() * stream.mix_rate)
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	player.stream = stream
	return player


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
	# Or the buses would stay dull for whatever plays through them next.
	_shell = 0.0
	_shape_shell()
