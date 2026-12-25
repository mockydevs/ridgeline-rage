extends SceneTree
## Paints the cloth of uniforms, of no real force: the police have a light blue shirt tucked into dark
## trousers, medics dark green and fire fighters dark blue with bands that throw the light back.
## Every pixel is painted by where it lies on the body. Run from the project's folder:
##   godot --headless --path . --script res://assets/people/source/uniform.gd
## With names behind -- only those pictures.

const SIZE: int = 1024
const FINE: int = 2048 ## of medics, who are seen from close by; they have a picture of the relief as well
const SHIRT := Color(0.42, 0.53, 0.68)
const TROUSERS := Color(0.070, 0.085, 0.135)
const LEATHER := Color(0.035, 0.032, 0.030)
const METAL := Color(0.70, 0.66, 0.52)
const MADE: Dictionary = {"police_man": "man4", "police_woman": "woman3", "medic_man": "man4", "medic_woman": "woman3", "fire_man": "man4", "fire_woman": "woman3"} ## picture: whose body it is painted on
## The colour of the cloth, of the band's edge and of its middle, for whoever wears bands.
const BANDED: Dictionary = {
	"medic": [Color(0.075, 0.245, 0.175), Color(0.74, 0.80, 0.10), Color(0.74, 0.76, 0.76)],
	"fire": [Color(0.060, 0.070, 0.105), Color(0.86, 0.74, 0.06), Color(0.76, 0.78, 0.78)],
}
const STEP: float = 0.80 ## from one letter to the next, in heights of a letter
## The letters of what is written on a medic, as lines through these points; null lifts the pen.
const LETTERS: Dictionary = {
	"M": [Vector2(-0.28, -0.5), Vector2(-0.28, 0.5), Vector2(0.0, -0.05), Vector2(0.28, 0.5), Vector2(0.28, -0.5)],
	"E": [Vector2(0.24, 0.5), Vector2(-0.24, 0.5), Vector2(-0.24, -0.5), Vector2(0.24, -0.5), null, Vector2(-0.24, 0.02), Vector2(0.16, 0.02)],
	"D": [Vector2(-0.25, -0.5), Vector2(-0.25, 0.5), Vector2(0.03, 0.5), Vector2(0.21, 0.36), Vector2(0.26, 0.12), Vector2(0.26, -0.12), Vector2(0.21, -0.36), Vector2(0.03, -0.5), Vector2(-0.25, -0.5)],
	"I": [Vector2(0.0, -0.5), Vector2(0.0, 0.5)],
	"C": [Vector2(0.25, 0.32), Vector2(0.13, 0.47), Vector2(-0.05, 0.5), Vector2(-0.21, 0.36), Vector2(-0.26, 0.12), Vector2(-0.26, -0.12), Vector2(-0.21, -0.36), Vector2(-0.05, -0.5), Vector2(0.13, -0.47), Vector2(0.25, -0.32)],
	"P": [Vector2(-0.24, -0.5), Vector2(-0.24, 0.5), Vector2(0.08, 0.5), Vector2(0.24, 0.38), Vector2(0.24, 0.12), Vector2(0.08, 0.0), Vector2(-0.24, 0.0)],
	"A": [Vector2(-0.29, -0.5), Vector2(0.0, 0.5), Vector2(0.29, -0.5), null, Vector2(-0.18, -0.15), Vector2(0.18, -0.15)],
	"R": [Vector2(-0.24, -0.5), Vector2(-0.24, 0.5), Vector2(0.08, 0.5), Vector2(0.24, 0.38), Vector2(0.24, 0.14), Vector2(0.08, 0.02), Vector2(-0.24, 0.02), null, Vector2(0.04, 0.02), Vector2(0.26, -0.5)],
}
const BAND: float = 0.031 ## m, half its height

var _wears: Array = [] # a row of BANDED, or empty
var _size: int = SIZE
var _medic: bool = false
var _texel: float = 0.001 # m
var _relief: PackedFloat32Array # m that the cloth stands out there
var _high: float = 0.0 # the same, of the last point that was asked for
var _shoulder: float = 0.18 # m from the middle to where a sleeve begins
var _cuff: float = 0.0 # m from the middle to the end of a sleeve
var _folds := FastNoiseLite.new()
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
	_medic = called.begins_with("medic")
	_size = FINE if _medic else SIZE
	_relief = PackedFloat32Array()
	_relief.resize(_size * _size)
	_folds.seed = 5
	_folds.frequency = 1.0
	_folds.fractal_octaves = 3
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
	_cuff = 0.0
	_shoulder = bones.get_bone_global_rest(bones.find_bone("RightUpperArm")).origin.x
	_shoulder = absf(_shoulder)
	for n: int in at.size():
		if piece[n] == shirt:
			_cuff = maxf(_cuff, absf(at[n].x))
	# Where the neckline is lowest in front: nothing of the shirt lies above it in the middle.
	throat = 0.0
	for n: int in at.size():
		if piece[n] == shirt and absf(at[n].x) < 0.012 and out[n].z < 0.0:
			throat = maxf(throat, at[n].y)
	_old = (load("res://assets/people/%s_clothes.jpg" % who) as Texture2D).get_image()
	_old.decompress()
	_old.resize(_size, _size)
	var cloth: float = 0.0
	var paper: float = 0.0
	for t: int in range(0, corners.size(), 3):
		cloth += (at[corners[t + 1]] - at[corners[t]]).cross(at[corners[t + 2]] - at[corners[t]]).length()
		paper += absf((uv[corners[t + 1]] - uv[corners[t]]).cross(uv[corners[t + 2]] - uv[corners[t]]))
	_texel = sqrt(cloth / paper) / _size
	_picture = Image.create(_size, _size, false, Image.FORMAT_RGB8)
	_picture.fill(_dark())
	_done = PackedByteArray()
	_done.resize(_size * _size)
	for t: int in range(0, corners.size(), 3):
		var a: int = corners[t]
		var b: int = corners[t + 1]
		var c: int = corners[t + 2]
		var box := Rect2(uv[a] * _size, Vector2.ZERO).expand(uv[b] * _size).expand(uv[c] * _size).grow(1.0)
		var whole: float = (uv[b] - uv[a]).cross(uv[c] - uv[a])
		if absf(whole) < 1e-12:
			continue
		for y: int in range(maxi(int(box.position.y), 0), mini(int(box.end.y) + 1, _size)):
			for x: int in range(maxi(int(box.position.x), 0), mini(int(box.end.x) + 1, _size)):
				var here: Vector2 = Vector2(x + 0.5, y + 0.5) / _size
				var v: float = (here - uv[a]).cross(uv[c] - uv[a]) / whole
				var w: float = (uv[b] - uv[a]).cross(here - uv[a]) / whole
				if v < -0.02 or w < -0.02 or v + w > 1.02:
					continue
				var place: Vector3 = at[a] + (at[b] - at[a]) * v + (at[c] - at[a]) * w
				var faces: Vector3 = (out[a] + (out[b] - out[a]) * v + (out[c] - out[a]) * w).normalized()
				var colour: Color
				if _medic:
					colour = _tunic(place, faces, hem, throat) if piece[a] == shirt else _cargo(place, faces, x, y)
					_relief[y * _size + x] = _high
				else:
					colour = _shirt(place, faces, hem, throat, neck) if piece[a] == shirt else _trousers(place, x, y)
				_picture.set_pixel(x, y, colour)
				_done[y * _size + x] = 1
	if _medic:
		_save_relief(called, who)
	_spread(10)
	_picture.save_jpg("res://assets/people/%s.jpg" % called, 0.88)
	print("PAINTED %s hem %.3f throat %.3f" % [called, hem, throat])
	model.free()


func _dark() -> Color:
	return TROUSERS if _wears.is_empty() else _wears[0]


## How far that is from the edge of a line of this width, soft over a millimetre: 1 on it, 0 off it.
static func _on(off: float, wide: float) -> float:
	return 1.0 - smoothstep(wide - 0.0005, wide + 0.0005, absf(off))


## Bright tape sewn on, with a strip in its middle that throws the light back.
func _tape(colour: Color, off: float, along: float) -> Color:
	var on: float = _on(off, BAND)
	if on <= 0.0:
		return colour
	_high = lerpf(_high, 0.0009 + _high * 0.4, on)
	var inner: float = _on(off, BAND * 0.5)
	var beads: float = 0.98 + 0.02 * sin(along * 2100.0) * sin(off * 2100.0)
	var tape: Color = (_wears[1] as Color).lerp((_wears[2] as Color) * beads, inner)
	_high += 0.0003 * inner
	var seam: float = maxf(_on(absf(off) - BAND + 0.003, 0.0007), _on(absf(off) - BAND * 0.5 - 0.0025, 0.0006)) * float(fposmod(along, 0.0042) < 0.0028)
	_high -= 0.0004 * seam
	return colour.lerp(tape * (1.0 - 0.35 * seam), on)


## How far on a letter that is: x to the right and y up in heights of a letter, from the middle of the word.
static func _word(word: String, at: Vector2, thick: float) -> float:
	at.x += word.length() * STEP * 0.5
	var n: int = int(floor(at.x / STEP))
	if n < 0 or n >= word.length() or absf(at.y) > 0.6:
		return 0.0
	var here := Vector2(at.x - n * STEP - STEP * 0.5, at.y)
	var least: float = 9.0
	var line: Array = LETTERS[word[n]]
	for k: int in line.size() - 1:
		if line[k] == null or line[k + 1] == null:
			continue
		var a: Vector2 = line[k]
		var b: Vector2 = line[k + 1]
		least = minf(least, here.distance_to(Geometry2D.get_closest_point_to_segment(here, a, b)))
	return 1.0 - smoothstep(thick - 0.03, thick + 0.03, least)


## Two rows of stitches beside a seam that lies `off` m away.
func _sewn(colour: Color, off: float, along: float) -> Color:
	var groove: float = _on(off, 0.0009)
	var thread: float = _on(absf(off) - 0.0045, 0.0006) * float(fposmod(along, 0.0040) < 0.0026)
	_high -= 0.0007 * groove + 0.0004 * thread
	return colour * (1.0 - 0.45 * groove - 0.22 * thread)


## Something sewn on top: in m from its middle, half its size, and how thick it is. x: 1 on it, y: at its edge.
func _patch(off: Vector2, half: Vector2, thick: float, round_: float = 0.006) -> Vector2:
	var out: Vector2 = off.abs() - half + Vector2.ONE * round_
	var far: float = Vector2(maxf(out.x, 0.0), maxf(out.y, 0.0)).length() + minf(maxf(out.x, out.y), 0.0) - round_
	var on: float = 1.0 - smoothstep(-0.0012, 0.0004, far)
	_high += thick * on
	return Vector2(on, _on(far + 0.0035, 0.0006) * float(fposmod(off.x + off.y, 0.0042) < 0.0028) + _on(far - 0.0004, 0.0009))


## Cloth with folds where it is bent: strong 0 to 1.
func _cloth_at(place: Vector3, strong: float, lies: Vector3) -> Color:
	var folds: float = _folds.get_noise_3dv(place * lies)
	folds = 1.0 - absf(folds) * 2.2
	_high = 0.0055 * strong * folds * folds
	var weave: float = sin((place.x + place.y + place.z) * 2600.0)
	_high += 0.00010 * weave
	var worn: float = _folds.get_noise_3dv(place * 5.0 + Vector3.ONE * 9.0)
	return (_wears[0] as Color) * (1.0 + 0.10 * worn + 0.035 * weave + 0.20 * strong * (folds - 0.55))


## The top of a medic: a collar, a zip under a strip of cloth, two pockets with flaps, bands and a belt.
func _tunic(place: Vector3, faces: Vector3, hem: float, throat: float) -> Color:
	var side: float = absf(place.x)
	var sleeve: float = _cuff - side # m from its end
	var down: float = throat - place.y
	var armhole: float = _shoulder - 0.012
	var bent: float = 0.22 + 0.60 * exp(-pow((place.y - hem - 0.10) / 0.05, 2.0)) + 0.35 * exp(-pow((side - armhole) / 0.03, 2.0)) * float(faces.y < 0.1)
	if faces.y > 0.3:
		bent *= 0.35 # it lies smooth on the shoulders
	var colour: Color = _cloth_at(place, bent, Vector3(5.0, 15.0, 5.0) if side < armhole else Vector3(15.0, 6.0, 6.0))
	if side > armhole:
		var along: float = place.z + place.y
		colour = _sewn(colour, side - armhole - 0.004, along)
		colour = _tape(colour, (sleeve - 0.040) * 1.35, along)
		return _sewn(colour, sleeve - 0.010, along)
	for high: float in [hem + 0.155, throat - 0.225]:
		colour = _tape(colour, place.y - high, place.x + place.z)
	if faces.z > 0.1:
		# The yoke, and what they are across the back.
		var word: float = _word("PARAMEDIC", Vector2(place.x, place.y - throat + 0.092) / 0.027, 0.095)
		_high += 0.0004 * word
		return _sewn(colour, place.y - throat + 0.030, place.x).lerp(Color(0.80, 0.83, 0.82), word)
	# A name plate, sewn on.
	if place.x < 0.0:
		var middle_ := Vector2(place.x + 0.118, place.y - throat + 0.078)
		var plate: Vector2 = _patch(middle_, Vector2(0.036, 0.0125), 0.0012, 0.003)
		colour = colour.lerp(Color(0.84, 0.87, 0.85), plate.x) * (1.0 - 0.35 * plate.y)
		colour = colour.lerp(Color(0.03, 0.12, 0.08), _word("MEDIC", Vector2(-middle_.x, middle_.y) / 0.0135, 0.10) * plate.x)
	# The strip over the zip.
	var strip: Vector2 = _patch(Vector2(place.x - 0.006, place.y - throat + 0.30), Vector2(0.019, 0.60), 0.0011, 0.002)
	colour = colour * (1.0 + 0.06 * strip.x - 0.40 * strip.y)
	if side < 0.004 and down < 0.05:
		_high -= 0.0006
		return METAL * (0.45 + 0.4 * float(fposmod(place.y, 0.004) < 0.002))
	# The collar, turned down.
	var points: float = 0.066 - absf(side - 0.046) * 0.85
	var edge: float = minf(points - down, side - 0.012 - maxf(down, 0.0) * 0.25)
	if side < 0.108 and edge > -0.001:
		var on: float = smoothstep(-0.001, 0.001, edge)
		_high += 0.0018 * on
		colour = colour * (1.0 + 0.22 * on - 0.40 * _on(edge, 0.0012) - 0.18 * _on(edge - 0.0045, 0.0006) * float(fposmod(place.y, 0.004) < 0.0026))
		return colour
	# A pocket below the upper band, on each side, with its flap.
	var middle := Vector2(side - 0.088, place.y - throat + 0.312)
	var pocket: Vector2 = _patch(middle, Vector2(0.050, 0.056), 0.0013)
	colour = colour * (1.0 + 0.05 * pocket.x - 0.45 * pocket.y)
	var flap: Vector2 = _patch(middle - Vector2(0.0, 0.045 + absf(middle.x) * 0.12), Vector2(0.053, 0.019), 0.0014, 0.004)
	colour = colour * (1.0 + 0.08 * flap.x - 0.45 * flap.y)
	if (middle - Vector2(0.0, 0.036)).length() < 0.0052:
		_high += 0.0010
		return Color(0.10, 0.12, 0.12)
	return colour


## Trousers with patches on the knees, and a pocket on the outside of each thigh.
func _cargo(place: Vector3, faces: Vector3, x: int, y: int) -> Color:
	var bent: float = 0.32 + 0.65 * exp(-pow((place.y - 0.47) / 0.07, 2.0)) + 0.75 * exp(-pow((place.y - 0.13) / 0.06, 2.0)) + 0.55 * exp(-pow((place.y - 0.84) / 0.06, 2.0))
	var colour: Color = _cloth_at(place, bent, Vector3(5.0, 13.0, 5.0))
	var out: float = faces.x * signf(place.x)
	colour = _tape(colour, place.y - 0.30, place.x + place.z)
	if out > 0.25:
		if absf(place.z) < 0.02 and absf(place.y - 0.69) > 0.10:
			colour = _sewn(colour, place.z, place.y)
		var middle := Vector2(place.z - 0.004, place.y - 0.675)
		var pocket: Vector2 = _patch(middle, Vector2(0.074, 0.088), 0.0024)
		colour = colour * (1.0 + 0.05 * pocket.x - 0.45 * pocket.y)
		colour = colour * (1.0 - 0.30 * pocket.x * _on(absf(middle.x) - 0.018, 0.0010))
		var flap: Vector2 = _patch(middle - Vector2(0.0, 0.072), Vector2(0.078, 0.024), 0.0018, 0.004)
		colour = colour * (1.0 + 0.08 * flap.x - 0.45 * flap.y)
	elif faces.z < -0.15:
		var knee: Vector2 = _patch(Vector2(absf(place.x) - 0.105, place.y - 0.485), Vector2(0.060, 0.085), 0.0016, 0.012)
		colour = colour * (1.0 - 0.14 * knee.x - 0.40 * knee.y)
	return colour


## From how far it stands out to which way it faces, on top of the folds that the cloth had already.
func _save_relief(called: String, who: String) -> void:
	var old: Image = (load("res://assets/people/%s_normal.jpg" % Person.WEARS[who]["Bumps"]) as Texture2D).get_image()
	old.decompress()
	old.resize(_size, _size)
	var made := Image.create(_size, _size, false, Image.FORMAT_RGB8)
	made.fill(Color(0.5, 0.5, 1.0))
	for y: int in range(1, _size - 1):
		for x: int in range(1, _size - 1):
			var here: int = y * _size + x
			if _done[here] == 0:
				continue
			var a: float = _relief[here - 1] if _done[here - 1] != 0 else _relief[here]
			var b: float = _relief[here + 1] if _done[here + 1] != 0 else _relief[here]
			var c: float = _relief[here - _size] if _done[here - _size] != 0 else _relief[here]
			var d: float = _relief[here + _size] if _done[here + _size] != 0 else _relief[here]
			var was: Color = old.get_pixel(x, y)
			var way := Vector3((a - b) * 0.5 / _texel, (d - c) * 0.5 / _texel, 1.0)
			way.x += (was.r * 2.0 - 1.0) * 0.18
			way.y += (was.g * 2.0 - 1.0) * 0.18
			way = way.normalized() * 0.5 + Vector3.ONE * 0.5
			made.set_pixel(x, y, Color(way.x, way.y, way.z))
	made.save_jpg("res://assets/people/%s_normal.jpg" % called, 0.90)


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
		round_ += _old.get_pixel(clampi(x + way.x, 0, _size - 1), clampi(y + way.y, 0, _size - 1)).get_luminance() * 0.25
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
		for y: int in range(1, _size - 1):
			for x: int in range(1, _size - 1):
				var here: int = y * _size + x
				if _done[here] != 0:
					continue
				for step: int in [-1, 1, -_size, _size]:
					if _done[here + step] != 0:
						_picture.set_pixel(x, y, _picture.get_pixel((here + step) % _size, (here + step) / _size))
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
