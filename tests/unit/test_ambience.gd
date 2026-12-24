extends TestCase


func _peak_and_seam_jump(wav: AudioStreamWAV) -> Vector2:
	var data: PackedByteArray = wav.data
	var count: int = data.size() >> 1
	var peak: float = 0.0
	for i: int in count:
		peak = maxf(peak, absf(float(data.decode_s16(i * 2)) / 32767.0))
	var first: float = float(data.decode_s16(0)) / 32767.0
	var last: float = float(data.decode_s16((count - 1) * 2)) / 32767.0
	return Vector2(peak, absf(first - last))


func test_all_procedural_loops_are_audible_clamped_and_seamless() -> void:
	var loops: Dictionary[StringName, AudioStreamWAV] = AmbienceSynth.build_all()
	check(loops.size() == 5, "expected 5 ambience loops")
	for id: StringName in [&"wind", &"birds", &"insects", &"road", &"stream"]:
		var wav: AudioStreamWAV = loops.get(id, null)
		check(wav != null and wav.loop_mode == AudioStreamWAV.LOOP_FORWARD, "%s loop missing" % id)
		if wav != null:
			var stats: Vector2 = _peak_and_seam_jump(wav)
			check_between(stats.x, 0.05, 1.0, "%s peak amplitude" % id)
			check(stats.y < 0.15, "%s seam click too large: %.4f" % [id, stats.y])


func test_mix_follows_speed_altitude_time_road_and_stream() -> void:
	var slow_low: Dictionary = WorldAmbience.compute_mix(2.0, 20.0, 0.5, 900.0, 900.0)
	var fast_high: Dictionary = WorldAmbience.compute_mix(35.0, 600.0, 0.5, 900.0, 900.0)
	check(float(fast_high[&"wind"]) > float(slow_low[&"wind"]) + 0.15, "wind should rise with speed and height")

	var noon: Dictionary = WorldAmbience.compute_mix(10.0, 100.0, 0.5, 900.0, 900.0)
	var night: Dictionary = WorldAmbience.compute_mix(10.0, 100.0, 0.92, 900.0, 900.0)
	var dusk: Dictionary = WorldAmbience.compute_mix(10.0, 100.0, 0.80, 900.0, 900.0)
	check(float(noon[&"birds"]) > float(noon[&"insects"]) + 0.1, "birds should lead by day")
	check(float(night[&"insects"]) > float(night[&"birds"]) + 0.1, "insects should lead by night")
	check(float(dusk[&"insects"]) > float(dusk[&"birds"]), "insects should lead at dusk")

	var near_road: Dictionary = WorldAmbience.compute_mix(5.0, 100.0, 0.5, 30.0, 900.0)
	var far_road: Dictionary = WorldAmbience.compute_mix(5.0, 100.0, 0.5, 500.0, 900.0)
	check(float(near_road[&"road"]) > 0.1 and float(far_road[&"road"]) == 0.0, "road distance falloff")

	var near_stream: Dictionary = WorldAmbience.compute_mix(5.0, 100.0, 0.5, 900.0, 10.0)
	var far_stream: Dictionary = WorldAmbience.compute_mix(5.0, 100.0, 0.5, 900.0, 200.0)
	check(float(near_stream[&"stream"]) > 0.15 and float(far_stream[&"stream"]) == 0.0, "stream distance falloff")

	for mix: Dictionary in [fast_high, noon, night, near_road, near_stream]:
		for k: StringName in mix.keys():
			check(float(mix[k]) <= WorldAmbience.MAX_GAIN, "%s exceeded quiet cap: %.3f" % [k, float(mix[k])])


func test_runtime_cost_stays_under_0_2ms_per_frame() -> void:
	var amb := WorldAmbience.new()
	tree.root.add_child(amb)
	check(amb.stream_count() == 5, "expected 5 audio players")
	var t0: int = Time.get_ticks_usec()
	for i: int in 1000:
		amb.update_ambience(1.0 / 60.0, 18.0 + sin(i * 0.02) * 8.0, 250.0, fmod(i * 0.001, 1.0), 120.0, 45.0)
	var avg_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0 / 1000.0
	print("     ambience avg update: %.4f ms/frame" % avg_ms)
	check(avg_ms < 0.2, "ambience exceeded 0.2 ms/frame budget: %.4f ms" % avg_ms)
	amb.queue_free()
	await physics_steps(1)
