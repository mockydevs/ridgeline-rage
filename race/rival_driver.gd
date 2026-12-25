class_name RivalDriver
extends RefCounted
## A computer rider. It reads what the bike is doing and returns the same controls a player has:
## it never pushes, moves or retunes the bike.

const GRAVITY: float = 9.8
const CORRECTION_ACCEL: float = 3.0 ## m/s^2 of turning spent on getting back to the line

var skill: float = 0.5 ## 0..1
var progress: float = -1.0 ## along the line; -1 makes the next step search all of it
var profile: PackedFloat32Array = PackedFloat32Array()
var target_speed: float = 0.0 ## m/s, what the rider is riding to now
var finished: bool = false
var lane: float = 0.0 ## m right of the line this rider means to be, to pass or start beside someone
var speed_limit: float = INF ## m/s, while someone is in the way
var risk: float = 0.5 ## 0..1: errs more often, and towards too fast; 0.5 is neither
var effort: float = 1.0 ## of the speeds aimed for, for a race that helps whoever is behind
var tune: Callable ## given the RacingLine.Limits before the speeds are worked out, for a harder trail

var _input: RiderInput = RiderInput.new()
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _line: RacingLine
var _profiles: Dictionary[RacingLine, PackedFloat32Array] = {}
var _correction: float = 0.0 ## 1/m, the steering correction as the rider has reacted to it
var _mistake_left: float = 0.0
var _mistake_wait: float = 6.0
var _mistake_speed: float = 1.0
var _mistake_offset: float = 0.0
var _wander: float = 0.0
var _last_pitch: float = 0.0
var _leaning: float = 0.0 ## rad, the lean now or a moment ago


func _init(p_skill: float = 0.5, p_seed: int = 1) -> void:
	skill = clampf(p_skill, 0.0, 1.0)
	_rng.seed = p_seed
	_mistake_wait = _rng.randf_range(3.0, 10.0)


## Works out the speeds for this bike on this line. sample() does it by itself when needed.
func prepare(bike: Bike, line: RacingLine) -> void:
	var spec: BikeSpec = bike.spec
	var limits := RacingLine.Limits.new()
	limits.lateral_use = lerpf(0.42, 0.62, skill)
	limits.brake_use = lerpf(0.34, 0.54, skill)
	limits.drive_use = lerpf(0.35, 0.65, skill)
	limits.grip = minf(spec.grip_front, spec.grip_rear)
	limits.surface_grip = spec.surface_grip
	var power: float = 0.0
	var fastest: float = 0.0
	for point: Vector2 in spec.torque_curve:
		var rpm: float = minf(point.x, spec.redline_rpm)
		power = maxf(power, point.y * rpm * TAU / 60.0)
		fastest = maxf(fastest, rpm * TAU / 60.0 * spec.rear_radius / spec.overall_ratios[spec.overall_ratios.size() - 1])
	limits.power_per_kg = power / spec.total_mass() * lerpf(0.6, 0.9, skill)
	limits.drag_per_kg = 0.6 * spec.drag_area / spec.total_mass()
	limits.top_speed = minf(fastest, lerpf(20.0, 29.0, skill))
	limits.landing_speed = lerpf(2.4, 3.4, skill)
	if tune.is_valid():
		tune.call(limits)
	profile = line.speed_profile(limits)
	_profiles[line] = profile
	_line = line


## Call after the bike has been placed somewhere else.
func reset(at_progress: float) -> void:
	progress = at_progress
	_input = RiderInput.new()
	_correction = 0.0
	_leaning = 0.0
	_last_pitch = 0.0


func sample(bike: Bike, line: RacingLine, dt: float) -> RiderInput:
	if _line != line:
		if _profiles.has(line):
			_line = line
			profile = _profiles[line]
		else:
			prepare(bike, line)
	var position: Vector3 = bike.global_position
	var basis_: Basis = bike.global_basis
	var forward: Vector3 = -basis_.z
	var velocity: Vector3 = bike.linear_velocity
	var speed: float = Vector2(velocity.x, velocity.z).length()
	progress = line.nearest(position, progress)
	if not line.closed and progress > line.length - 2.0:
		finished = true
	_make_mistakes(dt)

	var pitch: float = asin(clampf(forward.y, -1.0, 1.0))
	var pitch_rate: float = (pitch - _last_pitch) / maxf(dt, 0.0001)
	_last_pitch = pitch
	if not bike.front_wheel.contact and not bike.rear_wheel.contact and bike.air_time > 0.06:
		return _fly(line, pitch, pitch_rate, speed)
	_steer(bike, line, position, forward, velocity, speed, dt)
	_pedal(bike, line, speed, pitch, dt)
	return _input


## In the air: stay off the controls and put the bike level with where it will come down.
func _fly(line: RacingLine, pitch: float, pitch_rate: float, speed: float) -> RiderInput:
	var landing: float = atan(line.slope_at(progress + speed * 0.35))
	_input.weight = clampf((pitch - landing) * 3.0 + clampf(pitch_rate, -3.0, 3.0) * 0.4, -1.0, 1.0)
	_input.throttle = 0.0
	_input.front_brake = 0.0
	_input.rear_brake = 0.0
	_input.steer = move_toward(_input.steer, 0.0, 0.03)
	return _input


## The turn wanted is the turn the line makes a moment ahead, plus what closes the gap to the line
## in position and direction. The stick asks for lean, so the turn is put as a lean angle.
func _steer(bike: Bike, line: RacingLine, position: Vector3, forward: Vector3, velocity: Vector3,
		speed: float, dt: float) -> void:
	var course: float = atan2(forward.x, -forward.z)
	if speed > 2.0:
		course = atan2(velocity.x, -velocity.z)
	var heading: float = line.heading_at(progress + speed * 0.1)
	var error: float = wrapf(course - heading, -PI, PI)
	var offset: float = line.offset_at(position, progress) - _mistake_offset - lane
	var pace: float = maxf(speed, 4.0)
	var stiffness: float = lerpf(1.1, 1.2, skill)
	var footing: float = clampf(line.grip_at(progress) / 0.85, 0.65, 1.0) ## 1 on hardpack
	stiffness *= footing
	var wanted: float = -2.0 * stiffness / pace * sin(clampf(error, -1.3, 1.3)) \
			- stiffness * stiffness / (pace * pace) * clampf(offset, -3.0, 3.0)
	# Never chase the line harder than a calm rider would.
	var most: float = CORRECTION_ACCEL * footing / (pace * pace)
	wanted = clampf(wanted, -most, most)
	var reaction: float = lerpf(0.14, 0.04, skill)
	_correction += (wanted - _correction) * minf(dt / reaction, 1.0)
	if finished:
		# Stop in a straight line.
		_correction = 0.0
	var bend: float = 0.0 if finished else line.curvature_at(progress + speed * lerpf(0.24, 0.3, skill) + 0.5) + _correction

	var spec: BikeSpec = bike.spec
	var surface: StringName = bike.rear_wheel.surface_id
	var grip: float = line.grip_at(progress) * spec.grip_rear * float(spec.surface_grip.get(surface, 1.0))
	var most_lean: float = minf(atan(grip * Balance.LEAN_GRIP_USE[bike.assist]),
			atan(speed * speed * tan(Balance.MAX_BAR) / spec.wheelbase / GRAVITY))
	var by_lean: float = atan(speed * speed * bend / GRAVITY) / maxf(most_lean, 0.02)
	# Walking pace is steered with the bars, not by leaning.
	var by_bar: float = atan(bend * spec.wheelbase) / Balance.MAX_BAR
	var reach: float = lerpf(0.8, 0.9, skill)
	var stick: float = clampf(lerpf(by_bar, by_lean, smoothstep(2.0, 5.0, speed)), -reach, reach)
	# Flicked from side to side at speed, the bike asks more of the rider's body than there is and
	# falls past the lean wanted, so the faster it goes the more smoothly the stick is moved.
	var rate: float = lerpf(5.0, lerpf(1.7, 2.0, skill), smoothstep(5.0, 16.0, speed))
	# A loose surface is slow to take up a new turn, and leaning ahead of it ends on the floor.
	rate *= lerpf(1.0, footing, smoothstep(5.0, 16.0, speed))
	_input.steer = move_toward(_input.steer, stick, rate * dt)


func _pedal(bike: Bike, line: RacingLine, speed: float, pitch: float, dt: float) -> void:
	var spec: BikeSpec = bike.spec
	var mass: float = spec.total_mass()
	var now: float = line.speed_at(profile, progress + speed * 0.15) * _mistake_speed * effort
	var reach: float = maxf(speed * 0.5, 3.0)
	var ahead: float = line.speed_at(profile, progress + reach) * _mistake_speed * effort
	if finished:
		now = 0.0
		ahead = 0.0
	now = minf(now, speed_limit)
	ahead = minf(ahead, speed_limit)
	target_speed = now
	# What the profile does over the next stretch, plus what corrects the speed now.
	var accel: float = clampf((ahead * ahead - now * now) / (2.0 * reach), -9.0, 5.0) + 1.6 * (now - speed)
	var slope: float = line.slope_at(progress + speed * 0.1)
	var grip: float = line.grip_at(progress) * spec.grip_rear
	# Flicking from one side to the other passes through upright with the tyres still busy.
	_leaning = maxf(absf(bike.lean_angle()), _leaning - 0.3 * dt)
	var lean: float = _leaning
	var force: float = mass * (accel + GRAVITY * sin(atan(slope))) + 0.6 * spec.drag_area * speed * speed \
			+ 0.03 * mass * GRAVITY

	var throttle: float = 0.0
	var front: float = 0.0
	var rear: float = 0.0
	var gearing: float = spec.overall_ratios[bike.drivetrain.gear - 1] / spec.rear_radius
	var most: float = _torque(spec, bike.drivetrain.rpm) * gearing
	# What the closed throttle already holds back.
	var engine: float = spec.engine_brake_torque * clampf(bike.drivetrain.rpm / spec.redline_rpm, 0.0, 1.0) * gearing
	# Leaned over on a loose surface the back tyre has no grip to spare for that: hold the throttle
	# open enough to cancel it, and leave the slowing to the brakes.
	var held: float = smoothstep(0.04, 0.16, lean) if grip < 0.75 and not finished else 0.0
	force += engine
	var engine_hold: float = engine / maxf(most + engine, 1.0)
	if force > 0.0 and not finished:
		throttle = clampf(force / maxf(most + engine, 1.0), 0.0, 1.0)
		# A touch of throttle only, while still leaned far over on a slippery surface.
		throttle *= 1.0 - 0.45 * smoothstep(0.35, 0.65, lean)
	elif accel < -0.5 or finished or held > 0.0:
		var wanted: float = maxf(-force, 0.0) + engine * held if not finished else mass * 2.0
		engine *= 1.0 - held
		# Each tyre is braked by what is on it now, as a rider feels through the levers. Leaned over,
		# the grip is wanted for turning, and the back one also carries the engine's braking.
		var turning: float = 1.0 - 0.5 * smoothstep(0.08, 0.4, lean)
		var rear_most: float = maxf(bike.rear_wheel.load * grip * 0.65 * turning - engine, 0.0)
		var front_most: float = bike.front_wheel.load * grip * 0.8 * turning * turning
		var rear_share: float = 0.35
		# On a loose descent the back brake does the work and the front only helps.
		if slope < -0.07 and grip < 0.75:
			rear_share = 1.0
		var back: float = minf(wanted * rear_share, rear_most)
		var forth: float = minf(wanted - back, front_most)
		back = minf(wanted - forth, rear_most)
		front = clampf(forth / (spec.front_brake_torque / spec.front_radius), 0.0, 1.0)
		rear = clampf(back / (spec.rear_brake_torque / spec.rear_radius), 0.0, 1.0)

	throttle = maxf(throttle, held * engine_hold)
	var feet: float = lerpf(2.5, 5.0, skill) * dt ## how fast the controls are worked
	_input.throttle = move_toward(_input.throttle, throttle, feet if throttle > _input.throttle else 4.0 * feet)
	_input.front_brake = move_toward(_input.front_brake, front, 1.5 * feet)
	_input.rear_brake = move_toward(_input.rear_brake, rear, 2.0 * feet)

	# Back on descents and under braking, forward up climbs.
	var weight: float = clampf((slope - 0.06) * 5.0, 0.0, 0.8) + clampf((slope + 0.08) * 6.0, -0.9, 0.0)
	weight -= 0.5 * clampf(_input.front_brake + 0.5 * _input.rear_brake, 0.0, 1.0)
	weight += 0.3 * _input.throttle * smoothstep(0.02, 0.2, pitch)
	_input.weight = move_toward(_input.weight, clampf(weight, -1.0, 1.0), 3.0 * dt)


## Now and then a lesser rider carries too much speed, dawdles or drifts off the line a little.
func _make_mistakes(dt: float) -> void:
	_mistake_wait -= dt
	if _mistake_wait <= 0.0:
		_mistake_wait = _rng.randf_range(5.0, 12.0) * lerpf(1.0, 3.0, skill) * (1.0 - 0.9 * (risk - 0.5))
		_mistake_left = _rng.randf_range(0.6, 1.6)
		var size: float = 1.0 - skill
		_wander = _rng.randf_range(-0.9, 0.9) * size
		_mistake_speed = 1.0 + _rng.randf_range(-0.16, 0.08) * size
		if risk > 0.5:
			_mistake_speed += _rng.randf() * (risk - 0.5) * 0.25
	_mistake_left -= dt
	if _mistake_left <= 0.0:
		_mistake_speed = 1.0
		_wander = 0.0
	_mistake_offset = move_toward(_mistake_offset, _wander, 0.8 * dt)


static func _torque(spec: BikeSpec, rpm: float) -> float:
	var curve: PackedVector2Array = spec.torque_curve
	if curve.is_empty():
		return 0.0
	if curve.size() == 1 or rpm <= curve[0].x:
		return curve[0].y
	for i: int in range(1, curve.size()):
		if rpm <= curve[i].x:
			var span: float = curve[i].x - curve[i - 1].x
			if absf(span) < 0.0001:
				return curve[i].y
			return remap(rpm, curve[i - 1].x, curve[i].x, curve[i - 1].y, curve[i].y)
	return curve[curve.size() - 1].y


## Other luck: when and how this rider errs.
func set_seed(p_seed: int) -> void:
	_rng.seed = p_seed
	_mistake_wait = _rng.randf_range(3.0, 10.0)
