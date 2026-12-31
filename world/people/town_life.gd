class_name TownLife
extends Node3D

## People at the shops and stalls of a town: they sell, buy, stand about or walk past. A town has
## places for hundreds and there are only MOST of them, who take the places nearest the viewer.
## Nobody appears or goes close by, unless the viewer has only just come.

const MOST: int = 16
const NEAR: float = 80.0 ## m within which places are taken
const GONE: float = 95.0 ## m at which one is left again
const UNSEEN: float = 32.0 ## m nearer than which nobody appears
const PACE: float = 1.15 ## m/s
const REACH: float = 2.7 ## m from whoever sells, across the table
const LOOKS: Array[String] = ["woman2", "man5", "woman4_b", "man4", "woman3", "man7_b", "woman2_b", "man6", "woman4", "man2_b",
	"woman3_b", "man3", "woman5", "man4_b", "woman6", "man6_b"]
const CALLS: Array[StringName] = [&"karibu_mteja", &"freshi", &"bei", &"karibu", &"karibu_tena"]
const HELPS: float = 16.0 ## m from which somebody comes to help one who was knocked over
const STARES: float = 13.0 ## m within which the others turn to them
const FEARS: float = 6.0 ## m within which a blow frightens those who see it
const BOLD: float = 0.62 ## temper from which one hits back
const MEEK: float = 0.34 ## temper up to which one runs at once
const ARMED: Vector2 = Vector2(0.10, 0.25) ## how many of those who hit back have a panga in the belt, and of the owners under the table
const HEALS: float = 2.2 ## m from which one can ask somebody for help with a wound
const TEMPTED: float = 0.55 ## temper from which somebody would rob
const CARRIES: float = 0.45 ## how many of them have a panga
const PEACE: float = 420.0 ## s after one until the next may come
const QUIET: float = 5.0 ## s at least between two calls anywhere

signal offended(at: Vector3, seen_by: int, down: bool) ## the player has hit somebody
signal hits_back(damage: float, from: Vector3) ## somebody has hit the player
signal killed(at: Vector3, seen_by: int) ## somebody the player beat does not get up
signal told(at: Vector3) ## somebody who was robbed has got through to the police
signal shouts(words: String)
signal paid_back(much: int) ## a robber was beaten down with the player's money on them
signal draws ## somebody has a panga in the hand, and means the player

var most: int = MOST
var people: Array[Person] = []
var busy: int = -1 ## who is talking to the player
var customer := Vector3.INF ## where the player stands meanwhile
var player: Walker ## who walks among them, if anybody
var own: ParkedRide ## what the player drives, with the traffic in the streets, if any
var blades: Vector2 = ARMED
var around := Commotion.new()
var reactions: Array[Reaction] = []
var attended: Array[Reaction] = [] ## whom the medics see to: nobody else has to
var _behind := Commotion.new() # the same for whoever stands behind a table: nobody walks into them
var _returns: Array[bool] = []
var _helps: Array[Helping] = [] # who is helping somebody, one place for each
var _binds: Array[Binding] = [] # who ties up the player's wound, one place for each
var _brawls: Array[Brawler] = [] # who hits back, one place for each
var _keepers: Array[Keeper] = [] # who has been robbed, one place for each
var mugger: Mugger ## who is after the player's money, if anybody
var risk: float = 0.0 ## how likely a robber begins, a minute; 0 while the player is busy or has nothing
var story_holds: bool = false ## a mission's clock runs or something of it is carried: no thief comes to the player
var _robs: int = -1 # who that is
var _calm_for: float = 90.0 # s until one may begin
var ways: TownWays ## round the player; whoever has it looks round
var _stares: PackedFloat32Array = [] # s they go on looking at what happened
var _stares_at: PackedVector3Array = []
var _fell: PackedFloat32Array = [] # s since each was knocked over, or -1
var _feared := Vector3.INF # where the player last hit somebody
var _angry: float = 0.0 # s since then that they are still minded
var vehicles: Callable ## () -> [Traffic or null, the RigidBody3D the player has, whether they are on it]; instead of own
var _map: Node3D # a CityMap or a CountryTown
var _posts: Array[Dictionary] = []
var _at: PackedInt32Array = [] # the place each has, or -1
var _taken: Dictionary = {}
var _ahead: PackedFloat32Array = [] # 1 on the way out, -1 on the way back
var _rests: PackedFloat32Array = [] # s one stands still for
var _next: float = 0.0
var _quiet: float = 2.0 # s until somebody may call again


## posts: {at: Vector3, face: Vector3, to: Vector3 for whoever walks there and back}.
func setup(map: Node3D, posts: Array[Dictionary]) -> void:
	_map = map
	_posts = posts
	Pastime.warm()
	FightMoves.warm()
	_behind.noises = around.noises
	for n: int in mini(most, posts.size()):
		var person := Person.new()
		add_child(person)
		person.setup_as(LOOKS[n % LOOKS.size()])
		person.motion.starts(n * 1.7)
		person.motion.pastime.allowed = true
		Wound.warm(person)
		person.visible = false
		person.process_mode = Node.PROCESS_MODE_DISABLED
		people.append(person)
		var one := Reaction.new(person, n)
		one.height = map.height_at
		one.free = dry
		one.bled.connect(func() -> void: killed.emit(person.global_position, _witness(n, person.global_position, person.global_position)))
		one.run_down.connect(func(by: int) -> void: _ran_down(n, by))
		reactions.append(one)
		_returns.append(false)
		_helps.append(null)
		_brawls.append(null)
		_binds.append(null)
		_keepers.append(null)
		_fell.append(-1.0)
		_stares.append(0.0)
		_stares_at.append(Vector3.ZERO)
		_at.append(-1)
		_ahead.append(1.0)
		_rests.append(0.0)


## Who sells within reach of somebody at the table's front, or -1.
func seller_near(at: Vector3) -> int:
	var best: int = -1
	var least: float = REACH
	for n: int in people.size():
		if _at[n] < 0 or stall_of(n) < 0 or not reactions[n].is_calm() or _returns[n] or _keepers[n] != null:
			continue
		var way: Vector3 = at - people[n].global_position
		way.y = 0.0
		if way.length() < least and way.dot(_posts[_at[n]]["face"]) > 0.0:
			least = way.length()
			best = n
	return best


## The number of the stall that one sells at, or -1.
func stall_of(n: int) -> int:
	return _posts[_at[n]].get("stall", -1) if _at[n] >= 0 else -1


## Gives the places round here to whoever is free. at_once: also those close by.
func gather(eye: Vector3, at_once: bool = false) -> void:
	for n: int in people.size():
		if _at[n] >= 0 and n != busy and n != _robs and _helps[n] == null and _brawls[n] == null and _keepers[n] == null and (reactions[n].mood != Reaction.Mood.DOWN or reactions[n].dead) and people[n].global_position.distance_to(eye) > GONE:
			# A stall whose owner is dead stays without one.
			if not reactions[n].dead:
				_taken.erase(_at[n])
			_at[n] = -1
			people[n].visible = false
			people[n].process_mode = Node.PROCESS_MODE_DISABLED
	var free: int = _at.count(-1)
	if free == 0:
		return
	var near: Array[Vector2] = []
	for index: int in _posts.size():
		var away: float = (_posts[index]["at"] as Vector3).distance_to(eye)
		if away < NEAR and (at_once or away > UNSEEN) and not _taken.has(index):
			near.append(Vector2(away, index))
	near.sort()
	for place: Vector2 in near.slice(0, free):
		# Not always the same face at the nearest stall.
		var n: int = int(place.y) * 7 % people.size()
		while _at[n] >= 0:
			n = (n + 1) % people.size()
		_take(n, int(place.y))


func _take(n: int, index: int) -> void:
	var post: Dictionary = _posts[index]
	var person: Person = people[n]
	_at[n] = index
	_taken[index] = true
	_ahead[n] = 1.0
	_rests[n] = 0.0
	person.gait = 0.0
	person.turning = 0.0
	person.global_position = post["at"]
	person.rotation.y = _heading(post["face"])
	person.motion.placed()
	reactions[n].placed()
	reactions[n].begin_anew()
	_returns[n] = false
	if post.has("table"):
		var kind: int = MarketStall.sells(post.get("stall", post.get("buys", 0)))
		StallHands.give_hands(person, post["table"], kind, post.has("stall"), index)
	else:
		StallHands.forget(person)
	if post.has("stall"):
		reactions[n].steady = 1.4 # they have seen much
	Panga.forget(person)
	if not post.has("stall") and reactions[n].temper > BOLD and _has_blade(n, blades.x):
		Panga.give(person)
	person.visible = true
	person.process_mode = Node.PROCESS_MODE_INHERIT


## The player's own bike or car has knocked somebody down.
func _ran_down(n: int, by: int) -> void:
	if is_instance_valid(own) and own.session != null and own.riding and own.body().get_instance_id() == by:
		offended.emit(people[n].global_position, _witness(n, people[n].global_position, people[n].global_position), true)


static func _heading(way: Vector3) -> float:
	return atan2(-way.x, -way.z)


func _process(delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	var eye: Vector3 = camera.global_position
	_next -= delta
	_quiet -= delta
	if _next < 0.0:
		_next = 0.5
		gather(eye)
		for n: int in people.size():
			if _at[n] >= 0:
				_enliven(n, eye)
	_tempt(delta)
	around.begin(delta)
	_angry -= delta
	_add_vehicles(eye)
	if is_instance_valid(player) and player.is_inside_tree() and player.visible and not player.swimming:
		around.add_walker(player)
	for n: int in people.size():
		if _at[n] >= 0:
			_live(n, delta, eye)
			_mind_the_fallen(n, delta)


## The player's own bike or car, and what else drives in the streets.
func _add_vehicles(eye: Vector3) -> void:
	if vehicles.is_valid():
		var has: Array = vehicles.call()
		if has[0] != null:
			around.add_traffic(has[0], eye, 60.0)
		_add_ride(has[1], has[2])
		return
	if not is_instance_valid(own) or own.session == null:
		return
	if own.traffic() != null:
		around.add_traffic(own.traffic(), eye, 60.0)
	_add_ride(own.body(), own.riding)


func _add_ride(body: RigidBody3D, riding: bool) -> void:
	var half := Vector2(0.38, 1.0)
	if body is Car:
		half = Vector2((body as Car).spec.width, (body as Car).spec.length) * 0.5
	around.add(body.get_instance_id(), body.global_position, body.linear_velocity if riding else Vector3.ZERO, -body.global_basis.z, half)


## Whoever was knocked over: the others turn to them, and one comes to help.
func _mind_the_fallen(n: int, delta: float) -> void:
	_stares[n] = maxf(_stares[n] - delta, 0.0)
	if reactions[n].mood != Reaction.Mood.DOWN:
		_fell[n] = -1.0
		return
	var before: float = _fell[n]
	_fell[n] = maxf(before, 0.0) + delta
	var at: Vector3 = people[n].global_position
	if before < 0.0:
		for other: int in people.size():
			if other != n and _at[other] >= 0 and other != busy and people[other].global_position.distance_to(at) < STARES:
				_stares[other] = randf_range(5.0, 11.0)
				_stares_at[other] = at
				reactions[other].minds(at, randf_range(2.5, 5.0))
	# Nor to where the one who did it still stands.
	if _feared != Vector3.INF and is_instance_valid(player) and player.global_position.distance_to(at) < 4.0 and _angry > 0.0:
		return
	# Nobody runs there before they have understood what happened, nor if somebody is there already.
	if reactions[n].dead or reactions[n] in attended or reactions[n].broken != "" or _fell[n] < 0.8 or before >= 0.0 and int(before * 4.0) == int(_fell[n] * 4.0):
		return
	for helping: Helping in _helps:
		if helping != null and helping.down == reactions[n]:
			return
	var who: int = _helper_for(at)
	if who >= 0:
		_helps[who] = Helping.begin(reactions[who], reactions[n], reactions[who].way_round(at))


## The nearest in front of a blow, or -1.
func before(from: Vector3, ahead: Vector3, reach: float, wide: float = 0.75) -> int:
	var best: int = -1
	var least: float = reach
	for n: int in people.size():
		if _at[n] < 0 or not people[n].visible or reactions[n].mood == Reaction.Mood.DOWN:
			continue
		var way: Vector3 = people[n].global_position - from
		if absf(way.y + Melee.HEIGHT) > 1.2:
			continue
		way.y = 0.0
		if way.length() < least and (way.length() < 0.1 or way.angle_to(ahead) < wide):
			least = way.length()
			best = n
	return best


## The player's blow: see Melee.folk. side: which cheek it came to, -1 their left to 1.
func take_blow(from: Vector3, ahead: Vector3, reach: float, damage: float, side: float, body: bool = false, edge: Vector3 = Vector3.INF) -> bool:
	var n: int = before(from, ahead, reach)
	if n < 0 or people[n].motion.fight.is_slipping():
		return false
	var at: Vector3 = people[n].global_position
	var one: Reaction = reactions[n]
	if _helps[n] != null:
		_helps[n].give_up()
	var fell: bool = one.struck(from, damage, side, body, edge)
	var blade: bool = edge != Vector3.INF
	_feared = at
	_angry = 12.0
	if fell and _keepers[n] != null and randf() < _keepers[n].dies * one.falls:
		one.die()
		_keepers[n].stop()
		_keepers[n] = null
		killed.emit(at, _witness(n, at, from))
		return true
	if n == _robs:
		var himself: bool = mugger.is_caught_at_it()
		if not fell and blade:
			mugger.cut()
		elif not fell:
			mugger.hurt()
		if himself:
			_witness(n, at, from, 0.5)
			return true # nobody blames whoever defends themselves
	elif _keepers[n] != null:
		if not fell and blade:
			_keepers[n].cut()
		elif not fell:
			_keepers[n].hurt()
	elif _brawls[n] != null:
		_brawls[n].hurt()
	elif not fell and one.temper > (0.9 if blade else BOLD) and is_instance_valid(player):
		var brawl := Brawler.begin(one, player, n)
		brawl.hits.connect(func(much: float, there: Vector3) -> void: hits_back.emit(much, there))
		brawl.draws.connect(_drawn.bind(n))
		_brawls[n] = brawl
	elif not fell:
		one.frighten(from, 2.4 if blade else (1.6 if one.temper < MEEK else 0.55))
	offended.emit(at, _witness(n, at, from, 2.4 if blade else 1.0), fell)
	return true


## A blow is on its way to this one, who may see it come.
func sees_blow(who: Person) -> void:
	var n: int = people.find(who)
	if n < 0:
		return
	if n == _robs and mugger.brawl != null:
		mugger.brawl.sees_blow()
	elif _brawls[n] != null:
		_brawls[n].sees_blow()
	elif _keepers[n] != null and _keepers[n].brawl != null:
		_keepers[n].brawl.sees_blow()


## Now and then somebody bold is after the player's money.
func _tempt(delta: float) -> void:
	if _robs >= 0 or risk <= 0.0 or story_holds:
		return
	_calm_for -= delta
	if _calm_for > 0.0:
		return
	_calm_for = 6.0
	if randf() < risk * _calm_for / 60.0:
		var best: int = -1
		for n: int in people.size():
			if _at[n] >= 0 and n != busy and stall_of(n) < 0 and reactions[n].temper > TEMPTED and reactions[n].is_calm() and _helps[n] == null and _brawls[n] == null and _binds[n] == null and reactions[n].wounded == null \
					and people[n].global_position.distance_to(player.global_position) < 28.0 and (best < 0 or reactions[n].temper > reactions[best].temper):
				best = n
		if best >= 0:
			mug(best)


## This one is after the player's money from now on.
func mug(n: int) -> void:
	_robs = n
	if _has_blade(n, CARRIES):
		Panga.give(people[n], true)
	mugger = Mugger.begin(reactions[n], player, ways, n + _at[n] * 17)
	mugger.hits.connect(func(much: float, there: Vector3) -> void: hits_back.emit(much, there))
	mugger.draws.connect(_drawn.bind(n))
	mugger.shouts.connect(func(words: String) -> void:
		FaceLife.of(people[n]).say(words)
		shouts.emit(words))
	mugger.gives_back.connect(func(much: int) -> void: paid_back.emit(much))


## Who is asking for the player's money just now, or null.
func asking() -> Person:
	return people[_robs] if _robs >= 0 and mugger.is_asking() else null


func _done_robbing() -> void:
	var n: int = _robs
	mugger.stop()
	mugger = null
	_robs = -1
	_calm_for = PEACE
	Panga.forget(people[n])
	_returns[n] = true


## The player has taken something from the table of this one, who does about it what they are like.
## How many others saw it.
func rob(n: int) -> int:
	if _keepers[n] != null:
		return 0
	var at: Vector3 = people[n].global_position
	var keeper := Keeper.begin(reactions[n], player, _posts[_at[n]]["at"], ways, n + _at[n] * 13)
	keeper.hits.connect(func(much: float, there: Vector3) -> void: hits_back.emit(much, there))
	if _has_blade(n, blades.y):
		Panga.give(people[n], true)
	keeper.draws.connect(_drawn.bind(n))
	keeper.reports.connect(func(there: Vector3) -> void: told.emit(there))
	keeper.shouts.connect(func(words: String) -> void: shouts.emit(words))
	# Nobody goes on shopping beside a fight.
	keeper.fights.connect(func() -> void: _witness(n, people[n].global_position, player.global_position, 1.6))
	_keepers[n] = keeper
	return _witness(n, at, player.global_position, 0.25)


## Always the same ones at the same place.
func _has_blade(n: int, share: float) -> bool:
	return reactions[n].temper > 0.5 and float(posmod(hash(Vector2i(n, _at[n])), 1000)) < share * 1000.0


## A panga: whoever is near runs from it, and nobody stands round.
func _drawn(n: int) -> void:
	var at: Vector3 = people[n].global_position
	_witness(n, at, at, 2.6)
	draws.emit()


## The nearest who would tie up somebody's wound, or -1.
func healer_near(at: Vector3) -> int:
	var best: int = -1
	var least: float = HEALS
	for n: int in people.size():
		if _at[n] < 0 or n == busy or n == _robs or not reactions[n].is_calm() or _keepers[n] != null or _brawls[n] != null or _helps[n] != null or _binds[n] != null or reactions[n].wounded != null:
			continue
		var away: float = people[n].global_position.distance_to(at)
		if away < least:
			least = away
			best = n
	return best


func is_healing() -> bool:
	return _binds.any(func(one: Binding) -> bool: return one != null)


func heal(n: int, whom: Wounded) -> Binding:
	_binds[n] = Binding.begin(reactions[n], whom)
	return _binds[n]


## Whether an owner is after the player now, or fights with them.
func is_hunted() -> bool:
	return _keepers.any(func(keeper: Keeper) -> bool: return keeper != null and keeper.is_after())


## Whether somebody who was robbed is not back at their place yet.
func is_robbed() -> bool:
	return _keepers.any(func(keeper: Keeper) -> bool: return keeper != null)


## The thief is taken: everybody goes back to their place.
func settle() -> void:
	if _robs >= 0:
		_done_robbing()
	for n: int in _keepers.size():
		if _keepers[n] != null:
			_keepers[n].stop()
			_keepers[n] = null


## Whether one who walks slowly is hard to tell from the others there.
func hides(at: Vector3) -> bool:
	var count: int = 0
	for n: int in people.size():
		count += int(_at[n] >= 0 and people[n].visible and reactions[n].is_calm() and people[n].global_position.distance_to(at) < 2.8)
	return count >= 2


## The same for something that happens beside them, to somebody who is none of them.
func witness(at: Vector3, from: Vector3, fear: float = 1.0) -> int:
	return _witness(-1, at, from, fear)


## Those who see it: near ones are frightened, others stop and look. How many they are.
func _witness(n: int, at: Vector3, from: Vector3, fear: float = 1.0) -> int:
	var count: int = 0
	for other: int in people.size():
		if other == n or _at[other] < 0 or other == busy or not people[other].visible:
			continue
		var away: float = people[other].global_position.distance_to(at)
		if away > STARES or reactions[other].mood == Reaction.Mood.DOWN or _brawls[other] != null:
			continue
		count += 1
		_stares[other] = randf_range(5.0, 11.0)
		_stares_at[other] = at
		reactions[other].minds(at, randf_range(2.5, 5.0))
		if away < FEARS:
			reactions[other].frighten(from, fear * (1.0 - away / FEARS) * lerpf(1.1, 0.35, reactions[other].temper))
	return count


## The nearest who is free, calm and not behind a table, or -1.
func _helper_for(at: Vector3) -> int:
	var best: int = -1
	var least: float = HELPS
	for n: int in people.size():
		if _at[n] < 0 or n == busy or n == _robs or _helps[n] != null or _brawls[n] != null or not reactions[n].is_calm() or _posts[_at[n]].has("stall"):
			continue
		var away: float = people[n].global_position.distance_to(at)
		if away < least and reactions[n].way_round(at) != Vector3.INF:
			least = away
			best = n
	return best


## A face lives only where it can be seen; two at a stall talk now and then.
func _enliven(n: int, eye: Vector3) -> void:
	var close: bool = people[n].global_position.distance_to(eye) < 14.0
	if reactions[n].dead or not close and people[n].get_node_or_null("Life") == null:
		return
	var life: FaceLife = FaceLife.of(people[n])
	life.name = "Life"
	life.process_mode = Node.PROCESS_MODE_INHERIT if close else Node.PROCESS_MODE_DISABLED
	if n == busy or not reactions[n].is_calm():
		return
	if close and not life.is_speaking() and _posts[_at[n]].get("talks", false) and randf() < 0.12:
		# Whoever sells calls out aloud, one after the other; the rest only chat.
		if stall_of(n) >= 0 and _quiet <= 0.0 and busy < 0:
			_quiet = QUIET + randf() * 6.0
			life.say("", CALLS[randi() % CALLS.size()])
		else:
			life.say("Karibu, nyanya ni freshi leo, bei ni nzuri")
		life.smile = randf_range(0.1, 0.7)


## Somebody's next step: to their place, along the shops, or wherever fright takes them.
func _live(n: int, delta: float, eye: Vector3) -> void:
	var post: Dictionary = _posts[_at[n]]
	var one: Reaction = reactions[n]
	var hands: StallHands = StallHands.of(people[n])
	if hands != null:
		hands.free = n != busy and one.is_calm() and not _returns[n] and _helps[n] == null and _brawls[n] == null and _keepers[n] == null
	if _helps[n] != null:
		if _helps[n].over:
			_helps[n].queue_free()
			_helps[n] = null
		else:
			one.step(delta, _helps[n].wish(), _behind, _helps[n].face())
			return
	if _binds[n] != null:
		if _binds[n].over:
			_binds[n].queue_free()
			_binds[n] = null
			_returns[n] = true
		else:
			one.step(delta, _binds[n].wish() if stall_of(n) < 0 else Vector3.ZERO, null, _binds[n].face())
			return
	if n == _robs:
		if story_holds or mugger.does == Mugger.Does.FOLLOWS and risk <= 0.0:
			mugger.stop() # the player is busy now, or has nothing
		mugger.step(delta)
		if mugger == null:
			return # what he did in his own step ended it
		one.step(delta, mugger.wish(), null, mugger.face())
		if mugger != null and mugger.over:
			_done_robbing()
		return
	if _keepers[n] != null:
		var keeper: Keeper = _keepers[n]
		keeper.step(delta)
		one.step(delta, keeper.wish(), null, keeper.face())
		if keeper.over:
			_keepers[n] = null
			_returns[n] = true
		return
	if _brawls[n] != null:
		var brawl: Brawler = _brawls[n]
		brawl.step(delta)
		if not brawl.over:
			one.step(delta, brawl.wish(), _behind, brawl.face())
			return
		brawl.stop()
		_brawls[n] = null
	if n == busy:
		# Whoever serves the player stays with them.
		one.step(delta, _back(n), null, _heading(post["face"]))
	elif post.has("to"):
		one.step(delta, _stroll(n, delta, eye), around, _faces(n) if _stares[n] > 0.0 else INF)
	else:
		one.step(delta, _back(n), _behind if post.has("stall") else around, _faces(n))


## Another customer turns half round to whoever is being served, and back afterwards.
func _faces(n: int) -> float:
	var post: Dictionary = _posts[_at[n]]
	var goal: float = _heading(post["face"])
	if _stares[n] > 0.0:
		return _heading(_stares_at[n] - people[n].global_position)
	if post.has("buys") and busy >= 0 and stall_of(busy) == post["buys"] and customer != Vector3.INF:
		goal += clampf(angle_difference(goal, _heading(customer - people[n].global_position)), -0.75, 0.75)
	return goal


## m/s back to one's place after having been pushed or frightened away; a seller goes round the table.
func _back(n: int) -> Vector3:
	var post: Dictionary = _posts[_at[n]]
	var goal: Vector3 = post["at"]
	var way: Vector3 = goal - people[n].global_position
	way.y = 0.0
	if way.length() < (0.12 if _returns[n] else 0.35):
		_returns[n] = false
		return Vector3.ZERO
	_returns[n] = true
	if post.has("stall") and way.length() > 0.9:
		var face: Vector3 = post["face"]
		var side := Vector3(-face.z, 0.0, face.x)
		var ahead: float = -way.dot(face)
		var aside: float = -way.dot(side)
		var out: float = 1.0 if aside >= 0.0 else -1.0
		if ahead > -0.4 and absf(aside) < 1.7:
			way = side * out + face * (0.4 if ahead < 1.6 and ahead > 0.6 else 0.0) # out along the table
		elif ahead > -0.4:
			way = -face
	return way.normalized() * minf(PACE, maxf(way.length() * 1.6, 0.35))


## m/s along the shops, a rest at the end, and back. Whoever has the viewer in the way waits.
func _stroll(n: int, delta: float, eye: Vector3) -> Vector3:
	var person: Person = people[n]
	var post: Dictionary = _posts[_at[n]]
	var goal: Vector3 = post["to"] if _ahead[n] > 0.0 else post["at"]
	var way: Vector3 = goal - person.global_position
	way.y = 0.0
	_rests[n] = maxf(_rests[n] - delta, 0.0)
	if way.length() < 0.35:
		_ahead[n] = -_ahead[n]
		_rests[n] = 2.0 + fmod(float(_at[n]) * 1.37, 6.0)
		return Vector3.ZERO
	var before: Vector3 = person.global_position - person.global_basis.z * 0.9
	if _rests[n] > 0.0 or _stares[n] > 0.0 or Vector2(before.x - eye.x, before.z - eye.z).length() < 0.9:
		return Vector3.ZERO
	return way.normalized() * PACE


## Something loud: 1 a crash, less for less.
func hears(at: Vector3, loud: float) -> void:
	around.noise(at, loud)


## Shots: everybody who hears them runs, lies down or hides.
func gunfire(at: Vector3) -> void:
	for n: int in people.size():
		if _at[n] < 0 or not people[n].visible:
			continue
		if _helps[n] != null:
			_helps[n].give_up()
		if _brawls[n] == null:
			reactions[n].gunfire(at)


## Nobody runs into the lake.
func height_of(at: Vector3) -> float:
	return _map.height_at(at)


## Whether one can stand there without getting wet.
func dry(at: Vector3) -> bool:
	return _map.water_depth(at) <= 0.0


## Lets person n go from everything they hold, and takes them off the street.
func let_go(n: int) -> void:
	if busy == n:
		busy = -1
	if _robs == n:
		_done_robbing()
	_returns[n] = false
	if _keepers[n] != null:
		_keepers[n].stop()
		_keepers[n] = null
	if _brawls[n] != null:
		_brawls[n].stop()
		_brawls[n] = null
	if _helps[n] != null:
		_helps[n].give_up()
		_helps[n].queue_free()
		_helps[n] = null
	if _binds[n] != null:
		_binds[n].give_up()
		_binds[n].queue_free()
		_binds[n] = null
	attended.erase(reactions[n])
	_taken.erase(_at[n])
	_at[n] = -1
	people[n].visible = false
	people[n].process_mode = Node.PROCESS_MODE_DISABLED
