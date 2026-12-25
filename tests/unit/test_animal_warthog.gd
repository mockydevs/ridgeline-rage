extends TestCase
## What is agreed for the warthog; test_animal_zebra.gd checks everything every animal must do.


func test_budgets_clips_and_speeds() -> void:
	var info: Dictionary = AnimalModel.info("warthog")
	var budgets: Dictionary = {"near": 36000, "mid": 9000, "far": 900, "vfar": 150}
	for level: String in budgets:
		check(int(info["budgets"][level]) == int(budgets[level]), "warthog %s budget" % level)
	for clip: String in ["alert", "dead", "fall", "flee", "graze", "hit", "idle", "trot", "walk"]:
		check(info["clips"].has(clip), "warthog: clip " + clip)
	var speeds: Dictionary = {"walk": 1.0, "trot": 3.0, "flee": 11.0}
	for clip: String in speeds:
		check_near(float(info["clips"][clip]["speed"]), float(speeds[clip]), 0.001, "warthog: %s speed" % clip)
	check(float(info["clips"]["flee"]["stride"]) > 2.0, "warthog: metres a cycle of the run")


func test_what_the_hunt_needs() -> void:
	var info: Dictionary = AnimalModel.info("warthog")
	for clip: String in ["hit", "fall"]:
		check(bool(info["clips"][clip].get("once", false)), "warthog: %s plays once" % clip)
	check(info["clips"]["hit"]["into"] == "flee", "warthog: the stumble ends in the run")
	check(info["clips"]["fall"]["into"] == "dead", "warthog: the fall ends lying still")
	check_near(float(info["clips"]["fall"]["seconds"]), 1.2, 0.01, "warthog: fall length")
	check_near(float(info["standing_height"]), 0.68, 0.001, "warthog: standing height")
	check((info["carry"] as Array).size() == 3, "warthog: where a hand takes hold")
