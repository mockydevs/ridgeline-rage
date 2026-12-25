extends TestCase
## Who sits in the traffic: everyone on a seat of their vehicle, nobody twice, every head indoors.

const SWAY: float = 0.07 ## m, the furthest the shader carries a head


func _driven() -> Array[StringName]:
	var found: Array[StringName] = []
	for id: StringName in VehicleKinds.TABLE:
		var group: StringName = VehicleKinds.of(id).group
		if group != &"boda" and group != &"trailer":
			found.append(id)
	return found


func test_every_kind_is_filled_from_its_seats() -> void:
	for id: StringName in _driven():
		var kind: VehicleKinds.Kind = VehicleKinds.of(id)
		var seats: Array = TrafficPeople.seats(id)
		var drivers: int = seats.filter(func(s: Array) -> bool: return s[3] in ["wheel", "bars"]).size()
		check(drivers == 1, "%s has %d driver's seats" % [id, drivers])
		for variant: int in TrafficPeople.VARIANTS:
			var aboard: Array = TrafficPeople.aboard(kind, variant)
			check(aboard.size() >= 1 and aboard.size() <= mini(seats.size(), TrafficPeople.MOST),
					"%s carries %d on %d seats" % [id, aboard.size(), seats.size()])
			var taken: Dictionary = {}
			var driving: int = 0
			for entry: Array in aboard:
				var at: Vector3 = (entry[1] as Transform3D).origin
				var seat: int = -1
				for i: int in seats.size():
					if absf(at.x - seats[i][0]) < 0.01 and absf(at.z - seats[i][2]) < 0.01:
						seat = i
				check(seat >= 0, "%s: %s sits on no seat" % [id, entry[0]])
				check(not taken.has(seat), "%s: two on seat %d" % [id, seat])
				taken[seat] = true
				if String(entry[0]).begins_with("wheel_") or String(entry[0]).begins_with("bars_"):
					driving += 1
			check(driving == 1, "%s has %d drivers" % [id, driving])


func test_nobody_is_doubled_and_no_head_is_outside() -> void:
	for id: StringName in _driven():
		var v := TrafficVehicle.new()
		v.kind = VehicleKinds.of(id)
		var view := VehicleView.new()
		view.build(v)
		for round_: int in 2:
			var near: Array[Node] = view.find_children("People_0", "MeshInstance3D", true, false)
			check(near.size() == 1, "%s has %d sets of people" % [id, near.size()])
			for label: String in ["Body_Driver", "Body_Passengers"]:
				var old := view.find_child(label, true, false) as MeshInstance3D
				check(old == null or not old.visible, "%s still shows %s" % [id, label])
			v.id += 1
			view.reuse(v)
		var body := view.find_child("Body", true, false) as MeshInstance3D
		var box: AABB = body.transform * body.mesh.get_aabb()
		for variant: int in TrafficPeople.VARIANTS:
			var arrays: Array = TrafficPeople.mesh(v.kind, variant, 0).surface_get_arrays(0)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var rise: PackedByteArray = arrays[Mesh.ARRAY_CUSTOM0]
			var out: int = 0
			for i: int in points.size():
				if maxi(rise[i * 4], rise[i * 4 + 1]) < 230:
					continue # not the head
				for push: Vector3 in [Vector3(SWAY, 0, 0), Vector3(-SWAY, 0, 0), Vector3(0, 0, -SWAY)]:
					if not box.has_point(points[i] + push):
						out += 1
						break
			check(out == 0, "%s, filling %d: %d points of heads outside the body" % [id, variant, out])
		view.free()


func test_a_ride_does_not_wait_for_them() -> void:
	var was: bool = TrafficPeople.apart
	TrafficPeople.apart = true
	TrafficPeople.settle()
	TrafficPeople._meshes.clear()
	var v := TrafficVehicle.new()
	v.kind = VehicleKinds.of(&"coach_new")
	var view := VehicleView.new()
	view.build(v)
	check(view.find_children("People_0", "MeshInstance3D", true, false).is_empty(), "joined while the ride waited")
	for i: int in 2000:
		view.show_vehicle(v, 30.0, Vector3.ZERO, 0.016)
		if not view.find_children("People_0", "MeshInstance3D", true, false).is_empty():
			break
		OS.delay_msec(1)
		RenderingServer.force_sync()
	var near: Array[Node] = view.find_children("People_0", "MeshInstance3D", true, false)
	check(near.size() == 1 and (near[0] as MeshInstance3D).mesh != null, "they never came aboard")
	TrafficPeople.settle()
	TrafficPeople.apart = was
	view.free()
