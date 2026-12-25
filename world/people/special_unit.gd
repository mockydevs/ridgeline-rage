class_name SpecialUnit
extends RefCounted
## What the armed ones of the police do, and what they wear: helmets and vests of no real force. They come
## for whoever has a stolen gun, and they shoot. They keep their distance, and miss more the further away
## and the faster somebody is.

const FAR: Vector2 = Vector2(9.0, 20.0) ## m: between these they stand and shoot
const RAISES: float = 0.9 ## s from seeing somebody to the first shot
const RESTS: Vector2 = Vector2(1.3, 2.5) ## s between two bursts
const BURST: int = 3
const APART: float = 0.12 ## s between the shots of one
const HURTS: float = 8.0 ## a bullet
const SURE: Vector3 = Vector3(0.72, 0.016, 0.065) ## chance to hit close by, less for each m and for each m/s

const THICK: float = 0.022 ## m of the vest

static var _cloth: Dictionary = {}
static var _helmet: ArrayMesh
static var _vests: Dictionary = {}

var one: Reaction
var hands: WeaponHands
var gun: WeaponDef
var burst: int = 0

var _waits: float = RAISES
var _side: float = 1.0
var _turns: float = 0.0
var _random := RandomNumberGenerator.new()


func _init(who: Reaction, number: int, with: StringName = &"service_rifle") -> void:
	one = who
	gun = WeaponCatalog.lookup(with)
	_random.seed = 900 + number
	_side = 1.0 if number % 2 == 0 else -1.0
	take_up()


func take_up() -> void:
	burst = 0
	_waits = RAISES
	if not is_instance_valid(hands):
		hands = WeaponHands.give(one.person)
		hands.take(gun)


## The rifle is somebody else's now, or lies there.
func drop() -> void:
	if is_instance_valid(hands):
		hands.let_go()
	hands = null


func is_armed() -> bool:
	return is_instance_valid(hands)


func lower() -> void:
	burst = 0
	_waits = RAISES
	if is_armed():
		hands.raised = false


## Where they go while they see `at`, m/s.
func moves(at: Vector3, delta: float) -> Vector3:
	var way: Vector3 = at - one.person.global_position
	way.y = 0.0
	var far: float = way.length()
	way = way.normalized()
	_turns -= delta
	if _turns <= 0.0:
		_turns = _random.randf_range(2.0, 4.5)
		_side = -_side
	if far > FAR.y:
		return way * 4.2
	if far < FAR.x * 0.6:
		return -way * 1.6
	return way.cross(Vector3.UP) * _side * 0.7


## Whether a shot falls now.
func fires(at: Vector3, delta: float) -> bool:
	if not is_armed():
		return false
	var from: Vector3 = one.person.global_position + Vector3.UP * 1.45
	var to: Vector3 = at + Vector3.UP * 1.2 - from
	hands.raised = true
	hands.pitch = atan2(to.y, Vector2(to.x, to.z).length())
	_waits -= delta
	if _waits > 0.0 or (-one.person.global_basis.z).angle_to(Vector3(to.x, 0.0, to.z)) > 0.25:
		return false
	if burst <= 0:
		burst = BURST
	burst -= 1
	_waits = APART if burst > 0 else _random.randf_range(RESTS.x, RESTS.y)
	hands.shot(0.5)
	return true


func hits(far: float, pace: float, hidden: bool) -> bool:
	var sure: float = clampf(SURE.x - far * SURE.y - pace * SURE.z, 0.06, 0.7)
	return _random.randf() < sure * (0.5 if hidden else 1.0)


static func dress(person: Person, who: String) -> void:
	Uniforms.put_on(person, who, "police")
	var clothes := person.find_child("Clothes", true, false) as MeshInstance3D
	if clothes != null and clothes.material_override is StandardMaterial3D:
		if not _cloth.has(who):
			var look: StandardMaterial3D = clothes.material_override.duplicate()
			look.albedo_color = Color(0.40, 0.42, 0.36)
			_cloth[who] = look
		clothes.material_override = _cloth[who]
	if _helmet == null:
		_helmet = _dome()
	_wear(person, "Head", _helmet, Vector3(0.0, 0.052, -0.012))
	if clothes == null:
		return
	if not _vests.has(who):
		_vests[who] = _vest(person, clothes)
	var vest := MeshInstance3D.new()
	vest.name = "Vest"
	vest.mesh = _vests[who]
	vest.skin = clothes.skin
	clothes.get_parent().add_child(vest)
	vest.transform = clothes.transform
	vest.skeleton = vest.get_path_to(person._skeleton)


static func _wear(person: Person, bone: String, mesh: ArrayMesh, at: Vector3) -> void:
	var on := BoneAttachment3D.new()
	on.bone_name = bone
	person._skeleton.add_child(on)
	var worn := MeshInstance3D.new()
	worn.mesh = mesh
	var rest: Transform3D = person._skeleton.get_bone_global_rest(person._skeleton.find_bone(bone))
	worn.transform = rest.affine_inverse() * Transform3D(Basis.IDENTITY, rest.origin + at)
	on.add_child(worn)


static func _look(colour: Color, rough: float) -> StandardMaterial3D:
	var look := StandardMaterial3D.new()
	look.albedo_color = colour
	look.roughness = rough
	look.cull_mode = BaseMaterial3D.CULL_DISABLED
	return look


## A helmet down to the ears, open at the face.
static func _dome() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring: int in 10:
		for n: int in 32:
			var corner: Array[Vector3] = []
			for step: Array in [[ring, n], [ring + 1, n], [ring + 1, n + 1], [ring, n + 1]]:
				var round_: float = TAU * float(step[1]) / 32.0
				# Lower at the neck and the ears than over the brow.
				var lowest: float = lerpf(1.50, 2.15, smoothstep(-0.35, 0.35, -cos(round_)))
				var down: float = lowest * float(step[0]) / 10.0
				corner.append(Vector3(sin(round_) * sin(down) * 0.110, cos(down) * 0.128, -cos(round_) * sin(down) * 0.134))
			for c: int in [0, 1, 2, 0, 2, 3]:
				tool.set_smooth_group(0)
				tool.add_vertex(corner[c])
	tool.index()
	tool.generate_normals()
	var mesh: ArrayMesh = tool.commit()
	mesh.surface_set_material(0, _look(Color(0.055, 0.06, 0.055), 0.7))
	return mesh


## A vest cut from the shape of the body itself, so that it fits and moves with it: the chest and the
## belly, pushed out, with a rim where it ends, and three pouches on it.
static func _vest(person: Person, clothes: MeshInstance3D) -> ArrayMesh:
	var bones: Skeleton3D = person._skeleton
	var rest := func(bone: String) -> Vector3: return bones.get_bone_global_rest(bones.find_bone(bone)).origin
	var low: float = (rest.call("Hips") as Vector3).y + 0.13
	var high: float = (rest.call("Neck") as Vector3).y - 0.015
	var arm: Vector3 = rest.call("RightUpperArm")
	var was: Array = clothes.mesh.surface_get_arrays(0)
	var at: PackedVector3Array = was[Mesh.ARRAY_VERTEX]
	var out: PackedVector3Array = was[Mesh.ARRAY_NORMAL]
	var per: int = (was[Mesh.ARRAY_BONES] as PackedInt32Array).size() / at.size()
	var inside := func(v: Vector3) -> bool:
		# Narrower at the shoulders, so that the arms are free.
		return v.y > low and v.y < high and absf(v.x) < lerpf(absf(arm.x) + 0.03, absf(arm.x) - 0.045, smoothstep(arm.y - 0.16, arm.y, v.y))
	var kept: PackedInt32Array = []
	var edges: Dictionary = {}
	var index: PackedInt32Array = was[Mesh.ARRAY_INDEX]
	for t: int in range(0, index.size(), 3):
		if not (inside.call(at[index[t]]) and inside.call(at[index[t + 1]]) and inside.call(at[index[t + 2]])):
			continue
		for c: int in 3:
			kept.append(index[t + c])
			var a: Vector3i = Vector3i(at[index[t + c]] * 5000.0)
			var b: Vector3i = Vector3i(at[index[t + (c + 1) % 3]] * 5000.0)
			if edges.has([b, a]):
				edges.erase([b, a])
			else:
				edges[[a, b]] = Vector2i(index[t + c], index[t + (c + 1) % 3])
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	if per == 8:
		tool.set_skin_weight_count(SurfaceTool.SKIN_8_WEIGHTS)
	var add := func(n: int, thick: float, normal: Vector3) -> void:
		tool.set_normal(normal)
		tool.set_bones((was[Mesh.ARRAY_BONES] as PackedInt32Array).slice(n * per, n * per + per))
		tool.set_weights((was[Mesh.ARRAY_WEIGHTS] as PackedFloat32Array).slice(n * per, n * per + per))
		tool.add_vertex(at[n] + out[n] * thick)
	for n: int in kept:
		add.call(n, THICK, out[n])
	for edge: Vector2i in edges.values():
		var side: Vector3 = (at[edge.y] - at[edge.x]).cross(out[edge.x]).normalized()
		for corner: Array in [[edge.x, THICK], [edge.x, 0.0], [edge.y, 0.0], [edge.x, THICK], [edge.y, 0.0], [edge.y, THICK]]:
			add.call(corner[0], corner[1], side)
	# The pouches, on the belly.
	for x: float in [-0.085, 0.0, 0.085]:
		var spot := Vector3(x, lerpf(low, high, 0.30), 0.0)
		var near: int = -1
		for n: int in at.size():
			if at[n].z < 0.0 and (near < 0 or Vector2(at[n].x - spot.x, at[n].y - spot.y).length() < Vector2(at[near].x - spot.x, at[near].y - spot.y).length()):
				near = n
		var box := BoxMesh.new()
		box.size = Vector3(0.072, 0.125, 0.036)
		var made: Array = box.get_mesh_arrays()
		var middle: Vector3 = at[near] + Vector3(0.0, 0.0, -THICK - 0.014)
		for n: int in made[Mesh.ARRAY_INDEX] as PackedInt32Array:
			tool.set_normal((made[Mesh.ARRAY_NORMAL] as PackedVector3Array)[n])
			tool.set_bones((was[Mesh.ARRAY_BONES] as PackedInt32Array).slice(near * per, near * per + per))
			tool.set_weights((was[Mesh.ARRAY_WEIGHTS] as PackedFloat32Array).slice(near * per, near * per + per))
			tool.add_vertex(middle + (made[Mesh.ARRAY_VERTEX] as PackedVector3Array)[n])
	tool.index()
	var mesh: ArrayMesh = tool.commit()
	mesh.surface_set_material(0, _look(Color(0.075, 0.08, 0.065), 0.92))
	return mesh
