class_name ParkLife
extends Node3D
## The park's animals: builds the groups the camera comes near, one animal a frame, frees those left
## far behind, and gives vehicles something solid to hit.

signal strikes(at: Vector3, from: Vector3)

const BUILD_WITHIN: float = 380.0
const FREE_BEYOND: float = 520.0
const SOLID_WITHIN: float = 60.0
const LAYER: int = 2 ## as traffic: what bikes, cars and walkers collide with

var map: RideMap
var watch: Callable ## () -> Array of {"at": Vector3, "speed": float, "on_foot": bool}
var eye: Callable ## () -> Vector3; the camera when not set
var in_road: PackedVector3Array = [] ## where animals are crossing a road: the traffic waits for them
var groups: Array[WildGroup] = [] ## one per definition, null while it is not built

var _defs: Array = []
var _seed: int = 0
var _bodies: Dictionary = {} ## WildAnimal -> AnimatableBody3D
var _link: float = 0.0
var _sort: float = 0.0


func setup(p_map: RideMap, p_groups: Array, p_seed: int) -> void:
	map = p_map
	_defs = p_groups
	_seed = p_seed
	groups.resize(_defs.size())


## With the picture, not with the 120 physics steps a second: half the work, and as smooth.
func _process(delta: float) -> void:
	step(minf(delta, 0.1))


func step(delta: float) -> void:
	var seen: Vector3 = Vector3.ZERO
	var camera: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	if eye.is_valid():
		seen = eye.call()
	elif camera != null:
		seen = camera.global_position
	else:
		return
	var visitors: Array = watch.call() if watch.is_valid() else []
	var built: bool = false
	_link -= delta
	for i: int in _defs.size():
		var group: WildGroup = groups[i]
		var at: Vector2 = group.centre() if group != null else Vector2(_defs[i]["at"][0], _defs[i]["at"][1])
		var d: float = at.distance_to(Vector2(seen.x, seen.z))
		if group == null:
			if d >= BUILD_WITHIN:
				continue
			group = WildGroup.new()
			group.standalone = false
			group.setup(map, _defs[i], hash([_seed, i]))
			group.strikes.connect(func(where: Vector3, from: Vector3) -> void: strikes.emit(where, from))
			add_child(group)
			groups[i] = group
		elif d > FREE_BEYOND:
			_free_group(group)
			groups[i] = null
			continue
		if not built:
			built = group.build_next()
		group.step(delta, visitors, seen)
	if _link <= 0.0:
		_link = 1.0
		_introduce()
	_sort -= delta
	if _sort <= 0.0:
		_sort = 0.1
		_solidify(seen, visitors)
		in_road.clear()
		for group: WildGroup in groups:
			if group != null:
				in_road.append_array(group.in_road())
	for animal: WildAnimal in _bodies:
		_carry(animal)


## Tells each group who else is close enough to bump into.
func _introduce() -> void:
	for group: WildGroup in groups:
		if group == null:
			continue
		group.everyone.assign(group.animals)
		for other: WildGroup in groups:
			if other != null and other != group and other.centre().distance_to(group.centre()) < 40.0:
				group.everyone.append_array(other.animals)


func _free_group(group: WildGroup) -> void:
	for animal: WildAnimal in group.animals:
		_unbody(animal)
	for other: WildGroup in groups:
		if other != null:
			# Only those who leave are forgotten; the herds nearby still see each other.
			other.everyone = other.everyone.filter(func(animal: WildAnimal) -> bool: return animal not in group.animals)
	group.everyone.clear()
	group.animals.clear()
	group.minds.clear()
	remove_child(group)
	group.queue_free()


func _unbody(animal: WildAnimal) -> void:
	if _bodies.has(animal):
		var body: AnimatableBody3D = _bodies[animal]
		remove_child(body)
		body.queue_free()
		_bodies.erase(animal)


func _solidify(seen: Vector3, visitors: Array) -> void:
	for group: WildGroup in groups:
		if group == null:
			continue
		for animal: WildAnimal in group.animals:
			var near: bool = animal.spot.distance_to(Vector2(seen.x, seen.z)) < SOLID_WITHIN
			for visitor: Dictionary in visitors:
				near = near or animal.spot.distance_to(Vector2(visitor["at"].x, visitor["at"].z)) < SOLID_WITHIN
			if not near:
				_unbody(animal)
				continue
			if not _bodies.has(animal):
				_bodies[animal] = _body(animal)


## Keeps its body where it is, and lower when it is down.
func _carry(animal: WildAnimal) -> void:
	var body: AnimatableBody3D = _bodies[animal]
	if body.transform != animal.transform:
		body.transform = animal.transform
	var shape := body.get_child(0) as CollisionShape3D
	var tall: float = float(WildAnimal.info_of(animal.kind)["sizes"]["shoulder_height"]) * animal.scaled
	var up: float = tall * (1.0 - 0.18 * animal.level()) - animal.width * 0.5
	if absf(shape.position.y - up) > 0.01:
		shape.position.y = up


func _body(animal: WildAnimal) -> AnimatableBody3D:
	var body := AnimatableBody3D.new()
	body.collision_layer = LAYER
	body.collision_mask = 0
	body.sync_to_physics = false
	body.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	body.set_meta(&"animal", animal)
	var capsule := CapsuleShape3D.new()
	capsule.radius = animal.width * 0.5
	capsule.height = animal.length
	var shape := CollisionShape3D.new()
	shape.shape = capsule
	shape.rotation.x = PI * 0.5  # lying along the body
	body.add_child(shape)
	body.transform = animal.transform
	add_child(body)
	return body


## The animal within radius of a point, or null.
func hits(at: Vector3, radius: float) -> WildAnimal:
	var point := Vector2(at.x, at.z)
	var best: WildAnimal = null
	var closest: float = radius
	for group: WildGroup in groups:
		if group == null:
			continue
		for animal: WildAnimal in group.animals:
			if animal.spot.distance_squared_to(point) > 25.0 + radius * radius or absf(at.y - animal.position.y) > 2.5:
				continue
			var along: Vector2 = animal.forward() * maxf(animal.length * 0.5 - animal.width * 0.5, 0.0)
			var on: Vector2 = Geometry2D.get_closest_point_to_segment(point, animal.spot - along, animal.spot + along)
			var gap: float = on.distance_to(point) - animal.width * 0.5
			if gap <= closest:
				closest = gap
				best = animal
	return best
