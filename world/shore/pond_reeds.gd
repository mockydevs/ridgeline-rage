class_name PondReeds
extends Node3D
## Papyrus in the shallows of the small ponds, dams and rivers of a place, in some stretches of the shore and not in others.
## Along a lake ShoreLife grows it.

const CHUNK: float = 48.0 ## m, one MultiMesh
const NEAR: float = 65.0 ## m up to which every stem is drawn
const FAR: float = 420.0
const MOST: int = 1100 ## clumps in one pond
const BARE: Array[StringName] = [&"tarmac", &"dry_murram", &"gravel"] ## roads and trails


## share: of the shore that has any, 0 to 1. Null where there is none.
static func put_on(region: RegionMap, share: float, rivers: Array[Dictionary] = []) -> PondReeds:
	var ponds: Array[Dictionary] = region.ponds().filter(func(pond: Dictionary) -> bool: return not pond["lake"])
	ponds.append_array(rivers)
	if ponds.is_empty() or share <= 0.0:
		return null
	var made := PondReeds.new()
	made.name = "PondReeds"
	made._show(plan(region, ponds, share))
	region.add_child(made)
	return made


## Where they stand: Vector2i, squares of CHUNK -> Array[Transform3D].
static func plan(region: RegionMap, ponds: Array[Dictionary], share: float) -> Dictionary:
	var noise := FastNoiseLite.new()
	noise.seed = hash(region.id)
	noise.frequency = 0.03
	var random := RandomNumberGenerator.new()
	var chunks: Dictionary = {}
	var edge: Vector2 = region.extent() * 0.5 - Vector2.ONE * 18.0
	for n: int in ponds.size():
		random.seed = hash(Vector2i(n, 77))
		var ring: PackedVector2Array = ponds[n]["ring"]
		var level: float = ponds[n]["level"]
		var left: int = MOST
		var first: int = random.randi() % ring.size() # a big one is not full before the last side has any
		for step: int in ring.size():
			var spot: int = (first + step * 7) % ring.size() if ring.size() % 7 != 0 else (first + step) % ring.size()
			var a: Vector2 = ring[spot]
			if ponds[n].has("levels"):
				level = ponds[n]["levels"][spot] # a river falls
			if absf(a.x) > edge.x or absf(a.y) > edge.y or left <= 0:
				continue
			var thick: float = noise.get_noise_2d(a.x, a.y) * 1.3 + 0.5 - (1.0 - share)
			if thick < 0.0:
				continue
			for k: int in 3 + roundi(thick * 20.0):
				var at: Vector2 = a + Vector2.from_angle(random.randf() * TAU) * sqrt(random.randf()) * (1.8 + thick * 3.0)
				var deep: float = level - region.height_at(Vector3(at.x, 0.0, at.y))
				if deep < -0.12 or deep > 0.9 or StringName(region.surface_at(Vector3(at.x, 0.0, at.y)).id) in BARE:
					continue
				var size: float = random.randf_range(0.65, 1.1)
				var key := Vector2i((at / CHUNK).floor())
				if not chunks.has(key):
					chunks[key] = [] as Array[Transform3D]
				(chunks[key] as Array[Transform3D]).append(Transform3D(Basis(Vector3.UP, random.randf() * TAU).scaled(Vector3(size, size * random.randf_range(0.9, 1.15), size)),
						Vector3(at.x, level - clampf(deep, -0.12, 0.5), at.y)))
				left -= 1
	return chunks


func _show(chunks: Dictionary) -> void:
	for key: Vector2i in chunks:
		for far: bool in [false, true]:
			var places: Array[Transform3D] = chunks[key]
			var multi := MultiMesh.new()
			multi.transform_format = MultiMesh.TRANSFORM_3D
			multi.mesh = ShoreMeshes.papyrus(far)
			multi.instance_count = places.size()
			for n: int in places.size():
				multi.set_instance_transform(n, places[n])
			var shown := MultiMeshInstance3D.new()
			shown.multimesh = multi
			shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			shown.visibility_range_begin = NEAR if far else 0.0
			shown.visibility_range_end = FAR if far else NEAR
			add_child(shown)
