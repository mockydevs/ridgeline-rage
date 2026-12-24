class_name Commotion
extends RefCounted
## What goes on round people in the street: what moves there, and what has just been heard. Whoever runs
## the place fills it once a frame; each Reaction reads it.

const CRASH: float = 1.0
const HORN: float = 0.45
const KNOCK: float = 0.7 ## a vehicle hits somebody
const CARRIES: float = 60.0 ## m at which a noise of 1 is no longer heard


class Mover extends RefCounted:
	var id: int
	var at: Vector3
	var velocity: Vector3
	var forward: Vector3
	var half: Vector2 ## m from the middle to the side and to the front
	var walks: bool ## somebody on foot: nothing to be afraid of


class Sound extends RefCounted:
	var number: int
	var at: Vector3
	var loud: float
	var age: float = 0.0


var movers: Array[Mover] = []
var noises: Array[Sound] = []
var _count: int = 0
var _horns: Dictionary = {}


## Begins a frame: what moved is told anew each time, noises fade by themselves.
func begin(delta: float) -> void:
	movers.clear()
	for n: int in range(noises.size() - 1, -1, -1):
		noises[n].age += delta
		if noises[n].age > 0.5:
			noises.remove_at(n)


func add(id: int, at: Vector3, velocity: Vector3, forward: Vector3, half: Vector2, walks: bool = false) -> void:
	var mover := Mover.new()
	mover.id = id
	mover.at = at
	mover.velocity = Vector3(velocity.x, 0.0, velocity.z)
	mover.forward = Vector3(forward.x, 0.0, forward.z).normalized()
	mover.half = half
	mover.walks = walks
	movers.append(mover)


func add_walker(walker: Walker) -> void:
	add(walker.get_instance_id(), walker.global_position, walker.velocity, -walker.global_basis.z, Vector2(0.28, 0.2), true)


## The vehicles of a map within `reach` of a place, and their horns.
func add_traffic(traffic: Traffic, eye: Vector3, reach: float = 110.0) -> void:
	for v: TrafficVehicle in traffic.vehicles:
		if v.position.distance_squared_to(eye) > reach * reach:
			continue
		var middle: Vector3 = v.position + v.forward() * (v.front - v.back) * 0.5
		add(v.id, middle, v.velocity, v.forward(), Vector2(v.size.x, v.front + v.back) * 0.5)
		var sounds: bool = v.horn > 0.0
		if sounds and not _horns.has(v.id):
			noise(v.position, HORN)
			_horns[v.id] = true
		elif not sounds:
			_horns.erase(v.id)


## loud: 1 a crash, 0.45 a horn.
func noise(at: Vector3, loud: float) -> void:
	_count += 1
	var heard := Sound.new()
	heard.number = _count
	heard.at = at
	heard.loud = loud
	noises.append(heard)


## How loud a noise is to somebody there.
static func felt(heard: Sound, there: Vector3) -> float:
	return heard.loud * maxf(1.0 - heard.at.distance_to(there) / (heard.loud * CARRIES), 0.0)
