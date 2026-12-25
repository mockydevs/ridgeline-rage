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
const ROUND_END: float = 4.0 ## m off the trail a rider will go to get round the end of a standing vehicle
const MOVING: float = 1.0 ## m/s over which a vehicle is judged by where it will be
const LOOK_AHEAD: float = 40.0 ## m of line watched for vehicles about to cross it
const STOP_SHORT: float = 4.0 ## m short of a vehicle that a rider waits
const EASY_BRAKING: float = 2.5 ## m/s^2; the rider lags behind what is asked, so it is asked early


## Something in the way: a bike, or a rider on the ground or on foot.
class Thing extends RefCounted:
	var position: Vector3
	var velocity: Vector3
	var along: Vector3 ## half its length, level; zero for a person
	var radius: float = OWN_HALF
	var fallen: bool = false
	var solid: bool = false ## a road vehicle: never ridden into, however long the wait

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

	## A road vehicle, and whatever it is pulling.
	static func of_vehicle(vehicle: TrafficVehicle) -> Array[Thing]:
		var parts: Array[Thing] = [_box(vehicle.position, vehicle.velocity, vehicle.basis, vehicle.size.x, vehicle.size.z)]
		if vehicle.trailer != null:
			var middle: Vector3 = vehicle.trailer_position \
					+ vehicle.trailer_basis.z * Traffic.trailer_middle(vehicle.trailer)
			parts.append(_box(middle, vehicle.velocity, vehicle.trailer_basis, vehicle.trailer.width,
					vehicle.trailer.length))
		return parts

	static func _box(p_position: Vector3, p_velocity: Vector3, p_basis: Basis, width: float, p_length: float) -> Thing:
		var forward: Vector3 = -p_basis.z
		forward.y = 0.0
		var thing := Thing.new(p_position, p_velocity, forward.normalized() * p_length * 0.5, width * 0.5)
		thing.solid = true
		return thing


## What one rider sees of one Thing: how far on it is, where across, and how much room it needs.
class Seen extends RefCounted:
	var gap: float
	var offset: float
	var need: float
	var speed: float
	var fallen: bool
	var solid: bool


## x: the lane to head for, m right of the line; y: the fastest to ride, INF when nothing is there.
## `lane` is the one being headed for now, `room` how far from the line there is trail to ride on.
## `wish` is a lane this rider wants for a reason of their own; it is taken only if it is clear.
static func choose(line: RacingLine, at: float, position: Vector3, speed: float, lane: float, room: float,
		margin: float, yields: float, things: Array[Thing], dt: float, wish: float = NAN) -> Vector2:
	var mine: float = line.offset_at(position, at)
	var seen: Array[Seen] = []
	var prefer: float = 0.0
	var limit: float = INF
	for thing: Thing in things:
		if thing.solid and Vector2(thing.velocity.x, thing.velocity.z).length() > MOVING:
			limit = minf(limit, _crossing_limit(line, at, speed, thing))
			continue
		var flat := Vector2(thing.position.x - position.x, thing.position.z - position.z)
		if flat.length_squared() > SEE * SEE and not thing.solid:
			continue
		# Looked for close by and further on, so that the other leg of a hairpin is never taken for it.
		var near: float = line.nearest(thing.position, at)
		var far: float = line.nearest(thing.position, at + 14.0)
		if _miss(line, far, thing.position) < _miss(line, near, thing.position):
			near = far
		# A vehicle takes a long way to stop for, so it is looked for further still.
		if thing.solid:
			for beyond: float in [28.0, 42.0]:
				far = line.nearest(thing.position, at + beyond)
				if _miss(line, far, thing.position) < _miss(line, near, thing.position):
					near = far
		if _miss(line, near, thing.position) > 7.0 or absf(line.point_at(near).y - thing.position.y) > 4.0:
			continue
		var one := Seen.new()
		one.gap = wrapf(near - at, -line.length * 0.5, line.length * 0.5) if line.closed else near - at
		one.offset = line.offset_at(thing.position, near)
		var right := Vector3(-line.direction_at(near).z, 0.0, line.direction_at(near).x)
		one.need = thing.radius + absf(thing.along.dot(right)) + OWN_HALF + margin
		one.speed = thing.velocity.dot(line.direction_at(near))
		one.fallen = thing.fallen
		one.solid = thing.solid
		if one.solid:
			# Its near end is what is reached first.
			one.gap -= thing.radius + absf(thing.along.dot(line.direction_at(near)))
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

	if not is_nan(wish):
		prefer = wish
	prefer = clampf(prefer, -room, room)
	var best: float = _free(seen, lane, prefer, room)
	var fallen: Array[Seen] = seen.filter(func(one: Seen) -> bool: return one.fallen)
	if is_nan(best) and not fallen.is_empty():
		# No way past what is lying there on the trail itself: a slow way round by the edge.
		best = _free(seen, lane, prefer, room + SQUEEZE)
		limit = minf(limit, SQUEEZE_SPEED)
		if is_nan(best):
			# Others are using the ways round: queue for the nearest behind them, not for what lies there.
			best = _free(fallen, lane, prefer, room + SQUEEZE)
	var solid: Array[Seen] = seen.filter(func(one: Seen) -> bool: return one.solid)
	if is_nan(best) and not solid.is_empty():
		# Round its end if there is ground for that, or else wait for it.
		best = _free(seen, lane, prefer, room + ROUND_END)
		limit = minf(limit, SQUEEZE_SPEED)
		if is_nan(best):
			for one: Seen in solid:
				if absf(one.offset) - one.need < room:
					limit = minf(limit, _stop_before(one.gap))
	if is_nan(best):
		best = clampf(lane, -room, room)
	for one: Seen in seen:
		# Still in the way sideways: no faster than will keep off it while moving across.
		if one.gap > 0.8 and absf(mine - one.offset) < one.need - 0.3:
			if one.solid:
				limit = minf(limit, _stop_before(one.gap))
			else:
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


static func _stop_before(gap: float) -> float:
	return sqrt(2.0 * EASY_BRAKING * maxf(gap - STOP_SHORT, 0.0))


## A vehicle under way is judged by where it will be when the rider gets there: slow enough to stop
## short of the place where the two would meet. INF when they will not.
static func _crossing_limit(line: RacingLine, at: float, speed: float, vehicle: Thing) -> float:
	if vehicle.position.distance_squared_to(line.point_at(at)) > LOOK_AHEAD * LOOK_AHEAD * 4.0:
		return INF
	var ahead: float = 1.0
	while ahead <= LOOK_AHEAD:
		var point: Vector3 = line.point_at(at + ahead)
		# When the rider would be there, give or take: nobody who is waiting stays at a standstill.
		var there: float = ahead / maxf(speed, 5.0)
		for early: float in [-0.6, 0.0, 0.6, 1.2]:
			var middle: Vector3 = vehicle.position + vehicle.velocity * maxf(there + early, 0.0)
			var nearest: Vector3 = Geometry3D.get_closest_point_to_segment(point, middle - vehicle.along,
					middle + vehicle.along)
			if Vector2(nearest.x - point.x, nearest.z - point.z).length() < vehicle.radius + OWN_HALF + 0.6 \
					and absf(nearest.y - point.y) < 4.0:
				return _stop_before(ahead)
		ahead += 1.5
	return INF


static func _miss(line: RacingLine, at: float, position: Vector3) -> float:
	var point: Vector3 = line.point_at(at)
	return Vector2(position.x - point.x, position.z - point.z).length()
