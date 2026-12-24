class_name BoatSound
extends Node3D
## An outboard engine and the water along the hull, from the loops the bikes already have.

const IDLE: float = 1500.0
const FULL: float = 5200.0

var boat: Boat
var running: bool = false
var rpm: float = 0.0

var _voices: Dictionary = {} # name -> [player, gain]


func _process(delta: float) -> void:
	if boat == null or delta <= 0.0:
		return
	var asked: float = absf(boat.throttle) if running else 0.0
	# Out of the water the screw races.
	var wanted: float = (lerpf(IDLE, FULL, asked) + (0.0 if boat.engine_wet else 900.0 * asked)) if running else 0.0
	rpm = lerpf(rpm, wanted, 1.0 - exp(-delta * 3.0))
	var want: Dictionary = {}
	if rpm > 500.0:
		var mix: Array = BikeAudio.rpm_mix(rpm)
		for pair: Array in [[mix[0], mix[1]], [int(mix[0]) + 1, mix[2]]]:
			var pitch: float = clampf(rpm / EngineSynth.ANCHORS[pair[0]], 0.5, 1.8)
			for on: bool in [true, false]:
				var share: float = sqrt(asked if on else 1.0 - asked)
				want[EngineSynth.file_name(&"two_stroke", pair[0], on)] = [float(pair[1]) * share * smoothstep(500.0, 1400.0, rpm) * 0.8, pitch]
	want["tyre_snow.wav"] = [smoothstep(0.5, 8.0, boat.linear_velocity.length()) * 0.5 * float(boat.afloat > 0.2), 0.75]
	for name_: String in _voices:
		if not want.has(name_):
			want[name_] = [0.0, 1.0]
	for name_: String in want:
		var gain: float = want[name_][0]
		if not _voices.has(name_):
			if gain < 0.01:
				continue
			var fresh := AudioStreamPlayer3D.new()
			fresh.stream = load(BikeAudio.DIR + name_)
			fresh.bus = &"Engine"
			fresh.unit_size = 7.0
			fresh.max_distance = 400.0
			add_child(fresh)
			fresh.position = Vector3(0.0, 0.8, boat.length * 0.45)
			_voices[name_] = [fresh, 0.0]
		var voice: Array = _voices[name_]
		var player: AudioStreamPlayer3D = voice[0]
		voice[1] = lerpf(voice[1], gain, 1.0 - exp(-delta / 0.05))
		if voice[1] < 0.004:
			player.stop()
			continue
		player.volume_db = linear_to_db(voice[1])
		player.pitch_scale = maxf(want[name_][1], 0.1)
		if not player.playing:
			player.play()
