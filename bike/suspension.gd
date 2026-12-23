class_name Suspension
extends RefCounted
## Force of one suspension unit, measured at the wheel.


## Newtons pushing wheel and body apart. Compression and its velocity are positive when closing.
static func force(spec: BikeSpec, front: bool, compression: float, compression_velocity: float) -> float:
	if compression <= 0.0:
		return 0.0
	var travel: float = spec.front_travel if front else spec.rear_travel
	var damping: float = spec.compression_damping if compression_velocity > 0.0 else spec.rebound_damping
	var bump_start: float = spec.bump_stop_start * travel
	var into_bump: float = maxf(compression - bump_start, 0.0)
	var ramp: float = maxf(travel - bump_start, 0.001)
	# Added stiffness ramps from zero to bump_stop_rate at full travel and keeps climbing
	# beyond it, so there is no step in force or in stiffness where the stop engages.
	var bump: float = spec.bump_stop_rate * into_bump * into_bump / (2.0 * ramp)
	# Hydraulic bottom-out: damping rises through the same zone, so a hard landing is soaked
	# up instead of being stored in the stop and thrown back.
	var damper: float = damping * (1.0 + into_bump / ramp) * compression_velocity
	# Fast rebound damping must not turn into the wheel pulling on the ground.
	return maxf(spec.spring_rate * compression + bump + damper, 0.0)
