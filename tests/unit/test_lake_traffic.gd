extends TestCase
## The towns that one comes to by water have traffic in their streets, too.


func test_cars_drive_in_every_lake_town_with_roads() -> void:
	var lake := LakeSession.new()
	lake.sampling = false
	lake.place = &"homa_bay"
	tree.root.add_child(lake)
	for id: StringName in [&"homa_bay", &"mbita"]:
		if lake.place != id:
			lake._load_place(id)
		for n: int in 3:
			await tree.process_frame
		check(lake.streets() != null and lake.streets() == lake.roads, "%s has no traffic" % id)
		if lake.roads == null:
			continue
		# In the middle of a street, for a while.
		var net: RoadNet = lake.roads.net
		var stand: Vector3 = Landings.ALL[id]["stand"]
		var street: Dictionary = {}
		for place: Dictionary in lake.roads._places:
			if street.is_empty() or (place["at"] as Vector3).distance_to(stand) < (street["at"] as Vector3).distance_to(stand):
				street = place
		lake.walker.place((street["at"] as Vector3) + Vector3(6.0, 0.5, 0.0), net.lanes[street["lane"]].heading(street["s"]))
		var moving: int = 0
		for n: int in 240:
			lake.roads.step(0.05)
			moving = maxi(moving, lake.roads.vehicles.filter(func(v: TrafficVehicle) -> bool: return v.speed > 1.0).size())
		check(moving >= 3, "only %d vehicles drive in %s" % [moving, id])
		check(lake.get_children().filter(func(node: Node) -> bool: return node is Traffic).size() == 1, "%s has its traffic twice" % id)
	lake.free()
