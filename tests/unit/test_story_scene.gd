extends TestCase
## Mission 1 in the real lake session, from coming ashore to the pay, played by a walker that only has
## what a player has: the way it goes, F and the numbers. The first test robot.

const DT: float = 1.0 / 120.0

var _lake: LakeSession
var _stuck: float = 0.0
var _round: float = 0.0
var _side: float = 1.0
var _from := Vector3.ZERO


class Spot:
	var at: Vector3
	var group: int
	func _init(where: Vector3, with: int) -> void:
		at = where
		group = with


func _ashore() -> LakeSession:
	_lake = LakeSession.new()
	_lake.sampling = false
	tree.root.add_child(_lake)
	await physics_steps(60)
	_lake.life.process_mode = Node.PROCESS_MODE_DISABLED
	return _lake


func _leave_shore() -> void:
	_lake.free()
	_lake = null


## One step of the player: towards a place, round what stands in the way.
func _walk_to(target: Vector3) -> void:
	var way: Vector3 = target - _lake.walker.global_position
	way.y = 0.0
	var yaw: float = atan2(-way.x, -way.z)
	_stuck += DT
	_round -= DT
	if _stuck >= 0.7:
		if _lake.walker.global_position.distance_to(_from) < 0.4:
			_round = 0.7
			_side = -_side
		_from = _lake.walker.global_position
		_stuck = 0.0
	if _round > 0.0:
		yaw += 1.3 * _side
	_lake._yaw = yaw
	_lake.wish.move = Vector2(0.0, 1.0) if way.length() > 0.5 else Vector2.ZERO
	_lake.wish.run = way.length() > 4.0


## Plays until the step `until` or until the run is over. picks: step -> answer, from 1.
func _play(picks: Dictionary, until: String = "", seconds: float = 240.0) -> void:
	var story: StoryScene = _lake.chapter
	var runner: ChapterRunner = story.runner
	for n: int in int(seconds / DT):
		if runner.state in [ChapterRunner.State.WON, ChapterRunner.State.LOST] or runner.step_id == until:
			break
		_lake.wish.move = Vector2.ZERO
		var offered: Array = _lake.offer()
		if runner.talking:
			if n % 120 == 60:
				if runner.answers().is_empty():
					_lake.wish.act = true
				else:
					_lake.wish.pick = int(picks.get(runner.step_id, 1))
		elif not offered.is_empty() and offered[0] == ChapterRunner.OFFER:
			_lake.wish.act = n % 30 == 0
		elif runner.state == ChapterRunner.State.ACTIVE and story._target() != Vector3.INF:
			_walk_to(story._target())
		await tree.physics_frame
	_lake.wish.move = Vector2.ZERO
	_lake.wish.act = false
	_lake.wish.pick = 0


func _mama_is_at_her_stall() -> void:
	var story: StoryScene = _lake.chapter
	check(story.here() and story.people.has("margin_writer") and story.people.has("crossing_hand"), "Mama Akinyi and Omondi are there")
	var yards: TownYards = _lake.map.get_node("Yards")
	var at: Vector3 = story.people["margin_writer"].person.global_position
	var behind: bool = false
	for stall: Transform3D in yards.stalls:
		behind = behind or (stall * MarketStall.SELLER).distance_to(at) < 0.5
	check(behind and at.distance_to(Landings.ALL["kisumu"]["stand"]) < 45.0, "behind a stall by the landing: %s" % at)
	for post: Dictionary in yards.posts:
		check((post["at"] as Vector3).distance_to(at) > 0.6, "no seller of the town stands in her")
	for person: Person in _lake.folk.people + _lake.town.people:
		check(not person.visible or person.global_position.distance_to(at) > 0.5, "nobody in her")


## Walks to the seat, sits down, eats and hears her there.
func _meal(picks: Dictionary) -> void:
	var story: StoryScene = _lake.chapter
	var walker: Walker = _lake.walker
	var mama: NamedPerson = story.people["margin_writer"]
	var tables := _lake.map.get_node("EatingPlace") as EatingPlace
	check(tables.has_seat(), "a seat is kept for the player")
	check(story.hud.line.text.begins_with("Sit down and eat"), "told to sit down: %s" % story.hud.line.text)
	# Round the tables to behind the bench, as somebody does who sees them.
	var behind: Vector3 = story._seat * Vector3(0.0, 0.0, 1.1)
	for n: int in int(40.0 / DT):
		if Vector2(behind.x - walker.global_position.x, behind.z - walker.global_position.z).length() < 0.6:
			break
		_walk_to(behind)
		await tree.physics_frame
	for n: int in int(40.0 / DT):
		if story.sits():
			break
		var offered: Array = _lake.offer()
		if not offered.is_empty() and offered[0] == ChapterRunner.OFFER:
			check(offered[1] == "F: sit down", "offered: %s" % offered[1])
			_lake.wish.move = Vector2.ZERO
			_lake.wish.act = true
		else:
			_walk_to(story._target())
		await tree.physics_frame
	_lake.wish.move = Vector2.ZERO
	await physics_steps(30)
	check(story.sits() and walker.person.sitting and walker.held and Diner.of(walker.person) != null, "sat down to a plate")
	var at: Vector3 = walker.global_position
	_lake.wish.move = Vector2(0.0, 1.0)
	_lake.wish.hit = true
	await physics_steps(240)
	_lake.wish.move = Vector2.ZERO
	check(walker.global_position.distance_to(at) < 0.05 and story.runner.step_id == "boat", "stays on the bench while eating")
	await _play(picks, "plate")
	check(story.sits() and not mama.walking() and mama.person.global_position.distance_to(at) < 1.8,
			"Mama has come to the table: %.1f m" % mama.person.global_position.distance_to(at))
	for n: int in int(30.0 / DT):
		if not story.sits():
			break
		if n % 120 == 60 and story.runner.talking:
			if story.runner.answers().is_empty():
				_lake.wish.act = true
			else:
				_lake.wish.pick = int(picks.get(story.runner.step_id, 1))
		await tree.physics_frame
		_lake.wish.act = false
		_lake.wish.pick = 0
	check(not walker.held and not walker.person.sitting and _lake.mode == LakeSession.Mode.WALK, "up again")
	# Out past the posts before turning for the stall, as somebody does who sees them.
	for out: Vector3 in [story._seat * Vector3(0.0, 0.0, 1.8), story._seat * Vector3(-3.0, 0.0, 1.8)]:
		for n: int in int(20.0 / DT):
			if Vector2(out.x - walker.global_position.x, out.z - walker.global_position.z).length() < 0.6:
				break
			_walk_to(out)
			await tree.physics_frame
	_lake.wish.move = Vector2.ZERO


func _run_whole(pay_now: bool) -> void:
	await _ashore()
	var story: StoryScene = _lake.chapter
	var runner: ChapterRunner = story.runner
	_mama_is_at_her_stall()
	check(runner.state == ChapterRunner.State.IDLE, "not at once")
	await physics_steps(int(4.2 / DT))
	check(runner.step_id == "arrive" and story.hud.line.text.contains("Mama Akinyi") and story.hud.line.text.contains(" m"),
			"the goal line with the distance: %s" % story.hud.line.text)
	var money: int = _lake.money
	var picks: Dictionary = {"greet": 1, "plate": 1 if pay_now else 2, "report": 1}
	await _play(picks, "boat")
	check(runner.step_id == "boat" and _lake.mode == LakeSession.Mode.WALK, "talked to her: %s" % runner.step_id)
	await _meal(picks)
	await _play(picks, "carry")
	check(_lake.money == money - (150 if pay_now else 0), "purse after the plate: %d" % _lake.money)
	await _play(picks, "handover")
	check(runner.step_id == "handover", "the crate is on the pier: %s" % runner.step_id)
	await physics_steps(150)
	var left_at: Vector3 = story.crate.global_position
	check_near(left_at.y, CityMap.DECK, 0.03, "set down on the planks")
	await _play(picks)
	check(runner.state == ChapterRunner.State.WON, "won, at %s" % runner.step_id)
	# Paid at the stall or on coming back: the same purse in the end.
	check(_lake.money == money + 150, "purse at the end: %d" % _lake.money)
	check(story.save.memory["paid_mama"] == true, "remembered")
	check(story.hud.line.text.contains("done"), "told: %s" % story.hud.line.text)
	var mama: NamedPerson = story.people["margin_writer"]
	var home: Vector2 = story.data.spot("fish_seller")
	check(not mama.walking() and Vector2(mama.person.global_position.x, mama.person.global_position.z).distance_to(home) < 0.3, "back behind her stall")
	check(story.crate.global_position.distance_to(left_at) < 0.05, "the crate stays")
	_leave_shore()


func test_eat_first_paying_at_once() -> void:
	await _run_whole(true)


func test_eat_first_paying_later() -> void:
	await _run_whole(false)


func test_blows_and_a_way_home_in_the_middle_of_it() -> void:
	await _ashore()
	var story: StoryScene = _lake.chapter
	var runner: ChapterRunner = story.runner
	var walker: Walker = _lake.walker
	var behind := func() -> Vector3: return walker.global_position + walker.global_basis.z
	await physics_steps(int(4.2 / DT))
	await _play({}, "greet")
	for n: int in 50:
		if runner.talking:
			break
		await _play({}, "", 0.4)
	check(runner.talking and _lake.mode == LakeSession.Mode.TALK, "she speaks")
	_lake._hit_back(2.0, behind.call())
	check(not runner.talking and not story.talking() and _lake.mode == LakeSession.Mode.WALK, "a blow ends her talk")
	await physics_steps(60)
	check(_lake.mode == LakeSession.Mode.WALK and not _lake._box.visible and runner.step_id == "greet", "and it stays ended")
	await _play({"greet": 1}, "boat")
	check(runner.step_id == "boat", "it is had again: %s" % runner.step_id)
	# At the table.
	walker.place(story._seat.origin, -story._seat.basis.z)
	await physics_steps(2)
	story.act()
	await physics_steps(60)
	check(story.sits() and walker.held, "sits")
	_lake._hit_back(2.0, behind.call())
	check(not story.sits() and not walker.held and not walker.person.sitting and _lake.mode == LakeSession.Mode.WALK, "a blow gets the player up")
	check(runner.step_id == "boat" and story.offer().size() == 2 and story.offer()[1] == "F: sit down", "and the meal waits")
	story.act()
	check(story.sits(), "sits again")
	await _play({"plate": 1}, "carry", 60.0)
	check(runner.step_id == "carry" and not walker.held, "ate and paid: %s" % runner.step_id)
	# With the crate, beside which they are put: the way to it is walked in the tests above.
	walker.place(story._lies.origin + Vector3(0.0, 0.1, 0.9), Vector3.FORWARD)
	for n: int in 100:
		if runner.holding != "":
			break
		await _play({}, "", 0.4)
	await physics_steps(150)
	check(story.carrying(), "carries the crate")
	_lake.wish.change = true
	await physics_steps(4)
	check(story.carrying() and _lake.plays == "man", "nobody else with the crate in their arms")
	var fell: Vector3 = walker.global_position
	_lake._carried_home("Test")
	check(runner.holding == "" and _lake.mode == LakeSession.Mode.BUSY, "the crate is let go")
	for n: int in int(12.0 / DT):
		if _lake.mode == LakeSession.Mode.WALK:
			break
		await tree.physics_frame
	await physics_steps(60)
	check(_lake.mode == LakeSession.Mode.WALK and runner.step_id == "carry" and not story.carrying(), "home with empty hands")
	check(Vector2(runner.lies_at.x - fell.x, runner.lies_at.z - fell.z).length() < 1.0, "it lies where it fell: %s, not %s" % [runner.lies_at, fell])
	_leave_shore()


func test_too_late_and_tried_again_and_left() -> void:
	await _ashore()
	var story: StoryScene = _lake.chapter
	var runner: ChapterRunner = story.runner
	await physics_steps(int(4.2 / DT))
	await _play({}, "boat")
	await _meal({"plate": 1})
	await _play({}, "carry")
	# Waits with the crate, or beside it, until the sun has had it.
	runner.step_time = 239.0
	await physics_steps(int(12.0 / DT))
	check(runner.state == ChapterRunner.State.LOST, "lost: %s" % runner.step_id)
	check(story.hud.line.text.contains("try again"), "told how to go on: %s" % story.hud.line.text)
	check(Holding.of(_lake.walker.person).holds == false, "hands are free")
	var money: int = _lake.money
	_lake.set_paused(true)
	check(story._again_button.visible, "the pause menu offers it")
	story._again_button.pressed.emit()
	check(not tree.paused and runner.step_id == "carry" and _lake.money == money, "from the crate, charged once")
	await _play({})
	check(runner.state == ChapterRunner.State.WON, "won after all, at %s" % runner.step_id)
	_leave_shore()
	await _ashore()
	story = _lake.chapter
	await physics_steps(int(4.2 / DT))
	_lake.set_paused(true)
	story._leave_button.pressed.emit()
	await physics_steps(int(5.0 / DT))
	check(story.runner.state == ChapterRunner.State.LOST and story.hud.line.text == "", "left alone")
	_leave_shore()


func test_a_company_in_the_way_goes_as_a_whole() -> void:
	await _ashore()
	var story: StoryScene = _lake.chapter
	var mama: Vector3 = story.people["margin_writer"].person.global_position
	var far: Vector3 = mama + Vector3(30.0, 0.0, 0.0)
	var spots: Array[Spot] = [Spot.new(mama + Vector3(1.0, 0.0, 0.0), 0), Spot.new(far, 0), Spot.new(far, 1), Spot.new(far, -1),
			Spot.new(mama, -1)]
	var free: Array[Spot] = story.clear_spots(spots)
	check(free.size() == 2 and free[0].group == 1 and free[1].group == -1, "left: %d" % free.size())
	_leave_shore()
