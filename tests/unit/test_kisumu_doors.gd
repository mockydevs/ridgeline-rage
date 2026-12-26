extends TestCase
## Verifies that on the real Kisumu map no shop or service door hangs above the ground without steps,
## roof tanks sit on stands, no street lamp stands inside a house, and no service sign stands in the road.

const STEP_MAX: float = 0.35


func test_no_kisumu_door_hangs_and_fixtures_are_grounded() -> void:
	var map := CityMap.new(&"kisumu")
	tree.root.add_child(map)
	map.show_blocks()
	var yards := map.get_node(^"Yards") as TownYards
	var services := map.get_node(^"Services") as TownServices
	var lamps := map.get_node(^"StreetLights") as StreetLights
	var tanks := map.get_node_or_null(^"Tanks") as MultiMeshInstance3D
	var stands := map.get_node_or_null(^"TankStands") as MultiMeshInstance3D
	check(tanks != null and stands != null, "tank stands MultiMesh is present")
	if tanks != null and stands != null:
		check(stands.multimesh.instance_count == tanks.multimesh.instance_count, "every roof tank has a stand")

	# Every service door must sit within STEP_MAX of the ground (after its built steps).
	for p: Dictionary in services.places:
		var out3: Vector3 = p["out"]
		var out2 := Vector2(out3.x, out3.z).normalized()
		var door3: Vector3 = p["door"]
		var wall2 := Vector2(door3.x, door3.z) - out2 * 1.2
		var b_idx: int = int(p["index"])
		var floor_y: float = map.floor_of(b_idx)
		var g_out: float = map.height_at(Vector3(wall2.x + out2.x * 0.6, 0.0, wall2.y + out2.y * 0.6))
		var raw_step: float = floor_y - g_out
		var step: float = raw_step
		var built: int = int(p.get("step_count", 0))
		if built > 0 and raw_step > STEP_MAX:
			var far_pt: Vector2 = wall2 + out2 * (0.3 * built + 0.3)
			var g_far: float = map.height_at(Vector3(far_pt.x, 0.0, far_pt.y))
			step = maxf((floor_y - 0.18 * built) - g_far, 0.18)
		check(absf(step) <= STEP_MAX, "service door %s hangs by %.2f m (built=%d)" % [p["id"], step, built])

	# Every shop door must sit within STEP_MAX of the ground (after its built steps).
	check(yards._fronts.size() > 200, "expected shop fronts on Kisumu")
	for front: Array in yards._fronts:
		var a: Vector2 = front[0]
		var b: Vector2 = front[1]
		var out2: Vector2 = (front[2] as Vector2).normalized()
		var reach: float = float(front[3])
		var floor_y: float = float(front[4])
		var b_idx: int = int(front[5])
		var entry: Vector2 = (a + b) * 0.5 + out2 * reach
		var g_out: float = map.height_at(Vector3(entry.x + out2.x * 0.6, 0.0, entry.y + out2.y * 0.6))
		var raw_step: float = floor_y - g_out
		var step: float = raw_step
		var built: int = int(yards.door_steps.get(b_idx, 0))
		if built > 0 and raw_step > STEP_MAX:
			var far_pt: Vector2 = entry + out2 * (0.3 * built + 0.3)
			var g_far: float = map.height_at(Vector3(far_pt.x, 0.0, far_pt.y))
			step = maxf((floor_y - 0.18 * built) - g_far, 0.18)
		check(absf(step) <= STEP_MAX, "shop door %d hangs by %.2f m (built=%d, reach=%.1f)" % [b_idx, step, built, reach])

	# No lamp mast may stand inside a house.
	for i: int in lamps.places.size():
		var pos: Vector3 = lamps.places[i].origin
		check(yards.house_at(Vector2(pos.x, pos.z)) < 0, "lamp %d stands inside a house at %s" % [i, pos])

	# No service sign may stand in the road.
	for child: Node in services.get_children():
		if child is Node3D and child.get_child_count() >= 3:
			var has_pole: bool = false
			for sub: Node in child.get_children():
				if sub is StaticBody3D:
					has_pole = true
			if has_pole:
				var p: Vector3 = (child as Node3D).position
				check(map.road_clearance(p) >= 0.5, "service sign in road at %s (rc=%.2f)" % [p, map.road_clearance(p)])

	map.get_parent().remove_child(map)
	map.free()


## Measured here on its own, not with the rule that places the things.
func test_nothing_stands_before_a_shop_door_or_on_the_tower() -> void:
	var map := CityMap.new(&"kisumu")
	tree.root.add_child(map)
	map.show_blocks()
	var yards := map.get_node(^"Yards") as TownYards
	var lots := yards.get_node(^"Lots") as TownLots
	var lamps := map.get_node(^"StreetLights") as StreetLights
	var things: Array[Array] = [] # [name, place]
	var trunks: Array[Array] = []
	for kind: StringName in PlantLibrary.kinds():
		if String(PlantLibrary.scene_info(kind)["category"]) in ["tree", "shrub", "bush"]:
			for stands: Transform3D in yards.plants.instances(kind):
				trunks.append([String(kind), Vector2(stands.origin.x, stands.origin.z)])
	for foot: Vector3 in lots.poles:
		trunks.append(["power pole", Vector2(foot.x, foot.z)])
	things.append_array(trunks)
	for lamp: Transform3D in lamps.places:
		things.append(["lamp", Vector2(lamp.origin.x, lamp.origin.z)])
	for fence: PackedVector2Array in yards._fences:
		for n: int in ceili(fence[0].distance_to(fence[1]) / 0.3) + 1:
			things.append(["fence", fence[0].move_toward(fence[1], n * 0.3)])
	var grid: Dictionary = {} # Vector2i (16 m) -> things
	for thing: Array in things:
		grid.get_or_add(Vector2i((thing[1] as Vector2 / 16.0).floor()), []).append(thing)
	var blocked: Array[String] = []
	for front: Array in yards.trading_fronts():
		var a: Vector2 = front[0]
		var long: float = a.distance_to(front[1])
		var along: Vector2 = ((front[1] as Vector2) - a) / long
		var out: Vector2 = front[2]
		var deep: float = float(front[3]) + 1.6
		var room := PackedVector2Array([a + along * 0.4, a + along * (long - 0.4), a + along * (long - 0.4) + out * deep, a + along * 0.4 + out * deep])
		var cell := Vector2i((a / 16.0).floor())
		for x: int in range(-2, 3):
			for z: int in range(-2, 3):
				for thing: Array in grid.get(cell + Vector2i(x, z), []):
					if Geometry2D.is_point_in_polygon(thing[1], room):
						blocked.append("%s at %s before the shop of house %d" % [thing[0], thing[1], front[5]])
		check(not map.crowded(a, front[1], out, 2.0, front[5]), "a house closer than 2 m before the shop of house %d" % front[5])
		# Stalls may come closer: a metre before wall or veranda, and never on the steps.
		var reach: float = front[3]
		var rooms: Array[Array] = [[0.4, long - 0.4, reach + 1.0]]
		var built: int = yards.door_steps.get(front[5], 0)
		if built > 0:
			rooms.append([long * 0.5 - minf(long * 0.4, 1.3), long * 0.5 + minf(long * 0.4, 1.3), reach + 0.3 * built])
		for used: Array in rooms:
			var p: Vector2 = a + along * float(used[0])
			var q: Vector2 = a + along * float(used[1])
			var ring := PackedVector2Array([p, q, q + out * float(used[2]), p + out * float(used[2])])
			for n: int in yards.stalls.size():
				var stall: Transform3D = yards.stalls[n]
				if Vector2(stall.origin.x, stall.origin.z).distance_to(a) > long + 16.0:
					continue
				var foot := PackedVector2Array()
				for corner: Vector2 in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)]:
					var at: Vector3 = stall * Vector3(corner.x * MarketStall.SIZE.x, 0.0, corner.y * MarketStall.SIZE.y)
					foot.append(Vector2(at.x, at.z))
				if not Geometry2D.intersect_polygons(foot, ring).is_empty():
					blocked.append("stall %d on what the shop of house %d uses" % [n, front[5]])
	check(blocked.is_empty(), "%d things before shop doors: %s" % [blocked.size(), blocked.slice(0, 5)])
	var tower := Vector2(-45.3, -23.3)
	for eye: Vector2 in [Vector2(-0.8, 35.2), Vector2(-4.5, -84.4), Vector2(-78.0, -89.0), Vector2(-118.8, -22.7), Vector2(-20.0, 10.0)]:
		for thing: Array in trunks:
			check(Geometry2D.get_closest_point_to_segment(thing[1], tower, eye).distance_to(thing[1]) > 1.3, "%s at %s hides the tower" % thing)
	map.get_parent().remove_child(map)
	map.free()
