class_name Keeper
extends RefCounted
## Whoever sells at a stall that has just been robbed. What they do lies in their temper and strength:
## some run after the thief, look for them and fight; some stay and phone; some run for help. A fight
## can end either way. Whoever runs the place moves them by wish() and face(), after step().

signal shouts(words: String)
signal reports(at: Vector3) ## the police hear of it, and where the thief was last seen
signal hits(damage: float, from: Vector3)
signal draws ## a panga comes out
signal fights ## they have the thief, and it comes to blows

enum Does { STARTS, CHASES, FIGHTS, PHONES, FETCHES, RETURNS }

const STARTLED: Vector2 = Vector2(0.35, 0.8) ## s
const SEES: float = 30.0 ## m
const RUNS: Vector2 = Vector2(5.1, 3.7) ## m/s with breath and without
const BREATH: Vector2 = Vector2(6.0, 15.0) ## s, for the weakest and the strongest
const REACHES: float = 1.25 ## m at which they have the thief
const BLADE: float = 1.95 ## m, the same with a panga
const LOOKS_FOR: float = 6.0 ## s they look round where they last saw them
const PHONES: Vector2 = Vector2(3.0, 5.5) ## s
const FETCHED: float = 9.0 ## s at most until somebody has been found who calls
const FAR: Vector2 = Vector2(20.0, 32.0) ## m they run for help
const HOME: float = 2.0 ## m from their place at which they walk there by themselves

var one: Reaction
var thief: Walker
var does: Does = Does.STARTS
var brawl: Brawler
var over: bool = false
var dies: float = 0.3 ## the chance that they do not get up when beaten down; more each time

var _will: Does
var _errand: Errand
var _home: Vector3
var _last: Vector3
var _seen: bool = true
var _looks: float = 0.0
var _unseen: float = 0.0
var _breath: float = 10.0
var _time: float = 0.0
var _wish := Vector3.ZERO
var _face: float = INF
var _goal := Vector3.INF
var _phones: float = 4.0
var _told: bool = false
var _number: int = 0
var _random := RandomNumberGenerator.new()


static func begin(who: Reaction, against: Walker, home: Vector3, ways: TownWays, number: int = 0) -> Keeper:
	var keeper := Keeper.new()
	keeper.one = who
	keeper.thief = against
	keeper._home = home
	keeper._last = against.global_position
	keeper._errand = Errand.new(who, ways)
	keeper._number = number
	keeper._random.seed = number * 4391 + 11
	keeper._breath = lerpf(BREATH.x, BREATH.y, clampf(who.might - 0.6, 0.0, 1.0))
	keeper._time = keeper._random.randf_range(STARTLED.x, STARTLED.y)
	keeper._phones = keeper._random.randf_range(PHONES.x, PHONES.y)
	keeper._will = will(who.temper, who.might)
	return keeper


## What somebody like that does when they are robbed.
static func will(temper: float, might: float) -> Does:
	var brave: float = temper + (might - 1.0) * 0.4
	return Does.CHASES if brave > 0.52 else (Does.PHONES if brave > 0.30 else Does.FETCHES)


## Hit by the thief. Whoever only stood there now fights, or runs.
func hurt() -> void:
	if does == Does.FIGHTS and brawl != null:
		brawl.hurt()
	elif _will == Does.CHASES or one.temper > 0.45:
		_fight()
	else:
		_do(Does.FETCHES)


## Cut with a blade: only the boldest go on.
func cut() -> void:
	if one.temper < 0.9:
		if brawl != null:
			brawl.stop()
			brawl = null
		_do(Does.FETCHES)
	else:
		hurt()


func is_after() -> bool:
	return does in [Does.CHASES, Does.FIGHTS] and not over


func wish() -> Vector3:
	return _wish


func face() -> float:
	return _face


func stop() -> void:
	if brawl != null:
		brawl.stop()
		brawl = null
	over = true


func step(delta: float) -> void:
	_wish = Vector3.ZERO
	_face = INF
	if over or not is_instance_valid(thief) or not thief.is_inside_tree():
		stop()
		return
	if one.mood == Reaction.Mood.DOWN:
		if brawl != null:
			brawl.stop()
			brawl = null
		# Only reset _time when switching to FETCHES; STARTS counts _time down to zero.
		if does != Does.STARTS:
			does = Does.FETCHES
			_time = 0.0
		_goal = Vector3.INF
		return
	var here: Vector3 = one.person.global_position
	_looks -= delta
	if _looks <= 0.0:
		_looks = 0.2
		_seen = Errand.sees(one.person, thief, SEES)
	if _seen:
		_last = thief.global_position
		_unseen = 0.0
	else:
		_unseen += delta
	var way: Vector3 = _last - here
	match does:
		Does.STARTS:
			_time -= delta
			_face = atan2(-way.x, -way.z)
			one.minds(_last + Vector3.UP * 0.4, 0.5)
			if _time <= 0.0:
				shouts.emit({Does.CHASES: "Thief! Stop! Give that back!", Does.PHONES: "Thief! I am calling the police!", Does.FETCHES: "Help! Thief! Somebody help me!"}[_will])
				_do(_will)
		Does.CHASES:
			one.fright = 0.0
			_chase(delta, here)
		Does.FIGHTS:
			brawl.step(delta)
			if brawl == null:
				return # that blow has ended it
			_wish = brawl.wish()
			_face = brawl.face()
			if brawl.over:
				brawl.stop()
				brawl = null
				# Too badly hurt, they run for help; if the thief got loose, they are after them again.
				_do(Does.CHASES if one.vitals.health >= _enough() and one.is_calm() else Does.FETCHES)
		Does.PHONES:
			_time += delta
			_face = atan2(-way.x, -way.z)
			if _time > _phones:
				_report()
				_do(Does.RETURNS)
		Does.FETCHES:
			_fetch(delta, here)
		Does.RETURNS:
			_time += delta
			if Errand.flat(here, _home) < HOME or _time > 60.0:
				over = true
			elif Errand.flat(thief.global_position, _home) > 7.0 or _time > 20.0:
				_wish = _errand.towards(_home, 1.4, delta)


func _chase(delta: float, here: Vector3) -> void:
	_breath -= delta
	var far: float = Errand.flat(thief.global_position, here)
	if _seen and far < (REACHES if Panga.of(one.person) == null else BLADE) and one.is_calm():
		_fight()
		return
	if _breath < -4.0 and far > 9.0 or far > SEES or _unseen > LOOKS_FOR:
		# Out of breath, or nobody there any more.
		if not _told:
			shouts.emit("The seller has given up. They are calling the police.")
		_report()
		_do(Does.RETURNS)
		return
	if not _seen and Errand.flat(_last, here) < 1.5:
		_face = one.person.rotation.y + sin(_unseen * 2.2) * 1.3
		return
	_wish = _errand.towards(_last, RUNS.x if _breath > 0.0 else RUNS.y, delta)
	one.minds(_last + Vector3.UP * 0.4, 0.4)


## Away from the thief, to where people are who can call.
func _fetch(delta: float, here: Vector3) -> void:
	_time += delta
	if _goal == Vector3.INF:
		_goal = _refuge(here)
	if Errand.flat(_goal, here) < 1.5 or _time > FETCHED:
		_report()
		_do(Does.RETURNS)
		return
	_wish = _errand.towards(_goal, 4.6, delta)


func _refuge(here: Vector3) -> Vector3:
	var best: Vector3 = here
	var most: float = -INF
	for n: int in 14:
		var at: Vector3 = here + Vector3.FORWARD.rotated(Vector3.UP, _random.randf() * TAU) * _random.randf_range(FAR.x, FAR.y)
		var away: float = Errand.flat(at, thief.global_position)
		if away > most and (not _errand.ways.is_ready() or _errand.ways.is_open(at)):
			most = away
			best = at
	return best


func _fight() -> void:
	does = Does.FIGHTS
	fights.emit()
	brawl = Brawler.begin(one, thief, _number)
	brawl.might = one.might
	brawl.draws.connect(func() -> void: draws.emit())
	brawl.enough = _enough()
	brawl.hits.connect(func(much: float, from: Vector3) -> void: hits.emit(much, from))


## The braver, the longer they go on: some until they fall.
func _enough() -> float:
	return clampf(lerpf(55.0, -10.0, one.temper), 0.0, 50.0)


func _report() -> void:
	if not _told:
		_told = true
		reports.emit(_last)


func _do(what: Does) -> void:
	does = what
	_time = 0.0
	_goal = Vector3.INF
	_errand.restart()
	if what == Does.CHASES:
		_unseen = 0.0
