class_name Townsfolk
extends Node3D
## People about in a place whom the player can talk to. What they think of the player lives on while
## the session runs: `known` keeps it when the place is left.

const NAMES: Dictionary = {
	"woman": ["Achieng", "Wanjiku", "Nafula", "Amina", "Chebet", "Moraa", "Mumbua", "Zawadi", "Akinyi", "Njeri"],
	"man": ["Otieno", "Kamau", "Wafula", "Juma", "Kiprop", "Omondi", "Mutua", "Baraka"],
}
## Who stands about: figures of Person.NAMES.
const LOOKS: Array[String] = ["woman3_b", "man3_b", "woman2", "woman7_b", "woman4_b", "man2_b", "woman6_b", "woman5"]
const NEAR: float = 2.4 ## m at which one can talk

var looks: Array[String] = LOOKS
var people: Array[Person] = []
var _numbers: Array[int] = []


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
		if away < least:
			least = away
			best = n
	return best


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
