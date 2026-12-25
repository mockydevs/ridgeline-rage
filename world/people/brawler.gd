class_name Brawler
extends RefCounted
## Somebody who has been hit and hits back: comes close, keeps their fists up, strikes when they see a
## chance, and has enough when it hurts too much or the other one leaves. Whoever runs the place moves
## them by wish() and face(), and calls step() once a frame before that.

signal draws ## a panga comes out
signal hits(damage: float, from: Vector3) ## a blow has reached the other one, by a fist as high as that

const NEAR: float = 1.14 ## m they keep between the two
const COMES: float = 1.7 ## m/s
const LEAVES: float = 7.0 ## m at which they let the other one go
const LASTS: float = 16.0 ## s at most without a blow from either side
const ENOUGH: float = 38.0 ## health at which they run
const PAUSES: Vector2 = Vector2(0.55, 1.5) ## s between two blows
const SLIPS: Vector2 = Vector2(0.10, 0.36) ## how often a blow is seen in time, by the meek and by the bold
const BELLY: float = 1.1 ## m, how high a blow to the body comes
const BLADE: Vector3 = Vector3(1.52, 1.9, 1.32) ## m with a panga: between the two, while it is only held up, and going in
const THREATS: Vector2 = Vector2(1.6, 2.6) ## s that it is only held up
const BLADE_PAUSES: Vector2 = Vector2(1.1, 2.1)
const LOSES: float = 0.3 ## the chance that a blow knocks it out of the hand
const ANGLE: float = 0.6 ## rad to each side

var one: Reaction
var foe: Node3D
var melee := Melee.new()
var fists: Fists
var might: float = 1.0 ## times the harm of a blow
var enough: float = ENOUGH
var panga: Panga ## if they carry one
var over: bool = false ## done; whoever began it calls stop()

var _threat: float = 0.0 # s it is still only held up
var _pause: float = 0.6
var _time: float = 0.0
var _shown: bool = false
var _round: float = 0.0
var _random := RandomNumberGenerator.new()


static func begin(who: Reaction, against: Node3D, number: int = 0) -> Brawler:
	var brawl := Brawler.new()
	brawl.one = who
	brawl.foe = against
	brawl._random.seed = number * 7919 + 5
	brawl._pause = brawl._random.randf_range(0.5, 0.9)
	brawl.panga = Panga.of(who.person)
	if brawl.panga != null:
		brawl.melee.weapon = &"panga"
		brawl._threat = brawl._random.randf_range(THREATS.x, THREATS.y)
		brawl.fists = PangaHands.arm(who.person, brawl.melee)
	else:
		brawl.fists = Fists.give(who.person, brawl.melee)
	brawl.fists.guard = true
	brawl.melee.folk = brawl._reaches
	return brawl


## Hit again: goes on longer, and the blow under way is lost.
func hurt() -> void:
	_time = 0.0
	melee.stop()
	_pause = maxf(_pause, 0.45)
	if panga != null:
		_threat = 0.0 # no more warnings
		if _random.randf() < LOSES:
			disarm()


## The panga flies out of the hand, and it goes on with the fists.
func disarm() -> void:
	if panga == null:
		return
	if panga.drawn:
		panga.drop((one.person.global_position - foe.global_position).normalized().cross(Vector3.UP) * 1.6, one.height)
	panga = null
	melee.stop()
	melee.weapon = &"fists"
	fists.let_go()
	fists = Fists.give(one.person, melee)
	fists.guard = true


## m they keep between the two.
func _near() -> float:
	return NEAR if panga == null else (BLADE.y if _threat > 0.0 else BLADE.x)


## A blow comes: now and then they are out of its way.
func sees_blow() -> void:
	if not over and one.is_calm() and _random.randf() < lerpf(SLIPS.x, SLIPS.y, one.temper) and fists.slips():
		melee.stop()
		_pause = minf(_pause, 0.45) # and then hit back


## Where the head of the other one is now, which ducks and leans.
func _face_of_foe() -> Vector3:
	var who: Person = (foe as Walker).person if foe is Walker else foe as Person
	return who.global_transform * who.joint("Head") if who != null else foe.global_position + Vector3.UP * 1.56


func _way() -> Vector3:
	var way: Vector3 = foe.global_position - one.person.global_position
	way.y = 0.0
	return way


func step(delta: float) -> void:
	if not is_instance_valid(foe) or not foe.is_inside_tree():
		over = true
		return
	_time += delta
	_round += delta
	var way: Vector3 = _way()
	if one.mood in [Reaction.Mood.DOWN, Reaction.Mood.FLEES] or _time > LASTS or way.length() > LEAVES:
		over = true
		return
	if one.vitals.health < enough:
		over = true
		one.frighten(foe.global_position, 3.0)
		return
	one.fright = 0.0 # anger is stronger
	one.sidles = one.is_calm() and way.length() < 2.1
	one.minds(foe.global_position + Vector3.UP * 0.4, 0.5)
	fists.target = _face_of_foe() - way.normalized() * 0.09
	if panga != null and not _warns(delta, way):
		return
	_pause -= delta * float(one.is_calm())
	if _pause <= 0.0 and one.is_calm() and way.length() < _near() + 0.14 and way.angle_to(-one.person.global_basis.z) < ANGLE and melee.strike():
		_time = 0.0
		# Now and then two at once.
		_pause = 0.42 if _random.randf() < 0.3 else _random.randf_range(PAUSES.x, PAUSES.y)
		if panga != null:
			_pause = _random.randf_range(BLADE_PAUSES.x, BLADE_PAUSES.y)
	melee.step(delta, one.person)


## Holds it up first and lets the other one choose. True once it is meant.
func _warns(delta: float, way: Vector3) -> bool:
	var hands := fists as PangaHands
	if not _shown and hands.is_ready():
		_shown = true
		draws.emit()
	if _threat > 0.0 and hands.is_ready():
		# Whoever comes on is not warned for long.
		_threat -= delta * (3.0 if way.length() < 1.3 else 1.0)
	hands.threat = 1.0 if _threat > 0.0 or way.length() < 1.25 else 0.0 # not into whoever stands too close
	return hands.is_ready() and _threat <= 0.0


## m/s, in the world.
func wish() -> Vector3:
	if over:
		return Vector3.ZERO
	var way: Vector3 = _way()
	var gap: float = way.length() - _near()
	if gap > 0.9:
		return way.normalized() * COMES
	if melee.part in [Melee.Part.WIND, Melee.Part.STRIKE]:
		return way.normalized() * clampf((way.length() - (0.98 if panga == null else BLADE.z)) * 7.0, 0.0, 1.6) # in with the blow
	# Close up they step round each other a little.
	return way.normalized() * clampf(gap * 4.5, -1.5, 1.3) + way.normalized().cross(Vector3.UP) * sin(_round * 0.9) * 0.28


func face() -> float:
	var way: Vector3 = _way()
	return atan2(-way.x, -way.z)


func stop() -> void:
	one.sidles = false
	melee.stop()
	if panga != null and is_instance_valid(panga) and one.mood == Reaction.Mood.DOWN:
		panga.drop(Vector3.ZERO, one.height)
		panga = null
	if is_instance_valid(fists):
		fists.guard = false
		fists.let_go()


func _reaches(_from: Vector3, _ahead: Vector3, reach: float, damage: float) -> bool:
	var way: Vector3 = _way()
	if way.length() < reach + 0.05 and way.angle_to(-one.person.global_basis.z) < ANGLE + 0.15:
		fists.meets()
		if panga != null:
			var whom: Person = (foe as Walker).person if foe is Walker else foe as Person
			if whom != null and not whom.motion.fight.is_slipping():
				Wounded.cut(whom, panga.cuts(), way.normalized(), damage * might)
		hits.emit(damage * might, one.person.global_position + Vector3.UP * (BELLY if fists.is_low() else Fists.FACE))
	return true
