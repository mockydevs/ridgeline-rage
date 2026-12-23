extends TestCase
## The woman rider: her own body and kit on the same bones, riding every bike and getting up again.

const Rig = preload("res://tests/unit/rider_rig.gd")
const WOMAN: Dictionary = {"body": "woman"}


func _rest(figure: RiderFigure, slot: int) -> Vector3:
	return figure.pose.rest[slot]


func _loads(figure: RiderFigure) -> int:
	return figure.find_children("*", "Skeleton3D", true, false).filter(
			func(node: Node) -> bool: return not node.is_queued_for_deletion()).size()


func test_body_is_her_own() -> void:
	var rig: Rig = Rig.new(self, &"nyati_650")
	var man_wide: float = _rest(rig.figure, RiderPose.L_UPPER_ARM + 1).x
	var man_high: float = _rest(rig.figure, RiderPose.HEAD).y
	rig.figure.set_appearance(WOMAN)
	check(rig.figure.look.body == "woman", "look says who rides")
	check(_loads(rig.figure) == 1, "the other model is gone")
	check(_rest(rig.figure, RiderPose.L_UPPER_ARM + 1).x < man_wide - 0.02, "narrower shoulders")
	check(_rest(rig.figure, RiderPose.HEAD).y < man_high - 0.05, "shorter")
	var crown: float = 0.0
	for level: int in 3:
		var head := rig.figure.find_child("Head_LOD%d" % level, true, false) as MeshInstance3D
		check(head != null, "head at level %d" % level)
		if head != null:
			crown = head.get_aabb().end.y
			check_between(crown, 1.68, 1.76, "crown at level %d" % level)
		var suit := rig.figure.find_child("Rider_LOD%d" % level, true, false) as MeshInstance3D
		check_between(suit.get_aabb().position.y, -0.01, 0.01, "soles on the ground at level %d" % level)
	rig.figure.set_appearance({"body": "robot"})
	check(rig.figure.look.body == "man", "unknown bodies fall back")
	check_near(_rest(rig.figure, RiderPose.HEAD).y, man_high, 0.001, "and back to the first model")
	rig.free_all()


func test_colours_can_still_be_chosen() -> void:
	var look: RiderLook = RiderFigure.look_from({"body": "woman", "jersey": "ff8800"})
	check(look.jersey.is_equal_approx(Color(1.0, 0.533333, 0.0)), "chosen jersey")
	check(look.trousers.is_equal_approx(RiderLook.for_body("woman").trousers), "the rest is her own kit")


func test_reaches_grips_and_pegs_on_all_bikes() -> void:
	for model: BikeModel in BikeCatalog.bikes():
		var rig: Rig = Rig.new(self, model.id)
		rig.figure.set_appearance(WOMAN)
		var hand: float = 0.0
		var foot: float = 0.0
		for steer: float in [-0.6, 0.0, 0.6]:
			for turn: int in 24:
				var stance: int = turn % 3
				# Every rider sits a little differently: try eight of them.
				rig.figure.temperament = turn / 3
				rig.pose_visual(steer, 0.5)
				rig.input.weight = [0.0, 1.0, -1.0][stance]
				rig.bike.air_time = 1.0 if stance == 2 else 0.0
				rig.figure.on_respawn()
				hand = maxf(hand, rig.hand_error())
				foot = maxf(foot, rig.foot_error())
				rig.check_joints("%s steer %.1f stance %d" % [model.id, steer, stance])
		print("  %-13s hands %.1f mm, boots %.1f mm" % [model.id, hand * 1000.0, foot * 1000.0])
		check_between(hand, 0.0, 0.015, "%s hand to grip" % model.id)
		check_between(foot, 0.0, 0.015, "%s boot to peg" % model.id)
		rig.free_all()


func test_falls_and_rides_on() -> void:
	var session := RideSession.new()
	tree.root.add_child(session)
	await tree.physics_frame
	(session._rider as RiderFigure).set_appearance(WOMAN)
	await physics_steps(120)
	var state: BikeState = session.bike.get_state()
	state.linear_velocity += Vector3(0.0, 2.0, -12.0)
	state.angular_velocity = session.bike.global_basis.z * 8.0
	session.bike.apply_state(state)
	var crashed: bool = false
	var ran: bool = false
	var steps: int = 0
	while steps < 1700 and not (crashed and session.crash_stage == RideSession.Crash.NONE):
		await tree.physics_frame
		steps += 1
		crashed = crashed or session.crash_stage != RideSession.Crash.NONE
		ran = ran or session.crash_stage == RideSession.Crash.RECOVERING
	check(crashed, "falls")
	check(session.crash_stage == RideSession.Crash.NONE, "rides again")
	check(ran, "by getting up and walking back, not by being put there")
	session.free()
