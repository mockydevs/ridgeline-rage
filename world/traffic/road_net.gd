class_name RoadNet
extends RefCounted
## The roads of a map as lanes that can be driven, built from nothing but a list of roads with a
## kind and points [x, z]. Traffic keeps to the left. Every lane is a line of evenly spaced points
## in the direction of travel; junctions are short connector lanes from one road's lane to another's.
## Nothing here knows what drives on it.

const STEP: float = 2.0 ## m between points, about: each lane divides its length evenly
## Distance of a lane's middle from the centre line, by kind of road. Other kinds get no lanes.
const OFFSETS: Dictionary = {&"trunk": 2.2, &"tertiary": 1.4, &"unclassified": 1.4}
const JOIN: float = 4.0 ## m: road ends this close to a road are joined to it
const TRIM: float = 11.0 ## m of road given over to the junction at each road that meets it
const CLEAR: float = 3.6 ## m between connector middles below which two may not be used at once
const WIDEN: float = 0.7 ## m at most that a lane moves outwards in a tight bend, as real roads do
const CELL: float = 8.0


class Lane extends RefCounted:
	var id: int
	var kind: StringName
	var points: PackedVector3Array
	var radius: PackedFloat32Array ## of the bend at each point, m
	var grade: PackedFloat32Array ## rise per metre travelled
	var length: float
	var step: float
	var offset: float ## from the road's centre line
	var next: PackedInt32Array = PackedInt32Array()
	var twin: int = -1 ## the lane the other way on the same piece of road
	var node: int = -1 ## the junction a connector crosses; -1 for a lane of a road
	var turnback: bool = false ## a connector round the end of a road
	var conflicts: Dictionary = {} ## connector id -> true: may not be held by two at once
	var crossings: Array[Crossing] = []

	func point(s: float) -> Vector3:
		var f: float = clampf(s / step, 0.0, points.size() - 1.001)
		var i: int = int(f)
		return points[i].lerp(points[i + 1], f - i)

	## Unit direction of travel, level.
	func heading(s: float) -> Vector3:
		var i: int = clampi(int(s / step), 0, points.size() - 2)
		var d: Vector3 = points[i + 1] - points[i]
		d.y = 0.0
		return d.normalized()

	func radius_at(s: float) -> float:
		return radius[clampi(roundi(s / step), 0, radius.size() - 1)]

	func grade_at(s: float) -> float:
		return grade[clampi(roundi(s / step), 0, grade.size() - 1)]


## A place where somebody else's line, a trail for one, crosses a lane.
class Crossing extends RefCounted:
	var s: float
	var at: Vector3
	var line: PackedVector3Array ## the crossing line within reach of the lane


var lanes: Array[Lane] = []
var node_positions: PackedVector3Array = PackedVector3Array()
var node_degrees: PackedInt32Array = PackedInt32Array()
## Every road piece between junctions as it is driven: {kind, points (the smoothed middle, uncut), ends}.
var pieces: Array[Dictionary] = []
var _height: Callable
var _cells: Dictionary = {} # Vector2i -> PackedInt32Array of lane id << 16 | point


## roads: [{"kind": String, "points": [[x, z], ...]}]. height: Callable(Vector3) -> float.
func build(roads: Array, height: Callable) -> void:
	_height = height
	var lines: Array = [] # of [kind, PackedVector2Array]
	for road: Dictionary in roads:
		var kind := StringName(road["kind"])
		if not OFFSETS.has(kind):
			continue
		var line := PackedVector2Array()
		for p: Array in road["points"]:
			var at := Vector2(p[0], p[1])
			if line.is_empty() or line[-1].distance_to(at) > 0.05:
				line.append(at)
		if line.size() > 1:
			lines.append([kind, line])
	_split_at_ends(lines)
	_make_lanes(lines)
	_index()


## The roads without the stretches that run along a line: a race trail that follows a road for a
## way has that road to itself. Roads that only cross it stay.
static func clear_of(roads: Array, line: PackedVector3Array, margin: float = 25.0) -> Array:
	var cells: Dictionary = {} # Vector2i -> [[at, direction]]
	for i: int in line.size() - 1:
		var a := Vector2(line[i].x, line[i].z)
		var b := Vector2(line[i + 1].x, line[i + 1].z)
		var count: int = maxi(ceili(a.distance_to(b) / STEP), 1)
		for k: int in count:
			var p: Vector2 = a.lerp(b, float(k) / count)
			cells.get_or_add(Vector2i((p / CELL).floor()), []).append([p, (b - a).normalized()])
	var result: Array = []
	for road: Dictionary in roads:
		var dense := PackedVector2Array()
		var points: Array = road["points"]
		for i: int in points.size() - 1:
			var a := Vector2(points[i][0], points[i][1])
			var b := Vector2(points[i + 1][0], points[i + 1][1])
			var count: int = maxi(ceili(a.distance_to(b) / 4.0), 1)
			for k: int in count:
				dense.append(a.lerp(b, float(k) / count))
		dense.append(Vector2(points[-1][0], points[-1][1]))
		var along := PackedByteArray()
		along.resize(dense.size())
		for i: int in dense.size():
			var way: Vector2 = (dense[mini(i + 1, dense.size() - 1)] - dense[maxi(i - 1, 0)]).normalized()
			var home := Vector2i((dense[i] / CELL).floor())
			for x: int in range(-1, 2):
				for z: int in range(-1, 2):
					for entry: Array in cells.get(home + Vector2i(x, z), []):
						if dense[i].distance_to(entry[0]) < 7.0 and absf(way.dot(entry[1])) > 0.8:
							along[i] = 1
		# Short brushes are crossings at a slant.
		var drop := PackedByteArray()
		drop.resize(dense.size())
		var start: int = -1
		for i: int in dense.size() + 1:
			if i < dense.size() and along[i] == 1:
				if start < 0:
					start = i
			elif start >= 0:
				if (i - start) * 4.0 > 20.0:
					for k: int in range(maxi(start - int(margin / 4.0), 0), mini(i + int(margin / 4.0), dense.size())):
						drop[k] = 1
				start = -1
		if not drop.has(1):
			result.append(road)
			continue
		var piece: Array = []
		for i: int in dense.size() + 1:
			if i < dense.size() and drop[i] == 0:
				piece.append([dense[i].x, dense[i].y])
				continue
			if piece.size() > 10:
				result.append({"kind": road["kind"], "points": piece})
			piece = []
	return result


## Cuts a road where the end of another one meets it part way along.
func _split_at_ends(lines: Array) -> void:
	var n: int = 0
	while n < lines.size():
		var line: PackedVector2Array = lines[n][1]
		for end: Vector2 in [line[0], line[-1]]:
			for m: int in lines.size():
				if m == n:
					continue
				var other: PackedVector2Array = lines[m][1]
				var best: int = -1
				var best_d: float = JOIN
				for i: int in other.size():
					var d: float = other[i].distance_to(end)
					if d < best_d:
						best_d = d
						best = i
				if best < 0 or other[best].distance_to(other[0]) < JOIN or other[best].distance_to(other[-1]) < JOIN:
					continue
				lines[m] = [lines[m][0], other.slice(0, best + 1)]
				lines.append([lines[m][0], other.slice(best)])
		n += 1


func _node_of(at: Vector2, nodes: PackedVector2Array) -> int:
	for i: int in nodes.size():
		if nodes[i].distance_to(at) < JOIN:
			return i
	nodes.append(at)
	return nodes.size() - 1


func _make_lanes(lines: Array) -> void:
	var nodes := PackedVector2Array()
	var ends: Array = [] # per line: [node at start, node at end]
	for entry: Array in lines:
		var line: PackedVector2Array = entry[1]
		ends.append([_node_of(line[0], nodes), _node_of(line[-1], nodes)])
	node_degrees.resize(nodes.size())
	node_degrees.fill(0)
	for pair: Array in ends:
		node_degrees[pair[0]] += 1
		node_degrees[pair[1]] += 1
	for at: Vector2 in nodes:
		node_positions.append(_grounded(at))
	var incoming: Array[Array] = []
	var outgoing: Array[Array] = []
	for i: int in nodes.size():
		incoming.append([])
		outgoing.append([])
	for n: int in lines.size():
		var kind: StringName = lines[n][0]
		var centre: PackedVector2Array = _smoothed(lines[n][1])
		pieces.append({"kind": kind, "points": centre, "ends": ends[n]})
		var total: float = _length(centre)
		var trims: Array[float] = [0.0, 0.0]
		for end: int in 2:
			var degree: int = node_degrees[ends[n][end]]
			trims[end] = minf(TRIM if degree > 2 else (1.0 if degree == 2 else 0.0), total * 0.35)
		centre = _cut(centre, trims[0], total - trims[1])
		var pair: Array[Lane] = []
		for dir: int in 2:
			var along: PackedVector2Array = centre.duplicate()
			if dir == 1:
				along.reverse()
			var lane: Lane = _add_lane(kind, _left_of(along, OFFSETS[kind]))
			lane.offset = OFFSETS[kind]
			pair.append(lane)
			outgoing[ends[n][dir]].append(lane)
			incoming[ends[n][1 - dir]].append(lane)
		pair[0].twin = pair[1].id
		pair[1].twin = pair[0].id
	for node: int in nodes.size():
		var made: Array[Lane] = []
		var from_of: PackedInt32Array = []
		for from: Lane in incoming[node]:
			for to: Lane in outgoing[node]:
				var back: bool = to.id == from.twin
				if back and node_degrees[node] > 1:
					continue
				# Nobody swings a lorry back round the point of a fork: there is another way.
				if not back and node_degrees[node] > 2 and from.heading(from.length - 25.0).dot(to.heading(25.0)) < -0.5:
					continue
				var link: Lane = _connector(from, to, back)
				link.node = node
				link.next = PackedInt32Array([to.id])
				from.next.append(link.id)
				made.append(link)
				from_of.append(from.id)
		for i: int in made.size():
			made[i].conflicts[made[i].id] = true
			for j: int in i:
				if made[i].next[0] == made[j].next[0] or from_of[i] == from_of[j] or _close(made[i], made[j]):
					made[i].conflicts[made[j].id] = true
					made[j].conflicts[made[i].id] = true


func _close(a: Lane, b: Lane) -> bool:
	for p: Vector3 in a.points:
		for i: int in b.points.size() - 1:
			if Geometry3D.get_closest_point_to_segment(p, b.points[i], b.points[i + 1]).distance_to(p) < CLEAR:
				return true
	return false


func _connector(from: Lane, to: Lane, back: bool) -> Lane:
	var a: Vector3 = from.points[-1]
	var b: Vector3 = to.points[0]
	var da: Vector3 = from.heading(from.length)
	var db: Vector3 = to.heading(0.0)
	var reach: float = maxf(a.distance_to(b) * 0.4, 0.3)
	var p1: Vector3 = a + da * reach
	var p2: Vector3 = b - db * reach
	if back:
		# A bulb: out to the left first, so that the turn is not on the spot.
		var right: Vector3 = da.cross(Vector3.UP)
		p1 = a + da * 14.0 - right * 9.0
		p2 = b + da * 14.0 + right * 9.0
	var line := PackedVector2Array()
	var count: int = 40 if back else 16
	for i: int in count + 1:
		var p: Vector3 = a.bezier_interpolate(p1, p2, b, float(i) / count)
		line.append(Vector2(p.x, p.z))
	var lane: Lane = _add_lane(from.kind if to.offset >= from.offset else to.kind, line)
	lane.offset = minf(from.offset, to.offset)
	lane.turnback = back
	return lane


func _add_lane(kind: StringName, line: PackedVector2Array) -> Lane:
	var lane := Lane.new()
	lane.id = lanes.size()
	lane.kind = kind
	var total: float = _length(line)
	var count: int = maxi(ceili(total / STEP), 1)
	lane.step = maxf(total, 0.1) / count
	lane.length = lane.step * count
	var at: int = 0
	var done: float = 0.0
	for i: int in count + 1:
		var s: float = minf(i * lane.step, total)
		while at < line.size() - 2 and done + line[at].distance_to(line[at + 1]) < s:
			done += line[at].distance_to(line[at + 1])
			at += 1
		var span: float = maxf(line[at].distance_to(line[at + 1]), 0.001)
		lane.points.append(_grounded(line[at].lerp(line[at + 1], clampf((s - done) / span, 0.0, 1.0))))
	for i: int in lane.points.size():
		var p: Vector3 = lane.points[maxi(i - 3, 0)]
		var q: Vector3 = lane.points[i]
		var r: Vector3 = lane.points[mini(i + 3, lane.points.size() - 1)]
		lane.radius.append(_circle(Vector2(p.x, p.z), Vector2(q.x, q.z), Vector2(r.x, r.z)))
		var low: int = maxi(i - 4, 0)
		var high: int = mini(i + 4, lane.points.size() - 1)
		lane.grade.append((lane.points[high].y - lane.points[low].y) / maxf((high - low) * lane.step, 0.1))
	lanes.append(lane)
	return lane


func _grounded(at: Vector2) -> Vector3:
	var p := Vector3(at.x, 0.0, at.y)
	p.y = _height.call(p)
	return p


static func _circle(a: Vector2, b: Vector2, c: Vector2) -> float:
	var area: float = absf((b - a).cross(c - a))
	if area < 0.001:
		return 10000.0
	return minf(a.distance_to(b) * b.distance_to(c) * c.distance_to(a) / (2.0 * area), 10000.0)


static func _length(line: PackedVector2Array) -> float:
	var total: float = 0.0
	for i: int in line.size() - 1:
		total += line[i].distance_to(line[i + 1])
	return total


## The part of a line between two distances along it.
static func _cut(line: PackedVector2Array, from: float, to: float) -> PackedVector2Array:
	var result := PackedVector2Array()
	var done: float = 0.0
	for i: int in line.size() - 1:
		var span: float = line[i].distance_to(line[i + 1])
		if done + span >= from and done <= to and span > 0.0:
			if result.is_empty():
				result.append(line[i].lerp(line[i + 1], clampf((from - done) / span, 0.0, 1.0)))
			result.append(line[i].lerp(line[i + 1], clampf((to - done) / span, 0.0, 1.0)))
		done += span
	return result


## The middle of a road as traffic and paint follow it, from its points [x, z].
static func centre_line(points: Array) -> PackedVector2Array:
	var line := PackedVector2Array()
	for p: Array in points:
		var at := Vector2(p[0], p[1])
		if line.is_empty() or line[-1].distance_to(at) > 0.05:
			line.append(at)
	return _smoothed(line) if line.size() > 1 else line


## Evenly spaced and with the digitising corners taken off; the ends stay where they are.
static func _smoothed(line: PackedVector2Array) -> PackedVector2Array:
	var total: float = _length(line)
	var count: int = maxi(ceili(total / STEP), 1)
	var even := PackedVector2Array()
	var at: int = 0
	var done: float = 0.0
	for i: int in count + 1:
		var s: float = total * i / count
		while at < line.size() - 2 and done + line[at].distance_to(line[at + 1]) < s:
			done += line[at].distance_to(line[at + 1])
			at += 1
		even.append(line[at].lerp(line[at + 1], clampf((s - done) / maxf(line[at].distance_to(line[at + 1]), 0.001), 0.0, 1.0)))
	for pass_index: int in 2:
		var from: PackedVector2Array = even.duplicate()
		for i: int in range(1, even.size() - 1):
			# A narrow window: a wide one pulls hairpins inwards.
			var reach: int = mini(mini(1, i), even.size() - 1 - i)
			var sum := Vector2.ZERO
			for k: int in range(-reach, reach + 1):
				sum += from[i + k]
			even[i] = sum / (reach * 2 + 1)
	return even


## The lane to the left of a centre line, a little further out in tight bends.
static func _left_of(centre: PackedVector2Array, offset: float) -> PackedVector2Array:
	var extra := PackedFloat32Array()
	for i: int in centre.size():
		var r: float = _circle(centre[maxi(i - 3, 0)], centre[i], centre[mini(i + 3, centre.size() - 1)])
		extra.append(clampf((30.0 - r) / 18.0, 0.0, 1.0) * WIDEN)
	var result := PackedVector2Array()
	for i: int in centre.size():
		var wide: float = 0.0
		var reach: int = 6
		for k: int in range(maxi(i - reach, 0), mini(i + reach + 1, centre.size())):
			wide += extra[k]
		wide /= mini(i + reach + 1, centre.size()) - maxi(i - reach, 0)
		var d: Vector2 = (centre[mini(i + 1, centre.size() - 1)] - centre[maxi(i - 1, 0)]).normalized()
		# -Z is north, so left of (dx, dz) is (dz, -dx).
		result.append(centre[i] + Vector2(d.y, -d.x) * (offset + wide))
	return result


func _index() -> void:
	for lane: Lane in lanes:
		for i: int in lane.points.size():
			var p: Vector3 = lane.points[i]
			var cell := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
			var list: PackedInt32Array = _cells.get(cell, PackedInt32Array())
			list.append(lane.id << 16 | i)
			_cells[cell] = list


## Where a world position is beside each lane within reach: {lane, s, lateral, distance, rise},
## lateral positive to the right of travel.
func near(at: Vector3, reach: float) -> Array[Dictionary]:
	var best: Dictionary = {} # lane id -> [distance squared, point index]
	var span: int = ceili(reach / CELL)
	var home := Vector2i(floori(at.x / CELL), floori(at.z / CELL))
	for x: int in range(home.x - span, home.x + span + 1):
		for z: int in range(home.y - span, home.y + span + 1):
			for code: int in _cells.get(Vector2i(x, z), PackedInt32Array()):
				var id: int = code >> 16
				var i: int = code & 0xffff
				var p: Vector3 = lanes[id].points[i]
				var d: float = (p.x - at.x) * (p.x - at.x) + (p.z - at.z) * (p.z - at.z)
				if not best.has(id) or d < best[id][0]:
					best[id] = [d, i]
	var result: Array[Dictionary] = []
	for id: int in best:
		var found: Dictionary = _beside(id, best[id][1], at)
		if found["distance"] <= reach and absf(found["rise"]) < 4.0:
			result.append(found)
	return result


## Where a position is beside one lane, however far.
func project(id: int, at: Vector3) -> Dictionary:
	var lane: Lane = lanes[id]
	var best: int = 0
	var best_d: float = INF
	for i: int in lane.points.size():
		var p: Vector3 = lane.points[i]
		var d: float = (p.x - at.x) * (p.x - at.x) + (p.z - at.z) * (p.z - at.z)
		if d < best_d:
			best_d = d
			best = i
	return _beside(id, best, at)


func _beside(id: int, index: int, at: Vector3) -> Dictionary:
	var lane: Lane = lanes[id]
	var heading: Vector3 = lane.heading(index * lane.step)
	var s: float = clampf(index * lane.step + (at - lane.points[index]).dot(heading), 0.0, lane.length)
	var on: Vector3 = lane.point(s)
	var off := Vector2(at.x - on.x, at.z - on.z)
	return {"lane": id, "s": s, "lateral": off.dot(Vector2(-heading.z, heading.x)), "distance": off.length(),
			"rise": at.y - on.y}


## Marks where a line across the country crosses the roads.
func add_crossings(points: PackedVector3Array) -> void:
	var line := PackedVector3Array()
	for i: int in points.size() - 1:
		var count: int = maxi(ceili(points[i].distance_to(points[i + 1]) / STEP), 1)
		for k: int in count:
			line.append(points[i].lerp(points[i + 1], float(k) / count))
	line.append(points[points.size() - 1])
	for i: int in line.size() - 1:
		var a := Vector2(line[i].x, line[i].z)
		var b := Vector2(line[i + 1].x, line[i + 1].z)
		var cell := Vector2i(floori(a.x / CELL), floori(a.y / CELL))
		var ids: Dictionary = {}
		for x: int in range(-1, 2):
			for z: int in range(-1, 2):
				for code: int in _cells.get(cell + Vector2i(x, z), PackedInt32Array()):
					ids[code >> 16] = true
		for id: int in ids:
			var lane: Lane = lanes[id]
			if lane.node >= 0:
				continue
			for j: int in lane.points.size() - 1:
				var hit: Variant = Geometry2D.segment_intersects_segment(a, b,
						Vector2(lane.points[j].x, lane.points[j].z), Vector2(lane.points[j + 1].x, lane.points[j + 1].z))
				if hit == null:
					continue
				var s: float = j * lane.step + (hit as Vector2).distance_to(Vector2(lane.points[j].x, lane.points[j].z))
				if lane.crossings.any(func(c: Crossing) -> bool: return absf(c.s - s) < 12.0):
					continue
				var crossing := Crossing.new()
				crossing.s = s
				crossing.at = lane.point(s)
				for p: Vector3 in line:
					if Vector2(p.x - crossing.at.x, p.z - crossing.at.z).length() < 90.0:
						crossing.line.append(p)
				lane.crossings.append(crossing)
