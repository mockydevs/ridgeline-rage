extends TestCase
## The people beside the highway in the country: stalls stand clear of roads and houses, and people walk
## where they may.


func _town(id: StringName) -> CountryTown:
	var ride := RideMap.new(id)
	tree.root.add_child(ride.node)
	var town := CountryTown.new()
	town.plan(ride.node, (ride.node.get_node(^"Houses") as RegionHouses).houses, [], ride.node.trail().get_baked_points())
	return town


func _clear(id: StringName) -> void:
	var town: CountryTown = _town(id)
	var map := town._map
	check(town.markets.size() >= 3, "%s has %d markets" % [id, town.markets.size()])
	check(town.herders > 0, "%s: somebody looks after the cattle" % id)
	var wrong: int = 0
	for stands: Transform3D in town.stalls:
		for corner: Vector3 in [Vector3(-1.2, 0.0, -0.9), Vector3(1.2, 0.0, -0.9), Vector3(-1.2, 0.0, 0.9), Vector3(1.2, 0.0, 0.9)]:
			var at: Vector3 = stands * corner
			if town.road_clearance(at) < 0.4 or town.house_at(Vector2(at.x, at.z)) >= 0 or absf(map.height_at(at) - stands.origin.y) > CountryTown.LEVEL:
				wrong += 1
	check(wrong == 0, "%s: %d corners of stalls are in a road, a house or the air" % [id, wrong])
	for n: int in town.stalls.size():
		for k: int in n:
			if town.stalls[n].origin.distance_to(town.stalls[k].origin) < 2.6:
				wrong += 1
	check(wrong == 0, "%s: no stall stands in another" % id)
	check(town.ways.size() > 20, "%s: %d paths to walk along" % [id, town.ways.size()])
	for way: PackedVector3Array in town.ways:
		for at: Vector3 in way:
			if town.road_clearance(at) < 0.3 or town.house_at(Vector2(at.x, at.z)) >= 0 or absf(map.height_at(at) - at.y) > 0.05:
				wrong += 1
	check(wrong == 0, "%s: %d steps of the paths are on a road, in a house or off the ground" % [id, wrong])
	town.free()
	map.queue_free()


func test_mai_mahiu_town() -> void:
	_clear(&"mai_mahiu_town")


func test_naivasha() -> void:
	_clear(&"naivasha")


func test_longonot() -> void:
	_clear(&"longonot")

