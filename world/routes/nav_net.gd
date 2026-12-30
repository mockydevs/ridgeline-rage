class_name NavNet
extends RoadNet
## The roads as a driver is led along them: besides those that traffic keeps to, the small roads, the park
## tracks and the trails, joined wherever one runs over or ends beside another.

const SMALL: Dictionary = {&"residential": 0.9, &"service": 0.9, &"track": 0.5, &"trail": 0.4} ## m from the middle
const REACH: float = 30.0 ## m: an end this close to another road is taken to lead onto it
const TRAIL_REACH: float = 90.0 ## m: a trail that begins in the open near a road is ridden to from there
const GRID: float = 48.0 ## m
const SAME: float = 2.0 ## m between two junctions on one road below which they are one


## The roads of a map; the ones of its traffic in a town, where every street has its traffic. Null without any.
static func for_map(map: RideMap, traffic: Traffic) -> RoadNet:
	if map.node is CityMap:
		if traffic == null:
			return null
		if not traffic.net.lanes.any(func(lane: Lane) -> bool: return lane.rank >= 0):
			return traffic.net
		# A driver is led along the street, whichever of its lanes they take.
		var streets := RoadNet.new()
		streets.build((map.node as CityMap).roads().map(func(road: Dictionary) -> Dictionary: return road.merged({"abreast": 0}, true)), map.height_at)
		return streets
	if not map.node.has_method(&"roads"):
		return null
	if map.node is RegionMap:
		var made: NavNet = (map.node as RegionMap).take_lead()
		if made != null:
			return made if not made.lanes.is_empty() else null
	var roads: Array = map.node.call(&"roads")
	var trails: Array[Curve3D] = []
	if map.has_trail():
		trails.append(map.trail()) # not the shortcuts, which go over cliffs
	var net := NavNet.new()
	net.lead(roads, trails, map.height_at)
	return net if not net.lanes.is_empty() else null


func lead(roads: Array, trails: Array[Curve3D], height: Callable) -> void:
	_height = height
	sharpest = -0.97 # a car or a bike turns where no lorry would
	var lines: Array = []
	for road: Dictionary in roads:
		var kind := StringName(road["kind"])
		if not OFFSETS.has(kind) and not SMALL.has(kind):
			continue
		var line := PackedVector2Array()
		for p: Array in road["points"]:
			_put(line, Vector2(p[0], p[1]))
		_take(lines, kind, line, road)
	for trail: Curve3D in trails:
		var line := PackedVector2Array()
		var baked: PackedVector3Array = trail.get_baked_points()
		var every: int = maxi(roundi(8.0 / maxf(trail.bake_interval, 0.1)), 1)
		for i: int in range(0, baked.size(), every):
			_put(line, Vector2(baked[i].x, baked[i].z))
		_put(line, Vector2(baked[-1].x, baked[-1].z))
		_take(lines, &"trail", line)
	_make_lanes(_joined(lines))
	_index()


static func _put(line: PackedVector2Array, at: Vector2) -> void:
	if line.is_empty() or line[-1].distance_to(at) > 0.05:
		line.append(at)


static func _take(lines: Array, kind: StringName, line: PackedVector2Array, road: Dictionary = {}) -> void:
	if line.size() < 2:
		return
	var lanes: int = int(road.get("lanes", 0))
	if lanes == 0:
		lines.append([kind, line, float(OFFSETS.get(kind, SMALL.get(kind, 0.0))), false, 2.0, 0, 0.0, [], []])
		return
	# Of two carriageways each is one lane, down its middle: one joins and leaves it on the left only.
	lines.append([kind, line, 0.0, false, half_of(road, 2.0), 1, float(road["gap"]) + LANE * (lanes - 1), road.get("decks", []), []])


## Whether a highway is on a bridge there: what it meets goes under it.
static func _over(entry: Array, at: Vector2) -> bool:
	for deck: Array in entry[7]:
		for n: int in deck.size() - 1:
			if Geometry2D.get_closest_point_to_segment(at, Vector2(deck[n][0], deck[n][2]), Vector2(deck[n + 1][0], deck[n + 1][2])).distance_to(at) < 4.0:
				return true
	return false


## Cuts the lines at every place where two of them meet.
static func _joined(lines: Array) -> Array:
	var cells: Dictionary[Vector2i, PackedInt32Array] = {} # segments: line << 16 | first point
	for n: int in lines.size():
		var line: PackedVector2Array = lines[n][1]
		for i: int in line.size() - 1:
			_each_cell(Rect2(line[i], Vector2.ZERO).expand(line[i + 1]), func(cell: Vector2i) -> void:
				var there: PackedInt32Array = cells.get(cell, PackedInt32Array())
				there.append(n << 16 | i)
				cells[cell] = there)
	var cuts: Dictionary[int, Array] = {} # line -> [[place along it in points, where]]
	for n: int in lines.size():
		cuts[n] = []
	var done: Dictionary[Vector2i, bool] = {}
	for cell: Vector2i in cells:
		var there: PackedInt32Array = cells[cell]
		for a: int in there.size():
			for b: int in a:
				var one: int = there[a]
				var two: int = there[b]
				if one >> 16 == two >> 16:
					continue
				var p: PackedVector2Array = lines[one >> 16][1]
				var q: PackedVector2Array = lines[two >> 16][1]
				var i: int = one & 0xFFFF
				var k: int = two & 0xFFFF
				var hit: Variant = Geometry2D.segment_intersects_segment(p[i], p[i + 1], q[k], q[k + 1])
				if hit != null and not done.has(Vector2i(one, two)):
					done[Vector2i(one, two)] = true
					var at: Vector2 = hit
					if _over(lines[one >> 16], at) or _over(lines[two >> 16], at):
						continue
					cuts[one >> 16].append([i + _share(p[i], p[i + 1], at), at])
					cuts[two >> 16].append([k + _share(q[k], q[k + 1], at), at])
	# Ends that stop just short of another road.
	for n: int in lines.size():
		var line: PackedVector2Array = lines[n][1]
		for end: int in [0, line.size() - 1]:
			var at: Vector2 = line[end]
			var best: Array = []
			var least: float = TRAIL_REACH if lines[n][0] == &"trail" else REACH
			_each_cell(Rect2(at, Vector2.ZERO).grow(least), func(cell: Vector2i) -> void:
				for one: int in cells.get(cell, PackedInt32Array()):
					if one >> 16 == n:
						continue
					var q: PackedVector2Array = lines[one >> 16][1]
					var k: int = one & 0xFFFF
					var near: Vector2 = Geometry2D.get_closest_point_to_segment(at, q[k], q[k + 1])
					# best and least are kept in the array, for a lambda has its own copies of the others.
					if near.distance_to(at) < (least if best.is_empty() else float(best[2])) and not _over(lines[one >> 16], near):
						best.assign([one, near, near.distance_to(at)]))
			if best.is_empty():
				continue
			var other: int = int(best[0]) >> 16
			var k: int = int(best[0]) & 0xFFFF
			var q: PackedVector2Array = lines[other][1]
			cuts[other].append([k + _share(q[k], q[k + 1], best[1]), best[1]])
			cuts[n].append([-0.5 if end == 0 else line.size() - 0.5, best[1]])
	var result: Array = []
	for n: int in lines.size():
		var line: PackedVector2Array = lines[n][1]
		var places: Array = cuts[n]
		places.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		var piece := PackedVector2Array()
		var next: int = 0
		for place: Array in places:
			while next < line.size() and next <= float(place[0]):
				_put(piece, line[next])
				next += 1
			_put(piece, place[1])
			if piece.size() > 1 and _length(piece) > SAME:
				result.append([lines[n][0], piece] + (lines[n] as Array).slice(2))
				piece = PackedVector2Array([place[1]])
		while next < line.size():
			_put(piece, line[next])
			next += 1
		if piece.size() > 1 and _length(piece) > SAME:
			result.append([lines[n][0], piece] + (lines[n] as Array).slice(2))
	return result


static func _share(a: Vector2, b: Vector2, at: Vector2) -> float:
	return clampf(a.distance_to(at) / maxf(a.distance_to(b), 0.001), 0.0, 1.0)


static func _each_cell(box: Rect2, told: Callable) -> void:
	var low := Vector2i((box.position / GRID).floor())
	var high := Vector2i((box.end / GRID).floor())
	for x: int in range(low.x, high.x + 1):
		for y: int in range(low.y, high.y + 1):
			told.call(Vector2i(x, y))
