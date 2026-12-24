class_name RivalTemper
extends RefCounted
## When one computer rider fights. It looks at the race a few times a second (think) and, between
## looks, works the same attack and block controls a player has (act). It moves nothing itself: where
## it wants to ride is a wish that the race weighs against everyone else who is in the way.
## Difficulty changes how often and how well timed, never how hard.

enum Mood { RIDE, CLOSE_IN, DROP_BACK }

const THINK: float = 0.2 ## s between looks
const NEAR_AHEAD: float = 12.0 ## m along the trail within which someone is worth a thought
const NEAR_ACROSS: float = 3.5
const ALONGSIDE: float = 0.9 ## m between the middles of two bikes aimed for when closing in
const IN_REACH: Vector2 = Vector2(0.7, 1.28) ## m across at which a blow is tried
const TOUCHING: float = 1.12 ## m across under which a shove can be tried
const LEAN_IN: float = 0.3 ## of steering towards the other rider for a shove, as a player would
const CLOSE_LIMIT: float = 6.0 ## s spent trying to get alongside before giving up
const BLOCK_HOLD: float = 0.6 ## s a guard raised against a blow is kept up
const AFTER_ANOTHER: float = 3.0 ## s a rider is left in peace after one rider has had a go
const FORGET: Vector2 = Vector2(40.0, 90.0) ## s for a grudge to fade, by loyalty
const FEUD: float = 2.0 ## the most one rider can be held against

## How each difficulty changes the fighting.
const DIFFICULTY: Dictionary = {
	&"easy": {"often": 0.5, "show": 1.3, "react": 0.3, "guard": 0.5, "aim": 0.6},
	&"normal": {"often": 1.0, "show": 0.9, "react": 0.2, "guard": 0.8, "aim": 0.45},
	&"hard": {"often": 1.4, "show": 0.7, "react": 0.12, "guard": 1.0, "aim": 0.35},
}


## Who is already going for whom, shared by everyone in a race: one attacker to a rider.
class Claims extends RefCounted:
	var holder: Dictionary = {} ## Fighter -> RivalTemper
	var peace: Dictionary = {} ## Fighter -> s of peace still left

	func free_for(target: Fighter, who: RivalTemper) -> bool:
		var has: Variant = holder.get(target)
		return (has == null or has == who) and float(peace.get(target, 0.0)) <= 0.0

	func take(target: Fighter, who: RivalTemper) -> void:
		holder[target] = who

	func give_up(target: Fighter, who: RivalTemper, rest: float) -> void:
		if holder.get(target) == who:
			holder.erase(target)
			peace[target] = rest

	func pass_time(dt: float) -> void:
		for target: Variant in peace.keys():
			peace[target] = float(peace[target]) - dt
			if peace[target] <= 0.0:
				peace.erase(target)

	func clear() -> void:
		holder.clear()
		peace.clear()


## What can be seen at one look.
class Scene extends RefCounted:
	var line: RacingLine ## this rider's
	var progress: float = 0.0 ## along it
	var clock: float = 0.0 ## s since the start
	var others: Array[Fighter] = []
	var fallen: PackedVector3Array = PackedVector3Array() ## riders on the ground or on foot
	var traffic: PackedVector3Array = PackedVector3Array() ## road vehicles about


var character: RivalCharacter
var claims: Claims
var mood: Mood = Mood.RIDE
var target: Fighter ## who is being closed on
var safe: bool = false ## whether the last look found it a fit place to fight
var grudges: Dictionary = {} ## Fighter -> how much
var wait: float = 0.0 ## s before this rider may attack again
var strikes: int = 0 ## attacks asked for

var _fighter: Fighter
var _skill: Dictionary
var _rng := RandomNumberGenerator.new()
var _others: Array[Fighter] = []
var _heard: Dictionary = {} ## Fighter -> true: whose blows are listened for
var _alongside: float = 0.0 ## s the target has been beside
var _closing: float = 0.0 ## s spent closing in
var _drop: float = 0.0 ## s of dropping back still to go
var _drop_from: Fighter
var _block_in: float = -1.0 ## s until the guard goes up
var _block_left: float = 0.0
var _airborne: float = INF ## s since both wheels were off the ground


func _init(p_character: RivalCharacter, difficulty: StringName, p_seed: int, p_claims: Claims) -> void:
	character = p_character
	claims = p_claims
	_skill = DIFFICULTY.get(difficulty, DIFFICULTY[&"normal"])
	_rng.seed = p_seed


## The fighter this temper belongs to. Call before anything else, and again if it changes.
func join(fighter: Fighter) -> void:
	if _fighter == fighter:
		return
	if is_instance_valid(_fighter):
		_fighter.was_hit.disconnect(_on_hit)
	_fighter = fighter
	if fighter != null:
		fighter.was_hit.connect(_on_hit)


## A new race: nothing is remembered.
func reset() -> void:
	drop()
	grudges.clear()
	wait = 0.0
	strikes = 0
	safe = false
	_drop = 0.0
	_block_in = -1.0
	_block_left = 0.0
	_airborne = INF


## Gives up whatever is under way, as when this rider falls.
func drop() -> void:
	_let_go(0.0)
	mood = Mood.RIDE
	_block_in = -1.0
	_block_left = 0.0


func grudge_against(other: Fighter) -> float:
	return grudges.get(other, 0.0)


func think(scene: Scene) -> void:
	if _fighter == null:
		return
	_watch(scene.others)
	var bike: Bike = _fighter.bike
	safe = _fit_place(scene)
	if mood == Mood.CLOSE_IN:
		if not safe or not _can_be_hit(target) or _closing > CLOSE_LIMIT or _apart(target).length() > NEAR_AHEAD:
			_let_go(1.0)
		return
	if mood == Mood.DROP_BACK or not safe or wait > 0.0:
		return
	var best: Fighter = null
	var most: float = 0.0
	for other: Fighter in scene.others:
		if not _can_be_hit(other) or not claims.free_for(other, self):
			continue
		var apart: Vector2 = _apart(other)
		if absf(apart.x) > NEAR_ACROSS or absf(apart.y) > NEAR_AHEAD:
			continue
		var closing: float = (bike.linear_velocity - other.bike.linear_velocity).dot(-bike.global_basis.z)
		var keen: float = _keenness(other, apart.y, closing)
		if keen > most:
			most = keen
			best = other
	# Not at the first chance: the keener, the sooner.
	if best != null and _rng.randf() < most * float(_skill["often"]) * THINK:
		target = best
		claims.take(best, self)
		mood = Mood.CLOSE_IN
		_closing = 0.0
		_alongside = 0.0


## How much, per second, this rider wants a go at another who is `ahead` metres on and is being
## caught at `closing` m/s.
func _keenness(other: Fighter, ahead: float, closing: float) -> float:
	var aggression: float = character.aggression
	var owed: float = grudge_against(other)
	var keen: float = 0.0
	if owed > 0.2:
		keen = lerpf(0.15, 1.2, aggression) * minf(owed, 1.5)
	match character.style:
		"guard":
			# Never starts it, and seldom answers.
			return keen * 0.6 if owed > 0.2 and absf(ahead) < 3.0 else 0.0
		"raid":
			# On the way past only.
			if closing < 0.0 or ahead < -1.0:
				return 0.0
			return keen + aggression * 1.4
		_:
			if absf(ahead) > 4.0:
				return 0.0
			return keen + aggression * aggression * 1.0


## Whether this is a place to take a hand off the bars. The bolder the rider, the less it takes.
func _fit_place(scene: Scene) -> bool:
	var bold: float = character.risk
	var bike: Bike = _fighter.bike
	var line: RacingLine = scene.line
	var speed: float = bike.linear_velocity.length()
	if scene.clock < lerpf(15.0, 8.0, bold) or speed < 4.0:
		return false
	if _airborne < lerpf(2.5, 1.0, bold) or absf(bike.lean_angle()) > lerpf(0.25, 0.45, bold):
		return false
	# No tight bend and no fast one in the next second or so, nor the one just left.
	var tightest: float = 1.0 / lerpf(40.0, 20.0, bold)
	var hardest: float = lerpf(2.2, 3.8, bold)
	var reach: float = maxf(speed * 1.2, 8.0)
	var s: float = -4.0
	while s <= reach:
		var bend: float = absf(line.curvature_at(scene.progress + s))
		if bend > tightest or bend * speed * speed > hardest:
			return false
		s += 4.0
	if _beside_a_drop(line, scene.progress, speed, lerpf(1.6, 2.4, bold)):
		return false
	var at: Vector3 = bike.global_position
	var clear: float = lerpf(30.0, 14.0, bold)
	for lying: Vector3 in scene.fallen:
		if at.distance_squared_to(lying) < clear * clear:
			return false
	for vehicle: Vector3 in scene.traffic:
		if at.distance_squared_to(vehicle) < 35.0 * 35.0:
			return false
	return true


static func _beside_a_drop(line: RacingLine, at: float, speed: float, most: float) -> bool:
	for ahead: float in [0.0, speed * 0.8, speed * 1.6]:
		var point: Vector3 = line.point_at(at + ahead)
		var way: Vector3 = line.direction_at(at + ahead)
		var right := Vector3(-way.z, 0.0, way.x)
		for side: float in [-4.0, 4.0]:
			if point.y - float(line.ground.call(&"height_at", point + right * side)) > most:
				return true
	return false


## One physics step: writes this rider's attack and block into the controls about to be used.
func act(input: RiderInput, dt: float) -> void:
	if _fighter == null:
		return
	var bike: Bike = _fighter.bike
	wait = maxf(wait - dt, 0.0)
	_airborne = 0.0 if bike.air_time > 0.15 else _airborne + dt
	for other: Variant in grudges.keys():
		grudges[other] = float(grudges[other]) - dt / lerpf(FORGET.x, FORGET.y, character.loyalty)
		if grudges[other] <= 0.0 or not is_instance_valid(other):
			grudges.erase(other)
	_guard(input, dt)
	if mood == Mood.DROP_BACK:
		_drop -= dt
		if _drop <= 0.0:
			mood = Mood.RIDE
	if mood != Mood.CLOSE_IN:
		return
	_closing += dt
	if not _can_be_hit(target):
		_let_go(1.0)
		return
	var apart: Vector2 = _apart(target)
	var across: float = absf(apart.x)
	var beside: bool = across > 0.6 and across < 1.5 and absf(apart.y) < 1.0
	_alongside = _alongside + dt if beside else maxf(_alongside - 2.0 * dt, 0.0)
	# Seen to be coming first: nobody is struck by a rider who has only just arrived.
	var show: float = float(_skill["show"]) * (0.6 if character.style == "raid" else 1.0)
	if _alongside < show:
		return
	var side: int = 1 if apart.x > 0.0 else -1
	var shoves: bool = character.style == "hold"
	if shoves:
		input.steer = side * maxf(input.steer * side, LEAN_IN)
	if not safe or input.block or _fighter.state != Fighter.State.IDLE:
		return
	if across < IN_REACH.x or across > IN_REACH.y or absf(apart.y) > float(_skill["aim"]) \
			or _someone_between(side, across):
		return
	if shoves and across < TOUCHING:
		input.attack = RiderInput.Attack.SHOVE
	elif character.style == "guard":
		input.attack = RiderInput.Attack.PUNCH
	else:
		# Only a boot reaches the last of it.
		var hard: float = 0.35 + 0.3 * grudge_against(target) + (0.2 if shoves else 0.0) + (1.0 if across > 1.18 else 0.0)
		input.attack = RiderInput.Attack.KICK if _rng.randf() < hard else RiderInput.Attack.PUNCH
	input.attack_side = side
	strikes += 1
	wait = lerpf(13.0, 7.0, character.aggression) / float(_skill["often"]) * _rng.randf_range(0.85, 1.3)
	wait = maxf(wait, 5.0)
	var struck: Fighter = target
	_let_go(AFTER_ANOTHER)
	if character.style == "guard":
		_fall_back(struck)


## Where this rider would like to be across the trail, m right of the line, or NAN to ride as usual.
## `line` and `at` are this rider's line and progress.
func wished_lane(line: RacingLine, at: float) -> float:
	if _fighter == null:
		return NAN
	if mood == Mood.CLOSE_IN and _can_be_hit(target):
		var there: float = line.nearest(target.bike.global_position, at)
		var theirs: float = line.offset_at(target.bike.global_position, there)
		var mine: float = line.offset_at(_fighter.bike.global_position, at)
		return theirs + (ALONGSIDE if mine >= theirs else -ALONGSIDE)
	# The stubborn one does not give the middle away to anyone close behind.
	if character.style == "hold" and _others.any(func(other: Fighter) -> bool:
			return _can_be_hit(other) and _apart(other).y > -7.0 and _apart(other).y < 1.0):
		return 0.0
	return NAN


## The fastest this rider means to go for the sake of the fight, INF when it does not matter.
func speed_wish() -> float:
	var forward: Vector3 = -_fighter.bike.global_basis.z if _fighter != null else Vector3.ZERO
	if mood == Mood.DROP_BACK and _can_be_hit(_drop_from):
		return maxf(_drop_from.bike.linear_velocity.dot(forward) - 2.0, 4.0)
	if mood != Mood.CLOSE_IN or not _can_be_hit(target):
		return INF
	var ahead: float = _apart(target).y
	# The raider goes through, not alongside.
	var over: float = 1.5 if character.style == "raid" else 0.0
	return maxf(target.bike.linear_velocity.dot(forward) + clampf(ahead * 1.2, -3.0, 4.0) + over, 4.0)


## The guard: up a moment after a blow is seen coming from alongside.
func _guard(input: RiderInput, dt: float) -> void:
	if _block_in >= 0.0:
		_block_in -= dt
		if _block_in < 0.0:
			_block_left = BLOCK_HOLD
	if _block_left > 0.0:
		_block_left -= dt
		input.block = true


func _on_attack(_kind: RiderInput.Attack, side: int, attacker: Fighter) -> void:
	if not is_instance_valid(attacker) or attacker == _fighter or _block_in >= 0.0 or _block_left > 0.0:
		return
	var apart: Vector2 = _apart(attacker)
	# Only a swing this way, from close by, is anything to guard against.
	if absf(apart.x) > 1.8 or absf(apart.y) > 1.5 or signf(apart.x) == float(side):
		return
	var nerve: float = 0.95 if character.style == "guard" else (0.55 if character.style == "hold" else 0.35)
	if _rng.randf() < nerve * float(_skill["guard"]):
		_block_in = float(_skill["react"]) * _rng.randf_range(0.6, 1.2)
	if character.style == "guard":
		_fall_back(attacker)


func _on_hit(attacker: Fighter, _kind: RiderInput.Attack, _impulse: Vector3, blocked: bool) -> void:
	grudges[attacker] = minf(grudge_against(attacker) + (0.6 if blocked else 1.0), FEUD)
	if character.style == "guard":
		_fall_back(attacker)


func _fall_back(from: Fighter) -> void:
	if mood == Mood.CLOSE_IN:
		return
	mood = Mood.DROP_BACK
	_drop_from = from
	_drop = 3.0


func _let_go(rest: float) -> void:
	if target != null and is_instance_valid(target):
		claims.give_up(target, self, rest)
	elif target != null:
		claims.holder.erase(target)
	target = null
	if mood == Mood.CLOSE_IN:
		mood = Mood.RIDE
		wait = maxf(wait, 2.0)


## Listens to everyone, to see their blows coming.
func _watch(others: Array[Fighter]) -> void:
	_others = others
	for other: Fighter in others:
		if not _heard.has(other):
			_heard[other] = true
			other.attacked.connect(_on_attack.bind(other))


## Untyped, because a rider remembered from a moment ago may have left the race.
func _can_be_hit(other: Variant) -> bool:
	return is_instance_valid(other) and other != _fighter and is_instance_valid(other.bike) \
			and not other.bike.is_crashed and not other.bike.freeze


## x: how far to the right of this bike another is, y: how far ahead.
func _apart(other: Fighter) -> Vector2:
	var to: Vector3 = _fighter.bike.global_basis.inverse() * (other.bike.global_position - _fighter.bike.global_position)
	return Vector2(to.x, -to.z)


## Whether a third rider is in the way of a blow, and would get it instead.
func _someone_between(side: int, across: float) -> bool:
	return _others.any(func(other: Fighter) -> bool:
		if other == target or not _can_be_hit(other):
			return false
		var apart: Vector2 = _apart(other)
		return apart.x * side > 0.0 and apart.x * side < across and absf(apart.y) < 1.0)
