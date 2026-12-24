extends TestCase
## The bikes' lamps at work: brake lamp, indicators, hazards, beams and the light count.

const DT: float = 1.0 / 120.0


## A frozen bike with its visual, high in the air: the lamps are stepped by hand.
func _bike(id: StringName = &"savanna_450", player: bool = true, at: Vector3 = Vector3(0, 500, 0)) -> Bike:
	var model: BikeModel = BikeCatalog.bike(id)
	var bike := Bike.new()
	bike.setup(model.spec)
	bike.freeze = true
	bike.position = at
	tree.root.add_child(bike)
	var visual := BikeVisual.new()
	visual.name = "Visual"
	visual.player_lamps = player
	bike.add_child(visual)
	visual.set_detail(1)
	visual.build(model.spec, model.look)
	return bike


func _lights(bike: Bike) -> BikeLights:
	return (bike.get_node("Visual") as BikeVisual).lights


func _run(lights: BikeLights, seconds: float, input: RiderInput = RiderInput.new()) -> void:
	for i: int in ceili(seconds / DT):
		lights.step(DT, input)


func _lamps_a(bike: Bike) -> Vector4:
	return (bike.get_node("Visual") as BikeVisual).part_node(&"chassis").get_instance_shader_parameter(&"lamps_a")


func _done(bikes: Array) -> void:
	TimeOfDay.current = TimeOfDay.DAY
	for bike: Node in bikes:
		bike.free()


func test_brake_lamp_follows_either_brake_on_any_bike() -> void:
	var bikes: Array = [_bike(&"savanna_450", true), _bike(&"tumaini_150", false, Vector3(5, 500, 0))]
	for bike: Bike in bikes:
		for front: bool in [true, false]:
			var input := RiderInput.new()
			if front:
				input.front_brake = 0.6
			else:
				input.rear_brake = 0.6
			# Through the bike's own input, as a player, a rival or a replay sets it.
			bike.input = input
			await physics_steps(20)
			check(_lamps_a(bike).w > 0.9, "brake lamp on with the %s brake" % ("front" if front else "rear"))
			check(_lamps_a(bike).z > 0.9, "tail lamp stays on")
			bike.input = RiderInput.new()
			await physics_steps(20)
			check(_lamps_a(bike).w < 0.1, "brake lamp off again")
	_done(bikes)


func test_a_rival_brakes_with_a_lamp() -> void:
	var park := TestPark.new()
	tree.root.add_child(park)
	var curve := Curve3D.new()
	curve.add_point(Vector3(0, 0, 60))
	curve.add_point(Vector3(0, 0, -60))
	var rival := Rival.new()
	tree.root.add_child(rival)
	rival.setup(BikeBuild.stock(&"savanna_450"), RacingLine.new(curve, park), 0.5, 5, true, 2.0)
	rival.held = true
	var input := RiderInput.new()
	input.rear_brake = 1.0
	rival.bike.input = input
	await physics_steps(20)
	var lit: Array = rival.bike.find_children("Lights", "Node", true, false)
	check(lit.size() == 1, "a rival has lamps")
	if not lit.is_empty():
		var lights := lit[0] as BikeLights
		check(not lights.is_player and lights.brake_level > 0.9, "its brake lamp is on")
	rival.free()
	park.free()


func test_indicators_blink_about_85_times_a_minute_and_cancel_when_pressed_again() -> void:
	var bike: Bike = _bike()
	var lights: BikeLights = _lights(bike)
	var press := RiderInput.new()
	press.indicator = -1
	lights.step(DT, press)
	var on: int = 0
	var left_ons: int = 0
	var was: bool = false
	for i: int in 120 * 20:
		lights.step(DT, RiderInput.new())
		var lit: bool = lights.left_level > 0.5
		if lit and not was:
			left_ons += 1
		was = lit
		on += int(lit)
		check(lights.right_level == 0.0, "the right side stays dark")
		if lights.right_level != 0.0:
			break
	check_between(left_ons, 27, 30, "flashes in 20 s")
	check_between(on / 2400.0, 0.35, 0.65, "share of the time lit")
	lights.step(DT, press)
	_run(lights, 1.0)
	check(lights.indicator == 0 and lights.left_level == 0.0, "pressing again cancels")
	_done([bike])


func test_indicator_cancels_itself_after_the_turn() -> void:
	var bike: Bike = _bike()
	var lights: BikeLights = _lights(bike)
	bike.linear_velocity = Vector3(0, 0, -12)
	var press := RiderInput.new()
	press.indicator = 1
	lights.step(DT, press)
	_run(lights, 2.0)
	check(lights.indicator == 1, "still blinking on the straight")
	bike.global_basis = Basis(Vector3.FORWARD, 0.45)
	_run(lights, 1.0)
	check(lights.indicator == 1, "still blinking in the corner")
	bike.global_basis = Basis(Vector3.UP, -1.2)
	_run(lights, 0.2)
	check(lights.indicator == 0, "off once upright on the new heading")
	# A lean the other way is not the turn that was signalled.
	bike.global_basis = Basis.IDENTITY
	lights.step(DT, press)
	bike.global_basis = Basis(Vector3.FORWARD, -0.45)
	_run(lights, 0.5)
	bike.global_basis = Basis.IDENTITY
	_run(lights, 0.5)
	check(lights.indicator == 1, "a swerve away does not cancel")
	_done([bike])


func test_hazards_after_a_crash_until_riding_on() -> void:
	var bike: Bike = _bike()
	var lights: BikeLights = _lights(bike)
	bike.is_crashed = true
	_run(lights, 0.1)
	check(lights.hazards and lights.left_level > 0.5 and lights.right_level > 0.5, "all four blink")
	bike.is_crashed = false
	bike.linear_velocity = Vector3.ZERO
	_run(lights, 2.0)
	check(lights.hazards, "still on while standing")
	bike.linear_velocity = Vector3(0, 0, -8)
	_run(lights, 0.1)
	check(not lights.hazards and lights.left_level == 0.0, "off on riding on")
	var press := RiderInput.new()
	press.hazards = true
	lights.step(DT, press)
	_run(lights, 1.0)
	check(lights.hazards, "asked for hazards stay while riding")
	_done([bike])


func test_high_beam_reaches_further_than_low() -> void:
	TimeOfDay.current = TimeOfDay.NIGHT
	var bike: Bike = _bike()
	var lights: BikeLights = _lights(bike)
	_run(lights, 0.1)
	check(lights.spot.visible and lights.spot.shadow_enabled, "the player's low beam is on, with shadows")
	var low_range: float = lights.spot.spot_range
	var low_energy: float = lights.spot.light_energy
	var switch := RiderInput.new()
	switch.high_beam = true
	lights.step(DT, switch)
	check(lights.spot.spot_range > low_range * 1.5, "high beam ranges further")
	check(lights.spot.light_energy > low_energy, "and harder")
	check(BikeLights.beam_strength(true, 0.0, 0.0) > 0.7, "high beam looks at the horizon")
	check(BikeLights.beam_strength(false, 0.0, 1.0) < 0.05, "low beam is cut off above it")
	check(BikeLights.beam_strength(false, 24.0, -5.0) > BikeLights.beam_strength(true, 24.0, -5.0), "low beam spreads wider")
	lights.step(DT, switch)
	var flash := RiderInput.new()
	flash.flash = true
	lights.step(DT, flash)
	check(lights.high_level > 0.5, "flash to pass lights the high beam")
	_run(lights, 1.0)
	check(lights.high_level == 0.0, "only for a moment")
	TimeOfDay.current = TimeOfDay.DAY
	lights.step(DT, RiderInput.new())
	check(not lights.spot.visible, "no light is thrown by day")
	_done([bike])


func test_headlamp_turns_with_the_fork() -> void:
	var bike: Bike = _bike()
	var visual := bike.get_node("Visual") as BikeVisual
	var lights: BikeLights = _lights(bike)
	var before: Vector3 = -lights.spot.global_basis.z
	var place: Vector3 = lights.spot.global_position
	visual.pose(0.5, 0.0, 0.0, 0.0, 0.0)
	var after: Vector3 = -lights.spot.global_basis.z
	check(absf(before.x) < 0.02 and before.z < -0.95, "straight ahead at first")
	check(after.x > 0.35, "turned right with the bars")
	check(lights.spot.global_position.distance_to(place) > 0.02, "and carried round with them")
	_done([bike])


func test_every_bike_has_every_lamp_where_it_belongs() -> void:
	var styles: Array = []
	for model: BikeModel in BikeCatalog.bikes():
		styles.append([model, model.look])
	# Every lamp the garage can fit.
	for headlight: String in ["plate", "mask", "round", "tower", "twin"]:
		var look: BikeLook = BikeCatalog.bike(&"savanna_450").look.duplicate()
		look.headlight = headlight
		styles.append([BikeCatalog.bike(&"savanna_450"), look])
	var names: Array[StringName] = [&"head", &"tail", &"plate", &"dash", &"ind_fl", &"ind_fr", &"ind_rl", &"ind_rr"]
	var circuits: Dictionary = {&"head": [0, 1], &"tail": [2], &"plate": [4], &"dash": [5], &"ind_fl": [3],
			&"ind_fr": [3], &"ind_rl": [3], &"ind_rr": [3]}
	for style: Array in styles:
		var model: BikeModel = style[0]
		var label: String = "%s %s" % [model.id, (style[1] as BikeLook).headlight]
		var visual := BikeVisual.new()
		visual.build(model.spec, style[1])
		var lamps: Dictionary = {} # circuit -> points
		var others := PackedVector3Array()
		var box := AABB()
		for id: StringName in [&"chassis", &"steering"]:
			var mesh := visual.part_node(id).mesh as ArrayMesh
			for s: int in mesh.get_surface_count():
				var points: PackedVector3Array = visual.part_rest(id) * (mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array)
				var mat := mesh.surface_get_material(s) as ShaderMaterial
				var circuit: Variant = null if mat == null else mat.get_shader_parameter(&"circuit")
				if circuit == null:
					others.append_array(points)
				else:
					var list: PackedVector3Array = lamps.get(circuit, PackedVector3Array())
					list.append_array(points)
					lamps[circuit] = list
				for p: Vector3 in points:
					box = box.expand(p) if box.has_volume() or box.position != Vector3.ZERO else AABB(p, Vector3.ZERO)
		var spots: Dictionary = visual.lamp_spots()
		for lamp: StringName in names:
			check(spots.has(lamp), "%s has a %s" % [label, lamp])
			var spot: Vector3 = spots[lamp]
			var near: float = INF
			for circuit: int in circuits[lamp]:
				for p: Vector3 in lamps.get(circuit, PackedVector3Array()):
					near = minf(near, p.distance_to(spot))
			check(near < 0.055, "%s %s has a lit surface there (%.3f m off)" % [label, lamp, near])
			check(box.grow(0.01).has_point(spot), "%s %s is inside the bike's outline" % [label, lamp])
			var held: float = INF
			for p: Vector3 in others:
				held = minf(held, p.distance_squared_to(spot))
			check(sqrt(held) < 0.085, "%s %s does not float (%.3f m from the bike)" % [label, lamp, sqrt(held)])
		check((spots[&"head"] as Vector3).z < -0.2 and (spots[&"tail"] as Vector3).z > 0.4, "%s head in front, tail behind" % label)
		check((spots[&"ind_fl"] as Vector3).x < -0.1 and (spots[&"ind_rr"] as Vector3).x > 0.08, "%s indicators apart" % label)
		# Far off, the lamps that matter are still there.
		visual.set_detail(2)
		var seen: Dictionary = {}
		for id: StringName in [&"chassis", &"steering"]:
			var mesh := visual.part_node(id).mesh as ArrayMesh
			for s: int in mesh.get_surface_count():
				var mat := mesh.surface_get_material(s) as ShaderMaterial
				if mat != null and mat.get_shader_parameter(&"circuit") != null:
					seen[mat.get_shader_parameter(&"circuit")] = true
		check(seen.has(2) and seen.has(3) and (seen.has(0) or seen.has(1)), "%s keeps lamps at distance" % label)
		visual.free()


func test_four_bikes_stay_within_the_light_count() -> void:
	TimeOfDay.current = TimeOfDay.NIGHT
	var bikes: Array = [_bike(&"savanna_450", true), _bike(&"duma_450", false, Vector3(0, 500, -40)),
			_bike(&"tsavo_1000", false, Vector3(0, 500, -8)), _bike(&"ndama_125", false, Vector3(0, 500, -16))]
	await physics_steps(45)
	var spots: int = 0
	var glows: int = 0
	for bike: Bike in bikes:
		var lights: BikeLights = _lights(bike)
		spots += int(lights.spot.visible)
		glows += int(lights.brake_glow != null and lights.brake_glow.visible)
		check(not lights.spot.shadow_enabled or lights.is_player, "shadows for the player only")
	check(spots == 3, "player and the two nearest throw light, got %d" % spots)
	check(glows <= 1, "one brake glow")
	check(not _lights(bikes[1]).spot.visible, "the farthest rival has a glowing lamp only")
	check(_lamps_a(bikes[1]).x > 0.9, "but its lamp still glows")
	_done(bikes)


func test_lamp_button_taps_and_holds() -> void:
	var input := PlayerInput.new()
	tree.root.add_child(input)
	Input.action_press(&"ride_lamp")
	var first: RiderInput = input.sample(DT)
	Input.action_release(&"ride_lamp")
	var tap: RiderInput = input.sample(DT)
	check(not first.flash and tap.flash and not tap.high_beam, "a tap flashes")
	Input.action_press(&"ride_lamp")
	var switches: int = 0
	for i: int in 90:
		switches += int(input.sample(DT).high_beam)
	Input.action_release(&"ride_lamp")
	check(switches == 1 and not input.sample(DT).flash, "holding switches the beam once")
	Input.action_press(&"ride_indicate_left")
	check(input.sample(DT).indicator == -1 and input.sample(DT).indicator == 0, "one press, one step")
	Input.action_release(&"ride_indicate_left")
	Input.action_press(&"ride_hazards")
	check(input.sample(DT).hazards, "hazard button")
	Input.action_release(&"ride_hazards")
	input.free()


func test_time_of_day_is_kept_and_old_profiles_ride_by_day() -> void:
	var path: String = "user://test_lights_profile.json"
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string('{"version": 1, "map": "mai_mahiu", "mode": "free", "rival_skill": "normal"}')
	file.close()
	check(PlayerProfile.load_from(path).time == TimeOfDay.DAY, "an old profile rides by day")
	file = FileAccess.open(path, FileAccess.WRITE)
	file.store_string('{"version": 1, "time": 7}')
	file.close()
	check(PlayerProfile.load_from(path).time == TimeOfDay.DAY, "junk too")
	var profile := PlayerProfile.new()
	profile.time = TimeOfDay.NIGHT
	profile.has_ridden_choice = true
	profile.save_to(path)
	check(PlayerProfile.load_from(path).time == TimeOfDay.NIGHT, "night is kept")
	for extra: String in ["", ".bak"]:
		DirAccess.remove_absolute(path + extra)


func test_tail_lamp_is_far_dimmer_than_brake_lamp() -> void:
	check(BikeLamps.TAIL_POWER + BikeLamps.BRAKE_POWER >= BikeLamps.TAIL_POWER * 8.0,
		"the lens is at least eight times brighter braking")
	check(BikeLights.TAIL_GLARE + BikeLights.BRAKE_GLARE >= BikeLights.TAIL_GLARE * 8.0,
		"and so is its glare")
	TimeOfDay.current = TimeOfDay.NIGHT
	var bike: Bike = _bike()
	var lights: BikeLights = _lights(bike)
	_run(lights, 0.3)
	check(not lights.brake_glow.visible, "the tail lamp alone throws no light on the ground")
	var braking := RiderInput.new()
	braking.rear_brake = 1.0
	_run(lights, 0.3, braking)
	check(lights.brake_glow.visible, "braking does")
	TimeOfDay.current = TimeOfDay.DAY
	_done([bike])


func test_own_headlamp_is_not_shadowed_by_its_own_bike() -> void:
	var player: Bike = _bike()
	var rival: Bike = _bike(&"savanna_450", false, Vector3(20, 500, 0))
	var visual: BikeVisual = player.get_node("Visual")
	_run(_lights(player), 0.1)
	await physics_steps(3)
	check(_lights(player).spot.shadow_caster_mask & BikeLights.OWN_LAYER == 0, "the lamp leaves that layer out")
	for step: int in 3:
		if step == 1:
			visual.set_detail(1)
		elif step == 2:
			visual.build(BikeCatalog.bike(&"duma_450").spec, BikeCatalog.bike(&"duma_450").look)
			await physics_steps(3)
		var casters: Array[Node] = visual.find_children("DepthOnly", "MeshInstance3D", true, false)
		check(casters.size() >= 6, "the bike casts its shadow through DepthOnly meshes")
		for node: Node in casters:
			check((node as MeshInstance3D).layers == BikeLights.OWN_LAYER, "which the headlamp ignores (step %d)" % step)
		check(visual.part_node(&"chassis").layers == BikeLights.OWN_LAYER, "as it does the bike itself")
	check((rival.get_node("Visual") as BikeVisual).part_node(&"chassis").layers == 1, "other bikes still cast")
	_done([player, rival])
