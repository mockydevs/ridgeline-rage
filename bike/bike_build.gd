class_name BikeBuild
extends RefCounted
## One player's bike: a catalog model plus fitted parts and paint. Only ids and colours are
## stored or sent, so whoever receives a build works out its numbers from their own catalog.

const PAINT_KEYS: Array[StringName] = [&"primary", &"secondary", &"frame_color", &"rim_color", &"seat_color"]
const GRAPHICS: Array[String] = ["plain", "stripe", "split", "fade", "chevron", "beadwork"]
const SURFACES: Array[StringName] = [&"hardpack", &"dry_rock", &"dry_murram", &"loose_dirt", &"gravel",
	&"grass", &"wet_rock", &"wet_murram", &"mud", &"snow"]
const MAX_NUMBER: int = 999

## Outer safety limits, not balance: wide enough that no sensible stock bike is touched.
const LIMITS: Dictionary[StringName, Vector2] = {
	&"bike_mass": Vector2(40.0, 400.0), &"rider_mass": Vector2(40.0, 150.0),
	&"wheelbase": Vector2(1.0, 1.9), &"com_height": Vector2(0.5, 1.3),
	&"com_to_front": Vector2(0.3, 1.4), &"rider_shift": Vector2(0.02, 0.4),
	&"front_radius": Vector2(0.2, 0.45), &"rear_radius": Vector2(0.2, 0.45),
	&"front_inertia": Vector2(0.1, 3.0), &"rear_inertia": Vector2(0.1, 3.0),
	&"front_travel": Vector2(0.08, 0.45), &"rear_travel": Vector2(0.08, 0.45),
	&"spring_rate": Vector2(3000.0, 45000.0), &"compression_damping": Vector2(100.0, 4000.0),
	&"rebound_damping": Vector2(100.0, 4000.0), &"bump_stop_start": Vector2(0.4, 0.95),
	&"bump_stop_rate": Vector2(10000.0, 400000.0), &"grip_front": Vector2(0.4, 1.8),
	&"grip_rear": Vector2(0.4, 1.8), &"peak_slip_ratio": Vector2(0.04, 0.4),
	&"peak_slip_angle_deg": Vector2(3.0, 20.0), &"idle_rpm": Vector2(0.0, 5000.0),
	&"redline_rpm": Vector2(3000.0, 20000.0), &"engine_brake_torque": Vector2(0.0, 60.0),
	&"shift_time": Vector2(0.0, 0.5), &"front_brake_torque": Vector2(50.0, 2000.0),
	&"rear_brake_torque": Vector2(50.0, 2000.0), &"drag_area": Vector2(0.2, 2.0),
}
const TORQUE_FACTOR_LIMITS: Vector2 = Vector2(0.5, 2.0)
const GEARING_FACTOR_LIMITS: Vector2 = Vector2(0.6, 1.6)
const SURFACE_FACTOR_LIMITS: Vector2 = Vector2(0.3, 2.0)

var model_id: StringName
var fitted: Dictionary[StringName, StringName] = {} ## slot -> part id
var paint: Dictionary[StringName, Color] = {} ## only the colours the player chose
var graphic: String = "" ## empty keeps whatever the bike and its parts give
var number: int = 0

var _model: BikeModel


static func stock(p_model_id: StringName) -> BikeBuild:
	return for_model(BikeCatalog.bike(p_model_id))


## For a model that is already in hand, including one that is not in the catalog.
static func for_model(model: BikeModel) -> BikeBuild:
	if model == null:
		return null
	var build := BikeBuild.new()
	build.model_id = model.id
	build._model = model
	build.number = model.look.number
	return build


func model() -> BikeModel:
	if _model != null and _model.id == model_id:
		return _model
	return BikeCatalog.bike(model_id)


func can_fit(part: BikePart) -> bool:
	var bike: BikeModel = model()
	if bike == null or part == null or not BikePart.SLOTS.has(part.slot):
		return false
	if bike.blocked_slots.has(part.slot):
		return false
	return part.categories.is_empty() or part.categories.has(StringName(bike.category))


func fit(part_id: StringName) -> bool:
	var part: BikePart = BikeCatalog.part(part_id)
	if not can_fit(part):
		return false
	fitted[part.slot] = part.id
	return true


func remove(slot: StringName) -> void:
	fitted.erase(slot)


func effective_spec() -> BikeSpec:
	var base: BikeSpec = model().spec
	var spec: BikeSpec = base.duplicate(true)
	var parts: Array[BikePart] = _fitted_parts()
	var values: Dictionary[StringName, float] = {}
	for key: StringName in LIMITS:
		values[key] = base.get(key)
	var torque: float = 1.0
	var gearing: float = 1.0
	var grip: Dictionary[StringName, float] = base.surface_grip.duplicate()

	for part: BikePart in parts:
		for key: StringName in part.multiply:
			if key == &"torque":
				torque *= part.multiply[key]
			elif key == &"gearing":
				gearing *= part.multiply[key]
			elif values.has(key):
				values[key] *= part.multiply[key]
		for surface: StringName in part.surface_grip:
			grip[surface] = grip.get(surface, 1.0) * part.surface_grip[surface]
	for part: BikePart in parts:
		for key: StringName in part.add:
			if values.has(key):
				values[key] += part.add[key]

	for key: StringName in LIMITS:
		spec.set(key, _limit(values[key], LIMITS[key], base.get(key)))
	# Values that only make sense relative to each other.
	spec.com_to_front = clampf(spec.com_to_front, 0.25 * spec.wheelbase, 0.75 * spec.wheelbase)
	spec.redline_rpm = maxf(spec.redline_rpm, spec.idle_rpm + 1000.0)

	torque = _limit(torque, TORQUE_FACTOR_LIMITS, 1.0)
	var curve: PackedVector2Array = base.torque_curve.duplicate()
	for i: int in curve.size():
		curve[i] = Vector2(curve[i].x, maxf(curve[i].y * torque, 0.0))
	spec.torque_curve = curve

	gearing = _limit(gearing, GEARING_FACTOR_LIMITS, 1.0)
	var ratios: PackedFloat32Array = base.overall_ratios.duplicate()
	for i: int in ratios.size():
		ratios[i] *= gearing
	spec.overall_ratios = ratios

	for surface: StringName in grip:
		grip[surface] = _limit(grip[surface], SURFACE_FACTOR_LIMITS, 1.0)
	spec.surface_grip = grip
	return spec


func effective_look() -> BikeLook:
	var bike: BikeModel = model()
	var look: BikeLook = bike.look.duplicate(true)
	for part: BikePart in _fitted_parts():
		for key: StringName in part.look:
			look.set(key, part.look[key])
	# Parts cannot know a bike's stock height, so the seat follows the change in rear travel.
	look.seat_height += effective_spec().rear_travel - bike.spec.rear_travel
	for key: StringName in PAINT_KEYS:
		if paint.has(key):
			look.set(key, Color(paint[key], 1.0))
	if GRAPHICS.has(graphic):
		look.graphic = graphic
	look.number = clampi(number, 0, MAX_NUMBER)
	return look


func price() -> int:
	var total: int = model().price
	for part: BikePart in _fitted_parts():
		total += part.price
	return total


## 0..10 scores for the garage screen. They compare builds; the simulation does not read them.
func ratings() -> Dictionary:
	var spec: BikeSpec = effective_spec()
	var look: BikeLook = effective_look()
	var mass: float = spec.total_mass()

	var grip: float = 0.0
	for surface: StringName in SURFACES:
		grip += spec.surface_grip.get(surface, 1.0)
	grip *= (spec.grip_front + spec.grip_rear) * 0.5 / SURFACES.size()

	var top_speed: float = 0.0
	for step: int in range(10, 181):
		var speed: float = step * 0.5
		if _drive_force(spec, speed) >= _resistance(spec, speed):
			top_speed = speed

	# Past this the front wheel lifts, so more drive does not help.
	var wheelie_limit: float = 9.81 * (spec.wheelbase - spec.com_to_front) / spec.com_height
	var acceleration: float = 0.0
	for speed: int in range(5, 36, 5):
		var surplus: float = _drive_force(spec, speed) - _resistance(spec, speed)
		acceleration += clampf(surplus / mass, 0.0, wheelie_limit) / 7.0

	var handling: float = 5.5 + (185.0 - mass) * 0.04 + (0.9 - spec.com_height) * 8.0 \
			+ (1.48 - spec.wheelbase) * 6.0 + (1.3 - spec.front_inertia - spec.rear_inertia) * 2.0 \
			+ (spec.rider_shift - 0.2) * 12.0 + (grip - 1.0) * 8.0

	var travel: float = (spec.front_travel + spec.rear_travel) * 0.5
	var into_bump: float = travel * (1.0 - spec.bump_stop_start)
	var energy: float = 0.5 * spec.spring_rate * travel * travel + spec.bump_stop_rate * into_bump * into_bump / 6.0
	var damping: float = spec.compression_damping + spec.rebound_damping
	var suspension: float = energy / mass * 1.5 + damping / mass * 0.25

	var brake_force: float = spec.front_brake_torque / spec.front_radius + spec.rear_brake_torque / spec.rear_radius
	var braking: float = brake_force / mass * 0.35 + grip * 3.0 - (spec.com_height - 0.9) * 4.0

	var guard: float = {"none": 0.0, "bash_plate": 1.2, "crash_bars": 2.0, "full": 3.5}.get(look.protection, 0.0)
	if look.wind == "hand_guards":
		guard += 0.5
	# How big a hit the springs can take for each kilogram of the bike as built, so bolted-on armour never
	# reads as weakness. A stiff spring with no travel counts for little.
	var toughness: float = 0.3 + spec.bike_mass * 0.02 + energy / model().spec.total_mass() * 0.7 + guard

	return {
		"speed": clampf(remap(top_speed, 20.0, 55.0, 0.0, 10.0), 0.0, 10.0),
		"acceleration": clampf(remap(acceleration, 1.0, 9.0, 0.0, 10.0), 0.0, 10.0),
		"handling": clampf(handling, 0.0, 10.0),
		"suspension": clampf(suspension, 0.0, 10.0),
		"braking": clampf(braking, 0.0, 10.0),
		"toughness": clampf(toughness, 0.0, 10.0),
	}


func to_dict() -> Dictionary:
	var parts: Dictionary = {}
	for part: BikePart in _fitted_parts():
		parts[String(part.slot)] = String(part.id)
	var colours: Dictionary = {}
	for key: StringName in PAINT_KEYS:
		if paint.has(key):
			colours[String(key)] = paint[key].to_html(false)
	return {"model": String(model_id), "parts": parts, "paint": colours, "graphic": graphic, "number": number}


## The data may be hostile or damaged: everything is checked, and whatever fails stays stock.
static func from_dict(data: Dictionary) -> BikeBuild:
	var build: BikeBuild = stock(_id_from(data.get("model")))
	if build == null:
		return null

	# Only known slots and colour keys are looked up, so oversized input costs nothing.
	var parts: Variant = data.get("parts")
	if parts is Dictionary:
		for slot: StringName in BikePart.SLOTS:
			var part: BikePart = BikeCatalog.part(_id_from(parts.get(String(slot))))
			if part != null and part.slot == slot and build.can_fit(part):
				build.fitted[slot] = part.id

	var colours: Variant = data.get("paint")
	if colours is Dictionary:
		for key: StringName in PAINT_KEYS:
			var text: Variant = colours.get(String(key))
			if text is String and text.length() <= 9 and Color.html_is_valid(text):
				build.paint[key] = Color(Color.html(text), 1.0)

	var saved_graphic: Variant = data.get("graphic")
	if saved_graphic is String and GRAPHICS.has(saved_graphic):
		build.graphic = saved_graphic

	var saved_number: Variant = data.get("number")
	if saved_number is int or saved_number is float:
		var value: float = saved_number
		if is_finite(value) and value >= 0.0 and value <= MAX_NUMBER and value == floorf(value):
			build.number = int(value)
	return build


static func _id_from(value: Variant) -> StringName:
	if (value is String or value is StringName) and String(value).length() <= 64:
		return StringName(value)
	return &""


## Fitted parts that are really allowed, in the order of BikePart.SLOTS.
func _fitted_parts() -> Array[BikePart]:
	var list: Array[BikePart] = []
	for slot: StringName in BikePart.SLOTS:
		var part: BikePart = BikeCatalog.part(fitted.get(slot, &""))
		if part != null and part.slot == slot and can_fit(part):
			list.append(part)
	return list


static func _limit(value: float, limits: Vector2, fallback: float) -> float:
	return clampf(value if is_finite(value) else fallback, limits.x, limits.y)


static func _drive_force(spec: BikeSpec, speed: float) -> float:
	var best: float = 0.0
	for ratio: float in spec.overall_ratios:
		var rpm: float = speed / spec.rear_radius * ratio * 60.0 / TAU
		if rpm <= spec.redline_rpm:
			best = maxf(best, _torque_at(spec.torque_curve, rpm) * ratio / spec.rear_radius)
	return best


static func _resistance(spec: BikeSpec, speed: float) -> float:
	return 0.5 * 1.2 * spec.drag_area * speed * speed + 0.02 * spec.total_mass() * 9.81


static func _torque_at(curve: PackedVector2Array, rpm: float) -> float:
	if curve.is_empty():
		return 0.0
	for i: int in range(1, curve.size()):
		if rpm <= curve[i].x and rpm >= curve[i - 1].x:
			return remap(rpm, curve[i - 1].x, curve[i].x, curve[i - 1].y, curve[i].y)
	return curve[0].y if rpm < curve[0].x else curve[curve.size() - 1].y
