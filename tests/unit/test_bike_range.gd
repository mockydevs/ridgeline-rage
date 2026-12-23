extends TestCase
## The whole starting range: each bike loads, sits and rides like its class.

const DT: float = 1.0 / 120.0
const GRAVITY: float = 9.81
const HARDPACK_GRIP: float = 0.85
const ROLLING: float = 0.02

## Peak crank power in kW for each bike's class, from docs/BIKE_RESEARCH.md.
const POWER_KW: Dictionary = {
	&"tumaini_150": [7.0, 11.0],
	&"ndama_125": [6.0, 14.0],
	&"kongoni_240": [13.0, 18.0],
	&"nyuki_300": [30.0, 40.0],
	&"savanna_450": [33.0, 45.0],
	&"duma_450": [39.0, 47.0],
	&"mbuzi_300": [11.0, 22.0],
	&"chalbi_450": [31.0, 46.0],
	&"nyati_650": [28.0, 35.0],
	&"marsabit_900": [65.0, 82.0],
	&"tsavo_1000": [45.0, 70.0],
	&"umeme_ex": [18.0, 60.0],
}

const MAKERS: PackedStringArray = [
	"honda", "yamaha", "suzuki", "kawasaki", "ktm", "husqvarna", "gasgas", "beta", "montesa", "sherco",
	"triumph", "bmw", "ducati", "aprilia", "benelli", "moto guzzi", "harley", "indian", "royal enfield",
	"bajaj", "boxer", "tvs", "hero", "haojue", "cfmoto", "kove", "fantic", "rieju", "swm", "stark", "varg",
	"sur-ron", "talaria", "zero", "freeride", "tenere", "africa twin", "crf", "klr",
]


func test_twelve_unique_bikes_load() -> void:
	var models: Array[BikeModel] = BikeCatalog.bikes()
	check(models.size() == 12, "12 bikes, got %d" % models.size())
	var names: Dictionary = {}
	var numbers: Dictionary = {}
	for model: BikeModel in models:
		check(POWER_KW.has(model.id), "%s is an expected id" % model.id)
		check(model.spec != null and model.look != null, "%s has numbers and a look" % model.id)
		check(not model.description.is_empty(), "%s has a description" % model.id)
		names[model.display_name] = true
		numbers[[model.spec.bike_mass, model.spec.wheelbase, model.spec.torque_curve, model.spec.overall_ratios]] = true
	check(names.size() == 12, "names are unique")
	check(numbers.size() == 12, "every bike has its own physics")


func test_sag_at_both_ends() -> void:
	for model: BikeModel in BikeCatalog.bikes():
		var spec: BikeSpec = model.spec
		var front_load: float = spec.total_mass() * GRAVITY * (spec.wheelbase - spec.com_to_front) / spec.wheelbase
		var rear_load: float = spec.total_mass() * GRAVITY - front_load
		check_between(front_load / spec.spring_rate / spec.front_travel, 0.25, 0.38, "%s front sag" % model.id)
		check_between(rear_load / spec.spring_rate / spec.rear_travel, 0.25, 0.38, "%s rear sag" % model.id)


func test_damping_ratios() -> void:
	for model: BikeModel in BikeCatalog.bikes():
		var spec: BikeSpec = model.spec
		var rear_share: float = spec.com_to_front / spec.wheelbase
		for share: float in [rear_share, 1.0 - rear_share]:
			var critical: float = 2.0 * sqrt(spec.spring_rate * spec.total_mass() * share)
			check_between(spec.compression_damping / critical, 0.25, 0.45, "%s compression" % model.id)
			check_between(spec.rebound_damping / critical, 0.4, 0.7, "%s rebound" % model.id)


func test_gearing_and_look_are_consistent() -> void:
	for model: BikeModel in BikeCatalog.bikes():
		var spec: BikeSpec = model.spec
		check(spec.idle_rpm < spec.redline_rpm, "%s idles below redline" % model.id)
		for i: int in range(1, spec.overall_ratios.size()):
			check(spec.overall_ratios[i] < spec.overall_ratios[i - 1], "%s gear %d is taller" % [model.id, i + 1])
		check(model.look.front_tyre_width < model.look.rear_tyre_width, "%s rear tyre is wider" % model.id)


func test_every_bike_nearly_reaches_its_geared_speed() -> void:
	for model: BikeModel in BikeCatalog.bikes():
		var run: Vector2 = _full_throttle(model.spec)
		var geared: float = _geared_top(model.spec)
		check(run.x >= 0.85 * geared and run.x <= geared * 1.001,
			"%s reaches %.0f of %.0f km/h" % [model.id, run.x * 3.6, geared * 3.6])


func test_top_speeds_are_believable() -> void:
	var limits: Dictionary = {
		&"tumaini_150": [85.0, 115.0], &"ndama_125": [70.0, 95.0], &"kongoni_240": [100.0, 130.0],
		&"nyuki_300": [130.0, 155.0], &"savanna_450": [130.0, 150.0], &"duma_450": [120.0, 145.0],
		&"mbuzi_300": [70.0, 100.0], &"chalbi_450": [145.0, 175.0], &"nyati_650": [140.0, 170.0],
		&"marsabit_900": [185.0, 230.0], &"tsavo_1000": [165.0, 205.0], &"umeme_ex": [105.0, 135.0],
	}
	for id: StringName in limits:
		check_between(_full_throttle(BikeCatalog.bike(id).spec).x * 3.6, limits[id][0], limits[id][1], "%s top speed" % id)


func test_acceleration_order() -> void:
	var times: Dictionary = {}
	for model: BikeModel in BikeCatalog.bikes():
		times[model.id] = _full_throttle(model.spec).y
		check_between(times[model.id], 1.5, 12.0, "%s 0-60 seconds" % model.id)
	var order: Array = times.keys()
	order.sort_custom(func(a: StringName, b: StringName) -> bool: return times[a] < times[b])
	check(order.find(&"tumaini_150") >= 10, "boda boda is slowest or next to it: %s" % [order])
	check(order.find(&"duma_450") < 4, "motocross is among the quickest: %s" % [order])
	check(order.find(&"umeme_ex") < 4, "electric is among the quickest: %s" % [order])


func test_power_matches_class() -> void:
	for model: BikeModel in BikeCatalog.bikes():
		var peak: float = 0.0
		var curve: PackedVector2Array = model.spec.torque_curve
		for i: int in range(1, curve.size()):
			for step: int in 101:
				var point: Vector2 = curve[i - 1].lerp(curve[i], step / 100.0)
				if point.x <= model.spec.redline_rpm:
					peak = maxf(peak, point.y * point.x * TAU / 60.0 / 1000.0)
		check_between(peak, POWER_KW[model.id][0], POWER_KW[model.id][1], "%s peak kW" % model.id)


func test_electric_bike() -> void:
	var model: BikeModel = BikeCatalog.bike(&"umeme_ex")
	check(model.spec.overall_ratios.size() == 1, "one ratio")
	check(model.spec.idle_rpm == 0.0, "no idle")
	check(model.look.engine == "electric", "electric look")
	var box := Drivetrain.new(model.spec)
	var standstill: float = box.step(DT, 1.0, false, false, 0.0)
	check(standstill / model.spec.rear_radius > 0.8 * model.spec.total_mass() * GRAVITY, "full shove from rest: %.0f Nm" % standstill)
	check(&"exhaust" in model.blocked_slots and &"gearing" in model.blocked_slots, "no exhaust or gearing parts")


func test_competition_bikes_take_no_luggage() -> void:
	for model: BikeModel in BikeCatalog.bikes():
		if model.category in ["motocross", "trials"]:
			check(&"luggage" in model.blocked_slots, "%s blocks luggage" % model.id)
		for slot: StringName in model.blocked_slots:
			check(slot in BikePart.SLOTS, "%s blocks a real slot: %s" % [model.id, slot])


func test_prices_and_tiers() -> void:
	var models: Array[BikeModel] = BikeCatalog.bikes()
	check(models[0].id == &"tumaini_150" and models[0].tier == 1, "the boda boda is the cheap starter")
	check(models[0].price < models[1].price, "and strictly the cheapest")
	var tiers: Dictionary = {}
	for i: int in models.size():
		check_between(models[i].price, 500, 25000, "%s price" % models[i].id)
		check_between(models[i].tier, 1, 5, "%s tier" % models[i].id)
		tiers[models[i].tier] = true
		if i > 0:
			check(models[i].tier >= models[i - 1].tier, "%s: a dearer bike is never a lower tier" % models[i].id)
	check(tiers.size() == 5, "all five tiers are used")


func test_no_manufacturer_names() -> void:
	for model: BikeModel in BikeCatalog.bikes():
		var text: String = (model.display_name + " " + model.description).to_lower()
		for maker: String in MAKERS:
			var word := RegEx.create_from_string("\\b" + maker + "\\b")
			check(word.search(text) == null, "%s mentions %s" % [model.id, maker])


func _geared_top(spec: BikeSpec) -> float:
	return spec.redline_rpm * TAU / 60.0 / spec.overall_ratios[spec.overall_ratios.size() - 1] * spec.rear_radius


## Flat hardpack, point mass. x = speed in m/s after 60 s, y = seconds to 60 km/h.
## Drive is limited by rear tyre grip and by the force that would lift the front wheel.
func _full_throttle(spec: BikeSpec) -> Vector2:
	var box := Drivetrain.new(spec)
	var mass: float = spec.total_mass()
	var wheelie: float = (spec.wheelbase - spec.com_to_front) / spec.com_height
	var cap: float = minf(HARDPACK_GRIP * spec.grip_rear, wheelie) * mass * GRAVITY
	var speed: float = 0.0
	var to_sixty: float = INF
	for i: int in int(60.0 / DT):
		var push: float = minf(box.step(DT, 1.0, false, false, speed / spec.rear_radius) / spec.rear_radius, cap)
		var drag: float = 0.5 * 1.2 * spec.drag_area * speed * speed + ROLLING * mass * GRAVITY
		speed = maxf(speed + (push - drag) / mass * DT, 0.0)
		if to_sixty == INF and speed >= 60.0 / 3.6:
			to_sixty = (i + 1) * DT
	return Vector2(speed, to_sixty)
