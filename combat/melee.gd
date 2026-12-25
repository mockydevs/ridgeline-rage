class_name Melee
extends RefCounted
## Blows on foot, with fists, a stick or a panga: when a blow lands and whom it finds. Whoever fights owns one,
## calls `strike` when they want to hit and `step` every physics step. Anything with a `vitals`
## property of type Vitals can be hit. Shows nothing: `part` and `share` say what to show.

signal landed(target: Node3D, at: Vector3)
signal missed

enum Part { READY, WIND, STRIKE, RECOVER }

## Seconds of each part, the share of the strike at which it arrives, metres, and harm.
const WEAPONS: Dictionary = {
	&"fists": {&"wind": 0.16, &"strike": 0.10, &"land": 0.9, &"recover": 0.32, &"reach": 1.25, &"damage": 12.0},
	&"stick": {&"wind": 0.22, &"strike": 0.16, &"land": 0.7, &"recover": 0.45, &"reach": 1.6, &"damage": 34.0},
	&"panga": {&"wind": 0.46, &"strike": 0.15, &"land": 0.85, &"recover": 0.66, &"reach": 1.62, &"damage": 27.0},
}
const BUFFER: float = 0.2 ## s before the end that the next blow is remembered
const HALF_ANGLE: float = 0.75 ## rad to each side of straight ahead
const HEIGHT: float = 1.2 ## m over the soles, of the one who strikes
const SOLID: int = 1 ## collision layer of walls, which stop a blow

var weapon: StringName = &"fists"
var part: Part = Part.READY
var hand: int = 0 ## fists take turns: 0 left, 1 right
var folk: Callable ## (from: Vector3, ahead: Vector3, reach: float, damage: float) -> bool: hits somebody who has no body of their own

var _time: float = 0.0
var _arrived: bool = false
var _again: bool = false


## Starts a blow, or remembers it if the last one is nearly over. False if it is too early.
func strike() -> bool:
	if part == Part.READY:
		_begin()
		return true
	if part == Part.RECOVER and _time >= float(WEAPONS[weapon][&"recover"]) - BUFFER:
		_again = true
		return true
	return false


## How far through its present part the blow is, 0 to 1.
func share() -> float:
	return 0.0 if part == Part.READY else clampf(_time / _length(), 0.0, 1.0)


## by: who strikes; faces its own -z and stands at its soles. mask: collision layers of those who can be hit.
func step(delta: float, by: Node3D, mask: int = 2) -> void:
	if part == Part.READY:
		return
	_time += delta
	if part == Part.STRIKE and not _arrived and _time >= _length() * float(WEAPONS[weapon][&"land"]):
		_arrived = true
		_land(by, mask)
		if part == Part.READY:
			return # whoever was hit has ended it
	if _time < _length():
		return
	_time -= _length()
	match part:
		Part.WIND:
			part = Part.STRIKE
		Part.STRIKE:
			part = Part.RECOVER
		Part.RECOVER:
			part = Part.READY
			_time = 0.0
			if _again:
				_begin()


## Breaks off, as when hit hard or falling into water.
func stop() -> void:
	part = Part.READY
	_time = 0.0
	_again = false


func _begin() -> void:
	part = Part.WIND
	_time = 0.0
	_arrived = false
	_again = false
	hand = 1 - hand if weapon == &"fists" else 1


func _length() -> float:
	return WEAPONS[weapon][[&"", &"wind", &"strike", &"recover"][part]]


## Hits the nearest one in front within reach, unless a wall stands between.
func _land(who: Node3D, mask: int) -> void:
	var reach: float = WEAPONS[weapon][&"reach"]
	var from: Vector3 = who.global_position + Vector3.UP * HEIGHT
	var ahead_raw: Vector3 = -who.global_basis.z
	var ahead := Vector3(ahead_raw.x, 0.0, ahead_raw.z)
	if ahead.length_squared() < 0.0001:
		ahead = Vector3.FORWARD
	else:
		ahead = ahead.normalized()
	if folk.is_valid() and bool(folk.call(from, ahead, reach, float(WEAPONS[weapon][&"damage"]))):
		return
	var by := who as CollisionObject3D
	if by == null:
		missed.emit()
		return
	var ball := SphereShape3D.new()
	ball.radius = reach
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.transform.origin = from
	query.collision_mask = mask
	query.exclude = [by.get_rid()]
	var space: PhysicsDirectSpaceState3D = by.get_world_3d().direct_space_state
	var best: Node3D = null
	var nearest: float = INF
	for found: Dictionary in space.intersect_shape(query, 16):
		var target := found[&"collider"] as Node3D
		if target == null or not (&"vitals" in target):
			continue
		var target_vitals: Vitals = target.get(&"vitals") as Vitals
		if target_vitals == null or target_vitals.is_down():
			continue
		var way := Vector3(target.global_position.x - from.x, 0.0, target.global_position.z - from.z)
		if way.length() > 0.05 and way.angle_to(ahead) > HALF_ANGLE:
			continue
		if way.length() < nearest and _open(space, from, Vector3(target.global_position.x, from.y, target.global_position.z), by, target):
			nearest = way.length()
			best = target
	if best == null:
		missed.emit()
		return
	(best.get(&"vitals") as Vitals).hit(WEAPONS[weapon][&"damage"], by)
	landed.emit(best, Vector3(best.global_position.x, from.y, best.global_position.z) - ahead.normalized() * 0.25)


func _open(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, by: CollisionObject3D, target: Node3D) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(from, to, SOLID)
	var exclude_rids: Array[RID] = [by.get_rid()]
	if target is CollisionObject3D:
		exclude_rids.append((target as CollisionObject3D).get_rid())
	ray.exclude = exclude_rids
	return space.intersect_ray(ray).is_empty()
