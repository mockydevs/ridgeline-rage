class_name RoadNet
extends RefCounted
## The roads of a map as lanes that can be driven, built from nothing but a list of roads with a
## kind and points [x, z]. Traffic keeps to the left. Every lane is a line of evenly spaced points
## in the direction of travel; junctions are short connector lanes from one road's lane to another's.
## Nothing here knows what drives on it.
##
## A road that also gives its "width" is a street of a town, and then all of them must: lanes sit by
## the width, "one" makes a street one way along its points, streets meet wherever they share a
## point, and junctions are as small as the streets are narrow.
##
## A road that gives "lanes" and a "gap" has a carriageway each way with that many lanes on either side of
## the gap. Its lanes know their neighbours, `inner` and `outer`; a small road meets only the outermost lane
## of the side it comes from, and nobody crosses the gap.

const STEP: float = 2.0 ## m between points, about: each lane divides its length evenly
const DEAD_END: float = 250.0 ## m: nobody turns off into a side road that ends sooner
## Distance of a lane's middle from the centre line, by kind of road. Other kinds get no lanes.
const OFFSETS: Dictionary = {&"trunk": 2.2, &"tertiary": 1.4, &"unclassified": 1.4}
## What a map calls a street, and the kind of town street its lanes are. Others get no lanes.
const TOWN: Dictionary = {&"trunk": &"high_street", &"primary": &"high_street", &"secondary": &"high_street",
		&"tertiary": &"high_street", &"unclassified": &"street", &"residential": &"street", &"living_street": &"alley"}
const NARROWEST: Vector2 = Vector2(3.0, 4.6) ## m of width under which a street is not driven: one way, two ways
const TOWN_JOIN: float = 0.3 ## m
const TOWN_ROOM: float = 2.5 ## m given over to a junction beyond the edge of the street it is with
const STANDING: float = 10.0 ## m of street between two junctions under which nobody may wait there
const OTHER_SIDE: float = 45.0 ## m within which a one-way street that leaves the map comes back as another
const ROUND_OUTSIDE: float = 1400.0 ## m of the same for a big city, whose highways end far outside its map, where nobody sees it
const OUTSIDE: float = 1024.0 ## m from the middle of a city at which that begins
const SHARE: int = 48 ## roads or junctions that one core takes at a time
const SQUARE: float = 128.0 ## m: roads are looked up by squares of this size while they are joined
const JOIN: float = 4.0 ## m: road ends this close to a road are joined to it
const TRIM: float = 11.0 ## m of road given over to the junction at each road that meets it
const CLEAR: float = 3.6 ## m between connector middles below which two may not be used at once
const WIDEN: float = 0.7 ## m at most that a lane moves outwards in a tight bend, as real roads do
const CELL: float = 8.0
const LANE: float = 3.5 ## m: a lane of a road with two carriageways
const SHOULDER: float = 1.5 ## m of tarmac beyond its outermost lane
const APRON: float = 6.0 ## m beyond its edge in which a small road turns off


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
	var rank: int = -1 ## on a road of two carriageways: 0 the outermost lane, 1 the next; -1 on other roads
	var inner: int = -1 ## the lane beside it towards the middle, the same way
	var outer: int = -1 ## the lane beside it towards the verge
	var node: int = -1 ## the junction a connector crosses; -1 for a lane of a road
	var halts: PackedFloat32Array = PackedFloat32Array() ## m along it, where a stage is
	var raised: bool = false ## some of it is on a bridge, over the ground that others ask about
	var closed: bool = false ## leads nowhere: nothing may be put on it, and nothing gets to it
	var short: bool = false ## too short to wait on: whoever enters the junction before it must be able to leave the one after
	var turnback: bool = false ## a connector round the end of a road
	var conflicts: Dictionary = {} ## connector id -> true: may not be held by two at once
	var crossings: Array[Crossing] = []
	var cuts: Array[Cut] = [] ## where a highway and a side road run over one another without a junction, by s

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


## Where this lane and another cross on the level and the map knows no junction.
class Cut extends RefCounted:
	var s: float
	var lane: int ## the other one
	var there: float ## s along it
	var yields: bool ## this one gives way
	var clear: float = 4.0 ## m short of it at which nobody sticks out into the other lane, more the flatter they meet


## A place where somebody else's line, a trail for one, crosses a lane.
class Crossing extends RefCounted:
	var s: float
	var at: Vector3
	var line: PackedVector3Array ## the crossing line within reach of the lane


var lanes: Array[Lane] = []
var _blind: Dictionary = {} ## connector id -> what leads_nowhere found out
var node_positions: PackedVector3Array = PackedVector3Array()
var node_degrees: PackedInt32Array = PackedInt32Array()
## Every road piece between junctions as it is driven: {kind, points (the smoothed middle, uncut), ends}.
var pieces: Array[Dictionary] = []
var sharpest: float = -0.5 ## cosine of the sharpest turn at a fork that is made at all
var town: bool = false ## streets of a town rather than roads of the country
var big: bool = false ## a town with streets of several lanes each way
var _ways: Array = [] ## [lane over a junction, its line]: those without their points yet
var has_stages: bool = false ## whether there are stages by a highway
var _height: Callable
var _cells: Dictionary = {} # Vector2i -> PackedInt32Array of lane id << 16 | point


## roads: [{"kind": String, "points": [[x, z], ...]}]. height: Callable(Vector3) -> float.
func build(roads: Array, height: Callable) -> void:
	_height = height
	var lines: Array = [] # of [kind, PackedVector2Array, offset of its lanes, one way, half its width, lanes each way, gap, its bridges, where walkers cross, lanes abreast of a one-way street]
	town = roads.any(func(road: Dictionary) -> bool: return road.has("width"))
	for road: Dictionary in roads:
		var kind := StringName(road["kind"])
		var one: bool = road.get("one", false)
		var width: float = road.get("width", 0.0)
		if town:
			if not TOWN.has(kind) or width < (NARROWEST.x if one else NARROWEST.y):
				continue
			kind = TOWN[kind]
		elif not OFFSETS.has(kind):
			continue
		var line := PackedVector2Array()
		for p: Array in road["points"]:
			var at := Vector2(p[0], p[1])
			if line.is_empty() or line[-1].distance_to(at) > 0.05:
				line.append(at)
		if line.size() > 1:
			lines.append([kind, line, (0.0 if one else width * 0.25) if town else float(OFFSETS[kind]), one, half_of(road, width * 0.5),
					int(road.get("lanes", 0)), float(road.get("gap", 0.0)), road.get("decks", []), road.get("footbridges", []), int(road.get("abreast", 0)) if one else 0])
	big = town and lines.any(func(entry: Array) -> bool: return _abreast(entry) > 0)
	if town:
		lines = _split_where_shared(lines)
	else:
		_split_at_ends(lines)
	_make_lanes(lines)
	_index()
	if not town:
		_find_cuts()


## Half the tarmac of a road with two carriageways, gap included; `other` for any other road.
static func half_of(road: Dictionary, other: float) -> float:
	return float(road["gap"]) * 0.5 + float(road["lanes"]) * LANE + SHOULDER if int(road.get("lanes", 0)) > 0 else other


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
	var boxes: Array[Rect2] = [] # round each line, so that those far off need no looking at
	var squares: Dictionary[Vector2i, PackedInt32Array] = {} # the lines whose box reaches into each
	for entry: Array in lines:
		boxes.append(_box(entry[1]))
		_note_box(squares, boxes[-1], boxes.size() - 1)
	while n < lines.size():
		var line: PackedVector2Array = lines[n][1]
		for end: Vector2 in [line[0], line[-1]]:
			for m: int in (squares.get(Vector2i((end / SQUARE).floor()), PackedInt32Array()) as PackedInt32Array).duplicate():
				if m == n or not boxes[m].has_point(end):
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
				lines[m] = _part_of(lines[m], 0, best + 1)
				lines.append([lines[m][0], other.slice(best)] + lines[m].slice(2))
				boxes[m] = _box(lines[m][1])
				boxes.append(_box(other.slice(best)))
				_note_box(squares, boxes[-1], boxes.size() - 1)
		n += 1


## Numbers only rise in a square, so that they are looked at in the order of the lines.
static func _note_box(squares: Dictionary[Vector2i, PackedInt32Array], box: Rect2, n: int) -> void:
	var low := Vector2i((box.position / SQUARE).floor())
	var high := Vector2i((box.end / SQUARE).floor())
	for x: int in range(low.x, high.x + 1):
		for y: int in range(low.y, high.y + 1):
			var there: PackedInt32Array = squares.get(Vector2i(x, y), PackedInt32Array())
			there.append(n)
			squares[Vector2i(x, y)] = there


static func _box(line: PackedVector2Array) -> Rect2:
	var box := Rect2(line[0], Vector2.ZERO)
	for at: Vector2 in line:
		box = box.expand(at)
	return box.grow(JOIN + 0.1)


static func _part_of(entry: Array, from: int, to: int) -> Array:
	return [entry[0], (entry[1] as PackedVector2Array).slice(from, to)] + entry.slice(2)


## Cuts streets at every point that they share with another or with themselves.
static func _split_where_shared(lines: Array) -> Array:
	var uses: Dictionary = {} # Vector2i -> how many times the point is used
	for entry: Array in lines:
		for at: Vector2 in entry[1]:
			var key := Vector2i((at / TOWN_JOIN).round())
			uses[key] = int(uses.get(key, 0)) + 1
	var result: Array = []
	for entry: Array in lines:
		var line: PackedVector2Array = entry[1]
		var start: int = 0
		for i: int in range(1, line.size()):
			if i == line.size() - 1 or uses[Vector2i((line[i] / TOWN_JOIN).round())] > 1:
				result.append(_part_of(entry, start, i + 1))
				start = i
	return result


## The first of the junctions within reach of a place, or a new one there. `squares`: those known, by square.
func _node_of(at: Vector2, nodes: PackedVector2Array, squares: Dictionary[Vector2i, PackedInt32Array]) -> int:
	var reach: float = TOWN_JOIN * 1.5 if town else JOIN
	var home := Vector2i((at / reach).floor())
	var first: int = -1
	for x: int in range(-1, 2):
		for y: int in range(-1, 2):
			for i: int in squares.get(home + Vector2i(x, y), PackedInt32Array()):
				if (first < 0 or i < first) and nodes[i].distance_to(at) < reach:
					first = i
	if first >= 0:
		return first
	nodes.append(at)
	var there: PackedInt32Array = squares.get(home, PackedInt32Array())
	there.append(nodes.size() - 1)
	squares[home] = there
	return nodes.size() - 1


## A road that ends at another one a few metres from where that is cut already, as at a small roundabout, has a junction
## to itself and would meet nothing: it belongs to the nearer junction of the road it touches.
func _reach_out(lines: Array, ends: Array, nodes: PackedVector2Array) -> void:
	var meet: PackedInt32Array = []
	meet.resize(nodes.size())
	var near: Dictionary[Vector2i, PackedInt32Array] = {}
	for n: int in lines.size():
		_note_box(near, _box(lines[n][1]), n)
		for node: int in ends[n]:
			meet[node] += 1
	for n: int in lines.size():
		for side: int in 2:
			if meet[ends[n][side]] != 1:
				continue
			var end: Vector2 = lines[n][1][-side]
			var least: float = JOIN
			for m: int in near.get(Vector2i((end / SQUARE).floor()), PackedInt32Array()):
				if m == n:
					continue
				for at: Vector2 in lines[m][1]:
					if at.distance_to(end) >= least:
						continue
					var node: int = ends[m][0] if nodes[ends[m][0]].distance_to(end) < nodes[ends[m][1]].distance_to(end) else ends[m][1]
					if node != ends[n][1 - side] and nodes[node].distance_to(end) < JOIN * 2.0:
						least = at.distance_to(end)
						ends[n][side] = node


func _make_lanes(lines: Array) -> void:
	var nodes := PackedVector2Array()
	var squares: Dictionary[Vector2i, PackedInt32Array] = {}
	var ends: Array = [] # per line: [node at start, node at end]
	for entry: Array in lines:
		var line: PackedVector2Array = entry[1]
		ends.append([_node_of(line[0], nodes, squares), _node_of(line[-1], nodes, squares)])
	if not town:
		_reach_out(lines, ends, nodes)
	node_degrees.resize(nodes.size())
	node_degrees.fill(0)
	var room: PackedFloat32Array = [] # m of street given over to each junction
	room.resize(nodes.size())
	room.fill(0.0 if town else TRIM)
	for n: int in ends.size():
		if lines[n][5] > 0:
			for end: int in 2:
				room[ends[n][end]] = maxf(room[ends[n][end]], float(lines[n][4]) + APRON)
	for n: int in ends.size():
		for end: int in 2:
			node_degrees[ends[n][end]] += 1
			if town:
				room[ends[n][end]] = maxf(room[ends[n][end]], float(lines[n][4]) + TOWN_ROOM)
	for at: Vector2 in nodes:
		node_positions.append(_grounded(at))
	var incoming: Array[Array] = []
	var outgoing: Array[Array] = []
	for i: int in nodes.size():
		incoming.append([])
		outgoing.append([])
	# What each road comes to by itself is worked out on all cores: [middle, middle between its junctions, its lanes].
	var shaped: Array = _shared_out(lines.size(), func(n: int) -> Array:
		var middle: PackedVector2Array = _smoothed(lines[n][1])
		var total: float = _length(middle)
		var trims: Array[float] = [0.0, 0.0]
		for end: int in 2:
			var degree: int = node_degrees[ends[n][end]]
			trims[end] = minf(room[ends[n][end]] if degree > 2 else (1.0 if degree == 2 else 0.0), total * 0.35)
		var between: PackedVector2Array = _cut(middle, trims[0], total - trims[1])
		var made: Array[Lane] = []
		if lines[n][5] == 0:
			for dir: int in 1 if lines[n][3] else 2:
				var along: PackedVector2Array = between.duplicate()
				if dir == 1:
					along.reverse()
				for rank: int in maxi(_abreast(lines[n]), 1):
					made.append(Lane.new())
					_shape(made[-1], _left_of(along, _aside(lines[n], rank)))
		return [middle, between, made])
	for n: int in lines.size():
		var kind: StringName = lines[n][0]
		var centre: PackedVector2Array = shaped[n][0]
		pieces.append({"kind": kind, "points": centre, "ends": ends[n]})
		if lines[n][5] > 0:
			pieces[-1]["lanes"] = lines[n][5]
			pieces[-1]["gap"] = lines[n][6]
		centre = shaped[n][1]
		var pair: Array[Lane] = []
		var offset: float = lines[n][2]
		if lines[n][5] > 0:
			_make_carriageways(kind, centre, lines[n], ends[n], incoming, outgoing)
			continue
		for rank: int in _abreast(lines[n]):
			var lane: Lane = shaped[n][2][rank]
			_enter(lane, kind)
			lane.offset = _aside(lines[n], rank)
			lane.short = lane.length < STANDING
			lane.rank = rank
			if rank > 0:
				lane.outer = lane.id - 1
				lanes[lane.id - 1].inner = lane.id
			outgoing[ends[n][0]].append(lane)
			incoming[ends[n][1]].append(lane)
		if _abreast(lines[n]) > 0:
			continue
		for dir: int in 1 if lines[n][3] else 2:
			var lane: Lane = shaped[n][2][dir]
			_enter(lane, kind)
			lane.offset = offset
			lane.short = town and lane.length < STANDING
			pair.append(lane)
			outgoing[ends[n][dir]].append(lane)
			incoming[ends[n][1 - dir]].append(lane)
		if pair.size() == 2:
			pair[0].twin = pair[1].id
			pair[1].twin = pair[0].id
	if town:
		_come_back(nodes, incoming, outgoing)
	var links: Array[Array] = [] # by junction: its connectors
	var froms: Array[PackedInt32Array] = [] # and the lane that each comes from
	var look: float = 8.0 if town else 25.0 ## m from a junction at which a road's own way is seen
	for node: int in nodes.size():
		var made: Array[Lane] = []
		var from_of: PackedInt32Array = []
		for from: Lane in incoming[node]:
			for to: Lane in outgoing[node]:
				var back: bool = to.id == from.twin or outgoing[node].size() == 1 and to.point(0.0).distance_to(from.point(from.length)) > 0.5 \
						and node_degrees[node] == 1 or from.rank >= 0 and from.rank == to.rank and node_degrees[node] == 1
				if back and node_degrees[node] > 1:
					continue
				if town and (from.rank >= 0 or to.rank >= 0):
					# Off the map and back on by the other side: each lane by itself.
					back = node_degrees[node] == 1
					if not _keeps_lane(from, to, node_degrees[node] <= 2):
						continue
				elif not back and (from.rank >= 0 or to.rank >= 0) and not _joins(from, to, _goes_on(from, outgoing[node], false) or _goes_on(to, incoming[node], true)):
					continue
				# Nobody swings a lorry back round the point of a fork: there is another way.
				if not back and node_degrees[node] > 2 and from.heading(from.length - look).dot(to.heading(look)) < sharpest:
					continue
				var link: Lane = _connector(from, to, back)
				link.node = node
				link.next = PackedInt32Array([to.id])
				from.next.append(link.id)
				made.append(link)
				from_of.append(from.id)
		# The middle one of several lanes where the street ends: it goes the way of its number.
		if town and node_degrees[node] > 1:
			for from: Lane in incoming[node]:
				if not from.next.is_empty() or from.rank < 0:
					continue
				for to: Lane in outgoing[node]:
					if from.heading(from.length - look).dot(to.heading(look)) < sharpest or to.rank > from.rank or to.rank < from.rank and to.inner >= 0:
						continue
					var link: Lane = _connector(from, to, false)
					link.node = node
					link.next = PackedInt32Array([to.id])
					from.next.append(link.id)
					made.append(link)
					from_of.append(from.id)
		# A small road from which nobody may turn into any other, as at the wrong end of a slip road: into the nearer of
		# two carriageways if that is not going back on oneself, else they turn round.
		if not town and node_degrees[node] > 1:
			for from: Lane in incoming[node]:
				if not from.next.is_empty() or from.rank >= 0:
					continue
				var to: Lane = null
				for other: Lane in outgoing[node]:
					if other.rank == 0 and other.id != from.twin and from.heading(from.length).dot(other.heading(0.0)) > -0.2 \
							and (to == null or from.point(from.length).distance_to(other.point(0.0)) < from.point(from.length).distance_to(to.point(0.0))):
						to = other
				var round_again: bool = to == null
				if round_again:
					if from.twin < 0:
						continue
					to = lanes[from.twin]
				var link: Lane = _connector(from, to, round_again)
				link.node = node
				link.next = PackedInt32Array([to.id])
				from.next.append(link.id)
				made.append(link)
				from_of.append(from.id)
		links.append(made)
		froms.append(from_of)
	if town:
		_close_dead_ends()
	_shared_out(_ways.size(), func(n: int) -> void: _shape(_ways[n][0], _ways[n][1]))
	_ways.clear()
	_shared_out(nodes.size(), func(node: int) -> void:
		var made: Array[Lane] = links[node]
		var from_of: PackedInt32Array = froms[node]
		for i: int in made.size():
			if made[i].closed:
				continue
			made[i].conflicts[made[i].id] = true
			for j: int in i:
				if made[j].closed:
					continue
				if made[i].next[0] == made[j].next[0] or from_of[i] == from_of[j] \
						or not (made[i].rank >= 0 and made[j].rank >= 0) and not _side_by_side(from_of[i], made[i], from_of[j], made[j]) and _close(made[i], made[j]):
					made[i].conflicts[made[j].id] = true
					made[j].conflicts[made[i].id] = true)


## How many lanes a one-way street of a town has beside one another; 0 for one that has a single one.
static func _abreast(entry: Array) -> int:
	return int(entry[9]) if entry.size() > 9 and int(entry[9]) > 1 else 0 # none on the roads of the Kenya map


## Metres to the left of the middle at which a lane of a street lies; rank 0 is by the left kerb.
static func _aside(entry: Array, rank: int) -> float:
	return LANE * (_abreast(entry) * 0.5 - rank - 0.5) if _abreast(entry) > 0 else float(entry[2])


## Whether one may drive from a lane of a town's street into another where one of the streets has several:
## straight on in one's own lane, to the left from the lane by the kerb, to the right from the one furthest over.
static func _keeps_lane(from: Lane, to: Lane, straight: bool) -> bool:
	var way: Vector3 = from.heading(from.length)
	var on: Vector3 = to.heading(0.0)
	if straight or way.dot(on) > 0.65:
		return from.rank < 0 or to.rank == from.rank or to.rank < from.rank and to.inner < 0
	if on.dot(Vector3(-way.z, 0.0, way.x)) < 0.0:
		return from.outer < 0 and to.outer < 0
	return from.inner < 0 and to.inner < 0


## Two lanes of one street that both go on into another street, each into its own lane of it.
func _side_by_side(from_a: int, a: Lane, from_b: int, b: Lane) -> bool:
	return town and from_a != from_b and a.next[0] != b.next[0] and _kerb(from_a) == _kerb(from_b) and _kerb(a.next[0]) == _kerb(b.next[0]) \
			and lanes[from_a].rank - lanes[from_b].rank == lanes[a.next[0]].rank - lanes[b.next[0]].rank


## The lane by the kerb of the street that a lane belongs to.
func _kerb(id: int) -> int:
	return id - maxi(lanes[id].rank, 0)


## The lanes of a road with two carriageways, each beside the next.
func _make_carriageways(kind: StringName, centre: PackedVector2Array, entry: Array, ends: Array, incoming: Array[Array],
		outgoing: Array[Array]) -> void:
	var count: int = entry[5]
	var ground: Callable = _height
	_height = RoadDecks.height_on({"lanes": entry[5], "gap": entry[6], "decks": entry[7]}, ground)
	for dir: int in 2:
		var along: PackedVector2Array = centre.duplicate()
		if dir == 1:
			along.reverse()
		for rank: int in count:
			var offset: float = float(entry[6]) * 0.5 + LANE * (count - rank - 0.5)
			var lane: Lane = _add_lane(kind, _left_of(along, offset))
			lane.offset = offset
			lane.rank = rank
			if rank == 0:
				for spot: Array in entry[8]:
					var beside: Vector2 = Vector2(spot[0], spot[1])
					var near: int = 0
					for n: int in lane.points.size():
						if Vector2(lane.points[n].x, lane.points[n].z).distance_squared_to(beside) < Vector2(lane.points[near].x, lane.points[near].z).distance_squared_to(beside):
							near = n
					var s: float = lane.length * near / maxi(lane.points.size() - 1, 1)
					if s > FootBridges.STAGE and lane.point(s).distance_to(Vector3(beside.x, lane.point(s).y, beside.y)) < absf(offset) + 3.0:
						lane.halts.append(s - FootBridges.STAGE)
						has_stages = true
			lane.raised = not (entry[7] as Array).is_empty() and Array(lane.points).any(func(p: Vector3) -> bool: return p.y > float(ground.call(p)) + 1.0)
			if rank > 0:
				lane.outer = lane.id - 1
				lanes[lane.id - 1].inner = lane.id
			outgoing[ends[dir]].append(lane)
			incoming[ends[1 - dir]].append(lane)
	_height = ground


## Whether the two carriageways that a lane belongs to go on past the junction it ends at, or began before the one
## it starts from.
static func _goes_on(lane: Lane, others: Array, starts: bool) -> bool:
	var way: Vector3 = lane.heading(0.0 if starts else lane.length)
	return lane.rank >= 0 and others.any(func(other: Lane) -> bool:
		return other.rank >= 0 and way.dot(other.heading(other.length if starts else 0.0)) > 0.5)


## Whether one may drive on from a lane into another where a road of two carriageways has a part in it. Where that
## goes on, nobody turns across it, however big the other road is.
static func _joins(from: Lane, to: Lane, goes_on: bool) -> bool:
	if from.rank >= 0 and to.rank >= 0:
		return from.rank == to.rank and from.heading(from.length).dot(to.heading(0.0)) > 0.5
	if maxi(from.rank, to.rank) > 0:
		if goes_on:
			return false
		# From two carriageways to an ordinary road that goes on where they end, there is a way out of every lane.
		return from.kind == to.kind and from.heading(from.length).dot(to.heading(0.0)) > 0.8
	if not goes_on and from.kind == to.kind and from.heading(from.length).dot(to.heading(0.0)) > 0.8:
		return true
	# The small road has to lie on the near side of the big one.
	var big: Lane = from if from.rank >= 0 else to
	var at: float = big.length if from == big else 0.0
	var there: Vector3 = (to.point(0.0) if from == big else from.point(from.length)) - big.point(at)
	var forward: Vector3 = big.heading(at)
	return there.dot(Vector3(-forward.z, 0.0, forward.x)) < 0.0


## A one-way street that runs off the map goes on in the nearest one that comes in, as the two sides
## of a wide road do.
func _come_back(nodes: PackedVector2Array, incoming: Array[Array], outgoing: Array[Array]) -> void:
	for node: int in nodes.size():
		if not outgoing[node].is_empty() or not _one_street(incoming[node]):
			continue
		var best: int = -1
		var best_d: float = ROUND_OUTSIDE if big and _is_outside(nodes[node]) else OTHER_SIDE
		for other: int in nodes.size():
			if incoming[other].is_empty() and _one_street(outgoing[other]) and nodes[other].distance_to(nodes[node]) < best_d \
					and (best_d <= OTHER_SIDE or _is_outside(nodes[other])):
				best_d = nodes[other].distance_to(nodes[node])
				best = other
		if best >= 0:
			outgoing[node].append_array(outgoing[best])


static func _is_outside(at: Vector2) -> bool:
	return maxf(absf(at.x), absf(at.y)) > OUTSIDE


## Whether these are the lanes of a single street.
static func _one_street(some: Array) -> bool:
	return not some.is_empty() and some.size() == maxi((some[-1] as Lane).rank, 0) + 1


## Lanes from which there is no way on are closed, and so are the ways into them, until every lane
## that is open can be left again.
func _close_dead_ends() -> void:
	var into: Dictionary = {} # lane id -> [connector, the lane it comes from]
	for lane: Lane in lanes:
		if lane.node < 0:
			for id: int in lane.next:
				into.get_or_add(lanes[id].next[0], []).append([lanes[id], lane])
	var waiting: Array[Lane] = lanes.filter(func(lane: Lane) -> bool: return lane.node < 0 and lane.next.is_empty())
	while not waiting.is_empty():
		var lane: Lane = waiting.pop_back()
		lane.closed = true
		for pair: Array in into.get(lane.id, []):
			var link: Lane = pair[0]
			var from: Lane = pair[1]
			link.closed = true
			from.next.remove_at(from.next.find(link.id))
			if from.next.is_empty() and not from.closed:
				waiting.append(from)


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
		var out := Vector2(14.0, 9.0)
		if town:
			out = Vector2(8.0, clampf((9.0 - a.distance_to(b)) * 0.8, 0.0, 5.0))
		p1 = a + da * out.x - right * out.y
		p2 = b + da * out.x + right * out.y
	var line := PackedVector2Array()
	var count: int = 40 if back else 16
	for i: int in count + 1:
		var p: Vector3 = a.bezier_interpolate(p1, p2, b, float(i) / count)
		line.append(Vector2(p.x, p.z))
	var lane := Lane.new()
	_enter(lane, from.kind if to.offset >= from.offset else to.kind)
	_ways.append([lane, line]) # its points follow with those of all others
	lane.offset = minf(from.offset, to.offset)
	if from.rank >= 0 and to.rank >= 0 and not town:
		lane.rank = from.rank
	lane.turnback = back
	return lane


func _add_lane(kind: StringName, line: PackedVector2Array) -> Lane:
	var lane := Lane.new()
	_enter(lane, kind)
	_shape(lane, line)
	return lane


func _enter(lane: Lane, kind: StringName) -> void:
	lane.id = lanes.size()
	lane.kind = kind
	lanes.append(lane)


## Does something for each number below `count`, shared out between the cores. Returns what came of each.
static func _shared_out(count: int, what: Callable) -> Array:
	var work: Array[Callable] = []
	for first: int in range(0, count, SHARE):
		work.append(func() -> Array: return range(first, mini(first + SHARE, count)).map(what))
	var all: Array = []
	for some: Array in Workers.reckoned(work):
		all.append_array(some)
	return all


## The points of a lane along a line, with how it bends and climbs at each.
func _shape(lane: Lane, line: PackedVector2Array) -> void:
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


func _find_cuts() -> void:
	var trunk: Dictionary = {} # the cells with a point of a highway in or beside them
	for lane: Lane in lanes:
		if lane.kind == &"trunk" and lane.node < 0:
			for p: Vector3 in lane.points:
				var cell := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
				if not trunk.has(cell) or not trunk[cell]:
					for x: int in range(-1, 2):
						for z: int in range(-1, 2):
							trunk[cell + Vector2i(x, z)] = trunk.get(cell + Vector2i(x, z), false)
					trunk[cell] = true
	for side: Lane in lanes:
		if side.kind == &"trunk" or side.node >= 0:
			continue
		for i: int in side.points.size() - 1:
			var a := Vector2(side.points[i].x, side.points[i].z)
			var b := Vector2(side.points[i + 1].x, side.points[i + 1].z)
			var cell := Vector2i(floori(a.x / CELL), floori(a.y / CELL))
			if not trunk.has(cell):
				continue
			for x: int in range(-1, 2):
				for z: int in range(-1, 2):
					for code: int in _cells.get(cell + Vector2i(x, z), PackedInt32Array()):
						var main: Lane = lanes[code >> 16]
						var j: int = code & 0xffff
						if main.kind != &"trunk" or main.node >= 0 or j >= main.points.size() - 1:
							continue
						var c := Vector2(main.points[j].x, main.points[j].z)
						var hit: Variant = Geometry2D.segment_intersects_segment(a, b, c,
								Vector2(main.points[j + 1].x, main.points[j + 1].z))
						# A bridge or an underpass is no meeting.
						if hit == null or absf(side.points[i].y - main.points[j].y) > 2.5:
							continue
						var s: float = i * side.step + a.distance_to(hit)
						var there: float = j * main.step + c.distance_to(hit)
						if side.cuts.any(func(known: Cut) -> bool: return known.lane == main.id and absf(known.s - s) < 4.0):
							continue
						var along: Vector2 = Vector2(main.points[j + 1].x, main.points[j + 1].z) - c
						var clear: float = clampf(2.6 / maxf(absf(sin((b - a).angle_to(along))), 0.01), 4.0, 20.0)
						_add_cut(side, s, main.id, there, true, clear)
						_add_cut(main, there, side.id, s, false, clear)
	for lane: Lane in lanes:
		lane.cuts.sort_custom(func(p: Cut, q: Cut) -> bool: return p.s < q.s)


static func _add_cut(lane: Lane, s: float, other: int, there: float, yields: bool, clear: float) -> void:
	var cut := Cut.new()
	cut.s = s
	cut.lane = other
	cut.there = there
	cut.yields = yields
	cut.clear = clear
	lane.cuts.append(cut)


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
		# Lane id -> its points nearby. Points are 2 m apart and so are those of the line, so whatever this
		# piece of it crosses has its point in these cells.
		var ids: Dictionary = {}
		for x: int in range(-1, 2):
			for z: int in range(-1, 2):
				for code: int in _cells.get(cell + Vector2i(x, z), PackedInt32Array()):
					ids.get_or_add(code >> 16, []).append(code & 0xffff)
		for id: int in ids:
			var lane: Lane = lanes[id]
			if lane.node >= 0:
				continue
			var nearby: Array = ids[id]
			nearby.sort()
			for j: int in nearby:
				if j >= lane.points.size() - 1:
					continue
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


## Whether a way over a junction leads into short side roads with nothing at their end but the way back.
func leads_nowhere(connector: int) -> bool:
	if lanes[connector].node < 0 or lanes[connector].turnback:
		return false
	if not _blind.has(connector):
		_blind[connector] = _is_blind(lanes[lanes[connector].next[0]], DEAD_END)
	return _blind[connector]


## Whether everybody on this lane, however they turn, has to come back out within so many metres.
func _is_blind(lane: Lane, metres: float) -> bool:
	if lane.kind == &"trunk" or lane.length >= metres or lane.next.is_empty():
		return false
	return Array(lane.next).all(func(id: int) -> bool:
		return lanes[id].turnback or lanes[id].node >= 0 and _is_blind(lanes[lanes[id].next[0]], metres - lane.length))
