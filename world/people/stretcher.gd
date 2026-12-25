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
const TALL: float = 0.88 ## m from the soles to the middle of somebody

var high: float = LOW
var fold: float = 0.0 ## 0 on its wheels to 1 legs under the bed
var strapped: float = 0.0
const RAISED: float = 0.52 ## rad that the back can be put up, 30 degrees
const HINGE: float = 0.13 ## m from the middle towards the head

var raised: float = 0.0 ## 1 if the back is to go up for them
var leans: float = 0.0 ## 0 flat to 1 up
var head: float = -1.0 ## the end where the head lies: -1 in front, 1 at the handle

var _bed := Node3D.new()
var _foot := Node3D.new()
var _legs: Array[MeshInstance3D] = []
var _back := Node3D.new() # the part of the bed under the upper body
var _seat := Node3D.new()
var _blanket: MeshInstance3D
var _straps: Array[MeshInstance3D] = []


func _init() -> void:
	var metal := _look(Color(0.66, 0.68, 0.70), 0.3, 0.7)
	var dark := _look(Color(0.03, 0.03, 0.035), 0.7)
	add_child(_bed)
	add_child(_foot)
	var blue := _look(Color(0.10, 0.17, 0.30), 0.55)
	var sheet := _look(Color(0.80, 0.83, 0.84), 0.9)
	# Seen from the foot end, with the head at -Z; settle() turns both round if it lies at the other end.
	_bed.add_child(_seat)
	_seat.add_child(_back)
	_back.position.z = -HINGE
	var upper: float = LONG * 0.5 - HINGE
	var lower: float = LONG * 0.5 + HINGE
	_box(_seat, Vector3(WIDE, 0.075, lower), Vector3(0.0, -0.0375, LONG * 0.5 - lower * 0.5), blue)
	_box(_seat, Vector3(WIDE - 0.02, 0.012, lower - 0.01), Vector3(0.0, 0.003, LONG * 0.5 - lower * 0.5 - 0.01), sheet)
	_box(_back, Vector3(WIDE, 0.075, upper), Vector3(0.0, -0.0375, -upper * 0.5), blue)
	_box(_back, Vector3(WIDE - 0.02, 0.012, upper - 0.01), Vector3(0.0, 0.003, -upper * 0.5 + 0.01), sheet)
	_box(_back, Vector3(0.42, 0.055, 0.28), Vector3(0.0, 0.03, -upper + 0.17), _look(Color(0.86, 0.88, 0.89), 0.9))
	_blanket = _cloth(PackedVector3Array([Vector3(0.300, 0.262, -0.08), Vector3(0.300, 0.255, 0.10), Vector3(0.295, 0.235, 0.40), Vector3(0.295, 0.245, 0.60), Vector3(0.290, 0.330, 0.76), Vector3(0.285, 0.350, 0.90), Vector3(0.275, 0.300, 0.955), Vector3(0.265, 0.010, 0.985)]), _look(Color(0.27, 0.36, 0.42), 0.95))
	_seat.add_child(_blanket)
	var belt := _look(Color(0.75, 0.30, 0.03), 0.8)
	for one: Array in [[_back, 0.262, -0.24], [_seat, 0.262, 0.24]]:
		var strap := _cloth(PackedVector3Array([Vector3(0.306, one[1], float(one[2]) - 0.026), Vector3(0.306, one[1], float(one[2]) + 0.026)]), belt)
		(one[0] as Node3D).add_child(strap)
		_straps.append(strap)
	for side: float in [-1.0, 1.0]:
		_box(_bed, Vector3(0.032, 0.032, LONG + 0.04), Vector3(side * (WIDE * 0.5 + 0.01), -0.085, 0.0), metal)
		# The rail along the side, and the bar to the handle.
		_box(_bed, Vector3(0.020, 0.020, 0.92), Vector3(side * (WIDE * 0.5 + 0.02), 0.155, 0.0), metal)
		for z: float in [-0.45, 0.0, 0.45]:
			_box(_bed, Vector3(0.016, 0.23, 0.016), Vector3(side * (WIDE * 0.5 + 0.02), 0.04, z), metal)
		_box(_bed, Vector3(0.024, 0.024, 0.16), Vector3(side * 0.25, 0.0, LONG * 0.5 + 0.06), metal)
		_box(_foot, Vector3(0.028, 0.028, 1.36), Vector3(side * 0.23, 0.15, 0.0), metal)
		for z: float in [-0.66, 0.66]:
			var wheel := MeshInstance3D.new()
			var round_ := CylinderMesh.new()
			round_.top_radius = 0.075
			round_.bottom_radius = 0.075
			round_.height = 0.035
			round_.radial_segments = 20
			round_.material = dark
			wheel.mesh = round_
			wheel.rotation.z = PI * 0.5
			wheel.position = Vector3(side * 0.23, 0.075, z)
			_foot.add_child(wheel)
		for way: float in [-1.0, 1.0]:
			var leg := _box(self, Vector3(0.026, 0.034, 1.0), Vector3.ZERO, metal)
			leg.set_meta(&"way", Vector2(side * 0.23, way))
			_legs.append(leg)
	_box(_bed, Vector3(0.53, 0.030, 0.030), Vector3(0.0, 0.0, HANDLE.y), dark)
	settle()


static func _look(colour: Color, rough: float, metal: float = 0.0) -> StandardMaterial3D:
	var look := StandardMaterial3D.new()
	look.albedo_color = colour
	look.roughness = rough
	look.metallic = metal
	return look


static func _box(on: Node3D, size: Vector3, at: Vector3, look: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = look
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	on.add_child(part)
	return part


## Lays bed, legs and straps out as `high`, `fold` and `head` have them.
func settle() -> void:
	_bed.position.y = high
	_foot.position.y = lerpf(0.0, high - 0.32, fold)
	_seat.rotation.y = 0.0 if head < 0.0 else PI
	_back.rotation.x = leans * RAISED
	var from: float = _foot.position.y + 0.15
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
static func _cloth(rows: PackedVector3Array, look: Material) -> MeshInstance3D:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var round_: Callable = func(row: Vector3, n: int) -> Vector3:
		var turn: float = PI * n / 16.0
		# Flatter on top than a circle, and down to the bed at the sides.
		return Vector3(-cos(turn) * row.x, pow(sin(turn), 0.5) * row.y + 0.004, row.z)
	for k: int in rows.size() - 1:
		for n: int in 16:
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
