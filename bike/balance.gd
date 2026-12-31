class_name Balance
extends RefCounted
## The rider's reflexes: which lean the stick asks for, how to steer to suit the lean,
## and the limited body torques that keep a two-wheeler upright.

const GRAVITY: float = 9.8
const MAX_BAR: float = 0.6 ## rad of steering at full lock
const YAW_FEEDBACK: float = 3.0

# Per assist level: ARCADE, STANDARD, SIMULATION.
const REFERENCE_RATE: Array[float] = [9.0, 9.0, 7.5] ## rad/s, how quickly the rider commits to a new lean
const TRACK_RATE: Array[float] = [14.0, 14.0, 12.0] ## rad/s, how hard the lean is held to that
const COUNTERSTEER: Array[float] = [0.032, 0.032, 0.015]
## m/s over which the bars begin to turn less the faster the bike goes; without it a bike swaps ends at speed.
const STEER_LIMITED: Array[Vector2] = [Vector2(-1.0, 0.0), Vector2(-1.0, 0.0), Vector2(20.0, 28.0)]
const LEAN_GRIP_USE: Array[float] = [0.92, 0.88, 1.0] ## share of grip the full stick asks for
const ROLL_LIMIT: Array[float] = [1100.0, 800.0, 600.0] ## N m
const YAW_DAMPING: Array[float] = [3.0, 1.2, 0.0] ## 1/s
const AIR_PITCH_LEVEL: Array[float] = [16.0, 8.0, 0.0] ## 1/s^2
const AIR_ROLL_LEVEL: Array[float] = [14.0, 6.0, 0.0]
const AIR_LIMIT: Array[float] = [340.0, 240.0, 0.0] ## N m of self-levelling
const PITCH_DAMPING: Array[float] = [5.0, 3.5, 0.0] ## 1/s, the rider absorbing on the pegs
const PITCH_DAMPING_LIMIT: Array[float] = [500.0, 350.0, 0.0] ## N m

const AIR_WEIGHT_TORQUE: float = 130.0 ## N m a rider can put into pitch
const AIR_PITCH_RATE_MAX: float = 2.5

# Help against falling, per assist level: ARCADE, STANDARD, SIMULATION. SIMULATION has none.
const SLIDE_EASE: Array[float] = [0.85, 0.7, 0.0] ## how far the wanted lean gives way in a slide
const SLIDE_STEER: Array[float] = [1.0, 0.85, 0.0] ## how far the bars follow the slide
## Share of the rear tyre's sideways drift the bars make up for, as trail lets a front wheel do.
const SELF_ALIGN: Array[float] = [1.0, 1.0, 0.0]
## A corner held steadily is the rider's own; only a sudden step-out, or one far past it, is met.
const ALIGN_FROM: float = 0.3 ## peaks of rear slip beyond the usual that are left alone
const ALIGN_USUAL: float = 1.2 ## most peaks of rear slip that can ever count as usual
const ALIGN_SETTLES: float = 1.0 ## s for a held slip to become usual
const ALIGN_STRAIGHT: float = deg_to_rad(2.0) ## lean asked for up to which the bike goes straight on
const ALIGN_BEND: float = deg_to_rad(10.0)
const ALIGN_MOST: float = 0.3 ## rad of bar at most
const SLIDE_THROTTLE_EASE: Array[float] = [0.75, 0.65, 0.0] ## share of throttle let go
const SLIDE_BRAKE_EASE: Array[float] = [0.95, 0.85, 0.0] ## share of brake let go
const SAVE_TORQUE: Array[float] = [1200.0, 1000.0, 0.0] ## N m a foot or the hips add to ROLL_LIMIT
const SAVE_BUDGET: Array[float] = [3.0, 2.0, 0.0] ## s of saving at full strength
const SAVE_AT_SPEED: Array[float] = [0.45, 0.3, 0.0] ## share of the strength left at speed

## Braking slip in peaks the anti-lock allows once leaned over (1.2 upright), per assist level.
const BRAKE_SLIP_LEANED: Array[float] = [0.2, 0.3, 1.2]
const BRAKE_LEAN_FROM: float = deg_to_rad(5.0)
const BRAKE_LEAN_FULL: float = deg_to_rad(20.0)
const SAVE_SLOW: float = 8.0 ## m/s, full strength below this
const SAVE_FAST: float = 22.0 ## m/s, faded to SAVE_AT_SPEED from here
const SAVE_FROM: float = deg_to_rad(20.0) ## lean at which a save starts
const SAVE_FULL: float = deg_to_rad(40.0)
const SAVE_TOO_FAST: float = 4.5 ## rad/s of falling that no foot is ready for
const SAVE_REFILL: float = 0.5 ## budget seconds per second of riding upright
const SAVE_UPRIGHT: float = deg_to_rad(20.0)
const SHAKEN_WEAKENS: float = 1.0 ## share of the save a fully shaken rider has not got
const SHAKEN_SECONDS: float = 2.5
## Braking takes a tyre's side grip first, so the brakes come off earlier than the lean gives way.
const BRAKE_SLIP_FROM: float = 0.35 ## sideways slip in peaks
const BRAKE_SLIP_FULL: float = 1.1
const SLIP_FROM: float = 0.85 ## sideways slip, in peaks, at which the reflex starts
const SLIP_FULL: float = 1.8
const EXCESS_FROM: float = deg_to_rad(15.0) ## lean beyond what the sideways force holds up
const EXCESS_FULL: float = deg_to_rad(30.0)
const FALLING_FROM: float = deg_to_rad(3.0) ## lean beyond what the rider asked for
const FALLING_FULL: float = deg_to_rad(9.0)
## At speed the path takes a moment to bend. A rider leans in as the turn builds and not ahead of it, or
## there is nothing to hold the bike up and it falls on past the lean that was asked for.
const LEAN_AHEAD: float = deg_to_rad(18.0) ## beyond what the sideways force already holds up
const LEAN_AHEAD_SPEED: Vector2 = Vector2(18.0, 30.0) ## m/s over which it comes in
const LEAST_LEAN: float = 0.15 ## rad still asked for on the worst ground
const LONG_USE_MAX: float = 0.85
const GRIP_RATE: float = 2.0 ## grip units per second, so that a surface edge is not a step

var saving: float = 0.0 ## 0..1, how much of a foot or the hips is holding the bike up
var saving_side: float = 0.0 ## the side it is falling to, -1 left, +1 right
var shaken: float = 0.0 ## 0..1, set by whoever strikes the rider; weakens the save
var slide: float = 0.0 ## 0..1, how hard the rider is catching a slide
var brake_slide: float = 0.0 ## 0..1, how far the rider is off the brakes for a slide
var save_left: float = 0.0 ## s of saving in hand
var drift: float = 0.0 ## rad the front patch moves off the nose, right positive
var drift_window: float = 0.2 ## rad either side of that in which the front tyre still grips
var rear_drift: float = 0.0 ## rad the rear patch has stepped out beyond ordinary cornering
var rear_usual: float = 0.0 ## rad of rear slip the rider has grown used to
var level: int = 0 ## of assistance, as last ridden with
var asked_lean: float = 0.0 ## rad the rider wants, before the bike has got there
var supported_lean: float = 0.0 ## rad, the lean the actual sideways force holds up
var long_use: float = 0.0 ## share of grip that braking or driving has taken
var bank: float = 0.0 ## rad the ground tips across the path, positive falling to the right
var grip_now: float = -1.0
## Share of the grip that the turn asked for leaves to the throttle and the brakes: turning comes first.
var spare: float = 1.0

var lean_target: float = 0.0
var lean_rate_target: float = 0.0
var steer_angle: float = 0.0


func reset(lean: float = 0.0, steer: float = 0.0) -> void:
	lean_target = lean
	lean_rate_target = 0.0
	steer_angle = steer
	saving = 0.0
	saving_side = 0.0
	shaken = 0.0
	slide = 0.0
	brake_slide = 0.0
	save_left = SAVE_BUDGET[0]
	drift = 0.0
	rear_drift = 0.0
	rear_usual = 0.0
	asked_lean = 0.0
	supported_lean = 0.0
	long_use = 0.0
	bank = 0.0
	grip_now = -1.0
	spare = 1.0


## The grip the rider counts on, moved gently from one surface to the next.
func feel_grip(dt: float, grip: float) -> float:
	grip_now = grip if grip_now < 0.0 else move_toward(grip_now, grip, GRIP_RATE * dt)
	return grip_now


## Where the rear patch is going, `out` rad off the nose, right positive; `peak` rad is its grip peak.
## `braking` is how hard, 0 to 1.
func feel_rear(dt: float, out: float, peak: float, braking: float) -> void:
	# Braking on a straight nothing makes a slip usual: the light tail is caught as soon as it creeps out.
	var bend: float = maxf(smoothstep(ALIGN_STRAIGHT, ALIGN_BEND, maxf(absf(lean_target), absf(asked_lean))),
			1.0 - smoothstep(0.1, 0.4, braking))
	var usual: float = ALIGN_USUAL * peak * bend
	rear_usual = clampf(lerpf(rear_usual, out, 1.0 - exp(-dt / ALIGN_SETTLES)), -usual, usual)
	var excess: float = out - rear_usual
	rear_drift = signf(excess) * maxf(absf(excess) - ALIGN_FROM * peak * bend, 0.0)


## What the tyres are doing, for the slide reflex. `sideways_slip` is the worse tyre's slip angle in
## peaks, `sideways_accel` the bike's real acceleration to the right.
func feel_slide(dt: float, lean: float, speed: float, sideways_slip: float, sideways_accel: float) -> void:
	supported_lean = lerpf(supported_lean, atan(sideways_accel / GRAVITY), 1.0 - exp(-dt / 0.15))
	var excess: float = absf(lean) - maxf(supported_lean * signf(lean), 0.0)
	# Ignore low-slip dips during snappy turn-in, but always catch a real fall past 38 deg.
	var excess_gate: float = maxf(smoothstep(0.5, 0.85, sideways_slip),
			smoothstep(deg_to_rad(38.0), deg_to_rad(46.0), absf(lean)))
	var excess_slide: float = smoothstep(EXCESS_FROM, EXCESS_FULL, excess) \
			* smoothstep(deg_to_rad(20.0), deg_to_rad(30.0), absf(lean)) * excess_gate
	# Leaning as far as was asked is no fall.
	excess_slide *= smoothstep(FALLING_FROM, FALLING_FULL, absf(lean) - lean_target * signf(lean))
	var wanted: float = maxf(smoothstep(SLIP_FROM, SLIP_FULL, sideways_slip), excess_slide) \
			* smoothstep(2.0, 5.0, speed)
	slide = move_toward(slide, wanted, (6.0 if wanted > slide else 3.0) * dt)
	var off_brakes: float = maxf(maxf(slide, smoothstep(0.0, 0.3, saving)), smoothstep(BRAKE_SLIP_FROM, BRAKE_SLIP_FULL, sideways_slip)
			* smoothstep(2.0, 5.0, speed))
	brake_slide = move_toward(brake_slide, off_brakes, (10.0 if off_brakes > brake_slide else 2.0) * dt)


## Advances the lean the rider is aiming for. Returns its acceleration.
func update_target(dt: float, stick: float, speed: float, grip: float, assist: int, wheelbase: float) -> float:
	var by_grip: float = atan(grip * LEAN_GRIP_USE[assist])
	var by_speed: float = atan(speed * speed * tan(MAX_BAR) / wheelbase / GRAVITY)
	if assist != Bike.Assist.SIMULATION:
		var turning: float = tan(absf(clampf(stick, -1.0, 1.0)) * minf(by_grip, by_speed)) / grip
		spare = sqrt(maxf(1.0 - turning * turning, 0.0))
		# Braking and driving leave less to corner with, and ground falling away outwards less still.
		by_grip = atan(grip * LEAN_GRIP_USE[assist] * sqrt(1.0 - long_use * long_use))
		by_grip = maxf(by_grip + minf(bank * signf(stick), 0.0), LEAST_LEAN)
	var wanted: float = clampf(stick, -1.0, 1.0) * minf(by_grip, by_speed)
	if assist != Bike.Assist.SIMULATION:
		var built: float = maxf(supported_lean * signf(wanted), 0.0) + LEAN_AHEAD
		if absf(wanted) > built:
			wanted = lerpf(wanted, built * signf(wanted), smoothstep(LEAN_AHEAD_SPEED.x, LEAN_AHEAD_SPEED.y, speed))
	asked_lean = wanted
	level = assist
	shaken = move_toward(shaken, 0.0, dt / SHAKEN_SECONDS)
	if slide > 0.0:
		# The stick still counts: the lean gives way towards what is holding, never all the way.
		var held: float = signf(wanted) * maxf(supported_lean * signf(wanted), 0.0)
		if absf(wanted) > absf(held):
			wanted = lerpf(wanted, held, slide * SLIDE_EASE[assist])
	var rate: float = REFERENCE_RATE[assist]
	var accel: float = rate * rate * (wanted - lean_target) - 2.0 * rate * lean_rate_target
	lean_rate_target += accel * dt
	lean_target += lean_rate_target * dt
	return accel


## Steering angle (right positive) that matches the lean the bike actually has.
## `yaw_rate` is about world up, so it is negative in a right turn.
func update_steer(dt: float, stick: float, speed: float, lean: float, yaw_rate: float, wheelbase: float,
		slide_steer: float = 0.0, align: float = 0.0) -> float:
	var v: float = maxf(speed, 1.5)
	var v2: float = maxf(v * v, 1.0)
	var lean_tan: float = tan(clampf(lean, -1.1, 1.1))
	var wanted_yaw: float = -GRAVITY * lean_tan / v
	# High-speed bikes cannot throw big opposite lock without turning the front tyre into a spin lever.
	var limited: float = smoothstep(STEER_LIMITED[level].x, STEER_LIMITED[level].y, speed)
	var speed_cap: float = clampf(atan(wheelbase * 10.0 / v2) + 0.03, 0.03, 0.15) / maxf(limited, 0.0001)
	var yaw_fix: float = clampf(YAW_FEEDBACK * (yaw_rate - wanted_yaw) * wheelbase / v, -speed_cap, speed_cap)
	# Scale countersteer down with speed so the same bar push does not overload the front tyre.
	var cs: float = COUNTERSTEER[level] * lerpf(1.0, clampf(11.0 / v, 0.45, 1.0), limited)
	var on_ground: float = atan(wheelbase * GRAVITY * lean_tan / v2) \
			+ yaw_fix \
			- cs * lean_rate_target * smoothstep(4.0, 9.0, speed)
	# The steering axis leans with the bike, so the bars must turn further than the track.
	var by_lean: float = atan(tan(clampf(on_ground, -1.0, 1.0)) / maxf(cos(lean), 0.5))
	var by_bar: float = clampf(stick, -1.0, 1.0) * MAX_BAR
	var wanted: float = clampf(lerpf(by_bar, by_lean, smoothstep(2.0, 5.0, speed)), -MAX_BAR, MAX_BAR)
	var safe_bar: float = clampf(atan(wheelbase * 10.0 / v2) + 0.03, 0.03, ALIGN_MOST)
	wanted = clampf(wanted + clampf(rear_drift, -safe_bar, safe_bar) * align * smoothstep(4.0, 9.0, speed),
			-MAX_BAR, MAX_BAR)
	if slide > 0.0:
		# Into the slide: keep the front wheel near where its patch is really going.
		var into: float = clampf(wanted, drift - drift_window, drift + drift_window)
		var cap: float = minf(clampf(atan(wheelbase * 12.0 / v2) + 0.05, 0.05, MAX_BAR) / maxf(limited, 0.0001), MAX_BAR)
		wanted = clampf(lerpf(wanted, into, slide * slide_steer), -cap, cap)
	steer_angle = move_toward(steer_angle, wanted, 4.0 * dt)
	return steer_angle


## Torque about the bike's forward axis (positive rolls right) while a wheel is down.
func roll_torque(lean: float, lean_rate: float, reference_accel: float, lateral_accel: float,
		mass: float, height: float, roll_inertia: float, assist: int, speed: float = 0.0,
		dt: float = 0.0) -> float:
	var about_ground: float = roll_inertia + mass * height * height
	var wanted: float = about_ground * (reference_accel
			+ TRACK_RATE[level] * TRACK_RATE[level] * (lean_target - lean)
			+ 2.0 * TRACK_RATE[level] * (lean_rate_target - lean_rate))
	# Cancel what gravity and cornering already do, so only the error costs effort.
	var unbalanced: float = mass * height * (GRAVITY * sin(lean) - lateral_accel * cos(lean))
	var torque: float = clampf(wanted - unbalanced, -ROLL_LIMIT[assist], ROLL_LIMIT[assist])
	if SAVE_TORQUE[assist] > 0.0:
		torque += _save(dt, wanted - unbalanced - torque, lean, lean_rate, speed, assist)
	return torque


## The extra push of a foot on the ground, given only when the body torques fall short of standing
## the bike up. It tires, so it cannot hold a bike over for ever.
func _save(dt: float, short: float, lean: float, lean_rate: float, speed: float, assist: int) -> float:
	var extra: float = 0.0
	save_left = minf(save_left, SAVE_BUDGET[assist])
	# A fall that starts violently takes the rider by surprise, as a blow does.
	if lean_rate * signf(lean) > SAVE_TOO_FAST:
		shaken = 1.0
	if short * lean < 0.0:
		var strength: float = SAVE_TORQUE[assist] \
				* lerpf(1.0, SAVE_AT_SPEED[assist], smoothstep(SAVE_SLOW, SAVE_FAST, speed)) \
				* (1.0 - SHAKEN_WEAKENS * clampf(shaken, 0.0, 1.0)) * smoothstep(0.0, 0.3, save_left) \
				* smoothstep(SAVE_FROM, SAVE_FULL, absf(lean))
		extra = clampf(short, -strength, strength)
	var used: float = absf(extra) / SAVE_TORQUE[assist]
	save_left = maxf(save_left - used * dt, 0.0)
	if used == 0.0 and absf(lean) < SAVE_UPRIGHT:
		save_left = minf(save_left + SAVE_REFILL * dt, SAVE_BUDGET[assist])
	saving = move_toward(saving, used, 8.0 * dt)
	if used > 0.0:
		saving_side = signf(lean)
	return extra


## Body-space torque while both wheels are off the ground.
## `path_pitch` is the climb angle of the flight path; `rates` is body-space angular velocity.
static func air_torque(weight: float, pitch: float, path_pitch: float, lean: float, rates: Vector3,
		inertia: Vector3, assist: int) -> Vector3:
	var limit: float = AIR_LIMIT[assist]
	var pitch_torque: float = 0.0
	var roll: float = 0.0 # about the forward axis
	var yaw: float = 0.0
	if limit > 0.0:
		var level: float = AIR_PITCH_LEVEL[assist]
		pitch_torque = clampf(inertia.x * (level * (path_pitch - pitch) - 1.4 * sqrt(level) * rates.x), -limit, limit)
		var side: float = AIR_ROLL_LEVEL[assist]
		roll = clampf(inertia.z * (side * -lean - 1.4 * sqrt(side) * -rates.z), -limit, limit)
		yaw = clampf(-inertia.y * 0.15 * side * rates.y, -limit, limit)
	# Weight forward drops the nose. The push fades as the rotation builds up.
	var push: float = -clampf(weight, -1.0, 1.0)
	var headroom: float = clampf(1.0 - rates.x * signf(push) / AIR_PITCH_RATE_MAX, 0.0, 1.0)
	pitch_torque += push * AIR_WEIGHT_TORQUE * headroom
	return Vector3(pitch_torque, yaw, -roll)
