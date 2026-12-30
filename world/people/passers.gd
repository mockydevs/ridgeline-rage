class_name Passers
extends Node3D
## The people on a town's pavements: they walk along the streets, alone or in pairs, stop for a chat and
## go on. There are many, so those further off are only pictures of a walk (see WalkShape), one drawing
## for all who wear the same. Whoever comes close to the viewer becomes a Person of flesh and blood, who
## looks, goes out of the way and takes fright, and a picture again further off.

signal hits_back(damage: float, from: Vector3)
signal offended(at: Vector3, seen_by: int, down: bool)
signal killed(at: Vector3, seen_by: int)

const MOST: int = 300
const ROOM: float = 4.0 ## m of pavement for each of them, at least
const CROWD: float = 2.2 ## m of one pavement for each on it, at least
const PIER_ROOM: float = 7.5 ## m, the same on a pier
const NEAR: float = 115.0 ## m within which they are
const GONE: float = 140.0
const UNSEEN: float = 70.0 ## m nearer than which nobody appears before the viewer's eyes
const BEHIND: float = 25.0 ## m nearer than which nobody appears at all
const REAL: float = 13.0 ## m at which somebody becomes a Person
const UNREAL: float = 5.0 ## m further off at which they are one no longer
const ENOUGH: int = 18 ## Persons at a time, or in a crowd only those nearer by become one
const NEARBY: float = 5.5 ## m within which everybody does, however many
const CLOSE: float = 8.0 ## m at which the second one in the same clothes does too
const PLAIN: float = 42.0 ## m from which they are drawn with a quarter of the corners
const STEP: float = 2.0 ## m between the points of a way
const LEAST: float = 16.0 ## m, of a way worth walking
const APART: float = 0.34 ## m left of the middle of the pavement that everybody keeps
const CELL: float = 48.0
const QUIET: float = 0.16 ## how many walk where there is no pavement, against one with
const LEFT: float = 70.0 ## m from which whoever lies there or bleeds is seen no more
const SHUNS: float = 9.0 ## m from a fight at which whoever comes towards it turns back
const SHUNS_FOR: float = 6.0 ## s after the last blow
const AGAIN: float = 0.5 ## s after which a fight that goes on frightens those beside it again
const TALKS: float = 0.13 ## how many who come are a few who stand and talk
const TALKS_FOR := Vector2(25.0, 140.0) ## s
const PIER_TALKS: float = 0.5 ## the same on a pier, where people wait
const PORTERS: float = 0.45 ## how many of those who walk on a pier carry something
const LANES: Array[float] = [-6.2, -3.3, 3.3, 6.2] ## m from the middle of a pier: where they walk along it
const HUDDLE: float = 0.74 ## m from their middle
const COMES_FROM: float = 45.0 ## m from which people come to look at an accident
const FILMS: float = 0.5 ## how many of them film it
const ELBOWS: float = 1.5 ## m that two who fight the same one keep between them
const TURNS: int = 3 ## frames between two steps of those far off
const LOOKS: Array[String] = ["woman4_c", "man4", "woman2", "man3_c", "woman_b", "man2_b", "woman3_c", "man6_c", "woman2_b", "man7_b", "woman4", "man_b", "woman5_b", "man5",
	"man_c", "woman6_c", "man3_b", "woman5", "man2_c", "woman7_b", "man6_b", "man4_c", "woman3", "man7"]

## One of them.
class Passer:
	var way: int
	var along: float ## m from its beginning
	var ahead: float ## 1, or -1 the other way
	var pace: float ## m/s
	var aside: float ## m left of the middle
	var look: int
	var phase: float
	var stride: float
	var tall: float ## against the figure they are drawn after
	var who: int ## a number of their own: how they hold themselves and walk, see PersonMotion.starts
	var rests: float = 0.0 ## s they still stand
	var until: float ## s of walking before they do
	var real: int = -1 ## which of _pool they are now
	var late: float = 0.0
	var plain: bool = false
	var hidden: bool = false ## nobody could see them at their last turn
	var off := Vector3.ZERO ## m from where the way has them
	var face: float = INF
	var at := Vector3.ZERO
	var stands := Vector3.INF ## where they talk with others, off the way
	var turned: float = 0.0 ## the way they face there
	var goes: bool = false ## they are still on the way to it
	var looks: bool = false ## at an accident
	var films: bool = false
	var chat: Chat ## with whom they stand there
	var kind: StringName = &"" ## what they carry: CarryHands.SACK or BASIN
	var carries: Node3D


var ways: Array[PackedVector3Array] = [] ## the middle of each pavement, with the height of the ground
var walkers: Array[Passer] = []
var _tables: EatingPlace ## whose people count among those there may be at a time
var share: float = 1.0 ## of MOST; fewer at night
var around: Commotion ## what the real ones mind
var player: Walker
var own: ParkedRide ## the player's bike or car, as TownLife.own
var room: float = ROOM ## m of way for each of them, at least
var _map: Node3D # a CityMap or a CountryTown
var _yards: Node3D # its TownYards, or the same CountryTown
var _pier_from: int = 0 # the ways from here on are on a pier
var _goods: PierGoods
var _hands: Dictionary = {} # slot -> CarryHands
var _stands: Dictionary = {} # slot -> StandHands
var _films: Dictionary = {} # look -> FilmHands
var _trouble := Vector3.INF # where there is a fight, as they see it on their map
var _troubled: float = 0.0 # s it still keeps them away
var _again: float = 0.0
var _brawls: Dictionary = {} # look -> Brawler, of whoever hits back
var _cells: Dictionary = {} # Vector2i -> Array of [way, point]
var _busy: PackedFloat32Array = [] # for each way
var _frame: int = 0
var _reach: float = REAL # m at which somebody becomes a Person just now
var _ends: Dictionary = {} # Vector2i -> Array of [way, whether its end]
var _drawn: Array[Array] = [] # for each look: [MultiMesh close by, its node, MultiMesh far off, its node]
var _pool: Array[Person] = [] # one for each look, then a second one for each; made when first wanted
var _reactions: Array[Reaction] = []
var _dressed: Array[bool] = []
var _kept: Dictionary = {} # path -> what was read from there, so that it stays
var _all_dressed: bool = false
var _used: Array[int] = [] # the walker who is that Person, or -1
var _random := RandomNumberGenerator.new()
var _next: float = 0.0


## lots: where kiosks, poles and heaps stand, or null.
func setup(map: CityMap, yards: TownYards) -> void:
	_map = map
	_yards = yards
	_random.seed = 90210
	var things: Dictionary = _things(map, yards)
	for street: Dictionary in map.streets():
		if not bool(street["bridge"]) and String(street["kind"]) != "trunk":
			for side: float in [1.0, -1.0]:
				_walkway(street, side, yards, things)
	_pier_from = ways.size()
	_goods = map.get_node_or_null(^"PierGoods") as PierGoods
	_tables = map.get_node_or_null(^"EatingPlace") as EatingPlace
	for ring: PackedVector2Array in map._piers:
		_along_pier(ring)
	_get_drawn()


## The same for people who walk along lines that are there already. yards: says where one may stand.
func setup_along(map: Node3D, yards: Node3D, lines: Array[PackedVector3Array]) -> void:
	_map = map
	_yards = yards
	_random.seed = 90210
	for line: PackedVector3Array in lines:
		_keep(line, true)
	_pier_from = ways.size()
	_get_drawn()


func _get_drawn() -> void:
	for slot: int in LOOKS.size() * 2:
		_pool.append(null)
		_reactions.append(null)
		_used.append(-1)
	for look: int in LOOKS.size():
		var pair: Array = []
		for close: bool in [true, false]:
			var many := MultiMesh.new()
			many.transform_format = MultiMesh.TRANSFORM_3D
			many.use_custom_data = true
			many.instance_count = MOST
			many.visible_instance_count = 0
			var shown := MultiMeshInstance3D.new()
			shown.multimesh = many
			shown.visible = false
			shown.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			shown.custom_aabb = AABB(Vector3.ONE * -4000.0, Vector3.ONE * 8000.0)
			if not close:
				shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(shown)
			pair.append(many)
			pair.append(shown)
		_drawn.append(pair)
		_dressed.append(false)
		for path: String in WalkShape.of(LOOKS[look]).pictures[LOOKS[look]]:
			ResourceLoader.load_threaded_request(path)


## Gives one look its clothes once they are read from the disk. wait: all of them, now.
func dress(wait: bool = false) -> void:
	for look: int in LOOKS.size():
		if _dressed[look]:
			continue
		var paths: PackedStringArray = WalkShape.of(LOOKS[look]).pictures[LOOKS[look]]
		if not wait:
			for path: String in paths:
				if not _kept.has(path) and ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
					return
		for path: String in paths:
			if not _kept.has(path):
				_kept[path] = ResourceLoader.load_threaded_get(path)
		for close: bool in [true, false]:
			(_drawn[look][0 if close else 2] as MultiMesh).mesh = WalkShape.of(LOOKS[look]).dressed(LOOKS[look], close)
		_dressed[look] = true
		if not wait:
			return


## What stands on a pavement: masts and poles, by cells of 8 m.
static func _things(map: CityMap, yards: TownYards) -> Dictionary:
	var found: Dictionary = {}
	var at: PackedVector2Array = []
	var lights := map.get_node_or_null(^"StreetLights") as StreetLights
	if lights != null:
		for place: Transform3D in lights.places:
			at.append(Vector2(place.origin.x, place.origin.z))
	var lots := yards.get_node_or_null(^"Lots") as TownLots
	if lots != null:
		for foot: Vector3 in lots.poles:
			at.append(Vector2(foot.x, foot.z))
	for spot: Vector2 in at:
		var key := Vector2i((spot / 8.0).floor())
		if not found.has(key):
			found[key] = PackedVector2Array()
		found[key].append(spot)
	return found


## The pavement on one side of a street, or the verge where it has none, in pieces without a gap.
func _walkway(street: Dictionary, side: float, yards: TownYards, things: Dictionary) -> void:
	var walk: float = street["walk"]
	var out: float = float(street["width"]) * 0.5 + (walk * 0.5 if walk > 0.5 else 1.25)
	var way := PackedVector3Array()
	for point: Array in TownLots.along(street, STEP, STEP * 0.5):
		var flat: Vector2 = point[0] + (point[1] as Vector2).orthogonal() * side * out
		var here := Vector3(flat.x, 0.0, flat.y)
		var free: bool = _map.road_clearance(here) > 0.45 and _map.ground_at(flat) > 0.4 and not yards._in_yard(flat)
		if free and _map.water_depth(_map.global_transform * here) > 0.0:
			free = false
		if free:
			for x: int in [-1, 0, 1]:
				for z: int in [-1, 0, 1]:
					for thing: Vector2 in things.get(Vector2i((flat / 8.0).floor()) + Vector2i(x, z), PackedVector2Array()):
						# Whoever comes past goes round a mast; only one in the middle ends the way.
						free = free and thing.distance_squared_to(flat) > 0.09
		if free and not yards.is_free(flat, 0.0, -1, true) and _map.street_clearance(here) > 0.0:
			free = false
		if free:
			here.y = _map.to_local(Vector3(0.0, _map.height_at(_map.global_transform * here), 0.0)).y
			if way.is_empty() or way[-1].distance_to(here) < STEP * 1.8:
				way.append(here)
				continue
		_keep(way, walk > 0.5)
		way = PackedVector3Array()
		if free:
			way.append(here)
	_keep(way, walk > 0.5)


## Lanes along a pier, round what stands there.
func _along_pier(ring: PackedVector2Array) -> void:
	var along := Vector2.ZERO
	for n: int in ring.size():
		var edge: Vector2 = ring[(n + 1) % ring.size()] - ring[n]
		if edge.length() > along.length():
			along = edge
	along = along.normalized()
	var middle := Vector2.ZERO
	for corner: Vector2 in ring:
		middle += corner / ring.size()
	var half: float = 0.0
	for corner: Vector2 in ring:
		half = maxf(half, absf((corner - middle).dot(along)))
	for lane: float in LANES:
		var way := PackedVector3Array()
		var aside_now: float = 0.0
		for n: int in int(half * 2.0 / STEP):
			var here := Vector3.INF
			# Round what stands in the way, but never far aside in one step.
			for aside: float in [aside_now, aside_now - 0.7, aside_now + 0.7, aside_now - 1.3, aside_now + 1.3]:
				var flat: Vector2 = middle + along * (n * STEP - half + 1.0) + along.orthogonal() * (lane + aside)
				if absf(aside) < 2.4 and _pier_room(Vector3(flat.x, 0.0, flat.y), 0.4):
					here = Vector3(flat.x, 0.0, flat.y)
					aside_now = move_toward(aside, 0.0, 0.35)
					break
			if here != Vector3.INF:
				here.y = _map.to_local(Vector3(0.0, _map.height_at(_map.to_global(here)), 0.0)).y
				way.append(here)
				continue
			_keep(way, true)
			way = PackedVector3Array()
		_keep(way, true)


## Dry on every side, and nothing stands there.
func _pier_room(at: Vector3, margin: float) -> bool:
	for step: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		if _map.water_depth(_map.to_global(at + step * (margin + 0.6))) > 0.0:
			return false
	if _goods != null and not _goods.is_free(at, margin) or EatingPlace.takes(_map.id, _map.to_global(at), margin):
		return false
	if not _map._on_pier(at):
		return _yards._is_open(Vector2(at.x, at.z), margin * 0.5, true)
	for stall: Transform3D in _yards.stalls:
		if Vector2(stall.origin.x - at.x, stall.origin.z - at.z).length() < 1.9 + margin:
			return false
	return true


func _keep(way: PackedVector3Array, paved: bool) -> void:
	if way.size() * STEP < LEAST:
		return
	var number: int = ways.size()
	ways.append(way)
	_busy.append(1.0 if paved else QUIET)
	for n: int in way.size():
		var key := _cell(way[n])
		if not _cells.has(key):
			_cells[key] = []
		(_cells[key] as Array).append([number, n])
	for last: bool in [false, true]:
		var key := _cell(way[-1] if last else way[0])
		if not _ends.has(key):
			_ends[key] = []
		(_ends[key] as Array).append([number, last])


static func _cell(at: Vector3) -> Vector2i:
	return Vector2i(floori(at.x / CELL), floori(at.z / CELL))


## Fills the streets round here. at_once: also before the viewer's eyes, for whoever has just come.
func gather(eye: Vector3, at_once: bool = false) -> void:
	var here: Vector3 = _map.to_local(eye)
	for n: int in range(walkers.size() - 1, -1, -1):
		var away: float = walkers[n].at.distance_to(here)
		if walkers[n].real < 0 and away > GONE or away > LEFT and _is_hurt(walkers[n]):
			_forget(n)
	var wanted: int = int(MOST * share)
	if walkers.size() >= wanted:
		return
	var places: Array = []
	var middle: Vector2i = _cell(here)
	var reach: int = ceili(NEAR / CELL)
	for x: int in range(-reach, reach + 1):
		for z: int in range(-reach, reach + 1):
			places.append_array(_cells.get(middle + Vector2i(x, z), []))
	if places.is_empty():
		return
	wanted = mini(wanted, int(places.size() * STEP / room))
	var on: PackedInt32Array = []
	on.resize(ways.size())
	for walker: Passer in walkers:
		on[walker.way] += 1
	var camera: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	for attempt: int in 60 if not at_once else 2500:
		if walkers.size() >= wanted:
			return
		var place: Array = places[_random.randi() % places.size()]
		# No more on one pavement than have room there, though all others round here are empty.
		if _random.randf() > _busy[place[0]] or on[place[0]] * (CROWD if place[0] < _pier_from else PIER_ROOM) > ways[place[0]].size() * STEP:
			continue
		var at: Vector3 = ways[place[0]][place[1]]
		var away: float = at.distance_to(here)
		if away > NEAR or not at_once and (away < BEHIND or away < UNSEEN and camera != null and camera.is_position_in_frustum(_map.to_global(at + Vector3.UP))):
			continue
		var pier: bool = place[0] >= _pier_from
		on[place[0]] += 1
		if _random.randf() < (PIER_TALKS if pier else TALKS) and _huddle(place[0], place[1], wanted - walkers.size()):
			continue
		var pace: float = _random.randf_range(1.0, 1.5)
		var ahead: float = 1.0 if _random.randf() < 0.5 else -1.0
		_add(place[0], place[1] * STEP, ahead, pace, APART)
		if pier and _random.randf() < PORTERS:
			_load_up(walkers[-1])
			continue
		if _random.randf() < 0.32 and walkers.size() < wanted:
			_add(place[0], place[1] * STEP + _random.randf_range(-0.15, 0.15), ahead, pace, APART - 0.62)


## Two to four who stand beside the pavement and talk, turned to one another.
func _huddle(way: int, point: int, most: int) -> bool:
	var line: PackedVector3Array = ways[way]
	if point + 1 >= line.size() or most < 2:
		return false
	var run: Vector3 = (line[point + 1] - line[point]).normalized()
	var out := Vector3(run.z, 0.0, -run.x)
	if _map.road_clearance(line[point] - out) > _map.road_clearance(line[point] + out):
		out = -out
	var middle: Vector3 = line[point] + out * 1.35
	for other: Passer in walkers:
		if other.stands != Vector3.INF and other.at.distance_squared_to(middle) < 16.0:
			return false
	if way >= _pier_from:
		if _random.randf() < 0.5:
			middle = line[point] - out * 1.35
		if not _pier_room(middle, 1.1) or not Landings.may_stand(_map.id, middle, HUDDLE + 0.4):
			return false
	elif _map.road_clearance(middle) < 1.1 or not _yards._is_open(Vector2(middle.x, middle.z), 0.15, true):
		return false
	middle.y = _map.to_local(Vector3(0.0, _map.height_at(_map.to_global(middle)), 0.0)).y
	var count: int = mini(_random.randi_range(2, 4), most)
	var first: float = _random.randf() * TAU
	var ends: float = _random.randf_range(TALKS_FOR.x, TALKS_FOR.y)
	var chat := Chat.new(_random.randi() % 100000)
	for n: int in count:
		_add(way, point * STEP, 1.0 if _random.randf() < 0.5 else -1.0, _random.randf_range(1.0, 1.4), APART)
		var walker: Passer = walkers[-1]
		var from: Vector3 = Vector3.BACK.rotated(Vector3.UP, first + TAU * n / count + _random.randf_range(-0.2, 0.2))
		walker.rests = ends + _random.randf() * 4.0
		walker.stands = middle + from * HUDDLE * _random.randf_range(0.95, 1.2)
		walker.turned = atan2(from.x, from.z)
		walker.face = walker.turned
		walker.chat = chat
		_place(walker, 0.0)
	return true


var _met: int = 0 ## how many people there have been


func _add(way: int, along: float, ahead: float, pace: float, aside: float) -> void:
	var counts: PackedInt32Array = []
	counts.resize(LOOKS.size())
	var here: Vector3 = ways[way][clampi(int(along / STEP), 0, ways[way].size() - 1)]
	for walker: Passer in walkers:
		var gap: float = walker.at.distance_squared_to(here)
		counts[walker.look] += 1 if gap > 400.0 else (12 if gap > 80.0 else 60)
	# Whoever is seen least, or nearly: no two alike side by side.
	var look: int = _random.randi() % LOOKS.size()
	for n: int in 9:
		var other: int = _random.randi() % LOOKS.size()
		if counts[other] < counts[look]:
			look = other
	var walker := Passer.new()
	walker.way = way
	walker.along = clampf(along, 0.0, (ways[way].size() - 1) * STEP)
	walker.ahead = ahead
	walker.pace = pace
	walker.aside = aside
	walker.look = look
	walker.phase = _random.randf()
	walker.until = _random.randf_range(20.0, 90.0)
	walker.tall = _random.randf_range(0.95, 1.04)
	_met += 1
	walker.who = _met
	walker.stride = WalkShape.of(LOOKS[look]).stride * walker.tall
	walkers.append(walker)
	_place(walker, 0.0)


## A sack on a man's shoulder, a basin on a woman's head: they walk without a rest.
func _load_up(walker: Passer) -> void:
	walker.kind = CarryHands.BASIN if LOOKS[walker.look].begins_with("woman") else CarryHands.SACK
	walker.carries = CarryHands.thing(walker.kind, _random.randi() % 1000)
	walker.until = INF
	walker.pace = _random.randf_range(0.95, 1.2)
	add_child(walker.carries)
	_balance(walker)


func _balance(walker: Passer) -> void:
	walker.carries.transform = Transform3D(Basis(Vector3.UP, walker.face), walker.at + Basis(Vector3.UP, walker.face) * (CarryHands.HOLDS[walker.kind] * walker.tall))


## Whoever is frightened lets it fall. It lies there for a while.
func _drop(walker: Passer) -> void:
	var fallen: Node3D = walker.carries
	(_hands[walker.real] as CarryHands).load_ = null
	walker.carries = null
	walker.until = _random.randf_range(20.0, 90.0)
	var there: Vector3 = fallen.position + _pool[walker.real].basis * Vector3(0.35, 0.0, 0.0)
	there.y = _map.to_local(Vector3(0.0, _map.height_at(_map.to_global(there)), 0.0)).y + (0.11 if walker.kind == CarryHands.SACK else 0.0)
	var falls: Tween = fallen.create_tween()
	falls.tween_property(fallen, "position", there, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	falls.tween_interval(60.0)
	falls.tween_callback(fallen.queue_free)


func _forget(n: int) -> void:
	if walkers[n].real >= 0:
		_let_go(walkers[n])
	if walkers[n].carries != null:
		walkers[n].carries.queue_free()
	walkers.remove_at(n)
	for look: int in _used.size():
		if _used[look] > n:
			_used[look] -= 1


func _process(delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null or not is_visible_in_tree():
		return
	var eye: Vector3 = _map.to_local(camera.global_position)
	var sees: Vector3 = _map.global_basis.inverse() * -camera.global_basis.z
	if not _all_dressed:
		dress()
		_all_dressed = not _dressed.has(false)
	_next -= delta
	if _next < 0.0:
		_next = 0.4
		gather(camera.global_position)
	_troubled -= delta
	_again -= delta
	for look: int in _brawls:
		_shun(_pool[look].global_position)
		if _again <= 0.0:
			witness(_pool[look].global_position, _pool[look].global_position, 0.8)
	if _again <= 0.0:
		_again = AGAIN
	_frame += 1
	var persons: int = _used.size() - _used.count(-1)
	if is_instance_valid(_tables):
		persons += _tables.shown()
	if persons != ENOUGH:
		_reach = move_toward(_reach, NEARBY if persons > ENOUGH else REAL, 5.0 * delta)
	var now: int = _frame % TURNS
	var counts: Array[PackedInt32Array] = []
	for look: int in LOOKS.size():
		counts.append(PackedInt32Array([0, 0]))
	var chats: Array[Chat] = []
	for n: int in walkers.size():
		var walker: Passer = walkers[n]
		if walker.real >= 0:
			_live(walker, delta, eye)
			if walker.chat != null and not chats.has(walker.chat):
				chats.append(walker.chat)
			continue
		# Those far off or behind the viewer have their turn with everybody who looks like them.
		var look: int = walker.look
		var turn: bool = look % TURNS == now
		if walker.plain and not turn:
			walker.late += delta
			continue
		if walker.hidden and walker.late < 0.25:
			# Nobody sees them, unless whoever looks has just turned round.
			var there: Vector3 = walker.at - eye
			if there.dot(sees) < 0.0 and there.length_squared() > 400.0:
				walker.late += delta
				continue
		if _troubled > 0.0:
			_turn_back(walker)
		_go(walker, walker.late + delta)
		_place(walker, walker.late + delta)
		walker.late = 0.0
		if walker.carries != null:
			_balance(walker)
		var at: Vector3 = walker.at
		var away: float = at.distance_to(eye)
		if not _dressed[look]:
			continue
		if away < _reach:
			var slot: int = _slot(walker, away, eye)
			if slot >= 0:
				_make_real(walker, n, slot)
				continue
		var level: int = 0
		if turn:
			level = int(away > PLAIN)
			# Behind the viewer only those close by, for their shadows.
			if away > 8.0 and (at - eye).dot(sees) < away * 0.35:
				walker.plain = true
				walker.hidden = true
				continue
			walker.plain = level == 1
		walker.hidden = false
		var many: MultiMesh = _drawn[look][level * 2]
		var number: int = counts[look][level]
		counts[look][level] += 1
		many.set_instance_transform(number, Transform3D(Basis(Vector3.UP, walker.face).scaled(Vector3.ONE * walker.tall), at))
		many.set_instance_custom_data(number, Color(walker.phase, 1.0 if walker.rests > 0.0 and not walker.goes else 0.0, 0.0, 0.0))
	for chat: Chat in chats:
		chat.step(delta)
	for look: int in LOOKS.size():
		for level: int in 2 if look % TURNS == now else 1:
			(_drawn[look][level * 2] as MultiMesh).visible_instance_count = counts[look][level]
			(_drawn[look][level * 2 + 1] as Node3D).visible = counts[look][level] > 0


## Along the way by one frame: a rest now and then, and at its end on to the next one or back.
func _go(walker: Passer, delta: float) -> void:
	if walker.rests > 0.0:
		walker.rests -= delta
		if walker.goes:
			walker.phase = fposmod(walker.phase + walker.pace * delta / walker.stride, 1.0)
			return
		walker.phase = fposmod(walker.phase + delta / WalkShape.STANDS_FOR, 1.0)
		return
	walker.until -= delta
	if walker.until < 0.0:
		walker.until = _random.randf_range(30.0, 120.0)
		walker.rests = _random.randf_range(3.0, 14.0)
	var step: float = walker.pace * delta
	walker.phase = fposmod(walker.phase + step / walker.stride, 1.0)
	walker.along += step * walker.ahead
	var long: float = (ways[walker.way].size() - 1) * STEP
	if walker.along >= 0.0 and walker.along <= long:
		return
	var last: bool = walker.along > long
	var at: Vector3 = ways[walker.way][-1 if last else 0]
	var before: Vector3 = walker.at
	var next: Array = _onward(walker.way, last, at)
	if next.is_empty():
		walker.ahead = -walker.ahead
		walker.along = clampf(walker.along, 0.0, long)
	else:
		walker.way = next[0]
		walker.ahead = -1.0 if next[1] else 1.0
		walker.along = (ways[next[0]].size() - 1) * STEP if next[1] else 0.0
	# From where they are to where the new way has them, a little with each step.
	walker.off = Vector3.ZERO
	_place(walker, 0.0)
	walker.off = before - walker.at


## The beginning of another way that can be reached from the end of this one without stepping into the
## road: [way, whether its end], or nothing.
func _onward(way: int, last: bool, at: Vector3) -> Array:
	var found: Array = []
	var middle: Vector2i = _cell(at)
	for x: int in [-1, 0, 1]:
		for z: int in [-1, 0, 1]:
			for end: Array in _ends.get(middle + Vector2i(x, z), []):
				if end[0] == way and end[1] == last:
					continue
				var there: Vector3 = ways[end[0]][-1 if end[1] else 0]
				if there.distance_to(at) < 9.0 and _dry_shod(at, there):
					found.append(end)
	return found[_random.randi() % found.size()] if not found.is_empty() else []


func _dry_shod(from: Vector3, to: Vector3) -> bool:
	var steps: int = ceili(from.distance_to(to) / 0.6)
	for n: int in steps:
		if _map.road_clearance(from.lerp(to, (n + 0.5) / steps)) < 0.2:
			return false
	return true


## Where somebody is and which way they face, from how far along their way they are.
func _place(walker: Passer, delta: float) -> void:
	if walker.stands != Vector3.INF:
		if walker.rests > 0.0 and walker.goes:
			var way_there: Vector3 = walker.stands - walker.at
			way_there.y = 0.0
			walker.at = walker.at.move_toward(walker.stands, walker.pace * delta)
			walker.goes = way_there.length() > 0.12
			if walker.goes:
				walker.face = rotate_toward(walker.face, atan2(-way_there.x, -way_there.z), 4.0 * delta)
			return
		if walker.rests > 0.0:
			walker.at = walker.stands
			walker.face = rotate_toward(walker.face, walker.turned, 3.2 * delta)
			return
		# They go on; from there back to the pavement.
		var stood: Vector3 = walker.at if walker.goes or walker.looks else walker.stands
		walker.goes = false
		walker.looks = false
		walker.films = false
		walker.stands = Vector3.INF
		_place(walker, 0.0)
		walker.off = stood - walker.at
	var way: PackedVector3Array = ways[walker.way]
	var on: float = walker.along / STEP
	var n: int = clampi(int(on), 0, way.size() - 2)
	var run: Vector3 = way[n + 1] - way[n]
	var forward: Vector3 = Vector3(run.x, 0.0, run.z).normalized() * walker.ahead
	var off: Vector3 = walker.off
	if off != Vector3.ZERO:
		var step: float = walker.pace * delta
		off = off.move_toward(Vector3.ZERO, step)
		walker.off = off
	var left := Vector3(forward.z, 0.0, -forward.x)
	walker.at = way[n].lerp(way[n + 1], clampf(on - n, 0.0, 1.0)) + left * walker.aside + off
	if off.length() > 0.3:
		forward = (forward * 0.4 - off.normalized()).normalized()
	var heading: float = atan2(-forward.x, -forward.z)
	walker.face = heading if walker.face == INF else rotate_toward(walker.face, heading, 3.2 * delta)


## A picture of somebody becomes somebody, in the middle of a step.
## Which Person this one can be: the first of that look, or right before one's eyes the second. -1: none.
func _slot(walker: Passer, away: float, eye: Vector3) -> int:
	if _used[walker.look] < 0:
		return walker.look
	var second: int = walker.look + LOOKS.size()
	var talks: bool = walker.chat != null and walker.rests > 0.0
	if away > CLOSE and not talks:
		return -1
	if _used[second] < 0:
		return second
	# Whoever is nearer goes first, unless the other one has something to do that must be seen to its end.
	for slot: int in [walker.look, second]:
		var other: Passer = walkers[_used[slot]]
		var gap: float = 1.0 if talks and other.chat == null else 4.0
		if (other.at.distance_to(eye) > away + gap and _reactions[slot].is_calm() and not _brawls.has(slot)
				and not _is_hurt(other) and not other.looks and other.stands == Vector3.INF):
			_step_back(other)
			return slot
	return -1


## slot: into _pool; one of the look, or LOOKS.size() more.
func _make_real(walker: Passer, n: int, slot: int) -> void:
	var look: int = slot
	if _pool[look] == null:
		var person := Person.new()
		add_child(person)
		person.setup_as(LOOKS[walker.look])
		Wound.warm(person)
		_pool[look] = person
		var one := Reaction.new(person, 100 + look)
		one.height = _map.height_at
		one.free = func(at: Vector3) -> bool: return _map.water_depth(at) <= 0.0
		one.bled.connect(func() -> void: killed.emit(person.global_position, witness(person.global_position, person.global_position)))
		one.run_down.connect(func(by: int) -> void: _ran_down(person, by))
		_reactions[look] = one
	var person: Person = _pool[look]
	person.position = walker.at
	person.rotation.y = walker.face
	person.scale = Vector3.ONE * walker.tall
	person.motion.starts(walker.who * 1.7)
	person.visible = true
	person.process_mode = Node.PROCESS_MODE_INHERIT
	person.motion.placed()
	_reactions[look].begin_anew()
	_reactions[look].placed()
	var rests: bool = walker.rests > 0.0
	person.gait = 0.0 if rests else walker.pace
	_reactions[look]._speed = person.gait
	if not rests:
		person.motion._phase = walker.phase
	person.pose(0.0)
	walker.real = look
	_used[look] = n
	if walker.carries != null:
		if not _hands.has(look):
			_hands[look] = CarryHands.give(person)
		(_hands[look] as CarryHands).kind = walker.kind
		(_hands[look] as CarryHands).load_ = walker.carries


func _let_go(walker: Passer) -> void:
	var look: int = walker.real
	if _hands.has(look):
		(_hands[look] as CarryHands).load_ = null
	if _stands.has(look):
		(_stands[look] as StandHands).stands = false
	if walker.chat != null:
		walker.chat.leaves(_reactions[look])
	_end_brawl(look)
	_film(look, false)
	_pool[look].visible = false
	_pool[look].process_mode = Node.PROCESS_MODE_DISABLED
	_used[look] = -1
	walker.real = -1


## Somebody real goes the same way, as far as what happens round them lets them.
func _live(walker: Passer, delta: float, eye: Vector3) -> void:
	var look: int = walker.real
	var person: Person = _pool[look]
	var one: Reaction = _reactions[look]
	var before: Vector3 = person.position
	var wish := Vector3.ZERO
	var brawl: Brawler = _brawls.get(look)
	if brawl != null:
		brawl.step(delta)
		if brawl.over:
			_end_brawl(look)
			brawl = null
		else:
			wish = _spread(look, brawl.wish())
	elif one.is_calm():
		_turn_back(walker)
		var phase: float = walker.phase
		walker.off = Vector3.ZERO
		_go(walker, 0.0)
		if walker.rests > 0.0:
			walker.rests -= delta
			if walker.goes:
				wish = walker.stands - before
				wish.y = 0.0
				walker.goes = wish.length() > 0.25
				wish = wish.normalized() * walker.pace if walker.goes else Vector3.ZERO
		else:
			walker.until -= delta
			if walker.until < 0.0:
				_go(walker, 0.0)
			# To a point a little ahead of where they are on their way.
			var on: float = walker.along
			walker.along = on + 1.4 * walker.ahead
			_go(walker, 0.0)
			walker.off = Vector3.ZERO
			_place(walker, 0.0)
			wish = walker.at - before
			wish.y = 0.0
			wish = wish.normalized() * walker.pace
			if walker.along == on + 1.4 * walker.ahead:
				walker.along = on
		walker.phase = phase
	if walker.carries != null and (brawl != null or not one.is_calm()):
		_drop(walker)
	var idles: bool = walker.rests > 0.0 and not walker.goes and brawl == null and one.is_calm()
	person.motion.pastime.allowed = idles
	person.motion.pastime.cramped = walker.chat != null
	if idles and not _stands.has(look):
		_stands[look] = StandHands.give(person, look)
	if _stands.has(look):
		(_stands[look] as StandHands).stands = idles and not walker.films and not person.motion.pastime.is_busy()
	if walker.chat != null and idles:
		walker.chat.joins(one)
	one.step(delta, wish, around if brawl == null else null, brawl.face() if brawl != null else (walker.turned if walker.stands != Vector3.INF and not walker.goes and walker.rests > 0.0 and one.is_calm() else INF))
	_film(look, walker.films and walker.stands != Vector3.INF and not walker.goes and walker.rests > 0.0 and brawl == null and one.is_calm())
	# As far along the way as they have really come.
	var way: PackedVector3Array = ways[walker.way]
	var n: int = clampi(int(walker.along / STEP), 0, way.size() - 2)
	var run: Vector3 = (way[n + 1] - way[n]).normalized()
	walker.along = clampf(walker.along + (person.position - before).dot(run), -0.1, (way.size() - 1) * STEP + 0.1)
	var here: Vector3 = person.position
	if one.is_calm() and brawl == null and not _is_hurt(walker) and here.distance_to(eye) > _reach + UNREAL:
		_step_back(walker)
	walker.at = here


## From a Person back to one of the many, in the same place and the same step.
func _step_back(walker: Passer) -> void:
	var person: Person = _pool[walker.real]
	var here: Vector3 = person.position
	walker.off = Vector3.ZERO
	walker.phase = person.motion._phase
	walker.face = person.rotation.y
	_let_go(walker)
	_place(walker, 0.0)
	walker.face = person.rotation.y
	walker.off = here - walker.at
	if walker.stands != Vector3.INF:
		walker.stands = here
	walker.at = here


## One more comes to where somebody lies hurt, at `at` in the world, and looks for so many seconds. n: how
## many are there. False when nobody is near enough or there is no place.
func come_to_look(at: Vector3, n: int, seconds: float) -> bool:
	if _troubled > 0.0:
		return false
	var middle: Vector3 = _map.to_local(at)
	var best: Passer = null
	var least: float = COMES_FROM
	for walker: Passer in walkers:
		var away: float = walker.at.distance_to(middle)
		if walker.looks or away > least or _is_hurt(walker) or walker.real >= 0 and (not _reactions[walker.real].is_calm() or _brawls.has(walker.real)):
			continue
		least = away
		best = walker
	if best == null:
		return false
	for attempt: int in 6:
		# In two rings, each where the last ones have left room.
		var from: Vector3 = Vector3.BACK.rotated(Vector3.UP, (n + attempt * 5) * 2.4 + _random.randf_range(-0.15, 0.15))
		var spot: Vector3 = middle + from * ((3.0 if n < 8 else 4.3) + _random.randf_range(0.0, 0.6))
		if not _is_standing_room(spot):
			continue
		best.stands = _on_ground(spot)
		best.turned = atan2(from.x, from.z)
		best.goes = true
		best.looks = true
		best.films = _random.randf() < FILMS
		best.rests = maxf(seconds, 5.0) + _random.randf() * 12.0
		return true
	return false


func _on_ground(spot: Vector3) -> Vector3:
	spot.y = _map.to_local(Vector3(0.0, _map.height_at(_map.to_global(spot)), 0.0)).y
	return spot


func _is_standing_room(spot: Vector3) -> bool:
	var flat := Vector2(spot.x, spot.z)
	if _map.water_depth(_map.to_global(spot)) > 0.0 or _yards.house_at(flat) >= 0 or _yards._in_yard(flat):
		return false
	for walker: Passer in walkers:
		if walker.stands != Vector3.INF and walker.stands.distance_squared_to(spot) < 0.55:
			return false
	return true


## They have seen it: each goes on after a moment of their own.
func stop_looking() -> void:
	for walker: Passer in walkers:
		if walker.looks:
			walker.rests = minf(walker.rests, _random.randf_range(0.2, 5.0))


## Whoever looks on and stands between the two places steps aside.
func make_way(from: Vector3, to: Vector3, wide: float) -> void:
	var a := Vector2(_map.to_local(from).x, _map.to_local(from).z)
	var b := Vector2(_map.to_local(to).x, _map.to_local(to).z)
	for walker: Passer in walkers:
		if not walker.looks or walker.goes:
			continue
		var here := Vector2(walker.stands.x, walker.stands.z)
		var near: Vector2 = Geometry2D.get_closest_point_to_segment(here, a, b)
		var off: Vector2 = here - near
		if off.length() >= wide:
			continue
		off = off.normalized() if off.length() > 0.1 else (b - a).orthogonal().normalized()
		for side: float in [1.0, -1.0]:
			var spot := Vector3(near.x + off.x * side * (wide + 0.5), 0.0, near.y + off.y * side * (wide + 0.5))
			if _is_standing_room(spot):
				walker.stands = _on_ground(spot)
				walker.goes = true
				walker.turned = atan2(spot.x - b.x, spot.z - b.y)
				break


## The same for a place in the world, for others who want to stand there.
func is_standing_room(at: Vector3) -> bool:
	return _is_standing_room(_map.to_local(at))


## A place on a pavement so far from `at` that the camera does not see, or INF.
func way_in(at: Vector3, far: Vector2, camera: Camera3D) -> Vector3:
	var middle: Vector3 = _map.to_local(at)
	for attempt: int in 80:
		var near: Array = _cells.get(_cell(middle) + Vector2i(_random.randi_range(-1, 1), _random.randi_range(-1, 1)), [])
		if near.is_empty():
			continue
		var place: Array = near[_random.randi() % near.size()]
		var spot: Vector3 = ways[place[0]][place[1]]
		var away: float = spot.distance_to(middle)
		if away > far.x and away < far.y and (camera == null or not camera.is_position_in_frustum(_map.to_global(spot + Vector3.UP))):
			return _map.to_global(spot)
	return Vector3.INF


func onlookers() -> int:
	return walkers.filter(func(walker: Passer) -> bool: return walker.looks).size()


## Where some of them stand in the road, in the world.
func onlookers_in_road() -> PackedVector3Array:
	var found: PackedVector3Array = []
	for walker: Passer in walkers:
		if walker.looks and _map.road_clearance(walker.at) < 0.0:
			found.append(_map.to_global(walker.at))
	return found


func _film(look: int, does: bool) -> void:
	if not _films.has(look):
		if not does:
			return
		_films[look] = FilmHands.give(_pool[look], look)
	(_films[look] as FilmHands).films = does


func _is_hurt(walker: Passer) -> bool:
	return walker.real >= 0 and (_reactions[walker.real].dead or _reactions[walker.real].wounded != null or _reactions[walker.real].broken != "")


## The nearest of them in front of a blow, or null.
func before(from: Vector3, ahead: Vector3, reach: float, wide: float = 0.75) -> Person:
	var look: int = _before(from, ahead, reach, wide)
	return _pool[look] if look >= 0 else null


func _before(from: Vector3, ahead: Vector3, reach: float, wide: float) -> int:
	var best: int = -1
	var least: float = reach
	for look: int in _used.size():
		if _used[look] < 0 or _reactions[look].mood == Reaction.Mood.DOWN:
			continue
		var way: Vector3 = _pool[look].global_position - from
		if absf(way.y + Melee.HEIGHT) > 1.2:
			continue
		way.y = 0.0
		if way.length() < least and (way.length() < 0.1 or way.angle_to(ahead) < wide):
			least = way.length()
			best = look
	return best


## The player's blow, if one of them stands there: see TownLife.take_blow.
func take_blow(from: Vector3, ahead: Vector3, reach: float, damage: float, side: float, body: bool = false, edge: Vector3 = Vector3.INF) -> bool:
	var look: int = _before(from, ahead, reach, 0.75)
	if look < 0 or _pool[look].motion.fight.is_slipping():
		return false
	var one: Reaction = _reactions[look]
	var at: Vector3 = _pool[look].global_position
	var fell: bool = one.struck(from, damage, side, body, edge)
	var blade: bool = edge != Vector3.INF
	if _brawls.has(look):
		_brawls[look].hurt()
	elif not fell and one.temper > (0.9 if blade else TownLife.BOLD) and is_instance_valid(player):
		var brawl := Brawler.begin(one, player, 200 + look)
		brawl.hits.connect(func(much: float, there: Vector3) -> void: hits_back.emit(much, there))
		_brawls[look] = brawl
	elif not fell:
		one.frighten(from, 2.4 if blade else (1.6 if one.temper < TownLife.MEEK else 0.55))
	offended.emit(at, witness(at, from, 2.4 if blade else 1.0), fell)
	return true


## Shots: see TownLife.gunfire.
func gunfire(at: Vector3) -> void:
	for look: int in _reactions.size():
		if _used[look] >= 0 and not _brawls.has(look):
			_reactions[look].gunfire(at)


## A blow is on its way to this one, who may see it come.
func sees_blow(who: Person) -> void:
	var look: int = _pool.find(who)
	if look >= 0 and _brawls.has(look):
		_brawls[look].sees_blow()


## Two who fight the same one do not stand in each other: each goes round to their own side.
func _spread(look: int, wish: Vector3) -> Vector3:
	var here: Vector3 = _pool[look].global_position
	for other: int in _brawls:
		if other == look:
			continue
		var away: Vector3 = here - _pool[other].global_position
		away.y = 0.0
		if away.length() > ELBOWS:
			continue
		var round: Vector3 = (player.global_position - here).normalized().cross(Vector3.UP)
		round.y = 0.0
		var side: float = signf(away.dot(round)) if absf(away.dot(round)) > 0.05 else (1.0 if look > other else -1.0)
		wish += (round * side + away.normalized() * 0.5) * (1.0 - away.length() / ELBOWS) * 2.2
	return wish.limit_length(Brawler.COMES)


func _shun(at: Vector3) -> void:
	_trouble = _map.to_local(at)
	_troubled = SHUNS_FOR


## Nobody walks into a fight: whoever comes towards one goes back where they came from.
func _turn_back(walker: Passer) -> void:
	if _troubled <= 0.0:
		return
	var way: Vector3 = _trouble - walker.at
	way.y = 0.0
	if way.length() > SHUNS:
		return
	walker.rests = 0.0
	walker.until = maxf(walker.until, 8.0)
	var points: PackedVector3Array = ways[walker.way]
	var n: int = clampi(int(walker.along / STEP), 0, points.size() - 2)
	if (points[n + 1] - points[n]).dot(way) * walker.ahead <= 0.0:
		return
	var before: Vector3 = walker.at
	walker.ahead = -walker.ahead
	walker.off = Vector3.ZERO
	_place(walker, 0.0)
	walker.off = before - walker.at


## Those who see it: near ones are frightened, others look. How many they are.
func witness(at: Vector3, from: Vector3, fear: float = 1.0) -> int:
	var count: int = 0
	_shun(at)
	for look: int in _used.size():
		if _used[look] < 0 or _reactions[look].mood == Reaction.Mood.DOWN or _brawls.has(look):
			continue
		var away: float = _pool[look].global_position.distance_to(at)
		if away < 0.05 or away > TownLife.STARES:
			continue
		count += 1
		_reactions[look].minds(at, _random.randf_range(2.5, 5.0))
		if away < TownLife.FEARS:
			_reactions[look].frighten(from, fear * (1.0 - away / TownLife.FEARS) * lerpf(1.1, 0.35, _reactions[look].temper))
	return count


## Somebody lies there because of the player's own bike or car: that is a case for the police.
func _ran_down(person: Person, by: int) -> void:
	if is_instance_valid(own) and own.session != null and own.riding and own.body().get_instance_id() == by:
		offended.emit(person.global_position, witness(person.global_position, person.global_position), true)


func _end_brawl(look: int) -> void:
	if _brawls.has(look):
		_brawls[look].stop()
		_brawls.erase(look)
