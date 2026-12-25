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
const ALONGSIDE: float = 0.95 ## m between the middles of two bikes aimed for when closing in
const ABREAST: float = 1.2 ## m, the same where it is no place to fight: beside them with room to spare
const EDGE: float = 0.6 ## m from the line past which somebody has too little trail on that side of them
const IN_REACH: Vector2 = Vector2(0.7, 1.28) ## m across at which a blow is tried
const TOUCHING: float = 1.12 ## m across under which a shove can be tried
const LEAN_IN: float = 0.3 ## of steering towards the other rider for a shove, as a player would
const CLOSE_LIMIT: float = 11.0 ## s spent trying to get alongside before giving up
const WAIT_OUT: float = 7.0 ## s of bend or other unfit going that somebody being closed on is followed through
# How far along from another a rider starts to think of closing on them: in a real race two bikes are
# rarely level by chance, so whoever wants a fight has to go and make them so.
const RAID_REACH: Vector2 = Vector2(-4.0, 12.0) ## m ahead of the raider, least and most
const HOLD_REACH: float = 7.0 ## m back for the one who shoves, who can always slow for somebody
const HOLD_CHASE: float = 2.0 ## m on beyond which they only go after somebody they are catching
const LOST_AFTER: float = 6.0 ## s after which somebody still this far on is let go
const LOST_AHEAD: float = 3.0 ## m
const BLOCK_HOLD: float = 0.6 ## s a guard raised against a blow is kept up
const PLAYER_DRAW: float = 2.0 ## times as keen on a player as on another computer rider
const AFTER_ANOTHER: float = 3.0 ## s a rider is left in peace after one rider has had a go
const FORGET: Vector2 = Vector2(40.0, 90.0) ## s for a grudge to fade, by loyalty
const FEUD: float = 2.0 ## the most one rider can be held against
# Riders who like a fight do not care to ride alone: they wait a little for whoever is behind and
# try a little harder to reach whoever is ahead. It only changes how hard they try.
const COMPANY_NEAR: float = 12.0 ## m along the trail within which a rider has company
const COMPANY_BEHIND: float = 45.0 ## m back that somebody is still worth waiting for
const RAIDER_WAITS: float = 3.0 ## m: the raider only fights going past, so waits until all but passed
const COMPANY_AHEAD: float = 60.0 ## m on that somebody is still worth chasing
const COMPANY_EASE: float = 0.1 ## most taken off the speeds aimed for, to be caught up with
const COMPANY_PUSH: float = 0.03 ## most added to them, to catch somebody
const COMPANY_TIME: float = 2.0 ## s to take up all of either, or to drop it
const RIDES_ON: float = 30.0 ## s after a blow for which the raider waits for nobody
const COMPANY_OFF: float = 400.0 ## m before the finish from which everyone rides flat out

## How each difficulty changes the fighting.
const DIFFICULTY: Dictionary = {
	&"easy": {"often": 0.5, "show": 1.3, "react": 0.3, "guard": 0.5, "aim": 0.65},
	&"normal": {"often": 1.0, "show": 0.9, "react": 0.2, "guard": 0.8, "aim": 0.55},
	&"hard": {"often": 1.4, "show": 0.7, "react": 0.12, "guard": 1.0, "aim": 0.45},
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
		for key: Variant in holder.keys():
			if not is_instance_valid(key):
				holder.erase(key)
		for target: Variant in peace.keys():
			if not is_instance_valid(target):
				peace.erase(target)
				continue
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
	var players: Array[Fighter] = [] ## those of `others` that somebody is playing
	var others: Array[Fighter] = []
	var fallen: PackedVector3Array = PackedVector3Array() ## riders on the ground or on foot
	var traffic: PackedVector3Array = PackedVector3Array() ## road vehicles about


var character: RivalCharacter
var claims: Claims
var mood: Mood = Mood.RIDE
var target: Fighter ## who is being closed on
var safe: bool = false ## whether the last look found it a fit place to fight
var calm: bool = false ## whether it found nothing about: no drop, traffic or anybody on the ground
var grudges: Dictionary = {} ## Fighter -> how much
var wait: float = 0.0 ## s before this rider may attack again
var strikes: int = 0 ## attacks asked for
var company: float = 0.0 ## added to how hard this rider tries, for the sake of having somebody by

var _fighter: Fighter
var _skill: Dictionary
var _rng := RandomNumberGenerator.new()
var _others: Array[Fighter] = []
var _heard: Dictionary = {} ## Fighter -> true: whose blows are listened for
var _alongside: float = 0.0 ## s the target has been beside
var _closing: float = 0.0 ## s spent closing in
var _unfit: float = 0.0 ## s of those, on end, where it was no place to fight
var _rides_on: float = 0.0 ## s of waiting for nobody still to go
var _side: float = 0.0 ## of the target, -1 left or 1 right, settled once so that it is not dithered over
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
	company = 0.0
	_rides_on = 0.0
	safe = false
	calm = false
	_drop = 0.0
	_block_in = -1.0
	_block_left = 0.0
	_airborne = INF


## What to add to how hard this rider tries. `gaps` is how far on along the trail every other rider
## still racing is, negative behind; `to_go` is the metres left to the finish.
func keep_company(gaps: PackedFloat32Array, to_go: float, dt: float) -> float:
	_rides_on = maxf(_rides_on - dt, 0.0)
	var wanted: float = 0.0
	if character.style != "guard" and to_go > COMPANY_OFF:
		var ahead: float = INF
		var behind: float = INF
		for gap: float in gaps:
			if gap > 0.0:
				ahead = minf(ahead, gap)
			else:
				behind = minf(behind, -gap)
		# Somebody to catch comes before somebody to wait for, or two slow riders hold each other back.
		var waits_from: float = RAIDER_WAITS if character.style == "raid" else COMPANY_NEAR
		if ahead > COMPANY_NEAR and behind > waits_from:
			if ahead <= COMPANY_AHEAD:
				wanted = COMPANY_PUSH
			elif behind <= COMPANY_BEHIND and _rides_on <= 0.0:
				wanted = -COMPANY_EASE
		wanted *= minf(character.aggression * 1.7, 1.0)
	# Going for somebody further on, they try for them too.
	if mood == Mood.CLOSE_IN and _can_be_hit(target) and to_go > COMPANY_OFF and _apart(target).y > 1.0:
		wanted = COMPANY_PUSH
	var rate: float = (COMPANY_EASE if wanted < 0.0 or company < 0.0 else COMPANY_PUSH) / COMPANY_TIME
	company = move_toward(company, wanted, rate * dt)
	return company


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
	calm = _nothing_about(scene)
	safe = calm and _steady(scene)
	if mood == Mood.CLOSE_IN:
		if not _can_be_hit(target) or _closing > CLOSE_LIMIT or _unfit > WAIT_OUT \
				or (_closing > LOST_AFTER and _apart(target).y > LOST_AHEAD) or _apart(target).length() > NEAR_AHEAD * 1.5:
			_let_go(1.0)
		return
	# Coming up beside somebody is not fighting them: it starts in a bend too, the blow waits.
	if mood == Mood.DROP_BACK or not calm or wait > 0.0:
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
		var keen: float = _keenness(other, apart.y, closing) * (PLAYER_DRAW if other in scene.players else 1.0)
		if keen > most:
			most = keen
			best = other
	# Not at the first chance: the keener, the sooner.
	if best != null and _rng.randf() < most * float(_skill["often"]) * THINK:
		target = best
		claims.take(best, self)
		mood = Mood.CLOSE_IN
		_closing = 0.0
		_unfit = 0.0
		_alongside = 0.0
		_side = 0.0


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
			# On the way past only, or with somebody they are at least not losing.
			if closing < -2.0 or ahead < RAID_REACH.x or ahead > RAID_REACH.y:
				return 0.0
			return keen + aggression * 1.4
		_:
			if ahead < -HOLD_REACH or ahead > HOLD_REACH or (ahead > HOLD_CHASE and closing < 0.5):
				return 0.0
			return keen + aggression * aggression * 1.0


## Whether the riding leaves a hand to take off the bars. The bolder the rider, the less it takes.
func _steady(scene: Scene) -> bool:
	var bold: float = character.risk
	var bike: Bike = _fighter.bike
	var line: RacingLine = scene.line
	var speed: float = bike.linear_velocity.length()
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
	return true


## Whether there is nothing about that makes it no place to start trouble at all.
func _nothing_about(scene: Scene) -> bool:
	var bold: float = character.risk
	var bike: Bike = _fighter.bike
	var line: RacingLine = scene.line
	var speed: float = bike.linear_velocity.length()
	if scene.clock < lerpf(15.0, 8.0, bold) or speed < 4.0:
		return false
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
	if not safe:
		_unfit += dt
	else:
		_unfit = 0.0
	var apart: Vector2 = _apart(target)
	var across: float = absf(apart.x)
	# Beside them is seen whether or not it is a place to fight; only the blow has to wait for one.
	var beside: bool = across > 0.6 and across < ABREAST + 0.2 and absf(apart.y) < 1.2
	_alongside = _alongside + dt if beside else maxf(_alongside - 2.0 * dt, 0.0)
	if not safe:
		return
	# Seen to be coming first: nobody is struck by a rider who has only just arrived.
	var show: float = float(_skill["show"]) * (0.6 if character.style == "raid" else 1.0)
	if _alongside < show:
		return
	var side: int = 1 if apart.x > 0.0 else -1
	var shoves: bool = character.style == "hold"
	if shoves:
		input.steer = side * maxf(input.steer * side, LEAN_IN)
	if input.block or _fighter.state != Fighter.State.IDLE:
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
	if character.style == "raid":
		_rides_on = RIDES_ON
	var struck: Fighter = target
	_let_go(AFTER_ANOTHER)
	if character.style == "guard":
		_fall_back(struck)


## Who this rider is moving in on just now and so does not steer away from, or null. Through a bend
## or past anything that makes it no place to fight they are kept clear of like anyone.
func closing_on() -> Fighter:
	return target if mood == Mood.CLOSE_IN and safe and _can_be_hit(target) else null


## Who this rider is coming up beside, as long as there is nothing about, whether or not the blow can
## be struck yet; or null.
func drawing_up_to() -> Fighter:
	return target if mood == Mood.CLOSE_IN and calm and _can_be_hit(target) else null


## Where this rider would like to be across the trail, m right of the line, or NAN to ride as usual.
## `line` and `at` are this rider's line and progress.
func wished_lane(line: RacingLine, at: float) -> float:
	if _fighter == null:
		return NAN
	if mood == Mood.CLOSE_IN and calm and _can_be_hit(target):
		var there: float = line.nearest(target.bike.global_position, at)
		var theirs: float = line.offset_at(target.bike.global_position, there)
		var mine: float = line.offset_at(_fighter.bike.global_position, at)
		if _side == 0.0:
			# The side already on, or from dead astern the side with more of the trail.
			_side = signf(mine - theirs) if absf(mine - theirs) > 0.3 else (-1.0 if theirs > 0.0 else 1.0)
		if theirs * _side > EDGE and absf(_apart(target).y) > 1.5:
			_side = -_side
		return theirs + _side * (ALONGSIDE if safe else ABREAST)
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
	if not is_instance_valid(attacker) or attacker == _fighter:
		return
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
	for key: Variant in _heard.keys():
		if not is_instance_valid(key):
			_heard.erase(key)
	for other: Fighter in others:
		if is_instance_valid(other) and not _heard.has(other):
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
