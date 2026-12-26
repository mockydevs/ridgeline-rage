extends TestCase
## What is agreed for the Cape buffalo; test_animal_zebra.gd checks everything every animal must do.


func test_budgets_clips_and_speeds() -> void:
	var info: Dictionary = AnimalModel.info("buffalo")
	var budgets: Dictionary = {"near": 36000, "mid": 9000, "far": 900, "vfar": 150}
	for level: String in budgets:
		check(int(info["budgets"][level]) == int(budgets[level]), "buffalo %s budget" % level)
	for clip: String in ["alert", "gallop", "graze", "idle", "trot", "walk"]:
		check(info["clips"].has(clip), "buffalo: clip " + clip)
	var speeds: Dictionary = {"walk": 1.1, "trot": 3.3, "gallop": 11.0}
	for clip: String in speeds:
		check_near(float(info["clips"][clip]["speed"]), float(speeds[clip]), 0.001, "buffalo: %s speed" % clip)
