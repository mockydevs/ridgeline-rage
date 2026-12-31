class_name CityLandmarks
extends Node3D
## The buildings by which people know a city, each modelled after the real one on its real outline and at its real height.
## city.json lists them under "modelled": {"as": which of the models below, "at": a place inside the outline, ...}.
## They carry no names and no signs.

const DARK := Color(0.030, 0.038, 0.045)
const BLUE := Color(0.020, 0.095, 0.190)
const MODELS: Dictionary[String, String] = {
	"grey_tower": "_grey_tower", "blue_twins": "_blue_twins", "cream_twins": "_cream_twins", "ochre_tower": "_ochre_tower",
	"cross_church": "_cross_church", "bell_slabs": "_bell_slabs", "bell_tower": "_bell_tower", "blue_crown": "_blue_crown", "columns": "_columns",
	"mosque": "_mosque", "round_tower": "_round_tower", "assembly": "_assembly", "clock_tower": "_clock_tower",
	"bronze_tower": "_bronze_tower", "tan_tower": "_tan_tower",
	"stone_gables": "_stone_gables", "platform_roof": "_platform_roof", "town_hall": "_town_hall",
	"cone_minaret": "_cone_minaret", "blue_belts": "_blue_belts", "ribbed_domes": "_ribbed_domes",
}

const OPEN: Array[String] = ["platform_roof"] ## one can walk in under these

static var _glass: ShaderMaterial
static var _lit: float = 0.0


static func light(part: float) -> void:
	_lit = part
	if _glass != null:
		_glass.set_shader_parameter(&"evening", part)


## The windows of all landmarks, lit in the evening.
static func glass() -> ShaderMaterial:
	if _glass == null:
		_glass = ShaderMaterial.new()
		_glass.shader = preload("res://world/city/landmark_glass.gdshader")
		light(_lit)
	return _glass


## some: Dictionary of building number -> its entry in city.json.
func build(map: CityMap, some: Dictionary) -> void:
	name = "Landmarks"
	glass()
	var stuff := StandardMaterial3D.new()
	stuff.vertex_color_use_as_albedo = true
	stuff.vertex_color_is_srgb = true
	stuff.roughness = 0.86
	var work: Array[Callable] = []
	for index: int in some:
		work.append(_draw.bind(map, index, some[index]))
	for made: Array in Workers.together(work):
		var parts: LandmarkParts = made[0]
		var mesh: ArrayMesh = parts.stone.commit()
		mesh.surface_set_material(0, stuff)
		var walls: int = mesh.get_surface_count()
		parts.glass.commit(mesh)
		if mesh.get_surface_count() > walls:
			mesh.surface_set_material(walls, _glass)
		var shown := MeshInstance3D.new()
		shown.name = String(made[2]).to_pascal_case()
		shown.mesh = mesh
		shown.position = made[1]
		add_child(shown)
		if made[2] == "clock_tower":
			_clocks(shown, made[3])
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var faces := ConcavePolygonShape3D.new()
		faces.backface_collision = true
		faces.set_faces(parts.faces)
		shape.shape = faces
		body.add_child(shape)
		shown.add_child(body)


## On another thread: [its parts, where, which model, its outline round its middle].
static func _draw(map: CityMap, index: int, entry: Dictionary) -> Array:
	var building: Dictionary = map.buildings()[index]
	var ring := PackedVector2Array()
	var middle := Vector2.ZERO
	var low: float = INF
	var high: float = -INF
	for corner: Array in building["shape"]:
		var at := Vector2(corner[0], corner[1])
		ring.append(at)
		middle += at / (building["shape"] as Array).size()
		low = minf(low, map.ground_at(at))
		high = maxf(high, map.ground_at(at))
	var front: int = map.front_of(index)
	var foot: float = clampf(map.ground_at((ring[front] + ring[(front + 1) % ring.size()]) * 0.5), low, high) + CityMap.KERB
	for n: int in ring.size():
		ring[n] -= middle
	ring = LandmarkParts.turned_right(ring)
	var parts := LandmarkParts.new()
	var tall: float = CityTowers.height_of(building)
	entry = entry.duplicate()
	if not entry.has("front"):
		var street: Vector2 = Vector2.ZERO
		for hand: int in 2:
			var corner: Array = building["shape"][(front + hand) % ring.size()]
			street += Vector2(corner[0], corner[1]) * 0.5
		street -= middle
		entry["front"] = [street.x, street.y]
	if OPEN.has(entry["as"]):
		entry["ground"] = func(at: Vector2) -> float: return map.ground_at(at + middle) - foot
	else:
		parts.wall(ring, low - foot - 0.5, 0.0, Color(0.55, 0.53, 0.49))
		parts.solid(ring, low - foot - 0.5, minf(tall, 24.0))
	Callable(CityLandmarks, MODELS[entry["as"]]).call(parts, ring, tall, entry, middle)
	return [parts, Vector3(middle.x, foot, middle.y), entry["as"], ring]


static func _along(ring: PackedVector2Array) -> Vector2:
	var best := Vector2.RIGHT * 0.1
	for i: int in ring.size():
		var edge: Vector2 = ring[(i + 1) % ring.size()] - ring[i]
		if edge.length() > best.length():
			best = edge
	return best.normalized()


## A shaft of pale concrete ribs, two collars that stand out near the top, and a crown of points.
static func _grey_tower(parts: LandmarkParts, ring: PackedVector2Array, tall: float, _entry: Dictionary, _at: Vector2) -> void:
	var pale := Color(0.66, 0.67, 0.66)
	var shaft: float = tall * 0.835
	parts.panes(ring, 0.0, shaft, 3.7, 1.7, DARK)
	parts.fins(ring, 0.0, shaft, 3.5, 1.55, 0.95, pale)
	parts.bands(ring, 6.0, shaft, 3.7, 0.55, 0.25, pale.darkened(0.2))
	parts.slab(LandmarkParts.grown(ring, 1.5), 4.2, 5.6, pale)
	var collar: PackedVector2Array = LandmarkParts.grown(ring, 1.9)
	parts.slab(collar, shaft, shaft + 2.6, pale)
	parts.panes(ring, shaft + 2.6, shaft + 6.4, 3.8, 1.7, DARK)
	parts.fins(ring, shaft + 2.6, shaft + 6.4, 3.5, 1.3, 1.5, pale)
	parts.slab(collar, shaft + 6.4, shaft + 9.0, pale)
	var inner: PackedVector2Array = LandmarkParts.scaled(ring, 0.8)
	parts.panes(inner, shaft + 9.0, tall - 6.5, 3.6, 1.7, DARK)
	parts.fins(inner, shaft + 9.0, tall - 6.5, 3.0, 0.9, 0.7, pale)
	parts.slab(LandmarkParts.scaled(ring, 0.86), tall - 6.5, tall - 4.6, pale)
	var top: PackedVector2Array = LandmarkParts.scaled(ring, 0.78)
	for i: int in top.size():
		var next: Vector2 = top[(i + 1) % top.size()]
		for n: int in maxi(int(top[i].distance_to(next) / 3.4), 1):
			ParkMesh.post(parts.stone, LandmarkParts.up(top[i].lerp(next, n / maxf(int(top[i].distance_to(next) / 3.4), 1.0)), tall - 4.6), 4.6, 0.55, 0.06, 4, Color(0.70, 0.62, 0.40))


## Two shafts of blue glass behind silver sunshades, joined by a lower one; their corners run out into points with gold lattice between.
static func _blue_twins(parts: LandmarkParts, ring: PackedVector2Array, tall: float, _entry: Dictionary, _at: Vector2) -> void:
	var u: Vector2 = _along(ring)
	var silver := Color(0.78, 0.81, 0.83)
	var steel := Color(0.20, 0.34, 0.47)
	var gold := Color(0.74, 0.60, 0.24)
	var body: float = tall * 0.83
	parts.panes(ring, 0.0, 9.0, 4.5, 2.4, DARK)
	parts.fins(ring, 0.0, 9.0, 5.0, 0.8, 0.5, silver)
	parts.slab(LandmarkParts.grown(ring, 0.7), 9.0, 10.2, silver)
	var link: PackedVector2Array = LandmarkParts.block(Vector2.ZERO, u, 4.6, 13.5)
	parts.panes(link, 10.2, body + 2.0, 3.8, 1.5, BLUE, [0, 2])
	parts.fins(link, 10.2, body + 4.0, 3.0, 0.3, 0.4, steel, [0, 2])
	parts.roof(link, body + 2.0, steel)
	for hand: float in [1.0, -1.0]:
		var shaft: PackedVector2Array = LandmarkParts.block(u * 12.0 * hand, u, 7.8, 17.5)
		parts.panes(shaft, 10.2, body, 3.8, 1.55, BLUE)
		parts.bands(shaft, 11.4, body, 3.8, 0.42, 0.85, silver)
		parts.roof(shaft, body, steel)
		for i: int in 4:
			var a: Vector2 = shaft[i]
			var b: Vector2 = shaft[(i + 1) % 4]
			var way: Vector2 = (b - a).normalized()
			var out: Vector2 = LandmarkParts.out_of(shaft, i)
			for end: Array in [[a, way], [b, -way]]:
				var corner: Vector2 = end[0]
				var inward: Vector2 = end[1]
				parts.fin(corner + inward * 0.7, way, out, 10.2, body, 1.4, 1.0, steel)
				# The blade: upright at the corner, slanting down towards the middle of the side.
				var wide: float = a.distance_to(b) * 0.5
				var peak: Vector3 = LandmarkParts.up(corner + out * 0.9, tall)
				for push: float in [0.9, 0.2]:
					ParkMesh.quad(parts.stone, LandmarkParts.up(corner + out * push, body), LandmarkParts.up(corner + inward * wide + out * push, body),
							LandmarkParts.up(corner + inward * wide + out * push, body + 2.2), LandmarkParts.up(corner + inward * 1.6 + out * push, body + (tall - body) * 0.62), LandmarkParts.up(out * (1.0 if push > 0.5 else -1.0), 0.0), steel)
				ParkMesh.triangle(parts.stone, LandmarkParts.up(corner + out * 0.9, body), LandmarkParts.up(corner + inward * 1.6 + out * 0.9, body + (tall - body) * 0.62), peak, LandmarkParts.up(out, 0.0), silver)
				ParkMesh.triangle(parts.stone, LandmarkParts.up(corner + out * 0.2, body), LandmarkParts.up(corner + inward * 1.6 + out * 0.2, body + (tall - body) * 0.62), LandmarkParts.up(corner + out * 0.2, tall), LandmarkParts.up(-out, 0.0), silver)
			# The lattice stands a little behind the blades.
			var long: float = a.distance_to(b)
			for n: int in int(long / 1.7):
				var x: float = (n + 0.5) * 1.7
				ParkMesh.beam(parts.stone, LandmarkParts.up(a + way * x - out * 0.6, body), LandmarkParts.up(a + way * x - out * 0.6, body + (tall - body) * 0.72), 0.22, gold)
			for n: int in 7:
				var y: float = body + 1.0 + n * 1.8
				ParkMesh.beam(parts.stone, LandmarkParts.up(a - out * 0.6, y), LandmarkParts.up(b - out * 0.6, y), 0.22, gold)


## Two cream towers with blank sides on a broad base with deep balconies; a mast on the taller one.
static func _cream_twins(parts: LandmarkParts, ring: PackedVector2Array, tall: float, entry: Dictionary, at: Vector2) -> void:
	var cream := Color(0.76, 0.71, 0.60)
	var brown := Color(0.60, 0.56, 0.50)
	var base: float = 25.2
	parts.panes(ring, 0.0, base, 3.6, 1.6, DARK)
	parts.bands(ring, 3.9, base, 3.6, 1.25, 1.3, brown)
	parts.slab(LandmarkParts.grown(ring, 1.4), base - 0.4, base + 2.4, brown.lightened(0.12))
	var u: Vector2 = Vector2(entry["way"][0], entry["way"][1]).normalized()
	var v := Vector2(-u.y, u.x)
	var heart: Vector2 = Vector2(entry["towers"][0], entry["towers"][1]) - at
	for one: Array in [[-1.0, tall * 0.70], [1.0, tall * 0.765]]:
		var hand: float = one[0]
		var top: float = one[1]
		var shaft: PackedVector2Array = LandmarkParts.block(heart + u * 12.2 * hand + v * 5.0 * hand, u, 11.4, 14.0)
		parts.panes(shaft, base + 2.4, top - 3.0, 3.4, 1.4, DARK, [0, 2])
		parts.fins(shaft, base + 2.4, top - 3.0, 1.45, 0.42, 0.6, cream.lightened(0.06), [0, 2])
		parts.bands(shaft, base + 2.4, top - 3.0, 3.4, 0.5, 0.12, cream.darkened(0.35), [0, 2])
		parts.wall(shaft, base + 2.4, top, cream, [1, 3])
		parts.wall(shaft, top - 3.0, top, cream, [0, 2])
		for i: int in [0, 2]:
			for end: float in [0.0, 1.0]:
				var corner: Vector2 = shaft[i].lerp(shaft[i + 1], end)
				var way: Vector2 = (shaft[i + 1] - shaft[i]).normalized()
				parts.fin(corner + way * (1.1 if end == 0.0 else -1.1), way, LandmarkParts.out_of(shaft, i), base + 2.4, top, 2.2, 0.9, cream)
		parts.roof(shaft, top, cream.darkened(0.2))
	var mast: Vector2 = heart + u * 12.2 + v * 5.0
	var from: float = tall * 0.765
	parts.slab(LandmarkParts.block(mast, u, 5.0, 5.0), from, from + 3.5, cream)
	for hand: Vector2 in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
		ParkMesh.beam(parts.stone, LandmarkParts.up(mast + (u * hand.x + v * hand.y) * 1.5, from + 3.5), LandmarkParts.up(mast + (u * hand.x + v * hand.y) * 0.4, tall), 0.22, Color(0.66, 0.66, 0.66))
	for n: int in 9:
		var y: float = lerpf(from + 5.0, tall - 1.5, n / 8.0)
		var reach: float = lerpf(1.4, 0.4, n / 8.0)
		parts.wall(LandmarkParts.block(mast, u, reach, reach), y, y + 0.25, Color(0.66, 0.66, 0.66))
		var side: Vector2 = Vector2.from_angle(n * 2.4)
		ParkMesh.box(parts.stone, LandmarkParts.up(mast + side * (reach + 0.5), y + 0.8), Vector3(0.7, 1.7, 0.7), Color(0.84, 0.84, 0.82))


## Three shafts in one, all of close ochre ribs.
static func _ochre_tower(parts: LandmarkParts, ring: PackedVector2Array, tall: float, _entry: Dictionary, _at: Vector2) -> void:
	var ochre := Color(0.70, 0.57, 0.38)
	parts.panes(ring, 0.0, tall - 2.4, 3.1, 1.45, DARK)
	parts.fins(ring, 0.0, tall - 2.4, 1.5, 0.62, 0.65, ochre)
	parts.bands(ring, 4.2, tall - 2.4, 3.1, 0.95, 0.22, ochre.darkened(0.16))
	parts.slab(LandmarkParts.grown(ring, 0.7), tall - 2.4, tall, ochre)
	parts.slab(LandmarkParts.grown(ring, 1.8), 3.6, 4.2, ochre.darkened(0.1))
	parts.slab(LandmarkParts.block(Vector2.ZERO, _along(ring), 7.0, 5.0), tall, tall + 4.5, ochre.darkened(0.08))


## Two gabled halls that cross, tall windows between their piers; the bell tower stands by itself, two slabs with ribs between.
static func _cross_church(parts: LandmarkParts, _ring: PackedVector2Array, tall: float, entry: Dictionary, at: Vector2) -> void:
	var look: Dictionary = {"wall": Color(0.70, 0.67, 0.58), "roof": Color(0.56, 0.56, 0.48), "rib": Color(0.58, 0.44, 0.24), "glass": DARK}
	for one: Dictionary in entry["halls"]:
		var half: float = one["wide"]
		parts.hall(Vector2(one["at"][0], one["at"][1]) - at, Vector2(one["way"][0], one["way"][1]), one["long"], half, tall * 0.66, tall, look)


## The bell tower of the church: two slabs side by side with upright ribs between them, and a lid.
static func _bell_slabs(parts: LandmarkParts, ring: PackedVector2Array, tall: float, _entry: Dictionary, _at: Vector2) -> void:
	var wall := Color(0.70, 0.67, 0.58)
	var u: Vector2 = _along(ring)
	var v := Vector2(-u.y, u.x)
	for hand: float in [1.0, -1.0]:
		parts.slab(LandmarkParts.block(u * 2.4 * hand, v, 2.2, 0.85), 0.0, tall - 1.0, wall)
	parts.wall(LandmarkParts.block(Vector2.ZERO, u, 1.6, 1.5), 0.0, tall - 1.8, wall.darkened(0.5), [0, 2])
	for end: float in [1.0, -1.0]:
		for x: float in [-1.0, -0.33, 0.33, 1.0]:
			parts.fin(v * 1.5 * end + u * x, u, v * end, 0.0, tall - 3.5, 0.3, 0.45, Color(0.58, 0.44, 0.24))
	parts.slab(LandmarkParts.block(Vector2.ZERO, u, 3.7, 2.6), tall - 1.0, tall, wall)


## Ribs that sweep outwards at the foot like the legs of a pair of flared trousers.
static func _bell_tower(parts: LandmarkParts, ring: PackedVector2Array, tall: float, _entry: Dictionary, _at: Vector2) -> void:
	var sand := Color(0.68, 0.62, 0.53)
	var storey: float = 3.32
	var many: int = int((tall - 4.0) / storey)
	var rings: Array[PackedVector2Array] = []
	for n: int in many + 1:
		var flare: float = pow(clampf(1.0 - n * storey / 34.0, 0.0, 1.0), 2.2)
		rings.append(LandmarkParts.scaled(ring, 0.74 + 0.24 * flare))
	for n: int in many:
		var low: PackedVector2Array = rings[n]
		var top: PackedVector2Array = rings[n + 1]
		var y: float = n * storey
		for i: int in ring.size():
			var next: int = (i + 1) % ring.size()
			var out: Vector2 = LandmarkParts.out_of(ring, i)
			var along: Vector2 = (ring[next] - ring[i]).normalized()
			var long: float = ring[i].distance_to(ring[next])
			var bays: int = maxi(roundi(long / 3.0), 1)
			parts.pane([LandmarkParts.up(low[i], y), LandmarkParts.up(low[next], y), LandmarkParts.up(top[next], y + storey), LandmarkParts.up(top[i], y + storey)], LandmarkParts.up(out, 0.0),
					[Vector2(i * 31, n), Vector2(i * 31 + bays * 2, n), Vector2(i * 31 + bays * 2, n + 1), Vector2(i * 31, n + 1)], DARK)
			for k: int in bays + 1:
				var a: Vector2 = low[i].lerp(low[next], k / float(bays))
				var b: Vector2 = top[i].lerp(top[next], k / float(bays))
				var side: Vector2 = along * 0.42
				ParkMesh.quad(parts.stone, LandmarkParts.up(a - side + out, y), LandmarkParts.up(a + side + out, y), LandmarkParts.up(b + side + out, y + storey), LandmarkParts.up(b - side + out, y + storey), LandmarkParts.up(out, 0.0), sand)
				for hand: float in [1.0, -1.0]:
					ParkMesh.quad(parts.stone, LandmarkParts.up(a + side * hand, y), LandmarkParts.up(a + side * hand + out, y), LandmarkParts.up(b + side * hand + out, y + storey), LandmarkParts.up(b + side * hand, y + storey), LandmarkParts.up(along * hand, 0.0), sand.darkened(0.12))
		parts.bands(low, y, y + 0.1, 0.1, 0.9, 0.45, sand.darkened(0.12))
	var head: PackedVector2Array = LandmarkParts.scaled(ring, 0.78)
	parts.slab(head, many * storey, tall, sand)
	parts.slab(LandmarkParts.scaled(ring, 0.4), tall, tall + 4.0, sand.darkened(0.1))


## Curved walls of blue glass; a smaller drum on top, and tall blades standing up round it.
static func _blue_crown(parts: LandmarkParts, ring: PackedVector2Array, tall: float, _entry: Dictionary, _at: Vector2) -> void:
	var body: float = tall * 0.83
	var steel := Color(0.50, 0.58, 0.65)
	parts.panes(ring, 0.0, body, 3.8, 1.5, BLUE)
	parts.bands(ring, 7.6, body, 3.8, 0.16, 0.08, steel.darkened(0.3))
	parts.slab(LandmarkParts.grown(ring, 1.6), 6.6, 7.4, steel)
	parts.slab(LandmarkParts.grown(ring, 0.25), body, body + 0.9, steel)
	var drum: PackedVector2Array = LandmarkParts.scaled(ring, 0.7)
	parts.panes(drum, body + 0.9, body + 8.0, 3.5, 1.5, BLUE)
	parts.slab(drum, body + 8.0, body + 8.8, steel)
	var u: Vector2 = _along(ring)
	var length: float = 0.0
	var corners := PackedVector2Array()
	for way: Vector2 in [Vector2(1, 0.75), Vector2(1, -0.75), Vector2(-1, 0.75), Vector2(-1, -0.75), Vector2(0, 1), Vector2(0, -1)]:
		var towards: Vector2 = way.rotated(u.angle()).normalized()
		length = -INF
		var best := Vector2.ZERO
		for at: Vector2 in ring:
			if at.dot(towards) > length:
				length = at.dot(towards)
				best = at
		corners.append(best)
	for at: Vector2 in corners:
		var out: Vector2 = at.normalized()
		var side := Vector2(-out.y, out.x)
		parts.fin(at - out * 0.4, side, out, 7.4, body, 1.1, 0.9, steel)
		var foot: Vector2 = at - out * 0.4
		for face: float in [1.0, -1.0]:
			ParkMesh.quad(parts.stone, LandmarkParts.up(foot + side * 1.6 + out * 0.45 * (1.0 + face), body - 4.0), LandmarkParts.up(foot - side * 1.6 + out * 0.45 * (1.0 + face), body - 4.0),
					LandmarkParts.up(foot - side * 0.2 + out * 0.45, tall), LandmarkParts.up(foot + side * 0.2 + out * 0.45, tall), LandmarkParts.up(out * face, 0.1), steel)
			ParkMesh.triangle(parts.stone, LandmarkParts.up(foot + side * 1.6 * face, body - 4.0), LandmarkParts.up(foot + side * 1.6 * face + out * 0.9, body - 4.0), LandmarkParts.up(foot + side * 0.2 * face + out * 0.45, tall), LandmarkParts.up(side * face, 0.1), steel.darkened(0.15))


## An old bank of sand-coloured stone: solid corners, dark red columns between them, a row of small windows and a parapet above.
static func _columns(parts: LandmarkParts, ring: PackedVector2Array, tall: float, _entry: Dictionary, _at: Vector2) -> void:
	var sand := Color(0.78, 0.70, 0.55)
	var red := Color(0.40, 0.18, 0.18)
	var beam: float = tall * 0.62
	parts.wall(LandmarkParts.grown(ring, -1.7), 0.0, beam, sand.darkened(0.3))
	for i: int in ring.size():
		var a: Vector2 = ring[i]
		var b: Vector2 = ring[(i + 1) % ring.size()]
		var long: float = a.distance_to(b)
		var way: Vector2 = (b - a) / long
		var out: Vector2 = LandmarkParts.out_of(ring, i)
		var open: bool = long > 28.0
		var solid: float = 8.0 if open else long * 0.5
		for end: Array in [[a, way], [b, -way]]:
			var from: Vector2 = end[0]
			var to: Vector2 = from + (end[1] as Vector2) * solid
			ParkMesh.quad(parts.stone, LandmarkParts.up(from, 0.0), LandmarkParts.up(to, 0.0), LandmarkParts.up(to, beam), LandmarkParts.up(from, beam), LandmarkParts.up(out, 0.0), sand)
			ParkMesh.quad(parts.stone, LandmarkParts.up(to, 0.0), LandmarkParts.up(to - out * 1.8, 0.0), LandmarkParts.up(to - out * 1.8, beam), LandmarkParts.up(to, beam), LandmarkParts.up(end[1], 0.0), sand.darkened(0.12))
			# Courses of stone, and two windows one above the other.
			for n: int in int(beam / 0.62):
				ParkMesh.quad(parts.stone, LandmarkParts.up(from + out * 0.01, n * 0.62), LandmarkParts.up(to + out * 0.01, n * 0.62), LandmarkParts.up(to + out * 0.01, n * 0.62 + 0.05), LandmarkParts.up(from + out * 0.01, n * 0.62 + 0.05), LandmarkParts.up(out, 0.0), sand.darkened(0.3))
			if solid > 4.0:
				var middle: Vector2 = from.lerp(to, 0.5)
				for y: float in [1.2, beam * 0.56]:
					_window(parts, middle, way, out, y, 1.7, beam * 0.34, sand)
		if open:
			var many: int = maxi(roundi((long - 16.0) / 4.8), 2)
			for n: int in many:
				var at: Vector2 = a + way * (8.0 + (long - 16.0) * (n + 0.5) / many) - out * 0.8
				for x: float in [-0.9, 0.9]:
					ParkMesh.post(parts.stone, LandmarkParts.up(at + way * x, 0.5), beam - 1.0, 0.52, 0.45, 12, red)
					ParkMesh.box(parts.stone, LandmarkParts.up(at + way * x, beam - 0.25), Vector3(1.2, 0.5, 1.2), sand, Basis.looking_at(LandmarkParts.up(out, 0.0)))
				_window(parts, at + way * (long - 16.0) / many * 0.5 - out * 0.9, way, out, 1.0, 1.8, beam * 0.7, sand)
		var small: int = maxi(int(long / 3.4), 1)
		for n: int in small:
			_window(parts, a.lerp(b, (n + 0.5) / small), way, out, tall * 0.70, 1.2, tall * 0.105, sand)
	parts.slab(LandmarkParts.grown(ring, -0.05), 0.0, 0.5, sand.darkened(0.25))
	parts.wall(ring, beam, tall, sand)
	parts.slab(LandmarkParts.grown(ring, 0.45), beam, beam + 0.5, sand.lightened(0.05))
	parts.bands(ring, tall * 0.845, tall * 0.845 + 0.1, 0.1, 0.55, 0.7, sand.lightened(0.08))
	parts.bands(ring, tall - 0.9, tall - 0.8, 0.1, 0.3, 0.06, Color(0.36, 0.42, 0.20))
	parts.roof(ring, tall - 0.6, sand.darkened(0.3))


static func _window(parts: LandmarkParts, at: Vector2, way: Vector2, out: Vector2, y: float, wide: float, high: float, paint: Color) -> void:
	var side: Vector2 = way * wide * 0.5
	parts.pane([LandmarkParts.up(at - side + out * 0.04, y), LandmarkParts.up(at + side + out * 0.04, y), LandmarkParts.up(at + side + out * 0.04, y + high), LandmarkParts.up(at - side + out * 0.04, y + high)], LandmarkParts.up(out, 0.0),
			[Vector2(at.x, 0.0).floor(), Vector2(at.x, 0.0).floor() + Vector2(2, 0), Vector2(at.x, 0.0).floor() + Vector2(2, 2), Vector2(at.x, 0.0).floor() + Vector2(0, 2)], DARK)
	for hand: float in [1.0, -1.0]:
		parts.fin(at + side * hand * 1.12, way, out, y - 0.15, y + high + 0.15, 0.24, 0.16, paint.lightened(0.1))
	for level: float in [y - 0.2, y + high]:
		ParkMesh.box(parts.stone, LandmarkParts.up(at + out * 0.1, level + 0.1), Vector3(wide * 1.35, 0.2, 0.3), paint.lightened(0.1), Basis.looking_at(LandmarkParts.up(out, 0.0)))


## White walls with ochre arches round the grounds; the hall behind them has three silver domes and two minarets.
static func _mosque(parts: LandmarkParts, ring: PackedVector2Array, _tall: float, entry: Dictionary, at: Vector2) -> void:
	var white := Color(0.88, 0.86, 0.80)
	var ochre := Color(0.80, 0.60, 0.26)
	var grey := Color(0.58, 0.52, 0.49)
	var high: float = 6.4
	parts.wall(ring, 0.0, high, white)
	parts.slab(LandmarkParts.grown(ring, 0.35), high - 0.3, high + 0.2, white)
	for i: int in ring.size():
		var a: Vector2 = ring[i]
		var b: Vector2 = ring[(i + 1) % ring.size()]
		var out: Vector2 = LandmarkParts.out_of(ring, i)
		var way: Vector2 = (b - a).normalized()
		var many: int = int(a.distance_to(b) / 4.6)
		for n: int in many:
			var middle: Vector2 = a.lerp(b, (n + 0.5) / many)
			_arch(parts, middle + out * 0.03, way, out, 0.0, 1.75, 4.6, ochre)
			_arch(parts, middle + out * 0.06, way, out, 0.0, 1.25, 3.9, Color(0.10, 0.09, 0.08))
		for n: int in many * 2:
			ParkMesh.box(parts.stone, LandmarkParts.up(a.lerp(b, (n + 0.5) / (many * 2)), high + 0.55), Vector3(0.7, 0.7, 0.35), white, Basis.looking_at(LandmarkParts.up(out, 0.0)))
	var heart: Vector2 = Vector2(entry["hall"][0], entry["hall"][1]) - at
	var u: Vector2 = Vector2(entry["way"][0], entry["way"][1]).normalized()
	var v := Vector2(-u.y, u.x)
	var hall: PackedVector2Array = LandmarkParts.block(heart, u, 14.0, 9.0)
	parts.slab(hall, high, 12.0, grey)
	parts.slab(LandmarkParts.grown(hall, 0.4), 11.2, 12.0, white)
	for i: int in 4:
		var many: int = 5 if i % 2 == 0 else 3
		for n: int in many:
			var middle: Vector2 = hall[i].lerp(hall[(i + 1) % 4], (n + 0.5) / many)
			var out: Vector2 = LandmarkParts.out_of(hall, i)
			_arch(parts, middle + out * 0.05, Vector2(-out.y, out.x), out, high + 0.4, 1.5, 3.8, white)
			_arch(parts, middle + out * 0.09, Vector2(-out.y, out.x), out, high + 0.4, 1.1, 3.2, Color(0.30, 0.16, 0.08))
		for n: int in many * 3:
			ParkMesh.box(parts.stone, LandmarkParts.up(hall[i].lerp(hall[(i + 1) % 4], (n + 0.5) / (many * 3)), 12.5), Vector3(0.8, 1.0, 0.8), white)
	var silver := Color(0.74, 0.77, 0.80)
	parts.dome(heart, 12.0, 5.0, silver)
	for hand: float in [1.0, -1.0]:
		parts.dome(heart + u * 9.4 * hand, 12.0, 3.3, silver)
		var foot: Vector2 = heart + u * 15.6 * hand + v * 8.6
		parts.lathe(foot, [Vector2(2.5, 0.0), Vector2(2.4, 13.5), Vector2(3.2, 14.6), Vector2(3.2, 15.6)], 8, grey)
		parts.lathe(foot, [Vector2(3.25, 14.7), Vector2(3.3, 15.8), Vector2(1.9, 15.9)], 8, white)
		parts.lathe(foot, [Vector2(1.9, 15.6), Vector2(1.75, 23.5), Vector2(2.6, 24.6), Vector2(2.6, 25.4)], 8, grey)
		parts.lathe(foot, [Vector2(2.65, 24.7), Vector2(2.7, 25.7), Vector2(0.0, 25.8)], 8, white)
		for n: int in 8:
			ParkMesh.post(parts.stone, LandmarkParts.up(foot + Vector2.from_angle(TAU * n / 8.0) * 1.5, 25.7), 2.6, 0.2, 0.2, 6, white)
		parts.lathe(foot, [Vector2(2.0, 28.3), Vector2(2.0, 28.8), Vector2(0.0, 28.9)], 12, white)
		parts.dome(foot, 28.6, 1.6, white)


## A pointed arch as a flat shape on a wall.
static func _arch(parts: LandmarkParts, at: Vector2, way: Vector2, out: Vector2, foot: float, half: float, high: float, colour: Color) -> void:
	var line := PackedVector2Array([Vector2(-half, 0.0), Vector2(half, 0.0)])
	var spring: float = high - half * 1.25
	for n: int in 6:
		var part: float = n / 5.0
		line.append(Vector2(half * cos(part * PI * 0.5), spring + (high - spring) * pow(sin(part * PI * 0.5), 1.15)))
	for n: int in range(1, 6):
		var part: float = 1.0 - n / 5.0
		line.append(Vector2(-half * cos(part * PI * 0.5), spring + (high - spring) * pow(sin(part * PI * 0.5), 1.15)))
	for n: int in range(1, line.size() - 1):
		ParkMesh.triangle(parts.stone, LandmarkParts.up(at + way * line[0].x, foot + line[0].y), LandmarkParts.up(at + way * line[n].x, foot + line[n].y), LandmarkParts.up(at + way * line[n + 1].x, foot + line[n + 1].y), LandmarkParts.up(out, 0.0), colour)


## A round shaft over a broad base of slender white uprights; the stairs climb in a tube of dark glass on its side.
static func _round_tower(parts: LandmarkParts, ring: PackedVector2Array, _tall: float, entry: Dictionary, at: Vector2) -> void:
	var white := Color(0.84, 0.82, 0.77)
	var beige := Color(0.74, 0.67, 0.55)
	var base: float = 14.5
	parts.panes(ring, 0.0, base - 2.4, 4.0, 1.2, DARK)
	parts.fins(ring, 4.3, base - 2.4, 2.3, 0.32, 0.9, white)
	parts.slab(LandmarkParts.grown(ring, 2.2), 3.8, 4.3, white)
	parts.slab(LandmarkParts.grown(ring, 1.3), base - 2.4, base, Color(0.38, 0.29, 0.22))
	parts.slab(LandmarkParts.grown(ring, 1.5), base, base + 0.5, white)
	var middle: Vector2 = Vector2(entry["tower"][0], entry["tower"][1]) - at
	var wide: float = entry["wide"]
	var top: float = entry["high"]
	var shaft: PackedVector2Array = LandmarkParts.circle(middle, wide, 36)
	parts.panes(shaft, base, top - 3.0, 3.15, 1.2, DARK)
	parts.bands(shaft, base + 0.6, top - 3.0, 3.15, 1.15, 0.4, beige)
	for n: int in 36:
		var out: Vector2 = Vector2.from_angle(TAU * n / 36.0)
		parts.fin(middle + out * (wide - 0.1), Vector2(-out.y, out.x), out, base, top, 0.5, 0.95, white)
	parts.slab(LandmarkParts.circle(middle, wide + 0.6, 36), top - 3.0, top - 0.8, beige)
	var stairs: Vector2 = middle + Vector2.from_angle(float(entry["stairs"])) * (wide + 0.9)
	parts.panes(LandmarkParts.circle(stairs, 2.3, 14), base, top + 2.0, 3.15, 0.9, Color(0.03, 0.075, 0.09))
	parts.slab(LandmarkParts.circle(stairs, 3.0, 14), top + 2.0, top + 3.4, Color(0.16, 0.19, 0.21))


## Long halls of pale stone with upright windows.
static func _assembly(parts: LandmarkParts, ring: PackedVector2Array, tall: float, _entry: Dictionary, _at: Vector2) -> void:
	var stone := Color(0.76, 0.73, 0.66)
	parts.wall(ring, 0.0, tall - 1.0, stone.darkened(0.06))
	parts.panes(LandmarkParts.grown(ring, 0.05), 1.1, tall - 2.2, 3.4, 1.5, DARK)
	parts.fins(ring, 0.0, tall - 1.0, 3.2, 1.5, 0.55, stone)
	parts.bands(ring, 4.4, tall - 2.2, 3.4, 0.8, 0.3, stone.darkened(0.08))
	parts.slab(LandmarkParts.grown(ring, 1.0), tall - 1.6, tall, stone.lightened(0.1))
	parts.slab(LandmarkParts.grown(ring, 0.3), 0.0, 1.1, stone.darkened(0.2))


## A square tower of stone with a clock on each side, an open lantern of white pillars, a cap and a flagpole.
static func _clock_tower(parts: LandmarkParts, ring: PackedVector2Array, tall: float, _entry: Dictionary, _at: Vector2) -> void:
	var stone := Color(0.72, 0.62, 0.52)
	var white := Color(0.88, 0.86, 0.80)
	var body: float = tall * 0.80
	parts.wall(ring, 0.0, body, stone)
	parts.bands(ring, 0.6, body, 1.2, 0.05, 0.015, stone.darkened(0.25))
	for i: int in ring.size():
		var a: Vector2 = ring[i]
		var b: Vector2 = ring[(i + 1) % ring.size()]
		for n: int in 6:
			_window(parts, a.lerp(b, 0.5), (b - a).normalized(), LandmarkParts.out_of(ring, i), 5.0 + n * 4.4, 0.7, 2.6, stone)
	parts.fins(ring, 0.0, body, 40.0, 1.3, 0.35, stone.lightened(0.06))
	parts.slab(LandmarkParts.grown(ring, 0.9), body, body + 0.9, white)
	var lantern: PackedVector2Array = LandmarkParts.scaled(ring, 0.8)
	parts.wall(LandmarkParts.scaled(ring, 0.45), body + 0.9, tall - 4.0, stone.darkened(0.5))
	parts.fins(lantern, body + 0.9, tall - 4.0, 1.7, 0.5, 0.5, white)
	parts.slab(LandmarkParts.scaled(ring, 0.98), tall - 4.0, tall - 3.0, white)
	parts.slab(LandmarkParts.scaled(ring, 0.6), tall - 3.0, tall - 1.4, stone)
	parts.lathe(Vector2.ZERO, [Vector2(2.4, tall - 1.4), Vector2(0.3, tall + 0.6), Vector2(0.0, tall + 0.6)], 4, Color(0.30, 0.40, 0.34))
	ParkMesh.post(parts.stone, Vector3(0.0, tall + 0.4, 0.0), 7.0, 0.07, 0.04, 6, Color(0.75, 0.75, 0.75))


static func _clocks(tower: MeshInstance3D, ring: PackedVector2Array) -> void:
	var look := ShaderMaterial.new()
	look.shader = preload("res://world/city/clock_face.gdshader")
	look.set_shader_parameter(&"minutes", 610.0)
	var round_one := QuadMesh.new()
	round_one.size = Vector2.ONE
	for i: int in ring.size():
		var out: Vector3 = LandmarkParts.up(LandmarkParts.out_of(ring, i), 0.0)
		var face := MeshInstance3D.new()
		face.mesh = round_one
		face.material_override = look
		var middle: Vector2 = ring[i].lerp(ring[(i + 1) % ring.size()], 0.5)
		face.transform = Transform3D(Basis.looking_at(-out).scaled(Vector3.ONE * 4.4), LandmarkParts.up(middle, 35.5) + out * 0.25)
		tower.add_child(face)


## A rounded tower of bronze ribs and dark glass.
static func _bronze_tower(parts: LandmarkParts, ring: PackedVector2Array, tall: float, _entry: Dictionary, _at: Vector2) -> void:
	var bronze := Color(0.55, 0.34, 0.18)
	parts.panes(ring, 0.0, tall - 6.0, 4.4, 1.5, Color(0.045, 0.05, 0.055))
	parts.fins(ring, 6.0, tall - 3.0, 2.4, 0.55, 0.7, bronze)
	parts.bands(ring, 8.8, tall - 6.0, 4.4, 0.7, 0.25, bronze.lightened(0.25))
	parts.slab(LandmarkParts.grown(ring, 1.6), 5.2, 6.0, bronze.lightened(0.2))
	parts.slab(LandmarkParts.grown(ring, 0.2), tall - 6.0, tall - 5.0, bronze)
	parts.panes(LandmarkParts.scaled(ring, 0.8), tall - 5.0, tall - 1.0, 4.0, 1.5, DARK)
	parts.slab(LandmarkParts.scaled(ring, 0.86), tall - 1.0, tall, bronze.lightened(0.2))


## Dark glass between tan uprights, with a deep tan frame round the top.
static func _tan_tower(parts: LandmarkParts, ring: PackedVector2Array, tall: float, _entry: Dictionary, _at: Vector2) -> void:
	var tan_one := Color(0.72, 0.56, 0.38)
	var base: float = 9.0
	parts.panes(ring, 0.0, base, 4.5, 2.0, DARK)
	parts.fins(ring, 0.0, base, 5.0, 0.9, 0.5, tan_one)
	parts.slab(LandmarkParts.grown(ring, 1.0), base, base + 1.4, tan_one)
	var shaft: PackedVector2Array = LandmarkParts.scaled(ring, 0.8)
	parts.panes(shaft, base + 1.4, tall - 5.0, 3.6, 1.5, Color(0.045, 0.036, 0.032))
	parts.fins(shaft, base + 1.4, tall - 5.0, 3.1, 0.5, 0.8, tan_one)
	for i: int in shaft.size():
		var way: Vector2 = (shaft[(i + 1) % shaft.size()] - shaft[i]).normalized()
		parts.fin(shaft[i] + way * 1.2, way, LandmarkParts.out_of(shaft, i), base + 1.4, tall, 2.4, 1.0, tan_one)
		parts.fin(shaft[(i + 1) % shaft.size()] - way * 1.2, way, LandmarkParts.out_of(shaft, i), base + 1.4, tall, 2.4, 1.0, tan_one)
	parts.slab(LandmarkParts.grown(shaft, 0.8), tall - 5.0, tall, tan_one)


## The edge that faces `way` most, the longest first.
static func _facing(ring: PackedVector2Array, way: Vector2) -> int:
	var best: int = 0
	var most: float = -INF
	for i: int in ring.size():
		var much: float = LandmarkParts.out_of(ring, i).dot(way) * ring[i].distance_to(ring[(i + 1) % ring.size()])
		if much > most:
			most = much
			best = i
	return best


## A pointed doorway: dark within, a rim of dressed stone.
static func _pointed(parts: LandmarkParts, at: Vector2, way: Vector2, out: Vector2, wide: float, high: float, stone: Color) -> void:
	var line: Array[Vector2] = [Vector2(-0.5, 0.0), Vector2(-0.5, 0.62), Vector2(-0.44, 0.78), Vector2(-0.27, 0.91), Vector2(0.0, 1.0), Vector2(0.27, 0.91), Vector2(0.44, 0.78), Vector2(0.5, 0.62), Vector2(0.5, 0.0)]
	var side := LandmarkParts.up(out, 0.0)
	for n: int in line.size() - 1:
		var a: Vector2 = line[n] * Vector2(wide, high)
		var b: Vector2 = line[n + 1] * Vector2(wide, high)
		var more := Vector2((wide + 0.8) / wide, (high + 0.4) / high)
		ParkMesh.triangle(parts.stone, LandmarkParts.up(at + out * 0.05, 0.0), LandmarkParts.up(at + way * a.x + out * 0.05, a.y), LandmarkParts.up(at + way * b.x + out * 0.05, b.y), side, Color(0.05, 0.045, 0.04))
		ParkMesh.quad(parts.stone, LandmarkParts.up(at + way * a.x + out * 0.14, a.y), LandmarkParts.up(at + way * b.x + out * 0.14, b.y), LandmarkParts.up(at + way * b.x * more.x + out * 0.14, b.y * more.y), LandmarkParts.up(at + way * a.x * more.x + out * 0.14, a.y * more.y), side, stone)


## A railway station of rough brown stone: a row of steep gables under red tiles, three pointed doors behind a white canopy.
static func _stone_gables(parts: LandmarkParts, ring: PackedVector2Array, _tall: float, entry: Dictionary, _at: Vector2) -> void:
	var stone := Color(0.42, 0.37, 0.30)
	var tile := Color(0.50, 0.27, 0.19)
	var white := Color(0.86, 0.85, 0.81)
	var green := Color(0.16, 0.31, 0.23)
	var eave: float = 6.6
	var ridge: float = 11.4
	var front: int = _facing(ring, Vector2(entry["front"][0], entry["front"][1]))
	var out: Vector2 = LandmarkParts.out_of(ring, front)
	var a: Vector2 = ring[front]
	var b: Vector2 = ring[(front + 1) % ring.size()]
	# From left to right as one stands before it.
	if (b - a).dot(Vector2(out.y, -out.x)) < 0.0:
		var other: Vector2 = a
		a = b
		b = other
	var way: Vector2 = (b - a).normalized()
	var long: float = a.distance_to(b)
	var deep: float = 0.0
	for corner: Vector2 in ring:
		deep = maxf(deep, (a - corner).dot(out))
	for i: int in ring.size():
		parts.blocks(ring[i], ring[(i + 1) % ring.size()], 0.0, eave, stone, LandmarkParts.out_of(ring, i))
	parts.bands(ring, 5.6, 5.7, 0.1, 0.22, 0.14, stone.lightened(0.12))
	var many: int = roundi(long / 17.0)
	var bay: float = long / many
	for n: int in many:
		var left: Vector2 = a + way * bay * n
		var right: Vector2 = left + way * bay
		var top: Vector2 = left + way * bay * 0.5
		for face: Array in [[Vector2.ZERO, out], [-out * deep, -out]]:
			parts.blocks(left + face[0], right + face[0], eave, ridge, stone, face[1], bay * 0.5)
		for hand: Vector2 in [left, right]:
			var slope: Vector3 = LandmarkParts.up((hand - top).normalized() * (ridge - eave), bay * 0.5)
			ParkMesh.quad(parts.stone, LandmarkParts.up(hand - out * 0.35, eave), LandmarkParts.up(top - out * 0.35, ridge - 0.15), LandmarkParts.up(top - out * (deep - 0.35), ridge - 0.15), LandmarkParts.up(hand - out * (deep - 0.35), eave), slope, tile)
			# Dressed stone along the edge of the gable.
			for face: Array in [[Vector2.ZERO, out], [-out * deep, -out]]:
				var foot: Vector2 = hand + (face[0] as Vector2)
				var tip: Vector2 = top + (face[0] as Vector2)
				ParkMesh.beam(parts.stone, LandmarkParts.up(foot, eave), LandmarkParts.up(tip, ridge), 0.34, stone.lightened(0.1))
		# Rows of tiles catch the light.
		for row: int in range(1, 8):
			for hand: Vector2 in [left, right]:
				var at: Vector2 = hand.lerp(top, row / 8.0)
				var y: float = lerpf(eave, ridge - 0.15, row / 8.0) + 0.03
				ParkMesh.beam(parts.stone, LandmarkParts.up(at - out * 0.4, y), LandmarkParts.up(at - out * (deep - 0.4), y), 0.07, tile.darkened(0.25))
		for x: float in [-0.75, 0.0, 0.75]:
			ParkMesh.box(parts.stone, LandmarkParts.up(top + way * x + out * 0.03, 8.5 + (0.0 if x != 0.0 else 0.2)), Vector3(0.5, 1.5, 0.12), green, Basis.looking_at(LandmarkParts.up(out, 0.0)))
		if n == many / 2:
			for x: float in [-4.6, 0.0, 4.6]:
				_pointed(parts, top + way * x, way, out, 2.7, 4.1, stone.lightened(0.14))
			var canopy: PackedVector2Array = LandmarkParts.block(top + out * 1.6, way, bay * 0.52, 1.6)
			parts.slab(canopy, 4.9, 5.05, white.darkened(0.2))
			parts.wall(LandmarkParts.grown(canopy, 0.06), 4.85, 6.0, white)
			parts.roof(canopy, 5.9, white.darkened(0.25))
			ParkMesh.post(parts.stone, LandmarkParts.up(top - out * 0.1, 5.0), 11.0, 0.06, 0.04, 6, white)
		else:
			for x: float in [-0.32, -0.12, 0.12, 0.32]:
				_window(parts, top + way * bay * x, way, out, 1.1, 1.4, 2.3, white)
		for x: float in [-0.3, 0.0, 0.3]:
			_pointed(parts, top - out * deep + way * bay * x, way, -out, 2.4, 3.9, stone.lightened(0.14))
	# A lean-to of red sheet on pale blue posts, left of the doors.
	var from: Vector2 = a + way * bay * (many / 2 - 2.6)
	var to: Vector2 = a + way * bay * (many / 2 - 0.25)
	ParkMesh.quad(parts.stone, LandmarkParts.up(from, 4.2), LandmarkParts.up(to, 4.2), LandmarkParts.up(to + out * 3.2, 3.2), LandmarkParts.up(from + out * 3.2, 3.2), Vector3.UP, tile)
	ParkMesh.quad(parts.stone, LandmarkParts.up(from, 4.12), LandmarkParts.up(to, 4.12), LandmarkParts.up(to + out * 3.2, 3.12), LandmarkParts.up(from + out * 3.2, 3.12), Vector3.DOWN, white.darkened(0.3))
	for n: int in 11:
		ParkMesh.post(parts.stone, LandmarkParts.up(from.lerp(to, n / 10.0) + out * 3.0, 0.0), 3.2, 0.07, 0.07, 6, Color(0.55, 0.68, 0.72))


## A long roof of red sheet over a platform, on two rows of steel posts. Like the track beside it, it rises and falls with the ground.
static func _platform_roof(parts: LandmarkParts, ring: PackedVector2Array, _tall: float, entry: Dictionary, _at: Vector2) -> void:
	var steel := Color(0.24, 0.20, 0.17)
	var sheet := Color(0.45, 0.24, 0.18)
	var paving := Color(0.52, 0.50, 0.46)
	var u: Vector2 = _along(ring)
	var v := Vector2(-u.y, u.x)
	var half := Vector2.ZERO
	for corner: Vector2 in ring:
		half = half.max(Vector2(absf(corner.dot(u)), absf(corner.dot(v))))
	var many: int = roundi(half.x * 2.0 / 8.0)
	var spots: Array[Vector2] = []
	var tops: Array[float] = []
	for n: int in many + 1:
		var at: Vector2 = u * lerpf(-half.x, half.x, n / float(many))
		var most: float = -INF
		for x: float in [-1.0, 0.0, 1.0]:
			most = maxf(most, entry["ground"].call(at + v * half.y * x))
		spots.append(at)
		tops.append(most + 0.5)
	for n: int in [0, many]:
		var end: Array[Vector3] = [LandmarkParts.up(spots[n] - v * half.y, tops[n] - 2.0), LandmarkParts.up(spots[n] + v * half.y, tops[n] - 2.0), LandmarkParts.up(spots[n] + v * half.y, tops[n]), LandmarkParts.up(spots[n] - v * half.y, tops[n])]
		ParkMesh.quad(parts.stone, end[0], end[1], end[2], end[3], LandmarkParts.up(spots[n], 0.0), paving)
		parts.faces.append_array([end[0], end[1], end[2], end[0], end[2], end[3]])
	for n: int in many:
		var a: Vector2 = spots[n]
		var b: Vector2 = spots[n + 1]
		var side: Vector2 = v * half.y
		var plate: Array[Vector3] = [LandmarkParts.up(a - side, tops[n]), LandmarkParts.up(b - side, tops[n + 1]), LandmarkParts.up(b + side, tops[n + 1]), LandmarkParts.up(a + side, tops[n])]
		ParkMesh.quad(parts.stone, plate[0], plate[1], plate[2], plate[3], Vector3.UP, paving.lightened(0.05))
		parts.faces.append_array([plate[0], plate[1], plate[2], plate[0], plate[2], plate[3]])
		for hand: float in [1.0, -1.0]:
			var from: Vector2 = a + side * hand
			var to: Vector2 = b + side * hand
			var edge: Array[Vector3] = [LandmarkParts.up(from, tops[n] - 2.0), LandmarkParts.up(to, tops[n + 1] - 2.0), LandmarkParts.up(to, tops[n + 1]), LandmarkParts.up(from, tops[n])]
			ParkMesh.quad(parts.stone, edge[0], edge[1], edge[2], edge[3], LandmarkParts.up(v * hand, 0.0), paving)
			parts.faces.append_array([edge[0], edge[1], edge[2], edge[0], edge[2], edge[3]])
			# A white line along the edge.
			ParkMesh.quad(parts.stone, LandmarkParts.up(from - v * hand * 0.5, tops[n] + 0.01), LandmarkParts.up(to - v * hand * 0.5, tops[n + 1] + 0.01), LandmarkParts.up(to - v * hand * 0.62, tops[n + 1] + 0.01), LandmarkParts.up(from - v * hand * 0.62, tops[n] + 0.01), Vector3.UP, Color(0.82, 0.80, 0.74))
			for y: Array in [[0.0, 1.0], [-0.09, -1.0]]:
				ParkMesh.quad(parts.stone, LandmarkParts.up(a, tops[n] + 4.9 + y[0]), LandmarkParts.up(b, tops[n + 1] + 4.9 + y[0]), LandmarkParts.up(to, tops[n + 1] + 3.8 + y[0]), LandmarkParts.up(from, tops[n] + 3.8 + y[0]), Vector3.UP * float(y[1]), sheet if y[1] > 0.0 else sheet.darkened(0.45))
			ParkMesh.beam(parts.stone, LandmarkParts.up(from, tops[n] + 3.75), LandmarkParts.up(to, tops[n + 1] + 3.75), 0.24, Color(0.70, 0.68, 0.62))
			ParkMesh.beam(parts.stone, LandmarkParts.up(a + side * hand * 0.5, tops[n] + 4.2), LandmarkParts.up(b + side * hand * 0.5, tops[n + 1] + 4.2), 0.2, steel)
		var stands: Vector2 = a.lerp(b, 0.5)
		var top: float = (tops[n] + tops[n + 1]) * 0.5
		ParkMesh.beam(parts.stone, LandmarkParts.up(stands - side, top + 3.75), LandmarkParts.up(stands + side, top + 3.75), 0.14, steel)
		for hand: float in [1.0, -1.0]:
			ParkMesh.post(parts.stone, LandmarkParts.up(stands + side * 0.5 * hand, top), 4.3, 0.11, 0.09, 6, steel)
			parts.solid(LandmarkParts.block(stands + side * 0.5 * hand, u, 0.11, 0.11), top, top + 4.2)


## A town hall of the fifties: long white wings of two storeys, a taller middle between two slabs of brown stone.
static func _town_hall(parts: LandmarkParts, ring: PackedVector2Array, _tall: float, entry: Dictionary, _at: Vector2) -> void:
	var white := Color(0.86, 0.84, 0.79)
	var stone := Color(0.42, 0.36, 0.31)
	var blue := Color(0.05, 0.085, 0.13)
	var wing: float = 8.0
	parts.wall(ring, 0.0, wing, white)
	parts.slab(LandmarkParts.grown(ring, 0.45), wing, wing + 0.45, white)
	parts.bands(ring, 3.9, 4.0, 0.1, 0.5, 0.12, white.darkened(0.08))
	for i: int in ring.size():
		var a: Vector2 = ring[i]
		var b: Vector2 = ring[(i + 1) % ring.size()]
		var way: Vector2 = (b - a).normalized()
		var many: int = maxi(roundi(a.distance_to(b) / 3.4), 1)
		for n: int in many:
			for floor_at: Array in [[0.9, 2.5, 1.7], [5.3, 1.6, 2.5]]:
				_window(parts, a.lerp(b, (n + 0.5) / many), way, LandmarkParts.out_of(ring, i), floor_at[0], floor_at[2], floor_at[1], white)
	parts.fins(ring, 0.0, wing, 3.4, 0.4, 0.3, white)
	var front: int = _facing(ring, Vector2(entry["front"][0], entry["front"][1]))
	var out: Vector2 = LandmarkParts.out_of(ring, front)
	var u: Vector2 = (ring[(front + 1) % ring.size()] - ring[front]).normalized()
	var middle: Vector2 = ring[front].lerp(ring[(front + 1) % ring.size()], 0.5)
	var top: float = 12.6
	var block: PackedVector2Array = LandmarkParts.block(middle - out * 4.6, u, 7.6, 5.8)
	parts.wall(block, 0.0, top, white)
	parts.slab(LandmarkParts.grown(block, 0.35), top, top + 0.45, white)
	var face: Vector2 = middle + out * 1.2
	for hand: float in [1.0, -1.0]:
		parts.slab(LandmarkParts.block(face - out * 0.6 + u * hand * 6.1, u, 1.75, 0.95), 0.0, top, stone)
	parts.pane([LandmarkParts.up(face - u * 4.3 + out * 0.03, 3.9), LandmarkParts.up(face + u * 4.3 + out * 0.03, 3.9), LandmarkParts.up(face + u * 4.3 + out * 0.03, top - 0.9), LandmarkParts.up(face - u * 4.3 + out * 0.03, top - 0.9)], LandmarkParts.up(out, 0.0),
			[Vector2.ZERO, Vector2(10, 0), Vector2(10, 4), Vector2(0, 4)], blue)
	for n: int in 6:
		parts.fin(face + u * lerpf(-4.3, 4.3, n / 5.0), u, out, 3.6, top - 0.5, 0.42, 0.5, white)
	# The doors, under a flat canopy with steps before them.
	parts.pane([LandmarkParts.up(face - u * 2.6 + out * 0.03, 0.4), LandmarkParts.up(face + u * 2.6 + out * 0.03, 0.4), LandmarkParts.up(face + u * 2.6 + out * 0.03, 3.0), LandmarkParts.up(face - u * 2.6 + out * 0.03, 3.0)], LandmarkParts.up(out, 0.0),
			[Vector2(20, 0), Vector2(24, 0), Vector2(24, 1), Vector2(20, 1)], DARK)
	parts.slab(LandmarkParts.block(face + out * 1.0, u, 3.6, 1.0), 3.1, 3.4, white)
	for n: int in 3:
		parts.slab(LandmarkParts.block(face + out * (1.5 - n * 0.4), u, 3.6, 0.5 - n * 0.1), 0.0, 0.14 * (n + 1), Color(0.55, 0.53, 0.49))
	ParkMesh.post(parts.stone, LandmarkParts.up(middle - out * 1.0, top), 6.0, 0.07, 0.04, 6, Color(0.75, 0.75, 0.75))
	parts.roof(ring, wing + 0.46, Color(0.50, 0.49, 0.46))


## A small old mosque: plain white walls with barred windows, and at its corner a white minaret like a tall cone with a
## rounded head.
static func _cone_minaret(parts: LandmarkParts, ring: PackedVector2Array, _tall: float, entry: Dictionary, _at: Vector2) -> void:
	var white := Color(0.89, 0.88, 0.85)
	var high: float = 5.6
	parts.wall(ring, 0.0, high, white)
	parts.roof(ring, high - 0.6, Color(0.62, 0.61, 0.58))
	parts.bands(ring, high - 0.12, high, 0.12, 0.14, 0.08, white)
	var front: int = _facing(ring, Vector2(entry["front"][0], entry["front"][1]))
	for i: int in ring.size():
		var a: Vector2 = ring[i]
		var b: Vector2 = ring[(i + 1) % ring.size()]
		var out: Vector2 = LandmarkParts.out_of(ring, i)
		var along: Vector2 = (b - a).normalized()
		var many: int = int(a.distance_to(b) / 3.4)
		for n: int in many:
			var at: Vector2 = a.lerp(b, (n + 0.5) / many)
			if i == front and n == many - 1:
				_arch(parts, at + out * 0.03, along, out, 0.0, 0.95, 3.0, Color(0.16, 0.10, 0.07))
				continue
			var side: Vector2 = along * 0.5
			var pane: Vector2 = at + out * 0.03
			parts.pane([LandmarkParts.up(pane - side, 1.1), LandmarkParts.up(pane + side, 1.1), LandmarkParts.up(pane + side, 2.8), LandmarkParts.up(pane - side, 2.8)], LandmarkParts.up(out, 0.0),
					[Vector2(n, 0), Vector2(n + 1, 0), Vector2(n + 1, 1), Vector2(n, 1)], DARK)
			for k: int in 5:
				var bar: Vector2 = at + along * (k - 2) * 0.2 + out * 0.07
				ParkMesh.beam(parts.stone, LandmarkParts.up(bar, 1.1), LandmarkParts.up(bar, 2.8), 0.04, Color(0.80, 0.77, 0.66))
	var way: Vector2 = (ring[(front + 1) % ring.size()] - ring[front]).normalized()
	var foot: Vector2 = ring[front] + way * 2.3 - LandmarkParts.out_of(ring, front) * 2.3
	parts.lathe(foot, [Vector2(2.2, 0.0), Vector2(2.0, high), Vector2(1.75, 8.0), Vector2(1.45, 11.0), Vector2(1.22, 13.0), Vector2(1.0, 14.0), Vector2(0.62, 14.8), Vector2(0.2, 15.25), Vector2(0.12, 15.6), Vector2(0.0, 15.9)], 24, white)
	for n: int in 4:
		var out: Vector2 = Vector2.from_angle(TAU * n / 4.0 + 0.6)
		_arch(parts, foot + out * 1.36, Vector2(-out.y, out.x), out, 12.0, 0.26, 0.85, Color(0.06, 0.05, 0.05))


## Pale walls with a belt of blue glass round every storey, stepping up and down along the way, and its cut corners all
## of dark glass from the pavement to the roof.
static func _blue_belts(parts: LandmarkParts, ring: PackedVector2Array, tall: float, _entry: Dictionary, _at: Vector2) -> void:
	var pale := Color(0.74, 0.77, 0.78)
	var shops: float = 4.4
	var floors: int = maxi(roundi((tall - shops - 1.2) / 3.4), 1)
	var storey: float = (tall - shops - 1.2) / floors
	for i: int in ring.size():
		var a: Vector2 = ring[i]
		var b: Vector2 = ring[(i + 1) % ring.size()]
		var long: float = a.distance_to(b)
		var way: Vector2 = (b - a) / long
		var out: Vector2 = LandmarkParts.out_of(ring, i)
		if long < 12.0:
			parts.panes(ring, 0.0, tall + 0.6, storey, 1.5, Color(0.018, 0.028, 0.045), [i])
			for hand: Vector2 in [a + way * 0.35, b - way * 0.35]:
				parts.fin(hand, way, out, 0.0, tall + 0.9, 0.7, 0.35, pale)
			continue
		parts.wall(ring, shops, tall, pale, [i])
		parts.panes(ring, 0.0, shops, shops, 3.0, DARK, [i])
		parts.fins(ring, 0.0, shops, 6.0, 0.7, 0.3, pale, [i])
		for n: int in floors:
			# Where the belt is up, along the wall: it steps at other places in every other storey.
			var from: float = 0.30 if n % 2 == 0 else 0.52
			var steps: Array[Vector2] = [Vector2(1.6, 0.0), Vector2(long * from - 0.6, 0.0), Vector2(long * from + 0.6, 0.75),
					Vector2(long * (from + 0.2) - 0.6, 0.75), Vector2(long * (from + 0.2) + 0.6, 0.0), Vector2(long - 1.6, 0.0)]
			var low: float = shops + n * storey + 0.95
			for k: int in steps.size() - 1:
				var left: Vector2 = a + way * steps[k].x + out * 0.05
				var right: Vector2 = a + way * steps[k + 1].x + out * 0.05
				parts.pane([LandmarkParts.up(left, low + steps[k].y), LandmarkParts.up(right, low + steps[k + 1].y),
						LandmarkParts.up(right, low + steps[k + 1].y + 1.45), LandmarkParts.up(left, low + steps[k].y + 1.45)], LandmarkParts.up(out, 0.0),
						[Vector2(steps[k].x / 1.6 + i * 31.0, n), Vector2(steps[k + 1].x / 1.6 + i * 31.0, n), Vector2(steps[k + 1].x / 1.6 + i * 31.0, n + 1), Vector2(steps[k].x / 1.6 + i * 31.0, n + 1)], BLUE)
	parts.slab(LandmarkParts.grown(ring, 0.9), shops - 0.25, shops + 0.15, pale)
	parts.bands(ring, tall - 0.3, tall - 0.2, 0.1, 0.3, 0.2, pale.lightened(0.1))
	parts.roof(ring, tall - 0.5, Color(0.50, 0.50, 0.48))


## A white temple of two storeys: round-headed windows, a skirt of red tiles under a scalloped parapet, a broad ribbed
## dome over the hall and a small one on the turret at each corner.
static func _ribbed_domes(parts: LandmarkParts, ring: PackedVector2Array, _tall: float, entry: Dictionary, _at: Vector2) -> void:
	var white := Color(0.90, 0.90, 0.88)
	var cream := Color(0.82, 0.79, 0.70)
	var tiles := Color(0.55, 0.23, 0.13)
	var eave: float = 7.2
	var top: float = 8.9
	parts.wall(ring, 0.0, eave, white)
	parts.bands(ring, 3.6, 3.7, 0.1, 0.35, 0.18, white.darkened(0.06))
	var hall: PackedVector2Array = LandmarkParts.grown(ring, -2.2)
	var rim: PackedVector2Array = LandmarkParts.grown(ring, 0.55)
	var front: int = _facing(ring, Vector2(entry["front"][0], entry["front"][1]))
	for i: int in ring.size():
		var next: int = (i + 1) % ring.size()
		var out: Vector2 = LandmarkParts.out_of(ring, i)
		var way: Vector2 = (ring[next] - ring[i]).normalized()
		var slope: Vector3 = (LandmarkParts.up(out, 0.0) + Vector3.UP * 1.6).normalized()
		ParkMesh.quad(parts.stone, LandmarkParts.up(rim[i], eave - 0.1), LandmarkParts.up(rim[next], eave - 0.1), LandmarkParts.up(hall[next], top), LandmarkParts.up(hall[i], top), slope, tiles)
		ParkMesh.quad(parts.stone, LandmarkParts.up(rim[i], eave - 0.12), LandmarkParts.up(rim[next], eave - 0.12), LandmarkParts.up(ring[next], eave - 0.12), LandmarkParts.up(ring[i], eave - 0.12), Vector3.DOWN, white)
		for n: int in 6:
			var part: float = n / 6.0
			ParkMesh.beam(parts.stone, LandmarkParts.up(rim[i].lerp(hall[i], part), lerpf(eave - 0.08, top, part)), LandmarkParts.up(rim[next].lerp(hall[next], part), lerpf(eave - 0.08, top, part)), 0.09, tiles.darkened(0.25))
		var long: float = ring[i].distance_to(ring[next]) - 5.0
		var many: int = maxi(roundi(long / 2.9), 1)
		for n: int in many:
			var at: Vector2 = ring[i] + way * (2.5 + long * (n + 0.5) / many)
			if i != front or absf(n + 0.5 - many * 0.5) > 0.6:
				_window(parts, at, way, out, 1.0, 1.5, 1.7, white)
			_round_head(parts, at + out * 0.03, way, out, 4.2, 1.0, 2.55, white.darkened(0.12))
			_round_head(parts, at + out * 0.06, way, out, 4.3, 0.86, 2.3, Color(0.05, 0.11, 0.24))
			ParkMesh.beam(parts.stone, LandmarkParts.up(at + out * 0.09, 4.3), LandmarkParts.up(at + out * 0.09, 6.6), 0.07, white)
			ParkMesh.beam(parts.stone, LandmarkParts.up(at - way * 0.86 + out * 0.09, 5.7), LandmarkParts.up(at + way * 0.86 + out * 0.09, 5.7), 0.07, white)
		if i == front:
			var door: Vector2 = ring[i].lerp(ring[next], 0.5)
			_round_head(parts, door + out * 0.07, way, out, 0.0, 1.9, 3.5, cream)
			_round_head(parts, door + out * 0.10, way, out, 0.0, 1.5, 3.1, Color(0.16, 0.09, 0.05))
			for n: int in 3:
				parts.slab(LandmarkParts.block(door + out * (1.2 - n * 0.35), way, 2.8, 0.5), 0.0, 0.13 * (n + 1), Color(0.60, 0.58, 0.54))
		# The parapet, and its row of small round heads.
		var wall_long: float = hall[i].distance_to(hall[next])
		var heads: int = roundi(wall_long / 0.62)
		for n: int in heads:
			for hand: float in [1.0, -1.0]:
				_round_head(parts, hall[i].lerp(hall[next], (n + 0.5) / heads) + out * 0.02 * hand, way, out * hand, top + 0.45, wall_long / heads * 0.5, 0.5, white)
	parts.wall(hall, top - 0.1, top + 0.5, white)
	parts.roof(hall, top + 0.2, Color(0.62, 0.61, 0.58))
	var broad: float = INF
	for i: int in ring.size():
		broad = minf(broad, absf(hall[i].dot(LandmarkParts.out_of(ring, i))))
	parts.lathe(Vector2.ZERO, [Vector2(broad * 0.92, top), Vector2(broad * 0.92, top + 0.9)], 32, white)
	_ribbed(parts, Vector2.ZERO, top + 0.9, broad * 0.9, 24, cream)
	for i: int in ring.size():
		var foot: Vector2 = ring[i] * 0.97
		# Down into the ground, which may slope away here.
		parts.lathe(foot, [Vector2(1.45, -1.6), Vector2(1.45, 9.4)], 20, white)
		parts.lathe(foot, [Vector2(1.4, 9.35), Vector2(1.95, 9.4), Vector2(1.95, 9.65), Vector2(0.0, 9.7)], 20, white)
		parts.lathe(foot, [Vector2(1.0, 9.65), Vector2(1.0, 10.05)], 20, cream)
		_ribbed(parts, foot, 10.05, 1.15, 12, cream)


## A dome of rounded ribs that narrows at its foot and runs out into a point, with rings of brass on top.
static func _ribbed(parts: LandmarkParts, centre: Vector2, foot: float, radius: float, ribs: int, colour: Color) -> void:
	var line: Array[Vector2] = []
	for n: int in 11:
		var angle: float = lerpf(-0.30, PI * 0.5 - 0.16, n / 10.0)
		line.append(Vector2(cos(angle), 0.30 + sin(angle)) * radius)
	line.append(Vector2(0.05, 1.42) * radius)
	var sides: int = ribs * 4
	for n: int in sides:
		var ends: Array[Vector2] = []
		for k: int in 2:
			ends.append(Vector2.from_angle(TAU * (n + k) / sides) * (0.955 + 0.045 * sin(PI * ((n + k) % 4) / 4.0)))
		var out: Vector2 = ends[0] + ends[1]
		# The side of a rib is seen by its shade.
		var turn: Vector2 = Vector2(ends[1].y - ends[0].y, ends[0].x - ends[1].x).normalized()
		out = turn if turn.dot(out) > 0.0 else -turn
		for k: int in line.size() - 1:
			var low: Vector2 = line[k]
			var high: Vector2 = line[k + 1]
			ParkMesh.quad(parts.stone, LandmarkParts.up(centre + ends[0] * low.x, foot + low.y), LandmarkParts.up(centre + ends[1] * low.x, foot + low.y), LandmarkParts.up(centre + ends[1] * high.x, foot + high.y), LandmarkParts.up(centre + ends[0] * high.x, foot + high.y),
					LandmarkParts.up(out * (high.y - low.y), low.x - high.x), colour)
	var brass := Color(0.45, 0.38, 0.22)
	var tip: float = foot + radius * 1.38
	var size: float = 0.16 + radius * 0.02
	ParkMesh.post(parts.stone, LandmarkParts.up(centre, tip), size * 9.0, size * 0.3, size * 0.1, 6, brass)
	for n: int in 4:
		parts.lathe(centre, [Vector2(0.0, tip + size * (1.0 + n * 1.5)), Vector2(size * (1.0 - n * 0.17), tip + size * (1.5 + n * 1.5)), Vector2(0.0, tip + size * (2.0 + n * 1.5))], 8, brass)


## An opening with a round head as a flat shape on a wall, `high` metres over `foot` at its top.
static func _round_head(parts: LandmarkParts, at: Vector2, way: Vector2, out: Vector2, foot: float, half: float, high: float, colour: Color) -> void:
	var spring: float = maxf(high - half, 0.0)
	var line := PackedVector2Array([Vector2(-half, 0.0), Vector2(half, 0.0)])
	for n: int in 9:
		line.append(Vector2(cos(PI * n / 8.0) * half, spring + sin(PI * n / 8.0) * (high - spring)))
	for n: int in range(1, line.size() - 1):
		ParkMesh.triangle(parts.stone, LandmarkParts.up(at + way * line[0].x, foot + line[0].y), LandmarkParts.up(at + way * line[n].x, foot + line[n].y), LandmarkParts.up(at + way * line[n + 1].x, foot + line[n + 1].y), LandmarkParts.up(out, 0.0), colour)
