extends TestCase
## Each riding situation reads as its own posture, and hands and boots stay put in all of them.

const Rig = preload("res://tests/unit/rider_rig.gd")


## Puts the frozen bike into a situation and lets the rider settle into it.
func _ride(rig: Rig, speed: float, pitch: float, lean: float, front: bool, rear: bool, brake: float, weight: float) -> void:
	rig.bike.basis = Basis(Vector3.BACK, -lean) * Basis(Vector3.RIGHT, pitch)
	rig.visual.global_transform = rig.bike.global_transform
	rig.bike.front_wheel.contact = front
	rig.bike.rear_wheel.contact = rear
	rig.bike.linear_velocity = -rig.bike.basis.z * speed
	rig.input.front_brake = brake
	rig.input.weight = weight
	rig.bike.air_time = 0.0 if front or rear else 1.0
	rig.figure.on_respawn()
	for i: int in 60:
		rig.figure.update_pose(1.0 / 60.0)


func _spot(rig: Rig, bone: String) -> Vector3:
	return rig.figure.global_transform.affine_inverse() * rig.bone(bone).origin


func _sample(rig: Rig, label: String) -> Dictionary:
	check_between(rig.hand_error(), 0.0, 0.015, label + " hands")
	if label != "corner":
		check_between(rig.foot_error(), 0.0, 0.015, label + " boots")
	rig.check_joints(label)
	var hips: Vector3 = _spot(rig, "Hips")
	var chest: Vector3 = _spot(rig, "Neck")
	# Lean of the trunk from true vertical, forwards positive.
	var world: Vector3 = rig.figure.global_basis * (chest - hips)
	return {"hips": hips, "trunk": atan2(-world.z, world.y), "right_elbow": _spot(rig, "RightLowerArm"),
			"right_foot": _spot(rig, "RightFoot")}


func test_postures_differ_the_way_riders_do() -> void:
	# Everybody rides a little differently: always the same few, or chance decides.
	for temperament: int in [0, 37, 111, 222]:
		_postures(temperament)


func _postures(temperament: int) -> void:
	var rig: Rig = Rig.new(self, &"savanna_450")
	rig.figure.temperament = temperament
	rig.figure.on_respawn()
	_ride(rig, 8.0, 0.0, 0.0, true, true, 0.0, 0.0)
	var cruise: Dictionary = _sample(rig, "cruise")
	_ride(rig, 8.0, 0.55, 0.0, false, true, 0.0, -0.6)
	var wheelie: Dictionary = _sample(rig, "wheelie")
	_ride(rig, 7.0, 0.5, 0.0, true, true, 0.0, 0.6)
	var climb: Dictionary = _sample(rig, "climb")
	_ride(rig, 7.0, -0.45, 0.0, true, true, 0.0, -0.8)
	var descent: Dictionary = _sample(rig, "descent")
	_ride(rig, 14.0, 0.0, 0.0, true, true, 1.0, -0.6)
	var braking: Dictionary = _sample(rig, "braking")
	_ride(rig, 14.0, 0.0, 0.0, false, false, 0.0, 0.0)
	var flight: Dictionary = _sample(rig, "flight")
	_ride(rig, 16.0, 0.0, 0.6, true, true, 0.0, 0.0)
	var corner: Dictionary = _sample(rig, "corner")

	check(wheelie["hips"].z - cruise["hips"].z > 0.03 and wheelie["hips"].y - cruise["hips"].y > 0.1,
			"wheelie: up and back %s from %s" % [wheelie["hips"], cruise["hips"]])
	check(climb["trunk"] - wheelie["trunk"] > 0.15, "climb: chest goes forward %.2f against %.2f" % [climb["trunk"], wheelie["trunk"]])
	check(climb["trunk"] > 0.15, "climb: trunk ahead of vertical %.2f" % climb["trunk"])
	check(descent["hips"].z - cruise["hips"].z > 0.3, "descent: hips far back")
	check(braking["hips"].z - cruise["hips"].z > 0.12, "braking: weight back")
	check(flight["hips"].y - cruise["hips"].y > 0.1, "flight: standing")
	check(corner["right_foot"].z < cruise["right_foot"].z - 0.2, "fast corner: inside leg forward")
	check(corner["right_foot"].y > 0.2, "fast corner: inside boot clear of the ground")
	rig.free_all()


func test_upright_bikes_sit_up_and_motocrossers_attack() -> void:
	var trunk: Dictionary = {}
	for id: StringName in [&"tumaini_150", &"duma_450"]:
		var rig: Rig = Rig.new(self, id)
		_ride(rig, 10.0, 0.0, 0.0, true, true, 0.0, 0.0)
		trunk[id] = _sample(rig, String(id))["trunk"]
		rig.free_all()
	check(trunk[&"duma_450"] - trunk[&"tumaini_150"] > 0.08, "motocross leans further forward: %.2f, boda %.2f"
			% [trunk[&"duma_450"], trunk[&"tumaini_150"]])


func test_hands_and_feet_can_let_go() -> void:
	var rig: Rig = Rig.new(self, &"savanna_450")
	_ride(rig, 10.0, 0.0, 0.0, false, false, 0.0, 0.0)
	var intent: RiderPose.Intent = rig.figure.intent
	var mounts: RiderPose.Mounts = rig.figure._mounts
	var hand: Vector3 = mounts.grips[1].origin + Vector3(0.15, 0.2, 0.1)
	var foot: Vector3 = mounts.pegs[0] + Vector3(-0.3, 0.25, 0.1)
	intent.hand_free = Vector2(0.0, 1.0)
	intent.hand_at[1] = hand
	intent.foot_free = Vector2(1.0, 0.0)
	intent.foot_at[0] = foot
	rig.figure.pose.solve(intent, mounts)
	check_between(rig.figure.pose.palm_point(1).distance_to(hand), 0.0, 0.02, "free hand goes where sent")
	check_between(rig.figure.pose.sole_point(0).distance_to(foot), 0.0, 0.02, "free boot goes where sent")
	check_between(rig.figure.pose.palm_point(0).distance_to(mounts.grips[0].origin), 0.0, 0.015, "the other hand holds on")
	rig.free_all()


func test_the_chest_comes_forward_with_speed() -> void:
	for id: StringName in [&"savanna_450", &"tumaini_150"]:
		var rig: Rig = Rig.new(self, id)
		_ride(rig, 3.0, 0.0, 0.0, true, true, 0.0, 0.0)
		var slow: Dictionary = _sample(rig, "%s slow" % id)
		_ride(rig, 18.0, 0.0, 0.0, true, true, 0.0, 0.0)
		var fast: Dictionary = _sample(rig, "%s fast" % id)
		check(fast["trunk"] - slow["trunk"] > (0.1 if id == &"savanna_450" else 0.02),
				"%s leans into the wind: %.2f, slow %.2f" % [id, fast["trunk"], slow["trunk"]])
		var shoulder: Vector3 = _spot(rig, "RightUpperArm")
		check(fast["right_elbow"].y < shoulder.y, "%s elbows are no wings" % id)
		rig.free_all()


## A gear change dips one end and lifts the other; rough ground shakes them together or one alone.
func test_rocking_is_not_rough_ground() -> void:
	for rough: bool in [false, true]:
		var rig: Rig = Rig.new(self, &"savanna_450")
		_ride(rig, 12.0, 0.0, 0.0, true, true, 0.0, 0.0)
		var front: float = rig.bike.front_wheel.compression
		var rear: float = rig.bike.rear_wheel.compression
		var most: float = 0.0
		for i: int in 90:
			var moved: float = 0.02 * sin(i * 0.5)
			rig.bike.front_wheel.compression = front + moved
			rig.bike.rear_wheel.compression = rear + (moved if rough else -moved)
			rig.bike.linear_velocity.y = 0.001 * (i % 2)
			rig.figure.update_pose(1.0 / 60.0)
			most = maxf(most, rig.figure.intent.stand)
		if rough:
			check(most > 0.5, "stands up for rough ground: %.2f" % most)
		else:
			check(most < 0.1, "stays seated as the bike rocks: %.2f" % most)
		rig.free_all()


## Over bumps the bike pitches; a standing rider's head and hips keep their place over the pegs.
func test_the_bike_pitches_under_a_standing_rider() -> void:
	# Everybody holds themselves a little differently.
	for who: int in 6:
		_stand_through_pitching(who * 37)


func _stand_through_pitching(temperament: int) -> void:
	var rig: Rig = Rig.new(self, &"savanna_450")
	rig.figure.temperament = temperament
	rig.figure.on_respawn()
	_ride(rig, 9.0, 0.0, 0.0, true, true, 0.0, 0.0)
	var intent: RiderPose.Intent = rig.figure.intent
	intent.stand = 1.0
	var heads: Array[float] = []
	var trunks: Array[float] = []
	for pitch: float in [-0.2, 0.0, 0.25]:
		intent.tilt = pitch
		var pose: RiderPose = rig.figure.pose
		pose.solve(intent, rig.figure._mounts)
		var up := Basis(Vector3.RIGHT, pitch)
		var trunk: Vector3 = up * (pose.joint[RiderPose.NECK] - pose.joint[RiderPose.HIPS])
		heads.append(-(up * (pose.joint[RiderPose.HEAD] - rig.figure._mounts.pegs[0])).z)
		trunks.append(atan2(-trunk.z, trunk.y))
		for side: int in 2:
			check(pose.palm_point(side).distance_to(rig.figure._mounts.grips[side].origin) < 0.015, "%d holds on at %.2f" % [temperament, pitch])
			var elbow: Vector3 = up * (pose.joint[RiderPose.L_LOWER_ARM + side] - pose.joint[RiderPose.L_UPPER_ARM + side])
			check(elbow.y < -0.02, "%d no wings at %.2f: elbow %.2f m above the shoulder" % [temperament, pitch, elbow.y])
	# Rocking with the bike the head would go 0.55 m to and fro.
	check(heads.max() - heads.min() < 0.2, "the head stays over the pegs: %s" % [heads])
	check(trunks.max() - trunks.min() < 0.2, "the trunk keeps its angle: %s" % [trunks])
	rig.free_all()


func test_a_skipping_front_wheel_is_no_wheelie() -> void:
	var rig: Rig = Rig.new(self, &"savanna_450")
	_ride(rig, 9.0, 0.3, 0.0, true, true, 0.0, 0.0)
	rig.bike.front_wheel.contact = false
	for i: int in 9:
		rig.figure.update_pose(1.0 / 60.0)
	check(rig.figure.intent.wheelie < 0.05, "a moment off the ground: %.2f" % rig.figure.intent.wheelie)
	for i: int in 60:
		rig.figure.update_pose(1.0 / 60.0)
	check(rig.figure.intent.wheelie > 0.8, "held up, it is one: %.2f" % rig.figure.intent.wheelie)
	rig.free_all()


## The hardest change of speed of the head in the bike's space, m/s^2, while something happens frame by frame.
func _hardest_knock(rig: Rig, frames: int, happens: Callable) -> float:
	var last: Vector3 = rig.figure.pose.joint[RiderPose.HEAD]
	var speed := Vector3.ZERO
	var hardest: float = 0.0
	for i: int in frames:
		happens.call(i)
		var now: Vector3 = rig.figure.pose.joint[RiderPose.HEAD]
		# The first step only gets it going.
		if i > 1:
			hardest = maxf(hardest, ((now - last) * 60.0 - speed).length() * 60.0)
		speed = (now - last) * 60.0
		last = now
	return hardest


func test_a_kick_of_the_bars_ends_in_the_elbows() -> void:
	var rig: Rig = Rig.new(self, &"savanna_450")
	rig.figure.temperament = 0
	_ride(rig, 15.0, -0.2, 0.55, true, true, 0.0, -0.42)
	var straight: Transform3D = rig.visual._steer.transform
	var intent: RiderPose.Intent = rig.figure.intent
	# As measured on the trail, and there every frame: half up, the weight back, downhill into a bend.
	# The outer arm is then all but straight and has nothing to give.
	var solve := func(steer: float) -> void:
		rig.visual._steer.transform = straight * Transform3D(Basis(Vector3.UP, steer))
		rig.figure.update_pose(1.0 / 60.0)
		intent.stand = 0.41
		intent.tilt = -0.2
		intent.weight = -0.42
		intent.absorb = 0.04
		rig.figure.pose.solve(intent, rig.figure._mounts)
	for i: int in 5:
		solve.call(0.0)
	var pose: RiderPose = rig.figure.pose
	var most: float = 0.0
	for turned: int in [-1, 1]:
		var kick: Array[float] = [0.03, 0.09, 0.13, 0.08, 0.02]
		most = maxf(most, _hardest_knock(rig, 20, func(i: int) -> void:
			solve.call(turned * (kick[i - 3] if i >= 3 and i < 8 else 0.0))
			for side: int in 2:
				check(pose.palm_point(side).distance_to(rig.figure._mounts.grips[side].origin) < 0.015, "the hands stay on the bars")))
	check(most < 9.0, "the bars knock the head: %.0f m/s2" % most)
	rig.free_all()


func test_a_deep_dip_is_cushioned() -> void:
	var rig: Rig = Rig.new(self, &"savanna_450")
	rig.figure.temperament = 0
	_ride(rig, 15.0, 0.0, 0.55, true, true, 0.0, 0.0)
	var intent: RiderPose.Intent = rig.figure.intent
	intent.stand = 0.36
	# The legs give way at a steady 1.1 m/s: any knock comes from the body's own stops.
	var knock: float = _hardest_knock(rig, 11, func(i: int) -> void:
		intent.absorb = 0.02 - 0.018 * i
		rig.figure.pose.solve(intent, rig.figure._mounts))
	check(knock < 100.0, "the body strikes bottom: %.0f m/s2" % knock)
	rig.free_all()


## After a near fall the right foot is down, after a stop the left one: taken up as the bike rolls off.
## Pulled up at full speed at once it jolted the head with 240 m/s2.
func test_a_foot_taken_up_does_not_jolt_the_body() -> void:
	for side: int in [-1, 1]:
		var rig: Rig = Rig.new(self, &"savanna_450")
		rig.figure.temperament = 0
		_ride(rig, 0.8, 0.0, 0.0, true, true, 0.0, -0.5)
		var reactions: RiderReactions = rig.figure.reactions
		var most: Array[float] = [0.0]
		var knock: float = _hardest_knock(rig, 90, func(i: int) -> void:
			# Rolling off: faster by and by.
			rig.bike.linear_velocity = -rig.bike.basis.z * (0.8 + 0.02 * i)
			if i < 40:
				reactions._dab_wanted = side
				reactions._dab_left = 0.05
			rig.figure.update_pose(1.0 / 60.0)
			most[0] = maxf(most[0], reactions.dab * side))
		check(most[0] > 0.9, "side %d: the foot was down: %.2f" % [side, most[0]])
		check(absf(reactions.dab) < 0.1, "side %d: and is up again: %.2f" % [side, reactions.dab])
		check(knock < 65.0, "side %d: the head jolts: %.0f m/s2" % [side, knock])
		rig.free_all()


## Standing on the pegs, the bike comes up 14 cm under the rider and drops away again, as fast as on
## Mai Mahiu at 58 km/h. The arms once folded so far that the chest fell onto the bars: 140 m/s2.
func test_a_standing_rider_floats_over_a_bump() -> void:
	var rig: Rig = Rig.new(self, &"savanna_450")
	rig.figure.temperament = 0
	_ride(rig, 15.0, 0.0, 1.0, true, true, 0.0, 0.0)
	var intent: RiderPose.Intent = rig.figure.intent
	intent.stand = 1.0
	var least: Array[float] = [1.0]
	var knock: float = _hardest_knock(rig, 30, func(i: int) -> void:
		intent.absorb = -0.07 * (1.0 - cos(TAU * clampf((i - 5) / 18.0, 0.0, 1.0)))
		rig.figure.pose.solve(intent, rig.figure._mounts)
		var joint: Array = rig.figure.pose.joint
		var arm: float = (joint[RiderPose.L_HAND] as Vector3).distance_to(joint[RiderPose.L_UPPER_ARM])
		least[0] = minf(least[0], arm / rig.figure.pose.arm_length(0)))
	check(knock < 55.0, "the chest drops onto the bars: %.0f m/s2" % knock)
	check(least[0] < 0.62, "the elbows give too: %.2f" % least[0])
	rig.free_all()
