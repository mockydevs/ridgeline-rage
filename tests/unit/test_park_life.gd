extends TestCase
## The animals of the park on a small sloping ground: feet, turning, room, and what they do about
## cars and people.

const STEP: float = 1.0 / 120.0 ## as the game steps


## A plane that rises 6 cm a metre to the east.
class Slope extends Node3D:
	func height_at(at: Vector3) -> float:
		return 0.06 * at.x

	func normal_at(_at: Vector3) -> Vector3:
		return Vector3(-0.06, 1.0, 0.0).normalized()


var _ground: Slope
var _park: ParkLife
var _seen := Vector3(0.0, 2.0, 25.0)
var _visitors: Array = []
var _struck: Array = []


func _make(defs: Array, p_seed: int = 7) -> void:
	_ground = Slope.new()
	tree.root.add_child(_ground)
	_park = ParkLife.new()
	_park.set_physics_process(false)
	tree.root.add_child(_park)
	_park.set_physics_process(false)
	_park.setup(RideMap.new(MapCatalog.TEST_PARK, _ground), defs, p_seed)
	_park.eye = func() -> Vector3: return _seen
	_park.watch = func() -> Array: return _visitors
	_park.strikes.connect(func(at: Vector3, from: Vector3) -> void: _struck.append([at, from]))
	for i: int in 40:
		_park.step(STEP)


func _end() -> void:
	_park.free()
	_ground.free()


func _run(seconds: float, each: Callable = Callable()) -> void:
	for i: int in roundi(seconds / STEP):
		_park.step(STEP)
		if each.is_valid():
			each.call()


func _herd(count: int = 10, kind: String = "zebra") -> Array:
	return [{"kind": kind, "at": [0.0, 0.0], "roam": 40.0, "count": count}]


func _pride() -> Array:
	return [{"kind": "pride", "at": [0.0, 0.0], "roam": 40.0, "water": [45.0, 0.0], "count": 5}]


func _animals() -> Array[WildAnimal]:
	return _park.groups[0].animals


func _car(at: Vector2, speed: float, on_foot: bool = false) -> Array:
	return [{"at": Vector3(at.x, 0.06 * at.x, at.y), "speed": speed, "on_foot": on_foot}]


## Watches every step for sliding feet, turning on the spot and bodies in one another.
class Judge:
	var was: Dictionary = {}
	var steady: int = 0
	var slid: float = 0.0
	var turned: float = 0.0
	var strained: int = 0 ## steady steps with the clip far from the pace it was made at
	var close: float = 100.0
	var wet: float = 100.0

	func look(animals: Array[WildAnimal], pool: Vector3 = Vector3.ZERO) -> void:
		for a: WildAnimal in animals:
			var now: Array = [a.position, a.yaw, a.speed]
			if was.has(a):
				var old: Array = was[a]
				var went: float = a.position.distance_to(old[0]) / STEP
				# Steady: the same speed as a step ago, so the clip has had time to match it.
				if absf(a.speed) > 0.3 and absf(a.speed - old[2]) < 0.001:
					steady += 1
					if a.speed > 0.0 and (a.player.speed_scale < 0.75 or a.player.speed_scale > 1.3):
						strained += 1
					slid = maxf(slid, absf(a.player.speed_scale * a.clip_speed() - signf(a.speed) * went) / went)
				var rate: float = absf(angle_difference(old[1], a.yaw)) / STEP
				turned = maxf(turned, rate - maxf(a.turn_limit(a.speed), a.turn_limit(old[2])))
			was[a] = now
			for b: WildAnimal in animals:
				if a != b:
					close = minf(close, a.gap_to(b, a.spot) / a.width)
			if pool.z > 0.0:
				wet = minf(wet, a.spot.distance_to(Vector2(pool.x, pool.y)) - pool.z)

	func verdict(test: TestCase) -> void:
		test.check(steady > 400, "somebody walked steadily: %d steps" % steady)
		test.check(strained < steady / 20, "clips near their own pace: %d of %d steps not" % [strained, steady])
		test.check(slid <= 0.05, "feet hold: worst %.3f of the ground speed" % slid)
		test.check(turned <= 0.01, "nobody turns faster than it can: %.3f rad/s over" % turned)
		test.check(close >= 0.6, "nobody in another: closest %.2f widths" % close)


func test_zebra_graze_with_a_watch_and_ignore_a_slow_car() -> void:
	_make(_herd())
	check(_animals().size() == 10, "all built")
	var judge := Judge.new()
	var unwatched: Array = [0]
	var start: Vector2 = _park.groups[0].centre()
	_run(90.0, func() -> void:
		judge.look(_animals())
		if not _animals().any(func(a: WildAnimal) -> bool: return a.posing() != &"graze" or a.moving):
			unwatched[0] += 1)
	check(unwatched[0] == 0, "somebody always has its head up: %d steps without" % unwatched[0])
	var clips: Dictionary = {}
	for a: WildAnimal in _animals():
		clips[a.clip] = true
	check(clips.size() >= 2, "they do not all do the same")
	_visitors = _car(Vector2(0.0, 26.0), 3.0)
	_run(20.0, func() -> void: judge.look(_animals()))
	check(_park.groups[0].centre().distance_to(start) < 15.0, "a slow car 20 m off chases nobody: %.1f" % _park.groups[0].centre().distance_to(start))
	judge.verdict(self)
	_end()


func test_fast_car_drives_zebra_off_one_after_another() -> void:
	_make(_herd())
	var judge := Judge.new()
	var start: Vector2 = _park.groups[0].centre()
	var began: Dictionary = {}
	var clock: Array = [0.0]
	_visitors = _car(start + Vector2(0.0, 30.0), 14.0)
	_run(3.0, func() -> void:
		clock[0] += STEP
		judge.look(_animals())
		for a: WildAnimal in _animals():
			if a.speed > 0.2 and not began.has(a):
				began[a] = clock[0])
	check(began.size() == 10, "all take fright: %d" % began.size())
	if began.size() == 10:
		var times: Array = began.values()
		times.sort()
		check_between(times[-1] - times[0], 0.4, 2.5, "s the alarm takes to run through")
	_visitors = []
	_run(45.0, func() -> void: judge.look(_animals()))
	var went: float = _park.groups[0].centre().distance_to(start)
	check_between(went, 55.0, 115.0, "m they run")
	check(_animals().all(func(a: WildAnimal) -> bool: return a.speed == 0.0 or a.speed < 2.0), "and settle")
	judge.verdict(self)
	_end()


## Every other herd grazes with room between its members, stays put by a slow car, and leaves when somebody
## walks up to it, further off for the shy ones than for the buffalo.
func _herd_life(kind: String, count: int) -> void:
	_make(_herd(count, kind))
	check(_animals().size() == count, "all %s built" % kind)
	var judge := Judge.new()
	var row: Dictionary = WildGroup.HERDS[kind]
	_visitors = _car(Vector2(0.0, 48.0), 3.0)
	_run(40.0, func() -> void: judge.look(_animals()))
	var start: Vector2 = _park.groups[0].centre()
	check(start.length() < 15.0, "%s stay by a slow car: %.1f m" % [kind, start.length()])
	_visitors = _car(start + Vector2(0.0, float(row["foot"][1]) * 0.6), 1.5, true)
	_run(5.0, func() -> void: judge.look(_animals()))
	_visitors = []
	_run(45.0, func() -> void: judge.look(_animals()))
	var went: float = _park.groups[0].centre().distance_to(start)
	check_between(went, float(row["far"][0]) * 0.75, float(row["far"][1]) * 1.25, "m the %s run" % kind)
	check(_animals().all(func(a: WildAnimal) -> bool: return a.speed < 2.0), "and settle")
	judge.verdict(self)
	_end()


func test_giraffe_live_as_a_loose_herd() -> void:
	_herd_life("giraffe", 5)


func test_wildebeest_live_as_a_great_herd() -> void:
	_herd_life("wildebeest", 26)


func test_buffalo_live_as_a_close_herd() -> void:
	_herd_life("buffalo", 12)


func test_lions_lie_near_a_standing_car_and_move_off_a_close_one() -> void:
	_make(_pride())
	check(_animals().size() == 5, "a male and four lionesses")
	check(_animals()[0].kind == "lion" and _animals()[1].kind == "lioness", "kinds")
	var where: Array = _animals().map(func(a: WildAnimal) -> Vector2: return a.spot)
	_visitors = _car(Vector2(0.0, 0.0) + Vector2(0.0, 12.0), 0.0)
	_run(25.0)
	for i: int in _animals().size():
		var a: WildAnimal = _animals()[i]
		check(a.spot.distance_to(where[i]) < 0.01 and a.level() >= 1, "%s stays down, moved %.2f, %s" % [a.kind, a.spot.distance_to(where[i]), a.clip])
	check(_animals().filter(func(a: WildAnimal) -> bool: return a.level() >= 2).size() >= 3, "most lie")
	var one: WildAnimal = _animals()[1]
	var car: Vector2 = one.spot + Vector2(0.0, 3.0)
	_visitors = _car(car, 0.0)
	var judge := Judge.new()
	var stages: Array = []
	var nearest: Array = [INF]
	_run(12.0, func() -> void:
		judge.look(_animals())
		nearest[0] = minf(nearest[0], one.spot.distance_to(car))
		if stages.is_empty() or stages[-1] != one.level():
			stages.append(one.level()))
	check(one.spot.distance_to(car) > 5.0, "walks aside: %.1f" % one.spot.distance_to(car))
	check(nearest[0] > 1.0, "and not through the car: %.1f" % nearest[0])
	for i: int in range(1, stages.size()):
		check(absi(stages[i] - stages[i - 1]) == 1 or stages[i - 1] == stages[i], "one stage at a time: %s" % [stages])
	_end()


func test_pride_walks_to_water_and_back_without_getting_wet() -> void:
	_make(_pride())
	var pool: Vector3 = _park.groups[0].water
	var judge := Judge.new()
	var drank: Dictionary = {}
	_park.groups[0]._trip = 1.0
	_park.groups[0]._stroll = 1000.0
	_run(150.0, func() -> void:
		judge.look(_animals(), pool)
		for a: WildAnimal in _animals():
			if a.clip == &"drink":
				drank[a] = a.forward().dot((Vector2(pool.x, pool.y) - a.spot).normalized()))
	check(drank.size() >= 4, "they drink: %d" % drank.size())
	check(drank.values().all(func(facing: float) -> bool: return facing > 0.5), "facing the water: %s" % [drank.values()])
	check(judge.wet > 0.3, "nobody in the water: %.2f" % judge.wet)
	check(_park.groups[0].centre().length() < 15.0, "and come home: %.1f" % _park.groups[0].centre().length())
	judge.verdict(self)
	_end()


func test_somebody_on_foot_is_charged_and_struck_once() -> void:
	_make(_pride())
	var who := Vector2(0.0, 36.0)
	_visitors = _car(who, 0.0, true)
	var judge := Judge.new()
	var fastest: Array = [0.0]
	_run(5.0, func() -> void: judge.look(_animals()))
	check(_animals().filter(func(a: WildAnimal) -> bool: return a.clip == &"alert").size() == 2, "two turn alert")
	var nearest: Vector2 = _animals()[0].spot
	for a: WildAnimal in _animals():
		if a.spot.distance_to(who) < nearest.distance_to(who):
			nearest = a.spot
	who = nearest + (who - nearest).normalized() * 25.0
	_visitors = _car(who, 0.0, true)
	_run(3.0, func() -> void: judge.look(_animals()))
	check(_struck.is_empty(), "not yet")
	_visitors = _car(who, 4.0, true)
	_run(20.0, func() -> void:
		judge.look(_animals())
		for a: WildAnimal in _animals():
			fastest[0] = maxf(fastest[0], a.speed))
	check(_struck.size() == 1, "struck once: %d" % _struck.size())
	check(fastest[0] > 6.0, "it ran: %.1f" % fastest[0])
	if _struck.size() == 1:
		check(Vector2(_struck[0][1].x, _struck[0][1].z).distance_to(who) < 2.6, "from close by")
	_run(30.0)
	check(_park.groups[0].centre().distance_to(who) > 45.0, "the pride goes off: %.1f" % _park.groups[0].centre().distance_to(who))
	check(judge.turned <= 0.01, "no spinning: %.3f" % judge.turned)
	check(judge.close >= 0.6, "no overlap: %.2f" % judge.close)
	_end()


func test_groups_come_and_go_with_distance_and_are_solid() -> void:
	_seen = Vector3(0.0, 2.0, 700.0)
	_make(_pride())
	check(_park.groups[0] == null, "not built far off")
	_seen = Vector3(0.0, 2.0, 200.0)
	_park.step(STEP)
	check(_animals().size() == 1, "one a frame: %d" % _animals().size())
	_run(0.2)
	check(_animals().size() == 5, "then all")
	check(_park._bodies.is_empty(), "no bodies beyond 60 m")
	_seen = Vector3(0.0, 2.0, 30.0)
	_run(0.1)
	check(_park._bodies.size() == 5, "solid near")
	var one: WildAnimal = _animals()[0]
	check(_park.hits(one.position, 0.3) == one, "hit where it is")
	check(_park.hits(one.position + Vector3(30.0, 0.0, 0.0), 1.0) == null, "nothing where nothing is")
	await physics_steps(2)
	var query := PhysicsRayQueryParameters3D.create(one.position + Vector3(0.0, 4.0, 0.0), one.position - Vector3(0.0, 1.0, 0.0), ParkLife.LAYER)
	check(not _ground.get_world_3d().direct_space_state.intersect_ray(query).is_empty(), "a ray finds its body")
	_seen = Vector3(0.0, 2.0, 600.0)
	_run(0.1)
	await tree.process_frame
	check(_park.groups[0] == null and _park.get_child_count() == 0, "nothing left: %d" % _park.get_child_count())
	_end()


func test_cost_of_two_groups() -> void:
	_seen = Vector3(0.0, 2.0, 25.0)
	var defs: Array = _herd(14)
	defs.append({"kind": "pride", "at": [40.0, 30.0], "roam": 30.0, "count": 6})
	_make(defs)
	_run(1.0)
	var quickest: float = INF
	var yard_: float = INF
	for round_: int in 5:
		yard_ = minf(yard_, yard())
		var from: int = Time.get_ticks_usec()
		_run(5.0)
		quickest = minf(quickest, (Time.get_ticks_usec() - from) / 300.0)  # per frame of 60 a second
	var moving: float = INF
	_visitors = _car(Vector2(0.0, 30.0), 14.0)
	var began: int = Time.get_ticks_usec()
	_run(6.0)
	moving = (Time.get_ticks_usec() - began) / 360.0
	print("     park life, 20 animals: %.0f us a frame at rest, %.0f us while the herd runs" % [quickest, moving])
	check(quickest < 900.0 * slower(yard_), "at rest %.0f us" % quickest)
	_end()


func test_herds_side_by_side_still_see_each_other_when_a_third_leaves() -> void:
	var defs: Array = []
	for x: float in [0.0, 25.0, 420.0]:
		defs.append({"kind": "zebra", "at": [x, 0.0], "roam": 10.0, "count": 4})
	_seen = Vector3(150.0, 2.0, 0.0)
	_make(defs)
	_run(1.2)
	check(_park.groups[2] != null, "the third is there")
	var both: int = _park.groups[0].animals.size() + _park.groups[1].animals.size()
	check(both > _park.groups[0].animals.size() and _park.groups[0].everyone.size() == both, "two herds know each other: %d of %d" % [_park.groups[0].everyone.size(), both])
	_park._free_group(_park.groups[2])
	_park.groups[2] = null
	check(_park.groups[0].everyone.size() == both, "and still do: %d of %d" % [_park.groups[0].everyone.size(), both])
	_end()


func test_a_car_right_on_top_of_them_still_drives_them_off() -> void:
	_make(_herd())
	_visitors = _car(_park.groups[0].centre(), 12.0)
	_run(3.0)
	var moving: int = _animals().filter(func(a: WildAnimal) -> bool: return a.speed > 1.0).size()
	check(moving >= 5, "%d of 10 make off" % moving)
	_end()
