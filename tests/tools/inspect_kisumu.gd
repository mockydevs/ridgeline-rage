extends SceneTree
## Walks through Kisumu headless and measures geometric faults:
## a. floating or sunken props, plants, stalls, poles, fences, stands
## b. overlapping stalls, trees, poles, tanks, fences, houses
## c. poles, trees, stalls, fences on roads or narrowing pavements under 1.2 m
## d. named service and shop doors blocked within 1.5 m or step > 0.35 m
## e. Passers.ways running through a wall, stall or water
## f. pavement spots with no person, stall, tree or door within 40 m
## g. street lamps farther than 60 m apart on main streets
## h. same tree or stall model with the same turn side by side

const OUT_DIR: String = ".godot/inspection"
const CELL: float = 16.0
const FLOAT_LIMIT: float = 0.12
const OVERLAP_LIMIT: float = 0.15
const WALK_MIN: float = 1.2
const DOOR_CLEAR: float = 1.5
const STEP_MAX: float = 0.35
const EMPTY_RADIUS: float = 40.0
const LAMP_GAP_MAX: float = 60.0
const DUP_TREE_DIST: float = 12.0
const DUP_STALL_DIST: float = 10.0
const DUP_YAW_EPS: float = 0.18
const MAIN_KINDS: Array[String] = ["trunk", "primary", "secondary"]
const SMALL_CATEGORIES: Array[String] = ["grass", "ground", "crop"]
const TREE_CATEGORIES: Array[String] = ["tree", "shrub", "bush"]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var started: int = Time.get_ticks_msec()
	MarketStall.warm()
	var map := CityMap.new(&"kisumu")
	root.add_child(map)
	map.show_blocks()
	var yards: TownYards = map.get_node(^"Yards") as TownYards
	var services: TownServices = map.get_node(^"Services") as TownServices
	var lamps: StreetLights = map.get_node_or_null(^"StreetLights") as StreetLights
	var lots: TownLots = yards.get_node_or_null(^"Lots") as TownLots
	var landing: Dictionary = Landings.ALL[&"kisumu"]
	var way: Vector3 = landing["way"]
	var club: Vector3 = LakeSession.club_door().origin
	yards.open_market(way, PackedVector3Array([Vector3(club.x - LakeSession.CLUB_FACES.x * 8.0, club.z - LakeSession.CLUB_FACES.z * 8.0, 15.0)]))
	var keep := PackedVector3Array([Vector3(landing["stand"].x, landing["stand"].z, 4.0)])
	for called: String in ["hire", "taxi", "waiting"]:
		keep.append(Vector3(landing[called].x, landing[called].z, PierGoods.ROOM))
	for stall: Transform3D in yards.stalls:
		keep.append(Vector3(stall.origin.x, stall.origin.z, 4.5))
	var pier_goods := PierGoods.new()
	pier_goods.setup(&"kisumu", map._piers, CityMap.DECK, landing["stand"], way, keep)
	map.add_child(pier_goods)
	var passers := Passers.new()
	map.add_child(passers)
	passers.setup(map, yards)
	await physics_frame
	var loaded_ms: int = Time.get_ticks_msec() - started
	var world: Dictionary = collect_world(map, yards, services, lamps, lots, pier_goods, passers)
	var results: Dictionary = run_all(world)
	var elapsed_s: float = (Time.get_ticks_msec() - started) / 1000.0
	var summary: Dictionary = {
		"city": "kisumu",
		"load_seconds": snappedf(loaded_ms / 1000.0, 0.01),
		"total_seconds": snappedf(elapsed_s, 0.01),
		"counts": {},
		"dropped_a": world.get("dropped_a", {}),
		"world_stats": world["stats"],
		"results": results,
	}
	for kind: String in results:
		summary["counts"][kind] = (results[kind] as Array).size()
	_write_outputs(summary)
	print("INSPECT kisumu done in %.2f s (load %.2f s)" % [elapsed_s, loaded_ms / 1000.0])
	for kind: String in results:
		print("  %s: %d" % [kind, (results[kind] as Array).size()])
	map.get_parent().remove_child(map)
	map.free()
	quit(0)


static func run_all(world: Dictionary) -> Dictionary:
	return {
		"a_float_or_sink": check_float_or_sink(world),
		"b_overlaps": check_overlaps(world),
		"c_blocked_paths": check_blocked_paths(world),
		"d_doors": check_doors(world),
		"e_passers_ways": check_passers_ways(world),
		"f_empty_stretches": check_empty_stretches(world),
		"g_lamp_gaps": check_lamp_gaps(world),
		"h_duplicate_pairs": check_duplicate_pairs(world),
	}


static func collect_world(map: CityMap, yards: TownYards, services: TownServices, lamps: StreetLights, lots: TownLots, pier_goods: PierGoods, passers: Passers) -> Dictionary:
	var buildings: Array[Dictionary] = []
	var building_list: Array = map.buildings()
	var named: Dictionary = TownServices.houses(map)
	for index: int in building_list.size():
		var b: Dictionary = building_list[index]
		var ring: PackedVector2Array = []
		var low: float = INF
		var high: float = -INF
		for corner: Array in b["shape"]:
			var pt := Vector2(corner[0], corner[1])
			ring.append(pt)
			var g: float = map.ground_at(pt)
			low = minf(low, g)
			high = maxf(high, g)
		var floors: float = float(b["floors"])
		var inside: float = map.floor_of(index)
		var roof: float = inside + (2.5 if floors < 2.0 and CityMap.is_round(ring) else CityMap.FLOOR * floors)
		buildings.append({
			"id": "house_%d" % index,
			"index": index,
			"kind": String(b["kind"]),
			"ring": ring,
			"box": _ring_box(ring),
			"floor_y": inside,
			"roof_y": roof,
			"min_y": low - 0.3,
			"max_y": roof + 0.75,
			"named": named.has(index),
		})
	var building_grid: Dictionary = _index_boxes(buildings)

	var stalls: Array[Dictionary] = []
	var stall_min_y: float = _stall_frame_min_y()
	var stall_max_y: float = _stall_frame_max_y()
	for i: int in yards.stalls.size():
		var xf: Transform3D = yards.stalls[i]
		var half: Vector2 = MarketStall.SIZE * 0.5
		var ring: PackedVector2Array = _xf_rect(xf, half)
		var yaw: float = _yaw_of(xf.basis)
		var kind_idx: int = MarketStall.sells(i)
		var cloth_idx: int = (i * 3 + i / 4) % MarketStall.CLOTHS.size()
		stalls.append({
			"id": "stall_%d" % i,
			"index": i,
			"xf": xf,
			"pos": xf.origin,
			"half": half,
			"yaw": yaw,
			"ring": ring,
			"box": _ring_box(ring),
			"local_min_y": stall_min_y,
			"min_y": xf.origin.y + stall_min_y,
			"max_y": xf.origin.y + stall_max_y,
			"model": "stall_s%d_c%d" % [kind_idx, cloth_idx],
		})

	var plants: Array[Dictionary] = []
	var plant_meta: Dictionary = {}
	for kind: StringName in PlantLibrary.kinds():
		var instances: Array[Transform3D] = yards.plants.instances(kind)
		if instances.is_empty():
			continue
		var info: Dictionary = PlantLibrary.scene_info(kind)
		var cat: String = String(info["category"])
		var local_min: float = 0.0
		var local_max: float = float(info["height"])
		if not (info["meshes"] as Array).is_empty():
			var aabb: AABB = (info["meshes"][0] as Mesh).get_aabb()
			local_min = aabb.position.y
			local_max = aabb.end.y
		var trunk_r: float = 0.35
		var col: Dictionary = info["collision"]
		if col["shape"] is CylinderShape3D:
			trunk_r = (col["shape"] as CylinderShape3D).radius
		elif col["shape"] is CapsuleShape3D:
			trunk_r = (col["shape"] as CapsuleShape3D).radius
		elif cat == "bush" or cat == "shrub":
			trunk_r = minf(float(info["radius"]) * 0.65, 0.7)
		elif String(kind) == "hedge":
			trunk_r = 0.45
		plant_meta[kind] = {
			"cat": cat,
			"local_min": local_min,
			"local_max": local_max,
			"trunk_r": trunk_r,
			"radius": float(info["radius"]),
		}
		for i: int in instances.size():
			var xf: Transform3D = instances[i]
			var sc: float = xf.basis.x.length()
			plants.append({
				"id": "plant_%s_%d" % [String(kind), i],
				"kind": String(kind),
				"category": cat,
				"xf": xf,
				"pos": xf.origin,
				"yaw": _yaw_of(xf.basis),
				"scale": sc,
				"radius": float(info["radius"]) * sc,
				"foot_radius": maxf(trunk_r * sc, 0.15),
				"local_min_y": local_min * sc,
				"min_y": xf.origin.y + local_min * sc,
				"max_y": xf.origin.y + local_max * sc,
			})

	var poles: Array[Dictionary] = []
	var lamp_places: Array[Transform3D] = []
	if lamps != null:
		lamp_places = lamps.places.duplicate()
		for i: int in lamps.places.size():
			var xf: Transform3D = lamps.places[i]
			poles.append({
				"id": "lamp_%d" % i,
				"kind": "light_mast",
				"xf": xf,
				"pos": xf.origin,
				"radius": 0.12,
				"local_min_y": 0.0,
				"min_y": xf.origin.y,
				"max_y": xf.origin.y + StreetLights.HIGH + 0.3,
			})
	if lots != null:
		for i: int in lots.poles.size():
			var foot: Vector3 = lots.poles[i]
			poles.append({
				"id": "power_pole_%d" % i,
				"kind": "power_pole",
				"xf": Transform3D(Basis.IDENTITY, foot),
				"pos": foot,
				"radius": 0.13,
				"local_min_y": -0.4,
				"min_y": foot.y - 0.4,
				"max_y": foot.y + LotParts.HIGH,
			})
	for child: Node in services.get_children():
		if child is Node3D and child.get_child_count() >= 3:
			var has_pole_body: bool = false
			for sub: Node in child.get_children():
				if sub is StaticBody3D:
					has_pole_body = true
			if has_pole_body:
				var p: Vector3 = (child as Node3D).position
				poles.append({
					"id": "service_sign_%d" % poles.size(),
					"kind": "service_sign",
					"xf": (child as Node3D).transform,
					"pos": p,
					"radius": 0.10,
					"local_min_y": -0.2,
					"min_y": p.y - 0.2,
					"max_y": p.y + 3.25,
				})

	var tanks: Array[Dictionary] = []
	var has_stands: bool = map.get_node_or_null(^"TankStands") != null
	# Headless dummy renderer returns IDENTITY from MultiMesh.get_instance_transform(),
	# so reconstruct tank transforms using CityMap.show_blocks()'s exact rule.
	for index: int in building_list.size():
		var b: Dictionary = building_list[index]
		var hb: Dictionary = buildings[index]
		var ring: PackedVector2Array = hb["ring"]
		var floors: float = float(b["floors"])
		var number: int = int(b["seed"])
		var gable: bool = ring.size() == 4 and floors <= 2.0 and CityMap._square(ring)
		var hut: bool = floors < 2.0 and CityMap.is_round(ring)
		if hut or gable or number % 3 != 0:
			continue
		var middle := Vector2.ZERO
		for corner: Vector2 in ring:
			middle += corner / ring.size()
		if Geometry2D.is_point_in_polygon(middle, ring):
			var roof_y: float = float(hb["roof_y"])
			var pos := Vector3(middle.x, roof_y + 1.35, middle.y)
			# Stand legs span local y = -1.35 to -0.81 with planks up to -0.75 where the tank rests.
			var base_y: float = pos.y - 1.35 if has_stands else pos.y - 0.75
			tanks.append({
				"id": "tank_%d" % tanks.size(),
				"pos": pos,
				"radius": 0.75,
				"min_y": base_y,
				"tank_bottom_y": pos.y - 0.75,
				"has_stand": has_stands,
				"max_y": pos.y + 0.75,
				"building_index": index,
			})

	var fences: Array[Dictionary] = _collect_fences(map, yards, buildings, building_grid, lots, stalls)

	var stands: Array[Dictionary] = []
	if pier_goods != null:
		var heap_idx: int = 0
		for child: Node in pier_goods.get_children():
			if child is CollisionShape3D:
				var cs := child as CollisionShape3D
				if cs.shape is BoxShape3D:
					var size: Vector3 = (cs.shape as BoxShape3D).size
					var half := Vector2(size.x, size.z) * 0.5
					var ring: PackedVector2Array = _xf_rect(cs.transform, half)
					stands.append({
						"id": "pier_cargo_%d" % heap_idx,
						"kind": "pier_cargo",
						"xf": cs.transform,
						"pos": Vector3(cs.transform.origin.x, cs.transform.origin.y - size.y * 0.5, cs.transform.origin.z),
						"half": half,
						"ring": ring,
						"box": _ring_box(ring),
						"local_min_y": -size.y * 0.5,
						"min_y": cs.transform.origin.y - size.y * 0.5,
						"max_y": cs.transform.origin.y + size.y * 0.5,
					})
					heap_idx += 1

	var doors: Array[Dictionary] = []
	for i: int in services.places.size():
		var p: Dictionary = services.places[i]
		var out3: Vector3 = p["out"]
		var out2 := Vector2(out3.x, out3.z).normalized()
		var door3: Vector3 = p["door"]
		var wall2 := Vector2(door3.x, door3.z) - out2 * 1.2
		var b_idx: int = int(p["index"])
		doors.append({
			"id": "service_door_%s" % String(p["id"]),
			"name": String(p["title"]),
			"kind": "service",
			"wall": wall2,
			"out": out2,
			"reach": 0.0,
			"step_count": int(p.get("step_count", 0)),
			"floor_y": map.floor_of(b_idx),
			"building_index": b_idx,
		})
	for i: int in yards._fronts.size():
		var front: Array = yards._fronts[i]
		var a: Vector2 = front[0]
		var b: Vector2 = front[1]
		var out2: Vector2 = (front[2] as Vector2).normalized()
		var reach: float = float(front[3])
		var floor_y: float = float(front[4])
		var b_idx: int = int(front[5])
		var middle: Vector2 = (a + b) * 0.5
		doors.append({
			"id": "shop_door_%d" % b_idx,
			"name": "shop_%d" % b_idx,
			"kind": "shop",
			"wall": middle,
			"out": out2,
			"reach": reach,
			"step_count": int(yards.door_steps.get(b_idx, 0)),
			"floor_y": floor_y,
			"building_index": b_idx,
			"span": a.distance_to(b),
		})

	var people: Array[Vector3] = []
	for post: Dictionary in yards.posts:
		people.append(post["at"])

	var pavement_samples: Array[Dictionary] = []
	for way_pts: PackedVector3Array in passers.ways:
		for n: int in range(0, way_pts.size(), 2):
			var pt: Vector3 = way_pts[n]
			if map.on_pavement(pt):
				var next_pt: Vector3 = way_pts[mini(n + 1, way_pts.size() - 1)]
				var prev_pt: Vector3 = way_pts[maxi(n - 1, 0)]
				var d2 := Vector2(next_pt.x - prev_pt.x, next_pt.z - prev_pt.z)
				pavement_samples.append({
					"pos": pt,
					"dir": d2.normalized() if d2.length() > 0.01 else Vector2.RIGHT,
				})

	var world: Dictionary = {
		"height_at": func(v: Vector3) -> float: return map.height_at(v),
		"road_clearance": func(v: Vector3) -> float: return map.road_clearance(v),
		"street_clearance": func(v: Vector3) -> float: return map.street_clearance(v),
		"on_pavement": func(v: Vector3) -> bool: return map.on_pavement(v),
		"water_depth": func(v: Vector3) -> float: return map.water_depth(v),
		"buildings": buildings,
		"building_grid": building_grid,
		"stalls": stalls,
		"plants": plants,
		"poles": poles,
		"tanks": tanks,
		"fences": fences,
		"stands": stands,
		"doors": doors,
		"stones": yards.stall_stones,
		"ways": passers.ways,
		"people": people,
		"streets": map.streets(),
		"pavement_samples": pavement_samples,
		"lamps": lamp_places,
		"stats": {
			"buildings": buildings.size(),
			"stalls": stalls.size(),
			"plants": plants.size(),
			"poles": poles.size(),
			"tanks": tanks.size(),
			"fences": fences.size(),
			"stands": stands.size(),
			"doors": doors.size(),
			"ways": passers.ways.size(),
			"people_posts": people.size(),
			"lamps": lamp_places.size(),
			"pavement_samples": pavement_samples.size(),
		},
	}
	return world


## Collect yard fence wall segments from TownYards._yards rings that wrap a house, matching solid
## segments against the actual Sheets/Stone vertices or hedge plants so gate openings stay open.
static func _collect_fences(map: CityMap, yards: TownYards, buildings: Array[Dictionary], building_grid: Dictionary, lots: TownLots, stalls: Array[Dictionary]) -> Array[Dictionary]:
	var fences: Array[Dictionary] = []
	var seen_rings: Dictionary = {}
	var solid_cells: Dictionary = _mesh_vertex_cells(yards, ["Sheets", "Stone"])
	var hedge_cells: Dictionary = {}
	for pt: Transform3D in yards.plants.instances(&"hedge"):
		var k := _cell_key(pt.origin.x, pt.origin.z, 4.0)
		if not hedge_cells.has(k):
			hedge_cells[k] = []
		(hedge_cells[k] as Array).append(Vector2(pt.origin.x, pt.origin.z))
	var fence_idx: int = 0
	for cell_val: Array in yards._yards.values():
		for ring_var: Variant in cell_val:
			var ring := ring_var as PackedVector2Array
			if ring.size() != 4:
				continue
			var center := Vector2.ZERO
			for c: Vector2 in ring:
				center += c
			center /= 4.0
			var key := Vector2i(roundi(center.x * 10.0), roundi(center.y * 10.0))
			if seen_rings.has(key):
				continue
			seen_rings[key] = true
			var b_idx: int = _house_at_indexed(center, buildings, building_grid)
			if b_idx < 0:
				continue
			# Exclude stall footprints (small 2.6 x 2.0 boxes that can sit right near a house).
			var box: Rect2 = _ring_box(ring)
			if minf(box.size.x, box.size.y) < 3.5:
				continue
			for i: int in 4:
				var a: Vector2 = ring[i]
				var b: Vector2 = ring[(i + 1) % 4]
				var seg_len: float = a.distance_to(b)
				if seg_len < 0.5:
					continue
				# Sample sub-spans so gate gaps in the middle are not counted as solid fence.
				var steps: int = maxi(ceili(seg_len / 2.0), 1)
				var run_start: int = -1
				var run_style: String = ""
				for s: int in steps + 1:
					var style: String = ""
					if s < steps:
						var mid: Vector2 = a.lerp(b, (s + 0.5) / steps)
						if _near_cell_point(solid_cells, mid, 4.0, 0.45):
							style = "wall"
						elif _near_cell_point(hedge_cells, mid, 4.0, 0.9):
							style = "hedge"
					if style != "" and run_start < 0:
						run_start = s
						run_style = style
					elif style == "" and run_start >= 0:
						var pa: Vector2 = a.lerp(b, float(run_start) / steps)
						var pb: Vector2 = a.lerp(b, float(s) / steps)
						var ga: float = map.ground_at(pa)
						var gb: float = map.ground_at(pb)
						fences.append({
							"id": "fence_%d" % fence_idx,
							"a": pa,
							"b": pb,
							"thick": 0.16 if run_style == "wall" else 0.45,
							"min_y": minf(ga, gb) - 0.15,
							"max_y": maxf(ga, gb) + TownYards.HIGH,
							"house_index": b_idx,
							"style": run_style,
						})
						fence_idx += 1
						run_start = -1
	return fences


static func _mesh_vertex_cells(root_node: Node, names: Array[String]) -> Dictionary:
	var cells: Dictionary = {}
	for n: String in names:
		var mi := root_node.get_node_or_null(NodePath(n)) as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for surf: int in mi.mesh.get_surface_count():
			var arrays: Array = mi.mesh.surface_get_arrays(surf)
			if arrays.is_empty():
				continue
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for v: Vector3 in verts:
				var k := _cell_key(v.x, v.z, 4.0)
				if not cells.has(k):
					cells[k] = []
				var arr: Array = cells[k]
				if arr.size() < 64:
					arr.append(Vector2(v.x, v.z))
	return cells


static func _near_cell_point(cells: Dictionary, pt: Vector2, cell_size: float, radius: float) -> bool:
	var r2: float = radius * radius
	var ck := _cell_key(pt.x, pt.y, cell_size)
	for dx: int in [-1, 0, 1]:
		for dz: int in [-1, 0, 1]:
			var arr: Array = cells.get(ck + Vector2i(dx, dz), [])
			for other: Vector2 in arr:
				if pt.distance_squared_to(other) <= r2:
					return true
	return false


# --- Check a: floating or sunken items ---

static func check_float_or_sink(world: Dictionary) -> Array[Dictionary]:
	var faults: Array[Dictionary] = []
	var height_at: Callable = world["height_at"]
	var building_list: Array = world["buildings"]
	var dropped: Dictionary = world.get("dropped_a", {})
	var drop_count := func(key: String) -> void:
		dropped[key] = int(dropped.get(key, 0)) + 1

	for s: Dictionary in world["stalls"]:
		var ring: PackedVector2Array = s["ring"]
		var pos: Vector3 = s["pos"]
		var leg_min_y: float = float(s["min_y"])
		var seat_y: float = pos.y
		# Check ground datum (above the -0.90 m slope skirt) and verify skirt never hovers.
		var worst_gap: float = 0.0
		var worst_g: float = seat_y
		var worst_pt := Vector2(pos.x, pos.z)
		var legs_hover: bool = false
		for c: Vector2 in ring:
			var g: float = height_at.call(Vector3(c.x, 0.0, c.y))
			if leg_min_y > g + FLOAT_LIMIT:
				legs_hover = true
			var gap: float = seat_y - g
			# A leg on a stone: to the top of the stone, and the stone itself must reach the ground.
			for stone: Transform3D in world.get("stones", []):
				if Vector2(stone.origin.x, stone.origin.z).distance_to(c) < 0.45:
					var half: float = stone.basis.y.length() * 0.5
					var below: float = height_at.call(Vector3(stone.origin.x, 0.0, stone.origin.z))
					var hangs: float = maxf(stone.origin.y - half - below, 0.0)
					var short: float = seat_y - (stone.origin.y + half)
					gap = short if absf(short) > hangs else hangs
			if absf(gap) > absf(worst_gap):
				worst_gap = gap
				worst_g = g
				worst_pt = c
		if absf(worst_gap) > FLOAT_LIMIT:
			faults.append(_fault("a_float_or_sink", s["id"], pos.x, pos.z, absf(worst_gap), {
				"item": "stall",
				"mode": "legs_float" if legs_hover else ("slope_high" if worst_gap > 0.0 else "table_sunk"),
				"seat_y": snappedf(seat_y, 0.001),
				"leg_min_y": snappedf(leg_min_y, 0.001),
				"ground_y": snappedf(worst_g, 0.001),
				"signed_gap": snappedf(worst_gap, 0.001),
				"corner_x": snappedf(worst_pt.x, 0.01),
				"corner_z": snappedf(worst_pt.y, 0.01),
			}))

	for st: Dictionary in world["stands"]:
		_check_corners_height(faults, st["id"], st["kind"], st["pos"], st["ring"], st["min_y"], height_at)

	for p: Dictionary in world["poles"]:
		var pos: Vector3 = p["pos"]
		var g: float = height_at.call(pos)
		# Power poles (-0.4 m) and service signs (-0.2 m) intentionally bury footings below pos.y.
		var datum_y: float = pos.y if float(p["local_min_y"]) < 0.0 else float(p["min_y"])
		var gap: float = datum_y - g
		if float(p["min_y"]) < g - FLOAT_LIMIT and absf(gap) <= FLOAT_LIMIT:
			drop_count.call("pole_buried_footing")
		elif absf(gap) > FLOAT_LIMIT:
			faults.append(_fault("a_float_or_sink", p["id"], pos.x, pos.z, absf(gap), {
				"item": p["kind"],
				"mode": "float" if gap > 0.0 else "sink",
				"datum_y": snappedf(datum_y, 0.001),
				"min_y": snappedf(float(p["min_y"]), 0.001),
				"ground_y": snappedf(g, 0.001),
				"signed_gap": snappedf(gap, 0.001),
			}))

	for pl: Dictionary in world["plants"]:
		if pl["category"] in SMALL_CATEGORIES:
			continue
		var pos: Vector3 = pl["pos"]
		var r: float = float(pl["foot_radius"])
		var corners: PackedVector2Array = PackedVector2Array([
			Vector2(pos.x - r, pos.z - r),
			Vector2(pos.x + r, pos.z - r),
			Vector2(pos.x + r, pos.z + r),
			Vector2(pos.x - r, pos.z + r),
		])
		# TownYards._plant sets origin 0.05 m into the ground; meshes also carry roots below y=0.
		var collar_y: float = pos.y + 0.05
		var root_y: float = float(pl["min_y"])
		var worst_gap: float = 0.0
		var worst_g: float = collar_y
		var worst_pt := Vector2(pos.x, pos.z)
		var roots_exposed: bool = false
		for c: Vector2 in corners:
			var g: float = height_at.call(Vector3(c.x, 0.0, c.y))
			if root_y > g + FLOAT_LIMIT:
				roots_exposed = true
			var gap: float = collar_y - g
			if absf(gap) > absf(worst_gap):
				worst_gap = gap
				worst_g = g
				worst_pt = c
		if absf(worst_gap) <= FLOAT_LIMIT and root_y < worst_g - FLOAT_LIMIT:
			drop_count.call("plant_roots")
		elif absf(worst_gap) > FLOAT_LIMIT:
			faults.append(_fault("a_float_or_sink", pl["id"], pos.x, pos.z, absf(worst_gap), {
				"item": "plant:" + String(pl["kind"]),
				"mode": "roots_exposed" if roots_exposed else ("slope_float" if worst_gap > 0.0 else "sink"),
				"collar_y": snappedf(collar_y, 0.001),
				"root_y": snappedf(root_y, 0.001),
				"ground_y": snappedf(worst_g, 0.001),
				"signed_gap": snappedf(worst_gap, 0.001),
				"corner_x": snappedf(worst_pt.x, 0.01),
				"corner_z": snappedf(worst_pt.y, 0.01),
			}))

	for f: Dictionary in world["fences"]:
		if String(f["style"]) == "hedge":
			drop_count.call("fence_hedge_checked_as_plants")
			continue
		var a: Vector2 = f["a"]
		var b: Vector2 = f["b"]
		var ga: float = height_at.call(Vector3(a.x, 0.0, a.y))
		var gb: float = height_at.call(Vector3(b.x, 0.0, b.y))
		# Wall footings intentionally sit 0.15 m under each local 2.4 m segment's lower end.
		var raw_slope: float = absf(float(f["min_y"]) - maxf(ga, gb))
		if raw_slope > FLOAT_LIMIT:
			drop_count.call("fence_wall_footing_and_slope")

	for t: Dictionary in world["tanks"]:
		var b_idx: int = int(t["building_index"])
		if b_idx < 0 or b_idx >= building_list.size():
			continue
		var roof_y: float = float((building_list[b_idx] as Dictionary)["roof_y"])
		var gap: float = float(t["min_y"]) - roof_y
		if absf(gap) > FLOAT_LIMIT:
			var pos: Vector3 = t["pos"]
			faults.append(_fault("a_float_or_sink", t["id"], pos.x, pos.z, absf(gap), {
				"item": "roof_tank",
				"mode": "float" if gap > 0.0 else "sink",
				"min_y": snappedf(float(t["min_y"]), 0.001),
				"roof_y": snappedf(roof_y, 0.001),
				"signed_gap": snappedf(gap, 0.001),
				"building": "house_%d" % b_idx,
			}))

	world["dropped_a"] = dropped
	_sort_worst(faults)
	return faults


static func _check_corners_height(faults: Array[Dictionary], item_id: String, item_kind: String, pos: Vector3, corners: PackedVector2Array, low_y: float, height_at: Callable) -> void:
	var worst_gap: float = 0.0
	var worst_g: float = 0.0
	var worst_pt := Vector2(pos.x, pos.z)
	for c: Vector2 in corners:
		var g: float = height_at.call(Vector3(c.x, 0.0, c.y))
		var gap: float = low_y - g
		if absf(gap) > absf(worst_gap):
			worst_gap = gap
			worst_g = g
			worst_pt = c
	if absf(worst_gap) > FLOAT_LIMIT:
		faults.append(_fault("a_float_or_sink", item_id, pos.x, pos.z, absf(worst_gap), {
			"item": item_kind,
			"mode": "float" if worst_gap > 0.0 else "sink",
			"min_y": snappedf(low_y, 0.001),
			"ground_y": snappedf(worst_g, 0.001),
			"signed_gap": snappedf(worst_gap, 0.001),
			"corner_x": snappedf(worst_pt.x, 0.01),
			"corner_z": snappedf(worst_pt.y, 0.01),
		}))


# --- Check b: overlapping items ---

static func check_overlaps(world: Dictionary) -> Array[Dictionary]:
	var faults: Array[Dictionary] = []
	var buildings: Array = world["buildings"]
	var stalls: Array = world["stalls"]
	var plants: Array = world["plants"]
	var poles: Array = world["poles"]
	var tanks: Array = world["tanks"]
	var fences: Array = world["fences"]

	var b_grid: Dictionary = world.get("building_grid", _index_boxes(buildings))
	var s_grid: Dictionary = _index_boxes(stalls)
	var p_grid: Dictionary = _index_circles(plants, "foot_radius")
	var pole_grid: Dictionary = _index_circles(poles, "radius")

	# Houses vs houses.
	for i: int in buildings.size():
		var a: Dictionary = buildings[i]
		for j: int in _candidates_for_box(b_grid, a["box"]):
			if j <= i:
				continue
			var b: Dictionary = buildings[j]
			if not _y_overlap(a["min_y"], a["max_y"], b["min_y"], b["max_y"]):
				continue
			var depth: float = _poly_overlap_depth(a["ring"], b["ring"], a["box"], b["box"])
			if depth > OVERLAP_LIMIT:
				var mid: Vector2 = _box_overlap_center(a["box"], b["box"])
				faults.append(_fault("b_overlaps", "%s__%s" % [a["id"], b["id"]], mid.x, mid.y, depth, {
					"a": a["id"], "b": b["id"], "pair": "house-house",
				}))

	# Stalls vs houses, stalls, trees, poles, fences.
	for i: int in stalls.size():
		var s: Dictionary = stalls[i]
		for j: int in _candidates_for_box(b_grid, s["box"]):
			var h: Dictionary = buildings[j]
			if not _y_overlap(s["min_y"], s["max_y"], h["min_y"], h["max_y"]):
				continue
			var d: float = _poly_overlap_depth(s["ring"], h["ring"], s["box"], h["box"])
			if d > OVERLAP_LIMIT:
				faults.append(_fault("b_overlaps", "%s__%s" % [s["id"], h["id"]], s["pos"].x, s["pos"].z, d, {
					"a": s["id"], "b": h["id"], "pair": "stall-house",
				}))
		for j: int in _candidates_for_box(s_grid, s["box"]):
			if j <= i:
				continue
			var s2: Dictionary = stalls[j]
			if not _y_overlap(s["min_y"], s["max_y"], s2["min_y"], s2["max_y"]):
				continue
			var d: float = _poly_overlap_depth(s["ring"], s2["ring"], s["box"], s2["box"])
			if d > OVERLAP_LIMIT:
				faults.append(_fault("b_overlaps", "%s__%s" % [s["id"], s2["id"]], (s["pos"].x + s2["pos"].x) * 0.5, (s["pos"].z + s2["pos"].z) * 0.5, d, {
					"a": s["id"], "b": s2["id"], "pair": "stall-stall",
				}))
		for j: int in _candidates_for_box(p_grid, s["box"]):
			var pl: Dictionary = plants[j]
			if not (pl["category"] in TREE_CATEGORIES):
				continue
			if not _y_overlap(s["min_y"], s["max_y"], pl["min_y"], pl["max_y"]):
				continue
			var d: float = _circle_poly_depth(Vector2(pl["pos"].x, pl["pos"].z), pl["foot_radius"], s["ring"])
			if d > OVERLAP_LIMIT:
				faults.append(_fault("b_overlaps", "%s__%s" % [s["id"], pl["id"]], pl["pos"].x, pl["pos"].z, d, {
					"a": s["id"], "b": pl["id"], "pair": "stall-tree",
				}))
		for j: int in _candidates_for_box(pole_grid, s["box"]):
			var po: Dictionary = poles[j]
			if not _y_overlap(s["min_y"], s["max_y"], po["min_y"], po["max_y"]):
				continue
			var d: float = _circle_poly_depth(Vector2(po["pos"].x, po["pos"].z), po["radius"], s["ring"])
			if d > OVERLAP_LIMIT:
				faults.append(_fault("b_overlaps", "%s__%s" % [s["id"], po["id"]], po["pos"].x, po["pos"].z, d, {
					"a": s["id"], "b": po["id"], "pair": "stall-pole",
				}))

	# Trees vs houses, trees, poles.
	for i: int in plants.size():
		var pl: Dictionary = plants[i]
		if not (pl["category"] in TREE_CATEGORIES) or String(pl["kind"]) == "hedge":
			continue
		var c := Vector2(pl["pos"].x, pl["pos"].z)
		var r: float = float(pl["foot_radius"])
		var pbox := Rect2(c - Vector2(r, r), Vector2(r * 2.0, r * 2.0))
		for j: int in _candidates_for_box(b_grid, pbox):
			var h: Dictionary = buildings[j]
			if not _y_overlap(pl["min_y"], pl["max_y"], h["min_y"], h["max_y"]):
				continue
			var d: float = _circle_poly_depth(c, r, h["ring"])
			if d > OVERLAP_LIMIT:
				faults.append(_fault("b_overlaps", "%s__%s" % [pl["id"], h["id"]], c.x, c.y, d, {
					"a": pl["id"], "b": h["id"], "pair": "tree-house",
				}))
		for j: int in _candidates_for_box(p_grid, pbox):
			if j <= i:
				continue
			var pl2: Dictionary = plants[j]
			if not (pl2["category"] in TREE_CATEGORIES) or String(pl2["kind"]) == "hedge":
				continue
			if not _y_overlap(pl["min_y"], pl["max_y"], pl2["min_y"], pl2["max_y"]):
				continue
			var c2 := Vector2(pl2["pos"].x, pl2["pos"].z)
			var d: float = r + float(pl2["foot_radius"]) - c.distance_to(c2)
			if d > OVERLAP_LIMIT:
				faults.append(_fault("b_overlaps", "%s__%s" % [pl["id"], pl2["id"]], (c.x + c2.x) * 0.5, (c.y + c2.y) * 0.5, d, {
					"a": pl["id"], "b": pl2["id"], "pair": "tree-tree",
				}))
		for j: int in _candidates_for_box(pole_grid, pbox):
			var po: Dictionary = poles[j]
			var pc := Vector2(po["pos"].x, po["pos"].z)
			var d: float = r + float(po["radius"]) - c.distance_to(pc)
			if d > OVERLAP_LIMIT:
				faults.append(_fault("b_overlaps", "%s__%s" % [pl["id"], po["id"]], pc.x, pc.y, d, {
					"a": pl["id"], "b": po["id"], "pair": "tree-pole",
				}))

	# Poles vs houses and poles.
	for i: int in poles.size():
		var po: Dictionary = poles[i]
		var c := Vector2(po["pos"].x, po["pos"].z)
		var r: float = float(po["radius"])
		var pbox := Rect2(c - Vector2(r, r), Vector2(r * 2.0, r * 2.0))
		for j: int in _candidates_for_box(b_grid, pbox):
			var h: Dictionary = buildings[j]
			var d: float = _circle_poly_depth(c, r, h["ring"])
			if d > OVERLAP_LIMIT:
				faults.append(_fault("b_overlaps", "%s__%s" % [po["id"], h["id"]], c.x, c.y, d, {
					"a": po["id"], "b": h["id"], "pair": "pole-house",
				}))
		for j: int in _candidates_for_box(pole_grid, pbox):
			if j <= i:
				continue
			var po2: Dictionary = poles[j]
			var c2 := Vector2(po2["pos"].x, po2["pos"].z)
			var d: float = r + float(po2["radius"]) - c.distance_to(c2)
			if d > OVERLAP_LIMIT:
				faults.append(_fault("b_overlaps", "%s__%s" % [po["id"], po2["id"]], (c.x + c2.x) * 0.5, (c.y + c2.y) * 0.5, d, {
					"a": po["id"], "b": po2["id"], "pair": "pole-pole",
				}))

	# Fences vs other houses, stalls, trees, poles.
	for f: Dictionary in fences:
		var fa: Vector2 = f["a"]
		var fb: Vector2 = f["b"]
		var thick: float = float(f["thick"])
		var fbox := Rect2(fa, Vector2.ZERO).expand(fb).grow(thick + 1.0)
		var own: int = int(f["house_index"])
		for j: int in _candidates_for_box(b_grid, fbox):
			if j == own:
				continue
			var h: Dictionary = buildings[j]
			if not _y_overlap(f["min_y"], f["max_y"], h["min_y"], h["max_y"]):
				continue
			var d: float = _seg_poly_depth(fa, fb, thick, h["ring"])
			if d > OVERLAP_LIMIT:
				var mid: Vector2 = (fa + fb) * 0.5
				faults.append(_fault("b_overlaps", "%s__%s" % [f["id"], h["id"]], mid.x, mid.y, d, {
					"a": f["id"], "b": h["id"], "pair": "fence-house",
				}))
		for j: int in _candidates_for_box(s_grid, fbox):
			var s: Dictionary = stalls[j]
			var d: float = _seg_poly_depth(fa, fb, thick, s["ring"])
			if d > OVERLAP_LIMIT:
				faults.append(_fault("b_overlaps", "%s__%s" % [f["id"], s["id"]], s["pos"].x, s["pos"].z, d, {
					"a": f["id"], "b": s["id"], "pair": "fence-stall",
				}))
		for j: int in _candidates_for_box(p_grid, fbox):
			var pl: Dictionary = plants[j]
			if not (pl["category"] in TREE_CATEGORIES) or String(pl["kind"]) == "hedge":
				continue
			var pc := Vector2(pl["pos"].x, pl["pos"].z)
			var dist: float = Geometry2D.get_closest_point_to_segment(pc, fa, fb).distance_to(pc)
			var d: float = float(pl["foot_radius"]) + thick - dist
			if d > OVERLAP_LIMIT:
				faults.append(_fault("b_overlaps", "%s__%s" % [f["id"], pl["id"]], pc.x, pc.y, d, {
					"a": f["id"], "b": pl["id"], "pair": "fence-tree",
				}))
		for j: int in _candidates_for_box(pole_grid, fbox):
			var po: Dictionary = poles[j]
			var pc := Vector2(po["pos"].x, po["pos"].z)
			var dist: float = Geometry2D.get_closest_point_to_segment(pc, fa, fb).distance_to(pc)
			var d: float = float(po["radius"]) + thick - dist
			if d > OVERLAP_LIMIT:
				faults.append(_fault("b_overlaps", "%s__%s" % [f["id"], po["id"]], pc.x, pc.y, d, {
					"a": f["id"], "b": po["id"], "pair": "fence-pole",
				}))

	# Tanks vs tanks or other buildings at the same height.
	var tank_grid: Dictionary = _index_circles(tanks, "radius")
	for i: int in tanks.size():
		var t: Dictionary = tanks[i]
		var c := Vector2(t["pos"].x, t["pos"].z)
		var r: float = float(t["radius"])
		var tbox := Rect2(c - Vector2(r, r), Vector2(r * 2.0, r * 2.0))
		for j: int in _candidates_for_box(tank_grid, tbox):
			if j <= i:
				continue
			var t2: Dictionary = tanks[j]
			if not _y_overlap(t["min_y"], t["max_y"], t2["min_y"], t2["max_y"]):
				continue
			var d: float = r + float(t2["radius"]) - c.distance_to(Vector2(t2["pos"].x, t2["pos"].z))
			if d > OVERLAP_LIMIT:
				faults.append(_fault("b_overlaps", "%s__%s" % [t["id"], t2["id"]], c.x, c.y, d, {
					"a": t["id"], "b": t2["id"], "pair": "tank-tank",
				}))
		for j: int in _candidates_for_box(b_grid, tbox):
			if j == int(t["building_index"]):
				continue
			var h: Dictionary = buildings[j]
			if not _y_overlap(t["min_y"], t["max_y"], h["min_y"], h["max_y"]):
				continue
			var d: float = _circle_poly_depth(c, r, h["ring"])
			if d > OVERLAP_LIMIT:
				faults.append(_fault("b_overlaps", "%s__%s" % [t["id"], h["id"]], c.x, c.y, d, {
					"a": t["id"], "b": h["id"], "pair": "tank-house",
				}))

	_sort_worst(faults)
	return faults


# --- Check c: items blocking road or narrowing pavement below 1.2 m ---

static func check_blocked_paths(world: Dictionary) -> Array[Dictionary]:
	var faults: Array[Dictionary] = []
	var road_clr: Callable = world["road_clearance"]
	var street_clr: Callable = world["street_clearance"]
	var on_pave: Callable = world["on_pavement"]
	var buildings: Array = world["buildings"]
	var b_grid: Dictionary = world.get("building_grid", _index_boxes(buildings))
	var street_grid: Dictionary = _index_streets(world["streets"])

	var items: Array[Dictionary] = []
	for po: Dictionary in world["poles"]:
		items.append({"id": po["id"], "kind": po["kind"], "pos": po["pos"], "radius": po["radius"]})
	for pl: Dictionary in world["plants"]:
		if pl["category"] in TREE_CATEGORIES:
			items.append({"id": pl["id"], "kind": "plant:" + String(pl["kind"]), "pos": pl["pos"], "radius": pl["foot_radius"]})
	for s: Dictionary in world["stalls"]:
		items.append({"id": s["id"], "kind": "stall", "pos": s["pos"], "radius": minf(MarketStall.SIZE.x, MarketStall.SIZE.y) * 0.5})
	for f: Dictionary in world["fences"]:
		var fa: Vector2 = f["a"]
		var fb: Vector2 = f["b"]
		var steps: int = maxi(ceili(fa.distance_to(fb) / 2.5), 1)
		for k: int in steps:
			var m: Vector2 = fa.lerp(fb, (k + 0.5) / steps)
			items.append({"id": "%s_p%d" % [f["id"], k], "kind": "fence:" + String(f["style"]), "pos": Vector3(m.x, 0.0, m.y), "radius": f["thick"]})

	for it: Dictionary in items:
		var pos: Vector3 = it["pos"]
		var r: float = float(it["radius"])
		var rc: float = road_clr.call(pos)
		if rc < -0.02:
			faults.append(_fault("c_blocked_paths", it["id"], pos.x, pos.z, WALK_MIN + (-rc) + r, {
				"item": it["kind"], "where": "road", "road_depth": snappedf(-rc, 0.01), "free_m": 0.0,
			}))
			continue
		if not on_pave.call(pos):
			continue
		var across: Vector2 = _street_normal_at(Vector2(pos.x, pos.z), world["streets"], street_grid)
		var g_pos: float = _probe_pavement_room(Vector2(pos.x, pos.z), across, r, road_clr, street_clr, buildings, b_grid)
		var g_neg: float = _probe_pavement_room(Vector2(pos.x, pos.z), -across, r, road_clr, street_clr, buildings, b_grid)
		var free_m: float = maxf(g_pos, g_neg)
		if free_m < WALK_MIN:
			faults.append(_fault("c_blocked_paths", it["id"], pos.x, pos.z, WALK_MIN - free_m, {
				"item": it["kind"], "where": "pavement", "free_m": snappedf(free_m, 0.01), "left_m": snappedf(g_pos, 0.01), "right_m": snappedf(g_neg, 0.01),
			}))

	_sort_worst(faults)
	return faults


static func _probe_pavement_room(start: Vector2, dir: Vector2, r: float, road_clr: Callable, street_clr: Callable, buildings: Array, b_grid: Dictionary) -> float:
	var dist: float = r
	while dist < 6.0:
		var next_d: float = dist + 0.1
		var pt: Vector2 = start + dir * next_d
		var p3 := Vector3(pt.x, 0.0, pt.y)
		if road_clr.call(p3) <= 0.0 or street_clr.call(p3) >= 0.0:
			break
		if _house_at_indexed(pt, buildings, b_grid) >= 0:
			break
		dist = next_d
	return maxf(dist - r, 0.0)


# --- Check d: doors blocked within 1.5 m or step higher than 0.35 m ---

static func check_doors(world: Dictionary) -> Array[Dictionary]:
	var faults: Array[Dictionary] = []
	var height_at: Callable = world["height_at"]
	var buildings: Array = world["buildings"]
	var stalls: Array = world["stalls"]
	var plants: Array = world["plants"]
	var poles: Array = world["poles"]
	var fences: Array = world["fences"]
	var stands: Array = world["stands"]
	var b_grid: Dictionary = world.get("building_grid", _index_boxes(buildings))
	var s_grid: Dictionary = _index_boxes(stalls)
	var p_grid: Dictionary = _index_circles(plants, "foot_radius")
	var pole_grid: Dictionary = _index_circles(poles, "radius")
	var st_grid: Dictionary = _index_boxes(stands)

	for d: Dictionary in world["doors"]:
		var wall: Vector2 = d["wall"]
		var out: Vector2 = d["out"]
		var reach: float = float(d["reach"])
		var floor_y: float = float(d["floor_y"])
		var own: int = int(d["building_index"])
		var entry: Vector2 = wall + out * reach
		var out_sample: Vector2 = entry + out * 0.6
		var g_out: float = height_at.call(Vector3(out_sample.x, 0.0, out_sample.y))
		# Measure real built steps (0.18 m rise, 0.30 m tread) instead of guessing from veranda reach.
		var raw_step: float = floor_y - g_out
		var step: float = raw_step
		var built: int = int(d.get("step_count", 0))
		if built > 0 and raw_step > STEP_MAX:
			var far_pt: Vector2 = entry + out * (0.3 * built + 0.3)
			var g_far: float = height_at.call(Vector3(far_pt.x, 0.0, far_pt.y))
			var leftover: float = (floor_y - 0.18 * built) - g_far
			step = maxf(leftover, 0.18)
		if absf(step) > STEP_MAX:
			faults.append(_fault("d_doors", "%s_step" % d["id"], entry.x, entry.y, absf(step) - STEP_MAX, {
				"door": d["name"], "door_kind": d["kind"], "issue": "step",
				"step_m": snappedf(step, 0.01), "floor_y": snappedf(floor_y, 0.01), "ground_y": snappedf(g_out, 0.01),
				"has_veranda": reach > 0.0,
			}))
		# Check blocking corridor in front of the door / veranda up to DOOR_CLEAR m.
		var side: Vector2 = out.orthogonal()
		var box := Rect2(entry, Vector2.ZERO).expand(entry + out * DOOR_CLEAR).grow(1.2)
		var closest: float = DOOR_CLEAR + 1.0
		var blocker: String = ""
		for j: int in _candidates_for_box(b_grid, box):
			if j == own:
				continue
			var hit_d: float = _corridor_dist_poly(entry, out, side, DOOR_CLEAR, 0.55, (buildings[j] as Dictionary)["ring"])
			if hit_d < closest:
				closest = hit_d
				blocker = (buildings[j] as Dictionary)["id"]
		for j: int in _candidates_for_box(s_grid, box):
			var hit_d: float = _corridor_dist_poly(entry, out, side, DOOR_CLEAR, 0.55, (stalls[j] as Dictionary)["ring"])
			if hit_d < closest:
				closest = hit_d
				blocker = (stalls[j] as Dictionary)["id"]
		for j: int in _candidates_for_box(st_grid, box):
			var hit_d: float = _corridor_dist_poly(entry, out, side, DOOR_CLEAR, 0.55, (stands[j] as Dictionary)["ring"])
			if hit_d < closest:
				closest = hit_d
				blocker = (stands[j] as Dictionary)["id"]
		for j: int in _candidates_for_box(p_grid, box):
			var pl: Dictionary = plants[j]
			if not (pl["category"] in TREE_CATEGORIES):
				continue
			var hit_d: float = _corridor_dist_circle(entry, out, side, DOOR_CLEAR, 0.55, Vector2(pl["pos"].x, pl["pos"].z), pl["foot_radius"])
			if hit_d < closest:
				closest = hit_d
				blocker = pl["id"]
		for j: int in _candidates_for_box(pole_grid, box):
			var po: Dictionary = poles[j]
			var hit_d: float = _corridor_dist_circle(entry, out, side, DOOR_CLEAR, 0.55, Vector2(po["pos"].x, po["pos"].z), po["radius"])
			if hit_d < closest:
				closest = hit_d
				blocker = po["id"]
		for f: Dictionary in fences:
			if int(f["house_index"]) == own:
				continue
			var fbox := Rect2(f["a"], Vector2.ZERO).expand(f["b"]).grow(f["thick"])
			if not box.intersects(fbox):
				continue
			var fa: Vector2 = f["a"]
			var fb: Vector2 = f["b"]
			var steps: int = maxi(ceili(fa.distance_to(fb) / 0.5), 1)
			for k: int in steps + 1:
				var fp: Vector2 = fa.lerp(fb, float(k) / steps)
				var hit_d: float = _corridor_dist_circle(entry, out, side, DOOR_CLEAR, 0.55, fp, f["thick"])
				if hit_d < closest:
					closest = hit_d
					blocker = f["id"]
		if closest < DOOR_CLEAR:
			faults.append(_fault("d_doors", "%s_blocked" % d["id"], entry.x, entry.y, DOOR_CLEAR - closest, {
				"door": d["name"], "door_kind": d["kind"], "issue": "blocked",
				"dist_m": snappedf(closest, 0.01), "blocker": blocker,
			}))

	_sort_worst(faults)
	return faults


static func _corridor_dist_circle(origin: Vector2, out: Vector2, side: Vector2, max_d: float, half_w: float, center: Vector2, radius: float) -> float:
	var rel: Vector2 = center - origin
	var ahead: float = rel.dot(out)
	var across: float = absf(rel.dot(side))
	if ahead < -radius or ahead - radius > max_d:
		return max_d + 1.0
	if across > half_w + radius:
		return max_d + 1.0
	return maxf(ahead - radius, 0.0)


static func _corridor_dist_poly(origin: Vector2, out: Vector2, side: Vector2, max_d: float, half_w: float, ring: PackedVector2Array) -> float:
	var best: float = max_d + 1.0
	for s: int in 7:
		var t: float = float(s) / 6.0 * max_d
		var base: Vector2 = origin + out * t
		for w: float in [-half_w, 0.0, half_w]:
			if Geometry2D.is_point_in_polygon(base + side * w, ring):
				return t
	for c: Vector2 in ring:
		var d: float = _corridor_dist_circle(origin, out, side, max_d, half_w, c, 0.0)
		best = minf(best, d)
	return best


# --- Check e: passers' ways through walls, stalls or water ---

static func check_passers_ways(world: Dictionary) -> Array[Dictionary]:
	var faults: Array[Dictionary] = []
	var buildings: Array = world["buildings"]
	var stalls: Array = world["stalls"]
	var water_depth: Callable = world["water_depth"]
	var b_grid: Dictionary = world.get("building_grid", _index_boxes(buildings))
	var s_grid: Dictionary = _index_boxes(stalls)
	var ways: Array = world["ways"]

	for wi: int in ways.size():
		var pts: PackedVector3Array = ways[wi]
		var run_reason: String = ""
		var run_target: String = ""
		var run_len: float = 0.0
		var run_mid := Vector2.ZERO
		for n: int in range(1, pts.size()):
			var a: Vector3 = pts[n - 1]
			var b: Vector3 = pts[n]
			var seg_len: float = a.distance_to(b)
			var samples: int = maxi(ceili(seg_len / 0.5), 1)
			var step_len: float = seg_len / samples
			for s: int in samples:
				var pt: Vector3 = a.lerp(b, (s + 0.5) / samples)
				var flat := Vector2(pt.x, pt.z)
				var reason: String = ""
				var target: String = ""
				var b_idx: int = _house_at_indexed(flat, buildings, b_grid)
				if b_idx >= 0:
					reason = "wall"
					target = (buildings[b_idx] as Dictionary)["id"]
				else:
					var st_idx: int = _poly_at_indexed(flat, stalls, s_grid)
					if st_idx >= 0:
						reason = "stall"
						target = (stalls[st_idx] as Dictionary)["id"]
					elif water_depth.call(pt) > 0.0:
						reason = "water"
						target = "lake"
				if reason != "" and reason == run_reason and target == run_target:
					run_len += step_len
				else:
					if run_reason != "":
						faults.append(_fault("e_passers_ways", "way_%d_%s_%s" % [wi, run_reason, run_target], run_mid.x, run_mid.y, run_len, {
							"way": wi, "obstacle": run_reason, "target": run_target, "length_m": snappedf(run_len, 0.01),
						}))
					run_reason = reason
					run_target = target
					run_len = step_len if reason != "" else 0.0
					run_mid = flat
		if run_reason != "":
			faults.append(_fault("e_passers_ways", "way_%d_%s_%s" % [wi, run_reason, run_target], run_mid.x, run_mid.y, run_len, {
				"way": wi, "obstacle": run_reason, "target": run_target, "length_m": snappedf(run_len, 0.01),
			}))

	_sort_worst(faults)
	return faults


# --- Check f: long empty stretches on pavements ---

static func check_empty_stretches(world: Dictionary) -> Array[Dictionary]:
	var pois: Array[Vector2] = []
	for p: Vector3 in world["people"]:
		pois.append(Vector2(p.x, p.z))
	for s: Dictionary in world["stalls"]:
		pois.append(Vector2(s["pos"].x, s["pos"].z))
	for pl: Dictionary in world["plants"]:
		if pl["category"] in TREE_CATEGORIES:
			pois.append(Vector2(pl["pos"].x, pl["pos"].z))
	for d: Dictionary in world["doors"]:
		var entry: Vector2 = (d["wall"] as Vector2) + (d["out"] as Vector2) * float(d["reach"])
		pois.append(entry)

	var poi_grid: Dictionary = {}
	for pt: Vector2 in pois:
		var k := _cell_key(pt.x, pt.y, EMPTY_RADIUS)
		if not poi_grid.has(k):
			poi_grid[k] = []
		(poi_grid[k] as Array).append(pt)

	var raw: Array[Dictionary] = []
	for sample: Dictionary in world["pavement_samples"]:
		var pos: Vector3 = sample["pos"]
		var flat := Vector2(pos.x, pos.z)
		var nearest: float = _nearest_in_grid(poi_grid, flat, EMPTY_RADIUS, 160.0)
		if nearest > EMPTY_RADIUS:
			raw.append({"pt": flat, "dist": nearest})

	# Keep only the worst point within each 24 m neighbourhood so one empty block reports once.
	raw.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["dist"]) > float(b["dist"]))
	var faults: Array[Dictionary] = []
	var used_grid: Dictionary = {}
	for item: Dictionary in raw:
		var pt: Vector2 = item["pt"]
		if _near_cell_point(used_grid, pt, 24.0, 24.0):
			continue
		var k := _cell_key(pt.x, pt.y, 24.0)
		if not used_grid.has(k):
			used_grid[k] = []
		(used_grid[k] as Array).append(pt)
		faults.append(_fault("f_empty_stretches", "empty_%d_%d" % [roundi(pt.x), roundi(pt.y)], pt.x, pt.y, float(item["dist"]), {
			"nearest_poi_m": snappedf(float(item["dist"]), 0.1),
		}))

	_sort_worst(faults)
	return faults


static func _nearest_in_grid(grid: Dictionary, pt: Vector2, cell_size: float, cap: float) -> float:
	var ck := _cell_key(pt.x, pt.y, cell_size)
	var best_sq: float = cap * cap
	for ring_r: int in range(0, ceili(cap / cell_size) + 1):
		for dx: int in range(-ring_r, ring_r + 1):
			for dz: int in range(-ring_r, ring_r + 1):
				if ring_r > 0 and maxi(absi(dx), absi(dz)) != ring_r:
					continue
				var arr: Array = grid.get(ck + Vector2i(dx, dz), [])
				for p: Vector2 in arr:
					var d2: float = pt.distance_squared_to(p)
					if d2 < best_sq:
						best_sq = d2
		if best_sq <= (ring_r * cell_size) * (ring_r * cell_size):
			break
	return sqrt(best_sq)


# --- Check g: street lamps farther than 60 m apart on main streets ---

static func check_lamp_gaps(world: Dictionary) -> Array[Dictionary]:
	var faults: Array[Dictionary] = []
	var lamps: Array = world["lamps"]
	if lamps.is_empty():
		return faults
	var lamp_grid: Dictionary = {}
	for xf: Transform3D in lamps:
		var pt := Vector2(xf.origin.x, xf.origin.z)
		var k := _cell_key(pt.x, pt.y, 24.0)
		if not lamp_grid.has(k):
			lamp_grid[k] = []
		(lamp_grid[k] as Array).append(pt)
	var streets: Array = world["streets"]
	for si: int in streets.size():
		var st: Dictionary = streets[si]
		if not (String(st["kind"]) in MAIN_KINDS) or bool(st.get("bridge", false)):
			continue
		var line: Array = st["line"]
		var max_off: float = float(st["width"]) * 0.5 + 4.5
		var marks: PackedFloat32Array = PackedFloat32Array()
		var cum: float = 0.0
		var seg_pts: Array[Vector2] = []
		var seg_cum: PackedFloat32Array = PackedFloat32Array()
		for i: int in line.size():
			var pt := Vector2(line[i][0], line[i][1])
			if i > 0:
				cum += seg_pts[-1].distance_to(pt)
			seg_pts.append(pt)
			seg_cum.append(cum)
		if cum < LAMP_GAP_MAX:
			continue
		for i: int in range(1, seg_pts.size()):
			var a: Vector2 = seg_pts[i - 1]
			var b: Vector2 = seg_pts[i]
			var seg_len: float = a.distance_to(b)
			if seg_len < 0.01:
				continue
			var box := Rect2(a, Vector2.ZERO).expand(b).grow(max_off)
			var cmin := _cell_key(box.position.x, box.position.y, 24.0)
			var cmax := _cell_key(box.end.x, box.end.y, 24.0)
			for cx: int in range(cmin.x, cmax.x + 1):
				for cz: int in range(cmin.y, cmax.y + 1):
					for lp: Vector2 in lamp_grid.get(Vector2i(cx, cz), []):
						var cp: Vector2 = Geometry2D.get_closest_point_to_segment(lp, a, b)
						if cp.distance_to(lp) <= max_off:
							marks.append(seg_cum[i - 1] + a.distance_to(cp))
		marks.sort()
		# Check start, interior gaps, and end.
		var prev: float = 0.0
		var spans: Array[Vector2] = []
		for m: float in marks:
			if m - prev > LAMP_GAP_MAX:
				spans.append(Vector2(prev, m))
			prev = m
		if cum - prev > LAMP_GAP_MAX:
			spans.append(Vector2(prev, cum))
		for sp: Vector2 in spans:
			var mid_dist: float = (sp.x + sp.y) * 0.5
			var mid_pt: Vector2 = _point_along_polyline(seg_pts, seg_cum, mid_dist)
			faults.append(_fault("g_lamp_gaps", "street_%d_gap_%d" % [si, roundi(sp.x)], mid_pt.x, mid_pt.y, sp.y - sp.x, {
				"street_kind": String(st["kind"]),
				"street_index": si,
				"gap_m": snappedf(sp.y - sp.x, 0.1),
				"from_m": snappedf(sp.x, 0.1),
				"to_m": snappedf(sp.y, 0.1),
				"street_len_m": snappedf(cum, 0.1),
			}))
	_sort_worst(faults)
	return faults


static func _point_along_polyline(pts: Array[Vector2], cum: PackedFloat32Array, d: float) -> Vector2:
	for i: int in range(1, pts.size()):
		if d <= cum[i]:
			var t: float = (d - cum[i - 1]) / maxf(cum[i] - cum[i - 1], 0.001)
			return pts[i - 1].lerp(pts[i], clampf(t, 0.0, 1.0))
	return pts[-1]


# --- Check h: same tree or stall model with the same turn side by side ---

static func check_duplicate_pairs(world: Dictionary) -> Array[Dictionary]:
	var faults: Array[Dictionary] = []
	var stalls: Array = world["stalls"]
	for i: int in stalls.size():
		var a: Dictionary = stalls[i]
		var pa := Vector2(a["pos"].x, a["pos"].z)
		for j: int in range(i + 1, stalls.size()):
			var b: Dictionary = stalls[j]
			if a["model"] != b["model"]:
				continue
			var pb := Vector2(b["pos"].x, b["pos"].z)
			var dist: float = pa.distance_to(pb)
			if dist > DUP_STALL_DIST:
				continue
			var dyaw: float = absf(angle_difference(float(a["yaw"]), float(b["yaw"])))
			if dyaw <= DUP_YAW_EPS:
				var mid: Vector2 = (pa + pb) * 0.5
				faults.append(_fault("h_duplicate_pairs", "%s__%s" % [a["id"], b["id"]], mid.x, mid.y, DUP_STALL_DIST - dist, {
					"model": a["model"], "pair_kind": "stall", "dist_m": snappedf(dist, 0.01), "dyaw_deg": snappedf(rad_to_deg(dyaw), 0.1),
				}))

	var trees: Array[Dictionary] = []
	for pl: Dictionary in world["plants"]:
		if pl["category"] in TREE_CATEGORIES and String(pl["kind"]) != "hedge":
			trees.append(pl)
	var t_grid: Dictionary = _index_circles(trees, "foot_radius", DUP_TREE_DIST)
	for i: int in trees.size():
		var a: Dictionary = trees[i]
		var pa := Vector2(a["pos"].x, a["pos"].z)
		var qbox := Rect2(pa - Vector2.ONE * DUP_TREE_DIST, Vector2.ONE * DUP_TREE_DIST * 2.0)
		for j: int in _candidates_for_box(t_grid, qbox, DUP_TREE_DIST):
			if j <= i:
				continue
			var b: Dictionary = trees[j]
			if a["kind"] != b["kind"]:
				continue
			var pb := Vector2(b["pos"].x, b["pos"].z)
			var dist: float = pa.distance_to(pb)
			if dist > DUP_TREE_DIST:
				continue
			var dyaw: float = absf(angle_difference(float(a["yaw"]), float(b["yaw"])))
			if dyaw <= DUP_YAW_EPS:
				var mid: Vector2 = (pa + pb) * 0.5
				faults.append(_fault("h_duplicate_pairs", "%s__%s" % [a["id"], b["id"]], mid.x, mid.y, DUP_TREE_DIST - dist, {
					"model": a["kind"], "pair_kind": "tree", "dist_m": snappedf(dist, 0.01), "dyaw_deg": snappedf(rad_to_deg(dyaw), 0.1),
				}))

	_sort_worst(faults)
	return faults


# --- Geometry and spatial helpers ---

static func _fault(kind: String, id: String, x: float, z: float, size: float, detail: Dictionary) -> Dictionary:
	return {
		"kind": kind,
		"id": id,
		"x": snappedf(x, 0.01),
		"z": snappedf(z, 0.01),
		"size": snappedf(size, 0.001),
		"detail": detail,
	}


static func _sort_worst(faults: Array[Dictionary]) -> void:
	faults.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["size"]) > float(b["size"]))


static func _cell_key(x: float, z: float, cell_size: float = CELL) -> Vector2i:
	return Vector2i(floori(x / cell_size), floori(z / cell_size))


static func _ring_box(ring: PackedVector2Array) -> Rect2:
	var box := Rect2(ring[0], Vector2.ZERO)
	for p: Vector2 in ring:
		box = box.expand(p)
	return box


static func _xf_rect(xf: Transform3D, half: Vector2) -> PackedVector2Array:
	var corners: PackedVector2Array = []
	for lx: float in [-half.x, half.x]:
		for lz: float in [-half.y, half.y]:
			var w: Vector3 = xf * Vector3(lx, 0.0, lz)
			corners.append(Vector2(w.x, w.z))
	# Order counter-clockwise/clockwise around the rectangle.
	return PackedVector2Array([corners[0], corners[2], corners[3], corners[1]])


static func _yaw_of(basis: Basis) -> float:
	var f: Vector3 = -basis.z
	return atan2(f.x, f.z)


static func _y_overlap(a_min: float, a_max: float, b_min: float, b_max: float) -> bool:
	return minf(a_max, b_max) - maxf(a_min, b_min) > OVERLAP_LIMIT


static func _index_boxes(items: Array, cell_size: float = CELL) -> Dictionary:
	var grid: Dictionary = {}
	for i: int in items.size():
		var box: Rect2 = (items[i] as Dictionary)["box"]
		var cmin := _cell_key(box.position.x, box.position.y, cell_size)
		var cmax := _cell_key(box.end.x, box.end.y, cell_size)
		for cx: int in range(cmin.x, cmax.x + 1):
			for cz: int in range(cmin.y, cmax.y + 1):
				var k := Vector2i(cx, cz)
				if not grid.has(k):
					grid[k] = []
				(grid[k] as Array).append(i)
	return grid


static func _index_circles(items: Array, r_key: String, cell_size: float = CELL) -> Dictionary:
	var grid: Dictionary = {}
	for i: int in items.size():
		var it: Dictionary = items[i]
		var pos: Vector3 = it["pos"]
		var r: float = float(it[r_key])
		var cmin := _cell_key(pos.x - r, pos.z - r, cell_size)
		var cmax := _cell_key(pos.x + r, pos.z + r, cell_size)
		for cx: int in range(cmin.x, cmax.x + 1):
			for cz: int in range(cmin.y, cmax.y + 1):
				var k := Vector2i(cx, cz)
				if not grid.has(k):
					grid[k] = []
				(grid[k] as Array).append(i)
	return grid


static func _candidates_for_box(grid: Dictionary, box: Rect2, cell_size: float = CELL) -> Array[int]:
	var seen: Dictionary = {}
	var cmin := _cell_key(box.position.x, box.position.y, cell_size)
	var cmax := _cell_key(box.end.x, box.end.y, cell_size)
	for cx: int in range(cmin.x, cmax.x + 1):
		for cz: int in range(cmin.y, cmax.y + 1):
			for idx: int in grid.get(Vector2i(cx, cz), []):
				seen[idx] = true
	var out: Array[int] = []
	out.assign(seen.keys())
	return out


static func _house_at_indexed(pt: Vector2, buildings: Array, b_grid: Dictionary) -> int:
	var k := _cell_key(pt.x, pt.y)
	for idx: int in b_grid.get(k, []):
		var h: Dictionary = buildings[idx]
		if (h["box"] as Rect2).has_point(pt) and Geometry2D.is_point_in_polygon(pt, h["ring"]):
			return idx
	return -1


static func _poly_at_indexed(pt: Vector2, items: Array, grid: Dictionary) -> int:
	var k := _cell_key(pt.x, pt.y)
	for idx: int in grid.get(k, []):
		var it: Dictionary = items[idx]
		if (it["box"] as Rect2).has_point(pt) and Geometry2D.is_point_in_polygon(pt, it["ring"]):
			return idx
	return -1


static func _box_overlap_center(a: Rect2, b: Rect2) -> Vector2:
	var inter: Rect2 = a.intersection(b)
	return inter.get_center() if inter.size != Vector2.ZERO else a.get_center().lerp(b.get_center(), 0.5)


static func _poly_overlap_depth(a: PackedVector2Array, b: PackedVector2Array, box_a: Rect2, box_b: Rect2) -> float:
	if not box_a.intersects(box_b):
		return 0.0
	var inter: Array[PackedVector2Array] = Geometry2D.intersect_polygons(a, b)
	if inter.is_empty():
		return 0.0
	var best: float = 0.0
	for poly: PackedVector2Array in inter:
		var area: float = _poly_area(poly)
		if area < 0.01:
			continue
		var pbox: Rect2 = _ring_box(poly)
		best = maxf(best, minf(pbox.size.x, pbox.size.y))
		# For diagonal overlaps a narrow sliver still has area / long_side depth.
		var longest: float = maxf(pbox.size.x, pbox.size.y)
		if longest > 0.01:
			best = minf(best, (area / longest) * 1.4)
	return best


static func _poly_area(poly: PackedVector2Array) -> float:
	var sum: float = 0.0
	for i: int in poly.size():
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[(i + 1) % poly.size()]
		sum += a.cross(b)
	return absf(sum) * 0.5


static func _circle_poly_depth(c: Vector2, r: float, ring: PackedVector2Array) -> float:
	var min_d: float = INF
	for i: int in ring.size():
		var cp: Vector2 = Geometry2D.get_closest_point_to_segment(c, ring[i], ring[(i + 1) % ring.size()])
		min_d = minf(min_d, cp.distance_to(c))
	if Geometry2D.is_point_in_polygon(c, ring):
		return min_d + r
	return maxf(r - min_d, 0.0)


static func _seg_poly_depth(a: Vector2, b: Vector2, thick: float, ring: PackedVector2Array) -> float:
	var steps: int = maxi(ceili(a.distance_to(b) / 0.5), 1)
	var best: float = 0.0
	for i: int in steps + 1:
		var pt: Vector2 = a.lerp(b, float(i) / steps)
		best = maxf(best, _circle_poly_depth(pt, thick, ring))
	return best


static func _index_streets(streets: Array) -> Dictionary:
	var grid: Dictionary = {}
	for i: int in streets.size():
		var st: Dictionary = streets[i]
		var line: Array = st["line"]
		var pad: float = float(st["width"]) * 0.5 + float(st.get("walk", 2.0)) + 4.0
		for n: int in range(1, line.size()):
			var a := Vector2(line[n - 1][0], line[n - 1][1])
			var b := Vector2(line[n][0], line[n][1])
			var box := Rect2(a, Vector2.ZERO).expand(b).grow(pad)
			var cmin := _cell_key(box.position.x, box.position.y)
			var cmax := _cell_key(box.end.x, box.end.y)
			for cx: int in range(cmin.x, cmax.x + 1):
				for cz: int in range(cmin.y, cmax.y + 1):
					var k := Vector2i(cx, cz)
					if not grid.has(k):
						grid[k] = []
					(grid[k] as Array).append([a, b])
	return grid


static func _street_normal_at(pt: Vector2, streets: Array, street_grid: Dictionary) -> Vector2:
	var best_d: float = INF
	var best_dir := Vector2.RIGHT
	for seg: Array in street_grid.get(_cell_key(pt.x, pt.y), []):
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var d: float = Geometry2D.get_closest_point_to_segment(pt, a, b).distance_to(pt)
		if d < best_d:
			best_d = d
			best_dir = (b - a).normalized()
	return best_dir.orthogonal()


static func _stall_frame_min_y() -> float:
	var mesh: Mesh = MarketAtlas.fetch(MarketAtlas.DIR + "frame_0_0.res")
	return mesh.get_aabb().position.y if mesh != null else 0.0


static func _stall_frame_max_y() -> float:
	var mesh: Mesh = MarketAtlas.fetch(MarketAtlas.DIR + "frame_0_0.res")
	return mesh.get_aabb().end.y if mesh != null else 2.2


func _write_outputs(summary: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	var jf := FileAccess.open(OUT_DIR.path_join("kisumu.json"), FileAccess.WRITE)
	jf.store_string(JSON.stringify(summary, "\t"))
	jf.close()
	var md: PackedStringArray = []
	md.append("# Kisumu Inspection")
	md.append("")
	md.append("Run time: %.2f s (load %.2f s)." % [float(summary["total_seconds"]), float(summary["load_seconds"])])
	md.append("")
	md.append("## World Stats")
	var stats: Dictionary = summary["world_stats"]
	for k: String in stats:
		md.append("- %s: %d" % [k, int(stats[k])])
	md.append("")
	md.append("## Counts per Kind")
	var counts: Dictionary = summary["counts"]
	for k: String in counts:
		md.append("- **%s**: %d" % [k, int(counts[k])])
	var dropped_a: Dictionary = summary.get("dropped_a", {})
	if not dropped_a.is_empty():
		md.append("")
		md.append("## Intentional Embeddings Dropped from a_float_or_sink")
		for k: String in dropped_a:
			md.append("- %s: %d" % [k, int(dropped_a[k])])
	var results: Dictionary = summary["results"]
	for k: String in results:
		md.append("")
		md.append("## %s (15 worst)" % k)
		var arr: Array = results[k]
		if arr.is_empty():
			md.append("None.")
			continue
		for i: int in mini(15, arr.size()):
			var f: Dictionary = arr[i]
			md.append("%d. `%s` at (%.2f, %.2f) — size **%.3f m** — %s" % [
				i + 1, String(f["id"]), float(f["x"]), float(f["z"]), float(f["size"]), JSON.stringify(f["detail"]),
			])
	var mf := FileAccess.open(OUT_DIR.path_join("kisumu.md"), FileAccess.WRITE)
	mf.store_string("\n".join(md) + "\n")
	mf.close()
