class_name SmokeTest
extends Node
## Checks a finished build the way a player meets it: opens the start screen, rides every bike
## and starts a race on the real map. Run the game with `-- --smoke-test`; the exit code is 0 when all is well.
## The player's own save is never read or written.

const FLAG: String = "--smoke-test"
const LIMIT_SECONDS: float = 330.0
const RIDE_SECONDS: float = 3.0

var _game: Game
var _problems: PackedStringArray = []
var _races: Array[StringName] = [] ## those that got to their end: an error in a script only stops that function


static func wanted() -> bool:
	return FLAG in OS.get_cmdline_user_args()


func _init(game: Game) -> void:
	_game = game
	process_mode = Node.PROCESS_MODE_ALWAYS
	game.profile_path = ""


func _ready() -> void:
	get_tree().create_timer(LIMIT_SECONDS).timeout.connect(func() -> void:
		_problems.append("not finished after %d s" % LIMIT_SECONDS)
		_finish())
	_run()


func _run() -> void:
	await _screen()
	_check(_game.garage != null and _game.menu != null, "the start screen did not open")
	_game.profile.map = MapCatalog.TEST_PARK
	_game.profile.mode = &"free"
	for model: BikeModel in BikeCatalog.bikes():
		await _ride(model.id)
	for id: StringName in CarSpec.IDS:
		await _drive(id)
	for id: StringName in [MapCatalog.MAI_MAHIU, MapCatalog.HELLS_GATE]:
		await _race(id)
		_check(_races.has(id), "%s: the race broke off" % id)
	_finish()


func _ride(id: StringName) -> void:
	_game.garage.ride_requested.emit(BikeBuild.stock(id))
	await _screen()
	if _game.session == null or _game.session.bike == null:
		_problems.append("%s: no ride" % id)
		return
	var bike: Bike = _game.session.bike
	_check(_game.session.find_children("*", "RiderFigure", true, false).size() == 1, "%s: no rider" % id)
	_check(_game.session.find_children("*", "BikeAudio", true, false).size() == 1, "%s: no sound" % id)
	var from: Vector3 = bike.global_position
	Input.action_press(&"ride_throttle", 0.5)
	await get_tree().create_timer(RIDE_SECONDS, false, true).timeout
	Input.action_release(&"ride_throttle")
	var moved: float = from.distance_to(bike.global_position)
	_check(moved > 2.0 and moved < 200.0, "%s: moved %.1f m" % [id, moved])
	print("SMOKE %s rode %.1f m" % [id, moved])
	_game.session.garage_requested.emit()
	await _screen()


## A short drive in each car on the real map, which has the roads and the traffic.
func _drive(id: StringName) -> void:
	_game.profile.map = MapCatalog.MAI_MAHIU
	_game.profile.vehicle = id
	_game.start_drive()
	await _screen()
	var drive: DriveSession = _game.drive
	if drive == null or drive.car == null:
		_problems.append("%s: no drive" % id)
		return
	var from: Vector3 = drive.car.global_position
	Input.action_press(&"drive_throttle", 0.5)
	await get_tree().create_timer(RIDE_SECONDS, false, true).timeout
	Input.action_release(&"drive_throttle")
	var moved: float = from.distance_to(drive.car.global_position)
	_check(moved > 2.0 and moved < 200.0, "%s: moved %.1f m" % [id, moved])
	print("SMOKE %s drove %.1f m" % [id, moved])
	drive.menu_requested.emit()
	await _screen()
	_check(_game.drive == null and _game.menu != null, "%s: no way back to the menu" % id)
	_game.profile.vehicle = PlayerProfile.MOTORBIKE


## The real places are baked data that an export leaves out unless told to take it along. A race on
## one, chosen on the start screen, is what most players do first.
func _race(id: StringName) -> void:
	var title: String = MapCatalog.info(id).title
	_game.profile.map = id
	_game.profile.mode = &"race"
	_game.garage.ride_requested.emit(BikeBuild.stock(BikeCatalog.bikes()[0].id))
	await _screen()
	var race: RivalRace = _game.session.race if _game.session != null else null
	if race == null:
		_problems.append("%s: no race" % title)
		return
	_check(race.line.length > 4000.0, "%s: the trail is %.0f m long" % [title, race.line.length])
	var from: float = race.tracker.progress
	var theirs: Array = range(race.rivals.size()).map(func(i: int) -> float: return race.rival_progress(i))
	_check(race.rivals.size() == 3, "%s: %d rivals" % [title, race.rivals.size()])
	Input.action_press(&"ride_throttle", 0.4)
	await get_tree().create_timer(RivalRace.COUNT_SECONDS + 5.0, false, true).timeout
	Input.action_release(&"ride_throttle")
	var ridden: float = INF
	for i: int in race.rivals.size():
		ridden = minf(ridden, race.rival_progress(i) - theirs[i])
	_check(race.state != RivalRace.State.COUNTDOWN, "%s: the race did not start" % title)
	_check(ridden > 5.0, "%s: a rival rode %.1f m" % [title, ridden])
	_check(race.tracker.progress > from + 5.0, "%s: the player rode %.1f m" % [title, race.tracker.progress - from])
	print("SMOKE %s: %.0f m of trail, every rival rode %.1f m or more" % [title, race.line.length, ridden])
	_races.append(id)
	_game.session.garage_requested.emit()
	await _screen()


func _screen() -> void:
	while _game.busy:
		await get_tree().process_frame
	await get_tree().physics_frame


func _check(good: bool, problem: String) -> void:
	if not good:
		_problems.append(problem)


func _finish() -> void:
	for problem: String in _problems:
		print("SMOKE problem: ", problem)
	# The garage keeps the last ride, with its sounds on hold, to go back to. End it, and give the
	# engine time to let the sounds go, so that anything still in memory at the end is a real leak.
	if _game.session != null:
		_game.session.free()
		_game.session = null
	var until: int = Time.get_ticks_msec() + 500
	while Time.get_ticks_msec() < until:
		await get_tree().process_frame
	print("SMOKE %s" % ("ok" if _problems.is_empty() else "FAILED"))
	get_tree().quit(0 if _problems.is_empty() else 1)
