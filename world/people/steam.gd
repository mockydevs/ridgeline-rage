class_name Steam
extends MeshInstance3D
## Thin steam over hot food: one sheet that turns to the viewer, seen only from near by.

static var _look: ShaderMaterial

var much: float = 1.0: ## of it, 0 to 1
	set(value):
		much = value
		visible = much > 0.01
		if visible:
			set_instance_shader_parameter(&"much", much * _most)
var _most: float = 1.0


static func over(what: Node3D, at: Vector3, size: Vector2, most: float) -> Steam:
	if _look == null:
		_look = ShaderMaterial.new()
		_look.shader = load("res://assets/meal/steam.gdshader")
	var steam := Steam.new()
	var sheet := QuadMesh.new()
	sheet.size = size
	sheet.center_offset = Vector3(0.0, size.y * 0.5, 0.0)
	steam.mesh = sheet
	steam.material_override = _look
	steam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	steam.visibility_range_end = 16.0
	steam.position = at
	steam._most = most
	what.add_child(steam)
	steam.much = 1.0
	return steam
