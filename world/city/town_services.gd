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


func setup(map: CityMap, yards: TownYards) -> void:
	_map = map
	_yards = yards
	var named: Dictionary = houses(map)
	for index: int in named:
		_name(named[index], index)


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
		_name_side(row, index, ring, sides[n], n == 0)


func _name_side(row: Dictionary, index: int, ring: PackedVector2Array, side: int, first: bool) -> void:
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
		_keep(row, index, middle, out)
	var tenants: Array = row.get("tenants", [])
	for n: int in tenants.size():
		var at: Vector2 = a.lerp(b, (n + 1.0) / (tenants.size() + 1.0))
		_board(tenants[n]["name"], "", tenants[n]["kind"], at, out, inside + SHOP, minf(SHOP_WIDE, long / (tenants.size() + 0.5)), 0.56)
		if first:
			_keep(tenants[n], index, at, out)
	if first and row["kind"] == "hospital":
		_street_sign(row, middle, out, index)


func _keep(row: Dictionary, index: int, at: Vector2, out: Vector2) -> void:
	var door: Vector2 = at + out * 1.2
	var title: String = String(row["name"]).capitalize()
	for short: String in ["Kcb", "Dci"]:
		title = title.replace(short, short.to_upper())
	var said: String = title
	if row.get("line", "") != "":
		said += ", " + row["line"]
	if row["kind"] == "hospital":
		said += ": a %s hospital" % row["run"]
	places.append({"title": title, "said": said, "id": row["id"], "name": row["name"], "kind": row["kind"], "run": row.get("run", ""), "index": index,
		"door": Vector3(door.x, _map.ground_at(door), door.y), "out": Vector3(out.x, 0.0, out.y)})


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
func _street_sign(row: Dictionary, from: Vector2, out: Vector2, index: int) -> void:
	var at: Vector2 = from + out * 3.0
	for n: int in ceili(STREET):
		var next: Vector2 = from + out * (3.0 + n)
		if _map.street_clearance(Vector3(next.x, 0.0, next.y)) < 0.7:
			break
		if _yards.is_free(next, 0.5, index):
			at = next
	var sign_ := Node3D.new()
	var foot: float = _map.ground_at(at)
	sign_.transform = Transform3D(Basis(Vector3(out.x, 0.0, out.y), Vector3.UP, Vector3(-out.y, 0.0, out.x)), Vector3(at.x, foot, at.y))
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
