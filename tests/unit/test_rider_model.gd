extends TestCase

const PATH := "res://assets/rider/rider.glb"
const SIDES: Array[String] = ["Left", "Right"]
const GROUPS: PackedStringArray = ["Rider", "Head", "Helmet", "Goggles"]
const EXPRESSIONS: Array[StringName] = [&"blink", &"eyes_closed", &"jaw_open", &"smile", &"strain"]
const COLOUR_SLOTS: PackedStringArray = ["helmet", "helmet_accent", "goggle_lens", "jersey", "jersey_accent",
	"armour", "trousers", "trousers_accent", "gloves", "boots", "rubber", "metal", "skin"]


func _rider() -> Node3D:
	var rider: Node3D = (load(PATH) as PackedScene).instantiate()
	tree.root.add_child(rider)
	return rider


func _skeleton(rider: Node3D) -> Skeleton3D:
	return rider.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D


func _mesh(rider: Node3D, level: int, group: String = "Rider") -> MeshInstance3D:
	return rider.find_child("%s_LOD%d" % [group, level], true, false) as MeshInstance3D


func _triangles(mesh: Mesh) -> int:
	var count: int = 0
	for s: int in mesh.get_surface_count():
		count += (mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return count


func _at(skeleton: Skeleton3D, bone: String) -> Vector3:
	var i: int = skeleton.find_bone(bone)
	check(i >= 0, "bone %s exists" % bone)
	return skeleton.global_transform * skeleton.get_bone_global_rest(maxi(i, 0)).origin


func _surface(mesh: Mesh, slot: String) -> int:
	for s: int in mesh.get_surface_count():
		if mesh.surface_get_material(s).resource_name == slot:
			return s
	return -1


func _expected_bones() -> Dictionary[String, String]:
	var parents: Dictionary[String, String] = {
		"Hips": "", "Spine": "Hips", "Chest": "Spine", "UpperChest": "Chest", "Neck": "UpperChest", "Head": "Neck",
	}
	for side: String in SIDES:
		var chains: Array = [["UpperChest", "Shoulder", "UpperArm", "LowerArm", "Hand"],
				["Hips", "UpperLeg", "LowerLeg", "Foot", "Toes"],
				["Hand", "ThumbMetacarpal", "ThumbProximal", "ThumbDistal"]]
		for finger: String in ["Index", "Middle", "Ring", "Little"]:
			chains.append(["Hand", finger + "Proximal", finger + "Intermediate", finger + "Distal"])
		for chain: Array in chains:
			for i: int in range(1, chain.size()):
				var above: String = chain[i - 1]
				if i > 1 or above == "Hand":
					above = side + above
				parents[side + String(chain[i])] = above
	return parents


func test_skeleton_has_the_humanoid_bones_and_hierarchy() -> void:
	var rider: Node3D = _rider()
	var skeleton: Skeleton3D = _skeleton(rider)
	var parents: Dictionary[String, String] = _expected_bones()
	check(skeleton.get_bone_count() == parents.size(), "bone count %d, expected %d" % [skeleton.get_bone_count(), parents.size()])
	for bone: String in parents:
		var i: int = skeleton.find_bone(bone)
		check(i >= 0, "missing bone " + bone)
		if i >= 0:
			var p: int = skeleton.get_bone_parent(i)
			var found: String = skeleton.get_bone_name(p) if p >= 0 else ""
			check(found == parents[bone], "%s hangs from '%s', expected '%s'" % [bone, found, parents[bone]])
	rider.free()


func test_rest_is_a_t_pose_facing_forward() -> void:
	var rider: Node3D = _rider()
	var skeleton: Skeleton3D = _skeleton(rider)
	for side: String in SIDES:
		var out: float = -1.0 if side == "Left" else 1.0
		var shoulder: Vector3 = _at(skeleton, side + "UpperArm")
		var elbow: Vector3 = _at(skeleton, side + "LowerArm")
		var wrist: Vector3 = _at(skeleton, side + "Hand")
		for end: Vector3 in [elbow, wrist, _at(skeleton, side + "MiddleDistal")]:
			check_near(end.y, shoulder.y, 0.02, side + " arm is level")
			check_near(end.z, shoulder.z, 0.03, side + " arm points sideways")
		check(out * elbow.x > out * shoulder.x + 0.2 and out * wrist.x > out * elbow.x + 0.2,
				side + " arm reaches to its own side")
		var hip: Vector3 = _at(skeleton, side + "UpperLeg")
		var foot: Vector3 = _at(skeleton, side + "Foot")
		check(out * hip.x > 0.05, side + " hip on its own side")
		check(absf(foot.x - hip.x) < 0.06 and hip.y - foot.y > 0.8, side + " leg hangs straight")
		check(_at(skeleton, side + "Toes").z < foot.z - 0.08, side + " toes point to -Z")
		check(_at(skeleton, side + "ThumbDistal").z < wrist.z - 0.03, side + " thumb forward, palm down")
	rider.free()


func test_size_of_an_adult_with_feet_on_the_ground() -> void:
	var rider: Node3D = _rider()
	for level: int in 3:
		var box: AABB = _mesh(rider, level).get_aabb()
		check_between(box.position.y, -0.01, 0.01, "LOD%d sole height" % level)
		check_between(box.size.x, 1.75, 2.0, "LOD%d arm span" % level)
		# Bare headed the rider stands as tall as a tall adult; the helmet adds a little.
		check_between(_mesh(rider, level, "Head").get_aabb().end.y, 1.76, 1.82, "LOD%d crown" % level)
	var helmet: MeshInstance3D = _mesh(rider, 0, "Helmet")
	var top: float = (rider.find_child("Helmet", true, false) as Node3D).position.y + helmet.get_aabb().end.y
	var origin: Vector3 = _world(helmet)
	check_between(origin.y + helmet.get_aabb().end.y, 1.78, 1.88, "helmet top, node offset %.2f" % top)
	rider.free()


func _world(node: Node3D) -> Vector3:
	# The bone attachment only settles once the skeleton has updated.
	var attachment := node.get_parent().get_parent() as BoneAttachment3D
	var skeleton := attachment.get_parent() as Skeleton3D
	var head: Transform3D = skeleton.get_bone_global_rest(skeleton.find_bone("Head"))
	return head * (node.get_parent() as Node3D).position


func test_triangle_budgets() -> void:
	var rider: Node3D = _rider()
	var gear: Array = [[45000, 60000], [8000, 12000], [1800, 3000]]
	var head: Array = [[15000, 22000], [1500, 3000], [250, 600]]
	for level: int in 3:
		var total: int = 0
		for group: String in ["Rider", "Helmet", "Goggles"]:
			total += _triangles(_mesh(rider, level, group).mesh)
		check_between(total, gear[level][0], gear[level][1], "LOD%d gear triangles" % level)
		check_between(_triangles(_mesh(rider, level, "Head").mesh), head[level][0], head[level][1],
				"LOD%d head triangles" % level)
	rider.free()


func test_skin_uses_at_most_four_weights_that_sum_to_one() -> void:
	var rider: Node3D = _rider()
	for name: String in ["Rider_LOD0", "Rider_LOD1", "Rider_LOD2", "Head_LOD0", "Head_LOD1", "Head_LOD2"]:
		var mesh := (rider.find_child(name, true, false) as MeshInstance3D).mesh as ArrayMesh
		for s: int in mesh.get_surface_count():
			check(mesh.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS == 0, "four weights per vertex")
			var arrays: Array = mesh.surface_get_arrays(s)
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var count: int = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			check(weights.size() == count * 4, "weights per vertex")
			var worst: float = 0.0
			for v: int in count:
				var sum: float = weights[v * 4] + weights[v * 4 + 1] + weights[v * 4 + 2] + weights[v * 4 + 3]
				worst = maxf(worst, absf(sum - 1.0))
			check(worst < 0.01, "%s surface %d weights off by %.3f" % [name, s, worst])
	rider.free()


func test_every_material_slot_exists() -> void:
	var rider: Node3D = _rider()
	for level: int in 2:
		for slot: String in COLOUR_SLOTS:
			var found: bool = false
			for group: String in GROUPS:
				found = found or _surface(_mesh(rider, level, group).mesh, slot) >= 0
			check(found, "LOD%d has slot %s" % [level, slot])
	rider.free()


func _tint(rider: Node3D, slot: String) -> Color:
	var mesh: MeshInstance3D = _mesh(rider, 0, "Head" if slot == "skin" else "Rider")
	var material: Material = mesh.get_surface_override_material(_surface(mesh.mesh, slot))
	if material is ShaderMaterial:
		return (material as ShaderMaterial).get_shader_parameter(&"tint")
	return (material as BaseMaterial3D).albedo_color


func test_look_changes_only_the_rider_it_is_given() -> void:
	var first: Node3D = _rider()
	var second: Node3D = _rider()
	var third: Node3D = _rider()
	var shared: BaseMaterial3D = _mesh(first, 0).mesh.surface_get_material(_surface(_mesh(first, 0).mesh, "jersey"))
	var shared_colour: Color = shared.albedo_color
	var blue := RiderLook.new()
	blue.jersey = Color(0, 0, 1)
	blue.skin = RiderLook.SKIN_TONES[6]
	blue.apply_to(first)
	for s: int in _mesh(second, 0).mesh.get_surface_count():
		check(_mesh(second, 0).get_surface_override_material(s) == null, "untouched rider keeps its materials")
	var green := RiderLook.new()
	green.jersey = Color(0, 1, 0)
	green.apply_to(third)
	check(_tint(first, "jersey").is_equal_approx(Color(0, 0, 1)), "first stays blue after another is painted")
	check(_tint(third, "jersey").is_equal_approx(Color(0, 1, 0)), "third is green")
	check(_tint(first, "skin").is_equal_approx(RiderLook.SKIN_TONES[6]), "skin tone applied")
	check(shared.albedo_color == shared_colour, "the shared imported material is not edited")
	for group: String in GROUPS:
		for level: int in 3:
			check(_mesh(first, level, group).visible == (level == 0), "%s: only the close level shows" % group)
	RiderLook.set_detail(first, 2)
	for group: String in GROUPS:
		check(_mesh(first, 2, group).visible and not _mesh(first, 0, group).visible, group + " level switches")
		check(_mesh(second, 0, group).visible and _mesh(second, 2, group).visible, "other riders are left alone")
	for rider: Node3D in [first, second, third]:
		rider.free()


func test_designs_differ() -> void:
	var rider: Node3D = _rider()
	var look := RiderLook.new()
	look.jersey = Color(0, 0, 0)
	look.jersey_accent = Color(1, 1, 1)
	look.design = "plain"
	look.apply_to(rider)
	check(_tint(rider, "jersey_accent").is_equal_approx(Color.BLACK), "plain: panels match the jersey")
	look.design = "stripe"
	look.apply_to(rider)
	check(_tint(rider, "jersey_accent").is_equal_approx(Color.WHITE), "stripe: panels contrast")
	# The beadwork needs a marked band on the sleeves to draw in.
	var mesh: Mesh = _mesh(rider, 0).mesh
	var marked: int = 0
	var arrays: Array = mesh.surface_get_arrays(_surface(mesh, "jersey"))
	var second: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for v: int in second.size():
		if second[v].y > 0.5:
			marked += 1
			check(absf(vertices[v].x) > 0.3 and absf(vertices[v].x) < 0.45, "band is on the upper arm")
	check(marked > 40, "bead band exists, %d vertices" % marked)
	rider.free()


func _inked(rider: Node3D) -> int:
	var mesh: MeshInstance3D = _mesh(rider, 0)
	var material := mesh.get_surface_override_material(_surface(mesh.mesh, "number_panel")) as StandardMaterial3D
	var image: Image = material.albedo_texture.get_image()
	var count: int = 0
	for y: int in image.get_height():
		for x: int in image.get_width():
			if image.get_pixel(x, y).a > 0.5:
				count += 1
	return count


func test_number_is_painted_and_zero_hides_it() -> void:
	var rider: Node3D = _rider()
	var look := RiderLook.new()
	look.apply_to(rider)
	check(_inked(rider) == 0, "no number painted for 0")
	look.number = 1
	look.apply_to(rider)
	var one: int = _inked(rider)
	look.number = 888
	look.apply_to(rider)
	check(one > 0 and _inked(rider) > one * 3, "three eights use much more paint than a one")
	rider.free()


## Positions after blend shapes and linear blend skinning, as the renderer computes them.
func _posed(instance: MeshInstance3D, skeleton: Skeleton3D, surface: int) -> PackedVector3Array:
	var mesh := instance.mesh as ArrayMesh
	var arrays: Array = mesh.surface_get_arrays(surface)
	var rest: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var shaped: PackedVector3Array = rest.duplicate()
	var shapes: Array = mesh.surface_get_blend_shape_arrays(surface)
	var relative: bool = mesh.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_RELATIVE
	for k: int in shapes.size():
		var amount: float = instance.get_blend_shape_value(k)
		if amount == 0.0:
			continue
		var target: PackedVector3Array = shapes[k][Mesh.ARRAY_VERTEX]
		for v: int in rest.size():
			shaped[v] += (target[v] if relative else target[v] - rest[v]) * amount
	var skin: Skin = instance.skin
	var matrices: Array[Transform3D] = []
	for b: int in skin.get_bind_count():
		var bone: int = skeleton.find_bone(skin.get_bind_name(b))
		if bone < 0:
			bone = skin.get_bind_bone(b)
		matrices.append(skeleton.get_bone_global_pose(bone) * skin.get_bind_pose(b))
	var out := PackedVector3Array()
	out.resize(rest.size())
	for v: int in rest.size():
		var p := Vector3.ZERO
		for j: int in 4:
			p += matrices[bones[v * 4 + j]] * shaped[v] * weights[v * 4 + j]
		out[v] = p
	return out


## Median radius of the outer side of a joint after bending it, as a share of the radius at rest.
func _fullness(slot: String, upper: String, lower: String, end: String, axis: Vector3, angle: float,
		outer: Vector3, corrected: bool) -> float:
	var rider: Node3D = _rider()
	var skeleton: Skeleton3D = _skeleton(rider)
	var instance: MeshInstance3D = _mesh(rider, 0)
	var joint: Vector3 = skeleton.get_bone_global_rest(skeleton.find_bone(lower)).origin
	var along: Vector3 = (skeleton.get_bone_global_rest(skeleton.find_bone(end)).origin - joint).normalized()
	var surface: int = _surface(instance.mesh, slot)
	var rest: PackedVector3Array = instance.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
	var ring: PackedInt32Array = []
	var radius: PackedFloat32Array = []
	for v: int in rest.size():
		var offset: Vector3 = rest[v] - joint
		var across: Vector3 = offset - along * offset.dot(along)
		if absf(offset.dot(along)) < 0.02 and across.length() < 0.13 and across.normalized().dot(outer) > 0.6:
			ring.append(v)
			radius.append(across.length())
	check(ring.size() >= 8, "%s: found a ring of %d vertices" % [lower, ring.size()])
	var bone: int = skeleton.find_bone(lower)
	var parent: Basis = skeleton.get_bone_global_pose(skeleton.get_bone_parent(bone)).basis.orthonormalized()
	var turned: Basis = Basis(axis, angle) * skeleton.get_bone_global_pose(bone).basis.orthonormalized()
	skeleton.set_bone_pose_rotation(bone, (parent.inverse() * turned).get_rotation_quaternion())
	if corrected:
		var correctives := RiderCorrectives.new()
		correctives.breath_depth = 0.0
		skeleton.add_child(correctives)
		correctives.refresh()
	var posed: PackedVector3Array = _posed(instance, skeleton, surface)
	var pivot: Vector3 = skeleton.get_bone_global_pose(bone).origin
	var a: Vector3 = skeleton.get_bone_global_pose(skeleton.find_bone(upper)).origin
	var b: Vector3 = skeleton.get_bone_global_pose(skeleton.find_bone(end)).origin
	var ratios: Array[float] = []
	for k: int in ring.size():
		var p: Vector3 = posed[ring[k]]
		var distance: float = minf(p.distance_to(Geometry3D.get_closest_point_to_segment(p, a, pivot)),
				p.distance_to(Geometry3D.get_closest_point_to_segment(p, pivot, b)))
		ratios.append(distance / radius[k])
	rider.free()
	ratios.sort()
	return ratios[ratios.size() / 2]


func test_elbows_and_knees_keep_their_volume_bent_100_degrees() -> void:
	var bend: float = deg_to_rad(100.0)
	for side: String in SIDES:
		var s: float = -1.0 if side == "Left" else 1.0
		# Forearms swing forward (-Z), shins swing back (+Z); the stretched side faces the other way.
		var cases: Array = [
			["jersey", side + "UpperArm", side + "LowerArm", side + "Hand", Vector3.UP, s * bend, Vector3(0, 0, 1)],
			["trousers", side + "UpperLeg", side + "LowerLeg", side + "Foot", Vector3.RIGHT, -bend, Vector3(0, 0, -1)],
		]
		for c: Array in cases:
			var plain: float = _fullness(c[0], c[1], c[2], c[3], c[4], c[5], c[6], false)
			var held: float = _fullness(c[0], c[1], c[2], c[3], c[4], c[5], c[6], true)
			check(held > 0.85, "%s keeps %.2f of its radius" % [c[2], held])
			check(held > plain + 0.1, "%s: correction helps, %.2f against %.2f without" % [c[2], held, plain])


func test_correctives_follow_the_pose() -> void:
	var rider: Node3D = _rider()
	RiderLook.new().apply_to(rider)
	var skeleton: Skeleton3D = _skeleton(rider)
	var found: Array[Node] = skeleton.find_children("*", "RiderCorrectives", false, false)
	check(found.size() == 1, "apply_to adds one corrective node")
	RiderLook.new().apply_to(rider)
	check(skeleton.find_children("*", "RiderCorrectives", false, false).size() == 1, "and only ever one")
	var correctives := found[0] as RiderCorrectives
	correctives.breath_depth = 0.0
	var mesh: MeshInstance3D = _mesh(rider, 0)
	correctives.refresh()
	for name: StringName in [&"flex_elbow_L", &"flex_elbow_R", &"flex_knee_L", &"flex_knee_R", &"flex_hip_L",
			&"flex_hip_R", &"flex_shoulder_L", &"flex_shoulder_R", &"breathe"]:
		var i: int = mesh.find_blend_shape_by_name(name)
		check(i >= 0, "blend shape %s exists" % name)
		check(mesh.get_blend_shape_value(maxi(i, 0)) < 0.02, "%s is off at rest" % name)
	var thigh: int = skeleton.find_bone("RightUpperLeg")
	var parent: Basis = skeleton.get_bone_global_pose(skeleton.get_bone_parent(thigh)).basis.orthonormalized()
	var forward: Basis = Basis(Vector3.RIGHT, deg_to_rad(90)) * skeleton.get_bone_global_pose(thigh).basis.orthonormalized()
	skeleton.set_bone_pose_rotation(thigh, (parent.inverse() * forward).get_rotation_quaternion())
	check(_at_pose(skeleton, "RightLowerLeg").z < _at_pose(skeleton, "RightUpperLeg").z - 0.3, "thigh went forward")
	correctives.refresh()
	check(mesh.get_blend_shape_value(mesh.find_blend_shape_by_name(&"flex_hip_R")) > 0.8, "right hip shape comes on")
	check(mesh.get_blend_shape_value(mesh.find_blend_shape_by_name(&"flex_hip_L")) < 0.05, "left hip stays off")
	rider.free()


func test_joint_corrections_stay_current_across_detail_changes() -> void:
	var rider: Node3D = _rider()
	RiderLook.new().apply_to(rider)
	var skeleton: Skeleton3D = _skeleton(rider)
	var modifier := skeleton.find_children("*", "RiderCorrectives", false, false)[0] as RiderCorrectives
	modifier.refresh()
	var elbow: int = skeleton.find_bone("LeftLowerArm")
	var rest: Quaternion = skeleton.get_bone_pose_rotation(elbow)
	var forearm: Vector3 = skeleton.get_bone_rest(skeleton.find_bone("LeftHand")).origin.normalized()
	var axis: Vector3 = forearm.cross(Vector3.FORWARD).normalized()
	skeleton.set_bone_pose_rotation(elbow, rest * Quaternion(axis, 1.5))
	modifier.refresh()
	# Change distance between updates. The newly visible mesh already needs the same pose.
	RiderLook.set_detail(rider, 1)
	var close: MeshInstance3D = _mesh(rider, 0)
	var near: MeshInstance3D = _mesh(rider, 1)
	var shape: int = near.find_blend_shape_by_name(&"flex_elbow_L")
	var flex: float = close.get_blend_shape_value(close.find_blend_shape_by_name(&"flex_elbow_L"))
	check(flex > 0.2, "elbow flexes after the first frame")
	check_near(near.get_blend_shape_value(shape), flex, 0.001, "same bend when changing level")
	skeleton.set_bone_pose_rotation(elbow, rest)
	modifier.refresh()
	check_near(near.get_blend_shape_value(shape), 0.0, 0.01, "relaxes after the bend")
	rider.free()


func _at_pose(skeleton: Skeleton3D, bone: String) -> Vector3:
	return skeleton.get_bone_global_pose(skeleton.find_bone(bone)).origin


func test_helmet_comes_off_to_show_a_whole_head() -> void:
	var rider: Node3D = _rider()
	var other: Node3D = _rider()
	var helmet := rider.find_child("Helmet", true, false) as Node3D
	var goggles := rider.find_child("Goggles", true, false) as Node3D
	check(helmet != null and goggles != null, "helmet and goggles are their own objects")
	var look := RiderLook.new()
	look.helmet_on = false
	look.apply_to(rider)
	RiderLook.new().apply_to(other)
	check(not helmet.visible and not goggles.visible, "both come off")
	check((other.find_child("Helmet", true, false) as Node3D).visible, "another rider keeps the helmet")
	check(_mesh(rider, 0, "Head").visible, "the head stays")
	# The whole skull is there, not just what shows through the goggles.
	var box: AABB = _mesh(rider, 0, "Head").get_aabb()
	check(box.size.x > 0.14 and box.size.y > 0.28 and box.size.z > 0.18, "full head, " + str(box.size))
	rider.free()
	other.free()


func test_one_hair_style_shows_and_the_helmet_hides_it() -> void:
	var rider: Node3D = _rider()
	var look := RiderLook.new()
	for style: String in RiderLook.HAIR:
		look.hair = style
		look.helmet_on = false
		look.hair_color = Color(0.3, 0.1, 0.05)
		look.apply_to(rider)
		for other: String in RiderLook.HAIR:
			var mesh := rider.find_child("Hair_" + other, true, false) as MeshInstance3D
			check(mesh != null, "hair mesh " + other)
			check(mesh.visible == (other == style), "%s worn: %s visible is %s" % [style, other, mesh.visible])
		var worn := rider.find_child("Hair_" + style, true, false) as MeshInstance3D
		check((worn.get_surface_override_material(0) as BaseMaterial3D).albedo_color.is_equal_approx(look.hair_color),
				"hair takes the colour")
		var box: AABB = worn.get_aabb()
		check(box.end.y > _mesh(rider, 0, "Head").get_aabb().end.y - 0.002, style + " reaches the crown")
		check(box.position.y > 1.60, style + " stays on the head")
		RiderLook.set_detail(rider, 2)
		check(not worn.visible, "no hair far off")
		RiderLook.set_detail(rider, 0)
		check(worn.visible, "hair returns close up")
		look.helmet_on = true
		look.apply_to(rider)
		check(not worn.visible, style + " is hidden under the helmet")
		RiderLook.set_detail(rider, 0)
		check(not worn.visible, "and stays hidden when the level is set")
	rider.free()


func test_helmet_origin_sits_inside_it_and_it_covers_the_head() -> void:
	var rider: Node3D = _rider()
	var helmet: MeshInstance3D = _mesh(rider, 0, "Helmet")
	var box: AABB = helmet.get_aabb()
	check(box.get_center().length() < 0.06, "origin near the middle of the helmet, " + str(box.get_center()))
	check(box.position.z < -0.18 and box.end.z < 0.19, "peak points to -Z")
	var at: Vector3 = _world(helmet)
	var skull: AABB = _mesh(rider, 0, "Head").get_aabb()
	check(at.y + box.end.y > skull.end.y + 0.01, "shell is above the crown")
	rider.free()


func test_face_has_expressions_that_move_the_right_places() -> void:
	var rider: Node3D = _rider()
	var head: MeshInstance3D = _mesh(rider, 0, "Head")
	var mesh := head.mesh as ArrayMesh
	var surface: int = _surface(mesh, "skin")
	var rest: PackedVector3Array = mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
	var shapes: Array = mesh.surface_get_blend_shape_arrays(surface)
	var relative: bool = mesh.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_RELATIVE
	for name: StringName in EXPRESSIONS:
		var k: int = head.find_blend_shape_by_name(name)
		check(k >= 0, "expression " + name)
		if k < 0:
			continue
		var target: PackedVector3Array = shapes[k][Mesh.ARRAY_VERTEX]
		var moved: int = 0
		var lowest: float = 9.0
		var back: int = 0
		for v: int in rest.size():
			var delta: Vector3 = target[v] if relative else target[v] - rest[v]
			if delta.length() > 0.001:
				moved += 1
				lowest = minf(lowest, rest[v].y)
				if rest[v].z > 0.02:
					back += 1
		check(moved > 20, "%s moves %d vertices" % [name, moved])
		check(back == 0, "%s leaves the back of the head alone" % name)
		if name == &"blink":
			check(lowest > 1.63, "blink stays round the eyes, lowest %.3f" % lowest)
		if name == &"jaw_open":
			check(lowest < 1.60, "the jaw reaches the chin, lowest %.3f" % lowest)
	rider.free()
