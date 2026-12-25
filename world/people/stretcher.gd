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
var head: float = -1.0 ## the end where the head lies: -1 in front, 1 at the handle

var _bed := Node3D.new()
var _foot := Node3D.new()
var _legs: Array[MeshInstance3D] = []
var _pillow: MeshInstance3D
var _straps: Array[MeshInstance3D] = []


func _init() -> void:
	var metal := _look(Color(0.66, 0.68, 0.70), 0.3, 0.7)
	var dark := _look(Color(0.03, 0.03, 0.035), 0.7)
	add_child(_bed)
	add_child(_foot)
	_box(_bed, Vector3(WIDE, 0.075, LONG), Vector3(0.0, -0.0375, 0.0), _look(Color(0.10, 0.17, 0.30), 0.55))
	_box(_bed, Vector3(WIDE - 0.02, 0.012, LONG - 0.04), Vector3(0.0, 0.003, 0.0), _look(Color(0.80, 0.83, 0.84), 0.9))
	_pillow = _box(_bed, Vector3(0.42, 0.055, 0.28), Vector3(0.0, 0.03, 0.0), _look(Color(0.86, 0.88, 0.89), 0.9))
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
	for z: float in [0.18, -0.28]:
		var strap := _box(_bed, Vector3(WIDE + 0.05, 0.012, 0.055), Vector3(0.0, 0.0, z), _look(Color(0.75, 0.30, 0.03), 0.8))
		_straps.append(strap)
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
	_pillow.position.z = head * (LONG * 0.5 - 0.17)
	var from: float = _foot.position.y + 0.15
	var to: float = high - 0.09
	for leg: MeshInstance3D in _legs:
		var way: Vector2 = leg.get_meta(&"way")
		var a := Vector3(way.x, from, -0.58 * way.y)
		var b := Vector3(way.x, to, 0.58 * way.y)
		var along: Vector3 = b - a
		leg.transform = Transform3D(Basis.looking_at(along.normalized(), Vector3.UP).scaled_local(Vector3(1.0, 1.0, along.length())), (a + b) * 0.5)
	for strap: MeshInstance3D in _straps:
		strap.visible = strapped > 0.5
		strap.position.y = 0.235 if strap == _straps[0] == (head > 0.0) else 0.205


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
