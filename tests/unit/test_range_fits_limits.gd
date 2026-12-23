extends TestCase
## The bike range, the customization limits and the online checks are written separately.
## These tests fail when one of them outgrows another.


## Highest speed drag allows on the flat, or the geared limit if that is lower.
func _top_speed(spec: BikeSpec) -> float:
	var box := Drivetrain.new(spec)
	var v: float = 0.0
	for i: int in 120 * 90:
		var push: float = box.step(1.0 / 120.0, 1.0, false, false, v / spec.rear_radius) / spec.rear_radius
		push = minf(push, 0.9 * 9.81 * spec.total_mass())
		v += (push - 0.6 * spec.drag_area * v * v - 0.02 * 9.81 * spec.total_mass()) / spec.total_mass() / 120.0
	return v


## Every stock bike, and each with the parts that make it fastest.
func test_fastest_builds_pass_the_online_speed_check() -> void:
	var fastest: float = 0.0
	for model: BikeModel in BikeCatalog.bikes():
		var build: BikeBuild = BikeBuild.stock(model.id)
		for id: StringName in [&"engine_bigbore", &"engine_surge", &"gear_longlegs", &"wind_fullscreen", &"wind_rally", &"bar_tuck", &"fender_close"]:
			build.fit(id)
		var speed: float = maxf(_top_speed(model.spec), _top_speed(build.effective_spec()))
		fastest = maxf(fastest, speed)
		var a := BikeState.new()
		var b := BikeState.new()
		b.tick = 4
		a.linear_velocity = Vector3(speed * 1.15, 0, 0) # downhill
		b.linear_velocity = a.linear_velocity
		b.position = a.linear_velocity * 4.0 / 120.0
		check(MovementCheck.new().check(a, b) == &"ok", "%s at %.0f km/h is honest" % [model.id, speed * 1.15 * 3.6])
	print("     fastest build: %.0f km/h on the flat" % (fastest * 3.6))


func test_customization_limits_leave_every_bike_alone() -> void:
	for model: BikeModel in BikeCatalog.bikes():
		var spec: BikeSpec = BikeBuild.stock(model.id).effective_spec()
		for key: StringName in BikeBuild.LIMITS:
			check_near(spec.get(key), model.spec.get(key), 0.0001, "%s %s" % [model.id, key])


func test_suspension_parts_work_in_full_on_every_bike() -> void:
	for model: BikeModel in BikeCatalog.bikes():
		for part: BikePart in BikeCatalog.parts(&"suspension"):
			var build: BikeBuild = BikeBuild.stock(model.id)
			if not build.fit(part.id):
				continue
			var wanted: float = model.spec.spring_rate * part.multiply.get(&"spring_rate", 1.0)
			check_near(build.effective_spec().spring_rate, wanted, 1.0, "%s with %s" % [model.id, part.id])
