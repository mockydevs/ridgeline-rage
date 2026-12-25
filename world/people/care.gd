class_name Care
extends RefCounted
## What medics do for which injury, in which order. After the first aid guide of the WHO and the national
## guidelines for ambulances of the USA: see docs/MEDICAL_CARE.md. It is a game, not a course.

const LIMBS: Array[String] = ["LeftUpperArm", "LeftLowerArm", "RightUpperArm", "RightLowerArm", "LeftUpperLeg", "LeftLowerLeg", "RightUpperLeg", "RightLowerLeg"]
const PROXIMAL: float = 0.063 ## m over the wound that a tourniquet goes, 2 to 3 inches
const JOINT: float = 0.055 ## m at least from a joint
## Which bone comes before and after each part of a limb, and how thick it is in m.
const PARTS: Dictionary = {"LeftUpperArm": ["", "LeftLowerArm", 0.054], "LeftLowerArm": ["LeftUpperArm", "LeftHand", 0.043], "RightUpperArm": ["", "RightLowerArm", 0.054], "RightLowerArm": ["RightUpperArm", "RightHand", 0.043],
		"LeftUpperLeg": ["", "LeftLowerLeg", 0.088], "LeftLowerLeg": ["LeftUpperLeg", "LeftFoot", 0.062], "RightUpperLeg": ["", "RightLowerLeg", 0.088], "RightLowerLeg": ["RightUpperLeg", "RightFoot", 0.062]}
const NAMES: Dictionary = {"Head": "head", "Neck": "neck", "Chest": "chest", "Hips": "belly", "LeftUpperArm": "left arm", "LeftLowerArm": "left forearm", "RightUpperArm": "right arm", "RightLowerArm": "right forearm",
		"LeftUpperLeg": "left thigh", "LeftLowerLeg": "left leg", "RightUpperLeg": "right thigh", "RightLowerLeg": "right leg"}


## The steps after the first grip on what bleeds: [{do, bone, secs, words}]. Heavy bleeding comes first,
## then airway and breathing, then head and neck, then bones; warmth on the stretcher.
static func plan(one: Reaction) -> Array[Dictionary]:
	var steps: Array[Dictionary] = []
	var cut: Wounded = one.wounded
	var limb: String = cut.wound.limb if cut != null else ""
	var heavy: bool = cut != null and cut.is_spent()
	if limb in LIMBS and heavy:
		steps.append({"do": &"tourniquet", "bone": limb, "secs": 2.6, "words": "The bandage is not enough: a tourniquet above the wound, with the time on it. Nobody loosens it before the hospital."})
	if heavy or limb == "Chest" or one.broken != "":
		steps.append({"do": &"oxygen", "bone": "Head", "secs": 1.8, "words": "Awake? Breathing? Oxygen."})
	if needs_collar(one):
		steps.append({"do": &"collar", "bone": "Neck", "secs": 2.2, "words": "Hit that hard, the neck may be hurt too: a collar before anybody moves them."})
	if one.broken != "":
		steps.append({"do": &"splint", "bone": one.broken, "secs": 3.0, "words": "The %s is broken: a splint, and the pulse in the foot before and after." % NAMES[one.broken]})
	return steps


## What is done about the bleeding itself.
static func dressing(limb: String) -> Dictionary:
	match limb:
		"Chest":
			return {"do": &"seal", "words": "An open chest wound: a dressing taped down on three sides, so that air gets out but not in."}
		"Hips":
			return {"do": &"pack", "words": "Too deep to tie off: packed with gauze, pressed, and bandaged."}
		"Neck":
			return {"do": &"bandage", "words": "Steady pressure on the neck. No collar here: it would hide the bleeding."}
	return {"do": &"bandage", "words": "Straight pressure on the wound, then a tight bandage."}


## After a hard blow, never for a cut in the neck.
static func needs_collar(one: Reaction) -> bool:
	return one.broken != "" and (one.wounded == null or one.wounded.wound.limb != "Neck")


## A badly hurt head lies higher.
static func raised(one: Reaction) -> bool:
	return one.wounded != null and one.wounded.wound.limb == "Head"


## Why they are taken along, for whoever waits at the hospital.
static func report(one: Reaction) -> String:
	var what: PackedStringArray = []
	if one.wounded != null:
		what.append("a cut in the %s, bleeding stopped" % NAMES.get(one.wounded.wound.limb, "body"))
	if one.broken != "":
		what.append("hit by a vehicle, %s broken and splinted" % NAMES[one.broken])
	return ", ".join(what) if not what.is_empty() else "beaten down and weak"


## Puts that on them, where it stays.
static func put_on(one: Reaction, do: StringName) -> void:
	var person: Person = one.person
	match do:
		&"bandage", &"pack":
			one.wounded.bind()
		&"seal":
			one.wounded.wound.seal()
			var chest := _on(person, "Chest")
			var at: Vector3 = _rest_of(person, one.wounded)
			var middle := Vector3(0.0, at.y, 0.0)
			var out: Vector3 = (at - middle).normalized()
			var turn := Basis.looking_at(-out)
			_box(chest, person, Vector3(0.115, 0.115, 0.007), Transform3D(turn, at + out * 0.012), Color(0.80, 0.86, 0.88), 0.25)
			for strip: Array in [[Vector3(0.022, 0.13, 0.009), Vector3(-0.055, 0.0, 0.0)], [Vector3(0.022, 0.13, 0.009), Vector3(0.055, 0.0, 0.0)], [Vector3(0.13, 0.022, 0.009), Vector3(0.0, 0.055, 0.0)]]:
				_box(chest, person, strip[0], Transform3D(turn, at + out * 0.013 + turn * (strip[1] as Vector3)), Color(0.92, 0.91, 0.87), 0.9)
		&"tourniquet":
			_tie(person, one.wounded)
		&"oxygen":
			var head := _on(person, "Head")
			var joint: Vector3 = (person._bones["Head"][2] as Transform3D).origin
			var mask := _ball(head, person, Vector3(0.058, 0.072, 0.060), joint + Vector3(0.0, 0.030, -0.098), Color(0.72, 0.90, 0.84, 0.55))
			(mask.material as StandardMaterial3D).transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_ball(head, person, Vector3(0.020, 0.020, 0.026), joint + Vector3(0.0, 0.012, -0.135), Color(0.25, 0.62, 0.42))
		&"collar":
			var neck := _on(person, "Neck")
			var from: Vector3 = (person._bones["Neck"][2] as Transform3D).origin
			var to: Vector3 = (person._bones["Head"][2] as Transform3D).origin
			_ring(neck, person, from.lerp(to, 0.55), (to - from).normalized(), Vector2(0.074, 0.082), 0.082, Color(0.90, 0.88, 0.80))
			_ring(neck, person, from.lerp(to, 0.55), (to - from).normalized(), Vector2(0.077, 0.085), 0.020, Color(0.20, 0.36, 0.62))
		&"splint":
			_splint(person, one.broken)


## Takes everything off again.
static func clear(person: Person) -> void:
	for part: Node in person._skeleton.get_children():
		if part.has_meta(&"care"):
			part.queue_free()


## Where the last cut is while the body is at rest.
static func _rest_of(person: Person, cut: Wounded) -> Vector3:
	return (person._bones[cut.wound.limb][2] as Transform3D) * cut.wound._local


static func _joint(person: Person, bone: String) -> Vector3:
	return (person._bones[bone][2] as Transform3D).origin


## A strap round the limb between the wound and the heart, not on a joint, with the rod it is twisted by.
static func _tie(person: Person, cut: Wounded) -> void:
	var place: Array = tourniquet(person, cut)
	var bone: String = place[0]
	var a: Vector3 = _joint(person, bone)
	var b: Vector3 = _joint(person, PARTS[bone][1])
	var along: Vector3 = (b - a).normalized()
	var at: Vector3 = a + along * float(place[1])
	var thick: float = PARTS[bone][2]
	var on := _on(person, bone)
	_ring(on, person, at, along, Vector2(thick, thick), 0.036, Color(0.03, 0.03, 0.035))
	var out := Vector3(0.0, 0.0, -1.0)
	out = (out - along * out.dot(along)).normalized()
	var across: Vector3 = along.cross(out)
	_box(on, person, Vector3(0.10, 0.012, 0.012), Transform3D(Basis(across, out, across.cross(out)), at + out * (thick + 0.010)), Color(0.72, 0.10, 0.06), 0.5)
	_box(on, person, Vector3(0.034, 0.004, 0.030), Transform3D(Basis(across, out, across.cross(out)), at + out * (thick + 0.003) + along * 0.022), Color(0.93, 0.93, 0.90), 0.9)


## [bone, m from its joint] of a tourniquet for that wound.
static func tourniquet(person: Person, cut: Wounded) -> Array:
	var bone: String = cut.wound.limb
	var a: Vector3 = _joint(person, bone)
	var b: Vector3 = _joint(person, PARTS[bone][1])
	var far: float = (_rest_of(person, cut) - a).dot((b - a).normalized()) - PROXIMAL
	if far < JOINT and PARTS[bone][0] != "":
		# Not on the elbow or the knee: over it.
		bone = PARTS[bone][0]
		far = a.distance_to(_joint(person, bone)) - JOINT - 0.02
	return [bone, maxf(far, JOINT)]


## Padded boards along both sides of the leg, past the ankle, and three straps.
static func _splint(person: Person, bone: String) -> void:
	var a: Vector3 = _joint(person, bone)
	var b: Vector3 = _joint(person, PARTS[bone][1])
	var along: Vector3 = (b - a).normalized()
	var out: Vector3 = Vector3.RIGHT - along * along.x
	out = out.normalized()
	var turn := Basis(out, -along, out.cross(-along))
	var on := _on(person, bone)
	var long: float = a.distance_to(b)
	for side: float in [-1.0, 1.0]:
		_box(on, person, Vector3(0.018, long + 0.02, 0.080), Transform3D(turn, a.lerp(b, 0.56) + out * side * 0.070), Color(0.86, 0.36, 0.05), 0.85)
	for k: float in [0.2, 0.55, 0.9]:
		_ring(on, person, a.lerp(b, k), along, Vector2(0.080, 0.080), 0.030, Color(0.05, 0.06, 0.09))


static func _on(person: Person, bone: String) -> BoneAttachment3D:
	var on := BoneAttachment3D.new()
	on.bone_name = bone
	on.set_meta(&"care", true)
	person._skeleton.add_child(on)
	return on


static func _add(on: BoneAttachment3D, person: Person, mesh: PrimitiveMesh, place: Transform3D, colour: Color, rough: float) -> void:
	var look := StandardMaterial3D.new()
	look.albedo_color = colour
	look.roughness = rough
	look.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.material = look
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.transform = (person._bones[on.bone_name][2] as Transform3D).affine_inverse() * place
	on.add_child(part)


static func _box(on: BoneAttachment3D, person: Person, size: Vector3, place: Transform3D, colour: Color, rough: float) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_add(on, person, mesh, place, colour, rough)


static func _ball(on: BoneAttachment3D, person: Person, size: Vector3, at: Vector3, colour: Color) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 20
	mesh.rings = 10
	_add(on, person, mesh, Transform3D(Basis.from_scale(size), at), colour, 0.2)
	return mesh


## Open at both ends; radii at the top and at the bottom.
static func _ring(on: BoneAttachment3D, person: Person, at: Vector3, along: Vector3, radii: Vector2, high: float, colour: Color) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radii.x
	mesh.bottom_radius = radii.y
	mesh.height = high
	mesh.cap_top = false
	mesh.cap_bottom = false
	mesh.radial_segments = 24
	var turn := Basis(Quaternion(Vector3.UP, along))
	_add(on, person, mesh, Transform3D(turn, at), colour, 0.8)
