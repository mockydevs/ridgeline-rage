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

var looks: Array[String] = LOOKS
var people: Array[Person] = []
var _numbers: Array[int] = []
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


## The nearest one within reach, or -1.
func near(at: Vector3) -> int:
	var best: int = -1
	var least: float = NEAR
	for n: int in people.size():
		var away: float = Vector2(people[n].global_position.x - at.x, people[n].global_position.z - at.z).length()
		if away < least and not _hiding.has(n):
			least = away
			best = n
	return best


## Shots: they go down where they are, and get up again when it has been quiet.
func gunfire(at: Vector3) -> void:
	for n: int in people.size():
		if not people[n].visible or people[n].sitting or people[n].global_position.distance_to(at) > Reaction.SHOTS.y:
			continue
		if _hiding.has(n):
			_hiding[n][2] = maxf(_hiding[n][2], randf_range(4.0, 9.0))
		else:
			_hiding[n] = [null, randf_range(0.1, 0.8), randf_range(6.0, 12.0)]


func _process(delta: float) -> void:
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
