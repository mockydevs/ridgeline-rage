extends TestCase
## The weather over a map: it dims the light, falls, and leaves everything as it was.


func test_a_shower_dims_the_day_and_gives_it_back() -> void:
	TimeOfDay.current = TimeOfDay.DAY
	var park := TestPark.new()
	tree.root.add_child(park)
	var air: Environment = (park.find_children("*", "WorldEnvironment", true, false)[0] as WorldEnvironment).environment
	var sun: DirectionalLight3D = park.find_children("*", "DirectionalLight3D", true, false)[0]
	var before: Array = [sun.light_energy, air.background_energy_multiplier, air.fog_enabled, air.fog_density, air.fog_light_color]
	var weather := RideWeather.new(park, &"lake", 3)
	tree.root.add_child(weather)
	weather.cycle.force_state(WeatherCycle.State.SHOWER, 900.0)
	for i: int in 40:
		weather.cycle.step(3.0)
	weather._process(0.016)
	check(sun.light_energy < before[0] * 0.4, "the sun still shines: %.2f" % sun.light_energy)
	check(weather._rain != null and weather._rain.emitting, "no rain falls")
	check(weather.cycle.weather_audio.rain_intensity > 0.5, "the rain is not heard")
	weather.indoors = true
	weather.cycle.step(0.1)
	weather._process(0.016)
	check(not weather._rain.emitting, "it rains indoors")
	check(weather.cycle.weather_audio.under_roof == 1.0, "the roof is not heard")
	# Another hour under the same weather.
	weather.let_go()
	check(is_equal_approx(sun.light_energy, before[0]), "the light was not given back for the change of hour")
	weather.take_up()
	weather._process(0.016)
	tree.root.remove_child(weather)
	var after: Array = [sun.light_energy, air.background_energy_multiplier, air.fog_enabled, air.fog_density, air.fog_light_color]
	check(after == before, "not as it was: %s, now %s" % [before, after])
	weather.free()
	tree.root.remove_child(park)
	park.free()
	await tree.process_frame


func test_a_ride_has_weather_and_the_sounds_of_the_place() -> void:
	var session := RideSession.new()
	tree.root.add_child(session)
	for i: int in 20:
		await tree.process_frame
	check(session.weather != null and session.weather.cycle.region == &"rift", "no weather")
	check(session.ambience != null and session.ambience.gain_of(&"birds") > 0.0, "no birds are heard by day")
	session.queue_free()
	await tree.physics_frame
	await tree.physics_frame
