class_name RivalRace
extends Node3D
## A race down the map's trail against computer riders: the grid, who is where and by how much, how
## they keep out of each other's way, and the finish. The session owns the player's bike; this owns
## the rivals. Rider 0 is the player everywhere; rider i is rivals[i - 1].

enum State { COUNTDOWN, RACING, DONE }

const COUNT_SECONDS: float = 3.0
const START_AT: float = 14.0 ## m along the trail of the front row
const ROW_GAP: float = 4.0 ## m between rows of the grid
const FILE_GAP: float = 1.6 ## m between riders side by side on it
const FINISH_BEFORE_END: float = 25.0 ## m of trail left to stop in
const FINISH_WAIT: float = 90.0 ## s after the winner before whoever is left has not finished
const EDGE_ROOM: float = 0.45 ## m kept from the edge of the trail when moving across it
const SHORTCUT_ROOM: float = 0.8 ## m either side of the middle of a shortcut
const SHORTCUTS_TAKEN: Array[int] = [1] ## the map's shortcuts that the riders can ride
const PASSED_BY: float = 1.5 ## m clear before a pass is called
const CLEAR_SPOT: float = 2.3 ## m between riders when one is put back on the trail
const HELD_AIR: float = 0.1 ## m of air a rider being come up beside still asks for
const CATCH_UP_FROM: float = 40.0 ## m apart before any help is given
const CATCH_UP_PUSH: float = 0.03 ## most a rider far behind adds to the speeds aimed for
const CATCH_UP_EASE: float = 0.06 ## most a rider far ahead takes off them
const DETAIL_AT: Array[float] = [10.0, 22.0, 90.0, 220.0] ## m from the camera where a rival gets cheaper
const SEED: int = 5
const SKILL_PACE: float = 0.35 ## of a character's skill, added to the share of the limits they ride to
## What each rival rides to on a real trail, tried over its whole length: the driver's own limits
## are for smoother courses and drop it in most corners here.
const SKILLS: Dictionary = {
	&"easy": {"skill": 0.2, "lateral": 0.32, "brake": 0.32, "top": 13.0, "landing": 2.4},
	&"normal": {"skill": 0.5, "lateral": 0.37, "brake": 0.37, "top": 14.8, "landing": 2.5},
	&"hard": {"skill": 0.9, "lateral": 0.40, "brake": 0.40, "top": 17.0, "landing": 2.6},
}


## One rider's place in the race.
class Standing extends RefCounted:
	var rider: int ## 0 is the player
	var shown_name: String
	var progress: float ## m of trail
	var time: float ## s, -1 until over the line


var state: State = State.COUNTDOWN
var countdown: float = COUNT_SECONDS
var clock: float = 0.0 ## s since the start
var finish_at: float = 0.0
var times: PackedFloat32Array = PackedFloat32Array() ## by rider, -1 until over the line
var rivals: Array[Rival] = []
var characters: Array[RivalCharacter] = [] ## of rivals, in the same order
var line: RacingLine
var tracker: TrailTracker ## the player's
var skill_name: StringName = &"normal"
var catch_up: bool = false ## a little help for whoever is far behind; never more grip or power
var race_seed: int = SEED ## set before setup
var start_at: float = START_AT ## m along the trail of the front row, before restart()
var finish_wait: float = FINISH_WAIT
var player_foot: Callable ## () -> Vector3 where the player is off the bike, or null
var traffic: Traffic ## the road vehicles the rivals must look out for, or null
var fighting: bool = false ## set before setup: whether the rivals start fights
var claims: RivalTemper.Claims = RivalTemper.Claims.new()
var note: String = "" ## the latest pass, to show
var note_count: int = 0 ## goes up with each one
var rough: bool = false ## the player has struck a rival in this race
var starts: int = 0 ## how often it has been started

var rival: Rival: ## the one beside the player on the grid
	get:
		return null if rivals.is_empty() else rivals[0]
var player_time: float: ## -1 until over the line
	get:
		return -1.0 if times.is_empty() else times[0]
var rival_time: float:
	get:
		return -1.0 if times.size() < 2 else times[1]

var _map: RideMap
var _player: Bike
var _marks: Array[PackedFloat32Array] = [] ## by rider: clock when each metre was first reached
var _sides: PackedInt32Array = PackedInt32Array() ## by rival: 1 the player is ahead of it, -1 behind
var _first_home: float = -1.0
var _turn: int = 0 ## which rival looks round this step
var _step: int = 0
var _finish_width: float = 4.0


## Call after adding to the tree, with the player's bike spawned.
func setup(map: RideMap, player: Bike, build: BikeBuild, p_skill: StringName) -> void:
	_map = map
	_player = player
	skill_name = p_skill if SKILLS.has(p_skill) else &"normal"
	line = RacingLine.new(map.trail(), map.node)
	finish_at = line.length - FINISH_BEFORE_END
	# Once over the line a rival eases up and stops short of where the trail does.
	line.set_speed_mark(finish_at + 8.0, line.length, 3.0)
	tracker = TrailTracker.new(map, line)

	var rng := RandomNumberGenerator.new()
	rng.seed = race_seed
	var set_: Dictionary = SKILLS[skill_name]
	var mine: Color = build.effective_look().primary
	for character: RivalCharacter in RivalCharacter.roster():
		var theirs: BikeBuild = BikeBuild.stock(character.bike_for(build.model_id))
		var paint: Color = character.paint
		if Vector3(mine.r - paint.r, mine.g - paint.g, mine.b - paint.b).length() < 0.4:
			paint = character.other_paint
		theirs.paint[&"primary"] = paint
		theirs.number = character.number if build.number != character.number else character.number + 1

		var route: RivalRoute = _route_for(character, rng)
		var one := Rival.new()
		one.name = String(character.id).capitalize()
		add_child(one)
		one.setup(theirs, route.line, clampf(float(set_["skill"]) + character.skill, 0.0, 1.0),
				race_seed + rivals.size() * 101, true, START_AT)
		one.route = route
		one.driver.risk = character.risk
		one.driver.tune = tune_for(set_, character.risk, character.skill)
		one.driver.prepare(one.bike, route.line)
		var jersey: Color = paint if paint != character.paint else character.jersey
		one.dress({"body": character.body, "jersey": jersey.to_html(false), "pants": character.pants.to_html(false),
				"helmet": character.helmet.to_html(false), "number": theirs.number})
		one.add_extras(map.node, theirs.effective_look())
		if fighting:
			one.temper = RivalTemper.new(character, skill_name, race_seed * 13 + rivals.size(), claims)
		rivals.append(one)
		characters.append(character)
	restart()


## What a rider of this much risk and skill asks of a bike at this difficulty. Risk brings later
## braking and more lean, and so does knowing how: a skilled rider carries more speed on better lines.
static func tune_for(set_: Dictionary, risk: float, skill: float = 0.0) -> Callable:
	var knows: float = SKILL_PACE * skill
	var bold: float = risk - 0.45
	return func(limits: RacingLine.Limits) -> void:
		limits.lateral_use = float(set_["lateral"]) * (1.0 + 0.1 * bold + knows)
		limits.brake_use = float(set_["brake"]) * (1.0 + 0.08 * bold)
		limits.top_speed = minf(limits.top_speed, float(set_["top"]) * (1.0 + 0.04 * bold + knows))
		limits.landing_speed = float(set_["landing"]) * (1.0 + 0.1 * bold)


## A bold rider may have found a way that cuts off part of the trail.
func _route_for(character: RivalCharacter, rng: RandomNumberGenerator) -> RivalRoute:
	var roll: float = rng.randf()
	if roll < (character.risk - 0.5) * 2.5:
		for i: int in SHORTCUTS_TAKEN:
			if i < tracker.branches.size():
				var branch: RacingLine = tracker.branches[i]
				var span := Vector2(line.nearest(branch.point_at(0.0)), line.nearest(branch.point_at(branch.length)))
				var route := RivalRoute.new(line, branch, span)
				route.line.set_speed_mark(route.route_at(finish_at + 8.0), route.line.length, 3.0)
				return route
	return RivalRoute.new(line)


## The player has spawned a new bike.
func set_player(player: Bike) -> void:
	_player = player


## Everyone back on the grid, and count down again.
func restart() -> void:
	rough = false
	starts += 1
	state = State.COUNTDOWN
	countdown = COUNT_SECONDS
	clock = 0.0
	_first_home = -1.0
	_turn = 0
	_step = 0
	claims.clear()
	note = ""
	times.resize(rivals.size() + 1)
	times.fill(-1.0)
	_sides.resize(rivals.size())
	_sides.fill(0)
	for i: int in rivals.size():
		var one: Rival = rivals[i]
		var slot: Vector2 = grid_slot(i + 1)
		one.held = true
		one.place(one.route.route_at(slot.x))
		one.occupied = _taken.bind(one)
		one.driver.finished = false
		one.driver.lane = slot.y
		one.driver.speed_limit = INF
		one.driver.effort = 1.0
		one.time = 0.0
		one.crashes = 0
		one.placed_back = 0
		one.recoveries = 0
		if one.temper != null:
			one.temper.reset()
		one.bike.input = RiderInput.new()
		one.bike.reset_to(_grid_pose(slot))
		one.bike.freeze = true
	tracker.reset(grid_slot(0).x)
	_marks.clear()
	for i: int in rivals.size() + 1:
		_marks.append(PackedFloat32Array())


## Where a rider starts: x metres along the trail, y metres right of its middle. The player is on the
## back row, so that the field is ahead and nothing stands where the camera does, beside rivals[0].
func grid_slot(rider: int) -> Vector2:
	var room: float = 2.0 * (_map.half_width(start_at) - EDGE_ROOM)
	var abreast: int = maxi(2, floori(room / FILE_GAP))
	var rows: int = ceili(float(rivals.size() + 1) / abreast)
	var front: float = maxf(start_at, 2.0 + (rows - 1) * ROW_GAP)
	var place: int = (rows - 1) * abreast + rider if rider < 2 else rider - 2
	@warning_ignore("integer_division")
	var row: int = place / abreast
	return Vector2(front - row * ROW_GAP, (place % abreast - (abreast - 1) * 0.5) * FILE_GAP)


## Where the player starts.
func player_start() -> Transform3D:
	return _grid_pose(grid_slot(0))


## Before the start the player's bike is held too.
func holding() -> bool:
	return state == State.COUNTDOWN


## Metres of trail a rival has covered.
func rival_progress(i: int = 0) -> float:
	return rivals[i].main_progress()


func progress_of(rider: int) -> float:
	return tracker.progress if rider == 0 else rival_progress(rider - 1)


## The short name, for the readout while riding.
func name_of(rider: int) -> String:
	return "You" if rider == 0 else _cast().of(characters[rider - 1]).short()


## The whole name, for the grid and the results. The player's own is marked.
func full_name_of(rider: int) -> String:
	if rider > 0:
		return _cast().of(characters[rider - 1]).full()
	var mine: CharacterName = _cast().player
	return "You" if mine.is_empty() else "%s (you)" % mine.full()


var cast_names: CastNames ## the profile's unless set; without a profile, the nicknames


func _cast() -> CastNames:
	if cast_names == null:
		var session := get_parent() as RideSession
		cast_names = session.profile.names if session != null and session.profile != null else CastNames.new()
	return cast_names


## Everyone in order: those home by time, then the rest by how far they have got.
func standings() -> Array[Standing]:
	var list: Array[Standing] = []
	for i: int in times.size():
		var one := Standing.new()
		one.rider = i
		one.shown_name = name_of(i)
		one.progress = progress_of(i)
		one.time = times[i]
		list.append(one)
	list.sort_custom(func(a: Standing, b: Standing) -> bool:
		if (a.time >= 0.0) != (b.time >= 0.0):
			return a.time >= 0.0
		if a.time >= 0.0 and a.time != b.time:
			return a.time < b.time
		if a.time < 0.0 and a.progress != b.progress:
			return a.progress > b.progress
		return a.rider < b.rider)
	return list


## The player's place, 1 is first.
func position_now() -> int:
	var list: Array[Standing] = standings()
	for i: int in list.size():
		if list[i].rider == 0:
			return i + 1
	return 1


## The rider one place up from the player (step -1) or one down (step 1), or -1.
func neighbour(step: int) -> int:
	var list: Array[Standing] = standings()
	var at: int = position_now() - 1 + step
	return list[at].rider if at >= 0 and at < list.size() else -1


## Seconds the player is behind a rider; negative when ahead.
func gap_to(rider: int) -> float:
	if times[0] >= 0.0 and times[rider] >= 0.0:
		return times[0] - times[rider]
	var mine: float = progress_of(0)
	var theirs: float = progress_of(rider)
	if times[0] >= 0.0 or (times[rider] < 0.0 and mine >= theirs):
		return -maxf(clock - _mark(0, theirs), 0.0)
	return maxf(clock - _mark(rider, mine), 0.0)


## The gap to the rider ahead, or when leading to the one behind.
func gap() -> float:
	var other: int = neighbour(-1)
	if other < 0:
		other = neighbour(1)
	return 0.0 if other < 0 else gap_to(other)


func to_go() -> float:
	return 0.0 if player_time >= 0.0 else maxf(finish_at - tracker.progress, 0.0)


## Whether a rider not yet home can no longer finish.
func timed_out() -> bool:
	return _first_home >= 0.0 and clock > _first_home + finish_wait


func _physics_process(delta: float) -> void:
	if rivals.is_empty():
		return
	if state == State.COUNTDOWN:
		countdown -= delta
		if countdown > 0.0:
			return
		state = State.RACING
		for one: Rival in rivals:
			one.held = false
			one.bike.freeze = false
		_player.freeze = false
		return
	clock += delta
	if not _player.is_crashed:
		tracker.update(_player.global_position)
	for i: int in times.size():
		var progress: float = progress_of(i)
		var marks: PackedFloat32Array = _marks[i]
		while marks.size() <= int(progress):
			marks.append(clock)
		_marks[i] = marks
		if times[i] >= 0.0 or timed_out() or progress < finish_at:
			continue
		if i == 0 and (tracker.branch >= 0 or tracker.distance(_player.global_position) > _finish_width):
			continue
		times[i] = clock
		if _first_home < 0.0:
			_first_home = clock
	if state == State.RACING and (player_time >= 0.0 or timed_out()):
		state = State.DONE
	_think(delta)
	_call_passes()
	_give_way(delta)
	_help(delta)


## Lets the rivals weigh a fight: one of them every few steps, so that each looks round five times a
## second.
func _think(delta: float) -> void:
	claims.pass_time(delta)
	_step += 1
	var every: int = maxi(roundi(RivalTemper.THINK / delta / rivals.size()), 1)
	if _step % every != 0:
		return
	@warning_ignore("integer_division")
	var one: Rival = rivals[(_step / every) % rivals.size()]
	var mine: Fighter = Fighter.of(one.bike)
	if one.temper == null or mine == null or one.is_down() or one.driver.finished:
		return
	var started: int = Time.get_ticks_usec()
	one.temper.join(mine)
	if mine != null and not mine.landed.is_connected(_got_rough):
		mine.landed.connect(_got_rough)
	var scene := RivalTemper.Scene.new()
	scene.line = one.line
	scene.progress = maxf(one.driver.progress, 0.0)
	scene.clock = clock
	for bike: Bike in _bikes():
		var other: Fighter = Fighter.of(bike)
		if other != null:
			scene.others.append(other)
			if bike == _player:
				scene.players.append(other)
		if bike.is_crashed:
			scene.fallen.append(bike.global_position)
	var feet: Variant = player_foot.call() if player_foot.is_valid() else null
	if feet != null:
		scene.fallen.append(feet)
	for rival_: Rival in rivals:
		var at: Variant = rival_.foot_position()
		if at != null:
			scene.fallen.append(at)
	if traffic != null:
		for vehicle: TrafficVehicle in traffic.vehicles:
			scene.traffic.append(vehicle.position)
			if vehicle.trailer != null:
				scene.traffic.append(vehicle.trailer_position)
	one.temper.think(scene)
	one.temper_usec += Time.get_ticks_usec() - started


## The player's and every rival's, by rider.
func _got_rough(_target: Fighter, _kind: RiderInput.Attack, _impulse: Vector3) -> void:
	rough = true


func _bikes() -> Array[Bike]:
	var bikes: Array[Bike] = [_player]
	for one: Rival in rivals:
		bikes.append(one.bike)
	return bikes


## Says who has just gone by whom, where one of the two is the player.
func _call_passes() -> void:
	for i: int in rivals.size():
		if times[0] >= 0.0 or times[i + 1] >= 0.0:
			continue
		var lead: float = tracker.progress - rival_progress(i)
		if absf(lead) < PASSED_BY:
			continue
		var side: int = 1 if lead > 0.0 else -1
		if _sides[i] == -side:
			note = "You passed %s" % name_of(i + 1) if side > 0 else "%s passed you" % name_of(i + 1)
			note_count += 1
		_sides[i] = side


## Tells a rival where across the trail to be and how fast at most: one of them each step, in turn,
## which is often enough for riders and a third of the work.
func _give_way(delta: float) -> void:
	var things: Array[RaceTraffic.Thing] = [RaceTraffic.Thing.of_bike(_player)]
	for one: Rival in rivals:
		things.append(RaceTraffic.Thing.of_bike(one.bike))
	var on_foot: Array[RaceTraffic.Thing] = []
	var feet: Variant = player_foot.call() if player_foot.is_valid() else null
	if feet != null:
		on_foot.append(RaceTraffic.Thing.new(feet, Vector3.ZERO, Vector3.ZERO, 0.5, true))
	for one: Rival in rivals:
		var at: Variant = one.foot_position()
		if at != null:
			on_foot.append(RaceTraffic.Thing.new(at, Vector3.ZERO, Vector3.ZERO, 0.5, true))

	var i: int = _turn % rivals.size()
	_turn += 1
	var one: Rival = rivals[i]
	if one.is_down():
		return
	var driver: RivalDriver = one.driver
	# By rider, as in things, until all are weighed; null is somebody not to be kept away from.
	var as_seen: Array[RaceTraffic.Thing] = things.duplicate()
	as_seen[i + 1] = null
	# Closing in on somebody for a fight, they are not somebody to be kept away from.
	var temper: RivalTemper = one.temper
	# A rider who is being come up beside holds their line, all but the guard, who gets out of the way.
	if characters[i].style != "guard":
		var mine: Fighter = Fighter.of(one.bike)
		for k: int in rivals.size():
			var other: RivalTemper = rivals[k].temper
			if k != i and mine != null and other != null and other.closing_on() == mine:
				as_seen[k + 1] = _held_against(things[k + 1], characters[i].margin)
	var sought: Fighter = null if temper == null else temper.closing_on()
	if sought != null:
		var at_index: int = _bikes().find(sought.bike)
		if at_index >= 0:
			as_seen[at_index] = null
	elif temper != null and temper.drawing_up_to() != null:
		# Not yet to be fought, so still kept off, but not queued behind as a stranger would be.
		var at_index: int = _bikes().find(temper.drawing_up_to().bike)
		if at_index >= 0:
			as_seen[at_index] = _held_against(things[at_index], characters[i].margin)
	var others: Array[RaceTraffic.Thing] = as_seen.filter(func(thing: RaceTraffic.Thing) -> bool: return thing != null)
	others.append_array(on_foot)
	if traffic != null:
		for vehicle: TrafficVehicle in traffic.vehicles:
			if vehicle.position.distance_squared_to(one.bike.global_position) < 100.0 * 100.0:
				others.append_array(RaceTraffic.Thing.of_vehicle(vehicle))
	var room: float = SHORTCUT_ROOM if one.route.on_shortcut(driver.progress) \
			else _map.half_width(one.main_progress()) - EDGE_ROOM
	var chosen: Vector2 = RaceTraffic.choose(one.line, maxf(driver.progress, 0.0), one.bike.global_position,
			one.bike.linear_velocity.length(), driver.lane, room, characters[i].margin, characters[i].yields,
			others, delta * rivals.size(), NAN if temper == null else temper.wished_lane(one.line, maxf(driver.progress, 0.0)))
	driver.lane = chosen.x
	driver.speed_limit = chosen.y if temper == null else minf(chosen.y, temper.speed_wish())


## The same bike, given only the room it takes and not the air this rider likes to leave.
static func _held_against(thing: RaceTraffic.Thing, margin: float) -> RaceTraffic.Thing:
	return RaceTraffic.Thing.new(thing.position, thing.velocity, thing.along,
			thing.radius - maxf(margin - HELD_AIR, 0.0))


## How hard each rival tries: the help to whoever is far behind the player, if asked for, and the
## rival's own wish for company. Small and capped: it never changes what the bike can do.
func _help(delta: float) -> void:
	for i: int in rivals.size():
		var one: Rival = rivals[i]
		var help: float = 0.0
		if catch_up:
			var behind: float = tracker.progress - rival_progress(i)
			var share: float = clampf((absf(behind) - CATCH_UP_FROM) / 200.0, 0.0, 1.0)
			help = share * (CATCH_UP_PUSH if behind > 0.0 else -CATCH_UP_EASE)
		if one.temper != null:
			help = _with_company(help, one.temper.keep_company(_gaps_from(i + 1),
					finish_at - rival_progress(i), delta))
		elif not catch_up:
			continue
		one.driver.effort = 1.0 + help


## Two reasons to try harder, or less hard, never add up to more than the stronger of them.
static func _with_company(help: float, company: float) -> float:
	if help * company <= 0.0:
		return help + company
	return help if absf(help) > absf(company) else company


## How far on along the trail from a rider every other one still racing is.
func _gaps_from(rider: int) -> PackedFloat32Array:
	var mine: float = progress_of(rider)
	var gaps := PackedFloat32Array()
	for other: int in times.size():
		if other != rider and times[other] < 0.0:
			gaps.append(progress_of(other) - mine)
	return gaps


func _process(_delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	for one: Rival in rivals:
		var away: float = camera.global_position.distance_to(one.bike.global_position)
		var level: int = 0
		for i: int in DETAIL_AT.size():
			# A little further to get cheaper than to come back, so that nothing flickers.
			if away > DETAIL_AT[i] * (1.1 if one.detail <= i else 0.95):
				level = i + 1
		one.set_detail(level)


func _taken(position: Vector3, asking: Rival) -> bool:
	var feet: Variant = player_foot.call() if player_foot.is_valid() else null
	if feet != null and _flat(position, feet) < CLEAR_SPOT:
		return true
	if _flat(position, _player.global_position) < CLEAR_SPOT:
		return true
	return rivals.any(func(one: Rival) -> bool:
		return one != asking and _flat(position, one.bike.global_position) < CLEAR_SPOT)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _grid_pose(slot: Vector2) -> Transform3D:
	var at: Vector3 = line.point_at(slot.x)
	var ahead: Vector3 = line.direction_at(slot.x)
	at += Vector3(-ahead.z, 0.0, ahead.x) * slot.y
	at.y = _map.height_at(at)
	var up: Vector3 = _map.normal_at(at)
	var nose: Vector3 = (ahead - up * ahead.dot(up)).normalized()
	return Transform3D(Basis(nose.cross(up), up, -nose), at)


func _mark(rider: int, progress: float) -> float:
	var marks: PackedFloat32Array = _marks[rider]
	return marks[clampi(int(progress), 0, marks.size() - 1)] if not marks.is_empty() else 0.0
