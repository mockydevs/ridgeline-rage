class_name RaceTraffic
extends RefCounted
## Where across the trail a rival rides and how fast, given everyone it can see: it passes on a
## side with room, follows where there is none, goes round what lies on the ground and, if it is
## that sort, moves over for someone quicker.

const OWN_HALF: float = 0.4 ## m, half the width of a rider on a bike
const SEE: float = 35.0 ## m
const LANE_RATE: float = 1.5 ## m/s across the trail
const FOLLOW_GAP: float = 3.5 ## m between the middles of two bikes in line
const FOLLOW_SLOWEST: float = 2.5 ## m/s: never to a stop, a bike can be steered round almost anything
const SQUEEZE: float = 0.7 ## m beyond the usual room, to get by something lying on the ground
const SQUEEZE_SPEED: float = 4.0


## Something in the way: a bike, or a rider on the ground or on foot.
class Thing extends RefCounted:
	var position: Vector3
	var velocity: Vector3
	var along: Vector3 ## half its length, level; zero for a person
	var radius: float = OWN_HALF
	var fallen: bool = false

	func _init(p_position: Vector3, p_velocity: Vector3, p_along: Vector3 = Vector3.ZERO,
			p_radius: float = OWN_HALF, p_fallen: bool = false) -> void:
		position = p_position
		velocity = p_velocity
		along = p_along
		radius = p_radius
		fallen = p_fallen

	static func of_bike(bike: Bike) -> Thing:
		var forward: Vector3 = -bike.global_basis.z
		forward.y = 0.0
		var lying: bool = bike.is_crashed
		return Thing.new(bike.global_position, bike.linear_velocity, forward.normalized() * (1.0 if lying else 0.6),
				0.45 if lying else OWN_HALF, lying)


## What one rider sees of one Thing: how far on it is, where across, and how much room it needs.
class Seen extends RefCounted:
	var gap: float
	var offset: float
	var need: float
	var speed: float
	var fallen: bool


## x: the lane to head for, m right of the line; y: the fastest to ride, INF when nothing is there.
## `lane` is the one being headed for now, `room` how far from the line there is trail to ride on.
static func choose(line: RacingLine, at: float, position: Vector3, speed: float, lane: float, room: float,
		margin: float, yields: float, things: Array[Thing], dt: float) -> Vector2:
	var mine: float = line.offset_at(position, at)
	var seen: Array[Seen] = []
	var prefer: float = 0.0
	for thing: Thing in things:
		var flat := Vector2(thing.position.x - position.x, thing.position.z - position.z)
		if flat.length_squared() > SEE * SEE:
			continue
		# Looked for close by and further on, so that the other leg of a hairpin is never taken for it.
		var near: float = line.nearest(thing.position, at)
		var far: float = line.nearest(thing.position, at + 14.0)
		if _miss(line, far, thing.position) < _miss(line, near, thing.position):
			near = far
		if _miss(line, near, thing.position) > 7.0 or absf(line.point_at(near).y - thing.position.y) > 4.0:
			continue
		var one := Seen.new()
		one.gap = near - at
		one.offset = line.offset_at(thing.position, near)
		var right := Vector3(-line.direction_at(near).z, 0.0, line.direction_at(near).x)
		one.need = thing.radius + absf(thing.along.dot(right)) + OWN_HALF + margin
		one.speed = thing.velocity.dot(line.direction_at(near))
		one.fallen = thing.fallen
		if one.gap < -0.8:
			# Someone quicker coming up behind: move over, if that is this rider's way.
			if one.gap > -8.0 and one.speed > speed + 0.5 and absf(one.offset - mine) < 1.5 and yields > 0.0:
				prefer = -signf(one.offset - mine + 0.01) * yields * 1.2
			if one.gap < -2.5:
				continue
		# The faster it is being caught, the sooner it is planned round, all of it at once.
		if one.gap > 10.0 + maxf(speed - one.speed, 0.0) * 2.5 or (one.gap > 5.0 and one.speed > speed + 0.5):
			continue
		seen.append(one)

	prefer = clampf(prefer, -room, room)
	var limit: float = INF
	var best: float = _free(seen, lane, prefer, room)
	var fallen: Array[Seen] = seen.filter(func(one: Seen) -> bool: return one.fallen)
	if is_nan(best) and not fallen.is_empty():
		# No way past what is lying there on the trail itself: a slow way round by the edge.
		best = _free(seen, lane, prefer, room + SQUEEZE)
		limit = SQUEEZE_SPEED
		if is_nan(best):
			# Others are using the ways round: queue for the nearest behind them, not for what lies there.
			best = _free(fallen, lane, prefer, room + SQUEEZE)
	if is_nan(best):
		best = clampf(lane, -room, room)
	for one: Seen in seen:
		# Still in the way sideways: no faster than will keep off it while moving across.
		if one.gap > 0.8 and absf(mine - one.offset) < one.need - 0.3:
			limit = minf(limit, maxf(one.speed + (one.gap - FOLLOW_GAP) * 0.9, FOLLOW_SLOWEST))
	return Vector2(move_toward(lane, best, LANE_RATE * dt), limit)


## The clear place across the trail nearest to where the rider is heading, or NAN.
static func _free(seen: Array[Seen], lane: float, prefer: float, room: float) -> float:
	var places: PackedFloat32Array = [prefer, clampf(lane, -room, room), -room, room]
	for one: Seen in seen:
		places.append(one.offset - one.need)
		places.append(one.offset + one.need)
	var best: float = NAN
	var cost: float = INF
	for place: float in places:
		if absf(place) > room + 0.001 or seen.any(func(one: Seen) -> bool: return absf(place - one.offset) < one.need - 0.01):
			continue
		# Staying put counts for something, but less than getting back to where this rider would rather be.
		var this: float = absf(place - lane) + 1.5 * absf(place - prefer)
		if this < cost:
			cost = this
			best = place
	return best


static func _miss(line: RacingLine, at: float, position: Vector3) -> float:
	var point: Vector3 = line.point_at(at)
	return Vector2(position.x - point.x, position.z - point.z).length()
