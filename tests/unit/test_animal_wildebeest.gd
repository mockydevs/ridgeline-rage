extends TestCase
## What is agreed for the wildebeest; test_animal_zebra.gd checks everything every animal must do.


func test_budgets_clips_and_speeds() -> void:
	var info: Dictionary = AnimalModel.info("wildebeest")
	var budgets: Dictionary = {"near": 36000, "mid": 9000, "far": 900, "vfar": 150}
	for level: String in budgets:
		check(int(info["budgets"][level]) == int(budgets[level]), "wildebeest %s budget" % level)
	var speeds: Dictionary = {"walk": 1.3, "trot": 3.5, "gallop": 10.5}
	for clip: String in ["alert", "gallop", "graze", "idle", "trot", "walk"]:
		check(info["clips"].has(clip), "wildebeest: clip " + clip)
	for clip: String in speeds:
		check_near(float(info["clips"][clip]["speed"]), float(speeds[clip]), 0.001, "wildebeest: %s speed" % clip)
