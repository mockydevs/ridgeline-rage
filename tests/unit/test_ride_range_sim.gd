extends TestCase


func test_simulation_keeps_wheelspin() -> void:
	var spun: int = 0
	for r: Dictionary in await RideHarness.launch_all(self, &"gravel", Bike.Assist.SIMULATION):
		if r["most_slip"] > 3.0:
			spun += 1
	check(spun >= 4, "only %d bikes can spin the rear in SIMULATION" % spun)
