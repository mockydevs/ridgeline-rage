class_name WeaponEffects
extends Node3D
## Pooled, asset-free visual effects for combat/weapons/: muzzle flashes, tracer streaks,
## material impact puffs, flare arcs, and a smooth camera recoil kick spring.
## Follows FIGHTING.md: subtle puffs only (no gore).

const TRACER_POOL: int = 12
const PUFF_POOL: int = 18
const FLASH_LIFE_S: float = 0.048
const TRACER_LIFE_S: float = 0.065
const PUFF_LIFE_S: float = 0.28

## Spring-damped camera recoil kick driven by WeaponState.try_fire() pitch/yaw degrees.
class CameraKick extends RefCounted:
	var pitch_deg: float = 0.0
	var yaw_deg: float = 0.0
	var roll_deg: float = 0.0
	var _pitch_vel: float = 0.0
	var _yaw_vel: float = 0.0
	var _roll_vel: float = 0.0

	func add(pitch_kick_deg: float, yaw_kick_deg: float) -> void:
		if not is_finite(pitch_kick_deg) or not is_finite(yaw_kick_deg):
			return
		_pitch_vel += pitch_kick_deg * 16.0
		_yaw_vel += yaw_kick_deg * 14.0
		_roll_vel += yaw_kick_deg * 8.0

	func step(delta: float) -> void:
		var dt: float = clampf(delta if is_finite(delta) else 0.0, 0.0, 0.05)
		if dt <= 0.0:
			return
		const STIFFNESS: float = 190.0
		const DAMPING: float = 22.0
		_pitch_vel += (-STIFFNESS * pitch_deg - DAMPING * _pitch_vel) * dt
		_yaw_vel += (-STIFFNESS * yaw_deg - DAMPING * _yaw_vel) * dt
		_roll_vel += (-STIFFNESS * roll_deg - DAMPING * _roll_vel) * dt
		pitch_deg = clampf(pitch_deg + _pitch_vel * dt, -6.0, 14.0)
		yaw_deg = clampf(yaw_deg + _yaw_vel * dt, -8.0, 8.0)
		roll_deg = clampf(roll_deg + _roll_vel * dt, -5.0, 5.0)

	func reset() -> void:
		pitch_deg = 0.0
		yaw_deg = 0.0
		roll_deg = 0.0
		_pitch_vel = 0.0
		_yaw_vel = 0.0
		_roll_vel = 0.0


var kick := CameraKick.new()

var _flash_light: OmniLight3D
var _flash_mesh: MeshInstance3D
var _flash_mat: StandardMaterial3D
var _flash_left: float = 0.0

var _tracers: Array[Dictionary] = []
var _tracer_cursor: int = 0
var _puffs: Array[Dictionary] = []
var _puff_cursor: int = 0
var _built: bool = false


func _ready() -> void:
	_ensure_built()


func _process(delta: float) -> void:
	step(delta)


func _ensure_built() -> void:
	# Each flash and streak is somewhere else than the last: never drawn on the way between the two.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if _built:
		return
	_built = true

	_flash_light = OmniLight3D.new()
	_flash_light.name = "MuzzleLight"
	_flash_light.visible = false
	_flash_light.shadow_enabled = false
	_flash_light.omni_range = 7.0
	_flash_light.light_energy = 2.6
	add_child(_flash_light)

	_flash_mat = StandardMaterial3D.new()
	_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_mat.albedo_color = Color(1.0, 0.78, 0.35, 0.9)
	_flash_mat.vertex_color_use_as_albedo = true
	_flash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_flash_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_flash_mesh = MeshInstance3D.new()
	_flash_mesh.name = "MuzzleFlash"
	_flash_mesh.mesh = _flame()
	_flash_mesh.material_override = _flash_mat
	_flash_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flash_mesh.visible = false
	add_child(_flash_mesh)

	var tracer_mesh := BoxMesh.new()
	tracer_mesh.size = Vector3(0.018, 0.018, 1.0)
	for i: int in TRACER_POOL:
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(1.0, 0.85, 0.45, 0.82)
		var mesh := MeshInstance3D.new()
		mesh.name = "Tracer%d" % i
		mesh.mesh = tracer_mesh
		mesh.material_override = mat
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.visible = false
		add_child(mesh)
		_tracers.append({"node": mesh, "mat": mat, "left": 0.0, "total": TRACER_LIFE_S})

	var puff_mesh := SphereMesh.new()
	puff_mesh.radius = 0.09
	puff_mesh.height = 0.18
	puff_mesh.radial_segments = 6
	puff_mesh.rings = 4
	for i: int in PUFF_POOL:
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(0.75, 0.72, 0.65, 0.55)
		var mesh := MeshInstance3D.new()
		mesh.name = "Puff%d" % i
		mesh.mesh = puff_mesh
		mesh.material_override = mat
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.visible = false
		add_child(mesh)
		_puffs.append({"node": mesh, "mat": mat, "left": 0.0, "total": PUFF_LIFE_S, "vel": Vector3.ZERO})


## Triggers muzzle flash (when applicable) and camera kick for a shot returned by WeaponState.try_fire().
func spawn_muzzle(def: WeaponDef, muzzle_pos: Vector3, direction: Vector3, shot: Dictionary = {}) -> void:
	_ensure_built()
	if not shot.is_empty():
		kick.add(float(shot.get("recoil_pitch_deg", 0.0)), float(shot.get("recoil_yaw_deg", 0.0)))
	if def == null or def.is_melee() or def.id == &"pepper_spray":
		return
	var dir: Vector3 = direction.normalized() if direction.length_squared() > 1e-8 else Vector3.FORWARD
	var color := Color(1.0, 0.78, 0.34, 0.90)
	var scale_val: float = 1.0
	var energy: float = 2.6
	var range_m: float = 7.0
	if def.id == &"shock_baton":
		color = Color(0.45, 0.85, 1.0, 0.92); scale_val = 0.7; energy = 1.4; range_m = 3.5
	elif def.id == &"flare_pistol":
		color = Color(1.0, 0.25, 0.14, 0.95); scale_val = 1.65; energy = 5.0; range_m = 18.0
	elif def.is_suppressed:
		color = Color(0.85, 0.82, 0.72, 0.36); scale_val = 0.45; energy = 0.45; range_m = 2.5
	elif def.category == WeaponDef.Category.SHOTGUN:
		scale_val = 1.75; energy = 4.2; range_m = 11.0
	elif def.category == WeaponDef.Category.MARKSMAN:
		scale_val = 1.55; energy = 3.8; range_m = 10.0

	_flash_mat.albedo_color = color
	_flash_light.light_color = Color(color.r, color.g, color.b)
	_flash_light.light_energy = energy
	_flash_light.omni_range = range_m
	_flash_mesh.scale = Vector3(scale_val, scale_val, scale_val * 1.6)
	_flash_left = FLASH_LIFE_S
	if is_inside_tree():
		_flash_light.global_position = muzzle_pos + dir * 0.12
		_flash_mesh.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.98 else Vector3.RIGHT) * Basis(Vector3.BACK, randf() * TAU) * Basis.from_scale(_flash_mesh.scale * randf_range(0.8, 1.2)), muzzle_pos)
	_flash_light.visible = true
	_flash_mesh.visible = true


## Fire from a barrel: a white heart, a tongue ahead (-z) and shorter ones round it, all gone at their ends.
static func _flame() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tongues: Array[Array] = [[Vector3(0.0, 0.0, -0.34), 0.050]]
	for n: int in 5:
		var a: float = TAU * n / 5.0
		tongues.append([Vector3(cos(a) * 0.13, sin(a) * 0.13, -0.10 - 0.03 * (n % 2)), 0.030])
	for tongue: Array in tongues:
		var tip: Vector3 = tongue[0]
		var way: Vector3 = tip.normalized()
		var across: Vector3 = way.cross(Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT).normalized()
		for turn: int in 2:
			var side: Vector3 = across.rotated(way, PI * 0.5 * turn) * float(tongue[1])
			var middle: Vector3 = tip * 0.32
			for corner: Array in [[Vector3.ZERO, 1.0], [middle + side, 0.0], [middle, 1.0], [Vector3.ZERO, 1.0], [middle, 1.0], [middle - side, 0.0],
					[middle, 1.0], [middle + side, 0.0], [tip, 0.0], [middle, 1.0], [tip, 0.0], [middle - side, 0.0]]:
				var heat: float = corner[1]
				tool.set_color(Color(1.0, lerpf(0.55, 1.0, heat), lerpf(0.25, 0.9, heat), heat))
				tool.add_vertex(corner[0])
	return tool.commit()


## Draws a brief tracer streak between `from_pos` and `to_pos`. Flares stay bright longer.
func spawn_tracer(from_pos: Vector3, to_pos: Vector3, is_flare: bool = false) -> void:
	_ensure_built()
	var span: Vector3 = to_pos - from_pos
	var length: float = span.length()
	if length < 0.15:
		return
	var entry: Dictionary = _tracers[_tracer_cursor]
	_tracer_cursor = (_tracer_cursor + 1) % _tracers.size()
	var node: MeshInstance3D = entry["node"]
	var mat: StandardMaterial3D = entry["mat"]
	var dir: Vector3 = span / length
	var up_ref: Vector3 = Vector3.UP if absf(dir.y) < 0.98 else Vector3.RIGHT
	var life: float = 0.65 if is_flare else TRACER_LIFE_S
	var thickness: float = 0.06 if is_flare else 0.018
	mat.albedo_color = Color(1.0, 0.22, 0.10, 0.95) if is_flare else Color(1.0, 0.86, 0.48, 0.78)
	node.scale = Vector3(thickness / 0.018, thickness / 0.018, minf(length, 28.0 if not is_flare else 60.0))
	if is_inside_tree():
		node.global_transform = Transform3D(Basis.looking_at(dir, up_ref), (from_pos + to_pos) * 0.5)
	node.visible = true
	entry["left"] = life
	entry["total"] = life


## Spawns a subtle material-coded impact puff at `hit_pos`.
func spawn_impact(hit_pos: Vector3, normal: Vector3, material: StringName) -> void:
	_ensure_built()
	var entry: Dictionary = _puffs[_puff_cursor]
	_puff_cursor = (_puff_cursor + 1) % _puffs.size()
	var node: MeshInstance3D = entry["node"]
	var mat: StandardMaterial3D = entry["mat"]
	var color := Color(0.76, 0.72, 0.64, 0.58)
	var scale_val: float = 1.0
	var speed: float = 1.2
	match material:
		&"sheet_metal", &"steel":
			color = Color(1.0, 0.84, 0.40, 0.88); scale_val = 0.62; speed = 2.6
		&"glass":
			color = Color(0.84, 0.94, 1.0, 0.72); scale_val = 0.85; speed = 1.8
		&"wood":
			color = Color(0.56, 0.38, 0.22, 0.68); scale_val = 0.88; speed = 1.4
		&"flesh":
			# Subtle puff only per FIGHTING.md.
			color = Color(0.45, 0.14, 0.12, 0.46); scale_val = 0.75; speed = 0.8
		&"water":
			color = Color(0.86, 0.93, 0.98, 0.68); scale_val = 1.5; speed = 2.4
		&"brick":
			color = Color(0.68, 0.40, 0.30, 0.62); scale_val = 1.05; speed = 1.3
	mat.albedo_color = color
	node.scale = Vector3.ONE * scale_val
	if is_inside_tree():
		node.global_position = hit_pos
	node.visible = true
	entry["left"] = PUFF_LIFE_S
	entry["total"] = PUFF_LIFE_S
	var n: Vector3 = normal.normalized() if normal.length_squared() > 1e-8 else Vector3.UP
	entry["vel"] = n * speed


func step(delta: float) -> void:
	var dt: float = maxf(delta if is_finite(delta) else 0.0, 0.0)
	kick.step(dt)
	if not _built:
		return
	if _flash_left > 0.0:
		_flash_left = maxf(_flash_left - dt, 0.0)
		if _flash_left <= 0.0:
			_flash_light.visible = false
			_flash_mesh.visible = false
	for entry: Dictionary in _tracers:
		var left: float = float(entry["left"])
		if left <= 0.0:
			continue
		left = maxf(left - dt, 0.0)
		entry["left"] = left
		var node: MeshInstance3D = entry["node"]
		var mat: StandardMaterial3D = entry["mat"]
		if left <= 0.0:
			node.visible = false
		else:
			var share: float = left / maxf(float(entry["total"]), 0.001)
			mat.albedo_color.a = share * 0.85
	for entry: Dictionary in _puffs:
		var left: float = float(entry["left"])
		if left <= 0.0:
			continue
		left = maxf(left - dt, 0.0)
		entry["left"] = left
		var node: MeshInstance3D = entry["node"]
		var mat: StandardMaterial3D = entry["mat"]
		if left <= 0.0:
			node.visible = false
		else:
			if is_inside_tree():
				node.global_position += (entry["vel"] as Vector3) * dt
			var share: float = left / maxf(float(entry["total"]), 0.001)
			node.scale += Vector3.ONE * (dt * 1.4)
			mat.albedo_color.a = share * 0.6


func clear() -> void:
	kick.reset()
	if not _built:
		return
	_flash_left = 0.0
	_flash_light.visible = false
	_flash_mesh.visible = false
	for entry: Dictionary in _tracers:
		entry["left"] = 0.0
		(entry["node"] as MeshInstance3D).visible = false
	for entry: Dictionary in _puffs:
		entry["left"] = 0.0
		(entry["node"] as MeshInstance3D).visible = false


func active_tracer_count() -> int:
	var n: int = 0
	for entry: Dictionary in _tracers:
		if float(entry["left"]) > 0.0:
			n += 1
	return n


func active_puff_count() -> int:
	var n: int = 0
	for entry: Dictionary in _puffs:
		if float(entry["left"]) > 0.0:
			n += 1
	return n
