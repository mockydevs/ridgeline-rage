class_name TrafficDust
extends Node3D
## A little dust behind vehicles on the gravel roads. Looks only, and only for the nearest few.

const CLOUDS: int = 4
const REACH: float = 170.0

var _clouds: Array[GPUParticles3D] = []


func _ready() -> void:
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(0.8, 0.1, 0.3)
	process.direction = Vector3(0.0, 1.0, 0.0)
	process.spread = 60.0
	process.initial_velocity_min = 0.3
	process.initial_velocity_max = 1.4
	process.gravity = Vector3(0.0, 0.1, 0.0)
	process.scale_min = 0.8
	process.scale_max = 1.6
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.35))
	grow.add_point(Vector2(1.0, 1.0))
	var grow_texture := CurveTexture.new()
	grow_texture.curve = grow
	process.scale_curve = grow_texture
	var fade := Gradient.new()
	fade.set_color(0, Color(0.66, 0.42, 0.28, 0.36))
	fade.set_color(1, Color(0.70, 0.52, 0.38, 0.0))
	var fade_texture := GradientTexture1D.new()
	fade_texture.gradient = fade
	process.color_ramp = fade_texture

	var soft := GradientTexture2D.new()
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(0.5, 0.0)
	soft.width = 64
	soft.height = 64
	var edge := Gradient.new()
	edge.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
	edge.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	soft.gradient = edge
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.vertex_color_use_as_albedo = true
	material.albedo_texture = soft
	# Soft where a puff meets the ground, instead of a hard line.
	material.proximity_fade_enabled = true
	material.proximity_fade_distance = 0.8
	var quad := QuadMesh.new()
	quad.size = Vector2(3.4, 3.4)
	quad.material = material
	for i: int in CLOUDS:
		var cloud := GPUParticles3D.new()
		cloud.amount = 36
		cloud.lifetime = 2.4
		cloud.local_coords = false
		cloud.emitting = false
		cloud.process_material = process
		cloud.draw_pass_1 = quad
		cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cloud.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		cloud.visibility_aabb = AABB(Vector3(-40.0, -10.0, -40.0), Vector3(80.0, 30.0, 80.0))
		add_child(cloud)
		_clouds.append(cloud)


func update(vehicles: Array, net: RoadNet, eye: Vector3) -> void:
	var near: Array = []
	for v: TrafficVehicle in vehicles:
		if v.speed < 3.0 or net.lanes[v.route[0]].kind != &"unclassified":
			continue
		var d: float = v.position.distance_to(eye)
		if d < REACH:
			near.append([d, v])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i: int in CLOUDS:
		_clouds[i].emitting = i < near.size()
		if i < near.size():
			var v: TrafficVehicle = near[i][1]
			_clouds[i].global_position = v.position - v.forward() * v.back + Vector3.UP * 0.3
