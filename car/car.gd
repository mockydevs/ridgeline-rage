class_name Car
extends RigidBody3D
## A car: one rigid body on four ray-sensed wheels. The origin is on the ground under the middle of the
## car as it stands at rest, and -Z is forward.

const SUBSTEPS: int = 4
const AIR_DENSITY: float = 1.2
const GRAVITY: float = 9.81
const RELAXATION_LONG: float = 0.15 ## m of rolling before tyre force builds
const RELAXATION_SIDE: float = 0.2
const SLIP_DAMPING: float = 0.09 ## s/m, calms the tyre spring near standstill
const MOST_LOAD: float = 1.2 ## most one wheel pushes with, in car weights: no catapults off a ledge
const DAMPER_KNEE: float = 0.4 ## m/s of wheel travel past which a damper opens
const DAMPER_BLOWN: float = 0.15 ## share of the damping that the speed past it still meets
const SLIDE_LOSS: float = 0.1 ## of grip, sliding far past the peak on a hard surface
const ABS_BAND: float = 0.45 ## peak slips either side of abs_slip over which the brake eases off
const ABS_FADE: Vector2 = Vector2(0.4, 1.2) ## m/s under which the brake is left alone
const LOCK_RATE: float = 60.0 ## 1/s at which locked differentials even out wheel speeds
const LOCK_FADE: Vector2 = Vector2(5.0, 9.0) ## m/s over which the low-speed lock opens
## Steering of a keyboard player: the front wheels may be turned as far as this much bend at the
## present speed asks, plus the slip that the tyres need to make it.
const STEER_ACCEL: float = 8.8 ## m/s^2
const STEER_SLIP_DEG: float = 4.0 ## when slow
## At speed a little bend asks all the tyres have, so much less is allowed on top of it: full lock of a
## key or stick then leans on the grip without throwing the car from side to side.
const STEER_SLIP_FAST_DEG: float = 0.8
const STEER_FADE: Vector2 = Vector2(18.0, 33.0) ## m/s over which it goes from the one to the other
## A quick hand at speed swings the car faster than its tyres can bend its path, and the swing comes back
## the other way. That excess, and only that, is damped, as a modern car's stability control does.
const STEADY_SHARE: float = 0.93 ## of the tyres' whole grip that a steady bend uses
const STEADY_RATE: float = 24.0 ## 1/s at which the excess is taken out
const STEADY_FADE: Vector2 = Vector2(14.0, 20.0) ## m/s over which it comes in: below, the car is left alone
const CATCH_FROM: float = 0.18 ## sideways speed for each forward at which a slide is one, about ten degrees
const CATCH_HELP: float = 2.5 ## 1/s at which the spin dies under a full countersteer
const CATCH_PAST: float = 3.0 ## degrees of slide past which the wheel turns further to catch it
const STEER_IN_RATE: float = 1.9 ## rad/s turning the wheel
const STEER_BACK_RATE: float = 3.2 ## rad/s letting it return

## Indices into wheels.
enum { FL, FR, RL, RR }

var spec: CarSpec
var input: CarInput
var ground: Object ## anything with surface_at(Vector3) -> SurfaceSpec
var speed_sensitive_steering: bool = true ## off, full steer is full lock at any speed

const Semi = preload("res://car/semi.gd")
var trailer: Semi
var wheels: Array[CarWheel] = []
var drivetrain: CarDrivetrain
var steer_angle: float = 0.0 ## of the mean front wheel, rad, right positive
var wheel_angles: PackedFloat32Array = [0.0, 0.0, 0.0, 0.0]
var braking: bool = false ## for the brake lamps
var body_contacts: int = 0
var last_step_usec: int = 0

var _sag: PackedFloat32Array = [0.0, 0.0] ## front, rear
var _neutral: CarInput = CarInput.new()
# Working values of one step for the four wheels, kept so that no step has to make them.
var _loads: PackedFloat32Array = [0.0, 0.0, 0.0, 0.0]
var _vx: PackedFloat32Array = [0.0, 0.0, 0.0, 0.0]
var _vy: PackedFloat32Array = [0.0, 0.0, 0.0, 0.0]
var _grip: PackedFloat32Array = [0.0, 0.0, 0.0, 0.0]
var _sliding: PackedFloat32Array = [0.0, 0.0, 0.0, 0.0]
var _peak: PackedFloat32Array = [0.0, 0.0, 0.0, 0.0]
var _alpha: PackedFloat32Array = [0.0, 0.0, 0.0, 0.0]
var _slow: PackedFloat32Array = [0.0, 0.0, 0.0, 0.0]
var _limit: PackedFloat32Array = [0.0, 0.0, 0.0, 0.0]
var _torque: PackedFloat32Array = [0.0, 0.0, 0.0, 0.0]
var _held: PackedFloat32Array = [0.0, 0.0, 0.0, 0.0]
var _brake: PackedFloat32Array = [0.0, 0.0, 0.0, 0.0]
var _spin: PackedFloat32Array = [0.0, 0.0, 0.0, 0.0]
var _kappa: PackedFloat32Array = [0.0, 0.0, 0.0, 0.0]
var _fx: PackedFloat32Array = [0.0, 0.0, 0.0, 0.0]
var _fy: PackedFloat32Array = [0.0, 0.0, 0.0, 0.0]
var _twist: PackedFloat32Array = [0.0, 0.0, 0.0, 0.0]
var _heading: PackedVector3Array = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _along: PackedVector3Array = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _side: PackedVector3Array = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _arm: PackedVector3Array = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]


func setup(p_spec: CarSpec) -> void:
	spec = p_spec
	mass = spec.mass
	drivetrain = CarDrivetrain.new(spec)
	_sag = [spec.mass * GRAVITY * spec.front_weight * 0.5 / spec.front_spring,
			spec.mass * GRAVITY * (1.0 - spec.front_weight) * 0.5 / spec.rear_spring]
	wheels.clear()
	for i: int in 4:
		var front: bool = i < 2
		var x: float = spec.track * (-0.5 if i % 2 == 0 else 0.5)
		var z: float = spec.wheelbase * (-0.5 if front else 0.5)
		var wheel := CarWheel.new(front, spec.wheel_radius, spec.travel,
				Vector3(x, spec.wheel_radius - static_sag(i), z))
		wheel.exclude(get_rid())
		wheels.append(wheel)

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
	material.friction = 0.5
	physics_material_override = material
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, spec.com_height, spec.wheelbase * (0.5 - spec.front_weight))
	# Boxes of the car's size, pulled in as the weight is not spread to the corners.
	var l: float = spec.length * spec.length
	var w: float = spec.width * spec.width
	var h: float = spec.height * spec.height
	inertia = Vector3((l + h) * 0.75, (l + w) * 0.75, (w + h) * 0.9) * (mass / 12.0)
	_build_collision()


## Compression of a wheel's spring with the car at rest on the level.
func static_sag(wheel: int) -> float:
	return _sag[0 if wheel < 2 else 1]


## Stands the car on a piece of ground: origin of the transform on the ground, -Z the way it faces.
func place(at: Transform3D) -> void:
	global_transform = Transform3D(at.basis.orthonormalized(), at.origin)
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	steer_angle = 0.0
	wheel_angles.fill(0.0)
	braking = false
	drivetrain.reset()
	for i: int in 4:
		wheels[i].clear()
		wheels[i].compression = static_sag(i)
	if spec.id in CarSpec.HAULERS:
		if trailer == null:
			trailer = Semi.new()
			trailer.attach(self)
		elif trailer.coupled:
			trailer.align()
	reset_physics_interpolation()


func forward_speed() -> float:
	return linear_velocity.dot(-global_basis.z)


## On its side or roof.
func is_rolled_over() -> bool:
	return global_basis.y.y < 0.35


func wheels_on_ground() -> int:
	var count: int = 0
	for wheel: WheelProbe in wheels:
		count += int(wheel.contact)
	return count


## The most the front wheels turn at this speed, rad.
func steer_limit(speed: float) -> float:
	var lock: float = deg_to_rad(spec.steer_lock_deg)
	if not speed_sensitive_steering:
		return lock
	var slip: float = lerpf(STEER_SLIP_DEG, STEER_SLIP_FAST_DEG, smoothstep(STEER_FADE.x, STEER_FADE.y, speed))
	return minf(lock, atan(spec.wheelbase * STEER_ACCEL / maxf(speed * speed, 1.0)) + deg_to_rad(slip))


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if spec == null:
		return
	var started: int = Time.get_ticks_usec()
	var dt: float = state.step
	var driver: CarInput = input if input != null else _neutral
	var b: Basis = state.transform.basis
	var origin: Vector3 = state.transform.origin
	var up: Vector3 = b.y
	var forward: Vector3 = -b.z
	var velocity: Vector3 = state.linear_velocity
	var turning: Vector3 = state.angular_velocity
	var speed: float = velocity.dot(forward)
	var com: Vector3 = b * center_of_mass
	body_contacts = state.get_contact_count()

	# How far the car goes to the right of where its nose points, rad.
	var slide: float = atan2(velocity.dot(b.x), speed) if speed > 3.0 else 0.0
	_steer(dt, clampf(driver.steer, -1.0, 1.0), absf(speed), slide)

	var space: PhysicsDirectSpaceState3D = state.get_space_state()
	var grounded: int = 0
	for i: int in 4:
		_heading[i] = forward if wheel_angles[i] == 0.0 else forward.rotated(up, -wheel_angles[i])
		# All four look every step: taking turns, one side met the edge of a bump a step before the other.
		wheels[i].sense(space, origin + b * wheels[i].hub, up, _heading[i], dt)
		grounded += int(wheels[i].contact)

	_load_springs()

	# Engine and gearbox see the driven wheels, and the road by the car's own speed.
	var front_share: float = clampf(spec.drive_front, 0.0, 1.0)
	var driven_speed: float = (wheels[FL].spin + wheels[FR].spin) * 0.5 * front_share \
			+ (wheels[RL].spin + wheels[RR].spin) * 0.5 * (1.0 - front_share)
	drivetrain.hold = grounded < 2
	var drive: float = drivetrain.step(dt, clampf(driver.throttle, 0.0, 1.0), clampf(driver.brake, 0.0, 1.0),
			speed, driven_speed, speed / spec.wheel_radius)
	var pedal: float = drivetrain.brake_pedal
	braking = pedal > 0.02

	# What each tyre stands on and how its patch is moving.
	var radius: float = spec.wheel_radius
	for i: int in 4:
		var wheel: WheelProbe = wheels[i]
		var front: bool = i < 2
		_spin[i] = wheel.spin
		_kappa[i] = wheel.kappa
		_fx[i] = 0.0
		_fy[i] = 0.0
		_held[i] = 0.0
		_alpha[i] = 0.0
		_slow[i] = 0.0
		_grip[i] = 0.0
		_vx[i] = 0.0
		_torque[i] = drive * (front_share if front else 1.0 - front_share) * 0.5
		_brake[i] = pedal * spec.brake_torque * (spec.brake_bias if front else 1.0 - spec.brake_bias) * 0.5
		if driver.handbrake and not front:
			_held[i] = spec.handbrake_torque * 0.5
		if not wheel.contact:
			wheel.load = 0.0
			wheel.kappa = 0.0
			wheel.tan_alpha = 0.0
			wheel.slip_ratio = 0.0
			wheel.slip_angle = 0.0
			_kappa[i] = 0.0
			_held[i] += 1.0
			continue
		var surface: SurfaceSpec = _surface(wheel.point)
		wheel.surface_id = surface.id
		wheel.load = _loads[i]
		var normal: Vector3 = wheel.normal
		_arm[i] = wheel.point - origin
		_along[i] = (_heading[i] - normal * _heading[i].dot(normal)).normalized()
		_side[i] = _along[i].cross(normal)
		var patch: Vector3 = velocity + turning.cross(_arm[i] - com)
		_vx[i] = patch.dot(_along[i])
		_vy[i] = patch.dot(_side[i])
		var static_load: float = maxf(mass * GRAVITY * (spec.front_weight if front else 1.0 - spec.front_weight) * 0.5, 1.0)
		var sensitivity: float = clampf(1.0 - spec.load_sensitivity * (_loads[i] / static_load - 1.0), 0.8, 1.08)
		_grip[i] = surface.grip * (spec.tyre_grip_front if front else spec.tyre_grip_rear) \
				* spec.surface_grip.get(surface.id, 1.0) * sensitivity * _loads[i]
		# A tyre that lets go of hard ground loses more than the bike's surfaces say, so the moment it goes
		# is felt. Loose ground keeps its flat curve.
		_sliding[i] = surface.sliding_grip - SLIDE_LOSS * clampf(1.6 - surface.slip_scale, 0.0, 1.0)
		_peak[i] = spec.peak_slip_ratio * surface.slip_scale
		var peak_angle: float = deg_to_rad(spec.peak_slip_angle_deg) * surface.slip_scale
		var peak_tan: float = tan(peak_angle)
		_slow[i] = 1.0 - smoothstep(1.0, 8.0, absf(_vx[i]))
		var open: float = smoothstep(0.5, 3.0, absf(_vx[i]))
		_limit[i] = lerpf(2.0 * _peak[i], 2.0, open)
		var tan_limit: float = lerpf(2.0 * peak_tan, 2.0, open)
		wheel.tan_alpha = clampf((wheel.tan_alpha + dt * _vy[i] / RELAXATION_SIDE)
				/ (1.0 + dt * absf(_vx[i]) / RELAXATION_SIDE), -tan_limit, tan_limit)
		wheel.slip_angle = atan(wheel.tan_alpha)
		_alpha[i] = -atan(wheel.tan_alpha + SLIP_DAMPING * _slow[i] * _vy[i]) / peak_angle
		_held[i] += surface.rolling_resistance * _loads[i] * radius

	# The wheels and tyres, in small steps as a wheel answers far faster than the car.
	var h: float = dt / SUBSTEPS
	var inertia_wheel: float = spec.wheel_inertia
	var total_ratio: float = drivetrain.ratio()
	var engine: float = spec.engine_inertia * total_ratio * total_ratio
	var engine_axle: PackedFloat32Array = [engine * front_share, engine * (1.0 - front_share)]
	var lock: float = 0.0
	if spec.low_speed_lock:
		lock = minf(1.0, LOCK_RATE * h) * (1.0 - smoothstep(LOCK_FADE.x, LOCK_FADE.y, absf(speed)))
	for step: int in SUBSTEPS:
		for i: int in 4:
			_twist[i] = _torque[i]
			if _grip[i] <= 0.0:
				continue
			var slip_speed: float = _spin[i] * radius - _vx[i]
			_kappa[i] = clampf((_kappa[i] + h * slip_speed / RELAXATION_LONG)
					/ (1.0 + h * absf(_vx[i]) / RELAXATION_LONG), -_limit[i], _limit[i])
			# In units of each peak, so that driving and cornering draw on one circle of grip.
			var sx: float = _alpha[i]
			var sy: float = (_kappa[i] + SLIP_DAMPING * _slow[i] * slip_speed) / _peak[i]
			var amount: float = sqrt(sx * sx + sy * sy)
			if amount < 0.000001:
				continue
			var shape: float
			if amount <= 1.0:
				shape = 1.5 * amount - 0.5 * amount * amount * amount
			else:
				shape = _sliding[i] + (1.0 - _sliding[i]) / (1.0 + (amount - 1.0) * (amount - 1.0))
			var scale: float = _grip[i] * shape / amount
			_fx[i] += sx * scale
			_fy[i] += sy * scale
			_twist[i] -= sy * scale * radius
		# Open differentials: equal torque to both sides; the engine's inertia resists only their mean.
		for axle: int in 2:
			var l: int = axle * 2
			var r: int = l + 1
			var both: float = (_twist[l] + _twist[r]) / (2.0 * inertia_wheel + engine_axle[axle]) * h
			var apart: float = (_twist[l] - _twist[r]) / (2.0 * inertia_wheel) * h
			_spin[l] += both + apart
			_spin[r] += both - apart
		if lock > 0.0:
			var all: float = (_spin[0] + _spin[1] + _spin[2] + _spin[3]) * 0.25
			for i: int in 4:
				_spin[i] = lerpf(_spin[i], all, lock)
		for i: int in 4:
			var stop: float = _held[i]
			# Anti-lock: the foot brake eases off a wheel the further it slips past its best, all the way to
			# nothing, so it settles there without hammering. Under walking pace the brake simply holds.
			if _brake[i] > 0.0:
				var slipping: float = -_kappa[i] * signf(_vx[i]) / _peak[i]
				var eased: float = smoothstep(spec.abs_slip - ABS_BAND, spec.abs_slip + ABS_BAND, slipping)
				stop += _brake[i] * (1.0 - eased * smoothstep(ABS_FADE.x, ABS_FADE.y, absf(_vx[i])))
			var turned: float = inertia_wheel + engine_axle[i >> 1] * 0.5
			# Brakes and drag only ever slow a wheel, never turn it backwards.
			_spin[i] = move_toward(_spin[i], 0.0, stop / turned * h)

	for i: int in 4:
		var wheel: WheelProbe = wheels[i]
		wheel.spin = _spin[i]
		wheel.spin_angle = wrapf(wheel.spin_angle + _spin[i] * dt, -PI, PI)
		if not wheel.contact:
			continue
		wheel.kappa = _kappa[i]
		wheel.slip_ratio = _kappa[i]
		wheel.long_use = minf(absf(_fy[i]) / SUBSTEPS / maxf(_grip[i], 1.0), 1.0)
		state.apply_force(wheel.normal * _loads[i] + _side[i] * (_fx[i] / SUBSTEPS)
				+ _along[i] * (_fy[i] / SUBSTEPS), _arm[i])

	if speed > STEADY_FADE.x and grounded == 4 and not driver.handbrake:
		var held: float = STEADY_SHARE * (_grip[0] + _grip[1] + _grip[2] + _grip[3]) / mass / speed
		var yaw: float = turning.dot(up)
		var excess: float = yaw - clampf(yaw, -held, held)
		state.apply_torque(up * (-excess * inertia.y * STEADY_RATE * smoothstep(STEADY_FADE.x, STEADY_FADE.y, speed)))

	# A driver who steers into a slide is helped to stop the spin, so that a tail that stepped out too far
	# can still be gathered up.
	var sideways: float = velocity.dot(b.x)
	var spin: float = turning.dot(up)
	if speed > 3.0 and grounded == 4 and not driver.handbrake and driver.steer * sideways > 0.0 \
			and spin * sideways > 0.0 and absf(sideways) > speed * CATCH_FROM:
		state.apply_torque(up * (-spin * inertia.y * CATCH_HELP * absf(driver.steer)))

	state.apply_central_force(-velocity * (0.5 * AIR_DENSITY * spec.drag_area * velocity.length()))
	last_step_usec = Time.get_ticks_usec() - started


## Spring, damper, bump stop and anti-roll bar of each wheel, as newtons along the ground's normal.
func _load_springs() -> void:
	var most: float = mass * GRAVITY * MOST_LOAD
	var stop_at: float = spec.travel * 0.75
	for i: int in 4:
		var wheel: WheelProbe = wheels[i]
		if not wheel.contact:
			_loads[i] = 0.0
			continue
		var x: float = wheel.compression
		var v: float = wheel.compression_velocity
		# A damper's valves blow off when it is hit fast: the body's own slow movements are damped in full,
		# the sharp edge of a bump does not come through as a hammer blow.
		var fast: float = absf(v) - DAMPER_KNEE
		if fast > 0.0:
			v = signf(v) * (DAMPER_KNEE + fast * DAMPER_BLOWN)
		_loads[i] = (spec.front_spring if i < 2 else spec.rear_spring) * x \
				+ spec.bump_stop_rate * maxf(x - stop_at, 0.0) \
				+ (spec.bump_damping if v > 0.0 else spec.rebound_damping) * v
	for axle: int in 2:
		var l: int = axle * 2
		var bar: float = (spec.front_anti_roll if axle == 0 else spec.rear_anti_roll) \
				* clampf(wheels[l].compression - wheels[l + 1].compression, -spec.travel, spec.travel)
		_loads[l] += bar
		_loads[l + 1] -= bar
	for i: int in 4:
		_loads[i] = clampf(_loads[i], 0.0, most) if wheels[i].contact else 0.0


## Turns the front wheels towards what is asked, the inner one further so that both roll round the
## same centre.
func _steer(dt: float, asked: float, speed: float, slide: float) -> void:
	var limit: float = steer_limit(speed)
	# Steering into a slide reaches as far as the slide goes, or a spin could never be caught.
	if asked * slide > 0.0:
		limit = minf(limit + maxf(absf(slide) - deg_to_rad(CATCH_PAST), 0.0), deg_to_rad(spec.steer_lock_deg))
	var target: float = asked * limit
	var rate: float = STEER_IN_RATE if absf(target) > absf(steer_angle) and target * steer_angle >= 0.0 \
			else STEER_BACK_RATE
	steer_angle = move_toward(steer_angle, target, rate * dt)
	var t: float = tan(steer_angle)
	var half: float = spec.track * 0.5 * t / spec.wheelbase
	wheel_angles[FL] = atan(t / (1.0 + half))
	wheel_angles[FR] = atan(t / (1.0 - half))


func _surface(at: Vector3) -> SurfaceSpec:
	if ground != null:
		return ground.call(&"surface_at", at)
	return Surfaces.get_surface(Surfaces.FALLBACK)


## For knocks and rolling over only; the wheels carry the car. The ends are cut away underneath so
## that they clear the foot of a hill.
func _build_collision() -> void:
	for child: Node in get_children():
		if child is CollisionShape3D:
			remove_child(child)
			child.queue_free()
	var half: float = spec.length * 0.5 - 0.05
	var axle: float = spec.wheelbase * 0.5
	var low: float = spec.clearance
	if spec.id in CarSpec.HAULERS:
		# The empty fifth-wheel deck must pass under the parked trailer.
		for cab in [false, true]:
			var box := BoxShape3D.new()
			box.size = Vector3(spec.width, spec.height - .94, 2.79) if cab else Vector3(2.32, .58, half * 2)
			var collider := CollisionShape3D.new()
			collider.shape = box
			collider.position = Vector3(0, .94 + box.size.y / 2, -half + 1.395) if cab else Vector3(0, .65, 0)
			add_child(collider)
		return
	var lifted: float = low + (half - axle) * tan(deg_to_rad(28.0))
	var belt: float = spec.height * 0.62
	var points: PackedVector3Array = []
	for x: float in [-spec.width * 0.5, spec.width * 0.5]:
		points.append_array([Vector3(x, low, -axle), Vector3(x, low, axle), Vector3(x, lifted, -half),
				Vector3(x, lifted, half), Vector3(x, belt, -half), Vector3(x, belt, half)])
	_add_hull(points)
	var roof: PackedVector3Array = []
	for x: float in [-1.0, 1.0]:
		roof.append_array([Vector3(x * spec.width * 0.48, belt, -axle * 0.7), Vector3(x * spec.width * 0.48, belt, axle),
				Vector3(x * spec.width * 0.4, spec.height, -axle * 0.2), Vector3(x * spec.width * 0.4, spec.height, axle * 0.7)])
	_add_hull(roof)


func _add_hull(points: PackedVector3Array) -> void:
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	var node := CollisionShape3D.new()
	node.shape = shape
	add_child(node)
