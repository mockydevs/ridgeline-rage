class_name ParkGate
extends Node3D
## The way into the park as Kenya builds them: two stone pillars, a roof of makuti thatch over the road
## on timber posts, the ranger's office, an open barrier, the park's boards, and a stone wall that runs
## on as a wire fence. The node sits on the road and looks into the park (-Z); +Z is where one comes from.

const HEADROOM: float = 4.7 ## m, under the beams
const EAVE: float = 5.0
const RIDGE: float = 7.6
const PILLARS_AT: float = 6.0 ## m before the middle of the roof, where the wall runs too
const WALL: float = 25.0 ## m of stone to each side
const FENCE: float = 250.0 ## m of wire beyond the wall
const ROOM: float = 5.0 ## m from the middle of a road that wall and fence leave free
const WOOD := Color(0.36, 0.24, 0.15)
const PLASTER := Color(0.80, 0.70, 0.52)
const GREEN := Color(0.07, 0.25, 0.13)
const WHITE := Color(0.92, 0.91, 0.86)
const DARK := Color(0.07, 0.07, 0.07)
const STONES: Array[Color] = [Color(0.55, 0.47, 0.38), Color(0.62, 0.55, 0.45), Color(0.47, 0.41, 0.35), Color(0.58, 0.46, 0.36)]

var gap: float = 3.5 ## m from the road's middle to the nearest thing beside it
var _random := RandomNumberGenerator.new()
var _ground: Callable
var _keep_clear: Dictionary = {} ## the roads, from ParkMesh.sort_lines()
var _solid: StaticBody3D
var _fine := SurfaceTool.new() # seen near by
var _plain := SurfaceTool.new() # seen from anywhere
var _stones := SurfaceTool.new() # the wall, block by block
var _rough := SurfaceTool.new() # the wall from afar
var _thatch := SurfaceTool.new()


## at: on the road. heading: along it, into the park. half_road: half the road's width. ground (optional):
## func(x: float, z: float) -> float for the wall and fence; flat at `at` without it. keep_clear: other
## roads, as in RegionMap.roads(), where the wall and fence leave a way through.
func build(at: Vector3, heading: Vector3, half_road: float, ground: Callable = Callable(), keep_clear: Array = []) -> void:
	_random.seed = 1946
	_ground = ground
	_keep_clear = ParkMesh.sort_lines(keep_clear, ROOM)
	gap = maxf(half_road, 2.0) + 1.0
	transform = Transform3D(Basis.looking_at(Vector3(heading.x, 0.0, heading.z).normalized()), at)
	_solid = StaticBody3D.new()
	_solid.name = "Solid"
	add_child(_solid)
	for tool: SurfaceTool in [_fine, _plain, _stones, _rough, _thatch]:
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_pillars()
	_roof()
	_office()
	_barrier(half_road)
	_boards()
	_things()
	for side: float in [-1.0, 1.0]:
		_wall(side)
		_fence(side)
	var rough_material: ShaderMaterial = _weathered(0.3, 0.3)
	_show("Wood", _fine, _weathered(0.15, 0.3), 0.0, 400.0)
	_show("Walls", _plain, _weathered(0.25, 0.15), 0.0, 1500.0)
	_show("Stones", _stones, rough_material, 0.0, 160.0)
	_show("StonesFar", _rough, rough_material, 160.0, 900.0)
	var thatch := ShaderMaterial.new()
	thatch.shader = load("res://world/city/thatch.gdshader")
	_show("Thatch", _thatch, thatch, 0.0, 1500.0)


static func _weathered(streaks: float, grain: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = load("res://world/park/weathered.gdshader")
	material.set_shader_parameter(&"streaks", streaks)
	material.set_shader_parameter(&"grain", grain)
	return material


func _show(part: String, tool: SurfaceTool, material: Material, from: float, to: float) -> void:
	var shown := MeshInstance3D.new()
	shown.name = part
	shown.mesh = tool.commit()
	shown.material_override = material
	shown.visibility_range_begin = from
	shown.visibility_range_end = to
	add_child(shown)


## The ground under a place of the gate's own, as a height over the node.
func _low(x: float, z: float) -> float:
	if not _ground.is_valid():
		return 0.0
	var there: Vector3 = transform * Vector3(x, 0.0, z)
	return float(_ground.call(there.x, there.z)) - position.y


func _collide(at: Vector3, size: Vector3, turned: Basis = Basis.IDENTITY) -> void:
	var box := BoxShape3D.new()
	box.size = size
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.transform = Transform3D(turned, at)
	_solid.add_child(shape)


## Squared stones laid in courses over a block, mortar behind them.
func _masonry(tool: SurfaceTool, at: Vector3, size: Vector3, turned: Basis = Basis.IDENTITY) -> void:
	ParkMesh.box(tool, at, size - Vector3(0.07, 0.02, 0.07), Color(0.40, 0.36, 0.30), turned)
	var courses: int = maxi(roundi(size.y / 0.27), 1)
	var high: float = size.y / courses
	var along_x: bool = size.x >= size.z
	var long: float = size.x if along_x else size.z
	for course: int in courses:
		var from: float = -long * 0.5
		while from < long * 0.5 - 0.01:
			var wide: float = minf(_random.randf_range(0.32, 0.62), long * 0.5 - from)
			if long * 0.5 - from - wide < 0.2:
				wide = long * 0.5 - from
			var across: float = (size.z if along_x else size.x) + _random.randf_range(-0.01, 0.05)
			var middle := Vector3(from + wide * 0.5, (course + 0.5) * high - size.y * 0.5, 0.0)
			var block := Vector3(wide - 0.025, high - 0.025, across)
			if not along_x:
				middle = Vector3(0.0, middle.y, middle.x)
				block = Vector3(across, block.y, block.x)
			ParkMesh.box(tool, at + turned * middle, block, STONES[_random.randi() % STONES.size()], turned)
			from += wide


func _pillars() -> void:
	for side: float in [-1.0, 1.0]:
		var x: float = side * (gap + 0.95)
		var foot: float = minf(_low(x, PILLARS_AT), 0.0) - 0.3
		var high: float = 3.3 - foot
		_masonry(_plain, Vector3(x, foot + high * 0.5, PILLARS_AT), Vector3(1.2, high, 1.2))
		ParkMesh.box(_plain, Vector3(x, 3.38, PILLARS_AT), Vector3(1.45, 0.16, 1.45), Color(0.66, 0.63, 0.56))
		ParkMesh.post(_plain, Vector3(x, 3.46, PILLARS_AT), 0.35, 0.72, 0.05, 4, Color(0.60, 0.57, 0.50))
		_collide(Vector3(x, foot + high * 0.5, PILLARS_AT), Vector3(1.2, high, 1.2))


func _roof() -> void:
	var half: float = gap + 1.3
	var deep: float = 4.0
	for x: float in [-gap - 0.25, gap + 0.25]:
		for z: float in [-2.8, 2.8]:
			var foot: float = minf(_low(x, z), 0.0) - 0.2
			ParkMesh.post(_plain, Vector3(x, foot, z), EAVE - foot, 0.20, 0.16, 9, WOOD)
			ParkMesh.post(_plain, Vector3(x, foot, z), 0.55 - foot, 0.34, 0.30, 9, Color(0.50, 0.46, 0.40))
			# Braces up to the beams, along and across.
			ParkMesh.beam(_plain, Vector3(x, 3.6, z), Vector3(x - signf(x) * 1.1, HEADROOM + 0.1, z), 0.11, WOOD)
			ParkMesh.beam(_plain, Vector3(x, 3.6, z), Vector3(x, HEADROOM + 0.1, z - signf(z) * 1.2), 0.11, WOOD)
			_collide(Vector3(x, (foot + HEADROOM) * 0.5, z), Vector3(0.36, HEADROOM - foot, 0.36))
	for z: float in [-2.8, 2.8]:
		ParkMesh.beam(_plain, Vector3(-half + 0.2, HEADROOM + 0.11, z), Vector3(half - 0.2, HEADROOM + 0.11, z), 0.22, WOOD)
		_collide(Vector3(0.0, HEADROOM + 0.11, z), Vector3(half * 2.0 - 0.4, 0.22, 0.22))
	for x: float in [-gap - 0.25, 0.0, gap + 0.25]:
		ParkMesh.beam(_plain, Vector3(x, HEADROOM + 0.3, -deep + 0.3), Vector3(x, HEADROOM + 0.3, deep - 0.3), 0.18, WOOD)
		# A post up to the thatch, which is lower towards the hips.
		var under: float = lerpf(EAVE, RIDGE, clampf((half - absf(x)) / (deep * 0.8), 0.0, 1.0)) - 0.25
		ParkMesh.beam(_plain, Vector3(x, HEADROOM + 0.3, 0.0), Vector3(x, under, 0.0), 0.14, WOOD)
	_hip_roof(Vector3(0.0, 0.0, 0.0), half, deep, EAVE, RIDGE)
	# Rafters, seen from below.
	var n: float = -half + 0.7
	while n < half - 0.6:
		for way: float in [-1.0, 1.0]:
			var top: float = minf((half - absf(n)) / (deep * 0.8), 1.0)
			ParkMesh.beam(_fine, Vector3(n, EAVE - 0.03, way * (deep - 0.1)),
					Vector3(n, lerpf(EAVE, RIDGE, top) - 0.1, way * deep * (1.0 - top)), 0.08, WOOD.darkened(0.2))
		n += 0.7


## A roof of thatch with four slopes: eaves `half` by `deep` from the middle, at height `low`.
func _hip_roof(middle: Vector3, half: float, deep: float, low: float, high: float, turned: Basis = Basis.IDENTITY) -> void:
	var ridge: float = maxf(half - deep * 0.8, 0.0)
	var corner := func(x: float, z: float, y: float) -> Vector3: return middle + turned * Vector3(x, y, z)
	var slopes: Array = []
	for way: float in [-1.0, 1.0]:
		slopes.append([corner.call(-half * way, deep * way, low), corner.call(half * way, deep * way, low),
				corner.call(ridge * way, 0.0, high), corner.call(-ridge * way, 0.0, high), turned * Vector3(0.0, 1.0, way)])
		slopes.append([corner.call(half * way, deep * way, low), corner.call(half * way, -deep * way, low),
				corner.call(ridge * way, 0.0, high), corner.call(ridge * way, 0.0, high), turned * Vector3(way, 1.0, 0.0)])
	for slope: Array in slopes:
		var a: Vector3 = slope[0]
		var b: Vector3 = slope[1]
		var along: Vector3 = (b - a).normalized()
		var uv := func(point: Vector3) -> Vector2:
			var on: float = (point - a).dot(along)
			return Vector2(on, (point - a - along * on).length())
		var c: Vector3 = slope[2]
		var d: Vector3 = slope[3]
		ParkMesh.triangle(_thatch, a, b, c, slope[4], Color.WHITE, uv.call(a), uv.call(b), uv.call(c))
		ParkMesh.triangle(_thatch, a, c, d, slope[4], Color.WHITE, uv.call(a), uv.call(c), uv.call(d))
		# The thick edge of the eave, and straw that hangs ragged from it.
		var drop: Vector3 = Vector3.DOWN * 0.16
		ParkMesh.triangle(_thatch, a, b, b + drop, slope[4], Color.WHITE, Vector2(0, 0.4), Vector2(a.distance_to(b), 0.4), Vector2(a.distance_to(b), 0.2))
		ParkMesh.triangle(_thatch, a, b + drop, a + drop, slope[4], Color.WHITE, Vector2(0, 0.4), Vector2(a.distance_to(b), 0.2), Vector2(0, 0.2))
		var long: float = a.distance_to(b)
		var on: float = 0.0
		while on < long - 0.05:
			var wide: float = minf(_random.randf_range(0.10, 0.22), long - on)
			var tip: Vector3 = a + along * (on + wide * _random.randf()) + drop + Vector3.DOWN * _random.randf_range(0.03, 0.12)
			ParkMesh.triangle(_thatch, a + along * on + drop, a + along * (on + wide) + drop, tip, slope[4], Color.WHITE,
					Vector2(on, 0.2), Vector2(on + wide, 0.2), Vector2(on, 0.05))
			on += wide
	ParkMesh.beam(_plain, corner.call(-ridge - 0.2, 0.0, high + 0.02), corner.call(ridge + 0.2, 0.0, high + 0.02), 0.34, Color(0.30, 0.23, 0.15))


func _office() -> void:
	var deep: float = 3.6 # across the road
	var wide: float = 4.4 # along it
	var x: float = gap + 1.3 + deep * 0.5
	var z: float = 0.2
	var floor_at: float = maxf(_low(x, z), 0.0) + 0.3
	var foot: float = minf(_low(x, z), 0.0) - 0.4
	_masonry(_plain, Vector3(x, (foot + floor_at) * 0.5, z), Vector3(deep + 0.2, floor_at - foot, wide + 0.2))
	ParkMesh.box(_plain, Vector3(x, floor_at + 1.4, z), Vector3(deep, 2.8, wide), PLASTER)
	ParkMesh.box(_plain, Vector3(x, floor_at + 0.35, z), Vector3(deep + 0.02, 0.7, wide + 0.02), GREEN.lightened(0.08))
	_collide(Vector3(x, (foot + floor_at + 2.8) * 0.5, z), Vector3(deep + 0.2, floor_at + 2.8 - foot, wide + 0.2))
	var face: float = x - deep * 0.5
	# The window where papers are passed, with its frame, bars and counter; the door beside it.
	ParkMesh.box(_fine, Vector3(face - 0.01, floor_at + 1.55, z + 0.9), Vector3(0.04, 1.1, 1.5), Color(0.08, 0.11, 0.13))
	for off: float in [-0.75, -0.25, 0.25, 0.75]:
		ParkMesh.box(_fine, Vector3(face - 0.05, floor_at + 1.55, z + 0.9 + off), Vector3(0.05, 1.18, 0.07), WHITE)
	for up: float in [0.98, 1.55, 2.13]:
		ParkMesh.box(_fine, Vector3(face - 0.05, floor_at + up, z + 0.9), Vector3(0.06, 0.07, 1.58), WHITE)
	ParkMesh.box(_fine, Vector3(face - 0.14, floor_at + 0.93, z + 0.9), Vector3(0.3, 0.07, 1.7), WOOD)
	ParkMesh.box(_fine, Vector3(face - 0.02, floor_at + 1.05, z - 1.1), Vector3(0.05, 2.1, 1.0), GREEN)
	ParkMesh.box(_fine, Vector3(face - 0.06, floor_at + 1.0, z - 0.75), Vector3(0.05, 0.05, 0.12), Color(0.7, 0.68, 0.6))
	# A window in the side that looks down the road.
	ParkMesh.box(_fine, Vector3(x, floor_at + 1.6, z + wide * 0.5 + 0.02), Vector3(1.2, 0.9, 0.04), Color(0.08, 0.11, 0.13))
	for off: float in [-0.62, 0.0, 0.62]:
		ParkMesh.box(_fine, Vector3(x + off, floor_at + 1.6, z + wide * 0.5 + 0.05), Vector3(0.07, 0.98, 0.05), WHITE)
	for up: float in [1.14, 2.06]:
		ParkMesh.box(_fine, Vector3(x, floor_at + up, z + wide * 0.5 + 0.05), Vector3(1.3, 0.07, 0.06), WHITE)
	_hip_roof(Vector3(x, 0.0, z), wide * 0.5 + 0.7, deep * 0.5 + 0.7, floor_at + 2.85, floor_at + 4.5, Basis(Vector3.UP, PI * 0.5))
	# The bench, under the window.
	var seat: float = face - 0.55
	for n: int in 3:
		ParkMesh.box(_fine, Vector3(seat - 0.15 + n * 0.14, floor_at + 0.18, z + 0.9), Vector3(0.12, 0.05, 1.8), WOOD.lightened(0.15))
	for up: float in [0.42, 0.58]:
		ParkMesh.box(_fine, Vector3(seat + 0.28, floor_at + up, z + 0.9), Vector3(0.05, 0.12, 1.8), WOOD.lightened(0.15))
	for along: float in [-0.8, 0.8]:
		for across: float in [-0.14, 0.26]:
			ParkMesh.box(_fine, Vector3(seat + across, floor_at - 0.08, z + 0.9 + along), Vector3(0.07, 0.52 if across < 0.0 else 1.45, 0.07), WOOD)
	ParkMesh.box(_fine, Vector3(face - 0.55, floor_at - 0.33, z), Vector3(1.1, 0.1, wide), Color(0.55, 0.52, 0.46))


## Standing open: the arm points at the sky, away over the verge.
func _barrier(half_road: float) -> void:
	var x: float = gap - 0.2
	var z: float = 4.6
	var foot: float = _low(x, z)
	ParkMesh.box(_plain, Vector3(x, foot + 0.55, z), Vector3(0.26, 1.3, 0.3), Color(0.75, 0.73, 0.68))
	_collide(Vector3(x, foot + 0.55, z), Vector3(0.26, 1.3, 0.3))
	var pivot := Vector3(x, foot + 1.1, z + 0.22)
	var way := Vector3(sin(0.16), cos(0.16), 0.0)
	var long: float = half_road * 2.0 + 0.6
	var parts: int = maxi(roundi(long / 0.6), 1)
	for n: int in parts:
		ParkMesh.beam(_plain, pivot + way * (long * n / parts), pivot + way * (long * (n + 1) / parts), 0.11,
				Color(0.80, 0.08, 0.05) if n % 2 == 0 else WHITE)
	ParkMesh.beam(_plain, pivot, pivot - way * 0.7, 0.09, DARK)
	ParkMesh.box(_plain, pivot - way * 0.75, Vector3(0.3, 0.45, 0.14), DARK)


## What stands about where rangers spend their days: the water tank behind the office, chairs in its
## shade, a bench for visitors across the road, a handcart, a sign to the tracks and a milepost.
func _things() -> void:
	var items: Array[Dictionary] = []
	for thing: Array in [[&"water_tank", gap + 7.0, -0.6, 0.4], [&"plastic_chair", gap + 2.0, -3.3, -1.1],
			[&"plastic_chair", gap + 3.1, -3.5, -0.3], [&"handcart", gap + 6.4, -4.6, 2.5], [&"tyre_stack", gap + 4.9, -4.0, 0.0],
			[&"bench", -gap - 2.4, -4.2, PI * 0.5], [&"roadbook_sign", -gap - 0.8, -10.0, 0.0], [&"milepost", gap + 0.7, 16.0, 0.0]]:
		var foot := Vector3(thing[1], _low(thing[1], thing[2]) - 0.02, thing[2])
		items.append({&"kind": thing[0], &"transform": Transform3D(Basis(Vector3.UP, thing[3]), foot)})
	var tank: Vector3 = items[0][&"transform"].origin
	_collide(tank + Vector3(0.0, 1.1, 0.0), Vector3(1.9, 2.2, 1.9))
	var things := RoadsideDetail.new()
	things.name = "Things"
	add_child(things)
	things.build_props(items)


func _boards() -> void:
	_name_board(Vector3(-gap - 4.3, 0.0, PILLARS_AT + 0.95))
	_rules_board(Vector3(gap + 3.0, 0.0, PILLARS_AT + 0.95))


func _board(middle: Vector3, size: Vector2, face: Color, rim: Color) -> void:
	ParkMesh.box(_plain, middle, Vector3(size.x + 0.14, size.y + 0.14, 0.08), rim)
	ParkMesh.box(_plain, middle + Vector3.BACK * 0.035, Vector3(size.x, size.y, 0.03), face)
	var foot: float = minf(_low(middle.x, middle.z), 0.0) - 0.3
	for side: float in [-0.4, 0.4]:
		var high: float = middle.y + size.y * 0.5 - foot
		ParkMesh.box(_plain, Vector3(middle.x + side * size.x, foot + high * 0.5, middle.z - 0.11), Vector3(0.14, high, 0.14), WOOD)
	_collide(Vector3(middle.x, (foot + middle.y + size.y * 0.5) * 0.5, middle.z), Vector3(size.x + 0.14, middle.y + size.y * 0.5 - foot, 0.22))


func _words(text: String, at: Vector3, high: float, colour: Color, wide: float = 0.0) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 96
	label.outline_size = 0
	label.pixel_size = high / 96.0
	label.modulate = colour
	label.double_sided = false
	label.shaded = true
	label.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
	label.position = at
	label.visibility_range_end = 250.0
	if wide > 0.0:
		# Narrow letters where the line would run off the board.
		var drawn: float = ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 96).x * label.pixel_size
		label.scale.x = minf(wide / drawn, 1.0)
	add_child(label)


func _name_board(at: Vector3) -> void:
	var middle: Vector3 = at + Vector3.UP * 2.1
	_board(middle, Vector2(5.0, 2.0), GREEN, WHITE)
	var front: Vector3 = middle + Vector3.BACK * 0.07
	_words("NAIROBI NATIONAL PARK", front + Vector3.UP * 0.36, 0.55, WHITE, 4.6)
	ParkMesh.box(_fine, front + Vector3.DOWN * 0.08, Vector3(4.3, 0.035, 0.02), WHITE)
	_words("Stay in your vehicle", front + Vector3.DOWN * 0.52, 0.40, WHITE, 4.4)


## A round sign: a red ring about white.
func _ring(middle: Vector3, radius: float) -> void:
	for n: int in 24:
		var a := Vector3(cos(TAU * n / 24.0), sin(TAU * n / 24.0), 0.0)
		var b := Vector3(cos(TAU * (n + 1) / 24.0), sin(TAU * (n + 1) / 24.0), 0.0)
		ParkMesh.triangle(_fine, middle, middle + a * radius * 0.78, middle + b * radius * 0.78, Vector3.BACK, WHITE)
		ParkMesh.quad(_fine, middle + a * radius * 0.78, middle + a * radius, middle + b * radius, middle + b * radius * 0.78, Vector3.BACK, Color(0.75, 0.06, 0.04))


func _rules_board(at: Vector3) -> void:
	var middle: Vector3 = at + Vector3.UP * 1.9
	_board(middle, Vector2(3.0, 2.3), GREEN, WHITE)
	var front: Vector3 = middle + Vector3.BACK * 0.07
	_words("PARK RULES", front + Vector3.UP * 0.86, 0.27, WHITE)
	# Speed 20.
	var speed: Vector3 = front + Vector3(-0.72, 0.18, 0.0)
	_ring(speed, 0.44)
	_words("20", speed + Vector3.BACK * 0.01, 0.42, DARK)
	_words("km/h", front + Vector3(-0.72, -0.44, 0.0), 0.24, WHITE)
	# No driving off the tracks: a car beside its two ruts, struck through.
	var off: Vector3 = front + Vector3(0.62, 0.18, 0.0)
	_ring(off, 0.44)
	var on: Vector3 = off + Vector3.BACK * 0.008
	ParkMesh.box(_fine, on + Vector3(0.04, -0.01, 0.0), Vector3(0.40, 0.12, 0.006), DARK)
	ParkMesh.box(_fine, on + Vector3(0.01, 0.09, 0.0), Vector3(0.24, 0.10, 0.006), DARK)
	for x: float in [-0.09, 0.16]:
		ParkMesh.post(_fine, on + Vector3(x, -0.11, 0.0), 0.08, 0.05, 0.05, 8, DARK)
	for n: int in 5:
		ParkMesh.box(_fine, on + Vector3(-0.24 + n * 0.12, -0.18, 0.0), Vector3(0.07, 0.025, 0.006), Color(0.45, 0.28, 0.12))
	ParkMesh.beam(_fine, off + Vector3(-0.27, 0.27, 0.025), off + Vector3(0.27, -0.27, 0.025), 0.06, Color(0.75, 0.06, 0.04))
	_words("Keep to the tracks", front + Vector3(0.62, -0.44, 0.0), 0.20, WHITE, 1.35)
	_words("Do not feed the animals\nNo hooting    Gates close 6 pm", front + Vector3(0.0, -0.84, 0.0), 0.19, WHITE, 2.8)


func _through(x: float, z: float) -> bool:
	var there: Vector3 = transform * Vector3(x, 0.0, z)
	return ParkMesh.is_near(Vector2(there.x, there.z), _keep_clear, ROOM)


func _wall(side: float) -> void:
	var from: float = gap + 1.55
	var pieces: int = 10
	var long: float = WALL / pieces
	for n: int in pieces:
		var x: float = side * (from + (n + 0.5) * long)
		if _through(x, PILLARS_AT):
			continue
		var left: float = _low(x - long * 0.5, PILLARS_AT)
		var right: float = _low(x + long * 0.5, PILLARS_AT)
		var turned := Basis(Vector3.BACK, atan2(right - left, long))
		var at := Vector3(x, (left + right) * 0.5 + 0.5, PILLARS_AT)
		var size := Vector3(long + 0.04, 1.5, 0.45)
		_masonry(_stones, at, size, turned)
		ParkMesh.box(_stones, at + Vector3.UP * 0.8, Vector3(long + 0.04, 0.12, 0.56), Color(0.62, 0.58, 0.50), turned)
		ParkMesh.box(_rough, at, size, STONES[0], turned)
		ParkMesh.box(_rough, at + Vector3.UP * 0.8, Vector3(long + 0.04, 0.12, 0.56), Color(0.62, 0.58, 0.50), turned)
		_collide(at + Vector3.UP * 0.05, Vector3(size.x, 1.6, 0.5), turned)


func _fence(side: float) -> void:
	var from: float = gap + 1.55 + WALL
	var panel: float = 3.0
	var panels: int = roundi(FENCE / panel)
	for n: int in panels + 1:
		var x: float = side * (from + n * panel)
		var y: float = _low(x, PILLARS_AT)
		if not _through(x, PILLARS_AT):
			ParkMesh.post(_plain, Vector3(x, y - 0.3, PILLARS_AT), 2.6, 0.07, 0.06, 5, WOOD.lerp(Color(0.5, 0.48, 0.44), 0.4))
		if n == panels:
			break
		var next: float = x + side * panel
		if _through((x + next) * 0.5, PILLARS_AT) or _through(x, PILLARS_AT) or _through(next, PILLARS_AT):
			continue
		var a := Vector3(x, y, PILLARS_AT)
		var b := Vector3(next, _low(next, PILLARS_AT), PILLARS_AT)
		for high: float in [0.35, 0.75, 1.15, 1.6, 2.1]:
			# A wire is one flat ribbon on each side: cheap, and there from both.
			var up := Vector3.UP * 0.012
			for out: Vector3 in [Vector3.BACK, Vector3.FORWARD]:
				ParkMesh.quad(_fine, a + Vector3.UP * high - up, b + Vector3.UP * high - up, b + Vector3.UP * high + up, a + Vector3.UP * high + up, out, Color(0.42, 0.42, 0.40))
		var along: Vector3 = b - a
		var turned := Basis(Vector3.BACK, atan(along.y / along.x))
		_collide((a + b) * 0.5 + Vector3.UP * 1.1, Vector3(along.length(), 2.2, 0.1), turned)
