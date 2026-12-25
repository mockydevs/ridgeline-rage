extends SceneTree
## Paints the cloth of uniforms, of no real force: the police have a light blue shirt tucked into dark
## trousers, medics dark green and fire fighters dark blue with bands that throw the light back.
## Every pixel is painted by where it lies on the body. Run from the project's folder:
##   godot --headless --path . --script res://assets/people/source/uniform.gd
## With names behind -- only those pictures.

const SIZE: int = 1024
const SHIRT := Color(0.42, 0.53, 0.68)
const TROUSERS := Color(0.070, 0.085, 0.135)
const LEATHER := Color(0.035, 0.032, 0.030)
const METAL := Color(0.70, 0.66, 0.52)
const MADE: Dictionary = {"police_man": "man4", "police_woman": "woman3", "medic_man": "man4", "medic_woman": "woman3", "fire_man": "man4", "fire_woman": "woman3"} ## picture: whose body it is painted on
## The colour of the cloth, of the band's edge and of its middle, for whoever wears bands.
const BANDED: Dictionary = {
	"medic": [Color(0.045, 0.16, 0.115), Color(0.74, 0.80, 0.10), Color(0.74, 0.76, 0.76)],
	"fire": [Color(0.060, 0.070, 0.105), Color(0.86, 0.74, 0.06), Color(0.76, 0.78, 0.78)],
}
const BAND: float = 0.031 ## m, half its height

var _wears: Array = [] # a row of BANDED, or empty
var _picture: Image
var _old: Image
var _done: PackedByteArray


func _initialize() -> void:
	var wanted: PackedStringArray = OS.get_cmdline_user_args()
	for called: String in MADE:
		if wanted.is_empty() or called in wanted:
			_paint(called, MADE[called])
	quit()


func _paint(called: String, who: String) -> void:
	_wears = BANDED.get(called.get_slice("_", 0), [])
	var model: Node = (load("res://assets/people/%s.glb" % who) as PackedScene).instantiate()
	var part := model.find_child("Clothes", true, false) as MeshInstance3D
	var bones := model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var neck: float = bones.get_bone_global_rest(bones.find_bone("Neck")).origin.y
	var form: Array = part.mesh.surface_get_arrays(0)
	var at: PackedVector3Array = form[Mesh.ARRAY_VERTEX]
	var out: PackedVector3Array = form[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = form[Mesh.ARRAY_TEX_UV]
	var corners: PackedInt32Array = form[Mesh.ARRAY_INDEX]
	var piece: PackedInt32Array = _pieces(at, corners)
	var tops: Dictionary = {}
	for n: int in at.size():
		tops[piece[n]] = maxf(tops.get(piece[n], 0.0), at[n].y)
	var shirt: int = tops.keys().reduce(func(a: int, b: int) -> int: return a if tops[a] > tops[b] else b)
	var hem: float = 9.0
	var throat: float = 9.0
	for n: int in at.size():
		if piece[n] == shirt:
			hem = minf(hem, at[n].y)
	# Where the neckline is lowest in front: nothing of the shirt lies above it in the middle.
	throat = 0.0
	for n: int in at.size():
		if piece[n] == shirt and absf(at[n].x) < 0.012 and out[n].z < 0.0:
			throat = maxf(throat, at[n].y)
	_old = (load("res://assets/people/%s_clothes.jpg" % who) as Texture2D).get_image()
	_old.decompress()
	_old.resize(SIZE, SIZE)
	_picture = Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
	_picture.fill(_dark())
	_done = PackedByteArray()
	_done.resize(SIZE * SIZE)
	for t: int in range(0, corners.size(), 3):
		var a: int = corners[t]
		var b: int = corners[t + 1]
		var c: int = corners[t + 2]
		var box := Rect2(uv[a] * SIZE, Vector2.ZERO).expand(uv[b] * SIZE).expand(uv[c] * SIZE).grow(1.0)
		var whole: float = (uv[b] - uv[a]).cross(uv[c] - uv[a])
		if absf(whole) < 1e-12:
			continue
		for y: int in range(maxi(int(box.position.y), 0), mini(int(box.end.y) + 1, SIZE)):
			for x: int in range(maxi(int(box.position.x), 0), mini(int(box.end.x) + 1, SIZE)):
				var here: Vector2 = Vector2(x + 0.5, y + 0.5) / SIZE
				var v: float = (here - uv[a]).cross(uv[c] - uv[a]) / whole
				var w: float = (uv[b] - uv[a]).cross(here - uv[a]) / whole
				if v < -0.02 or w < -0.02 or v + w > 1.02:
					continue
				var place: Vector3 = at[a] + (at[b] - at[a]) * v + (at[c] - at[a]) * w
				var faces: Vector3 = (out[a] + (out[b] - out[a]) * v + (out[c] - out[a]) * w).normalized()
				var colour: Color = _shirt(place, faces, hem, throat, neck) if piece[a] == shirt else _trousers(place, x, y)
				_picture.set_pixel(x, y, colour)
				_done[y * SIZE + x] = 1
	_spread(10)
	_picture.save_jpg("res://assets/people/%s.jpg" % called, 0.88)
	print("PAINTED %s hem %.3f throat %.3f" % [called, hem, throat])
	model.free()


func _dark() -> Color:
	return TROUSERS if _wears.is_empty() else _wears[0]


## A strip that throws the light back between two bright edges.
func _band(off: float) -> Color:
	return _wears[2] if absf(off) < BAND * 0.45 else _wears[1]


## A jacket with a zip: bands round the chest and the sleeves, a pocket on each side.
func _jacket(place: Vector3, faces: Vector3, hem: float, throat: float) -> Color:
	var side: float = absf(place.x)
	var down: float = throat - place.y
	for high: float in [hem + 0.15, throat - 0.17]:
		if absf(place.y - high) < BAND:
			return _band(place.y - high)
	var colour: Color = _wears[0] * (1.0 - 0.25 * exp(-(place.y - hem) / 0.012))
	if faces.z >= 0.1:
		return colour
	if side < 0.0045:
		return METAL * 0.7
	if absf(side - 0.016) < 0.0013:
		return colour * 0.6
	if side < 0.085 and down < 0.052 - absf(side - 0.040) * 0.8 and side > down * 0.30:
		return colour * 1.35
	var pocket := Vector2(side - 0.085, down - 0.085)
	if absf(pocket.x) < 0.040 and absf(pocket.y) < 0.030 and minf(0.040 - absf(pocket.x), 0.030 - absf(pocket.y)) < 0.0018:
		return colour * 0.55
	return colour


func _trousers(place: Vector3, x: int, y: int) -> Color:
	# The seams of the old cloth, without its worn knees.
	var old: float = _old.get_pixel(x, y).get_luminance()
	var round_: float = 0.0
	for way: Vector2i in [Vector2i(-14, 0), Vector2i(14, 0), Vector2i(0, -14), Vector2i(0, 14)]:
		round_ += _old.get_pixel(clampi(x + way.x, 0, SIZE - 1), clampi(y + way.y, 0, SIZE - 1)).get_luminance() * 0.25
	if not _wears.is_empty() and absf(place.y - 0.36) < BAND:
		return _band(place.y - 0.36)
	var colour: Color = _dark() * clampf(1.0 + (old - round_) / maxf(round_, 0.02) * 0.6, 0.7, 1.25)
	# A pressed crease down the front of each leg.
	return colour * (1.0 + 0.16 * exp(-pow((absf(place.x) - 0.105) / 0.006, 2.0)))


func _shirt(place: Vector3, faces: Vector3, hem: float, throat: float, neck: float) -> Color:
	if not _wears.is_empty():
		return _jacket(place, faces, hem, throat)
	var belt: float = hem + 0.038
	var front: bool = faces.z < 0.1
	if place.y < belt:
		return TROUSERS
	if place.y < belt + 0.036:
		if front and absf(place.x) < 0.026:
			var inside: bool = absf(place.x) < 0.018 and absf(place.y - belt - 0.018) < 0.010
			return LEATHER if inside else METAL
		return LEATHER
	# Cloth pulled into the belt is a little darker.
	var colour: Color = SHIRT * (1.0 - 0.22 * exp(-(place.y - belt - 0.036) / 0.018))
	var side: float = absf(place.x)
	if faces.y > 0.55 and side > 0.085 and side < 0.165 and absf(faces.z) < 0.55:
		return TROUSERS * 1.25 # on the shoulders
	if not front:
		# The yoke's seam across the back.
		return colour * (1.0 - 0.25 * _line(place.y - neck + 0.10, 0.0018))
	var down: float = throat - place.y
	# The collar: two points beside the throat.
	var points: float = 0.070 - absf(side - 0.040) * 0.9
	if side < 0.092 and down < points - 0.012 and side > down * 0.30:
		var edge: float = minf(points - 0.012 - down, side - down * 0.30)
		return SHIRT * (0.72 if edge < 0.0022 else 1.10)
	# The strip with the buttons.
	colour = colour * (1.0 - 0.28 * _line(side - 0.016, 0.0013))
	var button: float = fposmod(down - 0.05, 0.082) - 0.041
	if Vector2(place.x, button).length() < 0.0052:
		return Color(0.80, 0.82, 0.84)
	# A pocket with a flap on each side of the chest.
	var pocket := Vector2(side - 0.082, down - 0.150)
	if absf(pocket.x) < 0.046 and absf(pocket.y) < 0.058:
		var rim: float = minf(0.046 - absf(pocket.x), 0.058 - absf(pocket.y))
		var flap: float = pocket.y + 0.030 - (0.012 - absf(pocket.x) * 0.26)
		if rim < 0.0018 or absf(flap) < 0.0018:
			return colour * 0.68
		if Vector2(pocket.x, pocket.y + 0.026).length() < 0.0048:
			return Color(0.80, 0.82, 0.84)
	# A name plate over one, a plain badge over the other.
	if place.x > 0.0 and absf(pocket.x) < 0.030 and absf(down - 0.078) < 0.0065:
		return LEATHER
	if place.x < 0.0 and Vector2(pocket.x, (down - 0.072) * 0.85).length() < 0.014:
		return METAL
	return colour


func _line(off: float, wide: float) -> float:
	return exp(-pow(off / wide, 2.0))


## Paint runs over the edges of each piece, or thin lines of the ground show from further away.
func _spread(times: int) -> void:
	for time: int in times:
		var next: PackedByteArray = _done.duplicate()
		for y: int in range(1, SIZE - 1):
			for x: int in range(1, SIZE - 1):
				var here: int = y * SIZE + x
				if _done[here] != 0:
					continue
				for step: int in [-1, 1, -SIZE, SIZE]:
					if _done[here + step] != 0:
						_picture.set_pixel(x, y, _picture.get_pixel((here + step) % SIZE, (here + step) / SIZE))
						next[here] = 1
						break
		_done = next


## Which piece of cloth each corner belongs to.
func _pieces(at: PackedVector3Array, corners: PackedInt32Array) -> PackedInt32Array:
	var up: PackedInt32Array = range(at.size())
	var known: Dictionary = {}
	var pairs: Array[Vector2i] = []
	for n: int in at.size():
		var key := Vector3i((at[n] * 20000.0).round())
		if known.has(key):
			pairs.append(Vector2i(n, known[key]))
		known[key] = n
	for t: int in range(0, corners.size(), 3):
		pairs.append(Vector2i(corners[t], corners[t + 1]))
		pairs.append(Vector2i(corners[t + 1], corners[t + 2]))
	for pair: Vector2i in pairs:
		up[_root(up, pair.x)] = _root(up, pair.y)
	for n: int in at.size():
		up[n] = _root(up, n)
	return up


static func _root(up: PackedInt32Array, n: int) -> int:
	while up[n] != n:
		n = up[n]
	return n
