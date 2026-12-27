extends TestCase
## The boda boda models themselves: their size, that wheels, hands and feet are where they should be,
## that lamps can be lit, that nothing is made while riding and that the built files match their
## sources.

const HOLD: float = 0.03 ## m at most between a hand and what it holds


## The vertices of one part, optionally only those within `reach` of a place.
func _points(part: String, near: Vector3 = Vector3.ZERO, reach: float = INF) -> PackedVector3Array:
	var found := PackedVector3Array()
	for surface: Array in BodaMeshes.parts().get(part, []):
		for p: Vector3 in surface[1][Mesh.ARRAY_VERTEX] as PackedVector3Array:
			if reach == INF or p.distance_to(near) < reach:
				found.append(p)
	return found


func _gap(one: PackedVector3Array, other: PackedVector3Array) -> float:
	var best: float = INF
	for a: Vector3 in one:
		for b: Vector3 in other:
			best = minf(best, a.distance_squared_to(b))
	return sqrt(best)


func _vector(list: Array) -> Vector3:
	return Vector3(list[0], list[1], list[2])


func test_every_variant_has_all_its_parts_and_both_bikes_and_more_than_ten_looks() -> void:
	check(BodaMeshes.VARIANTS >= 10 and BodaMeshes.LOOKS.size() == BodaMeshes.VARIANTS, "too few variants")
	var bikes: Dictionary = {}
	for variant: int in BodaMeshes.VARIANTS:
		bikes[BodaMeshes.LOOKS[variant]["bike"]] = true
		for state: int in BodaMeshes.State.size():
			for lod: int in 3:
				for entry: Array in BodaMeshes.recipe(variant, state as BodaMeshes.State, lod):
					# A phone or muffs are not drawn far off, nor anything the recipe leaves out there.
					check(BodaMeshes.parts().has(entry[0]), "variant %d state %d lacks %s" % [variant, state, entry[0]])
	check(bikes.has("a") and bikes.has("b"), "both motorcycles ride: %s" % [bikes.keys()])


func test_the_motorcycles_have_the_size_of_their_class() -> void:
	# Published figures for the two commuter classes: wheelbase, length, seat height.
	var real: Dictionary = {"a": [1.285, 2.016, 0.80], "b": [1.29, 2.03, 0.81]}
	for kind: String in real:
		var axles: Array = BodaMeshes.info()["axles"][kind]
		var wheelbase: float = _vector(axles[1]).z - _vector(axles[0]).z
		check_near(wheelbase, real[kind][0], real[kind][0] * 0.02, "%s wheelbase" % kind)
		var front: float = INF
		var back: float = -INF
		var wide: float = 0.0
		var all: PackedVector3Array = _points("bike_%s_0" % kind)
		for n: int in 2:
			for p: Vector3 in _points("%s_%s_0" % [["wheelf", "wheelr"][n], kind]):
				all.append(p + _vector(axles[n]))
		for p: Vector3 in all:
			front = minf(front, p.z)
			back = maxf(back, p.z)
			wide = maxf(wide, absf(p.x))
		check_near(back - front, real[kind][1], real[kind][1] * 0.02, "%s length" % kind)
		check(wide * 2.0 <= VehicleKinds.of(&"boda").width + 0.01, "%s is %.2f m wide" % [kind, wide * 2.0])
		var seat: float = -INF
		for p: Vector3 in _points("seat_%s_0" % kind):
			if absf(p.z - 0.085) < 0.06 and absf(p.x) < 0.04:
				seat = maxf(seat, p.y)
		check_near(seat, real[kind][2], real[kind][2] * 0.02, "%s seat height" % kind)


func test_wheels_rest_on_the_ground_and_nothing_is_longer_than_its_class() -> void:
	var size: VehicleKinds.Kind = VehicleKinds.of(&"boda")
	for variant: int in BodaMeshes.VARIANTS:
		var look: Dictionary = BodaMeshes.look(variant, BodaMeshes.State.RIDING)
		for n: int in 2:
			var tyre: AABB = (look[["Wheel_F", "Wheel_R"][n]] as Mesh).get_aabb()
			var low: float = (look["wheels"][n] as Vector3).y + tyre.position.y
			check_near(low, 0.0, 0.004, "variant %d wheel %d off the ground" % [variant, n])
		for state: BodaMeshes.State in [BodaMeshes.State.RIDING, BodaMeshes.State.EMPTY]:
			var box: AABB = (BodaMeshes.look(variant, state)["Body"] as Mesh).get_aabb()
			check(box.size.z <= size.length + 0.05, "variant %d is %.2f m long" % [variant, box.size.z])
			# Loads, muffs and canopies may stick out a little past the handlebars.
			check(box.size.x <= size.width + 0.05, "variant %d is %.2f m wide" % [variant, box.size.x])
			var canopy: bool = "canopy" in BodaMeshes.LOOKS[variant]["extras"]
			check(box.end.y <= (2.1 if canopy else size.height + 0.03), "variant %d is %.2f m tall" % [variant, box.end.y])


func test_hands_hold_and_feet_stand() -> void:
	var anchors: Dictionary = BodaMeshes.info()["anchors"]
	for variant: int in BodaMeshes.VARIANTS:
		var who: Dictionary = BodaMeshes.LOOKS[variant]
		var kind: String = who["bike"]
		var seat: String = "%s_%s_0" % ["seat" if (who["cover"] as Array).is_empty() else "cover", kind]
		var driver: String = "d%d" % who["driver"][0]
		for pose: String in ["ride", "wait"]:
			var rider: String = "%s_%s_0" % [driver, pose]
			var held: Dictionary = anchors["%s_%s" % [driver, pose]]
			for hand: Array in held["hands"]:
				var at: Vector3 = _vector(hand)
				# the grips turn with the handlebars, which are a part of their own
				var bars: PackedVector3Array = _points("bike_%s_0" % kind, at, 0.07)
				bars.append_array(_points("front_%s_0" % kind, at, 0.07))
				var gap: float = _gap(_points(rider, at, 0.07), bars)
				check(gap <= HOLD, "%s %s: hand %.3f m off the grip" % [kind, rider, gap])
			for foot: Array in held["feet"]:
				var at: Vector3 = _vector(foot)
				var sole: float = INF
				for p: Vector3 in _points(rider):
					if Vector2(p.x - at.x, p.z - at.z).length() < 0.09 and absf(p.y - at.y) < 0.2:
						sole = minf(sole, p.y)
				check_near(sole, at.y, 0.035, "%s: foot not on the %s" % [rider, "ground" if pose == "wait" else "peg"])
			var under: PackedVector3Array = _points(rider, Vector3(0.0, 0.8, 0.09), 0.16)
			var sat_on: PackedVector3Array = _points(seat, Vector3(0.0, 0.8, 0.09), 0.16)
			var bottom: float = _gap(under, sat_on)
			check(bottom <= HOLD, "%s: %.3f m between driver and seat" % [rider, bottom])
		if (who["passenger"] as Array).is_empty():
			continue
		var pillion: String = "p%d_pillion_0" % who["passenger"][0]
		for hand: Array in anchors["p%d_pillion" % who["passenger"][0]]["hands"]:
			var at: Vector3 = _vector(hand)
			var target: PackedVector3Array = _points("%s_ride_0" % driver, at, 0.09)
			target.append_array(_points("bike_%s_0" % kind, at, 0.09))
			target.append_array(_points("front_%s_0" % kind, at, 0.09))
			var gap: float = _gap(_points(pillion, at, 0.09), target)
			check(gap <= HOLD, "variant %d: passenger's hand holds nothing, %.3f m" % [variant, gap])


func test_lamps_are_where_they_belong_and_answer_to_the_lamps_parameter() -> void:
	for variant: int in BodaMeshes.VARIANTS:
		var look: Dictionary = BodaMeshes.look(variant, BodaMeshes.State.RIDING)
		for level: String in ["Body", "Mid", "Far"]:
			var mesh: ArrayMesh = look[level]
			var sums: Dictionary = {}
			for i: int in mesh.get_surface_count():
				var arrays: Array = mesh.surface_get_arrays(i)
				var codes: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
				var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				for k: int in codes.size():
					var lamp: int = roundi(codes[k].y)
					if lamp > 0:
						var entry: Array = sums.get(lamp, [Vector3.ZERO, 0])
						sums[lamp] = [entry[0] + points[k], entry[1] + 1]
			check(sums.size() == 4, "variant %d %s has lamps %s" % [variant, level, sums.keys()])
			if sums.size() != 4:
				continue
			var at: Dictionary = {}
			for lamp: int in sums:
				at[lamp] = (sums[lamp][0] as Vector3) / float(sums[lamp][1])
			check(at[1].z < -0.4 and at[2].z > 0.85, "%s: head %s, tail %s" % [level, at[1], at[2]])
			check(at[3].x < -0.1 and at[4].x > 0.1, "%s: left %s, right %s" % [level, at[3], at[4]])
		var material := (look["Body"] as ArrayMesh).surface_get_material(0) as ShaderMaterial
		check("instance uniform vec4 lamps" in material.shader.code, "the lamps cannot be lit")


func test_looks_are_only_put_together_never_made_while_riding() -> void:
	for variant: int in BodaMeshes.VARIANTS:
		for state: int in BodaMeshes.State.size():
			var look: Dictionary = BodaMeshes.look(variant, state as BodaMeshes.State)
			var levels: Array[String] = ["Body", "Mid", "Far"]
			for lod: int in 3:
				var expected: int = 0
				for entry: Array in BodaMeshes.recipe(variant, state as BodaMeshes.State, lod):
					expected += _points(entry[0]).size()
				var mesh: ArrayMesh = look[levels[lod]]
				var have: int = 0
				for i: int in mesh.get_surface_count():
					have += mesh.surface_get_array_len(i)
				check(have == expected, "variant %d state %d %s: %d corners from parts of %d" % [variant, state, levels[lod], have, expected])
	# Once warm, asking again costs nothing: the same mesh is handed out.
	check(BodaMeshes.look(3, BodaMeshes.State.RIDING)["Body"] == BodaMeshes.look(3, BodaMeshes.State.RIDING)["Body"], "made twice")


func test_the_built_files_match_their_sources() -> void:
	var info: Dictionary = BodaMeshes.info()
	for path: String in info["sources"]:
		var full: String = "res://" + path
		var sum: String = FileAccess.get_file_as_string(full).replace("\r\n", "\n").md5_text() if path.ends_with(".py") \
				else FileAccess.get_md5(full)
		check(sum == info["sources"][path], "%s changed since the models were built: run assets/boda/source/build.py" % path)
	for file: String in info["outputs"]:
		check(FileAccess.get_md5(BodaMeshes.DIR.path_join(file)) == info["outputs"][file], "%s is not what was built" % file)


## The lowest point of a mesh under one of the hubs, where only the tyre is.
func _tyre_bottom(mesh: Mesh, hub: Vector3) -> float:
	var low: float = INF
	for i: int in mesh.get_surface_count():
		for p: Vector3 in mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX] as PackedVector3Array:
			if absf(p.z - hub.z) < 0.03 and absf(p.x) < 0.06:
				low = minf(low, p.y)
	return low


func test_tyres_stand_boots_and_stand_meet_the_ground_and_nothing_goes_under_it() -> void:
	for variant: int in BodaMeshes.VARIANTS:
		for state: BodaMeshes.State in [BodaMeshes.State.RIDING, BodaMeshes.State.WAITING, BodaMeshes.State.EMPTY]:
			var look: Dictionary = BodaMeshes.look(variant, state)
			var what: String = "variant %d state %d" % [variant, state]
			for n: int in 2:
				var hub: Vector3 = look["wheels"][n]
				var wheel: AABB = (look[["Wheel_F", "Wheel_R"][n]] as Mesh).get_aabb()
				check_near(hub.y + wheel.position.y, 0.0, 0.006, "%s: tyre %d close up" % [what, n])
				var centre: Vector3 = wheel.get_center()
				check(Vector2(centre.y, centre.z).length() < 0.003, "%s: wheel %d does not turn about its hub" % [what, n])
				for level: String in ["Mid", "Far"]:
					check_near(_tyre_bottom(look[level], hub), 0.0, 0.006, "%s %s: tyre %d" % [what, level, n])
			for level: String in ["Body", "Mid", "Far"]:
				var low: float = (look[level] as Mesh).get_aabb().position.y
				check(low >= -0.006, "%s %s reaches %.3f m under the ground" % [what, level, low])
	for lod: int in 2:
		# It is drawn for the bike leaning on it.
		var stand: float = INF
		for p: Vector3 in _points("stand_%d" % lod):
			stand = minf(stand, (Basis(Vector3.BACK, BodaMeshes.STAND_LEAN) * p).y)
		check_near(stand, 0.0, 0.01, "the side stand's foot at level %d" % lod)
		for variant: int in BodaMeshes.VARIANTS:
			var rider: String = "d%d_wait_%d" % [BodaMeshes.LOOKS[variant]["driver"][0], lod]
			var sole: float = INF
			for p: Vector3 in _points(rider):
				sole = minf(sole, p.y)
			check_near(sole, 0.0, 0.01, "%s: boots" % rider)


func test_a_bike_left_standing_leans_on_its_stand_with_its_wheel_turned_and_on_the_ground() -> void:
	for variant: int in BodaMeshes.VARIANTS:
		for id: int in [1, 2, 5]:
			var v := TrafficVehicle.new()
			v.kind = VehicleKinds.of(&"boda")
			v.colour = variant
			v.stage = 2
			v.id = id
			var view := VehicleView.new()
			view.build(v)
			var lean: Node3D = view.get_node(^"Lean")
			var degrees: float = rad_to_deg(lean.rotation.z)
			check(degrees > 8.0 and degrees < 11.0, "variant %d leans %.1f degrees" % [variant, degrees])
			var front: Node3D = lean.get_node(^"Wheel_F")
			var ahead: Vector3 = front.transform.basis * Vector3.FORWARD
			check(ahead.x < -0.15, "variant %d: the front wheel is not turned to the left" % variant)
			for label: String in ["Wheel_F", "Wheel_R"]:
				var wheel: MeshInstance3D = lean.get_node(label)
				var to_bike: Transform3D = lean.transform * wheel.transform
				var low: float = INF
				for i: int in wheel.mesh.get_surface_count():
					for p: Vector3 in wheel.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX] as PackedVector3Array:
						low = minf(low, (to_bike * p).y)
				check_near(low, 0.0, 0.006, "variant %d, leaning: %s" % [variant, label])
			var body: MeshInstance3D = lean.get_node(^"Body")
			var lowest: float = INF
			for i: int in body.mesh.get_surface_count():
				for p: Vector3 in body.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX] as PackedVector3Array:
					lowest = minf(lowest, (lean.transform * p).y)
			check_near(lowest, 0.0, 0.01, "variant %d, leaning: the stand's foot" % variant)
			view.free()


## The surfaces of one mesh share its values by number, not by name: the lamps must not be read as something else.
func test_no_two_values_of_a_mesh_share_a_number() -> void:
	var find := RegEx.create_from_string("instance uniform \\w+ (\\w+)\\s*(?::[^=;]*instance_index\\((\\d+)\\))?")
	for part: String in ["Body", "Mid", "Far"]:
		var mesh: Mesh = BodaMeshes.look(0, BodaMeshes.State.RIDING)[part]
		var names: Dictionary = {}
		for i: int in mesh.get_surface_count():
			var next: int = 0
			for found: RegExMatch in find.search_all((mesh.surface_get_material(i) as ShaderMaterial).shader.code):
				var number: int = int(found.get_string(2)) if found.get_string(2) != "" else next
				next = number + 1
				check(names.get(number, found.get_string(1)) == found.get_string(1),
						"%s: %s and %s are both number %d" % [part, names.get(number, ""), found.get_string(1), number])
				names[number] = found.get_string(1)
