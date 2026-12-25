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
const LOOKS: Array[String] = ["woman2", "man3", "woman4_b", "man2", "woman3", "man_b", "woman2_b", "man2_b", "woman4", "man3_b"]

var people: Array[Person] = []
var _map: CityMap
var _posts: Array[Dictionary] = []
var _at: PackedInt32Array = [] # the place each has, or -1
var _taken: Dictionary = {}
var _ahead: PackedFloat32Array = [] # 1 on the way out, -1 on the way back
var _rests: PackedFloat32Array = [] # s one stands still for
var _next: float = 0.0


## posts: {at: Vector3, face: Vector3, to: Vector3 for whoever walks there and back}.
func setup(map: CityMap, posts: Array[Dictionary]) -> void:
	_map = map
	_posts = posts
	Pastime.warm()
	for n: int in mini(MOST, posts.size()):
		var person := Person.new()
		add_child(person)
		person.setup_as(LOOKS[n % LOOKS.size()])
		person.motion.starts(n * 1.7)
		person.motion.pastime.allowed = true
		person.visible = false
		person.process_mode = Node.PROCESS_MODE_DISABLED
		people.append(person)
		_at.append(-1)
		_ahead.append(1.0)
		_rests.append(0.0)


## Gives the places round here to whoever is free. at_once: also those close by.
func gather(eye: Vector3, at_once: bool = false) -> void:
	for n: int in people.size():
		if _at[n] >= 0 and people[n].global_position.distance_to(eye) > GONE:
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
	if _next < 0.0:
		_next = 0.5
		gather(eye)
		for n: int in people.size():
			if _at[n] >= 0:
				_enliven(n, eye)
	for n: int in people.size():
		if _at[n] >= 0 and _posts[_at[n]].has("to"):
			_stroll(n, delta, eye)


## A face lives only where it can be seen; two at a stall talk now and then.
func _enliven(n: int, eye: Vector3) -> void:
	var close: bool = people[n].global_position.distance_to(eye) < 14.0
	if not close and people[n].get_node_or_null("Life") == null:
		return
	var life: FaceLife = FaceLife.of(people[n])
	life.name = "Life"
	life.process_mode = Node.PROCESS_MODE_INHERIT if close else Node.PROCESS_MODE_DISABLED
	if close and not life.is_speaking() and _posts[_at[n]].get("talks", false) and randf() < 0.12:
		life.say("Karibu, nyanya ni freshi leo, bei ni nzuri")
		life.smile = randf_range(0.1, 0.7)


## Along the shops, a rest at the end, and back. Whoever has the viewer in the way waits.
func _stroll(n: int, delta: float, eye: Vector3) -> void:
	var person: Person = people[n]
	var post: Dictionary = _posts[_at[n]]
	var goal: Vector3 = post["to"] if _ahead[n] > 0.0 else post["at"]
	var way: Vector3 = goal - person.global_position
	way.y = 0.0
	_rests[n] = maxf(_rests[n] - delta, 0.0)
	if way.length() < 0.35:
		_ahead[n] = -_ahead[n]
		_rests[n] = 2.0 + fmod(float(_at[n]) * 1.37, 6.0)
		return
	var off: float = angle_difference(person.rotation.y, _heading(way))
	person.turning = clampf(off * 3.0, -2.2, 2.2) if _rests[n] <= 0.0 else 0.0
	person.rotation.y += person.turning * delta
	var before: Vector3 = person.global_position - person.global_basis.z * 0.9
	var blocked: bool = Vector2(before.x - eye.x, before.z - eye.z).length() < 0.9
	var pace: float = PACE * clampf(cos(off) * 1.4 - 0.3, 0.0, 1.0) if _rests[n] <= 0.0 and not blocked else 0.0
	person.gait = move_toward(person.gait, pace, 2.2 * delta)
	if person.gait > 0.0:
		person.global_position -= person.global_basis.z * person.gait * delta
		person.global_position.y = _map.height_at(person.global_position)
