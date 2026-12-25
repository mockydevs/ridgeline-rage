class_name Mugger
extends RefCounted
## Somebody who is after the player's money: walks behind for a while, comes close, holds up a fist or a
## panga and asks for it. Whoever pays is left alone; one may also run, call the bluff or fight. Whoever
## runs the place moves them by wish() and face(), after step().

signal shouts(words: String)
signal draws ## a panga comes out
signal hits(damage: float, from: Vector3)
signal gives_back(much: int) ## beaten down with the money still on them

enum Does { FOLLOWS, COMES, DEMANDS, TAKES, FLEES, FIGHTS, LEAVES }

const BEHIND: float = 6.5 ## m
const FOLLOWS_FOR: Vector2 = Vector2(4.0, 8.0) ## s
const STANDS: Vector2 = Vector2(1.25, 1.75) ## m before the player, with a fist and with a panga
const PATIENCE: Vector2 = Vector2(6.0, 9.0) ## s
const RUNS: Vector2 = Vector2(4.9, 3.4) ## m/s with breath and without
const BREATH: float = 7.0 ## s
const LOSES: float = 24.0 ## m at which they let the player go
const TAKES_FOR: float = 1.7 ## s until the money is in the pocket
const AWAY: float = 38.0 ## m
const BLUFFS: float = 0.62 ## temper up to which they only talk

var one: Reaction
var victim: Walker
var does: Does = Does.FOLLOWS
var loot: int = 0
var brawl: Brawler
var over: bool = false

var _errand: Errand
var _fists: Fists
var _melee := Melee.new()
var _time: float = 0.0
var _until: float = 5.0
var _breath: float = BREATH
var _again: bool = false
var _drew: bool = false
var _wish := Vector3.ZERO
var _face: float = INF
var _goal := Vector3.INF
var _number: int = 0
var _random := RandomNumberGenerator.new()


static func begin(who: Reaction, whom: Walker, ways: TownWays, number: int = 0) -> Mugger:
	var mugger := Mugger.new()
	mugger.one = who
	mugger.victim = whom
	mugger._errand = Errand.new(who, ways)
	mugger._number = number
	mugger._random.seed = number * 6053 + 7
	mugger._until = mugger._random.randf_range(FOLLOWS_FOR.x, FOLLOWS_FOR.y)
	return mugger


func wish() -> Vector3:
	return _wish


func face() -> float:
	return _face


## Whether the player may hand over the money now.
func is_asking() -> bool:
	return does == Does.DEMANDS and not over


## Whether they are up to it openly: who strikes them then only defends themselves.
func is_caught_at_it() -> bool:
	return does in [Does.DEMANDS, Does.TAKES, Does.FIGHTS] or does == Does.FLEES and loot > 0 or does == Does.COMES and _drew


func is_armed() -> bool:
	return Panga.of(one.person) != null


## The player hands over that much. False if they are not asking any more.
func pay(much: int) -> bool:
	if not is_asking():
		return false
	loot = much
	_lower()
	_do(Does.TAKES)
	return true


## Hit by the player.
func hurt() -> void:
	if does == Does.FIGHTS:
		brawl.hurt()
	elif does in [Does.FLEES, Does.LEAVES] or one.temper < 0.45:
		_do(Does.FLEES)
	else:
		_fight()


## Cut with a blade: only the boldest go on.
func cut() -> void:
	if one.temper >= 0.9:
		hurt()
		return
	_end_brawl()
	_lower()
	_do(Does.FLEES)


func stop() -> void:
	_end_brawl()
	_lower()
	over = true


func step(delta: float) -> void:
	_wish = Vector3.ZERO
	_face = INF
	if over or not is_instance_valid(victim) or not victim.is_inside_tree() or not victim.visible:
		stop()
		return
	if one.mood == Reaction.Mood.DOWN:
		_end_brawl()
		_lower()
		if loot > 0:
			gives_back.emit(loot)
			loot = 0
		does = Does.LEAVES
		_goal = Vector3.INF
		_time = 0.0
		if one.dead:
			over = true
		return
	_time += delta
	var here: Vector3 = one.person.global_position
	var way: Vector3 = victim.global_position - here
	way.y = 0.0
	var far: float = way.length()
	var there: float = atan2(-way.x, -way.z)
	match does:
		Does.FOLLOWS:
			if far > 32.0 or _time > 40.0:
				over = true
			elif far > BEHIND:
				_wish = _errand.towards(victim.global_position, clampf((far - BEHIND) * 0.8 + 0.7, 0.7, 2.1), delta)
			else:
				# Looks elsewhere when the player turns round.
				_face = there if way.dot(victim.global_basis.z) < 0.0 else there + 1.1
			if _time > _until and far < BEHIND + 4.0:
				_do(Does.COMES)
		Does.COMES:
			_come(delta, far, there)
		Does.DEMANDS:
			_demand(delta, way, there)
		Does.TAKES:
			_face = there
			one.minds(victim.global_position + Vector3.UP * 0.2, 0.4)
			if _time > TAKES_FOR:
				_do(Does.FLEES)
		Does.FIGHTS:
			brawl.step(delta)
			if brawl == null:
				return
			_wish = brawl.wish()
			_face = brawl.face()
			if brawl.over:
				_end_brawl()
				_do(Does.FLEES if one.vitals.health < 60.0 else Does.LEAVES)
		Does.FLEES, Does.LEAVES:
			_go(delta, here, far)


func _come(delta: float, far: float, there: float) -> void:
	one.fright = 0.0
	var runs: bool = _again or victim.gait_now() > 2.4
	if runs:
		_breath -= delta
	if _breath < -2.0 or far > LOSES:
		_lower()
		_do(Does.LEAVES)
		return
	if far < _stands() + 0.1:
		_do(Does.DEMANDS)
		_hold_up()
		shouts.emit("Give me your money! Now!" if not _again else "I said the money!")
		return
	_wish = _errand.towards(victim.global_position, (RUNS.x if _breath > 0.0 else RUNS.y) if runs else 2.4, delta)
	_face = there if far < 3.0 else INF


func _demand(delta: float, way: Vector3, there: float) -> void:
	one.fright = 0.0
	_face = there
	one.minds(victim.global_position + Vector3.UP * 0.5, 0.4)
	var far: float = way.length()
	_wish = way.normalized() * clampf((far - _stands()) * 3.0, -1.2, 1.5)
	if _fists is PangaHands:
		(_fists as PangaHands).threat = 1.0
		if not _drew and (_fists as PangaHands).is_ready():
			_drew = true
			draws.emit()
	elif not _drew:
		_drew = true
	_melee.step(delta, one.person)
	if far > 3.4:
		# Runs from them: after the player.
		_again = true
		_lower()
		_do(Does.COMES)
	elif _time > _until:
		if one.temper < BLUFFS:
			shouts.emit("You are lucky today. I will find you again!")
			_lower()
			_do(Does.LEAVES)
		else:
			_fight()


func _go(delta: float, here: Vector3, far: float) -> void:
	if _goal == Vector3.INF:
		_goal = _refuge(here)
	if far > AWAY or _time > 30.0:
		over = true
		return
	if Errand.flat(_goal, here) < 1.5:
		_goal = Vector3.INF
		return
	_wish = _errand.towards(_goal, 4.7 if does == Does.FLEES else (2.6 if far < 14.0 else 1.5), delta)


## Far from the player, and not past them.
func _refuge(here: Vector3) -> Vector3:
	var best: Vector3 = here
	var most: float = -INF
	for n: int in 14:
		var at: Vector3 = here + Vector3.FORWARD.rotated(Vector3.UP, _random.randf() * TAU) * _random.randf_range(20.0, 34.0)
		var away: float = Errand.flat(at, victim.global_position)
		if away > most and (not _errand.ways.is_ready() or _errand.ways.is_open(at)):
			most = away
			best = at
	return best


func _stands() -> float:
	return STANDS.y if is_armed() else STANDS.x


func _hold_up() -> void:
	if is_instance_valid(_fists):
		return
	_fists = PangaHands.arm(one.person, _melee) if is_armed() else Fists.give(one.person, _melee)
	_fists.guard = true


func _lower() -> void:
	if is_instance_valid(_fists):
		_fists.guard = false
		_fists.let_go()
	_fists = null


func _fight() -> void:
	_lower()
	_drew = true
	does = Does.FIGHTS
	_time = 0.0
	brawl = Brawler.begin(one, victim, _number)
	brawl.might = one.might
	brawl.enough = clampf(lerpf(60.0, 5.0, one.temper), 5.0, 55.0)
	brawl.hits.connect(func(much: float, from: Vector3) -> void: hits.emit(much, from))


func _end_brawl() -> void:
	if brawl != null:
		brawl.stop()
		brawl = null


func _do(what: Does) -> void:
	does = what
	_time = 0.0
	_goal = Vector3.INF
	_errand.restart()
	if what == Does.DEMANDS:
		_until = _random.randf_range(PATIENCE.x, PATIENCE.y)
