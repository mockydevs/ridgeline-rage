class_name TownLife
extends Node3D

## People at the shops and stalls of a town: they sell, buy, stand about or walk past. A town has
## places for hundreds and there are only MOST of them, who take the places nearest the viewer.
## Nobody appears or goes close by, unless the viewer has only just come.

const MOST: int = 10
const NEAR: float = 80.0 ## m within which places are taken
const GONE: float = 95.0 ## m at which one is left again
const UNSEEN: float = 32.0 ## m nearer than which nobody appears
const PACE: float = 1.15 ## m/s
const REACH: float = 2.7 ## m from whoever sells, across the table
const LOOKS: Array[String] = ["woman2", "man5", "woman4_b", "man4", "woman3", "man7_b", "woman2_b", "man6", "woman4", "man2_b"]
const CALLS: Array[StringName] = [&"karibu_mteja", &"freshi", &"bei", &"karibu", &"karibu_tena"]
const QUIET: float = 5.0 ## s at least between two calls anywhere

var people: Array[Person] = []
var busy: int = -1 ## who is talking to the player
var customer := Vector3.INF ## where the player stands meanwhile
var player: Walker ## who walks among them, if anybody
var around := Commotion.new()
var reactions: Array[Reaction] = []
var _behind := Commotion.new() # the same for whoever stands behind a table: nobody walks into them
var _returns: Array[bool] = []
var _map: CityMap
var _posts: Array[Dictionary] = []
var _at: PackedInt32Array = [] # the place each has, or -1
var _taken: Dictionary = {}
var _ahead: PackedFloat32Array = [] # 1 on the way out, -1 on the way back
var _rests: PackedFloat32Array = [] # s one stands still for
var _next: float = 0.0
var _quiet: float = 2.0 # s until somebody may call again


## posts: {at: Vector3, face: Vector3, to: Vector3 for whoever walks there and back}.
func setup(map: CityMap, posts: Array[Dictionary]) -> void:
	_map = map
	_posts = posts
	Pastime.warm()
	_behind.noises = around.noises
	for n: int in mini(MOST, posts.size()):
		var person := Person.new()
		add_child(person)
		person.setup_as(LOOKS[n % LOOKS.size()])
		person.motion.starts(n * 1.7)
		person.motion.pastime.allowed = true
		person.visible = false
		person.process_mode = Node.PROCESS_MODE_DISABLED
		people.append(person)
		var one := Reaction.new(person, n)
		one.height = map.height_at
		one.free = _dry
		reactions.append(one)
		_returns.append(false)
		_at.append(-1)
		_ahead.append(1.0)
		_rests.append(0.0)


## Who sells within reach of somebody at the table's front, or -1.
func seller_near(at: Vector3) -> int:
	var best: int = -1
	var least: float = REACH
	for n: int in people.size():
		if _at[n] < 0 or stall_of(n) < 0 or not reactions[n].is_calm() or _returns[n]:
			continue
		var way: Vector3 = at - people[n].global_position
		way.y = 0.0
		if way.length() < least and way.dot(_posts[_at[n]]["face"]) > 0.0:
			least = way.length()
			best = n
	return best


## The number of the stall that one sells at, or -1.
func stall_of(n: int) -> int:
	return _posts[_at[n]].get("stall", -1) if _at[n] >= 0 else -1


## Gives the places round here to whoever is free. at_once: also those close by.
func gather(eye: Vector3, at_once: bool = false) -> void:
	for n: int in people.size():
		if _at[n] >= 0 and n != busy and people[n].global_position.distance_to(eye) > GONE:
			_taken.erase(_at[n])
			_at[n] = -1
			people[n].visible = false
			people[n].process_mode = Node.PROCESS_MODE_DISABLED
	var free: int = _at.count(-1)
	if free == 0:
		return
	var near: Array[Vector2] = []
	for index: int in _posts.size():
		var away: float = (_posts[index]["at"] as Vector3).distance_to(eye)
		if away < NEAR and (at_once or away > UNSEEN) and not _taken.has(index):
			near.append(Vector2(away, index))
	near.sort()
	for place: Vector2 in near.slice(0, free):
		# Not always the same face at the nearest stall.
		var n: int = int(place.y) * 7 % people.size()
		while _at[n] >= 0:
			n = (n + 1) % people.size()
		_take(n, int(place.y))


func _take(n: int, index: int) -> void:
	var post: Dictionary = _posts[index]
	var person: Person = people[n]
	_at[n] = index
	_taken[index] = true
	_ahead[n] = 1.0
	_rests[n] = 0.0
	person.gait = 0.0
	person.turning = 0.0
	person.global_position = post["at"]
	person.rotation.y = _heading(post["face"])
	person.motion.placed()
	reactions[n].placed()
	_returns[n] = false
	if post.has("table"):
		var kind: int = MarketStall.sells(post.get("stall", post.get("buys", 0)))
		StallHands.give_hands(person, post["table"], kind, post.has("stall"), index)
	else:
		StallHands.forget(person)
	if post.has("stall"):
		reactions[n].steady = 1.4 # they have seen much
	person.visible = true
	person.process_mode = Node.PROCESS_MODE_INHERIT


static func _heading(way: Vector3) -> float:
	return atan2(-way.x, -way.z)


func _process(delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	var eye: Vector3 = camera.global_position
	_next -= delta
	_quiet -= delta
	if _next < 0.0:
		_next = 0.5
		gather(eye)
		for n: int in people.size():
			if _at[n] >= 0:
				_enliven(n, eye)
	around.begin(delta)
	if is_instance_valid(player) and player.is_inside_tree() and player.visible and not player.swimming:
		around.add_walker(player)
	for n: int in people.size():
		if _at[n] >= 0:
			_live(n, delta, eye)


## A face lives only where it can be seen; two at a stall talk now and then.
func _enliven(n: int, eye: Vector3) -> void:
	var close: bool = people[n].global_position.distance_to(eye) < 14.0
	if not close and people[n].get_node_or_null("Life") == null:
		return
	var life: FaceLife = FaceLife.of(people[n])
	life.name = "Life"
	life.process_mode = Node.PROCESS_MODE_INHERIT if close else Node.PROCESS_MODE_DISABLED
	if n == busy or not reactions[n].is_calm():
		return
	if close and not life.is_speaking() and _posts[_at[n]].get("talks", false) and randf() < 0.12:
		# Whoever sells calls out aloud, one after the other; the rest only chat.
		if stall_of(n) >= 0 and _quiet <= 0.0 and busy < 0:
			_quiet = QUIET + randf() * 6.0
			life.say("", CALLS[randi() % CALLS.size()])
		else:
			life.say("Karibu, nyanya ni freshi leo, bei ni nzuri")
		life.smile = randf_range(0.1, 0.7)


## Somebody's next step: to their place, along the shops, or wherever fright takes them.
func _live(n: int, delta: float, eye: Vector3) -> void:
	var post: Dictionary = _posts[_at[n]]
	var one: Reaction = reactions[n]
	var hands: StallHands = StallHands.of(people[n])
	if hands != null:
		hands.free = n != busy and one.is_calm() and not _returns[n]
	if n == busy:
		# Whoever serves the player stays with them.
		one.step(delta, _back(n), null, _heading(post["face"]))
	elif post.has("to"):
		one.step(delta, _stroll(n, delta, eye), around)
	else:
		one.step(delta, _back(n), _behind if post.has("stall") else around, _faces(n))


## Another customer turns half round to whoever is being served, and back afterwards.
func _faces(n: int) -> float:
	var post: Dictionary = _posts[_at[n]]
	var goal: float = _heading(post["face"])
	if post.has("buys") and busy >= 0 and stall_of(busy) == post["buys"] and customer != Vector3.INF:
		goal += clampf(angle_difference(goal, _heading(customer - people[n].global_position)), -0.75, 0.75)
	return goal


## m/s back to one's place after having been pushed or frightened away; a seller goes round the table.
func _back(n: int) -> Vector3:
	var post: Dictionary = _posts[_at[n]]
	var goal: Vector3 = post["at"]
	var way: Vector3 = goal - people[n].global_position
	way.y = 0.0
	if way.length() < (0.12 if _returns[n] else 0.35):
		_returns[n] = false
		return Vector3.ZERO
	_returns[n] = true
	if post.has("stall") and way.length() > 0.9:
		var face: Vector3 = post["face"]
		var side := Vector3(-face.z, 0.0, face.x)
		var ahead: float = -way.dot(face)
		var aside: float = -way.dot(side)
		var out: float = 1.0 if aside >= 0.0 else -1.0
		if ahead > -0.4 and absf(aside) < 1.7:
			way = side * out + face * (0.4 if ahead < 1.6 and ahead > 0.6 else 0.0) # out along the table
		elif ahead > -0.4:
			way = -face
	return way.normalized() * minf(PACE, maxf(way.length() * 1.6, 0.35))


## m/s along the shops, a rest at the end, and back. Whoever has the viewer in the way waits.
func _stroll(n: int, delta: float, eye: Vector3) -> Vector3:
	var person: Person = people[n]
	var post: Dictionary = _posts[_at[n]]
	var goal: Vector3 = post["to"] if _ahead[n] > 0.0 else post["at"]
	var way: Vector3 = goal - person.global_position
	way.y = 0.0
	_rests[n] = maxf(_rests[n] - delta, 0.0)
	if way.length() < 0.35:
		_ahead[n] = -_ahead[n]
		_rests[n] = 2.0 + fmod(float(_at[n]) * 1.37, 6.0)
		return Vector3.ZERO
	var before: Vector3 = person.global_position - person.global_basis.z * 0.9
	if _rests[n] > 0.0 or Vector2(before.x - eye.x, before.z - eye.z).length() < 0.9:
		return Vector3.ZERO
	return way.normalized() * PACE


## Something loud: 1 a crash, less for less.
func hears(at: Vector3, loud: float) -> void:
	around.noise(at, loud)


## Nobody runs into the lake.
func _dry(at: Vector3) -> bool:
	return _map.water_depth(at) <= 0.0
