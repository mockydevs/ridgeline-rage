extends TestCase
## A bike on the road pushed right through its travel: the tyres stay where the springs have them,
## and neither runs into the bike above it.


func test_tyres_clear_the_bike_on_a_hard_landing() -> void:
	for id: StringName in [&"tumaini_150", &"ndama_125", &"savanna_450"]:
		var model: BikeModel = BikeCatalog.bike(id)
		var bike := Bike.new()
		bike.setup(model.spec)
		bike.freeze = true
		tree.root.add_child(bike)
		var visual := BikeVisual.new()
		bike.add_child(visual)
		visual.build(model.spec, model.look)
		visual.pose(0.0, model.spec.front_travel, model.spec.rear_travel, 0.0, 0.0)
		var chassis: MeshInstance3D = visual.part_node(&"chassis")
		for front: bool in [true, false]:
			var wheel: MeshInstance3D = visual.part_node(&"front_wheel" if front else &"rear_wheel")
			var axle: Vector3 = visual.global_transform.affine_inverse() * wheel.global_position
			var radius: float = model.spec.front_radius if front else model.spec.rear_radius
			var travel: float = model.spec.front_travel if front else model.spec.rear_travel
			# In the space the bike's own physics works in, the axle is up by all of the compression.
			check_near((visual.transform * axle).y, radius + travel, 0.01, "%s %s axle" % [id, front])
			var half: float = (model.look.front_tyre_width if front else model.look.rear_tyre_width) * 0.5
			var inside: float = 0.0
			for surface: int in chassis.mesh.get_surface_count():
				var points: PackedVector3Array = chassis.transform * (chassis.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX] as PackedVector3Array)
				for p: Vector3 in points:
					if absf(p.x) < half:
						inside = maxf(inside, radius - Vector2(p.y - axle.y, p.z - axle.z).length())
			check(inside < 0.004, "%s: the %s tyre is %.0f mm into the bike" % [id, "front" if front else "rear", inside * 1000.0])
		bike.queue_free()
	await tree.physics_frame
