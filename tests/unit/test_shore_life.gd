extends TestCase
## The life along Lake Naivasha: who is there, where they stand, and what they do when somebody comes.

const HERE: StringName = &"naivasha"


func _dressed(place: StringName = HERE) -> ParkDress:
	var map := RideMap.new(place)
	tree.root.add_child(map.node)
	await tree.process_frame
	var dress: ParkDress = ParkDress.put_on(map)
	dress.set_process(false)
	dress.shore.set_process(false)
	return dress


func _flock(shore: ShoreLife, kind: StringName) -> Flock:
	for flock: Flock in shore.flocks:
		if flock.kind == kind and not flock.always_up:
			return flock
	return null


func test_everybody_is_where_they_belong() -> void:
	var dress: ParkDress = await _dressed()
	var shore: ShoreLife = dress.shore
	check(shore != null and dress.life != null, "life on the shore and herds by the road")
	for kind: StringName in Flock.WAYS:
		check(_flock(shore, kind) != null, "%s at the lake" % kind)
	for flock: Flock in shore.flocks:
		if flock.always_up or flock.kind == &"cormorant" or flock.kind == &"fish_eagle":
			continue
		var wade: Array = Flock.WAYS[flock.kind]["wade"]
		for bird: Flock.Bird in flock.birds:
			var deep: float = shore.depth(bird.spot.x, bird.spot.z)
			check(deep >= wade[0] - 0.01 and deep <= wade[1] + 0.01, "%s stands in %.2f m of water" % [flock.kind, deep])
	for perched: StringName in [&"cormorant", &"fish_eagle"]:
		for bird: Flock.Bird in _flock(shore, perched).birds:
			check(bird.spot.y > shore.water_level() + 1.0, "%s sits up in a tree" % perched)
	check(shore.get_node_or_null(^"Hippos") != null, "hippos in the water")
	check(shore.find_children("Papyrus_*", "MultiMeshInstance3D", false, false).size() > 20, "papyrus along the shore")
	for tier: String in ["PapyrusMid_*", "PapyrusFar_*"]:
		check(shore.find_children(tier, "MultiMeshInstance3D", false, false).size()
				== shore.find_children("Papyrus_*", "MultiMeshInstance3D", false, false).size(), "each bed has its lighter shapes")
	dress.get_parent().queue_free()


func test_flamingos_go_up_and_come_back() -> void:
	var dress: ParkDress = await _dressed()
	var flock: Flock = _flock(dress.shore, &"flamingo")
	var at: Vector3 = flock.birds[0].spot
	var guests: Array = []
	for i: int in 60:
		flock.step(1.0 / 30.0, guests, at)
	check(not flock.airborne, "quiet while nobody is near")
	guests = [{"at": at + Vector3(15.0, 0.0, 0.0), "speed": 0.0, "on_foot": true}]
	for i: int in 240:
		flock.step(1.0 / 30.0, guests, at)
	var up: int = 0
	for bird: Flock.Bird in flock.birds:
		up += int(bird.at.y > dress.shore.water_level() + 3.0)
		check(bird.at.y > dress.shore.water_level() - 0.7, "never under the water")
	check(up > flock.birds.size() * 0.9, "%d of %d in the air" % [up, flock.birds.size()])
	guests = []
	for i: int in 30 * 70:
		flock.step(1.0 / 30.0, guests, at)
	check(not flock.airborne, "all down again when it is quiet")
	for bird: Flock.Bird in flock.birds:
		check(bird.at.distance_to(bird.spot) < 1.5, "back at its place")
	dress.get_parent().queue_free()


func test_herds_stand_beside_the_highway_not_on_it() -> void:
	for id: StringName in [HERE, &"longonot"]:
		var map := RideMap.new(id)
		tree.root.add_child(map.node)
		await tree.process_frame
		var region := map.node as RegionMap
		check(region.wild().size() >= 4, "herds at %s" % id)
		var seen: int = 0
		for herd: Dictionary in region.wild():
			var near: float = INF
			for road: Dictionary in region.roads():
				if road["kind"] == "trunk":
					for point: Array in road["points"]:
						near = minf(near, Vector2(point[0], point[1]).distance_to(Vector2(herd["at"][0], herd["at"][1])))
			seen += 1 if near < 100.0 else 0
			check(near > 35.0, "%s %.0f m from the highway at %s" % [herd["kind"], near, id])
			for house: Array in region.houses():
				check(Vector2(house[0], house[1]).distance_to(Vector2(herd["at"][0], herd["at"][1])) > 30.0, "no house among them")
		check(seen >= 4, "%d herds seen from the highway at %s" % [seen, id])
		map.node.queue_free()
		await tree.process_frame


func test_nothing_of_the_land_grows_in_the_lake() -> void:
	var dress: ParkDress = await _dressed()
	var region := dress.get_parent() as RegionMap
	var planting: MapPlanting = region.plants().planting
	var level: float = dress.shore.water_level()
	var shore: Vector2 = dress.shore.shore_at(-1238.0, -800.0)
	var tile := Vector2i(floori(shore.x / MapPlanting.BIG_TILE), floori(shore.y / MapPlanting.BIG_TILE))
	for x: int in [-1, 0]:
		for solid: Array in planting.big_tile(tile + Vector2i(x, 0))["solids"]:
			check((solid[1] as Transform3D).origin.y > level - 0.5, "trees stand on land")
	dress.get_parent().queue_free()


## Two lakes on one map: flamingos and pelicans in the shallows of both.
func test_both_lakes_of_nakuru_have_their_birds() -> void:
	var dress: ParkDress = await _dressed(&"nakuru")
	var shore: ShoreLife = dress.shore
	for kind: StringName in [&"flamingo", &"pelican"]:
		var north: int = 0
		var south: int = 0
		for flock: Flock in shore.flocks:
			if flock.kind == kind and not flock.always_up:
				north += flock.birds.size() if flock.birds[0].spot.z < 0.0 else 0
				south += flock.birds.size() if flock.birds[0].spot.z > 0.0 else 0
		check(north >= 15 and south >= 15, "%d %ss at Elementaita, %d at Lake Nakuru" % [north, kind, south])
	for at: Vector2 in [Vector2(560.0, -4900.0), Vector2(1050.0, 1500.0)]:
		check(shore.shore_at(at.x, at.y).distance_to(at) < 60.0, "each lake has its own shore")
	dress.get_parent().queue_free()
