class_name WildGroup
extends Node3D
## A pride of lions or a herd of zebra, giraffe or buffalo: where they rest and graze, and what they do about cars and
## people. Animals only get orders here; how they move is WildAnimal's business.

signal strikes(at: Vector3, from: Vector3) ## a lion has reached somebody on foot

const THINK: float = 0.1
## A herd with "crosses" in its definition, a place on the far side of a road from "at", goes over that road
## when somebody comes along it, one behind the other, and stands on the other side until the next time.
const CROSS_AT := Vector2(45.0, 260.0) ## m from the crossing at which somebody sets them going: not under his wheels
const CROSS_AGAIN := Vector2(100.0, 200.0) ## s before they go back
const CROSS_APART: float = 1.7 ## s between one and the next
const IN_ROAD: float = 13.0 ## m before the middle of the road at which drivers must take one for being on it
const OFF_ROAD: float = 7.5 ## m past the middle at which it is out of their way
## Per kind of herd: `count` fewest, most and usual number; `apart` metres between them at least and
## when they are first set down; `foot` metres at which somebody on foot drives them off, at a trot and
## at a gallop; `fast` metres at which a fast car does; `near` and `close` metres at which one makes
## way for a slow car, at a walk and at a trot; `far` how far they run, at least and at most.
const HERDS: Dictionary = {
	"zebra": {"count": [7, 14, 10], "apart": [2.5, 3.5, 6.5], "foot": [30.0, 18.0], "fast": 45.0, "near": 18.0, "close": 7.0, "far": [72.0, 98.0]},
	# Many, close together, and nervous: all of them go when one does.
	"wildebeest": {"count": [8, 26, 18], "apart": [2.0, 2.8, 5.5], "foot": [34.0, 20.0], "fast": 48.0, "near": 19.0, "close": 8.0, "far": [75.0, 110.0]},
	# Loosely together, curious, and off at a slow-looking gallop when it gets too close.
	"giraffe": {"count": [2, 8, 5], "apart": [5.0, 8.0, 15.0], "foot": [38.0, 20.0], "fast": 40.0, "near": 13.0, "close": 6.0, "far": [80.0, 120.0]},
	# Close together, and hard to move: they stand and stare.
	# Used to people and cars: they only step aside.
	"cow": {"count": [3, 16, 9], "apart": [2.2, 2.8, 5.5], "foot": [4.0, 2.0], "fast": 9.0, "near": 6.5, "close": 3.5, "far": [16.0, 28.0]},
	"goat": {"count": [4, 18, 10], "apart": [1.0, 1.5, 3.2], "foot": [3.0, 1.5], "fast": 8.0, "near": 5.5, "close": 3.0, "far": [14.0, 24.0]},
	# A family: they close up round the calves, and are not to be hurried.
	"elephant": {"count": [3, 11, 7], "apart": [3.6, 4.5, 9.0], "foot": [30.0, 16.0], "fast": 24.0, "near": 16.0, "close": 9.0, "far": [45.0, 80.0]},
	"buffalo": {"count": [6, 16, 12], "apart": [2.6, 3.2, 5.5], "foot": [20.0, 11.0], "fast": 26.0, "near": 11.0, "close": 5.0, "far": [45.0, 70.0]},
}

## What the group keeps in mind about one of its animals.
class Mind extends RefCounted:
	var animal: WildAnimal
	var task: StringName = &"" ## empty: resting or grazing
	var left: float = 0.0 ## s until it thinks of something else
	var delay: float = -1.0 ## s until it takes fright, negative: not frightened
	var noticed: bool = false ## it has looked at the car that is near
	var goal := Vector2.ZERO
	var edge := Vector2.ZERO ## where it will drink
	var pace: StringName = &"walk"

var map: RideMap
var def: Dictionary
var pride: bool
var herd: Dictionary = {} ## the row of HERDS, empty for a pride
var home := Vector2.ZERO
var water := Vector3.ZERO ## (x, z, radius), radius 0 without water
var minds: Array[Mind] = []
var animals: Array[WildAnimal] = []
var standalone: bool = true ## it steps itself; ParkLife steps it otherwise
var everyone: Array[WildAnimal] = [] ## its own and those of other groups close by

var _rng := RandomNumberGenerator.new()
var _plan: Array = [] ## [kind, coat, seed, spot, yaw, pose] still to be built
var _visitors: Array = []
var _think: float = 0.0
var _stroll: float = 0.0
var _trip: float = 0.0
var _roar: float = 0.0
var _angry: bool = false
var _calm: float = 0.0 ## s until they may attack or take fright again
var _watcher: Mind
var _sides: PackedVector2Array = [] ## the two places a herd that crosses goes between
var _again: float = 4.0 ## s until it may cross


func setup(p_map: RideMap, p_def: Dictionary, p_seed: int) -> void:
	map = p_map
	def = p_def
	_rng.seed = p_seed
	pride = def["kind"] == "pride"
	if not pride:
		herd = HERDS[def["kind"]]
	home = Vector2(def["at"][0], def["at"][1])
	if def.has("crosses"):
		_sides = [home, Vector2(def["crosses"][0], def["crosses"][1])]
	if def.has("water"):
		water = Vector3(def["water"][0], def["water"][1], float(def.get("water_radius", 8.0)))
	var spots: Array[Vector2] = []
	var count: int = clampi(int(def.get("count", 5)), 4, 6) if pride \
			else clampi(int(def.get("count", herd["count"][2])), herd["count"][0], herd["count"][1])
	for i: int in count:
		var at: Vector2 = _spot_near(home, spots, 2.0 if pride else float(herd["apart"][1]), 5.0 if pride else float(herd["apart"][2]))
		spots.append(at)
		var kind: String = def["kind"]
		if pride:
			kind = "lion" if i == 0 else "lioness"
		elif kind == "elephant" and i > 0:
			kind = "elephant_bull" if i == 1 else ("elephant_calf" if i % 3 == 0 else "elephant")
		var pose: StringName = _pose() if pride else ([&"graze", &"graze", &"graze", &"idle"] as Array[StringName])[_rng.randi() % 4]
		if not pride and i == 0:
			pose = &"alert"
		# Maned as "mane" says: the third coat is the short mane of the dry country.
		var coat: int = _rng.randi() % 3 if i == 0 else i % 3
		if pride and i == 0:
			coat = int(def.get("mane", coat))
		_plan.append([kind, coat, _rng.randi(), at, _rng.randf() * TAU, pose])
	_stroll = _rng.randf_range(30.0, 80.0)
	_trip = _rng.randf_range(150.0, 330.0)
	_roar = _rng.randf_range(60.0, 200.0)


## Makes one more of them; false when all are there.
func build_next() -> bool:
	if _plan.is_empty():
		return false
	var next: Array = _plan.pop_front()
	var animal := WildAnimal.make(next[0], next[1], next[2])
	add_child(animal)
	if water.z > 0.0:
		animal.waters = [water]
	animal.others = everyone
	everyone.append(animal)
	animal.place(map, next[3], next[4], next[5])
	animals.append(animal)
	var mind := Mind.new()
	mind.animal = animal
	mind.left = _rng.randf_range(3.0, 30.0 if pride else 12.0)
	minds.append(mind)
	if _watcher == null and next[5] == &"alert":
		_watcher = mind
	return true


func build_all() -> void:
	while build_next():
		pass


func centre() -> Vector2:
	if animals.is_empty():
		return home
	var sum := Vector2.ZERO
	for animal: WildAnimal in animals:
		sum += animal.spot
	return sum / animals.size()


func _physics_process(delta: float) -> void:
	if standalone:
		build_next()
		var camera: Camera3D = get_viewport().get_camera_3d()
		step(delta, [], camera.global_position if camera != null else Vector3(home.x, 0.0, home.y))


func step(delta: float, visitors: Array, eye: Vector3) -> void:
	_visitors = visitors
	_think -= delta
	var cars := PackedVector2Array()
	for visitor: Dictionary in visitors:
		if not visitor["on_foot"]:
			cars.append(_flat(visitor["at"]))
	for mind: Mind in minds:
		var animal: WildAnimal = mind.animal
		animal.cars = cars
		if mind.delay >= 0.0:
			mind.delay -= delta
			if mind.delay < 0.0:
				mind.task = &"flee"
				animal.go(mind.goal, mind.pace, 2.0)
		mind.left -= delta
		animal.step(delta, Vector2(animal.spot.x - eye.x, animal.spot.y - eye.z).length())
	if _think <= 0.0:
		_think += THINK
		_calm = maxf(_calm - THINK, 0.0)
		if pride:
			_think_pride()
		else:
			_think_herd()


static func _flat(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z)


func _good(at: Vector2) -> bool:
	if water.z > 0.0 and at.distance_to(Vector2(water.x, water.y)) < water.z + 2.0:
		return false
	return map.inside(Vector3(at.x, 0.0, at.y), 63.0)


## A free place near another of them, not too near any.
func _spot_near(around: Vector2, taken: Array[Vector2], least: float, most: float) -> Vector2:
	var reach: float = most
	for attempt: int in 80:
		var from: Vector2 = around if taken.is_empty() else taken[_rng.randi() % taken.size()]
		var at: Vector2 = from + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(least, reach)
		var free: bool = _good(at) and at.distance_to(around) < 4.0 + sqrt(taken.size() + 1.0) * least * 1.3
		for other: Vector2 in taken:
			free = free and at.distance_to(other) >= least
		if free:
			return at
		reach += 0.2
	return around + Vector2(least * taken.size(), 0.0)


## Somewhere d metres from a point, as near to the direction `way` as the land allows.
func _clear_way(from: Vector2, way: Vector2, d: float) -> Vector2:
	for turn: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6, 2.3, -2.3, PI]:
		var at: Vector2 = from + way.rotated(turn) * d
		if _good(at) and _good(from.lerp(at, 0.5)):
			return at
	return home


func _pose() -> StringName:
	var roll: float = _rng.randf()
	return &"lie" if roll < 0.5 else (&"sleep" if roll < 0.8 else &"sit")


## The nearest of them to a point, those given first left out.
func _nearest(at: Vector2, but: Array = []) -> Mind:
	var best: Mind = null
	for mind: Mind in minds:
		if mind not in but and (best == null or mind.animal.spot.distance_squared_to(at) < best.animal.spot.distance_squared_to(at)):
			best = mind
	return best


func _send(mind: Mind, task: StringName, to: Vector2, gait: StringName = &"walk", arrive: float = 0.6) -> void:
	mind.task = task
	mind.goal = to
	mind.animal.go(to, gait, arrive)


func _settle(mind: Mind, pose: StringName, seconds: float) -> void:
	mind.task = &""
	mind.animal.rest(pose)
	mind.left = seconds


# ----- lions -----

func _think_pride() -> void:
	var walker: Dictionary = {}
	var near_car: bool = false
	for visitor: Dictionary in _visitors:
		var at: Vector2 = _flat(visitor["at"])
		if visitor["on_foot"]:
			if walker.is_empty() or at.distance_to(centre()) < _flat(walker["at"]).distance_to(centre()):
				walker = visitor
		else:
			for mind: Mind in minds:
				near_car = _mind_car(mind, at) or near_car
	if not near_car:
		for mind: Mind in minds:
			mind.noticed = false
	_mind_walker(walker)
	for mind: Mind in minds:
		_carry_on(mind)
	if _angry or near_car or _calm > 0.0 or minds.is_empty():
		return
	_stroll -= THINK
	_trip -= THINK
	_roar -= THINK
	if _trip <= 0.0 and water.z > 0.0:
		_go_to_water()
	elif _stroll <= 0.0:
		_stroll = _rng.randf_range(45.0, 110.0)
		var mind: Mind = minds[_rng.randi_range(1, minds.size() - 1) if minds.size() > 1 else 0]
		if mind.task == &"":
			var from: Vector2 = mind.animal.spot
			_send(mind, &"stroll", _clear_way(from, Vector2.from_angle(_rng.randf() * TAU), _rng.randf_range(6.0, 15.0)))
	elif _roar <= 0.0:
		_roar = _rng.randf_range(150.0, 360.0)
		if minds[0].task == &"":
			minds[0].task = &"roar"
			minds[0].animal.rest(&"roar")
			minds[0].left = 12.0


func _go_to_water() -> void:
	_trip = _rng.randf_range(200.0, 400.0)
	var pool := Vector2(water.x, water.y)
	var toward: Vector2 = (home - pool).normalized()
	var order: Array = range(1, minds.size())
	order.append(0)
	for place_: int in order.size():
		var mind: Mind = minds[order[place_]]
		# Side by side along the edge, facing the water as they come.
		var side: float = (place_ - (order.size() - 1) * 0.5) * 1.8 / (water.z + 1.3)
		mind.edge = pool + toward.rotated(side) * (water.z + 1.3)
		mind.task = &"queue"
		mind.left = place_ * _rng.randf_range(2.0, 3.5)


func _carry_on(mind: Mind) -> void:
	var animal: WildAnimal = mind.animal
	var busy: bool = animal.moving or animal.backing()
	match mind.task:
		&"":
			if mind.left <= 0.0:
				if animal.level() >= 2 and _rng.randf() < 0.12:
					mind.task = &"yawn"
					animal.rest(&"yawn")
					mind.left = 6.0
				else:
					_settle(mind, _pose(), _rng.randf_range(20.0, 70.0))
		&"yawn", &"roar":
			if mind.left <= 0.0:
				_settle(mind, &"lie", _rng.randf_range(20.0, 60.0))
		&"look":
			if mind.left <= 0.0:
				_settle(mind, &"lie" if animal.level() > 0 else _pose(), _rng.randf_range(15.0, 50.0))
		&"queue":
			if mind.left <= 0.0:
				var pool := Vector2(water.x, water.y)
				_send(mind, &"to_water", pool + (mind.edge - pool).normalized() * (water.z + 4.5), &"walk", 1.2)
		&"to_water":
			if not busy:
				_send(mind, &"to_edge", mind.edge, &"walk", 0.35)
		&"to_edge":
			if not busy:
				mind.task = &"drink"
				animal.rest(&"drink")
				mind.left = _rng.randf_range(15.0, 30.0)
		&"drink":
			if mind.left <= 0.0:
				# Backwards off the edge before it turns for home.
				mind.task = &"leave"
				animal.back(3.0)
		&"leave":
			if not animal.backing():
				_return(mind)
		&"stroll":
			if not busy:
				mind.task = &"pause"
				animal.rest(&"idle")
				mind.left = _rng.randf_range(3.0, 9.0)
		&"pause":
			if mind.left <= 0.0:
				_return(mind)
		&"backoff":
			if not animal.backing():
				_send(mind, &"retreat", mind.goal, &"trot", 1.0)
		&"home", &"aside", &"retreat":
			if not busy:
				_settle(mind, _pose() if mind.task != &"aside" else &"sit", _rng.randf_range(12.0, 50.0))


func _return(mind: Mind) -> void:
	var taken: Array[Vector2] = []
	for other: Mind in minds:
		if other != mind:
			taken.append(other.goal if other.animal.moving else other.animal.spot)
	_send(mind, &"home", _spot_near(home, taken, 2.0, 5.0))


## Returns whether this car is near enough to keep them from their business.
func _mind_car(mind: Mind, car: Vector2) -> bool:
	var animal: WildAnimal = mind.animal
	var d: float = animal.spot.distance_to(car)
	if d > 25.0:
		return false
	if _angry or mind.task == &"retreat":
		return true
	if d < 5.0:
		if mind.task != &"aside":
			var out: Vector2 = (animal.spot - car).normalized()
			_send(mind, &"aside", _clear_way(animal.spot, out, _rng.randf_range(5.0, 8.0)))
	elif not mind.noticed and (mind.task == &"" or mind.task == &"yawn"):
		mind.noticed = true
		mind.task = &"look"
		mind.left = _rng.randf_range(4.0, 9.0)
		match animal.level():
			3: animal.rest(&"lie")
			2: animal.rest(&"sit" if _rng.randf() < 0.3 else &"lie")
			0: animal.rest(&"alert")
	return true


func _mind_walker(walker: Dictionary) -> void:
	if walker.is_empty() or _calm > 0.0:
		if _angry:
			_angry = false
			for mind: Mind in minds:
				if mind.task in [&"alert", &"stalk", &"charge"]:
					_settle(mind, &"sit", _rng.randf_range(5.0, 15.0))
		return
	var at: Vector2 = _flat(walker["at"])
	var first: Mind = _nearest(at)
	if first == null:
		return
	var hunter: Mind = null
	for mind: Mind in minds:
		if mind.task == &"charge" or mind.task == &"stalk":
			hunter = mind
	if hunter == null:
		hunter = first
	var d: float = hunter.animal.spot.distance_to(at)
	if d > 45.0:
		if _angry:
			_angry = false
			for mind: Mind in minds:
				if mind.task in [&"alert", &"stalk", &"charge"]:
					_settle(mind, &"sit", _rng.randf_range(5.0, 15.0))
		return
	_angry = true
	var running: bool = float(walker["speed"]) > 2.5
	if hunter.task == &"charge" or d < 16.0 or running and d < 30.0:
		if d < 1.6 + hunter.animal.length * 0.4:
			_strike(hunter, walker["at"])
			return
		hunter.task = &"charge"
		hunter.animal.go(at, &"run", 1.2 + hunter.animal.length * 0.4, 8.0)
	elif d < 28.0:
		hunter.task = &"stalk"
		hunter.animal.go(at, &"stalk", 10.0)
	var second: Mind = _nearest(at, [hunter])
	for mind: Mind in [hunter, second]:
		if mind != null and mind.task not in [&"stalk", &"charge", &"alert"]:
			mind.task = &"alert"
			mind.animal.rest(&"alert")


func _strike(hunter: Mind, at: Vector3) -> void:
	var animal: WildAnimal = hunter.animal
	strikes.emit(at, animal.global_position)
	_angry = false
	_calm = 60.0
	var from: Vector2 = _flat(at)
	var away: Vector2 = _away_from(from, centre())
	home = _clear_way(from, away, 66.0)
	var taken: Array[Vector2] = []
	for mind: Mind in minds:
		var spot: Vector2 = _spot_near(home, taken, 2.0, 5.0)
		taken.append(spot)
		if mind == hunter:
			# First straight back off it, then turn and follow the rest.
			mind.task = &"backoff"
			mind.goal = spot
			animal.back(2.5)
		else:
			_send(mind, &"retreat", spot, &"trot", 1.0)


# ----- herds -----

## Those of them that are on the road they cross, or about to be.
func in_road() -> PackedVector3Array:
	var found: PackedVector3Array = []
	if _sides.is_empty():
		return found
	var middle: Vector2 = (_sides[0] + _sides[1]) * 0.5
	var over: Vector2 = (home - middle).normalized() # home is where they are going
	for mind: Mind in minds:
		var along: float = (mind.animal.spot - middle).dot(over)
		if along > -IN_ROAD and along < OFF_ROAD and (mind.task == &"cross" or absf(along) < 5.0):
			found.append(mind.animal.position)
	return found


func crossing() -> bool:
	return minds.any(func(mind: Mind) -> bool: return mind.task in [&"to_cross", &"cross"])


func _think_crossing() -> bool:
	if _sides.is_empty():
		return false
	if crossing():
		for mind: Mind in minds:
			if mind.task == &"to_cross" and mind.left <= 0.0:
				_send(mind, &"cross", mind.goal, &"walk" if def["kind"] == "elephant" else &"trot", 1.5)
			elif mind.task == &"cross" and not mind.animal.moving:
				# Something stood in its way: on again, unless it is as good as there.
				if mind.animal.spot.distance_to(mind.goal) < 6.0:
					_settle(mind, &"graze", _rng.randf_range(5.0, 15.0))
				else:
					_send(mind, &"cross", mind.goal, &"walk" if def["kind"] == "elephant" else &"trot", 1.5)
		return true
	_again -= THINK
	if _again > 0.0:
		return false
	var middle: Vector2 = (_sides[0] + _sides[1]) * 0.5
	for visitor: Dictionary in _visitors:
		var d: float = _flat(visitor["at"]).distance_to(middle)
		if d > CROSS_AT.x and d < CROSS_AT.y and animals.size() == minds.size() and _plan.is_empty():
			_cross()
			return true
	return false


## Those nearest the road first, the way they stand to each other kept.
func _cross() -> void:
	_again = _rng.randf_range(CROSS_AGAIN.x, CROSS_AGAIN.y)
	var from: Vector2 = centre()
	home = _sides[1] if from.distance_to(_sides[0]) < from.distance_to(_sides[1]) else _sides[0]
	var over: Vector2 = (home - from).normalized()
	var order: Array[Mind] = minds.duplicate()
	order.sort_custom(func(a: Mind, b: Mind) -> bool: return a.animal.spot.dot(over) > b.animal.spot.dot(over))
	for n: int in order.size():
		order[n].delay = -1.0
		order[n].task = &"to_cross"
		order[n].left = n * CROSS_APART
		order[n].goal = home + (order[n].animal.spot - from)
		order[n].animal.rest(&"alert")


func _think_herd() -> void:
	if _think_crossing():
		return
	var fright: Vector2 = Vector2.INF
	var fright_gait: StringName = &"gallop"
	for visitor: Dictionary in _visitors:
		var at: Vector2 = _flat(visitor["at"])
		var first: Mind = _nearest(at)
		if first == null:
			return
		var d: float = first.animal.spot.distance_to(at)
		if visitor["on_foot"] and d < float(herd["foot"][0]):
			fright = at
			fright_gait = &"gallop" if d < float(herd["foot"][1]) or float(visitor["speed"]) > 2.5 else &"trot"
		elif not visitor["on_foot"] and d < float(herd["fast"]) and float(visitor["speed"]) > 9.0:
			fright = at
		elif not visitor["on_foot"] and d < float(herd["near"]):
			for mind: Mind in minds:
				var own: float = mind.animal.spot.distance_to(at)
				if own < float(herd["near"]) and mind.task in [&"", &"step", &"lookback", &"watch"] and mind.delay < 0.0:
					var out: Vector2 = _away_from(at, mind.animal.spot)
					var gait: StringName = &"trot" if own < float(herd["close"]) else &"walk"
					_send(mind, &"aside", _clear_way(mind.animal.spot, out, _rng.randf_range(8.0, 12.0)), gait, 1.0)
	if fright != Vector2.INF and _calm <= 0.0:
		_scatter(fright, fright_gait)
	for mind: Mind in minds:
		_graze(mind)
	_keep_watch()


## The way from one point past another; any way when they are the same.
func _away_from(from: Vector2, past: Vector2) -> Vector2:
	var way: Vector2 = past - from
	return way.normalized() if way.length_squared() > 0.0001 else Vector2.from_angle(_rng.randf() * TAU)


## The alarm runs from the nearest outwards, and all make off the same way.
func _scatter(from: Vector2, gait: StringName) -> void:
	_calm = 5.0
	var first: Mind = _nearest(from)
	var away: Vector2 = _away_from(from, centre())
	var distance: float = _rng.randf_range(herd["far"][0], herd["far"][1])
	var middle: Vector2 = centre()
	var there: Vector2 = _clear_way(middle, away, distance)
	var widest: float = 1.0
	for mind: Mind in minds:
		widest = maxf(widest, mind.animal.spot.distance_to(first.animal.spot))
	for mind: Mind in minds:
		var goal: Vector2 = there + (mind.animal.spot - middle) * 1.15
		for i: int in 8:
			if _good(goal):
				break
			goal = goal.lerp(there, 0.4)
		mind.goal = goal
		mind.pace = gait
		if mind.task == &"flee":
			mind.animal.go(goal, gait, 2.0)
		else:
			mind.delay = 0.9 * mind.animal.spot.distance_to(first.animal.spot) / widest + _rng.randf_range(0.0, 0.15)
	home = there


func _graze(mind: Mind) -> void:
	var animal: WildAnimal = mind.animal
	if mind.delay >= 0.0 or animal.moving or animal.backing():
		return
	match mind.task:
		&"flee":
			# Round in a short curve to face what it ran from.
			var behind: Vector2 = -animal.forward()
			_send(mind, &"lookback", _clear_way(animal.spot, behind, _rng.randf_range(3.5, 5.0)), &"walk", 0.9)
		&"lookback", &"aside":
			mind.task = &""
			animal.rest(&"alert")
			mind.left = _rng.randf_range(4.0, 11.0)
		&"step":
			mind.task = &""
			animal.rest(&"graze")
			mind.left = _rng.randf_range(5.0, 16.0)
		_:
			if mind.left > 0.0 or mind == _watcher:
				return
			var roll: float = _rng.randf()
			if animal.posing() != &"graze" or roll < 0.3:
				animal.rest(&"graze")
				mind.left = _rng.randf_range(6.0, 18.0)
			elif roll < 0.75:
				var to: Vector2 = animal.spot + animal.forward().rotated(_rng.randf_range(-0.8, 0.8)) * _rng.randf_range(1.5, 4.0)
				if animal.spot.distance_to(home) > 10.0:
					to = animal.spot.move_toward(home, _rng.randf_range(2.0, 4.0))
				if _good(to) and _free(to, mind):
					_send(mind, &"step", to, &"walk", 0.5)
				else:
					mind.left = 2.0
			else:
				var dusty: bool = animal.kind.begins_with("elephant") and roll < 0.87 # red earth thrown over the back
				animal.rest(&"dust" if dusty else (&"idle" if roll < 0.87 else &"alert"))
				mind.left = 7.0 if dusty else _rng.randf_range(3.0, 7.0)


func _free(at: Vector2, asking: Mind) -> bool:
	for mind: Mind in minds:
		if mind != asking and (mind.goal if mind.animal.moving else mind.animal.spot).distance_to(at) < float(herd["apart"][0]):
			return false
	return true


## Somebody always has its head up: the next one lifts before this one goes down.
func _keep_watch() -> void:
	if _watcher != null and _watcher.left > 0.0 and _watcher.task == &"" and _watcher.animal.posing() == &"alert":
		return
	var resting: Array[Mind] = minds.filter(func(m: Mind) -> bool:
		return m != _watcher and m.task == &"" and m.delay < 0.0 and not m.animal.moving)
	if resting.is_empty():
		return
	var last: Mind = _watcher
	_watcher = resting[_rng.randi() % resting.size()]
	_watcher.animal.rest(&"alert")
	_watcher.left = _rng.randf_range(6.0, 14.0)
	if last != null and last.task == &"":
		last.left = _rng.randf_range(1.0, 3.0)
