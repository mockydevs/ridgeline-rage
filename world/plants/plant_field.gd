class_name PlantField
extends Node3D
## Draws many plants and rocks: MultiMesh chunks with three distance levels (the far one merged
## across kinds), and collision for trees and boulders only near bikes.
##
## Setup: add the node, call set_instances() once per kind, then set_bikes() with the bike nodes
## (or put them in the "bikes" group). Transforms are in this node's space, y up, uniform scale.

const COLLISION_RADIUS: float = 30.0
const COLLISION_KEEP: float = 40.0
const HASH_CELL: float = 16.0
const PUSH_RADIUS: float = 1.3
const COLLISION_INTERVAL: float = 0.2
const SHOWS_WIDE: float = 1.5 ## m round the line of sight in which leaves give way
const SHOWS_HIGH: float = 0.9 ## m above the origin of the one followed that the line goes to
## Godot treats a margin as hysteresis and draws nothing at all for a chunk first seen inside it, so
## a camera that cuts or a rider who spawns there would find holes in the bush. Keep it at zero.
const LEVEL_MARGIN: float = 0.0
const SMALL_LAYER: int = 1 << 1 ## the visual layer of grass and other low growth

## Multiplies every level distance; lower it for weak machines.
@export var detail_scale: float = 1.0
## Turn off on a headless server or for a purely decorative backdrop.
@export var collision_enabled: bool = true

## Whom the camera follows, as plant_clear.gdshaderinc has it; w is 0 for nobody.
static var shows := Vector4.ZERO

var _bikes: Array[Node3D] = []
var _nodes: Dictionary = {} # kind -> Array[MultiMeshInstance3D]
var _placed: Dictionary = {} # kind -> Array[Transform3D]
var _solids: Dictionary = {} # Vector2i cell -> Array of [kind, index, Transform3D]
var _owners: Dictionary = {} # owner -> Array of the cells it added solids to
var _bodies: Dictionary = {} # [kind, index] -> StaticBody3D
var _shapes: Dictionary = {} # [kind, scale step] -> Shape3D
var _cards: Dictionary = {} # kind -> {group -> far card entries}
var _merged: Dictionary = {} # group -> MultiMeshInstance3D
var _stale: Dictionary = {} # groups to merge again
var _cell_heights: Dictionary = {}
var _queued: bool = false
var _timer: float = 0.0


func set_bikes(bikes: Array[Node3D]) -> void:
	_bikes = bikes.duplicate()


## colours: rgb multiplies the plant's colour, alpha 1 is clean and 0 is fully dusty.
## Without colours each plant gets a small variation that depends only on where it stands.
func set_instances(kind: StringName, transforms: Array[Transform3D], colours := PackedColorArray()) -> void:
	_clear_kind(kind)
	var info: Dictionary = PlantLibrary.scene_info(kind)
	if info.is_empty() or transforms.is_empty():
		return
	var category: StringName = info["category"]
	var chunk: float = _chunk_size(category)
	var groups: Dictionary = {}
	for i: int in transforms.size():
		var origin: Vector3 = transforms[i].origin
		var key: Vector2i = Vector2i(floori(origin.x / chunk), floori(origin.z / chunk))
		if not groups.has(key):
			groups[key] = []
		(groups[key] as Array).append(i)
	var meshes: Array[Mesh] = info["meshes"]
	var distances: Array[float] = info["distances"]
	var board: Dictionary = info["billboard"]
	var created: Array[MultiMeshInstance3D] = []
	var cards: Dictionary = {} # group key -> Array of [transform, colour, slot]
	for key: Vector2i in groups:
		var members: Array = groups[key]
		var centre: Vector3 = _cell_centre(chunk, key, transforms[members[0]].origin.y)
		var begin: float = 0.0
		for level: int in 3:
			var end: float = distances[level] * detail_scale
			if level == 2 and not board.is_empty():
				# Far cards of every kind are drawn together, one call for each chunk.
				var group: Array = [chunk, key, begin, end]
				if not cards.has(group):
					cards[group] = []
				for i: int in members:
					var colour: Color = colours[i] if i < colours.size() else default_colour(transforms[i].origin)
					(cards[group] as Array).append([transforms[i], colour, int(board["slot"])])
				continue
			var multimesh: MultiMesh = MultiMesh.new()
			multimesh.transform_format = MultiMesh.TRANSFORM_3D
			multimesh.use_custom_data = true
			multimesh.mesh = meshes[level]
			multimesh.instance_count = members.size()
			for n: int in members.size():
				var i: int = members[n]
				var local: Transform3D = transforms[i]
				local.origin -= centre
				multimesh.set_instance_transform(n, local)
				var colour: Color = colours[i] if i < colours.size() else default_colour(transforms[i].origin)
				multimesh.set_instance_custom_data(n,
						Color(colour.r - 1.0, colour.g - 1.0, colour.b - 1.0, 1.0 - colour.a))
			var node: MultiMeshInstance3D = _make_chunk("%s_%d_%d_%s" % [kind, key.x, key.y,
					PlantLibrary.LEVELS[level]], multimesh, chunk, centre, begin, end)
			node.cast_shadow = _shadow(category, level, info["height"])
			# Too small to matter in a mirror, and many: the mirrors' cameras leave this layer out.
			if category == &"grass" or category == &"ground" or info["height"] < 0.6:
				node.layers = SMALL_LAYER
			var lump: bool = (level == 0 and category == &"bush") or (level == 1 and category == &"tree")
			if lump and node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON and not board.is_empty():
				# Alpha-tested leaves are dear in every shadow cascade: a small solid lump casts instead,
				# for a tree only where its crown is.
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var proxy: MultiMesh = MultiMesh.new()
				proxy.transform_format = MultiMesh.TRANSFORM_3D
				proxy.mesh = PlantLibrary.shadow_mesh(kind) if category == &"bush" else PlantLibrary.crown_shadow(kind)
				proxy.instance_count = members.size()
				for n: int in members.size():
					proxy.set_instance_transform(n, multimesh.get_instance_transform(n))
				var shade: MultiMeshInstance3D = _make_chunk("%s_%d_%d_shadow" % [kind, key.x, key.y], proxy,
						chunk, centre, begin, end)
				shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				created.append(shade)
			begin = end
			created.append(node)
	_nodes[kind] = created
	_cards[kind] = cards
	_placed[kind] = transforms.duplicate()
	for group: Array in cards:
		_stale[group] = true
	_queue_cards()
	var collision: Dictionary = info["collision"]
	if collision["shape"] != null:
		for i: int in transforms.size():
			var origin: Vector3 = transforms[i].origin
			var cell: Vector2i = Vector2i(floori(origin.x / HASH_CELL), floori(origin.z / HASH_CELL))
			if not _solids.has(cell):
				_solids[cell] = []
			(_solids[cell] as Array).append([kind, i, transforms[i]])


func _queue_cards() -> void:
	if not _queued:
		_queued = true
		build_cards.call_deferred()


## Merges the far cards of all kinds that share a chunk and a distance. Runs by itself after
## set_instances(); call it to have them at once.
func build_cards() -> void:
	_queued = false
	for group: Array in _stale:
		var old: MultiMeshInstance3D = _merged.get(group)
		if old != null:
			remove_child(old)
			old.queue_free()
			_merged.erase(group)
		var entries: Array = []
		for kind: StringName in _cards:
			entries.append_array((_cards[kind] as Dictionary).get(group, []))
		if entries.is_empty():
			continue
		var chunk: float = group[0]
		var key: Vector2i = group[1]
		var centre: Vector3 = _cell_centre(chunk, key, 0.0)
		var multimesh: MultiMesh = MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_custom_data = true
		multimesh.mesh = PlantLibrary.card_mesh()
		multimesh.instance_count = entries.size()
		for n: int in entries.size():
			var local: Transform3D = entries[n][0]
			local.origin -= centre
			multimesh.set_instance_transform(n, local)
			var colour: Color = entries[n][1]
			multimesh.set_instance_custom_data(n,
					Color(colour.r - 1.0, colour.g - 1.0, colour.b - 1.0, float(entries[n][2]) + 1.0))
		var node: MultiMeshInstance3D = _make_chunk("cards_%d_%d_%d" % [key.x, key.y, roundi(group[3])],
				multimesh, chunk, centre, group[2], group[3])
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_merged[group] = node
	_stale.clear()


## Every level of a cell shares one centre and one box, because Godot measures the distance
## ranges from the middle of the box: levels with different ones would overlap or leave holes.
func _cell_centre(chunk: float, key: Vector2i, height: float) -> Vector3:
	var cell: Array = [chunk, key]
	if not _cell_heights.has(cell):
		_cell_heights[cell] = height
	return Vector3((key.x + 0.5) * chunk, _cell_heights[cell], (key.y + 0.5) * chunk)


func _make_chunk(label: String, multimesh: MultiMesh, chunk: float, centre: Vector3, begin: float,
		end: float) -> MultiMeshInstance3D:
	var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
	node.name = label
	node.multimesh = multimesh
	node.position = centre
	var half: float = chunk * 0.5 + 8.0
	node.custom_aabb = AABB(Vector3(-half, -30.0, -half), Vector3(half * 2.0, 60.0, half * 2.0))
	node.visibility_range_begin = begin
	node.visibility_range_end = end
	node.visibility_range_begin_margin = LEVEL_MARGIN if begin > 0.0 else 0.0
	node.visibility_range_end_margin = LEVEL_MARGIN
	add_child(node)
	return node


static func default_colour(origin: Vector3) -> Color:
	var a: float = fposmod(sin(origin.x * 12.9898 + origin.z * 78.233) * 43758.5453, 1.0)
	var b: float = fposmod(sin(origin.x * 39.3468 + origin.z * 11.135) * 24634.6345, 1.0)
	var light: float = 0.86 + 0.26 * a
	var warm: float = (b - 0.5) * 0.14
	return Color(light * (1.0 + warm), light, light * (1.0 - warm), 1.0)


## The transforms last given for a kind. A headless server keeps no MultiMesh data, so ask here.
func instances(kind: StringName) -> Array[Transform3D]:
	var list: Array[Transform3D] = []
	list.assign(_placed.get(kind, []))
	return list


## Trunks and boulders that someone else draws: list holds [kind, Transform3D]. They get bodies
## near bikes like the field's own, until remove_solids() is called with the same owner.
func add_solids(owner_key: Variant, list: Array) -> void:
	remove_solids(owner_key)
	var cells: Dictionary = {}
	for i: int in list.size():
		var at: Transform3D = list[i][1]
		var cell: Vector2i = Vector2i(floori(at.origin.x / HASH_CELL), floori(at.origin.z / HASH_CELL))
		if not _solids.has(cell):
			_solids[cell] = []
		(_solids[cell] as Array).append([list[i][0], [owner_key, i], at])
		cells[cell] = true
	_owners[owner_key] = cells.keys()


func remove_solids(owner_key: Variant) -> void:
	for cell: Vector2i in _owners.get(owner_key, []):
		var kept: Array = []
		for entry: Array in _solids[cell]:
			if entry[1] is Array and entry[1][0] == owner_key:
				var key: Array = [entry[0], entry[1]]
				if _bodies.has(key):
					(_bodies[key] as StaticBody3D).queue_free()
					_bodies.erase(key)
			else:
				kept.append(entry)
		_solids[cell] = kept
	_owners.erase(owner_key)


## Creates and removes collision bodies around the given points (in global space).
func refresh_collision(points: PackedVector3Array) -> void:
	if not collision_enabled:
		return
	var here: PackedVector3Array = PackedVector3Array()
	var inverse: Transform3D = global_transform.affine_inverse() if is_inside_tree() else transform.affine_inverse()
	for point: Vector3 in points:
		here.append(inverse * point)
	var reach: int = ceili(COLLISION_RADIUS / HASH_CELL)
	for point: Vector3 in here:
		var home: Vector2i = Vector2i(floori(point.x / HASH_CELL), floori(point.z / HASH_CELL))
		for x: int in range(home.x - reach, home.x + reach + 1):
			for y: int in range(home.y - reach, home.y + reach + 1):
				for entry: Array in _solids.get(Vector2i(x, y), []):
					var at: Transform3D = entry[2]
					var key: Array = [entry[0], entry[1]]
					if not _bodies.has(key) and _flat_distance(at.origin, point) <= COLLISION_RADIUS:
						_bodies[key] = _make_body(entry[0], at)
	for key: Array in _bodies.keys():
		var body: StaticBody3D = _bodies[key]
		var wanted: bool = false
		for point: Vector3 in here:
			if _flat_distance(body.position, point) <= COLLISION_KEEP:
				wanted = true
				break
		if not wanted:
			body.queue_free()
			_bodies.erase(key)


func body_count() -> int:
	return _bodies.size()


func _physics_process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = COLLISION_INTERVAL
	var points: PackedVector3Array = PackedVector3Array()
	for bike: Node3D in _tracked():
		points.append(bike.global_position)
	refresh_collision(points)


func _process(_delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	_show_followed(camera as ChaseCamera)
	if camera == null:
		return
	var bikes: Array[Node3D] = _tracked()
	if bikes.is_empty():
		return
	# Only the four bikes nearest the viewer bend the grass.
	var eye: Vector3 = camera.global_position
	bikes.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return a.global_position.distance_squared_to(eye) < b.global_position.distance_squared_to(eye))
	var pushers: PackedVector4Array = PackedVector4Array()
	for i: int in mini(bikes.size(), PlantLibrary.MAX_PUSHERS):
		var at: Vector3 = bikes[i].global_position
		pushers.append(Vector4(at.x, at.y, at.z, PUSH_RADIUS))
	PlantLibrary.set_pushers(pushers)


## A camera that is steered by others for the moment, from a seat or on foot, follows nobody.
func _show_followed(camera: ChaseCamera) -> void:
	var now := Vector4.ZERO
	if camera != null and camera.is_processing() and is_instance_valid(camera.target):
		var at: Vector3 = camera.target.global_position
		now = Vector4(at.x, at.y + SHOWS_HIGH, at.z, SHOWS_WIDE)
	if now != shows:
		shows = now
		RenderingServer.global_shader_parameter_set(&"plants_show", now)


func _exit_tree() -> void:
	_show_followed(null)


func _tracked() -> Array[Node3D]:
	var list: Array[Node3D] = []
	for bike: Node3D in _bikes:
		if is_instance_valid(bike) and bike.is_inside_tree():
			list.append(bike)
	if _bikes.is_empty() and is_inside_tree():
		for node: Node in get_tree().get_nodes_in_group(&"bikes"):
			if node is Node3D:
				list.append(node)
	return list


func _make_body(kind: StringName, at: Transform3D) -> StaticBody3D:
	var collision: Dictionary = PlantLibrary.scene_info(kind)["collision"]
	# Plants may be taller or squatter than they grew; the solid follows their width.
	var size: float = at.basis.get_scale().x
	var step: int = maxi(1, roundi(size * 20.0))
	var key: Array = [kind, step]
	if not _shapes.has(key):
		_shapes[key] = _scaled_shape(collision["shape"], step / 20.0)
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.transform = Transform3D(at.basis.orthonormalized(), at.origin)
	var node: CollisionShape3D = CollisionShape3D.new()
	node.shape = _shapes[key]
	node.position = (collision["offset"] as Vector3) * (step / 20.0)
	body.add_child(node)
	add_child(body)
	return body


## Physics engines dislike scaled collision nodes, so the shape itself is resized.
static func _scaled_shape(shape: Shape3D, size: float) -> Shape3D:
	if shape is CylinderShape3D:
		var cylinder: CylinderShape3D = CylinderShape3D.new()
		cylinder.radius = (shape as CylinderShape3D).radius * size
		cylinder.height = (shape as CylinderShape3D).height * size
		return cylinder
	var scaling: Transform3D = Transform3D(Basis.from_scale(Vector3.ONE * size), Vector3.ZERO)
	if shape is ConvexPolygonShape3D:
		var convex: ConvexPolygonShape3D = ConvexPolygonShape3D.new()
		convex.points = scaling * (shape as ConvexPolygonShape3D).points
		return convex
	var trimesh: ConcavePolygonShape3D = ConcavePolygonShape3D.new()
	trimesh.set_faces(scaling * (shape as ConcavePolygonShape3D).get_faces())
	return trimesh


func _clear_kind(kind: StringName) -> void:
	for node: MultiMeshInstance3D in _nodes.get(kind, []):
		remove_child(node)
		node.queue_free()
	_nodes.erase(kind)
	_placed.erase(kind)
	for group: Array in _cards.get(kind, {}):
		_stale[group] = true
	_cards.erase(kind)
	_queue_cards()
	for cell: Vector2i in _solids:
		_solids[cell] = (_solids[cell] as Array).filter(func(entry: Array) -> bool: return entry[0] != kind)
	for key: Array in _bodies.keys():
		if key[0] == kind:
			(_bodies[key] as StaticBody3D).queue_free()
			_bodies.erase(key)


static func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


static func _chunk_size(category: StringName) -> float:
	# Fewer, bigger chunks mean fewer draw calls; low plants need small ones to cull well.
	match category:
		&"grass", &"ground":
			return 20.0
		&"rock":
			return 56.0
		&"bush", &"shrub":
			# Small enough that a bush beside the rider is never drawn with its middle level.
			return 24.0
		_:
			return 32.0


static func _shadow(category: StringName, level: int, height: float) -> GeometryInstance3D.ShadowCastingSetting:
	# Grass and pebbles cost a great deal in the shadow maps and show very little there.
	var casts: bool = level == 0 and category != &"grass" and category != &"ground" and height > 0.3
	casts = casts or (level == 1 and (category == &"tree" or (category == &"rock" and height > 1.0)))
	return GeometryInstance3D.SHADOW_CASTING_SETTING_ON if casts else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
