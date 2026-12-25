class_name SideStand
extends Node3D
## The prop a parked motorbike leans on, on its left. Every bike carries one; ridden, it is folded back
## along the frame.

const LEANS: float = 0.17 ## rad to the left when the bike stands on it
const REACHES := Vector3(-0.17, 0.0, -0.03) ## m out and forwards from its hinge, where its foot stands
const SEEN: float = 30.0 ## m

var out: float = -1.0: ## 0 folded away, 1 on the ground
	set(value):
		if is_equal_approx(value, out):
			return
		out = value
		quaternion = _folded.slerp(Quaternion.IDENTITY, out)

var _folded: Quaternion
var _leg: MeshInstance3D

static var _steel: StandardMaterial3D


## Where it hangs, in the bike's space.
static func hinge(at: BikeLayout) -> Vector3:
	return Vector3(-0.136, at.pivot.y - 0.075, at.pivot.z - 0.03)


## at_: its hinge. ground: the height of the ground in the bike's space, in the middle.
func build(at_: Vector3, ground: float) -> void:
	position = at_
	var foot := Vector3(at_.x + REACHES.x, 0.0, at_.z + REACHES.z)
	foot.y = ground - foot.x * tan(LEANS)
	var way: Vector3 = foot - at_
	_folded = Quaternion(way.normalized(), Vector3(-0.10, 0.05, 1.0).normalized())
	var whole := SurfaceTool.new()
	_add(whole, _rod(0.0125, 0.0095, way.length()), Transform3D(Basis(Quaternion(Vector3.DOWN, way.normalized())), way * 0.5))
	_add(whole, _rod(0.021, 0.026, 0.008), Transform3D(Basis(Vector3.BACK, -LEANS), way + Vector3.UP * 0.004))
	_add(whole, _rod(0.019, 0.019, 0.034), Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3.ZERO))
	if _steel == null:
		_steel = StandardMaterial3D.new()
		_steel.albedo_color = Color(0.13, 0.13, 0.14)
		_steel.metallic = 0.7
		_steel.roughness = 0.45
	if _leg == null:
		_leg = MeshInstance3D.new()
		_leg.name = "Leg"
		_leg.visibility_range_end = SEEN
		add_child(_leg)
	_leg.mesh = whole.commit()
	_leg.material_override = _steel
	# Where it was, but between its new ends.
	var now: float = maxf(out, 0.0)
	out = -1.0
	out = now


static func _rod(top: float, bottom: float, height: float) -> CylinderMesh:
	var rod := CylinderMesh.new()
	rod.top_radius = top
	rod.bottom_radius = bottom
	rod.height = height
	rod.radial_segments = 12
	rod.rings = 1
	return rod


static func _add(whole: SurfaceTool, mesh: Mesh, at_: Transform3D) -> void:
	whole.append_from(mesh, 0, at_)
