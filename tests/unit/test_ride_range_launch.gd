extends TestCase


func test_standard_launch_on_hardpack() -> void:
	var results: Array[Dictionary] = await RideHarness.launch_all(self, &"hardpack", Bike.Assist.STANDARD)
	check(results.size() == 12, "expected the twelve bikes")
	var speed: Dictionary = {}
	for r: Dictionary in results:
		var name: String = r["name"]
		speed[name] = r["kmh"]
		check(not r["crashed"], "%s crashed" % name)
		check(r["downshifts"] == 0, "%s shifted down while accelerating: %s" % [name, r["gears"]])
		if r["kw"] > 30.0:
			check(r["kmh"] > 80.0, "%s only %.0f km/h after 5 s" % [name, r["kmh"]])
		check(r["median_slip"] < 3.0, "%s slips x%.1f" % [name, r["median_slip"]])
		check(r["loaded_share"] > 0.6, "%s front loaded only %.0f%%" % [name, r["loaded_share"] * 100.0])
		# Neutral weight: at most a low, short wheelie.
		check(r["pitch"] < 8.0, "%s pitched %.1f deg" % [name, r["pitch"]])
		check(r["longest_up"] * RideHarness.DT < 1.5, "%s front up %.1f s" % [name, r["longest_up"] * RideHarness.DT])
	check(speed["marsabit_900"] > speed["kongoni_240"], "marsabit not faster than kongoni")
	check(speed["tsavo_1000"] > speed["kongoni_240"], "tsavo not faster than kongoni")
