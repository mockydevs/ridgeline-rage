extends TestCase
## Work that must happen behind the loading screen, because it stalls a frame when done while
## riding.


func test_a_rival_has_every_detail_of_its_bike_before_the_start() -> void:
	var park := TestPark.new()
	tree.root.add_child(park)
	var curve := Curve3D.new()
	curve.add_point(Vector3(0.0, 0.0, 0.0))
	curve.add_point(Vector3(0.0, 0.0, -40.0))
	var rival := Rival.new()
	tree.root.add_child(rival)
	rival.setup(BikeBuild.stock(&"savanna_450"), RacingLine.new(curve, park, true), 0.5, 5, true, 2.0)
	var visual: BikeVisual = rival.get(&"_visual")
	for level: int in 3:
		check(visual.has_detail(level), "detail %d would be built mid-ride" % level)
	var near: Mesh = (visual.find_child("Chassis", true, false) as MeshInstance3D).mesh
	rival.set_detail(3)
	check((visual.find_child("Chassis", true, false) as MeshInstance3D).mesh != near, "far off, nothing changed")
	rival.free()
	park.free()


func test_a_vehicle_that_comes_while_riding_uses_a_view_already_made() -> void:
	var traffic := Traffic.new()
	var road: Array = [{"kind": &"trunk", "points": [[0.0, 0.0], [0.0, -900.0]]}]
	tree.root.add_child(traffic)
	traffic.setup(road, func(_p: Vector3) -> float: return 0.0)
	traffic.set_physics_process(false)
	traffic._make_spares()
	var views: Node = traffic.get_node(^"Views")
	var ready: int = views.get_child_count()
	check(ready > 0, "nothing was made ahead")
	for id: StringName in VehicleKinds.TABLE:
		var engine: StringName = VehicleKinds.of(id).engine
		check(engine == &"" or TrafficAudio._streams.has(engine), "the sound of %s would be worked out while riding" % id)
	for sound: StringName in [&"tyre", &"horn"]:
		check(TrafficAudio._streams.has(sound), "%s would be worked out while riding" % sound)
	for id: StringName in VehicleKinds.mix(&"trunk"):
		var v: TrafficVehicle = traffic.spawn(id, 0, 100.0, 10.0)
		var view: VehicleView = v.view
		check(view.visible, "%s came unseen" % id)
		check(view.position.is_equal_approx(v.position), "%s is drawn elsewhere" % id)
		traffic.remove(v)
		check(not view.visible, "%s stayed after leaving" % id)
	check(views.get_child_count() == ready, "%d views made while riding" % (views.get_child_count() - ready))
	traffic.free()


func test_a_view_used_again_looks_like_a_new_one() -> void:
	var v := TrafficVehicle.new()
	v.kind = VehicleKinds.of(&"saloon")
	v.colour = 1
	var used := VehicleView.new()
	var fresh := VehicleView.new()
	tree.root.add_child(used)
	tree.root.add_child(fresh)
	used.build(v)
	v.braking = true
	v.speed = 12.0
	v.odometer = 33.0
	used.show_vehicle(v, 5.0, Vector3.ZERO, 0.5)
	v.braking = false
	v.speed = 0.0
	v.odometer = 0.0
	v.colour = 3
	used.reuse(v)
	fresh.build(v)
	var a: Array[Node] = used.find_children("*", "Node3D", true, false)
	var b: Array[Node] = fresh.find_children("*", "Node3D", true, false)
	check(a.size() == b.size() and a.size() > 4, "%d parts against %d" % [a.size(), b.size()])
	for i: int in mini(a.size(), b.size()):
		check((a[i] as Node3D).transform.is_equal_approx((b[i] as Node3D).transform), "%s is not as new" % a[i].name)
		var mesh := a[i] as MeshInstance3D
		if mesh != null:
			for s: int in mesh.mesh.get_surface_count():
				check(mesh.get_surface_override_material(s) == (b[i] as MeshInstance3D).get_surface_override_material(s),
						"%s surface %d is painted otherwise" % [a[i].name, s])
	used.free()
	fresh.free()
