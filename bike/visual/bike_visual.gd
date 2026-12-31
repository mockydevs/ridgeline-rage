class_name BikeVisual
extends Node3D
## A motorcycle generated from a BikeSpec and BikeLook. The origin is midway between the wheels'
## ground contacts at full suspension extension; -Z is forward.
##
## Compression is the vertical rise of an axle towards the bike, in metres. Angles are radians.

## What has been built, by shape: a second bike of a model takes a few milliseconds.
const KEPT_SHAPES: int = 48
const LEVER_TRAVEL: float = 0.26 ## rad
const LEVERS: Array[StringName] = [&"clutch_lever", &"brake_lever"]
const COLOURS_ONLY: PackedStringArray = ["primary", "secondary", "frame_color", "rim_color", "seat_color", "graphic", "number"]

static var _built: Dictionary[String, Dictionary] = {}
## How far each shape's wheels can rise before a tyre or its guard meets the bike: front, rear.
static var _room: Dictionary[String, Vector2] = {}

## This bike's lamps at work; null unless the visual hangs on a Bike.
var lights: BikeLights
var player_lamps: bool = false ## set before build(): the player's bike throws the better light

var stand: SideStand ## folded unless somebody parks the bike

var _spec: BikeSpec
var _look: BikeLook
var _layout: BikeLayout
var _detail: int = 0
var _dirt: float = 0.15 ## a used bike, not a showroom one
var _meshes: Array[Dictionary] = [{}, {}, {}] ## per detail level: part name to ArrayMesh
var _parts: Dictionary[StringName, MeshInstance3D] = {}
var _casters: Dictionary[StringName, MeshInstance3D] = {}
var _rest: Dictionary[StringName, Transform3D] = {} ## node transforms in bike space at rest

var _steer: Node3D
var _slider: Node3D
var _front_wheel: Node3D
var _swing: Node3D
var _rear_wheel: Node3D
var _shock: Node3D
var _levers: Array[Node3D] = []
var _pull: Vector2 = Vector2.ZERO
var _shake: Vector3 = Vector3.ZERO

var _steer_angle: float = 0.0
var _front_compression: float = 0.0
var _rear_compression: float = 0.0
var _front_spin: float = 0.0
var _rear_spin: float = 0.0
var _clear: Vector2 = Vector2(INF, INF) ## from _room; endless for a bike nobody rides
## The frame and all it carries, raised clear of wheels that have risen further than there is room for.
var _body: Transform3D = Transform3D.IDENTITY


func build(spec: BikeSpec, look: BikeLook) -> void:
	for child: Node in get_children():
		remove_child(child)
		child.free()
	lights = null
	_parts.clear()
	_casters.clear()
	_rest.clear()
	_meshes = [{}, {}, {}]
	_spec = spec
	_look = look
	_layout = BikeLayout.new(spec, look)
	var at: BikeLayout = _layout

	var steer_basis := Basis(Vector3.RIGHT, at.up_axis, Vector3.RIGHT.cross(at.up_axis))
	_rest[&"chassis"] = Transform3D.IDENTITY
	_rest[&"steering"] = Transform3D(steer_basis, at.steer_point(at.head_bottom_y))
	_rest[&"fork_lowers"] = _rest[&"steering"]
	_rest[&"clutch_lever"] = Transform3D(steer_basis, BikeRunningGear.lever_pivot(look, at, -1.0))
	_rest[&"brake_lever"] = Transform3D(steer_basis, BikeRunningGear.lever_pivot(look, at, 1.0))
	_rest[&"front_wheel"] = Transform3D(Basis.IDENTITY, at.front_axle)
	_rest[&"swingarm"] = Transform3D(Basis.IDENTITY, at.pivot)
	_rest[&"rear_wheel"] = Transform3D(Basis.IDENTITY, at.rear_axle)
	_rest[&"shock"] = Transform3D(Basis.IDENTITY, at.shock_top)
	_rest[&"side_stand"] = Transform3D(Basis.IDENTITY, SideStand.hinge(at))

	_add_part(&"chassis", self)
	_steer = _add_part(&"steering", self)
	_slider = _add_part(&"fork_lowers", _steer, &"steering")
	_levers = [_add_part(&"clutch_lever", _steer, &"steering"), _add_part(&"brake_lever", _steer, &"steering")]
	_front_wheel = _add_part(&"front_wheel", _slider, &"fork_lowers")
	_swing = _add_part(&"swingarm", self)
	_rear_wheel = _add_part(&"rear_wheel", _swing, &"swingarm")
	_shock = _add_part(&"shock", self)
	stand = _add_part(&"side_stand", self) as SideStand
	stand.prop(0.0)
	_apply_meshes()
	# A bike on the road draws its wheels only as far up as there is room for them. A bike that stands
	# for itself is posed exactly as asked.
	_clear = Vector2(INF, INF)
	if get_parent() is Bike:
		var shape: String = _shape_key()
		if not _room.has(shape):
			if _room.size() >= KEPT_SHAPES:
				_room.clear()
			_room[shape] = Vector2(clear_travel(true), clear_travel(false))
		_clear = _room[shape]
	_apply_pose()
	set_dirt(_dirt)
	if get_parent() is Bike:
		lights = BikeLights.new()
		lights.name = "Lights"
		lights.visual = self
		lights.is_player = player_lamps
		add_child(lights)


## Where the lamps are, in bike space at rest; see BikeLamps.spots. Empty before the first build.
func lamp_spots() -> Dictionary[StringName, Vector3]:
	var none: Dictionary[StringName, Vector3] = {}
	return none if _layout == null else BikeLamps.spots(_look, _layout)


## A part's mesh node, and where it stands in bike space at rest.
func part_node(id: StringName) -> MeshInstance3D:
	return _parts.get(id)


func part_rest(id: StringName) -> Transform3D:
	return _rest[id]


## The look last built or repainted; null before the first build.
func look() -> BikeLook:
	return _look


## Red murram and mud, 0 clean to 1 caked, building from the ground up.
func set_dirt(amount: float) -> void:
	_dirt = clampf(amount, 0.0, 1.0)
	for part: StringName in _parts:
		_parts[part].set_instance_shader_parameter(&"dirt", _dirt)


## New colours, graphics and number from this look, at once and without remaking the shapes. The
## shape choices must be the ones the bike was built with; call build() when those change.
func repaint(look: BikeLook) -> void:
	if _layout == null:
		return
	_look = look
	for cache: Dictionary in _meshes:
		for mesh: ArrayMesh in cache.values():
			var roles: Array = mesh.get_meta(&"roles")
			for s: int in roles.size():
				if roles[s][0] != &"":
					mesh.surface_set_material(s, BikeMaterials.resolve(roles[s][0], look, roles[s][1]))
	_apply_numbers()


## 0 full, 1 about a third of the triangles, 2 under 4k for distant riders. Meshes are kept once
## made, so switching back and forth is cheap.
func set_detail(level: int) -> void:
	_detail = clampi(level, 0, 2)
	if _layout != null:
		_apply_meshes()


## Makes the meshes of every detail level now, behind a loading screen: made when first wanted, a
## level costs more than a tenth of a second in the middle of a ride.
func prepare_details() -> void:
	var now: int = _detail
	for level: int in [2, 1, 0]:
		if _meshes[level].is_empty():
			set_detail(level)
	set_detail(now)


## Whether switching to this level would build nothing.
func has_detail(level: int) -> bool:
	return not _meshes[level].is_empty()


func pose(steer_angle: float, front_compression: float, rear_compression: float, front_spin: float,
		rear_spin: float) -> void:
	_steer_angle = steer_angle
	_front_compression = shown(front_compression, _clear.x)
	_rear_compression = shown(rear_compression, _clear.y)
	# The wheels stay on the ground where the springs have them; it is the body that stops short.
	var over := Vector2(front_compression - _front_compression, rear_compression - _rear_compression)
	_body = Transform3D.IDENTITY
	if _layout != null and over != Vector2.ZERO:
		_body = Transform3D(Basis(Vector3.RIGHT, (over.x - over.y) / _layout.wheelbase), Vector3(0.0, (over.x + over.y) * 0.5, 0.0))
	_front_spin = front_spin
	_rear_spin = rear_spin
	if _layout != null:
		_apply_pose()


## How far up a wheel is drawn when the spring is compressed so far and there is room for `most`: as
## it is until near the end, then ever more slowly, so that a hard landing never runs the tyre through.
static func shown(compression: float, most: float) -> float:
	var knee: float = most - 0.03
	if compression <= knee:
		return compression
	return knee + 0.03 * (1.0 - exp((knee - compression) / 0.03))


## m an axle can rise before the tyre, or the guard that rises with it, meets the frame, the engine,
## the pipe or the bodywork; travel and a quarter when nothing is in the way. From the built meshes.
func clear_travel(front: bool) -> float:
	var at: BikeLayout = _layout
	var radius: float = at.front_radius if front else at.rear_radius
	var half: float = (_look.front_tyre_width if front else _look.rear_tyre_width) * 0.5
	var travel: float = _spec.front_travel if front else _spec.rear_travel
	var axle: Vector3 = at.front_axle if front else at.rear_axle
	var far: float = travel * 1.25
	# A low guard rides the front wheel: it reaches further than the tyre over part of the way round.
	var guard: float = radius
	var arc := Vector2(INF, -INF)
	if front:
		var to: Transform3D = _rest[&"fork_lowers"]
		var mesh: Mesh = _parts[&"fork_lowers"].mesh
		for s: int in mesh.get_surface_count():
			for p: Vector3 in to * (mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
				var from := Vector2(p.z - axle.z, p.y - axle.y)
				if absf(p.x) < half + 0.02 and from.length() > radius + 0.01 and from.length() < radius + 0.08:
					guard = maxf(guard, from.length())
					var angle: float = atan2(from.x, from.y)
					arc = Vector2(minf(arc.x, angle), maxf(arc.y, angle))
	# Points in the plane of the wheel on everything that does not rise with it, spread over each face.
	var near := PackedVector2Array()
	var parts: Array[StringName] = [&"chassis"]
	if front:
		parts.append(&"steering")
	var reach: float = guard + far + 0.02
	for part: StringName in parts:
		var to: Transform3D = _rest[part]
		var mesh: Mesh = _parts[part].mesh
		for s: int in mesh.get_surface_count():
			var arrays: Array = mesh.surface_get_arrays(s)
			var points: PackedVector3Array = to * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
			var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			for t: int in range(0, index.size(), 3):
				var a: Vector3 = points[index[t]]
				var b: Vector3 = points[index[t + 1]]
				var c: Vector3 = points[index[t + 2]]
				if minf(a.x, minf(b.x, c.x)) > half or maxf(a.x, maxf(b.x, c.x)) < -half:
					continue
				var long: float = maxf(a.distance_to(b), maxf(a.distance_to(c), b.distance_to(c)))
				if Vector2(a.z - axle.z, a.y - axle.y).length() > reach + long:
					continue
				var n: int = clampi(ceili(long / 0.02), 1, 20)
				for i: int in n + 1:
					for j: int in n + 1 - i:
						var p: Vector3 = a + (b - a) * (float(i) / n) + (c - a) * (float(j) / n)
						if absf(p.x) <= half and Vector2(p.z - axle.z, p.y - axle.y).length() <= reach:
							near.append(Vector2(p.z, p.y))
	var low: float = 0.0
	var high: float = far
	for step: int in 9:
		var rise: float = (low + high) * 0.5 if step > 0 else far
		var hub := Vector2(axle.z, axle.y)
		if front:
			hub += Vector2(at.up_axis.z, at.up_axis.y) * (rise / cos(at.rake))
		else:
			var arm: Vector3 = at.rear_axle - at.pivot
			var length: float = Vector2(arm.y, arm.z).length()
			hub = Vector2(at.pivot.z + sqrt(maxf(length * length - pow(arm.y + rise, 2.0), 0.0)), at.pivot.y + arm.y + rise)
		var met: bool = false
		for p: Vector2 in near:
			var from: Vector2 = p - hub
			var distance: float = from.length()
			if distance < radius + 0.006:
				met = true
				break
			if distance < guard + 0.004:
				var angle: float = atan2(from.x, from.y)
				if angle >= arc.x and angle <= arc.y:
					met = true
					break
		if not met:
			if step == 0:
				return far
			low = rise
		else:
			high = rise
	# Never much less than the springs give under the bike's own weight.
	return maxf(low, travel * 0.2)


## What the rider and the engine do to the bike: levers pulled (clutch, front brake; 0..1), and the shake of
## the frame sideways and up in m, of the bars in rad.
func work(pull: Vector2, shake: Vector3) -> void:
	if _layout == null or (pull == _pull and shake == _shake):
		return
	_pull = pull
	_shake = shake
	_place_controls()


func grip_transform(right: bool) -> Transform3D:
	if _layout == null:
		return Transform3D.IDENTITY
	var g: Vector3 = _layout.grip
	var spot := Transform3D(Basis.IDENTITY, Vector3(g.x if right else -g.x, g.y, g.z))
	return _steer.transform * (_rest[&"steering"].affine_inverse() * spot)


func peg_transform(right: bool) -> Transform3D:
	if _layout == null:
		return Transform3D.IDENTITY
	var p: Vector3 = _layout.peg
	return _body * Transform3D(Basis.IDENTITY, Vector3(p.x if right else -p.x, p.y, p.z))


func seat_transform() -> Transform3D:
	if _layout == null:
		return Transform3D.IDENTITY
	return _body * Transform3D(Basis.IDENTITY, _layout.seat_point)


func _add_part(part: StringName, parent: Node3D, parent_part: StringName = &"chassis") -> Node3D:
	var node: MeshInstance3D = SideStand.new() if part == &"side_stand" else MeshInstance3D.new()
	node.name = String(part).to_pascal_case()
	node.transform = _rest[parent_part].affine_inverse() * _rest[part]
	parent.add_child(node)
	_parts[part] = node
	# The garage has a single static bike. Racing multiplies each material by every
	# moving bike and sun cascade, though only the silhouette changes the shadow.
	if part in LEVERS or node is SideStand:
		# Too thin for a shadow that anybody could see. The stand throws one when it is down.
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	elif get_parent() is Bike:
		var caster := MeshInstance3D.new()
		caster.name = "DepthOnly"
		caster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		node.add_child(caster)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_casters[part] = caster
	return node


func _apply_meshes() -> void:
	var cache: Dictionary = _meshes[_detail]
	var key: String = _shape_key() if cache.is_empty() else ""
	if cache.is_empty() and _built.has(key):
		for part: StringName in _parts:
			cache[part] = MeshKit.replay(_built[key][part], _look)
	if cache.is_empty():
		var kits: Dictionary[StringName, MeshKit] = {}
		var made: Dictionary[StringName, Array] = {}
		var cells := PackedByteArray()
		cells.resize(MeshKit.AO_SIZE.x * MeshKit.AO_SIZE.y * MeshKit.AO_SIZE.z)
		for part: StringName in _parts:
			var kit := MeshKit.new(_detail)
			kit.look = _look
			_build_part(part, kit)
			if _detail < 2:
				kit.occupy(cells)
			kits[part] = kit
		for part: StringName in _parts:
			var record: Array = []
			cache[part] = kits[part].commit(_rest[part], cells, ArrayMesh.new(), record)
			made[part] = record
		if _built.size() >= KEPT_SHAPES:
			_built.clear()
		_built[key] = made
	for part: StringName in _parts:
		var mesh: ArrayMesh = cache[part]
		_parts[part].mesh = mesh
		if _casters.has(part):
			if not mesh.has_meta(&"depth_only"):
				mesh.set_meta(&"depth_only", _shadow_mesh(mesh, _built[key][part]))
			_casters[part].mesh = mesh.get_meta(&"depth_only")
	_apply_numbers()


## Use the retained build arrays instead of asking the GPU to read the surfaces back.
## Numbers sit on top of solid bodywork and glass does not cast an opaque shadow.
static func _shadow_mesh(mesh: ArrayMesh, record: Array) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	for i: int in record.size():
		var material := mesh.surface_get_material(i) as BaseMaterial3D
		if material != null and material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			continue
		var arrays: Array = record[i][0]
		var offset: int = vertices.size()
		vertices.append_array(arrays[Mesh.ARRAY_VERTEX])
		var src: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var start: int = indices.size()
		indices.resize(start + src.size())
		for j: int in src.size():
			indices[start + j] = offset + src[j]
	var depth := ArrayMesh.new()
	if not indices.is_empty():
		var merged: Array = []
		merged.resize(Mesh.ARRAY_MAX)
		merged[Mesh.ARRAY_VERTEX] = vertices
		merged[Mesh.ARRAY_INDEX] = indices
		depth.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, merged)
	return depth


## Everything that decides the vertices: the detail level, the layout and every choice of the look
## that is not a colour.
func _shape_key() -> String:
	var choices: Array = [_detail, _layout.key]
	for info: Dictionary in _look.get_property_list():
		if info["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE and not COLOURS_ONLY.has(info["name"]):
			choices.append(_look.get(info["name"]))
	return str(choices)


## The race number is the last surfaces of the frame's mesh and of the bars' mesh, so it can be
## redrawn while every other surface stays as it is, and the bike keeps the same nodes.
func _apply_numbers() -> void:
	for part: StringName in [&"chassis", &"steering"]:
		var mesh := _parts[part].mesh as ArrayMesh
		var shapes: int = (mesh.get_meta(&"roles") as Array).size()
		while mesh.get_surface_count() > shapes:
			mesh.surface_remove(mesh.get_surface_count() - 1)
		if _look.number <= 0 or _detail > 1:
			continue
		var kit := MeshKit.new(_detail)
		kit.look = _look
		if part == &"steering":
			BikeNumbers.steering(kit, _look, _layout)
		else:
			BikeNumbers.chassis(kit, _look, _layout)
		if kit.triangle_count() > 0:
			kit.commit(_rest[part], PackedByteArray(), mesh)


func _build_part(part: StringName, kit: MeshKit) -> void:
	var at: BikeLayout = _layout
	# A screen on a fairing stays with the frame; a small one over a fork mounted light steers.
	var faired: bool = _look.headlight == "tower" or _look.headlight == "twin"
	match part:
		&"chassis":
			BikeMechanicals.frame(kit, _look, at)
			BikeMechanicals.engine(kit, _look, at)
			BikeMechanicals.exhaust(kit, _look, at)
			if kit.detail < 2:
				BikeMechanicals.controls(kit, at)
			BikeDetails.chassis(kit, _look, at)
			BikeMechanicals.protection(kit, _look, at)
			BikeBodywork.tank(kit, _look, at)
			BikeBodywork.seat(kit, _look, at)
			BikeBodywork.tail(kit, _look, at)
			BikeBodywork.headlight_frame(kit, _look, at)
			BikeLamps.chassis(kit, _look, at)
			BikeBodywork.luggage(kit, _look, at)
			if faired:
				BikeBodywork.windscreen(kit, _look, at)
		&"steering":
			BikeRunningGear.steering(kit, _look, at)
			BikeBodywork.headlight_steering(kit, _look, at)
			BikeLamps.steering(kit, _look, at)
			BikeBodywork.front_fender_fixed(kit, _look, at)
			if not faired:
				BikeBodywork.windscreen(kit, _look, at)
		&"clutch_lever":
			BikeRunningGear.lever(kit, _look, at, -1.0)
		&"brake_lever":
			BikeRunningGear.lever(kit, _look, at, 1.0)
		&"fork_lowers":
			BikeRunningGear.fork_lowers(kit, _look, at)
			BikeBodywork.front_fender_sliding(kit, _look, at)
		&"front_wheel":
			BikeRunningGear.wheel(kit, _look, at.front_axle, at.front_radius, _look.front_tyre_width, true)
		&"swingarm":
			BikeRunningGear.swingarm(kit, _look, at)
		&"rear_wheel":
			BikeRunningGear.wheel(kit, _look, at.rear_axle, at.rear_radius, _look.rear_tyre_width, false)
		&"shock":
			BikeRunningGear.shock(kit, _look, at)
		&"side_stand":
			SideStand.shape(kit, BikeMaterials.dark_metal(), SideStand.hinge(at))


func _place_controls() -> void:
	var steer_rest: Transform3D = _rest[&"steering"]
	var moved := Vector3(_shake.x, _shake.y, 0.0)
	_parts[&"chassis"].transform = Transform3D(_body.basis, _body.origin + moved)
	# Turning clockwise about the steering axis, seen from above, takes the wheel to the right.
	_steer.transform = _body * Transform3D(steer_rest.basis * Basis(Vector3.UP, _shake.z - _steer_angle), steer_rest.origin)
	_steer.position += moved
	for side: int in 2:
		_levers[side].basis = Basis(Vector3.UP, (LEVER_TRAVEL if side == 0 else -LEVER_TRAVEL) * _pull[side])


func _apply_pose() -> void:
	var at: BikeLayout = _layout
	var steer_rest: Transform3D = _rest[&"steering"]
	_place_controls()
	_slider.position = Vector3(0, _front_compression / cos(at.rake), 0)
	_front_wheel.basis = steer_rest.basis.inverse() * Basis(Vector3.RIGHT, -_front_spin)

	var arm: Vector3 = at.rear_axle - at.pivot
	var length: float = Vector2(arm.y, arm.z).length()
	var raised: float = asin(clampf((arm.y + _rear_compression) / length, -1.0, 1.0))
	var swing: float = raised - asin(arm.y / length)
	_swing.transform = _body * Transform3D(Basis(Vector3.RIGHT, -swing), at.pivot)
	stand.position = _body * SideStand.hinge(at)
	# The wheel rides on the arm; cancel the arm's rotation so spin stays a pure roll angle.
	_rear_wheel.basis = Basis(Vector3.RIGHT, swing - _rear_spin)

	var rest_line: Vector3 = at.shock_bottom - at.shock_top
	var bottom: Vector3 = at.pivot + Basis(Vector3.RIGHT, -swing) * (at.shock_bottom - at.pivot)
	var line: Vector3 = bottom - at.shock_top
	var dir: Vector3 = rest_line.normalized()
	# Scale along the shock's own axis, then swing it round to the new line.
	var along := Basis(Vector3.RIGHT, atan2(dir.z, dir.y))
	var scaled: Basis = along * Basis.from_scale(Vector3(1, line.length() / rest_line.length(), 1)) * along.inverse()
	_shock.transform = _body * Transform3D(Basis(Quaternion(dir, line.normalized())) * scaled, at.shock_top)
