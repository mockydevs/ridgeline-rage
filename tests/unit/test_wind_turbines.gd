extends TestCase


func test_the_towers_stand_on_the_ground_and_face_the_wind() -> void:
	var region := Node3D.new()
	var ground: Callable = func(at: Vector3) -> float: return at.x * 0.1
	check(WindTurbines.put_on(region, {}, ground) == null and region.get_child_count() == 0, "none where none are told")
	var farm: WindTurbines = WindTurbines.put_on(region, {"facing": 90, "at": [[100, 20], [300, 20]]}, ground)
	check(farm != null and farm.get_node(^"Towers").get_child_count() == 2, "two towers one can ride into")
	var first: Transform3D = WindTurbines.place([100, 20], 90.0, ground)
	check(first.origin.distance_to(Vector3(100.0, 9.4, 20.0)) < 0.01, "its foot in the ground, %s" % first.origin)
	check((first.basis * Vector3.FORWARD).distance_to(Vector3.RIGHT) < 0.01, "to the east")
	region.free()


func test_the_machine_has_its_real_size() -> void:
	var tower: AABB = WindTurbines.tower_mesh().get_aabb()
	check(tower.end.y > WindTurbines.HUB and tower.end.y < WindTurbines.HUB + 3.0, "%.1f m high" % tower.end.y)
	var rotor: ArrayMesh = WindTurbines.rotor_mesh()
	check(absf(rotor.get_aabb().end.y - WindTurbines.BLADE) < 0.5, "blades of 26 m, %s" % rotor.get_aabb())
	var drawn: int = rotor.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size()
	check(drawn > 3 * 5 * 24, "blades and nose are drawn, %d corners" % drawn)
