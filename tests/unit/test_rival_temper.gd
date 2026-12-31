extends TestCase
## When a computer rider chooses to fight: riders abreast on flat ground, each temper working the
## same controls a player has.

const Rig: GDScript = preload("res://tests/unit/combat_rig.gd")
const SPEED: float = 11.0
const AHEAD: float = 600.0 ## m of line in front of the riders


## Flat ground, or ground that falls away `drop` metres to the right of the line.
class Ground extends RefCounted:
	var drop: float = 0.0

	func height_at(at: Vector3) -> float:
		return -drop if at.x > 2.5 else 0.0

	func normal_at(_at: Vector3) -> Vector3:
		return Vector3.UP

	func surface_at(_at: Vector3) -> SurfaceSpec:
		return Surfaces.get_surface(&"hardpack")


class Brawl extends RefCounted:
	var rig: RefCounted
	var line: RacingLine
	var claims: RivalTemper.Claims = RivalTemper.Claims.new()
	var tempers: Dictionary = {} ## rider index -> RivalTemper
	var clock: float = 60.0
	var fallen: PackedVector3Array = PackedVector3Array()
	var attacks: Array[int] = []
	var most_on_first: int = 0 ## tempers going for rider 0 at once
	var closed_on_first: Dictionary = {} ## who ever went for rider 0
	var home: PackedFloat32Array = [] ## where each started, across the line; a shove does not move it

	## Riders hold their line: a little steering back to where each started.
	func ride(seconds: float) -> void:
		for i: int in range(home.size(), rig.bikes.size()):
			home.append(rig.bikes[i].global_position.x)
		for n: int in int(seconds / Rig.DT):
			claims.pass_time(Rig.DT)
			for i: int in rig.bikes.size():
				var bike: Bike = rig.bikes[i]
				var want: float = home[i]
				var temper: RivalTemper = tempers.get(i)
				rig.inputs[i].block = false
				var off: float = bike.global_position.x - want
				var drift: float = bike.linear_velocity.x
				rig.inputs[i].steer = clampf(-off * 0.12 - drift * 0.12, -0.25, 0.25)
				if temper == null:
					continue
				if n % 24 == i * 8 % 24:
					var scene := RivalTemper.Scene.new()
					scene.line = line
					scene.progress = 10.0 - bike.global_position.z
					scene.clock = clock
					scene.fallen = fallen
					for fighter: Fighter in rig.fighters:
						scene.others.append(fighter)
					temper.think(scene)
				temper.act(rig.inputs[i], Rig.DT)
			var going: int = 0
			for i: int in tempers:
				if tempers[i].mood == RivalTemper.Mood.CLOSE_IN and tempers[i].target == rig.fighters[0]:
					going += 1
					closed_on_first[i] = true
			most_on_first = maxi(most_on_first, going)
			await rig.step(1)


static func _character(style: String, aggression: float) -> RivalCharacter:
	var made := RivalCharacter.new()
	made.style = style
	made.aggression = aggression
	made.risk = 0.5
	made.loyalty = 0.5
	return made


## Riders abreast `apart` metres, rider 0 with no temper of its own unless one is added.
func _brawl(places: PackedFloat32Array, line: RacingLine = null) -> Brawl:
	var brawl := Brawl.new()
	brawl.rig = Rig.new(self)
	for i: int in places.size():
		brawl.rig.add(&"savanna_450", places[i], 0.0, SPEED)
		brawl.attacks.append(0)
		var who: int = i
		brawl.rig.fighters[i].attacked.connect(func(_kind: RiderInput.Attack, _side: int) -> void:
			brawl.attacks[who] += 1)
	brawl.line = line if line != null else _straight(0.0)
	await brawl.rig.step(60)
	return brawl


## A line straight down -Z from 10 m behind the riders, or bending to the right with `radius`.
static func _straight(drop: float, radius: float = 0.0) -> RacingLine:
	var curve := Curve3D.new()
	for i: int in int(AHEAD) + 1:
		var s: float = i - 10.0
		if radius == 0.0:
			curve.add_point(Vector3(0.0, 0.0, -s))
		else:
			curve.add_point(Vector3(radius * (1.0 - cos(s / radius)), 0.0, -radius * sin(s / radius)))
	var ground := Ground.new()
	ground.drop = drop
	return RacingLine.new(curve, ground)


func _temper(brawl: Brawl, i: int, style: String, aggression: float) -> RivalTemper:
	var temper := RivalTemper.new(_character(style, aggression), &"hard", 3 + i, brawl.claims)
	temper.join(brawl.rig.fighters[i])
	brawl.tempers[i] = temper
	return temper


## Attacks made by a rider riding beside rider 0 for half a minute, and how it was set up.
func _beside(aggression: float, line: RacingLine, clock: float, fallen: bool = false) -> int:
	var brawl: Brawl = await _brawl([0.0, 1.1], line)
	_temper(brawl, 1, "hold", aggression)
	brawl.clock = clock
	if fallen:
		brawl.fallen.append(Vector3(0.0, 0.0, -SPEED * 6.0))
		# Kept beside the riders all the way.
		for n: int in 30:
			brawl.fallen[0] = brawl.rig.bikes[1].global_position + Vector3(3.0, 0.0, -8.0)
			await brawl.ride(1.0)
	else:
		await brawl.ride(30.0)
	var made: int = brawl.attacks[1]
	await brawl.rig.free_all()
	return made


func test_no_aggression_never_strikes_first() -> void:
	check(await _beside(0.85, _straight(0.0), 60.0) > 0, "an aggressive rider alongside does attack")
	check(await _beside(0.0, _straight(0.0), 60.0) == 0, "with none, never first")


func test_a_rider_who_was_hit_answers_even_with_no_aggression() -> void:
	var brawl: Brawl = await _brawl([0.0, 1.1])
	var temper: RivalTemper = _temper(brawl, 1, "hold", 0.0)
	await brawl.ride(3.0)
	check(brawl.attacks[1] == 0, "quiet until then")
	brawl.rig.attack(0, RiderInput.Attack.PUNCH, 1)
	await brawl.ride(1.0)
	check(temper.grudge_against(brawl.rig.fighters[0]) > 0.5, "remembers who did it")
	await brawl.ride(30.0)
	check(brawl.attacks[1] > 0, "and answers")
	await brawl.ride(100.0)
	check(temper.grudge_against(brawl.rig.fighters[0]) == 0.0, "until it is forgotten")
	await brawl.rig.free_all()


func test_no_attacks_in_the_first_seconds_in_a_bend_beside_a_drop_or_past_a_fallen_rider() -> void:
	check(await _beside(1.0, _straight(0.0), 60.0) > 0, "the same riders on a straight do fight")
	# A third of a minute of the race, but the clock stays in its first seconds.
	check(await _beside(1.0, _straight(0.0), 3.0) == 0, "not at the start")
	check(await _beside(1.0, _straight(0.0, 30.0), 60.0) == 0, "not in a bend")
	check(await _beside(1.0, _straight(5.0), 60.0) == 0, "not beside a drop")
	check(await _beside(1.0, _straight(0.0), 60.0, true) == 0, "not while passing someone on the ground")


func test_only_one_at_a_time_goes_for_a_rider() -> void:
	var brawl: Brawl = await _brawl([0.0, 1.1, -1.1])
	# Rider 0 is the only one either of them has anything against.
	for i: int in [1, 2]:
		var temper: RivalTemper = _temper(brawl, i, "hold", 0.6)
		temper.grudges[brawl.rig.fighters[0]] = 2.0
	await brawl.ride(90.0)
	check(brawl.closed_on_first.size() == 2, "both had a go: %s" % [brawl.closed_on_first.keys()])
	check(brawl.most_on_first == 1, "%d at once" % brawl.most_on_first)
	await brawl.rig.free_all()


func test_there_is_a_pause_between_one_riders_attacks_and_a_wind_up_first() -> void:
	var brawl: Brawl = await _brawl([0.0, 1.1])
	_temper(brawl, 1, "hold", 1.0)
	var times: PackedFloat32Array = []
	var spent: Array[float] = [0.0]
	var closing: Array[float] = [-1.0]
	var shortest: Array[float] = [INF]
	brawl.rig.fighters[1].attacked.connect(func(_kind: RiderInput.Attack, _side: int) -> void:
		times.append(spent[0])
		shortest[0] = minf(shortest[0], spent[0] - closing[0]))
	for n: int in 600:
		await brawl.ride(0.1)
		spent[0] += 0.1
		var mood: RivalTemper.Mood = brawl.tempers[1].mood
		if mood == RivalTemper.Mood.CLOSE_IN and closing[0] < 0.0:
			closing[0] = spent[0]
		elif mood != RivalTemper.Mood.CLOSE_IN:
			closing[0] = -1.0 if times.is_empty() or times[-1] < spent[0] - 0.15 else closing[0]
	check(times.size() >= 3, "%d attacks in a minute" % times.size())
	for i: int in range(1, times.size()):
		check(times[i] - times[i - 1] >= 4.9, "only %.1f s after the last" % (times[i] - times[i - 1]))
	check(shortest[0] >= 0.5, "came alongside %.1f s before striking" % shortest[0])
	await brawl.rig.free_all()


func test_a_riders_own_blow_does_not_send_up_their_guard() -> void:
	var brawl: Brawl = await _brawl([0.0, 1.1])
	var temper: RivalTemper = _temper(brawl, 1, "guard", 0.0)
	await brawl.ride(1.0)
	var guarded: Array[int] = [0]
	brawl.rig.attack(1, RiderInput.Attack.PUNCH, -1)
	for n: int in 180:
		await brawl.ride(Rig.DT)
		guarded[0] += 1 if brawl.rig.inputs[1].block else 0
	check(brawl.attacks[1] == 1, "it did punch: %d" % brawl.attacks[1])
	check(guarded[0] == 0 and temper.mood == RivalTemper.Mood.RIDE, "guard up for %d steps after it" % guarded[0])
	await brawl.rig.free_all()


func test_a_guard_goes_up_against_a_blow_seen_coming() -> void:
	var brawl: Brawl = await _brawl([0.0, 1.1])
	_temper(brawl, 1, "guard", 0.0)
	var blocked: Array[int] = [0]
	brawl.rig.fighters[1].was_hit.connect(func(_by: Fighter, _kind: RiderInput.Attack, _push: Vector3,
			guarded: bool) -> void:
		blocked[0] += 1 if guarded else 0)
	# The slowest blow there is, three times over.
	for n: int in 3:
		await brawl.ride(2.0)
		brawl.rig.alongside(0, 1, -1.1)
		await brawl.ride(Rig.DT)
		brawl.rig.attack(0, RiderInput.Attack.KICK, 1)
		await brawl.ride(1.5)
	check(blocked[0] == 3, "%d of 3 kicks met a guard" % blocked[0])
	await brawl.rig.free_all()


## What a rider of this style settles on after a while with the others this far on along the trail.
static func _company(style: String, gaps: PackedFloat32Array, to_go: float = 2000.0) -> float:
	var temper := RivalTemper.new(_character(style, 1.0), &"normal", 1, RivalTemper.Claims.new())
	var effort: float = 0.0
	for n: int in 600:
		effort = temper.keep_company(gaps, to_go, Rig.DT)
	return effort


func test_a_fighter_alone_waits_for_whoever_is_behind_and_chases_whoever_is_ahead() -> void:
	for style: String in ["raid", "hold"]:
		var waiting: float = _company(style, [-40.0, -200.0])
		check(waiting < -0.05 and waiting >= -0.1, "%s eases by %.3f" % [style, waiting])
		var chasing: float = _company(style, [30.0, -150.0])
		check(chasing > 0.0 and chasing <= 0.03, "%s pushes by %.3f" % [style, chasing])
		check(_company(style, [-95.0, 75.0]) == 0.0, "nobody worth it")


func test_company_is_not_sought_with_somebody_beside_near_the_finish_or_by_the_guard() -> void:
	check(_company("raid", [-3.0, -40.0]) == 0.0, "has company")
	check(_company("hold", [8.0, -40.0]) == 0.0, "has company just ahead")
	check(_company("raid", [-40.0], 399.0) == 0.0, "flat out for the line")
	check(_company("guard", [-40.0]) == 0.0, "the guard does not care")
	check(_company("guard", [30.0]) == 0.0, "nor chase")


func test_company_is_taken_up_and_dropped_gently() -> void:
	var temper := RivalTemper.new(_character("raid", 1.0), &"normal", 1, RivalTemper.Claims.new())
	var last: float = 0.0
	var fastest: float = 0.0
	for gap: float in [-40.0, -5.0, 30.0]:
		for n: int in 480:
			var now: float = temper.keep_company([gap], 2000.0, Rig.DT)
			fastest = maxf(fastest, absf(now - last) / Rig.DT)
			last = now
	check(fastest <= 0.1 / 2.0 + 0.001, "%.3f a second" % fastest)
	temper.reset()
	check(temper.company == 0.0, "nothing carried into a new race")


func test_null_attacker_and_freed_targets_are_safe() -> void:
	var claims := RivalTemper.Claims.new()
	var temp_target := Fighter.new()
	claims.take(temp_target, RivalTemper.new(_character("raid", 1.0), &"normal", 2, claims))
	claims.peace[temp_target] = 1.0
	temp_target.free()
	claims.pass_time(0.1)
	check(claims.holder.is_empty() and claims.peace.is_empty(), "freed targets pruned from claims")

	var temper := RivalTemper.new(_character("raid", 1.0), &"normal", 3, claims)
	temper._on_hit(null, RiderInput.Attack.PUNCH, Vector3.ZERO, false)
	check(temper.grudges.is_empty(), "null attacker did not record a grudge")
	temper._watch([null])
	check(temper._heard.is_empty(), "null fighter skipped by _watch")
