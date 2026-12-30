class_name Traffic
extends Node3D
## The road traffic of a map. Vehicles exist only where a bike or the camera could meet them: they
## come in out of sight, drive by their own rules and go again once everybody has left them behind.
## Stand it at the world's origin and call setup. A vehicle only gets a physics body near a bike.
##
## Others read `vehicles` (position, velocity, basis, size). Everything that moves here is seeded,
## and step() may be called by hand with any dt up to 0.1 s.

signal struck_walker(walker: CharacterBody3D, speed: float, way: Vector3)

const APPEAR: float = 350.0 ## m: closer than this nothing comes or goes in view
const SIGHT_STEP: float = 4.0 ## m between the looks at the ground along a line of sight
const SIGHT_CLEAR: float = 0.6 ## m the ground must rise above the line to count as blocking it
const ROOF_MARGIN: float = 0.3 ## m above a roof that must be hidden too
const LOOKS_PER_FILL: int = 500 ## height samples after which a top-up waits for the next one
const HIDDEN_APPEAR: float = 120.0 ## m: closer than this nothing comes even behind a hill
const GONE: float = 450.0 ## m: further than this from everybody a vehicle is taken away
const BODY_REACH: float = 40.0 ## m from a bike within which a vehicle can be touched
const THINK: float = 0.1 ## s between a driver's looks at the road
const CUT_SEEN: float = 150.0 ## m before such a crossing at which it is looked at
const LET_ACROSS: float = 15.0 ## s after which the highway lets somebody across
const CUT_BACK: float = 7.0 ## m a side road waits short of the middle of the highway lane it crosses
const SQUEEZE: float = 0.4 ## m over the middle of a road that others can get past
const SPARE: float = 2.0 ## m more than their length that somebody needs to wait between two junctions: they stop a little early
const BEEN: int = 12 ## lanes that somebody remembers having driven, and keeps out of
const DEADLOCK: float = 8.0 ## s that two have stood before one of them gives up its turn
const STOP_BACK: float = 3.5 ## m a driver waits short of a junction, clear of anyone swinging through it
const NEAR: float = 90.0 ## m from anybody within which a vehicle moves often
const NEAR_STEP: float = 0.016 ## s between its moves; one with a body moves every step
const FAR_STEP: float = 0.05 ## s between moves of the others
const PARKED_LOOK: int = 10 ## frames between two looks at a parked vehicle
const POPULATE: float = 0.25
const SPARES: int = 2 ## hidden views kept ready of each model, at least
const STAGE_BUDGET: int = 2000 ## us of a step spent on looking for stages
static var _known_stages: Dictionary = {} ## id of a town -> its stages, once found
## How much the bodies are shaken on each kind of road.
const ROUGH: Dictionary = {&"trunk": 1.0, &"primary": 1.0, &"high_street": 1.2, &"tertiary": 2.2, &"street": 1.8, &"alley": 4.0, &"unclassified": 4.5}
const DENSITY: Dictionary = {&"trunk": 16.0, &"tertiary": 6.0, &"unclassified": 3.0,
		&"high_street": 42.0, &"street": 16.0, &"alley": 6.0} ## per km of road
const SPAWN_PASSING: float = 300.0 ## m from somebody overtaking within which nobody starts towards him
const SPAWN_EVERY: float = 20.0 ## m between the places a vehicle may start from
const PULL_OUT: float = 6.0 ## m further back that a driver stops from somebody who stands in one of several lanes: room to get into the next
const CRAB: float = 0.65 ## m sideways per m forward, at most
const CHANGES: float = 1.6 ## m/s sideways while changing lanes
const HEARS: float = 48.0 ## m at which a siren behind or ahead is heard, and room is made for it
const ASIDE: float = 0.75 ## m to the left of where it drives
const CREEPS: float = 4.0 ## m/s meanwhile
const SWERVE: float = 0.8 ## m towards the verge at most, to clear somebody without stopping
const COLOURS: int = 8
const OVER_HITCH: float = 1.2 ## m of trailer ahead of its hitch
const HERD_ID: int = -1000000 ## of a Block that stands for an animal
const HERD_WIDE: float = 15.0 ## m from an animal on the road to the middle of the lanes it closes
const LAYER: int = 2 ## the bikes' layer, which they and thrown riders collide with
const WARN: float = 140.0 ## m before a road that a racer is told of it
const TURN_WARN: float = 45.0 ## m before a junction that a turn is signalled
const TURN_ANGLE: float = 0.6 ## rad of change of heading that makes a way through a junction a turn
## A boda's lateral on each kind of road: along the left edge, and further over to be passed.
const BODA_HOME: Dictionary = {&"trunk": -1.2, &"tertiary": -0.9, &"unclassified": -0.6,
		&"high_street": -0.8, &"street": -0.5, &"alley": -0.2}
const BODA_ASIDE: Dictionary = {&"trunk": -2.0, &"tertiary": -1.5, &"unclassified": -1.1,
		&"high_street": -1.4, &"street": -0.9, &"alley": -0.5}
const BODA_LET_BY: float = 35.0 ## m behind within which something faster is let by
const PAST_BODAS: float = 12.0 ## s a car has stood at a light when it no longer lets bodas go first
const PATIENCE: float = 8.0 ## s a driver in a town waits before looking for another way
const LEANS: float = 1.5 ## m/s between a vehicle and who touches it from behind below which that is no new knock
const TOUCHED: float = 0.5 ## s after the last touch at which the next is a new one
const LIES: float = 20.0 ## s after which somebody knocked over picks the boda up and rides on
const WALKS: float = 0.6 ## m/s at which it is walked clear of who stands against it
const WALKS_MOST: float = 1.8 ## m from where it fell
const WALKS_FAR: float = 3.4 ## as much when a car stands over the place, onto the verge
const KNOCK: float = 2.5 ## m/s of difference at which a bike knocks a boda over

## How full the roads are, for the player to choose: times DENSITY.
const LEVELS: Dictionary = {&"quiet": 0.45, &"normal": 1.0, &"busy": 3.6}
const LIMIT: int = 24 ## vehicles at once at the usual amount
const LIMIT_BUSY: int = 56
const FIRST_TRIES: int = 24 ## places looked at in the first filling, times the amount
const SIDE_ROADS_MOST: float = 1.5 ## a busy highway does not fill the tracks beside it as well
const GONE_BUSY: float = 700.0 ## m: a busy road is filled from further off, so that it is full on arrival
const AWAY_SKIPPED: float = 0.85 ## of the far places in lanes leading away from the player are passed over
const AWAY_SKIPPED_BUSY: float = 0.3 ## fewer on a busy road: there is somebody to catch up with
const CRAWLERS: Array[StringName] = [&"lorry", &"tractor", &"coach", &"bus"]
const FLASH_SECONDS: float = 0.7 ## for two flashes
const FLASHES_AT: float = 70.0 ## m from somebody coming the wrong way
const HELD_AT: float = 22.0 ## m behind somebody who holds it up,
const HELD_BY: float = 4.0 ## m/s or more
const CRAWL: float = 9.5 ## m/s under which one of them shows its hazard lamps uphill
const TIGHT: float = 9.0 ## m radius of a bend that a boda and something bigger do not take side by side
const TIGHT_LONG: float = 18.0 ## m, the same beside a bus or a lorry: its corners swing out
const PASSED: float = 220.0 ## m behind everybody at which a busy road lets go of what was passed

## 1 is the usual; at 0 there is nothing on the roads and nothing is done.
var amount: float = 1.0
var quiet: float = 1.0 ## times that, the traffic of this place: a road to nowhere much has less than the highway
var rare: Dictionary = {} ## group -> how often one of it comes this way against the usual highway, 0 to 1
var limit: int = LIMIT
## How far off vehicles are taken away and may come in sight, m. A town has them close by.
var gone: float = GONE
var appear: float = APPEAR
## Off: vehicles come and go only through spawn() and remove().
var spawning: bool = true
var drawing: bool = true
## A race: the roads keep clear of the trail's line, and racers are warned where they cross.
var racing: bool = false
var vehicles: Array[TrafficVehicle] = []
## Bodas waiting at their stages, off the lanes. They are not among the vehicles and never move.
var parked: Array[TrafficVehicle] = []
var _staged: bool = false
var _stage_search: BodaStages.Search ## going on in a town that is new
var lights: TrafficLights = null ## of a big city
var _town: StringName = &"" ## id of the CityMap, or empty
var edge: float = BodaStages.EDGE ## m from the middle of the map within which bodas wait
var edge_south: float = 0.0 ## the same from north to south, where that is further
var stages: Array[Dictionary] = [] ## where bodas wait: BodaStages.places
var trails: Array[PackedVector3Array] = [] ## racing lines, which no stage comes near
var net: RoadNet = RoadNet.new()
var overtaking := TrafficOvertaking.new()
var step_usec: int = 0 ## script time of the last step
var _looks: int = 0 ## height samples taken so far, to spread the work of looking

var _height: Callable
var bush: Callable ## (at) -> 0 to 1, how much bush is there; unset where the map cannot say
var _rng := RandomNumberGenerator.new()
var _taxi := RandomNumberGenerator.new() ## which arrivals are bodas: apart, so the rest are as they were
var _bikes: Array[Node3D] = []
var standing: PackedVector3Array = [] ## where people lie or stand in the road; nobody drives into them
var wildlife: ParkLife ## whose animals the traffic lets across, or null
var _ragdolls: Array[Node3D] = []
var _was: Dictionary = {} # bike instance id -> where it was last step
var _occupants: Array[Array] = [] # by lane: the vehicles with any part on it
var _blocks: Dictionary = {} # lane -> Array of Block: bikes and fallen riders
var _holds: Dictionary = {} # junction -> Array of [vehicle, connector]
var _queues: Dictionary = {} # junction -> Array of [vehicle, connector, last connector, number]
var _asked: int = 0 ## numbers given out at the junctions: the lower goes first
var _sirens: Array[TrafficVehicle] = []
var _places: Array[Dictionary] = [] ## {lane, s, at, weight}
var _eyes: PackedVector3Array = PackedVector3Array()
var _next_id: int = 0
var _since_blocks: float = INF
var _since_populate: float = INF
var _primed: bool = false
var _around: Array[Array] = [] ## [centre, places by road]: kept while nobody moves far
var _views: Node3D
var _spare: Dictionary = {} # VehicleView key -> Array of hidden views, ready to be used again
var _audio: TrafficAudio
var _dust: TrafficDust
var _warning: CanvasLayer


## Something in a lane that is not one of the vehicles.
class Block extends RefCounted:
	var s: float
	var half: float
	var lateral: float
	var width: float
	var speed: float ## along the lane
	var id: int
	var waits: bool = false ## for as long as it takes: nobody drives round it or hoots


## The traffic for a map that has roads, or null.
static func for_map(map: RideMap, share: float = 1.0, seed_value: int = 1, race: bool = false) -> Traffic:
	if map.node is CityMap:
		return _for_city(map.node as CityMap, share, seed_value)
	var roads: Array = []
	if map.node is RegionMap and (map.node as RegionMap).has_traffic():
		roads = (map.node as RegionMap).roads()
	elif map.node is MaiMahiu:
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(MaiMahiu.DATA_DIR.path_join("map.json")))
		if not (parsed is Dictionary):
			push_error("Traffic: failed to parse Mai Mahiu map.json")
			return null
		roads = parsed["roads"]
	else:
		return null
	var traffic := Traffic.new()
	traffic.name = "Traffic"
	traffic.amount = share
	traffic.limit = clampi(roundi(LIMIT * share), LIMIT, LIMIT_BUSY)
	if traffic.is_busy():
		traffic.gone = GONE_BUSY
	if map.node is RegionMap:
		traffic.quiet = (map.node as RegionMap).traffic_share()
		traffic.rare = (map.node as RegionMap).traffic_rare()
	# Bound to the map's node: a Callable would not keep the RideMap itself alive.
	traffic.racing = race
	if map.info != null:
		traffic.edge_south = map.info.half_size.y - 40.0
	var lines: Array[Curve3D] = [map.trail()]
	lines.append_array(map.shortcuts())
	if race:
		for line: Curve3D in lines:
			roads = RoadNet.clear_of(roads, line.get_baked_points())
	var made: Dictionary = {} if race or not map.node is RegionMap else (map.node as RegionMap).take_roads()
	traffic.setup(roads, Callable(map.node, &"height_at"), seed_value, made)
	traffic.bush = Callable(map.node, &"bush_cover")
	# Bodas and their stages appear once their meshes are baked, a few seconds into the ride.
	if traffic.drawing:
		BodaMeshes.warm_apart()
		TrafficPeople.parts()
	if made.is_empty():
		for line: Curve3D in lines:
			traffic.net.add_crossings(line.get_baked_points())
	else:
		traffic.stages = made["stages"]
	# The stages are laid out with the map, so that the grass is never seen to vanish from them.
	for line: Curve3D in lines:
		traffic.trails.append(line.get_baked_points())
	traffic._staged = true
	BodaStages.fill(traffic)
	if map.node.has_method(&"clear_ground"):
		map.node.call(&"clear_ground", BodaStages.clearings(traffic))
	traffic.add_child(BodaStages.paving(traffic))
	for stage: Dictionary in traffic.stages:
		traffic.add_child(BodaStage.build(stage["kind"], stage["paint"], stage["frame"], traffic._height), true)
	return traffic


static func _for_city(city: CityMap, share: float, seed_value: int) -> Traffic:
	var traffic := Traffic.new()
	traffic.name = "Traffic"
	traffic.amount = share
	traffic.gone = 230.0
	traffic.appear = 165.0
	traffic.limit = 48
	traffic.edge = city.extent().x * 0.5 - 40.0
	traffic._town = city.id
	traffic.setup(city.roads(), Callable(city, &"height_at"), seed_value)
	if traffic.net.big:
		traffic.lights = TrafficLights.new()
		traffic.lights.setup(traffic.net, city)
		traffic.add_child(traffic.lights)
		if traffic.drawing:
			traffic.lights.build()
	if traffic.drawing:
		BodaMeshes.warm_apart()
		TrafficPeople.parts()
	# The list is made while the screen is still black, and gone through later, a little in each step.
	if not _known_stages.has(city.id):
		traffic._stage_search = BodaStages.Search.new(traffic)
	return traffic


## A town has room for a stage in thousands of places: looked at in one go, the game would stand still.
func _find_stages() -> void:
	if stages.is_empty() and _town != &"":
		if not _known_stages.has(_town):
			if _stage_search == null:
				_stage_search = BodaStages.Search.new(self)
			if not _stage_search.go(self, STAGE_BUDGET if drawing else 0):
				return
			_known_stages[_town] = _stage_search.found
			_stage_search = null
		stages = _known_stages[_town].duplicate()
		BodaStages.park(self)
	else:
		BodaStages.fill(self)
	_staged = true


## made: the net and the overtaking for these roads, if they are there already (see RegionWork).
func setup(roads: Array, height: Callable, seed_value: int = 1, made: Dictionary = {}) -> void:
	_height = height
	_rng.seed = seed_value
	_taxi.seed = seed_value + 101
	if made.is_empty():
		net.build(roads, height)
		overtaking.setup(net, roads, height)
	else:
		net = made["net"]
		overtaking = made["overtaking"]
	_occupants.clear()
	for lane: RoadNet.Lane in net.lanes:
		_occupants.append([])
		if lane.node >= 0 or lane.closed or not DENSITY.has(lane.kind):
			continue
		var s: float = SPAWN_EVERY * 0.5
		while s < lane.length:
			if s > 8.0 and s < lane.length - 8.0:
				_places.append({"lane": lane.id, "s": s, "at": lane.point(s),
						"weight": float(DENSITY[lane.kind]) * 0.5 * SPAWN_EVERY / 1000.0})
			s += SPAWN_EVERY


func _enter_tree() -> void:
	if drawing:
		preload("res://car/close_wheel.gd").warm()
	get_tree().node_added.connect(_on_node_added)
	for node: Node in get_tree().root.find_children("*", "Node3D", true, false):
		_on_node_added(node)


func _exit_tree() -> void:
	BodaMeshes.stop()
	TrafficPeople.settle()
	get_tree().node_added.disconnect(_on_node_added)
	clear()
	_bikes.clear()
	_ragdolls.clear()


func _on_node_added(node: Node) -> void:
	if node is Bike or node.is_in_group(&"bikes"):
		track(node as Node3D)
	elif node is RiderRagdoll:
		_ragdolls.append(node as Node3D)


## Counts a node as a bike that is not a Bike, such as another player's.
func track(bike: Node3D) -> void:
	if not _bikes.has(bike):
		_bikes.append(bike)


func forget(bike: Node3D) -> void:
	_bikes.erase(bike)


func clear() -> void:
	while not vehicles.is_empty():
		remove(vehicles[-1])
	_holds.clear()
	_queues.clear()
	_blocks.clear()
	_primed = false
	for v: TrafficVehicle in parked:
		for node: Node3D in [v.view, v.body]:
			if node != null and is_instance_valid(node):
				node.queue_free()
		v.view = null
		v.body = null
	parked.clear()
	_staged = false


func _physics_process(delta: float) -> void:
	if amount <= 0.0 and vehicles.is_empty():
		return
	step(delta)
	_update_bodies()


## Moves everything on by dt.
func step(dt: float) -> void:
	var started: int = Time.get_ticks_usec()
	_find_eyes()
	if amount <= 0.0:
		clear()
		return
	if spawning:
		if _eyes.is_empty():
			clear()
			return
		_clear_teleported(dt)
		if not _staged and not (drawing and BodaMeshes.baking()):
			_find_stages()
		_since_populate += dt
		if _since_populate >= POPULATE:
			_since_populate = 0.0
			_populate()
	if lights != null:
		lights.step(dt)
	_since_blocks += dt
	if _since_blocks >= THINK - 0.001:
		_since_blocks = 0.0
		_find_blocks()
	var gone: Array[TrafficVehicle] = []
	for v: TrafficVehicle in vehicles:
		v.age += dt
		if v.body == null and v.age < (NEAR_STEP if v.near else FAR_STEP) - 0.001:
			# Split a newly spawned convoy across adjacent physics ticks. Only the
			# first interval can be shorter. Always integrate the actual elapsed time.
			if not v.early_start:
				continue
		v.early_start = false
		var h: float = v.age
		v.age = 0.0
		v.think_in -= h
		if v.think_in <= 0.001:
			var since: float = maxf(THINK if v.near else THINK * 2.0, h)
			v.near = _nearest_eye(v.position) < NEAR
			# Far off, half as often.
			v.think_in = THINK if v.near else THINK * 2.0
			_think(v, since)
			if spawning and _wants_to_go(v):
				gone.append(v)
		_drive(v, h)
		_pose(v)
	for v: TrafficVehicle in gone:
		remove(v)
	_touching_bikes()
	_up_again(dt)
	step_usec = Time.get_ticks_usec() - started


# ----- who is watching -----

func _find_eyes() -> void:
	_eyes.clear()
	for i: int in range(_bikes.size() - 1, -1, -1):
		if not is_instance_valid(_bikes[i]) or not _bikes[i].is_inside_tree():
			_bikes.remove_at(i)
	for bike: Node3D in _bikes:
		_eyes.append(bike.global_position + Vector3.UP * 1.6)
	var viewport: Viewport = get_viewport() if is_inside_tree() else null
	var camera: Camera3D = viewport.get_camera_3d() if viewport != null else null
	if camera != null:
		_eyes.append(camera.global_position)


## A bike put somewhere else must not land inside a lorry.
func _clear_teleported(dt: float) -> void:
	for bike: Node3D in _bikes:
		var id: int = bike.get_instance_id()
		var at: Vector3 = bike.global_position
		if _was.has(id) and at.distance_to(_was[id]) > 8.0 + 60.0 * dt:
			for i: int in range(vehicles.size() - 1, -1, -1):
				if vehicles[i].position.distance_to(at) < 16.0:
					remove(vehicles[i])
		_was[id] = at


## Whether the ground between an eye and a place hides even the tallest thing standing there.
## roof is its height in m; left out, the tallest of any kind.
func hidden(eye: Vector3, at: Vector3, roof: float = 0.0) -> bool:
	var top: Vector3 = at + Vector3.UP * ((roof if roof > 0.0 else VehicleKinds.tallest()) + ROOF_MARGIN)
	var count: int = ceili(eye.distance_to(top) / SIGHT_STEP)
	# Every third look first: a hill that hides anything is mostly met by one of those, and the
	# looks between are only needed where the line turns out to be nearly clear.
	for offset: int in [3, 1, 2]:
		for i: int in range(offset, count, 3):
			var p: Vector3 = eye.lerp(top, float(i) / count)
			_looks += 1
			if float(_height.call(p)) > p.y + SIGHT_CLEAR:
				return true
	return false


func _in_view(at: Vector3, roof: float = 0.0) -> bool:
	for eye: Vector3 in _nearest_first(at):
		if eye.distance_to(at) < APPEAR and not hidden(eye, at, roof):
			return true
	return false


## The eyes, the nearest to a place first: it is the likeliest to see it, which ends the search soonest.
func _nearest_first(at: Vector3) -> Array:
	var eyes: Array = Array(_eyes)
	if eyes.size() > 1:
		eyes.sort_custom(func(a: Vector3, b: Vector3) -> bool:
				return a.distance_squared_to(at) < b.distance_squared_to(at))
	return eyes


func _nearest_eye(at: Vector3) -> float:
	var best: float = INF
	for eye: Vector3 in _eyes:
		best = minf(best, eye.distance_squared_to(at))
	return sqrt(best)


# ----- coming and going -----

func _populate() -> void:
	for i: int in range(vehicles.size() - 1, -1, -1):
		if _nearest_eye(vehicles[i].position) > gone or _passed(vehicles[i]):
			remove(vehicles[i])
	# People close together share one neighbourhood.
	var centres: PackedVector3Array = []
	for eye: Vector3 in _eyes:
		var near: bool = false
		for centre: Vector3 in centres:
			near = near or centre.distance_to(eye) < 250.0
		if not near:
			centres.append(eye)
	# Each kind of road is filled on its own, or the quiet ones would end up with everything: their
	# vehicles are slow to leave.
	var wanted: Array[Dictionary] = []
	var total: float = 0.0
	for centre: Vector3 in centres:
		var here: Dictionary = _places_round(centre)
		wanted.append(here)
		for road: StringName in here:
			total += here[road]["weight"] * _fullness(road)
	var share: float = minf(1.0, limit / maxf(total, 0.001))
	var before: int = _looks
	for c: int in centres.size():
		var count: Dictionary = {}
		for v: TrafficVehicle in vehicles:
			if centres[c].distance_to(v.position) < gone:
				var road: StringName = net.lanes[v.route[0]].kind
				count[road] = int(count.get(road, 0)) + 1
		for road: StringName in wanted[c]:
			var here: Dictionary = wanted[c][road]
			var target: int = roundi(here["weight"] * _fullness(road) * share)
			var missing: int = target - int(count.get(road, 0))
			var tries: int = mini(missing * 12, FIRST_TRIES * ceili(maxf(amount, 1.0))) if not _primed else missing * 6
			var made: int = 0
			while tries > 0 and made < missing and vehicles.size() < limit and (made < 2 or not _primed) \
					and (_looks - before < LOOKS_PER_FILL or not _primed):
				tries -= 1
				var running: PackedFloat32Array = here["running"]
				var place: Dictionary = here["places"][mini(running.bsearch(_rng.randf() * running[-1]), running.size() - 1)]
				var at: Vector3 = place["at"]
				var lane: RoadNet.Lane = net.lanes[place["lane"]]
				# Far off, only those coming this way: the others would leave without being met.
				if _primed and lane.heading(place["s"]).dot(centres[c] - at) < 0.0 and _rng.randf() < (AWAY_SKIPPED_BUSY if is_busy() else AWAY_SKIPPED):
					continue
				if _primed and _left_behind(at):
					continue
				if not _may_appear(at):
					continue
				var what: StringName = _pick(lane.kind)
				if _taxi.randf() < VehicleKinds.taxi_share(lane.kind) and not (drawing and BodaMeshes.baking()):
					what = &"boda"
				if spawn(what, lane.id, place["s"], -1.0) != null:
					made += 1
	if not _primed:
		_make_spares()
	_primed = true


## Who comes along a road here. One that is rare in this place is mostly drawn again.
func _pick(road: StringName) -> StringName:
	var kind: VehicleKinds.Kind = VehicleKinds.pick(road, _rng)
	for again: int in 12 if not rare.is_empty() else 0:
		if _rng.randf() < float(rare.get(String(kind.group), 1.0)):
			break
		kind = VehicleKinds.pick(road, _rng)
	return kind.id


## Whether the highway was asked to be fuller than the roads beside it can be.
func is_busy() -> bool:
	return amount > SIDE_ROADS_MOST


## How many times its usual traffic a road has.
func _fullness(road: StringName) -> float:
	return quiet * (amount if road == &"trunk" else minf(amount, SIDE_ROADS_MOST))


## On a busy highway what lies well behind everybody driving on is let go, so that there are more ahead to meet.
func _passed(v: TrafficVehicle) -> bool:
	return _left_behind(v.position)


func _left_behind(at: Vector3) -> bool:
	if not is_busy() or _bikes.is_empty() or _nearest_eye(at) < PASSED:
		return false
	for bike: Node3D in _bikes:
		var going: Vector3 = _bike_velocity(bike)
		if going.length() < 10.0 or going.dot(at - bike.global_position) > -PASSED * going.length() * 0.8:
			return false
	return true


## The starting places within reach of a neighbourhood, by kind of road.
func _places_round(centre: Vector3) -> Dictionary:
	for entry: Array in _around:
		if centre.distance_to(entry[0]) < 30.0:
			return entry[1]
	var roads: Dictionary = {}
	for place: Dictionary in _places:
		if centre.distance_squared_to(place["at"]) < (gone - 10.0) * (gone - 10.0):
			var road: StringName = net.lanes[place["lane"]].kind
			if not roads.has(road):
				roads[road] = {"places": [], "running": PackedFloat32Array(), "weight": 0.0}
			var here: Dictionary = roads[road]
			here["weight"] += place["weight"]
			here["places"].append(place)
			var running: PackedFloat32Array = here["running"]
			running.append(here["weight"])
			here["running"] = running
	_around.append([centre, roads])
	if _around.size() > 40:
		_around.pop_front()
	return roads


func _may_appear(at: Vector3) -> bool:
	for bike: Node3D in _bikes:
		if bike.global_position.distance_to(at) < 45.0:
			return false
	# The first filling happens behind the loading screen.
	if not _primed:
		return true
	for eye: Vector3 in _nearest_first(at):
		var far: float = eye.distance_to(at)
		if far < appear and (far < HIDDEN_APPEAR or not hidden(eye, at)):
			return false
	return true


## Puts a vehicle on a lane. A speed below 0 means whatever it would be doing there. Null when the
## place is taken.
func spawn(kind_id: StringName, lane_id: int, s: float, speed: float = -1.0) -> TrafficVehicle:
	var lane: RoadNet.Lane = net.lanes[lane_id]
	var kind: VehicleKinds.Kind = VehicleKinds.of(kind_id)
	var v := TrafficVehicle.new()
	v.kind = kind
	v.size = Vector3(kind.width, kind.height, kind.length)
	v.front = kind.length * 0.5
	v.back = kind.length * 0.5
	v.colour = _rng.randi_range(0, COLOURS - 1)
	v.eagerness = _rng.randf_range(0.85, 1.12)
	v.headway = _rng.randf_range(1.1, 1.8)
	if not kind.tows.is_empty():
		v.trailer = VehicleKinds.of(kind.tows[_rng.randi_range(0, kind.tows.size() - 1)])
		v.fifth = kind.coupling
		v.hitch = v.trailer.coupling
		v.trailer_reach = v.trailer.wheelbase
		# From the tractor to the tail: the trailer runs from a little ahead of its hitch.
		v.back = v.fifth.z + v.trailer.length - OVER_HITCH
	v.id = -1
	# Heavy ones and bodas keep to the outermost lane, or the one next to it.
	while lane.rank > (0 if kind.group == &"boda" else 1 if kind.accel < TrafficOvertaking.LIVELY or v.trailer != null else lane.rank):
		s *= net.lanes[lane.outer].length / lane.length
		lane_id = lane.outer
		lane = net.lanes[lane_id]
	v.route = PackedInt32Array([lane_id])
	v.s = s
	v.speed = speed if speed >= 0.0 else TrafficDriver.wanted(kind, lane.kind, lane.radius_at(s), lane.grade_at(s)) \
			* v.eagerness
	if kind.group in [&"matatu", &"bus", &"boda"]:
		v.stop_at = _rng.randf_range(120.0, 600.0)
	if kind.group == &"boda":
		v.home = BODA_HOME.get(lane.kind, -0.6)
		v.lateral = v.home
		v.lateral_target = v.home
	_extend(v)
	_pose(v)
	if speed < 0.0:
		var busy: bool = is_busy()
		var room: float = maxf(24.0, v.speed * (1.7 if busy else 2.2))
		for other: TrafficVehicle in vehicles:
			# On a busy road those coming the other way have their own lane and take no room in this one.
			var apart: float = 4.0 if busy and other.forward().dot(v.forward()) < -0.5 else room
			# In the lane beside this one there is only the vehicle itself to keep clear of.
			if lane.rank >= 0 and absf((other.position - v.position).dot(v.basis.x)) > 2.6:
				apart = 1.0
			if other.position.distance_to(v.position) < apart + other.back + v.front:
				return null
			# Nor in the way of somebody who is out on this side to overtake.
			if other.over and other.route[0] == lane.twin and other.position.distance_to(v.position) < SPAWN_PASSING:
				return null
	v.id = _next_id
	_next_id += 1
	v.think_in = THINK * (v.id % 6) / 6.0
	v.early_start = v.id % 2 == 1
	vehicles.append(v)
	for lane_on: int in v.route:
		if not _occupants[lane_on].has(v):
			_occupants[lane_on].append(v)
	if drawing and is_inside_tree():
		_show(v)
	return v


func _show(v: TrafficVehicle) -> void:
	var spare: Array = _spare.get(VehicleView.key_of(v.kind, v.trailer), [])
	if spare.is_empty():
		var made := VehicleView.new()
		_holder().add_child(made)
		made.build(v)
		v.view = made
	else:
		var view: VehicleView = spare.pop_back()
		view.reuse(v)
		v.view = view


func _holder() -> Node3D:
	if _views == null:
		_views = Node3D.new()
		_views.name = "Views"
		add_child(_views)
	return _views


## A view is kept, hidden, for the next vehicle of its model. Not a boda's: its meshes depend on who
## rides it and whether it has fallen, are baked already and cost nothing to hang up again.
func _park(view: VehicleView) -> void:
	if view.is_boda():
		view.queue_free()
		return
	view.visible = false
	if not _spare.has(view.pool_key):
		_spare[view.pool_key] = []
	(_spare[view.pool_key] as Array).append(view)


## Behind the loading screen: hidden views of every model these roads can send, so that none is made
## while riding.
func _make_spares() -> void:
	if not drawing or not is_inside_tree():
		return
	TrafficAudio.warm()
	var kinds: Dictionary = {} # id -> its largest share on any of these roads
	var seen: Dictionary = {}
	for lane: RoadNet.Lane in net.lanes:
		if seen.has(lane.kind):
			continue
		seen[lane.kind] = true
		var shares: Dictionary = VehicleKinds.mix(lane.kind)
		for id: StringName in shares:
			kinds[id] = maxf(kinds.get(id, 0.0), shares[id])
	for id: StringName in kinds:
		var kind: VehicleKinds.Kind = VehicleKinds.of(id)
		var trailers: Array = [null]
		if not kind.tows.is_empty():
			trailers = []
			for tow: StringName in kind.tows:
				trailers.append(VehicleKinds.of(tow))
		# The more there are of a model, the more its number goes up and down on the way.
		var ready: int = maxi(SPARES, ceili(1.3 * sqrt(limit * float(kinds[id]) / trailers.size())))
		for trailer: VehicleKinds.Kind in trailers:
			while (_spare.get(VehicleView.key_of(kind, trailer), []) as Array).size() < ready:
				var v := TrafficVehicle.new()
				v.kind = kind
				v.trailer = trailer
				var view := VehicleView.new()
				_holder().add_child(view)
				view.build(v)
				_park(view)


func remove(v: TrafficVehicle) -> void:
	vehicles.erase(v)
	for lane: int in v.route + v.past:
		_occupants[lane].erase(v)
	if v.twin >= 0:
		_occupants[v.twin].erase(v)
		v.twin = -1
	out_of_the_old(v)
	for connector: int in v.holds:
		_release(v, connector)
	v.holds.clear()
	_leave_queues(v)
	if v.view != null and is_instance_valid(v.view):
		_park(v.view as VehicleView)
	for node: Node3D in [v.body, v.trailer_body]:
		if node != null and is_instance_valid(node):
			node.queue_free()
	v.view = null
	v.body = null
	v.trailer_body = null


func _wants_to_go(v: TrafficVehicle) -> bool:
	var lane: RoadNet.Lane = net.lanes[v.route[0]]
	# The end of the road, or a jam that will not clear: gone once nobody can tell.
	var ending: bool = lane.node < 0 and v.route.size() > 1 and net.lanes[v.route[1]].turnback \
			and lane.length - v.s < 40.0
	if not ending and v.standing < 45.0:
		return false
	if v.trailer == null:
		return not _in_view(v.position, v.size.y)
	# The tail of an outfit can show while its cab is hidden.
	var roof: float = maxf(v.size.y, v.trailer.height)
	return not _in_view(v.position, roof) and not _in_view(v.trailer_position, roof)


# ----- looking -----

## Half the length and half the width of what is tracked: a car's own, else a bike's.
static func _bike_half(bike: Node3D) -> Vector2:
	if bike is Car:
		return Vector2((bike as Car).spec.length, (bike as Car).spec.width) * 0.5
	if bike is CharacterBody3D:
		return Vector2(0.4, 0.4) # on foot
	return Vector2(1.1, 0.45)


static func _bike_velocity(bike: Node3D) -> Vector3:
	if bike is CharacterBody3D:
		return (bike as CharacterBody3D).velocity
	return (bike as RigidBody3D).linear_velocity if bike is RigidBody3D else Vector3.ZERO


## Bikes, cars and fallen riders, where they are on the lanes and where they are about to be.
func _find_blocks() -> void:
	_blocks.clear()
	for bike: Node3D in _bikes:
		var velocity: Vector3 = _bike_velocity(bike)
		var half: Vector2 = _bike_half(bike)
		# A car is long enough for it to matter which way it stands across a lane.
		_add_block(bike.global_position, velocity, half.x, half.y, bike.get_instance_id(),
				-bike.global_basis.z if bike is Car else Vector3.ZERO)
		if bike is Car and (bike as Car).trailer != null:
			# A parked semi remains a lane obstruction when the tractor leaves.
			var semi := (bike as Car).trailer
			var arm := -semi.global_basis.z * 3.6
			_add_block(semi.global_position + arm, semi.linear_velocity + semi.angular_velocity.cross(arm),
					6.2, 1.25, semi.get_instance_id(), -semi.global_basis.z)
	for n: int in standing.size():
		_add_block(standing[n], Vector3.ZERO, 0.6, 0.45, -1 - n)
	if is_instance_valid(wildlife):
		for at: Vector3 in wildlife.in_road:
			for found: Dictionary in net.near(at, HERD_WIDE):
				var block := Block.new()
				block.s = found["s"]
				block.half = 4.5
				block.lateral = 0.0
				block.width = 20.0
				block.id = HERD_ID
				block.waits = true
				if not _blocks.has(found["lane"]):
					_blocks[found["lane"]] = []
				_blocks[found["lane"]].append(block)
	for i: int in range(_ragdolls.size() - 1, -1, -1):
		if not is_instance_valid(_ragdolls[i]) or not _ragdolls[i].is_inside_tree():
			_ragdolls.remove_at(i)
			continue
		var bodies: Array[RigidBody3D] = (_ragdolls[i] as RiderRagdoll).bodies
		if not bodies.is_empty() and bodies[0].is_inside_tree():
			_add_block(bodies[0].global_position, bodies[0].linear_velocity, 1.0, 0.6,
					_ragdolls[i].get_instance_id())


func _add_block(at: Vector3, velocity: Vector3, half: float, width: float, id: int,
		facing: Vector3 = Vector3.ZERO) -> void:
	var fast: bool = Vector2(velocity.x, velocity.z).length() > 1.0
	for ahead: float in ([0.0, 0.5, 1.0] if fast else [0.0]):
		for found: Dictionary in net.near(at + velocity * ahead, 4.0):
			var lane: int = found["lane"]
			var block := Block.new()
			block.s = found["s"]
			block.half = half
			block.lateral = found["lateral"]
			block.width = width
			if facing != Vector3.ZERO:
				var heading: Vector3 = net.lanes[lane].heading(block.s)
				var along: float = minf(absf(Vector2(facing.x, facing.z).normalized().dot(Vector2(heading.x, heading.z))), 1.0)
				var across: float = sqrt(1.0 - along * along)
				block.half = half * along + width * across
				block.width = half * across + width * along
			block.speed = velocity.dot(net.lanes[lane].heading(block.s))
			block.id = id
			# Where it is about to be sideways, but no further along than it is now.
			if ahead > 0.0:
				block.s -= block.speed * ahead
			if not _blocks.has(lane):
				_blocks[lane] = []
			_blocks[lane].append(block)


func _think(v: TrafficVehicle, since: float) -> void:
	_extend(v)
	var kind: VehicleKinds.Kind = v.kind
	var lane: RoadNet.Lane = net.lanes[v.route[0]]
	var look: float = maxf(70.0, v.speed * v.speed / 4.0 + 30.0)
	var wanted: float = INF
	var tight: bool = false
	var bent: bool = false
	# Look-ahead distances increase, so each short lane needs crossing only once.
	var index: int = 0
	var there: RoadNet.Lane = lane
	var look_origin: float = v.s
	for ahead: float in [0.0, 7.0, 15.0, 25.0, 38.0, 55.0, 75.0]:
		while look_origin + ahead > there.length and index < v.route.size() - 1:
			look_origin -= there.length
			index += 1
			there = net.lanes[v.route[index]]
		var at: float = look_origin + ahead
		var radius: float = there.radius_at(at)
		tight = tight or ahead <= 25.0 and radius < TIGHT
		bent = bent or ahead <= 25.0 and radius < TIGHT_LONG
		var bend: float = TrafficDriver.wanted(kind, there.kind, radius, there.grade_at(at))
		wanted = minf(wanted, sqrt(bend * bend + 2.4 * ahead))
	wanted = maxf(wanted * v.eagerness, 2.5)
	var makes_room: bool = _hears_siren(v)
	# But nobody dawdles in a junction or just before one: that would hold up the siren too.
	if makes_room and v.holds.is_empty() and lane.node < 0 and lane.length - v.s > 35.0:
		wanted = minf(wanted, CREEPS)
	var passing: bool = v.passing_left > 0.0
	if v.over:
		wanted = overtaking.go_on(self, v, wanted)
	elif passing:
		wanted = minf(wanted, 4.5)
	var a: float = clampf(kind.accel * (1.0 - pow(v.speed / wanted, 4.0)), -3.0, kind.accel)
	v.gap = INF
	v.gap_speed = 0.0

	var obstacle_room: float = INF ## to the nearest thing that could be driven round
	var obstacle: Array = []
	var stander: float = INF ## m to somebody, the player for one, who stands in this lane
	var offset: float = -v.s
	var swerve: float = 0.0
	var wide: float = 0.0
	var may_swerve: bool = v.trailer == null and v.passing_left <= 0.0 and v.stopping <= 0.0 and v.signal_pull == 0 \
			and lane.node < 0
	for lane_id: int in v.route:
		if offset > look:
			break
		for other: TrafficVehicle in _occupants[lane_id]:
			if other == v:
				continue
			var span: Array = _span(other, lane_id)
			if span.is_empty():
				continue
			# Being overtaken: nobody speeds up then, and room is made when somebody comes the other way.
			if other.over and not other.over_back and not v.over and offset + span[1] > -v.back and offset + span[0] < v.front + 10.0:
				a = minf(a, -2.0 if other.hurry and v.speed > 3.0 else 0.0)
			# A slower boda ahead or alongside: out a little to the right, if that is enough.
			if may_swerve and (v.siren and not other.siren or other.kind.group == &"boda" and kind.group != &"boda") \
					and offset + span[0] - v.front < 45.0 and offset + span[1] > -v.back \
					and (v.swerving or other.speed < wanted - 1.0):
				var shift: float = span[2] + (kind.width + span[3]) * 0.5 + 0.35
				if shift > 0.0 and shift <= (lane.offset + 0.7 if v.siren else SWERVE):
					wide = maxf(wide, shift)
			# Into a tight bend one after the other: who has his nose behind falls back.
			var long: bool = bent and maxf(other.kind.length, kind.length) > 7.0
			var in_file: bool = (tight or long) and (kind.group == &"boda") != (other.kind.group == &"boda") and lane_id != other.twin \
					and other.speed > 0.5 and other.passing_left <= 0.0 and not passing
			if in_file and offset + span[0] < v.front and offset + span[1] > -v.back:
				if offset + span[1] > v.front and v.speed > maxf(other.speed - 2.5, 1.0):
					a = minf(a, -2.5)
				continue
			if offset + (span[0] + span[1]) * 0.5 <= 0.0:
				continue
			var room: float = offset + span[0] - v.front
			var lat: float = v.lateral if room < 1.5 else v.lateral_target
			var clear: bool = absf(span[2] - lat) >= (kind.width + span[3]) * 0.5 + 0.25 and not in_file \
					and not (other.over_back and room > 0.0) # who falls back is let in
			var still: bool = other.stopping > 0.0 or other.halt > 0.0
			# A boda does not go by on the inside of anything: it stays behind what is ahead, gently
			# if it is off to one side of it. Not for what is stopped or working its way round
			# something: that would leave both waiting.
			if clear and (kind.group != &"boda" or room < 0.0 or still or other.speed < 2.0 or other.passing_left > 0.0):
				continue
			var response: float = TrafficDriver.toward(v.speed, wanted, kind.accel, kind.brake, room, span[4],
					v.headway, 4.5 if still else 2.2)
			if clear:
				response = maxf(response, -2.0)
			a = minf(a, response)
			if room < v.gap:
				v.gap = room
				v.gap_speed = span[4]
			if still and room < obstacle_room:
				obstacle_room = room
				obstacle = [offset + span[1], span[2], span[3]]
		for block: Block in _blocks.get(lane_id, []):
			var centre: float = offset + block.s
			if centre <= 0.0:
				continue
			var room: float = centre - block.half - v.front
			var lat: float = v.lateral if room < 1.5 else v.lateral_target
			var reach: float = kind.width * 0.5 + block.width + 0.35
			# Somebody off to the right of the way: ease over towards the verge and go by gently.
			var shift: float = reach - block.lateral
			if may_swerve and lane_id == v.route[0] and shift <= SWERVE and block.lateral > 0.3 and room < 45.0 \
					and centre + block.half > -v.back and block.speed > -0.5:
				swerve = maxf(swerve, shift + 0.1)
				if absf(block.lateral - v.lateral) >= reach - 0.1:
					a = minf(a, TrafficDriver.toward(v.speed, maxf(block.speed + 5.0, 8.0), kind.accel, kind.brake,
							INF, 0.0, v.headway, 2.0))
					continue
			elif absf(block.lateral - lat) >= reach:
				continue
			if lane.rank >= 0 and lane_id == v.route[0] and not block.waits and absf(block.speed) < 0.5:
				stander = minf(stander, room)
				room = maxf(room - PULL_OUT, minf(room, 0.5))
			var response: float = TrafficDriver.toward(v.speed, wanted, kind.accel, kind.brake, room, block.speed,
					v.headway, 4.5)
			a = minf(a, response)
			if block.waits:
				continue
			if response < -3.5 and v.horn_wait <= 0.0 and v.speed > 3.0:
				_sound(v, 0.7)
			if v.flash_wait <= 0.0 and v.speed > 3.0 and (block.speed < -3.0 and room < FLASHES_AT
					or block.speed > 2.0 and room < HELD_AT and wanted > block.speed + HELD_BY):
				v.flash = FLASH_SECONDS
				v.flash_wait = _rng.randf_range(7.0, 14.0)
			if block.speed < 0.5 and room < obstacle_room:
				obstacle_room = room
				obstacle = [centre + block.half, block.lateral, block.width * 2.0]
		offset += net.lanes[lane_id].length

	if swerve > 0.0 or wide > 0.0:
		v.swerving = true
		v.lateral_target = v.home - swerve if swerve > 0.0 else wide
	elif v.swerving and may_swerve:
		v.swerving = false
		v.lateral_target = v.home
	if kind.group == &"boda":
		_keep_left(v)
	elif makes_room and may_swerve and not v.swerving and v.goal < 0:
		v.yields = true
		v.lateral_target = v.home - ASIDE
	elif v.yields:
		v.yields = false
		if v.passing_left <= 0.0 and not v.swerving:
			v.lateral_target = v.home
	if lane.rank >= 0:
		overtaking.choose_lane(self, v, wanted, since, stander)
	elif not v.over:
		overtaking.consider(self, v, wanted, since)
	a = minf(a, _junctions(v, wanted, look))
	a = minf(a, _crossings(v, wanted, since))
	a = minf(a, _cuts(v, wanted))
	a = minf(a, _passengers(v, wanted, since))
	a = minf(a, _to_goal(v, wanted))
	if v.halt > 0.0:
		a = -kind.brake
	v.accel = a
	v.signal_turn = _turn_signal(v)

	v.horn_wait -= since
	var waiting: bool = v.speed < 0.5 and not obstacle.is_empty() and obstacle_room < 9.0
	v.blocked = v.blocked + since if waiting else 0.0
	if v.blocked > 3.0 and v.horn_wait <= 0.0:
		_sound(v, 1.0)
	if v.blocked > 4.0 and v.halt <= 0.0 and v.passing_left <= 0.0:
		_start_passing(v, obstacle)


## Whether one with its siren on is near on this road, behind or coming: then everybody keeps to the left.
func _hears_siren(v: TrafficVehicle) -> bool:
	if v.siren or _sirens.is_empty():
		return false
	for n: int in range(_sirens.size() - 1, -1, -1):
		var other: TrafficVehicle = _sirens[n]
		if not other.siren or not vehicles.has(other):
			_sirens.remove_at(n)
			continue
		var apart: Vector3 = other.position - v.position
		if apart.length_squared() > HEARS * HEARS:
			continue
		var along: float = apart.dot(v.forward())
		var same: float = other.forward().dot(v.forward())
		if absf(same) > 0.7 and absf(apart.dot(v.basis.x)) < 9.0 and (along < 4.0 if same > 0.0 else along > -4.0):
			return true
	return false


## One of them drives with lights and siren from now on, or no longer.
func set_siren(v: TrafficVehicle, on: bool) -> void:
	v.siren = on
	if on and not _sirens.has(v):
		_sirens.append(v)


## Whoever has somewhere to be draws over to the left there and stays, where others can pass.
func _to_goal(v: TrafficVehicle, wanted: float) -> float:
	if v.goal < 0:
		return INF
	var room: float = v.goal_s - v.s
	for lane_id: int in v.route:
		if lane_id == v.goal:
			if room < 25.0 and v.passing_left <= 0.0 and not v.swerving:
				v.lateral_target = -0.7
			if room < 2.5 and v.speed < 0.6:
				v.halt = 1.0
			return TrafficDriver.toward(v.speed, wanted, v.kind.accel, v.kind.brake, maxf(room, 0.0), 0.0, 0.3, 0.5)
		room += net.lanes[lane_id].length
	return INF


## A boda rides along the left edge, and draws further over for something faster behind.
func _keep_left(v: TrafficVehicle) -> void:
	if v.down >= 0.0 or v.passing_left > 0.0 or v.swerving or v.signal_pull != 0 or v.stopping > 0.0 or v.halt > 0.0:
		return
	var lane: RoadNet.Lane = net.lanes[v.route[0]]
	v.home = BODA_HOME.get(lane.kind, -0.6)
	for other: TrafficVehicle in _occupants[v.route[0]]:
		if other == v or other.kind.pace <= v.kind.pace or other.signal_pull < 0:
			continue
		var span: Array = _span(other, v.route[0])
		if not span.is_empty() and span[1] > v.s - v.back - BODA_LET_BY and span[0] < v.s + v.front + 1.0:
			var aside: float = BODA_ASIDE.get(lane.kind, -1.1)
			# A trailer or a long body cuts in on a bend: right off on to the shoulder for one.
			if other.trailer != null or other.kind.length > 7.0:
				aside -= 0.7
			_move_over(v, aside) # not back into what it is just going round
			return
	_move_over(v, v.home)


## Sets a boda's lateral. It only comes back towards the middle with nothing beside it, and goes no further to the
## left than somebody who stands there leaves it.
func _move_over(v: TrafficVehicle, target: float) -> void:
	if target < v.lateral - 0.05:
		for other: TrafficVehicle in _occupants[v.route[0]]:
			if other == v:
				continue
			var span: Array = _span(other, v.route[0])
			if not span.is_empty() and span[2] < v.lateral and span[1] > v.s - v.back - 0.5 and span[0] < v.s + v.front + 1.0:
				target = maxf(target, minf(span[2] + (v.kind.width + span[3]) * 0.5 + 0.15, v.lateral))
	if target > v.lateral + 0.05:
		if v.lateral < v.home - 0.05 and _beside(v, target): # in the junction behind it, too
			v.lateral_target = v.lateral
			return
		for other: TrafficVehicle in _occupants[v.route[0]]:
			if other == v:
				continue
			var span: Array = _span(other, v.route[0])
			if not span.is_empty() and span[1] > v.s - v.back - 3.0 - other.speed * 1.5 and span[0] < v.s + v.front + 3.0:
				v.lateral_target = v.lateral
				return
	if absf(target - v.lateral) > 0.05 and _car_beside(v, signf(target - v.lateral)):
		v.lateral_target = v.lateral
		return
	v.lateral_target = target


## Whether the player's car is on that side of it, 1 the right, or so near before or behind that it would steer into it.
func _car_beside(v: TrafficVehicle, side: float) -> bool:
	for bike: Node3D in _bikes:
		var car: Car = bike as Car
		if car == null:
			continue
		var apart: Vector3 = car.global_position - v.position
		var along: float = apart.dot(v.forward())
		var across: float = apart.dot(v.basis.x) * side
		var half: float = car.spec.length * 0.5
		if absf(apart.y) < 2.0 and along < v.front + half + 3.0 and along > -v.back - half - 1.5 and across > 0.0 and across < 5.0:
			return true
	return false


## Whether anything, or its trailer, is alongside or coming up where a boda would be at `lateral`.
## By where they are in the world, so that lanes and junctions make no difference.
func _beside(v: TrafficVehicle, lateral: float) -> bool:
	var forward: Vector3 = v.forward()
	var right := Vector3(-forward.z, 0.0, forward.x)
	for other: TrafficVehicle in vehicles:
		if other == v or other.position.distance_squared_to(v.position) > 900.0:
			continue
		var parts: Array = [[other.position, other.front + other.back]]
		if other.trailer != null:
			parts.append([other.trailer_position, other.trailer.length])
		for part: Array in parts:
			var apart: Vector3 = (part[0] as Vector3) - v.position
			var along: float = apart.dot(forward)
			var there: float = apart.dot(right) + v.lateral
			var reach: float = (v.front + v.back + float(part[1])) * 0.5 + 0.8
			var closing: float = maxf(other.velocity.dot(forward) - v.speed, 0.0)
			if along < reach and along > -reach - closing * 1.5 and there > v.lateral \
					and there - lateral < (v.kind.width + other.kind.width) * 0.5 + 0.3:
				return true
	return false


## -1 or 1 when a turn left or right at a junction is coming or being made, else 0.
func _turn_signal(v: TrafficVehicle) -> int:
	var offset: float = -v.s
	for k: int in v.route.size():
		if offset - v.front > TURN_WARN:
			break
		var lane: RoadNet.Lane = net.lanes[v.route[k]]
		# A road that only bends, or comes to an end, is no junction.
		if lane.node >= 0 and net.node_degrees[lane.node] > 2:
			var out: RoadNet.Lane = net.lanes[lane.next[0]]
			var angle: float = lane.heading(0.0).signed_angle_to(out.heading(minf(8.0, out.length)), Vector3.UP)
			# Turning anticlockwise, seen from above, is turning left.
			if absf(angle) > TURN_ANGLE:
				return -1 if angle > 0.0 else 1
		offset += lane.length
	return 0


## The stretch of a lane that another vehicle takes up: rear, front, lateral, width, speed.
func _span(v: TrafficVehicle, lane_id: int) -> Array:
	if lane_id == v.twin:
		# Out in this lane to get round something: held clear as far as where it means to be back.
		var lane: RoadNet.Lane = net.lanes[v.route[0]]
		var scale: float = net.lanes[lane_id].length / lane.length
		var from: float = (lane.length - v.s - maxf(v.passing_left, 0.0) - v.front) * scale
		var to: float = (lane.length - v.s + v.back) * scale
		return [from, to, 2.0 * lane.offset - v.lateral, v.kind.width, 0.0]
	if lane_id == v.leaving:
		var on: float = v.s * net.lanes[lane_id].length / net.lanes[v.route[0]].length
		return [on - v.back, on + v.front, v.lateral + v.leaving_by, v.size.x, v.speed]
	var s: float = v.s
	if lane_id != v.route[0]:
		var index: int = v.past.find(lane_id)
		if index < 0:
			return _span_ahead(v, lane_id)
		for k: int in index + 1:
			s += net.lanes[v.past[k]].length
	return [s - v.back, s + v.front, v.lateral, v.size.x, v.speed]


## A lane the vehicle has yet to reach: only its nose may be there.
func _span_ahead(v: TrafficVehicle, lane_id: int) -> Array:
	var s: float = v.s
	for id: int in v.route:
		if id == lane_id:
			return [s - v.back, s + v.front, v.lateral, v.size.x, v.speed] if s + v.front > 0.0 else []
		s -= net.lanes[id].length
	return []


## Stops at a junction until it is this vehicle's turn.
func _junctions(v: TrafficVehicle, wanted: float, look: float) -> float:
	var here: RoadNet.Lane = net.lanes[v.route[0]]
	if not net.town and here.node >= 0 and not v.holds.has(here.id):
		_hold(v, here) # slid into it: the others have to know
	if not net.town and v.standing > 2.0 and v.route.size() > 1 and v.holds.has(v.route[1]) and _behind_one_waiting(v):
		for lane_id: int in v.route.slice(1):
			if v.holds.has(lane_id) and not v.past.has(lane_id):
				v.holds.erase(lane_id)
				_release(v, lane_id)
	var offset: float = -v.s
	for k: int in v.route.size():
		var lane: RoadNet.Lane = net.lanes[v.route[k]]
		if lane.node >= 0 and k > 0 and v.holds.has(lane.id) and not net.town:
			# Its turn, but the player comes: it still stops if it can.
			var left: float = offset - v.front
			if left > 0.0 and left < 60.0 and v.speed * v.speed / (2.0 * maxf(left - 0.5, 0.5)) < v.kind.brake \
					and _player_first(v, k, left):
				return TrafficDriver.toward(v.speed, wanted, v.kind.accel, v.kind.brake, maxf(left - STOP_BACK, 0.0), 0.0, 0.3, 0.8)
		if lane.node >= 0 and k > 0 and not v.holds.has(lane.id):
			var room: float = offset - v.front
			var back: float = _clear_of_cuts(v, net.lanes[v.route[k - 1]], room)
			if room > minf(look, v.speed * v.speed / 4.0 + (40.0 if v.siren else 14.0) + back):
				break
			if lights != null and not v.siren and lights.stops(v.route[k - 1]):
				# Whoever waits for a light asks for nothing, or those with a green one would wait for them; and there
				# is no need of another way.
				_leave_queue(v, lane.node)
				v.wants = []
				v.patience = v.standing + PATIENCE
				return TrafficDriver.toward(v.speed, wanted, v.kind.accel, v.kind.brake, room - lights.waits_at(v.route[k - 1]), 0.0, 0.3, 0.8)
			if not _request(v, k):
				if net.town and _think_again(v, k):
					break
				return TrafficDriver.toward(v.speed, wanted, v.kind.accel, v.kind.brake, room - STOP_BACK - back, 0.0, 0.3, 0.8)
		offset += lane.length
		if offset > look:
			break
	return INF


## Metres further back than the line that somebody waits before a junction, where a side road runs over the lane
## just there: whoever turns off into it could not get out of the junction.
func _clear_of_cuts(v: TrafficVehicle, approach: RoadNet.Lane, room: float) -> float:
	var back: float = 0.0
	if net.town:
		return back
	for cut: RoadNet.Cut in approach.cuts:
		var left: float = approach.length - cut.s # m of lane past it
		var wants: float = left + cut.clear - STOP_BACK
		if left < STOP_BACK + v.front + v.back + 2.5 and wants > back and room - STOP_BACK - wants > -0.5:
			back = wants
	return back


## Whether somebody in front in the same lane has yet to get their turn at the junction this one has its own
## for: it was ahead when it asked, or they came past at the line.
func _behind_one_waiting(v: TrafficVehicle) -> bool:
	var node: int = net.lanes[v.route[1]].node
	return _occupants[v.route[0]].any(func(other: TrafficVehicle) -> bool:
		return other != v and other.route[0] == v.route[0] and other.s > v.s and other.down < 0.0 \
				and not other.holds.any(func(id: int) -> bool: return net.lanes[id].node == node))


## Asks for the junction at route[k], and with it for those that follow so closely that nobody can
## wait between them: all of them at once or none, or two vehicles would each stand in the other's way.
func _request(v: TrafficVehicle, k: int) -> bool:
	v.wants = []
	if v.down >= 0.0:
		return false
	var connector: RoadNet.Lane = net.lanes[v.route[k]]
	var approach: int = v.route[k - 1]
	var first: int = k
	var chain: Array[RoadNet.Lane] = [connector]
	while k + 2 < v.route.size() and _too_short(v, net.lanes[v.route[k + 1]]):
		k += 2
		chain.append(net.lanes[v.route[k]])
	var node: int = connector.node
	var queue: Array = _queues.get_or_add(node, [])
	# Never ahead of somebody in front in the same lane, or each would wait for the other. But at a red light so many
	# bodas come past at the line that a car would never drive: it goes from beside them once it has waited for one.
	var past_bodas: bool = lights != null and lights.has(approach) and v.standing > PAST_BODAS and v.gap > 8.0
	for other: TrafficVehicle in _occupants[approach]:
		if past_bodas and other.kind.id == &"boda" and other.standing < v.standing:
			continue
		if other != v and other.route[0] == approach and other.down < 0.0 and (v.route[0] != approach or other.s > v.s) \
				and not other.holds.any(func(id: int) -> bool: return net.lanes[id].node == connector.node):
			# A boda has come past at the line. Its turn is given up until then, or a third would wait
			# for this one, the boda for the third, and nobody would ever drive.
			for n: int in range(queue.size() - 1, -1, -1):
				if queue[n][0] == v:
					queue.remove_at(n)
			if not net.town and v.number_at == node and other.number_at == node and other.number > v.number:
				# And the boda goes when this one would have: with a number of its own it would keep it here.
				other.number = v.number
				for n: int in queue.size():
					if queue[n][0] == other:
						var its: Array = queue.pop_at(n)
						its[3] = other.number
						queue.insert(_place_in(queue, other.number), its)
						break
			return false
	var mine: Array = []
	for entry: Array in queue:
		if entry[0] == v:
			mine = entry
	if mine.is_empty():
		# Whoever had to let a boda go first comes back to the place it had, not behind all who came since.
		if v.number_at != node:
			_asked += 1
			v.number = _asked
			v.number_at = node
		mine = [v, connector.id, chain[-1].id, v.number]
		queue.insert(_place_in(queue, v.number), mine)
	mine[1] = connector.id
	mine[2] = chain[-1].id
	if queue[0] != mine and (v.siren or not (queue[0][0] as TrafficVehicle).siren and _hears_siren(v)):
		# Everybody lets them through first, and whoever stands in their way before that.
		queue.erase(mine)
		queue.push_front(mine)
		mine[3] = 0
	if not _room_beyond(v, chain[-1]):
		return false
	if not net.town and _caught_behind(v, chain):
		return false
	if not net.town and _player_first(v, first, _way_to(v, first)):
		return false
	if chain.size() > 1 and v.route[0] == approach:
		for link: RoadNet.Lane in chain:
			v.wants.append(link.id)
	for link: RoadNet.Lane in chain:
		for entry: Array in (_holds.get_or_add(link.node, []) as Array).duplicate():
			if entry[0] != v and entry[1] != link.id and link.conflicts.has(entry[1]) and not _gives_up(entry[0], entry[1], v) \
					and not _lets_out(entry[0], v):
				return false
	# First come, first served, or the highway would never let the side road in. But whoever stands in a junction
	# already is let out of it; a town, where they look for another way instead, goes strictly by turns.
	var inside: bool = not net.town and (net.lanes[v.route[0]].node >= 0 or _too_short(v, net.lanes[v.route[0]]))
	for entry: Array in queue:
		if inside or entry[0] == v:
			break
		if entry[1] != connector.id and connector.conflicts.has(entry[1]) and _room_beyond(entry[0], net.lanes[entry[2]]) \
				and not _is_kept(entry, node):
			return false
	# And at those it goes on through, whoever asked there before it.
	for n: int in range(chain.size() if inside or net.town else 1, chain.size()):
		for entry: Array in _queues.get(chain[n].node, []):
			if entry[0] != v and entry[3] < mine[3] and entry[1] != chain[n].id and chain[n].conflicts.has(entry[1]) \
					and _room_beyond(entry[0], net.lanes[entry[2]]) and not _is_kept(entry, chain[n].node):
				return false
	if not inside and _someone_waits_longer(v, chain, mine[3]):
		return false
	v.wants = []
	v.number_at = -1
	for link: RoadNet.Lane in chain:
		_hold(v, link)
	return true


## Where in a queue somebody with this number belongs: behind all who asked before.
func _place_in(queue: Array, number: int) -> int:
	var place: int = queue.size()
	while place > 0 and queue[place - 1][3] > number:
		place -= 1
	return place


## Whether somebody who asked before has waited long for several junctions at once, one of these among them. A lorry
## with its trailer stands in the queue of the first only: at the others one after another would drive on before it,
## and it would never find all of them free.
func _someone_waits_longer(v: TrafficVehicle, chain: Array[RoadNet.Lane], number: int) -> bool:
	for other: TrafficVehicle in vehicles:
		if other == v or other.wants.is_empty() or other.number >= number or other.standing < DEADLOCK or other.down >= 0.0:
			continue
		if not chain.any(func(link: RoadNet.Lane) -> bool:
				return Array(other.wants).any(func(id: int) -> bool: return id != link.id and link.conflicts.has(id))):
			continue
		if _room_beyond(other, net.lanes[other.wants[-1]]) and not Array(other.wants).any(func(id: int) -> bool:
				return _is_kept([other, id], net.lanes[id].node)):
			return true
	return false


## Metres from the front of a vehicle to where the lane at route[k] begins.
func _way_to(v: TrafficVehicle, k: int) -> float:
	var way: float = -v.s - v.front
	for n: int in k:
		way += net.lanes[v.route[n]].length
	return way


## Whether the player comes along a road that has the right of way over route[k], and would be there before
## this one is across: those on the bigger road go first, and on the same road those who drive straight on.
func _player_first(v: TrafficVehicle, k: int, room: float) -> bool:
	var mine: RoadNet.Lane = net.lanes[v.route[k]]
	var approach: RoadNet.Lane = net.lanes[v.route[k - 1]]
	var across: float = (maxf(room, 0.0) + mine.length + v.back) / clampf(v.speed, 4.0, 9.0) + 1.5
	for bike: Node3D in _bikes:
		var velocity: Vector3 = _bike_velocity(bike)
		velocity.y = 0.0
		var speed: float = velocity.length()
		if speed < 3.0 or bike.global_position.distance_to(mine.points[0]) > speed * across + 30.0:
			continue
		for found: Dictionary in net.near(bike.global_position, 3.0):
			var lane: RoadNet.Lane = net.lanes[found["lane"]]
			if lane.id == approach.id or lane.heading(found["s"]).dot(velocity) < speed * 0.8:
				continue
			if lane.node == mine.node:
				if mine.conflicts.has(lane.id):
					return true
				continue
			if lane.node >= 0 or lane.length - found["s"] > speed * across:
				continue
			var on: RoadNet.Lane = _straight_on(lane)
			if on == null or on.node != mine.node or not mine.conflicts.has(on.id):
				continue
			var bigger: float = RoadNet.OFFSETS.get(lane.kind, 0.0) - RoadNet.OFFSETS.get(approach.kind, 0.0)
			if bigger > 0.1 or bigger > -0.1 and _bend_of(mine) > _bend_of(on) + 0.3:
				return true
	return false


## The way over the junction at the end of a lane that turns least.
func _straight_on(lane: RoadNet.Lane) -> RoadNet.Lane:
	var best: RoadNet.Lane = null
	for id: int in lane.next:
		if best == null or _bend_of(net.lanes[id]) < _bend_of(best):
			best = net.lanes[id]
	return best


## How far a way over a junction turns: 0 straight on, 1 at a right angle, 2 back again.
func _bend_of(connector: RoadNet.Lane) -> float:
	return 1.0 - connector.heading(0.0).dot(connector.heading(connector.length))


## Whether somebody shorter waits between two of these junctions, or is about to, with the next one still to
## ask for. Taken from behind them, it would never be given back: neither could move.
func _caught_behind(v: TrafficVehicle, chain: Array[RoadNet.Lane]) -> bool:
	for n: int in range(1, chain.size()):
		var between: int = chain[n - 1].next[0]
		for other: TrafficVehicle in _occupants[between]:
			if other == v or other.holds.any(func(id: int) -> bool: return net.lanes[id].node == chain[n].node):
				continue
			if other.route[0] == between or other.holds.any(func(id: int) -> bool: return net.lanes[id].next[0] == between):
				return true
	return false


func _hold(v: TrafficVehicle, connector: RoadNet.Lane) -> void:
	var queue: Array = _queues.get(connector.node, [])
	for n: int in range(queue.size() - 1, -1, -1):
		if queue[n][0] == v:
			queue.remove_at(n)
	if not v.holds.has(connector.id):
		v.idle = 0.0 # however long it waited for this, it has yet to have the time to drive off
		_holds.get_or_add(connector.node, []).append([v, connector.id])
		v.holds.append(connector.id)


## Two who stand and wait for each other: one has its turn at a junction that it cannot get to, for it stands behind
## the one who asks, or behind somebody who waits for that one. It loses it and asks again.
func _gives_up(other: TrafficVehicle, lane_id: int, asks: TrafficVehicle) -> bool:
	if net.town or asks.standing < DEADLOCK or other.idle < DEADLOCK \
			or other.down >= 0.0 or other.route[0] == lane_id or other.past.has(lane_id) or not other.holds.has(lane_id):
		return false
	# With it go its turns at all others that it has yet to reach: half a turn helps nobody and keeps others out.
	for held: int in other.holds.duplicate():
		if held != other.route[0] and not other.past.has(held):
			other.holds.erase(held)
			_release(other, held)
	return true


## Whether the next junction on somebody's way is one that the other has its turn at. Letting them across before
## that would keep both for ever.
func _waits_for_turn_of(waits: TrafficVehicle, other: TrafficVehicle) -> bool:
	for id: int in waits.route.slice(1):
		var node: int = net.lanes[id].node
		if node >= 0:
			return not waits.holds.has(id) and other.holds.any(func(held: int) -> bool: return net.lanes[held].node == node)
	return false


## Whether the one with the turn has stopped, short of it, for the very one who asks: that one stands with its nose
## where their lanes run over one another and has to go first.
func _lets_out(other: TrafficVehicle, asks: TrafficVehicle) -> bool:
	if net.town or asks.standing < DEADLOCK or other.idle < DEADLOCK or other.down >= 0.0:
		return false
	var before: float = -other.s - other.front
	for id: int in other.route:
		for cut: RoadNet.Cut in net.lanes[id].cuts:
			if cut.lane == asks.route[0] and before + cut.s > 2.5 and before + cut.s < maxf(CUT_BACK, cut.clear) + 3.0 \
					and asks.s + asks.front > cut.there - 2.5 and asks.s - asks.back < cut.there + 2.5:
				return true
		before += net.lanes[id].length
		if before > 23.0:
			break
	return false


## Whether somebody who stands in a junction keeps the one who waits there with this entry of its queue from going.
## Then the others need not wait for that one.
func _is_kept(entry: Array, node: int) -> bool:
	if net.town or (entry[0] as TrafficVehicle).standing < DEADLOCK:
		return false
	var way: RoadNet.Lane = net.lanes[entry[1]]
	return _holds.get(node, []).any(func(held: Array) -> bool:
		return held[0] != entry[0] and held[1] != entry[1] and (held[0] as TrafficVehicle).idle > DEADLOCK and way.conflicts.has(held[1]))


## Whether there is no room to wait on a lane between two junctions. In the country that depends on who asks: a
## lorry with its trailer would still stand in the one behind.
func _too_short(v: TrafficVehicle, lane: RoadNet.Lane) -> bool:
	return lane.short or not net.town and lane.length < v.front + v.back + STOP_BACK + SPARE


## A driver in a town who has waited long at a junction takes another way through it.
func _think_again(v: TrafficVehicle, k: int) -> bool:
	if v.standing < v.patience:
		v.patience = minf(v.patience, v.standing + PATIENCE)
		return false
	v.patience = v.standing + PATIENCE
	var given_up: Array = v.route.slice(k)
	if v.goal >= 0:
		return false # there is only the one way to where it is going
	v.route.resize(k)
	for lane_id: int in given_up:
		if not v.route.has(lane_id) and not v.past.has(lane_id) and lane_id != v.twin:
			_occupants[lane_id].erase(v)
	_leave_queues(v)
	_extend(v)
	return true


## Nobody enters a junction they would have to stand in.
func _room_beyond(v: TrafficVehicle, connector: RoadNet.Lane) -> bool:
	var out: int = connector.next[0]
	if not net.town and net.lanes[out].length < 40.0 and not net.lanes[out].next.is_empty() and not _fits_between(v, net.lanes[out]):
		return false
	for other: TrafficVehicle in _occupants[out]:
		if other == v or other.speed > 3.0:
			continue
		var span: Array = _span(other, out)
		if out == other.twin and other.standing > DEADLOCK and not net.town:
			# Pulled out and going nowhere: only where it stands is taken, not all the way it meant to go.
			var on: RoadNet.Lane = net.lanes[other.route[0]]
			span[0] = (on.length - other.s - other.front) * net.lanes[out].length / on.length
		if not span.is_empty() and span[0] < v.front + v.back + 3.0:
			return false
	return true


## Whether somebody can wait on a short lane between two junctions behind all who will have to wait there: those
## on it, and those who have their turn to drive onto it, unless they have it at the next one as well.
func _fits_between(v: TrafficVehicle, lane: RoadNet.Lane) -> bool:
	var taken: float = 0.0
	for other: TrafficVehicle in _occupants[lane.id]:
		if other == v or other.down >= 0.0:
			continue
		var at: int = other.route.find(lane.id)
		if at < 0 or at > 0 and not other.holds.has(other.route[at - 1]) or at + 1 < other.route.size() and other.holds.has(other.route[at + 1]):
			continue
		taken += other.front + other.back + 2.0
	return taken == 0.0 or taken + v.front + v.back + STOP_BACK + SPARE < lane.length


func _release(v: TrafficVehicle, connector: int) -> void:
	var holders: Array = _holds.get(net.lanes[connector].node, [])
	for i: int in range(holders.size() - 1, -1, -1):
		if holders[i][0] == v and holders[i][1] == connector:
			holders.remove_at(i)


func _leave_queues(v: TrafficVehicle) -> void:
	for node: int in _queues:
		_leave_queue(v, node)


func _leave_queue(v: TrafficVehicle, node: int) -> void:
	var queue: Array = _queues.get(node, [])
	for i: int in range(queue.size() - 1, -1, -1):
		if queue[i][0] == v:
			queue.remove_at(i)


## Gives way where the trail crosses, to a bike that is coming along it.
func _crossings(v: TrafficVehicle, wanted: float, since: float) -> float:
	v.yield_over -= since
	var offset: float = -v.s
	for k: int in mini(v.route.size(), 3):
		var lane: RoadNet.Lane = net.lanes[v.route[k]]
		for crossing: RoadNet.Crossing in lane.crossings:
			var room: float = offset + crossing.s - v.front - 3.5
			if room < -0.5 or room > 70.0 or not _bike_coming(crossing):
				continue
			# Too late to stop without standing on everything: carry on.
			if v.yield_time <= 0.0 and v.speed * v.speed / (2.0 * maxf(room, 0.1)) > 3.5:
				continue
			if v.yield_over > 0.0:
				return TrafficDriver.toward(v.speed, 3.0, v.kind.accel, v.kind.brake, INF, 0.0, v.headway, 2.0)
			v.yield_time += since
			if v.yield_time > 10.0:
				v.yield_over = 10.0
				v.yield_time = 0.0
			return TrafficDriver.toward(v.speed, wanted, v.kind.accel, v.kind.brake, room + 0.5, 0.0, 0.3, 1.0)
		offset += lane.length
		if offset > 70.0:
			break
	v.yield_time = 0.0
	return INF


## Where a side road runs over the highway without a junction, the side road waits until it is free. The
## highway only stops for whoever is on it already.
func _cuts(v: TrafficVehicle, wanted: float) -> float:
	var offset: float = -v.s
	for lane_id: int in v.route:
		var lane: RoadNet.Lane = net.lanes[lane_id]
		var from: int = 0
		while from < lane.cuts.size():
			# Both halves of the highway are crossed in one go.
			var to: int = from
			while to + 1 < lane.cuts.size() and lane.cuts[to + 1].s - lane.cuts[to].s < 16.0:
				to += 1
			var room: float = offset + lane.cuts[from].s - v.front - maxf(CUT_BACK, lane.cuts[from].clear)
			var stops: bool = room > -0.5 and room < CUT_SEEN and v.speed * v.speed / (2.0 * maxf(room, 0.5)) < v.kind.brake
			if stops:
				var gently: bool = v.speed * v.speed / (2.0 * maxf(room, 0.5)) < 2.4
				var seconds: float = (offset + lane.cuts[to].s + v.back + 2.0) / maxf(v.speed, 3.5) + 1.0
				for n: int in range(from, to + 1):
					if _cut_taken(v, lane.cuts[n], seconds, gently):
						return TrafficDriver.toward(v.speed, wanted, v.kind.accel, v.kind.brake, room + 0.5, 0.0, 0.3, 0.8)
			from = to + 1
		offset += lane.length
		if offset > CUT_SEEN:
			break
	return INF


func _cut_taken(v: TrafficVehicle, cut: RoadNet.Cut, seconds: float, gently: bool) -> bool:
	for other: TrafficVehicle in _occupants[cut.lane]:
		if other == v:
			continue
		var span: Array = _span(other, cut.lane)
		if span.is_empty() or span[0] > cut.there + 2.5:
			continue
		# Somebody has waited there for long: let across by whoever can stop for it without trouble.
		if not cut.yields and gently and other.standing > LET_ACROSS and span[1] > cut.there - maxf(CUT_BACK, cut.clear) - 3.0 \
				and not _waits_for_turn_of(other, v):
			return true
		if span[1] > cut.there - 2.5:
			return true
		# After a long wait a smaller gap has to do: those on the highway ease off for it.
		var enough: float = seconds + 1.5 if v.standing < 10.0 else seconds * (0.8 if v.standing < 22.0 else 0.5)
		if cut.yields and cut.there - span[1] < other.speed * enough + 4.0:
			return true
	if cut.yields:
		for block: Block in _blocks.get(cut.lane, []):
			var away: float = cut.there - block.s
			if absf(away) < block.half + 2.5 or away > 0.0 and block.speed > 0.5 and away < block.speed * (seconds + 1.5) + 4.0:
				return true
	return false


func _bike_coming(crossing: RoadNet.Crossing) -> bool:
	for bike: Node3D in _bikes:
		var to: Vector3 = crossing.at - bike.global_position
		to.y = 0.0
		var far: float = to.length()
		if far > 80.0:
			continue
		var on_line: bool = false
		for point: Vector3 in crossing.line:
			if absf(point.x - bike.global_position.x) < 9.0 and absf(point.z - bike.global_position.z) < 9.0:
				on_line = true
				break
		if not on_line:
			continue
		if far < 9.0:
			return true
		if bike is RigidBody3D:
			var closing: float = (bike as RigidBody3D).linear_velocity.dot(to / far)
			if closing > 2.0 and far / closing < 6.0:
				return true
	return false


## How far it is to the next stage on the way of a driver who can still brake for it, INF without one.
func _to_a_stage(v: TrafficVehicle) -> float:
	var before: float = -v.s
	for id: int in v.route:
		for s: float in net.lanes[id].halts:
			if before + s > maxf(v.speed * v.speed / 4.0, 3.0):
				return before + s
		before += net.lanes[id].length
	return INF


## Matatus and minibuses pull in for passengers now and then.
func _passengers(v: TrafficVehicle, wanted: float, since: float) -> float:
	if v.stopping > 0.0:
		v.stopping -= since
		v.signal_pull = -1 if v.stopping > 2.5 else 1
		if v.stopping <= 0.0 and not _clear_to_pull_out(v):
			v.stopping = 0.5
		if v.stopping <= 0.0:
			v.stopping = 0.0
			v.lateral_target = v.home
			v.stop_at = _rng.randf_range(250.0, 800.0)
			return INF
		return -v.kind.brake
	if v.stop_at < 0.0:
		return INF
	if net.lanes[v.route[0]].rank > 0 or v.leaving >= 0:
		v.stop_at = maxf(v.stop_at, 60.0) # not before it is at the verge
		return INF
	var soon: float = maxf(35.0, v.speed * v.speed / 3.0 + 10.0)
	if v.stop_at > soon or v.passing_left > 0.0:
		return INF
	var lane: RoadNet.Lane = net.lanes[v.route[0]]
	var staged: bool = net.has_stages and lane.kind == &"trunk" and v.kind.group != &"boda"
	if staged and not v.pulls_in:
		# Where a highway has stages, nobody stops for passengers anywhere else beside it.
		v.stop_at = minf(_to_a_stage(v), soon + 60.0)
		if v.stop_at > soon:
			return INF
	v.pulls_in = false
	# Not in a junction, on a crossing or in a bend; a little further on will do.
	if lane.node >= 0 or v.s < 25.0 or lane.length - v.s < v.stop_at + 25.0 or lane.radius_at(v.s + v.stop_at) < 60.0 \
			or lane.crossings.any(func(c: RoadNet.Crossing) -> bool: return absf(c.s - v.s - v.stop_at) < 25.0) \
			or (v.stop_at < v.speed * v.speed / 5.0 and v.signal_pull == 0):
		v.stop_at = 60.0
		# Giving up on a place to stop must not steer it back into a boda it is going round.
		if not v.swerving:
			v.lateral_target = v.home
		v.signal_pull = 0
		return INF
	if v.signal_pull == 0 and not _clear_to_pull_in(v):
		v.stop_at = 60.0
		return INF
	v.signal_pull = -1
	v.pulls_in = true
	v.lateral_target = -1.1 if lane.kind == &"trunk" else -0.8
	if v.kind.group == &"boda":
		# Right off onto the shoulder: a trailer going by cuts in.
		v.lateral_target = BODA_ASIDE.get(lane.kind, -1.1) - 0.5
	if v.speed < 0.6 and v.stop_at < (16.0 if staged else 2.0): # or behind another one at the stage
		v.pulls_in = false
		v.stopping = _rng.randf_range(5.0, 11.0)
		v.stop_at = -1.0
		return -v.kind.brake
	return TrafficDriver.toward(v.speed, wanted, v.kind.accel, v.kind.brake, v.stop_at + 0.5, 0.0, 0.3, 0.8)


## Nothing beside the place it would pull into. A boda beside a bus or matatu counts too: it has
## nowhere to go.
func _clear_to_pull_in(v: TrafficVehicle) -> bool:
	var lane_id: int = v.route[0]
	for other: TrafficVehicle in _occupants[lane_id]:
		if other == v or (v.kind.group != &"boda" and other.kind.group != &"boda"):
			continue
		var span: Array = _span(other, lane_id)
		if not span.is_empty() and span[1] > v.s - v.back - 8.0 and span[0] < v.s + v.front + 8.0:
			return false
	return true


## Nobody alongside, going by or close behind at speed.
func _clear_to_pull_out(v: TrafficVehicle) -> bool:
	var lane_id: int = v.route[0]
	for other: TrafficVehicle in _occupants[lane_id]:
		if other == v:
			continue
		var span: Array = _span(other, lane_id)
		if span.is_empty() or span[0] > v.s + v.front + 3.0:
			continue
		var behind: float = v.s - v.back - span[1]
		if behind > 8.0 + other.speed * 2.0:
			continue
		if (other.passing_left > 0.0 and (other.speed > 0.5 or span[1] > v.s - v.back)) \
				or (other.speed > 1.0 and span[1] > v.s - v.back - 8.0 - other.speed * 2.0):
			return false
	return true


func _sound(v: TrafficVehicle, seconds: float) -> void:
	v.horn = seconds
	v.horn_wait = 4.0 + _rng.randf() * 3.0


## Creeps round something that is not going to move, if the other lane is clear.
func _start_passing(v: TrafficVehicle, obstacle: Array) -> void:
	var lane: RoadNet.Lane = net.lanes[v.route[0]]
	if lane.node >= 0 or lane.twin < 0 or v.trailer != null:
		return
	# Out to whichever side of it needs less: a matatu at the verge is passed on the right.
	var side: float = obstacle[1] + (v.kind.width + obstacle[2]) * 0.5 + 0.55
	# It only moves sideways as it goes forward: there must be road enough to get out.
	if side > 2.0 * lane.offset + 0.4 or absf(side - v.lateral) > maxf(v.gap - 0.3, 0.0) * CRAB:
		return
	var far: float = obstacle[0]
	for block: Block in _blocks.get(v.route[0], []):
		if block.speed < 0.5 and block.s - v.s > far and block.s - v.s < far + 15.0:
			far = block.s - v.s + block.half
	var need: float = far + v.back + 5.0
	if v.s + need > lane.length - 4.0:
		return
	# Nor where a queue stands right beyond it: there would be no gap to come back into.
	for other: TrafficVehicle in _occupants[v.route[0]]:
		if other == v or other.speed > 3.0:
			continue
		var span: Array = _span(other, v.route[0])
		if not span.is_empty() and span[1] - v.s > far + 0.5 and span[0] - v.s < need + v.front:
			return
	for ahead: int in range(0, int(need) + 1, 6):
		if lane.radius_at(v.s + ahead) < 25.0:
			return
	var forward: Vector3 = lane.heading(v.s)
	var right := Vector3(-forward.z, 0.0, forward.x)
	var seconds: float = need / 3.0 + 3.0
	for other: TrafficVehicle in vehicles:
		if other == v:
			continue
		var rel: Vector3 = other.position - v.position
		var along: float = rel.dot(forward)
		var across: float = rel.dot(right) + v.lateral
		var coming: float = maxf(-other.velocity.dot(forward), 0.0)
		# Anyone out to the right: coming the other way, or already passing from behind.
		if across > 1.0 and across < 2.0 * lane.offset + 2.0 and along > -20.0 - maxf(other.velocity.dot(forward), 0.0) * 3.0 \
				and along < need + 20.0 + coming * seconds:
			return
	for bike: Node3D in _bikes:
		var rel: Vector3 = bike.global_position - v.position
		var wide: float = maxf(_bike_half(bike).y, 0.6) if bike is Car else 0.6
		if rel.dot(right) + v.lateral > side - v.kind.width * 0.5 - wide and rel.dot(right) < 2.0 * lane.offset + 2.0 \
				and rel.dot(forward) > -6.0 and rel.dot(forward) < need + 25.0:
			return
	v.lateral_target = side
	v.passing_left = need
	v.signal_pull = 1
	v.blocked = 0.0


# ----- moving -----

func _drive(v: TrafficVehicle, dt: float) -> void:
	v.speed = maxf(v.speed + v.accel * dt, 0.0)
	var ds: float = v.speed * dt
	if v.gap < INF:
		v.gap += maxf(v.gap_speed, 0.0) * dt
		if ds > v.gap - 0.3:
			ds = maxf(v.gap - 0.3, 0.0)
			v.speed = minf(v.speed, maxf(v.gap_speed, 0.0))
		v.gap -= ds
	v.braking = v.accel < -0.9 or (v.speed < 0.3 and v.stopping <= 0.0)
	v.halt = maxf(v.halt - dt, 0.0)
	v.touched = maxf(v.touched - dt, 0.0)
	v.horn = maxf(v.horn - dt, 0.0)
	v.flash = maxf(v.flash - dt, 0.0)
	v.flash_wait -= dt
	v.standing = v.standing + dt if v.speed < 0.2 else 0.0
	v.idle = minf(v.idle + dt, v.standing)
	v.odometer += ds
	if v.stop_at > 0.0:
		v.stop_at = maxf(v.stop_at - ds, 0.5)
	# From one lane to the next takes a couple of seconds, not the swing round something in the way.
	var changes: bool = v.leaving >= 0 or v.settled < 3.0 and v.lateral_target == v.home and net.lanes[v.route[0]].rank >= 0
	var across: float = move_toward(v.lateral, v.lateral_target, minf(ds * CRAB, dt * CHANGES) if changes else ds * CRAB)
	# Whatever it has in mind, a boda never comes over into something beside it.
	if v.kind.group != &"boda" or across <= v.lateral or not _beside(v, across):
		v.lateral = across
	if v.over:
		v.passing_left = maxf(v.passing_left - ds, 0.5) # it ends when the driver sees that he is past
	elif v.passing_left > 0.0:
		v.passing_left -= ds
		if v.passing_left <= 0.0:
			v.passing_left = 0.0
			v.lateral_target = v.home
			v.signal_pull = -1
	elif v.signal_pull != 0 and v.stopping <= 0.0 and v.lateral_target == v.home and absf(v.lateral - v.home) < 0.05:
		v.signal_pull = 0
	v.indicator = v.signal_pull if v.signal_pull != 0 else v.signal_turn
	# A warning to those who come up fast from behind. A turn or pulling out is shown instead of it.
	if v.kind.group in CRAWLERS:
		var climb: float = net.lanes[v.route[0]].grade_at(v.s)
		v.hazards = v.indicator == 0 and v.speed > 0.5 and climb > (0.02 if v.hazards else 0.03) \
				and v.speed < (CRAWL + 1.5 if v.hazards else CRAWL)
	if v.down >= 0.0:
		v.down += dt
		v.halt = 1000.0
		v.indicator = 0
		v.braking = false
	v.s += ds
	while v.s > net.lanes[v.route[0]].length:
		if v.route.size() < 2:
			v.s = net.lanes[v.route[0]].length
			v.speed = 0.0
			break
		v.s -= net.lanes[v.route[0]].length
		out_of_the_old(v)
		v.past.insert(0, v.route[0])
		if net.lanes[v.route[0]].node < 0:
			v.been.append(v.route[0])
			if v.been.size() > BEEN:
				v.been.remove_at(0)
		v.route.remove_at(0)
		_extend(v)
	# The tail leaves lanes behind, and junctions with it.
	var covered: float = v.s
	for k: int in v.past.size():
		if covered > v.back + 0.5:
			while v.past.size() > k:
				var left: int = v.past[-1]
				v.past.remove_at(v.past.size() - 1)
				_leave_lane(v, left)
			break
		covered += net.lanes[v.past[k]].length
	_claim_other_lane(v)
	if v.leaving >= 0 and absf(v.lateral - v.home) < 0.8:
		out_of_the_old(v)


## Puts a vehicle in the lane beside its own; it moves over as it drives on.
func change_lane(v: TrafficVehicle, to: int) -> void:
	var from: RoadNet.Lane = net.lanes[v.route[0]]
	var inwards: bool = to == from.inner
	out_of_the_old(v)
	_leave_queues(v)
	for lane_id: int in v.route:
		if not v.past.has(lane_id):
			_occupants[lane_id].erase(v)
	v.s *= net.lanes[to].length / from.length
	v.route = PackedInt32Array([to])
	v.leaving = from.id
	v.leaving_by = RoadNet.LANE if inwards else -RoadNet.LANE
	v.lateral -= v.leaving_by
	v.lateral_target = v.home
	v.signal_pull = 1 if inwards else -1
	v.swerving = false
	v.settled = 0.0
	for lane_id: int in [to, from.id]:
		if not _occupants[lane_id].has(v):
			_occupants[lane_id].append(v)
	_extend(v)


func out_of_the_old(v: TrafficVehicle) -> void:
	if v.leaving >= 0 and not v.route.has(v.leaving) and not v.past.has(v.leaving):
		_occupants[v.leaving].erase(v)
	v.leaving = -1


func _leave_lane(v: TrafficVehicle, lane_id: int) -> void:
	if not v.route.has(lane_id) and not v.past.has(lane_id):
		_occupants[lane_id].erase(v)
	# Given back even if the way ahead comes round to it again: it is asked for again then.
	if v.holds.has(lane_id) and v.route[0] != lane_id and not v.past.has(lane_id):
		v.holds.erase(lane_id)
		_release(v, lane_id)


func _claim_other_lane(v: TrafficVehicle) -> void:
	var lane: RoadNet.Lane = net.lanes[v.route[0]]
	# Whoever has stood a while with no more than a mirror over the middle lets the others squeeze by.
	var most: float = SQUEEZE if v.standing > DEADLOCK and not net.town else 0.1
	var over: bool = lane.node < 0 and lane.twin >= 0 and v.lateral + v.kind.width * 0.5 > lane.offset + most
	var want: int = lane.twin if over else -1
	if want == v.twin:
		return
	if v.twin >= 0 and not v.route.has(v.twin) and not v.past.has(v.twin):
		_occupants[v.twin].erase(v)
	v.twin = want
	if want >= 0 and not _occupants[want].has(v):
		_occupants[want].append(v)


## Chooses the way ahead far enough to see and stop on.
func _extend(v: TrafficVehicle) -> void:
	var total: float = -v.s
	for lane_id: int in v.route:
		total += net.lanes[lane_id].length
	while total < 220.0 and v.route.size() < 40:
		var next: PackedInt32Array = net.lanes[v.route[-1]].next
		if next.is_empty():
			return
		if net.town:
			# Nobody goes round in circles while there is another way.
			var onward: Array = Array(next).filter(func(id: int) -> bool: return not v.route.has(net.lanes[id].next[0]) and not v.route.has(id))
			if not onward.is_empty() and net.lanes[v.route[-1]].node < 0:
				next = PackedInt32Array(onward)
		elif v.trailer != null:
			# A long lorry keeps to the highway while there is one to go on.
			var highway: Array = Array(next).filter(func(id: int) -> bool: return net.lanes[net.lanes[id].next[0] if net.lanes[id].node >= 0 else id].kind == &"trunk")
			if not highway.is_empty():
				next = PackedInt32Array(highway)
		if not net.town and next.size() > 1:
			# Nobody turns off only to come straight back out: a queue would wait for each of them twice.
			var onward: Array = Array(next).filter(func(id: int) -> bool: return not net.leads_nowhere(id))
			if not onward.is_empty():
				next = PackedInt32Array(onward)
			# Nor round and round the same few side roads: once they are full, each waits for the next for ever.
			onward = Array(next).filter(func(id: int) -> bool:
				var to: int = net.lanes[id].next[0] if net.lanes[id].node >= 0 and not net.lanes[id].next.is_empty() else id
				return not v.route.has(to) and not v.been.has(to))
			if not onward.is_empty():
				next = PackedInt32Array(onward)
		var pick: int = next[_rng.randi_range(0, next.size() - 1)]
		if not v.errand.is_empty():
			pick = v.errand[0]
			v.errand = v.errand.slice(1)
		elif v.goal >= 0:
			return
		v.route.append(pick)
		if v.id >= 0 and not _occupants[pick].has(v):
			_occupants[pick].append(v)
		total += net.lanes[pick].length


# ----- pose -----

## The point of the way driven at s along route[0]; negative is behind.
func path_point(v: TrafficVehicle, s: float, lateral: float) -> Vector3:
	var lane: RoadNet.Lane = net.lanes[v.route[0]]
	var k: int = 0
	while s < 0.0 and k < v.past.size():
		lane = net.lanes[v.past[k]]
		s += lane.length
		k += 1
	var j: int = 0
	while s > lane.length and k == 0 and j < v.route.size() - 1:
		s -= lane.length
		j += 1
		lane = net.lanes[v.route[j]]
	var heading: Vector3 = lane.heading(s)
	var p: Vector3 = lane.point(s)
	if s < 0.0 or s > lane.length:
		p += heading * (s - clampf(s, 0.0, lane.length))
	return p + Vector3(-heading.z, 0.0, heading.x) * lateral


func _pose(v: TrafficVehicle) -> void:
	var half: float = v.kind.wheelbase * 0.5
	var nose: Vector3 = path_point(v, v.s + half, v.lateral)
	var tail: Vector3 = path_point(v, v.s - half, v.lateral)
	# Lanes run straight between points two metres apart, over any kink in the ground. Close to a bike
	# that would show as tyres in the road or above it.
	if v.body != null:
		var on_bridge: bool = net.lanes[v.route[0]].raised
		for at: int in 2:
			var ground: float = float(_height.call(nose if at == 0 else tail))
			# On a bridge the ground is far below, and the lane says how high it is.
			if on_bridge and (nose if at == 0 else tail).y > ground + 1.0:
				continue
			if at == 0:
				nose.y = ground
			else:
				tail.y = ground
	v.position = (nose + tail) * 0.5
	var forward: Vector3 = (nose - tail).normalized()
	if forward.length_squared() > 0.5:
		var right: Vector3 = forward.cross(Vector3.UP).normalized()
		v.basis = Basis(right, right.cross(forward), -forward)
	v.velocity = -v.basis.z * v.speed
	if v.trailer != null:
		_pose_trailer(v)


## The trailer is pulled by its coupling and cuts inside a bend, but no more than a driver who
## swings wide would let it.
func _pose_trailer(v: TrafficVehicle) -> void:
	var coupling: Vector3 = v.position + v.basis * v.fifth
	var ground := Vector3(coupling.x, coupling.y - v.fifth.y, coupling.z)
	var along: float = v.s - v.fifth.z - v.trailer_reach
	var on_path: Vector3 = path_point(v, along, v.lateral)
	if v.trailer_axle == Vector3.INF:
		v.trailer_axle = on_path
	var axle: Vector3 = v.trailer_axle
	for pass_index: int in 2:
		var pull: Vector3 = axle - ground
		pull.y = 0.0
		var flat: Vector3 = ground + pull.normalized() * v.trailer_reach
		# Nearest of the path about where the axle is.
		var best: Vector3 = on_path
		var best_d: float = INF
		var p: Vector3 = path_point(v, along - 4.0, v.lateral)
		for k: int in range(-1, 3):
			var q: Vector3 = on_path if k == 0 else path_point(v, along + k * 2.0, v.lateral)
			var c: Vector3 = Geometry3D.get_closest_point_to_segment(Vector3(flat.x, p.y, flat.z), p, q)
			var d: float = Vector2(c.x - flat.x, c.z - flat.z).length()
			if d < best_d:
				best_d = d
				best = c
			p = q
		axle = Vector3(flat.x, best.y, flat.z)
		if best_d <= 0.8:
			break
		axle.x = best.x + (flat.x - best.x) * 0.8 / best_d
		axle.z = best.z + (flat.z - best.z) * 0.8 / best_d
	v.trailer_axle = axle
	var forward: Vector3 = (ground - axle).normalized()
	var right: Vector3 = forward.cross(Vector3.UP).normalized()
	v.trailer_basis = Basis(right, right.cross(forward), -forward)
	v.trailer_position = coupling - v.trailer_basis * v.hitch


# ----- bikes -----

## A driver who has touched a bike brakes and stays.
func _touching_bikes() -> void:
	for bike: Node3D in _bikes:
		var at: Vector3 = bike.global_position
		for v: TrafficVehicle in vehicles + parked:
			if v.position.distance_squared_to(at) > 400.0 or v.down >= 0.0:
				continue
			if bike is CharacterBody3D:
				_touching_walker(v, bike as CharacterBody3D)
				continue
			var car: Car = bike as Car
			var itself: bool = _car_touches(v.basis, v.position, v.size, car) if car != null else _overlaps(v.basis, v.position, v.size, at)
			if itself or (v.trailer != null and (_car_touches if car != null else _overlaps).call(v.trailer_basis,
					v.trailer_position + v.trailer_basis.z * trailer_middle(v.trailer),
					Vector3(v.trailer.width, v.trailer.height, v.trailer.length), car if car != null else at)):
				if v.kind.group == &"boda":
					var theirs: Vector3 = (bike as RigidBody3D).linear_velocity if bike is RigidBody3D else Vector3.ZERO
					if (v.velocity - theirs).length() > KNOCK:
						knock_over(v)
						continue
				# Whoever only leans on it from behind, as in a queue, does not hold it up a second time; nor
				# does whoever stands against its trailer, which draws away from them.
				var leans: bool = v.touched > 0.0 and ((at - v.position).dot(v.forward()) < -v.back \
						and (v.velocity - _bike_velocity(bike)).length() < LEANS
						or not itself and _bike_velocity(bike).length() < LEANS)
				v.touched = TOUCHED
				if leans:
					continue
				if v.halt <= 0.0:
					_sound(v, 1.2)
					# A car is not thrown: its body and the vehicle's push each other as they are.
					if car == null:
						_throw(v, bike as RigidBody3D)
				v.halt = 4.0
				v.passing_left = 0.0
				v.lateral_target = v.lateral
				v.signal_pull = 0


## Somebody on foot can lean on a vehicle that stands; one that moves hits them, and stops.
func _touching_walker(v: TrafficVehicle, walker: CharacterBody3D) -> void:
	var local: Vector3 = walker.global_position - v.position
	if v.speed < 0.5 or local.y < -1.5 or local.y > v.size.y or absf(local.dot(v.basis.x)) > v.size.x * 0.5 + 0.38 \
			or absf(local.dot(v.basis.z)) > v.size.z * 0.5 + 0.4:
		return
	if v.halt <= 0.0:
		_sound(v, 1.2)
		struck_walker.emit(walker, v.speed, v.forward() + v.basis.x * signf(local.dot(v.basis.x)) * 0.8)
	v.halt = 4.0
	v.speed = minf(v.speed, 1.0)
	v.passing_left = 0.0
	v.lateral_target = v.lateral


## A boda goes down on its left side and stays there, its people sat on the verge beside it. It is
## taken away once nobody can see it, like anything else that has stood too long.
func knock_over(v: TrafficVehicle) -> void:
	v.down = 0.0
	v.fell_at = v.lateral
	v.halt = 1000.0
	v.speed *= 0.3
	v.stopping = 0.0
	v.stop_at = -1.0
	v.passing_left = 0.0
	v.signal_pull = 0
	v.indicator = 0
	v.lateral_target = v.lateral
	v.size.y = 0.55
	# Whoever lies before a junction does not keep the others out of it.
	for lane_id: int in v.holds.duplicate():
		if lane_id != v.route[0] and not v.past.has(lane_id):
			v.holds.erase(lane_id)
			_release(v, lane_id)
	_leave_queues(v)
	# Made again, low, so that nothing is left standing in the air.
	if v.body != null:
		v.body.queue_free()
		v.body = null


## Whoever was knocked over gets up after a while and rides on, or they would close their lane for as long as
## the player is about. If somebody stands against the boda, who may be waiting for just that, it is walked
## clear of them first.
func _up_again(dt: float) -> void:
	for v: TrafficVehicle in vehicles:
		if v.down < LIES or v.speed > 0.1:
			continue
		var against: Node3D = null
		for bike: Node3D in _bikes:
			var car: Car = bike as Car
			if _car_touches(v.basis, v.position, Vector3(v.size.x, v.kind.height, v.size.z), car) if car != null \
					else bike.global_position.distance_squared_to(v.position) < 4.0:
				against = bike
				break
		if against != null:
			_walk_clear(v, against, dt)
			continue
		v.down = -1.0
		v.halt = 0.0
		v.standing = 0.0
		v.size.y = v.kind.height
		if v.body != null:
			v.body.queue_free()
			v.body = null
		# Drawn anew: the fallen one has other meshes.
		if v.view != null:
			v.view.queue_free()
			_show(v)


## Away from them, but neither far off the road nor over its middle.
func _walk_clear(v: TrafficVehicle, them: Node3D, dt: float) -> void:
	var lane: RoadNet.Lane = net.lanes[v.route[0]]
	var right: bool = (them.global_position - v.position).dot(v.basis.x) < -0.3
	var to: float = v.fell_at - (WALKS_FAR if them is Car else WALKS_MOST)
	if right:
		to = v.fell_at + WALKS_MOST
		if lane.twin >= 0:
			to = maxf(minf(to, lane.offset - v.kind.width * 0.5), v.lateral)
		if _beside(v, move_toward(v.lateral, to, WALKS * dt)):
			return
	v.lateral = move_toward(v.lateral, to, WALKS * dt)
	v.lateral_target = v.lateral


static func _overlaps(basis: Basis, position: Vector3, size: Vector3, at: Vector3) -> bool:
	var local: Vector3 = at - position
	return absf(local.dot(basis.x)) < size.x * 0.5 + 0.45 and absf(local.dot(basis.z)) < size.z * 0.5 + 0.9 \
			and local.y > -1.5 and local.y < size.y


## Whether a car's rectangle on the ground is as near as touching a vehicle's.
static func _car_touches(basis: Basis, position: Vector3, size: Vector3, car: Car) -> bool:
	var apart: Vector3 = car.global_position - position
	if apart.y < -1.5 or apart.y > size.y:
		return false
	var theirs: Array[Vector2] = [Vector2(basis.x.x, basis.x.z).normalized(), Vector2(basis.z.x, basis.z.z).normalized()]
	var ours: Array[Vector2] = [Vector2(car.global_basis.x.x, car.global_basis.x.z).normalized(),
			Vector2(car.global_basis.z.x, car.global_basis.z.z).normalized()]
	var half: Vector2 = Vector2(size.x, size.z) * 0.5 + Vector2(0.15, 0.15)
	var mine: Vector2 = Vector2(car.spec.width, car.spec.length) * 0.5
	var flat := Vector2(apart.x, apart.z)
	for axis: Vector2 in theirs + ours:
		var reach: float = half.x * absf(axis.dot(theirs[0])) + half.y * absf(axis.dot(theirs[1])) \
				+ mine.x * absf(axis.dot(ours[0])) + mine.y * absf(axis.dot(ours[1]))
		if absf(flat.dot(axis)) > reach:
			return false
	return true


## A hard knock: the bike goes up and out of the vehicle's way, not under its wheels, and the
## driver loses speed with the blow.
func _throw(v: TrafficVehicle, bike: RigidBody3D) -> void:
	if bike == null or (v.velocity - bike.linear_velocity).length() < 4.0:
		return
	var side: float = signf((bike.global_position - v.position).dot(v.basis.x))
	var push: Vector3 = v.basis.x * (side if side != 0.0 else -1.0) * 3.0 + Vector3.UP * 1.8
	# Run into from behind it is carried forward too; riding into a standing lorry only bounces off.
	push += v.forward() * maxf(v.speed - maxf(bike.linear_velocity.dot(v.forward()), 0.0), 0.0) * 0.4
	bike.apply_central_impulse(push * bike.mass)
	v.speed *= 0.6


func _update_bodies() -> void:
	for v: TrafficVehicle in vehicles + parked:
		var near: bool = false
		for bike: Node3D in _bikes:
			near = near or bike.global_position.distance_squared_to(v.position) < BODY_REACH * BODY_REACH
		if not near:
			if v.body != null:
				v.body.queue_free()
				v.body = null
			if v.trailer_body != null:
				v.trailer_body.queue_free()
				v.trailer_body = null
			continue
		var at := Transform3D(v.basis, v.position)
		if v.body == null:
			v.body = _body(v.kind, at, false, v.size.y)
		else:
			v.body.global_transform = at
		if v.trailer != null:
			var behind := Transform3D(v.trailer_basis, v.trailer_position)
			if v.trailer_body == null:
				v.trailer_body = _body(v.trailer, behind, true)
			else:
				v.trailer_body.global_transform = behind


func _body(kind: VehicleKinds.Kind, at: Transform3D, trailer: bool, height: float = -1.0) -> AnimatableBody3D:
	var tall: float = height if height > 0.0 else kind.height
	var body := AnimatableBody3D.new()
	body.name = "Body_%s" % kind.id
	body.collision_layer = LAYER
	body.collision_mask = 0
	body.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	body.transform = at
	# Low, or a bike lying down would slide in underneath.
	var clearance: float = 0.9 if trailer else 0.12
	var middle: float = trailer_middle(kind) if trailer else 0.0
	_box(body, Vector3(kind.width, tall - clearance, kind.length), Vector3(0.0, (tall + clearance) * 0.5, middle))
	if trailer:
		# The wheels and what hangs round them.
		_box(body, Vector3(kind.width, 1.0, 3.8), Vector3(0.0, 0.6, 0.0))
	add_child(body)
	return body


static func _box(body: AnimatableBody3D, size: Vector3, at: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var node := CollisionShape3D.new()
	node.shape = shape
	node.position = at
	body.add_child(node)


## The middle of a trailer's length, in its own space: its origin is under its axles.
static func trailer_middle(kind: VehicleKinds.Kind) -> float:
	return kind.coupling.z - OVER_HITCH + kind.length * 0.5


# ----- seeing and hearing -----

## Whether a bike is coming up to a place where its line crosses a road.
func crossing_ahead(bike: Node3D) -> bool:
	var at: Vector3 = bike.global_position
	var velocity: Vector3 = (bike as RigidBody3D).linear_velocity if bike is RigidBody3D else Vector3.ZERO
	var forward: Vector3 = velocity if velocity.length_squared() > 4.0 else -bike.global_basis.z
	for lane: RoadNet.Lane in net.lanes:
		for crossing: RoadNet.Crossing in lane.crossings:
			var to: Vector3 = crossing.at - at
			to.y = 0.0
			if to.length() > WARN or to.dot(forward) <= 0.0:
				continue
			for point: Vector3 in crossing.line:
				if absf(point.x - at.x) < 9.0 and absf(point.z - at.z) < 9.0:
					return true
	return false


func _warn() -> void:
	var show: bool = not _bikes.is_empty() and is_instance_valid(_bikes[0]) and crossing_ahead(_bikes[0])
	if _warning == null:
		if not show:
			return
		_warning = CanvasLayer.new()
		_warning.name = "Warning"
		var label := Label.new()
		label.text = "ROAD CROSSING AHEAD - TRAFFIC"
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		label.offset_top = 150.0
		label.add_theme_font_size_override(&"font_size", 34)
		label.add_theme_color_override(&"font_color", Color(1.0, 0.8, 0.15))
		label.add_theme_color_override(&"font_outline_color", Color(0.1, 0.05, 0.0))
		label.add_theme_constant_override(&"outline_size", 10)
		_warning.add_child(label)
		add_child(_warning)
	_warning.visible = show


func _process(delta: float) -> void:
	if racing:
		_warn()
	if vehicles.is_empty() and parked.is_empty():
		if _audio != null:
			_audio.update([], Vector3.ZERO, delta)
		return
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null or not drawing:
		return
	var eye: Vector3 = camera.global_position
	var lag: float = (1.0 - Engine.get_physics_interpolation_fraction()) / Engine.physics_ticks_per_second
	for v: TrafficVehicle in vehicles:
		if v.view != null:
			if not v.route.is_empty():
				v.rough = ROUGH.get(net.lanes[v.route[0]].kind, 1.5)
			(v.view as VehicleView).show_vehicle(v, eye.distance_to(v.position), v.velocity * (v.age - lag), delta)
	_update_parked_views(eye, delta)
	if _audio == null:
		_audio = TrafficAudio.new()
		_audio.name = "Sound"
		add_child(_audio)
		_dust = TrafficDust.new()
		_dust.name = "Dust"
		add_child(_dust)
	_audio.update(vehicles, eye, delta)
	_dust.update(vehicles, net, eye)


## Several bikes at a stage cross the visibility boundary together. Build one view
## per frame, nearest first. Recheck distance each frame in case the camera moved.
func _update_parked_views(eye: Vector3, delta: float) -> void:
	var nearest: TrafficVehicle = null
	var reach: float = BodaStages.SHOWN * BodaStages.SHOWN
	var hide_at: float = BodaStages.SHOWN + 30.0
	var frame: int = Engine.get_process_frames()
	for v: TrafficVehicle in parked:
		if v.down >= 0.0:
			v.down += delta
		var distance_sq: float = eye.distance_squared_to(v.position)
		if v.view == null:
			if distance_sq < reach:
				nearest = v
				reach = distance_sq
		elif distance_sq > hide_at * hide_at:
			v.view.queue_free()
			v.view = null
		elif v.down >= 0.0:
			(v.view as VehicleView).show_vehicle(v, sqrt(distance_sq), Vector3.ZERO, delta)
		elif (frame + v.id) % PARKED_LOOK == 0:
			# One that stands there looks the same from frame to frame: now and then will do for its lamps.
			(v.view as VehicleView).show_vehicle(v, sqrt(distance_sq), Vector3.ZERO, delta * PARKED_LOOK)
	if nearest != null and is_inside_tree() and not BodaMeshes.baking():
		_show(nearest)
		(nearest.view as VehicleView).show_vehicle(nearest, sqrt(reach), Vector3.ZERO, delta)
