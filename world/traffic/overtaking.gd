class_name TrafficOvertaking
extends RefCounted
## How a driver held up by somebody slower gets past on the open highway: only over a broken middle
## line, with the way back in ahead, and with nobody coming. Traffic asks; this only decides.

const SAMPLE: float = 4.0 ## m between the places a lane is judged at
const HELD: float = 1.5 ## s behind somebody before looking for a chance
const SLOWER: float = 3.0 ## m/s below the speed wished for that counts as being held up
const FASTER: float = 1.12 ## times the speed wished for, while passing
const BACK_IN: float = 9.0 ## m of clear road left behind when coming back in
const LONGEST: float = 14.0 ## s on the wrong side
const AT_MOST: float = 10.0 ## s it may be expected to take when starting
const ADVANTAGE: float = 4.0 ## m/s faster, at least, over the whole of it
const LIVELY: float = 1.5 ## m/s^2: heavier vehicles do not try
const MARGIN: float = 45.0 ## m kept between the end of it and whoever is coming
const MARGIN_OUT: float = 12.0 ## the same once out: less than that and it is given up
const MOST: int = 3 ## passed in one go
const JUNCTION: float = 45.0 ## m before the end of a lane by which it must be over
const BESIDE: float = 0.6 ## m between the two

var _open: Dictionary = {} ## lane -> PackedFloat32Array: m from each place that may still be passed on


## Judges the lanes by the paint on the road, so that what is painted and what is driven agree.
func setup(net: RoadNet, roads: Array, height: Callable, judged: Dictionary = {}) -> void:
	_open.clear()
	if net.town:
		return
	var painted: Dictionary = {} # cell of 8 m -> Array of [Vector2, unbroken]
	if judged.is_empty():
		judged = RoadMarkings.judge(roads, height)
	for n: int in roads.size():
		var road: Dictionary = roads[n]
		if road["kind"] != "trunk" or (road["points"] as Array).size() < 2:
			continue
		var line: PackedVector2Array = judged[n]["line"]
		var solid: PackedByteArray = judged[n]["solid"]
		var even: PackedVector2Array = RoadMarkings._even(line, RoadMarkings.SAMPLE)
		for i: int in even.size():
			(painted.get_or_add(Vector2i((even[i] / 8.0).floor()), []) as Array).append([even[i], solid[i] == 1])
	for lane: RoadNet.Lane in net.lanes:
		if lane.kind != &"trunk" or lane.node >= 0 or lane.twin < 0:
			continue
		var count: int = int(lane.length / SAMPLE) + 1
		var open := PackedFloat32Array()
		open.resize(count)
		for i: int in range(count - 1, -1, -1):
			var s: float = i * SAMPLE
			var p: Vector3 = lane.point(s)
			if s > lane.length - JUNCTION or _unbroken(painted, Vector2(p.x, p.z)):
				open[i] = 0.0
			else:
				open[i] = SAMPLE + (open[i + 1] if i + 1 < count else 0.0)
		_open[lane.id] = open


static func _unbroken(painted: Dictionary, at: Vector2) -> bool:
	var cell := Vector2i((at / 8.0).floor())
	var near: float = 8.0
	var solid: bool = true
	for x: int in range(-1, 2):
		for z: int in range(-1, 2):
			for one: Array in painted.get(cell + Vector2i(x, z), []):
				var d: float = at.distance_to(one[0])
				if d < near:
					near = d
					solid = one[1]
	return solid


## Metres from s along a lane over which the middle line stays broken.
func open_at(lane_id: int, s: float) -> float:
	var open: PackedFloat32Array = _open.get(lane_id, PackedFloat32Array())
	return open[clampi(int(s / SAMPLE), 0, open.size() - 1)] if not open.is_empty() else 0.0


## Starts to pass if the driver has been held up and may. `wanted` is the speed wished for.
func consider(t: Traffic, v: TrafficVehicle, wanted: float, since: float) -> void:
	if v.gap > 14.0 + v.speed * 1.4 or wanted < v.gap_speed + SLOWER or v.gap_speed < 1.5 \
			or v.trailer != null or v.kind.accel < LIVELY or v.kind.group == &"boda" or not _open.has(v.route[0]):
		v.held = 0.0
		return
	v.held += since
	if v.held < HELD or v.passing_left > 0.0 or v.stopping > 0.0 or v.signal_pull != 0 or v.goal >= 0 \
			or v.yields or v.halt > 0.0 or v.down >= 0.0 or not v.holds.is_empty():
		return
	var open: float = open_at(v.route[0], v.s)
	if open < 40.0:
		return
	var ahead: Array = _ahead(t, v)
	if ahead.is_empty() or ahead[5] > MOST or ahead[6]:
		return
	var lane: RoadNet.Lane = t.net.lanes[v.route[0]]
	var side: float = float(ahead[3]) + v.kind.width * 0.5 + BESIDE
	if side > 2.0 * lane.offset + 0.4:
		return
	# At the slowest place on the way for the one, and the fastest for the other: a lorry picks up where the hill eases.
	var fast: float = wanted * FASTER
	var their: float = ahead[1]
	for on: int in range(0, 200, 25):
		var at: float = minf(v.s + on, lane.length)
		fast = minf(fast, TrafficDriver.wanted(v.kind, lane.kind, lane.radius_at(at), lane.grade_at(at)) * v.eagerness * FASTER)
		for other: TrafficVehicle in ahead[7]:
			their = maxf(their, minf(TrafficDriver.wanted(other.kind, lane.kind, lane.radius_at(at), lane.grade_at(at)) * other.eagerness,
					other.speed + 3.0))
	if fast < their + ADVANTAGE:
		return
	var plan: Vector2 = _plan(v, fast, ahead[2], their)
	if plan.x > AT_MOST or plan.y > open or v.stop_at > 0.0 and v.stop_at < plan.y + 40.0:
		return
	for crossing: RoadNet.Crossing in lane.crossings:
		if crossing.s > v.s - 5.0 and crossing.s < v.s + plan.y + 15.0:
			return
	for cut: RoadNet.Cut in lane.cuts:
		if cut.s > v.s - 5.0 and cut.s < v.s + plan.y + 15.0:
			return
	if not _clear(t, v, plan, MARGIN):
		return
	v.over = true
	v.over_back = false
	v.hurry = false
	v.passing_left = plan.y
	v.lateral_target = side
	v.signal_pull = 1
	v.swerving = false
	v.held = 0.0


const KEEPS: float = 4.0 ## s in a lane before changing again
const AHEAD: float = 6.0 ## s of clear road in the outer lane that make a driver go back to it
const PULL_IN: float = 300.0 ## m before a halt for passengers from which a driver works his way out to the verge

## On a road with several lanes each way: in past somebody slower, out again when there is room.
## `stander`: m to somebody who stands in the way, INF without one.
func choose_lane(t: Traffic, v: TrafficVehicle, wanted: float, since: float, stander: float = INF) -> void:
	v.settled += since
	var lane: RoadNet.Lane = t.net.lanes[v.route[0]]
	if lane.node >= 0 or v.settled < KEEPS or not v.past.is_empty() or not v.holds.is_empty() or v.signal_pull != 0 or v.goal >= 0 \
			or v.leaving >= 0 or v.yields or v.swerving or v.stopping > 0.0 or v.halt > 0.0 or v.down >= 0.0 or v.passing_left > 0.0 \
			or v.kind.group == &"boda" and stander == INF and lane.rank <= 0 or v.s < v.back + 2.0 or v.s > lane.length - JUNCTION - v.speed * 3.0:
		return
	var stops: bool = v.stop_at > 0.0 and v.stop_at < PULL_IN
	if lane.outer >= 0 and _room_in(t, v, lane.outer, wanted, 0.0 if stops else AHEAD):
		t.change_lane(v, lane.outer)
		v.held = 0.0
		return
	var slow: bool = v.gap < 16.0 + v.speed * 1.8 and wanted > v.gap_speed + SLOWER * 0.6 or stander < 16.0 + v.speed * 3.0
	v.held = v.held + since if slow else 0.0
	var most: int = 1 if v.trailer != null or v.kind.accel < LIVELY else 9
	if v.held < HELD * 0.5 or stops or lane.inner < 0 or lane.rank >= most or v.gap < 4.0:
		return
	if _room_in(t, v, lane.inner, wanted, 0.0):
		t.change_lane(v, lane.inner)
		v.held = 0.0


## Whether there is a gap beside v in another lane, with nobody coming up fast behind it, nobody much slower
## just ahead, and for `clear` seconds nobody there who would hold it up.
func _room_in(t: Traffic, v: TrafficVehicle, lane_id: int, wanted: float, clear: float) -> bool:
	var s: float = v.s * t.net.lanes[lane_id].length / t.net.lanes[v.route[0]].length
	var found: Array = [] # [rear, front, speed]
	for other: TrafficVehicle in t._occupants[lane_id]:
		if other == v:
			continue
		var span: Array = t._span(other, lane_id)
		if not span.is_empty():
			found.append([span[0], span[1], span[4]])
	for block: Traffic.Block in t._blocks.get(lane_id, []):
		if absf(block.lateral) - block.width < RoadNet.LANE * 0.4: # not in the lane beside it
			found.append([block.s - block.half, block.s + block.half, block.speed])
	for one: Array in found:
		var ahead: float = float(one[0]) - s - v.front
		var behind: float = s - v.back - float(one[1])
		if ahead > 0.0:
			if ahead < 5.0 + maxf(v.speed - float(one[2]), 0.0) * 3.0 + v.speed * 0.4:
				return false
			if float(one[2]) < wanted - 1.0 and ahead < clear * maxf(v.speed, 5.0):
				return false
			# In past somebody slower only where it is any quicker.
			if clear <= 0.0 and lane_id == t.net.lanes[v.route[0]].inner and float(one[2]) < v.gap_speed + 1.0 and ahead < v.gap + 25.0:
				return false
		elif behind < 4.0 + maxf(float(one[2]) - v.speed, 0.0) * 3.5 + float(one[2]) * 0.3:
			return false
	return true


## While out: ends it, gives it up, or goes on. Returns the speed to aim for.
func go_on(t: Traffic, v: TrafficVehicle, wanted: float) -> float:
	var ahead: Array = _ahead(t, v) if _open.has(v.route[0]) else []
	if ahead.is_empty():
		_in_again(v)
		return wanted
	var fast: float = wanted * FASTER
	var plan: Vector2 = _plan(v, fast, ahead[2], ahead[1])
	var behind: float = float(ahead[0]) - v.front # to the rearmost of them, negative once alongside
	if behind > 2.0 + maxf(v.speed - float(ahead[4]), 0.0) * 0.8:
		# Not beside them yet: any doubt, and it stays behind.
		if v.over_back or plan.x > LONGEST or plan.y > open_at(v.route[0], v.s) + 20.0 or not _clear(t, v, plan, MARGIN_OUT):
			_in_again(v)
			return wanted
	else:
		# Alongside: on, unless somebody comes and falling back is over sooner.
		v.hurry = not _clear(t, v, plan, MARGIN_OUT)
		v.over_back = v.over_back or v.hurry and plan.x > (3.0 - behind) / 4.0 + 1.0
		# Those beside have stopped: there is no getting behind them, only on.
		if v.over_back and float(ahead[4]) < 1.0:
			v.over_back = false
		if v.over_back:
			v.passing_left = maxf(v.speed, 4.0)
			return maxf(float(ahead[4]) - 4.0, 0.5)
	v.passing_left = maxf(plan.y, 1.0)
	return fast


static func _in_again(v: TrafficVehicle) -> void:
	v.over = false
	v.over_back = false
	v.hurry = false
	v.passing_left = 0.0
	v.lateral_target = v.home
	v.signal_pull = -1
	v.held = 0.0


## Seconds and metres it takes to be `gain` m further on against something doing `their`.
static func _plan(v: TrafficVehicle, fast: float, gain: float, their: float) -> Vector2:
	var speed: float = v.speed
	var time: float = 0.0
	var way: float = 0.0
	var left: float = gain
	while left > 0.0 and time <= LONGEST:
		speed = minf(speed + v.kind.accel * maxf(1.0 - pow(speed / maxf(fast, 0.5), 4.0), 0.0) * 0.25, maxf(fast, v.speed))
		time += 0.25
		way += speed * 0.25
		left -= (speed - their) * 0.25
	return Vector2(time, way)


## Those to be passed in one go, from v's own place: [rear of the first, speed of the fastest, metres
## to gain on them, their right edge, speed of the first, how many, one of them is moving out itself, the vehicles].
## Empty when nobody is in the way of being in the lane.
func _ahead(t: Traffic, v: TrafficVehicle) -> Array:
	var lane_id: int = v.route[0]
	var found: Array = [] # [rear, front, right edge, speed, moving out, vehicle]
	for other: TrafficVehicle in t._occupants[lane_id]:
		if other == v or other.twin == lane_id:
			continue
		var span: Array = t._span(other, lane_id)
		if not span.is_empty():
			_add(found, v, span[0], span[1], span[2], span[3] * 0.5, span[4],
					other.passing_left > 0.0 or other.signal_pull > 0 or other.indicator > 0, other)
	for block: Traffic.Block in t._blocks.get(lane_id, []):
		_add(found, v, block.s - block.half, block.s + block.half, block.lateral, block.width, block.speed, false, null)
	if found.is_empty():
		return []
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var rear: float = found[0][0]
	var far: float = -INF
	var speed: float = 0.0
	var right: float = -INF
	var count: int = 0
	var moving_out: bool = false
	var who: Array[TrafficVehicle] = []
	for one: Array in found:
		# Room enough between two of them to come in again.
		if count > 0 and one[0] - far > v.front + v.back + BACK_IN + 8.0:
			break
		far = maxf(far, one[1])
		speed = maxf(speed, one[3])
		right = maxf(right, one[2])
		moving_out = moving_out or one[4]
		count += 1
		if one[5] != null:
			who.append(one[5])
	return [rear, speed, far + v.back + BACK_IN, right, found[0][3], count, moving_out, who]


func _add(found: Array, v: TrafficVehicle, rear: float, front: float, lateral: float, half: float,
		speed: float, moving_out: bool, who: TrafficVehicle) -> void:
	# Falling back, whoever has closed up behind is not somebody to get behind as well.
	if front - v.s < -v.back - (0.0 if v.over_back else BACK_IN) or rear - v.s > 260.0:
		return
	if absf(lateral - v.home) >= half + v.kind.width * 0.5 + 0.25:
		return # over at the edge, or on the other side: not in the way
	found.append([rear - v.s, front - v.s, lateral + half, speed, moving_out, who])


## Whether the other side stays free for as long as the plan takes, and nobody is passing already.
func _clear(t: Traffic, v: TrafficVehicle, plan: Vector2, margin: float) -> bool:
	var lane: RoadNet.Lane = t.net.lanes[v.route[0]]
	var twin: RoadNet.Lane = t.net.lanes[lane.twin]
	var scale: float = lane.length / twin.length
	for other: TrafficVehicle in t.vehicles:
		if other == v:
			continue
		var index: int = other.route.find(twin.id)
		if index >= 0:
			var s: float = other.s
			for k: int in index:
				s -= t.net.lanes[other.route[k]].length
			var apart: float = lane.length - s * scale - v.s
			if apart + other.back < -v.back:
				continue # gone by
			if apart - other.front < plan.y + (other.speed + 2.0) * plan.x + margin:
				return false
		elif other.passing_left > 0.0 and other.route[0] == lane.id and other.s > v.s - 70.0 and other.s < v.s + plan.y:
			return false
	for block: Traffic.Block in t._blocks.get(twin.id, []):
		# Over there and going the same way: somebody who is passing.
		var apart: float = lane.length - block.s * scale - v.s
		if block.lateral < lane.offset and apart > -15.0 - maxf(-block.speed - v.speed, 0.0) * 4.0 \
				and apart < plan.y + maxf(block.speed, 0.0) * plan.x + margin and (block.speed > -1.0 or apart < plan.y):
			return false
	var heading: Vector3 = lane.heading(v.s)
	for bike: Node3D in t._bikes:
		var rel: Vector3 = bike.global_position - v.position
		var towards: float = -Traffic._bike_velocity(bike).dot(rel.normalized())
		if rel.dot(heading) > 0.0 and towards > 3.0 and Traffic._bike_velocity(bike).dot(heading) < 0.0 \
				and rel.length() < plan.y + towards * plan.x + margin:
			return false
	return true
