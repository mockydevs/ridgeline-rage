extends TestCase
## Market stalls: what they cost to draw and to make, and room for the people at them.


func _stall(kind: int, cloth: int) -> StaticBody3D:
	var stall: StaticBody3D = MarketStall.make(kind, cloth)
	tree.root.add_child(stall)
	return stall


## What is drawn of it from `away` metres: the frame's and the goods' instances.
func _drawn(stall: Node3D, away: float) -> Array[Array]:
	var frames: Array = []
	var goods: Array = []
	for child: Node in stall.get_children():
		var shown := child as MeshInstance3D
		if shown == null or away < shown.visibility_range_begin or away >= shown.visibility_range_end:
			continue
		if shown.material_override == MarketAtlas.goods_material():
			goods.append(shown)
		else:
			frames.append(shown)
	return [frames, goods]


func _triangles(parts: Array) -> int:
	var sum: int = 0
	for shown: MeshInstance3D in parts:
		for surface: int in shown.mesh.get_surface_count():
			sum += (shown.mesh as ArrayMesh).surface_get_array_index_len(surface) / 3
	return sum


func _points(parts: Array, surfaces: Array[int] = [0, 1]) -> PackedVector3Array:
	var all := PackedVector3Array()
	for shown: MeshInstance3D in parts:
		for surface: int in shown.mesh.get_surface_count():
			if surface in surfaces:
				all.append_array(shown.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX])
	return all


func test_draw_calls_and_triangles() -> void:
	for kind: int in MarketStall.KINDS:
		for cloth: int in MarketStall.CLOTHS.size():
			var stall: StaticBody3D = _stall(kind, cloth)
			var name: String = "kind %d cloth %d" % [kind, cloth]
			for away: float in [1.5, 15.0, 40.0]:
				var drawn: Array[Array] = _drawn(stall, away)
				check(drawn[0].size() == 1 and drawn[1].size() == 1, "%s at %.0f m: one frame and one set of goods" % [name, away])
				var calls: int = 0
				for shown: MeshInstance3D in drawn[0]:
					calls += shown.mesh.get_surface_count()
				check(calls >= 1 and calls <= 3, "%s: %d draw calls for the frame" % [name, calls])
				check(drawn[1][0].mesh.get_surface_count() == 1, "%s: the goods in one draw call" % name)
			var near: Array[Array] = _drawn(stall, 1.5)
			check_between(_triangles(near[0]), 3000, 9000, "%s: frame near" % name)
			check_between(_triangles(near[1]), 8000, 28000, "%s: goods near" % name)
			check_between(_triangles(_drawn(stall, 15.0)[1]), 500, 6000, "%s: goods at 15 m" % name)
			check_between(_triangles(_drawn(stall, 40.0)[1]), 100, 1500, "%s: goods at 40 m" % name)
			check(_drawn(stall, 60.0)[1].is_empty(), "%s: no goods from afar" % name)
			var box := (stall.find_children("*", "CollisionShape3D", true, false)[0] as CollisionShape3D)
			check((box.shape as BoxShape3D).size.is_equal_approx(Vector3(2.3, 1.1, 1.0)) and is_equal_approx(box.position.y, 0.5), "%s: the same box in the way" % name)
			check(stall.collision_layer == 1, "%s: on layer 1" % name)
			stall.free()


func test_neighbours_differ() -> void:
	var seen: Array[Mesh] = []
	for cloth: int in MarketStall.CLOTHS.size():
		var stall: StaticBody3D = _stall(MarketStall.FRUIT, cloth)
		var frame: Mesh = _drawn(stall, 1.5)[0][0].mesh
		check(not frame in seen, "cloth %d has its own frame" % cloth)
		seen.append(frame)
		stall.free()


func test_hands_find_the_goods_and_their_places() -> void:
	for kind: int in MarketStall.KINDS:
		var stall: StaticBody3D = _stall(kind, 0)
		var drawn: Array[Array] = _drawn(stall, 1.5)
		var goods: PackedVector3Array = _points(drawn[1])
		# Where StallHands lays a hand on the goods, their top is just under it.
		for side: int in 2:
			for spot: Vector3 in StallHands.GOODS[kind][side]:
				var top: float = 0.0
				for p: Vector3 in goods:
					if Vector2(p.x - spot.x, p.z - spot.z).length() < 0.07 and p.y < 1.25:
						top = maxf(top, p.y)
				check_between(top, spot.y - 0.10, spot.y + 0.035, "kind %d: goods under the hand at %s" % [kind, spot])
		var on_edge: int = 0
		var before_face: int = 0
		var tall_in_front: int = 0
		for p: Vector3 in goods + _points(drawn[0]):
			# Where a resting hand lies on the seller's side.
			if absf(p.x) < 0.42 and p.z > 0.41 and p.z < 0.55 and p.y > MarketStall.TOP + 0.02 and p.y < 1.2:
				on_edge += 1
			# Between the customer and the face of whoever sells.
			if absf(p.x) < 0.22 and p.z < MarketStall.SELLER.z - 0.05 and p.y > 1.4 and p.y < 1.85: # the rail for hangers is above, as it was
				before_face += 1
			# The front of the table is reached over.
			if absf(p.x) < 1.1 and p.z > -0.60 and p.z < -0.38 and p.y > 1.05 and p.y < 1.6:
				tall_in_front += 1
		check(on_edge == 0, "kind %d: %d points where the hands rest" % [kind, on_edge])
		check(before_face == 0, "kind %d: %d points before the face" % [kind, before_face])
		check(tall_in_front == 0, "kind %d: %d tall points along the front" % [kind, tall_in_front])
		stall.free()


func test_nothing_hangs_at_the_front_where_faces_are() -> void:
	for kind: int in MarketStall.KINDS:
		var stall: StaticBody3D = _stall(kind, 0)
		var found: int = 0
		for p: Vector3 in _points(_drawn(stall, 1.5)[1]):
			if p.z < -0.55 and p.y > 1.1 and p.y < 1.9:
				found += 1
		check(found == 0, "kind %d: %d points hang low at the front" % [kind, found])
		stall.free()


func test_every_kind_has_goods_on_a_table_at_the_old_height() -> void:
	for kind: int in MarketStall.KINDS:
		var stall: StaticBody3D = _stall(kind, 0)
		var drawn: Array[Array] = _drawn(stall, 1.5)
		var on_it: int = 0
		for p: Vector3 in _points(drawn[1]):
			if absf(p.x) < 1.15 and absf(p.z) < 0.56 and p.y > MarketStall.TOP and p.y < MarketStall.TOP + 0.35:
				on_it += 1
		check(on_it > 1000, "kind %d: %d points of goods on the table" % [kind, on_it])
		# The boards are what lies across the middle just at the top.
		var top: float = 0.0
		for p: Vector3 in _points(drawn[0], [0]):
			if absf(p.x) < 1.05 and absf(p.z) < 0.5 and p.y > 0.5 and p.y < 0.95:
				top = maxf(top, p.y)
		check_near(top, MarketStall.TOP, 0.003, "kind %d: the table top" % kind)
		stall.free()


func test_the_roof_stays_above_faces() -> void:
	for cloth: int in MarketStall.CLOTHS.size():
		var stall: StaticBody3D = _stall(MarketStall.TOMATOES, cloth)
		var low: float = INF
		for p: Vector3 in _points(_drawn(stall, 1.5)[0], [1]):
			if p.z < -0.85:
				low = minf(low, p.y)
		check_between(low, 2.14, 2.4, "cloth %d: the front edge" % cloth)
		stall.free()


func test_pictures_are_small_on_the_card() -> void:
	for material: StandardMaterial3D in [MarketAtlas.goods_material(), MarketAtlas.frame_material()]:
		for picture: Texture2D in [material.albedo_texture, material.normal_texture, material.roughness_texture]:
			var image: Image = picture.get_image()
			check(image.get_width() == 2048 and image.get_height() == 2048, "%s: 2048 wide" % picture.resource_path)
			check(image.is_compressed() and image.has_mipmaps(), "%s: compressed with mipmaps" % picture.resource_path)
	var total: int = 0
	for file: String in DirAccess.get_files_at("res://assets/market/"):
		var size: int = FileAccess.open("res://assets/market/" + file, FileAccess.READ).get_length()
		check(size < 8 << 20, "%s: %d bytes" % [file, size])
		total += size
	check(total < 20 << 20, "everything together: %d bytes" % total)


## Without a screen a picture hands out itself and not a copy: who unpacks it unpacks it for all.
func test_a_dress_in_the_print_leaves_the_picture_packed() -> void:
	MarketDress._print = null
	MarketDress._kanga()
	check(MarketAtlas.goods_material().albedo_texture.get_image().is_compressed(), "the goods' picture stays packed")


func test_made_quickly() -> void:
	var quickest: float = INF
	for n: int in 3:
		quickest = minf(quickest, TestCase.yard())
	var slow: float = TestCase.slower(quickest)
	MarketStall.make(MarketStall.CLOTHES, 3).free() # the materials and pictures
	for kind: int in MarketStall.KINDS:
		MarketStall._goods.erase(kind)
		var started: int = Time.get_ticks_usec()
		var first: StaticBody3D = MarketStall.make(kind, 0)
		var took: float = (Time.get_ticks_usec() - started) / 1000.0
		first.free()
		check(took < 60.0 * slow, "kind %d: first one in %.1f ms" % [kind, took])
		var best: float = INF
		for n: int in 5:
			started = Time.get_ticks_usec()
			var next: StaticBody3D = MarketStall.make(kind, 0)
			best = minf(best, (Time.get_ticks_usec() - started) / 1000.0)
			next.free()
		check(best < 5.0 * slow, "kind %d: then in %.2f ms" % [kind, best])
		print("  kind %d: first %.1f ms, then %.2f ms" % [kind, took, best])


func test_food_in_the_hand_is_the_food_on_the_table() -> void:
	check(Food.paint() == MarketAtlas.goods_material(), "one material")
	for what: StringName in [&"tomato", &"orange", &"mango", &"maize", &"tilapia"]:
		var size: Vector3 = Food.WHOLE[what]["size"]
		var before: ArrayMesh = Food.whole(what, 0)
		var box: AABB = before.get_aabb()
		check_between(box.size.x, size.x * 1.8, size.x * 2.7, "%s: as long as ever" % what)
		check(box.size.y < size.y * 3.0 and box.size.z < size.z * 4.0, "%s: as thick as ever, %s" % [what, box.size])
		# A bite takes something away from the side that faces the mouth.
		var at: float = Food.bite_at(what, 0)
		var front: Callable = func(mesh: ArrayMesh) -> float:
			var most: float = -INF
			for p: Vector3 in mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
				if absf(p.x - at) < size.x * 0.12 and absf(p.y) < size.y * 0.3:
					most = maxf(most, p.z)
			return most
		check(front.call(Food.whole(what, 1)) < front.call(before) - 0.004, "%s: bitten" % what)
