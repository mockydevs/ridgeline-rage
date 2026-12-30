class_name CarLamps
extends Node3D
## The switches and the real light of the player's car: indicators that blink and cancel themselves,
## hazards, high beam, one headlamp light for both lamps and one small one at the tail for the brake
## and reversing lamps. A child of the Car; the CarView shows what it says on the model.

const CANCEL_TURNED: float = 0.07 ## rad of front wheel into the turn that counts as taking it
const CANCEL_STRAIGHT: float = 0.02
const FLASH_SECONDS: float = 0.35
const ENERGY: float = 1.3 ## of the bike's headlamp, for two lamps
## Per model: where the headlamps and the tail are, in the car's space.
const NOSE: Dictionary = {&"saloon_new": Vector3(0.0, 0.69, -2.4), &"pickup_new": Vector3(0.0, 1.04, -2.66)}
const TAIL: Dictionary = {&"saloon_new": Vector3(0.0, 0.92, 2.5), &"pickup_new": Vector3(0.0, 0.95, 2.9)}

var indicator: int = 0 ## -1 left, +1 right
var hazards: bool = false
var high_beam: bool = false
var blinks: int = 0 ## times the indicators have come on
var spot: SpotLight3D
var glow: OmniLight3D

var _car: Car
var _view: CarView
var _clock: float = 0.0
var _lit: bool = false
var _turned: bool = false
var _flash_left: float = 0.0
var _click: AudioStreamPlayer
var _tick_sound: AudioStreamWAV
var _tock_sound: AudioStreamWAV


func setup(car: Car, view: CarView) -> void:
	_car = car
	_view = view
	_view.headlamps = true
	spot = SpotLight3D.new()
	spot.name = "Headlamp"
	spot.light_color = Color(1.0, 0.95, 0.84)
	spot.spot_attenuation = 0.75
	spot.light_specular = 0.35
	spot.spot_angle = BikeLights.BEAM_ANGLE
	spot.spot_angle_attenuation = 0.05
	# The pattern needs shadows on. The lamp is ahead of all the bodywork, so the car is never lit.
	spot.shadow_enabled = true
	spot.shadow_bias = 0.08
	spot.shadow_blur = 2.0
	spot.position = NOSE.get(car.spec.model, Vector3(0.0, 0.8, -car.spec.length * 0.5 - 0.1))
	spot.visible = false
	add_child(spot)
	glow = OmniLight3D.new()
	glow.name = "TailGlow"
	glow.omni_range = 3.2
	glow.omni_attenuation = 1.3
	glow.light_specular = 0.2
	glow.position = TAIL.get(car.spec.model, Vector3(0.0, 0.85, car.spec.length * 0.5 + 0.2))
	glow.visible = false
	add_child(glow)
	_click = AudioStreamPlayer.new()
	_click.volume_db = -22.0
	add_child(_click)
	_tick_sound = BikeLights._relay_click(3100.0)
	_tock_sound = BikeLights._relay_click(2300.0)


## side -1 or 1: on, or off again if already on. With the hazards going it ends those.
func press(side: int) -> void:
	if hazards:
		hazards = false
	elif indicator == side:
		indicator = 0
		return
	indicator = side
	_clock = 0.0
	_turned = false


func toggle_hazards() -> void:
	hazards = not hazards
	indicator = 0
	_clock = 0.0


func flash() -> void:
	_flash_left = FLASH_SECONDS


func high_on() -> bool:
	return high_beam or _flash_left > 0.0


## What the dash lamps show.
func left_lit() -> bool:
	return _lit and (hazards or indicator < 0)


func right_lit() -> bool:
	return _lit and (hazards or indicator > 0)


func _physics_process(delta: float) -> void:
	if _car != null:
		step(delta)


func step(delta: float) -> void:
	_flash_left = maxf(_flash_left - delta, 0.0)
	if indicator != 0:
		if _car.steer_angle * indicator > CANCEL_TURNED:
			_turned = true
		elif _turned and absf(_car.steer_angle) < CANCEL_STRAIGHT:
			indicator = 0
	_clock += delta
	var active: bool = hazards or indicator != 0
	var lit: bool = active and fmod(_clock, BikeLights.BLINK_PERIOD) < BikeLights.BLINK_PERIOD * 0.5
	if lit != _lit:
		_lit = lit
		if lit:
			blinks += 1
		if active and _click.is_inside_tree():
			_click.stream = _tick_sound if lit else _tock_sound
			_click.play()
	_view.left = left_lit()
	_view.right = right_lit()
	_light()


func _light() -> void:
	var dark: bool = TimeOfDay.is_dark()
	var high: bool = high_on()
	if _view.equipment != null:
		_view.equipment.light(high)
	var full: float = 1.0 if TimeOfDay.current == TimeOfDay.NIGHT else 0.35
	spot.visible = dark
	if dark:
		spot.spot_range = BikeLights.HIGH_RANGE if high else BikeLights.LOW_RANGE
		spot.light_energy = (BikeLights.HIGH_ENERGY if high else BikeLights.LOW_ENERGY) * full * ENERGY
		if high and _car.spec.equipment[1] != 0:
			spot.light_energy *= 1.18
			spot.spot_range *= 1.12
			spot.light_color = Color("e1f4ff") if _car.spec.equipment[1] == 2 else Color("ffe8b8")
		else:
			spot.light_color = Color(1.0, .95, .84)
		var pattern: ImageTexture = BikeLights.beam_texture(high)
		if spot.light_projector != pattern:
			spot.light_projector = pattern
	var reversing: bool = _car.drivetrain.gear < 0
	glow.visible = dark and (reversing or _car.braking)
	glow.light_color = Color(1.0, 0.95, 0.85) if reversing else Color(1.0, 0.05, 0.03)
	glow.light_energy = (0.5 if reversing else 0.12) * full


func _exit_tree() -> void:
	if _click != null:
		_click.stop()
