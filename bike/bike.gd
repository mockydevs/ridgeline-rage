class_name Bike
extends RigidBody3D
## A motorcycle: one rigid body on two ray-sensed wheels. The origin is midway between the
## wheels' ground points at full suspension extension, and -Z is forward.

signal crashed(speed_change: float)

enum Assist { ARCADE, STANDARD, SIMULATION }

const CARGO_AT: float = 0.45 ## m behind the middle of the bike
const SPIN_SUBSTEPS: int = 8
const AIR_DENSITY: float = 1.2
const RELAXATION_LONG: float = 0.15 ## m of rolling before tyre force builds
const RELAXATION_SIDE: float = 0.20
const SLIP_DAMPING: float = 0.09 ## s/m, calms the tyre spring near standstill
const ENGINE_INERTIA: float = 0.009 ## kg m^2 at the crank, felt by the wheel through the gears
const STOP_RATE: float = 130000.0 ## N/m past full travel: metal on metal plus the rider's legs
const STOP_RETURN: float = 0.25 ## share of that force given back on the way out
const RIDER_SHIFT_RATE: float = 4.0 ## full stick units per second
const ROLL_BACK: float = 0.8 ## m/s backwards before the rider grabs the brake
const ROLL_BACK_BRAKE: float = 0.5
## Past full travel a wheel may stop the bike closing on the ground and lift itself out at this
## speed, never more: a ledge met deep in one step would otherwise fire it off like a catapult.
const LIFT_OUT: float = 1.5 ## m/s
const DIG_IN_SPEED: float = 3.0 ## m/s below which a fallen bike catches on the ground
const DIG_IN_RATE: float = 4.0 ## 1/s, just before it stops
const CRASHED_LOAD: float = 2.0 ## most a wheel of a crashed bike pushes with, in bike weights
const INERTIA: Vector3 = Vector3(55.0, 36.0, 27.0) ## pitch, yaw, roll for REFERENCE_MASS
const REFERENCE_MASS: float = 185.0

# Traction help, per assist level, as slip in multiples of the peak: drive fades between the two.
const TRACTION_FROM: Array[float] = [1.0, 1.5]
const TRACTION_TO: Array[float] = [1.7, 2.8]
const TRACTION_SPEED: float = 4.0 ## m/s, the least speed slip is measured against

## Braking hard the rear wheel goes light, and near locking it has nothing left to hold the tail in line:
## the assisted rider keeps it turning, off the brake and on the clutch, the faster the more.
const REAR_BRAKE_SLIP: float = 0.45 ## peaks at speed
const REAR_BRAKE_SPEED: Vector2 = Vector2(6.0, 16.0) ## m/s over which it comes in
const CRASH_LEAN: float = deg_to_rad(65.0)
const ENDO_ARM_PITCH: float = deg_to_rad(15.0) ## rear lifted with nose down past this while braking front
const ENDO_KEEP_PITCH: float = deg_to_rad(25.0) ## stays armed even if the rider lets go mid-flip
const ENDO_CRASH_PITCH: float = deg_to_rad(65.0) ## relative to the front contact normal
const ENDO_GRACE: float = 0.6 ## s after losing front contact to finish detecting a vault over the bars
const CRASH_SPEED_CHANGE: float = 4.0 ## m/s in one step; suspension never does this
## A wheel has its suspension and tyre to take a blow that the body has not. Per assist level.
const CRASH_WHEEL_SPEED_CHANGE: Array[float] = [8.0, 7.0, 4.0]
const CRASH_LANDING_YAW: Array[float] = [deg_to_rad(65.0), deg_to_rad(58.0), deg_to_rad(50.0)]
const CRASH_LANDING_PITCH: Array[float] = [deg_to_rad(68.0), deg_to_rad(63.0), deg_to_rad(60.0)]

var spec: BikeSpec
var input: RiderInput
var ground: Object ## anything with surface_at(Vector3) -> SurfaceSpec
var assist: Assist = Assist.STANDARD
var is_crashed: bool = false

var front_wheel: WheelProbe
var rear_wheel: WheelProbe
var drivetrain: Drivetrain
var balance: Balance = Balance.new()
var throttle: float = 0.0 ## as last applied, or as received for a remote rider
var air_time: float = 0.0
var body_contacts: int = 0 ## chassis collisions this step; zero in normal riding
var last_step_usec: int = 0

var _cargo: float = 0.0 ## kg behind the rider
var _tick: int = 0
var _rider: float = 0.0
var _com_z: float = 0.0
var _road_speed: float = 0.0 ## rear wheel rad/s over the ground, held while airborne
var _previous_velocity: Vector3 = Vector3.ZERO
var _previous_contacts: int = 0
## m/s of blow the wheels held back last step: not given to the bike, but still felt by the rider.
var _withheld: Vector3 = Vector3.ZERO
var _has_previous: bool = false
var _endo_left: float = 0.0
var _endo_normal: Vector3 = Vector3.UP
var _neutral: RiderInput = RiderInput.new()
var _rider_shape: CollisionShape3D


func setup(p_spec: BikeSpec) -> void:
	spec = p_spec
	mass = spec.total_mass()
	var half: float = spec.wheelbase * 0.5
	front_wheel = WheelProbe.new(true, spec.front_radius, spec.front_travel, Vector3(0.0, spec.front_radius, -half))
	rear_wheel = WheelProbe.new(false, spec.rear_radius, spec.rear_travel, Vector3(0.0, spec.rear_radius, half))
	front_wheel.exclude(get_rid())
	rear_wheel.exclude(get_rid())
	drivetrain = Drivetrain.new(spec)

	can_sleep = false
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp = 0.0
	collision_layer = 2
	collision_mask = 3
	contact_monitor = true
	max_contacts_reported = 4
	var material := PhysicsMaterial.new()
	material.friction = 0.6
	physics_material_override = material
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	_com_z = _com_base_z()
	center_of_mass = Vector3(0.0, _com_y(), _com_z)
	inertia = INERTIA * (mass / REFERENCE_MASS)
	_build_collision()


## Kilograms carried behind the rider: goods or a passenger. The bike gets heavier, sits lower at the
## back, stops later and lifts its front wheel sooner. 0 takes it off again.
func set_cargo(kilograms: float) -> void:
	_cargo = maxf(kilograms, 0.0)
	mass = spec.total_mass() + _cargo
	inertia = INERTIA * (mass / REFERENCE_MASS)
	_com_z = _com_base_z()
	center_of_mass = Vector3(0.0, _com_y(), _com_z)


func reset_to(ground_transform: Transform3D) -> void:
	var front_sag: float = _static_sag(true)
	var rear_sag: float = _static_sag(false)
	# Sit at the loaded height so nothing drops or bounces on the first step.
	var pitch: float = atan((rear_sag - front_sag) / spec.wheelbase)
	var basis_: Basis = ground_transform.basis.orthonormalized() * Basis(Vector3.RIGHT, pitch)
	global_transform = Transform3D(basis_,
			ground_transform.origin - basis_.y * (front_sag + rear_sag) * 0.5)
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	is_crashed = false
	throttle = 0.0
	linear_damp = 0.0
	angular_damp = 0.0
	_rider = 0.0
	_set_com(_com_base_z())
	drivetrain.reset()
	_road_speed = 0.0
	balance.reset()
	front_wheel.clear()
	rear_wheel.clear()
	front_wheel.compression = front_sag
	rear_wheel.compression = rear_sag
	air_time = 0.0
	body_contacts = 0
	_tick = 0
	_has_previous = false
	_previous_contacts = 0
	_withheld = Vector3.ZERO
	_endo_left = 0.0
	_endo_normal = Vector3.UP
	reset_physics_interpolation()


func get_state() -> BikeState:
	var state := BikeState.new()
	state.tick = _tick
	state.position = global_position
	state.rotation = global_basis.get_rotation_quaternion()
	state.linear_velocity = linear_velocity
	state.angular_velocity = angular_velocity
	state.steer = balance.steer_angle / Balance.MAX_BAR
	state.front_compression = front_wheel.compression
	state.rear_compression = rear_wheel.compression
	state.front_wheel_speed = front_wheel.spin
	state.rear_wheel_speed = rear_wheel.spin
	state.rpm = drivetrain.rpm
	state.gear = drivetrain.gear
	state.crashed = is_crashed
	state.throttle = throttle
	return state


func apply_state(state: BikeState) -> void:
	global_transform = Transform3D(Basis(state.rotation), state.position)
	linear_velocity = state.linear_velocity
	angular_velocity = state.angular_velocity
	front_wheel.clear()
	rear_wheel.clear()
	front_wheel.compression = state.front_compression
	rear_wheel.compression = state.rear_compression
	front_wheel.spin = state.front_wheel_speed
	rear_wheel.spin = state.rear_wheel_speed
	drivetrain.reset()
	drivetrain.gear = clampi(state.gear, 1, spec.overall_ratios.size()) # it may come from another bike
	drivetrain.rpm = state.rpm
	drivetrain.set_demand(state.throttle)
	_road_speed = state.linear_velocity.dot(-global_basis.z) / spec.rear_radius
	balance.reset(lean_angle(), state.steer * Balance.MAX_BAR)
	balance.lean_rate_target = state.angular_velocity.dot(-global_basis.z)
	is_crashed = state.crashed
	throttle = state.throttle
	_tick = state.tick
	air_time = 0.0
	_has_previous = false
	_withheld = Vector3.ZERO
	_endo_left = 0.0
	_endo_normal = Vector3.UP
	reset_physics_interpolation()


## Switches the capsule that stands in for the rider, off while a ragdoll has taken over.
func set_rider_collision(enabled: bool) -> void:
	if _rider_shape != null:
		_rider_shape.set_deferred(&"disabled", not enabled)


## Radians from vertical, right positive.
func lean_angle() -> float:
	var b: Basis = global_basis
	return atan2(-b.x.y, b.y.y)


func forward_speed() -> float:
	return linear_velocity.dot(-global_basis.z)


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if spec == null:
		return
	var started: int = Time.get_ticks_usec()
	var dt: float = state.step
	var rider: RiderInput = input if input != null else _neutral
	_tick += 1

	var b: Basis = state.transform.basis
	var origin: Vector3 = state.transform.origin
	var up: Vector3 = b.y
	var forward: Vector3 = -b.z
	var velocity: Vector3 = state.linear_velocity
	var spin: Vector3 = state.angular_velocity
	var speed: float = velocity.dot(forward)
	var lean: float = atan2(-b.x.y, b.y.y)
	var yaw_rate: float = spin.y
	body_contacts = state.get_contact_count()

	var speed_change: float = 0.0
	var change: Vector3 = Vector3.ZERO
	var acceleration: Vector3 = Vector3.ZERO
	if _has_previous:
		acceleration = (velocity - _previous_velocity) / dt
		change = velocity - _previous_velocity - state.total_gravity * dt
		speed_change = change.length()
	_previous_velocity = velocity
	_has_previous = true
	var felt: Vector3 = change + _withheld
	_withheld = Vector3.ZERO

	# In assisted modes the rider braces back under hard front braking unless leaning forward for a stoppie.
	var brace: float = -0.55 * rider.front_brake if assist != Assist.SIMULATION and rider.weight <= 0.0 else 0.0
	_rider = move_toward(_rider, clampf(rider.weight + brace, -1.0, 1.0), RIDER_SHIFT_RATE * dt)
	_set_com(_com_base_z() - spec.rider_shift * _rider)
	var com: Vector3 = b * center_of_mass

	# Surface under the rear tyre sets how far the rider dares to lean.
	var under: SurfaceSpec = _surface(rear_wheel.point if rear_wheel.contact else origin)
	var grip: float = under.grip * spec.grip_rear * spec.surface_grip.get(under.id, 1.0)
	if assist != Assist.SIMULATION:
		if not is_crashed:
			grip = _feel_ground(dt, grip, forward, velocity, spin, origin, b, lean, speed, acceleration)
	var reference_accel: float = balance.update_target(dt, 0.0 if is_crashed else rider.steer,
			absf(speed), grip, assist, spec.wheelbase)
	var steer: float = balance.steer_angle
	if is_crashed:
		_dig_in(state, dt)
	else:
		steer = balance.update_steer(dt, rider.steer, speed, lean, yaw_rate, spec.wheelbase,
				Balance.SLIDE_STEER[assist], Balance.SELF_ALIGN[assist])

	var front_forward: Vector3 = forward.rotated(up, -steer)
	var space: PhysicsDirectSpaceState3D = state.get_space_state()
	var was_airborne: bool = not front_wheel.contact and not rear_wheel.contact
	front_wheel.sense(space, origin + b * front_wheel.hub, up, front_forward, dt)
	rear_wheel.sense(space, origin + b * rear_wheel.hub, up, forward, dt)
	var grounded: bool = front_wheel.contact or rear_wheel.contact

	# Forces from the wheels.
	throttle = 0.0 if is_crashed else clampf(rider.throttle, 0.0, 1.0)
	var front_brake: float = 0.0 if is_crashed else clampf(rider.front_brake, 0.0, 1.0)
	var rear_brake: float = 0.0 if is_crashed else clampf(rider.rear_brake, 0.0, 1.0)
	if grounded:
		_road_speed = speed / spec.rear_radius
		# Rolling back down a slope, an assisted rider holds the front brake.
		if assist != Assist.SIMULATION and speed < -ROLL_BACK and not is_crashed:
			front_brake = maxf(front_brake, ROLL_BACK_BRAKE)
	drivetrain.hold = not grounded
	var drive: float = drivetrain.step(dt, throttle, rider.gear_up, rider.gear_down, rear_wheel.spin,
			_road_speed)
	var pitch: float = asin(clampf(forward.y, -1.0, 1.0))

	var ground_pitch: float = 0.0
	if rear_wheel.contact:
		ground_pitch = asin(clampf(forward.dot(rear_wheel.normal), -1.0, 1.0))
	elif front_wheel.contact:
		ground_pitch = asin(clampf(forward.dot(front_wheel.normal), -1.0, 1.0))
	if assist != Assist.SIMULATION:
		if rear_wheel.contact and drive > 0.0:
			drive = minf(drive, _wheelie_limit(ground_pitch))
		if rear_wheel.contact and not front_wheel.contact:
			var level_right: Vector3 = forward.cross(Vector3.UP).normalized()
			state.apply_torque(level_right * -spin.dot(level_right) * inertia.x * (4.0 if assist == Assist.ARCADE else 2.5))
		# Ease the front brake off before the rear wheel leaves the ground.
		var rear_share: float = rear_wheel.load / (mass * Balance.GRAVITY)
		front_brake *= lerpf(0.90, 1.0, smoothstep(0.0, 0.1, rear_share))
		if front_wheel.contact and not rear_wheel.contact:
			front_brake *= 1.0 - smoothstep(0.03, 0.2, -ground_pitch)
		# Easing off is part of catching a slide.
		drive *= 1.0 - Balance.SLIDE_THROTTLE_EASE[assist] * balance.slide
		var eased: float = 1.0 - Balance.SLIDE_BRAKE_EASE[assist] * balance.brake_slide
		front_brake *= eased
		rear_brake *= eased

	var front_momentum: float = _wheel(state, front_wheel, front_forward, com, 0.0,
			front_brake * spec.front_brake_torque, spec.front_inertia, 0.0, dt)
	var ratio: float = spec.overall_ratios[drivetrain.gear - 1]
	var rear_momentum: float = _wheel(state, rear_wheel, forward, com, drive,
			rear_brake * spec.rear_brake_torque, spec.rear_inertia, ENGINE_INERTIA * ratio * ratio, dt)
	# Spinning a wheel up pushes the chassis the other way: nose up on throttle, down on brake.
	state.apply_torque(b.x * (front_momentum + rear_momentum) / dt)

	var air: float = velocity.length()
	state.apply_central_force(-velocity * (0.5 * AIR_DENSITY * spec.drag_area * air))

	if not is_crashed:
		if grounded:
			var lateral: float = -speed * yaw_rate
			var roll: float = balance.roll_torque(lean, spin.dot(forward), reference_accel, lateral,
					mass, _com_y() - (front_wheel.compression + rear_wheel.compression) * 0.5,
					inertia.z, assist, absf(speed), dt)
			state.apply_torque(forward * roll)
			var wanted_yaw: float = -Balance.GRAVITY * tan(clampf(lean, -1.0, 1.0)) / maxf(speed, 3.0)
			if speed > 3.0:
				state.apply_torque(Vector3.UP * (wanted_yaw - yaw_rate) * inertia.y * Balance.YAW_DAMPING[assist])
		else:
			# No foot reaches the ground in the air.
			balance.saving = move_toward(balance.saving, 0.0, 8.0 * dt)
			var path: float = 0.0
			if air > 3.0:
				path = clampf(atan2(velocity.y, Vector2(velocity.x, velocity.z).length()), -0.45, 0.45)
			var torque: Vector3 = Balance.air_torque(rider.weight, pitch, path, lean,
					b.inverse() * spin, inertia, assist)
			state.apply_torque(b * torque)
		# The turn itself has a share about the pitch axis of a leaned bike; leave that alone.
		var level: Vector3 = forward.cross(Vector3.UP).normalized()
		var pitch_rate: float = spin.dot(level)
		var damper: float = clampf(pitch_rate * inertia.x * Balance.PITCH_DAMPING[assist],
				-Balance.PITCH_DAMPING_LIMIT[assist], Balance.PITCH_DAMPING_LIMIT[assist])
		state.apply_torque(-level * damper)
		_update_endo(dt, forward, rider.front_brake)
		_check_crash(state, lean, up, forward, velocity, felt, grounded, was_airborne)

	air_time = 0.0 if grounded else air_time + dt
	last_step_usec = Time.get_ticks_usec() - started


## Gives the rider's reflexes what the tyres and the ground are doing, as of the last step's
## contacts. Returns the grip to count on, moved gently from one surface to the next.
func _feel_ground(dt: float, grip: float, forward: Vector3, velocity: Vector3, spin: Vector3,
		origin: Vector3, b: Basis, lean: float, speed: float, acceleration: Vector3) -> float:
	var level_right: Vector3 = forward.cross(Vector3.UP).normalized()
	# Across the path, not across the nose, or braking in a slide reads as cornering.
	var travel: Vector3 = velocity if Vector2(velocity.x, velocity.z).length() > 2.0 else forward
	var path_right: Vector3 = travel.cross(Vector3.UP).normalized()
	var slip: float = 0.0
	var used: float = 0.0
	var normal: Vector3 = Vector3.ZERO
	for wheel: WheelProbe in [front_wheel, rear_wheel]:
		if not wheel.contact:
			continue
		var surface: SurfaceSpec = _surface(wheel.point)
		var peak: float = deg_to_rad(spec.peak_slip_angle_deg) * surface.slip_scale
		var lat: float = absf(wheel.slip_angle) / peak
		var lon: float = wheel.kappa / (spec.peak_slip_ratio * surface.slip_scale)
		# Combine longitudinal slip only while cornering so straight braking stays full strength.
		slip = maxf(slip, Vector2(lat, lon * smoothstep(0.15, 0.5, lat)).length())
		used = maxf(used, wheel.long_use)
		normal += wheel.normal
		if wheel.front:
			var patch: Vector3 = velocity + spin.cross(wheel.point - origin - b * center_of_mass)
			balance.drift = atan2(patch.dot(level_right), maxf(patch.dot(forward), 1.0))
			balance.drift_window = peak
		else:
			var rear: Vector3 = velocity + spin.cross(wheel.point - origin - b * center_of_mass)
			balance.feel_rear(dt, atan2(rear.dot(level_right), maxf(rear.dot(forward), 1.0)), peak, 0.0 if input == null else maxf(input.front_brake, input.rear_brake))
	balance.long_use = lerpf(balance.long_use, minf(used, Balance.LONG_USE_MAX), 1.0 - exp(-dt / 0.1))
	if normal != Vector3.ZERO:
		var tilt: float = asin(clampf(normal.normalized().dot(level_right), -1.0, 1.0))
		balance.bank = lerpf(balance.bank, tilt, 1.0 - exp(-dt / 0.1))
		balance.feel_slide(dt, lean, absf(speed), slip, acceleration.dot(path_right))
	else:
		balance.slide = move_toward(balance.slide, 0.0, 3.0 * dt)
		balance.brake_slide = move_toward(balance.brake_slide, 0.0, 2.0 * dt)
		balance.rear_drift = 0.0
	return balance.feel_grip(dt, grip)


## Most rear wheel torque that keeps the front wheel down, as a rider with a good right hand would.
## Weight back asks for a wheelie and is allowed one.
func _wheelie_limit(ground_pitch: float) -> float:
	var asked: float = maxf(-_rider, 0.0)
	var height: float = _com_y() - (front_wheel.compression + rear_wheel.compression) * 0.5
	var force: float = mass * Balance.GRAVITY * (spec.wheelbase * 0.5 - _com_z) / height
	# Part of the torque only spins the wheel and engine up and never reaches the road.
	var ratio: float = spec.overall_ratios[drivetrain.gear - 1]
	var spun: float = spec.rear_inertia + ENGINE_INERTIA * ratio * ratio
	var torque: float = force * spec.rear_radius + spun * force / mass / spec.rear_radius
	torque *= 0.87 + (0.38 if assist == Assist.ARCADE else 0.52) * asked
	# Squat alone tilts the bike several degrees, so only a front wheel that is off the ground counts.
	if front_wheel.contact:
		return torque
	# Once the nose is up, wind the drive back until it comes down.
	var from: float = lerpf(0.08, 0.3, asked)
	return torque * (1.0 - smoothstep(from, from + lerpf(0.05, 0.25, asked), ground_pitch))


## The load that, over one step, stops this wheel's end of the bike closing on the ground and sends
## it out again at LIFT_OUT. Never less than the bike's weight, so a wheel at rest is held up.
func _most_load(state: PhysicsDirectBodyState3D, wheel: WheelProbe, com: Vector3, dt: float) -> float:
	var arm: Vector3 = wheel.point - state.transform.origin - com
	var closing: float = -(state.linear_velocity + state.angular_velocity.cross(arm)).dot(wheel.normal)
	# The mass met at that point: less than the whole bike, as the rest of it can pitch instead.
	var twist: Vector3 = arm.cross(wheel.normal)
	var carried: float = 1.0 / (1.0 / mass + twist.dot(state.inverse_inertia_tensor * twist))
	return maxf(carried * (closing + LIFT_OUT) / dt, mass * Balance.GRAVITY)


## Suspension, spin and tyre of one wheel. Returns the change of its angular momentum.
func _wheel(state: PhysicsDirectBodyState3D, wheel: WheelProbe, heading: Vector3, com: Vector3,
		drive: float, brake: float, wheel_inertia: float, engine_inertia: float, dt: float) -> float:
	var before: float = wheel.spin
	var spin_inertia: float = wheel_inertia + engine_inertia
	var h: float = dt / SPIN_SUBSTEPS
	var radius: float = wheel.radius

	if not wheel.contact:
		wheel.load = 0.0
		wheel.slip_ratio = 0.0
		wheel.slip_angle = 0.0
		wheel.kappa = 0.0
		wheel.tan_alpha = 0.0
		wheel.long_use = 0.0
		wheel.spin += drive / spin_inertia * dt
		wheel.spin = move_toward(wheel.spin, 0.0, (brake + 0.3) / spin_inertia * dt)
	else:
		var load: float = Suspension.force(spec, wheel.front, wheel.compression, wheel.compression_velocity)
		var past: float = wheel.compression - wheel.travel
		if past > 0.0:
			load += STOP_RATE * past * (1.0 if wheel.compression_velocity >= 0.0 else STOP_RETURN)
			var most: float = _most_load(state, wheel, com, dt)
			if load > most:
				if not is_crashed:
					_withheld += wheel.normal * (load - most) * dt / mass
				load = most
		if is_crashed:
			# Lying on its side the probe can meet the ground deep in the travel all at once. The springs
			# only push the way they point, and never hard enough to throw the bike.
			load = minf(load, mass * Balance.GRAVITY * CRASHED_LOAD) \
					* smoothstep(0.2, 0.6, state.transform.basis.y.dot(wheel.normal))
		wheel.load = load
		var surface: SurfaceSpec = _surface(wheel.point)
		wheel.surface_id = surface.id

		var normal: Vector3 = wheel.normal
		var arm: Vector3 = wheel.point - state.transform.origin
		var along: Vector3 = (heading - normal * heading.dot(normal)).normalized()
		var side: Vector3 = along.cross(normal)
		var patch: Vector3 = state.linear_velocity + state.angular_velocity.cross(arm - com)
		var vx: float = patch.dot(along)
		var vy: float = patch.dot(side)

		var rolling: float = surface.rolling_resistance * load * radius
		var slow: float = 1.0 - smoothstep(1.0, 8.0, absf(vx))
		var peak: float = spec.peak_slip_ratio * surface.slip_scale
		var peak_tan: float = tan(deg_to_rad(spec.peak_slip_angle_deg) * surface.slip_scale)
		var open: float = smoothstep(0.5, 3.0, absf(vx))
		var kappa_limit: float = lerpf(2.0 * peak, 2.0, open)
		var tan_limit: float = lerpf(2.0 * peak_tan, 2.0, open)
		wheel.tan_alpha = clampf((wheel.tan_alpha + h * SPIN_SUBSTEPS * vy / RELAXATION_SIDE)
				/ (1.0 + dt * absf(vx) / RELAXATION_SIDE), -tan_limit, tan_limit)
		var alpha: float = atan(wheel.tan_alpha + SLIP_DAMPING * slow * vy)

		var held: float = surface.grip * (spec.grip_front if wheel.front else spec.grip_rear) \
				* spec.surface_grip.get(surface.id, 1.0) * load
		if assist != Assist.SIMULATION and drive < 0.0 and balance.spare < 0.98:
			# Nor does engine braking hold the tyre back: the clutch hand sees to that.
			drive = maxf(drive, -balance.spare * held * radius)
		if assist != Assist.SIMULATION and drive > 0.0:
			# The rider never drives the bike wide: what the turn needs of the tyre is not for the engine.
			# Enough to climb the hill is always given.
			var climb: float = maxf(heading.y, 0.0) * mass * Balance.GRAVITY * 1.15
			drive = minf(drive, maxf(balance.spare * held, climb) * radius) if balance.spare < 0.98 else drive
		# Braking slip, in peaks, that uses as much of the grip as the turn can spare.
		var spare_slip: float = 2.0 * sin(asin(balance.spare) / 3.0) if balance.spare < 0.98 else 1.2

		var total := Vector2.ZERO
		for i: int in SPIN_SUBSTEPS:
			var slip_speed: float = wheel.spin * radius - vx
			wheel.kappa = clampf((wheel.kappa + h * slip_speed / RELAXATION_LONG)
					/ (1.0 + h * absf(vx) / RELAXATION_LONG), -kappa_limit, kappa_limit)
			var kappa: float = wheel.kappa + SLIP_DAMPING * slow * slip_speed
			var force: Vector2 = Tyre.force(spec, surface, wheel.front, load, kappa, alpha)
			total += force

			var torque_in: float = drive
			var braking: float = brake
			if assist != Assist.SIMULATION and torque_in > 0.0:
				# Traction help on the real slip of this instant: the tyre state lags too far behind.
				var spinning: float = (wheel.spin * radius - vx) / maxf(absf(vx), TRACTION_SPEED) / peak
				torque_in *= 1.0 - smoothstep(TRACTION_FROM[assist], TRACTION_TO[assist], spinning)
			if assist != Assist.SIMULATION and absf(vx) > 1.0:
				# Mild anti-lock help.
				var most: float = 1.2
				# Leaned over, the tyre needs its grip for the side: the rider brakes more gently.
				most = lerpf(most, Balance.BRAKE_SLIP_LEANED[assist],
						smoothstep(Balance.BRAKE_LEAN_FROM, Balance.BRAKE_LEAN_FULL, absf(balance.lean_target)))
				most = minf(most, spare_slip)
				if not wheel.front:
					most = minf(most, lerpf(1.2, REAR_BRAKE_SLIP, smoothstep(REAR_BRAKE_SPEED.x, REAR_BRAKE_SPEED.y, absf(vx))))
				if wheel.kappa * signf(vx) < -most * peak:
					braking = 0.0
					torque_in = maxf(torque_in, 0.0)
			wheel.spin += (torque_in - force.y * radius) / spin_inertia * h
			# Brakes and rolling drag only ever slow the wheel, never turn it backwards.
			wheel.spin = move_toward(wheel.spin, 0.0, (braking + rolling) / spin_inertia * h)

		total /= float(SPIN_SUBSTEPS)
		wheel.slip_ratio = wheel.kappa
		wheel.slip_angle = atan(wheel.tan_alpha)
		wheel.long_use = minf(absf(total.y) / held, 1.0) if held > 1.0 else 0.0
		state.apply_force(normal * load + side * total.x + along * total.y, arm)

	wheel.spin_angle = wrapf(wheel.spin_angle + wheel.spin * dt, -PI, PI)
	return wheel_inertia * (wheel.spin - before)


func _update_endo(dt: float, forward: Vector3, front_brake: float) -> void:
	if rear_wheel.contact:
		_endo_left = 0.0
		return
	if front_wheel.contact:
		var nose_down: float = -asin(clampf(forward.dot(front_wheel.normal), -1.0, 1.0))
		if (front_brake > 0.1 and nose_down > ENDO_ARM_PITCH) or (_endo_left > 0.0 and nose_down > ENDO_KEEP_PITCH):
			_endo_normal = front_wheel.normal
			_endo_left = ENDO_GRACE
			return
	_endo_left = maxf(_endo_left - dt, 0.0)


func _check_crash(state: PhysicsDirectBodyState3D, lean: float, up: Vector3, forward: Vector3,
		velocity: Vector3, change: Vector3, grounded: bool, was_airborne: bool) -> void:
	var speed_change: float = change.length()
	var touching: bool = grounded or body_contacts > 0
	var hit_body: bool = body_contacts > 0 or _previous_contacts > 0
	_previous_contacts = body_contacts
	# Only a blow up the suspension is soaked up by it; a shove from the side or behind is not.
	var bad: bool = speed_change > (CRASH_SPEED_CHANGE if hit_body else CRASH_WHEEL_SPEED_CHANGE[assist])
	bad = bad or (change - up * change.dot(up)).length() > CRASH_SPEED_CHANGE
	bad = bad or (touching and (absf(lean) > CRASH_LEAN or up.y < 0.2))
	if _endo_left > 0.0 and not rear_wheel.contact:
		var along_normal: float = forward.dot(_endo_normal)
		if along_normal < -sin(ENDO_CRASH_PITCH) or (along_normal < 0.0 and up.dot(_endo_normal) < 0.0):
			bad = true
	if grounded and was_airborne and air_time > 0.25:
		var normal: Vector3 = front_wheel.normal if front_wheel.contact else rear_wheel.normal
		if absf(asin(clampf(forward.dot(normal), -1.0, 1.0))) > CRASH_LANDING_PITCH[assist]:
			bad = true
		var travel: Vector2 = Vector2(velocity.x, velocity.z)
		var nose: Vector2 = Vector2(forward.x, forward.z)
		if travel.length() > 5.0 and absf(travel.angle_to(nose)) > CRASH_LANDING_YAW[assist]:
			bad = true
	if not bad:
		return
	is_crashed = true
	balance.reset(lean, balance.steer_angle)
	# Grass, dust and a sliding rider take energy that the simple body would not.
	state.angular_velocity *= 0.8
	set_deferred(&"linear_damp", 0.3)
	set_deferred(&"angular_damp", 1.0)
	crashed.emit.call_deferred(speed_change)


## A fallen bike slides freely while fast, then bars, pegs and levers catch the ground: without this
## it glides on for ever upside down, or rolls away on its wheels.
func _dig_in(state: PhysicsDirectBodyState3D, dt: float) -> void:
	var speed: float = state.linear_velocity.length()
	if speed < DIG_IN_SPEED and state.get_contact_count() + int(front_wheel.contact) + int(rear_wheel.contact) > 0:
		var keep: float = exp(-DIG_IN_RATE * (1.0 - speed / DIG_IN_SPEED) * dt)
		state.linear_velocity *= keep
		state.angular_velocity *= keep


func _surface(at: Vector3) -> SurfaceSpec:
	if ground != null:
		return ground.call(&"surface_at", at)
	return Surfaces.get_surface(Surfaces.FALLBACK)


func _static_sag(front: bool) -> float:
	var share: float = _com_base_z() / spec.wheelbase + 0.5
	if front:
		share = 1.0 - share
	return mass * Balance.GRAVITY * share / spec.spring_rate


## Height of the centre of mass above the origin, which sits one sag below the loaded ground line.
func _com_y() -> float:
	return spec.com_height + (_static_sag(true) + _static_sag(false)) * 0.5


func _com_base_z() -> float:
	var own: float = spec.com_to_front - spec.wheelbase * 0.5
	return own if _cargo <= 0.0 else lerpf(own, maxf(own, CARGO_AT), _cargo / mass)


func _set_com(z: float) -> void:
	# Moving it rebuilds the physics shape, so skip changes too small to matter.
	if absf(z - _com_z) < 0.004:
		return
	_com_z = z
	center_of_mass = Vector3(0.0, _com_y(), z)


## Kept high and narrow: it is only for crashes and obstacles, never for riding.
func _build_collision() -> void:
	for child: Node in get_children():
		if child is CollisionShape3D:
			remove_child(child)
			child.queue_free()
	_add_box(Vector3(0.34, 0.40, 0.95), Vector3(0.0, 0.72, 0.02)) # engine and frame
	_add_box(Vector3(0.78, 0.10, 0.12), Vector3(0.0, 1.10, -0.45)) # handlebars
	_add_box(Vector3(0.16, 0.16, 0.30), Vector3(0.0, 0.80, -0.82)) # front fender
	var torso := CapsuleShape3D.new()
	torso.radius = 0.22
	torso.height = 0.80
	_rider_shape = _add_shape(torso, Vector3(0.0, 1.35, 0.05))


func _add_box(size: Vector3, at: Vector3) -> void:
	var box := BoxShape3D.new()
	box.size = size
	_add_shape(box, at)


func _add_shape(shape: Shape3D, at: Vector3) -> CollisionShape3D:
	var node := CollisionShape3D.new()
	node.shape = shape
	node.position = at
	add_child(node)
	return node
