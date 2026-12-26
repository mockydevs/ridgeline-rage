extends TestCase
## Fast checks for rescue and medics edge cases.


func _town_with(count: int) -> Array:
	var root := Node3D.new()
	tree.root.add_child(root)
	var player := Walker.new()
	root.add_child(player)
	player.set_physics_process(false)
	var town := TownLife.new()
	root.add_child(town)
	town.set_process(false)
	town.player = player
	town.ways = TownWays.new()
	for n: int in count:
		var person := Person.new()
		town.add_child(person)
		person.setup_as("man3")
		var one := Reaction.new(person, n)
		town.people.append(person)
		town.reactions.append(one)
		town._posts.append({"at": Vector3(n * 3.0, 0.0, 0.0), "face": Vector3.BACK})
		town._at.append(n)
		town._taken[n] = true
		town._returns.append(false)
		town._helps.append(null)
		town._binds.append(null)
		town._brawls.append(null)
		town._keepers.append(null)
		town._fell.append(-1.0)
		town._stares.append(0.0)
		town._stares_at.append(Vector3.ZERO)
		town._ahead.append(1.0)
		town._rests.append(0.0)
	var medics := Medics.new()
	root.add_child(medics)
	medics.set_process(false)
	medics.player = player
	medics.town = town
	return [root, town, medics, player]


func test_gone_releases_town_roles() -> void:
	var ctx: Array = _town_with(4)
	var root: Node3D = ctx[0]
	var town: TownLife = ctx[1]
	var medics: Medics = ctx[2]
	var player: Walker = ctx[3]
	# Seller (busy)
	town.busy = 0
	town.attended.append(town.reactions[0])
	medics.gone(town.reactions[0])
	check(town.busy == -1, "busy seller cleared")
	check(town.reactions[0] not in town.attended, "attended cleared")
	check(town._at[0] == -1 and not town._taken.has(0), "slot released")
	# Mugger
	town.mug(1)
	check(town._robs == 1 and town.mugger != null, "mugger started")
	medics.gone(town.reactions[1])
	check(town._robs == -1 and town.mugger == null, "mugger cleared")
	check(not town._returns[1], "removed mugger does not return")
	# Keeper
	town.rob(2)
	check(town._keepers[2] != null, "keeper started")
	medics.gone(town.reactions[2])
	check(town._keepers[2] == null, "keeper cleared")
	# Brawler
	town._brawls[3] = Brawler.begin(town.reactions[3], player, 3)
	medics.gone(town.reactions[3])
	check(town._brawls[3] == null, "brawler cleared")
	check(not town.people[3].visible and town.people[3].process_mode == Node.PROCESS_MODE_DISABLED, "person hidden and disabled")
	root.free()


func test_begin_rescue_releases_other_medics_patient() -> void:
	var ctx: Array = _town_with(2)
	var root: Node3D = ctx[0]
	var town: TownLife = ctx[1]
	var medics: Medics = ctx[2]
	var car := EmergencyCar.new()
	car.there = true
	medics.car = car
	medics._hire()
	medics._hire()
	medics.crew[0].out = true
	medics.crew[1].out = true
	var down: Reaction = town.reactions[0]
	var other: Reaction = town.reactions[1]
	down.mood = Reaction.Mood.DOWN
	medics.crew[0].patient = down
	medics.crew[1].patient = other
	town.attended.append(down)
	town.attended.append(other)
	medics._begin_rescue()
	check(medics.rescue != null, "rescue started")
	check(down in town.attended, "rescued patient stays attended")
	check(other not in town.attended, "other patient released from attended")
	car.free()
	root.free()
