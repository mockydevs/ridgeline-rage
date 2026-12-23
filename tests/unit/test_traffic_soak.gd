extends TestCase
## A quarter of an hour by the busiest junctions at full amount. test_traffic_soak_trunk does the
## same beside the highway: half an hour between them.

const STEPS: int = 9000


func _soak(at_lane_end: StringName, seed_value: int) -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MaiMahiu.DATA_DIR.path_join("map.json")))
	var traffic := Traffic.new()
	traffic.drawing = false
	traffic.setup(data["roads"], TrafficRig.flat, seed_value)
	tree.root.add_child(traffic)
	traffic.set_physics_process(false)
	var at := Vector3.ZERO
	var best: int = 0
	for node: int in traffic.net.node_positions.size():
		var score: int = traffic.net.node_degrees[node]
		if at_lane_end == &"trunk":
			score = 0
			for lane: RoadNet.Lane in traffic.net.lanes:
				if lane.kind == &"trunk" and lane.node < 0 \
						and lane.point(lane.length).distance_to(traffic.net.node_positions[node]) < 30.0 \
						and traffic.net.node_degrees[node] > 2:
					score = 10
		if score > best:
			best = score
			at = traffic.net.node_positions[node]
	var bike := Node3D.new()
	tree.root.add_child(bike)
	bike.global_position = at + Vector3(45.0, 1.0, 45.0)
	traffic.track(bike)
	var ids: Dictionary = {}
	var alive: int = 0
	var longest: float = 0.0
	var collisions: PackedStringArray = []
	var junctions_used: Dictionary = {}
	for step: int in STEPS:
		traffic.step(0.1)
		var list: Array[TrafficVehicle] = traffic.vehicles
		alive += list.size()
		for i: int in list.size():
			var v: TrafficVehicle = list[i]
			ids[v.id] = true
			# Waiting at the roadside for passengers is not being stuck.
			if v.stopping <= 0.0:
				longest = maxf(longest, v.standing)
			if traffic.net.lanes[v.route[0]].node >= 0:
				junctions_used[v.route[0]] = true
			if step % 3 != 0:
				continue
			for j: int in i:
				if TrafficRig.collide(v, list[j]) and collisions.size() < 8:
					collisions.append("%.1f s: %s and %s at %s, lanes %d %d" % [step * 0.1, v.kind.id, list[j].kind.id,
							v.position.round(), v.route[0], list[j].route[0]])
	check(float(alive) / STEPS > 9.0 and ids.size() > 60, "too quiet to tell: %.1f alive, %d in all" % [float(alive) / STEPS, ids.size()])
	check(junctions_used.size() >= 4, "only %d ways through junctions were driven" % junctions_used.size())
	check(collisions.is_empty(), "vehicles in one another: %s" % [collisions])
	# Under the 45 s at which a stuck vehicle would be taken away unseen.
	check(longest < 42.0, "somebody stood %.0f s" % longest)
	bike.free()
	traffic.free()


func test_no_overlap_and_no_jam_at_the_junctions() -> void:
	_soak(&"any", 2)
