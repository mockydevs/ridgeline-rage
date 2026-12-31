class_name SteamVents
extends MultiMeshInstance3D
## Where a volcano breathes: columns of steam out of the ground. Told where by "vents" in place.json: [x, z, m high].

const WIDE: float = 0.8 ## of the height

static var _look: ShaderMaterial


static func put_on(region: Node3D, vents: Array, ground: Callable) -> SteamVents:
	if vents.is_empty():
		return null
	if _look == null:
		_look = ShaderMaterial.new()
		_look.shader = load("res://world/props/steam_vent.gdshader")
	var sheet := QuadMesh.new()
	sheet.size = Vector2(WIDE, 1.0)
	sheet.center_offset = Vector3(0.0, 0.5, 0.0)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = sheet
	many.instance_count = vents.size()
	for n: int in vents.size():
		many.set_instance_transform(n, place(vents[n], ground))
	var made := SteamVents.new()
	made.name = "SteamVents"
	made.multimesh = many
	made.material_override = _look
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The sheets turn to the viewer, so they may stand wider than the box of the flat ones.
	made.extra_cull_margin = 40.0
	region.add_child(made)
	return made


## Where one stands, its foot a little in the ground, and as large as it is high.
static func place(vent: Array, ground: Callable) -> Transform3D:
	var foot := Vector3(vent[0], float(ground.call(Vector3(vent[0], 0.0, vent[1]))) - 0.3, vent[1])
	return Transform3D(Basis.from_scale(Vector3.ONE * float(vent[2])), foot)
