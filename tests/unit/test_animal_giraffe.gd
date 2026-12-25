extends TestCase
## The giraffe: its agreed budgets, clips and ground speeds, and a real one's height. The checks every
## animal shares are in test_animal_zebra.gd.

const BUDGETS: Dictionary = {"near": 40000, "mid": 9000, "far": 1000, "vfar": 180}
const SPEEDS: Dictionary = {"idle": 0.0, "graze": 0.0, "alert": 0.0, "walk": 1.6, "trot": 3.2, "gallop": 12.0}


func test_agreed_budgets_clips_and_speeds() -> void:
	var info: Dictionary = AnimalModel.info("giraffe")
	for level: String in BUDGETS:
		check(int(info["levels"][level]) <= int(BUDGETS[level]), "giraffe %s: %d triangles" % [level, info["levels"][level]])
	for clip: String in SPEEDS:
		check(info["clips"].has(clip), "giraffe: clip %s" % clip)
		check_near(float(info["clips"][clip]["speed"]), SPEEDS[clip], 0.001, "giraffe: %s speed" % clip)


func test_as_tall_as_a_giraffe() -> void:
	var sizes: Dictionary = AnimalModel.info("giraffe")["sizes"]
	check_near(float(sizes["shoulder_height"]), 2.85, 0.12, "giraffe: withers")
	check_near(float(sizes["height"]), 4.55, 0.18, "giraffe: top of the head")
