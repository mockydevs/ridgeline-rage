class_name ShoreLife
extends Node3D
## What grows and lives along the water of a place: papyrus, trees the lake has drowned, hippos and flocks of
## birds. Told what and where by "shore" in its place.json; the shore itself is that of the map's lake or dams.

const CHUNK: float = 48.0 ## m, one MultiMesh of papyrus
const NEAR: float = 65.0 ## m up to which every stem is drawn
const FAR: float = 900.0

var map: RideMap
var watch: Callable ## as ParkLife's
var flocks: Array[Flock] = []
var perches := PackedVector3Array() ## on the drowned trees

var _region: RegionMap
var _level: float = 0.0
var _rings: Array[PackedVector2Array] = [] # the shores of its lakes, or of a dam where there is none
var _rng := RandomNumberGenerator.new()


func setup(p_map: RideMap, rules: Dictionary) -> void:
	map = p_map
	_region = map.node as RegionMap
	_rng.seed = int(rules.get("seed", 1))
	for pond: Dictionary in _region.ponds():
		if pond["lake"]:
			_rings.append(pond["ring"])
			_level = pond["level"]
	if _rings.is_empty() and not _region.ponds().is_empty():
		_rings.append(_region.ponds()[0]["ring"])
		_level = _region.ponds()[0]["level"]
	if _rings.is_empty():
		push_error("ShoreLife: %s has no water" % _region.id)
		return
	var open: Array[Vector3] = [] # x, z, radius without papyrus
	for flock: Dictionary in rules.get("flocks", []):
		if flock["kind"] == "flamingo" or flock["kind"] == "pelican" and not flock.get("air", false):
			open.append(Vector3(flock["at"][0], flock["at"][1], float(flock["spread"]) * 0.8))
	for gap: Array in rules.get("open", []):
		open.append(Vector3(gap[0], gap[1], gap[2]))
	_drown_trees(rules.get("drowned", []))
	if rules.has("papyrus"):
		_grow_papyrus(float(rules["papyrus"]), open)
	for pool: Dictionary in rules.get("hippos", []):
		_put_hippos(pool)
	for flock: Dictionary in rules.get("flocks", []):
		_put_flock(flock)


func _process(delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera != null:
		step(minf(delta, 0.1), camera.global_position)


func step(delta: float, eye: Vector3) -> void:
	var visitors: Array = watch.call() if watch.is_valid() else []
	for flock: Flock in flocks:
		flock.step(delta, visitors, eye)


func water_level() -> float:
	return _level


## How deep the water is, below 0 on land.
func depth(x: float, z: float) -> float:
	return _level - _region.height_far(x, z)


func _inside(x: float, z: float) -> bool:
	return absf(x) < _region.extent().x * 0.5 - 18.0 and absf(z) < _region.extent().y * 0.5 - 18.0


## Places round a middle where the water is as deep as it should be.
func _spots(at: Array, spread: float, count: int, deep: Array, afloat: bool, apart: float) -> PackedVector3Array:
	var found := PackedVector3Array()
	for attempt: int in count * 60:
		if found.size() >= count:
			break
		var turn: float = _rng.randf() * TAU
		var out: float = sqrt(_rng.randf()) * spread
		var x: float = float(at[0]) + cos(turn) * out
		var z: float = float(at[1]) + sin(turn) * out
		var d: float = depth(x, z)
		if not _inside(x, z) or d < float(deep[0]) or d > float(deep[1]) or d < 0.0 and _region.bush_cover(Vector3(x, 0.0, z)) > 0.5:
			continue
		var spot := Vector3(x, _level if afloat else _level - d, z)
		var free: bool = true
		for other: Vector3 in found:
			if other.distance_squared_to(spot) < apart * apart:
				free = false
				break
		if free:
			found.append(spot)
	return found


## The nearest point of the shore.
func shore_at(x: float, z: float) -> Vector2:
	var best := Vector2.INF
	for ring: PackedVector2Array in _rings:
		for point: Vector2 in ring:
			if point.distance_squared_to(Vector2(x, z)) < best.distance_squared_to(Vector2(x, z)):
				best = point
	return best


## Open water some way out from a point of the shore.
func _off_shore(at: Vector2, far: float) -> Vector3:
	var best := Vector3(at.x, _level, at.y)
	var most: float = -INF
	for k: int in 16:
		var to: Vector2 = at + Vector2.from_angle(TAU * k / 16.0) * far
		var wet: float = 0.0
		for part: float in [0.3, 0.6, 1.0, 1.5]:
			var on: Vector2 = at.lerp(to, part)
			wet += clampf(depth(on.x, on.y), -1.0, 1.0)
		if wet > most:
			most = wet
			best = Vector3(to.x, _level, to.y)
	return best


func _put_flock(rules: Dictionary) -> void:
	var kind := StringName(rules["kind"])
	var ways: Dictionary = Flock.WAYS[kind]
	var count: int = int(rules["count"])
	var at: Array = rules["at"]
	var spots := PackedVector3Array()
	if rules.get("air", false):
		for n: int in count:
			spots.append(Vector3(at[0], _level, at[1]))
	elif kind == &"cormorant" or kind == &"fish_eagle":
		var free: Array = Array(perches)
		var here := Vector2(at[0], at[1])
		free = free.filter(func(p: Vector3) -> bool: return Vector2(p.x, p.z).distance_to(here) < float(rules["spread"]))
		while spots.size() < count and not free.is_empty():
			var pick: Vector3 = free.pop_at(_rng.randi_range(0, free.size() - 1))
			spots.append(pick)
			perches.remove_at(perches.find(pick))
	else:
		spots = _spots(at, float(rules["spread"]), count, ways["wade"], ways.has("swim"), 1.1 if kind == &"pelican" else 0.55)
	if spots.is_empty():
		push_warning("ShoreLife: no room for %s at %s" % [kind, at])
		return
	var flock := Flock.new()
	flock.name = String(kind).to_pascal_case()
	add_child(flock, true)
	var over: Vector3 = Vector3(at[0], _level, at[1]) if rules.get("air", false) else _off_shore(shore_at(at[0], at[1]), 110.0)
	flock.setup(kind, spots, _level, over, _rng.randi(), rules.get("air", false))
	flocks.append(flock)


func _multi(mesh: Mesh, places: Array[Transform3D], colours: PackedColorArray = []) -> MultiMeshInstance3D:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_custom_data = not colours.is_empty()
	multi.mesh = mesh
	multi.instance_count = places.size()
	for n: int in places.size():
		multi.set_instance_transform(n, places[n])
		if not colours.is_empty():
			multi.set_instance_custom_data(n, colours[n])
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multi
	add_child(instance)
	return instance


func _put_hippos(rules: Dictionary) -> void:
	var places: Array[Transform3D] = []
	var own: PackedColorArray = []
	for spot: Vector3 in _spots(rules["at"], float(rules["spread"]), int(rules["count"]), [1.0, 9.0], true, 3.6):
		places.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * _rng.randf_range(0.75, 1.05)), spot))
		own.append(Color(_rng.randf(), 0.0, 0.0, 0.0))
	if not places.is_empty():
		var pod: MultiMeshInstance3D = _multi(ShoreMeshes.hippo(), places, own)
		pod.name = "Hippos"
		pod.visibility_range_end = 450.0


## A belt of papyrus standing in the shallows, thick in some stretches and missing in others.
func _grow_papyrus(share: float, open: Array[Vector3]) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = int(_rng.seed)
	noise.frequency = 0.011
	var chunks: Dictionary = {}
	var edges: Array[PackedVector2Array] = []
	for ring: PackedVector2Array in _rings:
		for n: int in ring.size():
			edges.append(PackedVector2Array([ring[n], ring[(n + 1) % ring.size()]]))
	for edge: PackedVector2Array in edges:
		var a: Vector2 = edge[0]
		var b: Vector2 = edge[1]
		if not _inside(a.x, a.y) or not _inside(b.x, b.y) or a.distance_to(b) > 30.0:
			continue
		var side: Vector2 = (b - a).orthogonal().normalized()
		if depth(a.x + side.x * 6.0, a.y + side.y * 6.0) < depth(a.x - side.x * 6.0, a.y - side.y * 6.0):
			side = -side
		var thick: float = noise.get_noise_2d(a.x, a.y) * 0.5 + 0.5 - (1.0 - share)
		if thick < 0.0:
			continue
		for k: int in ceili(a.distance_to(b) * (3.0 + thick * 7.0)):
			var at: Vector2 = a.lerp(b, _rng.randf()) + side * _rng.randf_range(-0.8, 3.0 + thick * 14.0)
			if open.any(func(gap: Vector3) -> bool: return at.distance_to(Vector2(gap.x, gap.y)) < gap.z):
				continue
			var d: float = depth(at.x, at.y)
			if d < -0.35 or d > 1.45:
				continue
			var key := Vector2i(floori(at.x / CHUNK), floori(at.y / CHUNK))
			if not chunks.has(key):
				chunks[key] = [] as Array[Transform3D]
			var size: float = _rng.randf_range(0.8, 1.25)
			(chunks[key] as Array[Transform3D]).append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(size, size * _rng.randf_range(0.9, 1.15), size)),
					Vector3(at.x, _level - clampf(d, -0.35, 0.5), at.y)))
	for key: Vector2i in chunks:
		var places: Array[Transform3D] = chunks[key]
		var close: MultiMeshInstance3D = _multi(ShoreMeshes.papyrus(), places)
		close.name = "Papyrus_%d_%d" % [key.x, key.y]
		close.visibility_range_end = NEAR
		close.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var far: MultiMeshInstance3D = _multi(ShoreMeshes.papyrus(true), places)
		far.name = "PapyrusFar_%d_%d" % [key.x, key.y]
		far.visibility_range_begin = NEAR
		far.visibility_range_end = FAR
		far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Trees that stood on the shore before the lake rose: bare, in the water, and where the birds sit.
func _drown_trees(stands: Array) -> void:
	if stands.is_empty():
		return
	var info: Dictionary = PlantLibrary.scene_info(&"dead_tree")
	var mesh: Mesh = info["meshes"][0]
	var tops: PackedVector3Array = _tops(mesh)
	# A stand each: how far off they are drawn is measured from the middle of what is drawn together.
	for stand: Dictionary in stands:
		var places: Array[Transform3D] = []
		for spot: Vector3 in _spots(stand["at"], float(stand["spread"]), int(stand["count"]), [0.35, 9.0], false, 7.0):
			var place := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * _rng.randf_range(0.8, 1.3)), spot + Vector3.DOWN * 0.15)
			places.append(place)
			for top: Vector3 in tops:
				perches.append(place * top)
		if not places.is_empty():
			var trees: MultiMeshInstance3D = _multi(mesh, places)
			trees.name = "Drowned"
			trees.visibility_range_end = 1200.0


## Points high up on the branches, apart from one another.
static func _tops(mesh: Mesh) -> PackedVector3Array:
	var all := PackedVector3Array()
	for surface: int in mesh.get_surface_count():
		all.append_array(mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX])
	var sorted: Array = Array(all)
	sorted.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.y > b.y)
	var found := PackedVector3Array()
	for point: Vector3 in sorted:
		if found.size() >= 7 or point.y < sorted[0].y * 0.55:
			break
		var free: bool = true
		for other: Vector3 in found:
			free = free and Vector2(other.x, other.z).distance_to(Vector2(point.x, point.z)) > 0.7
		if free:
			found.append(point)
	return found
