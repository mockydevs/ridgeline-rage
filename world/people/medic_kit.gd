class_name MedicKit
extends RefCounted
## What a medic wears and carries besides the uniform: gloves, boots, a stethoscope, a radio, a belt with
## pouches and a rucksack. All of it lies on the cloth, wherever that is on this body. The
## white cross on green is the ordinary sign for first aid.

const GREEN := Color(0.05, 0.42, 0.24)
const RED := Color(0.74, 0.11, 0.07)
const TAPE := Color(0.86, 0.88, 0.88)
const BLACK := Color(0.10, 0.10, 0.115)

static var _bags: Dictionary = {}
static var _boots: Dictionary = {}


static func dress(person: Person, who: String) -> void:
	person.take_off_shirt()
	var clothes := person.find_child("Clothes", true, false) as MeshInstance3D
	if clothes == null:
		return
	clothes.mesh = load("%smedic_clothes_%s.res" % [Person.DIR, "woman" if who.begins_with("woman") else "man"])
	var cloth: TriangleMesh = clothes.mesh.generate_triangle_mesh()
	_put_on_gloves(person, who)
	_put_on_boots(person, who)
	var neck: float = _rest(person, "Neck").y
	var chest := KitShapes.new()
	_stethoscope(chest, cloth, neck)
	_radio(chest, cloth, neck)
	_attach(person, "UpperChest", chest.part(KitShapes.look(0.42)))
	var belt := KitShapes.new()
	_belt(belt, cloth, _rest(person, "Hips").y)
	_attach(person, "Hips", belt.part(KitShapes.look(0.62)))
	var back: BoneAttachment3D = _attach(person, "UpperChest", bag(true))
	back.name = "Bag"
	var at: Vector3 = _hit(cloth, Vector3(0.0, neck - 0.24, 1.0), Vector3.FORWARD)
	(back.get_child(0) as Node3D).transform = back.get_meta(&"rest") * Transform3D(Basis.IDENTITY, Vector3(0.0, neck - 0.27, at.z + 0.085))


static func _rest(person: Person, bone: String) -> Vector3:
	return (person._bones[bone][2] as Transform3D).origin


## Goes with a bone; what is in it is given where it is on the body at rest.
static func _attach(person: Person, bone: String, what: Node3D) -> BoneAttachment3D:
	var on := BoneAttachment3D.new()
	on.bone_name = bone
	person._skeleton.add_child(on)
	var back: Transform3D = (person._bones[bone][2] as Transform3D).affine_inverse()
	on.set_meta(&"rest", back)
	what.transform = back * what.transform
	on.add_child(what)
	return on


static func _hit(cloth: TriangleMesh, from: Vector3, way: Vector3) -> Vector3:
	var found: Vector3 = _meets(cloth, from, way)
	return found if found != Vector3.INF else from + way


## Where a line meets the cloth, or INF. One that goes exactly between two triangles tries again beside it.
static func _meets(cloth: TriangleMesh, from: Vector3, way: Vector3) -> Vector3:
	for n: int in 5:
		var found: Dictionary = cloth.intersect_ray(from + Vector3(0.00037, 0.00029, 0.00041) * n, way)
		if not found.is_empty():
			return found["position"]
	return Vector3.INF


## On top of the cloth beside the neck: as far in as that is there, not down the collar.
static func _shoulder(cloth: TriangleMesh, at: Vector2, neck: float) -> Vector3:
	for n: int in 12:
		var found: Vector3 = _meets(cloth, Vector3(at.x + signf(at.x) * n * 0.004, neck + 0.3, at.y), Vector3.DOWN)
		if found != Vector3.INF and found.y > neck - 0.10:
			return found + Vector3.UP * 0.008
	return Vector3(at.x, neck - 0.02, at.y)


## The same line, nowhere in the cloth: before it on the chest, and over it on the shoulders.
static func _over(cloth: TriangleMesh, line: PackedVector3Array, off: float) -> PackedVector3Array:
	for n: int in line.size():
		var way := Vector3(0.0, 0.35, -1.0).normalized() if line[n].z < 0.0 else Vector3(0.0, 1.0, 0.25).normalized()
		var found: Vector3 = _meets(cloth, line[n] + way * 0.12, -way)
		if found != Vector3.INF:
			var out: float = (found - line[n]).dot(way) + off
			if out > 0.0:
				line[n] += way * out
	return line


static func _front(cloth: TriangleMesh, x: float, y: float, off: float) -> Vector3:
	return _hit(cloth, Vector3(x, y, -1.0), Vector3.BACK) + Vector3.FORWARD * off


## Round the neck, both ends down the chest.
static func _stethoscope(kit: KitShapes, cloth: TriangleMesh, neck: float) -> void:
	var dark := Color(0.13, 0.14, 0.17)
	var through := PackedVector3Array()
	for one: Vector2 in [Vector2(-0.052, -0.245), Vector2(-0.060, -0.185), Vector2(-0.070, -0.125), Vector2(-0.080, -0.070)]:
		through.append(_front(cloth, one.x, neck + one.y, 0.007))
	for one: Vector2 in [Vector2(-0.088, -0.020), Vector2(-0.080, 0.028)]:
		through.append(_shoulder(cloth, one, neck))
	through.append(_hit(cloth, Vector3(0.0, neck - 0.015, 1.0), Vector3.FORWARD) + Vector3(0.0, 0.004, 0.012))
	for one: Vector2 in [Vector2(0.080, 0.028), Vector2(0.088, -0.020)]:
		through.append(_shoulder(cloth, one, neck))
	for one: Vector2 in [Vector2(0.080, -0.070), Vector2(0.066, -0.125), Vector2(0.052, -0.195)]:
		through.append(_front(cloth, one.x, neck + one.y, 0.007))
	kit.tube(_over(cloth, KitShapes.smooth(through), 0.0055), 0.0046, dark, 8)
	# The disc at one end, the two pieces for the ears at the other.
	var disc: Vector3 = through[0]
	var silver := Color(0.80, 0.82, 0.84)
	kit.cylinder(disc + Vector3(0.0, -0.016, 0.004), disc + Vector3(0.0, -0.016, -0.009), 0.021, silver, 20)
	kit.cylinder(disc + Vector3(0.0, -0.016, -0.009), disc + Vector3(0.0, -0.016, -0.011), 0.017, Color(0.92, 0.92, 0.90), 20)
	var fork: Vector3 = through[-1]
	for side: float in [-1.0, 1.0]:
		var ears := PackedVector3Array([fork])
		for one: Vector2 in [Vector2(0.014, -0.030), Vector2(0.024, -0.070), Vector2(0.010, -0.098)]:
			ears.append(_front(cloth, fork.x + side * one.x, fork.y + one.y, 0.007))
		kit.tube(_over(cloth, KitShapes.smooth(ears, 4), 0.0045), 0.0030, silver, 6)
		kit.soft(Vector3(0.010, 0.012, 0.010), ears[-1], dark, 0.004)


## A handset with an aerial clipped to the chest, its lead down to the pocket.
static func _radio(kit: KitShapes, cloth: TriangleMesh, neck: float) -> void:
	var at: Vector3 = _front(cloth, 0.118, neck - 0.115, 0.014)
	kit.soft(Vector3(0.046, 0.068, 0.026), at, BLACK, 0.007, 2)
	for n: int in 4:
		kit.soft(Vector3(0.028, 0.003, 0.002), at + Vector3(0.0, 0.018 - n * 0.007, -0.0135), Color(0.30, 0.31, 0.33), 0.0008)
	kit.soft(Vector3(0.007, 0.007, 0.003), at + Vector3(0.012, 0.027, -0.0135), Color(0.95, 0.30, 0.10), 0.001)
	var lead := PackedVector3Array([at + Vector3(0.004, -0.033, 0.0)])
	for one: Vector2 in [Vector2(0.122, -0.185), Vector2(0.112, -0.225), Vector2(0.100, -0.262)]:
		lead.append(_front(cloth, one.x, neck + one.y, 0.006))
	var turns := PackedVector3Array()
	var line: PackedVector3Array = _over(cloth, KitShapes.smooth(lead, 26), 0.007)
	for n: int in line.size():
		turns.append(line[n] + Vector3(cos(n * 1.25), 0.0, sin(n * 1.25)) * 0.0042)
	kit.tube(turns, 0.0018, BLACK, 5)


## Pouches, a torch and shears in their holder, round the hips.
static func _belt(kit: KitShapes, cloth: TriangleMesh, hips: float) -> void:
	var high: float = hips + 0.075
	var ring := PackedVector3Array()
	for n: int in 37:
		var way := Vector3(sin(TAU * n / 36.0), 0.0, -cos(TAU * n / 36.0))
		ring.append(_hit(cloth, Vector3(0.0, high, 0.0) + way, -way) + way * 0.004)
	kit.tube(ring, 0.0042, BLACK, 8, 1.0)
	for row: float in [-0.012, 0.012]:
		var next := PackedVector3Array()
		for one: Vector3 in ring:
			next.append(one + Vector3.UP * row)
		kit.tube(next, 0.0048, BLACK, 8)
	kit.soft(Vector3(0.052, 0.040, 0.012), ring[0] + Vector3.FORWARD * 0.004, Color(0.22, 0.22, 0.24), 0.004)
	for one: Array in [[7, Vector3(0.075, 0.095, 0.038), BLACK], [29, Vector3(0.095, 0.085, 0.040), GREEN.darkened(0.35)], [32, Vector3(0.030, 0.120, 0.026), BLACK]]:
		var at: Vector3 = ring[one[0]]
		var way: Vector3 = Vector3(at.x, 0.0, at.z).normalized()
		var size: Vector3 = one[1]
		var place := Transform3D(Basis.looking_at(way), at + way * size.z * 0.5 + Vector3.DOWN * 0.022)
		kit.soft(size, place, one[2], 0.010, 2)
		kit.soft(Vector3(size.x + 0.004, size.y * 0.36, size.z + 0.005), place * Transform3D(Basis.IDENTITY, Vector3(0.0, size.y * 0.33, -0.001)), (one[2] as Color).lightened(0.06), 0.009, 2)
		kit.soft(Vector3(0.012, 0.012, 0.004), place * Transform3D(Basis.IDENTITY, Vector3(0.0, size.y * 0.20, -size.z * 0.5 - 0.004)), Color(0.55, 0.56, 0.58), 0.002)


static func _put_on_gloves(person: Person, who: String) -> void:
	var skin: MeshInstance3D = person._skeleton.get_node(^"Skin")
	var gloves := MeshInstance3D.new()
	gloves.name = "Gloves"
	gloves.mesh = load("%smedic_gloves_%s.res" % [Person.DIR, "woman" if who.begins_with("woman") else "man"])
	gloves.skin = skin.skin
	gloves.skeleton = ^".."
	person._skeleton.add_child(gloves)


static func _put_on_boots(person: Person, who: String) -> void:
	var shoes := person._skeleton.get_node_or_null(^"Shoes") as MeshInstance3D
	if shoes == null or not shoes.material_override is StandardMaterial3D:
		return
	if not _boots.has(who):
		var look: StandardMaterial3D = shoes.material_override.duplicate()
		look.albedo_color = Color(0.050, 0.048, 0.047) if "white" in Person.worn(who).get("Shoes", "") else Color(0.45, 0.43, 0.42)
		look.roughness = 0.42
		_boots[who] = look
	shoes.material_override = _boots[who]


## The rucksack; its back is where -Z is. worn: with the straps over the shoulders.
static func bag(worn: bool = false) -> Node3D:
	if not _bags.has(worn):
		var kit := KitShapes.new()
		kit.soft(Vector3(0.300, 0.400, 0.130), Vector3.ZERO, RED, 0.045, 3)
		kit.soft(Vector3(0.290, 0.085, 0.140), Vector3(0.0, 0.165, 0.004), RED.darkened(0.10), 0.040, 3) # the lid
		kit.soft(Vector3(0.225, 0.175, 0.060), Vector3(0.0, -0.085, 0.078), RED.darkened(0.05), 0.024, 3)
		for side: float in [-1.0, 1.0]:
			kit.soft(Vector3(0.050, 0.190, 0.095), Vector3(side * 0.158, -0.080, 0.0), RED.darkened(0.12), 0.020, 2)
			kit.soft(Vector3(0.022, 0.330, 0.006), Vector3(side * 0.088, 0.020, 0.0665), BLACK, 0.002)
			kit.soft(Vector3(0.030, 0.022, 0.010), Vector3(side * 0.088, 0.108, 0.071), Color(0.2, 0.2, 0.21), 0.003)
		# Zips, tape that shines, and a handle.
		kit.tube(PackedVector3Array([Vector3(-0.108, 0.119, 0.0715), Vector3(0.108, 0.119, 0.0715)]), 0.0032, BLACK, 6)
		kit.tube(PackedVector3Array([Vector3(-0.095, -0.018, 0.108), Vector3(0.095, -0.018, 0.108)]), 0.0030, BLACK, 6)
		kit.soft(Vector3(0.172, 0.022, 0.004), Vector3(0.0, -0.140, 0.1075), TAPE, 0.0015)
		for side: float in [-1.0, 1.0]:
			kit.soft(Vector3(0.004, 0.024, 0.050), Vector3(side * 0.1505, 0.092, 0.0), TAPE, 0.0015)
		kit.tube(KitShapes.smooth(PackedVector3Array([Vector3(-0.045, 0.198, 0.0), Vector3(-0.030, 0.226, 0.0), Vector3(0.030, 0.226, 0.0), Vector3(0.045, 0.198, 0.0)]), 5), 0.007, BLACK, 8)
		kit.soft(Vector3(0.082, 0.082, 0.004), Vector3(0.0, -0.075, 0.1085), GREEN, 0.0015)
		kit.soft(Vector3(0.056, 0.018, 0.004), Vector3(0.0, -0.075, 0.1105), Color.WHITE, 0.001)
		kit.soft(Vector3(0.018, 0.056, 0.004), Vector3(0.0, -0.075, 0.1106), Color.WHITE, 0.001)
		_bags[worn] = kit.mesh(KitShapes.look(0.72))
	var node := Node3D.new()
	var part := MeshInstance3D.new()
	part.mesh = _bags[worn]
	node.add_child(part)
	return node
