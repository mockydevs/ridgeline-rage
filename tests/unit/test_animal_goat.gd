extends TestCase
## What is agreed for the goat; test_animal_zebra.gd checks everything every animal must do.


func test_budgets_and_clips() -> void:
	var info: Dictionary = AnimalModel.info("goat")
	var budgets: Dictionary = {"near": 26000, "mid": 6500, "far": 900, "vfar": 150}
	for level: String in budgets:
		check(int(info["budgets"][level]) == int(budgets[level]), "goat %s budget" % level)
	for clip: String in ["alert", "gallop", "graze", "idle", "trot", "walk"]:
		check(info["clips"].has(clip), "goat: clip " + clip)


func test_a_goat_is_much_smaller_than_a_cow() -> void:
	var goat: float = float(AnimalModel.info("goat")["sizes"]["shoulder_height"]) * float(WildAnimal.KINDS["goat"]["size"])
	var cow: float = float(AnimalModel.info("cow")["sizes"]["shoulder_height"]) * float(WildAnimal.KINDS["cow"]["size"])
	check(goat > 0.55 and goat < 0.75, "a goat stands %.2f m high" % goat)
	check(cow > 1.1 and cow < 1.4, "a cow stands %.2f m high to the top of its hump" % cow)
