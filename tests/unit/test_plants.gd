extends TestCase
## Vegetation: the built assets, placement rules, and collision that follows the bikes.

const TRAIL_DISTANCE: float = 3.0


func _trail() -> PackedVector3Array:
	return PackedVector3Array([Vector3(-5, 0, 40), Vector3(8, 0, 0), Vector3(-10, 0, -40)])


func _flat_distance(at: Vector3, line: PackedVector3Array) -> float:
	var best: float = INF
	var here: Vector2 = Vector2(at.x, at.z)
	for i: int in line.size() - 1:
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(here,
				Vector2(line[i].x, line[i].z), Vector2(line[i + 1].x, line[i + 1].z))
		best = minf(best, here.distance_to(closest))
	return best


## Kind -> every placed transform.
func _placed(field: PlantField) -> Dictionary:
	var found: Dictionary = {}
	for kind: StringName in PlantLibrary.kinds():
		var list: Array[Transform3D] = field.instances(kind)
		if not list.is_empty():
			found[kind] = list
	return found


func test_every_kind_has_three_cheaper_levels_with_textures() -> void:
	check(PlantLibrary.kinds().size() >= 40, "the whole catalogue is listed")
	for kind: StringName in PlantLibrary.kinds():
		var info: Dictionary = PlantLibrary.scene_info(kind)
		var meshes: Array[Mesh] = info["meshes"]
		var counts: Array[int] = []
		for mesh: Mesh in meshes:
			var count: int = 0
			for surface: int in mesh.get_surface_count():
				var arrays: Array = mesh.surface_get_arrays(surface)
				count += (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
				var material: ShaderMaterial = mesh.surface_get_material(surface) as ShaderMaterial
				check(material != null and material.get_shader_parameter(&"albedo_texture") is Texture2D,
						"%s surface %d is textured" % [kind, surface])
			counts.append(count)
		check(counts.size() == 3 and counts[0] > counts[1] and counts[1] > counts[2] and counts[2] > 0,
				"%s levels get cheaper: %s" % [kind, counts])


func test_cut_out_textures_have_mipmaps() -> void:
	# Without them distant foliage sparkles white and thin grass flickers.
	for name: String in ["tex_leaves", "tex_far", "tex_solid", "tex_rock"]:
		var image: Image = (load("res://assets/plants/%s.png" % name) as Texture2D).get_image()
		check(image.has_mipmaps(), "%s has mipmaps" % name)


func test_scatter_is_deterministic_and_obeys_its_rules() -> void:
	var slope: Callable = func(x: float, _z: float) -> float: return maxf(x, 0.0)
	var options: Dictionary = {"seed": 4, "count": 200, "spacing": 2.0, "max_slope_deg": 20.0,
			"keep_out": [_trail()], "keep_out_distance": TRAIL_DISTANCE, "height": slope}
	var area: Rect2 = Rect2(-40, -40, 80, 80)
	var first: Array[Transform3D] = PlantScatter.scatter(area, options)
	check(first.size() > 100, "enough plants were placed: %d" % first.size())
	check(first == PlantScatter.scatter(area, options), "the same seed gives the same plants")
	options["seed"] = 5
	check(first != PlantScatter.scatter(area, options), "another seed gives others")
	var closest: float = INF
	for i: int in first.size():
		var at: Vector3 = first[i].origin
		check(_flat_distance(at, _trail()) >= TRAIL_DISTANCE - 0.001, "kept off the trail at %s" % at)
		check(at.x <= 0.5, "nothing on the 45 degree bank at %s" % at)
		for j: int in i:
			closest = minf(closest, Vector2(at.x, at.z).distance_to(Vector2(first[j].origin.x, first[j].origin.z)))
	check(closest >= 2.0 - 0.001, "spacing is kept: %.2f" % closest)


func test_savanna_keeps_solid_things_off_the_trail_and_follows_the_ground() -> void:
	var ground: Callable = func(x: float, z: float) -> float: return 0.05 * x + 0.02 * z
	var area: Rect2 = Rect2(-60, -60, 120, 120)
	var options: Dictionary = {"seed": 11, "height": ground, "keep_out": [_trail()],
			"keep_out_distance": TRAIL_DISTANCE}
	var field: PlantField = PlantField.new()
	tree.root.add_child(field)
	var counts: Dictionary = PlantBiome.fill(field, &"savanna", area, options)
	var placed: Dictionary = _placed(field)
	var solids: int = 0
	var grass: int = 0
	var on_trail: int = 0
	var off_ground: int = 0
	for kind: StringName in placed:
		var info: Dictionary = PlantLibrary.scene_info(kind)
		var collision: Dictionary = info["collision"]
		check(int(counts[kind]) == (placed[kind] as Array).size(), "%s count is the number placed" % kind)
		for at: Transform3D in placed[kind]:
			var distance: float = _flat_distance(at.origin, _trail())
			var size: float = at.basis.get_scale().y
			if collision["shape"] != null:
				solids += 1
				var reach: float = float(info["radius"]) * size
				if collision["type"] == &"cylinder":
					reach = (collision["shape"] as CylinderShape3D).radius * size
				if distance - reach < TRAIL_DISTANCE - 0.01:
					on_trail += 1
			if info["category"] == &"grass":
				grass += 1
				if distance < 1.0:
					on_trail += 1
			if absf(at.origin.y - float(ground.call(at.origin.x, at.origin.z))) > 0.3:
				off_ground += 1
	check(solids > 40, "there are trees and boulders: %d" % solids)
	check(grass > 4000, "grass covers the open ground: %d" % grass)
	check(int(counts.get(&"ground_cover", 0)) > 2000, "with a low layer between the tufts")
	check(on_trail == 0, "%d solid things or tufts on the trail" % on_trail)
	check(off_ground == 0, "%d plants float or are buried" % off_ground)
	PlantBiome.fill(field, &"savanna", area, options)
	var again: Dictionary = _placed(field)
	check(again.keys() == placed.keys() and again[&"grass_straw"] == placed[&"grass_straw"]
			and again[&"acacia_a"] == placed[&"acacia_a"], "the same seed grows the same country")
	options["seed"] = 12
	PlantBiome.fill(field, &"savanna", area, options)
	check(_placed(field)[&"acacia_a"] != placed[&"acacia_a"], "another seed grows another")
	field.free()


func test_tree_collision_appears_near_a_bike_and_goes_when_it_leaves() -> void:
	var field: PlantField = PlantField.new()
	tree.root.add_child(field)
	field.set_instances(&"acacia_a", [Transform3D(Basis.IDENTITY, Vector3(10, 0, 0))] as Array[Transform3D])
	var bike: Node3D = Node3D.new()
	tree.root.add_child(bike)
	field.set_bikes([bike] as Array[Node3D])
	bike.position = Vector3(500, 0, 0)
	await physics_steps(40)
	check(field.body_count() == 0, "no body for a tree nobody is near")
	bike.position = Vector3(0, 0.5, 0)
	await physics_steps(40)
	check(field.body_count() == 1, "the trunk is solid near a bike")
	var space: PhysicsDirectSpaceState3D = field.get_world_3d().direct_space_state
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(Vector3(0, 1, 0), Vector3(20, 1, 0))
	var hit: Dictionary = space.intersect_ray(query)
	check(not hit.is_empty() and absf((hit["position"] as Vector3).x - 10.0) < 0.5, "a ray hits the trunk")
	bike.position = Vector3(500, 0, 0)
	await physics_steps(40)
	check(field.body_count() == 0, "and the body goes when the bike leaves")
	bike.free()
	field.free()


## Mean colour a level shows: each triangle's texels weighted by its area and their opacity.
func _mean_colour(mesh: Mesh) -> Color:
	var total: Vector3 = Vector3.ZERO
	var weight: float = 0.0
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 3
	for surface: int in mesh.get_surface_count():
		var material: ShaderMaterial = mesh.surface_get_material(surface) as ShaderMaterial
		var image: Image = (material.get_shader_parameter(&"albedo_texture") as Texture2D).get_image()
		image.decompress()
		var strength: Variant = material.get_shader_parameter(&"occlusion_strength")
		var occlusion: float = 0.75 if strength == null else float(strength)
		var solid: bool = material.shader.resource_path.ends_with("plant_solid.gdshader")
		# The far sheet's tiles are square: a mesh counts them in eighths both ways, as its shader does.
		var tall: float = float(image.get_width()) / image.get_height() if material.shader.resource_path.ends_with("plant_billboard.gdshader") else 1.0
		var arrays: Array = mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for t: int in range(0, indices.size(), 3):
			var a: int = indices[t]
			var b: int = indices[t + 1]
			var c: int = indices[t + 2]
			var area: float = (points[b] - points[a]).cross(points[c] - points[a]).length()
			for sample: int in 24:
				var u: float = rng.randf()
				var v: float = rng.randf()
				if u + v > 1.0:
					u = 1.0 - u
					v = 1.0 - v
				var uv: Vector2 = uvs[a] + (uvs[b] - uvs[a]) * u + (uvs[c] - uvs[a]) * v
				var texel: Color = image.get_pixel(int(fposmod(uv.x, 1.0) * image.get_width()),
						int(fposmod(uv.y * tall, 1.0) * image.get_height()))
				var opaque: float = 1.0 if solid else float(texel.a > 0.45)
				var shade: float = lerpf(1.0, colours[a].a, occlusion)
				total += Vector3(texel.r, texel.g, texel.b) * shade * opaque * area
				weight += opaque * area
	var mean: Vector3 = total / maxf(weight, 0.000001)
	return Color(mean.x, mean.y, mean.z)


func test_far_level_keeps_the_near_colour() -> void:
	for kind: StringName in [&"acacia_b", &"leleshwa_a", &"grass_red_oat", &"bush_croton", &"tree_round_a", &"coffee", &"cypress_hedge"]:
		var meshes: Array[Mesh] = PlantLibrary.scene_info(kind)["meshes"]
		var near: Color = _mean_colour(meshes[0])
		var far: Color = _mean_colour(meshes[2])
		var gap: float = Vector3(near.r - far.r, near.g - far.g, near.b - far.b).length()
		check(gap < 0.12, "%s far colour %s is close to near %s" % [kind, far, near])


func test_escarpment_closes_over_the_slope_and_leaves_the_riding_line_clear() -> void:
	var ground: Callable = func(x: float, _z: float) -> float: return 0.47 * x
	var area: Rect2 = Rect2(-60, -60, 120, 120)
	var field: PlantField = PlantField.new()
	tree.root.add_child(field)
	PlantBiome.fill(field, &"escarpment", area, {"seed": 2, "height": ground, "keep_out": [_trail()],
			"keep_out_distance": TRAIL_DISTANCE})
	var placed: Dictionary = _placed(field)
	var crowns: PackedVector3Array = PackedVector3Array() # x, z, radius
	var in_the_way: int = 0
	var verge: int = 0
	for kind: StringName in placed:
		var info: Dictionary = PlantLibrary.scene_info(kind)
		for at: Transform3D in placed[kind]:
			var distance: float = _flat_distance(at.origin, _trail())
			var reach: float = float(info["radius"]) * at.basis.get_scale().x
			if info["category"] == &"grass":
				if distance < TRAIL_DISTANCE:
					in_the_way += 1
				elif distance < TRAIL_DISTANCE + 2.5:
					verge += 1
				continue
			if info["collision"]["type"] == &"cylinder":
				reach = (info["collision"]["shape"] as CylinderShape3D).radius * at.basis.get_scale().x
			# Bushes may lean in over the edge, never as far as the middle half of the strip.
			var lean: float = reach if info["collision"]["shape"] != null else reach * 0.6
			if distance - lean < TRAIL_DISTANCE - 0.01:
				in_the_way += 1
			if info["category"] == &"bush" or String(kind).begins_with("leleshwa"):
				crowns.append(Vector3(at.origin.x, at.origin.z, float(info["radius"]) * at.basis.get_scale().x))
	check(in_the_way == 0, "%d plants stand in the riding line" % in_the_way)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 1
	var covered: int = 0
	var samples: int = 0
	while samples < 600:
		var p: Vector2 = Vector2(rng.randf_range(-50, 50), rng.randf_range(-50, 50))
		if _flat_distance(Vector3(p.x, 0, p.y), _trail()) < TRAIL_DISTANCE + 4.0:
			continue
		samples += 1
		for crown: Vector3 in crowns:
			if p.distance_to(Vector2(crown.x, crown.y)) < crown.z:
				covered += 1
				break
	var share: float = float(covered) / samples
	check_between(share, 0.75, 0.97, "crowns cover most of the slope but not all")
	var length: float = 0.0
	for i: int in _trail().size() - 1:
		length += _trail()[i].distance_to(_trail()[i + 1])
	check(verge > length * 8.0, "tall grass lines both sides: %d tufts along %.0f m" % [verge, length])
	field.free()


func test_far_cards_are_merged_across_kinds() -> void:
	var field: PlantField = PlantField.new()
	tree.root.add_child(field)
	var at: Array[Transform3D] = [Transform3D(Basis.IDENTITY, Vector3(3, 0, 3))]
	field.set_instances(&"bush_croton", at)
	field.set_instances(&"bush_searsia", at)
	field.build_cards()
	var merged: Array[Node] = field.get_children().filter(func(n: Node) -> bool: return n.name.begins_with("cards_"))
	check(merged.size() == 1 and (merged[0] as MultiMeshInstance3D).multimesh.instance_count == 2,
			"two kinds in one chunk make one far draw")
	field.set_instances(&"bush_croton", [] as Array[Transform3D])
	field.build_cards()
	merged = field.get_children().filter(func(n: Node) -> bool:
		return n.name.begins_with("cards_") and not n.is_queued_for_deletion())
	check(merged.size() == 1 and (merged[0] as MultiMeshInstance3D).multimesh.instance_count == 1,
			"removing a kind takes its cards out")
	field.free()


func test_canopy_map_for_the_terrain() -> void:
	var canopy: Dictionary = PlantLibrary.canopy()
	var image: Image = (canopy["albedo_height"] as Texture2D).get_image()
	check(image.get_width() == 1024 and image.has_mipmaps(), "a mipmapped 1024 px tile")
	check(float(canopy["tile_metres"]) >= 35.0 and float(canopy["tile_metres"]) <= 45.0, "about 40 m across")
	var second: Image = (canopy["albedo_height_b"] as Texture2D).get_image()
	check(second.get_width() == 1024 and second.has_mipmaps(), "and a second tile to mix with it")
	var colour: Color = canopy["colour"]
	check(colour.g > colour.r and colour.g > colour.b, "bush country is green: %s" % colour)


func test_no_level_switch_leaves_a_hole() -> void:
	# A margin would hide both levels of a chunk that the camera first sees inside it.
	var field: PlantField = PlantField.new()
	tree.root.add_child(field)
	field.set_instances(&"bush_croton", [Transform3D.IDENTITY] as Array[Transform3D])
	field.build_cards()
	for node: Node in field.get_children():
		var level: MultiMeshInstance3D = node as MultiMeshInstance3D
		check(level.visibility_range_begin_margin == 0.0 and level.visibility_range_end_margin == 0.0,
				"%s switches without a gap" % level.name)
	field.free()


## Leaves give way before the one a camera follows; for a camera that others steer, and once the field is
## gone, every leaf stays.
func test_leaves_give_way_to_the_one_followed() -> void:
	var field := PlantField.new()
	tree.root.add_child(field)
	var rider := Node3D.new()
	tree.root.add_child(rider)
	rider.position = Vector3(3.0, 2.0, -5.0)
	var camera := ChaseCamera.new()
	tree.root.add_child(camera)
	camera.target = rider
	camera.make_current()
	await tree.process_frame
	await tree.process_frame
	check(PlantField.shows.w > 0.0, "a followed rider is shown")
	check(Vector3(PlantField.shows.x, PlantField.shows.y, PlantField.shows.z).distance_to(rider.position) < 1.5, "where the rider is: %s" % PlantField.shows)
	camera.set_process(false)
	await tree.process_frame
	await tree.process_frame
	check(PlantField.shows == Vector4.ZERO, "nobody while others steer the camera")
	camera.set_process(true)
	await tree.process_frame
	await tree.process_frame
	field.free()
	check(PlantField.shows == Vector4.ZERO, "nobody once the plants are gone")
	camera.free()
	rider.free()


func test_farms_lie_in_rows_clear_of_the_road_and_the_low_ground() -> void:
	var size: int = 256
	var heights := PackedFloat32Array()
	var cover := PackedByteArray()
	var control := PackedInt32Array()
	heights.resize(size * size)
	control.resize(size * size)
	cover.resize(size * size * 4)
	cover.fill(255)
	for i: int in size * size:
		heights[i] = 100.0 if i % size < 200 else 60.0 # the ground drops in the east
		cover[i * 4] = 0
	var rules: Dictionary = {"seed": 5, "rock": {"surfaces": [], "slope_deg": [40, 60]},
			"farms": {"field": [34, 21], "lane": 2.0, "slope_deg": 25, "above": 80, "crops": [
				{"share": 0.5, "kinds": ["maize_a"], "tints": [[1, 1, 1]], "row": 1.65, "along": 2.4},
				{"share": 0.3, "kinds": ["coffee"], "tints": [[1, 1, 1]], "row": 2.7, "along": 2.4}],
				"edges": [{"share": 1.0, "kind": "cypress_hedge", "step": 2.4, "close": true}]}}
	var road := PackedVector3Array([Vector3(-120, 100, 10), Vector3(120, 100, 30)])
	var planting := MapPlanting.new()
	planting.setup({"heights": heights, "cover": cover, "control": control, "surfaces": [], "rules": rules,
			"lines": [{"points": road, "half": PackedFloat32Array([3.0, 3.0])}]})
	var tile: MapPlanting._Tile = MapPlanting._Tile.new(planting, Rect2(-96, -96, 192, 192))
	planting._farm_rows(tile)
	var again: MapPlanting._Tile = MapPlanting._Tile.new(planting, Rect2(-96, -96, 192, 192))
	planting._farm_rows(again)
	check(tile.cells.hash() == again.cells.hash(), "the same fields every time")
	var counts: Dictionary = {}
	for cell: Vector2i in tile.cells:
		for key: int in tile.cells[cell]:
			var kind: StringName = planting.kind_name(key / 16)
			for at: Transform3D in MapPlanting.transforms(PackedFloat32Array(tile.cells[cell][key])):
				counts[kind] = counts.get(kind, 0) + 1
				check(planting.clearance(at.origin.x, at.origin.z) >= 1.9, "%s clear of the road at %s" % [kind, at.origin])
				check(at.origin.y > 80.0, "%s above the low ground" % kind)
				if kind != &"cypress_hedge":
					check(planting._in_crop(at.origin.x, at.origin.z), "weeds and bush keep out where %s stands" % kind)
	check(counts.get(&"maize_a", 0) > 600, "maize: %s" % counts)
	check(counts.get(&"coffee", 0) > 200, "coffee: %s" % counts)
	check(counts.get(&"cypress_hedge", 0) > 100, "hedges: %s" % counts)


func test_no_maize_grows_in_the_tea() -> void:
	var size: int = 256
	var heights := PackedFloat32Array()
	var cover := PackedByteArray()
	var control := PackedInt32Array()
	heights.resize(size * size)
	control.resize(size * size)
	cover.resize(size * size * 4)
	cover.fill(255)
	for i: int in size * size:
		cover[i * 4] = 0
	var planting := MapPlanting.new()
	planting.setup({"heights": heights, "cover": cover, "control": control, "surfaces": [], "lines": [],
			"rules": {"seed": 5, "rock": {"surfaces": [], "slope_deg": [40, 60]},
					"tea": {"kinds": ["tea_a"], "tints": [[1, 1, 1]], "share": 0.5, "field": 58, "lane": 3, "slope_deg": 24, "away": []},
					"farms": {"field": [34, 21], "lane": 2.0, "slope_deg": 25, "edges": [],
							"crops": [{"share": 1.0, "kinds": ["maize_a"], "tints": [[1, 1, 1]], "row": 1.65, "along": 2.4}]}}})
	var tile := MapPlanting._Tile.new(planting, Rect2(-96, -96, 192, 192))
	planting._farm_rows(tile)
	var stand: int = 0
	for cell: Vector2i in tile.cells:
		for key: int in tile.cells[cell]:
			for at: Transform3D in MapPlanting.transforms(PackedFloat32Array(tile.cells[cell][key])):
				stand += 1
				check(not planting._in_tea(at.origin.x, at.origin.z, true), "maize beside the tea, not in it: %s" % at.origin)
	check_between(float(stand), 1000.0, 7000.0, "maize on the other half")


func test_tea_keeps_to_its_mapped_fields() -> void:
	var heights := PackedFloat32Array()
	heights.resize(256 * 256)
	var cover := PackedByteArray()
	cover.resize(256 * 256 * 4)
	var control := PackedInt32Array()
	control.resize(256 * 256)
	var strips: Array = []
	for z: int in range(-64, 0, 8):
		strips.append([-64, z, 64])
	var planting := MapPlanting.new()
	planting.setup({"heights": heights, "cover": cover, "control": control, "surfaces": [], "lines": [],
			"rules": {"seed": 5, "rock": {"surfaces": [], "slope_deg": [40, 60]},
					"tea": {"kinds": ["tea_a"], "tints": [[1, 1, 1]], "share": 1.0, "field": 58, "lane": 3, "slope_deg": 24, "away": [], "land": strips}}})
	var stand: int = 0
	for x: int in range(-120, 121, 4):
		for z: int in range(-120, 121, 4):
			if planting._in_tea(x, z, true):
				stand += 1
				check(x >= -64 and x < 64 and z >= -64 and z < 0, "tea on its field, not at %d, %d" % [x, z])
	check(stand == 32 * 16, "the whole field is tea: %d" % stand)


func test_orchard_trees_stand_in_rows_and_are_solid() -> void:
	var heights := PackedFloat32Array()
	heights.resize(256 * 256)
	var cover := PackedByteArray()
	cover.resize(256 * 256 * 4)
	cover.fill(255)
	for i: int in 256 * 256:
		cover[i * 4] = 0
	var control := PackedInt32Array()
	control.resize(256 * 256)
	var planting := MapPlanting.new()
	planting.setup({"heights": heights, "cover": cover, "control": control, "surfaces": [], "lines": [],
			"rules": {"seed": 5, "rock": {"surfaces": [], "slope_deg": [40, 60]},
					"farms": {"field": [34, 21], "lane": 2.0, "slope_deg": 25, "edges": [], "crops": [{"share": 1.0, "kinds": ["tree_round_a"],
							"tints": [[1, 1, 1]], "row": 6.2, "along": 6.4, "trees": true, "size": 0.6}]}}})
	var tile := MapPlanting._Tile.new(planting, Rect2(-96, -96, 192, 192))
	planting._farm_rows(tile)
	var at: Array[Vector3] = []
	for cell: Vector2i in tile.cells:
		for key: int in tile.cells[cell]:
			for tree_at: Transform3D in MapPlanting.transforms(PackedFloat32Array(tile.cells[cell][key])):
				at.append(tree_at.origin)
				check_between(tree_at.basis.y.length(), 0.45, 0.8, "kept low for picking")
	check_between(float(at.size()), 300.0, 900.0, "trees on every field")
	for n: int in mini(at.size(), 60):
		for other: int in at.size():
			check(other == n or at[n].distance_to(at[other]) > 3.0, "room between two trees")


func test_town_trees_stand_beside_houses_and_streets_but_never_in_them() -> void:
	var size: int = 256
	var heights := PackedFloat32Array()
	var cover := PackedByteArray()
	var control := PackedInt32Array()
	heights.resize(size * size)
	control.resize(size * size)
	cover.resize(size * size * 4) # all of it swept yard, as in the middle of a town
	var road: Array = []
	for n: int in 81:
		road.append([-120.0 + n * 3.0, 0.0])
	var roads := PackedVector3Array()
	for point: Array in road:
		roads.append(Vector3(point[0], point[1], 3.4))
	var houses: Array = []
	for n: int in 8:
		houses.append([-98.0 + n * 28.0, 22.0, PI, 12.0, 9.0, 1, 0]) # their doors to the street
		houses.append([-98.0 + n * 28.0, -30.0, 0.3, 14.0, 8.0, 2, 1])
	var rules: Dictionary = {"seed": 5, "rock": {"surfaces": [], "slope_deg": [40, 60]}, "yards": {
			"trees": {"jacaranda": 1, "banana": 1}, "share": 2.0, "bushes": {"bougainvillea": 1}, "bush_share": 2.0,
			"rows": {"grevillea": 1}, "row_share": 1.0}}
	var planting := MapPlanting.new()
	planting.setup({"heights": heights, "cover": cover, "control": control, "surfaces": [], "rules": rules, "lines": [],
			"houses": houses, "roads": roads, "rows": MapPlanting.beside(road, 3.4)})
	var whole: MapPlanting._Tile = MapPlanting._Tile.new(planting, Rect2(-96, -96, 192, 192))
	planting._yard_plants(whole)
	var parts: Dictionary = {}
	for corner: Vector2 in [Vector2(-96, -96), Vector2(0, -96), Vector2(-96, 0), Vector2(0, 0)]:
		var tile: MapPlanting._Tile = MapPlanting._Tile.new(planting, Rect2(corner, Vector2(96, 96)))
		planting._yard_plants(tile)
		_count_places(planting, tile, parts)
	var all: Dictionary = {}
	_count_places(planting, whole, all)
	check(all.size() > 30 and parts.size() == all.size() and parts.has_all(all.keys()), "the same in one tile as in four: %d, %d" % [all.size(), parts.size()])
	var counts: Dictionary = {}
	for at: Vector3 in all:
		var kind: StringName = all[at]
		counts[kind] = counts.get(kind, 0) + 1
		check(absf(at.z) > 3.4 + 2.5, "%s off the road at %s" % [kind, at])
		for house: Array in houses:
			var from: Vector2 = Vector2(at.x - house[0], at.z - house[1]).rotated(house[2])
			check(absf(from.x) > house[3] * 0.5 + 0.8 or absf(from.y) > house[4] * 0.5 + 0.8, "%s clear of the walls at %s" % [kind, at])
	check(counts.get(&"grevillea", 0) > 15, "a row along the street: %s" % counts)
	planting = MapPlanting.new()
	planting.setup({"heights": heights, "cover": cover, "control": control, "surfaces": [], "rules": rules, "lines": [],
			"houses": houses.slice(0, 2), "roads": roads, "rows": MapPlanting.beside(road, 3.4)})
	var lonely: MapPlanting._Tile = MapPlanting._Tile.new(planting, Rect2(-96, -96, 192, 192))
	planting._street_trees(lonely, Color.WHITE)
	check(lonely.cells.is_empty(), "no avenue for two houses")
	check(counts.get(&"jacaranda", 0) > 3 and counts.get(&"banana", 0) > 3 and counts.get(&"bougainvillea", 0) > 5, "yards: %s" % counts)


## Adds the place of every plant of a tile, with its kind.
func _count_places(planting: MapPlanting, tile: MapPlanting._Tile, into: Dictionary) -> void:
	for cell: Vector2i in tile.cells:
		for key: int in tile.cells[cell]:
			for at: Transform3D in MapPlanting.transforms(PackedFloat32Array(tile.cells[cell][key])):
				into[at.origin.snapped(Vector3.ONE * 0.01)] = planting.kind_name(key / 16)


func test_a_forest_stands_only_where_the_map_has_one() -> void:
	var size: int = 256
	var heights := PackedFloat32Array()
	var cover := PackedByteArray()
	var control := PackedInt32Array()
	heights.resize(size * size)
	control.resize(size * size)
	cover.resize(size * size * 4)
	for i: int in size * size:
		cover[i * 4] = 255 if i % size < 128 else 200 # wood to the west, thick bush to the east
		cover[i * 4 + 2] = 255
		cover[i * 4 + 3] = 255
	var rules: Dictionary = {"seed": 5, "rock": {"surfaces": [], "slope_deg": [40, 60]}, "bush": {"greens": [[1, 1, 1]]},
			"valley_floor": {"height": [-20, -10], "slope_deg": [9, 20]},
			"trees": {"escarpment": {"acacia_a": 0.0}, "floor": {"acacia_a": 0.0}, "forest": {"cypress": 1.2}}}
	var planting := MapPlanting.new()
	planting.setup({"heights": heights, "cover": cover, "control": control, "surfaces": [], "rules": rules, "lines": []})
	var wood: MapPlanting._Tile = MapPlanting._Tile.new(planting, Rect2(-96, -96, 90, 192))
	planting._trees(wood)
	var bush: MapPlanting._Tile = MapPlanting._Tile.new(planting, Rect2(6, -96, 90, 192))
	planting._trees(bush)
	var trees: Dictionary = {}
	_count_places(planting, wood, trees)
	check(trees.size() > 60, "a closed wood, %d trees" % trees.size())
	check(bush.cells.is_empty(), "none in the bush")


func test_in_the_shade_of_a_forest_little_grows_and_nobody_ploughs() -> void:
	var size: int = 256
	var heights := PackedFloat32Array()
	var cover := PackedByteArray()
	var control := PackedInt32Array()
	heights.resize(size * size)
	control.resize(size * size)
	cover.resize(size * size * 4)
	for i: int in size * size:
		cover[i * 4] = 255 if i % size < 128 else 200 # wood to the west, thick bush to the east
		cover[i * 4 + 2] = 255
		cover[i * 4 + 3] = 255
	var rules: Dictionary = {"seed": 5, "rock": {"surfaces": [], "slope_deg": [40, 60]}, "floor_shrubs": {"thorn_scrub": 0.1},
			"bush": {"greens": [[1, 1, 1]], "kinds": ["thorn_scrub"], "dull": ["leleshwa_a", "leleshwa_b"],
				"shade": {"share": 0.14, "kinds": {"bush_croton": 1}, "tint": [1, 1, 1]}},
			"farms": {"field": [30, 20], "lane": 1, "slope_deg": 20, "crops": []},
			"valley_floor": {"height": [-20, -10], "slope_deg": [9, 20]},
			"trees": {"escarpment": {"acacia_a": 0.0}, "floor": {"acacia_a": 0.0}, "forest": {"cypress": 1.2}}}
	var planting := MapPlanting.new()
	planting.setup({"heights": heights, "cover": cover, "control": control, "surfaces": [], "rules": rules, "lines": []})
	var found: Array[Dictionary] = [{}, {}]
	for n: int in 2:
		var tile: MapPlanting._Tile = MapPlanting._Tile.new(planting, Rect2(-96 if n == 0 else 6, -96, 90, 192))
		planting._thicket(tile)
		_count_places(planting, tile, found[n])
	check(found[0].size() > 20 and found[0].size() * 3 < found[1].size(), "%d bushes under the trees, %d outside" % [found[0].size(), found[1].size()])
	check(not planting._farm_ground(-50.0, 0.0) and planting._farm_ground(50.0, 0.0), "fields only outside the forest")


func test_the_far_shader_has_room_for_every_plant() -> void:
	# A plant beyond the end of its lists is simply not drawn in the distance.
	var code: String = (load("res://world/plants/plant_billboard.gdshader") as Shader).code
	check(code.contains("SLOTS = %d;" % PlantLibrary.FAR_TILES), "as many places as the sheet has")
	check(code.contains("boxes[SLOTS]") and code.contains("extras[SLOTS]"), "and lists as long")


func test_mangroves_keep_to_the_tide() -> void:
	var size: int = 256
	var heights := PackedFloat32Array()
	var cover := PackedByteArray()
	var control := PackedInt32Array()
	heights.resize(size * size)
	control.resize(size * size)
	cover.resize(size * size * 4)
	cover.fill(255) # no road near by
	for i: int in size * size:
		heights[i] = 95.0 + (i % size) * 0.05 # a shore that rises to the east; the water stands at 100
	var rules: Dictionary = {"seed": 5, "rock": {"surfaces": [], "slope_deg": [40, 60]},
			"shore": {"water": 100.0, "below": 102.0, "fade": 4, "trees": {"palm": 0.3}},
			"mangroves": {"kinds": {"mangrove_a": 1.0, "mangrove_b": 1.0}, "heights": [98.5, 101.0], "in": [[-96, -96, 96, 40]], "share": 1.5}}
	var planting := MapPlanting.new()
	planting.setup({"heights": heights, "cover": cover, "control": control, "surfaces": [], "rules": rules, "lines": []})
	var tile: MapPlanting._Tile = MapPlanting._Tile.new(planting, Rect2(-96, -96, 192, 192))
	planting._mangroves(tile)
	var wet: int = 0
	var count: int = 0
	for cell: Vector2i in tile.cells:
		for key: int in tile.cells[cell]:
			for at: Transform3D in MapPlanting.transforms(PackedFloat32Array(tile.cells[cell][key])):
				count += 1
				wet += int(at.origin.y < 100.0)
				check(at.origin.y > 98.4 and at.origin.y < 101.0, "within the tide: %.1f" % at.origin.y)
				check(at.origin.z <= 40.0, "on the shores that have them")
	check(count > 200, "a closed belt: %d" % count)
	check(wet > count / 3, "many stand in the water: %d" % wet)

func test_farms_keep_to_the_land_of_the_map() -> void:
	var size: int = 256
	var heights := PackedFloat32Array()
	var cover := PackedByteArray()
	var control := PackedInt32Array()
	heights.resize(size * size)
	control.resize(size * size)
	cover.resize(size * size * 4)
	cover.fill(0)
	var rules: Dictionary = {"seed": 5, "rock": {"surfaces": [], "slope_deg": [40, 60]}, "farms": {"field": [30, 20], "lane": 2.0, "slope_deg": 18,
			"crops": [{"share": 1.0, "kinds": ["beans"], "tints": [[1, 1, 1]], "row": 1.7, "along": 2.4}], "land": [[-64, -16, 32], [-64, -8, 32], [0, 120, 128]]}}
	var planting := MapPlanting.new()
	planting.setup({"heights": heights, "cover": cover, "control": control, "surfaces": [], "rules": rules, "lines": []})
	for at: Vector2 in [Vector2(-63.9, -15.9), Vector2(31.9, -0.1), Vector2(127.9, 127.9)]:
		check(planting._farm_ground(at.x, at.y), "farmland at %s" % at)
	for at: Vector2 in [Vector2(-64.1, -10), Vector2(32.1, -10), Vector2(0, -16.1), Vector2(0, 0.1), Vector2(128.5, 125), Vector2(-500, 0)]:
		check(not planting._farm_ground(at.x, at.y), "none at %s" % at)
