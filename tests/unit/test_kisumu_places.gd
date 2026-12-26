extends TestCase
## K9 Kisumu story places: Njoroge's mechanic yard and Ziwa Moto's daytime front.


func _make_kisumu() -> LakeSession:
	var l := (load("res://scenes/lake.tscn") as PackedScene).instantiate() as LakeSession
	l.sampling = false
	l.place = &"kisumu"
	tree.root.add_child(l)
	return l


func test_places_grounding_clearance_and_draw_calls() -> void:
	var l: LakeSession = _make_kisumu()
	await physics_steps(4)
	var places: KisumuPlaces = l.map.get_node_or_null(^"KisumuPlaces") as KisumuPlaces
	check(places != null, "KisumuPlaces mounted on kisumu")
	if places == null:
		l.free()
		return

	# 1. Grounding: yard slab and club door lie on/in terrain.
	var yard_at: Vector3 = places.yard_root.global_position
	var yard_ground: float = l.map.height_at(yard_at)
	check_near(yard_at.y, yard_ground, 0.05, "mechanic yard sits on ground")

	# 2. Clock tower clearance (>= 12 m from both monument and story point).
	for label_pos: Array in [["story", KisumuPlaces.CLOCK_TOWER_STORY], ["monument", KisumuPlaces.CLOCK_TOWER_MONUMENT]]:
		var tower: Vector2 = label_pos[1]
		var origin_dist: float = Vector2(yard_at.x, yard_at.z).distance_to(tower)
		check(origin_dist >= KisumuPlaces.CLOCK_TOWER_CLEAR, "yard origin %.1f m from clock tower %s" % [origin_dist, label_pos[0]])
		for box: AABB in places.solid_boxes:
			if box.get_center().distance_to(yard_at) > 25.0:
				continue
			var bc := Vector2(box.get_center().x, box.get_center().z)
			var d: float = bc.distance_to(tower) - Vector2(box.size.x, box.size.z).length() * 0.5
			check(d >= KisumuPlaces.CLOCK_TOWER_CLEAR, "yard prop %.1f m from clock tower %s" % [d, label_pos[0]])

	# 3. Clear 6 x 5 m apron in front of mechanic yard (zero solid boxes inside YARD_APRON).
	var inv_yard: Transform3D = places.yard_root.global_transform.affine_inverse()
	var blocked_apron: int = 0
	for box: AABB in places.solid_boxes:
		var local_c: Vector3 = inv_yard * box.get_center()
		if absf(local_c.x) < 12.0 and absf(local_c.z) < 12.0:
			var r := Rect2(local_c.x - box.size.x * 0.5, local_c.z - box.size.z * 0.5, box.size.x, box.size.z)
			if r.intersects(KisumuPlaces.YARD_APRON):
				blocked_apron += 1
	check(blocked_apron == 0, "6x5 m mechanic yard apron completely free (%d blocked)" % blocked_apron)

	# 4. Mechanic yard draw calls <= 14 (MeshInstance3D meshes + Label3Ds), all non-empty.
	var yard_draws: int = 0
	for child: Node in places.yard_root.get_children():
		if child is MeshInstance3D:
			yard_draws += 1
			var mi: MeshInstance3D = child as MeshInstance3D
			check(mi.mesh != null and mi.mesh.get_surface_count() > 0, "yard mesh %s has surfaces" % mi.name)
		elif child is Label3D:
			yard_draws += 1
	print("  mechanic_yard draws=%d, cleared_plants=%d" % [yard_draws, places.cleared_plants])
	check(yard_draws <= 14, "mechanic yard uses %d draw nodes (<= 14)" % yard_draws)

	# 5. Club daytime front: clear doorway walkway and no bushes within 6 m of door.
	var inv_club: Transform3D = places.club_front_root.global_transform.affine_inverse()
	var walkway := Rect2(-2.0, 11.0, 4.0, 9.0)
	var blocked_door: int = 0
	for box: AABB in places.solid_boxes:
		var local_c: Vector3 = inv_club * box.get_center()
		if absf(local_c.x) < 12.0 and local_c.z > 8.0 and local_c.z < 24.0:
			var r := Rect2(local_c.x - box.size.x * 0.5, local_c.z - box.size.z * 0.5, box.size.x, box.size.z)
			if r.intersects(walkway):
				blocked_door += 1
	check(blocked_door == 0, "club front walkway completely free (%d blocked)" % blocked_door)

	var yards: TownYards = l.map.get_node_or_null(^"Yards") as TownYards
	var door_w: Vector3 = KisumuPlaces.club_door_world()
	var bad_bushes: int = 0
	if yards != null and yards.plants != null:
		for kind: StringName in [&"bush_croton", &"bush_searsia"]:
			for xf: Transform3D in yards.plants.instances(kind):
				if Vector2(xf.origin.x - door_w.x, xf.origin.z - door_w.z).length() < KisumuPlaces.CLUB_DOOR_CLEAR:
					bad_bushes += 1
	check(bad_bushes == 0, "no bushes within 6 m of club door (%d found)" % bad_bushes)
	var lots: TownLots = yards.get_node_or_null(^"Lots") as TownLots if yards != null else null
	var bad_plots: int = 0
	if lots != null:
		for plot: Dictionary in lots.plots:
			if TownLots._plot_distance(plot, KisumuPlaces.YARD_AT) < 11.0:
				bad_plots += 1
	check(bad_plots == 0, "no TownLots crop/kiosk plot overlapping mechanic_yard (%d found)" % bad_plots)
	var grass: TownGrass = l.map.get_node_or_null(^"Grass") as TownGrass
	var slab_tufts: int = 0
	if grass != null:
		var cell_mid := Vector2i(floori(yard_at.x / TownGrass.CELL), floori(yard_at.z / TownGrass.CELL))
		for dx: int in range(-1, 2):
			for dz: int in range(-1, 2):
				for bucket: Array in grass.tufts_of(cell_mid + Vector2i(dx, dz)):
					for xf: Transform3D in bucket:
						var lp: Vector3 = inv_yard * xf.origin
						if KisumuPlaces.YARD_GRASS_EXCLUSION.has_point(Vector2(lp.x, lp.z)):
							slab_tufts += 1
	check(slab_tufts == 0, "no grass tufts inside mechanic yard slab + 0.3 m (%d found)" % slab_tufts)

	# 6. Non-overlapping solid boxes with each other in the club approach.
	l.free()


func test_not_built_outside_kisumu() -> void:
	var l := (load("res://scenes/lake.tscn") as PackedScene).instantiate() as LakeSession
	l.sampling = false
	l.place = &"mbita"
	tree.root.add_child(l)
	await physics_steps(2)
	check(l.map.get_node_or_null(^"KisumuPlaces") == null, "KisumuPlaces absent on mbita")
	l.free()


func test_nothing_solid_stands_in_the_road() -> void:
	var l: LakeSession = _make_kisumu()
	await physics_steps(4)
	var places: Node = l.map.get_node_or_null(^"KisumuPlaces")
	check(places != null, "places in Kisumu")
	var shapes: Array[Node] = places.find_children("*", "CollisionShape3D", true, false) if places != null else []
	check(shapes.size() > 10, "places with solid things, %d" % shapes.size())
	for node: Node in shapes:
		var shape: CollisionShape3D = node
		var half: Vector3 = (shape.shape as BoxShape3D).size * 0.5
		# Round its foot, every quarter of a side.
		for n: int in 16:
			var along: float = (n % 4) * 0.5 - 1.0
			var foot: Vector2 = [Vector2(along, -1.0), Vector2(1.0, along), Vector2(-along, 1.0), Vector2(-1.0, -along)][n / 4]
			var at: Vector3 = shape.global_transform * Vector3(foot.x * half.x, 0.0, foot.y * half.z)
			var room: float = l.map.road_clearance(at)
			if room <= 0.0:
				check(false, "%s of %s stands %.2f m in the road" % [half * 2.0, shape.global_position, -room])
				break
	l.free()


func test_the_pier_is_clean_and_its_way_free() -> void:
	var l: LakeSession = _make_kisumu()
	await physics_steps(4)
	check(l._goods.spots.size() > 6, "goods lie on the pier, %d" % l._goods.spots.size())
	for spot: Vector3 in l._goods.spots:
		check(Landings.may_stand(&"kisumu", spot, 1.4), "goods at %s stand in the way" % spot)
	var grass: TownGrass = l.map.find_children("*", "TownGrass", true, false)[0]
	var tufts: int = 0
	var on_pier: int = 0
	for x: int in range(-110, -90):
		for z: int in range(55, 62):
			for list: Array in grass.tufts_of(Vector2i(x, z)):
				for tuft: Transform3D in list:
					tufts += 1
					on_pier += int(l.map._on_pier(tuft.origin))
	check(tufts > 20 and on_pier == 0, "%d of %d tufts grow on the concrete" % [on_pier, tufts])
	l.free()
