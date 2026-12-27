class_name RideMap
extends RefCounted
## The map of one ride, behind typed calls: maps share no base class.

var node: Node3D ## the map itself; add it to the tree before asking it anything
var info: MapCatalog.Info


## standing: the map's node when it is in the world already; left out, a new one is made.
func _init(id: StringName, standing: Node3D = null) -> void:
	info = MapCatalog.info(id)
	if info == null:
		push_warning("Unknown map '%s', using the test park" % id)
		info = MapCatalog.info(MapCatalog.TEST_PARK)
	node = standing if standing != null else info.make.call()


func height_at(at: Vector3) -> float:
	return node.call(&"height_at", at)


func normal_at(at: Vector3) -> Vector3:
	return node.call(&"normal_at", at)


func surface_at(at: Vector3) -> SurfaceSpec:
	return node.call(&"surface_at", at)


func spawn_transform() -> Transform3D:
	return node.call(&"spawn_transform")


func zones() -> Array[StringName]:
	return node.call(&"zones")


## In world space.
func zone_center(zone: StringName) -> Vector3:
	var at: Vector3 = node.call(&"zone_center", zone)
	# The test park answers in its own space, Mai Mahiu in the world's.
	return node.to_global(at) if node is TestPark else at


func has_trail() -> bool:
	return info.has_trail


func trail() -> Curve3D:
	return node.call(&"trail")


func shortcuts() -> Array[Curve3D]:
	var none: Array[Curve3D] = []
	return node.call(&"shortcuts") if node.has_method(&"shortcuts") else none


func half_width(offset: float) -> float:
	return node.call(&"trail_half_width", offset) if node.has_method(&"trail_half_width") else 2.0


## Whether a position is over the map, at least margin metres inside its edge.
func inside(at: Vector3, margin: float) -> bool:
	var local: Vector3 = node.to_local(at)
	return absf(local.x) < info.half_size.x - margin and absf(local.z) < info.half_size.y - margin
