class_name WorldAmbience
extends Node
## The sounds of the place under the engine: wind, birds, insects, a road far off, a stream near by.
## The loops are rendered by audio/build_sounds.gd. The rush of riding fast is not here: BikeAudio
## has it. Freeing this node ends every sound, and a paused game pauses them.
##
## Add it to the ride, call setup with the map's roads and streams, and set listener.

const DIR: String = "res://assets/audio/"
const LAYERS: Array[StringName] = [&"wind", &"birds", &"insects", &"road", &"stream"]
const BUS: StringName = &"Ambience"
const BUS_DB: float = -6.0
const MAX_GAIN: float = 0.42 ## no layer may come near the engine
const SILENT: float = 0.002
const FOLLOW: float = 0.4 ## seconds
const ROAD_REACH: float = 360.0 ## m
const STREAM_REACH: float = 120.0 ## m

var listener: Node3D ## whose surroundings are heard; the camera if unset
var roads := DistanceField.new()
var streams := DistanceField.new()

var _voices: Dictionary[StringName, AudioStreamPlayer] = {}
var _gains: Dictionary[StringName, float] = {}


## How far any place is from the nearest of some lines, looked up in a grid made once.
class DistanceField extends RefCounted:
	const CELL: float = 32.0

	var _side: int = 0
	var _half: float = 0.0
	var _cells: PackedFloat32Array = PackedFloat32Array()

	## Lines are arrays of [x, z] pairs, as "roads" in a map's map.json.
	func build(lines: Array, half: float) -> void:
		_half = half
		_side = ceili(half * 2.0 / CELL)
		_cells.clear()
		if lines.is_empty():
			return
		_cells.resize(_side * _side)
		_cells.fill(INF)
		for line: Array in lines:
			for i: int in line.size():
				var a := Vector2(line[i][0], line[i][1])
				var b: Vector2 = a if i == 0 else Vector2(line[i - 1][0], line[i - 1][1])
				var steps: int = maxi(ceili(a.distance_to(b) / (CELL * 0.5)), 1)
				for k: int in steps:
					_mark(a.lerp(b, float(k) / steps))
		# Two sweeps carry each distance outwards; at most 8% too long, which nobody can hear.
		for z: int in _side:
			for x: int in _side:
				_spread(x, z, -1)
		for z: int in range(_side - 1, -1, -1):
			for x: int in range(_side - 1, -1, -1):
				_spread(x, z, 1)

	## Metres to the nearest line; INF if there is none.
	func at(x: float, z: float) -> float:
		if _cells.is_empty():
			return INF
		var gx: float = clampf((x + _half) / CELL - 0.5, 0.0, _side - 1.001)
		var gz: float = clampf((z + _half) / CELL - 0.5, 0.0, _side - 1.001)
		var i: int = int(gz) * _side + int(gx)
		return lerpf(lerpf(_cells[i], _cells[i + 1], gx - int(gx)),
				lerpf(_cells[i + _side], _cells[i + _side + 1], gx - int(gx)), gz - int(gz))

	func _mark(p: Vector2) -> void:
		var x: int = floori((p.x + _half) / CELL)
		var z: int = floori((p.y + _half) / CELL)
		if x >= 0 and z >= 0 and x < _side and z < _side:
			_cells[z * _side + x] = 0.0

	func _spread(x: int, z: int, way: int) -> void:
		var best: float = _cells[z * _side + x]
		for step: Vector2i in [Vector2i(way, 0), Vector2i(0, way), Vector2i(way, way), Vector2i(-way, way)]:
			var nx: int = x + step.x
			var nz: int = z + step.y
			if nx >= 0 and nz >= 0 and nx < _side and nz < _side:
				best = minf(best, _cells[nz * _side + nx] + CELL * (1.0 if step.x == 0 or step.y == 0 else 1.414))
		_cells[z * _side + x] = best


## Lines as in DistanceField.build, in the map's own coordinates; half is half the map's width.
func setup(road_lines: Array, stream_lines: Array, half: float) -> void:
	roads.build(road_lines, half)
	streams.build(stream_lines, half)


func _ready() -> void:
	if AudioServer.get_bus_index(BUS) < 0:
		AudioServer.add_bus()
		var index: int = AudioServer.bus_count - 1
		AudioServer.set_bus_name(index, BUS)
		AudioServer.set_bus_send(index, &"Master")
		AudioServer.set_bus_volume_db(index, BUS_DB)


func _process(delta: float) -> void:
	var ears: Node3D = listener if is_instance_valid(listener) else get_viewport().get_camera_3d()
	if ears != null:
		var p: Vector3 = ears.global_position
		follow(delta, mix(p.y, TimeOfDay.current, roads.at(p.x, p.z), streams.at(p.x, p.z)))


## How loud each layer should be. Height is metres above the map's zero.
static func mix(height: float, time: StringName, to_road: float, to_stream: float) -> Dictionary[StringName, float]:
	var birds: float = 0.35
	var insects: float = 0.03
	if time == TimeOfDay.DUSK:
		birds = 0.08
		insects = 0.24
	elif time == TimeOfDay.NIGHT:
		birds = 0.0
		insects = 0.3
	return {
		&"wind": 0.1 + 0.28 * smoothstep(50.0, 500.0, height),
		&"birds": birds,
		&"insects": insects,
		&"road": 0.26 * (1.0 - smoothstep(20.0, ROAD_REACH, to_road)),
		&"stream": 0.38 * (1.0 - smoothstep(6.0, STREAM_REACH, to_stream)),
	}


## Moves every layer towards its target. A layer nobody can hear is stopped, not played silently.
func follow(delta: float, targets: Dictionary[StringName, float]) -> void:
	var share: float = 1.0 - exp(-delta / FOLLOW)
	for id: StringName in LAYERS:
		var target: float = targets.get(id, 0.0)
		var gain: float = lerpf(_gains.get(id, 0.0), target, share)
		_gains[id] = gain
		var voice: AudioStreamPlayer = _voices.get(id)
		if gain <= SILENT:
			if voice != null and voice.playing:
				voice.stop()
			continue
		if voice == null:
			voice = _voice(id)
		voice.volume_db = linear_to_db(gain)
		if not voice.playing:
			voice.play(randf() * voice.stream.get_length())


func gain_of(id: StringName) -> float:
	return _gains.get(id, 0.0)


func is_playing(id: StringName) -> bool:
	return _voices.has(id) and _voices[id].playing


func _voice(id: StringName) -> AudioStreamPlayer:
	var stream := load(DIR + "amb_%s.wav" % id) as AudioStreamWAV
	if stream.loop_mode != AudioStreamWAV.LOOP_FORWARD:
		stream.loop_end = roundi(stream.get_length() * stream.mix_rate)
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	var voice := AudioStreamPlayer.new()
	voice.name = String(id).capitalize()
	voice.stream = stream
	voice.bus = BUS
	add_child(voice)
	_voices[id] = voice
	return voice
