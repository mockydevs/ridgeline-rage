class_name NamedPerson
extends Node3D
## Somebody of the story: one Person at a fixed place, standing or sitting, who turns to whoever
## they talk with, as Townsfolk.turn_to does. Not one of the town's people, so thieves, police and
## accidents leave them alone.

const TURN: float = 2.6 ## rad/s

var person: Person
var home_heading: float = 0.0
var watched := Vector3.INF ## who is looked at, in the world; INF, nobody
var speaking: bool = false ## the hands may help to say something


## dress: see MarketDress; empty, as the figure comes.
func setup(look: String, at: Vector3, heading: float, seat: float = -1.0, dress: String = "") -> void:
	person = Person.new()
	add_child(person)
	person.setup_as(look)
	if dress != "":
		MarketDress.dress(person, dress)
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.45
	capsule.height = 1.7
	shape.shape = capsule
	shape.position.y = 0.85
	body.add_child(shape)
	person.add_child(body)
	person.motion.starts(float(absi(hash(look)) % 97))
	person.global_position = at
	person.rotation.y = heading
	home_heading = heading
	if seat > 0.0:
		person.seat = seat
		person.sitting = true
	else:
		person.motion.pastime.allowed = true


func _process(delta: float) -> void:
	var near: bool = watched != Vector3.INF
	person.motion.watch = watched
	# Standing about for its own sake waits, but not the hands of who speaks.
	if near and not speaking:
		person.motion.pastime.pause(1.5)
	if person.sitting:
		return
	var goal: float = home_heading
	if near:
		var way: Vector3 = watched - person.global_position
		goal = atan2(-way.x, -way.z)
	var off: float = angle_difference(person.rotation.y, goal)
	var turn: float = clampf(off * 4.0, -TURN, TURN) if absf(off) > 0.05 else 0.0
	person.rotation.y += turn * delta
	person.turning = turn
