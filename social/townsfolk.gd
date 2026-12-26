class_name Townsfolk
extends Node3D
## People about in a place whom the player can talk to. What they think of the player lives on while
## the session runs: `known` keeps it when the place is left.

const NAMES: Dictionary = {
	"woman": ["Achieng", "Wanjiku", "Nafula", "Amina", "Chebet", "Moraa", "Mumbua", "Zawadi", "Akinyi", "Njeri"],
	"man": ["Otieno", "Kamau", "Wafula", "Juma", "Kiprop", "Omondi", "Mutua", "Baraka"],
}
## Who stands about: figures of Person.NAMES.
const LOOKS: Array[String] = ["woman3_b", "man7", "woman2", "woman7_b", "woman4_b", "man4", "woman6_b", "woman5"]
const NEAR: float = 2.4 ## m at which one can talk

## Where one of them is, and why.
class Spot:
	var at: Vector3
	var face: float ## rad
	var group: int ## those of one number talk; -1: alone
	var does: int = -1 ## a StandHands.Way they keep to, or -1
	var seat: float = 0.0 ## m that they sit up, or 0

	func _init(where: Vector3, faces: float, with: int) -> void:
		at = where
		face = faces
		group = with


const NOTICES: float = 4.0 ## m from which they look at somebody who comes
const GREETS: float = 3.5 ## s that they look, unless they are spoken to
const CLOSE: float = 2.2 ## m within which they go on looking
const HEARS: float = 12.0 ## m from which they look round at an engine
const MINDS: float = 16.0 ## m within which they watch where a vehicle goes, and step aside
const BACK: float = 1.1 ## m/s back to where they stood
const STEADY: float = 3.0 ## see Reaction: a near miss makes them jump aside, not run away

## Somebody was knocked over by the vehicle of that id.
signal ran_down(person: Person, by: int)

var looks: Array[String] = LOOKS
var people: Array[Person] = []
var _numbers: Array[int] = []
var _spots: Array[Spot] = []
var _eyes: Array[Gazer] = []
var _arms: Array[StandHands] = []
var _chats: Dictionary = {} # group -> Chat
var _greeted: PackedFloat32Array = [] # s they have looked at the newcomer, 0 while there is none
var _newcomer: Node3D
var around: Commotion ## what moves about; unset, they mind nothing
var height: Callable ## see Reaction
var dry: Callable ## see Reaction
var _vehicles := Commotion.new() # of `around`, only what drives
var _minds: Array[Reaction] = [] # of each one, or null as long as no vehicle has come near them
var _aside: PackedByteArray = [] # 1 while they mind a vehicle or are on their way back
var _hiding: Dictionary = {} # number of the person -> [TakeCover or null, s until they go down, s they stay there]


## spots: where they stand, soles on the ground. known: number -> Acquaintance, filled here.
func setup(place: StringName, spots: PackedVector3Array, middle: Vector3, known: Dictionary) -> void:
	for n: int in spots.size():
		var number: int = hash(place) % 100000 + n
		var person := Person.new()
		add_child(person)
		person.setup_as(look_of(n))
		person.motion.starts(float(number % 97))
		person.motion.pastime.allowed = true
		person.global_position = spots[n]
		_face(person, middle)
		people.append(person)
		_numbers.append(number)
		if not known.has(number):
			known[number] = Acquaintance.new(number)


## Gives everybody a reason to be there. newcomer: whom they notice when they come near.
func arrange(spots: Array[Spot], newcomer: Node3D) -> void:
	_spots = spots
	_newcomer = newcomer
	for n: int in people.size():
		var eyes := Gazer.new()
		eyes.person = people[n]
		_eyes.append(eyes)
		_greeted.append(0.0)
		_minds.append(null)
		_aside.append(0)
		people[n].rotation.y = spots[n].face
		people[n].motion.pastime.cramped = spots[n].group >= 0
		_arms.append(StandHands.give(people[n], _numbers[n]))
		if spots[n].does >= 0:
			_arms[n].only(spots[n].does as StandHands.Way)
		if spots[n].seat > 0.0:
			people[n].seat = spots[n].seat
			people[n].sitting = true
		if spots[n].group >= 0 and not _chats.has(spots[n].group):
			_chats[spots[n].group] = Chat.new(_numbers[n])


## What drives near them, taken from what moves about.
func _find_vehicles() -> void:
	_vehicles.movers.clear()
	if around == null:
		return
	for mover: Commotion.Mover in around.movers:
		if not mover.walks and mover.velocity.length_squared() > 0.25:
			_vehicles.movers.append(mover)


## Whether they mind a vehicle: out of its way, and back to their place when it is gone.
func _steps_aside(n: int, delta: float) -> bool:
	var person: Person = people[n]
	var home: Vector3 = _spots[n].at - person.global_position
	home.y = 0.0
	var least: float = INF
	var kept: bool = false # whether something is still at their place, or on its way there
	for mover: Commotion.Mover in _vehicles.movers:
		var way: Vector3 = person.global_position - mover.at
		least = minf(least, way.length_squared())
		var there: Vector3 = _spots[n].at - mover.at
		kept = kept or there.length() < 3.0 or there.length() < MINDS and there.dot(mover.velocity) > 0.0
	if _aside[n] == 0:
		if least > MINDS * MINDS:
			return false
		if _minds[n] == null:
			_minds[n] = Reaction.new(person, 300 + _numbers[n] % 97)
			_minds[n].height = height
			_minds[n].free = dry
			_minds[n].steady = STEADY
			_minds[n].run_down.connect(func(by: int) -> void: ran_down.emit(person, by))
		_minds[n].placed()
		_aside[n] = 1
	var one: Reaction = _minds[n]
	var wish := Vector3.ZERO
	if one.is_calm():
		if home.length() > 0.12:
			wish = home.normalized() * BACK if not kept else Vector3.ZERO
		elif least > MINDS * MINDS and absf(angle_difference(person.rotation.y, _spots[n].face)) < 0.1:
			_aside[n] = 0
			one.placed()
			person.gait = 0.0
			person.turning = 0.0
			return false
	one.step(delta, wish, _vehicles, _spots[n].face)
	# An engine close by makes them look, though it goes past.
	if one.is_calm() and wish == Vector3.ZERO and person.motion.watch == Vector3.INF:
		for mover: Commotion.Mover in _vehicles.movers:
			if mover.at.distance_squared_to(person.global_position) < HEARS * HEARS:
				person.motion.watch = mover.at + Vector3.UP * 1.1
				break
	return true


func _live(delta: float) -> void:
	_find_vehicles()
	for n: int in _spots.size():
		var person: Person = people[n]
		var busy: bool = _hiding.has(n) or not person.visible or not person.can_process()
		if busy:
			_arms[n].stands = false
			continue
		var away: float = _newcomer.global_position.distance_to(person.global_position) if is_instance_valid(_newcomer) and _newcomer.is_inside_tree() else INF
		_greeted[n] = _greeted[n] + delta if away < NOTICES else 0.0
		var greets: bool = away < CLOSE or _greeted[n] > 0.0 and _greeted[n] < GREETS
		_arms[n].stands = not person.sitting and not person.motion.pastime.is_busy()
		if not person.sitting and _steps_aside(n, delta):
			_arms[n].stands = _arms[n].stands and _minds[n].is_calm() and person.gait < 0.05
			continue
		if not person.sitting and _steps_aside(n, delta):
			_arms[n].stands = _arms[n].stands and _minds[n].is_calm() and person.gait < 0.05
			continue
		if greets:
			_eyes[n].sees(_newcomer.global_position + Vector3.UP * 1.6, 0.4)
		elif _spots[n].group >= 0:
			(_chats[_spots[n].group] as Chat).joins(_eyes[n])
		if away > NOTICES and not person.sitting:
			var back: float = angle_difference(person.rotation.y, _spots[n].face)
			person.turning = clampf(back * 2.0, -1.6, 1.6) if absf(back) > 0.02 else 0.0
			person.rotation.y += person.turning * delta
		else:
			person.turning = 0.0
		_eyes[n].gaze(delta)
	for group: int in _chats:
		(_chats[group] as Chat).step(delta)


## The nearest one within reach, or -1.
func near(at: Vector3) -> int:
	var best: int = -1
	var least: float = NEAR
	for n: int in people.size():
		var away: float = Vector2(people[n].global_position.x - at.x, people[n].global_position.z - at.z).length()
		if away < least and not _hiding.has(n) and not _is_down(n):
			least = away
			best = n
	return best


func _is_down(n: int) -> bool:
	return n < _minds.size() and _minds[n] != null and _minds[n].mood == Reaction.Mood.DOWN


## Shots: they go down where they are, and get up again when it has been quiet.
func gunfire(at: Vector3) -> void:
	for n: int in people.size():
		if people[n].sitting and n < _spots.size() and people[n].global_position.distance_to(at) < Reaction.SHOTS.y:
			# Off the sacks, and down like the others.
			people[n].sitting = false
			people[n].global_position -= people[n].global_basis.z * 0.55
			people[n].motion.placed()
		if _is_down(n) or not people[n].visible or people[n].sitting or people[n].global_position.distance_to(at) > Reaction.SHOTS.y:
			continue
		if _hiding.has(n):
			_hiding[n][2] = maxf(_hiding[n][2], randf_range(4.0, 9.0))
		else:
			_hiding[n] = [null, randf_range(0.1, 0.8), randf_range(6.0, 12.0)]


func _process(delta: float) -> void:
	_live(delta)
	for n: int in _hiding.keys():
		var one: Array = _hiding[n]
		if one[0] == null:
			one[1] -= delta
			if one[1] <= 0.0:
				one[0] = TakeCover.begin(people[n], randf() < 0.6)
			continue
		one[2] -= delta
		if not is_instance_valid(one[0]) or (one[0] as TakeCover).over:
			_hiding.erase(n)
		elif one[2] <= 0.0 or not people[n].visible:
			(one[0] as TakeCover).let_go()


func number(n: int) -> int:
	return _numbers[n]


func name_of(n: int) -> String:
	var kind: String = "woman" if is_woman(n) else "man"
	return NAMES[kind][_numbers[n] % (NAMES[kind] as Array).size()]


func look_of(n: int) -> String:
	return looks[n % looks.size()]


func is_woman(n: int) -> bool:
	return look_of(n).begins_with("woman")


func turn_to(n: int, at: Vector3) -> void:
	if people[n].sitting:
		return
	_face(people[n], at)


static func _face(person: Person, at: Vector3) -> void:
	var way: Vector3 = at - person.global_position
	person.rotation.y = atan2(-way.x, -way.z)
