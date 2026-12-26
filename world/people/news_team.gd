class_name NewsTeam
extends Node3D
## A reporter and one with a camera, of a station that does not exist. They come on foot from out of
## sight, stand before what has happened, and tell it to the camera.

signal says(words: String)

const LOOKS: Array[String] = ["woman3", "man4_b"]
const FROM: Vector2 = Vector2(24.0, 40.0) ## m away from it that they come from
const BEFORE: float = 5.4 ## m from it that the reporter stands
const APART: float = 2.3 ## m from the reporter to the camera
const PACE: float = 1.9 ## m/s
const TALKS: float = 6.5 ## s for each thing they say
const LATEST: float = 60.0 ## s on the way, at most

class Member extends RefCounted:
	var person: Person
	var one: Reaction
	var hands: NewsHands
	var errand: Errand
	var place := Vector3.ZERO
	var there: bool = false


var members: Array[Member] = []
var ways := TownWays.new()
var words: PackedStringArray = []

var _at := Vector3.ZERO
var _time: float = 0.0
var _next: float = 1.5
var _said: int = 0
var _leaves: bool = false
var _home := Vector3.ZERO


## at: what they report on. from: where they come from. open: (Vector3) -> bool, whether one can stand there.
func begin(at: Vector3, from: Vector3, height: Callable, dry: Callable, open: Callable) -> void:
	_at = at
	_home = from
	ways.dry = dry
	ways.height = height
	ways.begin(at)
	var way: Vector3 = from - at
	way.y = 0.0
	way = way.normalized()
	# The first direction, from where they come on round, with room for both.
	for turn: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6, 2.3, -2.3, 3.1]:
		var out: Vector3 = way.rotated(Vector3.UP, turn)
		if not open.is_valid() or open.call(at + out * BEFORE) and open.call(at + out * (BEFORE + APART)):
			way = out
			break
	for n: int in 2:
		var member := Member.new()
		member.person = Person.new()
		add_child(member.person)
		member.person.setup_as(LOOKS[n])
		member.person.global_position = from + way.cross(Vector3.UP) * (n - 0.5) * 1.1
		member.person.global_position.y = height.call(member.person.global_position)
		member.person.rotation.y = atan2(way.x, way.z)
		member.one = Reaction.new(member.person, 700 + n)
		member.one.height = height
		member.one.steady = 1.8 # it is their work
		member.hands = NewsHands.give_to(member.person, n == 1)
		member.errand = Errand.new(member.one, ways)
		member.place = at + way * (BEFORE + APART * n) + way.cross(Vector3.UP) * 0.35 * (n * 2.0 - 1.0)
		member.person.motion.placed()
		members.append(member)


func is_filming() -> bool:
	return not members.is_empty() and members.all(func(member: Member) -> bool: return member.there) and not _leaves


func leave() -> void:
	_leaves = true
	_time = 0.0
	for member: Member in members:
		member.there = false
		member.hands.works = false


func is_gone() -> bool:
	return members.is_empty()


func _physics_process(_delta: float) -> void:
	if ways.centre != Vector3.INF and not ways.is_ready():
		ways.step(get_world_3d().direct_space_state)


func _process(delta: float) -> void:
	if members.is_empty():
		return
	_time += delta
	for n: int in 2:
		var member: Member = members[n]
		var to: Vector3 = _home if _leaves else member.place
		var wish := Vector3.ZERO
		var face: float = INF
		if member.one.is_calm():
			if not member.there and ways.is_ready():
				wish = member.errand.towards(to, PACE, delta)
				member.there = Errand.flat(member.person.global_position, to) < 0.35 or _time > LATEST and not _leaves
			if member.there and not _leaves:
				wish = Vector3.ZERO
				# The reporter to the camera, the camera to the reporter and what lies behind.
				var look: Vector3 = (members[1 - n].person.global_position if n == 0 else _at.lerp(members[0].person.global_position, 0.6)) - member.person.global_position
				face = atan2(-look.x, -look.z)
		member.hands.works = member.there and not _leaves and member.one.is_calm()
		member.one.step(delta, wish, null, face)
	if is_filming():
		_next -= delta
		if _next <= 0.0 and _said < words.size():
			_next = TALKS
			says.emit(words[_said])
			_said += 1
		members[0].person.face(&"Talk", (0.5 + 0.5 * sin(_time * 11.0)) * (0.6 + 0.4 * sin(_time * 2.3)) if _said > 0 and _next > 0.8 and _said <= words.size() else 0.0)
	if _leaves and (_time > 40.0 or members.all(func(member: Member) -> bool: return Errand.flat(member.person.global_position, _home) < 1.5)):
		for member: Member in members:
			member.person.queue_free()
		members.clear()


func in_street() -> Array[Reaction]:
	var found: Array[Reaction] = []
	for member: Member in members:
		found.append(member.one)
	return found
