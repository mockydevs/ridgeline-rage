class_name Police
extends Node3D
## The police of a town, on foot. Somebody who saw a blow phones them, and after a while two come from out
## of sight; more, and at a run, for whoever goes on. They go to where the player was last seen, look
## round, and take whoever stands still. Out of their sight long enough one is forgotten. How badly
## one is wanted is in `alarm`, which whoever chases by road can read as well. For anything serious a
## pickup brings them, if a road leads there.

signal called ## somebody has phoned
signal arrived ## they are here and see the player
signal caught ## the player stands still beside them
signal lost ## nobody looks for the player any more
signal hits(damage: float, from: Vector3) ## an officer defends themselves
signal shot(damage: float, from: Vector3) ## a bullet of theirs has reached the player
signal bang(at: Vector3) ## one of them has fired
signal recognised ## somebody knows the hunted one, and phones

const LOOKS: Array[String] = ["man3", "woman3", "man6", "man4"]
const COMING: PackedInt32Array = [0, 2, 3, 4, 4, 4] ## how many for each level
const DRIVES: int = 2 ## the level from which they come by car
const AFTER: float = 25.0 ## s from one car to the next
const TOO_FAR: float = 110.0 ## m from the car to where the player is by now, and it drives on
const DOORS: float = 0.7 ## s from one who gets out to the next
const PHONES: Vector2 = Vector2(4.0, 7.0) ## s until somebody who saw it has called, and
const RINGS: float = 2.5 ## s before that, that one sees them phone, and
const TELLS: float = 14.0 ## s until the one who was hit has, if nobody else saw it
const FROM: Vector2 = Vector2(32.0, 46.0) ## m away they come from
const DETOUR: float = 85.0 ## m of way to the player that is still near enough to come from
const MOVED: float = 30.0 ## m the player gets from where the ways are known before they are looked at anew
const SEES: float = 34.0 ## m by day
const KNOWN: float = 4.0 ## s an armed one goes on without seeing the player, who has just been there
const PACE: Vector3 = Vector3(1.9, 3.5, 5.1) ## m/s: calmly, in a hurry, and as fast as they can
const BREATH: float = 9.0 ## s that they can run like that
const BLENDS: float = 2.0 ## m/s at most, among others, that nobody looks at twice
const SEARCHES: Vector2 = Vector2(8.0, 20.0) ## m round where the player was last seen
const LATE: float = 45.0 ## s after which they are given up, even if nobody could get there
const HAS: float = 1.0 ## m at which they get hold of somebody who runs
const TAKES: float = 1.5 ## m
const HOLDS: float = 1.3 ## s beside somebody who stands still until they have them
const APART: float = 1.1 ## m between two of them
const STILL: float = 1.0 ## m/s
const GONE: float = 38.0 ## m at which one who walks off is taken away
const FORGETS: float = 22.0 ## s unseen for each level
## From the head's joint to the top of the head in m, and how wide the head is for a cap.
const CAPS: Dictionary = {"man3": Vector2(0.133, 0.94), "woman3": Vector2(0.141, 0.96), "man6": Vector2(0.142, 0.96), "man4": Vector2(0.153, 1.02)}
const DEEP: float = 0.072 ## m that the band sits below the top of the head

const HUNTS: int = 4 ## the least level for whoever has a stolen gun
const KNOWS: float = 14.0 ## m at which anybody in the street knows the hunted one
const STARES: float = 2.5 ## s that they look before they are sure
const SPOTTED: float = 4.0 ## m/s on wheels or in a boat up to which people see who it is
const LEFT_BEHIND: float = 60.0 ## m at which one who was shot is taken away

static var _cap_mesh: ArrayMesh


class Officer extends RefCounted:
	var person: Person
	var one: Reaction
	var brawl: Brawler
	var out: bool = false ## on duty in the street
	var sees: bool = false
	var errand: Errand
	var looks: float = 0.0
	var looked: float = 0.0 ## s they have looked round where nobody was
	var search := Vector3.INF ## where they look next
	var breath: float = BREATH
	var beside: float = 0.0 ## rad round the player that they come to
	var unit: SpecialUnit ## with the gun in the hand
	var special: bool = false ## of the armed ones, in helmet and vest
	var robbed: bool = false ## of their gun
	var fallen: bool = false ## shot: they do not get up


var alarm := Alarm.new()
var player: Walker
var ride: RigidBody3D ## the bike, car or boat that the player is in; null on foot
var pursuit := Pursuit.new()
var town: TownLife
var ways := TownWays.new()
var last_seen := Vector3.INF ## where one of them, or whoever phoned, saw the player last
var armed: bool = false ## the player has a blade in the hand
var streets: Callable ## () -> Traffic or null: the streets that their car can come by
var patrol: EmergencyCar
var active: bool = true ## the player is on foot and can be taken
var officers: Array[Officer] = []
var hunted: bool = false ## the player has a stolen gun or has shot: they come armed, and nobody is arrested
var gun_out: bool = false ## the player holds one for everybody to see
var public: Callable ## () -> Array[Person]: who is in the street

var _calls: float = -1.0
var _aboard: int = 0 # who still sits in the car
var _steps_out: float = 0.0
var _drives: float = 0.0 # s until they send a car again
var _goes_home: float = 0.0
var _worse: int = 0
var _rings: bool = false
var _went := Vector3.ZERO # which way the player ran then
var _there: bool = false # somebody has been where the player was last seen
var _late: float = 0.0
var _holds: float = 0.0
var _next: float = 0.0
var _knows: float = 0.0
var _looks_at: float = 0.0
var _shots: WeaponEffects
var _bangs: WeaponAudio
var _met: bool = false
var _around := Commotion.new()
var _random := RandomNumberGenerator.new()


func _init() -> void:
	alarm.forgets_after = FORGETS
	pursuit.police = self
	add_child(pursuit)
	_random.seed = 41


## The player has hit somebody. seen_by: how many others saw it. down: they lie on the ground.
func report(at: Vector3, seen_by: int, down: bool) -> void:
	_worse = maxi(_worse, 3 if armed else (2 if down else 1))
	if alarm.level > 0 and _anybody_sees():
		last_seen = at
		alarm.raise(1 if down else 0, _worse)
		return
	var wait: float = _random.randf_range(PHONES.x, PHONES.y) if seen_by > 0 else (-1.0 if down else TELLS)
	if wait > 0.0 and (_calls < 0.0 or wait < _calls):
		_rings = seen_by > 0
		_calls = wait
		last_seen = at


## Somebody who was robbed has got through: they come at once, to where the thief was last seen.
func call_in(at: Vector3) -> void:
	_worse = maxi(_worse, 1)
	if _calls < 0.0 and alarm.level == 0:
		called.emit()
	last_seen = at
	_calls = 0.0


## Somebody has been killed: everybody who can is looking for the player.
func report_death(at: Vector3, seen_by: int) -> void:
	_worse = maxi(_worse, 3)
	if seen_by > 0 or alarm.level > 0:
		last_seen = at
		_calls = 2.0 if alarm.level == 0 else 0.0


## The player looks different now. Unless somebody saw it, they look for the wrong person.
func disguise() -> bool:
	if alarm.level == 0 or _anybody_sees():
		return false
	alarm.clear()
	hunted = false
	_forget()
	lost.emit()
	return true


## The officer who lies there with a gun still on them, or null.
func gun_near(at: Vector3) -> Officer:
	for officer: Officer in officers:
		if officer.out and not officer.robbed and officer.one.mood == Reaction.Mood.DOWN and Errand.flat(officer.person.global_position, at) < 1.7:
			return officer
	return null


## Takes it: from now on the player is hunted. Which gun it is.
func take_gun(officer: Officer) -> StringName:
	officer.robbed = true
	var which: StringName = officer.unit.gun.id if officer.unit != null else &"service_pistol"
	if officer.unit != null:
		officer.unit.drop()
	hunt(player.global_position)
	return which


## The armed ones are sent for at once.
func hunt(at: Vector3, least: int = HUNTS) -> void:
	hunted = true
	_worse = maxi(_worse, least)
	last_seen = at
	alarm.raise(0, least)
	_calls = -1.0
	# Those who are here already draw their pistols.
	for n: int in officers.size():
		var officer: Officer = officers[n]
		if officer.out and officer.unit == null and not officer.robbed and officer.one.mood != Reaction.Mood.DOWN:
			_end_brawl(officer)
			officer.unit = SpecialUnit.new(officer.one, n, &"service_pistol")


## The player has fired: everybody for some streets has heard it.
func hears_shot(at: Vector3) -> void:
	hunted = true
	_worse = HUNTS
	if alarm.level > 0:
		last_seen = at
		alarm.raise(0, HUNTS)
	elif _calls < 0.0:
		_calls = _random.randf_range(PHONES.x, PHONES.y)
		_rings = true
		last_seen = at


## A bullet of the player's has met one of them.
func take_shot(who: Person, from: Vector3, damage: float) -> bool:
	for officer: Officer in officers:
		if officer.person != who or not officer.out or officer.one.mood == Reaction.Mood.DOWN:
			continue
		hunt(at(), Alarm.MOST)
		_end_brawl(officer)
		if officer.unit != null:
			officer.unit.pinned = 1.6
			if officer.one.vitals.health <= damage * 0.6:
				officer.unit.stand() # falls from there
		if officer.one.struck(from, damage * (0.6 if officer.unit != null else 1.0)):
			officer.fallen = true
			officer.one.tumble.for_good = true
			if officer.unit != null:
				officer.unit.lower()
				officer.unit.stand()
		return true
	return false


## Who of them can be seen, and hit.
func in_street() -> Array[Person]:
	var all: Array[Person] = []
	for officer: Officer in officers:
		if officer.out and not officer.fallen:
			all.append(officer.person)
	return all


## Nobody looks for the hunted one just now, but anybody who knows the face phones.
func _recognise(delta: float) -> void:
	if not (hunted or gun_out) or alarm.level > 0 or _calls >= 0.0 or not public.is_valid() or not player.visible and (ride == null or pace() > SPOTTED):
		_knows = 0.0
		return
	_looks_at -= delta
	if _looks_at > 0.0:
		return
	_looks_at = 0.5
	var seen: bool = false
	for who: Person in public.call() as Array[Person]:
		if Errand.sees(who, player, KNOWS) if ride == null else who.global_position.distance_to(at()) < KNOWS * 0.6:
			seen = true
			break
	_knows = _knows + (1.0 if gun_out else 0.5) if seen else maxf(_knows - 0.25, 0.0)
	if _knows >= STARES:
		_knows = 0.0
		_worse = HUNTS
		hunted = true
		last_seen = at()
		_rings = true
		_calls = _random.randf_range(PHONES.x, PHONES.y)
		recognised.emit()


## One of the armed ones fights: from place to place, not more than half of them on the move at once.
func _fight(officer: Officer, delta: float) -> void:
	var here: Vector3 = officer.person.global_position
	var to: Vector3 = at() - here
	to.y = 0.0
	var far: float = to.length()
	var unit: SpecialUnit = officer.unit
	var moving: int = 0
	var fighting: int = 0
	var places: PackedVector3Array = []
	for other: Officer in officers:
		if other != officer and other.out and not other.fallen and other.unit != null and other.unit.is_armed():
			fighting += 1
			moving += int(other.unit.does == SpecialUnit.Does.MOVES and other.unit.knows > 0.0)
			places.append(other.unit.spot if other.unit.spot != Vector3.INF else other.person.global_position)
	if unit.spot == Vector3.INF or unit.fights(at(), moving * 2 < fighting + 1, delta):
		unit.choose(at(), places, ways.is_open if ways.is_ready() else Callable(), town.height_of if town != null else Callable())
	var runs: bool = unit.does == SpecialUnit.Does.MOVES
	officer.one.sidles = not runs
	if runs:
		officer.one.step(delta, _apart(officer, _towards(officer, unit.spot, PACE.z if far > 14.0 else PACE.y * 1.15, delta)) if not unit.is_down() else Vector3.ZERO, null)
	else:
		officer.one.step(delta, Vector3.ZERO, null, atan2(-to.x, -to.z))
	if not officer.sees or not unit.fires(at(), delta):
		return
	var from: Vector3 = officer.unit.hands.muzzle()
	shoot(officer.unit.gun, from, officer.unit.hits(far, pace(), player.swimming), SpecialUnit.HURTS)


## One bullet at the player, that hits or goes past.
func shoot(gun: WeaponDef, from: Vector3, hit: bool, hurts: float) -> void:
	var to: Vector3 = at() + Vector3.UP * (0.2 if player.swimming and ride == null else 1.15)
	if not hit:
		to += Vector3(_random.randf_range(-1.0, 1.0), _random.randf_range(-0.3, 0.8), _random.randf_range(-1.0, 1.0)).normalized() * _random.randf_range(0.5, 1.2)
	var way: Vector3 = (to - from).normalized()
	if _shots == null:
		_shots = WeaponEffects.new()
		_bangs = WeaponAudio.new()
		add_child(_shots)
		add_child(_bangs)
	_bangs.play_fire(gun, from)
	_shots.spawn_muzzle(gun, from, way)
	_shots.spawn_tracer(from, to if hit else from + way * 45.0)
	bang.emit(from)
	if hit:
		shot.emit(hurts, from)


func _forget() -> void:
	_worse = 0
	_met = false
	_there = false
	_late = 0.0


## The player's blow, if one of them stands there: see TownLife.take_blow.
func take_blow(from: Vector3, ahead: Vector3, reach: float, damage: float, side: float, body: bool = false, edge: Vector3 = Vector3.INF) -> bool:
	for officer: Officer in officers:
		if not officer.out or officer.one.mood == Reaction.Mood.DOWN:
			continue
		var way: Vector3 = officer.person.global_position - from
		way.y = 0.0
		if way.length() > reach or way.length() > 0.1 and way.angle_to(ahead) > 0.75 or officer.person.motion.fight.is_slipping():
			continue
		alarm.raise(1, 4 if armed else 2)
		last_seen = at()
		if officer.one.struck(from, damage, side, body, edge):
			_end_brawl(officer)
		elif officer.unit != null:
			pass
		elif officer.brawl != null:
			officer.brawl.hurt()
		else:
			officer.brawl = Brawler.begin(officer.one, player, officers.find(officer) + 20)
			officer.brawl.hits.connect(func(much: float, there: Vector3) -> void: hits.emit(much, there))
		return true
	return false


## A blow is on its way to this one, who may see it come.
func sees_blow(who: Person) -> void:
	for officer: Officer in officers:
		if officer.person == who and officer.brawl != null:
			officer.brawl.sees_blow()


## The nearest officer before the player, or null.
func before(from: Vector3, ahead: Vector3, reach: float, wide: float) -> Person:
	for officer: Officer in officers:
		var way: Vector3 = officer.person.global_position - from
		way.y = 0.0
		if officer.out and officer.one.mood != Reaction.Mood.DOWN and way.length() < reach and way.angle_to(ahead) < wide:
			return officer.person
	return null


## Everybody goes home, and nothing is remembered.
func stand_down() -> void:
	alarm.clear()
	hunted = false
	_calls = -1.0
	_rings = false
	_holds = 0.0
	_forget()
	_send_off()
	pursuit.end()
	for officer: Officer in officers:
		_dismiss(officer)


func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	if not is_instance_valid(player) or not player.is_inside_tree():
		return
	if _calls >= 0.0:
		_calls -= delta
		if _rings and _calls < RINGS:
			_rings = false
			called.emit()
		if _calls < 0.0:
			alarm.raise(0, _worse)
	_recognise(delta)
	var level: int = alarm.level
	if ride != null and patrol != null and is_instance_valid(patrol) and level > 0:
		# Those who came for somebody on foot drive after them.
		patrol.arrived.disconnect(_get_out)
		patrol.failed.disconnect(_send_off)
		pursuit.adopt(patrol)
		patrol = null
		_aboard = 0
	pursuit.step(delta, level)
	if ride == null or patrol != null:
		_drive(level, delta)
	var nobody: bool = level == 0 and _out() == 0
	if nobody and (town == null or not town.is_robbed()):
		return
	if town != null:
		ways.dry = town.dry
		ways.height = town.height_of
	ways.keep(at() if last_seen == Vector3.INF else last_seen, MOVED, get_world_3d().direct_space_state)
	if nobody and not pursuit.sees and pursuit.cars.is_empty() and pursuit.boats.is_empty():
		return
	_next -= delta
	if ways.is_ready() and level > 0 and _next <= 0.0 and (ride == null or not ride is Boat and pace() < SPOTTED):
		_next = 0.7
		# While a car is on its way only the two who are near come on foot.
		if _out() + _aboard < (COMING[1] if _is_coming() else COMING[level]):
			_send(_spot())
	_around.begin(delta)
	if ride == null and player.visible and not player.swimming:
		_around.add_walker(player)
	var seen: bool = pursuit.sees
	for officer: Officer in officers:
		if officer.out:
			_look(officer, delta)
			seen = seen or officer.sees
	if seen:
		last_seen = at()
		_went = velocity().limit_length(1.0)
		_there = true
		_late = 0.0
		if not _met and level > 0:
			_met = true
			arrived.emit()
	_late += delta
	# The time runs only once somebody has been there.
	alarm.step(delta, seen or not _there and _late < LATE)
	if level > 0 and alarm.level == 0:
		_forget()
		lost.emit()
	var near: int = 0
	for officer: Officer in officers:
		if officer.out:
			near = maxi(near, _go(officer, delta))
	if active and not hunted and level > 0 and (near == 2 or near == 1 and pace() < STILL):
		_holds += delta * near
	else:
		_holds = maxf(_holds - delta * 2.0, 0.0)
	if _holds > HOLDS:
		_holds = 0.0
		caught.emit()


## Where the player is, on foot or not.
func at() -> Vector3:
	return ride.global_position if ride != null else player.global_position


func velocity() -> Vector3:
	return ride.linear_velocity if ride != null else player.velocity


func pace() -> float:
	return velocity().length()


func out() -> int:
	return _out()


## One more comes, from there: for whoever has brought them.
func send(from: Vector3) -> void:
	_send(from)


## Somebody of theirs who sits or kneels in a boat, dressed as the others are.
func recruit(to: Node3D, _shoots: bool) -> Person:
	var person := Person.new()
	to.add_child(person)
	var who: String = LOOKS[_random.randi() % LOOKS.size()]
	person.setup_as(who)
	if hunted:
		SpecialUnit.dress(person, who)
	else:
		_dress(person, who)
	return person


func _has_in_sight(who: Person) -> bool:
	if ride == null:
		return Errand.sees(who, player, SEES)
	var from: Vector3 = who.global_position + Vector3.UP * 1.6
	var way: Vector3 = at() + Vector3.UP - from
	if way.length() > SEES * 1.3 or way.length() > Errand.NOTICES and way.angle_to(-who.global_basis.z) > Errand.WIDE:
		return false
	var query := PhysicsRayQueryParameters3D.create(from, from + way, 1)
	query.exclude = [ride.get_rid()]
	return who.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _out() -> int:
	var count: int = 0
	for officer: Officer in officers:
		count += int(officer.out and not officer.fallen)
	return count


func _anybody_sees() -> bool:
	return officers.any(func(officer: Officer) -> bool: return officer.out and officer.sees)


## Whether this one has the player in sight; looked at five times a second. In a crowd one who walks
## is hard to find again, once out of sight.
func _look(officer: Officer, delta: float) -> void:
	officer.looks -= delta
	if officer.looks > 0.0:
		return
	officer.looks = _random.randf_range(0.16, 0.24)
	var before: bool = officer.sees
	officer.sees = officer.one.mood != Reaction.Mood.DOWN and _has_in_sight(officer.person)
	if officer.sees and not before and ride == null and town != null and pace() < BLENDS \
			and Errand.flat(officer.person.global_position, at()) > Errand.NOTICES and town.hides(at()):
		officer.sees = false


## Moves one of them: 1 if they stand by the player, 2 if they have hold of them, or 0.
func _go(officer: Officer, delta: float) -> int:
	var one: Reaction = officer.one
	var here: Vector3 = officer.person.global_position
	if officer.fallen or officer.one.mood == Reaction.Mood.DOWN and officer.unit != null:
		one.step(delta, Vector3.ZERO, null)
		if Errand.flat(here, at()) > LEFT_BEHIND:
			_dismiss(officer)
		return 0
	if officer.unit != null:
		officer.unit.knows = KNOWN if officer.sees else officer.unit.knows - delta
		if officer.unit.knows > 0.0 and alarm.level > 0 and hunted and officer.unit.is_armed():
			_fight(officer, delta)
			return 0
		one.sidles = false
		officer.unit.lower()
	if ride != null and Errand.flat(here, at()) > LEFT_BEHIND:
		_dismiss(officer) # the cars go on without them
		return 0
	if officer.brawl != null:
		officer.brawl.step(delta)
		if officer.brawl == null: # the hit stood the police down
			return 0
		if not officer.brawl.over:
			one.step(delta, officer.brawl.wish(), null, officer.brawl.face())
			return 0
		_end_brawl(officer)
	one.fright = 0.0
	if alarm.level == 0:
		# Back the way they came.
		if patrol != null and patrol.there:
			var door: Vector3 = patrol.doors()[officers.find(officer) % 4]
			if Errand.flat(door, here) < 1.3:
				_dismiss(officer)
				return 0
			one.step(delta, _apart(officer, _towards(officer, door, 1.6, delta)), _around)
			return 0
		var off: Vector3 = here - at()
		off.y = 0.0
		if off.length() > GONE:
			_dismiss(officer)
			return 0
		one.step(delta, _apart(officer, _towards(officer, here + off.normalized() * 14.0, 1.3, delta)), _around)
		return 0
	if officer.sees:
		var to: Vector3 = at() - here
		to.y = 0.0
		one.minds(at() + Vector3.UP * 0.4, 0.4)
		var flees: bool = pace() > 2.4
		if to.length() < (HAS if flees else TAKES):
			one.step(delta, velocity() if flees else Vector3.ZERO, null, atan2(-to.x, -to.z))
			return int(one.is_calm()) * (2 if flees else 1)
		var pace: float = PACE.y
		if alarm.level >= 2 or flees:
			# As fast as anybody, until they are out of breath.
			pace = PACE.z if officer.breath > 0.0 else PACE.y
			officer.breath -= delta
		elif to.length() < 6.0 and pace() < STILL:
			pace = PACE.x
		officer.search = Vector3.INF
		one.step(delta, _apart(officer, _towards(officer, at() + _side(officer), pace, delta)), null)
		return 0
	officer.breath = minf(officer.breath + delta * 0.5, BREATH)
	var goal: Vector3 = last_seen if officer.search == Vector3.INF else officer.search
	if Errand.flat(goal, here) < 1.6:
		# Nobody here: they look round, and go on to where one could have got to.
		_there = true
		officer.looked += delta
		if officer.looked > 1.6:
			officer.looked = 0.0
			officer.search = _corner()
		one.step(delta, Vector3.ZERO, _around, officer.person.rotation.y + sin(officer.looked * 4.0) * 1.2)
		return 0
	one.step(delta, _apart(officer, _towards(officer, goal, PACE.y if officer.search == Vector3.INF else PACE.x * 1.2, delta)), null)
	return 0


## A place to look at next: rather the way the player ran than back.
func _corner() -> Vector3:
	var best: Vector3 = last_seen
	var most: float = -INF
	for n: int in 6:
		var way := Vector3.FORWARD.rotated(Vector3.UP, _random.randf() * TAU)
		var at: Vector3 = last_seen + way * _random.randf_range(SEARCHES.x, SEARCHES.y)
		var good: float = way.dot(_went) + _random.randf() * 1.2
		for other: Officer in officers:
			if other.out and other.search != Vector3.INF and other.search.distance_to(at) < 7.0:
				good -= 1.0
		if good > most and ways.is_open(at):
			most = good
			best = at
	return best


func _towards(officer: Officer, to: Vector3, pace: float, delta: float) -> Vector3:
	return Medics.round_car(patrol, officer.person.global_position, to, pace, officer.errand.towards(to, pace, delta))


## From two sides, not both to the same spot.
func _side(officer: Officer) -> Vector3:
	return Vector3(cos(officer.beside), 0.0, sin(officer.beside)) * 0.9


## Side by side, not through each other.
func _apart(officer: Officer, wish: Vector3) -> Vector3:
	var pace: float = wish.length()
	if pace < 0.05:
		return wish
	var way: Vector3 = wish / pace
	for other: Officer in officers:
		var off: Vector3 = officer.person.global_position - other.person.global_position
		off.y = 0.0
		if other != officer and other.out and off.length() < APART:
			if off.length() < 0.05:
				off = way.cross(Vector3.UP) * (1.0 if officers.find(officer) % 2 == 0 else -1.0)
			way += off.normalized() * (1.0 - off.length() / APART) * 1.6
	return way.limit_length(1.0) * pace


func _end_brawl(officer: Officer) -> void:
	if officer.brawl != null:
		officer.brawl.stop()
		officer.brawl = null


func _dismiss(officer: Officer) -> void:
	_end_brawl(officer)
	officer.out = false
	officer.sees = false
	officer.person.visible = false
	if officer.unit != null:
		officer.unit.stand()
	officer.person.set_process(false)
	officer.fallen = false


## Whether a car is on its way here.
func _is_coming() -> bool:
	return patrol != null and not patrol.there


## Their car: sent for, there with somebody getting out, waiting for them, or no longer of use.
func _drive(level: int, delta: float) -> void:
	_drives -= delta
	if patrol != null and not is_instance_valid(patrol):
		patrol = null
		_aboard = 0
	if patrol == null:
		if level >= DRIVES and _drives <= 0.0 and streets.is_valid() and last_seen != Vector3.INF:
			_drives = AFTER
			var traffic: Traffic = streets.call()
			if traffic != null:
				patrol = EmergencyCar.send(traffic, last_seen, &"police", _random.randi())
			if patrol != null:
				_goes_home = 0.0
				patrol.arrived.connect(_get_out)
				patrol.failed.connect(_send_off)
		return
	if level == 0:
		_aboard = 0
		_goes_home += delta
		if not patrol.there or _out() == 0 or _goes_home > LATE:
			_send_off()
		return
	_goes_home = 0.0
	if not patrol.there:
		return
	if Errand.flat(patrol.vehicle.position, last_seen) > TOO_FAR and _aboard == 0:
		_send_off()
		return
	_steps_out -= delta
	if _aboard > 0 and _steps_out <= 0.0:
		_steps_out = DOORS
		_aboard -= 1
		_send(patrol.doors()[_aboard % 4])


func _get_out(_doors: Array[Vector3]) -> void:
	_aboard = maxi(COMING[alarm.level] - _out(), 0)
	_steps_out = DOORS


## The car drives off, with or without them.
func _send_off() -> void:
	_aboard = 0
	if patrol != null and is_instance_valid(patrol):
		patrol.leave()
	patrol = null


## One more comes, from there.
func _send(at: Vector3) -> void:
	if at == Vector3.INF:
		return
	var officer: Officer = null
	for free_: Officer in officers:
		if not free_.out and free_.special == hunted:
			officer = free_
			break
	if officer == null:
		officer = _hire()
	officer.out = true
	officer.robbed = false
	officer.fallen = false
	officer.one.begin_anew()
	if officer.special:
		officer.unit.take_up()
	elif officer.unit != null:
		officer.unit.drop()
		officer.unit = null
	officer.errand.restart()
	officer.search = Vector3.INF
	officer.looked = 0.0
	officer.breath = BREATH
	officer.beside = officers.find(officer) * 2.4 + _random.randf_range(-0.4, 0.4)
	officer.person.visible = true
	officer.person.set_process(true)
	officer.person.global_position = at
	var way: Vector3 = last_seen - at
	officer.person.rotation.y = atan2(-way.x, -way.z)
	officer.person.motion.placed()
	officer.one.placed()
	officer.one.vitals.restore()


func _hire() -> Officer:
	var officer := Officer.new()
	officer.person = Person.new()
	add_child(officer.person)
	var who: String = LOOKS[officers.size() % LOOKS.size()]
	officer.person.setup_as(who)
	officer.person.motion.starts(officers.size() * 1.7)
	if hunted:
		SpecialUnit.dress(officer.person, who)
	else:
		_dress(officer.person, who)
	officer.one = Reaction.new(officer.person, 70 + officers.size())
	officer.one.steady = 1.4
	officer.one.temper = 1.0
	if hunted:
		officer.special = true
		officer.unit = SpecialUnit.new(officer.one, officers.size())
	if town != null:
		officer.one.height = town.height_of
		officer.one.free = town.dry
	officer.errand = Errand.new(officer.one, ways)
	officers.append(officer)
	return officer


## A uniform and a cap, of no real force: see assets/people/source/uniform.gd.
func _dress(person: Person, who: String) -> void:
	Uniforms.put_on(person, who, "police")
	var head := BoneAttachment3D.new()
	head.bone_name = "Head"
	person._skeleton.add_child(head)
	var cap := MeshInstance3D.new()
	cap.mesh = _cap()
	var rest: Transform3D = person._bones["Head"][2]
	var fits: Vector2 = CAPS[who]
	var sits := Vector3(0.0, fits.x - DEEP, -0.008)
	cap.transform = rest.affine_inverse() * Transform3D(Basis(Vector3.RIGHT, 0.09).scaled(Vector3.ONE * fits.y), rest.origin + sits)
	head.add_child(cap)


## A peaked cap: a band, a crown that is wider at the top, and a peak in front.
static func _cap() -> ArrayMesh:
	if _cap_mesh != null:
		return _cap_mesh
	var mesh := ArrayMesh.new()
	# m over the band's lower edge, and half the width and the length there.
	var rings: Array = [[0.0, 0.086, 0.112], [0.040, 0.087, 0.112], [0.038, 0.090, 0.115], [0.062, 0.110, 0.132], [0.072, 0.113, 0.135], [0.081, 0.106, 0.127], [0.088, 0.060, 0.074], [0.089, 0.0, 0.0]]
	for part: Array in [[0, 1, Color(0.03, 0.03, 0.04), 0.5], [2, 7, Color(0.045, 0.06, 0.12), 0.85]]:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		for ring: int in range(part[0], part[1]):
			for n: int in 28:
				var corners: Array[Vector3] = []
				for step: Array in [[ring, n], [ring + 1, n], [ring + 1, n + 1], [ring, n + 1]]:
					var round_: float = TAU * float(step[1]) / 28.0
					var row: Array = rings[step[0]]
					# The crown stands up a little in front.
					var up: float = float(row[0]) * (1.0 + 0.22 * cos(round_) * float(step[0] > 2))
					corners.append(Vector3(sin(round_) * float(row[1]), up, -cos(round_) * float(row[2])))
				for c: int in [0, 1, 2, 0, 2, 3]:
					tool.add_vertex(corners[c])
		_close(tool, mesh, part[2], part[3])
	var peak := SurfaceTool.new()
	peak.begin(Mesh.PRIMITIVE_TRIANGLES)
	for n: int in 12:
		var a: float = lerpf(-1.05, 1.05, n / 12.0)
		var b: float = lerpf(-1.05, 1.05, (n + 1) / 12.0)
		var edge: Array[Vector3] = []
		for angle: float in [a, b]:
			edge.append(Vector3(sin(angle) * 0.087, 0.006, -cos(angle) * 0.112))
			var out: float = 0.055 * cos(angle * 1.45)
			edge.append(Vector3(sin(angle) * (0.087 + out * 0.5), 0.006 - out * 0.42, -cos(angle) * 0.112 - out))
		for c: int in [0, 1, 3, 0, 3, 2]:
			peak.add_vertex(edge[c])
	_close(peak, mesh, Color(0.012, 0.012, 0.015), 0.25)
	_cap_mesh = mesh
	return mesh


static func _close(tool: SurfaceTool, mesh: ArrayMesh, colour: Color, rough: float) -> void:
	tool.index()
	tool.generate_normals()
	tool.commit(mesh)
	var look := StandardMaterial3D.new()
	look.albedo_color = colour
	look.roughness = rough
	look.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(mesh.get_surface_count() - 1, look)


## Dry open ground at some distance, behind the camera or behind a house.
func _spot() -> Vector3:
	var camera: Camera3D = get_viewport().get_camera_3d()
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	for n: int in 14:
		var way := Vector3.FORWARD.rotated(Vector3.UP, _random.randf() * TAU)
		var at: Vector3 = last_seen + way * _random.randf_range(FROM.x, FROM.y)
		if town != null:
			if not town.dry(at):
				continue
			at.y = float(town.height_of(at))
		if not ways.is_open(at):
			continue
		var corners: PackedVector3Array = ways.way(at, last_seen)
		if corners.is_empty() or TownWays.length(at, corners) > DETOUR or corners[-1].distance_to(last_seen) > 14.0:
			continue
		if camera != null and camera.is_position_in_frustum(at + Vector3.UP) \
				and space.intersect_ray(PhysicsRayQueryParameters3D.create(camera.global_position, at + Vector3.UP * 1.5, 1)).is_empty():
			continue
		return at
	return Vector3.INF
