class_name BikeEffects
extends Node3D
## What one bike does to the ground: thrown clods, spray, dust and tyre tracks. One per bike; add
## it anywhere and call setup. It only reads the bike, so it works for riders driven by physics
## and for riders placed from BikeState.

enum Detail { OFF, LOW, FULL } ## LOW is for distant riders: less of everything, rear track only

## Per surface: dust, clods (both 0..1 amounts), clod size in m, wetness, track strength when
## rolling and extra when slipping, dust colour, track colour.
const GROUND: Dictionary = {
	&"hardpack": [0.30, 0.15, 0.018, 0.0, 0.10, 0.55, Color(0.68, 0.59, 0.47), Color(0.24, 0.19, 0.14)],
	&"dry_rock": [0.06, 0.02, 0.012, 0.0, 0.0, 0.55, Color(0.62, 0.60, 0.56), Color(0.07, 0.065, 0.06)],
	&"dry_murram": [1.00, 0.60, 0.028, 0.0, 0.32, 0.45, Color(0.70, 0.43, 0.29), Color(0.45, 0.17, 0.09)],
	&"loose_dirt": [0.75, 1.00, 0.038, 0.0, 0.55, 0.35, Color(0.74, 0.60, 0.44), Color(0.28, 0.19, 0.12)],
	&"gravel": [0.50, 1.00, 0.032, 0.0, 0.35, 0.40, Color(0.74, 0.70, 0.63), Color(0.36, 0.33, 0.29)],
	&"grass": [0.0, 0.40, 0.030, 0.2, 0.30, 0.55, Color(0.45, 0.40, 0.28), Color(0.20, 0.20, 0.07)],
	&"wet_rock": [0.0, 0.0, 0.0, 0.9, 0.0, 0.12, Color(0.5, 0.5, 0.5), Color(0.08, 0.08, 0.09)],
	&"wet_murram": [0.0, 0.80, 0.040, 0.8, 0.60, 0.30, Color(0.4, 0.2, 0.12), Color(0.24, 0.07, 0.04)],
	&"mud": [0.0, 1.00, 0.044, 1.0, 0.75, 0.20, Color(0.3, 0.2, 0.12), Color(0.12, 0.075, 0.045)],
	&"snow": [0.90, 0.55, 0.034, 0.3, 0.55, 0.30, Color(0.95, 0.96, 0.99), Color(0.56, 0.62, 0.72)],
}
const DUST_RATE: float = 85.0 ## puffs per second from a fully spinning wheel on the dustiest ground
const CLOD_RATE: float = 300.0
const FULL_DUST: int = 340
const FULL_CLODS: int = 700
const LOW_DUST: int = 90
const LOW_CLODS: int = 100
const FULL_SEGMENTS: int = 800
const LOW_SEGMENTS: int = 160
const DUST_LIFE: float = 4.0
const CLOD_LIFE: float = 1.8

static var _lumps: ImageTexture
static var _clod_mesh: ArrayMesh
static var _dust_mesh: QuadMesh
static var _dust_process: ShaderMaterial
static var _clod_process: ShaderMaterial

var detail: int = -1
var emitted_dust: int = 0
var emitted_clods: int = 0
var front_marks: TyreMarks
var rear_marks: TyreMarks

var _bike: Bike
var _ground: Object
var _width: Array[float] = [0.09, 0.14]
var _dust: GPUParticles3D
var _clods: GPUParticles3D
var _owed: Dictionary = {}
var _airborne: float = 0.0
var _fall_speed: float = 0.0
var _was_crashed: bool = false
var _last_velocity: Vector3 = Vector3.ZERO
var _rng := RandomNumberGenerator.new()


## ground is anything with surface_at(Vector3) -> SurfaceSpec. look gives the tyre widths.
func setup(bike: Bike, ground: Object, look: BikeLook = null) -> void:
	_bike = bike
	_ground = ground
	if look != null:
		_width = [look.front_tyre_width, look.rear_tyre_width]
	_rng.seed = bike.get_instance_id()
	_was_crashed = bike.is_crashed
	_prepare_shared()
	_dust = _particles(_dust_mesh, _dust_process, DUST_LIFE)
	_dust.name = "Dust"
	_clods = _particles(_clod_mesh, _clod_process, CLOD_LIFE)
	_clods.name = "Clods"
	front_marks = TyreMarks.new(0, _lumps)
	front_marks.name = "FrontMarks"
	add_child(front_marks)
	rear_marks = TyreMarks.new(0, _lumps)
	rear_marks.name = "RearMarks"
	add_child(rear_marks)
	set_detail(Detail.FULL)


func set_detail(level: int) -> void:
	level = clampi(level, Detail.OFF, Detail.FULL)
	if level == detail or _dust == null:
		return
	detail = level
	visible = level != Detail.OFF
	_dust.emitting = level != Detail.OFF
	_clods.emitting = level != Detail.OFF
	_dust.amount = FULL_DUST if level == Detail.FULL else LOW_DUST
	_clods.amount = FULL_CLODS if level == Detail.FULL else LOW_CLODS
	front_marks.resize(FULL_SEGMENTS if level == Detail.FULL else 0)
	rear_marks.resize(FULL_SEGMENTS if level == Detail.FULL else (LOW_SEGMENTS if level == Detail.LOW else 0))


## Forgets everything in the air and on the ground, for after a respawn.
func clear() -> void:
	front_marks.clear()
	rear_marks.clear()
	_dust.restart()
	_clods.restart()
	_dust.emitting = detail != Detail.OFF
	_clods.emitting = detail != Detail.OFF
	_owed.clear()
	_airborne = 0.0
	_was_crashed = _bike.is_crashed


## Particles per second thrown up by one wheel: x dust, y clods.
## slip_speed is how fast the tyre slides over the ground, speed how fast the bike moves.
static func roost(surface: StringName, slip_speed: float, load: float, speed: float, front: bool) -> Vector2:
	if load <= 0.0:
		return Vector2.ZERO
	var row: Array = GROUND.get(surface, GROUND[&"hardpack"])
	var spinning: float = smoothstep(0.25, 5.0, absf(slip_speed))
	var rolling: float = smoothstep(2.0, 16.0, speed)
	var weight: float = clampf(0.35 + load / 1400.0, 0.0, 1.3)
	var dust: float = DUST_RATE * float(row[0]) * (0.75 * rolling + 0.75 * spinning)
	var clods: float = CLOD_RATE * float(row[1]) * (0.14 * rolling + spinning)
	if front:
		dust *= 0.25
		clods *= 0.12
	return Vector2(dust, clods) * weight


func _process(delta: float) -> void:
	update(delta)


func update(delta: float) -> void:
	if _bike == null or not is_instance_valid(_bike) or detail == Detail.OFF or delta <= 0.0:
		return
	var basis_: Basis = _bike.global_basis
	var origin: Vector3 = _bike.global_position
	# World-space particles: the nodes only follow so that their culling boxes do.
	_dust.global_position = origin
	_clods.global_position = origin
	front_marks.advance(delta)
	rear_marks.advance(delta)

	var velocity: Vector3 = _bike.linear_velocity
	var forward: Vector3 = -basis_.z
	var speed: float = velocity.length()
	var share: float = 1.0 if detail == Detail.FULL else 0.3
	var touching: bool = false
	for wheel: WheelProbe in [_bike.front_wheel, _bike.rear_wheel]:
		var marks: TyreMarks = front_marks if wheel.front else rear_marks
		# A remote rider's bike is not simulated: its wheels report no contact, its springs do.
		var down: bool = wheel.contact or (_bike.freeze and wheel.compression > 0.005)
		if not down or _bike.is_crashed:
			marks.lift()
			continue
		touching = true
		var point: Vector3 = wheel.point
		var surface: StringName = wheel.surface_id
		var normal: Vector3 = wheel.normal
		if not wheel.contact:
			point = _bike.global_transform * (wheel.hub + Vector3(0.0, wheel.compression - wheel.radius, 0.0))
			surface = (_ground.call(&"surface_at", point) as SurfaceSpec).id
		var heading: Vector3 = (forward - normal * forward.dot(normal)).normalized()
		if wheel.front:
			heading = heading.rotated(normal, -_bike.balance.steer_angle)
		var along: float = wheel.spin * wheel.radius - velocity.dot(heading)
		var sideways: float = sin(wheel.slip_angle) * speed
		var slip: float = Vector2(along, sideways).length()
		var load: float = wheel.load if wheel.contact else 800.0
		_track(marks, wheel, surface, point, normal, heading, slip)
		var rate: Vector2 = roost(surface, slip, load, speed, wheel.front) * share
		_throw(wheel, surface, point, normal, heading, velocity, along, rate, delta)

	_landing_and_crash(delta, touching, velocity)


func _track(marks: TyreMarks, wheel: WheelProbe, surface: StringName, point: Vector3, normal: Vector3,
		heading: Vector3, slip: float) -> void:
	var row: Array = GROUND.get(surface, GROUND[&"hardpack"])
	var strength: float = float(row[4]) + float(row[5]) * smoothstep(0.8, 7.0, slip)
	if strength <= 0.01:
		marks.lift()
		return
	var lean: float = absf(sin(_bike.lean_angle()))
	# Leaning rolls onto the shoulder of the tyre; a sliding tyre smears as wide as its footprint.
	var width: float = _width[0 if wheel.front else 1] * (0.8 + 0.45 * lean) \
			+ 0.14 * absf(sin(wheel.slip_angle))
	marks.add_point(point, normal, heading, width, minf(strength, 1.0), row[7], row[3])


func _throw(wheel: WheelProbe, surface: StringName, point: Vector3, normal: Vector3, heading: Vector3,
		velocity: Vector3, along: float, rate: Vector2, delta: float) -> void:
	var row: Array = GROUND.get(surface, GROUND[&"hardpack"])
	var side: Vector3 = heading.cross(normal)
	var key: String = "f" if wheel.front else "r"
	var clods: int = _whole(key + "c", rate.y * delta)
	var rim: float = absf(wheel.spin) * wheel.radius
	var turning: float = 1.0 if wheel.spin >= 0.0 else -1.0
	for i: int in clods:
		# Let go from the back of the tyre, along its tangent.
		var angle: float = _rng.randf_range(0.3, 1.2)
		var throw_speed: float = (0.4 + absf(along) * 0.6 + rim * 0.34) * _rng.randf_range(0.5, 1.2)
		var at: Vector3 = point + (-heading * turning * sin(angle) + normal * (1.0 - cos(angle))) * wheel.radius \
				+ side * _rng.randf_range(-0.07, 0.07)
		var way: Vector3 = (-heading * turning * cos(angle) + normal * sin(angle)
				+ side * _rng.randf_range(-0.22, 0.22)).normalized()
		var v: Vector3 = velocity * 0.75 + way * throw_speed
		var size: float = float(row[2]) * (0.4 + 1.5 * pow(_rng.randf(), 2.5))
		_emit_clod(at, v, normal, point, size, row)
		# Wet ground also comes off as a spatter of small fast drops.
		if float(row[3]) >= 0.8:
			for drop: int in 1:
				var fling := Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-0.3, 1.0), _rng.randf_range(-1.0, 1.0))
				_emit_clod(at, v + fling * (0.6 + throw_speed * 0.3), normal, point, _rng.randf_range(0.008, 0.02), row)
	var puffs: int = _whole(key + "d", rate.x * delta)
	for i: int in puffs:
		var at: Vector3 = point - heading * turning * _rng.randf_range(0.15, 0.55) \
				+ normal * _rng.randf_range(0.05, 0.3) + side * _rng.randf_range(-0.2, 0.2)
		# Along the path since the last frame, so that a fast bike leaves no gaps.
		at -= velocity * _rng.randf() * delta
		var v: Vector3 = velocity * 0.12 - heading * turning * minf(absf(along), 12.0) * _rng.randf_range(0.1, 0.35) \
				+ normal * _rng.randf_range(0.2, 1.3) + side * _rng.randf_range(-0.8, 0.8)
		if surface == &"snow":
			_emit_dust(at, v + normal * 1.0, normal, point, _rng.randf_range(0.14, 0.3), row[6], 0.6,
					0.35, 1.6, _rng.randf_range(0.8, 1.6))
		else:
			_emit_dust(at, v, normal, point, _rng.randf_range(0.28, 0.55), row[6], 0.62,
					_rng.randf_range(-0.012, 0.008), 1.4, _rng.randf_range(2.2, DUST_LIFE))


func _landing_and_crash(delta: float, touching: bool, velocity: Vector3) -> void:
	var up := Vector3.UP
	if _bike.is_crashed and not _was_crashed:
		_burst(_bike.global_position, velocity * 0.3, 45, 70, 1.0)
	elif _bike.is_crashed and (velocity - _last_velocity).length() > 2.0:
		# Each time the tumbling bike hits the ground again.
		_burst(_bike.global_position, velocity * 0.3, 20, 30, 0.8)
	elif _bike.is_crashed and velocity.length() > 2.0:
		var owed: int = _whole("slide", 45.0 * delta)
		if owed > 0:
			_burst(_bike.global_position, velocity * 0.3, owed, owed * 2, 0.4)
	_was_crashed = _bike.is_crashed
	_last_velocity = velocity
	if not touching:
		_airborne += delta
		_fall_speed = maxf(-velocity.dot(up), 0.0)
		return
	if _airborne > 0.18 and not _bike.is_crashed:
		var strength: float = clampf(_fall_speed / 6.0 + _airborne * 0.5, 0.25, 1.2)
		for wheel: WheelProbe in [_bike.front_wheel, _bike.rear_wheel]:
			if wheel.contact:
				_burst(wheel.point, velocity * 0.25, int(16.0 + 30.0 * strength), int(10.0 + 25.0 * strength), strength)
	_airborne = 0.0


## A ring of dust and crumbs, from a hard landing or a fall.
func _burst(at: Vector3, carried: Vector3, puffs: int, lumps: int, strength: float) -> void:
	var surface: SurfaceSpec = _ground.call(&"surface_at", at)
	var row: Array = GROUND.get(surface.id, GROUND[&"hardpack"])
	var floor_point: Vector3 = at
	if _ground.has_method(&"height_at"):
		floor_point.y = _ground.call(&"height_at", at)
	for i: int in ceili(puffs * float(row[0]) * (1.0 if detail == Detail.FULL else 0.3)):
		var angle: float = _rng.randf() * TAU
		var out := Vector3(cos(angle), 0.0, sin(angle))
		_emit_dust(floor_point + out * 0.25 + Vector3.UP * 0.1, carried + out * _rng.randf_range(0.8, 3.0) * strength
				+ Vector3.UP * _rng.randf_range(0.2, 1.0), Vector3.UP, floor_point, _rng.randf_range(0.5, 1.0),
				row[6], 0.7 * minf(strength + 0.3, 1.0), 0.0, 1.8, _rng.randf_range(2.0, DUST_LIFE))
	for i: int in int(lumps * float(row[1]) * (1.0 if detail == Detail.FULL else 0.3)):
		var angle: float = _rng.randf() * TAU
		var out := Vector3(cos(angle), 0.0, sin(angle))
		_emit_clod(floor_point + out * 0.2 + Vector3.UP * 0.05, carried + out * _rng.randf_range(0.5, 3.0) * strength
				+ Vector3.UP * _rng.randf_range(0.8, 3.0) * strength, Vector3.UP, floor_point,
				float(row[2]) * _rng.randf_range(0.3, 1.4), row)


func _emit_clod(at: Vector3, velocity: Vector3, normal: Vector3, ground_point: Vector3, size: float,
		row: Array) -> void:
	emitted_clods += 1
	# Broken soil is a little lighter than the packed track it leaves; snow stays white.
	var colour: Color = (row[7] as Color).lerp(row[6], 0.95 if row == GROUND[&"snow"] else 0.45 - 0.2 * float(row[3]))
	colour = colour.darkened(_rng.randf() * 0.2)
	colour.a = 1.0 - float(row[3])
	_emit(_clods, at, velocity, normal, ground_point, colour,
			Color(_rng.randf_range(1.0, CLOD_LIFE), size, 1.0, 0.25))


func _emit_dust(at: Vector3, velocity: Vector3, normal: Vector3, ground_point: Vector3, size: float,
		tint: Color, alpha: float, gravity: float, drag: float, life: float) -> void:
	emitted_dust += 1
	var colour: Color = tint
	colour.a = alpha
	_emit(_dust, at, velocity, normal, ground_point, colour, Color(life, size, gravity, drag))


func _emit(into: GPUParticles3D, at: Vector3, velocity: Vector3, normal: Vector3, ground_point: Vector3,
		colour: Color, custom: Color) -> void:
	# The basis smuggles the ground plane to the particle shader.
	into.emit_particle(Transform3D(Basis(normal, ground_point, Vector3.BACK), at), velocity, colour, custom,
			GPUParticles3D.EMIT_FLAG_POSITION | GPUParticles3D.EMIT_FLAG_ROTATION_SCALE
			| GPUParticles3D.EMIT_FLAG_VELOCITY | GPUParticles3D.EMIT_FLAG_COLOR
			| GPUParticles3D.EMIT_FLAG_CUSTOM)


## Turns a fractional amount per frame into whole particles without losing any.
func _whole(key: String, amount: float) -> int:
	var total: float = float(_owed.get(key, 0.0)) + amount
	var count: int = int(total)
	_owed[key] = total - count
	return count


func _particles(mesh: Mesh, process: ShaderMaterial, life: float) -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.top_level = true
	particles.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	particles.local_coords = false
	particles.lifetime = life
	particles.fixed_fps = 0
	particles.interpolate = false
	particles.draw_pass_1 = mesh
	particles.process_material = process
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.visibility_aabb = AABB(Vector3(-90.0, -30.0, -90.0), Vector3(180.0, 60.0, 180.0))
	add_child(particles)
	return particles


static func _prepare_shared() -> void:
	if _lumps != null:
		return
	var noise := FastNoiseLite.new()
	noise.seed = 11
	noise.frequency = 0.035
	noise.fractal_octaves = 4
	var image: Image = noise.get_seamless_image(128, 128)
	image.generate_mipmaps()
	_lumps = ImageTexture.create_from_image(image)

	var dust_material := ShaderMaterial.new()
	dust_material.shader = load("res://vfx/dust.gdshader")
	dust_material.set_shader_parameter(&"lumps", _lumps)
	_dust_mesh = QuadMesh.new()
	_dust_mesh.size = Vector2(1.0, 1.0)
	_dust_mesh.material = dust_material

	_clod_mesh = _lump()
	var clod_material := ShaderMaterial.new()
	clod_material.shader = load("res://vfx/clod.gdshader")
	_clod_mesh.surface_set_material(0, clod_material)

	var particle_shader: Shader = load("res://vfx/particles.gdshader")
	_dust_process = ShaderMaterial.new()
	_dust_process.shader = particle_shader
	_dust_process.set_shader_parameter(&"tumble", false)
	_clod_process = ShaderMaterial.new()
	_clod_process.shader = particle_shader
	_clod_process.set_shader_parameter(&"tumble", true)


## An irregular lump about one unit across: an eight-sided shape with its faces split and pushed
## about, so that no two sides of a clod look alike.
static func _lump() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var tips: Array[Vector3] = [Vector3(0.55, 0.05, 0.0), Vector3(-0.5, -0.08, 0.1), Vector3(0.08, 0.38, -0.05),
			Vector3(-0.04, -0.3, 0.0), Vector3(0.1, 0.0, 0.55), Vector3(-0.12, 0.05, -0.42)]
	var faces: Array = [[0, 2, 4], [4, 2, 1], [1, 2, 5], [5, 2, 0], [4, 3, 0], [1, 3, 4], [5, 3, 1], [0, 3, 5]]
	var middles: Dictionary = {}
	var triangles: Array[Vector3] = []
	for face: Array in faces:
		var mid: Array[Vector3] = []
		for e: int in 3:
			var i: int = face[e]
			var j: int = face[(e + 1) % 3]
			var key: int = mini(i, j) * 10 + maxi(i, j)
			if not middles.has(key):
				middles[key] = (tips[i] + tips[j]) * 0.5 * rng.randf_range(0.8, 1.55)
			mid.append(middles[key])
		var a: Vector3 = tips[face[0]]
		var b: Vector3 = tips[face[1]]
		var c: Vector3 = tips[face[2]]
		triangles.append_array([a, mid[0], mid[2], mid[0], b, mid[1], mid[2], mid[1], c, mid[0], mid[1], mid[2]])
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	for t: int in range(0, triangles.size(), 3):
		var a: Vector3 = triangles[t]
		var b: Vector3 = triangles[t + 1]
		var c: Vector3 = triangles[t + 2]
		# Godot takes clockwise triangles as front facing.
		if (b - a).cross(c - a).dot(a + b + c) > 0.0:
			var swap: Vector3 = b
			b = c
			c = swap
		for v: Vector3 in [a, b, c]:
			tool.add_vertex(v)
	tool.generate_normals()
	return tool.commit()
