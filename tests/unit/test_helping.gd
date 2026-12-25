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


func _town() -> LakeSession:
	var profile := PlayerProfile.new()
	profile.vehicle = PlayerProfile.MOTORBIKE
	var lake := LakeSession.new()
	lake.sampling = false
	tree.root.add_child(lake)
	lake.park(ParkedRide.of(profile))
	await physics_steps(20)
	return lake


## Somebody of the town who does not sell and has others near.
func _one_of(town: TownLife) -> int:
	var best: int = -1
	var most: int = 0
	for n: int in town.people.size():
		if town._at[n] < 0 or town._posts[town._at[n]].has("stall"):
			continue
		var near: int = 0
		for other: int in town.people.size():
			if other != n and town._at[other] >= 0 and not town._posts[town._at[other]].has("stall") \
					and town.people[other].global_position.distance_to(town.people[n].global_position) < 14.0:
				near += 1
		if near > most:
			most = near
			best = n
	return best


func test_the_town_minds_the_players_motorbike() -> void:
	var lake: LakeSession = await _town()
	var town: TownLife = lake.town
	var bike: RigidBody3D = lake.parked.body()
	var n: int = _one_of(town)
	check(n >= 0, "people stand together at the shops")
	var person: Person = town.people[n]
	var one: Reaction = town.reactions[n]
	var from: Vector3 = person.global_position
	var way: Vector3 = -person.global_basis.z
	lake.parked.arrive(from + way * 11.0, -way)
	await physics_steps(4)
	check(town.around.movers.any(func(mover: Commotion.Mover) -> bool: return mover.id == bike.get_instance_id()), "they see the motorbike")
	check(lake.parked.traffic() == null or town.around.movers.size() > 1 or lake.parked.traffic().vehicles.all(func(v: TrafficVehicle) -> bool: return v.position.distance_to(tree.root.get_camera_3d().global_position) > 60.0), "and the traffic")
	var least: float = INF
	var moods: Dictionary = {}
	for i: int in 260:
		var speed: Vector3 = -way * 7.0
		bike.linear_velocity = Vector3(speed.x, bike.linear_velocity.y, speed.z)
		await tree.physics_frame
		moods[one.mood] = true
		if one.mood != Reaction.Mood.DOWN:
			least = minf(least, Vector2(person.global_position.x - bike.global_position.x, person.global_position.z - bike.global_position.z).length())
		if (bike.global_position - from).dot(-way) > 4.0:
			break
	print("  moods %s, nearest %.2f m" % [moods.keys(), least])
	check(moods.size() > 1, "somebody at whom one rides does something about it")
	check(least > 0.35 or moods.has(Reaction.Mood.DOWN), "nobody is ridden through, %.2f m" % least)
	lake.free()
	await physics_steps(2)


func test_in_the_town_somebody_comes_and_all_go_back() -> void:
	var lake: LakeSession = await _town()
	var town: TownLife = lake.town
	var n: int = _one_of(town)
	town.reactions[n].knock(Vector3(2.5, 0.6, 0.0), town.people[n].global_position + Vector3.LEFT)
	var came: bool = false
	var stared: int = 0
	var time: float = 0.0
	while time < 45.0:
		await tree.process_frame
		time += STEP
		for other: int in town.people.size():
			came = came or town._helps[other] != null and town._helps[other].stage == Helping.Stage.LIFTS
			stared = maxi(stared, int(town._stares[other] > 0.0) * (other + 1))
		if came and town._helps.all(func(help: Helping) -> bool: return help == null) and town.reactions[n].is_calm() and not town._returns.has(true):
			break
	print("  all of it in %.1f s" % time)
	check(came, "somebody helps")
	check(stared > 0, "others look")
	check(time < 44.0, "and everybody is back at their place")
	lake.free()
	await physics_steps(2)
