class_name FryingPan
extends Node3D
## A pan of hot oil with fish half under its surface. The oil is amber and clear at the edge; it moves,
## and bubbles rise round each fish. A little steam stands over it.

const WIDE: float = 0.322
const OIL: float = 0.052 ## m over its foot
const OIL_WIDE: float = 0.283
## Of each fish: along X and Z, how it is turned, and its size.
const FISH: Array[Vector4] = [Vector4(0.020, -0.150, 0.16, 0.94), Vector4(-0.030, 0.000, -0.10, 1.0), Vector4(0.030, 0.145, 3.38, 0.92)]


func _init() -> void:
	_put(Cookware.pan(WIDE), Cookware.metal(), 90.0)
	var look := ShaderMaterial.new()
	look.shader = load("res://assets/meal/oil.gdshader")
	look.set_shader_parameter(&"fish", PackedVector4Array(FISH))
	look.set_shader_parameter(&"wide", OIL_WIDE)
	var surface := PlaneMesh.new()
	surface.size = Vector2.ONE * OIL_WIDE * 2.0
	var oil: MeshInstance3D = _put(surface, look, 40.0)
	oil.position.y = OIL
	oil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for one: Vector4 in FISH:
		_put(Food.fried_fish(), Food.cooked(), 40.0).transform = Transform3D(Basis(Vector3.UP, one.z).scaled(Vector3.ONE * one.w), Vector3(one.x, 0.031, one.y))
	Steam.over(self, Vector3(0.0, OIL + 0.02, 0.0), Vector2(0.46, 0.62), 0.55)


func _put(mesh: Mesh, look: Material, seen: float) -> MeshInstance3D:
	var shown := MeshInstance3D.new()
	shown.mesh = mesh
	shown.material_override = look
	shown.visibility_range_end = seen
	add_child(shown)
	return shown
