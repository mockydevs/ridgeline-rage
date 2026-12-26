class_name NamedPerson
extends Node3D
## Somebody of the story: one Person at a fixed place, standing or sitting, who turns to whoever
## they talk with, as Townsfolk.turn_to does. Not one of the town's people, so thieves, police and
## accidents leave them alone.

const TURN: float = 2.6 ## rad/s
const PACE: float = 1.2 ## m/s

var person: Person
var home_heading: float = 0.0
var watched := Vector3.INF ## who is looked at, in the world; INF, nobody
var speaking: bool = false ## the hands may help to say something

var _way: Array[Vector3] = [] ## still to be walked, in the world
var _ends: float = 0.0 # rad, how they stand at the end of it
var _ground := Callable() # a place -> the height of the ground there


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


## Along the points, on the ground, and then standing there turned to `heading`.
func walk(way: Array[Vector3], heading: float, ground: Callable) -> void:
	_way = way.duplicate()
	_ends = heading
	_ground = ground


func walking() -> bool:
	return not _way.is_empty()


func _step(delta: float) -> void:
	var at: Vector3 = person.global_position
	var to: Vector3 = _way[0] - at
	to.y = 0.0
	var off: float = angle_difference(person.rotation.y, atan2(-to.x, -to.z))
	var turn: float = clampf(off * 6.0, -TURN * 2.0, TURN * 2.0)
	person.rotation.y += turn * delta
	person.turning = turn
	person.gait = PACE * clampf(cos(off), 0.0, 1.0)
	at += to.limit_length(person.gait * delta)
	at.y = _ground.call(at)
	person.global_position = at
	if to.length() > 0.12:
		return
	_way.pop_front()
	if _way.is_empty():
		person.gait = 0.0
		person.turning = 0.0
		home_heading = _ends


func _process(delta: float) -> void:
	if walking():
		person.motion.watch = Vector3.INF
		_step(delta)
		return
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
