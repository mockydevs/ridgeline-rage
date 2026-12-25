class_name Rival
extends Node3D
## One computer rider: the bike, its model and rider figure, and the driver that works the controls.
## A fall is ridden out like the player's, when there is a rider figure to do it: thrown, at rest,
## up and back on. The bike is then stood on the racing line beside where it fell.

const STUCK_SPEED: float = 1.0 ## m/s
const STUCK_SECONDS: float = 4.0
const WAIT_SECONDS: float = 30.0 ## the longest a standstill on purpose is put up with
const LOST_DISTANCE: float = 12.0 ## m from the line at which the rider is put back
const REST_AFTER: float = 0.8 ## s before a thrown rider may be judged to have stopped
const REST_BY: float = 5.0
const GIVE_UP: float = 14.0 ## s for the whole of a crash
const DOWN_SECONDS: float = 4.0 ## the longest a bike with no rider figure is left to slide

var bike: Bike
var driver: RivalDriver
var line: RacingLine
var route: RivalRoute ## null when this rider has no line of their own
var occupied: Callable ## (position) -> whether another rider is there; puts this one somewhere else
var detail: int = 0 ## as set_detail
var audio: BikeAudio
var effects: BikeEffects
var crashes: int = 0
var placed_back: int = 0 ## times put on the line without having got there by riding or getting up
var recoveries: int = 0 ## times the rider got up and back on
var time: float = 0.0 ## s of riding, crashes included, until the finish
var driver_usec: int = 0 ## total spent in the driver
var driver_steps: int = 0
var temper: RivalTemper ## when to fight; null rides without fighting
var temper_usec: int = 0 ## total spent deciding, and working the combat controls
var held: bool = false ## waiting for the start: no riding and no clock

var _visual: BikeVisual
var _rider: RiderFigure
var _crash_time: float = -1.0
var _recovering: bool = false
var _slow_time: float = 0.0
var _waiting: float = 0.0
var _stand: Transform3D
var _lying: Transform3D
var _upright: Transform3D


## Call once, after adding to the tree. `shown` false rides bare physics, with no model or figure.
func setup(build: BikeBuild, p_line: RacingLine, skill: float, p_seed: int, shown: bool = true,
		start: float = 0.0) -> void:
	line = p_line
	var spec: BikeSpec = build.effective_spec()
	bike = Bike.new()
	bike.name = "Bike"
	bike.setup(spec)
	bike.ground = line.ground
	add_child(bike)
	if shown:
		_visual = BikeVisual.new()
		_visual.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		_visual.top_level = true # smoothed by hand, and only once: see RideSession
		bike.add_child(_visual)
		_visual.build(spec, build.effective_look())
		_visual.prepare_details()
		_rider = RiderFigure.new()
		add_child(_rider)
		_rider.setup(bike, _visual)
		_rider.recovered.connect(_on_recovered)
	driver = RivalDriver.new(skill, p_seed)
	driver.prepare(bike, line)
	place(start)


## Stands the bike upright on the line at a progress, at rest.
func place(at: float, side: float = 0.0) -> void:
	_recovering = false
	bike.freeze = false
	bike.reset_to(_pose_on_line(at, side))
	driver.reset(at)
	driver.lane = side
	_crash_time = -1.0
	_slow_time = 0.0
	if _rider != null:
		_rider.on_respawn()
	if effects != null:
		effects.clear()


## Stood back on the line by the race, after being stuck, lost or down too long.
func _put_back() -> void:
	var spot: Vector2 = _clear_spot(driver.progress)
	place(spot.x, spot.y)


## Where to stand near a progress: x the progress, y the metres right of the line. Never on top of
## another rider.
func _clear_spot(at: float) -> Vector2:
	if occupied.is_valid():
		for back: float in [0.0, 3.0, 6.0, 9.0, 12.0]:
			for side: float in [0.0, -1.0, 1.0]:
				var spot := Vector2(maxf(at - back, 0.0), side)
				if not occupied.call(_pose_on_line(spot.x, spot.y).origin):
					return spot
	return Vector2(at, 0.0)


## Sound and ground effects, as the player has.
func add_extras(ground: Object, look: BikeLook) -> void:
	audio = BikeAudio.new()
	add_child(audio)
	audio.setup(bike, look)
	audio.set_detail(BikeAudio.Detail.LOW)
	effects = BikeEffects.new()
	add_child(effects)
	effects.setup(bike, ground, look)
	effects.set_detail(BikeEffects.Detail.LOW)


## Cheaper looks and sound further off: 0 close, 1 near, 2 far (figure posed 30 times a second),
## 3 distant (silent, no dust), 4 too far to see. How the bike is ridden never changes.
func set_detail(level: int) -> void:
	level = clampi(level, 0, 4)
	if level == detail:
		return
	detail = level
	if _visual != null:
		_visual.set_detail(mini(level, 2))
		_visual.visible = level < 4
		# Without the small motions they are not missed; further off the figure is posed less often.
		_rider.set_detail(1 if level < 2 else 2)
		_rider.visible = level < 4
	if audio != null:
		audio.set_detail(BikeAudio.Detail.LOW if level < 3 else BikeAudio.Detail.OFF)
		audio.set_process(level < 3)
	if effects != null:
		effects.set_detail(BikeEffects.Detail.LOW if level < 3 else BikeEffects.Detail.OFF)


## Metres of trail, whichever line this rider takes.
func main_progress() -> float:
	var at: float = maxf(driver.progress, 0.0)
	return at if route == null else route.main_at(at)


## Where the rider is when off the bike, or null.
func foot_position() -> Variant:
	return _rider.get_ragdoll_position() if _rider != null and is_down() else null


## The rider figure, or null when riding bare physics.
func figure() -> RiderFigure:
	return _rider


## Colours of the rider figure, as PlayerProfile.rider. Nothing to do without a figure.
func dress(colours: Dictionary) -> void:
	if _rider != null:
		_rider.set_appearance(colours)


func is_down() -> bool:
	return bike.is_crashed or _recovering


func _physics_process(delta: float) -> void:
	if bike == null or held:
		return
	if driver.finished:
		# The race is over: whatever happens now is not part of the score.
		if not is_down():
			bike.input = driver.sample(bike, line, delta)
			_clear_fighting()
		return
	time += delta
	if is_down():
		if temper != null:
			temper.drop()
		_fallen(delta)
		return
	var started: int = Time.get_ticks_usec()
	bike.input = driver.sample(bike, line, delta)
	driver_usec += Time.get_ticks_usec() - started
	_fight(delta)
	driver_steps += 1
	# Waiting for something that will move, such as a lorry on a crossing, is not being stuck.
	_waiting = _waiting + delta if driver.speed_limit < STUCK_SPEED else 0.0
	var waits: bool = _waiting > 0.0 and _waiting < WAIT_SECONDS
	_slow_time = _slow_time + delta if bike.linear_velocity.length() < STUCK_SPEED and not waits else 0.0
	var away: float = absf(line.offset_at(bike.global_position, driver.progress))
	if _slow_time > STUCK_SECONDS or away > LOST_DISTANCE or bike.global_position.y < \
			line.point_at(driver.progress).y - LOST_DISTANCE:
		placed_back += 1
		_put_back()


## The combat controls are asked for afresh each step, on top of the riding.
func _fight(delta: float) -> void:
	_clear_fighting()
	if temper == null:
		return
	var started: int = Time.get_ticks_usec()
	temper.act(bike.input, delta)
	temper_usec += Time.get_ticks_usec() - started


func _clear_fighting() -> void:
	bike.input.attack = RiderInput.Attack.NONE
	bike.input.attack_side = 0
	bike.input.block = false


func _fallen(delta: float) -> void:
	if _crash_time < 0.0:
		_crash_time = 0.0
		crashes += 1
		if _rider != null:
			_rider.on_crash()
		return
	_crash_time += delta
	# Keep up with a sliding bike, so it is put back beside where it came to rest.
	if not _recovering:
		driver.progress = line.nearest(bike.global_position, driver.progress)
	if _rider == null:
		if _crash_time > 0.5 and (bike.linear_velocity.length() < 0.5 or _crash_time > DOWN_SECONDS):
			placed_back += 1
			_put_back()
	elif _crash_time > GIVE_UP:
		placed_back += 1
		_put_back()
	elif not _recovering and _crash_time > REST_AFTER:
		if (_rider.is_at_rest() and bike.linear_velocity.length() < 0.8) or _crash_time > REST_BY:
			_get_up()


## Sends the rider to the bike, to be heaved upright on to the line.
func _get_up() -> void:
	var spot: Vector2 = _clear_spot(driver.progress)
	driver.progress = spot.x
	driver.lane = spot.y
	_stand = _pose_on_line(spot.x, spot.y)
	_lying = bike.global_transform
	bike.freeze = true
	bike.reset_to(_stand)
	_upright = bike.global_transform
	bike.is_crashed = true
	bike.global_transform = _lying
	_recovering = true
	_rider.recover_to_bike(_upright)


func _on_recovered() -> void:
	if not _recovering:
		return
	_recovering = false
	recoveries += 1
	bike.freeze = false
	bike.reset_to(_stand)
	driver.reset(driver.progress)
	_crash_time = -1.0
	_slow_time = 0.0


func _pose_on_line(at: float, side: float = 0.0) -> Transform3D:
	var point: Vector3 = line.point_at(at)
	if side != 0.0:
		var way: Vector3 = line.direction_at(at)
		point += Vector3(-way.z, 0.0, way.x) * side
		point.y = line.ground.call(&"height_at", point)
	var up: Vector3 = line.ground.call(&"normal_at", point)
	var ahead: Vector3 = line.direction_at(at)
	var nose: Vector3 = (ahead - up * ahead.dot(up)).normalized()
	return Transform3D(Basis(nose.cross(up), up, -nose), point)


func _process(delta: float) -> void:
	if _visual == null:
		return
	if _recovering:
		# The bike is held, and lifted as far as the rider has heaved it.
		bike.global_transform = _lying.interpolate_with(_upright, _rider.get_bike_lift())
		_visual.global_transform = bike.global_transform
	else:
		_visual.global_transform = bike.get_global_transform_interpolated()
		_visual.pose(bike.balance.steer_angle, bike.front_wheel.compression, bike.rear_wheel.compression,
				bike.front_wheel.spin_angle, bike.rear_wheel.spin_angle)
	_rider.update_pose(delta)
