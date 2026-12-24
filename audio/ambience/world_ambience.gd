class_name WorldAmbience
extends Node
## Manages looping procedural ambient beds (wind, birds, insects, distant road, stream).
## Keeps levels quiet so the motorcycle engine remains the primary sound, and stays well
## under 0.2 ms per frame by only updating five smoothed bus gains.

const BUS_NAME: StringName = &"Ambience"
const BUS_TRIM_DB: float = -12.0
const MAX_GAIN: float = 0.42 ## keeps ambience clearly beneath the engine mix
const SILENT_GAIN: float = 0.002
const SMOOTH_RATE: float = 3.5

const ROAD_AUDIBLE_M: float = 360.0
const STREAM_AUDIBLE_M: float = 120.0

var _players: Dictionary[StringName, AudioStreamPlayer] = {}
var _gains: Dictionary[StringName, float] = {}


func _ready() -> void:
	_ensure_bus()
	var loops: Dictionary[StringName, AudioStreamWAV] = AmbienceSynth.build_all()
	for id: StringName in loops.keys():
		var player := AudioStreamPlayer.new()
		player.name = "Ambience_%s" % String(id)
		player.stream = loops[id]
		player.bus = BUS_NAME
		player.volume_db = -80.0
		add_child(player)
		_players[id] = player
		_gains[id] = 0.0
		if DisplayServer.get_name() != "headless":
			player.play()


## Computes target linear gains for all five layers. Pure function for easy testing.
## `day_phase`: 0.0 midnight, 0.25 dawn, 0.5 noon, 0.75 dusk, 1.0 midnight.
static func compute_mix(speed_mps: float, altitude_m: float, day_phase: float,
		dist_to_road_m: float, dist_to_stream_m: float) -> Dictionary:
	var p: float = fposmod(day_phase, 1.0)
	var wind_speed: float = smoothstep(2.0, 38.0, absf(speed_mps))
	var wind_alt: float = smoothstep(50.0, 650.0, altitude_m)
	var wind: float = clampf(0.06 + wind_speed * 0.28 + wind_alt * 0.14, 0.0, MAX_GAIN)

	# Birds sing between dawn and dusk; insects take over at dusk and through the night.
	var day_window: float = smoothstep(0.18, 0.29, p) * (1.0 - smoothstep(0.68, 0.79, p))
	var birds: float = clampf(day_window * 0.22, 0.0, MAX_GAIN)
	var insects: float = clampf((1.0 - day_window) * 0.20, 0.0, MAX_GAIN)

	var road: float = 0.0
	if dist_to_road_m >= 0.0 and dist_to_road_m < ROAD_AUDIBLE_M:
		road = clampf((1.0 - smoothstep(20.0, ROAD_AUDIBLE_M, dist_to_road_m)) * 0.18, 0.0, MAX_GAIN)

	var stream: float = 0.0
	if dist_to_stream_m >= 0.0 and dist_to_stream_m < STREAM_AUDIBLE_M:
		stream = clampf((1.0 - smoothstep(6.0, STREAM_AUDIBLE_M, dist_to_stream_m)) * 0.28, 0.0, MAX_GAIN)

	return {
		&"wind": wind,
		&"birds": birds,
		&"insects": insects,
		&"road": road,
		&"stream": stream,
	}


func update_ambience(dt: float, speed_mps: float, altitude_m: float, day_phase: float,
		dist_to_road_m: float, dist_to_stream_m: float) -> void:
	var targets: Dictionary = compute_mix(speed_mps, altitude_m, day_phase, dist_to_road_m, dist_to_stream_m)
	var alpha: float = clampf(1.0 - exp(-SMOOTH_RATE * maxf(dt, 0.0)), 0.0, 1.0)
	for id: StringName in targets.keys():
		var current: float = float(_gains.get(id, 0.0))
		var next: float = lerpf(current, float(targets[id]), alpha)
		_gains[id] = next
		var player: AudioStreamPlayer = _players.get(id, null)
		if player != null:
			player.volume_db = -80.0 if next <= SILENT_GAIN else linear_to_db(next)
			if id == &"wind":
				player.pitch_scale = lerpf(0.85, 1.38, smoothstep(0.0, 40.0, absf(speed_mps)))


func current_gains() -> Dictionary:
	return _gains.duplicate()


func stream_count() -> int:
	return _players.size()


static func _ensure_bus() -> void:
	if AudioServer.get_bus_index(BUS_NAME) >= 0:
		return
	var idx: int = AudioServer.bus_count
	AudioServer.add_bus(idx)
	AudioServer.set_bus_name(idx, BUS_NAME)
	AudioServer.set_bus_volume_db(idx, BUS_TRIM_DB)
	AudioServer.set_bus_send(idx, &"Master")
