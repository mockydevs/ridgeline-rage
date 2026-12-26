class_name BoatWake
extends MeshInstance3D
## White water behind a boat: a strip on the lake that widens and fades. Lies in the world, not on the
## boat.

const EVERY: float = 0.12 ## s between marks
const LASTS: float = 5.0 ## s

var boat: Boat
var _marks: Array = [] # [place, across, strength, age]
var _since: float = 0.0
var _strip := ImmediateMesh.new()


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mesh = _strip
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 60.0
	var foam := StandardMaterial3D.new()
	foam.vertex_color_use_as_albedo = true
	foam.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	foam.roughness = 1.0
	foam.cull_mode = BaseMaterial3D.CULL_DISABLED
	material_override = foam


func clear() -> void:
	_marks.clear()
	_strip.clear_surfaces()


func _process(delta: float) -> void:
	if boat == null or not boat.is_inside_tree():
		return
	if _marks.is_empty() and boat.linear_velocity.length() < 0.8:
		return
	for mark: Array in _marks:
		mark[3] += delta
	while not _marks.is_empty() and _marks[0][3] > LASTS:
		_marks.remove_at(0)
	_since += delta
	var speed: float = boat.linear_velocity.length()
	if _since >= EVERY and boat.afloat > 0.2 and speed > 0.8:
		_since = 0.0
		var at: Vector3 = boat.global_transform * Vector3(0.0, 0.0, boat.length * 0.46)
		_marks.append([Vector3(at.x, 0.0, at.z), Vector3(boat.global_basis.x.x, 0.0, boat.global_basis.x.z).normalized(), smoothstep(0.8, 7.0, speed), 0.0])
	_strip.clear_surfaces()
	if _marks.size() < 3:
		return
	# Two bright edges with a thinner middle.
	for lane: Array in [[-1.0, -0.45], [0.45, 1.0], [-0.45, 0.45]]:
		_strip.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for mark: Array in _marks:
			var wide: float = boat.beam * 0.45 + float(mark[3]) * 0.75
			var left: float = (1.0 - float(mark[3]) / LASTS)
			var seen: float = left * left * float(mark[2]) * (0.5 if lane[0] * lane[1] > 0.0 else 0.28)
			for edge: float in lane:
				_strip.surface_set_normal(Vector3.UP)
				_strip.surface_set_color(Color(0.86, 0.90, 0.88, seen * (0.0 if absf(edge) > 0.9 else 1.0)))
				_strip.surface_add_vertex(mark[0] + mark[1] * wide * edge + Vector3.UP * 0.04)
		_strip.surface_end()
