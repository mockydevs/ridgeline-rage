extends TestCase

const Wheels = preload("res://car/close_wheel.gd")


func test_fleet_wheels() -> void:
	var count := 0
	for id in VehicleKinds.TABLE:
		var path := VehicleKinds.DIR.path_join("%s.glb" % id)
		if not ResourceLoader.exists(path):
			continue
		var model := (load(path) as PackedScene).instantiate()
		for wheel: MeshInstance3D in model.find_children("Wheel_*", "MeshInstance3D", true, false):
			var rest := wheel.transform
			Wheels.fit(wheel, id, false, true)
			var detail := wheel.get_node("AlloyAndTyre") as MeshInstance3D
			check(detail.visibility_range_end == wheel.visibility_range_begin, "continuous LOD " + String(id))
			check_near(detail.get_aabb().size.y * detail.scale.y, rest.origin.y*2, .003, "rolling radius " + String(id))
			check(wheel.transform == rest, "physics transform preserved")
			count += 1
		model.free()
	print("Wheel positions checked ", count)
	check(count > 80, "road fleet covered")
	check(Wheels._cache.size() == 5, "five shared meshes")


func test_caliper_follows_steering_only() -> void:
	for id in CarSpec.IDS:
		var rig := CarRig.new(tree,id)
		var view := CarView.new()
		rig.car.add_child(view)
		view.build(rig.car)
		view.refresh()
		check(view.calipers.size() == 4, "brakes at all corners")
		var rest := view.calipers[1].basis
		rig.car.wheels[1].spin_angle = 1.2
		view.refresh()
		check(view.calipers[1].basis.is_equal_approx(rest), "caliper does not spin")
		rig.car.wheel_angles[1] = .25
		view.refresh()
		check(not view.calipers[1].basis.is_equal_approx(rest), "caliper follows steering")
		check(view.calipers[1].position == view.wheels[1].position, "caliper follows hub")
		rig.close()
