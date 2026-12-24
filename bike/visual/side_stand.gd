class_name SideStand
extends Node3D
## The prop a parked motorbike leans on, on its left. Folds back along the frame.

const HINGE := Vector3(-0.13, 0.31, 0.10) ## in the bike's space
const REACHES := Vector3(-0.17, 0.0, -0.03) ## m out and forwards from there, where its foot stands

var out: float = -1.0: ## 0 folded away, 1 on the ground
	set(value):
		if is_equal_approx(value, out):
			return
		out = value
		quaternion = _folded.slerp(Quaternion.IDENTITY, out)

var _folded: Quaternion


## leans: rad the bike leans when it stands on it. ground: the height of the ground in the bike's space,
## in the middle.
func build(leans: float, ground: float) -> void:
	position = HINGE
	var foot := Vector3(HINGE.x + REACHES.x, 0.0, HINGE.z + REACHES.z)
	foot.y = ground - foot.x * tan(leans)
	var way: Vector3 = foot - HINGE
	_folded = Quaternion(way.normalized(), Vector3(-0.10, 0.05, 1.0).normalized())
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.13, 0.13, 0.14)
	steel.metallic = 0.7
	steel.roughness = 0.45
	var leg := CylinderMesh.new()
	leg.top_radius = 0.0125
	leg.bottom_radius = 0.0095
	leg.height = way.length()
	leg.radial_segments = 10
	leg.rings = 1
	_add(leg, Transform3D(Basis(Quaternion(Vector3.DOWN, way.normalized())), way * 0.5), steel)
	var pad := CylinderMesh.new()
	pad.top_radius = 0.021
	pad.bottom_radius = 0.026
	pad.height = 0.008
	pad.radial_segments = 12
	pad.rings = 1
	_add(pad, Transform3D(Basis(Vector3.BACK, -leans), way + Vector3.UP * 0.004), steel)
	var joint := CylinderMesh.new()
	joint.top_radius = 0.019
	joint.bottom_radius = 0.019
	joint.height = 0.034
	joint.radial_segments = 12
	joint.rings = 1
	_add(joint, Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3.ZERO), steel)
	out = 0.0


func _add(mesh: Mesh, at: Transform3D, look: Material) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = look
	node.transform = at
	add_child(node)
