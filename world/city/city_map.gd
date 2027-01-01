class_name CityMap
extends Node3D
## A piece of a real city from world/cities: smoothed land, streets, pavements with kerbs, and the
## footprints of its buildings as data. Made by world/city/source/bake_city.js.
##
## Metres from the middle of the piece, x to the east and z to the south. The land is one sheet of
## triangles; pavements are slabs laid on it, KERB high. Buildings are drawn by whoever has the kits;
## show_blocks() stands plain boxes in their place.

const CITIES: String = "res://world/cities"
const TEXTURES: String = "res://world/mai_mahiu/textures"
const APRON: float = 12.0 ## times as far out as the land reaches
const BEACH: float = 1.12 ## as many times the map's size out, land by the open sea has gone under water
const SEA_BED: float = -6.0 ## m
const OPEN_CELL: float = 10.0 ## m
const OPEN_FROM := Vector2(20.0, 38.0) ## m from all houses between which the paving of a big city ends
const HOME: float = 260.0 ## m2; a low house smaller than this stands in a garden, with paving only
const DOORSTEP: float = 15.0 ## m less far round it
const SEAWARD: float = -0.15 ## how far round from the direction of the sea that goes, as a cosine
const KERB: float = 0.12 ## m the pavements stand over the road
const SLABS_TO: float = 420.0 ## m the slabs are drawn to; the ground is painted like them beyond
const DECK: float = 1.1 ## m the piers stand over the lake
const PIER_THICK: float = 0.2 ## m the land stays under their top
const DECK_LIFT: float = 0.02 ## m the road of a bridge lies over the land at its ends
const BEAM: float = 0.9 ## m from the road of a bridge down to its underside
const GAUGE: float = 1.0 ## m between the rails
const FLOOR: float = 3.2 ## m, of the plain boxes
const STRIP: int = 16 ## rows of the land that are worked out together
const PLINTH: float = 0.4 ## m the ground floor stands over the highest point of the front side, at least a step
const MAX_BURY: float = 2.2 ## m the back corner may sit above the ground floor so a wall stays visible behind
## Channels of the fields picture: signed distance to the edge, below zero inside.
enum Field { ROAD, GREEN, YARD, WALK }

var id: StringName
var _place: Dictionary = {}
var _walls := ShaderMaterial.new() ## of all houses
var _info: Dictionary = {}
var _heights: PackedFloat32Array = [] ## row-major, _columns to a row
var _columns: int = 0
var _step: float = 8.0
var _half: float = 512.0
var _open: PackedFloat32Array = [] ## m to the nearest house for each square of OPEN_CELL, in a big city
var _country: CitySurroundings ## null where nothing is known of them
var _fields: PackedByteArray = []
var _field_size: int = 0
var _field_step: float = 0.5
var _field_far: float = 4.0
var _material: ShaderMaterial
var _ground: Node3D
var _piers: Array[PackedVector2Array] = []
var _decks: Array[Deck] = []
var _fort: PackedVector2Array = []
var _b_grid: Dictionary = {} # Vector2i (16 m) -> Array[int], built lazily for shop_side()
var _shop_sides: Dictionary = {} # index -> side, asked for several times
var _keep: RefCounted # see keep_clear()
var _b_rings: Array[PackedVector2Array] = []
var _b_boxes: Array[Rect2] = []


## A bridge: its middle line with the height of the road, and half its widths in metres.
class Deck extends RefCounted:
	var line: PackedVector3Array = []
	var road: float = 0.0
	var edge: float = 0.0 ## to the outer side of the pavements
	var bounds: Rect2

	## Height of the road and metres from its middle at a point, or INF twice off the bridge.
	func at(x: float, z: float) -> Vector2:
		var here := Vector2(x, z)
		var best := Vector2(INF, INF)
		if not bounds.has_point(here):
			return best
		for i: int in range(1, line.size()):
			var a := Vector2(line[i - 1].x, line[i - 1].z)
			var b := Vector2(line[i].x, line[i].z)
			var along: float = (here - a).dot(b - a) / a.distance_squared_to(b)
			if along < -0.001 or along > 1.001:
				continue
			var away: float = here.distance_to(a.lerp(b, along))
			if away <= edge and away < best.y:
				best = Vector2(lerpf(line[i - 1].y, line[i].y, along) + DECK_LIFT, away)
		return best


func _init(p_id: StringName) -> void:
	id = p_id
	name = String(p_id).to_pascal_case()


func _ready() -> void:
	if not _heights.is_empty():
		return
	_place = _read("city.json")
	_info = _read("map_data/city_map.json")
	_columns = int(_info["columns"])
	_step = _info["step"]
	_half = float(_info["land"]) * 0.5
	_heights = PackedFloat32Array(_info["heights"])
	if _place.has("lake"):
		_read_piers()
	var picture := Image.new()
	var error: Error = picture.load_png_from_buffer(FileAccess.get_file_as_bytes(_path("map_data/fields.bin")))
	assert(error == OK, "fields.bin of %s is missing or damaged; is Git LFS installed?" % id)
	picture.convert(Image.FORMAT_RGBA8)
	_fields = picture.get_data()
	_field_size = int(_info["fields"]["size"])
	_field_step = _info["fields"]["step"]
	_field_far = _info["fields"]["far"]
	_material = _ground_material(ImageTexture.create_from_image(picture))
	_ground = Node3D.new()
	_ground.name = "Ground"
	add_child(_ground)
	_read_decks()
	_build_land()
	_build_pavements()
	_build_decks()
	_build_dashes()
	_build_rails()
	_build_apron()
	if is_big():
		_find_open_land()
	if _place.has("lake"):
		_build_lake()
	RegionMap.build_sky(self, _place["look"])


func _path(file: String) -> String:
	return CITIES.path_join(id).path_join(file)


func _read(file: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(_path(file)))


# Public queries, all in world space.

## Height of what one stands on out of doors: road, bridge, ground, pavement or pier. In the lake, its bed.
func height_at(world_position: Vector3) -> float:
	var local: Vector3 = to_local(world_position)
	if _on_pier(local):
		# Its landward end may lie under a higher bank.
		return maxf(DECK, _land(local.x, local.z)) + global_position.y
	var deck: Vector2 = _deck_at(local)
	if deck.y < INF:
		return deck.x + (KERB if _on_pavement(local) else 0.0) + global_position.y
	return _land(local.x, local.z) + (KERB if _on_pavement(local) else 0.0) + global_position.y


## Which part of the rooms has a light on: 0 by day. The street lamps go by it too.
func light_windows(part: float) -> void:
	_walls.set_shader_parameter("evening", part)
	CityTowers.light(part)
	CityLandmarks.light(part)
	var lamps := get_node_or_null(^"StreetLights") as StreetLights
	if lamps != null:
		lamps.light_up(part > 0.0)


## Whether this is the middle of a big city: paved between its buildings, with grass only on its lawns.
func is_big() -> bool:
	return _place.has("core")


## Whether OldTown draws this building.
func is_old(index: int) -> bool:
	if not _place.has("old"):
		return false
	var building: Dictionary = _info["buildings"][index]
	var corner: Array = building["shape"][0]
	var zone: Array = _place["old"]
	return int(building["floors"]) <= 4 and building["kind"] in ["shops", "house", "flats"] \
			and Vector2(corner[0], corner[1]).distance_to(Vector2(zone[0], zone[1])) < float(zone[2])


## Whether another building than this one stands at a place on the map.
func house_near(at: Vector2, own: int) -> bool:
	if _b_grid.is_empty():
		_index_buildings()
	return _house_at_other(at, own) >= 0


## Whether a place lies in the old fort, or less than `margin` m from its walls.
func in_fort(at: Vector2, margin: float) -> bool:
	if not _place.has("fort"):
		return false
	if _fort.is_empty():
		_fort = SeaFort._ring(_place["fort"]["ring"])
	if Geometry2D.is_point_in_polygon(at, _fort):
		return true
	for i: int in _fort.size():
		if Geometry2D.get_closest_point_to_segment(at, _fort[i], _fort[(i + 1) % _fort.size()]).distance_to(at) < margin:
			return true
	return false


## Whether a house between the city and the edge of its land stands there, or less than `margin` m away.
func outer_house_at(at: Vector2, margin: float) -> bool:
	return _country != null and _country.house_at(at, margin)


## Whether coconut palms stand along the streets, as by the sea.
func has_palms() -> bool:
	return _place.get("palms", false)


## Whether CityTowers draws this building.
func is_tower(index: int) -> bool:
	return is_big() and CityTowers.is_one(_info["buildings"][index])


## The buildings that CityLandmarks draws: number -> its entry in city.json.
func landmark_buildings() -> Dictionary:
	var found: Dictionary = {}
	for entry: Dictionary in _place.get("modelled", []):
		var at := Vector2(entry["at"][0], entry["at"][1])
		for index: int in (_info["buildings"] as Array).size():
			var ring := PackedVector2Array()
			for corner: Array in _info["buildings"][index]["shape"]:
				ring.append(Vector2(corner[0], corner[1]))
			if Geometry2D.is_point_in_polygon(at, ring):
				found[index] = entry
				break
	return found


## How far from all houses a place in a big city is: 0 near one, where the ground is paved, 1 on open land.
func openness(at: Vector2) -> float:
	if _open.is_empty():
		return 0.0
	var size: int = roundi(_half * 2.0 / OPEN_CELL)
	var cell := Vector2i(((at + Vector2(_half, _half)) / OPEN_CELL).floor()).clampi(0, size - 1)
	return 1.0 - smoothstep(OPEN_FROM.y, OPEN_FROM.x, _open[cell.y * size + cell.x])


## The open land of a big city, for the ground and for what grows on it.
func _find_open_land() -> void:
	var size: int = roundi(_half * 2.0 / OPEN_CELL)
	_open.resize(size * size)
	_open.fill(99.0)
	var boxes: Array[Rect2] = []
	var homes: Array[bool] = []
	for building: Dictionary in _info["buildings"]:
		var box := Rect2(building["shape"][0][0], building["shape"][0][1], 0.0, 0.0)
		for corner: Array in building["shape"]:
			box = box.expand(Vector2(corner[0], corner[1]))
		boxes.append(box)
		homes.append(int(building["floors"]) <= 2 and box.get_area() < HOME and building["kind"] != "godown")
	if _country != null:
		for house: Array in _country.inner:
			var turn: float = deg_to_rad(float(house[2]))
			var reach := Vector2(absf(cos(turn)) * house[3] + absf(sin(turn)) * house[4], absf(sin(turn)) * house[3] + absf(cos(turn)) * house[4])
			boxes.append(Rect2(Vector2(house[0], house[1]) - reach * 0.5, reach))
			homes.append(int(house[5]) <= 2 and house[3] * house[4] < HOME)
	for n: int in boxes.size():
		var box: Rect2 = boxes[n]
		var garden: float = DOORSTEP if homes[n] else 0.0
		var near: Rect2 = box.grow(OPEN_FROM.y - garden)
		for z: int in range(maxi(floori((near.position.y + _half) / OPEN_CELL), 0), mini(ceili((near.end.y + _half) / OPEN_CELL), size)):
			for x: int in range(maxi(floori((near.position.x + _half) / OPEN_CELL), 0), mini(ceili((near.end.x + _half) / OPEN_CELL), size)):
				var at := Vector2(x + 0.5, z + 0.5) * OPEN_CELL - Vector2(_half, _half)
				_open[z * size + x] = minf(_open[z * size + x], at.distance_to(at.clamp(box.position, box.end)) + garden)
	var picture := Image.create_empty(size, size, false, Image.FORMAT_L8)
	for n: int in _open.size():
		picture.set_pixel(n % size, n / size, Color(1.0 - smoothstep(OPEN_FROM.y, OPEN_FROM.x, _open[n]), 0.0, 0.0))
	_material.set_shader_parameter(&"open_land", ImageTexture.create_from_image(picture))


## Whether grass and trees may grow here: anywhere in a town, on the lawns and the open land of a big city.
func is_green(at: Vector2) -> bool:
	return not is_big() or _field(Vector3(at.x, 0.0, at.y), Field.GREEN) < -0.6 or openness(at) > 0.7


## Whether the ground here was made level for something that is built on it.
func is_levelled(at: Vector2) -> bool:
	for strip: Dictionary in _place.get("level", []):
		var from := Vector2(strip["from"][0], strip["from"][1])
		var to := Vector2(strip["to"][0], strip["to"][1])
		var way: Vector2 = (to - from).normalized()
		var along: float = (at - from).dot(way)
		if along > -6.0 and along < from.distance_to(to) + 6.0 and absf((at - from).cross(way)) < float(strip["width"]) * 0.5 + 2.0:
			return true
	return false


## How deep the lake is here, in metres; 0 on land and on the piers. Under a bridge there is water.
func water_depth(at: Vector3) -> float:
	var local: Vector3 = to_local(at)
	return 0.0 if not _place.has("lake") or _on_pier(local) else maxf(-_land(local.x, local.z), 0.0)


func normal_at(world_position: Vector3) -> Vector3:
	var local: Vector3 = to_local(world_position)
	var deck: float = _deck_at(local).x
	if deck < INF:
		var east: float = _deck_at(local + Vector3(0.5, 0.0, 0.0)).x
		var south: float = _deck_at(local + Vector3(0.0, 0.0, 0.5)).x
		return (global_basis * Vector3(deck - east if east < INF else 0.0, 0.5, deck - south if south < INF else 0.0)).normalized()
	var x: float = floorf((local.x + _half) / _step) * _step - _half
	var z: float = floorf((local.z + _half) / _step) * _step - _half
	# Two points on the same triangle as this one, so the slope is that of the triangle.
	var lower: bool = local.z - z > local.x - x
	var near: float = _land(x, z)
	var far: float = _land(x + _step, z + _step)
	var other: float = _land(x, z + _step) if lower else _land(x + _step, z)
	var dx: float = far - other if lower else other - near
	var dz: float = other - near if lower else far - other
	return (global_basis * Vector3(-dx, _step, -dz)).normalized()


func surface_at(world_position: Vector3) -> SurfaceSpec:
	var local: Vector3 = to_local(world_position)
	if _deck_at(local).y < INF:
		return Surfaces.get_surface(&"tarmac")
	if _on_pier(local):
		return Surfaces.get_surface(&"tarmac") # concrete: grips like a road and gives no dust
	if water_depth(world_position) > 0.0:
		return Surfaces.get_surface(&"mud")
	if _field(local, Field.ROAD) < 0.0 or _field(local, Field.WALK) < 0.0:
		return Surfaces.get_surface(&"tarmac")
	if _field(local, Field.YARD) < 0.0:
		return Surfaces.get_surface(&"gravel")
	return Surfaces.get_surface(&"grass" if _field(local, Field.GREEN) < 0.0 else &"hardpack")


## Whether a point is on a raised pavement or on the island of a roundabout.
func on_pavement(at: Vector3) -> bool:
	return _on_pavement(to_local(at))


## On the left lane of the main street, looking along it.
func spawn_transform() -> Transform3D:
	var at := Vector2(_place["start"]["at"][0], _place["start"]["at"][1])
	var to := Vector2(_place["start"]["towards"][0], _place["start"]["towards"][1])
	var way: Vector2 = to - at
	var here := Vector3(at.x, _road_height(at.x, at.y), at.y)
	return global_transform * Transform3D(Basis(Vector3.UP, atan2(-way.x, -way.y)), here)


func zones() -> Array[StringName]:
	var result: Array[StringName] = [&"start"]
	for landmark: Dictionary in _place["landmarks"]:
		result.append(StringName(landmark["id"]))
	return result


func zone_center(zone: StringName) -> Vector3:
	for landmark: Dictionary in _place["landmarks"]:
		if landmark["id"] == String(zone):
			var at := Vector3(landmark["at"][0], 0.0, landmark["at"][1])
			at.y = _land(at.x, at.z) + (KERB if _on_pavement(at) else 0.0)
			return to_global(at)
	if zone != &"start":
		push_warning("Unknown zone '%s'" % zone)
	return spawn_transform().origin


## Known places that the map does not have: {id, at: [x, z], height, note}.
func landmarks() -> Array:
	return _place["landmarks"]


## Every street as {kind, points: [[x, z], ...], one, width, abreast (lanes of a one-way street, if several)}, the form RoadNet.build() takes.
func roads() -> Array:
	var result: Array = []
	for street: Dictionary in _info["streets"]:
		result.append({"kind": street["kind"], "points": street["line"], "one": street["one"], "width": street["width"], "abreast": int(street.get("abreast", 0))})
	return result


## The zebra crossings as [x, z, the way of the traffic x, z, m from kerb to kerb].
func zebras() -> Array:
	return _info["crossings"]


## The same with everything known: kind, one (way only, along the line), round, bridge, width and walk
## (the pavement on either side) in metres, line.
func streets() -> Array:
	return _info["streets"]


## The railway tracks, each a line of [x, z].
func rails() -> Array:
	return _info["rails"]


## {shape: ring of [x, z], floors, known (floors are from the map), kind, seed 0 to 65535}.
func buildings() -> Array:
	return _info["buildings"]


## Where the middle of this piece is in the frame shared by all of Kenya (see region/source/country.js).
func offset() -> Vector2:
	return Vector2(_info["offset"][0], _info["offset"][1])


func extent() -> Vector2:
	return Vector2(_half, _half) * 2.0


func _on_pier(local: Vector3) -> bool:
	for pier: PackedVector2Array in _piers:
		if Geometry2D.is_point_in_polygon(Vector2(local.x, local.z), pier):
			return true
	return false


func _deck_at(local: Vector3) -> Vector2:
	for deck: Deck in _decks:
		var found: Vector2 = deck.at(local.x, local.z)
		if found.y < INF:
			return found
	return Vector2(INF, INF)


## The land, or the road of a bridge over it.
func _road_height(x: float, z: float) -> float:
	var deck: float = _deck_at(Vector3(x, 0.0, z)).x
	return deck if deck < INF else _land(x, z)


func _on_pavement(local: Vector3) -> bool:
	for deck: Deck in _decks:
		var away: float = deck.at(local.x, local.z).y
		if away < INF:
			return away > deck.road
	return _field(local, Field.WALK) < 0.0 and _field(local, Field.ROAD) >= 0.0


func _field(local: Vector3, channel: Field) -> float:
	var gx: float = clampf((local.x + _half) / _field_step - 0.5, 0.0, _field_size - 1.001)
	var gz: float = clampf((local.z + _half) / _field_step - 0.5, 0.0, _field_size - 1.001)
	var i: int = (int(gz) * _field_size + int(gx)) * 4 + channel
	var row: int = _field_size * 4
	var near: float = lerpf(_fields[i], _fields[i + 4], gx - int(gx))
	var far: float = lerpf(_fields[i + row], _fields[i + row + 4], gx - int(gx))
	return (lerpf(near, far, gz - int(gz)) / 127.5 - 1.0) * _field_far


## The bare land, on the same triangles as are drawn.
func _land(x: float, z: float) -> float:
	var gx: float = clampf((x + _half) / _step, 0.0, _columns - 1)
	var gz: float = clampf((z + _half) / _step, 0.0, _columns - 1)
	var i: int = mini(int(gx), _columns - 2)
	var j: int = mini(int(gz), _columns - 2)
	var fx: float = gx - i
	var fz: float = gz - j
	var k: int = j * _columns + i
	var near: float = _heights[k]
	var far: float = _heights[k + _columns + 1]
	if fx >= fz:
		var east: float = _heights[k + 1]
		return near + (east - near) * fx + (far - east) * fz
	var south: float = _heights[k + _columns]
	return near + (far - south) * fx + (south - near) * fz


# Building it.

func _ground_material(fields: Texture2D) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = load("res://world/city/city_ground.gdshader")
	material.set_shader_parameter(&"fields", fields)
	material.set_shader_parameter(&"land", _half * 2.0)
	material.set_shader_parameter(&"reach", _field_far)
	material.set_shader_parameter(&"paved", 1.0 if is_big() else 0.0)
	if _place.has("old"):
		material.set_shader_parameter(&"old_lanes", Vector3(_place["old"][0], _place["old"][1], _place["old"][2]))
	for texture: String in ["tarmac", "dust", "gravel", "litter"]:
		material.set_shader_parameter(StringName(texture), load(TEXTURES.path_join(texture + "_albedo.webp")))
	material.set_shader_parameter(&"tarmac_normal", load(TEXTURES.path_join("tarmac_normal.webp")))
	return material


func _build_land() -> void:
	var strips: Array = []
	strips.resize(ceili(float(_columns) / STRIP))
	var work: Callable = func(n: int) -> void:
		strips[n] = _strip(n * STRIP, mini((n + 1) * STRIP, _columns))
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(work, strips.size(), -1, true))
	var vertices: PackedVector3Array = []
	var normals: PackedVector3Array = []
	var uvs: PackedVector2Array = []
	var indices: PackedInt32Array = []
	var faces: PackedVector3Array = []
	for strip: Array in strips:
		vertices.append_array(strip[0])
		normals.append_array(strip[1])
		uvs.append_array(strip[2])
		indices.append_array(strip[3])
		faces.append_array(strip[4])
	_add_piece("Land", vertices, normals, uvs, indices, faces, _material)


## Rows of the land from one to before another: corners, normals, places on the map, triangles, and those as faces.
func _strip(from: int, to: int) -> Array:
	var vertices: PackedVector3Array = []
	var normals: PackedVector3Array = []
	var uvs: PackedVector2Array = []
	var indices: PackedInt32Array = []
	var faces: PackedVector3Array = []
	for j: int in range(from, to):
		var z: float = j * _step - _half
		for i: int in _columns:
			var x: float = i * _step - _half
			var a: int = j * _columns + i
			vertices.append(Vector3(x, _heights[a], z))
			uvs.append(Vector2(x, z))
			normals.append(Vector3(_land(x - _step, z) - _land(x + _step, z), 2.0 * _step,
					_land(x, z - _step) - _land(x, z + _step)).normalized())
			if i < _columns - 1 and j < _columns - 1:
				var here := Vector3(x, _heights[a], z)
				var east := Vector3((i + 1) * _step - _half, _heights[a + 1], z)
				var south := Vector3(x, _heights[a + _columns], (j + 1) * _step - _half)
				var across := Vector3(east.x, _heights[a + _columns + 1], south.z)
				for corner: int in [a, a + 1, a + _columns + 1, a, a + _columns + 1, a + _columns]:
					indices.append(corner)
				for corner: Vector3 in [here, east, across, here, across, south]:
					faces.append(corner)
	return [vertices, normals, uvs, indices, faces]


func _build_pavements() -> void:
	var about: Dictionary = _info["pavements"]
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(_path("map_data/pavements.bin"))
	bytes = bytes.decompress(int(about["bytes"]), FileAccess.COMPRESSION_DEFLATE)
	assert(bytes.size() == int(about["bytes"]), "pavements.bin of %s is damaged" % id)
	var material: ShaderMaterial = _material.duplicate()
	material.set_shader_parameter(&"raised", true)
	var tiles: Array = about["tiles"]
	var starts: PackedInt32Array = []
	var results: Array = []
	var at: int = 0
	for tile: Array in tiles:
		starts.append(at)
		at += (int(tile[0]) + int(tile[1])) * 4
	results.resize(tiles.size())
	var work: Callable = func(n: int) -> void:
		results[n] = _slabs(bytes, starts[n], int(tiles[n][0]), int(tiles[n][1]), 1.0 / float(about["scale"]))
	# Numbers only: nothing in here asks the rendering server.
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(work, tiles.size()))
	for n: int in tiles.size():
		if results[n][0].is_empty():
			continue
		var mesh: MeshInstance3D = _add_piece("Pavement_%d" % n, results[n][0], results[n][1], results[n][2], [], results[n][0], material)
		mesh.visibility_range_end = SLABS_TO


## Corners, normals and places on the map of one tile's slabs: tops first, then kerbs.
func _slabs(bytes: PackedByteArray, start: int, tops: int, kerbs: int, scale_by: float) -> Array:
	var vertices: PackedVector3Array = []
	var normals: PackedVector3Array = []
	var at: int = start
	for i: int in tops:
		var x: float = bytes.decode_s16(at) * scale_by
		var z: float = bytes.decode_s16(at + 2) * scale_by
		at += 4
		vertices.append(Vector3(x, _land(x, z) + KERB, z))
		normals.append(Vector3.UP)
	for i: int in kerbs >> 1:
		var a := Vector3(bytes.decode_s16(at), 0.0, bytes.decode_s16(at + 2)) * scale_by
		var b := Vector3(bytes.decode_s16(at + 4), 0.0, bytes.decode_s16(at + 6)) * scale_by
		at += 8
		a.y = _land(a.x, a.z) + KERB
		b.y = _land(b.x, b.z) + KERB
		var down := Vector3(0.0, -KERB - 0.05, 0.0)
		vertices.append_array([b, a, a + down, b, a + down, b + down])
		var out := Vector3(b.z - a.z, 0.0, a.x - b.x).normalized()
		for corner: int in 6:
			normals.append(out)
	return [vertices, normals, _places(vertices)]


## Where corners are on the map, which is where the ground's pictures lie.
static func _places(vertices: PackedVector3Array) -> PackedVector2Array:
	var uvs: PackedVector2Array = []
	uvs.resize(vertices.size())
	for i: int in vertices.size():
		uvs[i] = Vector2(vertices[i].x, vertices[i].z)
	return uvs


func _add_piece(title: String, vertices: PackedVector3Array, normals: PackedVector3Array, uvs: PackedVector2Array,
		indices: PackedInt32Array, faces: PackedVector3Array, material: Material) -> MeshInstance3D:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	# The same for every corner: doubled up, which is far quicker than one after the other.
	var tangents: PackedFloat32Array = [1.0, 0.0, 0.0, 1.0]
	while tangents.size() < vertices.size() * 4:
		tangents.append_array(tangents.duplicate())
	tangents.resize(vertices.size() * 4)
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	if not indices.is_empty():
		arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var instance := MeshInstance3D.new()
	instance.name = title + "Mesh"
	instance.mesh = mesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	var body := StaticBody3D.new()
	body.name = title
	body.collision_layer = 1
	body.collision_mask = 0
	body.add_child(collider)
	body.add_child(instance)
	_ground.add_child(body)
	return instance


## A flat strip lying on the land, its middle and half its length and width given.
func _add_strip(tool: SurfaceTool, middle: Vector2, along: Vector2, side: Vector2, lift: float) -> void:
	var corners: Array[Vector3] = []
	for corner: Vector2 in [middle - along + side, middle + along + side, middle + along - side, middle - along - side]:
		corners.append(Vector3(corner.x, _road_height(corner.x, corner.y) + lift, corner.y))
	for i: int in [0, 1, 2, 0, 2, 3]:
		tool.set_normal(Vector3.UP)
		tool.add_vertex(corners[i])


## The railway: sleepers and two rails, looks only.
func _build_rails() -> void:
	var wood := SurfaceTool.new()
	var steel := SurfaceTool.new()
	wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	steel.begin(Mesh.PRIMITIVE_TRIANGLES)
	for line: Array in _info["rails"]:
		for i: int in range(1, line.size()):
			var a := Vector2(line[i - 1][0], line[i - 1][1])
			var b := Vector2(line[i][0], line[i][1])
			var along: Vector2 = (b - a).normalized()
			var across: Vector2 = along.orthogonal()
			var count: int = maxi(roundi(a.distance_to(b) / 0.8), 1)
			for k: int in count:
				var at: Vector2 = a.lerp(b, (k + 0.5) / count)
				if maxf(absf(at.x), absf(at.y)) > _half - 1.0:
					continue
				_add_strip(wood, at, along * 0.12, across * 0.95, 0.03)
				if k % 5 == 0:
					var half: float = minf(5.0, count - k) * a.distance_to(b) / count * 0.5
					var middle: Vector2 = a + along * (a.distance_to(b) * k / count + half)
					for way: float in [-0.5, 0.5]:
						_add_strip(steel, middle + across * GAUGE * way, along * half, across * 0.035, 0.12)
	for part: Array in [["Sleepers", wood, Color(0.13, 0.10, 0.08), 0.0], ["Rails", steel, Color(0.33, 0.27, 0.23), 0.5]]:
		var material := StandardMaterial3D.new()
		material.albedo_color = part[2]
		material.metallic = part[3]
		material.roughness = 0.6
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		var instance := MeshInstance3D.new()
		instance.name = part[0]
		instance.mesh = (part[1] as SurfaceTool).commit()
		instance.material_override = material
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(instance)


## Where the piers are. The land under them stays under them: the measured heights know banks and buildings
## that would stand through the concrete.
func _read_piers() -> void:
	for shape: Array in _info["piers"]:
		var ring: PackedVector2Array = []
		for corner: Array in shape:
			ring.append(Vector2(corner[0], corner[1]))
		_piers.append(ring)
		var room := Rect2(ring[0], Vector2.ZERO)
		for corner: Vector2 in ring:
			room = room.expand(corner)
		for j: int in range(maxi(ceili((room.position.y + _half) / _step), 0), mini(floori((room.end.y + _half) / _step), _columns - 1) + 1):
			for i: int in range(maxi(ceili((room.position.x + _half) / _step), 0), mini(floori((room.end.x + _half) / _step), _columns - 1) + 1):
				if Geometry2D.is_point_in_polygon(Vector2(i, j) * _step - Vector2(_half, _half), ring):
					_heights[j * _columns + i] = minf(_heights[j * _columns + i], DECK - PIER_THICK)


## The lake at height zero, out to the horizon: all land stands over it. And its piers.
func _build_lake() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(_half, _half) * 2.0 * APRON
	var water := ShaderMaterial.new()
	water.shader = load("res://world/city/city_water.gdshader")
	water.set_shader_parameter(&"ripples", load(TEXTURES.path_join("dust_normal.webp")))
	var lake := MeshInstance3D.new()
	lake.name = "Lake"
	lake.mesh = plane
	lake.material_override = water
	lake.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lake)
	for n_pier: int in _piers.size():
		var ring: PackedVector2Array = _piers[n_pier]
		var concrete := ShaderMaterial.new()
		concrete.shader = preload("res://world/city/pier.gdshader")
		var longest := Vector2.ZERO
		for n: int in ring.size():
			var side: Vector2 = ring[(n + 1) % ring.size()] - ring[n]
			if side.length() > longest.length():
				longest = side
		concrete.set_shader_parameter(&"along", longest.normalized())
		var vertices: PackedVector3Array = []
		var normals: PackedVector3Array = []
		for i: int in Geometry2D.triangulate_polygon(ring):
			vertices.append(Vector3(ring[i].x, DECK, ring[i].y))
			normals.append(Vector3.UP)
		for i: int in range(0, vertices.size(), 3):
			if (vertices[i + 1] - vertices[i]).cross(vertices[i + 2] - vertices[i]).y > 0.0:
				var swap: Vector3 = vertices[i + 1]
				vertices[i + 1] = vertices[i + 2]
				vertices[i + 2] = swap
		for i: int in ring.size():
			var a := Vector3(ring[i].x, DECK, ring[i].y)
			var b := Vector3(ring[(i + 1) % ring.size()].x, DECK, ring[(i + 1) % ring.size()].y)
			var down := Vector3(0.0, -5.0, 0.0)
			vertices.append_array([b, a, a + down, b, a + down, b + down])
			for corner: int in 6:
				normals.append(Vector3(b.z - a.z, 0.0, a.x - b.x).normalized())
		_add_piece("Pier_%d" % (n_pier + 1), vertices, normals, _places(vertices), [], vertices, concrete)


## Looks only: plain country from the edge of the land out into the haze.
## The land beyond the map's edge, `part` times as far out. Towards the open sea ("sea": [x, z]) it dips under the water.
func _apron_at(edge: Vector3, part: float) -> Vector3:
	var high: float = edge.y
	if _place.has("sea") and Vector2(edge.x, edge.z).normalized().dot(Vector2(_place["sea"][0], _place["sea"][1]).normalized()) > SEAWARD:
		high = minf(high, SEA_BED)
	return Vector3(edge.x * part, high, edge.z * part)


func _build_apron() -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.UP)
	var last: int = _columns - 1
	var edge: Array[Vector2i] = []
	for i: int in last:
		edge.append(Vector2i(i, 0))
	for i: int in last:
		edge.append(Vector2i(last, i))
	for i: int in last:
		edge.append(Vector2i(last - i, last))
	for i: int in last:
		edge.append(Vector2i(0, last - i))
	var around: String = _path("map_data/around.json")
	if CitySurroundings.known(around):
		var rim := PackedVector3Array()
		for at: Vector2i in edge:
			rim.append(Vector3(at.x * _step - _half, _heights[at.y * _columns + at.x], at.y * _step - _half))
		var country := CitySurroundings.new()
		country.name = "Surroundings"
		_country = country
		add_child(country)
		country.setup(around, _half, _land, rim, {"palms": has_palms(), "water": _place.has("lake"),
				"grass": Color(0.40, 0.46, 0.24) if has_palms() else Color(0.44, 0.45, 0.26), "soil": Color(0.60, 0.52, 0.40) if has_palms() else Color(0.55, 0.42, 0.30)})
		return
	for n: int in edge.size():
		var a: Vector2i = edge[n]
		var b: Vector2i = edge[(n + 1) % edge.size()]
		var near_a := Vector3(a.x * _step - _half, _heights[a.y * _columns + a.x], a.y * _step - _half)
		var near_b := Vector3(b.x * _step - _half, _heights[b.y * _columns + b.x], b.y * _step - _half)
		var shore_a: Vector3 = _apron_at(near_a, BEACH)
		var shore_b: Vector3 = _apron_at(near_b, BEACH)
		var far_a: Vector3 = _apron_at(near_a, APRON)
		var far_b: Vector3 = _apron_at(near_b, APRON)
		for corner: Vector3 in [near_a, shore_a, near_b, near_b, shore_a, shore_b, shore_a, far_a, shore_b, shore_b, far_a, far_b]:
			tool.add_vertex(corner)
	var earth := StandardMaterial3D.new()
	earth.albedo_color = Color(0.24, 0.30, 0.15) if has_palms() else Color(0.42, 0.40, 0.25)
	earth.roughness = 1.0
	earth.cull_mode = BaseMaterial3D.CULL_DISABLED
	var instance := MeshInstance3D.new()
	instance.name = "Apron"
	instance.mesh = tool.commit()
	instance.material_override = earth
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


func _read_decks() -> void:
	for entry: Dictionary in _info.get("decks", []):
		var deck := Deck.new()
		deck.road = float(entry["width"]) * 0.5
		deck.edge = deck.road + float(entry["walk"])
		for point: Array in entry["line"]:
			deck.line.append(Vector3(point[0], point[2], point[1]))
			var here := Rect2(point[0], point[1], 0.0, 0.0).grow(deck.edge)
			deck.bounds = here if deck.line.size() == 1 else deck.bounds.merge(here)
		_decks.append(deck)


## Two triangles seen from the side `out` points to.
static func _quad(to: PackedVector3Array, normals: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3) -> void:
	to.append_array([a, c, b, a, d, c] if (b - a).cross(c - a).dot(out) > 0.0 else [a, b, c, a, c, d])
	for corner: int in 6:
		normals.append(out)


static func _box(to: PackedVector3Array, normals: PackedVector3Array, middle: Vector3, along: Vector3, up: Vector3, side: Vector3) -> void:
	for axes: Array in [[along, up, side], [up, side, along], [side, along, up]]:
		for way: float in [-1.0, 1.0]:
			var face: Vector3 = middle + axes[0] * way
			_quad(to, normals, face - axes[1] - axes[2], face + axes[1] - axes[2], face + axes[1] + axes[2],
					face - axes[1] + axes[2], (axes[0] as Vector3).normalized() * way)


## Bridges: road, pavements, beams, pillars and railings. A railing stops whoever runs into it.
func _build_decks() -> void:
	var concrete := StandardMaterial3D.new()
	concrete.albedo_color = Color(0.50, 0.48, 0.44)
	concrete.roughness = 0.95
	var tar := StandardMaterial3D.new()
	tar.albedo_texture = load(TEXTURES.path_join("tarmac_albedo.webp"))
	tar.normal_enabled = true
	tar.normal_texture = load(TEXTURES.path_join("tarmac_normal.webp"))
	tar.uv1_scale = Vector3.ONE / 3.0
	tar.roughness = 0.9
	for deck: Deck in _decks:
		var road: PackedVector3Array = []
		var road_normals: PackedVector3Array = []
		var body: PackedVector3Array = []
		var body_normals: PackedVector3Array = []
		var stops: PackedVector3Array = []
		var unused: PackedVector3Array = []
		var sides: PackedVector3Array = []
		for i: int in deck.line.size():
			var way: Vector3 = deck.line[mini(i + 1, deck.line.size() - 1)] - deck.line[maxi(i - 1, 0)]
			sides.append(Vector3(-way.z, 0.0, way.x).normalized())
		var since: float = 0.0
		for i: int in range(1, deck.line.size()):
			var a: Vector3 = deck.line[i - 1] + Vector3.UP * DECK_LIFT
			var b: Vector3 = deck.line[i] + Vector3.UP * DECK_LIFT
			var sa: Vector3 = sides[i - 1]
			var sb: Vector3 = sides[i]
			_quad(road, road_normals, a - sa * deck.road, b - sb * deck.road, b + sb * deck.road, a + sa * deck.road, Vector3.UP)
			var kerb := Vector3.UP * KERB
			var under := Vector3.DOWN * BEAM
			_quad(body, body_normals, a - sa * deck.edge + under, b - sb * deck.edge + under, b + sb * deck.edge + under,
					a + sa * deck.edge + under, Vector3.DOWN)
			for hand: float in [-1.0, 1.0]:
				var ia: Vector3 = a + sa * deck.road * hand
				var ib: Vector3 = b + sb * deck.road * hand
				var oa: Vector3 = a + sa * deck.edge * hand
				var ob: Vector3 = b + sb * deck.edge * hand
				_quad(body, body_normals, ia, ib, ib + kerb, ia + kerb, -sa * hand)
				_quad(body, body_normals, ia + kerb, ib + kerb, ob + kerb, oa + kerb, Vector3.UP)
				_quad(body, body_normals, oa + kerb, ob + kerb, ob + under, oa + under, sa * hand)
				var rail := Vector3.UP * (KERB + 1.1)
				for out: float in [-1.0, 1.0]:
					_quad(stops, unused, oa, ob, ob + rail, oa + rail, sa * out)
				var inset: Vector3 = sa * hand * 0.08
				_box(body, body_normals, oa - inset + rail * 0.5, (b - a).normalized() * 0.06, Vector3.UP * (KERB + 1.1) * 0.5, sa * 0.06)
				for level: float in [0.55, 1.1]:
					_box(body, body_normals, (oa + ob) * 0.5 - inset + Vector3.UP * (KERB + level), (ob - oa) * 0.5, Vector3.UP * 0.04, sa * 0.04)
			since += a.distance_to(b)
			if since >= 16.0 and _land(b.x, b.z) < 0.0:
				since = 0.0
				var top: float = b.y - BEAM
				_box(body, body_normals, Vector3(b.x, (top - 6.0) * 0.5, b.z), (b - a).normalized() * 0.5, Vector3.UP * (top + 6.0) * 0.5,
						sb * deck.edge * 0.7)
		_add_piece("BridgeRoad", road, road_normals, _places(road), [], road, tar)
		var beams: MeshInstance3D = _add_piece("Bridge", body, body_normals, _places(body), [], body, concrete)
		beams.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		var wall := ConcavePolygonShape3D.new()
		wall.set_faces(stops)
		var collider := CollisionShape3D.new()
		collider.shape = wall
		beams.get_parent().add_child(collider)


## White paint: the middle of the wider streets, and zebra crossings.
func _build_dashes() -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for dash: Array in _info["dashes"]:
		var along := Vector2(dash[2], dash[3]).normalized() * 1.0
		var side: Vector2 = along.orthogonal() * 0.055
		_add_strip(tool, Vector2(dash[0], dash[1]), along, side, 0.012)
	for crossing: Array in _info["crossings"]:
		var along := Vector2(crossing[2], crossing[3]).normalized() * 1.5
		var across: Vector2 = along.orthogonal().normalized()
		var bars: int = int(float(crossing[4]) - 0.2)
		for bar: int in bars:
			var middle: Vector2 = Vector2(crossing[0], crossing[1]) + across * (bar - (bars - 1) * 0.5)
			_add_strip(tool, middle, along, across * 0.25, 0.012)
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.62, 0.61, 0.56)
	paint.roughness = 0.8
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	var instance := MeshInstance3D.new()
	instance.name = "Dashes"
	instance.mesh = tool.commit()
	instance.material_override = paint
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


## Houses with the real footprints and heights, their walls drawn by a shader, until the building kits stand there.
func show_blocks() -> void:
	const ShopKit = preload("res://world/city/building_kit.gd")
	var shop_planes := PackedVector3Array()
	var parapets: Dictionary = {}
	var distant := SurfaceTool.new()
	distant.begin(Mesh.PRIMITIVE_TRIANGLES)
	var walls := SurfaceTool.new()
	var decks := SurfaceTool.new()
	var iron := SurfaceTool.new()
	var straw := SurfaceTool.new()
	var tanks: Array[Transform3D] = []
	var towers := PackedInt32Array()
	var old := PackedInt32Array()
	var index: int = -1
	var named: Dictionary = TownServices.houses(self)
	for tool: SurfaceTool in [walls, decks, iron, straw]:
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var modelled: Dictionary = landmark_buildings()
	for building: Dictionary in _info["buildings"]:
		index += 1
		if modelled.has(index):
			continue
		if is_old(index):
			old.append(index)
			continue
		if is_tower(index):
			towers.append(index)
			continue
		var front: int = front_of(index)
		var trades: bool = building["kind"] in ["shops", "kiosk"] and not named.has(index)
		var door: int = shop_side(index) if trades else front
		var ring: PackedVector2Array = []
		var low: float = INF
		for corner: Array in building["shape"]:
			ring.append(Vector2(corner[0], corner[1]))
			low = minf(low, _land(corner[0], corner[1]))
		var number: int = int(building["seed"])
		var floors: float = float(building["floors"])
		var inside: float = floor_of(index)
		var roof: float = inside + FLOOR * floors
		var fitted: bool = id == &"kisumu" and trades and door >= 0 and ShopKit.serves(building, ring[door], ring[(door + 1) % ring.size()])
		if fitted:
			inside = floor_of(index)
			roof = inside + ShopKit.GROUND + FLOOR * (floors - 1.0)
		var paint: Color = PAINTS[number % PAINTS.size()]
		paint = paint.darkened(float(number / 7 % 10) * 0.022)
		# Small houses have a roof of iron sheets, the others a flat one behind a low wall.
		var gable: bool = ring.size() == 4 and floors <= 2.0 and _square(ring)
		var hut: bool = not fitted and floors < 2.0 and is_round(ring)
		if hut:
			roof = inside + 2.5
		var top: float = roof if gable or hut else roof + 0.75
		if fitted:
			parapets[index] = top - roof
		var girth: float = 0.0
		for i: int in ring.size():
			girth += ring[i].distance_to(ring[(i + 1) % ring.size()])
		var gone: float = 0.0
		for i: int in ring.size():
			var a: Vector2 = ring[i]
			var b: Vector2 = ring[(i + 1) % ring.size()]
			var long: float = a.distance_to(b)
			walls.set_normal(Vector3(b.y - a.y, 0.0, a.x - b.x).normalized())
			# The house's own number, in the upper half for the side with the shops.
			paint.a = float(number % 120) / 255.0 + (133.0 / 255.0 if i == door and trades and not hut else 0.0)
			walls.set_color(paint)
			# Below 0: the side with the front door, and a round hut.
			walls.set_uv2(Vector2(-girth, -FLOOR) if hut else Vector2(-long if i == door else long, roof - inside))
			for corner: Vector3 in [Vector3(b.x, top, b.y), Vector3(a.x, top, a.y), Vector3(a.x, low - 0.3, a.y),
					Vector3(b.x, top, b.y), Vector3(a.x, low - 0.3, a.y), Vector3(b.x, low - 0.3, b.y)]:
				walls.set_uv(Vector2(gone + (long if corner.x == b.x and corner.z == b.y else 0.0), corner.y - inside))
				if fitted and i == door:
					shop_planes.append(corner)
					distant.set_normal(Vector3(b.y-a.y,0,a.x-b.x).normalized())
					distant.set_color(ShopKit.distant_colour(number))
					distant.set_uv2(Vector2(long,roof-inside))
					distant.set_uv(Vector2(long if corner.x==b.x and corner.z==b.y else 0.,corner.y-inside))
					distant.add_vertex(corner)
				else:
					walls.add_vertex(corner)
			if hut:
				gone += long
		decks.set_normal(Vector3.UP)
		for i: int in Geometry2D.triangulate_polygon(ring):
			decks.add_vertex(Vector3(ring[i].x, roof, ring[i].y))
		if hut:
			_thatch(straw, ring, roof, number)
		elif gable:
			_iron_roof(iron, ring, roof, number, fitted)
		elif number % 3 == 0:
			var middle := Vector2.ZERO
			for corner: Vector2 in ring:
				middle += corner / ring.size()
			if Geometry2D.is_point_in_polygon(middle, ring):
				tanks.append(Transform3D(Basis.IDENTITY, Vector3(middle.x, roof + 1.35, middle.y)))
	var wall: ShaderMaterial = _walls
	wall.shader = load("res://world/city/house_wall.gdshader")
	wall.set_shader_parameter("storey", FLOOR)
	var cement := StandardMaterial3D.new()
	cement.albedo_color = Color(0.42, 0.40, 0.37)
	cement.cull_mode = BaseMaterial3D.CULL_DISABLED
	cement.roughness = 0.95
	var mesh: ArrayMesh = walls.commit()
	mesh = decks.commit(mesh)
	mesh.surface_set_material(0, wall)
	mesh.surface_set_material(1, cement)
	var instance := MeshInstance3D.new()
	instance.name = "Blocks"
	instance.mesh = mesh
	add_child(instance)
	instance.create_trimesh_collision()
	# Preserve the original collision planes at the recessed shop counters.
	if not shop_planes.is_empty():
		var barrier := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var planes := ConcavePolygonShape3D.new()
		planes.set_faces(shop_planes)
		shape.shape = planes
		barrier.add_child(shape)
		instance.add_child(barrier)
	iron.generate_tangents()
	var roofs := MeshInstance3D.new()
	roofs.name = "Roofs"
	roofs.mesh = iron.commit()
	if roofs.mesh.get_surface_count() > 0:
		roofs.material_override = sheet_material()
	add_child(roofs)
	var grass := ShaderMaterial.new()
	grass.shader = load("res://world/city/thatch.gdshader")
	var thatch := MeshInstance3D.new()
	thatch.name = "Thatch"
	thatch.mesh = straw.commit()
	if thatch.mesh.get_surface_count() > 0:
		thatch.material_override = grass
	add_child(thatch)
	_show_tanks(tanks)
	if not towers.is_empty():
		var tall := CityTowers.new()
		add_child(tall)
		tall.build(self, towers)
	if not old.is_empty():
		var quarter := OldTown.new()
		add_child(quarter)
		quarter.build(self, old)
	if _place.has("fort"):
		var fort := SeaFort.new()
		add_child(fort)
		fort.build(self, _place["fort"])
	if not modelled.is_empty():
		var known := CityLandmarks.new()
		add_child(known)
		known.build(self, modelled)
	if _info.has("viaducts"):
		Viaducts.put_on(self, _info["viaducts"])
	for at: Array in _place.get("tusks", []):
		var tusks := Tusks.new()
		add_child(tusks)
		tusks.build(self, Vector2(at[0], at[1]))
	if _place.has("conference_tower"):
		var centre := ConferenceTower.new()
		add_child(centre)
		centre.build(self, _place["conference_tower"])
	var lamps := StreetLights.new()
	lamps.setup(self)
	add_child(lamps)
	var yards := TownYards.new()
	yards.name = "Yards"
	add_child(yards)
	yards.setup(self)
	if id == &"kisumu":
		var street := ShopKit.new()
		street.name = "ShopFronts"
		add_child(street)
		street.parapets = parapets
		street.setup(self, yards)
		if not shop_planes.is_empty():
			var far_fronts := MeshInstance3D.new()
			far_fronts.name = "DistantFronts"
			far_fronts.mesh = distant.commit()
			var print_wall := ShaderMaterial.new()
			print_wall.shader = preload("res://world/city/shop_distance.gdshader")
			far_fronts.material_override = print_wall
			street.add_child(far_fronts)
	var services := TownServices.new()
	services.name = "Services"
	add_child(services)
	services.setup(self, yards)
	var tufts := TownGrass.new()
	tufts.name = "Grass"
	add_child(tufts)
	tufts.setup(self, yards)


## Painted iron sheets; the paint is the vertex colour.
static func sheet_material() -> StandardMaterial3D:
	var sheets := StandardMaterial3D.new()
	sheets.vertex_color_use_as_albedo = true
	sheets.vertex_color_is_srgb = true
	sheets.cull_mode = BaseMaterial3D.CULL_DISABLED
	sheets.metallic = 0.35
	sheets.roughness = 0.5
	sheets.normal_enabled = true
	sheets.normal_texture = _ribs()
	return sheets


## Metres from the nearest street or pavement, no more than the fields reach; negative on one.
func street_clearance(local: Vector3) -> float:
	return minf(_field(local, Field.ROAD), _field(local, Field.WALK))


## Metres from the nearest carriageway, no more than the fields reach; negative on one.
func road_clearance(local: Vector3) -> float:
	return _field(local, Field.ROAD)


## Height of the bare land in the map's own space.
func ground_at(at: Vector2) -> float:
	return _land(at.x, at.y)


## Height of a building's ground floor: follows the front side so doors do not hang,
## while staying within MAX_BURY of the highest corner so a wall remains visible behind.
func floor_of(index: int) -> float:
	var shape: Array = _info["buildings"][index]["shape"]
	var corner_high: float = -INF
	for corner: Array in shape:
		corner_high = maxf(corner_high, _land(corner[0], corner[1]))
	var front: int = front_of(index)
	var a := Vector2(shape[front][0], shape[front][1])
	var b := Vector2(shape[(front + 1) % shape.size()][0], shape[(front + 1) % shape.size()][1])
	var steps: int = maxi(ceili(a.distance_to(b) / 2.0), 1)
	var front_high: float = -INF
	for s: int in steps + 1:
		var pt: Vector2 = a.lerp(b, float(s) / steps)
		front_high = maxf(front_high, _land(pt.x, pt.y))
	return maxf(front_high + PLINTH, corner_high - MAX_BURY)


## The room to be left free round the town's shops and its landmark, see keep_clear.gd.
func keep_clear() -> RefCounted:
	if _keep == null:
		_keep = preload("res://world/city/keep_clear.gd").new(self)
	return _keep


## Best side for a shop door: front_of() if its step fits within [-0.35, 1.2] m and steps have room,
## otherwise another side with bays that fits; -1 if no side fits. No house may stand close before it.
func shop_side(index: int) -> int:
	if not _shop_sides.has(index):
		var side: int = _best_side(index, 3.0)
		# Rather a tighter street than a shop with no front at all.
		_shop_sides[index] = side if side >= 0 else _best_side(index, 2.0)
	return _shop_sides[index]


## shop_side() with no other house nearer than `room` before the wall.
func _best_side(index: int, room: float) -> int:
	if _b_grid.is_empty():
		_index_buildings()
	var ring: PackedVector2Array = _b_rings[index]
	var inside: float = floor_of(index)
	var front: int = front_of(index)
	var best: int = -1
	var best_score: float = -INF
	for i: int in ring.size():
		var a: Vector2 = ring[i]
		var b: Vector2 = ring[(i + 1) % ring.size()]
		var long: float = a.distance_to(b)
		if bays(long) == 0:
			continue
		var out: Vector2 = outward(ring, i)
		var mid: Vector2 = (a + b) * 0.5
		var sample: Vector2 = mid + out * 0.6
		if crowded(a, b, out, room, index):
			continue
		if _house_at_other(sample, index) >= 0:
			continue
		var ground: float = _surface_y(sample)
		var step: float = inside - ground
		if step > 1.2 or step < -0.35:
			continue
		if step > 0.35 and not _steps_fit(mid, out, 0.0, inside, index):
			continue
		if i == front:
			return i
		var score: float = minf(long, 14.0) * 0.12 - street_clearance(Vector3(sample.x + out.x * 3.4, 0.0, sample.y + out.y * 3.4)) - maxf(step - 0.35, 0.0) * 0.5
		if score > best_score:
			best_score = score
			best = i
	return best


## Whether another house stands closer than `deep` before the wall from a to b.
func crowded(a: Vector2, b: Vector2, out: Vector2, deep: float, own: int) -> bool:
	if _b_grid.is_empty():
		_index_buildings()
	var in_from: Vector2 = (b - a).normalized() * 0.2
	var room := PackedVector2Array([a + in_from + out * 0.05, b - in_from + out * 0.05, b - in_from + out * deep, a + in_from + out * deep])
	var box := Rect2(room[0], Vector2.ZERO).expand(room[1]).expand(room[2]).expand(room[3])
	for x: int in range(floori(box.position.x / 16.0), floori(box.end.x / 16.0) + 1):
		for z: int in range(floori(box.position.y / 16.0), floori(box.end.y / 16.0) + 1):
			for i: int in _b_grid.get(Vector2i(x, z), []):
				if i != own and box.intersects(_b_boxes[i]) and not Geometry2D.intersect_polygons(room, _b_rings[i]).is_empty():
					return true
	return false


func _surface_y(at: Vector2) -> float:
	return _land(at.x, at.y) + (KERB if _on_pavement(Vector3(at.x, 0.0, at.y)) else 0.0)


func _steps_fit(middle: Vector2, out: Vector2, reach: float, inside: float, own: int) -> bool:
	var built: int = 0
	for n: int in range(1, 13):
		var far: float = reach + 0.3 * n
		var top: float = inside - 0.18 * n
		var ahead: Vector2 = middle + out * far
		var ground: float = _surface_y(ahead)
		if top <= ground + 0.02:
			break
		if absf(ahead.x) > _half - 4.0 or absf(ahead.y) > _half - 4.0 or _land(ahead.x, ahead.y) < 0.35:
			break
		if road_clearance(Vector3(ahead.x, 0.0, ahead.y)) < 0.45 or _house_at_other(ahead, own) >= 0:
			break
		built = n
	var end_pt: Vector2 = middle + out * (reach + 0.3 * built + 0.3)
	return (inside - 0.18 * built) - _surface_y(end_pt) <= 0.35


func _index_buildings() -> void:
	_b_grid.clear()
	_b_rings.clear()
	_b_boxes.clear()
	var list: Array = _info["buildings"]
	for i: int in list.size():
		var ring: PackedVector2Array = []
		var box: Rect2
		for corner: Array in list[i]["shape"]:
			var pt := Vector2(corner[0], corner[1])
			ring.append(pt)
			box = Rect2(pt, Vector2.ZERO) if ring.size() == 1 else box.expand(pt)
		_b_rings.append(ring)
		_b_boxes.append(box)
		for cx: int in range(floori(box.position.x / 16.0), floori(box.end.x / 16.0) + 1):
			for cz: int in range(floori(box.position.y / 16.0), floori(box.end.y / 16.0) + 1):
				_b_grid.get_or_add(Vector2i(cx, cz), []).append(i)


func _house_at_other(at: Vector2, own: int) -> int:
	var cell := Vector2i(floori(at.x / 16.0), floori(at.y / 16.0))
	for i: int in _b_grid.get(cell, []):
		if i != own and _b_boxes[i].has_point(at) and Geometry2D.is_point_in_polygon(at, _b_rings[i]):
			return i
	return -1


## The side of a building that looks at the street: its number in the ring.
func front_of(index: int) -> int:
	var ring: PackedVector2Array = []
	for corner: Array in _info["buildings"][index]["shape"]:
		ring.append(Vector2(corner[0], corner[1]))
	var best: float = -INF
	var front: int = 0
	for i: int in ring.size():
		var long: float = ring[i].distance_to(ring[(i + 1) % ring.size()])
		var at: Vector2 = (ring[i] + ring[(i + 1) % ring.size()]) * 0.5 + outward(ring, i) * 4.0
		var worth: float = minf(long, 14.0) * 0.12 - street_clearance(Vector3(at.x, 0.0, at.y)) - (6.0 if bays(long) == 0 else 0.0)
		if worth > best:
			best = worth
			front = i
	return front


## Away from the house, at right angles to one of its sides.
static func outward(ring: PackedVector2Array, side: int) -> Vector2:
	var out: Vector2 = (ring[(side + 1) % ring.size()] - ring[side]).normalized().orthogonal()
	var middle: Vector2 = (ring[side] + ring[(side + 1) % ring.size()]) * 0.5
	return -out if Geometry2D.is_point_in_polygon(middle + out * 0.05, ring) else out


## Windows, doors or shutters side by side in a wall this long; the shader counts the same.
static func bays(long: float) -> int:
	return maxi(floori((long - 0.8) / 2.9), 0)


## Colours of plaster in a lake town.
const PAINTS: Array[Color] = [Color(0.86, 0.80, 0.68), Color(0.80, 0.78, 0.74), Color(0.72, 0.62, 0.50), Color(0.88, 0.76, 0.52), Color(0.60, 0.72, 0.74),
	Color(0.90, 0.88, 0.82), Color(0.76, 0.56, 0.46), Color(0.66, 0.74, 0.62), Color(0.83, 0.70, 0.62), Color(0.74, 0.72, 0.66)]
const SHEETS: Array[Color] = [Color(0.62, 0.63, 0.64), Color(0.50, 0.30, 0.22), Color(0.55, 0.56, 0.57), Color(0.42, 0.18, 0.15), Color(0.22, 0.36, 0.30), Color(0.24, 0.32, 0.45), Color(0.58, 0.48, 0.42)]
const EAVES: float = 0.55 ## m a roof reaches over the wall


## Whether four corners are nearly a rectangle.
static func _square(ring: PackedVector2Array) -> bool:
	for i: int in 4:
		var a: Vector2 = (ring[(i + 1) % 4] - ring[i]).normalized()
		var b: Vector2 = (ring[(i + 2) % 4] - ring[(i + 1) % 4]).normalized()
		if absf(a.dot(b)) > 0.25:
			return false
	return minf(ring[0].distance_to(ring[1]), ring[1].distance_to(ring[2])) < 16.0


## Whether a small house is a round hut: many corners, all as far from the middle.
static func is_round(ring: PackedVector2Array) -> bool:
	if ring.size() < 8:
		return false
	var middle := Vector2.ZERO
	for corner: Vector2 in ring:
		middle += corner / ring.size()
	var near: float = INF
	var far: float = 0.0
	for corner: Vector2 in ring:
		near = minf(near, corner.distance_to(middle))
		far = maxf(far, corner.distance_to(middle))
	return far < 7.0 and near > far * 0.85


## A cone of grass that hangs over the wall, with a thick edge.
static func _thatch(tool: SurfaceTool, ring: PackedVector2Array, roof: float, number: int) -> void:
	var middle := Vector2.ZERO
	for corner: Vector2 in ring:
		middle += corner / ring.size()
	var wide: float = middle.distance_to(ring[0])
	var pitch: float = 0.80 + 0.03 * float(number % 6)
	var eave: float = roof - 0.6 * pitch + 0.08
	var tip := Vector3(middle.x, eave + (wide + 0.6) * pitch, middle.y)
	var gone: float = 0.0
	for i: int in ring.size():
		var a: Vector2 = ring[i] + (ring[i] - middle).normalized() * 0.6
		var b: Vector2 = ring[(i + 1) % ring.size()] + (ring[(i + 1) % ring.size()] - middle).normalized() * 0.6
		var long: float = a.distance_to(b)
		var slant: float = (wide + 0.6) * sqrt(1.0 + pitch * pitch)
		var low := Vector3(0.0, eave - 0.22, 0.0)
		var high := Vector3(0.0, eave, 0.0)
		var p := Vector3(a.x, 0.0, a.y)
		var q := Vector3(b.x, 0.0, b.y)
		for corner: Array in [[p + high, a, gone, 0.0], [q + high, b, gone + long, 0.0], [tip, (a + b) * 0.5, gone + long * 0.5, slant],
				[p + low, a, gone, -0.22], [q + low, b, gone + long, -0.22], [q + high, b, gone + long, 0.0],
				[p + low, a, gone, -0.22], [q + high, b, gone + long, 0.0], [p + high, a, gone, 0.0]]:
			var away: Vector2 = ((corner[1] as Vector2) - middle).normalized()
			tool.set_normal(Vector3(away.x * pitch, 1.0, away.y * pitch).normalized())
			tool.set_uv(Vector2(corner[2], corner[3]))
			tool.add_vertex(corner[0])
		gone += long


## Two slopes, or four, over a house with four corners.
func _iron_roof(tool: SurfaceTool, ring: PackedVector2Array, roof: float, number: int, shop: bool = false) -> void:
	var at: PackedVector2Array = ring
	if at[0].distance_to(at[1]) < at[1].distance_to(at[2]):
		at = PackedVector2Array([ring[1], ring[2], ring[3], ring[0]])
	# From 0 to 1 is a long side.
	var along: Vector2 = (at[1] - at[0]).normalized()
	var over: Vector2 = (at[3] - at[0]).normalized()
	var wide: float = at[0].distance_to(at[3]) + EAVES * 2.0
	var rise: float = wide * 0.5 * (0.30 + 0.12 * float(number % 5) / 4.0)
	var eave: float = roof - EAVES * rise / (wide * 0.5) + 0.06
	var a: Vector2 = at[0] - along * EAVES - over * EAVES
	var b: Vector2 = at[1] + along * EAVES - over * EAVES
	var c: Vector2 = at[2] + along * EAVES + over * EAVES
	var d: Vector2 = at[3] - along * EAVES + over * EAVES
	var hip: float = wide * 0.5 if number % 2 == 0 and a.distance_to(b) > wide * 1.15 else 0.0
	if shop:
		# Gable, clipped gable, half hip or full hip, including narrow plots.
		hip = minf(wide*.5,a.distance_to(b)*.43)*float((number^(number>>5))%4)/3.
	var from: Vector2 = (a + d) * 0.5 + along * hip
	var to: Vector2 = (b + c) * 0.5 - along * hip
	var up := Vector3(0.0, eave, 0.0)
	var ridge := Vector3(0.0, eave + rise, 0.0)
	var points: Array[Vector3] = []
	for p: Vector2 in [a, b, c, d]:
		points.append(Vector3(p.x, 0.0, p.y) + up)
	var one: Vector3 = Vector3(from.x, 0.0, from.y) + ridge
	var two: Vector3 = Vector3(to.x, 0.0, to.y) + ridge
	tool.set_color(SHEETS[number / 11 % SHEETS.size()].darkened(float(number % 4) * 0.05))
	slope(tool, [points[0], points[1], two, one])
	slope(tool, [points[2], points[3], one, two])
	# The ends: a slope, or a wall of sheets under the ridge.
	if hip == 0.0:
		for side: Array in [[at[3], at[0]], [at[1], at[2]]]:
			var middle: Vector2 = (side[0] + side[1]) * 0.5
			slope(tool, [Vector3(side[0].x, roof, side[0].y), Vector3(side[1].x, roof, side[1].y), Vector3(middle.x, eave + rise - 0.05, middle.y)])
	else:
		slope(tool, [points[1], points[2], two])
		slope(tool, [points[3], points[0], one])


## A flat piece whose first two corners are its lower edge; the ribs run up from there.
static func slope(tool: SurfaceTool, corners: Array) -> void:
	var along: Vector3 = (corners[1] - corners[0]).normalized()
	var out: Vector3 = (corners[2] - corners[0]).cross(corners[1] - corners[0]).normalized()
	if out.y < 0.0:
		out = -out
	var up: Vector3 = out.cross(along)
	tool.set_normal(out)
	for i: int in range(1, corners.size() - 1):
		for corner: Vector3 in [corners[0], corners[i], corners[i + 1]]:
			var off: Vector3 = corner - corners[0]
			tool.set_uv(Vector2(off.dot(along) / 0.6, off.dot(up) / 2.4))
			tool.add_vertex(corner)


## Eight ribs of an iron sheet.
static func _ribs() -> ImageTexture:
	var picture := Image.create(128, 4, true, Image.FORMAT_RGB8)
	for x: int in 128:
		var lean := Vector3(-cos(TAU * x / 16.0) * 0.55, 0.0, 1.0).normalized()
		for y: int in 4:
			picture.set_pixel(x, y, Color(lean.x * 0.5 + 0.5, lean.y * 0.5 + 0.5, lean.z * 0.5 + 0.5))
	picture.generate_mipmaps()
	return ImageTexture.create_from_image(picture)


## Black water tanks on the flat roofs, each on a simple stand of four legs and two planks.
func _show_tanks(places: Array[Transform3D]) -> void:
	var tank := CylinderMesh.new()
	tank.top_radius = 0.62
	tank.bottom_radius = 0.75
	tank.height = 1.5
	tank.radial_segments = 14
	tank.rings = 1
	var plastic := StandardMaterial3D.new()
	plastic.albedo_color = Color(0.035, 0.035, 0.04)
	plastic.roughness = 0.45
	tank.material = plastic
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = tank
	many.instance_count = places.size()
	for i: int in places.size():
		many.set_instance_transform(i, places[i])
	var shown := MultiMeshInstance3D.new()
	shown.name = "Tanks"
	shown.multimesh = many
	add_child(shown)
	# Tank origin is roof + 1.35 m and tank bottom is at local y = -0.75 m, so legs span -1.35 to -0.81 m.
	var stand_tool := SurfaceTool.new()
	stand_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var leg := BoxMesh.new()
	leg.size = Vector3(0.08, 0.56, 0.08)
	for lx: float in [-0.48, 0.48]:
		for lz: float in [-0.42, 0.42]:
			stand_tool.append_from(leg, 0, Transform3D(Basis.IDENTITY, Vector3(lx, -1.09, lz)))
	var plank := BoxMesh.new()
	plank.size = Vector3(1.36, 0.06, 0.22)
	for lz: float in [-0.42, 0.42]:
		stand_tool.append_from(plank, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, -0.78, lz)))
	var stand_mesh: ArrayMesh = stand_tool.commit()
	var timber := StandardMaterial3D.new()
	timber.albedo_color = Color(0.16, 0.12, 0.09)
	timber.roughness = 0.85
	stand_mesh.surface_set_material(0, timber)
	var stands_mm := MultiMesh.new()
	stands_mm.transform_format = MultiMesh.TRANSFORM_3D
	stands_mm.mesh = stand_mesh
	stands_mm.instance_count = places.size()
	for i: int in places.size():
		stands_mm.set_instance_transform(i, places[i])
	var stands := MultiMeshInstance3D.new()
	stands.name = "TankStands"
	stands.multimesh = stands_mm
	add_child(stands)
