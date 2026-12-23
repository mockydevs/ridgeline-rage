extends TestCase

const BIKE: StringName = &"savanna_450"


func test_stock_build_is_the_catalog_bike() -> void:
	for model: BikeModel in BikeCatalog.bikes():
		var build: BikeBuild = BikeBuild.stock(model.id)
		check(_snapshot(build.effective_spec()) == _snapshot(model.spec), "%s stock numbers unchanged" % model.id)
		check(_snapshot(build.effective_look()) == _snapshot(model.look), "%s stock look unchanged" % model.id)
		check(build.price() == model.price, "%s stock price" % model.id)
	check(BikeBuild.stock(&"nothing") == null, "unknown bike")


func test_multiply_then_add() -> void:
	var build: BikeBuild = BikeBuild.stock(BIKE)
	check(build.fit(&"wheels_featherweight") and build.fit(&"brake_bigbite"), "both fit")
	var spec: BikeSpec = build.effective_spec()
	# 0.55 * 0.80 + 0.07; adding first would give 0.496.
	check_near(spec.front_inertia, 0.51, 0.0001, "front inertia")
	check_near(spec.bike_mass, 108.7, 0.0001, "both masses add")
	check_near(spec.front_brake_torque, 665.6, 0.001, "brake torque")


func test_torque_gearing_and_grip_factors() -> void:
	var build: BikeBuild = BikeBuild.stock(BIKE)
	for id: StringName in [&"engine_bigbore", &"exhaust_bark", &"gear_longlegs", &"tyre_bogbiter", &"susp_charger"]:
		check(build.fit(id), "%s fits" % id)
	var spec: BikeSpec = build.effective_spec()
	check_near(spec.torque_curve[3].y, 59.5296, 0.001, "48 Nm through both engine parts")
	check_near(spec.torque_curve[3].x, 7000.0, 0.001, "rpm points stay")
	check_near(spec.overall_ratios[0], 18.49, 0.001, "first gear")
	check_near(spec.overall_ratios[4], 7.052, 0.001, "top gear")
	check_near(spec.surface_grip[&"mud"], 1.235, 0.0001, "grip factors multiply")


func test_catalog_is_never_modified() -> void:
	var before: Array[String] = _catalog_snapshot()
	for part: BikePart in BikeCatalog.parts():
		var build: BikeBuild = BikeBuild.for_model(_model_for(part))
		check(build.fit(part.id), "%s fits a bike of its category" % part.id)
		build.paint[&"primary"] = Color.BLUE
		var spec: BikeSpec = build.effective_spec()
		# Writing into a result must not reach the catalog either.
		spec.torque_curve[0] = Vector2.ZERO
		spec.overall_ratios[0] = 1.0
		spec.surface_grip[&"mud"] = 0.0
		build.effective_look().primary = Color.GREEN
		build.ratings()
	var full: BikeBuild = BikeBuild.stock(BIKE)
	for part: BikePart in BikeCatalog.parts():
		full.fit(part.id)
		full.effective_spec()
		full.effective_look()
	check(_catalog_snapshot() == before, "catalog resources unchanged")


func test_fitting_order_does_not_matter() -> void:
	var ids: Array[StringName] = [&"wheels_hauler", &"brake_bigbite", &"tyre_crag_gum", &"susp_plush",
		&"prot_crashbars", &"bar_tuck", &"wind_rally", &"seat_beadwork"]
	var forward: BikeBuild = BikeBuild.stock(BIKE)
	var backward: BikeBuild = BikeBuild.stock(BIKE)
	for i: int in ids.size():
		check(forward.fit(ids[i]) and backward.fit(ids[ids.size() - 1 - i]), "fits")
	check(_snapshot(forward.effective_spec()) == _snapshot(backward.effective_spec()), "same numbers")
	check(_snapshot(forward.effective_look()) == _snapshot(backward.effective_look()), "same look")
	check(forward.to_dict() == backward.to_dict(), "same saved form")


func test_one_part_per_slot_and_remove() -> void:
	var build: BikeBuild = BikeBuild.stock(BIKE)
	build.fit(&"tyre_bogbiter")
	build.fit(&"tyre_blacktop")
	check(build.fitted.size() == 1 and build.effective_look().tyre_tread == "road", "second tyre replaces first")
	build.remove(&"tyres")
	check(build.fitted.is_empty() and build.effective_look().tyre_tread == "knobby", "back to stock")
	check(not build.fit(&"nothing"), "unknown part")


func test_category_and_blocked_slots() -> void:
	var electric: BikeBuild = BikeBuild.for_model(_model("electric"))
	check(not electric.fit(&"engine_bigbore") and not electric.fit(&"exhaust_bark"), "no combustion parts on electric")
	check(electric.fit(&"engine_surge"), "electric controller")
	check(not BikeBuild.stock(BIKE).fit(&"engine_surge"), "no electric controller on an enduro")
	var model: BikeModel = _model("enduro")
	model.blocked_slots = [&"luggage"]
	var blocked: BikeBuild = BikeBuild.for_model(model)
	check(not blocked.fit(&"lug_panniers"), "blocked slot")
	check(blocked.fit(&"seat_sliver"), "other slots still work")
	blocked.fitted[&"luggage"] = &"lug_panniers"
	check_near(blocked.effective_spec().bike_mass, 107.0, 0.001, "a forced part has no effect")
	var odd := BikePart.new()
	odd.slot = &"nitrous"
	check(not blocked.can_fit(odd), "unknown slot")


func test_long_travel_raises_the_seat_on_any_bike() -> void:
	var model: BikeModel = _model("trail")
	model.look.seat_height = 0.80
	var build: BikeBuild = BikeBuild.for_model(model)
	build.fit(&"susp_skyreach")
	check_between(build.effective_look().seat_height, 0.82, 0.88, "taller seat")
	check(build.effective_spec().com_height > 0.94, "higher weight")
	build.fit(&"susp_lowrider")
	check_between(build.effective_look().seat_height, 0.72, 0.78, "lower seat")


func test_limits_hold_on_an_extreme_bike() -> void:
	var model: BikeModel = _model("enduro")
	model.spec.front_travel = 0.085
	model.spec.bike_mass = 41.0
	var build: BikeBuild = BikeBuild.for_model(model)
	build.fit(&"susp_lowrider")
	build.fit(&"seat_sliver")
	var spec: BikeSpec = build.effective_spec()
	check_near(spec.front_travel, 0.08, 0.0001, "travel floor")
	check(spec.bike_mass >= 40.0, "mass floor")


func test_random_builds_stay_sane() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261223
	var bad: Array[String] = []
	for run: int in 300:
		var category: String = "electric" if run % 5 == 0 else ("adventure" if run % 2 == 0 else "enduro")
		var build: BikeBuild = BikeBuild.for_model(_model(category))
		for slot: StringName in BikePart.SLOTS:
			var choices: Array[BikePart] = BikeCatalog.parts(slot).filter(
				func(p: BikePart) -> bool: return build.can_fit(p))
			if not choices.is_empty():
				build.fit(choices[rng.randi() % choices.size()].id)
		var spec: BikeSpec = build.effective_spec()
		var sane: bool = true
		for property: Dictionary in spec.get_property_list():
			if property["type"] == TYPE_FLOAT and property["usage"] & PROPERTY_USAGE_STORAGE:
				var value: float = spec.get(property["name"])
				sane = sane and is_finite(value) and value > 0.0
		for point: Vector2 in spec.torque_curve:
			sane = sane and point.is_finite() and point.y > 0.0
		for ratio: float in spec.overall_ratios:
			sane = sane and is_finite(ratio) and ratio > 0.0
		sane = sane and spec.redline_rpm > spec.idle_rpm and spec.com_to_front < spec.wheelbase
		sane = sane and spec.bike_mass > 70.0 and spec.bike_mass < 200.0 and spec.com_height < 1.1
		for score: float in build.ratings().values():
			sane = sane and score >= 0.0 and score <= 10.0
		if not sane:
			bad.append("run %d %s" % [run, build.fitted])
	check(bad.is_empty(), "insane builds: %s" % str(bad.slice(0, 3)))


func test_ratings_show_what_parts_change() -> void:
	_check_rating(&"gear_longlegs", "speed", 1)
	_check_rating(&"gear_longlegs", "acceleration", -1)
	_check_rating(&"gear_billygoat", "speed", -1)
	_check_rating(&"engine_bigbore", "acceleration", 1)
	_check_rating(&"lug_panniers", "handling", -1)
	_check_rating(&"susp_skyreach", "suspension", 1)
	_check_rating(&"susp_plush", "suspension", -1)
	_check_rating(&"brake_bigbite", "braking", 1)
	_check_rating(&"brake_feather", "braking", -1)
	_check_rating(&"prot_bashplate", "toughness", 1)


func test_less_drag_only_helps_a_bike_that_drag_holds_back() -> void:
	# The stock bike hits its redline before drag stops it; a weak one does not.
	var strong: BikeModel = _model("adventure")
	var weak: BikeModel = _model("adventure")
	for i: int in weak.spec.torque_curve.size():
		weak.spec.torque_curve[i] *= Vector2(1.0, 0.5)
	for case: Array in [[weak, true], [strong, false]]:
		var build: BikeBuild = BikeBuild.for_model(case[0])
		var before: float = build.ratings()["speed"]
		build.fit(&"wind_fullscreen")
		var change: float = build.ratings()["speed"] - before
		check(change > 0.05 if case[1] else is_zero_approx(change), "speed changed by %.3f" % change)


func test_price_adds_parts() -> void:
	var build: BikeBuild = BikeBuild.stock(BIKE)
	build.fit(&"tyre_bogbiter")
	build.fit(&"prot_bashplate")
	check(build.price() == 9000 + 650 + 320, "bike plus parts")


func test_paint_beats_part_colours() -> void:
	var build: BikeBuild = BikeBuild.stock(BIKE)
	build.fit(&"seat_beadwork")
	check(build.effective_look().graphic == "beadwork", "part graphic shows by default")
	build.graphic = "stripe"
	build.paint[&"seat_color"] = Color.BLUE
	build.number = 27
	var look: BikeLook = build.effective_look()
	check(look.graphic == "stripe" and look.seat_color == Color.BLUE and look.number == 27, "player choice wins")


func test_round_trip_through_json_text() -> void:
	var build: BikeBuild = BikeBuild.stock(BIKE)
	for id: StringName in [&"tyre_rally_duo", &"lug_boda", &"gear_snapshift", &"seat_kiondo"]:
		build.fit(id)
	build.paint[&"primary"] = Color("1f8a3b")
	build.paint[&"rim_color"] = Color("d4a017")
	build.graphic = "chevron"
	build.number = 254
	var parsed: Variant = JSON.parse_string(JSON.stringify(build.to_dict()))
	var back: BikeBuild = BikeBuild.from_dict(parsed)
	check(back != null and back.model_id == BIKE, "same bike")
	check(back.fitted == build.fitted and back.fitted.size() == 4, "same parts")
	check(back.paint.size() == 2 and back.paint[&"primary"].is_equal_approx(Color("1f8a3b")), "same paint")
	check(back.graphic == "chevron" and back.number == 254, "same decals")
	check(_snapshot(back.effective_spec()) == _snapshot(build.effective_spec()), "same numbers")


func test_hostile_input() -> void:
	var stock_number: int = BikeCatalog.bike(&"savanna_450").look.number
	for data: Dictionary in [{}, {"model": "nothing"}, {"model": 7}, {"model": null}, {"model": [BIKE]},
			{"model": "x".repeat(100000)}]:
		check(BikeBuild.from_dict(data) == null, "no bike from %s" % str(data).left(60))
	var junk: Array = [null, true, -5, 1e308, INF, NAN, "", "zzz", "#12", [], [1, 2], {}, {"a": {}}, "f".repeat(100000)]
	for value: Variant in junk:
		var build: BikeBuild = BikeBuild.from_dict({"model": "savanna_450", "parts": value, "paint": value,
				"graphic": value, "number": value, "extra": value})
		check(build != null and build.fitted.is_empty() and build.paint.is_empty()
				and build.graphic == "" and build.number == stock_number, "stock from %s" % str(value).left(40))
		var nested: BikeBuild = BikeBuild.from_dict({"model": "savanna_450",
				"parts": {"tyres": value, "engine": value, value: value},
				"paint": {"primary": value, "seat_color": value}})
		check(nested != null and nested.fitted.is_empty() and nested.paint.is_empty(), "nested %s" % str(value).left(40))
	var mixed: BikeBuild = BikeBuild.from_dict({"model": "savanna_450", "number": 7.5, "parts": {
			"tyres": "brake_bigbite", "engine": "engine_surge", "brakes": "brake_bigbite",
			"seat": "no_such_part", "nitrous": "tyre_bogbiter"},
			"paint": {"primary": "red-ish", "secondary": "#00ff0000", "glow": "ff0000"}})
	check(mixed.fitted.size() == 1 and mixed.fitted.get(&"brakes") == &"brake_bigbite", "only the valid part")
	check(mixed.paint.size() == 1 and mixed.paint[&"secondary"] == Color(0, 1, 0, 1), "no invisible paint")
	check(mixed.number == stock_number, "fractional number dropped")
	var huge: Variant = JSON.parse_string('{"model":"savanna_450","number":1e308}')
	check(BikeBuild.from_dict(huge).number == stock_number, "enormous number from text")
	check(BikeBuild.from_dict({"model": "savanna_450", "number": 1000}).number == stock_number, "number too large")


func _check_rating(part_id: StringName, key: String, direction: int, category: String = "enduro") -> void:
	var build: BikeBuild = BikeBuild.for_model(_model(category))
	var before: float = build.ratings()[key]
	check(build.fit(part_id), "%s fits" % part_id)
	var change: float = build.ratings()[key] - before
	check(change * direction > 0.05, "%s should move %s by sign %d, moved %.3f" % [part_id, key, direction, change])


func _model(category: String) -> BikeModel:
	var model := BikeModel.new()
	model.id = &"test_bike"
	model.category = category
	model.spec = BikeCatalog.bike(BIKE).spec.duplicate(true)
	model.look = BikeCatalog.bike(BIKE).look.duplicate(true)
	return model


func _model_for(part: BikePart) -> BikeModel:
	return _model("enduro" if part.categories.is_empty() else String(part.categories[0]))


func _catalog_snapshot() -> Array[String]:
	var out: Array[String] = []
	for model: BikeModel in BikeCatalog.bikes():
		out.append(_snapshot(model.spec) + _snapshot(model.look) + str(model.blocked_slots))
	for part: BikePart in BikeCatalog.parts():
		out.append(_snapshot(part))
	return out


func _snapshot(resource: Resource) -> String:
	var values: Dictionary = {}
	for property: Dictionary in resource.get_property_list():
		var name: String = property["name"]
		if property["usage"] & PROPERTY_USAGE_STORAGE and name != "script" and not name.begins_with("resource_"):
			values[name] = resource.get(name)
	return var_to_str(values)


func test_toughness_is_judged_against_weight() -> void:
	var score: Dictionary = {}
	for model: BikeModel in BikeCatalog.bikes():
		score[model.id] = BikeBuild.stock(model.id).ratings()["toughness"]
	check_between(score[&"tumaini_150"], 5.0, 6.0, "the boda boda is middling, not unbreakable")
	check(score[&"mbuzi_300"] < score[&"tumaini_150"], "a light trials bike is less tough than the boda boda")
	check_between(score[&"marsabit_900"], 8.5, 10.0, "the big adventure bike is very tough")
	for id: StringName in score:
		check(id == &"marsabit_900" or score[id] < score[&"marsabit_900"], "%s tougher than the big adventure bike" % id)
		check_between(score[id], 2.0, 9.9, "%s has room above and below" % id)
	var order: Array[StringName] = [&"ndama_125", &"mbuzi_300", &"kongoni_240", &"savanna_450", &"nyati_650",
			&"chalbi_450", &"marsabit_900"]
	for i: int in order.size() - 1:
		check(score[order[i]] < score[order[i + 1]], "%s should be less tough than %s" % [order[i], order[i + 1]])
	check(score[&"duma_450"] < score[&"savanna_450"], "a bare motocrosser is less tough than a guarded enduro")
	check(score[&"tsavo_1000"] > score[&"tumaini_150"], "the heavy scrambler beats the boda boda")
