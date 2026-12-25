extends TestCase
## Somebody who was knocked over is helped up by whoever is near.

const STEP: float = 1.0 / 120.0

var made: Array[Person] = []


func _somebody(number: int, at: Vector3) -> Reaction:
	var person := Person.new()
	tree.root.add_child(person)
	person.setup(number)
	person.set_process(false)
	person.global_position = at
	person.motion.starts(1.0)
	person.pose(STEP)
	made.append(person)
	var one := Reaction.new(person, number)
	one.steady = 1.4
	return one


func _floor() -> StaticBody3D:
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200.0, 1.0, 200.0)
	shape.shape = box
	shape.position.y = -0.5
	ground.add_child(shape)
	tree.root.add_child(ground)
	return ground


func _clear() -> void:
	for person: Person in made:
		person.free()
	made.clear()


func _joint(one: Reaction, bone: String) -> Vector3:
	return one.person.global_transform * one.person.joint(bone)


func test_somebody_comes_goes_down_and_helps_them_up() -> void:
	var ground: StaticBody3D = _floor()
	for number: int in 4:
		var fallen: Reaction = _somebody(number, Vector3.ZERO)
		var other: Reaction = _somebody(number + 3, Vector3(4.5, 0.0, 1.5).rotated(Vector3.UP, number * 1.7))
		await physics_steps(2)
		fallen.knock(Vector3(3.5, 0.8, 0.0).rotated(Vector3.UP, number * 2.0), Vector3(-2.0, 0.0, 0.0))
		var help: Helping = null
		var time: float = 0.0
		var stages: Dictionary = {}
		var lowest: float = INF
		var gap: float = INF
		var quickest: float = 0.0
		var feet: float = 0.0
		var hand := Vector3.INF
		while time < 25.0 and (help == null or not help.over):
			await tree.process_frame
			time += STEP
			if help == null and time > 0.9:
				help = Helping.begin(other, fallen)
			fallen.step(STEP, Vector3.ZERO, null)
			fallen.person.pose(STEP)
			if help != null:
				other.step(STEP, help.wish(), null, help.face())
				stages[help.stage] = true
			# The pose of the last frame with the hands led, before the next one is laid out.
			var now: Vector3 = other.person.global_transform.affine_inverse() * _joint(other, "RightHand")
			if hand != Vector3.INF and help != null and help.stage != Helping.Stage.COMES:
				quickest = maxf(quickest, now.distance_to(hand) / STEP)
				if OS.has_environment("LOUD") and now.distance_to(hand) / STEP > 4.0: print("   t %.2f stage %d %.1f m/s at %s hold %.2f aim %s" % [time, help.stage, now.distance_to(hand) / STEP, now, help._hold, help._at[1].value])
			hand = now
			lowest = minf(lowest, _joint(other, "Hips").y)
			if help != null and help.stage == Helping.Stage.LIFTS:
				var called: String = ["Left", "Right"][help._near]
				var arm: Vector3 = _joint(fallen, called + "UpperArm").lerp(_joint(fallen, called + "LowerArm"), 0.6)
				gap = minf(gap, _joint(other, ["LeftMiddleProximal", "RightMiddleProximal"][help._hand]).distance_to(arm))
				feet = maxf(feet, absf(_joint(other, "LeftFoot").y - other.person.ankle))
			other.person.pose(STEP)
		print("  %d: %.1f s, stages %s, hips down to %.2f, hand %.3f from the arm, %.1f m/s, feet off by %.3f" % [number, time, stages.keys(), lowest, gap, quickest, feet])
		check(help.over and stages.size() == 5, "%d: all of it, one after the other: %s" % [number, stages.keys()])
		check(fallen.mood != Reaction.Mood.DOWN, "%d: is up again" % number)
		check(lowest < 0.75, "%d: went down to them, hips at %.2f" % [number, lowest])
		check(gap < 0.10, "%d: takes the arm, %.3f m" % [number, gap])
		check(quickest < 5.5, "%d: without a jerk, %.1f m/s" % [number, quickest])
		check(feet < 0.06, "%d: on their own feet, %.3f m" % [number, feet])
		other.person.pose(STEP)
		check(_joint(other, "Hips").y > 0.8 and not other.sidles, "%d: stands again" % number)
		_clear()
		await physics_steps(2)
	ground.free()


func test_whoever_takes_fright_lets_go() -> void:
	var ground: StaticBody3D = _floor()
	var fallen: Reaction = _somebody(1, Vector3.ZERO)
	var other: Reaction = _somebody(4, Vector3(2.0, 0.0, 0.0))
	await physics_steps(2)
	fallen.knock(Vector3(2.0, 0.5, 0.0), Vector3(-2.0, 0.0, 0.0))
	var help: Helping = Helping.begin(other, fallen)
	check(fallen.tumble.waits, "waits for them")
	for n: int in 200:
		await tree.process_frame
		fallen.step(STEP, Vector3.ZERO, null)
		other.step(STEP, help.wish(), null, help.face())
		other.person.pose(STEP)
	other.frighten(Vector3(-3.0, 0.0, 0.0), 5.0)
	for n: int in 150:
		if help.over:
			break
		await tree.process_frame
		other.step(STEP, Vector3.ZERO, null)
		other.person.pose(STEP)
	check(help.over and not fallen.tumble.waits, "gone, and nobody waits for them any longer")
	_clear()
	ground.free()
