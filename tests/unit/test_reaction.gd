extends TestCase
## People in the street: they step aside, look, take fright, and catch their balance.

const STEP: float = 1.0 / 60.0

var made: Array[Person] = []


func _somebody(number: int, steady: float = 1.0) -> Reaction:
	var person := Person.new()
	tree.root.add_child(person)
	person.setup(number)
	person.set_process(false)
	made.append(person)
	var one := Reaction.new(person, number)
	one.steady = steady
	return one


func _drive(one: Reaction, around: Commotion, seconds: float, from: Vector3, velocity: Vector3, half: Vector2, walks: bool = false, wish: Vector3 = Vector3.ZERO) -> float:
	var nearest: float = INF
	var at: Vector3 = from
	for i: int in roundi(seconds / STEP):
		around.begin(STEP)
		at += velocity * STEP
		around.add(7, at, velocity, velocity if velocity != Vector3.ZERO else Vector3.FORWARD, half, walks)
		one.step(STEP, wish, around)
		one.person.pose(STEP)
		if i % 30 == 0:
			await physics_steps(1)
		var to: Vector3 = one.person.global_position - at
		var way: Vector3 = velocity.normalized() if velocity != Vector3.ZERO else Vector3.FORWARD
		var out := Vector2(absf(to.cross(way).y) - half.x, absf(to.dot(way)) - half.y)
		nearest = minf(nearest, maxf(out.x, out.y))
	return nearest


func _clear() -> void:
	for person: Person in made:
		person.free()
	made.clear()


func test_everybody_gets_out_of_the_way_of_a_car() -> void:
	for number: int in 8:
		var one: Reaction = _somebody(number)
		one.person.rotation.y = number * 0.8
		var nearest: float = await _drive(one, Commotion.new(), 5.0, Vector3(0.3, 0.0, 32.0), Vector3(0.0, 0.0, -11.0), Vector2(0.9, 2.2))
		check(nearest > 0.2, "person %d is passed at %.2f m" % [number, nearest])
		check(one.person.global_position.length() < 25.0, "and does not run out of town")
		_clear()


func test_runs_off_the_road_and_not_along_it() -> void:
	var one: Reaction = _somebody(5, 0.3)
	await _drive(one, Commotion.new(), 6.0, Vector3(0.5, 0.0, 32.0), Vector3(0.0, 0.0, -14.0), Vector2(0.9, 2.2))
	var at: Vector3 = one.person.global_position
	check(at.x < -4.0 and absf(at.x) > absf(at.z), "away to the side, to %s" % at)
	_clear()


func test_nobody_minds_a_car_in_its_own_lane() -> void:
	var one: Reaction = _somebody(3)
	await _drive(one, Commotion.new(), 5.0, Vector3(4.5, 0.0, 32.0), Vector3(0.0, 0.0, -11.0), Vector2(0.9, 2.2))
	check(one.person.global_position.length() < 0.05, "stays where they are, moved %.2f m" % one.person.global_position.length())
	check(one.fright < 0.05, "and is not afraid")
	_clear()


func test_looks_at_a_horn_and_runs_from_a_crash() -> void:
	var one: Reaction = _somebody(4)
	var around := Commotion.new()
	around.noise(Vector3(12.0, 0.0, 0.0), Commotion.HORN)
	for i: int in 45:
		one.step(STEP, Vector3.ZERO, around)
		one.person.pose(STEP)
		around.begin(STEP)
	check(one.person.motion.life.glance.x < -0.5, "the head goes to the right, %.2f" % one.person.motion.life.glance.x)
	check(one.is_calm(), "nobody runs from a horn")
	for i: int in 8:
		if i % 3 == 0:
			around.noise(Vector3(5.0, 0.0, 0.0), Commotion.CRASH)
		one.step(STEP, Vector3.ZERO, around)
	check(one.mood == Reaction.Mood.FLEES, "but from a crash")
	var spent: bool = false
	for i: int in 60 * 20:
		around.begin(STEP)
		one.step(STEP, Vector3.ZERO, around)
		if i % 60 == 0:
			await physics_steps(1)
		spent = spent or one.mood == Reaction.Mood.SPENT
	check(one.person.global_position.x < -12.0, "away from it, to %.1f" % one.person.global_position.x)
	check(spent and one.is_calm(), "gets their breath back and is calm again")
	_clear()


func test_pushed_they_stagger_and_stand_again() -> void:
	for number: int in 6:
		var one: Reaction = _somebody(number)
		var way: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, number * 1.05)
		one.shove(way * 2.2)
		var most: float = 0.0
		var feet: float = 0.0
		var before := Vector3.INF
		for i: int in 150:
			one.step(STEP, Vector3.ZERO, null)
			one.person.pose(STEP)
			most = maxf(most, one.wobble)
			var foot: Vector3 = one.person.global_transform * one.person.joint("LeftFoot")
			if before != Vector3.INF:
				feet = maxf(feet, foot.distance_to(before) / STEP)
			before = foot
		var went: float = one.person.global_position.dot(way)
		check(went > 0.4 and went < 1.6, "person %d goes %.2f m with the push" % [number, went])
		check(most > 0.4, "the arms help, %.2f" % most)
		check(feet < 9.0, "no foot jumps, %.1f m/s" % feet)
		check(one.is_calm() and one.velocity.length() < 0.05, "and stands again")
		_clear()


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


func test_hit_hard_they_fall_and_get_up_again() -> void:
	var ground: StaticBody3D = _floor()
	for number: int in 3:
		var one: Reaction = _somebody(number)
		one.person.pose(STEP)
		await physics_steps(2)
		one.knock(Vector3(5.0, 1.0, 0.0).rotated(Vector3.UP, number * 2.0), Vector3(-2.0, 0.0, 0.0))
		check(one.mood == Reaction.Mood.DOWN, "goes down")
		var lowest: float = INF
		var under: float = 0.0
		var time: float = 0.0
		var before := Vector3.INF
		var jump: float = 0.0
		while one.mood == Reaction.Mood.DOWN and time < 20.0:
			await tree.process_frame
			one.step(STEP, Vector3.ZERO, null)
			one.person.pose(STEP)
			time += tree.root.get_process_delta_time()
			var place: Vector3 = one.person.global_transform * one.person.joint("Hips")
			jump = maxf(jump, place.distance_to(before) if before != Vector3.INF else 0.0)
			before = place
			var hips: float = place.y
			lowest = minf(lowest, hips)
			under = minf(under, hips)
			if hips < -0.1:
				break
		check(jump < 0.35, "nobody is suddenly elsewhere, %.2f m in a frame" % jump)
		check(lowest < 0.4, "person %d lies down, hips at %.2f m" % [number, lowest])
		check(under > -0.05, "and not in the ground, %.2f" % under)
		check(one.mood == Reaction.Mood.SPENT, "is up again after %.1f s" % time)
		var head: Vector3 = one.person.global_transform * one.person.joint("Head")
		check(head.y > 1.35, "standing, head at %.2f m" % head.y)
		check(one.person.global_basis.y.y > 0.99, "upright")
		_clear()
		await physics_steps(2)
	ground.free()


func test_others_turn_when_somebody_is_hit() -> void:
	var ground: StaticBody3D = _floor()
	var hit: Reaction = _somebody(0)
	var other: Reaction = _somebody(1)
	other.person.global_position = Vector3(5.0, 0.0, 0.0)
	other.person.rotation.y = 0.0
	await physics_steps(2)
	var around := Commotion.new()
	around.add(1, Vector3(0.0, 0.0, 2.3), Vector3(0.0, 0.0, -9.0), Vector3.FORWARD, Vector2(0.9, 2.2))
	hit.step(STEP, Vector3.ZERO, around)
	check(hit.mood == Reaction.Mood.DOWN, "the car knocks one over")
	for i: int in 45:
		other.step(STEP, Vector3.ZERO, around)
		other.person.pose(STEP)
		around.begin(STEP)
	check(FaceLife.of(other.person).fright > 0.1 and FaceLife.of(hit.person) != null, "it shows in the face")
	check(other.fright > 0.2 or other.mood == Reaction.Mood.FLEES, "the other has a fright")
	check(other.person.motion.life.glance.x > 0.5 or other.mood == Reaction.Mood.FLEES, "and looks there, %.2f" % other.person.motion.life.glance.x)
	_clear()
	ground.free()


func test_makes_way_for_somebody_on_foot() -> void:
	var one: Reaction = _somebody(2)
	var nearest: float = await _drive(one, Commotion.new(), 5.0, Vector3(0.05, 0.0, 5.0), Vector3(0.0, 0.0, -1.6), Vector2(0.28, 0.2), true)
	check(nearest > 0.05, "passed at %.2f m" % nearest)
	check(one.scare < 0.2, "without a fright")
	_clear()


func test_walks_where_it_is_told_to() -> void:
	var one: Reaction = _somebody(1)
	for i: int in 240:
		var way: Vector3 = Vector3(4.0, 0.0, 0.0) - one.person.global_position
		one.step(STEP, way.normalized() * 1.2 if way.length() > 0.3 else Vector3.ZERO, null)
	check(one.person.global_position.distance_to(Vector3(4.0, 0.0, 0.0)) < 0.6, "comes there, to %s" % one.person.global_position)
	_clear()


func test_ten_people_cost_little() -> void:
	var group: Array[Reaction] = []
	for n: int in 10:
		group.append(_somebody(n))
		group[n].person.global_position.x = n * 2.0
	var around := Commotion.new()
	for n: int in 24:
		around.add(n, Vector3(n * 4.0, 0.0, 30.0 + n), Vector3(9.0, 0.0, 0.0), Vector3.RIGHT, Vector2(0.9, 2.2))
	var quickest: float = INF
	for i: int in 5:
		quickest = minf(quickest, yard())
	var from: int = Time.get_ticks_usec()
	for i: int in 100:
		for one: Reaction in group:
			one.step(STEP, Vector3.ZERO, around)
	var each: float = (Time.get_ticks_usec() - from) / 100.0
	print("     reactions of ten people: %.0f us a frame" % each)
	check(each < 600.0 * slower(quickest), "%.0f us a frame" % each)
	_clear()


func test_nobody_runs_into_a_wall_or_past_what_they_run_from() -> void:
	var person := Person.new()
	tree.root.add_child(person)
	person.setup_as("woman2")
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(12.0, 3.0, 0.3)
	shape.shape = box
	wall.add_child(shape)
	tree.root.add_child(wall)
	wall.global_position = Vector3(0.0, 1.5, 1.2)
	await physics_steps(2)
	# A fight 1.5 m before them, and the wall right behind them.
	var danger := Vector3(0.0, 0.0, -1.5)
	for number: int in 4:
		var one := Reaction.new(person, number)
		person.global_position = Vector3.ZERO
		one.placed()
		one.frighten(danger, 3.0 * one.steady)
		check(one.mood == Reaction.Mood.FLEES, "does not run")
		var least: float = INF
		for n: int in 150:
			one.step(1.0 / 60.0, Vector3.ZERO, null)
			least = minf(least, person.global_position.distance_to(danger))
			if n % 3 == 0:
				await tree.physics_frame
		check(least > 1.2, "runs %.2f m past the danger" % least)
		check(person.global_position.distance_to(danger) > 5.0, "gets only %.1f m away" % person.global_position.distance_to(danger))
		check(person.global_position.z < 1.1, "runs through the wall")
	wall.free()
	person.free()
