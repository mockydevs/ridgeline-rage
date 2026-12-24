extends TestCase


func test_rises_and_is_told() -> void:
	var alarm := Alarm.new()
	var told: Array = []
	alarm.changed.connect(func(level: int) -> void: told.append(level))
	alarm.raise()
	alarm.raise(1, 4)
	alarm.raise(3)
	alarm.raise()
	check(alarm.level == Alarm.MOST and told == [1, 4, 5], "one, at least four, never over five: %s" % [told])


func test_falls_only_unseen() -> void:
	var alarm := Alarm.new()
	alarm.raise(2)
	for n: int in 590:
		alarm.step(0.1, false)
	check(alarm.level == 2, "not before a minute")
	alarm.step(0.1, true)
	for n: int in 590:
		alarm.step(0.1, false)
	check(alarm.level == 2, "being seen starts the minute again")
	for n: int in 20:
		alarm.step(0.1, false)
	check(alarm.level == 1, "then one step down")
	for n: int in 610:
		alarm.step(0.1, false)
	check(alarm.level == 0, "and the next after another minute")
	alarm.raise(5)
	alarm.clear()
	check(alarm.level == 0, "cleared at once")
