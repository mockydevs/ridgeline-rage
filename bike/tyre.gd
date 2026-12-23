class_name Tyre
extends RefCounted
## Grip of one tyre under combined braking/driving and cornering slip.


## x = sideways force (+ right), y = forward force (+ forward), newtons.
static func force(spec: BikeSpec, surface: SurfaceSpec, front: bool, load: float, slip_ratio: float, slip_angle: float) -> Vector2:
	if load <= 0.0:
		return Vector2.ZERO
	var peak_ratio: float = spec.peak_slip_ratio * surface.slip_scale
	var peak_angle: float = deg_to_rad(spec.peak_slip_angle_deg) * surface.slip_scale
	# In units of each peak, so both kinds of slip draw on one grip budget.
	# The sideways part is negated because the tyre pushes against the patch's motion.
	var slip := Vector2(-slip_angle / peak_angle, slip_ratio / peak_ratio)
	var amount: float = slip.length()
	if amount < 0.000001:
		return Vector2.ZERO
	var grip: float = surface.grip * (spec.grip_front if front else spec.grip_rear) \
			* spec.surface_grip.get(surface.id, 1.0)
	return slip / amount * (grip * load * _curve(amount, surface.sliding_grip))


## Fraction of peak grip at a slip measured in peaks. Both halves are flat at s = 1,
## so the joint is smooth.
static func _curve(s: float, sliding: float) -> float:
	if s <= 1.0:
		return 1.5 * s - 0.5 * s * s * s
	var past: float = s - 1.0
	return sliding + (1.0 - sliding) / (1.0 + past * past)
