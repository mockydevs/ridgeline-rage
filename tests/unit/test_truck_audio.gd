extends TestCase
## Every lorry sounds like itself, from idle to the limiter.


func _loops(id: StringName) -> PackedStringArray:
	var names: PackedStringArray = []
	for rpm: float in TruckAudio.ANCHORS:
		if rpm <= CarSpec.of(id).redline_rpm:
			names.append_array(["%s_%d_on" % [id, int(rpm)], "%s_%d_off" % [id, int(rpm)]])
	if id in CarSpec.HAULERS:
		names.append(String(id) + "_brake")
	return names


func _data(name: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(TruckAudio.DIR + name + ".wav").slice(44)


func test_every_truck_has_sounds_that_no_other_has() -> void:
	var seen: Dictionary = {}
	for id: StringName in CarSpec.TRUCKS:
		check(TruckAudio.TURBO.has(id), "%s has a turbo" % id)
		check(TruckAudio.horn_stream(id) != null, "%s has a horn" % id)
		for name: String in _loops(id):
			var data: PackedByteArray = _data(name)
			check(ResourceLoader.exists(TruckAudio.DIR + name + ".wav"), "%s is missing" % name)
			check(not seen.has(data), "%s sounds like %s" % [name, seen.get(data)])
			seen[data] = name


func test_the_loops_join_without_a_click_and_do_not_clip() -> void:
	for id: StringName in CarSpec.TRUCKS:
		for name: String in _loops(id):
			var data: PackedByteArray = _data(name)
			@warning_ignore("integer_division")
			var count: int = data.size() / 2
			var widest: int = 0
			var most: int = 0
			for i: int in range(1, count):
				var now: int = data.decode_s16(i * 2)
				widest = maxi(widest, absi(now - data.decode_s16(i * 2 - 2)))
				most = maxi(most, absi(now))
			check(absi(data.decode_s16(0) - data.decode_s16(count * 2 - 2)) <= widest, "%s clicks where it joins" % name)
			check_between(most / 32767.0, 0.2, 0.97, "%s, loudest" % name)


func test_revs_are_heard_at_their_own_pitch() -> void:
	for id: StringName in CarSpec.TRUCKS:
		var top: float = CarSpec.of(id).redline_rpm
		for rpm: float in [600.0, 850.0, 1000.0, 1500.0, 1700.0, top]:
			for pair: Array in TruckAudio.mix_at(rpm, top):
				check(TruckAudio.ANCHORS[pair[0]] <= top, "%s has no loop at %d" % [id, TruckAudio.ANCHORS[pair[0]]])
				if pair[1] > 0.05:
					check_between(rpm / TruckAudio.ANCHORS[pair[0]], 0.7, 1.45, "%s at %d is bent" % [id, rpm])


func test_turbo_gears_brakes_and_horn_are_heard_in_a_drive() -> void:
	for id: StringName in [&"beba_240", &"kifaru_540"]:
		var rig := CarRig.new(tree, id)
		var audio := TruckAudio.new()
		tree.root.add_child(audio)
		audio.setup(rig.car)
		await rig.seconds(1.0)
		check(audio.voice_gain(StringName("%s_600_off" % id)) > 0.4, "%s idles" % id)
		check(audio.voice_gain(&"turbo") < 0.02, "no whistle when idling")
		rig.input.throttle = 1.0
		await rig.seconds(9.0)
		check(audio.boost > 0.3, "%s has boost: %.2f" % [id, audio.boost])
		check(int(audio.shots.get(&"air_shift", 0)) >= 1, "%s changes gear" % id)
		check(audio.voice_gain(&"engine_parallel_twin_1400_on") == 0.0, "no motorbike in a lorry")
		rig.input.throttle = 0.0
		rig.input.brake = 1.0
		await rig.seconds(1.0)
		rig.input.brake = 0.0
		await rig.seconds(0.3)
		check(int(audio.shots.get(&"air_brake", 0)) >= 1, "%s lets the air out of its brakes" % id)
		audio.horn = true
		await rig.seconds(0.3)
		check(audio.voice_gain(&"horn") > 0.4, "%s has a horn" % id)
		audio.inside = 1.0
		check(audio._bus(StringName("%s_600_on" % id)) == TruckAudio.CAB, "the engine is muffled in the cab")
		audio.queue_free()
		rig.close()
	for i: int in 12:
		OS.delay_msec(15)
		await tree.process_frame
