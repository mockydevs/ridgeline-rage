extends TestCase
## The rendered loops, checked by analysis because nothing here can listen, and the sound's
## behaviour on a bike whose wheels and drivetrain the test sets directly.

const DIR: String = "res://assets/audio/"
const RATE: float = 32000.0
## Crank turns per engine cycle.
const REVS: Dictionary = {&"single": 2, &"small_single": 2, &"parallel_twin": 2, &"v_twin": 2,
		&"two_stroke": 1}
const DT: float = 1.0 / 60.0


func _samples(file: String) -> PackedFloat32Array:
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(DIR + file)
	var out := PackedFloat32Array()
	@warning_ignore("integer_division")
	out.resize(maxi(bytes.size() - 44, 0) / 2)
	for i: int in out.size():
		out[i] = bytes.decode_s16(44 + i * 2) / 32768.0
	return out


## Power of one DFT bin (Goertzel).
func _power(x: PackedFloat32Array, bin: int) -> float:
	var k: float = 2.0 * cos(TAU * bin / x.size())
	var s1: float = 0.0
	var s2: float = 0.0
	for v: float in x:
		var s: float = v + k * s1 - s2
		s2 = s1
		s1 = s
	return s1 * s1 + s2 * s2 - k * s1 * s2


func _engine_files() -> PackedStringArray:
	var files: PackedStringArray = []
	for kind: StringName in EngineSynth.KINDS:
		for anchor: int in EngineSynth.ANCHORS.size():
			for on: bool in [true, false]:
				files.append(EngineSynth.file_name(kind, anchor, on))
	return files


func _all_files() -> PackedStringArray:
	var files: PackedStringArray = []
	for file: String in DirAccess.get_files_at(DIR):
		if file.ends_with(".wav"):
			files.append(file)
	return files


func _is_loop(file: String) -> bool:
	return file.begins_with("club_") or file == "beast_thrash.wav" or file.begins_with("engine_") or file.begins_with("tyre_") or file.begins_with("electric_") \
			or file.begins_with("amb_") \
			or (file.begins_with("car_") and file != "car_start.wav") \
			or file in ["wind.wav", "chain.wav"]


func test_sound_files_exist_and_stay_small() -> void:
	var total: int = 0
	var cars: int = 0 # the cars have a budget of their own
	for file: String in _all_files():
		var size: int = FileAccess.get_file_as_bytes(DIR + file).size()
		if file.begins_with("car_"):
			cars += size
		else:
			total += size
	for file: String in _engine_files():
		check(FileAccess.file_exists(DIR + file), "missing " + file)
	check(total > 1000000 and total < 12 * 1024 * 1024, "audio is %d bytes" % total)
	check(cars > 500000 and cars < 2560 * 1024, "car audio is %d bytes" % cars)


func test_no_file_clips_or_clicks() -> void:
	for file: String in _all_files():
		var x: PackedFloat32Array = _samples(file)
		var peak: float = 0.0
		var mean: float = 0.0
		var steps := PackedFloat32Array()
		steps.resize(x.size() - 1)
		for i: int in x.size():
			peak = maxf(peak, absf(x[i]))
			mean += x[i]
			if i > 0:
				steps[i - 1] = absf(x[i] - x[i - 1])
		check(peak <= 0.93, "%s peaks at %.3f" % [file, peak])
		check(peak >= 0.1, "%s is nearly silent" % file)
		check(absf(mean / x.size()) < 0.01, "%s has a DC offset" % file)
		if _is_loop(file):
			# The jump back to the start must be no bigger than steps that occur inside the loop.
			steps.sort()
			var jump: float = absf(x[0] - x[x.size() - 1])
			check(jump <= steps[int(steps.size() * 0.995)] + 0.002, "%s jumps %.3f at the loop point" % [file, jump])
		else:
			check(absf(x[0]) < 0.02 and absf(x[x.size() - 1]) < 0.02, "%s does not start and end silent" % file)


## The loop's energy must sit on harmonics of its own engine cycle: a wrong firing rate, or a
## two-stroke rendered as a four-stroke, puts it between them.
func test_engines_fire_at_the_right_rate() -> void:
	for kind: StringName in EngineSynth.KINDS:
		for anchor: int in EngineSynth.ANCHORS.size():
			var x: PackedFloat32Array = _samples(EngineSynth.file_name(kind, anchor, true))
			var cycle_hz: float = EngineSynth.ANCHORS[anchor] / 60.0 / REVS[kind]
			var cycles: int = roundi(cycle_hz * x.size() / RATE)
			check_near(cycles * RATE / x.size(), cycle_hz, cycle_hz * 0.005,
					"%s %d does not hold whole cycles" % [kind, anchor])
			var on: float = 0.0
			var between: float = 0.0
			for h: int in range(1, 13):
				on += _power(x, h * cycles)
				@warning_ignore("integer_division")
				between += _power(x, h * cycles + cycles / 2)
			check(on > 4.0 * between, "%s at %d: harmonics %.1f, between %.1f" %
					[kind, int(EngineSynth.ANCHORS[anchor]), on, between])


## Pipes firing 270 and 450 degrees apart cancel the fourth harmonic of the cycle; a twin that
## fired evenly, or a single, would not.
func test_parallel_twin_has_its_uneven_firing_order() -> void:
	for anchor: int in [1, 2, 3]:
		var shares: Array[float] = []
		for kind: StringName in [&"parallel_twin", &"single"]:
			var x: PackedFloat32Array = _samples(EngineSynth.file_name(kind, anchor, true))
			var cycles: int = roundi(EngineSynth.ANCHORS[anchor] / 120.0 * x.size() / RATE)
			shares.append(_power(x, 4 * cycles) / (_power(x, 3 * cycles) + _power(x, 5 * cycles)))
		check(shares[0] < 0.25, "twin fourth harmonic share %.2f at anchor %d" % [shares[0], anchor])
		check(shares[0] < shares[1] * 0.5, "twin %.2f is not unlike the single %.2f" % shares)


## A thumping engine is spiky; a buzzing tone is not. Neighbouring loops match in loudness.
func test_loops_have_punch_and_matching_loudness() -> void:
	for kind: StringName in EngineSynth.KINDS:
		for on: bool in [true, false]:
			var previous: float = NAN
			for anchor: int in EngineSynth.ANCHORS.size():
				var x: PackedFloat32Array = _samples(EngineSynth.file_name(kind, anchor, on))
				var peak: float = 0.0
				for v: float in x:
					peak = maxf(peak, absf(v))
				var level: float = linear_to_db(EngineSynth.rms(x))
				var crest: float = linear_to_db(peak) - level
				check(crest > 6.0 and crest < 24.0, "%s %d crest %.1f dB" % [kind, anchor, crest])
				if anchor == 0 and kind == &"single":
					check(crest > 10.0, "idling single crest only %.1f dB" % crest)
				if not is_nan(previous):
					check_near(level, previous, 1.5, "%s %d loudness step" % [kind, anchor])
				previous = level


func test_rpm_mix_covers_the_range_with_constant_power() -> void:
	var last_position: float = 0.0
	for step: int in 400:
		var rpm: float = 900.0 + step * 30.0
		var mix: Array = BikeAudio.rpm_mix(rpm)
		var index: int = mix[0]
		var low: float = mix[1]
		var high: float = mix[2]
		check_near(low * low + high * high, 1.0, 0.001, "power at %d" % int(rpm))
		check(index >= 0 and index + 1 < EngineSynth.ANCHORS.size(), "index %d" % index)
		# Weighted position among the loops only ever rises with rpm, without jumps.
		var position: float = index + high * high
		check(position >= last_position - 0.001 and position - last_position < 0.2,
				"mix jumps at %d rpm: %.2f to %.2f" % [int(rpm), last_position, position])
		last_position = position
	for anchor: int in EngineSynth.ANCHORS.size():
		var mix: Array = BikeAudio.rpm_mix(EngineSynth.ANCHORS[anchor])
		var full: int = mix[0] + (0 if float(mix[1]) > 0.999 else 1)
		check(full == anchor, "loop %d does not play alone at its own speed" % anchor)


func test_each_bike_gets_the_right_engine() -> void:
	var expected: Dictionary = {&"savanna_450": &"single", &"ndama_125": &"small_single",
			&"tumaini_150": &"small_single", &"kongoni_240": &"single", &"nyuki_300": &"two_stroke",
			&"tsavo_1000": &"parallel_twin", &"umeme_ex": &"electric"}
	for id: StringName in expected:
		var model: BikeModel = BikeCatalog.bike(id)
		check(BikeAudio.engine_kind(model.spec, model.look) == expected[id], "%s engine" % id)


func _rig(id: StringName = &"savanna_450") -> Dictionary:
	var model: BikeModel = BikeCatalog.bike(id)
	var bike := Bike.new()
	bike.setup(model.spec)
	bike.freeze = true
	tree.root.add_child(bike)
	var audio := BikeAudio.new()
	bike.add_child(audio)
	audio.setup(bike, model.look)
	audio.set_process(false)
	return {"bike": bike, "audio": audio}


func _run(audio: BikeAudio, seconds: float) -> void:
	for i: int in int(seconds / DT):
		audio.update(DT)


## Summed power of the single's engine voices.
func _engine_power(audio: BikeAudio, on: bool) -> float:
	var sum: float = 0.0
	for anchor: int in EngineSynth.ANCHORS.size():
		var name := StringName(EngineSynth.file_name(audio.kind, anchor, on).get_basename())
		sum += pow(audio.voice_gain(name), 2.0)
	return sum


func test_engine_follows_rpm_and_throttle_with_a_short_lag() -> void:
	var rig: Dictionary = _rig()
	var bike: Bike = rig["bike"]
	var audio: BikeAudio = rig["audio"]
	bike.drivetrain.rpm = 1700.0
	_run(audio, 0.5)
	check(_engine_power(audio, false) > 0.3 and _engine_power(audio, true) < 0.01, "idle is the off-throttle loop")
	bike.drivetrain.rpm = 6500.0
	bike.throttle = 1.0
	audio.update(DT)
	check(audio.rpm > 2000.0 and audio.rpm < 6000.0, "rpm jumps or does not move: %d" % int(audio.rpm))
	_run(audio, 0.5)
	check_near(audio.rpm, 6500.0, 20.0, "rpm settles")
	check(_engine_power(audio, true) > 0.7 and _engine_power(audio, false) < 0.01, "full throttle is the on loop")
	check_near(audio.voice_pitch(&"engine_single_6500_on"), 1.0, 0.01, "pitch at its own speed")
	bike.drivetrain.rpm = 7150.0
	_run(audio, 0.5)
	check_near(audio.voice_pitch(&"engine_single_6500_on"), 1.1, 0.01, "pitch follows rpm")
	bike.queue_free()


func test_gear_change_cuts_the_engine_briefly() -> void:
	var rig: Dictionary = _rig()
	var bike: Bike = rig["bike"]
	var audio: BikeAudio = rig["audio"]
	bike.drivetrain.rpm = 6500.0
	bike.throttle = 1.0
	_run(audio, 0.5)
	var full: float = _engine_power(audio, true)
	bike.drivetrain.gear = 2
	_run(audio, 0.05)
	check(_engine_power(audio, true) < full * 0.3, "no cut on the shift")
	_run(audio, 0.4)
	check_near(_engine_power(audio, true), full, full * 0.05, "power comes back")
	bike.queue_free()


func test_limiter_stutters_only_at_the_top_on_throttle() -> void:
	var rig: Dictionary = _rig()
	var bike: Bike = rig["bike"]
	var audio: BikeAudio = rig["audio"]
	bike.throttle = 1.0
	for rpm: float in [6500.0, bike.spec.redline_rpm]:
		bike.drivetrain.rpm = rpm
		_run(audio, 0.4)
		var changes: int = 0
		var was: float = audio.engine_level()
		for i: int in 60:
			audio.update(DT)
			if absf(audio.engine_level() - was) > 0.2:
				changes += 1
			was = audio.engine_level()
		if rpm < 7000.0:
			check(changes == 0, "stutters at mid revs")
		else:
			check(changes >= 20, "limiter only changed %d times in a second" % changes)
	bike.queue_free()


func test_pops_on_a_closed_throttle_at_high_revs_only() -> void:
	var rig: Dictionary = _rig()
	var bike: Bike = rig["bike"]
	var audio: BikeAudio = rig["audio"]
	bike.drivetrain.rpm = 2000.0
	_run(audio, 2.0)
	check(audio.shot_count(&"pop") == 0, "pops at idle")
	bike.drivetrain.rpm = 8000.0
	_run(audio, 3.0)
	check(audio.shot_count(&"pop") >= 3, "no pops on overrun")
	var popped: int = audio.shot_count(&"pop")
	bike.throttle = 1.0
	_run(audio, 0.3)
	popped = audio.shot_count(&"pop")
	_run(audio, 2.0)
	check(audio.shot_count(&"pop") == popped, "pops under power")
	bike.queue_free()


func _ride(bike: Bike, surface: StringName, speed: float, slip_speed: float) -> void:
	bike.linear_velocity = Vector3(0.0, 0.0, -speed)
	for wheel: WheelProbe in [bike.front_wheel, bike.rear_wheel]:
		wheel.contact = true
		wheel.surface_id = surface
		wheel.compression = 0.08
		wheel.spin = speed / wheel.radius
	bike.rear_wheel.spin += slip_speed / bike.rear_wheel.radius


func test_tyres_sound_by_surface_and_slip() -> void:
	var rig: Dictionary = _rig()
	var bike: Bike = rig["bike"]
	var audio: BikeAudio = rig["audio"]
	_ride(bike, &"gravel", 12.0, 0.0)
	_run(audio, 0.5)
	var rolling: float = audio.voice_gain(&"tyre_gravel")
	check(rolling > 0.2, "gravel is not heard")
	check(audio.voice_gain(&"tyre_mud") == 0.0 and audio.voice_gain(&"tyre_skid") == 0.0, "other ground is heard")
	_ride(bike, &"gravel", 12.0, 8.0)
	_run(audio, 0.5)
	check(audio.voice_gain(&"tyre_gravel") > rolling * 1.5, "wheelspin does not add gravel")
	_ride(bike, &"mud", 12.0, 0.0)
	_run(audio, 0.5)
	check(audio.voice_gain(&"tyre_mud") > 0.2 and audio.voice_gain(&"tyre_gravel") == 0.0, "mud")
	_ride(bike, &"dry_rock", 12.0, 8.0)
	_run(audio, 0.5)
	check(audio.voice_gain(&"tyre_skid") > 0.3, "no skid on rock")
	_ride(bike, &"gravel", 0.0, 0.0)
	_run(audio, 0.8)
	check(audio.voice_gain(&"tyre_gravel") == 0.0 and audio.voice_gain(&"wind") == 0.0, "noise at a standstill")
	bike.queue_free()


func test_wind_grows_with_speed_and_chain_with_rough_ground() -> void:
	var rig: Dictionary = _rig()
	var bike: Bike = rig["bike"]
	var audio: BikeAudio = rig["audio"]
	_ride(bike, &"hardpack", 12.0, 0.0)
	_run(audio, 0.5)
	var slow_wind: float = audio.voice_gain(&"wind")
	check(audio.voice_gain(&"chain") == 0.0, "chain rattles on smooth ground")
	_ride(bike, &"hardpack", 30.0, 0.0)
	_run(audio, 0.5)
	check(audio.voice_gain(&"wind") > slow_wind * 2.0, "wind")
	for i: int in 60:
		bike.rear_wheel.compression_velocity = 1.5 if i % 4 < 2 else -1.5
		audio.update(DT)
	check(audio.voice_gain(&"chain") > 0.2, "no chain rattle on rough ground")
	bike.queue_free()


func test_landing_bottoming_and_crash_are_heard_once() -> void:
	var rig: Dictionary = _rig()
	var bike: Bike = rig["bike"]
	var audio: BikeAudio = rig["audio"]
	_ride(bike, &"hardpack", 10.0, 0.0)
	_run(audio, 0.3)
	bike.front_wheel.contact = false
	bike.rear_wheel.contact = false
	bike.front_wheel.compression = 0.0
	bike.rear_wheel.compression = 0.0
	_run(audio, 0.8)
	check(audio.shot_count(&"thump") == 0, "thump before touching down")
	_ride(bike, &"hardpack", 10.0, 0.0)
	bike.rear_wheel.compression = bike.rear_wheel.travel
	bike.rear_wheel.compression_velocity = 3.0
	audio.update(DT)
	check(audio.shot_count(&"thump") == 1, "no landing thump")
	check(audio.shot_count(&"clunk") == 1, "no bottoming clunk")
	bike.rear_wheel.compression = 0.08
	bike.rear_wheel.compression_velocity = 0.0
	bike.is_crashed = true
	_run(audio, 1.0)
	check(audio.shot_count(&"crash") == 1, "crash heard %d times" % audio.shot_count(&"crash"))
	bike.queue_free()


func test_buses_and_detail_levels() -> void:
	var rig: Dictionary = _rig()
	var bike: Bike = rig["bike"]
	var audio: BikeAudio = rig["audio"]
	for bus: StringName in [&"Engine", &"Ground", &"Impacts", &"Wind"]:
		check(AudioServer.get_bus_index(bus) >= 0, "no bus " + bus)
	audio.set_detail(BikeAudio.Detail.LOW)
	bike.drivetrain.rpm = 5000.0
	bike.throttle = 0.5
	_ride(bike, &"gravel", 20.0, 6.0)
	_run(audio, 0.5)
	check(_engine_power(audio, true) > 0.1, "distant engine is silent")
	check(audio.voice_gain(&"tyre_gravel") == 0.0 and audio.voice_gain(&"wind") == 0.0, "distant tyres or wind")
	var playing: int = 0
	for child: Node in audio.get_children():
		if (child as AudioStreamPlayer3D).playing:
			playing += 1
	check(playing <= 2, "%d voices for a distant rider" % playing)
	audio.set_detail(BikeAudio.Detail.OFF)
	_run(audio, 0.2)
	for child: Node in audio.get_children():
		check(not (child as AudioStreamPlayer3D).playing, "plays when off")
	bike.queue_free()


## The throttle of a remote rider arrives in BikeState and nowhere else.
func test_remote_rider_is_heard_on_their_throttle() -> void:
	var rig: Dictionary = _rig()
	var bike: Bike = rig["bike"]
	var audio: BikeAudio = rig["audio"]
	var state := BikeState.new()
	state.rpm = 6500.0
	for sent: float in [1.0, 0.0]:
		state.throttle = sent
		bike.apply_state(BikeStateCodec.decode(BikeStateCodec.encode(state)))
		_run(audio, 0.5)
		check(_engine_power(audio, true) > 0.7 if sent > 0.5 else _engine_power(audio, true) < 0.01,
				"throttle %.0f not heard" % sent)
		check(is_equal_approx(bike.get_state().throttle, sent), "state does not carry it on")
	bike.queue_free()


func test_electric_whine_follows_wheel_speed() -> void:
	var rig: Dictionary = _rig(&"umeme_ex")
	var bike: Bike = rig["bike"]
	var audio: BikeAudio = rig["audio"]
	_run(audio, 0.5)
	check(audio.voice_gain(&"electric_motor") == 0.0, "whines at a standstill")
	_ride(bike, &"hardpack", 8.0, 0.0)
	_run(audio, 0.5)
	var slow: float = audio.voice_pitch(&"electric_motor")
	_ride(bike, &"hardpack", 24.0, 0.0)
	_run(audio, 0.5)
	check(audio.voice_gain(&"electric_motor") > 0.1, "silent when moving")
	check_near(audio.voice_pitch(&"electric_motor") / slow, 3.0, 0.1, "pitch follows the wheel")
	bike.queue_free()


func test_twelve_bikes_leave_nothing_behind() -> void:
	await _twelve() # loads the streams and catalogues once
	await _let_audio_settle()
	var objects: float = Performance.get_monitor(Performance.OBJECT_COUNT)
	var nodes: float = Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	var dead: Array[WeakRef] = []
	for round_index: int in 3:
		dead.append_array(await _twelve())
	check(Performance.get_monitor(Performance.OBJECT_NODE_COUNT) == nodes, "nodes left behind")
	for ref: WeakRef in dead:
		check(ref.get_ref() == null, "a bike's audio or player outlived it")
	# The weak references are objects themselves. One left per bike would add 60.
	dead.clear()
	await _let_audio_settle()
	var after: float = Performance.get_monitor(Performance.OBJECT_COUNT)
	check(after <= objects + 3.0, "objects climbed from %d to %d" % [int(objects), int(after)])


func _twelve() -> Array[WeakRef]:
	var bikes: Array[Bike] = []
	var refs: Array[WeakRef] = []
	for model: BikeModel in BikeCatalog.bikes():
		var rig: Dictionary = _rig(model.id)
		var bike: Bike = rig["bike"]
		_ride(bike, &"gravel", 15.0, 4.0)
		_run(rig["audio"], 0.2)
		bikes.append(bike)
		refs.append(weakref(rig["audio"]))
		for child: Node in (rig["audio"] as BikeAudio).get_children():
			refs.append(weakref(child))
	check(bikes.size() == 12, "%d bikes" % bikes.size())
	for bike: Bike in bikes:
		bike.queue_free()
	await physics_steps(2)
	await _let_audio_settle()
	return refs


func test_rpm_mix_handles_nan_and_car_audio_safe_when_freed() -> void:
	var mix: Array = BikeAudio.rpm_mix(NAN)
	check(mix[0] == 0 and is_finite(float(mix[1])) and is_finite(float(mix[2])), "rpm_mix NaN safe: %s" % [mix])
	var car_audio := CarAudio.new()
	car_audio.crash(0.5)
	car_audio.update(0.016)
	car_audio.free()


## The audio thread releases stopped playbacks in its own time, which the fixed game step outruns.
## Without this they, and their streams, are still held when the run ends.
func _let_audio_settle() -> void:
	for i: int in 12:
		OS.delay_msec(15)
		await tree.process_frame
