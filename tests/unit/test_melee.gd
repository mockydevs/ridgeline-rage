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
