class_name WeatherCycle
extends Node
## Lightweight tropical weather & atmosphere controller for Kenyan regions.
## Smoothly drifts between CLEAR, MIST, OVERCAST, SHOWER, and CLEARING and pushes wet/dust
## values to SurfaceWeather and WeatherAudio only when they change measurably.

signal state_changed(state: State)

enum State { CLEAR, MIST, OVERCAST, SHOWER, CLEARING }

## Regional climate profiles: [mist_chance, shower_chance, dry_dust, min_dwell_s, max_dwell_s]
const PROFILES: Dictionary = {
	&"rift": {"mist": 0.28, "shower": 0.14, "dust": 0.34, "min_s": 55.0, "max_s": 140.0},
	&"tea": {"mist": 0.38, "shower": 0.34, "dust": 0.14, "min_s": 45.0, "max_s": 120.0},
	&"lake": {"mist": 0.22, "shower": 0.24, "dust": 0.18, "min_s": 50.0, "max_s": 130.0},
	&"coast": {"mist": 0.10, "shower": 0.20, "dust": 0.12, "min_s": 60.0, "max_s": 150.0},
}
const TARGETS: Dictionary = {
	State.CLEAR: {"rain": 0.0, "mist": 0.04, "cloud": 0.12, "wet_factor": 0.0},
	State.MIST: {"rain": 0.0, "mist": 0.68, "cloud": 0.42, "wet_factor": 0.20},
	State.OVERCAST: {"rain": 0.05, "mist": 0.24, "cloud": 0.78, "wet_factor": 0.25},
	State.SHOWER: {"rain": 0.85, "mist": 0.42, "cloud": 0.94, "wet_factor": 1.0},
	State.CLEARING: {"rain": 0.12, "mist": 0.28, "cloud": 0.45, "wet_factor": 0.55},
}
const BLEND_RATE: float = 0.08 ## per second (~12 s smooth shift)
const EPS: float = 0.01

var region: StringName = &"rift"
var state: State = State.CLEAR
var rain: float = 0.0
var mist: float = 0.04
var cloud: float = 0.12
var dust: float = 0.34
var under_roof: float = 0.0
var lake_near: float = 0.0
var weather_audio: WeatherAudio
var auto_advance: bool = true

var _rng := RandomNumberGenerator.new()
var _left: float = 90.0
var _sent_rain: float = -1.0
var _sent_dust: float = -1.0
var _sent_around: Vector3 = Vector3.INF ## rain, roof and lake as last told to the sounds


func _init(p_region: StringName = &"rift", p_seed: int = 1) -> void:
	_rng.seed = p_seed
	set_region(p_region)


func set_region(p_region: StringName) -> void:
	region = p_region if PROFILES.has(p_region) else &"rift"
	var p: Dictionary = PROFILES[region]
	dust = float(p["dust"])
	_left = _rng.randf_range(float(p["min_s"]), float(p["max_s"]))
	_push(true)


func force_state(next: State, dwell_seconds: float = 60.0) -> void:
	state = next
	_left = maxf(dwell_seconds, 1.0)
	state_changed.emit(state)


func _process(delta: float) -> void:
	if auto_advance:
		step(delta)


func step(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	var dt: float = minf(delta, 5.0)
	_left -= dt
	if _left <= 0.0:
		_advance_state()
	var tgt: Dictionary = TARGETS[state]
	var prof: Dictionary = PROFILES[region]
	var t: float = 1.0 - exp(-BLEND_RATE * dt)
	rain = lerpf(rain, float(tgt["rain"]), t)
	mist = lerpf(mist, float(tgt["mist"]), t)
	cloud = lerpf(cloud, float(tgt["cloud"]), t)
	var target_dust: float = float(prof["dust"]) * (1.0 - 0.85 * float(tgt["wet_factor"]))
	dust = lerpf(dust, target_dust, t)
	_push(false)


func _advance_state() -> void:
	var p: Dictionary = PROFILES[region]
	var next: State
	match state:
		State.CLEAR:
			var roll: float = _rng.randf()
			if roll < float(p["mist"]):
				next = State.MIST
			elif roll < float(p["mist"]) + float(p["shower"]):
				next = State.OVERCAST
			else:
				next = State.CLEAR
		State.MIST:
			next = State.OVERCAST if _rng.randf() < float(p["shower"]) else State.CLEAR
		State.OVERCAST:
			next = State.SHOWER if _rng.randf() < 0.72 else State.CLEARING
		State.SHOWER:
			next = State.CLEARING
		_:
			next = State.CLEAR
	force_state(next, _rng.randf_range(float(p["min_s"]), float(p["max_s"])))


func _push(force: bool) -> void:
	if force or absf(rain - _sent_rain) >= EPS:
		SurfaceWeather.set_rain(rain)
		_sent_rain = rain
	var around := Vector3(rain, under_roof, lake_near)
	if force or around.distance_to(_sent_around) >= EPS:
		_sent_around = around
		if weather_audio != null and is_instance_valid(weather_audio):
			weather_audio.set_conditions(rain, under_roof, lake_near)
	if force or absf(dust - _sent_dust) >= EPS:
		SurfaceWeather.set_dust(dust)
		_sent_dust = dust
