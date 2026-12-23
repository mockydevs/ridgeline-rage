class_name TyreMarks
extends MultiMeshInstance3D
## The track one wheel leaves: a ribbon of short segments laid point by point on the ground.
## The segments live in a ring of fixed size, so the oldest are overwritten on a long ride.

const SPACING: float = 0.25 ## metres between points
const BROKEN: float = 3.0 ## a longer step is a jump or a respawn, not a track
const LIFT: float = 0.012 ## above the ground, against flicker
const LIFETIME: float = 60.0 ## seconds until a mark has faded away
const SHOULDER: float = 1.6 ## ribbon width over tyre width, leaving room for thrown-up soil
const RAMP: int = 4 ## segments over which a new track comes up to full depth
const TREADS: Array[String] = ["standard", "knobby", "rally", "road", "trials"]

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
var _along: float = 0.0 ## metres of track laid, for the tread pattern
var _run: int = 0 ## segments since the track last started
var _tail: int = -1 ## the newest segment of the unbroken track
var _tail_data: Color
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


## Which tread pattern it prints: one of BikeLook.tyre_tread.
func set_tread(tread: String) -> void:
	_material.set_shader_parameter(&"tread", maxi(TREADS.find(tread), 0))


## Sets how many segments are kept. Clears the track.
func resize(p_capacity: int) -> void:
	capacity = p_capacity
	var mesh := MultiMesh.new()
	mesh.transform_format = MultiMesh.TRANSFORM_3D
	mesh.use_colors = true
	mesh.use_custom_data = true
	mesh.mesh = _quad()
	mesh.instance_count = capacity
	_material.set_shader_parameter(&"kept", maxf(capacity * SPACING, 1.0))
	mesh.visible_instance_count = 0
	multimesh = mesh
	clear()


func clear() -> void:
	segment_count = 0
	_next = 0
	_has_last = false
	_tail = -1
	_along = 0.0
	_bounds = AABB()
	if multimesh != null:
		multimesh.visible_instance_count = 0


## Strength written at the far end of the newest segment.
func end_strength() -> float:
	return _tail_data.b


## Ends the track here, thinning out its last segment; the next point starts a new one.
func lift() -> void:
	_has_last = false
	if _tail >= 0:
		_tail_data.b = 0.0
		multimesh.set_instance_custom_data(_tail, _tail_data)
		_tail = -1


func advance(delta: float) -> void:
	_clock += delta
	_material.set_shader_parameter(&"now", _clock)


## Lays the track through point. colour is the churned ground, strength 0..1 how much it shows.
func add_point(point: Vector3, normal: Vector3, heading: Vector3, width: float, strength: float,
		colour: Color, wetness: float, softness: float) -> void:
	if capacity == 0:
		return
	var at: Vector3 = point + normal * LIFT
	var half: Vector3 = heading.cross(normal).normalized() * width * 0.5 * SHOULDER
	if not _has_last or at.distance_to(_point) > BROKEN:
		lift()
		_has_last = true
		_run = 0
		_point = at
		_half = half
		_strength = 0.0
		return
	var step: Vector3 = at - _point
	if step.length() < SPACING:
		return
	# Sideways to the way the wheel really went, which in a slide is not the way it points.
	half = step.cross(normal).normalized() * width * 0.5 * SHOULDER
	if half.dot(_half) < 0.0:
		half = -half
	var xform := Transform3D(Basis(_half, step, half - _half), _point)
	multimesh.set_instance_transform(_next, xform)
	_run += 1
	strength *= minf(float(_run) / RAMP, 1.0)
	colour.a = _along
	multimesh.set_instance_color(_next, colour)
	# Softness in tenths and wetness below one share a channel.
	_tail_data = Color(_clock, _strength, strength, floorf(softness * 10.0) + clampf(wetness, 0.0, 1.0) * 0.9)
	_tail = _next
	multimesh.set_instance_custom_data(_next, _tail_data)
	_along += step.length()
	_material.set_shader_parameter(&"head", _along)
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
