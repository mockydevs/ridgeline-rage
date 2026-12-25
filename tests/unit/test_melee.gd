extends TestCase


class Dummy extends StaticBody3D:
	var vitals := Vitals.new()


var _made: Array[Node] = []


func _dummy(at: Vector3) -> Dummy:
	var body := Dummy.new()
	body.collision_layer = 2
	return _stand(body, at, Vector3(0.6, 1.8, 0.6)) as Dummy


func _stand(body: StaticBody3D, at: Vector3, size: Vector3) -> StaticBody3D:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position.y = size.y * 0.5
	body.add_child(shape)
	tree.root.add_child(body)
	body.global_position = at
	_made.append(body)
	return body


func _clear() -> void:
	for body: Node in _made:
		body.free()
	_made.clear()


## One whole blow. Returns the seconds until ready again.
func _blow(melee: Melee, by: Dummy) -> float:
	melee.strike()
	var time: float = 0.0
	while melee.part != Melee.Part.READY and time < 3.0:
		melee.step(0.01, by)
		time += 0.01
	return time


func test_finds_the_nearest_in_front() -> void:
	var me := _dummy(Vector3(500, 0, 0))
	var near := _dummy(Vector3(500, 0, -0.9))
	var far := _dummy(Vector3(500.3, 0, -1.2))
	var behind := _dummy(Vector3(500, 0, 0.9))
	await tree.physics_frame
	await tree.physics_frame
	var melee := Melee.new()
	check_near(_blow(melee, me), 0.58, 0.03, "a punch is over in a little more than half a second")
	check(near.vitals.health == 88.0, "the nearest in front takes 12: %s" % near.vitals.health)
	check(far.vitals.health == 100.0 and behind.vitals.health == 100.0 and me.vitals.health == 100.0, "nobody else")
	melee.weapon = &"stick"
	check_near(_blow(melee, me), 0.83, 0.03, "the stick is slower")
	check(near.vitals.health == 54.0, "and takes 34")
	_clear()


func test_reach_and_walls() -> void:
	var me := _dummy(Vector3(600, 0, 0))
	var other := _dummy(Vector3(600, 0, -1.7))
	await tree.physics_frame
	await tree.physics_frame
	var melee := Melee.new()
	var misses: Array = []
	melee.missed.connect(func() -> void: misses.append(1))
	_blow(melee, me)
	check(other.vitals.health == 100.0 and misses.size() == 1, "too far for a fist")
	melee.weapon = &"stick"
	_blow(melee, me)
	check(other.vitals.health == 66.0, "but not for a stick")
	_stand(StaticBody3D.new(), Vector3(600, 0, -0.9), Vector3(2.0, 2.5, 0.1))
	await tree.physics_frame
	await tree.physics_frame
	_blow(melee, me)
	check(other.vitals.health == 66.0 and misses.size() == 2, "a wall stops it")
	_clear()


func test_one_after_the_other() -> void:
	var me := _dummy(Vector3(700, 0, 0))
	await tree.physics_frame
	var melee := Melee.new()
	check(melee.strike(), "ready at first")
	var first: int = melee.hand
	check(not melee.strike(), "not twice at once")
	for n: int in 40:
		melee.step(0.01, me)
	check(melee.strike(), "remembered near the end")
	for n: int in 20:
		melee.step(0.01, me)
	check(melee.part != Melee.Part.READY and melee.hand != first, "the other hand follows by itself")
	melee.stop()
	check(melee.part == Melee.Part.READY and melee.share() == 0.0, "broken off")
	_clear()


## Two who box: a foot that is down stays where it is, and neither sinks into the ground nor drags.
func test_feet_stay_where_they_are_put_in_a_fight() -> void:
	const STEP: float = 1.0 / 60.0
	var ones: Array[Reaction] = []
	var brawls: Array[Brawler] = []
	for n: int in 2:
		var person := Person.new()
		tree.root.add_child(person)
		person.setup_as("man4" if n == 0 else "woman2")
		person.set_process(false)
		person.position = Vector3(0.0, 0.0, 0.8 if n == 1 else -0.8)
		person.rotation.y = 0.0 if n == 1 else PI
		var one := Reaction.new(person, n)
		one.steady = 9.0
		one.temper = 0.95
		ones.append(one)
	for n: int in 2:
		var brawl := Brawler.begin(ones[n], ones[1 - n].person, n)
		brawl.might = 0.0
		brawls.append(brawl)
	var was: Dictionary = {}
	var slid: float = 0.0
	var stood: float = 0.0
	var lowest: float = INF
	for frame: int in 900:
		for n: int in 2:
			brawls[n]._time = 0.0
			brawls[n].step(STEP)
			# Now and then one gives ground, and the other follows.
			var wish: Vector3 = ones[n].person.global_basis.z * 1.4 if n == 1 and frame % 240 > 180 else brawls[n].wish()
			ones[n].step(STEP, wish, null, brawls[n].face())
			ones[n].person.pose(STEP)
			for side: int in 2:
				var at: Vector3 = ones[n].person.global_transform * ones[n].person.joint("LeftToes" if side == 0 else "RightToes")
				var key: int = n * 2 + side
				if frame > 60 and ones[n].person.motion.stands_on(side):
					lowest = minf(lowest, at.y)
					if was.has(key):
						slid += Vector2(at.x - was[key].x, at.z - was[key].z).length()
						stood += STEP
					was[key] = at
				else:
					was.erase(key)
	check(stood > 10.0, "the feet are on the ground for %.1f s of 60" % stood)
	check(slid / stood < 0.20, "a foot that is down slides %.0f cm in a second" % (slid / stood * 100.0))
	check(lowest > -0.01, "a foot is %.1f cm in the ground" % (-lowest * 100.0))
	for n: int in 2:
		brawls[n].stop()
	await tree.process_frame
	for one: Reaction in ones:
		one.person.free()


class NullVitalsDummy extends StaticBody3D:
	var vitals: Vitals = null


func test_null_vitals_and_tilted_cone_safe() -> void:
	var me := _dummy(Vector3(800, 0, 0))
	var blank := NullVitalsDummy.new()
	blank.collision_layer = 2
	_stand(blank, Vector3(800, 0, -0.7), Vector3(0.6, 1.8, 0.6))
	var target := _dummy(Vector3(800, 0, -0.9))
	me.rotation.x = deg_to_rad(35.0)
	await tree.physics_frame
	await tree.physics_frame
	var melee := Melee.new()
	_blow(melee, me)
	check(target.vitals.health == 88.0, "tilted attacker should still hit inside horizontal cone: %s" % target.vitals.health)
	_clear()
