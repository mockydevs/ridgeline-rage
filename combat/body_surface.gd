class_name BodySurface
extends RefCounted
## Where a boot or fist can be seen to touch another rider and bike: a rough skin of the person as
## posed and of the machine under them. Only for what is seen and heard; whether a blow lands, and
## what it does, never depends on it.

## The rider as capsules between posed joints: from, to, radius in m for a 1.78 m rider.
const BODY: Array[Array] = [
	[RiderPose.HIPS, RiderPose.CHEST, 0.12], [RiderPose.CHEST, RiderPose.UPPER_CHEST, 0.13],
	[RiderPose.UPPER_CHEST, RiderPose.NECK, 0.11], [RiderPose.HEAD, RiderPose.HEAD, 0.11],
	[RiderPose.L_UPPER_ARM, RiderPose.L_LOWER_ARM, 0.05], [RiderPose.R_UPPER_ARM, RiderPose.R_LOWER_ARM, 0.05],
	[RiderPose.L_LOWER_ARM, RiderPose.L_HAND, 0.04], [RiderPose.R_LOWER_ARM, RiderPose.R_HAND, 0.04],
	[RiderPose.L_UPPER_LEG, RiderPose.L_LOWER_LEG, 0.075], [RiderPose.R_UPPER_LEG, RiderPose.R_LOWER_LEG, 0.075],
	[RiderPose.L_LOWER_LEG, RiderPose.L_FOOT, 0.055], [RiderPose.R_LOWER_LEG, RiderPose.R_FOOT, 0.055],
]
const SAMPLES: int = 7


## The point of the target's skin nearest `from`, in world space, among those between `low` and
## `high` metres up the attacker's bike and on the attacker's side of them. Null if there are none.
static func nearest(attacker: Transform3D, target: Fighter, from: Vector3, low: float, high: float) -> Variant:
	var down: Transform3D = attacker.affine_inverse()
	var best: Variant = null
	var closest: float = INF
	for capsule: Array in capsules(target):
		for n: int in SAMPLES:
			var centre: Vector3 = (capsule[0] as Vector3).lerp(capsule[1], n / float(SAMPLES - 1))
			var away: Vector3 = from - centre
			var point: Vector3 = centre + away.normalized() * float(capsule[2])
			var height: float = (down * point).y
			var distance: float = from.distance_to(point)
			if height >= low and height <= high and distance < closest:
				closest = distance
				best = point
	return best


## [from, to, radius] of everything there is to touch, in world space.
static func capsules(target: Fighter) -> Array[Array]:
	var out: Array[Array] = []
	var bike: Bike = target.bike
	var frame: Transform3D = bike.global_transform
	var half: float = bike.spec.wheelbase * 0.5
	var tall: float = bike.spec.com_height / 0.9
	# Tank and side panels, engine, tail, and the two wheels.
	for part: Array in [[Vector3(0.0, 0.78 * tall, -0.3), Vector3(0.0, 0.78 * tall, 0.2), 0.13],
			[Vector3(0.0, 0.48 * tall, -0.2), Vector3(0.0, 0.48 * tall, 0.15), 0.13],
			[Vector3(0.0, 0.82 * tall, 0.2), Vector3(0.0, 0.85 * tall, half), 0.08],
			[Vector3(0.0, bike.spec.front_radius, -half), Vector3(0.0, 0.62 * tall, -half + 0.1), 0.05],
			[Vector3(0.0, bike.spec.rear_radius, half), Vector3(0.0, 2.0 * bike.spec.rear_radius - 0.05, half), 0.05]]:
		out.append([frame * (part[0] as Vector3), frame * (part[1] as Vector3), part[2]])
	var figure: RiderFigure = target.figure
	if figure != null and figure.pose != null and figure.ragdoll == null:
		var pose: RiderPose = figure.pose
		var at: Transform3D = figure.global_transform
		for part: Array in BODY:
			out.append([at * pose.joint[part[0]], at * pose.joint[part[1]], float(part[2]) * pose.size])
	return out
