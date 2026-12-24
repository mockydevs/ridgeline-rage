class_name Splash
extends GPUParticles3D
## Water thrown up: once with `burst`, or all the time at `flow` 0 to 1 (a bow, a swimmer).

static var _drop: Mesh
static var _fades: GradientTexture1D

var flow: float = 0.0


func _init(count: int = 60, size: float = 0.05, high: float = 3.0, way_out: Vector3 = Vector3.UP) -> void:
	if _drop == null:
		var look := StandardMaterial3D.new()
		look.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
		look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		look.vertex_color_use_as_albedo = true
		# Light goes through drops: lit from one side alone they look blue.
		look.emission_enabled = true
		look.emission = Color(0.42, 0.45, 0.45)
		look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		look.billboard_keep_scale = true # or every drop is a metre wide
		var spot := GradientTexture2D.new()
		spot.gradient = Gradient.new()
		spot.gradient.set_color(0, Color(1.0, 1.0, 1.0, 0.85))
		spot.gradient.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
		spot.fill = GradientTexture2D.FILL_RADIAL
		spot.fill_from = Vector2(0.5, 0.5)
		spot.fill_to = Vector2(0.5, 0.0)
		look.albedo_texture = spot
		var quad := QuadMesh.new()
		quad.material = look
		_drop = quad
		_fades = GradientTexture1D.new()
		_fades.gradient = Gradient.new()
		_fades.gradient.set_color(0, Color(0.92, 0.96, 0.95, 0.75))
		_fades.gradient.set_color(1, Color(0.85, 0.90, 0.90, 0.0))
	draw_pass_1 = _drop
	amount = count
	lifetime = 0.9
	emitting = false
	local_coords = false
	visibility_aabb = AABB(Vector3(-6.0, -2.0, -6.0), Vector3(12.0, 8.0, 12.0))
	var way := ParticleProcessMaterial.new()
	way.direction = way_out
	way.spread = 38.0
	way.initial_velocity_min = high * 0.35
	way.initial_velocity_max = high
	way.gravity = Vector3(0.0, -9.8, 0.0)
	way.scale_min = size
	way.scale_max = size * 3.5
	way.color_ramp = _fades
	way.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	way.emission_sphere_radius = 0.35
	process_material = way


## One splash at a place, gone by itself.
static func burst(parent: Node, at: Vector3, big: float = 1.0, fine: float = 1.0) -> void: ## fine: smaller drops, and more
	var splash := Splash.new(int(90 * big * fine), 0.06 * big / fine, 4.5 * sqrt(big))
	splash.one_shot = true
	splash.explosiveness = 0.92
	parent.add_child(splash)
	splash.global_position = at
	splash.emitting = true
	splash.finished.connect(splash.queue_free)


func _process(_delta: float) -> void:
	if one_shot:
		return
	emitting = flow > 0.03
	amount_ratio = clampf(flow, 0.05, 1.0)
