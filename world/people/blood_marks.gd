class_name BloodMarks
extends MultiMeshInstance3D
## Drops that fall and lie on the ground, and pools, of all who bleed in one place: one drawing for all.

const MOST: int = 40
const LASTS: float = 75.0 ## s
const POOL: float = 0.34 ## m, half of the widest
const SHADER: String = "
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled;
varying flat vec4 mark; // seed, dry, how much of it is left, 1 while it falls
void vertex() {
	mark = INSTANCE_CUSTOM;
	if (mark.a > 0.5) {
		float size = length(MODEL_MATRIX[0].xyz);
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * size, INV_VIEW_MATRIX[2] * size, -INV_VIEW_MATRIX[1] * size, MODEL_MATRIX[3]);
	}
}
void fragment() {
	vec2 off = UV * 2.0 - 1.0;
	float angle = atan(off.y, off.x) + mark.r * 40.0;
	float round_edge = 0.80 + 0.10 * sin(angle * 3.0) + 0.06 * sin(angle * 7.0 + mark.r * 9.0);
	float inside = 1.0 - smoothstep(round_edge - 0.10, round_edge, length(off));
	ALBEDO = mix(vec3(0.085, 0.003, 0.004), vec3(0.036, 0.006, 0.005), mark.g);
	ROUGHNESS = mix(0.3, 0.85, mark.g);
	ALPHA = inside * mark.b * 0.92;
}"

static var _look: ShaderMaterial

var _late: float = 0.0
var _falling: bool = false # some do just now, and are moved every frame
var _marks: Array[Dictionary] = [] # at, size, age, seed; from, speed and ground while it falls


## The one for everybody who stands beside this person.
static func near(person: Person) -> BloodMarks:
	var place: Node = person.get_parent()
	var marks := place.get_node_or_null(^"BloodMarks") as BloodMarks
	if marks == null:
		marks = BloodMarks.new()
		marks.name = "BloodMarks"
		place.add_child(marks)
	return marks


func _init() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if _look == null:
		_look = ShaderMaterial.new()
		_look.shader = Shader.new()
		_look.shader.code = SHADER
	var flat := PlaneMesh.new()
	flat.size = Vector2.ONE * 2.0
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = flat
	multimesh.instance_count = MOST
	multimesh.visible_instance_count = 0
	material_override = _look
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3.ONE * -20000.0, Vector3.ONE * 40000.0)


## A drop from there down to the ground, thrown a little.
func fall(from: Vector3, ground: Vector3, up: Vector3, throw: Vector3) -> void:
	_room()
	_falling = true
	_marks.append({"at": from, "size": randf_range(0.013, 0.034), "age": 0.0, "seed": randf(), "speed": throw, "ground": ground.y, "up": up})


## Makes a pool wider by so many metres and gives its number; -1 begins one.
func pool(number: int, ground: Vector3, up: Vector3, more: float) -> int:
	for mark: Dictionary in _marks:
		if mark.get("pool", -1) == number and number >= 0:
			mark["size"] = minf(float(mark["size"]) + more * (1.0 - float(mark["size"]) / POOL), POOL)
			mark["age"] = 0.0
			return number
	_room()
	var new: int = Time.get_ticks_usec()
	_marks.append({"at": ground, "size": 0.03, "age": 0.0, "seed": randf(), "pool": new, "up": up})
	return new


## The oldest drop goes first, pools last.
func _room() -> void:
	if _marks.size() < MOST:
		return
	for n: int in _marks.size():
		if not _marks[n].has("pool"):
			_marks.remove_at(n)
			return
	_marks.remove_at(0)


func _process(delta: float) -> void:
	_late += delta
	if _late < 0.1 and not _falling:
		return
	delta = _late
	_late = 0.0
	_falling = false
	for n: int in range(_marks.size() - 1, -1, -1):
		var mark: Dictionary = _marks[n]
		mark["age"] += delta
		if mark.has("speed"):
			_falling = true
			mark["speed"] += Vector3.DOWN * 9.8 * delta
			mark["at"] += mark["speed"] * delta
			if (mark["at"] as Vector3).y <= float(mark["ground"]):
				mark["at"].y = mark["ground"]
				mark["age"] = 0.0
				mark.erase("speed")
		elif float(mark["age"]) > LASTS:
			_marks.remove_at(n)
	visible = Wound.shown and not _marks.is_empty()
	multimesh.visible_instance_count = _marks.size()
	for n: int in _marks.size():
		var mark: Dictionary = _marks[n]
		var falls: bool = mark.has("speed")
		var size: float = float(mark["size"]) * (0.35 if falls else 1.0)
		# One a little over the other, so that they do not flicker.
		multimesh.set_instance_transform(n, Transform3D(Basis(Quaternion(Vector3.UP, mark["up"])) * Basis.from_scale(Vector3(size, 1.0, size)), (mark["at"] as Vector3) + (mark["up"] as Vector3) * (0.006 + n * 0.0001)))
		multimesh.set_instance_custom_data(n, Color(mark["seed"], clampf(float(mark["age"]) / 45.0, 0.0, 1.0), clampf((LASTS - float(mark["age"])) / 15.0, 0.0, 1.0), 1.0 if falls else 0.0))
