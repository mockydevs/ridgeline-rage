extends TestCase


func test_standard_launch_on_gravel() -> void:
	for r: Dictionary in await RideHarness.launch_all(self, &"gravel", Bike.Assist.STANDARD):
		check(not r["crashed"], "%s crashed" % r["name"])
		check(r["downshifts"] == 0, "%s shifted down: %s" % [r["name"], r["gears"]])
		check(r["median_slip"] < 3.0, "%s slips x%.1f" % [r["name"], r["median_slip"]])
		check(r["kmh"] > 35.0, "%s bogs down at %.0f km/h" % [r["name"], r["kmh"]])
