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
