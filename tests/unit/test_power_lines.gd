extends TestCase
## The poles and wires along the streets of the country towns.


func _town(id: StringName) -> CountryTown:
	var ride := RideMap.new(id)
	tree.root.add_child(ride.node)
	var town := CountryTown.new()
	town.plan(ride.node, (ride.node.get_node(^"Houses") as RegionHouses).houses, [], ride.node.trail().get_baked_points())
	return town


func _stand(id: StringName, least: int) -> void:
	var town: CountryTown = _town(id)
	var poles: PackedVector3Array = town.power.poles
	check(poles.size() >= least, "%s has %d poles" % [id, poles.size()])
	var wrong: int = 0
	var crowded: int = 0
	var lonely: int = 0
	for n: int in poles.size():
		var at := Vector2(poles[n].x, poles[n].z)
		if town.road_clearance(poles[n]) < 0.45 or town.house_at(at) >= 0 or absf(town.ground_at(at) - poles[n].y) > 0.05:
			wrong += 1
		var near: float = INF
		for other: Vector3 in poles:
			if other != poles[n]:
				near = minf(near, other.distance_to(poles[n]))
		crowded += int(near < 12.0)
		lonely += int(near > PowerLines.LONGEST * 1.5)
	check(wrong == 0, "%s: %d poles on a road, in a house or off the ground" % [id, wrong])
	check(crowded == 0, "%s: %d poles nearly in another" % [id, crowded])
	check(lonely == 0, "%s: %d poles all alone" % [id, lonely])
	# Nobody walks into one.
	var hit: int = 0
	for way: PackedVector3Array in town.ways:
		for step: Vector3 in way:
			for pole: Vector3 in poles:
				if absf(pole.x - step.x) < 0.35 and absf(pole.z - step.z) < 0.35:
					hit += 1
	check(hit == 0, "%s: %d steps of a path go through a pole" % [id, hit])
	var map: Node = town._map
	town.free()
	map.queue_free()


func test_naivasha_town() -> void:
	_stand(&"naivasha_town", 100)


func test_mai_mahiu_town() -> void:
	_stand(&"mai_mahiu_town", 30)
