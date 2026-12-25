extends SceneTree
## The studio the boda bodas are judged in. Needs a window.
##
##   godot --path . --script res://assets/boda/source/studio.gd -- <out folder> <shot> [shot ...]
##
## shot: variant:state:view[:dusk], state 0 to 4 as BodaMeshes.State; view one of front34, rear34,
## side, left, front, rear, lamp, tail, engine, seat, vest, or "lod1"/"lod2" for the further meshes.

const SIZE := Vector2i(1280, 720)

var _camera := Camera3D.new()
var _sun := DirectionalLight3D.new()
var _environment := Environment.new()
var _sky := ProceduralSkyMaterial.new()
var _stage := Node3D.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var out: String = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	root.size = SIZE
	root.msaa_3d = Viewport.MSAA_4X
	_build()
	var before: int = Time.get_ticks_msec()
	BodaMeshes.warm()
	print("warm: %d ms" % (Time.get_ticks_msec() - before))
	for shot: String in args.slice(1):
		var bits: PackedStringArray = shot.split(":")
		var variant: int = bits[0].to_int()
		var state: int = bits[1].to_int()
		var view: String = bits[2]
		var dusk: bool = bits.size() > 3
		_light(dusk)
		var boda := Node3D.new()
		var look: Dictionary = BodaMeshes.look(variant, state as BodaMeshes.State)
		var level: String = "Mid" if view == "lod1" else ("Far" if view == "lod2" else "Body")
		var names: Array = [level]
		if level == "Body" and look.has("Wheel_F"):
			names.append_array(["Wheel_F", "Wheel_R"])
		for label: String in names:
			var node := MeshInstance3D.new()
			node.mesh = look[label]
			if label.begins_with("Wheel"):
				node.position = look["wheels"][0 if label == "Wheel_F" else 1]
			node.set_instance_shader_parameter(&"lamps", Vector4(2.5, 2.0, 4.0, 4.0) if dusk else Vector4.ZERO)
			boda.add_child(node)
		_stage.add_child(boda)
		var target := Vector3(0.0, 0.60 if state == 2 else 0.85, 0.0)
		var from := Vector3.ZERO
		var up := Vector3.UP
		_camera.fov = 30.0
		# the whole boda fills about seven tenths of the frame
		var far_off: float = 3.0 if state == 2 or state == 3 else 3.9
		match view:
			"front34", "lod1", "lod2": from = Vector3(0.66, 0.22, -0.72) * far_off
			"rear34": from = Vector3(-0.62, 0.28, 0.72) * far_off
			"side": from = Vector3(1.0, 0.04, 0.0) * far_off
			"left": from = Vector3(-1.0, 0.04, 0.0) * far_off
			"front": from = Vector3(0.0, 0.10, -1.0) * far_off
			"rear": from = Vector3(0.0, 0.14, 1.0) * far_off
			"driver":
				target = Vector3(0.0, 1.12, -0.02)
				from = Vector3(0.68, 0.14, -0.72) * 2.5
			"lamp":
				target = Vector3(0.0, 0.92, -0.50)
				from = Vector3(0.55, 0.16, -0.82) * 1.0
			"tail":
				target = Vector3(0.0, 0.58, 0.98)
				from = Vector3(-0.45, 0.20, 0.87) * 1.15
			"engine":
				target = Vector3(0.0, 0.42, 0.02)
				from = Vector3(0.93, 0.20, -0.30) * 1.25
			"seat":
				target = Vector3(0.0, 0.80, 0.45)
				from = Vector3(0.70, 0.55, 0.45) * 1.9
			"top":
				from = Vector3(0.02, 1.0, 0.0) * far_off
			"other34": from = Vector3(-0.66, 0.22, -0.72) * far_off
			"cockpit":
				target = Vector3(0.0, 1.02, -0.27)
				from = Vector3(0.18, 0.62, 0.76) * 0.75
			"tankseat":
				target = Vector3(0.0, 0.82, -0.02)
				from = Vector3(0.86, 0.38, 0.12) * 1.25
			"engine_l":
				target = Vector3(0.0, 0.44, -0.02)
				from = Vector3(-0.93, 0.20, -0.30) * 1.25
			"wheelf":
				target = Vector3(0.0, 0.33, -0.62)
				from = Vector3(-0.90, 0.14, -0.40) * 1.25
			"wheelr":
				target = Vector3(0.0, 0.36, 0.55)
				from = Vector3(-0.95, 0.14, 0.20) * 1.45
			"tyres_low":
				target = Vector3(0.0, 0.16, 0.0)
				from = Vector3(1.0, 0.0, 0.0) * 3.6
			"vest":
				target = Vector3(0.0, 1.22, 0.1)
				from = Vector3(0.55, 0.15, 0.82) * 1.9
		_camera.look_at_from_position(target + from, target, Vector3.FORWARD if view == "top" else up)
		for i: int in 5:
			await process_frame
		await RenderingServer.frame_post_draw
		var name: String = "v%02d_s%d_%s%s.png" % [variant, state, view, "_dusk" if dusk else ""]
		root.get_texture().get_image().save_png(out.path_join(name))
		boda.free()
	quit()


func _build() -> void:
	root.add_child(_stage)
	var world := WorldEnvironment.new()
	var sky := Sky.new()
	sky.sky_material = _sky
	_environment.background_mode = Environment.BG_SKY
	_environment.sky = sky
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_environment.tonemap_white = 4.0
	_environment.ssao_enabled = true
	_environment.ssao_radius = 0.25
	world.environment = _environment
	_stage.add_child(world)
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 20.0
	_sun.shadow_blur = 2.5
	_stage.add_child(_sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(200, 200)
	ground.mesh = plane
	var tar := StandardMaterial3D.new()
	tar.albedo_color = Color(0.36, 0.33, 0.30)
	tar.roughness = 0.92
	ground.material_override = tar
	_stage.add_child(ground)
	_camera.near = 0.05
	_stage.add_child(_camera)
	_camera.make_current()


func _light(dusk: bool) -> void:
	_sun.rotation_degrees = Vector3(-8.0, 148.0, 0.0) if dusk else Vector3(-44.0, 138.0, 0.0)
	_sun.light_color = Color(1.0, 0.55, 0.30) if dusk else Color(1.0, 0.96, 0.90)
	_sun.light_energy = 0.35 if dusk else 0.95
	_sky.sky_top_color = Color(0.05, 0.07, 0.15) if dusk else Color(0.32, 0.52, 0.80)
	_sky.sky_horizon_color = Color(0.40, 0.24, 0.20) if dusk else Color(0.78, 0.82, 0.86)
	_sky.ground_horizon_color = _sky.sky_horizon_color.darkened(0.25)
	_sky.ground_bottom_color = Color(0.06, 0.05, 0.04) if dusk else Color(0.30, 0.25, 0.20)
	_environment.ambient_light_energy = 0.5 if dusk else 1.2
	_environment.glow_enabled = dusk
	_environment.glow_intensity = 0.5
