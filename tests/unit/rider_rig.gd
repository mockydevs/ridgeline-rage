extends RefCounted
## A frozen bike with its visual and rider, for posing without riding.

var case: TestCase
var bike: Bike
var visual: BikeVisual
var figure: RiderFigure
var input: RiderInput = RiderInput.new()


func _init(p_case: TestCase, id: StringName, at: Vector3 = Vector3(0.0, 50.0, 0.0)) -> void:
	case = p_case
	var build: BikeBuild = BikeBuild.stock(id)
	var spec: BikeSpec = build.effective_spec()
	bike = Bike.new()
	bike.setup(spec)
	bike.input = input
	bike.freeze = true
	bike.position = at
	case.tree.root.add_child(bike)
	# It stands on its springs, as it does under its own weight.
	bike.front_wheel.compression = bike._static_sag(true)
	bike.rear_wheel.compression = bike._static_sag(false)
	visual = BikeVisual.new()
	bike.add_child(visual)
	visual.set_detail(2)
	visual.build(spec, build.effective_look())
	figure = RiderFigure.new()
	case.tree.root.add_child(figure)
	figure.setup(bike, visual)


func pose_visual(steer: float, squash: float) -> void:
	visual.pose(steer, squash * bike.spec.front_travel, squash * bike.spec.rear_travel, 1.0, 1.0)


func bike_seat() -> float:
	return visual.seat_transform().origin.y


func hips() -> Vector3:
	return figure.pose.joint[RiderPose.HIPS]


## World position of a bone, read from the skeleton itself.
func bone(name: String) -> Transform3D:
	var skeleton: Skeleton3D = figure.pose.skeleton
	return skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(name))


## Distance from each palm to its grip, using the bones as the skeleton has them.
func hand_error() -> float:
	return _error("Hand", figure.pose.palm_point, func(right: bool) -> Vector3: return visual.grip_transform(right).origin)


func foot_error() -> float:
	return _error("Foot", figure.pose.sole_point, func(right: bool) -> Vector3: return visual.peg_transform(right).origin)


func _error(part: String, point: Callable, mount: Callable) -> float:
	var worst: float = 0.0
	for side: int in 2:
		var slot: int = (RiderPose.L_HAND if part == "Hand" else RiderPose.L_FOOT) + side
		# The contact point is rigid with the bone: carry it over from the solver to the real bone.
		var believed := Transform3D(figure.pose.turn[slot], figure.pose.joint[slot])
		var local: Vector3 = believed.affine_inverse() * (point.call(side) as Vector3)
		var actual: Transform3D = figure.global_transform.affine_inverse() * bone(("Left" if side == 0 else "Right") + part)
		var turned: Basis = actual.basis.orthonormalized() * figure.pose._rest_basis[slot].transposed()
		var at: Vector3 = actual.origin + turned * local
		worst = maxf(worst, at.distance_to(mount.call(side == 1) as Vector3))
	return worst


## Knees bend forwards and elbows outwards and back, within a human range.
func check_joints(label: String) -> void:
	var inverse: Transform3D = figure.global_transform.affine_inverse()
	for side: String in ["Left", "Right"]:
		var s: float = -1.0 if side == "Left" else 1.0
		var hip: Vector3 = inverse * bone(side + "UpperLeg").origin
		var knee: Vector3 = inverse * bone(side + "LowerLeg").origin
		var ankle: Vector3 = inverse * bone(side + "Foot").origin
		var knee_bend: float = rad_to_deg((knee - hip).angle_to(ankle - knee))
		case.check(knee_bend >= 2.0 and knee_bend <= 150.0, "%s %s knee bent %.0f deg" % [label, side, knee_bend])
		var bulge: Vector3 = knee - Geometry3D.get_closest_point_to_segment_uncapped(knee, hip, ankle)
		case.check(bulge.z < 0.0 or bulge.y > 0.05, "%s %s knee points backwards %s" % [label, side, bulge])
		case.check(knee.x * s > 0.05, "%s %s knee crosses the bike: x %.2f" % [label, side, knee.x])
		var shoulder: Vector3 = inverse * bone(side + "UpperArm").origin
		var elbow: Vector3 = inverse * bone(side + "LowerArm").origin
		var wrist: Vector3 = inverse * bone(side + "Hand").origin
		var elbow_bend: float = rad_to_deg((elbow - shoulder).angle_to(wrist - elbow))
		case.check(elbow_bend >= 5.0 and elbow_bend <= 150.0, "%s %s elbow bent %.0f deg" % [label, side, elbow_bend])
		var point: Vector3 = elbow - Geometry3D.get_closest_point_to_segment_uncapped(elbow, shoulder, wrist)
		case.check(point.x * s > 0.0, "%s %s elbow folds inwards %s" % [label, side, point])


func free_all() -> void:
	figure.free()
	bike.free()
