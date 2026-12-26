class_name CarryHands
extends FoodHands
## Somebody who carries something on the shoulder or on the head, with one hand on it.

const SACK: StringName = &"sack" ## on the right shoulder
const BASIN: StringName = &"basin" ## on the head

## Where the load is for one of the many, in their space.
const HOLDS: Dictionary = {SACK: Vector3(0.145, 1.555, -0.02), BASIN: Vector3(0.0, 1.74, -0.012)}
const JUTE: Array[Color] = [Color(0.50, 0.40, 0.25), Color(0.57, 0.48, 0.33), Color(0.66, 0.63, 0.56)]
const PLASTIC: Array[Color] = [Color(0.10, 0.24, 0.50), Color(0.55, 0.12, 0.10), Color(0.13, 0.36, 0.20), Color(0.55, 0.42, 0.10)]

var _led: int = -1 # the pose that was led last: each only once
var _held: Node3D # what was carried then
var _place := Transform3D.IDENTITY # where, against the person
var load_: Node3D ## what is carried now, or null
var kind: StringName
var _crown: float = 0.0


static func give(who: Person) -> CarryHands:
	var hands := CarryHands.new()
	hands.name = "CarryHands"
	hands.setup(who)
	return hands


static func thing(what_: StringName, number: int) -> Node3D:
	var random := RandomNumberGenerator.new()
	random.seed = number
	if what_ == SACK:
		return _seen(_sack(JUTE[number % JUTE.size()], random))
	var basin: MeshInstance3D = _seen(_basin(PLASTIC[number % PLASTIC.size()]))
	var kit := KitShapes.new()
	var ripe: bool = number % 2 == 0
	for n: int in 34:
		var a: float = random.randf() * TAU
		var out: float = sqrt(random.randf()) * 0.155
		var at_ := Vector3(cos(a) * out, 0.125 + 0.05 * (1.0 - out / 0.16), sin(a) * out)
		if ripe: # tomatoes
			kit.soft(Vector3.ONE * 0.060, at_, Color(0.50, 0.06, 0.03).lerp(Color(0.60, 0.20, 0.05), random.randf()), 0.029, 2)
		else: # small fish from the lake
			var way := Vector3(cos(a * 3.0), 0.05, sin(a * 3.0)) * 0.05
			kit.tube(PackedVector3Array([at_ - way, at_, at_ + way]), 0.011, Color(0.52, 0.54, 0.52).lerp(Color(0.40, 0.40, 0.34), random.randf()), 6, 0.6)
	var inside: MeshInstance3D = kit.part(KitShapes.look(0.6))
	inside.visibility_range_end = 60.0
	basin.add_child(inside)
	# A ring of rolled cloth between the head and the basin.
	var ring := PackedVector3Array()
	for n: int in 17:
		var a: float = TAU * n / 16.0
		ring.append(Vector3(cos(a) * 0.066, -0.016 + 0.003 * sin(a * 5.0), sin(a) * 0.066))
	var cloth := KitShapes.new()
	cloth.tube(ring, 0.024, [Color(0.55, 0.30, 0.10), Color(0.20, 0.25, 0.45), Color(0.50, 0.12, 0.15)][number % 3], 9)
	var kata: MeshInstance3D = cloth.part(KitShapes.look(0.95))
	kata.visibility_range_end = 40.0
	basin.add_child(kata)
	return basin


## Full in the middle, tied in front, and it hangs over the shoulder before and behind.
static func _sack(colour: Color, random: RandomNumberGenerator) -> ArrayMesh:
	var rings: Array[PackedVector3Array] = []
	var paints: PackedColorArray = []
	var creases: Array[float] = [random.randf() * TAU, random.randf() * TAU]
	for n: int in 23:
		var t: float = n / 11.0 - 1.0 # -1 in front to 1 behind
		var full: float = pow(maxf(1.0 - pow(absf(t), 9.0), 0.0), 0.4)
		if n <= 2:
			full = [0.24, 0.20, 0.42][n] # the neck, tied
		var middle := Vector3(0.0, -0.085 * t * t + (0.012 if n <= 2 else 0.0), t * 0.40)
		var ring := PackedVector3Array()
		for k: int in 20:
			var a: float = TAU * k / 20.0
			var fold: float = 1.0 + 0.045 * sin(a * 3.0 + creases[0] + t * 5.0) + 0.035 * sin(a * 5.0 + creases[1] - t * 11.0) + 0.02 * sin(a * 2.0 + t * 23.0)
			# It lies flat on the shoulder.
			var up: float = sin(a) * (0.105 if sin(a) > 0.0 else 0.075)
			ring.append(middle + Vector3(signf(cos(a)) * pow(absf(cos(a)), 0.75) * 0.165 * full, up * full, 0.0) * fold)
		rings.append(ring)
		paints.append(colour.darkened(0.22 if n == 1 else 0.03 * (n % 2)))
	return _loft(rings, paints)


static func _basin(colour: Color) -> ArrayMesh:
	var rings: Array[PackedVector3Array] = []
	var paints: PackedColorArray = []
	# Up the outside, over the rolled rim, and down the inside.
	for edge: Array in [[0.0, 0.0, 0.1], [0.125, 0.0, 0.1], [0.137, 0.008, 0.05], [0.168, 0.07, 0.0], [0.192, 0.135, 0.0], [0.206, 0.140, -0.06],
			[0.209, 0.147, -0.08], [0.203, 0.152, -0.08], [0.190, 0.148, 0.0], [0.166, 0.075, 0.12], [0.0, 0.070, 0.2]]:
		var ring := PackedVector3Array()
		for k: int in 28:
			ring.append(Vector3(cos(TAU * k / 28.0) * edge[0], edge[1], sin(TAU * k / 28.0) * edge[0]))
		rings.append(ring)
		paints.append(colour.darkened(edge[2]) if edge[2] >= 0.0 else colour.lightened(-edge[2]))
	return _loft(rings, paints)


## One smooth skin over rings of points, each in its colour.
static func _loft(rings: Array[PackedVector3Array], paints: PackedColorArray) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var around_: int = rings[0].size()
	for n: int in rings.size():
		for point: Vector3 in rings[n]:
			tool.set_color(paints[n])
			tool.set_smooth_group(0)
			tool.add_vertex(point)
	for n: int in rings.size() - 1:
		for k: int in around_:
			var a: int = n * around_ + k
			var b: int = n * around_ + (k + 1) % around_
			for i: int in [a, a + around_, b, b, a + around_, b + around_]:
				tool.add_index(i)
	tool.generate_normals()
	return tool.commit()


static func _seen(mesh: ArrayMesh) -> MeshInstance3D:
	var shown := MeshInstance3D.new()
	shown.mesh = mesh
	var paint: StandardMaterial3D = KitShapes.look(0.85)
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	shown.material_override = paint
	shown.visibility_range_end = 130.0
	return shown


## How far the top of the skull is over the head's joint.
func crown() -> float:
	if _crown <= 0.0:
		var skin := skeleton.get_node(^"Skin") as MeshInstance3D
		_crown = skin.mesh.get_aabb().end.y - (_rest["Head"][2] as Transform3D).origin.y
	return _crown


func _process(_delta: float) -> void:
	if load_ == null or not person.visible:
		return
	if person.posed == _led and load_ == _held:
		load_.global_transform = person.global_transform * _place
		return
	_led = person.posed
	_held = load_
	_read()
	var sack: bool = kind == SACK
	if sack:
		_swing("Head", Basis(Vector3.BACK, 0.13)) # the head makes room
	var place := Transform3D.IDENTITY
	if sack:
		var shoulder: Vector3 = (_whole["RightShoulder"] as Transform3D) * (_rest["RightUpperArm"][4] as Vector3)
		place = Transform3D(Basis(Vector3.UP, 0.10), shoulder + Vector3(-0.045, 0.135, -0.02))
	else:
		var head: Transform3D = _whole["Head"]
		place.origin = head.origin + Vector3(0.0, crown() + 0.040, -0.012)
	_place = place
	load_.global_transform = person.global_transform * place
	var hold: Vector3 = place * (Vector3(0.09, -0.09, -0.27) if sack else Vector3(0.205, 0.05, -0.05))
	reach(ARMS[1], hold - (Vector3(-0.35, 0.55, 0.1) if sack else Vector3(-0.1, 1.0, 0.0)).normalized() * GRIP, Vector3(1.0, -0.5, -0.45 if sack else 0.2))
	if sack:
		hand(1, Vector3(-0.55, 0.80, 0.10), Vector3(-0.1, 0.1, 1.0))
	else:
		hand(1, Vector3(-0.10, 1.0, 0.0), Vector3(-1.0, -0.1, 0.0))
	share_twist(1)
	_curled[1] = -1.0
	curl(1, 0.38)
