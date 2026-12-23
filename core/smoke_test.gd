class_name SmokeTest
extends Node
## Checks a finished build the way a player meets it: opens the garage, starts a ride on every bike
## and rides off. Run the game with `-- --smoke-test`; the exit code is 0 when all is well.
## The player's own save is never read or written.

const FLAG: String = "--smoke-test"
const LIMIT_SECONDS: float = 150.0
const RIDE_SECONDS: float = 3.0

var _game: Game
var _problems: PackedStringArray = []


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
	_check(_game.garage != null, "the garage did not open")
	for model: BikeModel in BikeCatalog.bikes():
		await _ride(model.id)
	await _real_map()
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


## The map is baked data that an export leaves out unless it is told to take it along.
func _real_map() -> void:
	var map := MaiMahiu.new()
	add_child(map)
	await get_tree().physics_frame
	map.finish_collision()
	await get_tree().physics_frame
	var length: float = map.trail().get_baked_length()
	_check(length > 4000.0, "Mai Mahiu: the trail is %.0f m long" % length)
	var top: Vector3 = map.trail().get_point_position(0)
	var ray := PhysicsRayQueryParameters3D.create(top + Vector3.UP * 20.0, top + Vector3.DOWN * 20.0)
	_check(not map.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(), "Mai Mahiu: no ground to ride on")
	print("SMOKE Mai Mahiu has %.0f m of trail" % length)
	map.queue_free()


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
