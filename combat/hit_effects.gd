class_name HitEffects
extends RefCounted
## What a blow is heard and seen to do to the bike that was hit: a thud and a puff of dust off the
## kit. Both belong to that bike and free themselves.

const SOUND: String = "res://assets/audio/hit.wav"
const PUFFS: int = 14
const LIFE: float = 0.55 ## s

static var _puff: QuadMesh
static var _sound: AudioStream
static var _sound_checked: bool = false


static func play(bike: Bike, point: Vector3, impulse: Vector3) -> void:
	var at: Vector3 = bike.global_transform.affine_inverse() * point
	var strength: float = clampf(impulse.length() / 130.0, 0.2, 1.0)
	if not _sound_checked:
		_sound_checked = true
		if ResourceLoader.exists(SOUND):
			_sound = load(SOUND) as AudioStream
	if _sound != null:
		BikeAudio.ensure_buses()
		var thud := AudioStreamPlayer3D.new()
		thud.name = "HitSound"
		thud.stream = _sound
		thud.bus = &"Impacts"
		thud.unit_size = 6.0
		thud.max_distance = 80.0
		thud.volume_db = linear_to_db(0.35 + 0.65 * strength)
		thud.pitch_scale = 1.25 - 0.35 * strength
		thud.position = at
		bike.add_child(thud)
		thud.finished.connect(thud.queue_free)
		thud.play()
	var dust := CPUParticles3D.new()
	dust.name = "HitDust"
	dust.mesh = _mesh()
	dust.amount = maxi(roundi(PUFFS * strength), 4)
	dust.lifetime = LIFE
	dust.one_shot = true
	dust.explosiveness = 0.95
	# Carried along and then left behind: a puff fixed to the ground would be gone at speed.
	dust.local_coords = true
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	dust.emission_sphere_radius = 0.07
	dust.direction = (bike.global_basis.inverse() * impulse).normalized()
	dust.spread = 70.0
	dust.initial_velocity_min = 0.4
	dust.initial_velocity_max = 1.6
	dust.gravity = Vector3(0.0, -0.6, 5.0)
	dust.damping_min = 2.0
	dust.damping_max = 3.0
	dust.scale_amount_min = 0.6
	dust.scale_amount_max = 1.3
	var fade := Gradient.new()
	fade.set_color(0, Color(0.74, 0.66, 0.54, 0.55))
	fade.set_color(1, Color(0.74, 0.66, 0.54, 0.0))
	dust.color_ramp = fade
	dust.position = at
	bike.add_child(dust)
	dust.finished.connect(dust.queue_free)
	dust.emitting = true


static func _mesh() -> QuadMesh:
	if _puff != null:
		return _puff
	var soft := Gradient.new()
	soft.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
	soft.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	var texture := GradientTexture2D.new()
	texture.gradient = soft
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = 32
	texture.height = 32
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.vertex_color_use_as_albedo = true
	material.albedo_texture = texture
	_puff = QuadMesh.new()
	_puff.size = Vector2(0.22, 0.22)
	_puff.material = material
	return _puff
