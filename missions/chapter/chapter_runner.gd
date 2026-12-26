class_name ChapterRunner
extends RefCounted
## Runs one mission of a chapter step by step, without nodes. The caller connects to the signals, calls
## start(), then step() in every physics step.
##
## Made to fit LakeSession: offer() and act() are for F, as the session's own are; `talking`, `speaker`,
## `words`, answers() and pick() are for the talk panel, as with Trade.
##
## What a run remembers and the money it moves stay with the run until it reaches a step with "save",
## or is won. So a mission tried again never charges or remembers anything twice.

signal goal_changed(text: String) ## empty: nothing to show
signal line_spoken(who: String, text: String)
signal answers_offered(answers: PackedStringArray)
signal item_taken(what: String) ## a thing picked up, or the person who got on to ride along
signal item_handed(what: String) ## brought to where it was to go
signal item_put(what: String, at: Vector3) ## dropped there, to be picked up again
signal money_settled(money: int) ## at a "save" step: what was given less what was taken up to here
signal mission_won(money: int) ## what the purse gains now: pay, and what was given or taken since then
signal mission_lost(reason: StringName)

enum State { IDLE, ACTIVE, WON, LOST }

const OFFER: StringName = &"story" ## the action offer() names
const TALK_REACH: float = 3.0 ## m
const PASSENGER_REACH: float = 4.0 ## m at which one can take somebody along
const RIDE_WITHIN: float = 6.0 ## m, unless the step says otherwise
const STOPPED: float = 2.0 ## m/s, slow enough to get on and off
const ROUTE_END: float = 3.0 ## m
## Comfort as calibrated for the boda ride of MissionRunner.
const BRAKE_LIMIT: float = 6.0
const BUMP_LIMIT: float = 6.8
const LEAN_LIMIT: float = 28.0 ## degrees
const FALL_COST: float = 0.25
const LANDING_COST: float = 0.14

var state: State = State.IDLE
var data: ChapterData
var save: ChapterSave
var mission_id: String = ""
var step_id: String = ""
var step_time: float = 0.0 ## s in this step, against its limit_s; stands still while one talks
var goal: String = "" ## the one line on the screen
var memory: Dictionary = {} ## the chapter's, with what this run has added
var given: int = 0 ## money this run will bring
var taken: int = 0 ## money this run will cost
var holding: String = "" ## the thing carried or the person riding along
var lies_at: Vector3 = Vector3.ZERO ## where the thing to carry waits, while it is not held
var comfort: float = 1.0 ## of the one who rides along, or of a ride that is measured, 1.0 to 0.0
var purse: int = 1000000 ## what the player has, as the caller says; only for answers that cost
var talking: bool = false ## the talk panel is open
var speaker: String = "" ## person id of the last line
var words: String = "" ## the last line

var _step: Dictionary = {}
var _world: ChapterWorld = null ## as of the last step, for offer()
var _lines: Array = [] ## still to be spoken
var _line_left: float = 0.0
var _offered: Array[Dictionary] = []
var _off_for: float = 0.0
var _lost_reason: StringName = &""
var _fall_cd: float = 0.0
var _landing_cd: float = 0.0
var _was_crashed: bool = false


func _init(p_data: ChapterData, p_save: ChapterSave) -> void:
	data = p_data
	save = p_save


## False when the mission is not written, not yet open, already won, or one is running.
func start(mission: String) -> bool:
	if state == State.ACTIVE or not data.missions.has(mission) or save.is_won(mission):
		return false
	for needed: String in data.missions[mission]["needs"]:
		if not save.is_won(needed):
			return false
	mission_id = mission
	state = State.ACTIVE
	memory = save.memory.duplicate()
	given = 0
	taken = 0
	holding = ""
	comfort = 1.0
	_world = null
	_lost_reason = &""
	var first: String = data.missions[mission]["start"]
	var at: Dictionary = save.checkpoint
	if at.get("mission", "") == mission and data.missions[mission]["steps"].has(at.get("step", "")):
		first = at["step"]
		memory.merge(at["memory"], true)
		given = at["given"]
		taken = at["taken"]
		comfort = at["comfort"]
	_enter(first)
	return true


func give_up() -> void:
	if state == State.ACTIVE:
		_lose(&"gave_up")


## After a lost mission: from its last step with "save", or else from its beginning.
func try_again() -> bool:
	return state == State.LOST and start(mission_id)


## Somebody or something breaks in on a talk: later it is had again from its first line.
func break_off() -> void:
	if state != State.ACTIVE or not talking:
		return
	talking = false
	_offered = []
	_line_left = 0.0
	_lines = _said_here()


## What is carried falls where the player is, which loses nothing.
func let_fall(at: Vector3) -> void:
	if holding.is_empty() or current().get("kind") != "carry":
		return
	holding = ""
	lies_at = at
	item_put.emit(_step["what"], at)


## The step being run, for the caller: its kind, whom and where. Empty when none runs.
func current() -> Dictionary:
	return _step if state == State.ACTIVE else {}


func name_of(who: String) -> String:
	return data.people.get(who, {}).get("name", "")


## What F would do here, as [OFFER, "F: ..."], or nothing.
func offer() -> Array:
	if state != State.ACTIVE or _world == null or talking:
		return []
	var on_foot: bool = _world.mode == &"foot" and not _world.down
	match _step["kind"]:
		"end":
			if _line_left > 0.0:
				return [OFFER, "F: go on"]
		"talk":
			if on_foot and _flat(_world.position, _where(_step["who"])) <= TALK_REACH:
				return [OFFER, "F: talk to %s" % name_of(_step["who"])]
		"carry":
			if not on_foot:
				return []
			if holding.is_empty():
				if _flat(_world.position, lies_at) <= float(_step["within"]):
					return [OFFER, "F: pick up the %s" % _step["what"]]
			elif _is_at(_world.position, _step["at"], _step["within"]):
				return [OFFER, "F: put down the %s" % _step["what"]]
		"ride_with":
			if holding.is_empty() and _world.mode != &"foot" and _world.speed < STOPPED \
					and _flat(_world.position, _where(_step["who"])) <= PASSENGER_REACH:
				return [OFFER, "F: take %s along" % name_of(_step["who"])]
	return []


## F. In a talk it goes on to the next line. True when it did something.
func act() -> bool:
	if talking:
		return _hurry()
	if offer().is_empty():
		return false
	match _step["kind"]:
		"end":
			return _hurry()
		"talk":
			talking = true
			_speak()
			if _line_left <= 0.0:
				_after_talk()
		"carry":
			var what: String = _step["what"]
			if holding.is_empty():
				holding = what
				item_taken.emit(what)
			else:
				holding = ""
				item_handed.emit(what)
				_enter(_step["next"])
		"ride_with":
			holding = _step["who"]
			_fall_cd = 0.0
			_landing_cd = 0.0
			_was_crashed = false
			item_taken.emit(holding)
	return true


## The answers to pick from just now, none while the lines still run.
func answers() -> PackedStringArray:
	var texts: PackedStringArray = []
	for value: Dictionary in _offered:
		var short: bool = not can_pay(texts.size())
		texts.append("%s (not enough money: you have %d)" % [value["say"], purse + given - taken] if short else value["say"])
	return texts


## Which of the answers, from 0, cannot be picked.
func unaffordable() -> PackedInt32Array:
	var off: PackedInt32Array = []
	for n: int in _offered.size():
		if not can_pay(n):
			off.append(n)
	return off


## For the talk panel, whose picks count from 1. Without answers any pick goes on to the next line.
func pick(which: int) -> bool:
	if talking and _offered.is_empty():
		return _hurry()
	return answer(which - 1)


## Whether the answer's money is there: what the player has, with what this run has moved so far.
func can_pay(index: int) -> bool:
	if index < 0 or index >= _offered.size():
		return false
	var money: int = int(_offered[index].get("money", 0))
	return money >= 0 or purse + given - taken + money >= 0


## Picks one of the answers last offered, from 0.
func answer(index: int) -> bool:
	if state != State.ACTIVE or index < 0 or index >= _offered.size():
		return false
	if not can_pay(index):
		return false
	var chosen: Dictionary = _offered[index]
	var money: int = int(chosen.get("money", 0))
	given += maxi(money, 0)
	taken += maxi(-money, 0)
	memory.merge(chosen.get("remember", {}), true)
	_enter(chosen["next"])
	return true


func step(delta: float, world: ChapterWorld) -> void:
	if state != State.ACTIVE:
		return
	_world = world
	if not talking:
		step_time += delta
	var kind: String = _step["kind"]
	if _line_left > 0.0:
		_line_left -= delta
		if _line_left <= 0.0:
			_speak()
	var said: bool = _line_left <= 0.0 and _lines.is_empty()
	# An end only waits for its last words: no time runs out on it.
	if kind == "end":
		if said:
			_end()
		return
	if _step.has("limit_s") and step_time > float(_step["limit_s"]):
		_fail(&"time")
		return
	match kind:
		"talk":
			if talking and said and _offered.is_empty():
				_after_talk()
		"go":
			var by: String = _step["by"]
			if _step.has("gentle"):
				_judge(delta, world.comfort)
			if _is_at(world.position, _step["at"], _step["within"]) and (by == "any" or by == String(world.mode)):
				var rough: bool = _step.has("gentle") and comfort < float(_step["gentle"]["least"])
				_enter(_step["gentle"]["else"] if rough else _step["next"])
		"carry":
			# Getting on something or falling drops it, which loses nothing.
			if world.mode != &"foot" or world.down:
				let_fall(world.position)
		"ride_with":
			if not holding.is_empty():
				_ride(delta, world)
		"follow":
			_follow(delta, world)
		"catch":
			var who: String = _step["who"]
			if world.people.has(who) and _flat(world.position, world.people[who]) <= float(_step["within"]):
				_enter(_step["next"])
		"wait":
			if _step.has("seconds") and step_time >= float(_step["seconds"]) or _step.has("hour") and _step["hour"] == String(world.hour):
				_enter(_step["next"])


func _enter(id: String) -> void:
	step_id = id
	_step = data.missions[mission_id]["steps"][id]
	step_time = 0.0
	talking = false
	_offered = []
	_off_for = 0.0
	_lines = _said_here()
	_line_left = 0.0
	if _step.get("save", false):
		# Money settles here, so that a retry finds the purse as it was left.
		if given != 0 or taken != 0:
			var net: int = given - taken
			save.pay(given, taken)
			given = 0
			taken = 0
			money_settled.emit(net)
		save.checkpoint = {"mission": mission_id, "step": id, "memory": memory.duplicate(), "given": given,
				"taken": taken, "comfort": comfort}
		save.keep()
	if _step["kind"] == "carry":
		var from: Vector2 = data.spot(_step["from"])
		lies_at = Vector3(from.x, 0.0, from.y)
	if _step["kind"] == "branch":
		for way: Dictionary in _step["ways"]:
			if _is_met(way["needs"]):
				_enter(way["next"])
				return
		_enter(_step["next"])
		return
	# A measured ride and a passenger start unshaken, whatever came before.
	if _step["kind"] == "ride_with" or _step["kind"] == "go" and _step.has("gentle"):
		comfort = 1.0
		_fall_cd = 0.0
		_landing_cd = 0.0
		_was_crashed = false
	goal = _step.get("goal", "")
	goal_changed.emit(goal)
	# A talk waits for F. A signal's listener may have moved on already.
	if step_id == id and state == State.ACTIVE and _step["kind"] != "talk":
		_speak()


## The step's lines, those that fit what happened before.
func _said_here() -> Array:
	return (_step.get("lines", []) as Array).filter(func(line: Array) -> bool: return line.size() < 3 or _is_met(line[2]))


func _speak() -> void:
	_line_left = 0.0
	if _lines.is_empty():
		return
	var line: Array = _lines.pop_front()
	speaker = line[0]
	words = line[1]
	# Long enough to read it.
	_line_left = 1.2 + 0.05 * words.length()
	line_spoken.emit(speaker, words)


## Cuts the line short that is being said.
func _hurry() -> bool:
	if not _offered.is_empty():
		return false
	_speak()
	if _line_left <= 0.0 and _step["kind"] == "talk":
		_after_talk()
	return true


func _after_talk() -> void:
	for value: Dictionary in _step.get("answers", []):
		if _is_met(value.get("needs")):
			_offered.append(value)
	if _offered.is_empty():
		_enter(_step["next"])
	else:
		answers_offered.emit(answers())


func _is_met(needs: Variant) -> bool:
	if needs == null:
		return true
	if needs is String:
		var held: Variant = memory.get(needs, false)
		return not (held is bool and not held)
	for key: String in needs:
		if not memory.has(key) or not _same(memory[key], needs[key]):
			return false
	return true


static func _same(a: Variant, b: Variant) -> bool:
	return typeof(a) == typeof(b) and a == b


## Comfort falls with hard braking, bumps, lean and falls.
func _judge(delta: float, meter: BikeComfortMeter) -> void:
	if meter != null:
		_fall_cd = maxf(_fall_cd - delta, 0.0)
		_landing_cd = maxf(_landing_cd - delta, 0.0)
		if meter.crashed and not _was_crashed and _fall_cd <= 0.0:
			comfort -= FALL_COST
			_fall_cd = MissionRunner.FALL_COOLDOWN_S
		_was_crashed = meter.crashed
		if meter.hard_landing and _landing_cd <= 0.0:
			comfort -= LANDING_COST
			_landing_cd = MissionRunner.HARD_LANDING_COOLDOWN_S
		comfort -= _wear(meter.brake_decel_mps2, BRAKE_LIMIT, MissionRunner.BRAKE_DAMAGE_RATE) * delta
		comfort -= _wear(meter.vertical_jolt_mps2, BUMP_LIMIT, MissionRunner.BUMP_DAMAGE_RATE) * delta
		comfort -= _wear(absf(rad_to_deg(meter.lean_rad)), LEAN_LIMIT, MissionRunner.LEAN_DAMAGE_RATE) * delta
		comfort = clampf(comfort, 0.0, 1.0)


## One who rides along gets off when it has stopped there.
func _ride(delta: float, world: ChapterWorld) -> void:
	_judge(delta, world.comfort)
	if comfort < float(_step["least"]):
		_fail(&"comfort")
	elif world.mode != &"foot" and not world.down and world.speed < STOPPED \
			and _is_at(world.position, _step["at"], _step.get("within", RIDE_WITHIN)):
		var who: String = holding
		holding = ""
		item_handed.emit(who)
		_enter(_step["next"])


static func _wear(value: float, limit: float, rate: float) -> float:
	return rate * (1.0 + (value - limit) / limit) if value > limit else 0.0


func _follow(delta: float, world: ChapterWorld) -> void:
	var who: String = _step["who"]
	if not world.people.has(who):
		return
	var there: Vector3 = world.people[who]
	var away: float = _flat(world.position, there)
	var route: Array = _step["route"]
	if away <= float(_step["far"]) and _is_at(there, route[-1], ROUTE_END):
		_enter(_step["next"])
		return
	var near: bool = away < float(_step["near"])
	_off_for = _off_for + delta if near or away > float(_step["far"]) else 0.0
	if _off_for > float(_step["lost_s"]):
		_fail(&"noticed" if near else &"lost_them")


## A step failed: on to its "lose" step, or the mission is lost here.
func _fail(reason: StringName) -> void:
	_lost_reason = reason
	_drop_all()
	if _step.has("lose"):
		_enter(_step["lose"])
	else:
		_lose(reason)


func _end() -> void:
	if _step["result"] == "lost":
		_lose(_lost_reason if _lost_reason != &"" else &"failed")
		return
	given += maxi(int(data.missions[mission_id]["pay"]), 0)
	_drop_all()
	state = State.WON
	save.win(mission_id, memory, given, taken)
	save.keep()
	goal = ""
	goal_changed.emit(goal)
	mission_won.emit(given - taken)


func _lose(reason: StringName) -> void:
	_drop_all()
	state = State.LOST
	talking = false
	_lines = []
	_offered = []
	goal = ""
	goal_changed.emit(goal)
	mission_lost.emit(reason)


func _drop_all() -> void:
	if not holding.is_empty():
		var what: String = holding
		holding = ""
		item_put.emit(what, lies_at)


## Where somebody is: as the world says, or else at home.
func _where(who: String) -> Vector3:
	if _world.people.has(who):
		return _world.people[who]
	var home: Vector2 = data.spot(data.people[who]["home"])
	return Vector3(home.x, 0.0, home.y)


func _is_at(position: Vector3, place: String, within: float) -> bool:
	return Vector2(position.x, position.z).distance_to(data.spot(place)) <= within


## Over the ground: the height of a place comes from the ground.
static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))
