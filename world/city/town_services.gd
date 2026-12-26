class_name TownServices
extends Node3D
## The real hospitals, offices, banks and phone shops of a town: their names over the door of the building
## they are in, and for a hospital a sign by the street. Which and where is in cities/<town>/services.json.

const SEEN: float = 260.0 ## m
const FACE: float = 0.10 ## m that a board stands off the wall
const OVER: float = 3.42 ## m from the ground floor to the middle of the big board
const SHOP: float = 2.62 ## m to the middle of the board of somebody inside
const SHOP_WIDE: float = 4.6
const VIEW: float = 32.0 ## m to a street from which a name is still read
const STREET: float = 45.0 ## m a sign may stand from the house
## For each kind: the board and the letters. Never the colours of those who are named.
const COLOURS: Dictionary = {
	"hospital": [Color(0.93, 0.95, 0.96), Color(0.05, 0.22, 0.48)], "county": [Color(0.06, 0.26, 0.17), Color(0.96, 0.94, 0.86)],
	"government": [Color(0.90, 0.88, 0.80), Color(0.12, 0.13, 0.16)], "police": [Color(0.07, 0.11, 0.27), Color(0.95, 0.95, 0.95)],
	"bank": [Color(0.12, 0.14, 0.19), Color(0.94, 0.90, 0.78)], "mall": [Color(0.20, 0.21, 0.23), Color(0.96, 0.96, 0.94)],
	"phones": [Color(0.94, 0.93, 0.90), Color(0.16, 0.18, 0.22)]}

## All that are named here: {id, name, kind, run, door, out, index}; door is on the ground before the house, out points to the street.
var places: Array[Dictionary] = []

var _map: CityMap
var _yards: TownYards
var _steps_tool: SurfaceTool


func setup(map: CityMap, yards: TownYards) -> void:
	_map = map
	_yards = yards
	_steps_tool = SurfaceTool.new()
	_steps_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var named: Dictionary = houses(map)
	for index: int in named:
		_name(named[index], index)
	var mesh: ArrayMesh = _steps_tool.commit()
	if mesh.get_surface_count() > 0:
		var stone := StandardMaterial3D.new()
		stone.vertex_color_use_as_albedo = true
		stone.vertex_color_is_srgb = true
		stone.roughness = 0.92
		var shown := MeshInstance3D.new()
		shown.name = "Steps"
		shown.mesh = mesh
		shown.material_override = stone
		add_child(shown)
		shown.create_trimesh_collision()


## The buildings that have a name: their number -> what the file says of them.
static func houses(map: CityMap) -> Dictionary:
	var path: String = "%s/%s/services.json" % [CityMap.CITIES, map.id]
	var found: Dictionary = {}
	if not FileAccess.file_exists(path):
		return found
	var all: Array = map.buildings()
	for row: Dictionary in (JSON.parse_string(FileAccess.get_file_as_string(path)) as Dictionary)["places"]:
		var at := Vector2(row["house"][0], row["house"][1])
		for index: int in all.size():
			if Geometry2D.is_point_in_polygon(at, _ring(all[index])):
				found[index] = row
				break
	return found


## The sides that somebody in a street can read a name on, the best first; at least the one with the door.
func _shown(ring: PackedVector2Array, index: int) -> Array[int]:
	var worth: Dictionary = {}
	for side: int in ring.size():
		var a: Vector2 = ring[side]
		var b: Vector2 = ring[(side + 1) % ring.size()]
		if a.distance_to(b) < 6.0:
			continue
		var out: Vector2 = CityMap.outward(ring, side)
		for far: int in range(1, int(VIEW)):
			var at: Vector2 = (a + b) * 0.5 + out * far
			if _map.street_clearance(Vector3(at.x, 0.0, at.y)) < 0.0:
				worth[side] = minf(a.distance_to(b), 20.0) - far
				break
			if _yards.house_at(at, index) >= 0:
				break
	var sides: Array[int] = []
	sides.assign(worth.keys())
	sides.sort_custom(func(one: int, other: int) -> bool: return worth[one] > worth[other])
	if sides.is_empty():
		sides.append(_map.front_of(index))
	return sides.slice(0, 2)


static func _ring(building: Dictionary) -> PackedVector2Array:
	var ring: PackedVector2Array = []
	for corner: Array in building["shape"]:
		ring.append(Vector2(corner[0], corner[1]))
	return ring


func _name(row: Dictionary, index: int) -> void:
	var ring: PackedVector2Array = _ring(_map.buildings()[index])
	var sides: Array[int] = _shown(ring, index)
	for n: int in sides.size():
		_name_side(row, index, ring, sides, sides[n], n == 0)


func _name_side(row: Dictionary, index: int, ring: PackedVector2Array, sides: Array[int], side: int, first: bool) -> void:
	var a: Vector2 = ring[side]
	var b: Vector2 = ring[(side + 1) % ring.size()]
	var out: Vector2 = CityMap.outward(ring, side)
	# So that a goes to b from left to right for whoever looks at the house.
	if (b - a).dot(Vector2(out.y, -out.x)) < 0.0:
		var other: Vector2 = a
		a = b
		b = other
	var long: float = a.distance_to(b)
	var middle: Vector2 = (a + b) * 0.5
	var inside: float = _map.floor_of(index)
	_board(row["name"], row.get("line", ""), row["kind"], middle, out, inside + OVER, minf(long - 0.6, 15.0), 0.98)
	if first:
		var main_spot: Array = _door_spot(ring, index, sides, side, 0.5, inside)
		_keep(row, index, main_spot[0], main_spot[1], inside, main_spot[2])
	var tenants: Array = row.get("tenants", [])
	for n: int in tenants.size():
		var t: float = (n + 1.0) / (tenants.size() + 1.0)
		var at: Vector2 = a.lerp(b, t)
		_board(tenants[n]["name"], "", tenants[n]["kind"], at, out, inside + SHOP, minf(SHOP_WIDE, long / (tenants.size() + 0.5)), 0.56)
		if first:
			var ten_spot: Array = _door_spot(ring, index, sides, side, t, inside)
			_keep(tenants[n], index, ten_spot[0], ten_spot[1], inside, ten_spot[2])
	if first and row["kind"] == "hospital":
		_street_sign(row, ring, middle, out, index)


func _surface_y(at: Vector2) -> float:
	return _map.ground_at(at) + (CityMap.KERB if _map.on_pavement(_map.to_global(Vector3(at.x, 0.0, at.y))) else 0.0)


## Picks a door spot along the preferred side or another clear side whose step fits within [-0.35, 1.2] m.
func _door_spot(ring: PackedVector2Array, index: int, sides: Array[int], pref_side: int, pref_t: float, inside: float) -> Array:
	var candidates: Array[int] = [pref_side]
	for s: int in sides:
		if not candidates.has(s):
			candidates.append(s)
	for s: int in ring.size():
		if not candidates.has(s):
			candidates.append(s)
	var best_at: Vector2 = (ring[pref_side] + ring[(pref_side + 1) % ring.size()]) * 0.5
	var best_out: Vector2 = CityMap.outward(ring, pref_side)
	var best_half: float = minf(ring[pref_side].distance_to(ring[(pref_side + 1) % ring.size()]) * 0.4, 1.3)
	var best_score: float = INF
	for s: int in candidates:
		var sa: Vector2 = ring[s]
		var sb: Vector2 = ring[(s + 1) % ring.size()]
		var slong: float = sa.distance_to(sb)
		if s != pref_side and slong < 3.0:
			continue
		var sout: Vector2 = CityMap.outward(ring, s)
		if (sb - sa).dot(Vector2(sout.y, -sout.x)) < 0.0:
			var tmp: Vector2 = sa
			sa = sb
			sb = tmp
		var ts: Array[float] = [0.5, 0.25, 0.75, 0.12, 0.88]
		if s == pref_side:
			ts.push_front(pref_t)
		for t: float in ts:
			var at: Vector2 = sa.lerp(sb, t)
			var door: Vector2 = at + sout * 1.2
			if _yards.house_at(door, index) >= 0 or _map.water_depth(_map.to_global(Vector3(door.x, 0.0, door.y))) > 0.0:
				continue
			var step: float = inside - _surface_y(at + sout * 0.6)
			if step >= -0.35 and step <= 1.2:
				return [at, sout, minf(slong * 0.4, 1.3)]
			var penalty: float = absf(step) + (0.0 if s == pref_side else 0.5)
			if penalty < best_score:
				best_score = penalty
				best_at = at
				best_out = sout
				best_half = minf(slong * 0.4, 1.3)
	return [best_at, best_out, best_half]


func _keep(row: Dictionary, index: int, at: Vector2, out: Vector2, inside: float, half_w: float) -> void:
	var door: Vector2 = at + out * 1.2
	var step_count: int = 0
	var drop: float = inside - _surface_y(at + out * 0.6)
	if drop > 0.35:
		step_count = _build_steps(at, out, half_w, inside, index)
	var title: String = String(row["name"]).capitalize()
	for short: String in ["Kcb", "Dci"]:
		title = title.replace(short, short.to_upper())
	var said: String = title
	if row.get("line", "") != "":
		said += ", " + row["line"]
	if row["kind"] == "hospital":
		said += ": a %s hospital" % row["run"]
	places.append({"title": title, "said": said, "id": row["id"], "name": row["name"], "kind": row["kind"], "run": row.get("run", ""), "index": index,
		"door": Vector3(door.x, _map.ground_at(door), door.y), "out": Vector3(out.x, 0.0, out.y), "step_count": step_count})


func _build_steps(at: Vector2, out: Vector2, half_w: float, inside: float, own: int) -> int:
	var side := Vector2(out.y, -out.x)
	var built: int = 0
	_steps_tool.set_color(Color(0.56, 0.54, 0.50))
	for n: int in range(1, 13):
		var far: float = 0.3 * n
		var top: float = inside - 0.18 * n
		var ahead: Vector2 = at + out * far
		var ground: float = _surface_y(ahead)
		if top <= ground + 0.02:
			break
		if _map.road_clearance(Vector3(ahead.x, 0.0, ahead.y)) < 0.45 or _yards.house_at(ahead, own) >= 0:
			break
		var a: Vector2 = at - side * half_w
		var b: Vector2 = at + side * half_w
		var ring: Array[Vector2] = [a + out * (far - 0.3), b + out * (far - 0.3), b + out * far, a + out * far]
		var foot: float = minf(_map.ground_at(ring[2]), _map.ground_at(ring[3])) - 0.4
		for i: int in range(1, 4):
			TownYards._face(_steps_tool, ring[(i + 1) % 4], ring[i], foot, top, Vector2(0.0, 1.0))
		TownYards._flat(_steps_tool, ring, top)
		built = n
	return built


## Whose door is within that many metres of here, in the map's space; or nothing.
func at_door(at: Vector3, near: float) -> Dictionary:
	var found: Dictionary = {}
	for place: Dictionary in places:
		var far: float = Vector2(at.x - place["door"].x, at.z - place["door"].z).length()
		if far < near:
			near = far
			found = place
	return found


## The nearest of one kind, run by the public or privately; or nothing.
func nearest(kind: String, at: Vector3, run: String = "") -> Dictionary:
	var found: Dictionary = {}
	var least: float = INF
	for place: Dictionary in places:
		var far: float = at.distance_to(place["door"])
		if place["kind"] == kind and (run == "" or place["run"] == run) and far < least:
			least = far
			found = place
	return found


## Letters on a board, as big as fit.
func _board(text: String, line: String, kind: String, at: Vector2, out: Vector2, high: float, wide: float, tall: float) -> void:
	var size: float = minf(tall * (0.46 if line != "" else 0.62), wide * 0.92 / _long(text))
	# No longer than its words need.
	wide = minf(wide, maxf(size * _long(text), size * 0.55 * _long(line)) + 0.7)
	var board := Node3D.new()
	board.transform = Transform3D(Basis(Vector3(out.y, 0.0, -out.x), Vector3.UP, Vector3(out.x, 0.0, out.y)), Vector3(at.x, high, at.y) + Vector3(out.x, 0.0, out.y) * FACE)
	add_child(board)
	_panel(board, Vector3(wide, tall, 0.12), Vector3.ZERO, COLOURS[kind][0])
	_write(board, text, Vector3(0.0, tall * 0.13 if line != "" else 0.0, 0.066), size, COLOURS[kind][1])
	if line != "":
		_write(board, line, Vector3(0.0, -tall * 0.27, 0.066), size * 0.55, COLOURS[kind][1])


## How long words are, for letters one metre high.
static func _long(text: String) -> float:
	return ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 100).x / 100.0


func _panel(under: Node3D, size: Vector3, at: Vector3, colour: Color) -> void:
	var box := BoxMesh.new()
	box.size = size
	var look := StandardMaterial3D.new()
	look.albedo_color = colour
	look.roughness = 0.55
	box.material = look
	var part := MeshInstance3D.new()
	part.mesh = box
	part.position = at
	part.visibility_range_end = SEEN
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if size.z < 0.13 and at == Vector3.ZERO else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	under.add_child(part)


func _write(under: Node3D, text: String, at: Vector3, size: float, colour: Color) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 96
	label.outline_size = 0
	label.pixel_size = size / 96.0
	label.modulate = colour
	label.shaded = true
	label.double_sided = false
	label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	label.position = at
	label.visibility_range_end = SEEN * 0.7
	under.add_child(label)


## A blue sign with a white H between the house and the street, to be read from both ways along it.
func _street_sign(row: Dictionary, ring: PackedVector2Array, from: Vector2, out: Vector2, index: int) -> void:
	var found: Array = _find_sign_spot(from, out, index)
	if found.is_empty():
		var sides: Array[int] = []
		for s: int in ring.size():
			sides.append(s)
		sides.sort_custom(func(one: int, other: int) -> bool:
			return ring[one].distance_to(ring[(one + 1) % ring.size()]) > ring[other].distance_to(ring[(other + 1) % ring.size()]))
		for s: int in sides:
			var a: Vector2 = ring[s]
			var b: Vector2 = ring[(s + 1) % ring.size()]
			if a.distance_to(b) < 4.0:
				continue
			var sout: Vector2 = CityMap.outward(ring, s)
			found = _find_sign_spot((a + b) * 0.5, sout, index)
			if not found.is_empty():
				break
	if found.is_empty():
		return
	var at: Vector2 = found[0]
	var face: Vector2 = found[1]
	var sign_ := Node3D.new()
	var foot: float = _map.ground_at(at)
	sign_.transform = Transform3D(Basis(Vector3(face.x, 0.0, face.y), Vector3.UP, Vector3(-face.y, 0.0, face.x)), Vector3(at.x, foot, at.y))
	add_child(sign_)
	_panel(sign_, Vector3(0.09, 3.3, 0.09), Vector3(0.0, 1.45, 0.0), Color(0.55, 0.56, 0.58))
	_panel(sign_, Vector3(1.0, 1.3, 0.10), Vector3(0.0, 2.6, 0.0), Color(0.04, 0.20, 0.52))
	for turned: float in [0.0, PI]:
		var side := Node3D.new()
		side.rotation.y = turned
		sign_.add_child(side)
		_write(side, "H", Vector3(0.0, 2.78, 0.056), 0.78, Color.WHITE)
		_write(side, "PUBLIC" if row["run"] == "public" else "PRIVATE", Vector3(0.0, 2.17, 0.056), 0.17, Color.WHITE)
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var pole := CylinderShape3D.new()
	pole.radius = 0.08
	pole.height = 3.3
	shape.shape = pole
	shape.position.y = 1.45
	body.add_child(shape)
	sign_.add_child(body)


func _find_sign_spot(from: Vector2, out: Vector2, index: int) -> Array:
	var best: Vector2 = Vector2.INF
	for n: int in range(1, ceili(STREET) + 1):
		var next: Vector2 = from + out * float(n)
		var local := Vector3(next.x, 0.0, next.y)
		if _map.street_clearance(local) < 0.7 or _map.road_clearance(local) < 0.7:
			if best != Vector2.INF:
				break
			continue
		if _yards.is_free(next, 0.5, index):
			best = next
	return [] if best == Vector2.INF else [best, out]
