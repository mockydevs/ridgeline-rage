class_name OffBike
extends Node3D
## The player off the motorbike of a free ride: gets off where it stands, walks about in the riding kit and
## gets on again. The bike leans on its side stand meanwhile.

const STILL: float = 0.6 ## m/s, slower than which one can get off
const REACH: float = 4.0 ## m from the bike at which one can get on
const LEVEL: float = 0.95 ## the ground's normal, least y: a stand does not hold on a slope
const CONTROLS: String = "W A S D: walk   Shift / A: run   Mouse / right stick: look round   F / LB: get on   Backspace / Back: back to the bike   Esc / Start: pause"

var active: bool = false ## from the moment the player starts to get off until they sit again
var foot: FootMode
var boarding: BikeBoarding ## while the player gets on or off
var walk: WalkTo ## while the player walks to the bike by themself

var _ride: RideSession
var _climber: BikeBoarding
var _stand: SideStand
var _ground: Transform3D ## level, under the bike, facing with it
var _upright: Transform3D ## the bike with somebody on it, in the world
var _was: Transform3D ## where the bike was when the player began to get off
var _steer: float = 0.0
var _held: bool = false ## the key that also blocks blows
var _controls: String


func _init(ride: RideSession) -> void:
	_ride = ride
	name = "OffBike"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


## Whether the player has just asked to get off, and may.
func asked(input: RiderInput) -> bool:
	var pressed: bool = input.block and not _held
	_held = input.block
	return pressed and can_ask()


## Standing still on both wheels, in a free ride.
func can_ask() -> bool:
	var bike: Bike = _ride.bike
	return _ride.race == null and _ride.crash_stage == RideSession.Crash.NONE and not bike.is_crashed and _ride._rider is RiderFigure \
			and bike.linear_velocity.length() < STILL and bike.front_wheel.contact and bike.rear_wheel.contact


## Off the bike. False when there is no room beside it or the ground is too steep for the stand.
func step_off() -> bool:
	if active or not can_ask():
		return false
	var bike: Bike = _ride.bike
	var stand: Transform3D = _ride._ground_pose(bike.global_position, -bike.global_basis.z)
	if stand.basis.y.y < LEVEL:
		_ride._flash("Too steep to park here")
		return false
	_prepare()
	_level(stand)
	if not foot.room_at(_beside(), _ground.origin.y, [bike.get_rid(), foot.walker.get_rid()]):
		_ride._flash("No room to get off here")
		return false
	_put_by(stand)
	foot.traffic = _ride._traffic
	foot.begin(_beside(), _ground.basis * (Basis(Vector3.UP, BikeBoarding.FACES) * Vector3.FORWARD), _ride._camera)
	_begin(false)
	hold_mouse()
	return true


## The bike on its stand where it is, with nobody on it and nobody climbing off: the player is elsewhere.
func leave_standing() -> void:
	if active:
		return
	var bike: Bike = _ride.bike
	var stand: Transform3D = _ride._ground_pose(bike.global_position, -bike.global_basis.z)
	_prepare()
	_level(stand)
	_put_by(stand)
	_ride._rider.visible = false
	if "engine_off" in _ride._audio:
		_ride._audio.set("engine_off", true)
	place_bike()


## Somebody who was elsewhere is here on foot now and walks to the bike to get on.
func come(at: Vector3, face: Vector3) -> void:
	foot.traffic = _ride._traffic
	foot.begin(at, face, _ride._camera)
	walk = WalkTo.new(foot, BikeBoarding.STANDS, BikeBoarding.FACES, Vector2(0.75, 2.1))
	hold_mouse()


func _level(stand: Transform3D) -> void:
	var flat: Vector3 = Vector3(stand.basis.z.x, 0.0, stand.basis.z.z).normalized()
	_ground = Transform3D(Basis(Vector3.UP.cross(flat), Vector3.UP, flat), stand.origin)


## The session's own view and words go, and the bike no longer moves by itself.
func _put_by(stand: Transform3D) -> void:
	var bike: Bike = _ride.bike
	_was = bike.global_transform
	bike.freeze = true
	bike.reset_to(stand)
	_upright = bike.global_transform
	bike.global_transform = _was
	bike.set_rider_collision(false)
	_steer = _ride._pose_current[0]
	active = true
	_put_stand()
	_ride._hud.visible = false
	_controls = _ride._controls.text
	_ride._controls.text = CONTROLS
	_ride._camera.target = null
	_ride._camera.fov = ChaseCamera.FOV_REST


## One physics step while off the bike.
func step(delta: float) -> void:
	foot.step(delta)
	if _ride.shooting != null:
		_ride.shooting.step(delta, foot if boarding == null and walk == null else null)
	if boarding != null:
		if boarding.step(delta) or foot.input.act:
			_finish()
		return
	var away: float = _away(foot.walker.global_position)
	_ride._hint.text = "F: get on"
	_ride._hint.visible = away < REACH and walk == null
	if walk != null:
		match walk.step(delta, _ground):
			WalkTo.State.THERE:
				_begin(true)
			WalkTo.State.STOPPED:
				walk = null
			WalkTo.State.LATE:
				back_on()
	elif foot.input.act and away < REACH:
		walk = WalkTo.new(foot, BikeBoarding.STANDS, BikeBoarding.FACES, Vector2(0.75, 2.1))
	elif foot.input.reset:
		foot.walker.place(_beside(), -_ground.basis.z)


## Once a frame, in place of what the session does with a ridden bike.
func follow(delta: float) -> void:
	place_bike()
	if boarding != null:
		_ride._rider.call(&"update_pose", delta)
	foot.follow(delta)
	if _ride.shooting != null:
		_ride.shooting.follow(delta)


## Leans the bike and its parts as they are now.
func place_bike() -> void:
	var bike: Bike = _ride.bike
	var leans: float = BikeBoarding.leaning(boarding.time) if boarding != null else 1.0
	var up: float = boarding.rise() if boarding != null else BikeBoarding.RISES
	_stand.out = BikeBoarding.stand_out(boarding.time) if boarding != null else 1.0
	var to: Transform3D = _ground * BikeBoarding.leant(_ground.affine_inverse() * _upright, leans, up)
	# Ridden, it stood a little differently.
	if boarding != null and not boarding.inwards:
		to = to.interpolate_with(_was, smoothstep(BikeBoarding.LASTS - 0.3, BikeBoarding.LASTS, boarding.time))
	bike.global_transform = to
	_ride._visual.global_transform = to
	_ride._visual.pose(lerpf(_steer if boarding != null and not boarding.inwards else 0.0, BikeBoarding.BARS, leans),
			bike.front_wheel.compression - up, bike.rear_wheel.compression - up, bike.front_wheel.spin_angle, bike.rear_wheel.spin_angle)


## In the saddle at once, from wherever the player is.
func back_on() -> void:
	if not active:
		return
	var from: Transform3D = _ride._camera.global_transform
	_stop_climbing()
	walk = null
	active = false
	foot.end()
	foot.safe = false
	_stand.out = 0.0
	_ride._rider.visible = true
	_ride._hud.visible = true
	_ride._hint.visible = false
	_ride._controls.text = _controls
	_ride.player_input.forget_presses()
	_ride.take_bike_back(_ride._ground_pose(_ground.origin, -_ground.basis.z), from)
	hold_mouse()


## Before another bike or another rider comes.
func drop() -> void:
	back_on()
	_stand = null
	if foot != null:
		foot.queue_free()
		foot = null
		_climber.person.queue_free()
		_climber = null


func _prepare() -> void:
	if foot != null:
		return
	var figure: RiderFigure = _ride._rider
	foot = FootMode.new()
	add_child(foot)
	foot.setup(_ride.map, null, "man", figure.look)
	var person := Person.new()
	add_child(person)
	person.setup_rider(figure.look)
	person.visible = false
	person.set_process(false)
	_climber = BikeBoarding.new()
	_climber.setup(person)


func _put_stand() -> void:
	_stand = _ride._visual.stand
	_stand.prop(-(_ground.affine_inverse() * _upright).origin.y)


func _begin(inwards: bool) -> void:
	walk = null
	_ride._hint.visible = false
	foot.safe = true
	foot.walker.held = true
	foot.walker.visible = false
	var figure: RiderFigure = _ride._rider
	boarding = _climber
	place_bike()
	if inwards:
		figure.on_respawn()
		_ride.bike.set_rider_collision(false)
		if "engine_off" in _ride._audio:
			_ride._audio.set("engine_off", false)
	figure.visible = false
	boarding.begin(_ride._visual, figure, _ground, _upright, _height, inwards, foot.walker.person)


func _finish() -> void:
	foot.input.act = false
	if boarding.inwards:
		back_on()
		return
	_stop_climbing()
	foot.safe = false
	foot.walker.held = false
	foot.walker.visible = true
	if "engine_off" in _ride._audio:
		_ride._audio.set("engine_off", true)


func _stop_climbing() -> void:
	if boarding != null:
		boarding.end()
		boarding = null


func _beside() -> Vector3:
	var at: Vector3 = _ground * BikeBoarding.STANDS
	at.y = _ride.map.height_at(at)
	return at


func _height(at: Vector3) -> float:
	var there: Vector3 = _ground * at
	return _ride.map.height_at(there) - _ground.origin.y


func _away(from: Vector3) -> float:
	if absf(from.y - _ground.origin.y) > 1.6:
		return INF
	var local: Vector3 = _ground.affine_inverse() * from
	return Vector2(maxf(absf(local.x) - 0.35, 0.0), maxf(absf(local.z) - 1.0, 0.0)).length()


func hold_mouse() -> void:
	if DisplayServer.get_name() == "headless" or foot == null or not foot.sampling:
		return
	var held: bool = active and not get_tree().paused
	if held != (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if held else Input.MOUSE_MODE_VISIBLE


func _exit_tree() -> void:
	if active and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
