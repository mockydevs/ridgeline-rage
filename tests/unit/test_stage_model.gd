extends TestCase
## The stage's model: within its budgets, the draw distances in turn and the floor where it says.

const BUDGET: Dictionary = {"Near": 22000, "Mid": 6000, "Far": 500}


func test_each_distance_is_within_its_budget() -> void:
	for kind: String in BodaStage.info()["kinds"]:
		var node: Node3D = BodaStage.build(StringName(kind), Color.BLUE, Transform3D.IDENTITY)
		var triangles: Dictionary = {"Near": 0, "Mid": 0, "Far": 0}
		var materials: Dictionary = {}
		for found: Node in node.find_children("*", "MeshInstance3D", true, false):
			var mesh := found as MeshInstance3D
			var level: String = mesh.name.split("_")[0]
			for surface: int in mesh.mesh.get_surface_count():
				var indices: Variant = mesh.mesh.surface_get_arrays(surface)[Mesh.ARRAY_INDEX]
				triangles[level] += (indices as PackedInt32Array).size() / 3
				materials[mesh.mesh.surface_get_material(surface).resource_name] = true
			check(mesh.visibility_range_end > mesh.visibility_range_begin, "%s is never drawn" % mesh.name)
		for level: String in BUDGET:
			check(triangles[level] > 0 and triangles[level] <= BUDGET[level], "%s %s: %d triangles" % [kind, level,
					triangles[level]])
		# The paving is the fourth.
		check(materials.keys().all(func(a: String) -> bool: return a in ["atlas", "lit", "glass"]), "%s: %s" % [kind,
				materials.keys()])
		node.free()


func test_the_roof_stands_over_a_rider_and_a_seat_is_where_one_sits() -> void:
	# kind: [its highest point from, to, seats of 0.45 m]
	var wanted: Dictionary = {"wing": [2.9, 3.4, 3], "arch": [3.4, 3.7, 1], "hub": [2.9, 3.4, 2]}
	for kind: String in BodaStage.info()["kinds"]:
		check(wanted.has(kind), "%s: no expectation for its roof and seats" % kind)
		var node: Node3D = BodaStage.build(StringName(kind), Color.BLUE, Transform3D.IDENTITY)
		var top: float = 0.0
		for found: Node in node.find_children("Near", "MeshInstance3D", true, false):
			top = (found as MeshInstance3D).mesh.get_aabb().end.y
		check_between(top, wanted[kind][0], wanted[kind][1], "%s: the roof's top" % kind)
		var seats: int = 0
		for part: Array in BodaStage.info()["kinds"][kind]["boxes"]:
			if absf(float(part[1]) + float(part[4]) * 0.5 - 0.48) < 0.01:
				seats += 1
		check(seats == wanted[kind][2], "%s: %d seats" % [kind, seats])
		node.free()
