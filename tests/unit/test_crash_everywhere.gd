extends TestCase
## Every bike is crashed on real ground, from the hill to the rocks, and its rider always rides again.
## Set CRASHES_PER_BIKE=5 for the full 60 the plan asks for before a milestone.

const Lab = preload("res://tests/unit/crash_lab.gd")


func test_nobody_is_ever_stuck() -> void:
	var each: int = maxi(1, OS.get_environment("CRASHES_PER_BIKE").to_int())
	var number: int = 0
	var crashed: int = 0
	var walked: int = 0
	var slowest: float = 0.0
	var gap: float = 0.0
	for model: BikeModel in BikeCatalog.bikes():
		number += 1
		for outcome: Lab.Outcome in await Lab.run(tree, model.id, each, number):
			check(outcome.finite, outcome.label + ": positions stay finite")
			if not outcome.crashed:
				continue
			crashed += 1
			walked += int(outcome.walked)
			slowest = maxf(slowest, outcome.seconds)
			gap = maxf(gap, outcome.gap)
			check(outcome.ended, outcome.label + ": rides again")
			check(not outcome.fell_again, outcome.label + ": stays up afterwards")
			check(outcome.on_ground, outcome.label + ": is back on the ground")
			check(outcome.deepest < 0.3, "%s: rider sank %.2f m into the ground" % [outcome.label, outcome.deepest])
			check(outcome.highest < 6.0, "%s: bike flew %.1f m up" % [outcome.label, outcome.highest])
	print("  %d crashes, %d walked back, slowest %.1f s, joints apart by at most %.0f mm" % [crashed, walked, slowest, gap * 1000.0])
	check(crashed >= number * each * 0.8, "most throws end in a crash: %d" % crashed)
	check(walked >= crashed * 0.8, "being put back on the bike is the exception: %d of %d walked" % [walked, crashed])
