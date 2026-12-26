extends TestCase
## The mission runner and its save, played by a scripted player with no world round them.

const REAL: String = "res://data/story/kisumu"
const PATH: String = "user://test_chapter_save.json"
const DT: float = 1.0 / 30.0
const WALK: float = 2.0 ## m/s

var _heard: PackedStringArray = []


func _fresh(path: String = PATH) -> ChapterSave:
	for file: String in [path, path + ".bad", path + ".tmp"]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)
	return ChapterSave.new(path)


func _runner(save: ChapterSave) -> ChapterRunner:
	var runner := ChapterRunner.new(ChapterData.load_folder(REAL), save)
	_heard = []
	runner.item_taken.connect(func(what: String) -> void: _heard.append("took " + what))
	runner.item_handed.connect(func(what: String) -> void: _heard.append("handed " + what))
	runner.item_put.connect(func(what: String, _at: Vector3) -> void: _heard.append("put " + what))
	runner.mission_won.connect(func(money: int) -> void: _heard.append("won %d" % money))
	runner.mission_lost.connect(func(reason: StringName) -> void: _heard.append("lost " + reason))
	return runner


## Walks to what the step is about, presses F when offered and gives the wanted answers. Stops when
## `until` is the step, or the run is over.
func _play(runner: ChapterRunner, world: ChapterWorld, picks: Dictionary, until: String = "") -> float:
	var took: float = 0.0
	while runner.state == ChapterRunner.State.ACTIVE and runner.step_id != until and took < 900.0:
		var step: Dictionary = runner.current()
		var to: String = ""
		match step["kind"]:
			"go":
				to = step["at"]
			"talk":
				to = runner.data.people[step["who"]]["home"]
			"carry":
				to = step["from"] if runner.holding.is_empty() else step["at"]
		if to != "" and not runner.talking:
			var spot: Vector2 = runner.data.spot(to)
			world.position = world.position.move_toward(Vector3(spot.x, 0.0, spot.y), WALK * DT)
		runner.step(DT, world)
		took += DT
		if runner.step_id == until:
			break
		if not runner.offer().is_empty():
			runner.act()
		if not runner.answers().is_empty():
			check(runner.pick(int(picks.get(runner.step_id, 0)) + 1), "answer at %s" % runner.step_id)
	return took


func _at_pier() -> ChapterWorld:
	var world := ChapterWorld.new()
	world.position = Vector3(-828.0, 1.1, 460.5)
	return world


func test_eat_first_won_paying_at_once() -> void:
	var save: ChapterSave = _fresh()
	var runner: ChapterRunner = _runner(save)
	var goals: PackedStringArray = []
	runner.goal_changed.connect(func(text: String) -> void: goals.append(text))
	check(runner.start("eat_first"), "starts")
	check(goals.size() == 1 and goals[0] == runner.goal and goals[0] != "", "first goal line")
	var took: float = _play(runner, _at_pier(), {"plate": 0})
	check(runner.state == ChapterRunner.State.WON, "won, at %s" % runner.step_id)
	check(_heard == PackedStringArray(["took crate", "handed crate", "won 300"]), "heard %s" % _heard)
	check(save.is_won("eat_first") and save.memory["paid_mama"] == true, "remembered")
	check(save.given == 300 and save.taken == 150, "money %d %d" % [save.given, save.taken])
	check_between(took, 90.0, 300.0, "seconds of walking and talking")
	check(not runner.start("eat_first"), "not twice")


func test_eat_first_won_paying_later() -> void:
	var save: ChapterSave = _fresh()
	var runner: ChapterRunner = _runner(save)
	runner.start("eat_first")
	_play(runner, _at_pier(), {"plate": 1}, "report")
	var world := _at_pier()
	var spot: Vector2 = runner.data.spot("fish_seller")
	world.position = Vector3(spot.x, 0.0, spot.y)
	runner.step(DT, world)
	check(runner.offer() == [ChapterRunner.OFFER, "F: talk to Mama Akinyi"], "offer %s" % [runner.offer()])
	runner.act()
	runner.act() # over the one line
	check(runner.answers().size() == 2 and runner.answers()[0].contains("150"), "only what is owed: %s" % runner.answers())
	runner.answer(1)
	_play(runner, world, {})
	check(runner.state == ChapterRunner.State.WON, "won")
	check(save.memory["paid_mama"] == false and save.taken == 0 and _heard[-1] == "won 300", "still owed: %s" % _heard)


func test_lost_by_time_and_tried_again_from_the_save_step() -> void:
	var save: ChapterSave = _fresh()
	var runner: ChapterRunner = _runner(save)
	runner.start("eat_first")
	var world := _at_pier()
	_play(runner, world, {"plate": 0}, "carry")
	check(save.checkpoint.get("step") == "carry", "save step kept: %s" % save.checkpoint)
	for n: int in 250 * 30:
		runner.step(DT, world)
	check(runner.state == ChapterRunner.State.LOST, "lost, at %s" % runner.step_id)
	check(_heard == PackedStringArray(["lost time"]), "heard %s" % _heard)
	check(not save.is_won("eat_first") and save.taken == 150, "settled at the save step")
	check(runner.try_again(), "again")
	check(runner.step_id == "carry" and runner.taken == 0 and runner.memory["paid_mama"] == true, "from the save step")
	_play(runner, world, {})
	check(runner.state == ChapterRunner.State.WON and save.taken == 150, "won, charged once: %d" % save.taken)


func test_carrying_is_dropped_and_picked_up_again() -> void:
	var runner: ChapterRunner = _runner(_fresh())
	runner.start("eat_first")
	var world := _at_pier()
	_play(runner, world, {}, "carry")
	var from: Vector2 = runner.data.spot("fish_stall")
	world.position = Vector3(from.x, 0.0, from.y)
	runner.step(DT, world)
	check(runner.act() and runner.holding == "crate", "picked up")
	world.position.x -= 5.0
	world.mode = &"bike"
	runner.step(DT, world)
	check(runner.holding == "" and runner.lies_at == world.position and _heard[-1] == "put crate", "put down on the way")
	check(runner.offer().is_empty(), "not from the bike")
	world.mode = &"foot"
	runner.step(DT, world)
	check(runner.act() and runner.holding == "crate", "picked up again")


func test_give_up_and_start_over() -> void:
	var runner: ChapterRunner = _runner(_fresh())
	runner.start("eat_first")
	runner.give_up()
	check(runner.state == ChapterRunner.State.LOST and _heard == PackedStringArray(["lost gave_up"]), "given up")
	check(runner.try_again() and runner.step_id == "arrive", "from the beginning, no save step yet")


func test_saving_and_loading_keeps_what_is_remembered() -> void:
	var save: ChapterSave = _fresh()
	var runner: ChapterRunner = _runner(save)
	runner.start("eat_first")
	_play(runner, _at_pier(), {"plate": 1}, "carry")
	# Quit in the middle: the next game goes on at the save step.
	var half: ChapterSave = ChapterSave.new(PATH)
	check(half.load_from_disk() == OK, "read")
	var again: ChapterRunner = _runner(half)
	again.start("eat_first")
	check(again.step_id == "carry" and again.memory["paid_mama"] == false, "goes on where it was")
	_play(again, _at_pier(), {"report": 0})
	var after: ChapterSave = ChapterSave.new(PATH)
	check(after.load_from_disk() == OK, "read again")
	check(after.won == ["eat_first"] and after.memory["paid_mama"] == true, "won and remembered: %s" % after.memory)
	check(after.given == 300 and after.taken == 150 and after.checkpoint.is_empty(), "money kept")
	_fresh()


func test_a_broken_save_is_kept_aside() -> void:
	for text: String in ["{\"version\": 1, ", "[]", "{\"version\": 9}", ""]:
		_fresh()
		var out := FileAccess.open(PATH, FileAccess.WRITE)
		out.store_string(text)
		out.close()
		var save := ChapterSave.new(PATH)
		check(save.load_from_disk() == ERR_FILE_CORRUPT, "seen as broken: %s" % text)
		check(save.won.is_empty() and FileAccess.file_exists(PATH + ".bad"), "kept aside: %s" % text)
	_fresh()
	var odd := FileAccess.open(PATH, FileAccess.WRITE)
	odd.store_string("{\"version\": 1, \"won\": [3, \"a\"], \"memory\": {\"x\": [1], \"y\": true}, \"given\": \"lots\", \"checkpoint\": {\"mission\": 4}}")
	odd.close()
	var save := ChapterSave.new(PATH)
	check(save.load_from_disk() == OK, "readable")
	check(save.won == ["a"] and save.memory.keys() == ["y"] and save.given == 0 and save.checkpoint.is_empty(), "only what is sound")
	_fresh()


## A mission with one step of a kind, then won or, by way of its lose step, lost.
func _one(step: Dictionary) -> ChapterRunner:
	var data := ChapterData.new()
	data.places = {"a": {"at": [0, 0]}, "b": {"at": [100, 0]}}
	data.people = {"p": {"name": "P", "home": "a"}}
	step["next"] = "won"
	data.missions = {"m": {"needs": [], "pay": 0, "start": "s", "steps": {
		"s": step, "won": {"kind": "end", "result": "won"}}}}
	var runner := ChapterRunner.new(data, ChapterSave.new(""))
	runner.start("m")
	return runner


func _run(runner: ChapterRunner, world: ChapterWorld, seconds: float) -> void:
	for n: int in ceili(seconds / DT):
		runner.step(DT, world)


func test_ride_with() -> void:
	for rough: bool in [false, true]:
		var runner: ChapterRunner = _one({"kind": "ride_with", "who": "p", "at": "b", "least": 0.5})
		var world := ChapterWorld.new()
		world.mode = &"bike"
		world.comfort = BikeComfortMeter.new()
		_run(runner, world, DT)
		check(runner.act() and runner.holding == "p", "taken along")
		world.comfort.brake_decel_mps2 = 12.0 if rough else 2.0
		world.speed = 10.0
		world.position = Vector3(100.0, 0.0, 0.0)
		_run(runner, world, 8.0)
		check(runner.state == (ChapterRunner.State.LOST if rough else ChapterRunner.State.ACTIVE), "rough %s: comfort %.2f" % [rough, runner.comfort])
		if not rough:
			world.speed = 0.0
			_run(runner, world, 0.1)
			check(runner.state == ChapterRunner.State.WON and runner.comfort == 1.0, "delivered")


func test_follow() -> void:
	var step: Dictionary = {"kind": "follow", "who": "p", "near": 4.0, "far": 20.0, "route": ["a", "b"], "lost_s": 3.0}
	for gap: float in [30.0, 1.0]:
		var runner: ChapterRunner = _one(step.duplicate())
		var world := ChapterWorld.new()
		world.people["p"] = Vector3(gap, 0.0, 0.0)
		_run(runner, world, 2.5)
		check(runner.state == ChapterRunner.State.ACTIVE, "a moment is allowed at %.0f m" % gap)
		_run(runner, world, 1.0)
		check(runner.state == ChapterRunner.State.LOST, "lost at %.0f m" % gap)
	var runner: ChapterRunner = _one(step.duplicate())
	var world := ChapterWorld.new()
	world.people["p"] = Vector3(100.0, 0.0, 0.0)
	world.position = Vector3(90.0, 0.0, 0.0)
	_run(runner, world, 4.0)
	check(runner.state == ChapterRunner.State.WON, "followed to the end")


func test_catch_and_wait() -> void:
	var runner: ChapterRunner = _one({"kind": "catch", "who": "p", "within": 1.5, "limit_s": 5.0})
	var world := ChapterWorld.new()
	world.people["p"] = Vector3(10.0, 0.0, 0.0)
	_run(runner, world, 1.0)
	world.position = Vector3(9.0, 0.0, 0.0)
	_run(runner, world, 0.1)
	check(runner.state == ChapterRunner.State.WON, "caught")
	runner = _one({"kind": "catch", "who": "p", "within": 1.5, "limit_s": 5.0})
	world.position = Vector3.ZERO
	_run(runner, world, 5.5)
	check(runner.state == ChapterRunner.State.LOST, "got away")
	runner = _one({"kind": "wait", "hour": "dusk"})
	_run(runner, world, 1.0)
	check(runner.state == ChapterRunner.State.ACTIVE, "not yet")
	world.hour = &"dusk"
	_run(runner, world, 0.1)
	check(runner.state == ChapterRunner.State.WON, "dusk")


func _talk(answers: Array, lines: Array = []) -> ChapterRunner:
	var data := ChapterData.new()
	data.places = {"a": {"at": [0, 0]}}
	data.people = {"p": {"name": "P", "home": "a"}}
	data.missions = {"m": {"needs": [], "pay": 0, "start": "s", "steps": {
		"s": {"kind": "talk", "who": "p", "lines": lines, "answers": answers},
		"b": {"kind": "branch", "ways": [{"needs": {"way": "left"}, "next": "won"}], "next": "lost"},
		"won": {"kind": "end", "result": "won"}, "lost": {"kind": "end", "result": "lost"}}}}
	var runner := ChapterRunner.new(data, ChapterSave.new(""))
	runner.start("m")
	return runner


func test_branch_lines_with_needs_and_an_empty_purse() -> void:
	for way: String in ["left", "right"]:
		var runner: ChapterRunner = _talk([{"say": "Go.", "next": "b", "remember": {"way": way}}])
		_run(runner, ChapterWorld.new(), DT)
		runner.act()
		runner.answer(0)
		_run(runner, ChapterWorld.new(), 0.1)
		check(runner.state == (ChapterRunner.State.WON if way == "left" else ChapterRunner.State.LOST), "branch %s" % way)
	var runner: ChapterRunner = _talk([{"say": "Buy.", "next": "won", "money": -50}, {"say": "No.", "next": "lost"}],
			[["p", "Not for you.", "rich"], ["p", "Karibu."]])
	runner.purse = 20
	_run(runner, ChapterWorld.new(), DT)
	runner.act()
	check(runner.words == "Karibu.", "a line whose needs are not met is left out: %s" % runner.words)
	runner.act()
	check(runner.answers() == PackedStringArray(["Buy. (not enough money: you have 20)", "No."]), "shown: %s" % runner.answers())
	check(runner.unaffordable() == PackedInt32Array([0]), "greyed")
	check(not runner.pick(1) and runner.state == ChapterRunner.State.ACTIVE, "but not picked")
	runner.purse = 50
	check(runner.pick(1), "with the money it is")


func test_a_measured_ride() -> void:
	for rough: bool in [false, true]:
		var data := ChapterData.new()
		data.places = {"b": {"at": [50, 0]}}
		data.missions = {"m": {"needs": [], "pay": 0, "start": "s", "steps": {
			"s": {"kind": "go", "at": "b", "within": 3, "by": "bike", "gentle": {"least": 0.7, "else": "lost"}, "next": "won"},
			"won": {"kind": "end", "result": "won"}, "lost": {"kind": "end", "result": "lost"}}}}
		var runner := ChapterRunner.new(data, ChapterSave.new(""))
		runner.start("m")
		var world := ChapterWorld.new()
		world.mode = &"bike"
		world.comfort = BikeComfortMeter.new()
		world.comfort.brake_decel_mps2 = 12.0 if rough else 1.0
		_run(runner, world, 6.0)
		world.position.x = 50.0
		_run(runner, world, 0.2)
		check(runner.state == (ChapterRunner.State.LOST if rough else ChapterRunner.State.WON), "rough %s: %.2f" % [rough, runner.comfort])


func test_a_passenger_starts_unshaken() -> void:
	var runner: ChapterRunner = _one({"kind": "ride_with", "who": "p", "at": "b", "least": 0.5})
	runner.comfort = 0.1
	runner._enter("s")
	check(runner.comfort == 1.0, "an earlier rough ride is not this one's")


func test_the_clock_stands_while_one_talks() -> void:
	var runner: ChapterRunner = _talk([{"say": "Go.", "next": "won"}], [["p", "A long line."], ["p", "Another one."]])
	runner.current()["limit_s"] = 1.0
	var world := ChapterWorld.new()
	_run(runner, world, 0.5)
	runner.act()
	_run(runner, world, 20.0)
	check(runner.state == ChapterRunner.State.ACTIVE and runner.step_id == "s", "no time runs out mid talk")
	check(not runner.can_pay(5) and not runner.can_pay(-1), "no answer, nothing to pay")
	check(runner.answer(0), "answered")


func test_f_hurries_the_last_words_and_an_end_without_words() -> void:
	var runner: ChapterRunner = _one({"kind": "wait", "seconds": 0.1})
	var end: Dictionary = runner.data.missions["m"]["steps"]["won"]
	end["lines"] = [["p", "One."], ["p", "Two."]]
	var world := ChapterWorld.new()
	_run(runner, world, 0.2)
	check(runner.offer().size() == 2 and runner.act() and runner.words == "Two.", "the next line")
	check(runner.act(), "and past it")
	_run(runner, world, DT)
	check(runner.state == ChapterRunner.State.WON, "over")
	runner = _one({"kind": "wait", "seconds": 0.1})
	_run(runner, world, 0.2)
	check(runner.state == ChapterRunner.State.WON, "an end without lines ends at once")


func test_a_save_never_counts_below_nothing() -> void:
	var save := ChapterSave.new("")
	save.win("m", {}, -50, -5)
	check(save.given == 0 and save.taken == 0, "given %d, taken %d" % [save.given, save.taken])
