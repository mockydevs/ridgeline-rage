class_name BikeNumbers
extends RefCounted
## Race numbers in a bold slanted style of our own, and the plates they sit on.

const WIDTH: float = 0.62 ## of a digit, as a share of its height
const GAP: float = 0.1
const SLANT: float = 0.18
const DEPTH: float = 0.0012

## Each digit as overlapping or abutting strokes on a WIDTH by 1 box; none has a hole.
static var _glyphs: Array = []


## Half of a ring: the left side of a chamfered oval between two heights.
static func _bow(low: float, high: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(0.31, low), Vector2(0.15, low), Vector2(0, low + 0.15), Vector2(0, high - 0.15),
		Vector2(0.15, high), Vector2(0.31, high), Vector2(0.31, high - 0.21), Vector2(0.25, high - 0.21),
		Vector2(0.21, high - 0.25), Vector2(0.21, low + 0.25), Vector2(0.25, low + 0.21), Vector2(0.31, low + 0.21)])


static func _flip_x(shape: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Vector2 in shape:
		out.append(Vector2(WIDTH - p.x, p.y))
	out.reverse()
	return out


static func _turn(shape: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Vector2 in shape:
		out.append(Vector2(WIDTH - p.x, 1.0 - p.y))
	return out


static func _poly(values: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i: int in range(0, values.size(), 2):
		out.append(Vector2(values[i], values[i + 1]))
	return out


static func glyph(digit: int) -> Array:
	if _glyphs.is_empty():
		var six: Array = [_bow(0.0, 1.0),
			_poly([0.31, 1, 0.47, 1, 0.62, 0.85, 0.62, 0.7, 0.41, 0.7, 0.41, 0.75, 0.37, 0.79, 0.31, 0.79]),
			_poly([0.31, 0, 0.47, 0, 0.62, 0.15, 0.62, 0.47, 0.47, 0.62, 0.21, 0.62, 0.21, 0.41, 0.37, 0.41,
				0.41, 0.37, 0.41, 0.25, 0.37, 0.21, 0.31, 0.21])]
		var nine: Array = []
		for shape: PackedVector2Array in six:
			nine.append(_turn(shape))
		_glyphs = [
			[_bow(0.0, 1.0), _flip_x(_bow(0.0, 1.0))],
			[_poly([0.24, 0, 0.47, 0, 0.47, 1, 0.27, 1, 0.07, 0.83, 0.07, 0.62, 0.24, 0.74])],
			[_poly([0, 0, 0.62, 0, 0.62, 0.21, 0.29, 0.21, 0.62, 0.5, 0.62, 0.85, 0.47, 1, 0.15, 1, 0, 0.85,
				0, 0.68, 0.21, 0.68, 0.21, 0.75, 0.25, 0.79, 0.37, 0.79, 0.41, 0.75, 0.41, 0.59, 0, 0.23])],
			[_poly([0, 0.85, 0.15, 1, 0.47, 1, 0.62, 0.85, 0.62, 0.61, 0.51, 0.5, 0.62, 0.39, 0.62, 0.15, 0.47, 0,
				0.15, 0, 0, 0.15, 0, 0.31, 0.21, 0.31, 0.21, 0.25, 0.25, 0.21, 0.37, 0.21, 0.41, 0.25, 0.41, 0.36,
				0.37, 0.4, 0.17, 0.4, 0.17, 0.6, 0.37, 0.6, 0.41, 0.64, 0.41, 0.75, 0.37, 0.79, 0.25, 0.79,
				0.21, 0.75, 0.21, 0.69, 0, 0.69])],
			[_poly([0.37, 0, 0.58, 0, 0.58, 1, 0.37, 1]),
				_poly([0, 0.22, 0, 0.45, 0.27, 1, 0.5, 1, 0.23, 0.43, 0.62, 0.43, 0.62, 0.22])],
			[_poly([0, 0.15, 0.15, 0, 0.47, 0, 0.62, 0.15, 0.62, 0.5, 0.47, 0.65, 0.21, 0.65, 0.21, 0.79, 0.6, 0.79,
				0.6, 1, 0, 1, 0, 0.45, 0.37, 0.45, 0.41, 0.41, 0.41, 0.25, 0.37, 0.21, 0.25, 0.21, 0.21, 0.25,
				0.21, 0.31, 0, 0.31])],
			six,
			[_poly([0, 1, 0.62, 1, 0.62, 0.81, 0.36, 0, 0.12, 0, 0.38, 0.79, 0.21, 0.79, 0.21, 0.68, 0, 0.68])],
			[_bow(0.0, 0.6), _flip_x(_bow(0.0, 0.6)), _bow(0.4, 1.0), _flip_x(_bow(0.4, 1.0))],
			nine,
		]
	return _glyphs[digit]


## Width of the whole number for a digit height.
static func width(number: int, height: float) -> float:
	var count: int = str(number).length()
	return height * (count * WIDTH + (count - 1) * GAP + SLANT)


## basis.x reads left to right, basis.z faces the viewer. centre is on the face of the plate.
static func digits(kit: MeshKit, number: int, centre: Vector3, basis: Basis, height: float, mat: Material) -> void:
	if kit.detail > 1:
		return
	var text: String = str(number)
	var left: float = -width(number, height) * 0.5
	for i: int in text.length():
		var x: float = left + i * height * (WIDTH + GAP)
		var layer: float = 0.0
		for shape: PackedVector2Array in glyph(text.unicode_at(i) - 48):
			var outline := PackedVector2Array()
			for p: Vector2 in shape:
				outline.append(Vector2(x + (p.x + SLANT * p.y) * height, (p.y - 0.5) * height))
			# A hair of height apart, so strokes that overlap never fight for the same pixels.
			kit.prism(mat, outline, centre, basis, DEPTH + layer)
			layer += 0.00006


## Black or white, whichever reads on the plate.
static func ink(plate: Color) -> Material:
	# Printed vinyl is satin, so the figures never glare into the plate.
	return BikeMaterials.matte() if plate.get_luminance() > 0.3 else BikeMaterials.plastic(Color(0.93, 0.93, 0.9))


## The numbers on the sides, fixed to the frame.
static func chassis(kit: MeshKit, look: BikeLook, at: BikeLayout) -> void:
	if look.number <= 0:
		return
	var h: float = at.seat_height
	var sculpt: String = BikeSculpt.pick(&"tank", look)
	for side: float in [-1.0, 1.0]:
		var basis := Basis(Vector3(0, 0, -side), Vector3.UP, Vector3(side, 0, 0))
		var centre := Vector3(side * 0.147, h - 0.148, at.pivot.z + 0.072)
		var height: float = 0.072
		if not sculpt.is_empty():
			centre = BikeSculpt.mount(sculpt, "number_side", at)
			centre.x *= side
			height = 0.078
		elif look.tank == "none":
			kit.box(BikeMaterials.resolve(&"secondary", look), centre - Vector3(side * 0.006, 0, 0), Vector3(0.14, 0.095, 0.01), basis, 0.004)
		# Three figures are squeezed to stay on the plate.
		height *= minf(1.0, 0.125 / width(look.number, height))
		digits(kit, look.number, centre, basis, height, ink(look.secondary))


## The number on the headlight mask or plate, which turns with the bars.
static func steering(kit: MeshKit, look: BikeLook, at: BikeLayout) -> void:
	if look.number <= 0:
		return
	var basis := Basis(Vector3.LEFT, Vector3.UP, Vector3.FORWARD)
	var sculpt: String = BikeSculpt.pick(&"headlight", look)
	if not sculpt.is_empty():
		if not BikeSculpt.has_mount(sculpt, "number_front"):
			return
		var lean := Basis(Vector3.RIGHT, at.rake)
		var spot: Vector3 = BikeSculpt.mount(sculpt, "number_front", at)
		var tall: float = 0.1 if look.headlight == "plate" else 0.064
		var height: float = tall * minf(1.0, (0.17 if look.headlight == "plate" else 0.115) / width(look.number, tall))
		digits(kit, look.number, spot, lean * basis, height, ink(look.secondary))
		return
	var y: float = at.head_top_y - 0.075
	var z: float = at.fork_point(y).z - 0.085
	if look.headlight == "plate":
		digits(kit, look.number, Vector3(0, y + 0.01, z - 0.026), basis, 0.1 * minf(1.0, 0.17 / width(look.number, 0.1)),
			ink(look.secondary))
	elif look.headlight == "mask":
		var spot := Vector3(0, y + 0.055, z - 0.047)
		kit.box(BikeMaterials.plastic(Color(0.94, 0.94, 0.91)), spot + Vector3(0, 0, 0.008), Vector3(0.13, 0.078, 0.01), basis, 0.003)
		digits(kit, look.number, spot, basis, 0.06 * minf(1.0, 0.12 / width(look.number, 0.06)), ink(Color.WHITE))
