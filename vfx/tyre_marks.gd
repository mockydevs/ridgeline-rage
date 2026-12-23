class_name TyreMarks
extends MultiMeshInstance3D
## The track one wheel leaves: a ribbon of short segments laid point by point on the ground.
## The segments live in a ring of fixed size, so the oldest are overwritten on a long ride.

const SPACING: float = 0.25 ## metres between points
const BROKEN: float = 3.0 ## a longer step is a jump or a respawn, not a track
const LIFT: float = 0.012 ## above the ground, against flicker
const LIFETIME: float = 60.0 ## seconds until a mark has faded away

static var _shader: Shader

var capacity: int = 0
var segment_count: int = 0 ## segments in the ring, never more than capacity
var total_segments: int = 0
var last_width: float = 0.0
var last_strength: float = 0.0

var _next: int = 0
var _clock: float = 0.0
var _has_last: bool = false
var _point: Vector3 = Vector3.ZERO
var _half: Vector3 = Vector3.ZERO
var _strength: float = 0.0
var _bounds: AABB
var _material: ShaderMaterial


func _init(p_capacity: int = 0, lumps: Texture2D = null) -> void:
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if _shader == null:
		_shader = load("res://vfx/tyre_mark.gdshader")
	_material = ShaderMaterial.new()
	_material.shader = _shader
	_material.set_shader_parameter(&"lumps", lumps)
	_material.set_shader_parameter(&"lifetime", LIFETIME)
	_material.render_priority = -1
	material_override = _material
	resize(p_capacity)


## Sets how many segments are kept. Clears the track.
func resize(p_capacity: int) -> void:
	capacity = p_capacity
	var mesh := MultiMesh.new()
	mesh.transform_format = MultiMesh.TRANSFORM_3D
	mesh.use_colors = true
	mesh.use_custom_data = true
	mesh.mesh = _quad()
	mesh.instance_count = capacity
	mesh.visible_instance_count = 0
	multimesh = mesh
	clear()


func clear() -> void:
	segment_count = 0
	_next = 0
	_has_last = false
	_bounds = AABB()
	if multimesh != null:
		multimesh.visible_instance_count = 0


## Ends the track here; the next point starts a new one.
func lift() -> void:
	_has_last = false


func advance(delta: float) -> void:
	_clock += delta
	_material.set_shader_parameter(&"now", _clock)


## Lays the track through point. colour is the churned ground, strength 0..1 how much it shows.
func add_point(point: Vector3, normal: Vector3, heading: Vector3, width: float, strength: float,
		colour: Color, wetness: float) -> void:
	if capacity == 0:
		return
	var at: Vector3 = point + normal * LIFT
	var half: Vector3 = heading.cross(normal).normalized() * width * 0.5
	if not _has_last or at.distance_to(_point) > BROKEN:
		_has_last = true
		_point = at
		_half = half
		_strength = 0.0
		return
	var step: Vector3 = at - _point
	if step.length() < SPACING:
		return
	# Sideways to the way the wheel really went, which in a slide is not the way it points.
	half = step.cross(normal).normalized() * width * 0.5
	if half.dot(_half) < 0.0:
		half = -half
	var xform := Transform3D(Basis(_half, step, half - _half), _point)
	multimesh.set_instance_transform(_next, xform)
	multimesh.set_instance_color(_next, colour)
	multimesh.set_instance_custom_data(_next, Color(_clock, _strength, strength, wetness))
	_next = (_next + 1) % capacity
	segment_count = mini(segment_count + 1, capacity)
	total_segments += 1
	multimesh.visible_instance_count = segment_count
	if segment_count == 1:
		_bounds = AABB(_point, Vector3.ZERO)
	_bounds = _bounds.expand(at).expand(_point)
	custom_aabb = _bounds.grow(1.0)
	_point = at
	_half = half
	_strength = strength
	last_width = width
	last_strength = strength


static func _quad() -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([
		Vector3(-1.0, 0.0, 0.0), Vector3(1.0, 0.0, 0.0), Vector3(-1.0, 1.0, -1.0), Vector3(1.0, 1.0, 1.0)])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 1, 3, 2])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
