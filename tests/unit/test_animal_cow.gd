extends TestCase
## What is agreed for the zebu cow; test_animal_zebra.gd checks everything every animal must do.


func test_budgets_clips_and_speeds() -> void:
	var info: Dictionary = AnimalModel.info("cow")
	var budgets: Dictionary = {"near": 28000, "mid": 7000, "far": 900, "vfar": 150}
	for level: String in budgets:
		check(int(info["budgets"][level]) == int(budgets[level]), "cow %s budget" % level)
	for clip: String in ["alert", "gallop", "graze", "idle", "trot", "walk"]:
		check(info["clips"].has(clip), "cow: clip " + clip)


func test_cattle_are_used_to_people() -> void:
	var cow: Dictionary = WildGroup.HERDS["cow"]
	for kind: String in WildGroup.HERDS:
		if not CountryTown.HERDED.has(kind) and WildGroup.HERDS[kind].has("foot"):
			check(float(cow["foot"][0]) < float(WildGroup.HERDS[kind]["foot"][0]), "somebody on foot may come nearer to a cow than to a %s" % kind)
	check(float(WildAnimal.KINDS["cow"]["size"]) < 1.0, "the model is made on the buffalo's joints, a cow is smaller")
