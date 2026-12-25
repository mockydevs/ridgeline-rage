extends TestCase
## The riding pose on every bike: hands on the grips, boots on the pegs, limbs bent like a person's.

const Rig = preload("res://tests/unit/rider_rig.gd")


func test_hands_and_boots_stay_on_all_bikes() -> void:
	var worst_hand: float = 0.0
	var worst_foot: float = 0.0
	for model: BikeModel in BikeCatalog.bikes():
		var rig: Rig = Rig.new(self, model.id)
		var hand: float = 0.0
		var foot: float = 0.0
		for steer: float in [-0.6, -0.3, 0.0, 0.3, 0.6]:
			for squash: float in [0.0, 0.5, 1.0]:
				for stance: int in 3:
					rig.pose_visual(steer, squash)
					rig.input.weight = [0.0, 1.0, -1.0][stance]
					rig.bike.air_time = 1.0 if stance == 2 else 0.0
					rig.figure.on_respawn()
					hand = maxf(hand, rig.hand_error())
					foot = maxf(foot, rig.foot_error())
					rig.check_joints("%s steer %.1f stance %d" % [model.id, steer, stance])
		print("  %-13s hands %.1f mm, boots %.1f mm" % [model.id, hand * 1000.0, foot * 1000.0])
		worst_hand = maxf(worst_hand, hand)
		worst_foot = maxf(worst_foot, foot)
		rig.free_all()
	check_between(worst_hand, 0.0, 0.015, "hand to grip")
	check_between(worst_foot, 0.0, 0.015, "boot to peg")


func test_sits_on_calm_ground_and_stands_when_it_matters() -> void:
	var rig: Rig = Rig.new(self, &"savanna_450")
	rig.figure.on_respawn()
	var seat: float = rig.bike_seat()
	var seated: float = rig.hips().y
	check_between(seated - seat, 0.07, 0.22, "seated hips above the seat")
	rig.bike.air_time = 1.0
	for i: int in 90:
		rig.figure.update_pose(1.0 / 60.0)
	check(rig.hips().y > seated + 0.12, "stands on the pegs in the air")
	rig.bike.air_time = 0.0
	rig.input.weight = -1.0
	for i: int in 90:
		rig.figure.update_pose(1.0 / 60.0)
	var back: float = rig.hips().z
	rig.input.weight = 1.0
	for i: int in 90:
		rig.figure.update_pose(1.0 / 60.0)
	check(back - rig.hips().z > 0.2, "weight input moves the hips fore and aft")
	rig.free_all()


func test_same_pose_at_any_frame_rate() -> void:
	var spots: Array[Vector3] = []
	for rate: int in [30, 144]:
		var rig: Rig = Rig.new(self, &"savanna_450")
		# The same rider both times: each has their own way of swaying, else drawn by chance.
		rig.figure.temperament = 7
		rig.figure.on_respawn()
		rig.input.weight = 1.0
		rig.bike.air_time = 1.0
		for i: int in rate / 3:
			rig.figure.update_pose(1.0 / rate)
		spots.append(rig.hips())
		rig.free_all()
	check_between(spots[0].distance_to(spots[1]), 0.0, 0.02, "hips after a third of a second")


func test_cost_per_frame() -> void:
	var rig: Rig = Rig.new(self, &"savanna_450")
	var usec: Array[float] = []
	var yard_: float = INF
	for level: int in [0, 2]:
		rig.figure.set_detail(level)
		rig.figure.on_respawn()
		# The quickest of many short batches: other work on the machine only ever adds time, and a
		# short batch has a chance to run without any.
		var best: float = INF
		for batch: int in 40:
			var started: int = Time.get_ticks_usec()
			for i: int in 20:
				rig.input.weight = sin((batch * 20 + i) * 0.05)
				rig.figure.update_pose(1.0 / 60.0)
			best = minf(best, (Time.get_ticks_usec() - started) / 20.0)
			yard_ = minf(yard_, yard())
		usec.append(best)
	print("  update_pose %.0f us at full detail, %.0f us at level 2, yard %.0f us" % [usec[0], usec[1], yard_])
	check_between(usec[0], 0.0, 300.0 * slower(yard_), "full detail microseconds")
	check(usec[1] < usec[0] * 0.7, "distant riders are much cheaper")
	rig.free_all()


## High bars must not push the elbows up like wings.
func test_seated_elbows_hang_below_the_shoulders_on_all_bikes() -> void:
	for model: BikeModel in BikeCatalog.bikes():
		var rig: Rig = Rig.new(self, model.id)
		rig.figure.on_respawn()
		for side: String in ["Left", "Right"]:
			var below: float = rig.bone(side + "UpperArm").origin.y - rig.bone(side + "LowerArm").origin.y
			var drop: float = rig.bone(side + "UpperArm").origin.y - rig.bone(side + "Hand").origin.y
			if side == "Left":
				print("  %-13s elbow %.0f mm and wrist %.0f mm below the shoulder" % [model.id, below * 1000.0, drop * 1000.0])
			check(below > 0.05, "%s %s elbow is %.0f mm below the shoulder" % [model.id, side, below * 1000.0])
		rig.free_all()


## A trials bike has nowhere to sit: its rider stands on the pegs even when stopped.
func test_trials_rider_stands_when_stopped() -> void:
	var bends: Dictionary = {}
	for id: StringName in [&"mbuzi_300", &"savanna_450"]:
		var rig: Rig = Rig.new(self, id)
		rig.figure.on_respawn()
		var hip: Vector3 = rig.bone("LeftUpperLeg").origin
		var knee: Vector3 = rig.bone("LeftLowerLeg").origin
		bends[id] = rad_to_deg((knee - hip).angle_to(rig.bone("LeftFoot").origin - knee))
		rig.free_all()
	print("  knees bent %s" % bends)
	check(bends[&"mbuzi_300"] < 70.0, "legs fairly straight on the trials bike")
	check(bends[&"savanna_450"] > 70.0, "but seated where there is a seat")


## Bars kicked away from under a trunk that is slower: a shoulder follows first, the body only for the rest.
func test_kicked_bars_do_not_jerk_the_hips() -> void:
	var rig: Rig = Rig.new(self, &"savanna_450")
	rig.figure.temperament = 7
	rig.figure.on_respawn()
	rig.bike.air_time = 1.0
	for i: int in 90:
		rig.figure.update_pose(1.0 / 60.0)
	var pose: RiderPose = rig.figure.pose
	var intent: RiderPose.Intent = rig.figure.intent
	var mounts: RiderPose.Mounts = rig.figure._mounts
	var grips: Array[Transform3D] = [mounts.grips[0], mounts.grips[1]]
	var start := Vector3.ZERO
	var last := Vector3.ZERO
	var jerk: float = 0.0
	var free: float = 0.0 ## m of kick the hips do not notice
	for step: int in 400:
		var kick := Vector3(0.0, 0.0, -0.001 * step)
		for side: int in 2:
			mounts.grips[side] = Transform3D(grips[side].basis, grips[side].origin + kick)
			intent.grip_lag[side] = -kick
		pose.solve(intent, mounts)
		var hips: Vector3 = pose.joint[RiderPose.HIPS]
		if step == 0:
			start = hips
		else:
			jerk = maxf(jerk, hips.distance_to(last))
		last = hips
		if hips.distance_to(start) < 0.01:
			free = step * 0.001
	print("  bars kicked %.0f mm before the hips move 10, then at most %.1f mm for each one" % [free * 1000.0, jerk * 1000.0])
	check(jerk < 0.004, "no sudden step")
	check_between(free, 0.225, 0.35, "arms and shoulders give first")
	rig.free_all()


func test_frame_handles_parallel_hint_and_zero_length_leg_save() -> void:
	var b: Basis = RiderPose._frame(Vector3.RIGHT, Vector3.RIGHT)
	check(b.is_finite() and absf(b.determinant() - 1.0) < 0.001, "parallel hint still produces orthonormal basis")

	var rig: Rig = Rig.new(self, &"savanna_450")
	var pose: RiderPose = rig.figure.pose
	var mounts: RiderPose.Mounts = rig.figure._mounts
	var intent := RiderPose.Intent.new()
	intent.dab = 1.0
	var seated_hips: Vector3 = pose._place_hips(intent, mounts, [mounts.pegs[0], mounts.pegs[1]])
	var socket: Vector3 = seated_hips + pose.rest[RiderPose.R_UPPER_LEG] - pose.rest[RiderPose.HIPS]
	var placed: Vector3 = pose._place_hips(intent, mounts, [mounts.pegs[0], socket])
	check(placed.is_finite(), "soft-floor leg pull with zero distance stays finite")
	rig.free_all()
