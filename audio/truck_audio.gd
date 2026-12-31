class_name TruckAudio
extends CarAudio
## What the driver of a lorry hears of it. Every truck has an engine of its own, rendered by
## assets/audio/source/trucks.py from idle to the limiter, and over it the whistle of the turbo, the
## air of the brakes and gears, the engine brake of a tractor and air horns.

const DIR: String = "res://assets/audio/trucks/"
const ANCHORS: Array[float] = [600.0, 850.0, 1150.0, 1500.0, 1900.0, 2400.0]
## Pitch and loudness of the turbo.
const TURBO: Dictionary = {&"city_180": [1.22, 0.10], &"beba_240": [1.08, 0.12], &"rift_320": [0.98, 0.14],
		&"nyati_460": [0.86, 0.12], &"kifaru_540": [0.93, 0.24], &"simba_660": [0.74, 0.17]}
const HORNS: Array = [[1.0], [0.84], [0.84, 1.06]] ## pitches of stock, air trumpet, twin trumpets
const HELD: float = 0.35 ## s on the brake before letting go of it is heard
const SHIFT_REST: float = 2.5 ## s between two changes of gear that let air out
const CAB: StringName = &"Cab"

var boost: float = 0.0
var shots: Dictionary = {} ## name -> how often it was heard
var _braked: float = 0.0
var _since_air: float = INF
var _parked: bool = true
var _air: Dictionary = {} # name -> AudioStreamPlayer


func setup(car: Car) -> void:
	super(car)
	if AudioServer.get_bus_index(CAB) < 0:
		AudioServer.add_bus()
		var at: int = AudioServer.bus_count - 1
		AudioServer.set_bus_name(at, CAB)
		AudioServer.set_bus_send(at, &"Engine")
		var floor_and_seat := AudioEffectLowPassFilter.new()
		floor_and_seat.cutoff_hz = 1300.0
		AudioServer.add_bus_effect(at, floor_and_seat)


## In the cab the engine is heard through its floor.
func _moved() -> void:
	for name: StringName in _voices:
		(_voices[name] as AudioStreamPlayer).bus = _bus(name)


## The shell of a small car is not that of a cab, which has a bus of its own.
func _within() -> float:
	return 0.0


func _starter_pitch() -> float:
	return 0.62


## The two loops nearest to these revs and how loud each is.
static func mix_at(rpm: float, top: float) -> Array:
	var last: int = 0
	while last < ANCHORS.size() - 1 and ANCHORS[last + 1] <= top:
		last += 1
	var i: int = 0
	while i < last - 1 and rpm >= ANCHORS[i + 1]:
		i += 1
	var t: float = smoothstep(0.2, 0.8, log(maxf(rpm, 1.0) / ANCHORS[i]) / log(ANCHORS[i + 1] / ANCHORS[i]))
	return [[i, cos(t * PI * 0.5)], [i + 1, sin(t * PI * 0.5)]]


func _engine(delta: float) -> void:
	if _starting > 0.0:
		return
	var drive: CarDrivetrain = _car.drivetrain
	var id: StringName = _car.spec.id
	_load = lerpf(_load, clampf(drive.drive_pedal, 0.0, 1.0), 1.0 - exp(-delta / 0.12))
	_rpm = lerpf(_rpm, maxf(drive.rpm, _car.spec.idle_rpm), 1.0 - exp(-delta / 0.09))
	_cut = maxf(_cut - delta, 0.0)
	_since_air += delta
	if drive.gear != _gear:
		_gear = drive.gear
		_cut = _car.spec.shift_time
		# A tractor runs through its low gears in seconds: not every change is heard.
		if _since_air > SHIFT_REST:
			_since_air = 0.0
			_shot(&"air_shift", 0.22)
	var pull: float = _load * (0.15 if _cut > 0.0 else 1.0)
	var on: float = sin(pull * PI * 0.5)
	var off: float = cos(pull * PI * 0.5)
	for pair: Array in mix_at(_rpm, _car.spec.redline_rpm):
		var pitch: float = clampf(_rpm / ANCHORS[pair[0]], 0.6, 1.6)
		for is_on: bool in [true, false]:
			_want(StringName("%s_%d_%s" % [id, int(ANCHORS[pair[0]]), "on" if is_on else "off"]),
					float(pair[1]) * (on * 0.85 if is_on else off * 0.72), pitch)
	# The turbo needs its time to spin up, and longer to come down.
	var spun: float = pull * smoothstep(800.0, 1500.0, _rpm)
	boost = lerpf(boost, spun, 1.0 - exp(-delta / (0.7 if spun > boost else 1.1)))
	var whistle: Array = TURBO[id]
	_want(&"turbo", pow(boost, 1.4) * float(whistle[1]), float(whistle[0]) * (0.5 + 0.55 * boost))
	var speed: float = _car.linear_velocity.length()
	if id in CarSpec.HAULERS:
		var holds_back: bool = drive.brake_pedal > 0.05 and drive.drive_pedal < 0.05 and speed > 4.0 and _cut <= 0.0
		_want(StringName(String(id) + "_brake"), 0.55 * smoothstep(1000.0, 1500.0, _rpm) if holds_back else 0.0, _rpm / 1500.0)
	_brakes(delta, speed)


## Air brakes let their air out when the pedal is let go, and all of it when the truck is parked.
func _brakes(delta: float, speed: float) -> void:
	var hand: bool = _car.input != null and _car.input.handbrake
	if hand and speed < 0.5 and not _parked:
		_shot(&"air_park", 0.6)
	_parked = hand and (speed < 0.5 or _parked)
	if _car.drivetrain.brake_pedal > 0.15:
		_braked += delta
	else:
		if _braked > HELD:
			_shot(&"air_brake", 0.42)
		_braked = 0.0


func _horn() -> void:
	var pitches: Array = HORNS[_car.spec.equipment[2]]
	_want(&"horn", 0.8 / sqrt(pitches.size()) if horn else 0.0, pitches[0])
	if pitches.size() > 1:
		_want(&"second_horn", 0.8 / sqrt(pitches.size()) if horn else 0.0, pitches[1])


static func horn_stream(id: StringName) -> AudioStream:
	return _looped(DIR + String(id) + "_horn.wav")


static func _looped(path: String) -> AudioStream:
	var stream: AudioStreamWAV = BikeAudio._load_stream(path) as AudioStreamWAV
	if stream != null and stream.loop_mode != AudioStreamWAV.LOOP_FORWARD:
		stream.loop_end = roundi(stream.get_length() * stream.mix_rate)
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	return stream


func _own(name: StringName) -> bool:
	return name == &"turbo" or String(name).begins_with(String(_car.spec.id))


func _bus(name: StringName) -> StringName:
	if _own(name):
		return CAB if inside > 0.5 else &"Engine"
	return &"Impacts" if name == &"second_horn" else super(name)


func _loop(name: StringName) -> AudioStreamPlayer:
	if name != &"horn" and name != &"second_horn" and not _own(name):
		return super(name)
	var voice: AudioStreamPlayer = _player(_bus(name))
	voice.stream = _looped(DIR + String(name) + ".wav") if _own(name) else horn_stream(_car.spec.id)
	return voice


func _shot(name: StringName, gain: float) -> void:
	shots[name] = int(shots.get(name, 0)) + 1
	var voice: AudioStreamPlayer = _air.get(name)
	if voice == null:
		voice = _player(&"Impacts")
		voice.stream = BikeAudio._load_stream(DIR + String(name) + ".wav")
		_air[name] = voice
	voice.volume_db = linear_to_db(gain)
	voice.pitch_scale = randf_range(0.94, 1.06)
	if voice.is_inside_tree():
		voice.play()
