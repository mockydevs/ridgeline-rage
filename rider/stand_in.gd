class_name RiderStandIn
extends RefCounted
## A plain rider in off-road gear, used until assets/rider/rider.glb exists. Same bone names and
## rest pose: T-pose, 1.78 m, facing -Z, soles at y = 0. One rigidly skinned mesh.

const FINGERS: Array[String] = ["Index", "Middle", "Ring", "Little"]

## Name, parent, rest position of the left side (mirrored for the right).
const CENTRE: Array[Array] = [
	["Hips", "", Vector3(0, 0.97, 0)], ["Spine", "Hips", Vector3(0, 1.07, 0.01)],
	["Chest", "Spine", Vector3(0, 1.19, 0.015)], ["UpperChest", "Chest", Vector3(0, 1.31, 0.01)],
	["Neck", "UpperChest", Vector3(0, 1.49, 0.01)], ["Head", "Neck", Vector3(0, 1.58, 0)]]
const SIDE: Array[Array] = [
	["Shoulder", "UpperChest", Vector3(-0.035, 1.44, 0.01)], ["UpperArm", "Shoulder", Vector3(-0.19, 1.45, 0.01)],
	["LowerArm", "UpperArm", Vector3(-0.485, 1.45, 0.02)], ["Hand", "LowerArm", Vector3(-0.745, 1.45, 0.01)],
	["UpperLeg", "Hips", Vector3(-0.095, 0.93, 0)], ["LowerLeg", "UpperLeg", Vector3(-0.098, 0.50, -0.005)],
	["Foot", "LowerLeg", Vector3(-0.10, 0.09, 0.015)], ["Toes", "Foot", Vector3(-0.10, 0.025, -0.13)]]


static var _meshes: Dictionary[int, ArrayMesh] = {}


static func build(detail: int = 0) -> Node3D:
	var root := Node3D.new()
	root.name = "StandIn"
	var skeleton := Skeleton3D.new()
	skeleton.name = "Skeleton3D"
	root.add_child(skeleton)
	var at: Dictionary[String, Vector3] = {}
	for bone: Array in CENTRE:
		_bone(skeleton, at, bone[0], bone[1], bone[2])
	for side: String in ["Left", "Right"]:
		var mirror := Vector3(1.0 if side == "Left" else -1.0, 1.0, 1.0)
		for bone: Array in SIDE:
			var parent: String = bone[1]
			if parent != "Hips" and parent != "UpperChest":
				parent = side + parent
			_bone(skeleton, at, side + bone[0], parent, bone[2] * mirror)
		for f: int in FINGERS.size():
			var z: float = -0.027 + 0.018 * f
			var parent: String = side + "Hand"
			var x: float = -0.835
			for part: String in ["Proximal", "Intermediate", "Distal"]:
				_bone(skeleton, at, side + FINGERS[f] + part, parent, Vector3(x, 1.45, 0.01 + z) * mirror)
				parent = side + FINGERS[f] + part
				x -= 0.036 if part == "Proximal" else 0.026
		var thumb: String = side + "Hand"
		var spot := Vector3(-0.768, 1.438, -0.02)
		for part: String in ["ThumbMetacarpal", "ThumbProximal", "ThumbDistal"]:
			_bone(skeleton, at, side + part, thumb, spot * mirror)
			thumb = side + part
			spot += Vector3(-0.028, -0.003, -0.022)
	skeleton.reset_bone_poses()

	var mesh := MeshInstance3D.new()
	mesh.name = "Body"
	# Every rider shares the meshes: an online race may have thirty.
	if not _meshes.has(detail):
		_meshes[detail] = _mesh(skeleton, at, detail)
	mesh.mesh = _meshes[detail]
	skeleton.add_child(mesh)
	mesh.skeleton = NodePath("..")
	mesh.skin = skeleton.create_skin_from_rest_transforms()
	return root


static func _bone(skeleton: Skeleton3D, at: Dictionary[String, Vector3], bone: String, parent: String,
		position: Vector3) -> void:
	var i: int = skeleton.get_bone_count()
	skeleton.add_bone(bone)
	var origin: Vector3 = position
	if not parent.is_empty():
		skeleton.set_bone_parent(i, skeleton.find_bone(parent))
		origin -= at[parent]
	skeleton.set_bone_rest(i, Transform3D(Basis.IDENTITY, origin))
	at[bone] = position


static func _mesh(skeleton: Skeleton3D, at: Dictionary[String, Vector3], detail: int) -> ArrayMesh:
	var jersey: Array = []
	var black: Array = []
	var white: Array = []
	var sides: int = 6 if detail > 1 else 12
	var limb := func(into: Array, bone: String, from: Vector3, to: Vector3, r0: float, r1: float) -> void:
		var shape := CylinderMesh.new()
		shape.bottom_radius = r0
		shape.top_radius = r1
		shape.height = from.distance_to(to)
		shape.radial_segments = sides
		shape.rings = 0
		var turn := Basis(Quaternion(Vector3.UP, (to - from).normalized()))
		into.append([shape, Transform3D(turn, (from + to) * 0.5), skeleton.find_bone(bone)])
	var ball := func(into: Array, bone: String, centre: Vector3, size: Vector3) -> void:
		var shape := SphereMesh.new()
		shape.radius = 0.5
		shape.height = 1.0
		shape.radial_segments = sides
		shape.rings = maxi(sides / 2, 3)
		into.append([shape, Transform3D(Basis.from_scale(size), centre), skeleton.find_bone(bone)])
	var box := func(into: Array, bone: String, centre: Vector3, size: Vector3) -> void:
		var shape := BoxMesh.new()
		shape.size = size
		into.append([shape, Transform3D(Basis.IDENTITY, centre), skeleton.find_bone(bone)])

	ball.call(black, "Hips", Vector3(0, 0.95, 0.005), Vector3(0.30, 0.19, 0.22))
	limb.call(jersey, "Spine", Vector3(0, 1.0, 0.01), Vector3(0, 1.2, 0.012), 0.125, 0.13)
	ball.call(jersey, "Chest", Vector3(0, 1.23, 0.01), Vector3(0.30, 0.22, 0.22))
	ball.call(jersey, "UpperChest", Vector3(0, 1.36, 0.008), Vector3(0.40, 0.27, 0.25))
	box.call(black, "UpperChest", Vector3(0, 1.34, -0.115), Vector3(0.22, 0.18, 0.03))
	box.call(white, "UpperChest", Vector3(0, 1.34, 0.128), Vector3(0.20, 0.22, 0.03))
	limb.call(black, "Neck", Vector3(0, 1.46, 0.01), Vector3(0, 1.6, 0), 0.055, 0.052)
	ball.call(white, "Head", Vector3(0, 1.665, 0.005), Vector3(0.25, 0.245, 0.29))
	box.call(black, "Head", Vector3(0, 1.665, -0.128), Vector3(0.17, 0.065, 0.045))
	box.call(white, "Head", Vector3(0, 1.595, -0.14), Vector3(0.13, 0.055, 0.08))
	box.call(jersey, "Head", Vector3(0, 1.745, -0.145), Vector3(0.19, 0.018, 0.12))
	for side: String in ["Left", "Right"]:
		var s: float = -1.0 if side == "Left" else 1.0
		var shoulder: Vector3 = at[side + "UpperArm"]
		var elbow: Vector3 = at[side + "LowerArm"]
		var wrist: Vector3 = at[side + "Hand"]
		limb.call(jersey, side + "Shoulder", Vector3(s * 0.04, 1.43, 0.01), shoulder, 0.085, 0.065)
		ball.call(black, side + "UpperArm", shoulder, Vector3(0.14, 0.135, 0.14))
		limb.call(jersey, side + "UpperArm", shoulder, elbow, 0.058, 0.043)
		ball.call(black, side + "LowerArm", elbow, Vector3(0.098, 0.098, 0.098))
		limb.call(jersey, side + "LowerArm", elbow, wrist, 0.046, 0.032)
		box.call(black, side + "Hand", wrist + Vector3(s * 0.045, 0, 0), Vector3(0.095, 0.035, 0.088))
		for finger: String in FINGERS:
			var parts: Array = [finger + "Proximal", finger + "Intermediate", finger + "Distal"]
			for i: int in 3:
				var from: Vector3 = at[side + String(parts[i])]
				var to: Vector3 = at[side + String(parts[i + 1])] if i < 2 else from + Vector3(s * 0.022, 0, 0)
				limb.call(black, side + String(parts[i]), from, to, 0.0105, 0.0095)
		var thumb: Array = ["ThumbMetacarpal", "ThumbProximal", "ThumbDistal"]
		for i: int in 3:
			var from: Vector3 = at[side + String(thumb[i])]
			var to: Vector3 = at[side + String(thumb[i + 1])] if i < 2 else from + Vector3(s * 0.022, 0, -0.016)
			limb.call(black, side + String(thumb[i]), from, to, 0.014, 0.011)
		var hip: Vector3 = at[side + "UpperLeg"]
		var knee: Vector3 = at[side + "LowerLeg"]
		var ankle: Vector3 = at[side + "Foot"]
		limb.call(black, side + "UpperLeg", hip + Vector3(0, 0.02, 0), knee, 0.092, 0.062)
		ball.call(white, side + "LowerLeg", knee + Vector3(0, 0, -0.028), Vector3(0.12, 0.14, 0.105))
		ball.call(black, side + "LowerLeg", knee, Vector3(0.12, 0.12, 0.12))
		limb.call(white, side + "LowerLeg", knee + Vector3(0, -0.06, 0), Vector3(ankle.x, 0.13, 0.012), 0.062, 0.066)
		limb.call(black, side + "Foot", Vector3(ankle.x, 0.17, 0.015), Vector3(ankle.x, 0.04, 0.015), 0.064, 0.064)
		box.call(black, side + "Foot", Vector3(ankle.x, 0.04, -0.045), Vector3(0.115, 0.08, 0.2))
		box.call(black, side + "Toes", Vector3(ankle.x, 0.033, -0.17), Vector3(0.11, 0.066, 0.065))

	var mesh := ArrayMesh.new()
	_surface(mesh, jersey, Color(0.72, 0.13, 0.05), 0.85)
	_surface(mesh, black, Color(0.045, 0.045, 0.05), 0.7)
	_surface(mesh, white, Color(0.82, 0.82, 0.8), 0.45)
	return mesh


## Merges [primitive, transform, bone] triples into one surface with rigid weights.
static func _surface(mesh: ArrayMesh, shapes: Array, colour: Color, roughness: float) -> void:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var indices := PackedInt32Array()
	for entry: Array in shapes:
		var shape: PrimitiveMesh = entry[0]
		var xform: Transform3D = entry[1]
		var bone: int = entry[2]
		var arrays: Array = shape.get_mesh_arrays()
		var first: int = vertices.size()
		var normal_basis: Basis = xform.basis.inverse().transposed()
		for v: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
			vertices.append(xform * v)
			bones.append_array(PackedInt32Array([bone, 0, 0, 0]))
			weights.append_array(PackedFloat32Array([1.0, 0.0, 0.0, 0.0]))
		for n: Vector3 in arrays[Mesh.ARRAY_NORMAL]:
			normals.append((normal_basis * n).normalized())
		for i: int in arrays[Mesh.ARRAY_INDEX]:
			indices.append(first + i)
	var out: Array = []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = vertices
	out[Mesh.ARRAY_NORMAL] = normals
	out[Mesh.ARRAY_BONES] = bones
	out[Mesh.ARRAY_WEIGHTS] = weights
	out[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = roughness
	mesh.surface_set_material(mesh.get_surface_count() - 1, material)
