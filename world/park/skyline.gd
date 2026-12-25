class_name ParkSkyline
extends Node3D
## Nairobi's towers on the horizon, from skyline.json (see source/bake_skyline.js; data from
## OpenStreetMap contributors, ODbL). One MultiMesh of boxes and one of round towers, no shadows and no
## collision: nobody gets there.

const DATA: String = "res://world/park/skyline.json"
const SUNK: float = 3.0 ## m a building starts under the ground given, which is coarse so far out
## Pale concrete, cream, rose stone, grey; and the glass ones.
const WALLS: Array[Color] = [Color(0.80, 0.78, 0.73), Color(0.84, 0.76, 0.62), Color(0.70, 0.55, 0.47), Color(0.62, 0.64, 0.66)]
const GLASS: Array[Color] = [Color(0.45, 0.56, 0.66), Color(0.36, 0.47, 0.55), Color(0.52, 0.62, 0.66), Color(0.30, 0.38, 0.50)]

var boxes: Array = [] ## as in the file: {x, z, width, depth, turn, height, tone, round}
var feet: PackedVector3Array = [] ## the bottom middle of each, in the same order
var _material: ShaderMaterial


static func data() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(DATA))


## ground: func(x: float, z: float) -> float, the height there.
func build(ground: Callable) -> void:
	boxes = data()["boxes"]
	_material = ShaderMaterial.new()
	_material.shader = load("res://world/park/skyline.gdshader")
	var parts: Array = [[], []] # square, round: [transform, colour, custom]
	for box: Dictionary in boxes:
		var x: float = box["x"]
		var z: float = box["z"]
		var height: float = box["height"]
		var width: float = box["width"]
		var depth: float = box["depth"]
		var own: int = absi(int(x) * 31 + int(z) * 17)
		# Taller ones are more often glass.
		var glass: bool = own % 100 < (55 if height > 60.0 else 22)
		var colour: Color = (GLASS if glass else WALLS)[int(box["tone"])]
		var mark: float = (1.0 if glass else 0.0) + (own % 97) / 97.0
		var base: float = ground.call(x, z) - SUNK
		feet.append(Vector3(x, base, z))
		var turned := Basis(Vector3.UP, float(box["turn"]))
		var kind: int = 1 if box.get("round", false) else 0
		_part(parts[kind], Vector3(x, base, z), turned, Vector3(width, height + SUNK, depth), colour, mark)
		# A lift house or a set-back top, so that the roof line is not all flat; a mast on some tall ones.
		var top := Vector3(x, base + height + SUNK, z)
		if height > 36.0 and own % 3 != 0:
			var high: float = 3.0 + own % 5
			_part(parts[kind], top, turned, Vector3(width * 0.55, high, depth * 0.5), colour.darkened(0.12), mark)
			top.y += high
		if height > 75.0 and own % 2 == 0:
			_part(parts[0], top, turned, Vector3(1.6, height * 0.16, 1.6), Color(0.55, 0.32, 0.30), 0.0)
	_show("Square", _solid(false), parts[0])
	_show("Round", _solid(true), parts[1])
	# TimeOfDay.apply() comes after the map is built, in the same frame.
	_light.call_deferred()


## How many of the windows have a light on, 0 to 1.
func light_windows(amount: float) -> void:
	_material.set_shader_parameter(&"evening", amount)


func _light() -> void:
	if TimeOfDay.is_dark():
		light_windows(0.34 if TimeOfDay.current == TimeOfDay.DUSK else 0.45)


static func _part(into: Array, at: Vector3, turned: Basis, size: Vector3, colour: Color, mark: float) -> void:
	into.append([Transform3D(turned * Basis.from_scale(size), at), colour, Color(size.x, size.y, size.z, mark)])


## A round tower one metre across and high that stands on the origin.
static func _solid(round_one: bool) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	if round_one:
		ParkMesh.post(tool, Vector3.ZERO, 1.0, 0.5, 0.5, 14, Color.WHITE)
	else:
		ParkMesh.box(tool, Vector3(0.0, 0.5, 0.0), Vector3.ONE, Color.WHITE)
	return tool.commit()


func _show(part: String, mesh: Mesh, instances: Array) -> void:
	if instances.is_empty():
		return
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.use_custom_data = true
	many.mesh = mesh
	many.instance_count = instances.size()
	for n: int in instances.size():
		many.set_instance_transform(n, instances[n][0])
		many.set_instance_color(n, instances[n][1])
		many.set_instance_custom_data(n, instances[n][2])
	var shown := MultiMeshInstance3D.new()
	shown.name = part
	shown.multimesh = many
	shown.material_override = _material
	shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shown)
