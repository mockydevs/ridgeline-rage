extends TestCase
## Mission 1 in the real lake session, from coming ashore to the pay, played by a walker that only has
## what a player has: the way it goes, F and the numbers. The first test robot.

const DT: float = 1.0 / 120.0

var _lake: LakeSession
var _stuck: float = 0.0
var _round: float = 0.0
var _side: float = 1.0
var _from := Vector3.ZERO


## The tables as the story needs them, until the real ones are in the game.
class Tables extends Node3D:
	signal plate_empty(person: Person)
	var at := Transform3D.IDENTITY
	var seated: Person
	var food: StringName
	var kept: int = 0
	func has_seat() -> bool:
		return true
	func seat() -> Transform3D:
		return at
	func sit_down(person: Person, what: StringName) -> void:
		seated = person
		food = what
	func get_up(_person: Person) -> void:
		seated = null
	func keep_free(count: int) -> void:
		kept = count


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
	var sells: int = -1
	for n: int in yards.stalls.size():
		if (yards.stalls[n] * MarketStall.SELLER).distance_to(at) < 0.5:
			sells = MarketStall.sells(n)
	check(sells == 3, "behind a fish stall")
	for post: Dictionary in yards.posts:
		check((post["at"] as Vector3).distance_to(at) > 0.6, "no seller of the town stands in her")
	for person: Person in _lake.folk.people + _lake.town.people:
		check(not person.visible or person.global_position.distance_to(at) > 0.5, "nobody in her")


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
	await physics_steps(120)
	check(Snack.of(_lake.walker.person) != null, "eating")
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
	check(story.crate.global_position.distance_to(left_at) < 0.05, "the crate stays")
	_leave_shore()


func test_eat_first_paying_at_once() -> void:
	await _run_whole(true)


func test_eat_first_paying_later() -> void:
	await _run_whole(false)


func test_too_late_and_tried_again_and_left() -> void:
	await _ashore()
	var story: StoryScene = _lake.chapter
	var runner: ChapterRunner = story.runner
	await physics_steps(int(4.2 / DT))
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


func test_at_a_table_when_there_is_one() -> void:
	await _ashore()
	var story: StoryScene = _lake.chapter
	var runner: ChapterRunner = story.runner
	var tables := Tables.new()
	tables.name = "EatingPlace"
	_lake.map.add_child(tables)
	var counter: Vector3 = story.people["margin_writer"].person.global_position
	tables.at = Transform3D(Basis.IDENTITY, counter + Vector3(-5.0, 0.0, 1.0))
	await physics_steps(int(4.2 / DT))
	check(tables.kept == 1, "a seat is kept free")
	await _play({}, "boat")
	for n: int in int(20.0 / DT):
		if tables.seated != null:
			break
		await tree.physics_frame
	check(tables.seated == _lake.walker.person and tables.food == &"tilapia", "sat down to tilapia")
	check(Snack.of(_lake.walker.person) == null and _lake.walker.held, "nothing in the hand, and stays")
	await physics_steps(int(15.0 / DT))
	check(runner.step_id == "boat", "the meal takes as long as it takes: %s" % runner.step_id)
	tables.plate_empty.emit(_lake.walker.person)
	await physics_steps(30)
	check(tables.seated == null and not _lake.walker.held and _lake.mode == LakeSession.Mode.WALK, "up again")
	check(runner.step_id == "plate", "and on: %s" % runner.step_id)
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
