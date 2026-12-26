extends TestCase
## The session in a town: every way home ends everything, nobody is hit who cannot be harmed, what
## the player carries stays with them, and what nobody sees rests.


static var _one: LakeSession # the town takes long to build: one for the whole file


## As if just arrived.
func _lake() -> LakeSession:
	if not is_instance_valid(_one):
		_one = LakeSession.new()
		_one.sampling = false
		tree.root.add_child(_one)
		share(_one)
		await physics_steps(20)
		return _one
	var lake: LakeSession = _one
	lake.set_process(true)
	await _until(func() -> bool: return lake._black.modulate.a == 0.0)
	lake._end_everything()
	lake._out_of_club()
	lake._spoil_date()
	lake.vitals.restore()
	Wounded.clear(lake.walker.person)
	lake.walker.pace = 1.0
	lake.money = 200
	lake.play_as("man")
	lake._stand_on_pier()
	lake.town.gather(lake.walker.global_position, true) # others may have walked far off
	lake.passers.gather(lake.walker.global_position, true)
	await physics_steps(20)
	return lake


func _until(done: Callable, frames: int = 1200) -> bool:
	for n: int in frames:
		if done.call():
			return true
		await tree.physics_frame
	return false


## Home again, and the picture is back.
func _home(lake: LakeSession) -> void:
	check(await _until(func() -> bool: return lake.mode == LakeSession.Mode.WALK and lake._black.modulate.a == 0.0), "home and free")
	await physics_steps(2)


func _somebody(lake: LakeSession) -> int:
	for n: int in lake.town.people.size():
		if lake.town._at[n] >= 0 and lake.town.stall_of(n) < 0:
			return n
	var any: int = _seller(lake) # only those who sell are about
	check(any >= 0, "somebody is about")
	return any


func _seller(lake: LakeSession) -> int:
	for n: int in lake.town.people.size():
		if lake.town.stall_of(n) >= 0:
			return n
	return -1


## The player stands two steps before them.
func _beside(lake: LakeSession, who: Person) -> void:
	var at: Vector3 = who.global_position - who.global_basis.z * 2.0
	lake.walker.place(at + Vector3.UP * 0.05, who.global_position - at)


func _date(lake: LakeSession) -> void:
	lake._go_out(0)
	check(lake.date != null and lake.mode == LakeSession.Mode.DRIVE, "out with somebody")


func test_the_wait_of_an_arrest_is_the_sessions_own() -> void:
	var lake: LakeSession = await _lake()
	lake.money = 1000
	lake._arrested()
	lake.process_mode = Node.PROCESS_MODE_DISABLED
	await physics_steps(int(LakeSession.ARREST * 120.0) + 120)
	check(lake.money == 1000, "nothing goes on while the session does not")
	lake.process_mode = Node.PROCESS_MODE_INHERIT
	await _home(lake)
	check(lake.money == 1000 - LakeSession.FINES, "and then it does")


func test_no_walking_in_the_black_after_a_date() -> void:
	var lake: LakeSession = await _lake()
	_date(lake)
	lake.date.ending = BoatDate.Ending.HOME
	lake._come_home()
	await _until(func() -> bool: return lake._black.modulate.a > 0.99)
	var early: bool = false
	for n: int in 600:
		await tree.physics_frame
		early = early or lake.mode == LakeSession.Mode.WALK and lake._black.modulate.a > 0.05
		if lake._black.modulate.a == 0.0:
			break
	check(not early, "not before the picture is back")
	await _home(lake)


func test_every_way_home_ends_everything() -> void:
	var lake: LakeSession = await _lake()
	var town: TownLife = lake.town
	var n: int = _somebody(lake)
	_beside(lake, town.people[n])
	lake._start_trading(_seller(lake))
	lake._offer_places()
	town._brawls[n] = Brawler.begin(town.reactions[n], lake.walker, n)
	town.mug(n)
	var passer: Reaction = lake.passers._reactions[0]
	lake.passers._brawls[0] = Brawler.begin(passer, lake.walker, 1)
	HandsUp.raise(lake.walker.person)
	lake.stolen = {"what": &"tomato", "name": "a tomato", "health": 5}
	Loot.grab(lake.walker.person, &"tomato", lake.walker.global_position)
	Snack.eat(lake.walker.person, &"tomato")
	# As after the road.
	lake._status.visible = false
	lake._help.visible = false
	lake._carried_home("Home")
	await _home(lake)
	check(lake.trade == null and lake.talk == null and town.busy == -1, "no trade")
	check(lake.choices.is_empty() and not lake._box.visible, "no choices")
	check(town.mugger == null and town._brawls.all(func(one: Brawler) -> bool: return one == null) and lake.passers._brawls.is_empty(), "nobody fights on")
	check(HandsUp.of(lake.walker.person) == null or HandsUp.of(lake.walker.person)._ends, "hands down")
	check(lake.stolen.is_empty() and Loot.of(lake.walker.person) == null and Snack.of(lake.walker.person) == null, "empty hands")
	check(lake._status.visible and lake._help.visible, "money and help are shown")
	lake.wish.change = true
	await physics_steps(3)
	check(lake.plays == "woman", "and can do things again")


func test_taken_away_during_a_date() -> void:
	var lake: LakeSession = await _lake()
	_date(lake)
	lake._arrested()
	await _home(lake)
	check(lake.date == null and lake._guest == null and lake._people_in(lake.hire) == 0, "nobody stays in the boat")
	check(lake.folk.people[0].visible, "they are back on the pier")


func test_only_a_robber_at_work_takes_the_money() -> void:
	var lake: LakeSession = await _lake()
	var n: int = _somebody(lake)
	lake.money = 500
	lake.town.mug(n)
	lake.vitals.health = 1.0
	lake._hit_back(10.0, lake.walker.global_position + Vector3.RIGHT)
	await _home(lake)
	check(lake.money == 500 - LakeSession.CARE, "one who only follows takes nothing: %d" % lake.money)
	# They woke at the hospital: back among people.
	lake._stand_on_pier()
	lake.town.gather(lake.walker.global_position, true)
	await physics_steps(5)
	n = _somebody(lake)
	lake.money = 500
	lake.town.mug(n)
	lake.town.mugger.does = Mugger.Does.DEMANDS
	lake.vitals.health = 1.0
	lake._hit_back(10.0, lake.walker.global_position + Vector3.RIGHT)
	await _home(lake)
	check(lake.money == 0, "one who demands does: %d" % lake.money)


func test_a_seller_who_won_is_done() -> void:
	var lake: LakeSession = await _lake()
	var n: int = _seller(lake)
	lake.town.rob(n)
	lake.town._keepers[n].does = Keeper.Does.CHASES
	lake.stolen = {} # eaten
	lake.vitals.health = 1.0
	lake._hit_back(10.0, lake.walker.global_position + Vector3.RIGHT)
	check(not lake.town.is_robbed(), "nobody hunts on")
	await _home(lake)


func _cut(lake: LakeSession) -> Wounded:
	var who: Person = lake.walker.person
	var at: Vector3 = who.global_transform * ((who.joint("LeftUpperArm") + who.joint("LeftLowerArm")) * 0.5)
	return Wounded.cut(who, at, -who.global_basis.x, 30.0)


func test_new_clothes_heal_nothing() -> void:
	var lake: LakeSession = await _lake()
	Panga.give(lake.walker.person)
	var cut: Wounded = _cut(lake)
	cut.wound.lost = 0.2
	var limb: String = cut.wound.limb
	var bleeds: float = cut.wound.bleeds
	lake.play_as("woman")
	var now: Wounded = Wounded.of(lake.walker.person)
	check(Panga.of(lake.walker.person) != null, "the panga stays")
	check(now != null and now.wound.limb == limb and absf(now.wound.bleeds - bleeds) < 0.01 and absf(now.wound.lost - 0.2) < 0.01, "the wound stays")
	now.bind()
	lake._change_clothes()
	now = Wounded.of(lake.walker.person)
	check(now != null and now.wound.bound and not now.bleeds() and now.wound.lost > 0.15, "and its bandage")
	lake._in_kit = true
	lake._take_off_kit()
	check(Panga.of(lake.walker.person) != null and Wounded.of(lake.walker.person) != null, "also out of the riding kit")


func _refused(lake: LakeSession, why: String) -> void:
	var was: String = lake.plays
	lake._message.text = ""
	lake.wish.change = true
	await physics_steps(2)
	check(lake.plays == was and lake._message.text != "", "no other person " + why)


func test_no_other_person_with_full_hands() -> void:
	var lake: LakeSession = await _lake()
	lake.stolen = {"what": &"tomato", "name": "a tomato", "health": 5}
	await _refused(lake, "with goods")
	lake.stolen = {}
	Snack.eat(lake.walker.person, &"tomato")
	await _refused(lake, "with food")
	Snack.stop(lake.walker.person)
	HandsUp.raise(lake.walker.person)
	await _refused(lake, "with the hands up")
	if HandsUp.of(lake.walker.person) != null:
		lake.walker.person.remove_child(HandsUp.of(lake.walker.person))
	lake.gun = TownGun.new(lake.walker, lake._camera)
	lake.add_child(lake.gun)
	lake.gun.take(&"service_pistol", 6)
	await _refused(lake, "with a drawn gun")
	lake.gun.hide_it()
	var cut: Wounded = _cut(lake)
	lake.town.heal(_somebody(lake), cut)
	await _refused(lake, "while being bound up")


func test_who_is_invited_comes_along() -> void:
	var lake: LakeSession = await _lake()
	lake._start_talking(0)
	lake.talk.over = true
	lake.talk.going_out = true
	_beside(lake, lake.folk.people[1])
	lake.wish.act = true
	await physics_steps(2)
	check(lake.date != null and lake.date.number == 0, "the one who was asked")


func test_a_blow_ends_a_talk_and_a_trade() -> void:
	var lake: LakeSession = await _lake()
	lake._start_talking(0)
	lake._hit_back(10.0, lake.walker.global_position + Vector3.RIGHT)
	check(lake.mode == LakeSession.Mode.WALK and lake.talk == null and lake.vitals.health < Vitals.FULL, "the talk is over, and it hurts")
	lake._start_trading(_seller(lake))
	lake._shot_at(10.0, lake.walker.global_position + Vector3.RIGHT)
	check(lake.mode == LakeSession.Mode.WALK and lake.trade == null and lake.town.busy == -1, "so is the trade")


func test_nothing_begins_under_attack() -> void:
	var lake: LakeSession = await _lake()
	var n: int = _somebody(lake)
	_beside(lake, lake.town.people[n])
	lake.town._brawls[n] = Brawler.begin(lake.town.reactions[n], lake.walker, n)
	lake._start_talking(0)
	check(lake.talk == null and lake.mode == LakeSession.Mode.WALK, "no talk")
	lake._start_trading(_seller(lake))
	check(lake.trade == null and lake.mode == LakeSession.Mode.WALK, "no trade")


func test_bleeding_ends_a_dance_and_a_talk() -> void:
	var lake: LakeSession = await _lake()
	lake.walker.place(BeachClub.at() * Vector3(0.0, 0.1, -5.0), BeachClub.at().basis * Vector3.FORWARD)
	await _until(func() -> bool: return lake.club != null, 120)
	lake._start_dancing(0)
	_cut(lake)
	lake.vitals.health = 0.001
	await physics_steps(3)
	check(lake.mode != LakeSession.Mode.DANCE and lake.dance == null and not lake.walker.held, "the dance is over")
	await _home(lake)
	lake._start_talking(0)
	_cut(lake)
	lake.vitals.health = 0.001
	await physics_steps(3)
	check(lake.talk == null, "and the talk")
	await _home(lake)


func test_the_town_rests_while_the_player_is_in_the_club() -> void:
	var lake: LakeSession = await _lake()
	var door: Transform3D = LakeSession.club_door()
	lake.walker.place(door * Vector3(0.0, 0.1, -1.6), door.basis.z)
	await physics_steps(120)
	var before: int = lake.town.people.size() - lake.town._at.count(-1)
	lake.town.mug(_somebody(lake))
	lake.town.mugger.does = Mugger.Does.DEMANDS
	lake.police.hunted = true
	lake.police.alarm.raise(0, 4)
	await lake._enter_club()
	await physics_steps(90)
	for one: Node in [lake.town, lake.police, lake.medics, lake.passers, lake.accident, lake._outside]:
		check(not one.can_process(), "%s rests" % one.get_script().get_global_name())
	check(HandsUp.of(lake.walker.person) == null, "nobody outside threatens who is inside")
	lake._start_talking(0)
	check(lake.talk != null, "one talks in peace")
	lake._box.close()
	lake.talk = null
	lake.mode = LakeSession.Mode.WALK
	await lake._leave_club()
	await physics_steps(90)
	check(lake.town.can_process() and lake.police.can_process() and lake.medics.can_process() and lake.passers.can_process() and lake.accident.can_process(), "and goes on")
	var after: int = lake.town.people.size() - lake.town._at.count(-1)
	check(absi(after - before) <= 2 and before > 3, "the same people are there: %d, then %d" % [before, after])
	check(lake.police.hunted and lake.police.alarm.level > 0, "still wanted")


func test_the_prompt_is_looked_up_ten_times_a_second() -> void:
	var lake: LakeSession = await _lake()
	lake.set_process(false)
	lake._process(0.2)
	var was: String = lake._prompt.text
	lake.walker.place(Landings.berth(lake.place, "taxi").origin * Vector3(1.0, 0.0, 1.0) + Vector3.UP, Vector3.FORWARD)
	lake.walker.global_position = lake.taxi.global_position + lake.taxi.global_basis.x * 2.0
	check(not lake.offer().is_empty() and lake.offer()[1] != was, "something else is offered here")
	lake._process(0.01)
	check(lake._prompt.text == was, "not in every frame")
	lake._process(0.1)
	check(lake._prompt.text == lake.offer()[1], "but soon")
	lake._prompt.text = "old"
	lake.wish.act = true
	lake._physics_process(1.0 / 120.0)
	lake._process(0.001)
	check(lake._prompt.text != "old" and not lake.choices.is_empty(), "and at once on the key, which looks for itself")


func test_hulls_only_where_the_lake_is_seen() -> void:
	var lake: LakeSession = await _lake()
	var water := (lake.map.get_node("Lake") as MeshInstance3D).material_override as ShaderMaterial
	await lake._enter_club()
	water.set_shader_parameter(&"boat_count", -1)
	await tree.process_frame
	await tree.process_frame
	check(water.get_shader_parameter(&"boat_count") == -1, "not from inside")
	await lake._leave_club()
	await tree.process_frame
	await tree.process_frame
	check(water.get_shader_parameter(&"boat_count") > 1, "again outside")


func test_guests_out_of_sight_rest() -> void:
	var lake: LakeSession = await _lake()
	var folk: Townsfolk = lake.folk
	folk.people[0].process_mode = Node.PROCESS_MODE_DISABLED
	_beside(lake, folk.people[0])
	folk._greeted[0] = 0.0
	folk._live(0.5)
	check(folk._greeted[0] == 0.0, "who rests does not look up")
	var beach: BeachClub = lake._beach
	var camera := Camera3D.new()
	tree.root.add_child(camera)
	camera.make_current()
	var at: Transform3D = BeachClub.at()
	camera.global_position = at * Vector3(0.0, 1.7, -4.0)
	camera.look_at(at * Vector3(0.0, 1.7, 1.0))
	beach.set_process(false)
	beach._process(0.5)
	beach._process(0.01)
	var guest: Person = beach.folk.people[1]
	check(not guest.can_process() and not beach.dancers[1].can_process(), "behind the camera: they and their dance rest")
	guest.process_mode = Node.PROCESS_MODE_INHERIT
	beach._process(0.01)
	check(guest.can_process(), "nobody is looked over in every frame")
	beach._process(0.3)
	check(not guest.can_process(), "but soon")
	camera.look_at(at * Vector3(0.0, 1.7, -9.0))
	for n: int in 2:
		await tree.process_frame # a frame of its own: the edge of the picture is kept for one
	beach._process(0.01)
	check(guest.can_process(), "and at once when the view turns")
	camera.free()
