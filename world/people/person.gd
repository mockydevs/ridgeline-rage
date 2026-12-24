class_name Person
extends Node3D
## Somebody in everyday clothes who can stand, walk, run and sit. Uses the riders' two bodies with
## their own faces and hair; what they wear is painted by where it is on the body. Faces -z, soles
## at y = 0. Set `gait` (or `sitting`) and it moves by itself.

const SLEEVE: float = 0.40 ## m from the middle of the body to the end of a short sleeve
const ANKLE: float = 0.098 ## m over the sole
const JACKET := Color(0.90, 0.30, 0.05)
## Shirt, trousers, shoes.
const CLOTHES: Array[Array] = [
	[Color(0.60, 0.48, 0.14), Color(0.16, 0.19, 0.30), Color(0.10, 0.07, 0.05)],
	[Color(0.16, 0.34, 0.42), Color(0.24, 0.22, 0.19), Color(0.07, 0.07, 0.07)],
	[Color(0.50, 0.13, 0.20), Color(0.11, 0.11, 0.14), Color(0.16, 0.10, 0.07)],
	[Color(0.66, 0.66, 0.62), Color(0.20, 0.26, 0.38), Color(0.09, 0.08, 0.07)],
	[Color(0.20, 0.36, 0.20), Color(0.30, 0.25, 0.18), Color(0.08, 0.07, 0.06)],
]
const HAIR: Array[String] = ["crop", "shaved", "twists", "cornrows"]
const LIMBS: Array[Array] = [["LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "LeftToes", "LeftUpperArm", "LeftLowerArm", "LeftHand"],
	["RightUpperLeg", "RightLowerLeg", "RightFoot", "RightToes", "RightUpperArm", "RightLowerArm", "RightHand"]]

var gait: float = 0.0 ## m/s it is walking at
var sitting: bool = false: ## on something `seat` m over its feet
	set(value):
		sitting = value
		_posed = false
var seat: float = 0.4
var swimming: bool = false: ## at the surface; the node is then at the depth Walker.FLOAT
	set(value):
		swimming = value
		_posed = false
var tiller: bool = false ## the left hand reaches back for a boat's engine

var _skeleton: Skeleton3D
var _phase: float = 0.0
var _swing: float = 0.0
var _posed: bool = false
var _flat: float = 0.0 ## 1 lies along the water
var _whole: Dictionary = {} # bone -> Transform3D, as posed, in the skeleton's space

static var _dressed: Dictionary = {}


## who: any number; the same number is the same person. jacket: wears a life jacket.
func setup(who: int, jacket: bool = false, close: bool = false) -> void:
	var body: String = "woman" if who % 5 in [1, 3] else "man"
	var look: RiderLook = RiderLook.for_body(body)
	look.helmet_on = false
	look.hair = HAIR[3 if body == "woman" else who % 3]
	look.skin = RiderLook.SKIN_TONES[(who * 7 + 3) % RiderLook.SKIN_TONES.size()]
	var model := (load(RiderFigure.MODELS[body]) as PackedScene).instantiate() as Node3D
	add_child(model)
	look.apply_to(model)
	RiderLook.set_detail(model, 1)
	if close:
		(model.find_child("Head_LOD0", true, false) as MeshInstance3D).visible = true
		(model.find_child("Head_LOD1", true, false) as MeshInstance3D).visible = false
	_skeleton = model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	for node: Node in _skeleton.find_children("*", "RiderCorrectives", true, false):
		node.free()
	var suit := model.find_child("Rider_LOD1", true, false) as MeshInstance3D
	suit.mesh = _dress(body, who % CLOTHES.size(), jacket, look.skin, suit.mesh)
	for surface: int in suit.mesh.get_surface_count():
		suit.set_surface_override_material(surface, null)
	_phase = who * 1.7
	pose(0.0)


static func _dress(body: String, clothes: int, jacket: bool, skin: Color, from: Mesh) -> ArrayMesh:
	var key: String = "%s %d %s %s" % [body, clothes, jacket, skin]
	if _dressed.has(key):
		return _dressed[key]
	var cloth := StandardMaterial3D.new()
	cloth.vertex_color_use_as_albedo = true
	cloth.vertex_color_is_srgb = true
	cloth.roughness = 0.88
	var made := ArrayMesh.new()
	var tall: float = 0.94 if body == "woman" else 1.0
	for surface: int in from.get_surface_count():
		var arrays: Array = from.surface_get_arrays(surface)
		var slot: String = from.surface_get_material(surface).resource_name
		var colours: PackedColorArray = []
		for point: Vector3 in arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array:
			var at: Vector3 = point / tall
			var colour: Color = CLOTHES[clothes][0]
			if slot == "gloves" or absf(at.x) > SLEEVE:
				colour = skin
			elif at.y < BodaMeshes.SHOE_TOP:
				colour = CLOTHES[clothes][2]
			elif at.y < BodaMeshes.WAIST:
				colour = CLOTHES[clothes][1]
			elif jacket and at.y > 1.08 and absf(at.x) < 0.19:
				colour = JACKET
			colours.append(colour)
		arrays[Mesh.ARRAY_COLOR] = colours
		made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, from.surface_get_format(surface) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
		made.surface_set_material(surface, cloth)
	_dressed[key] = made
	return made


func _process(delta: float) -> void:
	# Whoever only sits or stands needs no new pose every frame.
	if gait > 0.05 or _swing > 0.01 or swimming or not _posed:
		pose(delta)


func pose(delta: float) -> void:
	_posed = true
	_swing = move_toward(_swing, clampf(gait / 2.0, 0.0, 1.5) if gait > 0.05 else 0.0, delta * 5.0)
	_phase = wrapf(_phase + delta * TAU * (0.55 + 0.32 * gait) * float(gait > 0.05), 0.0, TAU)
	_whole.clear()
	if swimming:
		_phase = wrapf(_phase + delta * 3.0, 0.0, TAU)
	# Upright to tread water, along the surface to swim.
	if swimming or _flat > 0.0:
		_flat = move_toward(_flat, clampf(gait, 0.0, 1.0), delta * 2.5) if swimming else 0.0
		rotation.x = -1.3 * _flat
		position = Vector3(0.0, 1.05 * _flat, 0.9 * _flat)
	var lean: float = 0.10 if sitting else 0.02 + 0.07 * maxf(_swing - 0.8, 0.0) * 2.0
	for bone: String in ["Hips", "Spine", "Chest", "UpperChest", "Neck", "Head", "LeftShoulder", "RightShoulder"]:
		var turn: float = -lean if bone in ["Spine", "Chest", "UpperChest", "LeftShoulder", "RightShoulder"] else 0.0
		_turn(bone, Basis(Vector3.RIGHT, turn))
	for side: int in 2:
		var names: Array = LIMBS[side]
		var out: float = -1.0 if side == 0 else 1.0
		var at: float = _phase + PI * side
		var thigh: float = 0.45 * _swing * sin(at) + 0.06 * _swing
		var knee: float = _swing * (0.12 + 0.95 * maxf(cos(at), 0.0) * minf(0.6 + 0.4 * _swing, 1.3))
		var spread: float = 0.05
		if swimming:
			thigh = 0.35 * sin(_phase * 2.0 + PI * side) + 0.1
			knee = 0.3
		if sitting:
			thigh = 1.35
			knee = 1.35 - 0.25
			spread = 0.16
		_aim(names[0], names[1], _towards(thigh, out * spread))
		_aim(names[1], names[2], _towards(thigh - knee, out * 0.03))
		_turn(names[2], Basis(Vector3.RIGHT, (thigh - knee) * 0.45))
		_turn(names[3], Basis(Vector3.RIGHT, 0.0))
		var arm: float = -0.42 * _swing * sin(at) + 0.04
		var bend: float = 0.18 + 0.75 * maxf(_swing - 0.6, 0.0)
		var hang: float = 0.16
		if swimming:
			arm = lerpf(0.9 + 0.3 * sin(at), -at, _flat)
			bend = lerpf(0.5, 0.25, _flat)
			hang = lerpf(0.7, 0.2, _flat)
		if sitting:
			arm = 0.45
			bend = 0.75
		if tiller and side == 0:
			arm = -0.55
			bend = -0.25
			hang = 0.35
		_aim(names[4], names[5], _towards(arm, out * hang))
		_aim(names[5], names[6], _towards(arm + bend, out * hang * (-0.6 if sitting and not (tiller and side == 0) else 0.3)))
		_turn_with(names[6], names[5])
	# Whichever foot is lower stands on the ground; the seat carries who sits.
	var drop: float = INF
	for side: int in 2:
		drop = minf(drop, (_whole[LIMBS[side][2]] as Transform3D).origin.y - ANKLE)
	var hips: int = _skeleton.find_bone("Hips")
	var height: float = _skeleton.get_bone_rest(hips).origin.y
	_skeleton.set_bone_pose_position(hips, _skeleton.get_bone_rest(hips).origin + Vector3.UP * ((seat + 0.10 - height) if sitting else (0.0 if swimming else -drop)))


## A direction in the figure's space: `forward` rad from straight down to the front.
static func _towards(forward: float, sideways: float) -> Vector3:
	return Vector3(sideways, -cos(forward), -sin(forward)).normalized()


func _parent(index: int) -> Transform3D:
	var above: int = _skeleton.get_bone_parent(index)
	return Transform3D.IDENTITY if above < 0 else _whole.get(_skeleton.get_bone_name(above), _skeleton.get_bone_global_rest(above))


## Gives a bone its rest orientation turned by `by`, all in the figure's space.
func _turn(bone: String, by: Basis) -> void:
	var index: int = _skeleton.find_bone(bone)
	var above: Transform3D = _parent(index)
	var basis_now: Basis = by * _skeleton.get_bone_global_rest(index).basis.orthonormalized()
	_whole[bone] = Transform3D(basis_now, above * _skeleton.get_bone_rest(index).origin)
	_skeleton.set_bone_pose_rotation(index, (above.basis.orthonormalized().inverse() * basis_now).get_rotation_quaternion())


## Points a bone at `way`, by the shortest turn from how it lies at rest.
func _aim(bone: String, next: String, way: Vector3) -> void:
	var from: Vector3 = _skeleton.get_bone_global_rest(_skeleton.find_bone(bone)).origin
	var to: Vector3 = _skeleton.get_bone_global_rest(_skeleton.find_bone(next)).origin
	_turn(bone, Basis(Quaternion((to - from).normalized(), way)))


## A hand goes on in the line of its arm.
func _turn_with(bone: String, arm: String) -> void:
	var index: int = _skeleton.find_bone(arm)
	_turn(bone, (_whole[arm] as Transform3D).basis * _skeleton.get_bone_global_rest(index).basis.orthonormalized().inverse())


## Where a bone is now, in this node's space. For tests and for hands that hold something.
func joint(bone: String) -> Vector3:
	var hips: Vector3 = (_whole["Hips"] as Transform3D).origin
	return (_whole[bone] as Transform3D).origin - hips + _skeleton.get_bone_pose_position(_skeleton.find_bone("Hips"))
