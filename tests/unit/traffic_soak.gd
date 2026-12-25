class_name TrafficSoak
extends RefCounted
## Ten game minutes of full traffic on the real roads and ground, watched by measures of its own:
## nobody inside anybody, stuck, off the ground or on the wrong side of the road.

const STEPS: int = 6000 ## of 0.1 s


## where: &"junction" for the busiest junction, &"trunk" for where a side road meets the highway.
static func run(case: TestCase, where: StringName, seed_value: int) -> void:
	var map := MaiMahiu.new()
	case.tree.root.add_child(map)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MaiMahiu.DATA_DIR.path_join("map.json")))
	var traffic := Traffic.new()
	traffic.drawing = false
	traffic.setup(data["roads"], Callable(map, &"height_at"), seed_value)
	case.tree.root.add_child(traffic)
	traffic.set_physics_process(false)
	var at := Vector3.ZERO
	var best: int = 0
	for node: int in traffic.net.node_positions.size():
		var score: int = traffic.net.node_degrees[node]
		if where == &"trunk":
			score = 0
			for lane: RoadNet.Lane in traffic.net.lanes:
				if lane.kind == &"trunk" and lane.node < 0 and traffic.net.node_degrees[node] > 2 \
						and lane.point(lane.length).distance_to(traffic.net.node_positions[node]) < 30.0:
					score = 10
		if score > best:
			best = score
			at = traffic.net.node_positions[node]
	var bike := Node3D.new()
	case.tree.root.add_child(bike)
	bike.global_position = at + Vector3(45.0, 1.0, 45.0)
	bike.global_position.y = map.height_at(bike.global_position) + 1.0
	traffic.track(bike)

	var segments: Array = [] # [a, b] of every driven road, for the side of the road
	var cells: Dictionary = {}
	for road: Dictionary in data["roads"]:
		if not RoadNet.OFFSETS.has(StringName(road["kind"])):
			continue
		var points: Array = road["points"]
		for i: int in points.size() - 1:
			var a := Vector2(points[i][0], points[i][1])
			var b := Vector2(points[i + 1][0], points[i + 1][1])
			var cell := Vector2i((a / 40.0).floor())
			cells.get_or_add(cell, []).append([a, b])
	var junctions: PackedVector3Array = traffic.net.node_positions

	var ids: Dictionary = {}
	var kinds: Dictionary = {}
	var alive: int = 0
	var longest: float = 0.0
	var collisions: PackedStringArray = []
	var junctions_used: Dictionary = {}
	var buried: PackedStringArray = []
	var looked: int = 0
	var wrong: PackedStringArray = []
	for step: int in STEPS:
		traffic.step(0.1)
		var list: Array[TrafficVehicle] = traffic.vehicles
		alive += list.size()
		for i: int in list.size():
			var v: TrafficVehicle = list[i]
			ids[v.id] = true
			kinds[v.kind.id] = true
			# Waiting at the roadside for passengers is not being stuck.
			if v.stopping <= 0.0:
				longest = maxf(longest, v.standing)
			if traffic.net.lanes[v.route[0]].node >= 0:
				junctions_used[v.route[0]] = true
			if step % 3 != 0:
				continue
			for j: int in i:
				if TrafficRig.collide(v, list[j]) and collisions.size() < 8:
					collisions.append("%.1f s: %s and %s at %s, lanes %d %d" % [step * 0.1, v.kind.id,
							list[j].kind.id, v.position.round(), v.route[0], list[j].route[0]])
			if absf(v.position.y - map.height_at(v.position)) > 0.7 and buried.size() < 8:
				buried.append("%s %.1f m from the ground at %s" % [v.kind.id,
						v.position.y - map.height_at(v.position), v.position.round()])
			var here := Vector2(v.position.x, v.position.z)
			if step % 30 != 0 or v.lateral != 0.0 or traffic.net.lanes[v.route[0]].node >= 0 \
					or Array(junctions).any(func(j: Vector3) -> bool: return Vector2(j.x, j.z).distance_to(here) < 30.0):
				continue
			# Left of the nearest road's middle, looking the way of travel.
			var near: float = INF
			var right_of: float = 0.0
			var home := Vector2i((here / 40.0).floor())
			for x: int in range(-2, 3):
				for z: int in range(-2, 3):
					for segment: Array in cells.get(home + Vector2i(x, z), []):
						var on: Vector2 = Geometry2D.get_closest_point_to_segment(here, segment[0], segment[1])
						if on.distance_to(here) >= near:
							continue
						near = on.distance_to(here)
						var along: Vector2 = (segment[1] - segment[0]).normalized()
						if along.dot(Vector2(v.forward().x, v.forward().z)) < 0.0:
							along = -along
						right_of = (here - on).dot(Vector2(-along.y, along.x))
			looked += 1
			if (right_of > -0.3 or near > 4.0) and wrong.size() < 8:
				wrong.append("%s %.1f m right of the middle at %s" % [v.kind.id, right_of, v.position.round()])
	case.check(float(alive) / STEPS > 9.0 and ids.size() > 50,
			"too quiet to tell: %.1f alive, %d in all" % [float(alive) / STEPS, ids.size()])
	case.check(kinds.size() >= 8, "only %s drove" % [kinds.keys()])
	case.check(junctions_used.size() >= 4, "only %d ways through junctions were driven" % junctions_used.size())
	case.check(collisions.is_empty(), "vehicles in one another: %s" % [collisions])
	# Under the 45 s at which a stuck vehicle would be taken away unseen.
	case.check(longest < 42.0, "somebody stood %.0f s" % longest)
	case.check(buried.is_empty(), "off the ground: %s" % [buried])
	case.check(looked > 200 and wrong.is_empty(), "%d looks, off their side: %s" % [looked, wrong])
	print("     %s: %.1f vehicles on average, %d in all, longest stand %.0f s" % [where,
			float(alive) / STEPS, ids.size(), longest])
	bike.free()
	traffic.free()
	map.get_parent().remove_child(map) # waits for its threads, or it is locked
	map.free()
