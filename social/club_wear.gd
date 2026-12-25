class_name ClubWear
extends RefCounted
## What people wear and carry on a night out besides their clothes: bucket hats, caps, a lit phone.

enum Hat { BUCKET, CAP }

static var _meshes: Dictionary = {}
static var _cloths: Dictionary = {}


static func _find_skeleton(who: Person) -> Skeleton3D:
	if who == null or not is_instance_valid(who):
		return null
	var found: Array[Node] = who.find_children("*", "Skeleton3D", true, false)
	return found[0] as Skeleton3D if not found.is_empty() else null


static func hat(who: Person, kind: Hat, colour: Color) -> void:
	var skeleton: Skeleton3D = _find_skeleton(who)
	if skeleton == null:
		return
	var bone: int = skeleton.find_bone("Head")
	if bone < 0:
		return
	var rest: Transform3D = skeleton.get_bone_global_rest(bone)
	# Where the skull is differs from body to body: from the head's joint to the eyes tells its size.
	var holds := BoneAttachment3D.new()
	holds.name = "Hat"
	holds.bone_name = "Head"
	skeleton.add_child(holds)
	var shown := MeshInstance3D.new()
	shown.mesh = _hat(kind)
	shown.material_override = _cloth(colour)
	shown.visibility_range_end = 60.0
	# In the figure's own space, upright, then into the bone's.
	var top: Vector3 = crown(skeleton) + Vector3.UP * (0.032 if kind == Hat.BUCKET else 0.008)
	shown.transform = rest.affine_inverse() * Transform3D(Basis(Vector3.RIGHT, 0.10 if kind == Hat.BUCKET else 0.04), top)
	holds.add_child(shown)


## The middle of the skull where a hat sits, in the figure's rest pose.
static func crown(skeleton: Skeleton3D) -> Vector3:
	var highest: float = -INF
	var front: float = INF
	var back: float = -INF
	for part: MeshInstance3D in skeleton.find_children("*", "MeshInstance3D", true, false):
		if part.name != &"Skin":
			continue
		var key: Mesh = part.mesh
		if _meshes.has(key):
			return _meshes[key]
		var points: PackedVector3Array = part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for p: Vector3 in points:
			highest = maxf(highest, p.y)
		for p: Vector3 in points:
			if p.y > highest - 0.10:
				front = minf(front, p.z)
				back = maxf(back, p.z)
		_meshes[key] = Vector3(0.0, highest - 0.075, (front + back) * 0.5)
		return _meshes[key]
	return Vector3(0.0, 1.7, 0.0)


## A phone in the hand, its lamp on.
static func phone(who: Person, side: int) -> void:
	var skeleton: Skeleton3D = _find_skeleton(who)
	if skeleton == null:
		return
	var hand_name: String = ["LeftHand", "RightHand"][clampi(side, 0, 1)]
	var mid_name: String = ["LeftMiddleProximal", "RightMiddleProximal"][clampi(side, 0, 1)]
	var hand_bone: int = skeleton.find_bone(hand_name)
	var mid_bone: int = skeleton.find_bone(mid_name)
	if hand_bone < 0 or mid_bone < 0:
		return
	var holds := BoneAttachment3D.new()
	holds.name = "Phone"
	holds.bone_name = hand_name
	skeleton.add_child(holds)
	var rest: Transform3D = skeleton.get_bone_global_rest(hand_bone)
	var middle: Vector3 = skeleton.get_bone_global_rest(mid_bone).origin
	var diff: Vector3 = middle - rest.origin
	if diff.length_squared() < 0.000001:
		holds.queue_free()
		return
	var along: Vector3 = diff.normalized()
	var out: Vector3 = Vector3.FORWARD.slide(along).normalized()
	var turned := Basis(along.cross(out), along, out).orthonormalized()
	var place := Transform3D(turned, middle + along * 0.045)
	for part: int in 2:
		var shown := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.072, 0.150, 0.009) if part == 0 else Vector3(0.022, 0.022, 0.006)
		shown.mesh = box
		shown.material_override = _cloth(Color(0.03, 0.03, 0.035)) if part == 0 else _lit()
		shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shown.transform = rest.affine_inverse() * place * Transform3D(Basis.IDENTITY, Vector3(0.02, 0.055, -0.0065) if part == 1 else Vector3.ZERO)
		holds.add_child(shown)


static func _lit() -> StandardMaterial3D:
	if not _cloths.has(&"lit"):
		var look := StandardMaterial3D.new()
		look.emission_enabled = true
		look.emission = Color(0.92, 0.96, 1.0)
		look.emission_energy_multiplier = 40.0
		_cloths[&"lit"] = look
	return _cloths[&"lit"]


static func _cloth(colour: Color) -> StandardMaterial3D:
	if not _cloths.has(colour):
		var look := StandardMaterial3D.new()
		look.albedo_color = colour
		look.roughness = 0.9
		look.metallic_specular = 0.15
		look.cull_mode = BaseMaterial3D.CULL_DISABLED
		_cloths[colour] = look
	return _cloths[colour]


## Turned round an upright axis: [radius, height] from the brim up to the middle of the crown.
static func _hat(kind: Hat) -> ArrayMesh:
	if _meshes.has(kind):
		return _meshes[kind]
	var bends: Array = [[0.162, -0.050], [0.150, -0.032], [0.112, 0.000], [0.110, 0.022], [0.103, 0.070], [0.092, 0.088], [0.0, 0.094]]
	if kind == Hat.CAP:
		bends = [[0.108, -0.012], [0.109, 0.015], [0.104, 0.045], [0.086, 0.074], [0.055, 0.092], [0.0, 0.099]]
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var round_: int = 24
	for ring: int in bends.size() - 1:
		for n: int in round_:
			var corners: Array[Vector3] = []
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var angle: float = TAU * (n + corner.y) / round_
				var bend: Array = bends[ring + corner.x]
				# A skull is longer than it is wide.
				corners.append(Vector3(sin(angle) * float(bend[0]) * 0.90, float(bend[1]), cos(angle) * float(bend[0]) * 1.06))
			for at: Vector3 in corners:
				tool.set_smooth_group(0 if kind == Hat.CAP else ring / 2)
				tool.add_vertex(at)
	if kind == Hat.CAP:
		# The peak, bent down at its sides.
		for n: int in 10:
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var across: float = (n + corner.y) / 10.0 * 2.0 - 1.0
				var angle: float = across * 1.05
				var from := Vector3(sin(angle) * 0.097, -0.010, -cos(angle) * 0.114)
				var ends: float = 0.070 * sqrt(maxf(1.0 - across * across * 0.92, 0.0))
				tool.set_smooth_group(7)
				tool.add_vertex(from + Vector3(0.0, -0.012 - 0.016 * across * across, -ends) * corner.x)
	tool.generate_normals()
	_meshes[kind] = tool.commit()
	return _meshes[kind]
