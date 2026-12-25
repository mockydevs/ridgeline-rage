class_name SpecialUnit
extends RefCounted
## How the armed ones of the police fight, and what they wear: helmets and vests of no real force. They come
## for whoever has a stolen gun, and they shoot. They spread out and go from cover to cover, some moving
## while the others hold the aim; behind cover they come up to shoot and go down again, in the open they
## kneel, or lie flat when it is far.

enum Does { MOVES, HOLDS }

const RAISES: float = 0.7 ## s from seeing somebody to the first shot
const RESTS: Vector2 = Vector2(1.2, 2.4) ## s between two bursts
const BURST: int = 3
const APART: float = 0.12 ## s between the shots of one
const HURTS: float = 8.0 ## a bullet
const SURE: Vector3 = Vector3(0.72, 0.014, 0.065) ## chance to hit close by, less for each m and for each m/s
const FAR: Vector2 = Vector2(11.0, 24.0) ## m from the one they fight that a place should be
const REACH: float = 17.0 ## m they run for a place
const ROOM: float = 4.5 ## m between two of them
const LOW: float = 0.55 ## m over the ground that cover must hide, at least
const EYES: float = 1.45
const HOLDS: Vector2 = Vector2(5.0, 9.0) ## s at a place before the next
const LIES: float = 15.0 ## m from which they lie down in the open
const THICK: float = 0.022 ## m of the vest

static var _cloth: Dictionary = {}
static var _helmet: ArrayMesh
static var _vests: Dictionary = {}

var one: Reaction
var hands: WeaponHands
var pose: ShooterPose
var gun: WeaponDef
var burst: int = 0
var does: Does = Does.HOLDS
var spot := Vector3.INF ## where they are, or are going
var covered: bool = false ## something low stands before the spot
var pinned: float = 0.0 ## s that they stay down, after a bullet
var knows: float = 0.0 ## s they still fight without having seen anybody; the others tell them

var _waits: float = RAISES
var _holds: float = 0.0
var _late: float = 0.0
var _settles: float = 0.0 # s until the pose is taken
var _random := RandomNumberGenerator.new()


func _init(who: Reaction, number: int, with: StringName = &"service_rifle") -> void:
	one = who
	gun = WeaponCatalog.lookup(with)
	_random.seed = 900 + number
	take_up()


func take_up() -> void:
	burst = 0
	_waits = RAISES
	spot = Vector3.INF
	pinned = 0.0
	if not is_instance_valid(hands):
		hands = WeaponHands.give(one.person)
		hands.take(gun)
	if not is_instance_valid(pose):
		pose = ShooterPose.give(one.person)


## The rifle is somebody else's now, or lies there.
func drop() -> void:
	if is_instance_valid(hands):
		hands.let_go()
	hands = null
	stand()


## Up at once.
func stand() -> void:
	_settles = 0.0
	if is_instance_valid(pose):
		pose.rise()


func is_armed() -> bool:
	return is_instance_valid(hands)


## Nobody to shoot at just now: they get up, the barrel low.
func lower() -> void:
	burst = 0
	_waits = RAISES
	spot = Vector3.INF
	_take_pose(ShooterPose.Kind.STAND)
	if is_armed():
		hands.raised = false


func is_down() -> bool:
	return _settles > 0.0 or is_instance_valid(pose) and pose.kind != ShooterPose.Kind.STAND


func _take_pose(to: ShooterPose.Kind) -> void:
	if not is_instance_valid(pose) or pose.kind == to:
		return
	_settles = ShooterPose.TAKES.x + (ShooterPose.TAKES.y if ShooterPose.Kind.PRONE in [to, pose.kind] else 0.0)
	pose.take(to)


## Looks for the next place to fight from. open: (Vector3) -> bool. others: where the rest of them are or go.
func choose(at: Vector3, others: PackedVector3Array, open: Callable, height: Callable) -> void:
	var here: Vector3 = one.person.global_position
	var space: PhysicsDirectSpaceState3D = one.person.get_world_3d().direct_space_state
	var best: float = -INF
	var now: float = Errand.flat(here, at)
	# Each time a little nearer, but never right up to them.
	var wanted: float = clampf(now - 5.0, FAR.x, FAR.y - 4.0)
	for n: int in 22:
		var to: Vector3 = here + Vector3.FORWARD.rotated(Vector3.UP, _random.randf() * TAU) * (REACH * sqrt(_random.randf())) if n > 0 else here
		if height.is_valid():
			to.y = float(height.call(to))
		var far: float = Errand.flat(to, at)
		if n > 0 and (far < FAR.x * 0.8 or far > maxf(FAR.y, now) or open.is_valid() and not open.call(to)):
			continue
		var aim: Vector3 = at + Vector3.UP * 1.2
		if not _clear(space, to + Vector3.UP * EYES, aim):
			continue # nothing to shoot at from there
		var hides: bool = not _clear(space, to + Vector3.UP * LOW, at + Vector3.UP * 1.0)
		var good: float = 3.0 * float(hides) - absf(far - wanted) * 0.12 - Errand.flat(here, to) * 0.05 + _random.randf() * 0.4
		for other: Vector3 in others:
			good -= maxf(ROOM - Errand.flat(other, to), 0.0) * 0.9
			# From several sides, not in a row.
			var angle: float = absf(angle_difference(atan2(other.x - at.x, other.z - at.z), atan2(to.x - at.x, to.z - at.z)))
			good += minf(angle, 1.0) * 0.35
		if good > best:
			best = good
			spot = to
			covered = hides
	if best == -INF:
		spot = here
		covered = false
	_holds = _random.randf_range(HOLDS.x, HOLDS.y)
	_late = 0.0
	does = Does.MOVES if Errand.flat(spot, here) > 1.0 else Does.HOLDS


static func _clear(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> bool:
	var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 3))
	return hit.is_empty() or (hit["position"] as Vector3).distance_to(to) < 0.8


## One step of fighting `at`. may_move: enough of the others hold their aim. True when it is time for a new place.
func fights(at: Vector3, may_move: bool, delta: float) -> bool:
	pinned -= delta
	_settles -= delta
	hands.raised = does == Does.HOLDS
	if does == Does.MOVES:
		_late += delta
		_take_pose(ShooterPose.Kind.STAND)
		if Errand.flat(one.person.global_position, spot) < 0.7 or _late > 7.0:
			does = Does.HOLDS
			_waits = minf(_waits, 0.35)
		return false
	_holds -= delta
	var far: float = Errand.flat(one.person.global_position, at)
	var to: ShooterPose.Kind
	if covered:
		# Up to shoot, down in between.
		to = ShooterPose.Kind.STAND if pinned <= 0.0 and (burst > 0 or _waits < 0.55) else ShooterPose.Kind.KNEEL
	elif pinned > 0.0 or far > LIES:
		to = ShooterPose.Kind.PRONE
	else:
		to = ShooterPose.Kind.KNEEL
	_take_pose(to)
	return _holds <= 0.0 and may_move and burst <= 0


## Whether a shot falls now.
func fires(at: Vector3, delta: float) -> bool:
	if not is_armed() or does == Does.MOVES:
		return false
	var from: Vector3 = hands.muzzle()
	var to: Vector3 = at + Vector3.UP * 1.2 - from
	hands.pitch = clampf(atan2(to.y, Vector2(to.x, to.z).length()), -0.6, 0.7)
	_waits -= delta
	if _waits > 0.0 or pinned > 0.0 or _settles > 0.0 or (-one.person.global_basis.z).angle_to(Vector3(to.x, 0.0, to.z)) > 0.25:
		return false
	if burst <= 0:
		burst = BURST
	burst -= 1
	_waits = APART if burst > 0 else _random.randf_range(RESTS.x, RESTS.y)
	hands.shot(0.5)
	return true


## A steady shot is surer: kneeling, and more so lying.
func hits(far: float, pace: float, hidden: bool) -> bool:
	var sure: float = SURE.x - far * SURE.y - pace * SURE.z + [0.0, 0.05, 0.10][pose.kind]
	return _random.randf() < clampf(sure, 0.06, 0.7) * (0.5 if hidden else 1.0)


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
