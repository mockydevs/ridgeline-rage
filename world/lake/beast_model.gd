class_name BeastModel
extends Node3D
## A hippo or a Nile crocodile as it is met in the lake: made from rings along the body, painted by
## vertex, on a spine that bends, twists and swings from head to tail. Faces -z, the water line at y = 0.

## Rings from nose to tail: z, y of the middle, half width, half height.
const HIPPO: Array[Array] = [
	[-2.02, -0.10, 0.02, 0.02], [-2.00, -0.08, 0.25, 0.16], [-1.86, -0.06, 0.33, 0.22], [-1.66, -0.03, 0.29, 0.21],
	[-1.42, 0.02, 0.23, 0.21], [-1.20, 0.04, 0.27, 0.27], [-0.98, -0.02, 0.33, 0.34], [-0.70, -0.14, 0.45, 0.45],
	[-0.30, -0.26, 0.60, 0.58], [0.20, -0.30, 0.68, 0.64], [0.75, -0.30, 0.70, 0.65], [1.20, -0.30, 0.62, 0.60],
	[1.50, -0.32, 0.42, 0.46], [1.66, -0.32, 0.16, 0.24], [1.72, -0.30, 0.02, 0.02]]
const CROCODILE: Array[Array] = [
	[-2.05, -0.02, 0.02, 0.01], [-2.03, -0.02, 0.09, 0.04], [-1.92, -0.01, 0.11, 0.05], [-1.62, -0.01, 0.10, 0.05],
	[-1.40, 0.00, 0.14, 0.07], [-1.22, 0.02, 0.20, 0.11], [-1.00, 0.00, 0.21, 0.13], [-0.80, -0.03, 0.20, 0.14],
	[-0.40, -0.05, 0.31, 0.18], [0.10, -0.06, 0.36, 0.20], [0.55, -0.06, 0.30, 0.18], [0.85, -0.05, 0.19, 0.15]]
const TAIL: Array[Array] = [
	[0.80, -0.05, 0.20, 0.15], [1.20, -0.05, 0.14, 0.14], [1.60, -0.04, 0.09, 0.13], [2.00, -0.03, 0.05, 0.11],
	[2.35, -0.02, 0.03, 0.08], [2.55, -0.02, 0.01, 0.02]]
const ROUND: int = 28
const FINER: int = 4 ## rings between two of those above

## Where the spine bends, front to back: z of each joint. The first is the head's, NECK the body's.
const JOINTS: Dictionary = {
	&"crocodile": [-1.16, -0.78, -0.34, 0.10, 0.52, 0.92, 1.28, 1.62, 1.96, 2.28],
	&"hippo": [-1.05, -0.62, 0.10, 0.85],
}
const MIDDLE: Dictionary = {&"crocodile": 3, &"hippo": 2} ## the joint that carries all others
const STEP: float = 1.0 / 60.0 ## s
const RUNS: float = 0.036 ## s a movement takes from one joint to the next

static var _grains: Dictionary = {}

var kind: StringName
var skeleton: Skeleton3D
var toss := Vector3.ZERO ## the head against the body: up, to the left, tilted; rad
var roll: float = 0.0 ## rad the head has turned about the body's length
var beating: float = 0.0 ## 0 to 1, how hard the tail lashes
var _swim: float = 0.0
var _past: Array = [] ## [toss, roll] of the last moments, newest first, STEP apart
var _late: float = 0.0
var _legs: float = 0.0


func build(p_kind: StringName) -> void:
	kind = p_kind
	var hippo: bool = kind == &"hippo"
	var hide := StandardMaterial3D.new()
	hide.vertex_color_use_as_albedo = true
	hide.vertex_color_is_srgb = true
	hide.roughness = 0.38 if hippo else 0.5
	hide.metallic_specular = 0.5 if hippo else 0.3
	_grain(hide, hippo)
	hide.cull_mode = BaseMaterial3D.CULL_DISABLED
	var top: Color = Color(0.27, 0.21, 0.21) if hippo else Color(0.20, 0.21, 0.13)
	var under: Color = Color(0.55, 0.38, 0.35) if hippo else Color(0.55, 0.52, 0.36)
	_build_spine()
	var tool := _tool()
	_rings(tool, HIPPO if hippo else CROCODILE, top, under)
	if hippo:
		for side: float in [-1.0, 1.0]:
			_ball(tool, Vector3(side * 0.19, 0.27, -1.28), Vector3(0.075, 0.075, 0.085), top * 1.1)
			_ball(tool, Vector3(side * 0.225, 0.29, -1.32), Vector3(0.035, 0.035, 0.035), Color(0.03, 0.02, 0.02))
			_ball(tool, Vector3(side * 0.20, 0.29, -1.02), Vector3(0.050, 0.085, 0.028), top * 1.25)
			_ball(tool, Vector3(side * 0.205, 0.295, -1.043), Vector3(0.030, 0.055, 0.015), under)
			_ball(tool, Vector3(side * 0.14, 0.15, -1.88), Vector3(0.05, 0.04, 0.06), top * 0.6)
	else:
		for side: float in [-1.0, 1.0]:
			_ball(tool, Vector3(side * 0.095, 0.12, -1.20), Vector3(0.05, 0.05, 0.07), top * 1.15)
			_ball(tool, Vector3(side * 0.12, 0.135, -1.22), Vector3(0.026, 0.028, 0.03), Color(0.65, 0.55, 0.10))
			_ball(tool, Vector3(side * 0.05, 0.035, -1.95), Vector3(0.028, 0.022, 0.035), top * 0.8)
			# Two rows of scales along the back, and teeth outside the lips.
			for i: int in 11:
				_spike(tool, Vector3(side * 0.10, 0.10 + 0.035 * sin(PI * i / 11.0), -0.62 + i * 0.14), 0.05, 0.055, top * 0.75)
			for i: int in 9:
				_spike(tool, Vector3(side * (0.095 + 0.004 * i), -0.03, -1.95 + i * 0.08), 0.016, -0.04, Color(0.85, 0.82, 0.70))
	_part(tool, hide, "")
	var chin := _tool()
	if hippo:
		_rings(chin, [[-0.78, -0.10, 0.02, 0.02], [-0.76, -0.10, 0.22, 0.08], [-0.55, -0.12, 0.29, 0.11], [-0.25, -0.12, 0.23, 0.12],
				[0.0, -0.10, 0.18, 0.10], [0.05, -0.10, 0.02, 0.02]], Color(0.62, 0.33, 0.32), under)
		for side: float in [-1.0, 1.0]:
			_spike(chin, Vector3(side * 0.17, -0.05, -0.66), 0.04, 0.22, Color(0.86, 0.82, 0.68))
			_spike(chin, Vector3(side * 0.06, -0.05, -0.70), 0.03, 0.14, Color(0.86, 0.82, 0.68))
	else:
		_rings(chin, [[-0.84, -0.03, 0.01, 0.01], [-0.82, -0.03, 0.075, 0.025], [-0.45, -0.03, 0.085, 0.03], [-0.1, -0.03, 0.15, 0.05],
				[0.1, -0.03, 0.17, 0.06]], Color(0.66, 0.50, 0.38), under)
		for side: float in [-1.0, 1.0]:
			for i: int in 8:
				_spike(chin, Vector3(side * 0.07, -0.01, -0.78 + i * 0.09), 0.016, 0.045, Color(0.85, 0.82, 0.70))
	_part(chin, hide, "jaw")
	if not hippo:
		for side: float in [-1.0, 1.0]:
			for rear: bool in [false, true]:
				var leg := _tool()
				var from := Vector3(side * 0.22, -0.10, 0.50 if rear else -0.42)
				var big: float = 1.2 if rear else 1.0
				var elbow: Vector3 = from + Vector3(side * 0.20, -0.02, 0.13 if rear else 0.12) * big
				var wrist: Vector3 = elbow + Vector3(side * 0.05, -0.10, -0.17 if rear else -0.15) * big
				_limb(leg, [from, elbow, wrist, wrist + Vector3(side * 0.03, -0.02, -0.05)], [0.085 * big, 0.062 * big, 0.040 * big, 0.045 * big], top.lerp(under, 0.15))
				for toe: int in 4:
					var way := Vector3(side * (0.02 + 0.035 * (toe - 1.0)), -0.02, -0.13 + 0.012 * absf(toe - 1.5)) * big
					_limb(leg, [wrist + Vector3(side * 0.03 + 0.016 * (toe - 1.5), -0.02, -0.05), wrist + Vector3(side * 0.03, -0.02, -0.05) + way], [0.017, 0.006], top * 0.85)
				_part(leg, hide, "leg%d%d" % [int(side > 0.0), int(rear)])
		var back := _tool()
		_rings(back, TAIL, top, under)
		for i: int in 12:
			_spike(back, Vector3(0.0, 0.10 - 0.004 * i, 0.85 + i * 0.13), 0.05, 0.085, top * 0.75)
		_part(back, hide, "")


## open: 0 to 1; speed in m/s, for the tail.
func move(delta: float, open: float, speed: float) -> void:
	_late += delta
	while _late >= STEP or _past.is_empty():
		_late = maxf(_late - STEP, 0.0)
		_past.push_front([toss, roll])
		if _past.size() > 40:
			_past.pop_back()
	skeleton.set_bone_pose_rotation(skeleton.find_bone("jaw"), Quaternion(Vector3.RIGHT, -open * (1.15 if kind == &"hippo" else 0.65)))
	_swim += delta * (1.5 + absf(speed) * 2.2 + beating * 7.0)
	var joints: int = (JOINTS[kind] as Array).size()
	var middle: int = MIDDLE[kind]
	var rolls: PackedFloat32Array = []
	for i: int in joints:
		rolls.append(_then(i)[1])
	for i: int in joints:
		var was: Vector3 = _then(i)[0]
		var by := Vector3.ZERO
		if i < middle:
			# The neck bends most, the shoulders follow.
			by = was * [0.42, 0.36, 0.30][mini(i, 2)]
			by.y -= 0.03 * minf(absf(speed), 3.0) * sin(_swim + 1.2 * (middle - i))
			by.z += rolls[i] - rolls[i + 1]
		elif i == middle:
			# What the head throws one way pushes the body the other way.
			by = Vector3(was.x * 0.10, -was.y * 0.35, rolls[i])
		else:
			var back: int = i - middle
			var wave: float = (0.05 + 0.035 * minf(absf(speed), 4.0) + 0.13 * beating) * (0.4 + 0.22 * back)
			by = Vector3(-was.x * 0.05, wave * sin(_swim - 0.75 * back) - was.y * 0.16, rolls[i] - rolls[i - 1])
		skeleton.set_bone_pose_rotation(i, Basis.from_euler(by).get_rotation_quaternion())
	if kind != &"crocodile":
		return
	# Legs lie along the body to swim and row wildly in a fight.
	_legs += delta * (2.0 + 9.0 * beating)
	for side: int in 2:
		for rear: int in 2:
			var out: float = side * 2.0 - 1.0
			var row: float = sin(_legs + side * 2.6 + rear * 1.4) * (0.10 + 0.55 * beating)
			var folded: float = (1.0 - beating) * minf(absf(speed) * 0.35, 1.0)
			skeleton.set_bone_pose_rotation(skeleton.find_bone("leg%d%d" % [side, rear]), Basis.from_euler(Vector3(row * 0.6, -out * (folded * 0.9 + row), out * row * 0.5)).get_rotation_quaternion())


## Toss and roll as they were when they set out from the head for this joint.
func _then(joint: int) -> Array:
	return _past[mini(roundi(joint * RUNS / STEP), _past.size() - 1)]


## The head in the world: origin at its joint, faces -z.
func head() -> Transform3D:
	return global_transform * skeleton.transform * skeleton.get_bone_global_pose(0)


static func _tool() -> SurfaceTool:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	return tool


func _build_spine() -> void:
	skeleton = Skeleton3D.new()
	add_child(skeleton)
	var joints: Array = JOINTS[kind]
	var middle: int = MIDDLE[kind]
	for i: int in joints.size():
		skeleton.add_bone("s%d" % i)
	for i: int in joints.size():
		var parent: int = -1 if i == middle else (i + 1 if i < middle else i - 1)
		if parent >= 0:
			skeleton.set_bone_parent(i, parent)
		skeleton.set_bone_rest(i, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0 if parent >= 0 else -0.05, float(joints[i]) - (float(joints[parent]) if parent >= 0 else 0.0))))
	_hang("jaw", 0, Vector3(0.0, -0.10, -1.20) if kind == &"hippo" else Vector3(0.0, -0.05, -1.18))
	if kind == &"crocodile":
		for side: int in 2:
			_hang("leg%d0" % side, 2, Vector3((side * 2 - 1) * 0.22, -0.10, -0.42))
			_hang("leg%d1" % side, 4, Vector3((side * 2 - 1) * 0.22, -0.10, 0.50))
	skeleton.reset_bone_poses()


func _hang(called: String, from: int, at: Vector3) -> void:
	var bone: int = skeleton.add_bone(called)
	skeleton.set_bone_parent(bone, from)
	skeleton.set_bone_rest(bone, Transform3D(Basis.IDENTITY, at - skeleton.get_bone_global_rest(from).origin))


## Lays a part on the spine, or on one bone alone.
func _part(tool: SurfaceTool, material: Material, on: String) -> void:
	var data: Array = tool.commit_to_arrays()
	var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var alone: int = skeleton.find_bone(on) if on != "" else -1
	var offset: Vector3 = skeleton.get_bone_global_rest(alone).origin if on == "jaw" else Vector3.ZERO
	var joints: Array = JOINTS[kind]
	var bones: PackedInt32Array = []
	var weights: PackedFloat32Array = []
	var uvs: PackedVector2Array = []
	for i: int in points.size():
		points[i] += offset
		var at: Vector3 = points[i]
		uvs.append(Vector2(atan2(at.x, -(at.y + 0.05)) / TAU * (4.0 if kind == &"hippo" else 2.0), at.z * (0.9 if kind == &"hippo" else 1.5)))
		if i % 3 == 2: # no triangle runs back round the belly
			for k: int in [1, 2]:
				var whole: float = 4.0 if kind == &"hippo" else 2.0
				uvs[i - 2 + k].x = uvs[i - 2].x + wrapf(uvs[i - 2 + k].x - uvs[i - 2].x, -whole * 0.5, whole * 0.5)
		if alone >= 0:
			bones.append_array([alone, 0, 0, 0])
			weights.append_array([1.0, 0.0, 0.0, 0.0])
			continue
		# In front of the middle a bone carries what lies before its joint, behind it what lies after.
		var place: int = 0
		while place < joints.size() and at.z > float(joints[place]):
			place += 1
		var middle: int = MIDDLE[kind]
		var here: int = place if place <= middle else place - 1
		var near: int = here
		var share: float = 0.0
		for joint: int in joints.size():
			var past: float = at.z - float(joints[joint])
			if joint != middle and absf(past) < 0.17:
				var inner: int = joint + 1 if joint < middle else joint - 1
				near = inner if here == joint else joint
				share = 0.5 * (1.0 - smoothstep(0.0, 0.17, absf(past)))
		bones.append_array([here, near, 0, 0])
		weights.append_array([1.0 - share, share, 0.0, 0.0])
	data[Mesh.ARRAY_VERTEX] = points
	data[Mesh.ARRAY_TEX_UV] = uvs
	data[Mesh.ARRAY_BONES] = bones
	data[Mesh.ARRAY_WEIGHTS] = weights
	data[Mesh.ARRAY_NORMAL] = null
	var whole := SurfaceTool.new()
	whole.create_from_arrays(data)
	whole.index()
	whole.generate_normals()
	whole.generate_tangents()
	var mesh := MeshInstance3D.new()
	mesh.mesh = whole.commit()
	mesh.material_override = material
	skeleton.add_child(mesh)
	mesh.skin = skeleton.create_skin_from_rest_transforms()
	mesh.skeleton = NodePath("..")


## A round limb through some points.
static func _limb(tool: SurfaceTool, line: Array, thick: Array, colour: Color) -> void:
	var rings: Array = []
	for i: int in line.size():
		var way: Vector3 = ((line[mini(i + 1, line.size() - 1)] as Vector3) - (line[maxi(i - 1, 0)] as Vector3)).normalized()
		var across: Vector3 = way.cross(Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT).normalized()
		var ring: PackedVector3Array = []
		for k: int in 9:
			var a: float = k % 8 * TAU / 8.0
			ring.append((line[i] as Vector3) + (across * cos(a) + across.cross(way) * sin(a)) * float(thick[i]))
		rings.append(ring)
	tool.set_smooth_group(0)
	tool.set_color(colour)
	for i: int in rings.size() - 1:
		for k: int in 8:
			for pick: Vector2i in [Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0), Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				tool.add_vertex(rings[i + pick.x][k + pick.y])


## Folds for a hippo, scales for a crocodile, laid on from all sides.
static func _grain(hide: StandardMaterial3D, hippo: bool) -> void:
	var key: String = "hippo" if hippo else "crocodile"
	if not _grains.has(key):
		var noise := FastNoiseLite.new()
		noise.seed = 5
		if hippo:
			noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
			noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED
			noise.frequency = 0.012
		else:
			noise.noise_type = FastNoiseLite.TYPE_CELLULAR
			noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
			noise.cellular_jitter = 0.55
			noise.frequency = 0.05
			noise.fractal_type = FastNoiseLite.FRACTAL_NONE
		var bumps := NoiseTexture2D.new()
		bumps.noise = noise
		bumps.seamless = true
		bumps.as_normal_map = true
		bumps.bump_strength = 5.0 if hippo else 9.0
		var tones := NoiseTexture2D.new()
		tones.noise = noise
		tones.seamless = true
		var ramp := Gradient.new()
		ramp.set_color(0, Color(0.72, 0.68, 0.66) if hippo else Color(0.45, 0.45, 0.42))
		ramp.set_color(1, Color(1.12, 1.08, 1.06) if hippo else Color(1.25, 1.22, 1.1))
		tones.color_ramp = ramp
		_grains[key] = [bumps, tones]
	hide.normal_enabled = true
	hide.normal_texture = _grains[key][0]
	hide.normal_scale = 0.8
	hide.albedo_texture = _grains[key][1]


## The rings with more between them, on a smooth line.
static func _finer(rings: Array) -> Array:
	var result: Array = []
	for i: int in rings.size() - 1:
		for n: int in FINER:
			var ring: Array = []
			for k: int in 4:
				var value: float = cubic_interpolate(rings[i][k], rings[i + 1][k], rings[maxi(i - 1, 0)][k], rings[mini(i + 2, rings.size() - 1)][k], float(n) / FINER)
				ring.append(value if k < 2 else maxf(value, 0.005))
			result.append(ring)
	result.append(rings[-1])
	return result


static func _rings(tool: SurfaceTool, rings: Array, top: Color, under: Color) -> void:
	rings = _finer(rings)
	tool.set_smooth_group(0)
	for i: int in rings.size() - 1:
		for k: int in ROUND:
			var corners: Array[Vector3] = []
			var colours: Array[Color] = []
			for pick: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var ring: Array = rings[i + pick.x]
				var a: float = (k + pick.y) % ROUND * TAU / ROUND
				corners.append(Vector3(sin(a) * float(ring[2]), float(ring[1]) + cos(a) * float(ring[3]), ring[0]))
				colours.append(under.lerp(top, smoothstep(-0.55, 0.15, cos(a))))
			for n: int in [0, 1, 2, 0, 2, 3]:
				tool.set_color(colours[n])
				tool.add_vertex(corners[n])


static func _ball(tool: SurfaceTool, at: Vector3, size: Vector3, colour: Color) -> void:
	var rings: Array = []
	for i: int in 7:
		var a: float = PI * i / 6.0
		rings.append([at.z - cos(a) * size.z, sin(a)])
	for i: int in 6:
		for k: int in 8:
			for pick: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var a: float = (k + pick.y) * TAU / 8.0
				var ring: Array = rings[i + pick.x]
				tool.set_color(colour)
				tool.add_vertex(Vector3(at.x + sin(a) * size.x * float(ring[1]), at.y + cos(a) * size.y * float(ring[1]), ring[0]))


static func _spike(tool: SurfaceTool, at: Vector3, wide: float, high: float, colour: Color) -> void:
	var tip: Vector3 = at + Vector3(0.0, high, 0.0)
	var base: Array[Vector3] = [at + Vector3(-wide * 0.4, 0, -wide), at + Vector3(wide * 0.4, 0, -wide), at + Vector3(wide * 0.4, 0, wide), at + Vector3(-wide * 0.4, 0, wide)]
	for i: int in 4:
		for corner: Vector3 in [base[i], base[(i + 1) % 4], tip]:
			tool.set_color(colour)
			tool.add_vertex(corner)
