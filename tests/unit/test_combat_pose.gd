extends TestCase
## The rider's body through a punch, a kick, a shove and a block, on every bike and both riders.

const RiderRig: GDScript = preload("res://tests/unit/rider_rig.gd")
const DT: float = 1.0 / 60.0
## State, attack and how far through, at the moment each move is judged.
const HAND: int = RiderPose.L_HAND
const FOOT: int = RiderPose.L_FOOT


## Holds a fighter in one moment of a move and poses the figure until the body has arrived.
func _show(rig: RefCounted, state: Fighter.State, kind: RiderInput.Attack, side: int, through: float,
		steps: int = 30) -> void:
	var fighter: Fighter = Fighter.of(rig.bike)
	fighter.state = state
	fighter.kind = kind
	fighter.side = side
	fighter.state_time = through * fighter.duration()
	for i: int in steps:
		rig.figure.update_pose(DT)


func _make(id: StringName, body: String) -> RefCounted:
	var rig: RefCounted = RiderRig.new(self, id)
	# Fights are fought riding: at a standstill a foot is on the ground.
	rig.bike.linear_velocity = Vector3(0.0, 0.0, -10.0)
	rig.figure.temperament = 1
	rig.figure.set_appearance({"body": body})
	var fighter: Fighter = Fighter.attach(rig.bike, rig.figure)
	fighter.set_physics_process(false)
	rig.figure.set_detail(1)
	for i: int in 10:
		rig.figure.update_pose(DT)
	return rig


## Where a bone is in the figure's space, which is the bike's.
func _at(rig: RefCounted, name: String) -> Vector3:
	return rig.figure.global_transform.affine_inverse() * rig.bone(name).origin


## Distance of the other side's contact from its mount.
func _held(rig: RefCounted, part: int, side: int) -> float:
	var i: int = 0 if side < 0 else 1
	var pose: RiderPose = rig.figure.pose
	if part == HAND:
		return pose.palm_point(i).distance_to(rig.visual.grip_transform(i == 1).origin)
	return pose.sole_point(i).distance_to(rig.visual.peg_transform(i == 1).origin)


func _lengths(rig: RefCounted, label: String) -> void:
	var pose: RiderPose = rig.figure.pose
	for i: int in 2:
		var side: String = "Left" if i == 0 else "Right"
		var arm: float = _at(rig, side + "UpperArm").distance_to(_at(rig, side + "Hand"))
		var leg: float = _at(rig, side + "UpperLeg").distance_to(_at(rig, side + "Foot"))
		check(arm <= pose.arm_length(i) + 0.005, "%s %s arm stretched: %.2f of %.2f" % [label, side, arm, pose.arm_length(i)])
		check(leg <= pose.leg_length(i) + 0.005, "%s %s leg stretched: %.2f of %.2f" % [label, side, leg, pose.leg_length(i)])


func _moves(body: String) -> void:
	for model: BikeModel in BikeCatalog.bikes():
		var rig: RefCounted = _make(model.id, body)
		for side: int in [-1, 1]:
			var i: int = 0 if side < 0 else 1
			var word: String = "Left" if side < 0 else "Right"
			var label: String = "%s %s %s" % [model.id, body, word]
			var hand_before: Vector3 = _at(rig, word + "Hand")
			var foot_before: Vector3 = _at(rig, word + "Foot")

			_show(rig, Fighter.State.STRIKE, RiderInput.Attack.PUNCH, side, 1.0)
			var hand: Vector3 = _at(rig, word + "Hand")
			check((hand.x - hand_before.x) * side > 0.25, "%s punch goes out: %.2f" % [label, (hand.x - hand_before.x) * side])
			check(_held(rig, HAND, -side) < 0.03, "%s punch: other hand off the grip by %.3f" % [label, _held(rig, HAND, -side)])
			check(_held(rig, FOOT, side) < 0.04 and _held(rig, FOOT, -side) < 0.04, "%s punch: feet stay on" % label)
			check((_at(rig, "Head").x) * side > -0.02, "%s punch: trunk goes with it" % label)
			rig.check_joints(label + " punch")
			_lengths(rig, label + " punch")

			_show(rig, Fighter.State.STRIKE, RiderInput.Attack.KICK, side, 1.0)
			var foot: Vector3 = _at(rig, word + "Foot")
			check((foot.x - foot_before.x) * side > 0.3, "%s kick goes out: %.2f" % [label, (foot.x - foot_before.x) * side])
			check(foot.y > 0.3, "%s kick clear of the ground: %.2f" % [label, foot.y])
			check(_held(rig, FOOT, -side) < 0.04, "%s kick: other foot off its peg by %.3f" % [label, _held(rig, FOOT, -side)])
			check(_held(rig, HAND, -1) < 0.03 and _held(rig, HAND, 1) < 0.03,
					"%s kick: hands stay on, %.3f %.3f" % [label, _held(rig, HAND, -1), _held(rig, HAND, 1)])
			rig.check_joints(label + " kick")
			_lengths(rig, label + " kick")

			_show(rig, Fighter.State.STRIKE, RiderInput.Attack.SHOVE, side, 1.0)
			check(_held(rig, HAND, -side) < 0.03, "%s shove: other hand off by %.3f" % [label, _held(rig, HAND, -side)])
			rig.check_joints(label + " shove")
			_lengths(rig, label + " shove")

			_show(rig, Fighter.State.BLOCKING, RiderInput.Attack.NONE, side, 0.0)
			hand = _at(rig, word + "Hand")
			var shoulder: Vector3 = _at(rig, word + "UpperArm")
			var elbow: Vector3 = _at(rig, word + "LowerArm")
			check(hand.y > shoulder.y + 0.1, "%s block: hand %.2f by the head, shoulder %.2f" % [label, hand.y, shoulder.y])
			check(hand.y > elbow.y + 0.1, "%s block: forearm up, %.2f over elbow %.2f" % [label, hand.y, elbow.y])
			check(_held(rig, HAND, -side) < 0.03, "%s block: other hand off by %.3f" % [label, _held(rig, HAND, -side)])
			rig.check_joints(label + " block")
			_lengths(rig, label + " block")

			_show(rig, Fighter.State.IDLE, RiderInput.Attack.NONE, side, 0.0, 60)
			check(_held(rig, HAND, side) < 0.03 and _held(rig, FOOT, side) < 0.04, "%s back on afterwards: %.3f %.3f" % [
					label, _held(rig, HAND, side), _held(rig, FOOT, side)])
		rig.free_all()


func test_every_move_on_every_bike_man() -> void:
	_moves("man")


func test_every_move_on_every_bike_woman() -> void:
	_moves("woman")


## A whole move played at 60 frames a second: nothing may jump.
func test_no_popping_even_when_a_move_is_cut_short() -> void:
	var rig: RefCounted = _make(&"savanna_450", "man")
	var fighter: Fighter = Fighter.of(rig.bike)
	rig.bike.freeze = false # a held bike does not fight; nothing steps the physics here
	var last: Dictionary = {}
	var fastest: float = 0.0
	for move: Array in [[RiderInput.Attack.PUNCH, 1.0], [RiderInput.Attack.KICK, 1.0], [RiderInput.Attack.KICK, 0.28]]:
		fighter._begin(move[0], 1, 0.0)
		var frames: int = 0
		while frames < 100:
			if frames * DT >= move[1] * 0.97 or fighter.state == Fighter.State.IDLE:
				fighter.state = Fighter.State.IDLE
			else:
				for n: int in 2:
					fighter.step(RiderInput.new(), DT * 0.5)
			rig.figure.update_pose(DT)
			for name: String in ["RightHand", "RightFoot", "Head", "LeftHand"]:
				var at: Vector3 = _at(rig, name)
				if last.has(name):
					fastest = maxf(fastest, at.distance_to(last[name]))
				last[name] = at
			frames += 1
	# A boot at 9 m/s covers 0.15 m in a frame.
	check(fastest < 0.2, "most moved in one frame: %.3f m" % fastest)
	check(fastest > 0.04, "and it is quick: %.3f m" % fastest)
	rig.free_all()


func test_distant_riders_skip_it_and_no_fight_changes_nothing() -> void:
	var rig: RefCounted = _make(&"savanna_450", "man")
	var plain: RefCounted = RiderRig.new(self, &"savanna_450", Vector3(10.0, 50.0, 0.0))
	plain.bike.linear_velocity = Vector3(0.0, 0.0, -10.0)
	plain.figure.temperament = 1
	plain.figure.set_appearance({"body": "man"})
	plain.figure.set_detail(1)
	for i: int in 10:
		plain.figure.update_pose(DT)
	rig.figure.on_respawn()
	plain.figure.on_respawn()
	for i: int in 20:
		rig.figure.update_pose(DT)
		plain.figure.update_pose(DT)
	for slot: int in RiderPose.BONES:
		check(rig.figure.pose.joint[slot].is_equal_approx(plain.figure.pose.joint[slot]), "idle fighter: bone %d" % slot)
	rig.figure.set_detail(2)
	var before: Vector3 = _at(rig, "RightHand")
	_show(rig, Fighter.State.STRIKE, RiderInput.Attack.PUNCH, 1, 1.0)
	check(_at(rig, "RightHand").distance_to(before) < 0.05, "a distant rider does not bother")
	rig.free_all()
	plain.free_all()
