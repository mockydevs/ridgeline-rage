class_name CountryTown
extends Node3D
## The people of a place in the country that has houses: stalls in a row beside the highway where a
## village stands along it, those who sell and buy there, and those who walk along the verges and lanes.
## Answers the questions that TownLife and Passers ask of a town's map and yards.

const NEAR_ROAD: float = 110.0 ## m from the highway within which a house counts for a village along it
const VILLAGE: int = 5 ## houses, at least
const APART: float = 330.0 ## m between two markets
const STALLS := Vector2i(3, 7) ## to a market, fewest and most
const SPACE: float = 3.3 ## m from one stall to the next
const BACK: float = 4.6 ## m from the edge of the tarmac to the middle of a stall
const MARKETS: int = 10 ## to every 4 km
const LEVEL: float = 0.55 ## m of fall under a stall that is still level enough
const TRODDEN: float = 48.0 ## m round a market where the path beside the road is bare earth
const HERDED: Array[String] = ["cow", "goat"]
const CELL: float = 32.0
const LANE_HOUSES: int = 6 ## round a lane, for people to walk there
const ROOM: float = 15.0 ## m of path for each who walks
const SELLERS: int = 10 ## and buyers, at a time
const SHARE: float = 0.34 ## of the most people there may be in a town by the lake
const WALKED: Array[StringName] = [&"trunk", &"secondary", &"tertiary", &"unclassified", &"residential", &"service", &"track"]

var id: StringName = &""
var stalls: Array[Transform3D] = []
var posts: Array[Dictionary] = [] ## see TownLife
var ways: Array[PackedVector3Array] = [] ## see Passers
var markets: PackedVector2Array = []
var herders: int = 0
var power: PowerLines
var life: TownLife
var passers: Passers

var _map: RegionMap
var _height: Callable # of the ground, for any core
var _solid: Dictionary = {} # Vector2i, cells of CELL -> Array of the houses that reach into them
var _roads: Dictionary = {} # Vector2i -> Array of [a, b, half its width]
var _highway_half: float = RoadsidePlaces.ROAD_HALF[&"trunk"] ## m, of the highway that the markets are looked for along
var _homes: Dictionary = {} # Vector2i -> Array of RegionHouses.House
var _taken: PackedVector3Array = [] # x, z, radius: taxi stages and trails
var _ponds: Dictionary = {} # Vector2i -> Array of [box, ring, level]
var _yards: Dictionary = {} # Vector2i -> Array of Transform3D, the stalls about there
var _random := RandomNumberGenerator.new()


## The people of a map, or null where nobody lives. traffic: whose stages are left free, or null.
static func put_on(map: RideMap, traffic: Traffic) -> CountryTown:
	if map.node is CityMap:
		return CityCrowd.put_on_city(map.node as CityMap) if (map.node as CityMap).is_big() else null
	var region := map.node as RegionMap
	if region == null:
		return null
	var houses := region.get_node_or_null(^"Houses") as RegionHouses
	if houses == null:
		return null
	var town: CountryTown = region.take_town()
	if town == null:
		town = CountryTown.new()
		town.plan(region, houses.houses, traffic.stages if traffic != null else [], region.trail().get_baked_points())
	town.name = "Town"
	region.add_child(town)
	town.people()
	return town


## Begins to read what the people and stalls are made of.
static func warm() -> void:
	MarketStall.warm()
	for n: int in SELLERS:
		Person.ask(TownLife.LOOKS[n % TownLife.LOOKS.size()])


## Where all is to be. Reads the map, and may be done on another core.
func plan(map: RegionMap, houses: Array[RegionHouses.House], stages: Array, trail: PackedVector3Array) -> void:
	_map = map
	_height = map.ground()
	id = map.id
	_random.seed = hash(id)
	for house: RegionHouses.House in houses:
		(_homes.get_or_add(_cell(house.at), []) as Array).append(house)
		var reach := Vector2.ONE * (Vector2(house.long, house.deep).length() * 0.5 + 1.5)
		var low: Vector2i = _cell(house.at - reach)
		var high: Vector2i = _cell(house.at + reach)
		for x: int in range(low.x, high.x + 1):
			for y: int in range(low.y, high.y + 1):
				(_solid.get_or_add(Vector2i(x, y), []) as Array).append(house)
	for road: Dictionary in map.roads():
		var half: float = RoadNet.half_of(road, RoadsidePlaces.ROAD_HALF.get(StringName(road["kind"]), 2.0))
		var points: Array = road["points"]
		for n: int in points.size() - 1:
			var a := Vector2(points[n][0], points[n][1])
			var b := Vector2(points[n + 1][0], points[n + 1][1])
			var box: Rect2 = Rect2(a, Vector2.ZERO).expand(b).grow(maxf(8.0, half + 4.0))
			for x: int in range(floori(box.position.x / CELL), floori(box.end.x / CELL) + 1):
				for y: int in range(floori(box.position.y / CELL), floori(box.end.y / CELL) + 1):
					(_roads.get_or_add(Vector2i(x, y), []) as Array).append([a, b, half])
	for pond: Dictionary in map.ponds():
		var ring := PackedVector2Array(pond["ring"])
		var box := Rect2(ring[0], Vector2.ZERO)
		for at: Vector2 in ring:
			box = box.expand(at)
		var wet: Array = [box, ring, float(pond["level"])]
		for x: int in range(floori(box.position.x / CELL), floori(box.end.x / CELL) + 1):
			for y: int in range(floori(box.position.y / CELL), floori(box.end.y / CELL) + 1):
				(_ponds.get_or_add(Vector2i(x, y), []) as Array).append(wet)
	for stage: Dictionary in stages:
		var at: Vector3 = (stage["frame"] as Transform3D).origin
		_taken.append(Vector3(at.x, at.z, 11.0))
	for n: int in range(0, trail.size(), 6):
		_taken.append(Vector3(trail[n].x, trail[n].z, 6.0))
	for road: Dictionary in map.roads():
		if road["kind"] == "trunk" and markets.size() < _most_markets():
			_highway_half = RoadNet.half_of(road, float(RoadsidePlaces.ROAD_HALF[&"trunk"]))
			_markets_along(RoadNet.centre_line(road["points"]), road.get("one", false))
	for herd: Dictionary in map.wild():
		if herd["kind"] in HERDED:
			_herder(Vector2(herd["at"][0], herd["at"][1]), float(herd["roam"]))
	for road: Dictionary in map.roads():
		if StringName(road["kind"]) in WALKED:
			_paths_along(road)
	power = PowerLines.plan(self, map.roads())
	add_child(power)


## Puts up the stalls and lets the people come.
func people() -> void:
	if not stalls.is_empty():
		_show_stalls()
	life = TownLife.new()
	add_child(life)
	life.most = SELLERS
	life.setup(self, posts)
	Person.settle()
	passers = Passers.new()
	add_child(passers)
	passers.room = ROOM
	passers.setup_along(self, self, ways)
	passers.share = SHARE
	passers.around = life.around


## Everybody within sight of there, at once: for whoever has just come.
func gather(at: Vector3) -> void:
	at.y = height_at(at) + 1.0
	life.gather(at, true)
	passers.gather(at, true)


static func _cell(at: Vector2) -> Vector2i:
	return Vector2i((at / CELL).floor())


## Those whose middle is no further from there.
func houses_near(at: Vector2, reach: float) -> Array:
	var found: Array = []
	var span: int = ceili(reach / CELL)
	var home: Vector2i = _cell(at)
	for x: int in range(-span, span + 1):
		for y: int in range(-span, span + 1):
			for house: RegionHouses.House in _homes.get(home + Vector2i(x, y), []):
				if house.at.distance_to(at) < reach:
					found.append(house)
	return found


func _most_markets() -> int:
	return MARKETS * maxi(roundi(_map.extent().y / 4096.0), 1)


## Rows of stalls where houses stand along this highway, on the side with more of them.
func _markets_along(line: PackedVector2Array, one_way: bool) -> void:
	var step: int = maxi(roundi(20.0 / RoadNet.STEP), 1)
	for n: int in range(step, line.size() - step, step):
		if markets.size() >= _most_markets():
			return
		var at: Vector2 = line[n]
		if absf(at.x) > _map.extent().x * 0.5 - 88.0 or absf(at.y) > _map.extent().y * 0.5 - 88.0:
			continue
		if Array(markets).any(func(other: Vector2) -> bool: return other.distance_to(at) < APART):
			continue
		var near: Array = houses_near(at, NEAR_ROAD)
		if near.size() < VILLAGE:
			continue
		var along: Vector2 = (line[n + 1] - line[n - 1]).normalized()
		var left := Vector2(along.y, -along.x)
		var on_left: int = near.filter(func(house: RegionHouses.House) -> bool: return (house.at - at).dot(left) > 0.0).size()
		var side: Vector2 = left if on_left * 2 >= near.size() else -left
		for way: Vector2 in [left] if one_way else [side, -side]:
			if _row(line, n, way, clampi(near.size() / 2, STALLS.x, STALLS.y)):
				markets.append(at)
				break


## One market: its stalls side by side, looking at the road. False if there is no room for the fewest.
func _row(line: PackedVector2Array, from: int, side: Vector2, wanted: int) -> bool:
	var found: Array[Transform3D] = []
	var stride: int = roundi(SPACE / RoadNet.STEP)
	for k: int in wanted + 3:
		var n: int = from + (k - wanted / 2) * maxi(stride, 2)
		if n < 1 or n > line.size() - 2 or found.size() >= wanted:
			continue
		var along: Vector2 = (line[n + 1] - line[n - 1]).normalized()
		var out := Vector2(along.y, -along.x)
		if out.dot(side) < 0.0:
			out = -out
		var at: Vector2 = line[n] + out * (_highway_half + BACK + _random.randf_range(-0.25, 0.35))
		var seat: float = _seat(at, along, out)
		if not is_nan(seat):
			found.append(Transform3D(Basis.looking_at(Vector3(-out.x, 0.0, -out.y).rotated(Vector3.UP, _random.randf_range(-0.07, 0.07))), Vector3(at.x, seat, at.y)))
	if found.size() < STALLS.x:
		return false
	for stands: Transform3D in found:
		stalls.append(stands)
		var middle := Vector2(stands.origin.x, stands.origin.z)
		var low: Vector2i = _cell(middle - Vector2.ONE * 3.0)
		var high: Vector2i = _cell(middle + Vector2.ONE * 3.0)
		for x: int in range(low.x, high.x + 1):
			for y: int in range(low.y, high.y + 1):
				(_yards.get_or_add(Vector2i(x, y), []) as Array).append(stands)
		var face: Vector3 = -stands.basis.z
		posts.append({"at": _on_ground(stands * MarketStall.SELLER), "face": face, "talks": true, "stall": stalls.size() - 1, "table": stands})
		if _random.randf() < 0.6:
			posts.append({"at": _on_ground(stands * MarketStall.BUYER), "face": -face, "talks": true, "buys": stalls.size() - 1, "table": stands})
	return true


## Somebody who looks after the cattle there, at the edge of where they graze.
func _herder(middle: Vector2, roam: float) -> void:
	for n: int in 16:
		var out: Vector2 = Vector2.from_angle(n * TAU / 16.0 + _random.randf()) * (roam * 0.55)
		var at: Vector2 = middle + out
		if _is_open(at, 2.0, false):
			posts.append({"at": _on_ground(Vector3(at.x, 0.0, at.y)), "face": Vector3(-out.x, 0.0, -out.y).normalized(), "talks": false})
			herders += 1
			return


## The height a stall stands at there, or NAN where it cannot.
func _seat(at: Vector2, along: Vector2, out: Vector2) -> float:
	var low: float = INF
	var high: float = -INF
	for x: float in [-1.3, 0.0, 1.3]:
		for z: float in [-1.0, 1.0]:
			var corner: Vector2 = at + along * x + out * z
			if not _is_open(corner, 0.9, false):
				return NAN
			var y: float = ground_at(corner)
			low = minf(low, y)
			high = maxf(high, y)
	return (low + high) * 0.5 if high - low < LEVEL else NAN


func _show_stalls() -> void:
	MarketStall.warm()
	var bare: PackedVector3Array = []
	for n: int in stalls.size():
		var stall: StaticBody3D = MarketStall.make(MarketStall.sells(n), (n * 3 + n / 4) % MarketStall.CLOTHS.size())
		add_child(stall)
		stall.transform = stalls[n]
		# Trodden earth, from behind the seller to the road.
		for z: float in [1.2, -1.6, -3.6]:
			var at: Vector3 = stalls[n] * Vector3(0.0, 0.0, z)
			bare.append(Vector3(at.x, at.z, 2.3))
	# And the path that everybody takes to it.
	for way: PackedVector3Array in ways:
		for n: int in range(0, way.size(), 1):
			var flat := Vector2(way[n].x, way[n].z)
			if road_clearance(way[n]) < 2.2 and Array(markets).any(func(market: Vector2) -> bool: return market.distance_to(flat) < TRODDEN):
				bare.append(Vector3(flat.x, flat.y, 1.25))
	_map.clear_ground(bare)


## Where people walk along a road: both verges of a highway in a village, the side of a lane between houses.
func _paths_along(road: Dictionary) -> void:
	var big: bool = road["kind"] == "trunk"
	# Far from the houses nobody walks, and most lanes are far from any.
	if not big and not (road["points"] as Array).any(func(p: Array) -> bool: return houses_near(Vector2(p[0], p[1]), 80.0).size() >= LANE_HOUSES / 2):
		return
	var line: PackedVector2Array = RoadNet.centre_line(road["points"])
	var edge: Vector2 = _map.extent() * 0.5 - Vector2.ONE * 48.0
	var out: float = RoadNet.half_of(road, float(RoadsidePlaces.ROAD_HALF.get(StringName(road["kind"]), 2.0))) + (1.9 if big else 0.7)
	# Between the two ways of a highway nobody walks.
	for side: float in [1.0] if road.get("one", false) else [1.0, -1.0]:
		var way := PackedVector3Array()
		var lived: bool = false
		for n: int in range(1, line.size() - 1):
			var ahead: Vector2 = (line[n + 1] - line[n - 1]).normalized()
			var flat: Vector2 = line[n] + ahead.orthogonal() * side * out
			if n % 12 == 1:
				lived = houses_near(flat, 80.0).size() >= (3 if big else LANE_HOUSES)
			if lived and absf(flat.x) < edge.x and absf(flat.y) < edge.y and _is_open(flat, 0.45, true):
				way.append(_on_ground(Vector3(flat.x, 0.0, flat.y)))
				continue
			_keep(way)
			way = PackedVector3Array()
		_keep(way)


func _keep(way: PackedVector3Array) -> void:
	if way.size() * RoadNet.STEP > 24.0:
		ways.append(way)


func _on_ground(at: Vector3) -> Vector3:
	return Vector3(at.x, _height.call(at), at.z)


# What the people ask.

func height_at(at: Vector3) -> float:
	return _map.height_at(at)


func ground_at(at: Vector2) -> float:
	return _on_ground(Vector3(at.x, 0.0, at.y)).y


func water_depth(at: Vector3) -> float:
	var flat := Vector2(at.x, at.z)
	for pond: Array in _ponds.get(_cell(flat), []):
		if (pond[0] as Rect2).has_point(flat):
			var deep: float = float(pond[2]) - float(_height.call(at))
			if deep > 0.0 and Geometry2D.is_point_in_polygon(flat, pond[1]):
				return deep
	return 0.0


## Metres from the nearest road, 8 at most; negative on one.
func road_clearance(local: Vector3) -> float:
	var flat := Vector2(local.x, local.z)
	var least: float = 8.0
	for piece: Array in _roads.get(_cell(flat), []):
		least = minf(least, Geometry2D.get_closest_point_to_segment(flat, piece[0], piece[1]).distance_to(flat) - float(piece[2]))
	return least


func street_clearance(local: Vector3) -> float:
	return road_clearance(local)


func _on_pier(_local: Vector3) -> bool:
	return false


## The number of the house there, or -1.
func house_at(at: Vector2, margin: float = 0.2) -> int:
	for house: RegionHouses.House in _solid.get(_cell(at), []):
		var rel: Vector2 = at - house.at
		if absf(rel.dot(house.along)) < house.long * 0.5 + margin and absf(rel.dot(house.out)) < house.deep * 0.5 + margin:
			return house.number
	return -1


## Whether something may be put up there, so far from all that stands.
func is_free(at: Vector2, margin: float) -> bool:
	return _is_open(at, margin, false)


func _in_yard(at: Vector2) -> bool:
	for stands: Transform3D in _yards.get(_cell(at), []):
		if absf(stands.origin.x - at.x) < 3.0 and absf(stands.origin.z - at.y) < 3.0:
			var rel: Vector3 = stands.affine_inverse() * Vector3(at.x, stands.origin.y, at.y)
			if absf(rel.x) < 1.5 and absf(rel.z) < 1.2:
				return true
	return false


## walks: only for somebody who comes past, so that taxi stages and trails may be there.
func _is_open(at: Vector2, margin: float, walks: bool, _own: int = -1) -> bool:
	if house_at(at, margin + 0.3) >= 0 or _in_yard(at) or road_clearance(Vector3(at.x, 0.0, at.y)) < margin:
		return false
	if not walks:
		for one: Vector3 in _taken:
			if Vector2(one.x, one.y).distance_squared_to(at) < one.z * one.z:
				return false
	return water_depth(Vector3(at.x, 0.0, at.y)) <= 0.0
