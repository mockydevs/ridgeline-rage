extends RefCounted
## Lays out the goods of one stall at one level of detail: 0 from near, 1 across the street, 2 far off.
## The places are the same at every level. Heights keep to where StallHands puts the hands.

const Atlas := preload("res://assets/market/atlas.gd")
const Kit := preload("res://assets/market/source/kit.gd")
const T: float = 0.82 ## m, the table top
const ON: float = 0.826 ## on the sheet that is spread on it

var kit: Kit
var d: int
var random := RandomNumberGenerator.new()
var models: Dictionary ## name -> [fine, coarse], standing on their origin, 1 m long
var lo: bool = false ## what is put down now lies behind or under: fewer corners, none from far off


func build(kind: int, detail: int, from: Dictionary) -> Kit:
	kit = Kit.new()
	d = detail
	models = from
	random.seed = 100 + kind
	match kind:
		MarketStall.TOMATOES:
			_tomatoes()
		MarketStall.FRUIT:
			_fruit()
		MarketStall.GREENS:
			_greens()
		MarketStall.FISH:
			_fish()
		MarketStall.CLOTHES:
			_clothes()
	return kit


func _at(place: Vector3, turn: float = 0.0, tip: float = 0.0, roll: float = 0.0, size: float = 1.0) -> Transform3D:
	return Transform3D((Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, tip) * Basis(Vector3.BACK, roll)).scaled_local(Vector3.ONE * size), place)


func _shade(deep: float = 0.14) -> Color:
	var k: float = 1.0 - random.randf() * deep
	return Color(k, k * random.randf_range(0.95, 1.04), k * random.randf_range(0.93, 1.02))


# --- single things -------------------------------------------------------------------------------

## A tomato whose foot is at `place`. Plum ones lie on their side.
func _tomato(place: Vector3, r: float, plum: bool, green: bool = false) -> void:
	var turn: float = random.randf() * TAU
	var tip: float = random.randf_range(1.2, 1.9) if plum else random.randf_range(-0.7, 0.7)
	var roll: float = random.randf_range(-0.4, 0.4)
	var size: float = random.randf_range(0.9, 1.08)
	var shade: Color = _shade()
	var half := Vector3(0.82, 1.18, 0.82) * r * size if plum else Vector3(1.0, 0.92, 1.0) * r * size
	var at := _at(place + Vector3.UP * (half.x if plum else half.y), turn, tip, roll)
	if lo and d > 0:
		return
	var parts: Array = ([[7, 4], [4, 2]] if lo else [[10, 6], [5, 3], [4, 2]])[d]
	kit.ball(at, half, Atlas.goods(&"unripe" if green else &"tomato"), parts[0], parts[1], shade,
		func(p: Vector3) -> Vector3: return Vector3(p.x, p.y - 0.14 * pow(maxf(p.y, 0.0), 6.0), p.z))
	if d == 0 and not lo:
		var star: Rect2 = Atlas.goods(&"calyx")
		for n: int in 5:
			var a: float = TAU * n / 5.0 + turn
			kit.sheet(1, 2, func(u: float, v: float) -> Vector3:
				var out := Vector3(cos(a), 0.0, sin(a))
				var side := Vector3(-sin(a), 0.0, cos(a)) * (u - 0.5) * 0.34 * (1.0 - v)
				return out * v * 0.66 + side + Vector3.UP * (0.875 + 0.05 * sin(v * PI) - 0.23 * v * v + 0.10 * float(v > 0.9)), star,
				at * Transform3D(Basis.from_scale(half), Vector3.ZERO), Color.WHITE, Vector3.UP)


## A small heap of them: four or five as sold in Kenya, or a bigger one `wide` at the foot.
func _pile(place: Vector3, r: float, four: bool, one: Callable) -> void:
	var step: float = r * 1.9
	var turn: float = random.randf_range(-0.35, 0.35)
	var across := Basis(Vector3.UP, turn)
	var spots: Array = [Vector3(-0.56, 0, -0.34), Vector3(0.56, 0, -0.32), Vector3(0.02, 0, 0.64)]
	if four:
		spots = [Vector3(-0.52, 0, -0.5), Vector3(0.52, 0, -0.46), Vector3(-0.48, 0, 0.52), Vector3(0.5, 0, 0.5)]
	var was: bool = lo
	for spot: Vector3 in spots:
		lo = was or spot.z > 0.0
		one.call(place + across * (spot * step) + Vector3(random.randf_range(-0.003, 0.003), 0.0, random.randf_range(-0.003, 0.003)), r)
	lo = was
	one.call(place + Vector3.UP * r * (1.38 if four else 1.5), r)


func _heap(place: Vector3, radius: float, r: float, layers: int, one: Callable, rise: float = 1.35) -> void:
	for layer: int in layers:
		var ring: float = radius - layer * r * 1.25
		var around: int = maxi(int(ring * TAU / (r * 2.05)), 0)
		for n: int in around:
			var a: float = TAU * n / around + layer * 0.7
			var was: bool = lo
			lo = was or sin(a) > 0.1 and layer < layers - 1
			one.call(place + Vector3(cos(a) * ring, layer * r * rise, sin(a) * ring), r)
			lo = was
		# The middle of the bottom layers is never seen.
		if ring < r * 2.6 and ring > -r * 0.5:
			one.call(place + Vector3(random.randf_range(-0.01, 0.01), layer * r * rise + r * 0.25, random.randf_range(-0.01, 0.01)), r)


## One of the scanned things, `long` metres at its longest, standing on `place`. Far off, and at
## the back, it is a plain ball of its size and skin.
func _model(what: StringName, place: Vector3, long: float, turn: float, tip: float = 0.0, roll: float = 0.0, colour := Color.WHITE, picture: StringName = &"") -> void:
	var skin: Rect2 = Atlas.goods(picture if picture != &"" else what)
	var bananas: bool = String(what).begins_with("bananas")
	var spin := Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, tip) * Basis(Vector3.BACK, roll)
	if d == 2 or (not bananas and (lo or d == 1)):
		if d > 0 and lo:
			return
		var room: Vector3 = (Transform3D(spin, Vector3.ZERO) * (models[what][0] as Mesh).get_aabb()).size * long
		kit.ball(_at(place + Vector3.UP * room.y * 0.5), room * 0.5, skin, [7, 6, 4][d], [5, 3, 2][d], colour)
		return
	var mesh: Mesh = models[what][1 if lo or d == 1 else 0]
	var box: AABB = Transform3D(spin, Vector3.ZERO) * mesh.get_aabb()
	var at := Transform3D(spin.scaled_local(Vector3.ONE * long), place - Vector3(box.get_center().x, box.position.y, box.get_center().z) * long)
	kit.mesh(mesh, at, skin, colour)


## A slatted wooden box, open at the top, standing on `place`.
func _crate(place: Vector3, size: Vector3, turn: float = 0.0) -> void:
	var wood: Rect2 = Atlas.goods(&"wood")
	var at := _at(place, turn)
	if d == 2:
		kit.box(at * Transform3D(Basis.IDENTITY, Vector3(0.0, size.y * 0.5, 0.0)), size, wood, _shade(0.2))
		return
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			kit.box(at * Transform3D(Basis.IDENTITY, Vector3(x * (size.x * 0.5 - 0.012), size.y * 0.5, z * (size.z * 0.5 - 0.012))), Vector3(0.022, size.y, 0.022), wood, _shade(0.35))
	var slats: int = maxi(int(size.y / 0.045), 1)
	for n: int in slats:
		var y: float = size.y * (n + 0.5) / slats
		for way: float in [-1.0, 1.0]:
			kit.box(at * Transform3D(Basis.IDENTITY, Vector3(0.0, y, way * size.z * 0.5)), Vector3(size.x + 0.008, size.y / slats - 0.012, 0.009), wood, _shade(0.3))
			kit.box(at * Transform3D(Basis.IDENTITY, Vector3(way * size.x * 0.5, y, 0.0)), Vector3(0.009, size.y / slats - 0.012, size.z - 0.008), wood, _shade(0.3))
	kit.box(at * Transform3D(Basis.IDENTITY, Vector3(0.0, size.y - 0.008, 0.0)), Vector3(size.x - 0.01, 0.010, size.z - 0.01), wood, _shade(0.2))


## A cloth spread on the table, creased, its edges not straight.
func _spread(x0: float, x1: float, z0: float, z1: float, y: float, picture: StringName, colour := Color.WHITE) -> void:
	var cuts: Array = [[24, 8], [6, 3], [1, 1]][d]
	kit.sheet(cuts[0], cuts[1], func(u: float, v: float) -> Vector3:
		var x: float = lerpf(x0, x1, u)
		var z: float = lerpf(z0, z1, v)
		var rim: float = float(u <= 0.0 or u >= 1.0 or v <= 0.0 or v >= 1.0)
		x += rim * 0.012 * sin(z * 31.0)
		z += rim * 0.012 * sin(x * 23.0)
		return Vector3(x, y + (1.0 - rim) * 0.0035 * (sin(x * 41.0 + z * 13.0) + sin(z * 37.0 - x * 9.0)) * 0.5, z), Atlas.goods(picture), Transform3D.IDENTITY, colour, Vector3.UP)


## A round tray or basin of tin or plastic with its foot at `place`.
func _basin(place: Vector3, radius: float, tall: float, picture: StringName, colour := Color.WHITE) -> void:
	var sides: int = [22, 10, 6][d]
	kit.turned(_at(place), PackedVector2Array([Vector2(0.0, 0.006), Vector2(radius * 0.80, 0.0), Vector2(radius * 0.97, tall * 0.8),
		Vector2(radius * 1.06, tall), Vector2(radius * 0.96, tall * 0.94), Vector2(radius * 0.78, 0.014), Vector2(0.0, 0.014)]), Atlas.goods(picture), sides, colour)


## A woven basket with a thick rim.
func _basket(place: Vector3, radius: float, tall: float) -> void:
	var sides: int = [20, 10, 6][d]
	var line := PackedVector2Array([Vector2(0.0, 0.004), Vector2(radius * 0.72, 0.0), Vector2(radius * 0.93, tall * 0.5), Vector2(radius, tall * 0.88),
		Vector2(radius * 1.07, tall), Vector2(radius * 0.99, tall * 1.07), Vector2(radius * 0.91, tall), Vector2(radius * 0.68, 0.014), Vector2(0.0, 0.016)])
	kit.turned(_at(place), line, Atlas.goods(&"wicker"), sides)


## A leaf from the stalk at its origin along +Z, `long` metres, curled up at its edges and wavy.
func _leaf(at: Transform3D, long: float, wide: float, cup: float, picture: StringName, colour: Color, wave: float = 0.10, cuts := Vector2i(4, 8)) -> void:
	if d > 0:
		cuts = [Vector2i(2, 3), Vector2i(2, 1)][d - 1]
	var luck: float = random.randf() * TAU
	kit.sheet(cuts.x, cuts.y, func(u: float, v: float) -> Vector3:
		var side: float = u * 2.0 - 1.0
		var w: float = pow(maxf(sin(PI * clampf(v * 0.88 + 0.07, 0.0, 1.0)), 0.0), 0.75) * (0.55 + 0.45 * smoothstep(0.0, 0.5, v))
		w *= 1.0 + wave * 0.6 * sin(v * 23.0 + luck) * float(absf(side) > 0.9)
		var x: float = side * w * wide * 0.5
		var y: float = cup * wide * side * side * w + wave * wide * 0.5 * sin(v * 17.0 + side * 3.0 + luck) * side * side
		return Vector3(x, y + 0.14 * long * v * (1.0 - v), v * long), Atlas.goods(picture), at, colour, Vector3.UP)


# --- the five kinds ------------------------------------------------------------------------------

func _tomatoes() -> void:
	_spread(-0.66, 1.10, -0.44, 0.37, T + 0.003, &"sack")
	var one := func(plum: bool, green: bool) -> Callable:
		return func(p: Vector3, r: float) -> void: _tomato(p, r, plum, green and random.randf() < 0.7)
	var onion := func(p: Vector3, r: float) -> void:
		_model(&"onion", p, r * 2.35, random.randf() * TAU, random.randf_range(-0.3, 0.3), random.randf_range(-0.3, 0.3), _shade(), &"red_onion")
	var brown := func(p: Vector3, r: float) -> void:
		_model(&"onion", p, r * 2.35, random.randf() * TAU, random.randf_range(-0.3, 0.3), random.randf_range(-0.3, 0.3), _shade())
	# The back row stands higher, on a long low box.
	_crate(Vector3(0.20, ON, 0.19), Vector3(1.40, 0.092, 0.20))
	for n: int in 7:
		var x: float = -0.43 + 0.21 * n
		var plum: bool = n % 3 != 1
		_pile(Vector3(x, ON + 0.090, 0.185), 0.038 if plum else 0.042, true, one.call(plum, n == 3 or n == 5))
	# A tin basin full of them at the left.
	_basin(Vector3(-0.82, T, -0.21), 0.19, 0.065, &"metal")
	_heap(Vector3(-0.82, T + 0.016, -0.21), 0.135, 0.036, 3, one.call(true, false))
	_heap(Vector3(-0.82, T + 0.016, -0.21), 0.066, 0.036, 1, one.call(true, false))
	_heap(Vector3(-0.83, T, 0.17), 0.105, 0.037, 3, onion, 1.25)
	_heap(Vector3(0.985, ON, 0.09), 0.066, 0.035, 2, brown, 1.3)
	# In front of the box they are sold by the heap: little pyramids in three rows, a gap round each.
	for row: int in 3:
		for n: int in 8:
			var at := Vector3(-0.52 + 0.19 * n, ON, [-0.385, -0.205, -0.02][row])
			lo = row == 2
			if row == 2 and (n == 2 or n == 5):
				_pile(at, 0.031, true, onion)
			elif row == 2 and n >= 6:
				for k: int in 3:
					_model(&"avocado", at + Vector3([-0.036, 0.038, 0.0][k], 0.0, [-0.015, -0.01, 0.032][k]), random.randf_range(0.095, 0.105),
						random.randf() * TAU, random.randf_range(1.35, 1.75), 0.0, _shade())
				_model(&"avocado", at + Vector3(0.0, 0.045, 0.0), 0.10, random.randf() * TAU, 1.5, 0.0, _shade())
			else:
				var plum: bool = (n + row) % 3 != 1
				_pile(at, 0.033 if plum else 0.036, (n + row) % 4 != 2, one.call(plum, row == 1 and n == 4))
	lo = false
	# Strings of onions hang at the two ends.
	for spot: Array in [[-1.00, 1.93, &"red_onion"], [-0.83, 1.99, &"onion"], [1.02, 1.95, &"red_onion"]]:
		var low := Vector3(spot[0], spot[1], -0.66)
		for n: int in 9:
			var a: float = n * 2.4
			lo = n % 2 == 1
			_model(&"onion", low + Vector3(cos(a) * 0.028, n * 0.028, sin(a) * 0.028), random.randf_range(0.07, 0.085), a, random.randf_range(-0.7, 0.7), 0.0, _shade(), spot[2])
		lo = false
		if d < 2:
			kit.stick(PackedVector3Array([low + Vector3(0.0, 0.02, 0.0), Vector3(spot[0], 2.30, -0.66)]), PackedFloat32Array([0.006, 0.004]), Atlas.goods(&"sisal"), 4)
	# More wait in boxes on the lower shelf.
	for x: float in [-0.20, 0.20]:
		_crate(Vector3(x, 0.235, -0.22), Vector3(0.34, 0.13, 0.24), x * 0.4)
		lo = true
		for n: int in 9:
			var at := Vector3(x - 0.09 + 0.09 * (n % 3), 0.362, -0.29 + 0.07 * (n / 3))
			if x < 0.0:
				_tomato(at, 0.040, false, n % 4 == 0)
			else:
				_model(&"onion", at, 0.085, random.randf() * TAU, 0.2, 0.0, _shade(), &"red_onion")
		lo = false
	_basket(Vector3(-0.60, T, 0.19), 0.12, 0.07)
	_heap(Vector3(-0.60, T + 0.016, 0.19), 0.066, 0.034, 2, brown, 1.3)
	for x: float in [0.62, 0.80]:
		for k: int in 3:
			_model(&"avocado", Vector3(x + [-0.038, 0.04, 0.0][k], ON + [0.0, 0.0, 0.045][k], -0.095 + [0.0, 0.01, 0.0][k]), random.randf_range(0.10, 0.115),
				random.randf() * TAU, random.randf_range(1.35, 1.75), 0.0, _shade())


func _mango(place: Vector3, r: float) -> void:
	var picture: StringName = &"green_mango" if random.randf() < 0.3 else &"mango"
	var half := Vector3(r * 1.28, r * 0.96, r) * random.randf_range(0.92, 1.08)
	var parts: Array = ([[7, 4], [4, 2], [4, 2]] if lo else [[10, 6], [6, 3], [4, 2]])[d]
	var at := _at(place + Vector3.UP * half.y, random.randf() * TAU, random.randf_range(-0.25, 0.25), random.randf_range(-0.2, 0.2))
	var shade: Color = _shade(0.1)
	if lo and d > 0:
		return
	kit.ball(at * Transform3D(Basis(Vector3.BACK, PI / 2.0), Vector3.ZERO), Vector3(half.y, half.x, half.z), Atlas.goods(picture), parts[0], parts[1], shade,
		func(p: Vector3) -> Vector3: return Vector3(p.x * (1.0 + 0.10 * p.y) + 0.14 * sin(p.y * 2.4), p.y, p.z * (1.0 + 0.08 * p.y)))


func _orange(place: Vector3, r: float) -> void:
	var size: float = r * random.randf_range(0.93, 1.07)
	var parts: Array = ([[7, 4], [4, 2], [4, 2]] if lo else [[10, 6], [5, 3], [4, 2]])[d]
	var at := _at(place + Vector3.UP * size * 0.96, random.randf() * TAU, random.randf_range(-1.0, 1.0), random.randf_range(-1.0, 1.0))
	# Some are riper than others.
	var shade: Color = _shade(0.08) * Color.WHITE.lerp(Color(0.80, 1.0, 0.78), random.randf())
	if lo and d > 0:
		return
	kit.ball(at, Vector3(size, size * 0.96, size), Atlas.goods(&"orange"), parts[0], parts[1], shade,
		func(p: Vector3) -> Vector3: return p * (1.0 - 0.07 * pow(maxf(p.y, 0.0), 20.0)))


## Oranges or the like stacked square: `wide` at the foot.
func _pyramid(place: Vector3, r: float, wide: int, one: Callable) -> void:
	for layer: int in wide:
		var side: int = wide - layer
		for row: int in side:
			for column: int in side:
				# From far off the inside of the heap is left out.
				if d > 0 and layer == 0 and row > 0 and row < side - 1 and column > 0 and column < side - 1:
					continue
				var was: bool = lo
				lo = was or layer < wide - 1 and row > 0
				one.call(place + Vector3((column - (side - 1) * 0.5) * r * 1.98, layer * r * 1.40, (row - (side - 1) * 0.5) * r * 1.98), r)
				lo = was


func _melon(place: Vector3, half: Vector3, turn: float) -> void:
	var parts: Array = [[18, 11], [8, 4], [6, 3]][d]
	var at := _at(place + Vector3.UP * half.y, turn)
	kit.ball(at * Transform3D(Basis(Vector3.BACK, PI / 2.0), Vector3.ZERO), Vector3(half.y, half.x, half.z), Atlas.goods(&"melon"), parts[0], parts[1], _shade(0.08))
	if d < 2:
		var stalk := PackedVector3Array([at * Vector3(half.x * 0.98, 0.0, 0.0), at * Vector3(half.x + 0.012, 0.004, 0.0), at * Vector3(half.x + 0.018, 0.018, 0.006)])
		kit.stick(stalk, PackedFloat32Array([0.008, 0.005, 0.004]), Atlas.goods(&"stem"), 5, Color(0.7, 0.62, 0.4))


## Half a melon, its cut face towards `look`.
func _cut_melon(place: Vector3, radius: float, look: Vector3) -> void:
	var at := Transform3D(Basis(Quaternion(Vector3.UP, look.normalized())), place)
	var parts: int = [28, 12, 6][d]
	var deep: float = radius * 1.05
	kit.sheet(parts, [8, 3, 2][d], func(u: float, v: float) -> Vector3:
		var a: float = v * PI * 0.5
		var turn: float = TAU * u if u < 1.0 else 0.0
		return Vector3(cos(turn) * cos(a) * radius, -sin(a) * deep, sin(turn) * cos(a) * radius), Atlas.goods(&"melon"), at)
	kit.sheet(parts, 1, func(u: float, v: float) -> Vector3:
		var turn: float = TAU * u if u < 1.0 else 0.0
		return Vector3(cos(turn) * radius * v, 0.0035 * (1.0 - v), sin(turn) * radius * v), Atlas.goods(&"melon_cut"), at, Color.WHITE, Vector3.UP,
		func(u: float, v: float) -> Vector2: return Vector2(0.5, 0.5) + Vector2(cos(TAU * u), sin(TAU * u)) * v * 0.49)


func _pineapple(place: Vector3, r: float, tall: float) -> void:
	var parts: Array = ([[10, 7], [6, 4], [5, 3]] if lo else [[14, 9], [8, 5], [5, 3]])[d]
	var shade: Color = _shade(0.1)
	var at := _at(place + Vector3.UP * tall, random.randf() * TAU, random.randf_range(-0.07, 0.07), random.randf_range(-0.07, 0.07))
	kit.ball(at, Vector3(r, tall, r), Atlas.goods(&"pine"), parts[0], parts[1], shade,
		func(p: Vector3) -> Vector3: return Vector3(p.x, signf(p.y) * pow(absf(p.y), 0.72), p.z) * Vector3(pow(maxf(1.0 - pow(absf(p.y), 4.0), 0.0), 0.12), 1.0, pow(maxf(1.0 - pow(absf(p.y), 4.0), 0.0), 0.12)))
	var leaves: int = [10 if lo else 16, 3, 3][d]
	for n: int in leaves:
		var turn: float = n * 2.4
		var lift: float = 0.25 + 1.15 * float(n) / leaves
		var long: float = lerpf(0.085, 0.13, sin(PI * float(n) / leaves)) * random.randf_range(0.85, 1.15)
		var root: Vector3 = Vector3(0.0, tall * 0.93, 0.0)
		kit.sheet(2 if d == 0 else 1, [3, 2, 1][d], func(u: float, v: float) -> Vector3:
			var out := Vector3(cos(turn), 0.0, sin(turn))
			var across := Vector3(-sin(turn), 0.0, cos(turn))
			var way: Vector3 = out * cos(lift) + Vector3.UP * sin(lift)
			return root + out * 0.012 + way * long * v + out * 0.030 * v * v + across * (u - 0.5) * 0.024 * (1.0 - v) + Vector3.UP * absf(u - 0.5) * 0.008 * (1.0 - v),
			Atlas.goods(&"pine_leaf"), at, Color.WHITE, Vector3.UP)


## A hand of bananas, or a single one.
func _bananas(place: Vector3, turn: float, lean: float = 0.0, flip: float = 0.0, hand: bool = true) -> void:
	var which: StringName = &"bananas_bunch" if hand else &"bananas_a"
	_model(which, place, random.randf_range(0.215, 0.245), turn, lean, flip, _shade(0.12).lerp(Color(0.80, 0.92, 0.55), random.randf() * 0.55), &"banana")


## A small round one in any skin, `r` across the middle.
func _small(place: Vector3, r: float, picture: StringName, tint: Color = Color.WHITE, long: float = 1.0) -> void:
	var at := _at(place + Vector3.UP * r, random.randf() * TAU, random.randf_range(-1.2, 1.2), random.randf_range(-1.2, 1.2))
	var shade: Color = _shade(0.2) * tint
	if d > 0 and lo:
		return
	var parts: Array = ([[7, 4], [4, 2], [4, 2]] if lo else [[9, 6], [4, 2], [4, 2]])[d]
	kit.ball(at, Vector3(r, r * long, r), Atlas.goods(picture), parts[0], parts[1], shade)


## A hand of bananas hung on a string from the front rail, its stalk up.
func _hung_bananas(x: float, low: float) -> void:
	var z: float = -0.66
	var at := Vector3(x, low, z)
	var shade: Color = _shade(0.1).lerp(Color(0.82, 0.92, 0.55), random.randf() * 0.6)
	var turn: float = random.randf() * TAU
	for n: int in 2:
		var was: bool = lo
		lo = n == 1
		_model(&"bananas_bunch", at + Vector3(0.0, 0.0, (n - 0.5) * 0.05), 0.23, turn + n * PI, -PI / 2.0, 0.0, shade, &"banana")
		lo = was
	if d < 2:
		kit.stick(PackedVector3Array([at + Vector3(0.0, 0.20, 0.0), Vector3(x, 2.30, z)]), PackedFloat32Array([0.004, 0.004]), Atlas.goods(&"sisal"), 3)


func _fruit() -> void:
	var lemon := func(p: Vector3, r: float) -> void:
		_model(&"lemon", p, r * 2.5, random.randf() * TAU, random.randf_range(1.2, 1.9), 0.0, _shade(0.1))
	var lime := func(p: Vector3, r: float) -> void:
		_model(&"lime", p, r * 2.2, random.randf() * TAU, random.randf_range(0.9, 2.1), 0.0, _shade(0.1))
	var passion := func(p: Vector3, r: float) -> void: _small(p, r, &"red_onion", Color(0.85, 0.7, 0.95))
	_spread(-1.10, 1.10, -0.50, 0.38, T + 0.002, &"sack", Color(0.72, 0.68, 0.62))
	var on: float = T + 0.005
	# Watermelons stand along the back on a low box, one of them cut open to show.
	_crate(Vector3(-0.03, T, 0.265), Vector3(1.42, 0.074, 0.19))
	_melon(Vector3(-0.60, T + 0.072, 0.29), Vector3(0.152, 0.101, 0.101), 0.15)
	_melon(Vector3(-0.30, T + 0.072, 0.30), Vector3(0.122, 0.092, 0.092), 0.25)
	_melon(Vector3(-0.06, T + 0.072, 0.295), Vector3(0.140, 0.102, 0.102), -0.3)
	_melon(Vector3(0.54, T + 0.072, 0.29), Vector3(0.155, 0.101, 0.101), 0.45)
	_cut_melon(Vector3(0.235, T + 0.165, 0.265), 0.104, Vector3(-0.35, 0.45, -0.82))
	for spot: Vector3 in [Vector3(-1.00, on, 0.22), Vector3(-0.85, on, 0.31), Vector3(0.82, on, 0.30), Vector3(0.96, on, 0.22), Vector3(1.05, on, 0.07)]:
		lo = spot.z > 0.25
		_pineapple(spot, 0.068, 0.100)
		lo = false
	# Hands of bananas at the front left, lying over one another, and singles behind.
	for n: int in 3:
		_bananas(Vector3(-0.95 + 0.17 * n, on, -0.33 + random.randf_range(-0.02, 0.02)), PI + random.randf_range(-0.2, 0.2))
	_bananas(Vector3(-0.78, on + 0.058, -0.30), PI + random.randf_range(-0.3, 0.3), -0.04)
	lo = true
	for n: int in 2:
		_bananas(Vector3(-0.97 + 0.17 * n, on, -0.09), random.randf_range(-0.2, 0.2))
	for n: int in 3:
		_bananas(Vector3(-0.66 + 0.045 * n, on, -0.11), random.randf_range(-0.25, 0.25), 0.0, 0.0, false)
	lo = false
	# Heaps that touch, in the middle and along the front.
	_pyramid(Vector3(-0.38, on, -0.31), 0.039, 3, _orange)
	_pyramid(Vector3(-0.13, on, -0.31), 0.041, 3, _orange)
	_pyramid(Vector3(0.13, on, -0.31), 0.041, 3, _orange)
	_pyramid(Vector3(0.39, on, -0.31), 0.039, 3, _mango)
	_pyramid(Vector3(0.66, on, -0.31), 0.040, 3, _mango)
	_pyramid(Vector3(0.95, on, -0.31), 0.040, 3, _mango)
	_pyramid(Vector3(0.95, on, -0.08), 0.042, 2, _orange)
	_basket(Vector3(-0.40, T, 0.05), 0.135, 0.072)
	_heap(Vector3(-0.40, T + 0.018, 0.05), 0.080, 0.029, 2, lemon)
	_pile(Vector3(-0.22, on, -0.08), 0.027, true, lime)
	_pile(Vector3(-0.10, on, -0.12), 0.027, false, lime)
	_basket(Vector3(0.07, T, 0.02), 0.11, 0.06)
	_heap(Vector3(0.07, T + 0.018, 0.02), 0.062, 0.025, 2, passion)
	for n: int in 5:
		_model(&"avocado", Vector3(0.29 + [-0.04, 0.045, 0.0, -0.035, 0.05][n], on + [0.0, 0.0, 0.05, 0.0, 0.0][n], -0.07 + [0.0, 0.015, 0.008, 0.085, 0.09][n]), 0.115,
			random.randf() * TAU, random.randf_range(1.35, 1.75), 0.0, _shade())
	_pile(Vector3(0.50, on, -0.08), 0.035, false, _mango)
	_pile(Vector3(0.68, on, -0.10), 0.035, true, _mango)
	_heap(Vector3(0.66, on, 0.08), 0.085, 0.030, 2, lemon)
	_heap(Vector3(0.83, on, 0.05), 0.070, 0.026, 2, passion)
	# Small ones fill the front edge, low enough to reach over.
	for n: int in 20:
		lo = true
		var x: float = -0.50 + 0.079 * n + random.randf_range(-0.012, 0.012)
		var z: float = -0.455 + random.randf_range(-0.02, 0.02) + 0.028 * (n % 2)
		if x < 0.22:
			lime.call(Vector3(x, on, z), 0.024)
		elif x < 0.62:
			_small(Vector3(x, on, z), 0.023, &"red_onion", Color(0.85, 0.7, 0.95))
		else:
			lemon.call(Vector3(x, on, z), 0.025)
	lo = false
	# Bananas hang at the two ends, clear of the faces.
	_hung_bananas(-0.98, 1.93)
	_hung_bananas(-0.76, 1.99)
	_hung_bananas(1.02, 1.95)
	# What is kept back stands in boxes on the lower shelf.
	for x: float in [-0.20, 0.20]:
		_crate(Vector3(x, 0.235, -0.22), Vector3(0.34, 0.13, 0.24), x * 0.4)
		lo = true
		for n: int in 9:
			if x < 0.0:
				_orange(Vector3(x - 0.09 + 0.09 * (n % 3), 0.36, -0.29 + 0.07 * (n / 3)), 0.042)
			else:
				_mango(Vector3(x - 0.10 + 0.10 * (n % 3), 0.36, -0.29 + 0.07 * (n / 3)), 0.038)
		lo = false


func _sukuma(place: Vector3, turn: float) -> void:
	# A dozen long leaves, their stalks tied together with a strip of bark.
	if lo and d == 2:
		return
	var keep: int = random.state
	var at := _at(place, turn)
	var leaves: int = [6 if lo else 9, 3 if lo else 6, 4][d]
	for n: int in leaves:
		var layer: float = float(n) / leaves
		var aside: float = random.randf_range(-0.42, 0.42)
		var long: float = random.randf_range(0.19, 0.24)
		var root := Vector3(random.randf_range(-0.018, 0.018), 0.008 + 0.062 * layer, -0.075)
		var shade: Color = _shade(0.25)
		_leaf(at * Transform3D(Basis(Vector3.UP, aside) * Basis(Vector3.BACK, random.randf_range(-0.35, 0.35)) * Basis(Vector3.RIGHT, random.randf_range(-0.16, 0.0)), root),
			long * (1.25 if d == 2 else 1.0), long * random.randf_range(0.52, 0.66) * (1.3 if d == 2 else 1.0), 0.16, &"sukuma", shade, 0.16, Vector2i(2, 5) if lo else Vector2i(3, 7))
		if d == 0 and not lo:
			kit.stick(PackedVector3Array([at * (root + Vector3(-root.x * 0.7, -0.002, -0.085)), at * (root + Vector3(0.0, 0.0, 0.004))]), PackedFloat32Array([0.0048, 0.0036]), Atlas.goods(&"stem"), 5)
	if d < 2:
		var tie := PackedVector3Array()
		var steps: int = [10, 5, 4][d]
		for k: int in steps + 1:
			var a: float = TAU * k / steps
			tie.append(at * Vector3(cos(a) * 0.028, 0.026 + sin(a) * 0.022, -0.095))
		var radii := PackedFloat32Array()
		radii.resize(tie.size())
		radii.fill(0.0055)
		kit.stick(tie, radii, Atlas.goods(&"sisal"), 4)
	random.state = keep
	random.randi()


func _cabbage(place: Vector3, r: float) -> void:
	var turn: float = random.randf() * TAU
	if lo and d > 0:
		return
	var parts: Array = ([[10, 7], [7, 4], [5, 3]] if lo else [[14, 9], [7, 4], [5, 3]])[d]
	var at := _at(place + Vector3.UP * r * 0.9, turn, random.randf_range(-0.2, 0.2))
	kit.ball(at, Vector3(r, r * 0.9, r) * 0.93, Atlas.goods(&"cabbage"), parts[0], parts[1], Color(1.0, 1.0, 0.94))
	# Loose outer leaves hug it, darker the further out.
	var keep: int = random.state
	for n: int in [2 if lo else 6, 3, 0][d]:
		var a: float = TAU * n / [6, 3, 1][d] + 0.4
		var high: float = random.randf_range(0.55, 1.0)
		var shade: Color = Color(0.72, 0.86, 0.62) if n % 2 == 0 else Color(0.90, 0.96, 0.82)
		var cuts: Array = ([[3, 4], [3, 3], [1, 1]] if lo else [[4, 6], [3, 3], [1, 1]])[d]
		kit.sheet(cuts[0], cuts[1], func(u: float, v: float) -> Vector3:
			var side: float = u * 2.0 - 1.0
			var round_: float = a + side * 0.85 * sin(PI * clampf(v * 0.8 + 0.12, 0.0, 1.0))
			var lat: float = lerpf(-1.45, high - 0.35 * side * side, v)
			var out: float = 1.0 + 0.06 * (n % 3) + 0.14 * v * v + 0.05 * v * sin(side * 9.0 + n)
			return Vector3(cos(round_) * cos(lat) * r, sin(lat) * r * 0.9, sin(round_) * cos(lat) * r) * out, Atlas.goods(&"cabbage"), at, shade)
	random.state = keep
	random.randi()


func _maize(place: Vector3, turn: float, roasted: bool) -> void:
	var at := _at(place + Vector3.UP * 0.026, turn, 0.0, 0.0)
	var long: float = random.randf_range(0.088, 0.105)
	var parts: Array = ([[7, 6], [4, 3], [4, 3]] if lo else [[10, 9], [6, 4], [4, 3]])[d]
	var roll: float = random.randf() * TAU
	if lo and d > 0:
		return
	kit.sheet(parts[0], parts[1], func(u: float, v: float) -> Vector3:
		var x: float = v * 2.0 - 1.0
		var thick: float = pow(maxf(1.0 - pow(absf(x), 6.0), 0.0), 0.5) * (1.0 - 0.18 * maxf(x, 0.0)) * 0.025
		var a: float = (TAU * u if u < 1.0 else 0.0) + roll
		return Vector3(x * long, cos(a) * thick, sin(a) * thick), Atlas.goods(&"roast" if roasted else &"kernel"), at, _shade(0.1), Vector3.ZERO,
		func(u: float, v: float) -> Vector2: return Vector2(v, u))
	if roasted:
		return
	# The husk still round its lower half, and pulled open above.
	var shade: Color = _shade(0.15)
	var keep: int = random.state
	for n: int in [2 if lo else 4, 3, 2][d]:
		var a: float = TAU * n / [4, 3, 2][d] + roll + 0.5
		var open: float = random.randf_range(0.2, 0.9)
		var cuts: Array = ([[3, 4], [2, 3], [1, 2]] if lo else [[4, 5], [2, 3], [1, 2]])[d]
		kit.sheet(cuts[0], cuts[1], func(u: float, v: float) -> Vector3:
			var x: float = lerpf(-1.12, 0.95 - 0.5 * float(n % 2), v)
			var lift: float = smoothstep(-0.2, 1.0, x) * open
			var wide: float = 1.25 * pow(maxf(sin(PI * clampf(v * 0.86 + 0.08, 0.0, 1.0)), 0.0), 0.5) * (1.0 - smoothstep(0.55, 1.0, v) * 0.85)
			var b: float = a + (u - 0.5) * wide * 1.7
			var thick: float = 0.0272 * pow(maxf(1.0 - pow(minf(absf(x), 0.97), 6.0), 0.0), 0.5) + 0.003 + lift * 0.022
			return Vector3(x * long, maxf(cos(b) * thick, -0.0255), sin(b) * thick), Atlas.goods(&"husk"), at, shade, Vector3.ZERO)
	random.state = keep
	random.randi()


func _coriander(place: Vector3, turn: float) -> void:
	var keep: int = random.state
	var at := _at(place, turn)
	var sprigs: int = [11, 5, 3][d]
	for n: int in sprigs:
		var aside: float = random.randf_range(-0.6, 0.6)
		var root := Vector3(random.randf_range(-0.01, 0.01), 0.008 + 0.028 * random.randf(), -0.05)
		var tip: Vector3 = root + Vector3(sin(aside) * 0.11, random.randf_range(0.004, 0.035), cos(aside) * 0.11)
		if d == 0 and n % 2 == 0:
			kit.stick(PackedVector3Array([at * (root + Vector3(0, -0.002, -0.05)), at * root, at * tip]), PackedFloat32Array([0.0016, 0.0016, 0.001]), Atlas.goods(&"stem"), 3)
		var size: float = 0.042 if d == 0 else 0.075
		_leaf(at * Transform3D(Basis(Vector3.UP, aside + random.randf_range(-0.5, 0.5)) * Basis(Vector3.BACK, random.randf_range(-0.5, 0.5)), tip - Vector3(0, 0, size * 0.4)),
			size, size * 0.9, 0.2, &"coriander", _shade(0.2), 0.55 if d == 0 else 0.0, Vector2i(2, 4))
	random.state = keep
	random.randi()


func _greens() -> void:
	_spread(-1.06, 1.08, -0.45, 0.37, T + 0.003, &"sack", Color(0.72, 0.68, 0.62))
	# Sukuma wiki in bundles where the hands go, two deep.
	for n: int in 4:
		var x: float = [-0.30, -0.02, 0.26, 0.53][n]
		_sukuma(Vector3(x, ON, 0.185), random.randf_range(-0.2, 0.2))
	for n: int in 3:
		_sukuma(Vector3([0.53, 0.82, 0.14][n], ON, -0.275 if n < 2 else -0.29), PI + random.randf_range(-0.25, 0.25))
	_cabbage(Vector3(-0.96, ON, 0.21), 0.092)
	_cabbage(Vector3(-0.76, ON, 0.24), 0.084)
	_cabbage(Vector3(-0.87, ON + 0.125, 0.22), 0.072)
	_cabbage(Vector3(0.79, ON, 0.22), 0.086)
	_cabbage(Vector3(0.99, ON, 0.20), 0.094)
	_cabbage(Vector3(0.89, ON + 0.125, 0.21), 0.072)
	# Green maize heaped at the front left, roasted cobs on a tin tray beside it.
	for n: int in 5:
		_maize(Vector3(-0.84, ON, -0.40 + 0.066 * n), random.randf_range(-0.12, 0.12) + (PI if n % 2 == 0 else 0.0), false)
	for n: int in 4:
		_maize(Vector3(-0.84, ON + 0.044, -0.365 + 0.066 * n), random.randf_range(-0.2, 0.2) + (PI if n % 2 == 1 else 0.0), false)
	for n: int in 2:
		_maize(Vector3(-0.83, ON + 0.090, -0.31 + 0.07 * n), random.randf_range(-0.25, 0.25), false)
	_basin(Vector3(-0.49, T + 0.004, -0.30), 0.135, 0.028, &"metal")
	for n: int in 3:
		_maize(Vector3(-0.49, T + 0.014, -0.36 + 0.058 * n), random.randf_range(-0.15, 0.15), true)
	var sweet := func(p: Vector3, r: float) -> void:
		_model(&"sweet_potato", p, r * random.randf_range(3.0, 3.8), random.randf() * TAU, random.randf_range(1.35, 1.8), random.randf_range(-0.3, 0.3), _shade())
	_heap(Vector3(-0.54, ON, 0.14), 0.095, 0.032, 3, sweet, 1.25)
	_basket(Vector3(-0.20, T + 0.004, -0.29), 0.125, 0.055)
	var ginger := func(p: Vector3, r: float) -> void:
		_model(&"ginger", p, r * 3.6, random.randf() * TAU, random.randf_range(1.35, 1.8), random.randf_range(-0.2, 0.2), Color(1.0, 0.82, 0.55))
	_heap(Vector3(-0.20, T + 0.018, -0.29), 0.066, 0.028, 2, ginger, 1.0)
	for n: int in 5:
		_coriander(Vector3(-0.30 + 0.085 * n, ON, -0.04), random.randf_range(-0.25, 0.25) + (PI if n % 2 == 0 else 0.0))
	# More bundles lean on the ones in front of them, and hang at the ends.
	lo = true
	for n: int in 8:
		_sukuma(Vector3(-0.56 + 0.19 * n, ON + 0.01, 0.06 + random.randf_range(-0.02, 0.02)), random.randf_range(-0.3, 0.3) + (PI if n % 2 == 1 else 0.0))
	for x: float in [-0.20, 0.10, 0.36]:
		_sukuma(Vector3(x, ON + 0.01, -0.17), PI + random.randf_range(-0.5, 0.5))
	for n: int in 3:
		_cabbage(Vector3(-0.66 + 0.02 * n, ON, -0.02 + 0.13 * n), 0.070)
	_cabbage(Vector3(1.03, ON, 0.03), 0.075)
	_cabbage(Vector3(0.87, ON, 0.09), 0.070)
	for n: int in 3:
		_maize(Vector3(-1.00, ON + 0.002, -0.36 + 0.07 * n), PI / 2.0 + random.randf_range(-0.2, 0.2), false)
	lo = false
	# Tomatoes and onions beside the greens, and small things along the front edge.
	for n: int in 4:
		lo = false
		_pile(Vector3(-0.04 + 0.165 * n, ON, -0.425), 0.028, n % 2 == 0, func(p: Vector3, r: float) -> void: _tomato(p, r, n % 2 == 0, false))
	for n: int in 8:
		lo = n % 2 == 1
		sweet.call(Vector3(-0.60 + 0.075 * n if n < 4 else 0.62 + 0.075 * (n - 4), ON, -0.45), 0.024)
	lo = false
	for x: float in [-0.20, 0.20]:
		_crate(Vector3(x, 0.235, -0.22), Vector3(0.34, 0.13, 0.24), x * 0.4)
		lo = true
		if x < 0.0:
			for n: int in 4:
				_cabbage(Vector3(x - 0.07 + 0.14 * (n % 2), 0.33, -0.28 + 0.11 * (n / 2)), 0.068)
		else:
			for n: int in 6:
				_maize(Vector3(x, 0.355 + 0.02 * (n / 3), -0.30 + 0.07 * (n % 3)), random.randf_range(-0.15, 0.15), false)
		lo = false
	_heap(Vector3(0.34, ON, -0.07), 0.07, 0.030, 2, sweet, 1.2)
	for n: int in 3:
		_sukuma(Vector3(0.66 + 0.17 * n, ON, -0.02), PI / 2.0 + random.randf_range(-0.15, 0.15) if n == 2 else random.randf_range(-0.2, 0.2))


## A tilapia lying on its side, its head towards `turn`, the flank at y.
func _tilapia(place: Vector3, turn: float, size: float, fried: bool) -> void:
	var parts: Array = ([[10, 10], [5, 6], [4, 4]] if lo else [[16, 14], [7, 7], [4, 3]])[d]
	var mesh: ArrayMesh = Food.model(&"tilapia", 0, parts[0], parts[1], &"fried" if fried else &"tilapia")
	var half: float = (Food.WHOLE[&"tilapia"]["size"] as Vector3).z * size
	var side: float = PI / 2.0 if random.randf() < 0.5 else -PI / 2.0
	var spin := Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, side)
	var shade: Color = _shade(0.10)
	if lo and d > 0:
		return
	kit.mesh(mesh, Transform3D(spin.scaled_local(Vector3.ONE * size), place + Vector3.UP * half * 0.95), Rect2(), shade)


func _fish() -> void:
	var metal: Rect2 = Atlas.goods(&"metal")
	# A long tin tray with a turned-up rim, wet.
	kit.box(_at(Vector3(0.04, T + 0.006, -0.01)), Vector3(1.86, 0.012, 0.76), metal, Color(0.92, 0.96, 1.0))
	for way: float in [-1.0, 1.0]:
		kit.box(_at(Vector3(0.04, T + 0.020, -0.01 + way * 0.39), 0.0, way * 0.45), Vector3(1.90, 0.038, 0.008), metal)
		kit.box(_at(Vector3(0.04 + way * 0.945, T + 0.020, -0.01), 0.0, 0.0, -way * 0.45), Vector3(0.008, 0.038, 0.78), metal)
	var tray: float = T + 0.013
	# Heads towards the customers in front, towards the seller behind; tails just over each other.
	for n: int in 12:
		var x: float = -0.62 + 0.108 * n
		_tilapia(Vector3(x + random.randf_range(-0.008, 0.008), tray + 0.002 * (n % 2), 0.185 + random.randf_range(-0.015, 0.015)),
			PI / 2.0 + random.randf_range(-0.14, 0.14), random.randf_range(1.02, 1.22), false)
	for n: int in 11:
		var x: float = -0.20 + 0.106 * n
		_tilapia(Vector3(x + random.randf_range(-0.008, 0.008), tray + 0.002 * (n % 2), -0.215 + random.randf_range(-0.02, 0.02)),
			-PI / 2.0 + random.randf_range(-0.16, 0.16), random.randf_range(1.0, 1.2), false)
	# Fried ones on brown paper at the front left.
	_spread(-0.92, -0.33, -0.36, 0.0, tray + 0.004, &"sack", Color(1.0, 0.94, 0.80))
	for n: int in 5:
		_tilapia(Vector3(-0.82 + 0.103 * n, tray + 0.006, -0.19 + random.randf_range(-0.02, 0.02)), PI / 2.0 + random.randf_range(-0.2, 0.2), random.randf_range(0.95, 1.08), true)
	for n: int in 3:
		_tilapia(Vector3(-0.76 + 0.11 * n, tray + 0.042, -0.17), PI / 2.0 + random.randf_range(-0.45, 0.45), random.randf_range(0.9, 1.0), true)
	# A second layer lies over the first, and small ones fill the front edge.
	lo = true
	for n: int in 10:
		_tilapia(Vector3(-0.55 + 0.108 * n, tray + 0.032, 0.20), PI / 2.0 + random.randf_range(-0.3, 0.3), random.randf_range(0.9, 1.05), false)
	for n: int in 6:
		_tilapia(Vector3(-0.05 + 0.16 * n, tray + 0.030, -0.20), -PI / 2.0 + random.randf_range(-0.35, 0.35), random.randf_range(0.9, 1.05), false)
	for n: int in 7:
		_tilapia(Vector3(-0.22 + 0.17 * n, tray + 0.004, -0.415), random.randf_range(-0.08, 0.08), random.randf_range(0.52, 0.62), false)
	# Fried ones hang on strings at the ends.
	for spot: Vector2 in [Vector2(-1.02, 2.06), Vector2(-0.90, 2.11), Vector2(1.00, 2.07), Vector2(1.12, 2.12)]:
		var at := Vector3(spot.x, spot.y, -0.66)
		var mesh: ArrayMesh = Food.model(&"tilapia", 0, 8 if d == 0 else 5, 8 if d == 0 else 5, &"fried")
		var spin := Basis(Vector3.UP, random.randf_range(-0.6, 0.6)) * Basis(Vector3.BACK, PI / 2.0)
		if d < 2:
			kit.mesh(mesh, Transform3D(spin.scaled_local(Vector3.ONE * 0.95), at), Rect2())
			kit.stick(PackedVector3Array([at + Vector3(0.0, 0.11, 0.0), Vector3(spot.x, 2.30, -0.66)]), PackedFloat32Array([0.0035, 0.0035]), Atlas.goods(&"sisal"), 3)
	lo = false
	# Lemons and coriander to go with them.
	var lemon := func(p: Vector3, r: float) -> void:
		_model(&"lemon", p, r * 2.5, random.randf() * TAU, random.randf_range(1.2, 1.9), 0.0, _shade(0.1))
	_pile(Vector3(-0.99, T, -0.20), 0.027, true, lemon)
	_pile(Vector3(-1.00, T, -0.34), 0.027, false, lemon)
	_pile(Vector3(1.04, T, -0.25), 0.027, true, lemon)
	for n: int in 2:
		_coriander(Vector3(1.04, T, -0.02 + 0.09 * n), PI / 2.0)
	# Another basin of omena stands on the lower shelf, beside a box of lemons.
	var below := Vector3(0.14, 0.235, -0.24)
	_basin(below, 0.16, 0.09, &"plastic", Color(0.80, 0.20, 0.16))
	kit.turned(_at(below), PackedVector2Array([Vector2(0.0, 0.112), Vector2(0.08, 0.096), Vector2(0.142, 0.066)]), Atlas.goods(&"omena"), [16, 8, 5][d])
	_crate(Vector3(-0.22, 0.235, -0.22), Vector3(0.32, 0.12, 0.24), 0.1)
	lo = true
	_heap(Vector3(-0.22, 0.34, -0.22), 0.09, 0.030, 2, lemon)
	lo = false
	# Omena in a plastic basin.
	var bowl := Vector3(-0.86, T + 0.012, 0.20)
	_basin(bowl, 0.165, 0.085, &"plastic", Color(0.25, 0.52, 0.78))
	kit.turned(_at(bowl), PackedVector2Array([Vector2(0.0, 0.118), Vector2(0.06, 0.110), Vector2(0.11, 0.092), Vector2(0.148, 0.068)]), Atlas.goods(&"omena"), [18, 9, 6][d])
	var silver: Rect2 = Atlas.goods(&"tilapia")
	for n: int in [260, 40, 0][d]:
		var ring: float = sqrt(random.randf()) * 0.14
		var a: float = random.randf() * TAU
		var turn: float = random.randf() * TAU
		var lean := Vector2(random.randf_range(-0.4, 0.4), random.randf_range(-0.4, 0.4))
		var long: float = random.randf_range(0.022, 0.031)
		var here := bowl + Vector3(cos(a) * ring, 0.123 - ring * ring * 2.7 + random.randf() * 0.006, sin(a) * ring)
		kit.ball(_at(here, turn, PI / 2.0 + lean.x, lean.y), Vector3(0.0050, long, 0.0034), Rect2(silver.position + silver.size * Vector2(0.3, 0.3), silver.size * Vector2(0.35, 0.3)), 4, 2, _shade(0.25))


# --- clothes -------------------------------------------------------------------------------------

## A folded thing: flat, with rounded folds at its edges.
func _folded(at: Transform3D, size: Vector3, picture: StringName, colour: Color, part := Rect2(0, 0, 1, 1)) -> void:
	var parts: Array = [[20, 8], [8, 4], [4, 2]][d]
	var whole: Rect2 = Atlas.goods(picture)
	var tex := Rect2(whole.position + part.position * whole.size, part.size * whole.size)
	var luck: float = random.randf() * TAU
	var first: int = kit.points.size()
	kit.sheet(parts[0], parts[1], func(u: float, v: float) -> Vector3:
		var p: Vector3 = Vector3.UP.rotated(Vector3.RIGHT, PI * v).rotated(Vector3.UP, TAU * (u if u < 1.0 else 0.0) + PI / 4.0)
		if v <= 0.0 or v >= 1.0:
			p = Vector3(0.0, 1.0 if v <= 0.0 else -1.0, 0.0)
		var q := Vector3(signf(p.x) * pow(absf(p.x), 0.14), signf(p.y) * pow(absf(p.y), 0.65), signf(p.z) * pow(absf(p.z), 0.14))
		var sag: float = 1.0 - 0.16 * maxf(q.y, 0.0) * sin(q.x * 3.0 + luck) * sin(q.z * 2.0 + luck * 2.0)
		var crumple: float = 1.0 + 0.035 * sin(q.z * 9.0 + luck) * sin(q.y * 3.0 + q.x * 5.0)
		return q * size * 0.5 * Vector3(crumple, sag, crumple), tex, at, colour, Vector3.ZERO,
		func(u: float, v: float) -> Vector2:
			var p: Vector3 = Vector3.UP.rotated(Vector3.RIGHT, PI * v).rotated(Vector3.UP, TAU * u + PI / 4.0)
			return Vector2(0.5 + 0.5 * signf(p.x) * pow(absf(p.x), 0.3), 0.5 + 0.5 * signf(p.z) * pow(absf(p.z), 0.3)))

	# What lies under the next one is in its shade.
	for n: int in range(first, kit.points.size()):
		var low: float = clampf(0.5 - (kit.points[n].y - at.origin.y) / size.y * 1.6, 0.0, 1.0)
		kit.colours[n] = kit.colours[n].darkened(0.45 * low)


func _shirt_on_top(at: Transform3D, colour: Color) -> void:
	# The collar and the strip with buttons of a folded shirt.
	if d == 2:
		return
	for way: float in [-1.0, 1.0]:
		kit.sheet(2, 2, func(u: float, v: float) -> Vector3:
			var out := Vector2(lerpf(0.004, 0.075, u), lerpf(-0.135, -0.085 - 0.02 * u, v))
			if u > 0.9 and v > 0.9:
				out.y += 0.012
			return Vector3(way * out.x, 0.004 + 0.010 * (1.0 - u) * (1.0 - v) + 0.002 * v, out.y + 0.0), Atlas.goods(&"linen"), at, colour.lightened(0.22), Vector3.UP)
	kit.box(at * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.001, 0.012)), Vector3(0.028, 0.004, 0.20), Atlas.goods(&"linen"), colour.lightened(0.05))
	if d == 0:
		for n: int in 4:
			kit.ball(at * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0045, -0.055 + 0.045 * n)), Vector3(0.0055, 0.0025, 0.0055), Atlas.goods(&"white"), 6, 2, Color(0.85, 0.83, 0.75))


func _stack(place: Vector3, what: int, count: int) -> void:
	# 0 shirts, 1 trousers, 2 printed cloth
	var y: float = place.y
	var turn: float = random.randf_range(-0.08, 0.08)
	var shirts: Array[Color] = [Color(0.82, 0.84, 0.86), Color(0.45, 0.62, 0.85), Color(0.68, 0.18, 0.14), Color(0.90, 0.80, 0.50),
		Color(0.25, 0.48, 0.36), Color(0.30, 0.30, 0.36), Color(0.86, 0.55, 0.60), Color(0.55, 0.40, 0.24)]
	var keep: int = random.state
	for n: int in count:
		var thick: float = [0.035, 0.0355, 0.0295][what] # five or six make the height of the hands
		var at := _at(Vector3(place.x + random.randf_range(-0.018, 0.018), y + thick * 0.5, place.z + random.randf_range(-0.018, 0.018)), turn + random.randf_range(-0.11, 0.11))
		var size := Vector3(random.randf_range(0.26, 0.31), thick * 1.0, random.randf_range(0.26, 0.31))
		var colour: Color = shirts[random.randi() % shirts.size()]
		var cloth: int = random.randi() % 3
		# Far off only the top and the bottom of a stack are drawn, as one block.
		if d == 2:
			if n == 0:
				_folded(_at(Vector3(place.x, place.y + count * thick * 0.5, place.z), turn), Vector3(size.x, count * thick, size.z), "kanga%d" % cloth if what == 2 else ("denim" if what == 1 else "linen"),
					Color.WHITE if what == 2 else colour)
		elif what == 0:
			_folded(at, size, &"linen", colour)
			if n == count - 1:
				_shirt_on_top(at * Transform3D(Basis.IDENTITY, Vector3(0.0, thick * 0.5, 0.0)), colour)
		elif what == 1:
			var jeans: Color = [Color.WHITE, Color(0.55, 0.58, 0.68), Color(0.75, 0.62, 0.45), Color(0.35, 0.36, 0.38)][random.randi() % 4]
			_folded(at, size, &"denim", jeans, Rect2(0.05, 0.05, 0.9, 0.9))
			if n == count - 1 and d == 0:
				kit.box(at * Transform3D(Basis.IDENTITY, Vector3(0.0, thick * 0.52, -size.z * 0.5 + 0.022)), Vector3(size.x * 0.9, 0.004, 0.035), Atlas.goods(&"denim"), jeans.darkened(0.15))
		else:
			_folded(at, size, "kanga%d" % cloth, Color.WHITE, Rect2(0.0, 0.0, 1.0, 1.0) if n == count - 1 else Rect2(0.0, 0.0, 0.5, 0.5))
		y += thick * 0.98
	random.state = keep
	random.randi()


## A shirt on a hanger, about half a metre long, hanging in folds that grow towards the hem.
func _hanging_shirt(stands: Transform3D, colour: Color, luck: float) -> void:
	var cuts: Array = [[14, 12], [6, 5], [2, 3]][d]
	var linen: Rect2 = Atlas.goods(&"linen")
	for side: float in [-1.0, 1.0]:
		var body: Callable = func(u: float, v: float) -> Vector3:
			var w: float = u * 2.0 - 1.0
			var shoulder: float = maxf(v - 0.86, 0.0) / 0.14
			var half: float = lerpf(0.150, 0.138, v) - 0.045 * shoulder * shoulder + 0.008 * sin(v * 11.0 + luck)
			var neck: float = 0.055 * maxf(1.0 - absf(w) / 0.38, 0.0) * shoulder * (1.5 if side > 0.0 else 0.6)
			var fold: float = 0.026 * (1.0 - v * 0.75) * sin(w * 8.5 + luck + v * 1.3)
			return Vector3(w * half, v * 0.52 - neck + 0.014 * (1.0 - v) * sin(w * 5.0 + luck), side * 0.030 * sqrt(maxf(1.0 - w * w, 0.0)) + fold)
		kit.sheet(cuts[0], cuts[1], body, linen, stands, colour, Vector3(0.0, 0.0, side))
		if d < 2:
			for arm: float in [-1.0, 1.0]:
				kit.sheet([5, 2][d], [6, 3][d], func(u: float, v: float) -> Vector3:
					var top := Vector2(lerpf(0.100, 0.205, u), lerpf(0.505, 0.395, u))
					var low := Vector2(lerpf(0.128, 0.150, u), lerpf(0.360, 0.330, u))
					var at: Vector2 = low.lerp(top, v)
					return Vector3(arm * at.x, at.y, side * 0.022 * sin(PI * clampf(v, 0.02, 0.98)) + 0.006 * sin(u * 7.0 + luck)), linen, stands, colour.darkened(0.06), Vector3(0.0, 0.0, side))
	if d == 0:
		for side: float in [-1.0, 1.0]:
			var front: float = side * 0.030 + 0.020 * sin(luck + 0.6)
			kit.sheet(1, 6, func(u: float, v: float) -> Vector3:
				var y: float = 0.04 + 0.40 * v
				return Vector3((u - 0.5) * 0.026, y, side * 0.036 + 0.026 * (1.0 - y / 0.52 * 0.75) * sin(luck + y / 0.52 * 1.3)), linen, stands, colour.lightened(0.14), Vector3(0.0, 0.0, side))
			for way: float in [-1.0, 1.0]:
				kit.sheet(2, 1, func(u: float, v: float) -> Vector3:
					return Vector3(way * lerpf(0.006, 0.070, u), 0.462 + 0.040 * u - v * 0.030 * (1.0 - 0.5 * u), front * 0.0 + side * 0.042), linen, stands, colour.lightened(0.20), Vector3(0.0, 0.0, side))
	if d < 2:
		var wire := PackedVector3Array([stands * Vector3(-0.11, 0.49, 0.0), stands * Vector3(0.0, 0.525, 0.0), stands * Vector3(0.11, 0.49, 0.0)])
		var hook := PackedVector3Array([stands * Vector3(0.0, 0.52, 0.0), stands * Vector3(0.0, 0.56, 0.0), stands * Vector3(0.016, 0.575, 0.0), stands * Vector3(0.012, 0.555, 0.0)])
		for line: PackedVector3Array in [wire, hook]:
			var radii := PackedFloat32Array()
			radii.resize(line.size())
			radii.fill(0.0028)
			kit.stick(line, radii, Atlas.goods(&"metal"), 3, Color(0.7, 0.7, 0.72))


func _clothes() -> void:
	_spread(-1.10, 1.10, -0.47, 0.38, T + 0.002, &"sack", Color(0.62, 0.60, 0.66))
	var base: float = T + 0.006
	# The stacks where the hands go are five high.
	_stack(Vector3(-0.44, base, 0.20), 0, 5)
	_stack(Vector3(-0.06, base, 0.20), 2, 6)
	_stack(Vector3(0.37, base, 0.20), 0, 5)
	_stack(Vector3(0.52, base, -0.28), 1, 5)
	_stack(Vector3(0.89, base, -0.28), 2, 6)
	_stack(Vector3(-0.86, base, -0.27), 2, 5)
	_stack(Vector3(-0.50, base, -0.27), 1, 3)
	_stack(Vector3(-0.14, base, -0.27), 0, 4)
	_stack(Vector3(0.19, base, -0.29), 0, 2)
	_stack(Vector3(-0.85, base, 0.20), 1, 4)
	_stack(Vector3(0.82, base, 0.18), 0, 3)
	# Single folded cloths along the front edge, and more stacks under the table.
	for n: int in 6:
		var at := _at(Vector3(-0.62 + 0.29 * n, base + 0.012, -0.455), random.randf_range(-0.06, 0.06))
		var cloth: int = random.randi() % 3
		if d < 2:
			_folded(at, Vector3(0.25, 0.022, 0.085), "kanga%d" % cloth, Color.WHITE, Rect2(0.0, 0.0, 1.0, 0.34))
	for n: int in 4:
		_stack(Vector3(-0.70 + 0.34 * n + 0.14 * float(n > 1), 0.236, -0.22), [2, 1, 0, 2][n], 3)
	# Trousers hang folded over the front rail at the two ends.
	for spot: Array in [[-0.99, Color(0.55, 0.58, 0.68)], [-0.81, Color(0.75, 0.62, 0.45)], [1.02, Color.WHITE]]:
		var x: float = spot[0]
		var tint: Color = spot[1]
		for way: float in [-1.0, 1.0]:
			kit.sheet([4, 2, 1][d], [8, 4, 2][d], func(u: float, v: float) -> Vector3:
				return Vector3(x + (u - 0.5) * 0.14 * (1.0 - 0.12 * v), 2.32 - v * (0.41 if way < 0.0 else 0.34), -0.66 + way * (0.028 + 0.012 * sin(u * 9.0 + v * 5.0))),
				Atlas.goods(&"denim"), Transform3D.IDENTITY, tint, Vector3(0.0, 0.0, way))
	# Shirts hang at the back of the sides and beside whoever sells, so that one sees them.
	var wood: Rect2 = Atlas.goods(&"wood")
	for n: int in 6:
		var colour := Color.from_hsv(random.randf(), random.randf_range(0.3, 0.7), random.randf_range(0.45, 0.85))
		var edge: float = -1.0 if n < 3 else 1.0
		var back: bool = n % 3 == 2
		var at := Vector3(edge * 0.78, 0.0, 0.64) if back else Vector3(edge * 1.15, 0.0, 0.06 + 0.37 * (n % 3))
		_hanging_shirt(Transform3D(Basis(Vector3.UP, (0.0 if back else PI / 2.0) + random.randf_range(-0.12, 0.12)), at + Vector3.UP * 1.335), colour, random.randf() * TAU)
	# Two printed cloths hang open from the back rail.
	for n: int in 2:
		var x: float = [-0.46, 0.46][n] # clear of the face of whoever sells
		var cuts: Array = [[16, 14], [6, 5], [2, 2]][d]
		if n == 0 or d < 2:
			kit.sheet(cuts[0], cuts[1], func(u: float, v: float) -> Vector3:
				var fold: float = sin(u * 16.0 + n * 2.0) * 0.028 * (1.0 - v * 0.6)
				return Vector3(x + (u - 0.5) * 0.36 * lerpf(1.0, 0.86, v), 1.30 + 0.61 * v + 0.012 * sin(u * 9.0) * (1.0 - v), 0.655 + fold),
				Atlas.goods("kanga%d" % [n + 1]), Transform3D.IDENTITY, Color.WHITE, Vector3.FORWARD,
				func(u: float, v: float) -> Vector2: return Vector2(u, 1.0 - v))
	for edge: float in [-1.0, 1.0]:
		kit.stick(PackedVector3Array([Vector3(edge * 1.15, 1.912, -0.54), Vector3(edge * 1.15, 1.908, 0.0), Vector3(edge * 1.15, 1.912, 0.60)]), PackedFloat32Array([0.011, 0.011, 0.011]), wood, 5)
	kit.stick(PackedVector3Array([Vector3(-1.15, 1.912, 0.64), Vector3(0.0, 1.906, 0.64), Vector3(1.15, 1.912, 0.64)]), PackedFloat32Array([0.011, 0.011, 0.011]), wood, 5)
