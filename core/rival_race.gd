class_name RivalRace
extends Node3D
## A race down the map's trail against one computer rider: the start, who is ahead and by how much,
## and the finish. The session owns the player's bike; this owns the rival.

enum State { COUNTDOWN, RACING, DONE }

const COUNT_SECONDS: float = 3.0
const START_AT: float = 10.0 ## m along the trail
const SIDE: float = 0.8 ## m either side of the middle at the start
const FINISH_BEFORE_END: float = 25.0 ## m of trail left to stop in
const PASS_ROOM: float = 1.5 ## m the rival tries to keep between itself and the player
const TOUCHING: float = 1.6 ## m: bikes this close after one was stood up pass through each other
const SEED: int = 5
## What each rival rides to on a real trail, tried over its whole length: the driver's own limits
## are for smoother courses and drop it in most corners here.
const SKILLS: Dictionary = {
	&"easy": {"skill": 0.2, "lateral": 0.32, "brake": 0.32, "top": 13.0, "landing": 2.4},
	&"normal": {"skill": 0.5, "lateral": 0.37, "brake": 0.37, "top": 14.8, "landing": 2.5},
	&"hard": {"skill": 0.9, "lateral": 0.42, "brake": 0.42, "top": 17.0, "landing": 2.8},
}
const PAINT: Array[String] = ["d01f1f", "1c4fa8"] ## the second if the player's bike is near the first

var state: State = State.COUNTDOWN
var countdown: float = COUNT_SECONDS
var clock: float = 0.0 ## s since the start
var finish_at: float = 0.0
var player_time: float = -1.0 ## -1 until over the line
var rival_time: float = -1.0
var rival: Rival
var line: RacingLine
var tracker: TrailTracker ## the player's
var skill_name: StringName = &"normal"

var _map: RideMap
var _player: Bike
var _audio: BikeAudio
var _effects: BikeEffects
var _player_marks: PackedFloat32Array = PackedFloat32Array() ## clock when each metre was first reached
var _rival_marks: PackedFloat32Array = PackedFloat32Array()
var _excepted: bool = false
var _rival_recoveries: int = 0
var _rival_placed: int = 0
var _finish_width: float = 4.0


## Call after adding to the tree, with the player's bike spawned.
func setup(map: RideMap, player: Bike, build: BikeBuild, p_skill: StringName) -> void:
	_map = map
	_player = player
	skill_name = p_skill if SKILLS.has(p_skill) else &"normal"
	line = RacingLine.new(map.trail(), map.node)
	finish_at = line.length - FINISH_BEFORE_END
	# Once over the line the rival eases up and stops short of where the trail does.
	line.set_speed_mark(finish_at + 8.0, line.length, 3.0)
	tracker = TrailTracker.new(map, line)

	var theirs: BikeBuild = BikeBuild.stock(build.model_id)
	var mine: Color = build.effective_look().primary
	var paint := Color.html(PAINT[0])
	if Vector3(mine.r - paint.r, mine.g - paint.g, mine.b - paint.b).length() < 0.4:
		paint = Color.html(PAINT[1])
	theirs.paint[&"primary"] = paint
	theirs.number = 7 if build.number != 7 else 17

	var set_: Dictionary = SKILLS[skill_name]
	rival = Rival.new()
	rival.name = "Rival"
	add_child(rival)
	rival.setup(theirs, line, set_["skill"], SEED, true, START_AT)
	rival.driver.tune = func(limits: RacingLine.Limits) -> void:
		limits.lateral_use = set_["lateral"]
		limits.brake_use = set_["brake"]
		limits.top_speed = minf(limits.top_speed, set_["top"])
		limits.landing_speed = set_["landing"]
	rival.driver.prepare(rival.bike, line)
	rival.dress({"jersey": paint.to_html(false), "helmet": "eeeae0", "number": theirs.number})

	var look: BikeLook = theirs.effective_look()
	_audio = BikeAudio.new()
	add_child(_audio)
	_audio.setup(rival.bike, look)
	_audio.set_detail(BikeAudio.Detail.LOW)
	_effects = BikeEffects.new()
	add_child(_effects)
	_effects.setup(rival.bike, map.node, look)
	_effects.set_detail(BikeEffects.Detail.LOW)
	restart()


## The player has spawned a new bike.
func set_player(player: Bike) -> void:
	_player = player
	_excepted = false


## Both back on the start, side by side, and count down again.
func restart() -> void:
	state = State.COUNTDOWN
	countdown = COUNT_SECONDS
	clock = 0.0
	player_time = -1.0
	rival_time = -1.0
	_part()
	rival.held = true
	rival.place(START_AT)
	rival.driver.finished = false
	rival.driver.lane = SIDE
	rival.driver.speed_limit = INF
	rival.time = 0.0
	rival.crashes = 0
	rival.placed_back = 0
	rival.recoveries = 0
	_rival_recoveries = 0
	_rival_placed = 0
	rival.bike.input = RiderInput.new()
	rival.bike.reset_to(_start_pose(SIDE))
	rival.bike.freeze = true
	_effects.clear()
	tracker.reset(START_AT)
	_player_marks = PackedFloat32Array()
	_rival_marks = PackedFloat32Array()


## Where the player starts.
func player_start() -> Transform3D:
	return _start_pose(-SIDE)


## Before the start the player's bike is held too.
func holding() -> bool:
	return state == State.COUNTDOWN


func rival_progress() -> float:
	return maxf(rival.driver.progress, 0.0)


## 1 or 2, of the player.
func position_now() -> int:
	if player_time >= 0.0:
		return 1 if rival_time < 0.0 or player_time <= rival_time else 2
	if rival_time >= 0.0:
		return 2
	return 1 if tracker.progress >= rival_progress() else 2


## Seconds the player is behind the rival; negative when ahead.
func gap() -> float:
	if player_time >= 0.0 and rival_time >= 0.0:
		return player_time - rival_time
	var mine: float = tracker.progress
	var theirs: float = rival_progress()
	if player_time >= 0.0:
		return -maxf(clock - _mark(_player_marks, theirs), 0.0)
	if rival_time >= 0.0 or theirs > mine:
		return maxf(clock - _mark(_rival_marks, mine), 0.0)
	return -maxf(clock - _mark(_player_marks, theirs), 0.0)


func to_go() -> float:
	return 0.0 if player_time >= 0.0 else maxf(finish_at - tracker.progress, 0.0)


func _physics_process(delta: float) -> void:
	if rival == null:
		return
	if state == State.COUNTDOWN:
		countdown -= delta
		if countdown > 0.0:
			return
		state = State.RACING
		rival.held = false
		rival.bike.freeze = false
		_player.freeze = false
		return
	clock += delta
	if not _player.is_crashed:
		tracker.update(_player.global_position)
	_record(_player_marks, tracker.progress)
	_record(_rival_marks, rival_progress())
	if player_time < 0.0 and tracker.progress >= finish_at and tracker.branch < 0 \
			and tracker.distance(_player.global_position) <= _finish_width:
		player_time = clock
		state = State.DONE
	if rival_time < 0.0 and rival_progress() >= finish_at:
		rival_time = clock
	_give_way()
	_separate()


## The rival keeps to one side of a player it is beside or coming up on, and waits where there is
## no room, so that it does not ride into the back of them.
func _give_way() -> void:
	var driver: RivalDriver = rival.driver
	var ahead: float = tracker.progress - rival_progress()
	var lane: float = 0.0
	var limit: float = INF
	if tracker.branch < 0 and ahead > -2.5 and ahead < 12.0 and not rival.is_down():
		var theirs: float = line.offset_at(_player.global_position, tracker.progress)
		var room: float = _map.half_width(tracker.progress) - 0.4
		var side: float = -1.0 if theirs > driver.lane else 1.0
		if absf(theirs + side * PASS_ROOM) > room and absf(theirs - side * PASS_ROOM) <= room and ahead > 3.0:
			side = -side
		lane = clampf(theirs + side * PASS_ROOM, -room, room)
		if ahead > 0.8 and absf(line.offset_at(rival.bike.global_position, rival_progress()) - theirs) < 1.0:
			var pace: float = _player.linear_velocity.length()
			# Never to a stop: at walking pace a bike can be steered round almost anything.
			limit = maxf(pace + (ahead - 3.0), 2.5)
	driver.lane = move_toward(driver.lane, lane, 1.5 / Engine.physics_ticks_per_second)
	driver.speed_limit = limit


## A bike stood up on top of the other would be thrown apart by the solver: until there is daylight
## between them, they pass through each other.
func _separate() -> void:
	var apart: float = rival.bike.global_position.distance_to(_player.global_position)
	var stood: bool = rival.recoveries != _rival_recoveries or rival.placed_back != _rival_placed
	_rival_recoveries = rival.recoveries
	_rival_placed = rival.placed_back
	if stood and apart < TOUCHING:
		pass_through()
	elif _excepted and apart > TOUCHING + 0.8:
		_part()


## Lets the two bikes overlap until they are clear of each other.
func pass_through() -> void:
	if not _excepted:
		_excepted = true
		rival.bike.add_collision_exception_with(_player)
		_player.add_collision_exception_with(rival.bike)


## Call after the player has been put somewhere.
func player_placed() -> void:
	if rival.bike.global_position.distance_to(_player.global_position) < TOUCHING:
		pass_through()


func _part() -> void:
	if _excepted and is_instance_valid(_player):
		rival.bike.remove_collision_exception_with(_player)
		_player.remove_collision_exception_with(rival.bike)
	_excepted = false


func _start_pose(side: float) -> Transform3D:
	var at: Vector3 = line.point_at(START_AT)
	var ahead: Vector3 = line.direction_at(START_AT)
	at += Vector3(-ahead.z, 0.0, ahead.x) * side
	at.y = _map.height_at(at)
	var up: Vector3 = _map.normal_at(at)
	var nose: Vector3 = (ahead - up * ahead.dot(up)).normalized()
	return Transform3D(Basis(nose.cross(up), up, -nose), at)


func _record(marks: PackedFloat32Array, progress: float) -> void:
	while marks.size() <= int(progress):
		marks.append(clock)


func _mark(marks: PackedFloat32Array, progress: float) -> float:
	return marks[clampi(int(progress), 0, marks.size() - 1)] if not marks.is_empty() else 0.0
