class_name BikeVisual
extends Node3D
## A motorcycle generated from a BikeSpec and BikeLook. The origin is midway between the wheels'
## ground contacts at full suspension extension; -Z is forward.
##
## Compression is the vertical rise of an axle towards the bike, in metres. Angles are radians.

var _spec: BikeSpec
var _look: BikeLook
var _layout: BikeLayout
var _detail: int = 0
var _dirt: float = 0.15 ## a used bike, not a showroom one
var _meshes: Array[Dictionary] = [{}, {}, {}] ## per detail level: part name to ArrayMesh
var _parts: Dictionary[StringName, MeshInstance3D] = {}
var _numbers: Array[MeshInstance3D] = [] ## race number meshes, remade on their own by repaint
var _rest: Dictionary[StringName, Transform3D] = {} ## node transforms in bike space at rest

var _steer: Node3D
var _slider: Node3D
var _front_wheel: Node3D
var _swing: Node3D
var _rear_wheel: Node3D
var _shock: Node3D

var _steer_angle: float = 0.0
var _front_compression: float = 0.0
var _rear_compression: float = 0.0
var _front_spin: float = 0.0
var _rear_spin: float = 0.0


func build(spec: BikeSpec, look: BikeLook) -> void:
	for child: Node in get_children():
		remove_child(child)
		child.free()
	_parts.clear()
	_numbers.clear()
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
	_rest[&"front_wheel"] = Transform3D(Basis.IDENTITY, at.front_axle)
	_rest[&"swingarm"] = Transform3D(Basis.IDENTITY, at.pivot)
	_rest[&"rear_wheel"] = Transform3D(Basis.IDENTITY, at.rear_axle)
	_rest[&"shock"] = Transform3D(Basis.IDENTITY, at.shock_top)

	_add_part(&"chassis", self)
	_steer = _add_part(&"steering", self)
	_slider = _add_part(&"fork_lowers", _steer, &"steering")
	_front_wheel = _add_part(&"front_wheel", _slider, &"fork_lowers")
	_swing = _add_part(&"swingarm", self)
	_rear_wheel = _add_part(&"rear_wheel", _swing, &"swingarm")
	_shock = _add_part(&"shock", self)
	_apply_meshes()
	_apply_pose()
	set_dirt(_dirt)


## Red murram and mud, 0 clean to 1 caked, building from the ground up.
func set_dirt(amount: float) -> void:
	_dirt = clampf(amount, 0.0, 1.0)
	for part: StringName in _parts:
		_parts[part].set_instance_shader_parameter(&"dirt", _dirt)
	for node: MeshInstance3D in _numbers:
		node.set_instance_shader_parameter(&"dirt", _dirt)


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


func pose(steer_angle: float, front_compression: float, rear_compression: float, front_spin: float,
		rear_spin: float) -> void:
	_steer_angle = steer_angle
	_front_compression = front_compression
	_rear_compression = rear_compression
	_front_spin = front_spin
	_rear_spin = rear_spin
	if _layout != null:
		_apply_pose()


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
	return Transform3D(Basis.IDENTITY, Vector3(p.x if right else -p.x, p.y, p.z))


func seat_transform() -> Transform3D:
	if _layout == null:
		return Transform3D.IDENTITY
	return Transform3D(Basis.IDENTITY, _layout.seat_point)


func _add_part(part: StringName, parent: Node3D, parent_part: StringName = &"chassis") -> Node3D:
	var node := MeshInstance3D.new()
	node.name = String(part).to_pascal_case()
	node.transform = _rest[parent_part].affine_inverse() * _rest[part]
	parent.add_child(node)
	_parts[part] = node
	return node


func _apply_meshes() -> void:
	var cache: Dictionary = _meshes[_detail]
	if cache.is_empty():
		var kits: Dictionary[StringName, MeshKit] = {}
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
			cache[part] = kits[part].commit(_rest[part], cells)
	for part: StringName in _parts:
		_parts[part].mesh = cache[part]
	_apply_numbers()


## The numbers are meshes of their own, so changing them leaves every other mesh alone.
func _apply_numbers() -> void:
	for node: MeshInstance3D in _numbers:
		node.get_parent().remove_child(node)
		node.free()
	_numbers.clear()
	if _look.number <= 0 or _detail > 1:
		return
	for on_bars: bool in [false, true]:
		var kit := MeshKit.new(_detail)
		kit.look = _look
		if on_bars:
			BikeNumbers.steering(kit, _look, _layout)
		else:
			BikeNumbers.chassis(kit, _look, _layout)
		if kit.triangle_count() == 0:
			continue
		var parent: Node3D = _steer if on_bars else self
		var rest: Transform3D = _rest[&"steering" if on_bars else &"chassis"]
		var node := MeshInstance3D.new()
		node.name = "NumberFront" if on_bars else "NumberSides"
		node.mesh = kit.commit(rest)
		node.set_instance_shader_parameter(&"dirt", _dirt)
		parent.add_child(node)
		_numbers.append(node)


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
			BikeBodywork.luggage(kit, _look, at)
			if faired:
				BikeBodywork.windscreen(kit, _look, at)
		&"steering":
			BikeRunningGear.steering(kit, _look, at)
			BikeBodywork.headlight_steering(kit, _look, at)
			BikeBodywork.front_fender_fixed(kit, _look, at)
			if not faired:
				BikeBodywork.windscreen(kit, _look, at)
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


func _apply_pose() -> void:
	var at: BikeLayout = _layout
	var steer_rest: Transform3D = _rest[&"steering"]
	# Turning clockwise about the steering axis, seen from above, takes the wheel to the right.
	_steer.transform = Transform3D(steer_rest.basis * Basis(Vector3.UP, -_steer_angle), steer_rest.origin)
	_slider.position = Vector3(0, _front_compression / cos(at.rake), 0)
	_front_wheel.basis = steer_rest.basis.inverse() * Basis(Vector3.RIGHT, -_front_spin)

	var arm: Vector3 = at.rear_axle - at.pivot
	var length: float = Vector2(arm.y, arm.z).length()
	var raised: float = asin(clampf((arm.y + _rear_compression) / length, -1.0, 1.0))
	var swing: float = raised - asin(arm.y / length)
	_swing.basis = Basis(Vector3.RIGHT, -swing)
	# The wheel rides on the arm; cancel the arm's rotation so spin stays a pure roll angle.
	_rear_wheel.basis = Basis(Vector3.RIGHT, swing - _rear_spin)

	var rest_line: Vector3 = at.shock_bottom - at.shock_top
	var bottom: Vector3 = at.pivot + _swing.basis * (at.shock_bottom - at.pivot)
	var line: Vector3 = bottom - at.shock_top
	var dir: Vector3 = rest_line.normalized()
	# Scale along the shock's own axis, then swing it round to the new line.
	var along := Basis(Vector3.RIGHT, atan2(dir.z, dir.y))
	var scaled: Basis = along * Basis.from_scale(Vector3(1, line.length() / rest_line.length(), 1)) * along.inverse()
	_shock.basis = Basis(Quaternion(dir, line.normalized())) * scaled
