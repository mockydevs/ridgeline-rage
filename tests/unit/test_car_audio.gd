extends TestCase
## The cars' loops, checked by analysis because nothing here can listen, and what a car is heard to
## do with its wheels, pedals and gearbox set directly, and in two bends driven for real.

const DIR: String = "res://assets/audio/"
const DT: float = 1.0 / 60.0


func _samples(file: String) -> PackedFloat32Array:
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(DIR + file)
	var out := PackedFloat32Array()
	@warning_ignore("integer_division")
	out.resize(maxi(bytes.size() - 44, 0) / 2)
	for i: int in out.size():
		out[i] = bytes.decode_s16(44 + i * 2) / 32768.0
	return out


func _power(x: PackedFloat32Array, bin: int) -> float:
	var k: float = 2.0 * cos(TAU * bin / x.size())
	var s1: float = 0.0
	var s2: float = 0.0
	for v: float in x:
		var s: float = v + k * s1 - s2
		s2 = s1
		s1 = s
	return s1 * s1 + s2 * s2 - k * s1 * s2


## Share of the loudness around hz. The filter is made for the synthesiser's rate, twice the files'.
func _band(x: PackedFloat32Array, hz: float) -> float:
	return EngineSynth.rms(EngineSynth.biquad(x, EngineSynth.band_pass(hz * 2.0, 1.2))) / EngineSynth.rms(x)


func test_engine_loops_fire_twice_a_turn_and_that_leads() -> void:
	for kind: StringName in CarSynth.ANCHORS:
		for anchor: int in CarSynth.ANCHORS[kind].size():
			var rpm: float = CarSynth.ANCHORS[kind][anchor]
			for on: bool in [true, false]:
				var file: String = CarSynth.file_name(kind, anchor, on)
				var x: PackedFloat32Array = _samples(file)
				check(x.size() > 16000, file + " is missing or short")
				if x.is_empty():
					continue
				# Two turns to a cycle, and a whole number of cycles in the loop.
				var cycles: int = roundi(rpm / 120.0 * x.size() / CarSynth.RATE)
				var firing: int = cycles * 4
				check_near(float(firing) * CarSynth.RATE / x.size(), rpm / 30.0, rpm / 30.0 * 0.02,
						file + " firing frequency")
				var lead: float = _power(x, firing)
				var other: float = 0.0
				for h: int in range(1, 41):
					if h != 4:
						other = maxf(other, _power(x, h * cycles))
				for beside: int in [-3, -2, -1, 1, 2, 3]:
					other = maxf(other, _power(x, firing + beside))
				check(lead > other * 1.2, "%s: firing %.0f, something else %.0f" % [file, lead, other])


func test_engine_loops_hold_one_level_and_leave_headroom() -> void:
	for kind: StringName in CarSynth.ANCHORS:
		for on: bool in [true, false]:
			var previous: float = NAN
			for anchor: int in CarSynth.ANCHORS[kind].size():
				var x: PackedFloat32Array = _samples(CarSynth.file_name(kind, anchor, on))
				var peak: float = 0.0
				for v: float in x:
					peak = maxf(peak, absf(v))
				var level: float = linear_to_db(EngineSynth.rms(x))
				check(linear_to_db(peak) < -1.0, "%s %d peaks at %.2f dB" % [kind, anchor, linear_to_db(peak)])
				if not is_nan(previous):
					check_near(level, previous, 1.0, "%s %d loudness step" % [kind, anchor])
				previous = level


## The knock of a diesel is in the kilohertz; an idling petrol engine has far less there.
func test_the_diesel_knocks() -> void:
	var diesel: float = _band(_samples("car_diesel_750_on.wav"), 2000.0)
	var petrol: float = _band(_samples("car_petrol_800_on.wav"), 2000.0)
	check(diesel > petrol * 1.8, "diesel %.3f, petrol %.3f" % [diesel, petrol])


func test_rpm_mix_covers_both_engines_with_constant_power() -> void:
	for kind: StringName in CarSynth.ANCHORS:
		var anchors: Array = CarSynth.ANCHORS[kind]
		var last: float = 0.0
		for step: int in 300:
			var rpm: float = 700.0 + step * 20.0
			var mix: Array = CarAudio.rpm_mix(kind, rpm)
			var high: float = mix[2]
			check_near(pow(mix[1], 2.0) + high * high, 1.0, 0.001, "power at %d" % int(rpm))
			var position: float = int(mix[0]) + high * high
			check(position >= last - 0.001 and position - last < 0.25, "%s jumps at %d" % [kind, int(rpm)])
			last = position
		for anchor: int in anchors.size():
			var mix: Array = CarAudio.rpm_mix(kind, anchors[anchor])
			check(int(mix[0]) + (0 if float(mix[1]) > 0.999 else 1) == anchor, "%s loop %d not alone" % [kind, anchor])


func _rig(id: StringName = &"saloon") -> Dictionary:
	var car := Car.new()
	car.setup(CarSpec.of(id))
	car.freeze = true
	tree.root.add_child(car)
	var audio := CarAudio.new()
	car.add_child(audio)
	audio.setup(car)
	audio.set_process(false)
	return {"car": car, "audio": audio}


func _run(audio: CarAudio, seconds: float) -> void:
	for i: int in int(seconds / DT):
		audio.update(DT)


func _close(rig: Dictionary) -> void:
	(rig["car"] as Car).free()
	for i: int in 8:
		OS.delay_msec(15)
		await tree.process_frame


## Summed power of the engine voices that start with a name and end with another.
func _engine(audio: CarAudio, start: String, end: String = "") -> float:
	var sum: float = 0.0
	for kind: StringName in CarSynth.ANCHORS:
		for anchor: int in CarSynth.ANCHORS[kind].size():
			for on: bool in [true, false]:
				var name: String = CarSynth.file_name(kind, anchor, on).get_basename()
				if name.begins_with(start) and name.ends_with(end):
					sum += pow(audio.voice_gain(name), 2.0)
	return sum


func _roll(car: Car, surface: StringName, speed: float, angle_deg: float = 0.0, ratio: float = 0.0) -> void:
	car.linear_velocity = Vector3(0.0, 0.0, -speed)
	for wheel: WheelProbe in car.wheels:
		wheel.contact = true
		wheel.surface_id = surface
		wheel.spin = speed / wheel.radius
		wheel.slip_angle = deg_to_rad(angle_deg)
		wheel.slip_ratio = ratio


func test_each_car_has_its_own_four_cylinder_engine() -> void:
	for row: Array in [[&"saloon", "car_petrol", "car_diesel"], [&"pickup", "car_diesel", "car_petrol"]]:
		var rig: Dictionary = _rig(row[0])
		var car: Car = rig["car"]
		var audio: CarAudio = rig["audio"]
		car.drivetrain.rpm = 2200.0
		_run(audio, 0.6)
		check(_engine(audio, row[1], "_off") > 0.1 and _engine(audio, row[1], "_on") < 0.005, "%s coasting" % row[0])
		check(_engine(audio, row[2]) == 0.0, "%s also sounds like the other" % row[0])
		car.drivetrain.drive_pedal = 1.0
		_run(audio, 0.6)
		check(_engine(audio, row[1], "_on") > 0.2 and _engine(audio, row[1], "_off") < 0.005, "%s on load" % row[0])
		for child: Node in audio.get_children():
			var stream: AudioStream = (child as AudioStreamPlayer).stream
			check(stream == null or not stream.resource_path.get_file().begins_with("engine_"),
					"a motorcycle loop in the %s" % row[0])
		await _close(rig)


func test_gear_change_dips_the_engine() -> void:
	var rig: Dictionary = _rig()
	var car: Car = rig["car"]
	var audio: CarAudio = rig["audio"]
	car.drivetrain.rpm = 4000.0
	car.drivetrain.drive_pedal = 1.0
	_run(audio, 0.6)
	var full: float = _engine(audio, "car_petrol")
	car.drivetrain.gear = 2
	_run(audio, 0.15)
	check(_engine(audio, "car_petrol") < full * 0.5, "no dip on the change")
	_run(audio, 0.8)
	check_near(_engine(audio, "car_petrol"), full, full * 0.05, "power comes back")
	await _close(rig)


func test_turbo_whistle_comes_late_and_only_on_the_diesel() -> void:
	var rig: Dictionary = _rig(&"pickup")
	var car: Car = rig["car"]
	var audio: CarAudio = rig["audio"]
	car.drivetrain.rpm = 3000.0
	_run(audio, 0.5)
	check(audio.voice_gain(&"car_turbo") == 0.0, "whistles off load")
	car.drivetrain.drive_pedal = 1.0
	_run(audio, 0.2)
	var early: float = audio.voice_gain(&"car_turbo")
	var low_pitch: float = audio.voice_pitch(&"car_turbo")
	_run(audio, 2.0)
	var late: float = audio.voice_gain(&"car_turbo")
	check(late > 0.035 and early < late * 0.3, "no lag: %.3f then %.3f" % [early, late])
	check(audio.voice_pitch(&"car_turbo") > low_pitch * 1.3, "does not rise as it spools up")
	await _close(rig)
	rig = _rig()
	(rig["car"] as Car).drivetrain.rpm = 3000.0
	(rig["car"] as Car).drivetrain.drive_pedal = 1.0
	_run(rig["audio"], 2.0)
	check((rig["audio"] as CarAudio).voice_gain(&"car_turbo") == 0.0, "a turbo on the petrol")
	await _close(rig)


func test_starter_is_heard_before_the_engine() -> void:
	var rig: Dictionary = _rig()
	var audio: CarAudio = rig["audio"]
	_run(audio, 0.5)
	check(audio.starts == 0, "starter on a running engine")
	audio.running = false
	_run(audio, 0.5)
	check(_engine(audio, "car_petrol") == 0.0, "engine heard when off")
	audio.running = true
	_run(audio, 0.3)
	check(audio.starts == 1 and _engine(audio, "car_petrol") == 0.0, "no starter first")
	_run(audio, 1.5)
	check(audio.starts == 1 and _engine(audio, "car_petrol") > 0.1, "engine does not come")
	await _close(rig)


func test_from_the_seat_it_is_quieter_and_dull_and_changes_softly() -> void:
	var bare := CarAudio.new()
	check("inside" in bare, "drive_session cannot set inside")
	bare.free()
	var rig: Dictionary = _rig()
	var car: Car = rig["car"]
	var audio: CarAudio = rig["audio"]
	car.drivetrain.rpm = 3000.0
	car.drivetrain.drive_pedal = 1.0
	_roll(car, &"tarmac", 25.0)
	_run(audio, 1.0)
	var outside: Array[float] = [_engine(audio, "car_petrol"), audio.voice_gain(&"wind"), audio.voice_gain(&"car_road")]
	check(audio.voice_gain(&"car_boom") == 0.0, "cabin boom outside")
	for bus: StringName in CarAudio.SHELL:
		check(not AudioServer.is_bus_effect_enabled(AudioServer.get_bus_index(bus), 0), "%s filtered outside" % bus)
	audio.inside = 1.0
	audio.update(DT)
	check(audio.shell() > 0.01 and audio.shell() < 0.2, "jumps to %.2f" % audio.shell())
	_run(audio, 2.0)
	check(_engine(audio, "car_petrol") < outside[0] * 0.4, "engine as loud inside")
	check(audio.voice_gain(&"wind") < outside[1] * 0.5, "wind as loud inside")
	check(audio.voice_gain(&"car_road") < outside[2] * 0.7, "road as loud inside")
	check(audio.voice_gain(&"car_boom") > 0.1, "no cabin boom")
	for bus: StringName in CarAudio.SHELL:
		var index: int = AudioServer.get_bus_index(bus)
		var filter := AudioServer.get_bus_effect(index, 0) as AudioEffectLowPassFilter
		check(AudioServer.is_bus_effect_enabled(index, 0) and filter.cutoff_hz < 1500.0, "%s not dulled" % bus)
	audio.inside = 0.0
	_run(audio, 2.0)
	check_near(_engine(audio, "car_petrol"), outside[0], outside[0] * 0.05, "engine full again outside")
	for bus: StringName in CarAudio.SHELL:
		check(not AudioServer.is_bus_effect_enabled(AudioServer.get_bus_index(bus), 0), "%s stays filtered" % bus)
	await _close(rig)


func test_tarmac_hums_with_speed_and_loose_ground_crunches() -> void:
	var rig: Dictionary = _rig()
	var car: Car = rig["car"]
	var audio: CarAudio = rig["audio"]
	_roll(car, &"tarmac", 8.0)
	_run(audio, 0.5)
	var slow: float = audio.voice_gain(&"car_road")
	_roll(car, &"tarmac", 30.0)
	_run(audio, 0.5)
	check(slow > 0.02 and audio.voice_gain(&"car_road") > slow * 2.0, "hum does not grow")
	check(audio.voice_gain(&"tyre_dirt") == 0.0, "dirt under tarmac")
	for row: Array in [[&"gravel", &"tyre_gravel"], [&"dry_murram", &"tyre_dirt"]]:
		_roll(car, row[0], 15.0)
		_run(audio, 0.5)
		check(audio.voice_gain(row[1]) > 0.25 and audio.voice_gain(&"car_road") == 0.0, "%s" % row[0])
	_roll(car, &"tarmac", 0.0)
	_run(audio, 0.8)
	check(audio.voice_gain(&"car_road") == 0.0 and audio.voice_gain(&"wind") == 0.0, "noise at a standstill")
	await _close(rig)


func test_tyres_murmur_at_the_limit_and_squeal_beyond_it() -> void:
	var rig: Dictionary = _rig()
	var car: Car = rig["car"]
	var audio: CarAudio = rig["audio"]
	var limit: float = car.spec.peak_slip_angle_deg * Surfaces.get_surface(&"tarmac").slip_scale
	var heard: Array[float] = []
	var scrubbed: Array[float] = []
	var murmured: Array[float] = []
	# A tight bend taken slowly slips a good deal of its angle, and rubs hardly at all.
	for row: Array in [[4.0, 0.9], [20.0, 0.6], [20.0, 1.0], [20.0, 1.35], [20.0, 3.5]]:
		_roll(car, &"tarmac", row[0], limit * float(row[1]))
		_run(audio, 0.5)
		heard.append(audio.voice_gain(&"car_squeal"))
		scrubbed.append(audio.voice_gain(&"car_scrub"))
		murmured.append(audio.voice_gain(&"car_murmur"))
	check(heard[0] == 0.0, "squeals in a slow bend")
	check(heard[1] == 0.0, "squeals well inside the grip")
	check(murmured[0] == 0.0 and murmured[1] == 0.0, "murmurs inside the grip: %s" % [murmured])
	check(murmured[2] > 0.05 and heard[2] < murmured[2], "at the limit it does not murmur first: %s, %s" % [murmured, heard])
	check(heard[3] > 0.1 and heard[3] > heard[2] * 2.0, "does not sing beyond the limit: %s" % [heard])
	check(scrubbed[3] == 0.0 and scrubbed[4] > 0.3, "no scrub when sliding")
	_roll(car, &"tarmac", 20.0, 0.0, -0.15)
	_run(audio, 0.5)
	check(audio.voice_gain(&"car_squeal") > 0.1, "braking at the limit is silent")
	_roll(car, &"gravel", 20.0, limit * 3.0)
	_run(audio, 0.5)
	check(audio.voice_gain(&"car_squeal") == 0.0 and audio.voice_gain(&"car_scrub") == 0.0, "rubber sings on gravel")
	await _close(rig)


func test_driven_bends_squeal_only_when_taken_hard() -> void:
	for id: StringName in CarSpec.IDS:
		for row: Array in [[4.0, false], [17.0, true]]:
			var rig := CarRig.new(tree, id)
			await rig.launch(row[0])
			var audio := CarAudio.new()
			rig.car.add_child(audio)
			audio.setup(rig.car)
			audio.set_process(false)
			rig.input.steer = 1.0
			var most: float = 0.0
			for i: int in 360:
				rig.hold(row[0])
				await tree.physics_frame
				audio.update(1.0 / CarRig.HZ)
				most = maxf(most, audio.voice_gain(&"car_squeal") + audio.voice_gain(&"car_scrub"))
			if row[1]:
				check(most > 0.1, "%s hard bend: %.3f" % [id, most])
			else:
				check(most == 0.0, "%s slow tight bend: %.3f" % [id, most])
			rig.close()
			for i: int in 8:
				OS.delay_msec(15)
				await tree.process_frame


func test_an_update_is_cheap() -> void:
	var rig: Dictionary = _rig(&"pickup")
	var car: Car = rig["car"]
	var audio: CarAudio = rig["audio"]
	car.drivetrain.rpm = 2500.0
	car.drivetrain.drive_pedal = 1.0
	audio.inside = 1.0
	_roll(car, &"tarmac", 25.0, 6.0)
	_run(audio, 1.0)
	var quickest: float = INF
	var yardstick: float = INF
	for batch: int in 5:
		yardstick = minf(yardstick, yard())
		var began: int = Time.get_ticks_usec()
		_run(audio, 3.0)
		quickest = minf(quickest, (Time.get_ticks_usec() - began) / 180.0)
	print("     car audio: %.1f us a frame" % quickest)
	check(quickest < 150.0 * slower(yardstick), "%.1f us a frame" % quickest)
	await _close(rig)
