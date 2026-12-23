extends RaceFixture
## Starting again, and a new race, three times over.


func test_again_and_again_leaves_nothing_behind() -> void:
	await _ride()
	var race: RivalRace = _race()
	var nodes: Array[int] = []
	for i: int in 4:
		await _go()
		await physics_steps(240)
		check(race.state == RivalRace.State.RACING and race.rivals.all(func(one: Rival) -> bool: return one.main_progress() > 11.0 - 6.0),
				"round %d: away" % i)
		session.restart_race()
		await physics_steps(10)
		check(race.clock == 0.0 and race.note.is_empty() and race.rivals.all(func(one: Rival) -> bool: return one.time == 0.0 and one.crashes == 0),
				"round %d: as new" % i)
		var slot: Vector2 = race.grid_slot(2)
		check(absf(race.rivals[1].main_progress() - slot.x) < 1.0, "round %d: back on the grid" % i)
		nodes.append(_nodes())
	print("  nodes %s" % [nodes])
	check(nodes[3] <= nodes[1] and session.find_children("*", "RivalRace", false, false).size() == 1, "nodes grew: %s" % [nodes])
	for i: int in 3:
		session.call(&"_end_race")
		session.call(&"_prepare_trail")
		await physics_steps(5)
		nodes.append(_nodes())
	check(nodes[-1] == nodes[-2] and nodes[-2] == nodes[-3] and nodes[-1] <= nodes[3], "a new race leaks: %s" % [nodes])
	var rivals: Array[Rival] = _race().rivals.duplicate()
	await _leave()
	check(rivals.all(func(one: Variant) -> bool: return not is_instance_valid(one)), "rivals gone with the session")


## Every node but the road traffic's: its vehicles are drawn from a pool that fills as they come by,
## whatever the race does.
func _nodes() -> int:
	var count: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	for traffic: Node in tree.root.find_children("Traffic", "", true, false):
		count -= traffic.find_children("*", "", true, false).size()
	return count
