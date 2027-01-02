class_name RegionMap
extends Node3D
## One real place in Kenya, built from the files in world/places/<id>: place.json says how it is made
## and looks, map_data is what source/bake.js made of it (heights: U.S. Geological Survey SRTM; roads:
## © OpenStreetMap contributors). Offers the same queries as MaiMahiu.
##
## +X is east and -Z is north, one unit is one metre, the origin is the middle of the place. offset()
## says where that is in the frame all places share, so that neighbours can be joined.
##
## One height grid with 1 m posts feeds the queries, the collision tiles and the drawn terrain, all
## split into triangles along the same diagonal.

const PLACES: String = "res://world/places"
const TEXTURE_DIR: String = "res://world/mai_mahiu/textures"
const REGION: int = 1024 ## a place measures whole Terrain3D regions
const SPAWN_AT: float = 10.0 ## metres along the trail
const PRIMED: float = 300.0 ## m round the player where all grows before the place is seen

## Texture slot: name of the packed set and the metres one copy covers.
const TEXTURES: Array[Array] = [
	["hardpack", 3.2], ["murram", 3.6], ["gravel", 2.6], ["litter", 3.4],
	["rock_wall", 7.0], ["tarmac", 3.0], ["dust", 4.0], ["rock_ledge", 5.0],
]
## Open grassland: dry thatch between the tufts close by, and from where the tufts are no longer
## drawn on the ground itself takes the colour of the standing grass.
const _SWARD: String = """
		{
			float open = smoothstep(0.6, 3.0, min(dirt_edge, tar_edge) + (fine - 0.5) * 2.0) * (1.0 - smoothstep(0.35, 0.8, cover.r));
			float drift = texture(noise_texture, v_vertex.xz * 0.0047).r;
			vec3 straw = %s * (0.5 + 0.45 * broad + 0.3 * fine + 0.25 * drift);
			straw = mix(straw, straw * vec3(0.72, 0.86, 0.6), smoothstep(0.5, 0.75, drift) * 0.7);
			straw = mix(straw, vec3(0.115, 0.15, 0.035) * (0.55 + 0.5 * broad + 0.3 * fine), (1.0 - smoothstep(%.1f, %.1f, v_vertex.y + 3.0 * drift)) * 0.85);
			vec3 thatch = lum * %s;
			mat.albedo_height.rgb = mix(mat.albedo_height.rgb, thatch, 0.75 * open);
			mat.albedo_height.rgb = mix(mat.albedo_height.rgb, straw / max(color_map.rgb, vec3(0.3)), open * smoothstep(25.0, 130.0, eye) * 0.92);
		}
"""

## The reeds of a swamp beyond where each is drawn: the map data marks it in the fourth channel of the tint.
const _MARSH: String = """
		{
			vec3 reeds = vec3(0.07, 0.15, 0.028) * (0.5 + 0.55 * broad + 0.45 * fine);
			mat.albedo_height.rgb = mix(mat.albedo_height.rgb, reeds / max(color_map.rgb, vec3(0.3)), smoothstep(0.62, 0.85, color_map.a + (fine - 0.5) * 0.2) * smoothstep(20.0, 110.0, eye));
		}
"""

## Bare rock faces in the place's own colours, "wall" of the look: [rock, rust]. What is read by east and north alone
## runs down a wall in streaks, as the water does.
const _WALL: String = """
		{
			float face = 1.0 - abs(normalize(cross(dFdx(v_vertex), dFdy(v_vertex))).y);
			vec3 stone = wall_colour(v_vertex, vec3(%.4f, %.4f, %.4f), vec3(%.4f, %.4f, %.4f), noise_texture) * (0.75 + 1.2 * lum);
			mat.albedo_height.rgb = mix(mat.albedo_height.rgb, stone / max(color_map.rgb, vec3(0.3)), smoothstep(0.17, 0.32, face + (fine - 0.5) * 0.12));
		}
"""

## Scree and snow high on a mountain, "alpine" of the look: {scree: [from, to], snow: [from, to], stone}.
const _ALPINE: String = """
		{
			vec3 seen = mat.albedo_height.rgb * max(color_map.rgb, vec3(0.3));
			seen = alpine_colour(seen, v_vertex, abs(normalize(cross(dFdx(v_vertex), dFdy(v_vertex))).y), vec2(%.1f, %.1f), vec2(%.1f, %.1f), vec3(%.4f, %.4f, %.4f) * (0.55 + 1.6 * lum), noise_texture);
			mat.albedo_height.rgb = seen / max(color_map.rgb, vec3(0.3));
		}
"""

## White sand by the sea, where the place's "lake" is one with a beach. "sandy" of the look: bare earth is sand everywhere.
const _BEACH: String = """{
		vec4 cover = texture(cover_map, (v_vertex.xz + vec2(2048.5)) / 4096.0);
		float dirt = cover.b * (255.0 / 32.0) - 4.0;
		float trodden = (1.0 - smoothstep(-0.6, 0.9, dirt + texture(noise_texture, v_vertex.xz * 0.19).r - 0.5));
		vec3 seen = mat.albedo_height.rgb * max(color_map.rgb, vec3(0.3));
		float lum = dot(mat.albedo_height.rgb, vec3(0.3, 0.6, 0.1));
		if (%s) {
			seen = mix(seen, sandy_colour(seen, v_vertex, noise_texture), smoothstep(0.3, 1.2, cover.a * (255.0 / 32.0) - 4.0));
		}
		vec3 sand = beach_colour(seen, v_vertex, %.2f, noise_texture) * (1.0 - 0.14 * trodden);
		seen = mix(seen, sand, smoothstep(0.3, 1.2, cover.a * (255.0 / 32.0) - 4.0));
		mat.albedo_height.rgb = seen / max(color_map.rgb, vec3(0.3));
	}
"""

static var comes_in: Vector2 = Vector2.INF ## where the player comes into the next place that is built, if known

static var whole: bool = false ## all of the ground on the graphics card at once, for comparing
var id: StringName
var _place: Dictionary = {}
var _info: Dictionary = {}
var _size: Vector2i = Vector2i.ZERO ## posts from west to east and from north to south
var _rivers: Rivers
var _islands: Array = [] ## see KerbIslands.plan; there once the planting is
var _half: Vector2 = Vector2.ZERO ## post (i, j) sits at (i, j) - _half metres
var _heights: PackedFloat32Array = [] ## row-major
var _spans: Array = [] ## its long bridges, see RoadDecks.spans
var _control: PackedInt32Array = [] ## Terrain3D control words, same layout
var _cover: PackedByteArray = [] ## four bytes a post: bush, darkening, distance to the unpaved and paved edges
var _cover_texture: ImageTexture
var _surface_ids: Array[StringName] = [] ## by texture slot
var _trail: Curve3D
var _shortcuts: Array[Curve3D] = []
var _terrain: Terrain3D
var _far_material: ShaderMaterial
var _squares: GroundSquares ## the ground a square at a time, null when all of it is drawn as one
var _camera: Camera3D
var _far_posts: PackedFloat32Array = []
var _plants: PlantStreamer
var _ground: GroundTiles
var _work: RegionWork
var _roads: Dictionary = {}
var _town: Workers.Job
var _led: bool = false ## the net of the ways has been given away


func _init(p_id: StringName) -> void:
	id = p_id
	name = String(p_id).to_pascal_case()


func _ready() -> void:
	if not _heights.is_empty():
		return
	_work = RegionWork.of(id)
	_work.ground()
	_place = _work.place
	_info = _work.info
	_size = _work.size
	_half = Vector2(_size) * 0.5
	for surface: String in _info["surfaces"]:
		_surface_ids.append(StringName(surface))
	_heights = _work.posts
	_spans = RoadDecks.spans(_info["roads"])
	_control = _work.words
	_cover = _work.cover
	_trail = _curve(_info["trail"])
	for shortcut: Dictionary in _info["shortcuts"]:
		_shortcuts.append(_curve(shortcut["points"]))
	_rivers = Rivers.of(id)
	var planting: Workers.Job = _plan_plants()
	_build_collision()
	_build_far()
	if planting != null:
		_build_plants(planting.result())
	_build_terrain(_work.heights, _work.control, _work.tint)
	_work.heights = null
	_work.control = null
	_work.tint = null
	_build_ponds()
	if DisplayServer.get_name() != "headless":
		PondReeds.put_on(self, float(_place.get("pond_reeds", 0.55)), _rivers.shores())
	build_sky(self, _place["look"])
	FarMountain.put_on(self, _place["look"], float(_place["zero"]))
	if _info.has("houses"):
		var houses := RegionHouses.new()
		houses.setup(_info["houses"], ground(), _place.get("coral", {}))
		add_child(houses)
	RoadsidePlaces.put_on(self)
	Railway.put_on(self)
	RoadParapets.put_on(self, _rivers.bridges)
	Waterfalls.put_on(self, _rivers.falls)
	WideRoad.put_on(self)
	KerbIslands.put_on(self, _islands)
	_rivers.name = "Rivers"
	add_child(_rivers)
	RoadDecks.put_on(self)
	FootBridges.put_on(self)
	EquatorSign.put_on(self)
	SteamVents.put_on(self, _place.get("vents", []), ground())
	Geysers.put_on(self, _place.get("geysers", []), ground())
	WindTurbines.put_on(self, _place.get("turbines", {}), ground())
	_put_boats(_place.get("boats", {}))
	# Last, for the network of the roads takes longest: until here it has been worked out on other cores.
	if has_traffic() and DisplayServer.get_name() != "headless":
		_roads = _work.take_roads()
		if has_node(^"Houses"):
			var town := CountryTown.new()
			var homes: Array[RegionHouses.House] = (get_node(^"Houses") as RegionHouses).houses
			var stages: Array = _roads["stages"]
			var line: PackedVector3Array = _trail.get_baked_points()
			_town = Workers.begin(func() -> CountryTown:
				town.plan(self, homes, stages, line)
				return town)
		add_child(RoadMarkings.show_paint(_roads["paint"], _place["look"].has("new_road")))
	if _plants != null and DisplayServer.get_name() != "headless":
		_plants.prime(_first_seen(), PRIMED)


func _exit_tree() -> void:
	if _work != null:
		_work.end()
	var town: CountryTown = take_town()
	if town != null:
		town.free()


## The network of the roads for the traffic (see RegionWork.take_roads), for the first who asks and as long as
## the place stands where it was made; empty for others.
func take_roads() -> Dictionary:
	var made: Dictionary = _roads
	_roads = {}
	return made if global_transform.is_equal_approx(Transform3D.IDENTITY) else {}


## The town that has been planned here, for the first who asks, or null.
func take_town() -> CountryTown:
	var made: CountryTown = _town.result() if _town != null else null
	_town = null
	return made


## The roads and trails that lead somewhere, under the same terms, or null.
func take_lead() -> NavNet:
	if _led or not global_transform.is_equal_approx(Transform3D.IDENTITY):
		return null
	_led = true
	return _work.take_lead()


## Where the player will be first.
func _first_seen() -> Vector3:
	if comes_in == Vector2.INF:
		return spawn_transform().origin
	return to_global(Vector3(comes_in.x, _height_in(_heights, _size, comes_in.x, comes_in.y), comes_in.y))


func _plan_plants() -> Workers.Job:
	if not _place.has("plants"):
		return null
	var lines: Array = []
	var curves: Array[Curve3D] = [_trail]
	curves.append_array(_shortcuts)
	var recorded: Array = [_info["trail"]]
	for shortcut: Dictionary in _info["shortcuts"]:
		recorded.append(shortcut["points"])
	for n: int in curves.size():
		var baked: PackedVector3Array = curves[n].get_baked_points()
		var line: Array = recorded[n]
		var points: PackedVector3Array = []
		var half: PackedFloat32Array = []
		for i: int in range(0, baked.size() + 1, 2):
			var at: int = mini(i, baked.size() - 1)
			points.append(baked[at])
			half.append(line[roundi(float(at) / maxi(baked.size() - 1, 1) * (line.size() - 1))][3])
		lines.append({"points": points, "half": half, "sight": true})
	var jumps_at: Array = []
	for jump: Dictionary in _info["jumps"]:
		jumps_at.append([0, float(jump["s"])])
	# The models are loaded here, the worker only reads about them.
	for kind: StringName in PlantLibrary.kinds():
		PlantLibrary.scene_info(kind)
	var about: Dictionary = {"heights": _heights, "across": _size.x, "cover": _cover, "control": _control, "surfaces": _info["surfaces"],
			"lines": lines, "jumps": jumps_at, "rules": _plant_rules(), "houses": houses(), "ponds": ponds()}
	var ways: Array = roads()
	var height: Callable = ground()
	var islands: Array = _islands
	var rivers: Rivers = _rivers
	var springs: Array = _place.get("geysers", [])
	var boards: PackedVector3Array = EquatorSign.bare(self)
	return Workers.begin(func() -> MapPlanting:
		islands.append_array(KerbIslands.plan(ways, height))
		rivers.plan(height)
		if (about["rules"] as Dictionary).has("yards"):
			var beside := PackedVector3Array()
			var rows := PackedVector3Array()
			for road: Dictionary in ways:
				var half: float = RoadNet.half_of(road, float(RoadsidePlaces.ROAD_HALF.get(StringName(road["kind"]), 2.0)))
				for point: Array in road["points"]:
					beside.append(Vector3(point[0], point[1], half))
				if StringName(road["kind"]) in RoadsidePlaces.PAVED_KINDS:
					rows.append_array(MapPlanting.beside(road["points"], half))
			about["roads"] = beside
			about["rows"] = rows
		var planting := MapPlanting.new()
		planting.setup(about)
		planting.clearings.append_array(KerbIslands.bare(islands))
		planting.clearings.append_array(boards)
		rivers.keep_plants_out(planting)
		planting.clearings.append_array(Geysers.bare(springs))
		return planting)


func _build_plants(planting: MapPlanting) -> void:
	_plants = PlantStreamer.new()
	_plants.name = "Plants"
	_plants.setup(planting)
	add_child(_plants)
	if DisplayServer.get_name() != "headless":
		_plants.prepare(_first_seen(), PRIMED)


## Bares some circles of ground (x, z, radius), as where people stand about all day.
func clear_ground(circles: PackedVector3Array) -> void:
	if _plants != null:
		_plants.clear_ground(circles)


## Wears the grass down towards the middle of some circles (x, z, radius), as where animals lie.
func wear_ground(circles: PackedVector3Array) -> void:
	if _plants != null:
		_plants.wear_ground(circles)


## The trees, bush, rocks and grass, planted around cameras and bikes. Null where nothing grows.
func plants() -> PlantStreamer:
	return _plants


## The drawn terrain follows whichever camera is looking. Collision and queries never depend on it.
func _process(_delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera != _camera and camera != null and _terrain != null:
		_camera = camera
		_terrain.set_camera(camera)
		_terrain.set_clipmap_target(camera)
	if _squares != null and camera != null:
		_squares.look_from(to_local(camera.global_position))


# Public queries, all in world space.

## Height of the ground under a world position, on the same triangles as the collision.
## On a long bridge it is the bridge, but for somebody who is under it.
func height_at(world_position: Vector3) -> float:
	var local: Vector3 = to_local(world_position)
	var bare: float = _height_in(_heights, _size, local.x, local.z)
	if not _spans.is_empty():
		var deck: float = RoadDecks.deck_at(_spans, local)
		if not is_nan(deck) and (local.y > deck - UNDER or local.y < bare - UNDER):
			return deck + global_position.y
	return bare + global_position.y


func normal_at(world_position: Vector3) -> Vector3:
	var local: Vector3 = to_local(world_position)
	var gx: float = clampf(local.x + _half.x, 0.0, _size.x - 1)
	var gz: float = clampf(local.z + _half.y, 0.0, _size.y - 1)
	var x: int = mini(int(gx), _size.x - 2)
	var z: int = mini(int(gz), _size.y - 2)
	var i: int = z * _size.x + x
	var far: float = _heights[i + _size.x + 1]
	var dx: float
	var dz: float
	if gx - x >= gz - z:
		dx = _heights[i + 1] - _heights[i]
		dz = far - _heights[i + 1]
	else:
		dx = far - _heights[i + _size.x]
		dz = _heights[i + _size.x] - _heights[i]
	return (global_basis * Vector3(-dx, 1.0, -dz)).normalized()


func surface_at(world_position: Vector3) -> SurfaceSpec:
	var i: int = _nearest(to_local(world_position))
	return Surfaces.get_surface(_surface_ids[_slot(_control[i])])


## How much of the ground here is under bush, 0 to 1. Zero on roads and trails.
func bush_cover(at: Vector3) -> float:
	return _cover[_nearest(to_local(at)) * 4] / 255.0


## Upright on the start of the trail, nose along it.
func spawn_transform() -> Transform3D:
	var here: Vector3 = _trail.sample_baked(SPAWN_AT)
	var ahead: Vector3 = _trail.sample_baked(SPAWN_AT + 4.0)
	var yaw: float = atan2(-(ahead.x - here.x), -(ahead.z - here.z))
	here.y = _height_in(_heights, _size, here.x, here.z)
	return global_transform * Transform3D(Basis(Vector3.UP, yaw), here)


func zones() -> Array[StringName]:
	var result: Array[StringName] = []
	result.assign((_info["zones"] as Dictionary).keys())
	return result


func zone_center(zone: StringName) -> Vector3:
	var places: Dictionary = _info["zones"]
	if not places.has(String(zone)):
		push_warning("Unknown zone '%s'" % zone)
		return spawn_transform().origin
	var at: Vector3 = _trail.sample_baked(places[String(zone)])
	at.y = _height_in(_heights, _size, at.x, at.z)
	return to_global(at)


## The main line from start to finish. Treat it as read-only.
func trail() -> Curve3D:
	return _in_world(_trail)


## Shorter, harder lines that leave the trail and rejoin it. Treat them as read-only.
func shortcuts() -> Array[Curve3D]:
	var result: Array[Curve3D] = []
	for curve: Curve3D in _shortcuts:
		result.append(_in_world(curve))
	return result


## Metres along the trail of the point of it nearest to a world position.
func trail_progress(at: Vector3) -> float:
	return _trail.get_closest_offset(to_local(at))


## Half the rideable width of the trail at a distance along it.
func trail_half_width(offset: float) -> float:
	var points: Array = _info["trail"]
	return points[clampi(roundi(offset / _trail.get_baked_length() * (points.size() - 1)), 0, points.size() - 1)][3]


## Where the jumps' lips are, as metres along the trail.
func jumps() -> PackedFloat32Array:
	var result: PackedFloat32Array = []
	for jump: Dictionary in _info["jumps"]:
		result.append(float(jump["s"]))
	return result


## The railways of the place (see Railway): {"points": [[x, y, z], ...], "bridges": [[from, to], ...]} of each.
func rail() -> Array:
	return _info.get("rail", [])


## The trail in the map's own space, a point every step of its curve.
func trail_points() -> PackedVector3Array:
	return _trail.get_baked_points()


## What stands and lives in a national park (see ParkDress). Empty elsewhere.
func park() -> Dictionary:
	return _place.get("park", {})


## The herds beside the roads of a place that is no park, as ParkLife takes them.
func wild() -> Array:
	return _place.get("wild", [])


## Bridges of the highway with walls along them (see RoadParapets): {"at": [x, z], "long": m} of each.
func bridges() -> Array:
	return _place.get("bridges", [])


## Stretches of the highway known for their accidents: {"at": [x, z], "before": m} of each, to be warned of.
func blackspots() -> Array:
	return _place.get("blackspots", [])


## What grows and lives along the water (see ShoreLife). Empty where nothing does.
func shore() -> Dictionary:
	return _place.get("shore", {})


## Height of the ground on the map and, more roughly, in the country round it.
func height_far(x: float, z: float) -> float:
	if absf(x) < _half.x - 1.0 and absf(z) < _half.y - 1.0:
		return _height_in(_heights, _size, x, z)
	var far: Dictionary = _info["far"]
	if _far_posts.is_empty():
		_far_posts = _work._picture("far.bin", true).get_data().to_float32_array()
	var width: int = int(far["columns"])
	var at: Vector2 = (Vector2(x, z) + _half + Vector2.ONE * float(far["reach"])) / float(far["step"])
	at = at.clamp(Vector2.ZERO, Vector2(width - 1.001, int(far["rows"]) - 1.001))
	var k: int = int(at.y) * width + int(at.x)
	var u: float = at.x - int(at.x)
	return lerpf(lerpf(_far_posts[k], _far_posts[k + 1], u), lerpf(_far_posts[k + width], _far_posts[k + width + 1], u), at.y - int(at.y))


## The places beside a road that are worth going past: the scenic way does.
func sights() -> Array[Place]:
	var result: Array[Place] = []
	for sight: Dictionary in _place.get("sights", []):
		result.append(Place.make(StringName(sight["name"]), sight["name"], Place.Kind.VIEW, Vector3(sight["at"][0], 0.0, sight["at"][1]), 0.0))
	return result


## The dams: {level: height of the water, ring: its shore, x and z, lake: whether it goes on beyond the place}.
func ponds() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for pond: Dictionary in _info.get("ponds", []):
		var ring: PackedVector2Array = []
		for point: Array in pond["points"]:
			ring.append(Vector2(point[0], point[1]))
		result.append({"level": float(pond["level"]), "ring": ring, "lake": pond.get("lake", false)})
	return result


## Every road as {kind, points: [[x, z], ...]}, the form RoadNet.build() takes.
func roads() -> Array:
	return _info["roads"]


## Middles of the real buildings, x and z. Only where houses() has any does something stand there.
func buildings() -> Array:
	return _info["buildings"] if houses().is_empty() else houses().map(func(house: Array) -> Array: return [house[0], house[1]])


## The houses that stand here: [x, z, turn, length, depth, floors, shop], see RegionHouses.
func houses() -> Array:
	return _info.get("houses", [])


## Whether cars and lorries are about.
func has_traffic() -> bool:
	return float(_place.get("traffic", 0.0)) > 0.0


## How full its roads are against the highway from Nairobi to Mombasa, and who seldom comes there.
func traffic_share() -> float:
	return float(_place.get("traffic", 1.0))


func traffic_rare() -> Dictionary:
	return _place.get("rare", {})


## Where the middle of this place is in the frame shared by all of Kenya (see source/country.js):
## metres east of 37 E and south of the equator.
func offset() -> Vector2:
	return Vector2(_info["offset"][0], _info["offset"][1])


## East-west and north-south, in metres.
func extent() -> Vector2:
	return Vector2(_size)


## A copy of the ground that another thread can read without touching this node; on a long bridge it is the bridge.
func ground() -> Callable:
	return over_spans(bare_ground(), _spans)


## As high as a road is there, where some bridges are (see RoadDecks.spans).
static func over_spans(height: Callable, spans: Array) -> Callable:
	if spans.is_empty():
		return height
	return func(at: Vector3) -> float:
		var deck: float = RoadDecks.deck_at(spans, at)
		return height.call(at) if is_nan(deck) else deck


## The same as it lies under every bridge.
func bare_ground() -> Callable:
	var heights: PackedFloat32Array = _heights
	var size: Vector2i = _size
	return func(at: Vector3) -> float: return RegionMap._height_in(heights, size, at.x, at.z)


## The bush cover as a picture, one texel a metre, for shaders.
func cover_texture() -> ImageTexture:
	if _cover_texture == null:
		var image: Image = Image.create_from_data(_size.x, _size.y, false, Image.FORMAT_RGBA8, _cover)
		image.generate_mipmaps()
		_cover_texture = ImageTexture.create_from_image(image)
	return _cover_texture


static func _slot(word: int) -> int:
	return (word >> 22) & 31 if (word >> 14) & 255 > 127 else (word >> 27) & 31


func _nearest(local: Vector3) -> int:
	return _nearest_in(_size, local)


static func _nearest_in(size: Vector2i, local: Vector3) -> int:
	return clampi(roundi(local.z + size.y * 0.5), 0, size.y - 1) * size.x + clampi(roundi(local.x + size.x * 0.5), 0, size.x - 1)


static func _height_in(heights: PackedFloat32Array, size: Vector2i, local_x: float, local_z: float) -> float:
	var gx: float = clampf(local_x + size.x * 0.5, 0.0, size.x - 1)
	var gz: float = clampf(local_z + size.y * 0.5, 0.0, size.y - 1)
	var x: int = mini(int(gx), size.x - 2)
	var z: int = mini(int(gz), size.y - 2)
	var fx: float = gx - x
	var fz: float = gz - z
	var i: int = z * size.x + x
	var near: float = heights[i]
	var far: float = heights[i + size.x + 1]
	if fx >= fz:
		var east: float = heights[i + 1]
		return near + (east - near) * fx + (far - east) * fz
	var south: float = heights[i + size.x]
	return near + (far - south) * fx + (south - near) * fz


func _in_world(curve: Curve3D) -> Curve3D:
	if global_transform.is_equal_approx(Transform3D.IDENTITY):
		return curve
	var moved := Curve3D.new()
	moved.bake_interval = curve.bake_interval
	for i: int in curve.point_count:
		moved.add_point(global_transform * curve.get_point_position(i))
	return moved


static func _curve(points: Array) -> Curve3D:
	var curve := Curve3D.new()
	curve.bake_interval = 1.0
	for point: Array in points:
		curve.add_point(Vector3(point[0], point[1], point[2]))
	return curve


# Collision.

func _build_collision() -> void:
	_ground = GroundTiles.new()
	_ground.name = "Ground"
	add_child(_ground)
	var lines: Array[Curve3D] = [_trail]
	lines.append_array(_shortcuts)
	_ground.setup(_heights, _size.x, _half, lines)


## Builds whatever collision is still to come, for those who cannot wait for it.
func finish_collision() -> void:
	_ground.finish()


func _physics_process(_delta: float) -> void:
	if _ground.is_finished():
		set_physics_process(false)
		return
	if _plants == null:
		# Nobody to tell where the bikes are.
		_ground.finish()
		return
	var there: PackedVector3Array = _plants.bikes_at()
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera != null:
		there.append(to_local(camera.global_position))
	_ground.step(there)


# Looks.

func _build_terrain(heights: Image, control: Image, tint: Image) -> void:
	var terrain := Terrain3D.new()
	terrain.name = "Terrain"
	terrain.region_size = Terrain3D.SIZE_1024
	terrain.collision_mode = Terrain3DCollision.DISABLED
	terrain.mesh_size = 48
	terrain.mesh_lods = 7
	terrain.free_editor_textures = false
	terrain.assets = _assets()
	terrain.material = _material()
	add_child(terrain)
	terrain.change_region_size(Terrain3D.SIZE_1024) # what is set before does not hold, and a long place needs it
	_terrain = terrain
	# Without this it complains until a camera exists.
	terrain.set_clipmap_target(self)
	var words: Image = Image.create_from_data(_size.x, _size.y, false, Image.FORMAT_RF, control.get_data())
	var images: Array[Image] = [heights, words, tint]
	# Terrain3D keeps its regions on a fixed grid; an odd number of them would not be centred on it.
	if whole:
		terrain.data.import_images(images, Vector3(-_half.x, 0.0, -_half.y), 0.0, 1.0)
	var green: Array = _place["look"]["green_heights"]
	MaiMahiuScenery.paint_cover(terrain.material, cover_texture(), Vector2(green[0], green[1]))
	_fit_shader(terrain.material)
	if not whole:
		_squares = GroundSquares.new()
		var far: Dictionary = _work.take_far()
		_squares.setup(terrain, images, _light_material(far), far)
		add_child(_squares)
		_squares.look_from(spawn_transform().origin)


## What the squares of the ground that are far off wear.
func _light_material(far: Dictionary) -> ShaderMaterial:
	var look: Dictionary = _place["look"]
	var material := ShaderMaterial.new()
	material.shader = load("res://world/region/region_ground.gdshader")
	material.set_shader_parameter(&"ground_map", ImageTexture.create_from_image(far["colours"]))
	material.set_shader_parameter(&"tint_map", ImageTexture.create_from_image(far["tint"]))
	material.set_shader_parameter(&"cover_map", cover_texture())
	var canopy: Dictionary = PlantLibrary.canopy()
	material.set_shader_parameter(&"canopy", canopy["albedo_height"])
	material.set_shader_parameter(&"canopy_tile", canopy["tile_metres"])
	material.set_shader_parameter(&"canopy_tint", MaiMahiuScenery.CANOPY_TINT)
	var noise: Variant = RenderingServer.material_get_param(_terrain.material.get_material_rid(), &"noise_texture")
	material.set_shader_parameter(&"noise_texture", noise)
	_far_material.set_shader_parameter(&"noise_texture", noise)
	material.set_shader_parameter(&"size", Vector2(_size))
	_set_rock_and_leaves(material)
	material.set_shader_parameter(&"reeds", 1.0 if _info.has("marsh") else 0.0)
	if look.has("sward"):
		var straw: Color = _colour(look["sward"]).srgb_to_linear()
		material.set_shader_parameter(&"sward", Vector4(straw.r, straw.g, straw.b, 1.0))
		var wet: Dictionary = _place["plants"].get("shore", {"below": -9000.0, "fade": 1.0})
		material.set_shader_parameter(&"damp", Vector2(wet["below"], float(wet["below"]) + float(wet["fade"])))
	return material


## The colour of standing grass for the ground's shader. "low" of the look: {sward, heights: [all of it below, none above]}.
func _straw_at_height(straw: Color) -> String:
	const COLOUR: String = "vec3(%.4f, %.4f, %.4f)"
	var high: String = COLOUR % [straw.r, straw.g, straw.b]
	if not _place["look"].has("low"):
		return high
	var low: Color = _colour(_place["look"]["low"]["sward"]).srgb_to_linear()
	var heights: Array = _place["look"]["low"]["heights"]
	return "mix(%s, %s, smoothstep(%.1f, %.1f, v_vertex.y + 60.0 * (broad - 0.5)))" % [COLOUR % [low.r, low.g, low.b], high, heights[0], heights[1]]


## What lies between the tufts close by: dry thatch, or short green "turf" where the look has it, above the "low" ground.
func _turf() -> String:
	const THATCH: String = "vec3(1.45, 1.12, 0.66)"
	var look: Dictionary = _place["look"]
	if not look.has("turf"):
		return THATCH
	var turf: String = "vec3(%.3f, %.3f, %.3f)" % look["turf"]
	if not look.has("low"):
		return turf
	return "mix(%s, %s, smoothstep(%.1f, %.1f, v_vertex.y))" % [THATCH, turf, look["low"]["heights"][0], look["low"]["heights"][1]]


func _set_rock_and_leaves(material: ShaderMaterial) -> void:
	if _place["look"].has("low"):
		var low: Dictionary = _place["look"]["low"]
		material.set_shader_parameter(&"low_grass", _colour(low["sward"]))
		material.set_shader_parameter(&"low_heights", Vector2(low["heights"][0], low["heights"][1]))
	material.set_shader_parameter(&"olive", _place["plants"].get("olive", 0.0))
	if _place["look"].has("alpine"):
		var high: Dictionary = _place["look"]["alpine"]
		material.set_shader_parameter(&"alpine", Vector4(high["scree"][0], high["scree"][1], high["snow"][0], high["snow"][1]))
		material.set_shader_parameter(&"scree_stone", _colour(high["stone"]))
	if _has_beach():
		material.set_shader_parameter(&"beach", float(_place["lake"]["level"]))
		material.set_shader_parameter(&"sandy", _place["look"].has("sandy"))
	if _place["look"].has("wall"):
		var stone: Array = _place["look"]["wall"]
		material.set_shader_parameter(&"walls", 1.0)
		material.set_shader_parameter(&"wall_rock", _colour(stone[0]))
		material.set_shader_parameter(&"wall_rust", _colour(stone[1]))


## The shared ground shader was written for a square of four regions.
func _fit_shader(material: Terrain3DMaterial) -> void:
	var shader: Shader = material.shader_override
	if shader == null:
		return
	var code: String = shader.code # changed in one go: half of it does not compile
	if _place["look"].has("sward"):
		var straw: Color = _colour(_place["look"]["sward"]).srgb_to_linear()
		var wet: Dictionary = _place["plants"].get("shore", {"below": -9000.0, "fade": 1.0}) # green where the ground stays damp
		var damp := Vector2(wet["below"], float(wet["below"]) + float(wet["fade"]))
		code = code.replace("		float away = smoothstep(canopy_range.x", _SWARD % [_straw_at_height(straw), damp.x, damp.y, _turf()] + "		float away = smoothstep(canopy_range.x")
	if _info.has("marsh"):
		code = code.replace("		float away = smoothstep(canopy_range.x", _MARSH + "		float away = smoothstep(canopy_range.x")
	const LEAVES: String = "			canopy *= canopy_tint * (0.7 + 0.6 * broad);\n"
	code = code.replace(LEAVES, LEAVES + "			canopy = olive_leaves(canopy, %.3f);\n" % _place["plants"].get("olive", 0.0))
	code = code.replace("struct material {", "#include \"res://world/region/rock_and_leaves.gdshaderinc\"\n\nstruct material {")
	if _place["look"].has("new_road"): # tar still dark, not bleached by years of sun: how bright it is
		code = code.replace("vec3(0.96, 1.0, 1.07), 0.7) * 1.55", "vec3(0.96, 1.0, 1.07) / max(color_map.rgb, vec3(0.3)), 1.0) * %.2f" % _place["look"]["new_road"])
	if _place["look"].has("wall"):
		var stone: Array = _place["look"]["wall"]
		var rock: Color = _colour(stone[0]).srgb_to_linear()
		var rust: Color = _colour(stone[1]).srgb_to_linear()
		code = code.replace("		float away = smoothstep(canopy_range.x",
				_WALL % [rock.r, rock.g, rock.b, rust.r, rust.g, rust.b] + "		float away = smoothstep(canopy_range.x")
	if _place["look"].has("alpine"):
		var high: Dictionary = _place["look"]["alpine"]
		var stone: Color = _colour(high["stone"]).srgb_to_linear()
		code = code.replace("		float away = smoothstep(canopy_range.x",
				_ALPINE % [high["scree"][0], high["scree"][1], high["snow"][0], high["snow"][1], stone.r, stone.g, stone.b] + "		float away = smoothstep(canopy_range.x")
	if _has_beach(): # over everything else, the trail along it too; only tar stays
		code = code.replace("// Macro variation. 2 lookups", _BEACH % ["true" if _place["look"].has("sandy") else "false", float(_place["lake"]["level"])] + "	// Macro variation. 2 lookups")
	if _size == Vector2i(4096, 4096):
		shader.code = code
		material.shader_override = shader
		return
	code = code.replace("(v_vertex.xz + vec2(2048.5)) / 4096.0",
			"(v_vertex.xz + vec2(%.1f, %.1f)) / vec2(%.1f, %.1f)" % [_half.x + 0.5, _half.y + 0.5, _size.x, _size.y])
	shader.code = code
	material.shader_override = shader


func _assets() -> Terrain3DAssets:
	var assets := Terrain3DAssets.new()
	for slot: int in TEXTURES.size():
		var texture := Terrain3DTextureAsset.new()
		texture.name = TEXTURES[slot][0]
		texture.id = slot
		texture.albedo_texture = load(TEXTURE_DIR.path_join("%s_albedo.webp" % texture.name))
		texture.normal_texture = load(TEXTURE_DIR.path_join("%s_normal.webp" % texture.name))
		texture.uv_scale = 1.0 / float(TEXTURES[slot][1])
		texture.detiling_rotation = 0.0 if texture.name == "rock_wall" else 0.2
		texture.detiling_shift = 0.1
		texture.normal_depth = 1.1
		assets.set_texture_asset(slot, texture)
	if _info["surfaces"].size() > TEXTURES.size(): # the pale bed of a dry river
		var sand := Terrain3DTextureAsset.new()
		sand.name = "river_sand"
		sand.id = TEXTURES.size()
		sand.albedo_texture = load(TEXTURE_DIR.path_join("dust_albedo.webp"))
		sand.normal_texture = load(TEXTURE_DIR.path_join("dust_normal.webp"))
		sand.albedo_color = Color(1.2, 1.27, 1.36)
		sand.uv_scale = 0.2
		sand.detiling_rotation = 0.2
		sand.detiling_shift = 0.1
		sand.normal_depth = 0.8
		assets.set_texture_asset(sand.id, sand)
	return assets


func _material() -> Terrain3DMaterial:
	var material := Terrain3DMaterial.new()
	material.world_background = Terrain3DMaterial.NONE
	material.auto_shader_enabled = false
	material.dual_scaling_enabled = false
	material.macro_variation_enabled = true
	material.projection_enabled = true
	material.set_shader_param(&"blend_sharpness", 0.45)
	var macro: Array = _place["look"]["macro"]
	material.set_shader_param(&"macro_variation1", _colour(macro[0]))
	material.set_shader_param(&"macro_variation2", _colour(macro[1]))
	return material


static func _colour(list: Array) -> Color:
	return Color(list[0], list[1], list[2])


## "boats" of a place by the sea: {sailing: [x, z] of the middle of each one's round, beached: see BeachedBoats}.
func _put_boats(boats: Dictionary) -> void:
	if boats.is_empty():
		return
	var ashore := BeachedBoats.new()
	ashore.name = "BeachedBoats"
	add_child(ashore)
	ashore.setup(self, boats["beached"])
	var level: float = _place["lake"]["level"]
	var sailing := FishingBoats.new()
	sailing.name = "FishingBoats"
	add_child(sailing)
	sailing.setup((boats["sailing"] as Array).map(func(at: Array) -> Vector3: return Vector3(at[0], level, at[1])))


func _has_beach() -> bool:
	return (_place.get("lake", {}) as Dictionary).has("beach")


## The place's rules for plants. Where its mangroves, swamps or farms are the map's own, the map data says where they lie.
func _plant_rules() -> Dictionary:
	var rules: Dictionary = _place["plants"]
	if _info.has("mangroves") or _info.has("farmland") or _info.has("tealand") or _info.has("marsh"):
		rules = rules.duplicate()
	if _info.has("mangroves"):
		rules["mangroves"] = (rules["mangroves"] as Dictionary).merged({"in": _info["mangroves"]}, true)
	if _info.has("farmland"):
		rules["farms"] = (rules["farms"] as Dictionary).merged({"land": _info["farmland"]})
	if _info.has("tealand"):
		rules["tea"] = (rules["tea"] as Dictionary).merged({"land": _info["tealand"]})
	if _info.has("marsh"):
		rules["marsh"] = (rules["marsh"] as Dictionary).merged({"land": _info["marsh"]})
	return rules


## The sea, where a place has a beach: how far each spot is from the shore comes from the map data.
func _sea() -> ShaderMaterial:
	var water := ShaderMaterial.new()
	water.shader = load("res://world/shore/sea.gdshader")
	water.set_shader_parameter(&"ripples", load(TEXTURE_DIR.path_join("dust_normal.webp")))
	water.set_shader_parameter(&"from_shore", ImageTexture.create_from_image(_work._picture("sea.bin", true)))
	water.set_shader_parameter(&"across", float(_info["sea"]))
	water.set_shader_parameter(&"reef", float(_place["lake"]["beach"]["reef"]))
	return water


## Still water behind the dams, a little wider than its shore: the ground hides the edge.
func _build_ponds() -> void:
	for pond: Dictionary in ponds():
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		var vertices: PackedVector3Array = []
		var normals: PackedVector3Array = []
		var tangents: PackedFloat32Array = []
		var ring: PackedVector2Array = Geometry2D.offset_polygon(pond["ring"], 3.0)[0]
		for point: Vector2 in ring:
			vertices.append(Vector3(point.x, pond["level"], point.y))
			normals.append(Vector3.UP)
			tangents.append_array([1.0, 0.0, 0.0, 1.0])
		var indices: PackedInt32Array = Geometry2D.triangulate_polygon(ring)
		if (vertices[indices[1]] - vertices[indices[0]]).cross(vertices[indices[2]] - vertices[indices[0]]).y > 0.0:
			indices.reverse()
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TANGENT] = tangents
		arrays[Mesh.ARRAY_INDEX] = indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var water := ShaderMaterial.new()
		water.shader = load("res://world/city/city_water.gdshader")
		water.set_shader_parameter(&"ripples", load(TEXTURE_DIR.path_join("dust_normal.webp")))
		# "water" of the look: its colour close by and far off, and how much crust lies on it.
		var look: Dictionary = _place["look"].get("water", {})
		for part: String in look:
			water.set_shader_parameter(part, Vector3(look[part][0], look[part][1], look[part][2]) if look[part] is Array else look[part])
		var instance := MeshInstance3D.new()
		instance.name = "Pond"
		instance.mesh = mesh
		instance.material_override = _sea() if _has_beach() and pond["lake"] else water
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(instance, true)


## Looks only: the country beyond the place.
func _build_far() -> void:
	var far: Dictionary = _info["far"]
	var posts: Image = _work._picture("far.bin", true)
	var step: float = far["step"]
	var origin: Vector2 = -_half - Vector2.ONE * float(far["reach"])
	var last := Vector2(posts.get_width() - 1, posts.get_height() - 1)
	var data: PackedFloat32Array = posts.get_data().to_float32_array()
	var width: int = posts.get_width()
	var xs: PackedFloat32Array = _far_lines(_half.x, origin.x + 1.0)
	var zs: PackedFloat32Array = _far_lines(_half.y, origin.y + 1.0)
	var columns: int = xs.size()
	var vertices: PackedVector3Array = []
	var normals: PackedVector3Array = []
	var indices: PackedInt32Array = []
	vertices.resize(columns * zs.size())
	normals.resize(vertices.size())
	for j: int in zs.size():
		for i: int in columns:
			var x: float = xs[i]
			var z: float = zs[j]
			var out: float = maxf(maxf(-_half.x - x, x - (_half.x - 1)), maxf(-_half.y - z, z - (_half.y - 1)))
			var y: float
			if out <= 0.5:
				# Under the near terrain, hiding the join.
				y = _height_in(_heights, _size, x, z) - (6.0 if out < -1.0 else 0.6)
			else:
				var at: Vector2 = ((Vector2(x, z) - origin) / step).clamp(Vector2.ZERO, last - Vector2(0.001, 0.001))
				var k: int = int(at.y) * width + int(at.x)
				var u: float = at.x - int(at.x)
				y = lerpf(lerpf(data[k], data[k + 1], u), lerpf(data[k + width], data[k + width + 1], u), at.y - int(at.y))
				if out < 300.0:
					y = lerpf(_height_in(_heights, _size, x, z), y, out / 300.0)
			vertices[j * columns + i] = Vector3(x, y, z)
	for j: int in zs.size():
		for i: int in columns:
			var k: int = j * columns + i
			var east: Vector3 = vertices[k + (1 if i < columns - 1 else 0)] - vertices[k - (1 if i > 0 else 0)]
			var south: Vector3 = vertices[k + (columns if j < zs.size() - 1 else 0)] - vertices[k - (columns if j > 0 else 0)]
			normals[k] = south.cross(east).normalized()
	var inner: Vector2 = _half - Vector2(40.0, 40.0)
	for j: int in zs.size() - 1:
		for i: int in columns - 1:
			if xs[i] >= -inner.x and xs[i + 1] <= inner.x and zs[j] >= -inner.y and zs[j + 1] <= inner.y:
				continue
			var a: int = j * columns + i
			indices.append_array([a, a + 1, a + columns, a + 1, a + columns + 1, a + columns])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var shader := ShaderMaterial.new()
	shader.shader = load("res://world/region/region_far.gdshader")
	var look: Dictionary = _place["look"]["far"]
	shader.set_shader_parameter(&"canopy", PlantLibrary.canopy()["albedo_height"])
	shader.set_shader_parameter(&"canopy_tint", MaiMahiuScenery.CANOPY_TINT)
	shader.set_shader_parameter(&"cover_map", cover_texture())
	shader.set_shader_parameter(&"half_size", _half)
	shader.set_shader_parameter(&"grass", _colour(look["grass"]))
	shader.set_shader_parameter(&"soil", _colour(look["soil"]))
	shader.set_shader_parameter(&"rock", _colour(look["rock"]))
	shader.set_shader_parameter(&"bush", Vector2(look["bush"][0], look["bush"][1]))
	_set_rock_and_leaves(shader)
	var instance := MeshInstance3D.new()
	instance.name = "FarCountry"
	_far_material = shader
	instance.mesh = mesh
	instance.material_override = shader
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


## Grid lines for the far mesh: 32 m apart round the place, wider further out.
static func _far_lines(half: float, low: float) -> PackedFloat32Array:
	var lines: PackedFloat32Array = [-half, half - 1.0]
	for i: int in range(1, int(half / 16.0)):
		lines.append(-half + i * 32.0)
	var step: float = 40.0
	var out: float = 0.0
	while -half - out > low:
		out += step
		lines.append(-half - out)
		lines.append(half - 1.0 + out)
		step = minf(step * 1.09, 450.0)
	lines.sort()
	return lines


## The light in the shade: this much of it comes from the sky, the rest from the sunny ground about.
const SKY_SHARE: float = 0.6
const UNDER: float = 4.0 ## m below a long bridge, where one is no longer on it
const SUNNY_GROUND := Color(1.0, 0.86, 0.64)


## TimeOfDay finds these by name: Sky, Sun and SunDisc.
static func build_sky(map: Node3D, look: Dictionary) -> void:
	var haze: Dictionary = look["haze"]
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = _colour(look["sky"]["top"])
	sky_material.sky_horizon_color = _colour(look["sky"]["horizon"])
	sky_material.sky_curve = 0.12
	sky_material.sky_cover = preload("res://world/mai_mahiu/clouds.png")
	sky_material.ground_horizon_color = _colour(haze["colour"])
	# As bright as earth in the sun: all shade gets its light from below out of this.
	sky_material.ground_bottom_color = Color(0.57, 0.50, 0.42)
	sky_material.sun_angle_max = 7.0
	sky_material.sun_curve = 0.12
	var sky := Sky.new()
	sky.sky_material = sky_material
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.95
	# Grass and leaves in the shade are lit by the sunny ground round them too, not by the sky alone.
	environment.ambient_light_color = SUNNY_GROUND
	environment.ambient_light_sky_contribution = SKY_SHARE
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_white = 6.0
	# Soft shade where things meet, and a little glow round whatever is brighter than the picture can show.
	environment.ssao_enabled = true
	environment.ssao_radius = 1.6
	environment.ssao_intensity = 2.2
	environment.ssao_light_affect = 0.12
	environment.glow_enabled = true
	environment.glow_intensity = 0.55
	environment.glow_bloom = 0.02
	environment.glow_hdr_threshold = 1.1
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	environment.fog_light_color = _colour(haze["colour"])
	environment.fog_depth_begin = haze["begin"]
	environment.fog_depth_end = haze["end"]
	environment.fog_depth_curve = 0.65
	environment.fog_density = 0.9
	environment.fog_sun_scatter = 0.1
	environment.fog_sky_affect = 0.0
	var world := WorldEnvironment.new()
	world.name = "Sky"
	world.environment = environment
	map.add_child(world)
	var towards: Array = look["sun"]["towards"]
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.basis = Basis.looking_at(Vector3(towards[0], towards[1], towards[2]).normalized())
	sun.light_color = _colour(look["sun"]["colour"])
	sun.light_energy = look["sun"]["energy"]
	sun.shadow_enabled = true
	sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 300.0
	sun.directional_shadow_blend_splits = true
	map.add_child(sun)
	# The disc in the sky is its own light: giving the real sun a size would soften every shadow.
	var disc := DirectionalLight3D.new()
	disc.name = "SunDisc"
	disc.basis = sun.basis
	disc.light_color = sun.light_color
	disc.light_energy = 4.0
	disc.light_angular_distance = 0.9
	disc.sky_mode = DirectionalLight3D.SKY_MODE_SKY_ONLY
	map.add_child(disc)
