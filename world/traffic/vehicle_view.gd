class_name VehicleView
extends Node3D
## How one vehicle looks: the model when there is one, else a plain stand-in of the right size.
## Meshes and materials are shared by all vehicles of a kind. Looks only.

## Soft dark ground under a bike, darkest where the two tyres touch (0.65 m either side of the
## middle). Pulled a little towards the eye so that it does not fight the ground.
const CONTACT: String = """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;

uniform float front_z = -0.645;
uniform float rear_z = 0.645;

void vertex() {
	vec4 seen = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	seen.xyz *= 0.997;
	POSITION = PROJECTION_MATRIX * seen;
}

void fragment() {
	vec2 p = (UV - 0.5) * vec2(1.0, 2.3);
	float body = 1.0 - smoothstep(0.5, 1.0, length(p * vec2(1.6, 0.88)));
	float tyres = 0.0;
	for (int n = 0; n < 2; n++) {
		float z = n == 0 ? front_z : rear_z;
		tyres = max(tyres, 1.0 - smoothstep(0.35, 1.0, length((p - vec2(0.0, z)) * vec2(6.5, 3.6))));
	}
	ALBEDO = vec3(0.0);
	ALPHA = max(body * 0.85, tyres * 0.97);
}
"""
const LOD_NEAR: float = 45.0
const LOD_FAR: float = 130.0
const WHEELS_END: float = LOD_FAR ## beyond it the far body has its own
const MOVING_PARTS: float = 70.0 ## m within which wheels turn and the body sways
const GLOW_END: float = 300.0 ## m: how far off a lit lamp can still be picked out
const GLOWING: Array[StringName] = [&"light_brake", &"light_turn_L", &"light_turn_R"]
## The windows of the traffic: so much of the model's tint is left, that who sits inside is seen. The
## windows of buses and coaches are darker than a car's, all alike: that much of them is left.
const GLASS_TINT: float = 0.45
const COACH_GLASS: float = 0.65
## Kinds whose models give the unlit lamps a flat colour: they are given a lens's shine.
const DULL_LAMPS: Array[StringName] = [&"hatch_ev", &"saloon_new"]
## Bodas change mesh here: the whole one close by, then the middle one, then the far one.
const BODA_NEAR: float = 20.0
const BODA_MID: float = 60.0
const BODA_LAMP := Vector3(0.0, 0.98, -0.72)
const TYRE: float = 0.04 ## m: half the width of a boda's tyre
const PAINT: Array[Color] = [Color(0.86, 0.86, 0.83), Color(0.70, 0.72, 0.74), Color(0.12, 0.13, 0.15),
		Color(0.55, 0.07, 0.06), Color(0.08, 0.20, 0.48), Color(0.10, 0.35, 0.22), Color(0.85, 0.62, 0.06),
		Color(0.80, 0.30, 0.06)]
const DUSTY: Array[float] = [0.22, 0.12, 0.3, 0.1, 0.18, 0.4, 0.25, 0.35] ## of the murram in each: some are washed

static var _materials: Dictionary = {}
## Held on to: loading a model again while driving would stall a frame.
static var _scenes: Dictionary = {}
static var _parts: Dictionary = {} # kind id -> Dictionary of meshes
static var _glows: Dictionary = {} # body mesh -> {label: ArrayMesh}, the far stand-ins of its lamps

var pool_key: StringName ## which vehicles this view can be handed on to
var _paint: Array = [] # [mesh instance, surface, the model's own material]
var _sprung: Node3D
var _people: Array[MeshInstance3D] = [] # those inside, one mesh per level of detail
var _waiting: bool = false # for those inside, still being joined
var _springs: BodySprings
var _trailer_sprung: Node3D
var _trailer_springs: BodySprings
var _steer: float = 0.0
var _wheels: Array = [] # [node, rest transform, front, radius]
var _lamps: Dictionary = {&"light_front": [], &"light_brake": [], &"light_turn_L": [], &"light_turn_R": []} # [mesh instance, surface]
var _lit: Dictionary = {}
var _glow_nodes: Dictionary = {&"light_brake": [], &"light_turn_L": [], &"light_turn_R": []}
var _trailer: Node3D
var _trailer_wheels: Array = []
var _yaw: float = 0.0
var _rolled: float = 0.0
var _curve: float = 0.0
var _time: float = 0.0
# A boda: what leans with it, its lit meshes, the people once they are sat on the ground.
var _lean: Node3D
var _boda: Array[MeshInstance3D] = []
var _lamp_levels := Vector4.ZERO
var _headlights: Headlights ## null for one whose model shows no lamps in front
var _fallen: Node3D
var _parked_lean: float = 0.0 ## a boda left standing leans this far on its side stand


## After dark everybody drives with their lamps on.
static func lamps_on(kind: VehicleKinds.Kind) -> bool:
	return TimeOfDay.is_dark() or kind.lamps_on


func is_boda() -> bool:
	return _lean != null


## The same model, whatever its colour: a view of this key can show the vehicle.
static func key_of(kind: VehicleKinds.Kind, trailer: VehicleKinds.Kind) -> StringName:
	return kind.id if trailer == null else StringName("%s+%s" % [kind.id, trailer.id])


## Takes on another vehicle of the same key, as build() would show it: instantiating a model again
## stalls a frame.
func reuse(v: TrafficVehicle) -> void:
	name = "%s_%d" % [v.kind.id, v.id]
	visible = true
	for entry: Array in _paint:
		(entry[0] as MeshInstance3D).set_surface_override_material(entry[1], _painted(entry[2], v.colour))
	for label: StringName in _lamps:
		_light(label, false)
	for wheel: Array in _wheels + _trailer_wheels:
		(wheel[0] as Node3D).transform = wheel[1]
	_sprung.transform = Transform3D.IDENTITY
	_springs = BodySprings.new(v.kind, v.id)
	if _trailer != null:
		_trailer_sprung.transform = Transform3D.IDENTITY
		_trailer_springs = BodySprings.new(v.trailer, v.id + 7)
	_steer = 0.0
	_rolled = 0.0
	_curve = 0.0
	_time = 0.0
	for node: MeshInstance3D in _people:
		node.free()
	_people.clear()
	if v.kind.group != &"boda":
		_seat_people(v)
	_place(v)


func build(v: TrafficVehicle) -> void:
	name = "%s_%d" % [v.kind.id, v.id]
	pool_key = key_of(v.kind, v.trailer)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_springs = BodySprings.new(v.kind, v.id)
	if v.kind.group == &"boda":
		_build_boda(v)
	else:
		_sprung = _model(v.kind, self, v.colour, _wheels)
		_seat_people(v)
	if v.trailer != null:
		_trailer = Node3D.new()
		_trailer.top_level = true
		add_child(_trailer)
		_trailer_sprung = _model(v.trailer, _trailer, v.colour, _trailer_wheels)
		_trailer_springs = BodySprings.new(v.trailer, v.id + 7)
	_add_headlights()
	_place(v)


func _add_headlights() -> void:
	var lamps := PackedVector3Array()
	var on: Node3D = self
	if is_boda():
		lamps.append(BODA_LAMP)
		on = _lean
	elif not (_lamps[&"light_front"] as Array).is_empty():
		var mesh: MeshInstance3D = _lamps[&"light_front"][0][0]
		lamps = Headlights.lamps_of(mesh.mesh)
	if lamps.is_empty():
		return
	_headlights = Headlights.new()
	_headlights.build(lamps)
	on.add_child(_headlights)


func _place(v: TrafficVehicle) -> void:
	if _trailer != null:
		_read_couplings(v)
	transform = Transform3D(v.basis, v.position)
	if _trailer != null:
		_trailer.transform = Transform3D(v.trailer_basis, v.trailer_position)
	_yaw = atan2(v.basis.z.x, v.basis.z.z)


func _build_boda(v: TrafficVehicle) -> void:
	_lean = Node3D.new()
	_lean.name = "Lean"
	add_child(_lean)
	var state: BodaMeshes.State = BodaMeshes.State.RIDING
	if v.stage == 1:
		state = BodaMeshes.State.WAITING
	elif v.stage == 2:
		state = BodaMeshes.State.EMPTY
	_boda_meshes(_lean, v.colour, state)
	if v.stage == 2:
		_stand(v)
	# The sun is often low and throws a bike's shadow far to one side: this darkens the ground
	# right under it, where it stands.
	var patch := MeshInstance3D.new()
	patch.name = "Contact"
	patch.mesh = _contact_mesh(BodaMeshes.look(v.colour, state)["wheels"])
	patch.position.y = 0.025
	_range(patch, 0.0, LOD_NEAR, false)
	add_child(patch)


static var _contact: Mesh


static func _contact_mesh(wheels: Array) -> Mesh:
	if _contact == null:
		var shader := Shader.new()
		shader.code = CONTACT
		var material := ShaderMaterial.new()
		material.shader = shader
		material.render_priority = -1
		material.set_shader_parameter(&"front_z", (wheels[0] as Vector3).z)
		material.set_shader_parameter(&"rear_z", (wheels[1] as Vector3).z)
		var plane := PlaneMesh.new()
		plane.size = Vector2(1.0, 2.3)
		plane.material = material
		_contact = plane
	return _contact


## The meshes of a boda in some state, under a node: near, middle and far.
func _boda_meshes(into: Node3D, variant: int, state: BodaMeshes.State) -> void:
	var look: Dictionary = BodaMeshes.look(variant, state)
	var body: MeshInstance3D = _piece(into, "Body", look["Body"])
	_range(body, 0.0, BODA_NEAR, true)
	var middle: MeshInstance3D = _piece(into, "Mid", look["Mid"])
	_range(middle, BODA_NEAR, BODA_MID, true)
	var far: MeshInstance3D = _piece(into, "Far", look["Far"])
	_range(far, BODA_MID, Traffic.GONE, false)
	_boda.append_array([body, middle, far])
	if look.has("Wheel_F"):
		var at: Array = look["wheels"]
		for n: int in 2:
			var wheel: MeshInstance3D = _piece(into, ["Wheel_F", "Wheel_R"][n], look[["Wheel_F", "Wheel_R"][n]])
			wheel.position = at[n]
			_range(wheel, 0.0, BODA_NEAR, true)
			_wheels.append([wheel, wheel.transform, false, (at[n] as Vector3).y])


static func _piece(into: Node3D, label: String, mesh: Mesh) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = mesh
	into.add_child(node)
	return node


## A boda left standing: over on its side stand, the front wheel turned a little to the left and
## still on the ground, each one a little differently.
func _stand(v: TrafficVehicle) -> void:
	_parked_lean = BodaMeshes.STAND_LEAN + deg_to_rad(fposmod(v.id * 0.618, 1.0) * 2.0 - 1.0)
	_lean.rotation.z = _parked_lean
	var look: Dictionary = BodaMeshes.look(v.colour, BodaMeshes.State.EMPTY)
	var turn: Transform3D = look["turn"]
	var front: Node3D = _lean.get_node(^"Wheel_F")
	var hub: Vector3 = turn * (look["wheels"][0] as Vector3)
	var leaned := Basis(Vector3.BACK, _parked_lean)
	# A tyre is a ring: its lowest point is the ring's, as far as the wheel is off upright, and then
	# the tyre's own half width.
	var axle: Vector3 = leaned * turn.basis * Vector3.RIGHT
	var lowest: float = (leaned * hub).y - (hub.y - TYRE) * sqrt(1.0 - axle.y * axle.y) - TYRE
	front.transform = Transform3D(turn.basis, hub + leaned.inverse() * Vector3(0.0, -lowest, 0.0))
	_wheels[0][1] = front.transform


## A boda leans into its bends; knocked over, it lies on its left side and its people sit beside it.
func _show_boda(v: TrafficVehicle, distance: float, blink: bool, delta: float) -> void:
	# As on the rest of the traffic: tail lamps with the headlights, brighter for braking.
	var lit := Vector4(1.6 if lamps_on(v.kind) else 0.0, 3.5 if v.braking else (0.7 if lamps_on(v.kind) else 0.0),
			4.5 if v.indicator < 0 and blink else 0.0, 4.5 if v.indicator > 0 and blink else 0.0)
	if v.down >= 0.0:
		lit = Vector4.ZERO
		if _fallen == null:
			# The riders leave the bike and are on the ground from the first frame, never in the air.
			var patch: Node = get_node_or_null(^"Contact")
			if patch != null:
				patch.free()
			for node: Node in _lean.get_children():
				node.free()
			_boda.clear()
			_wheels.clear()
			_boda_meshes(_lean, v.colour, BodaMeshes.State.FALLEN_BIKE)
			_fallen = Node3D.new()
			_fallen.name = "Fallen"
			add_child(_fallen)
			if v.stage != 2:
				_boda_meshes(_fallen, v.colour, BodaMeshes.State.FALLEN_PEOPLE)
			_lamp_levels = Vector4(-1.0, 0.0, 0.0, 0.0)
	if lit != _lamp_levels:
		_lamp_levels = lit
		for mesh: MeshInstance3D in _boda:
			mesh.set_instance_shader_parameter(&"lamps", lit)
	var lean: float = 0.0
	if v.down >= 0.0:
		# Over in under half a second, ending on the footpeg and bar end.
		lean = 1.36 * minf(v.down * v.down * 6.0, 1.0)
	elif v.stage == 2:
		lean = _parked_lean
	elif distance <= MOVING_PARTS:
		var yaw: float = atan2(v.basis.z.x, v.basis.z.z)
		var rolled: float = v.odometer - _rolled
		if rolled > 0.2:
			_curve = clampf(angle_difference(_yaw, yaw) / rolled, -0.2, 0.2)
			_yaw = yaw
			_rolled = v.odometer
		lean = clampf(atan(v.speed * v.speed * _curve / 9.81), -0.6, 0.6)
		if v.stage == 0:
			_springs.step(delta, v.speed, v.accel, 0.0, v.odometer, v.rough)
			# Slowly ridden it is never quite steady.
			lean += sin(_time * 2.3 + v.id) * sin(_time * 1.1 + v.id * 0.7) * 0.05 * smoothstep(0.3, 1.5, v.speed) * (1.0 - smoothstep(3.0, 9.0, v.speed))
			_boda[0].transform = _springs.place(0.45)
		for n: int in _wheels.size():
			var wheel: Array = _wheels[n]
			var rest: Transform3D = wheel[1]
			var up: float = _springs.wheels[n * 2]
			(wheel[0] as Node3D).transform = Transform3D(Basis(Vector3.RIGHT, fmod(-v.odometer / wheel[3], TAU)), rest.origin + Vector3(0.0, up, 0.0))
	var now: float = _lean.rotation.z
	_lean.rotation.z = lean if v.down >= 0.0 else lerpf(now, lean, minf(delta * 5.0, 1.0))


## Those inside. A model that still has sitters of its own has them put away.
func _seat_people(v: TrafficVehicle) -> void:
	_waiting = not TrafficPeople.seats(v.kind.id).is_empty() and not TrafficPeople.ready(v.kind, v.id)
	if _waiting:
		return
	_people = TrafficPeople.seat_in(_sprung, v.kind, v.id)
	if _people.is_empty():
		return
	for label: String in ["Body_Driver", "Body_Passengers"]:
		var own := _sprung.get_node_or_null(NodePath(label)) as MeshInstance3D
		if own != null:
			own.visible = false


## The models say where the coupling is.
func _read_couplings(v: TrafficVehicle) -> void:
	var fifth: Node3D = find_child("Fifth", true, false) as Node3D
	var hitch: Node3D = _trailer.find_child("Hitch", true, false) as Node3D
	if fifth != null:
		v.fifth = fifth.position
	if hitch != null:
		v.hitch = hitch.position
		var sum: float = 0.0
		for wheel: Array in _trailer_wheels:
			sum += (wheel[1] as Transform3D).origin.z
		if not _trailer_wheels.is_empty():
			v.trailer_reach = sum / _trailer_wheels.size() - v.hitch.z


## Returns the sprung part: everything but the wheels.
func _model(kind: VehicleKinds.Kind, into: Node3D, colour: int, wheels: Array) -> Node3D:
	var path: String = VehicleKinds.DIR.path_join("%s.glb" % kind.id)
	var root: Node3D
	if ResourceLoader.exists(path):
		if not _scenes.has(path):
			_scenes[path] = load(path)
		root = (_scenes[path] as PackedScene).instantiate()
	else:
		root = _stand_in(kind)
	into.add_child(root)
	var shade: MeshInstance3D = CarPaint.shade(kind.width, kind.length)
	if kind.group == &"trailer":
		shade.position.z = _middle(root)
	_range(shade, 0.0, LOD_FAR, false)
	into.add_child(shade)
	var sprung := Node3D.new()
	sprung.name = "Sprung"
	root.add_child(sprung)
	for child: Node in root.find_children("*", "Node3D", true, false):
		var part := child as Node3D
		if part.name.begins_with("Wheel_"):
			var rest: Transform3D = part.transform
			wheels.append([part, rest, part.name.begins_with("Wheel_F"), maxf(kind.wheel_radius, 0.1)])
			for mesh: MeshInstance3D in _meshes(part):
				_range(mesh, 0.0, WHEELS_END, true)
			if part is MeshInstance3D:
				preload("res://car/close_wheel.gd").fit(part, kind.id, false, true)
		elif part.name.begins_with("Body"):
			if part.get_parent() != sprung and not part.get_parent().name.begins_with("Body"):
				part.get_parent().remove_child(part)
				part.owner = null
				sprung.add_child(part)
			for mesh: MeshInstance3D in _meshes(part):
				if part.name.ends_with("_LOD2"):
					_range(mesh, LOD_FAR, 0.0, false)
				elif part.name.ends_with("_LOD1"):
					_range(mesh, LOD_NEAR, LOD_FAR, false)
				else:
					_range(mesh, 0.0, LOD_NEAR, true)
					_add_glows(mesh)
	for mesh: MeshInstance3D in _meshes(root):
		for i: int in mesh.mesh.get_surface_count():
			var material: Material = mesh.mesh.surface_get_material(i)
			var label := StringName(material.resource_name if material != null else "")
			if label == &"glass" and material is BaseMaterial3D:
				var glass := material as BaseMaterial3D
				var left: float = COACH_GLASS if kind.group in [&"bus", &"coach"] else glass.albedo_color.a * GLASS_TINT
				mesh.set_surface_override_material(i, _clearer(glass, left))
			elif label == &"paint":
				mesh.set_surface_override_material(i, _painted(material, colour))
				_paint.append([mesh, i, material])
			elif _lamps.has(label):
				var unlit: Material = _lens(material) if kind.id in DULL_LAMPS else null
				mesh.set_surface_override_material(i, unlit)
				_lamps[label].append([mesh, i, unlit])
	var marks: MeshInstance3D = SafetyMarks.of(kind.id)
	if marks != null:
		sprung.add_child(marks)
	return sprung


## Where the middle of a model's length is: a trailer is built round its axles.
static func _middle(root: Node3D) -> float:
	var body := root.find_child("Body", true, false) as MeshInstance3D
	return 0.0 if body == null else (body.transform * body.get_aabb()).get_center().z


static func _meshes(node: Node) -> Array[MeshInstance3D]:
	var result: Array[MeshInstance3D] = []
	if node is MeshInstance3D:
		result.append(node)
	for child: Node in node.get_children():
		result.append_array(_meshes(child))
	return result


static func _range(mesh: MeshInstance3D, from: float, to: float, shadows: bool) -> void:
	mesh.visibility_range_begin = from
	mesh.visibility_range_end = to
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _painted(base: Material, colour: int) -> Material:
	var key: String = "paint_%s_%d" % [base.resource_path, colour]
	if not _materials.has(key):
		var material: Material = base.duplicate()
		var which: int = colour % PAINT.size()
		if base is BaseMaterial3D and (base as BaseMaterial3D).albedo_texture != null:
			material = CarPaint.paint(base, PAINT[which], CarPaint.METALLIC[which], DUSTY[which])
		elif material is BaseMaterial3D:
			(material as BaseMaterial3D).albedo_color = PAINT[which]
		_materials[key] = material
	return _materials[key]


## The same glass with `left` of its tint. Premultiplied, so that the sky and the sun still shine in it.
static func _clearer(base: BaseMaterial3D, left: float) -> Material:
	var key: String = "glass_%s_%.2f" % [base.resource_path, left]
	if not _materials.has(key):
		var material := base.duplicate() as BaseMaterial3D
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.blend_mode = BaseMaterial3D.BLEND_MODE_PREMULT_ALPHA
		material.albedo_color = Color(left, left, left, left)
		_materials[key] = material
	return _materials[key]


static func _lens(base: Material) -> Material:
	var key: String = "lens_%s_%s" % [base.resource_path, base.resource_name]
	if not _materials.has(key):
		var material := base.duplicate() as BaseMaterial3D
		material.roughness_texture = null
		material.roughness = 0.08
		material.metallic_specular = 0.9
		material.clearcoat_enabled = true
		_materials[key] = material
	return _materials[key]


## Only the close body has lamps of its own. Further off, a small lit block stands where each one
## is, drawn only while it is lit.
func _add_glows(body: MeshInstance3D) -> void:
	if not _glows.has(body.mesh):
		var made: Dictionary = {}
		for i: int in body.mesh.get_surface_count():
			var material: Material = body.mesh.surface_get_material(i)
			var label := StringName(material.resource_name if material != null else "")
			if not label in GLOWING:
				continue
			# One box for the lamps at the front, one for those at the back, on either side.
			var boxes: Dictionary = {}
			for p: Vector3 in body.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX] as PackedVector3Array:
				var where := Vector2i(1 if p.x > 0.0 else -1, 1 if p.z > 0.0 else -1)
				boxes[where] = (boxes[where] as AABB).expand(p) if boxes.has(where) else AABB(p, Vector3.ZERO)
			var tool := SurfaceTool.new()
			tool.begin(Mesh.PRIMITIVE_TRIANGLES)
			for where: Vector2i in boxes:
				var box: AABB = (boxes[where] as AABB).grow(0.025)
				var cube := BoxMesh.new()
				cube.size = box.size
				tool.append_from(cube, 0, Transform3D(Basis.IDENTITY, box.get_center()))
			made[label] = tool.commit()
		_glows[body.mesh] = made
	for label: StringName in _glows[body.mesh]:
		var node := MeshInstance3D.new()
		node.name = "Glow_%s" % label
		node.mesh = _glows[body.mesh][label]
		node.material_override = _lamp(label, 2)
		_range(node, LOD_NEAR, GLOW_END, false)
		node.visible = false
		body.add_child(node)
		_glow_nodes[label].append(node)


## level: 1 lit as a tail lamp is, 2 full.
static func _lamp(label: StringName, level: int) -> StandardMaterial3D:
	var key: String = "lit_%s_%d" % [label, level]
	if not _materials.has(key):
		var colour := Color(1.0, 0.55, 0.05)
		if label == &"light_brake":
			colour = Color(1.0, 0.08, 0.04)
		elif label == &"light_front":
			colour = Color(1.0, 0.95, 0.8)
		var material: StandardMaterial3D = _plain(key, colour, 0.4)
		material.emission_enabled = true
		material.emission = colour
		var energy: float = 4.5
		if label == &"light_front":
			energy = 1.0
		elif label == &"light_brake":
			energy = 3.5 if level > 1 else 0.7
		material.emission_energy_multiplier = energy
	return _materials[key]


func show_vehicle(v: TrafficVehicle, distance: float, shift: Vector3, delta: float) -> void:
	_time += delta
	transform = Transform3D(v.basis, v.position + shift)
	if _waiting:
		_seat_people(v)
	if _trailer != null:
		_trailer.transform = Transform3D(v.trailer_basis, v.trailer_position + shift)
	if _headlights != null:
		var up: bool = Headlights.flash_up(v.flash)
		_headlights.visible = (lamps_on(v.kind) or up) and v.down < 0.0 and v.stage == 0
		_headlights.flash(up)
	var blink: bool = fmod(_time, 0.8) < 0.4
	if v.kind.group == &"boda":
		_show_boda(v, distance, blink, delta)
		return
	_light(&"light_front", 2 if lamps_on(v.kind) else 0)
	# With the headlights lit the tail lamps are too, and brighten for braking.
	_light(&"light_brake", 2 if v.braking else (1 if lamps_on(v.kind) else 0))
	_light(&"light_turn_L", 2 if (v.indicator < 0 or v.hazards) and blink else 0)
	_light(&"light_turn_R", 2 if (v.indicator > 0 or v.hazards) and blink else 0)
	if distance > MOVING_PARTS:
		return
	var yaw: float = atan2(v.basis.z.x, v.basis.z.z)
	var rolled: float = v.odometer - _rolled
	if rolled > 0.2:
		_curve = clampf(angle_difference(_yaw, yaw) / rolled, -0.2, 0.2)
		_yaw = yaw
		_rolled = v.odometer
	var spin: float = -v.odometer
	_steer = lerpf(_steer, atan(v.kind.wheelbase * _curve), 1.0 - exp(-7.0 * delta))
	_springs.step(delta, v.speed, v.accel, _curve, v.odometer, v.rough)
	for wheel: Array in _wheels:
		var rest: Transform3D = wheel[1]
		var turned := Basis(Vector3.UP, _steer if wheel[2] else 0.0) * Basis(Vector3.RIGHT, fmod(spin / wheel[3], TAU))
		var up: float = _springs.wheels[(0 if rest.origin.z < 0.0 else 2) + (0 if rest.origin.x < 0.0 else 1)]
		(wheel[0] as Node3D).transform = Transform3D(turned * rest.basis, rest.origin + Vector3(0.0, up, 0.0))
	for wheel: Array in _trailer_wheels:
		var rest: Transform3D = wheel[1]
		(wheel[0] as Node3D).transform = Transform3D(Basis(Vector3.RIGHT, fmod(spin / wheel[3], TAU)) * rest.basis, rest.origin)
	_sprung.transform = _springs.place(v.kind.wheel_radius * 1.5)
	if _trailer != null:
		_trailer_springs.step(delta, v.speed, v.accel, _curve, v.odometer - 7.0, v.rough)
		_trailer_sprung.transform = _trailer_springs.place(v.trailer.wheel_radius * 1.5)
	if not _people.is_empty():
		var swayed: Vector4 = TrafficPeople.sway(_springs)
		for node: MeshInstance3D in _people:
			node.set_instance_shader_parameter(&"sway", swayed)


func _light(label: StringName, level: int) -> void:
	if _lit.get(label, 0) == level:
		return
	_lit[label] = level
	for entry: Array in _lamps[label]:
		(entry[0] as MeshInstance3D).set_surface_override_material(entry[1], _lamp(label, level) if level > 0 else entry[2])
	# A tail lamp alone is too faint to tell at a distance.
	for node: MeshInstance3D in _glow_nodes.get(label, []):
		node.visible = level > 1


# ----- stand-ins -----

static func _plain(label: String, colour: Color, roughness: float = 0.6) -> StandardMaterial3D:
	if not _materials.has(label):
		var material := StandardMaterial3D.new()
		material.resource_name = label
		material.albedo_color = colour
		material.roughness = roughness
		_materials[label] = material
	return _materials[label]


static func _stand_in(kind: VehicleKinds.Kind) -> Node3D:
	if not _parts.has(kind.id):
		_parts[kind.id] = _make_parts(kind)
	var parts: Dictionary = _parts[kind.id]
	var root := Node3D.new()
	root.name = String(kind.id)
	for label: String in ["Body", "Body_LOD1", "Body_LOD2"]:
		var mesh := MeshInstance3D.new()
		mesh.name = label
		mesh.mesh = parts[label]
		root.add_child(mesh)
	for wheel: Array in parts["wheels"]:
		var node := Node3D.new()
		node.name = wheel[0]
		node.position = wheel[1]
		var mesh := MeshInstance3D.new()
		mesh.mesh = wheel[2]
		node.add_child(mesh)
		root.add_child(node)
	if kind.id == &"truck":
		var fifth := Node3D.new()
		fifth.name = "Fifth"
		fifth.position = kind.coupling
		root.add_child(fifth)
	elif String(kind.id).begins_with("trailer"):
		var hitch := Node3D.new()
		hitch.name = "Hitch"
		hitch.position = kind.coupling
		root.add_child(hitch)
	return root


static func _make_parts(kind: VehicleKinds.Kind) -> Dictionary:
	var w: float = kind.width
	var h: float = kind.height
	var half: float = kind.length * 0.5
	var floor_y: float = maxf(kind.wheel_radius * 0.9, 0.3)
	# Blocks of the body: material, front z, back z, bottom, top, width, slope of the front, of the back.
	var blocks: Array = []
	match kind.id:
		&"saloon", &"estate", &"hatch":
			var boot: float = 0.75 if kind.id == &"saloon" else 0.08
			blocks = [["paint", -half, half, floor_y, h * 0.62, w, 0.12, 0.08],
				["glass", -half + kind.length * 0.27, half - boot, h * 0.62, h - 0.07, w - 0.14, 0.55, 0.3],
				["paint", -half + kind.length * 0.27 + 0.55, half - boot - 0.3, h - 0.07, h, w - 0.18, 0.05, 0.05]]
		&"pickup":
			blocks = [["paint", -half, half, floor_y, h * 0.6, w, 0.15, 0.04],
				["glass", -half + 1.3, -half + 3.0, h * 0.6, h - 0.08, w - 0.12, 0.45, 0.05],
				["paint", -half + 1.75, -half + 2.95, h - 0.08, h, w - 0.16, 0.05, 0.05],
				["paint", -half + 3.05, half, h * 0.6, h * 0.68, w, 0.0, 0.0]]
		&"matatu", &"minibus", &"coach":
			blocks = [["paint", -half, half, floor_y, h * 0.48, w, 0.1, 0.05],
				["glass", -half + 0.06, half - 0.05, h * 0.48, h * 0.8, w - 0.06, 0.35, 0.06],
				["paint", -half + 0.45, half - 0.12, h * 0.8, h, w - 0.1, 0.25, 0.1],
				["art", -half + 0.5, half - 0.3, h * 0.37, h * 0.45, w + 0.02, 0.0, 0.0]]
		&"lorry":
			blocks = [["paint", -half, -half + 1.8, floor_y + 0.15, h * 0.58, w, 0.1, 0.0],
				["glass", -half + 0.05, -half + 1.75, h * 0.58, h * 0.8, w - 0.08, 0.2, 0.0],
				["paint", -half + 0.3, -half + 1.75, h * 0.8, h * 0.86, w - 0.1, 0.1, 0.0],
				["dark", -half + 1.8, half, floor_y + 0.2, floor_y + 0.55, w * 0.5, 0.0, 0.0],
				["art", -half + 1.95, half, floor_y + 0.55, h, w, 0.0, 0.0]]
		&"truck":
			blocks = [["paint", -half, -half + 2.2, floor_y + 0.2, h * 0.55, w, 0.08, 0.0],
				["glass", -half + 0.05, -half + 2.15, h * 0.55, h * 0.76, w - 0.08, 0.2, 0.0],
				["paint", -half + 0.3, -half + 2.15, h * 0.76, h * 0.92, w - 0.1, 0.25, 0.0],
				["dark", -half + 2.2, half - 0.1, floor_y + 0.2, floor_y + 0.6, w * 0.45, 0.0, 0.0]]
		&"tuktuk":
			blocks = [["paint", -half + 0.55, half, floor_y, h * 0.55, w, 0.3, 0.05],
				["glass", -half + 0.65, -half + 0.75, h * 0.55, h * 0.85, w * 0.8, 0.0, 0.0],
				["dark", half - 0.3, half - 0.1, h * 0.55, h * 0.88, w - 0.05, 0.0, 0.0],
				["paint", -half + 0.65, half, h * 0.88, h, w - 0.02, 0.15, 0.05]]
		&"trailer_box":
			blocks = [["art", -9.8, 2.6, 1.35, h, w, 0.0, 0.0],
				["dark", -6.8, 2.5, 0.95, 1.35, w * 0.45, 0.0, 0.0]]
		&"trailer_tank":
			blocks = [["paint", -9.5, 2.4, 1.6, h - 0.5, w, 0.35, 0.35],
				["paint", -9.3, 2.2, h - 0.5, h - 0.15, w * 0.7, 0.3, 0.3],
				["paint", -9.3, 2.2, 1.35, 1.6, w * 0.7, 0.0, 0.0],
				["dark", -7.3, 2.5, 0.95, 1.35, w * 0.45, 0.0, 0.0]]
	if blocks.is_empty():
		# A kind whose model is still to come: a plain body of its size.
		blocks = [["paint", -half, half, floor_y, h, w, 0.2, 0.1]]
	var near := {}
	var mid := {}
	for block: Array in blocks:
		_prism(near, block, minf(0.09, w * 0.06))
		_prism(mid, block, 0.0)
	var trailer: bool = String(kind.id).begins_with("trailer")
	if not trailer:
		var y: float = floor_y + 0.28
		for side: float in [-1.0, 1.0]:
			var x: float = side * (w * 0.5 - 0.22)
			var turn: String = "light_turn_L" if side < 0.0 else "light_turn_R"
			_prism(near, ["light_front", -half - 0.02, -half + 0.05, y, y + 0.16, 0.26, 0.0, 0.0], 0.0, x)
			_prism(near, ["light_brake", half - 0.05, half + 0.02, y, y + 0.2, 0.22, 0.0, 0.0], 0.0, x)
			_prism(near, [turn, -half - 0.02, -half + 0.05, y, y + 0.12, 0.12, 0.0, 0.0], 0.0, x + side * 0.17)
			_prism(near, [turn, half - 0.05, half + 0.025, y + 0.22, y + 0.34, 0.2, 0.0, 0.0], 0.0, x)
			_prism(mid, ["light_brake", half - 0.05, half + 0.02, y, y + 0.2, 0.22, 0.0, 0.0], 0.0, x)
	var far := {}
	var top: String = "art" if kind.id in [&"lorry", &"trailer_box"] else "paint"
	var middle: float = Traffic.trailer_middle(kind) if trailer else 0.0
	_prism(far, [top, middle - half, middle + half, floor_y, h * 0.92, w * 0.95, 0.2, 0.1], 0.0)

	var wheels: Array = []
	var r: float = kind.wheel_radius
	var tyre: ArrayMesh = _wheel_mesh(r, r * (0.62 if kind.mass < 3000.0 else 0.55))
	var wb: float = kind.wheelbase * 0.5
	var x: float = kind.track * 0.5
	if kind.id == &"tuktuk":
		wheels = [["Wheel_F", Vector3(0.0, r, -wb), tyre], ["Wheel_RL", Vector3(-x, r, wb), tyre],
				["Wheel_RR", Vector3(x, r, wb), tyre]]
	elif trailer:
		for k: int in 3:
			var z: float = (k - 1) * 1.33
			wheels.append(["Wheel_R%dL" % (k + 1), Vector3(-x, r, z), tyre])
			wheels.append(["Wheel_R%dR" % (k + 1), Vector3(x, r, z), tyre])
	elif kind.id == &"truck":
		wheels = [["Wheel_FL", Vector3(-x, r, -wb), tyre], ["Wheel_FR", Vector3(x, r, -wb), tyre],
				["Wheel_RL", Vector3(-x, r, 1.05), tyre], ["Wheel_RR", Vector3(x, r, 1.05), tyre],
				["Wheel_R2L", Vector3(-x, r, 2.35), tyre], ["Wheel_R2R", Vector3(x, r, 2.35), tyre]]
	else:
		wheels = [["Wheel_FL", Vector3(-x, r, -wb), tyre], ["Wheel_FR", Vector3(x, r, -wb), tyre],
				["Wheel_RL", Vector3(-x, r, wb), tyre], ["Wheel_RR", Vector3(x, r, wb), tyre]]
	return {"Body": _mesh(near), "Body_LOD1": _mesh(mid), "Body_LOD2": _mesh(far), "wheels": wheels}


## A block with sloped ends and chamfered long edges, added to the surface of its material.
static func _prism(surfaces: Dictionary, block: Array, chamfer: float, x: float = 0.0) -> void:
	var label: String = block[0]
	if not surfaces.has(label):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		surfaces[label] = tool
	var into: SurfaceTool = surfaces[label]
	var z0: float = block[1]
	var z1: float = block[2]
	var y0: float = block[3]
	var y1: float = block[4]
	var half: float = block[5] * 0.5
	var front_slope: float = block[6]
	var back_slope: float = block[7]
	var c: float = minf(chamfer, (y1 - y0) * 0.4)
	# Cross-section, anticlockwise seen from the front: (x, y).
	var ring: Array[Vector2] = [Vector2(-half + c, y0), Vector2(half - c, y0), Vector2(half, y0 + c),
			Vector2(half, y1 - c), Vector2(half - c, y1), Vector2(-half + c, y1), Vector2(-half, y1 - c),
			Vector2(-half, y0 + c)]
	var front: PackedVector3Array = []
	var back: PackedVector3Array = []
	for p: Vector2 in ring:
		var up: float = (p.y - y0) / maxf(y1 - y0, 0.001)
		front.append(Vector3(x + p.x, p.y, z0 + front_slope * up))
		back.append(Vector3(x + p.x, p.y, z1 - back_slope * up))
	for i: int in ring.size():
		var j: int = (i + 1) % ring.size()
		_face(into, [front[i], front[j], back[j], back[i]])
	_face(into, Array(front).duplicate())
	var reversed: Array = Array(back)
	reversed.reverse()
	_face(into, reversed)


## A flat face, its normal taken from the corners and turned to agree with Godot's winding.
static func _face(into: SurfaceTool, corners: Array) -> void:
	var a: Vector3 = corners[0]
	var normal := Vector3.ZERO
	for i: int in range(1, corners.size() - 1):
		normal += (corners[i] - a).cross(corners[i + 1] - a)
	if normal.length_squared() < 1e-10:
		return
	normal = normal.normalized()
	for i: int in range(1, corners.size() - 1):
		# Clockwise from outside is Godot's front.
		for p: Vector3 in [a, corners[i + 1], corners[i]]:
			into.set_normal(normal)
			into.add_vertex(p)


static func _mesh(surfaces: Dictionary) -> ArrayMesh:
	var looks: Dictionary = {
		"paint": [Color(0.8, 0.8, 0.8), 0.35], "glass": [Color(0.07, 0.10, 0.13), 0.12],
		"dark": [Color(0.09, 0.09, 0.09), 0.8], "art": [Color(0.78, 0.74, 0.64), 0.7],
		"light_front": [Color(0.95, 0.95, 0.88), 0.2], "light_brake": [Color(0.35, 0.03, 0.02), 0.3],
		"light_turn_L": [Color(0.6, 0.3, 0.02), 0.3], "light_turn_R": [Color(0.6, 0.3, 0.02), 0.3],
	}
	var mesh: ArrayMesh = null
	for label: String in surfaces:
		var tool: SurfaceTool = surfaces[label]
		tool.set_material(_plain(label, looks[label][0], looks[label][1]))
		mesh = tool.commit(mesh)
	return mesh


static func _wheel_mesh(radius: float, width: float) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rim := SurfaceTool.new()
	rim.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides: int = 12
	var half: float = width * 0.5
	var outer: Array = []
	var inner: Array = []
	for i: int in sides:
		var a: float = TAU * i / sides
		outer.append(Vector3(half, cos(a) * radius, sin(a) * radius))
		inner.append(Vector3(-half, cos(a) * radius, sin(a) * radius))
	for i: int in sides:
		var j: int = (i + 1) % sides
		_face(tool, [inner[i], inner[j], outer[j], outer[i]])
	_face(tool, outer.duplicate())
	var reversed: Array = inner.duplicate()
	reversed.reverse()
	_face(tool, reversed)
	# A square hub, so that the turning shows.
	var s: float = radius * 0.38
	for side: float in [-1.0, 1.0]:
		var x: float = side * (half + 0.012)
		var quad: Array = [Vector3(x, -s, -s), Vector3(x, s, -s), Vector3(x, s, s), Vector3(x, -s, s)]
		if side < 0.0:
			quad.reverse()
		_face(rim, quad)
	tool.set_material(_plain("tyre", Color(0.04, 0.04, 0.045), 0.9))
	var mesh: ArrayMesh = tool.commit()
	rim.set_material(_plain("rim", Color(0.55, 0.56, 0.58), 0.4))
	return rim.commit(mesh)
