class_name BodaShade
extends RefCounted
## One boda boda shade: its model (assets/roadside, made by make_shades.py there) and what can be
## run into. The front faces +Z, the floor is at 0.

const MODELS: String = "res://assets/roadside/shade_%s.glb"
const NEAR: float = 80.0 ## m: beyond it the one-surface stand-in is drawn
const FAR: float = 700.0
## [centre, size] of the posts, walls and bench of each kind, for collision.
const SOLID: Dictionary = {
	&"county": [
		[Vector3(-3.4, 1.2, 1.25), Vector3(0.1, 2.4, 0.1)], [Vector3(-1.13, 1.2, 1.25), Vector3(0.1, 2.4, 0.1)],
		[Vector3(1.13, 1.2, 1.25), Vector3(0.1, 2.4, 0.1)], [Vector3(3.4, 1.2, 1.25), Vector3(0.1, 2.4, 0.1)],
		[Vector3(0.0, 0.5, -1.3), Vector3(7.0, 1.0, 0.1)], [Vector3(-3.45, 0.5, -0.8), Vector3(0.1, 1.0, 1.0)],
		[Vector3(3.45, 0.5, -0.8), Vector3(0.1, 1.0, 1.0)], [Vector3(0.0, 0.25, -0.93), Vector3(6.3, 0.5, 0.36)],
	],
	&"curved": [
		[Vector3(-1.17, 1.2, 1.23), Vector3(0.1, 2.4, 0.1)], [Vector3(1.17, 1.2, 1.23), Vector3(0.1, 2.4, 0.1)],
		[Vector3(-3.54, 1.36, 0.0), Vector3(0.14, 2.7, 2.6)], [Vector3(3.54, 1.36, 0.0), Vector3(0.14, 2.7, 2.6)],
		[Vector3(0.0, 0.6, -1.27), Vector3(6.8, 1.2, 0.1)], [Vector3(0.0, 0.25, -0.9), Vector3(6.1, 0.5, 0.36)],
	],
	&"home": [
		[Vector3(-3.35, 1.2, 1.23), Vector3(0.14, 2.4, 0.14)], [Vector3(-1.12, 1.2, 1.23), Vector3(0.14, 2.4, 0.14)],
		[Vector3(1.12, 1.2, 1.23), Vector3(0.14, 2.4, 0.14)], [Vector3(3.35, 1.2, 1.23), Vector3(0.14, 2.4, 0.14)],
		[Vector3(0.0, 0.75, -1.31), Vector3(7.0, 1.5, 0.1)], [Vector3(0.0, 0.25, -0.88), Vector3(6.0, 0.5, 0.36)],
	],
}

static var _paints: Dictionary = {} # colour -> material


static func build(kind: StringName, paint: Color, frame: Transform3D) -> Node3D:
	var shade := Node3D.new()
	shade.name = "Shade"
	shade.transform = frame
	var model := (load(MODELS % kind) as PackedScene).instantiate() as Node3D
	shade.add_child(model)
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		var far: bool = mesh.name.begins_with("Far")
		mesh.visibility_range_begin = NEAR if far else 0.0
		mesh.visibility_range_end = FAR if far else NEAR
		if far:
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for surface: int in mesh.mesh.get_surface_count():
			var was: Material = mesh.mesh.surface_get_material(surface)
			if was != null and was.resource_name == "paint":
				mesh.set_surface_override_material(surface, _painted(was, paint))
	var body := StaticBody3D.new()
	body.name = "Solid"
	for part: Array in SOLID[kind]:
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = part[1]
		shape.shape = box
		shape.position = part[0]
		body.add_child(shape)
	shade.add_child(body)
	return shade


static func _painted(was: Material, colour: Color) -> Material:
	if not _paints.has(colour):
		var made := was.duplicate() as BaseMaterial3D
		made.albedo_color = colour
		_paints[colour] = made
	return _paints[colour]
