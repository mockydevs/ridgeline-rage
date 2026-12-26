extends TestCase


func test_power_lines_connect_nearby_poles_only() -> void:
	var detail := RoadsideDetail.new()
	var poles := PackedVector3Array([
		Vector3(0.0, 8.0, 0.0),
		Vector3(30.0, 8.0, 0.0),
		Vector3(60.0, 8.2, 0.0),
		Vector3(400.0, 8.0, 0.0), # too far: must be skipped
	])
	var wires: MeshInstance3D = detail.build_power_lines(poles, 50.0, 0.04, 3, 6)
	check(wires != null and wires.mesh != null, "power lines mesh built")
	check(wires.mesh.get_surface_count() == 1, "merged into one surface draw call")
	check(detail.build_power_lines(PackedVector3Array([Vector3.ZERO])) == null, "single pole skipped")
	detail.free()


func test_roadside_props_and_contact_ao_batching() -> void:
	var detail := RoadsideDetail.new()
	var items: Array[Dictionary] = []
	for i: int in RoadsideDetail.KINDS.size():
		items.append({
			&"kind": RoadsideDetail.KINDS[i],
			&"transform": Transform3D(Basis.IDENTITY, Vector3(float(i) * 4.0, 0.0, 0.0)),
		})
	items.append({&"kind": &"unknown_prop", &"transform": Transform3D.IDENTITY})
	var built: Dictionary = detail.build_props(items, true)
	check(built.size() == RoadsideDetail.KINDS.size() + 1, "all 9 props plus contact AO batch built")
	check(built.has(&"chai_tin") and built.has(&"roadbook_sign") and built.has(&"contact_ao"),
			"story props and contact AO included")
	detail.free()


func test_surface_weather_clamps_and_updates() -> void:
	SurfaceWeather.clear_registered()
	var mat: ShaderMaterial = SurfaceWeather.make_material(Color(0.3, 0.3, 0.3))
	SurfaceWeather.set_rain(2.5)
	SurfaceWeather.set_dust(-0.5)
	check_near(SurfaceWeather.current_rain(), 1.0, 0.001, "rain clamped to 1")
	check_near(SurfaceWeather.current_dust(), 0.0, 0.001, "dust clamped to 0")
	check_near(float(mat.get_shader_parameter(&"rain")), 1.0, 0.001, "registered material updated")
	SurfaceWeather.set_rain(0.0)
	SurfaceWeather.set_dust(0.22)
	SurfaceWeather.clear_registered()


func test_weather_audio_synthesizes_cached_loops() -> void:
	for profile: StringName in [&"drizzle", &"mabati", &"lake"]:
		var wav: AudioStreamWAV = WeatherAudio.stream_for(profile)
		check(wav != null and not wav.data.is_empty(), "%s loop generated" % profile)
		check(wav.loop_mode == AudioStreamWAV.LOOP_FORWARD, "%s loops forward" % profile)
		check(wav == WeatherAudio.stream_for(profile), "%s stream cached" % profile)


func test_weather_cycle_blends_rain_dust_and_transitions() -> void:
	SurfaceWeather.clear_registered()
	var mat: ShaderMaterial = SurfaceWeather.make_material(Color(0.3, 0.3, 0.3))
	var wc := WeatherCycle.new(&"tea", 7)
	wc.auto_advance = false
	wc.force_state(WeatherCycle.State.SHOWER, 40.0)
	for i: int in 15:
		wc.step(2.0)
	check(wc.rain > 0.7, "rain ramps up during shower: %.2f" % wc.rain)
	check(wc.dust < 0.08, "dust settles in rain: %.2f" % wc.dust)
	check_near(float(mat.get_shader_parameter(&"rain")), wc.rain, 0.02, "material synced with WeatherCycle")
	for i: int in 10:
		wc.step(2.0)
	check(wc.state == WeatherCycle.State.CLEARING, "advances naturally from shower to clearing")
	wc.free()
	SurfaceWeather.set_rain(0.0)
	SurfaceWeather.set_dust(0.22)
	SurfaceWeather.clear_registered()


func test_every_prop_keeps_its_colours_and_faces_outward() -> void:
	for kind: StringName in RoadsideDetail.KINDS:
		var arrays: Array = RoadsideDetail.mesh_for(kind).surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var corners: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var colours: Dictionary = {}
		if arrays[Mesh.ARRAY_COLOR] != null:
			for colour: Color in arrays[Mesh.ARRAY_COLOR] as PackedColorArray:
				colours[colour] = true
		check(colours.size() >= 2 and not colours.has(Color.BLACK), "%s has %d colours" % [kind, colours.size()])
		var wrong: int = 0
		for i: int in range(0, corners.size(), 3):
			var a: Vector3 = points[corners[i]]
			var face: Vector3 = (points[corners[i + 2]] - a).cross(points[corners[i + 1]] - a)
			if face.length() > 1e-9 and face.dot(normals[corners[i]]) < 0.0:
				wrong += 1
		check(wrong == 0, "%s: %d faces look inward" % [kind, wrong])
