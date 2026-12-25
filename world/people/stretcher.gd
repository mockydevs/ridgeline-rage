class_name Stretcher
extends Node3D
## A bed on wheels for whoever cannot walk: low to be laid on, high to be pushed, and with folded legs in
## the ambulance. -Z is where it is pushed to, the handle is at the other end.

const LONG: float = 1.90
const WIDE: float = 0.56
const LOW: float = 0.36 ## m of the bed over the ground when somebody is laid on it
const HIGH: float = 0.86
const HANDLE := Vector2(0.20, 1.06) ## m from the middle to each hand, and behind the middle
const BACK: float = 0.115 ## m from the middle of somebody to the skin of the back
const RAISED: float = 0.52 ## rad that the back can be put up, 30 degrees
const HINGE: float = 0.13 ## m from the middle towards the head
const TALL: float = 0.88 ## m from the soles to the middle of somebody

static var _made: Array[ArrayMesh] = []

var high: float = LOW
var fold: float = 0.0 ## 0 on its wheels to 1 legs under the bed
var strapped: float = 0.0

var raised: float = 0.0 ## 1 if the back is to go up for them
var leans: float = 0.0 ## 0 flat to 1 up
var head: float = -1.0 ## the end where the head lies: -1 in front, 1 at the handle

var _bed := Node3D.new()
var _foot := Node3D.new()
var _legs: Array[MeshInstance3D] = []
var _body := AnimatableBody3D.new()
var _shape := CollisionShape3D.new()
var _back := Node3D.new() # the part of the bed under the upper body
var _seat := Node3D.new()
var _blanket: MeshInstance3D
var _straps: Array[MeshInstance3D] = []


func _init() -> void:
	add_child(_bed)
	add_child(_foot)
	_bed.add_child(_seat)
	_seat.add_child(_back)
	_back.position.z = -HINGE
	if _made.is_empty():
		_build()
	for one: Array in [[_seat, _made[0]], [_back, _made[1]], [_bed, _made[2]], [_foot, _made[3]]]:
		var part := MeshInstance3D.new()
		part.mesh = one[1]
		(one[0] as Node3D).add_child(part)
	_blanket = _cloth(PackedVector3Array([Vector3(0.304, 0.255, -0.115), Vector3(0.304, 0.275, -0.09), Vector3(0.312, 0.285, 0.02), Vector3(0.314, 0.280, 0.12), Vector3(0.308, 0.262, 0.26), Vector3(0.295, 0.228, 0.42), Vector3(0.294, 0.236, 0.56), Vector3(0.291, 0.290, 0.70), Vector3(0.289, 0.335, 0.80), Vector3(0.285, 0.345, 0.88), Vector3(0.280, 0.310, 0.935), Vector3(0.273, 0.180, 0.965), Vector3(0.268, 0.010, 0.985)]), _look(Color(0.27, 0.36, 0.42), 0.95), 1.0)
	_seat.add_child(_blanket)
	var belt := _look(Color(0.75, 0.30, 0.03), 0.8)
	for one: Array in [[_back, 0.262, -0.24], [_seat, 0.272, 0.24]]:
		var strap := _cloth(PackedVector3Array([Vector3(0.320, float(one[1]) + 0.020, float(one[2]) - 0.026), Vector3(0.320, float(one[1]) + 0.020, float(one[2]) + 0.026)]), belt)
		(one[0] as Node3D).add_child(strap)
		_straps.append(strap)
		var buckle := KitShapes.new()
		buckle.soft(Vector3(0.060, 0.014, 0.062), Vector3(0.05, float(one[1]) + 0.030, one[2]), Color(0.16, 0.16, 0.18), 0.005, 2)
		strap.add_child(buckle.part(KitShapes.look(0.4, 0.3)))
	for side: float in [-1.0, 1.0]:
		for way: float in [-1.0, 1.0]:
			var leg := MeshInstance3D.new()
			leg.mesh = _made[4]
			leg.set_meta(&"way", Vector2(side * 0.23, way))
			add_child(leg)
			_legs.append(leg)
	# Whoever is in the way is not run over, nor walks through it.
	_body.collision_layer = 2
	_body.collision_mask = 0
	_body.sync_to_physics = false
	var box := BoxShape3D.new()
	box.size = Vector3(WIDE + 0.06, 0.80, LONG + 0.10)
	_shape.shape = box
	_shape.position.y = 0.45
	_body.add_child(_shape)
	add_child(_body)
	settle()


## Cushions, frame, wheels and one leg.
static func _build() -> void:
	var metal := Color(0.82, 0.84, 0.86)
	var yellow := Color(0.93, 0.76, 0.10)
	var dark := Color(0.12, 0.12, 0.13)
	var blue := Color(0.15, 0.24, 0.40)
	var sheet := Color(0.86, 0.89, 0.90)
	# Seen from the foot end, with the head at -Z; settle() turns both round if it lies at the other end.
	var upper: float = LONG * 0.5 - HINGE
	var lower: float = LONG * 0.5 + HINGE
	var seat := KitShapes.new()
	for n: int in 2:
		seat.soft(Vector3(WIDE, 0.080, lower * 0.5 - 0.004), Vector3(0.0, -0.040, -HINGE + lower * (0.25 + n * 0.5)), blue, 0.026, 3)
	seat.soft(Vector3(WIDE - 0.05, 0.012, lower - 0.03), Vector3(0.0, 0.001, LONG * 0.5 - lower * 0.5), sheet, 0.005, 2)
	var back := KitShapes.new()
	back.soft(Vector3(WIDE, 0.080, upper - 0.004), Vector3(0.0, -0.040, -upper * 0.5), blue, 0.026, 3)
	back.soft(Vector3(WIDE - 0.05, 0.012, upper - 0.03), Vector3(0.0, 0.001, -upper * 0.5), sheet, 0.005, 2)
	back.soft(Vector3(0.43, 0.075, 0.29), Vector3(0.0, 0.030, -upper + 0.17), Color(0.93, 0.95, 0.96), 0.036, 4)
	var bed := KitShapes.new()
	var end: float = LONG * 0.5
	for side: float in [-1.0, 1.0]:
		var x: float = side * (WIDE * 0.5 + 0.012)
		bed.tube(PackedVector3Array([Vector3(x, -0.090, -end - 0.01), Vector3(x, -0.090, end + 0.01)]), 0.017, yellow, 12)
		# The rail along the side, bent down at both ends.
		bed.tube(KitShapes.smooth(PackedVector3Array([Vector3(x, -0.085, -0.50), Vector3(x + side * 0.012, 0.06, -0.49), Vector3(x + side * 0.012, 0.150, -0.40), Vector3(x + side * 0.012, 0.158, 0.0), Vector3(x + side * 0.012, 0.150, 0.40), Vector3(x + side * 0.012, 0.06, 0.49), Vector3(x, -0.085, 0.50)]), 6), 0.011, metal, 10)
		for z: float in [-0.22, 0.0, 0.22]:
			bed.cylinder(Vector3(x, -0.085, z), Vector3(x + side * 0.012, 0.155, z), 0.0075, metal, 8)
		bed.soft(Vector3(0.026, 0.045, 0.070), Vector3(x + side * 0.004, -0.070, 0.56), Color(0.80, 0.12, 0.07), 0.008, 2)
		bed.tube(KitShapes.smooth(PackedVector3Array([Vector3(side * 0.25, -0.090, end - 0.02), Vector3(side * 0.25, -0.050, end + 0.05), Vector3(side * 0.25, 0.0, HANDLE.y - 0.01)]), 5), 0.013, metal, 10)
	bed.tube(PackedVector3Array([Vector3(-0.265, 0.0, HANDLE.y), Vector3(0.265, 0.0, HANDLE.y)]), 0.016, dark, 12)
	for z: float in [-end, -0.30, 0.30, end]:
		bed.tube(PackedVector3Array([Vector3(-0.29, -0.090, z), Vector3(0.29, -0.090, z)]), 0.013, metal, 8)
	var foot := KitShapes.new()
	for side: float in [-1.0, 1.0]:
		foot.tube(PackedVector3Array([Vector3(side * 0.23, 0.17, -0.70), Vector3(side * 0.23, 0.17, 0.70)]), 0.016, metal, 10)
		for z: float in [-0.66, 0.66]:
			var hub := Vector3(side * 0.23, 0.075, z)
			foot.cylinder(hub + Vector3.LEFT * 0.017, hub + Vector3.RIGHT * 0.017, 0.075, dark, 24)
			foot.cylinder(hub + Vector3.LEFT * 0.020, hub + Vector3.RIGHT * 0.020, 0.048, Color(0.62, 0.65, 0.68), 18)
			foot.cylinder(hub + Vector3.LEFT * 0.030, hub + Vector3.RIGHT * 0.030, 0.011, dark, 10)
			for off: float in [-0.026, 0.026]:
				foot.soft(Vector3(0.006, 0.105, 0.034), hub + Vector3(off, 0.045, 0.0), metal, 0.002)
	for z: float in [-0.58, 0.58]:
		foot.tube(PackedVector3Array([Vector3(-0.23, 0.17, z), Vector3(0.23, 0.17, z)]), 0.012, metal, 8)
	var leg := KitShapes.new()
	leg.tube(PackedVector3Array([Vector3(0.0, 0.0, -0.5), Vector3(0.0, 0.0, 0.5)]), 0.0145, metal, 10, 0.8)
	var shine: StandardMaterial3D = KitShapes.look(0.34, 0.45)
	_made = [seat.mesh(KitShapes.look(0.62)), back.mesh(KitShapes.look(0.62)), bed.mesh(shine), foot.mesh(shine), leg.mesh(shine)]


static func _look(colour: Color, rough: float, metal: float = 0.0) -> StandardMaterial3D:
	var look := StandardMaterial3D.new()
	look.albedo_color = colour
	look.roughness = rough
	look.metallic = metal
	return look


## Lays bed, legs and straps out as `high`, `fold` and `head` have them.
func settle() -> void:
	_shape.disabled = not is_visible_in_tree() or fold > 0.05
	_bed.position.y = high
	_foot.position.y = lerpf(0.0, high - 0.225, fold)
	_seat.rotation.y = 0.0 if head < 0.0 else PI
	_back.rotation.x = leans * RAISED
	var from: float = _foot.position.y + 0.17
	var to: float = high - 0.09
	for leg: MeshInstance3D in _legs:
		var way: Vector2 = leg.get_meta(&"way")
		var a := Vector3(way.x, from, -0.58 * way.y)
		var b := Vector3(way.x, to, 0.58 * way.y)
		var along: Vector3 = b - a
		leg.transform = Transform3D(Basis.looking_at(along.normalized(), Vector3.UP).scaled_local(Vector3(1.0, 1.0, along.length())), (a + b) * 0.5)
	_blanket.visible = strapped > 0.5
	for strap: MeshInstance3D in _straps:
		strap.visible = strapped > 0.5


## Cloth over somebody: at each place along them half its width, its height and where that is.
static func _cloth(rows: PackedVector3Array, look: Material, folds: float = 0.0) -> MeshInstance3D:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var round_: Callable = func(row: Vector3, n: int) -> Vector3:
		var turn: float = PI * n / 24.0
		# Flatter on top than a circle, and down to the bed at the sides.
		return Vector3(-cos(turn) * row.x, pow(sin(turn), 0.5) * row.y + 0.004, row.z) * Vector3(1.0 + folds * 0.012 * sin(row.z * 41.0 + turn * 3.0) * absf(cos(turn)), 1.0 + folds * 0.028 * sin(row.z * 19.0 + sin(turn * 4.0) * 1.7), 1.0)
	for k: int in rows.size() - 1:
		for n: int in 24:
			var a: Vector3 = round_.call(rows[k], n)
			var b: Vector3 = round_.call(rows[k], n + 1)
			var c: Vector3 = round_.call(rows[k + 1], n + 1)
			var d: Vector3 = round_.call(rows[k + 1], n)
			for corner: Vector3 in [a, b, c, a, c, d]:
				tool.add_vertex(corner)
	tool.index()
	tool.generate_normals()
	var mesh: ArrayMesh = tool.commit()
	(look as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, look)
	var part := MeshInstance3D.new()
	part.mesh = mesh
	return part


## Where each hand of whoever pushes it takes hold, in the world.
func grips() -> Array[Vector3]:
	return [global_transform * Vector3(-HANDLE.x, high + 0.015, HANDLE.y), global_transform * Vector3(HANDLE.x, high + 0.015, HANDLE.y)]


## Somebody on their back here, as their own transform in the world.
func bed() -> Transform3D:
	return lies(global_basis.z.normalized() * head, global_transform * Vector3(0.0, high + 0.01, 0.0))


## On the back, head that way, with the middle over this point of the ground.
static func lies(ahead: Vector3, middle: Vector3) -> Transform3D:
	var basis_ := Basis(ahead.cross(Vector3.DOWN), ahead, Vector3.DOWN)
	return Transform3D(basis_, middle - ahead * TALL + Vector3.UP * BACK)
