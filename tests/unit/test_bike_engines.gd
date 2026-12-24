extends TestCase
## The sculpted engines, their exhausts and the frames that carry them.

const BIKES: PackedStringArray = ["savanna_450", "duma_450", "chalbi_450", "kongoni_240", "ndama_125", "nyati_650",
	"nyuki_300", "mbuzi_300", "tumaini_150", "tsavo_1000", "marsabit_900", "umeme_ex"]
const FORMS: Array = [["single", "liquid_450"], ["single", "small_air"], ["single", "trail_air"], ["single", "trials"],
	["single", "big_air"], ["single", "two_stroke"], ["parallel_twin", "twin_retro"], ["parallel_twin", "twin_modern"],
	["v_twin", "auto"], ["electric", "auto"]]
const EXHAUSTS: PackedStringArray = ["high_single", "low_single", "high_twin", "expansion"]
const FRAMES: PackedStringArray = ["perimeter", "cradle", "trellis", "backbone"]


func _look(model: BikeModel, form: Array, exhaust: String = "", frame: String = "") -> BikeLook:
	var look: BikeLook = model.look.duplicate()
	look.engine = form[0]
	look.engine_form = form[1]
	if not exhaust.is_empty():
		look.exhaust = exhaust
	if not frame.is_empty():
		look.frame = frame
	return look


## Vertices, in bike space, of what one mechanical builder makes.
func _verts(builder: Callable, look: BikeLook, at: BikeLayout, level: int) -> PackedVector3Array:
	var kit := MeshKit.new(level)
	kit.look = look
	builder.call(kit, look, at)
	var out := PackedVector3Array()
	if kit.triangle_count() == 0:
		return out
	var mesh: ArrayMesh = kit.commit(Transform3D.IDENTITY)
	for s: int in mesh.get_surface_count():
		out.append_array(mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX])
	return out


func _triangles(part: String, level: int, at: BikeLayout) -> int:
	var kit := MeshKit.new(level)
	BikeSculpt.add(kit, part, at)
	return kit.triangle_count()


func test_each_bike_has_its_own_kind_of_engine() -> void:
	var expected: Dictionary = {"savanna_450": "liquid_450", "duma_450": "liquid_450", "chalbi_450": "liquid_450",
		"kongoni_240": "trail_air", "ndama_125": "small_air", "nyati_650": "big_air", "nyuki_300": "two_stroke",
		"mbuzi_300": "trials", "tumaini_150": "small_air", "tsavo_1000": "twin_retro", "marsabit_900": "twin_modern",
		"umeme_ex": "electric"}
	for id: String in BIKES:
		check(BikeMechanicals.engine_form(BikeCatalog.bike(id).look) == expected[id], id + " engine form")


func test_a_form_that_does_not_fit_the_engine_is_replaced() -> void:
	var look := BikeLook.new()
	look.engine_form = "twin_retro"
	check(not BikeMechanicals.TWINS.has(BikeMechanicals.engine_form(look)), "a single never draws a twin")
	look.engine = "parallel_twin"
	look.engine_form = "small_air"
	check(BikeMechanicals.TWINS.has(BikeMechanicals.engine_form(look)), "a twin never draws a single")
	look.engine = "electric"
	check(BikeMechanicals.engine_form(look) == "electric", "electric")
	look.engine = "single"
	look.engine_form = "auto"
	look.exhaust = "expansion"
	check(BikeMechanicals.engine_form(look) == "two_stroke", "an expansion chamber means a two stroke")


func test_engine_budgets_and_mounts() -> void:
	var model: BikeModel = BikeCatalog.bike("savanna_450")
	var at := BikeLayout.new(model.spec, model.look)
	for form: Array in FORMS:
		var part: String = BikeMechanicals.engine_part(_look(model, form))
		check(ResourceLoader.exists(BikeSculpt.DIR + part + ".glb"), part + " exists")
		check_between(_triangles(part, 0, at), 8000, 45000, part + " full detail triangles")
		check_between(_triangles(part, 1, at), 500, 7000, part + " medium triangles")
		check_between(_triangles(part, 2, at), 50, 2000, part + " distant triangles")
		var bake: Texture2D = load(BikeSculpt.DIR + part + "_bake.png")
		check(bake != null and bake.get_width() <= 1024, part + " bake is at most 1024")
		var centre: Vector3 = BikeSculpt.mount(part, "engine", at)
		check_near(centre.distance_to(at.engine_centre), 0.0, 0.001, part + " is centred on the engine")
		for name: String in BikeMechanicals.LUGS:
			check(BikeSculpt.mount(part, name, at).distance_to(centre) < 0.5, "%s %s is on the engine" % [part, name])
		if form[0] != "electric":
			var port: Vector3 = BikeSculpt.mount(part, "port", at)
			check(port.y > centre.y, part + " port is above the case centre")
			if form[0] != "v_twin":
				check(port.z < centre.z - 0.08, part + " exhaust leaves from the front")


func test_every_engine_exhaust_and_frame_builds_on_every_bike() -> void:
	for id: String in BIKES:
		var model: BikeModel = BikeCatalog.bike(id)
		for form: Array in FORMS:
			var at := BikeLayout.new(model.spec, model.look)
			for i: int in 4:
				# Each form meets every exhaust and every frame.
				var look: BikeLook = _look(model, form, EXHAUSTS[i], FRAMES[i])
				var frame: PackedVector3Array = _verts(BikeMechanicals.frame, look, at, 2)
				var engine: PackedVector3Array = _verts(BikeMechanicals.engine, look, at, 2)
				var pipes: PackedVector3Array = _verts(BikeMechanicals.exhaust, look, at, 2)
				var label: String = "%s %s %s %s" % [id, form[1] if form[1] != "auto" else form[0], EXHAUSTS[i], FRAMES[i]]
				check(frame.size() > 200 and engine.size() > 100, label + " builds")
				check(pipes.is_empty() == (form[0] == "electric"), label + " pipes")
				for v: Vector3 in frame:
					if not v.is_finite():
						check(false, label + " frame has a bad vertex")
						break


func test_engines_are_bolted_to_the_frame() -> void:
	for id: String in ["savanna_450", "tumaini_150", "marsabit_900"]:
		var model: BikeModel = BikeCatalog.bike(id)
		var at := BikeLayout.new(model.spec, model.look)
		for frame_name: String in FRAMES:
			var look: BikeLook = model.look.duplicate()
			look.frame = frame_name
			var verts: PackedVector3Array = _verts(BikeMechanicals.frame, look, at, 1)
			for name: String in BikeMechanicals.LUGS:
				var lug: Vector3 = BikeSculpt.mount(BikeMechanicals.engine_part(look), name, at)
				for side: float in [-1.0, 1.0]:
					var spot := Vector3(side * lug.x, lug.y, lug.z)
					var near: float = INF
					for v: Vector3 in verts:
						near = minf(near, v.distance_to(spot))
					check(near < 0.03, "%s %s %s: no hanger at the lug, %.3f away" % [id, frame_name, name, near])


## Gap between a point and the rear tyre when the wheel has risen by rise.
func _tyre_gap(point: Vector3, at: BikeLayout, width: float, rise: float) -> float:
	var arm: Vector3 = at.rear_axle - at.pivot
	var length: float = Vector2(arm.y, arm.z).length()
	var y: float = arm.y + rise
	var axle := Vector3(0, at.pivot.y + y, at.pivot.z + sqrt(maxf(0.0, length * length - y * y)))
	var ring: float = Vector2(point.y - axle.y, point.z - axle.z).length()
	return Vector2(ring - (at.rear_radius - width * 0.5), point.x).length() - width * 0.5


func test_exhausts_clear_the_tyre_ground_and_pegs() -> void:
	for id: String in BIKES:
		var model: BikeModel = BikeCatalog.bike(id)
		if model.look.engine == "electric":
			continue
		var at := BikeLayout.new(model.spec, model.look)
		var exhausts: PackedStringArray = EXHAUSTS.duplicate()
		for exhaust: String in exhausts:
			var look: BikeLook = model.look.duplicate()
			look.exhaust = exhaust
			var verts: PackedVector3Array = _verts(BikeMechanicals.exhaust, look, at, 1)
			var tyre: float = INF
			var ground: float = INF
			var peg: float = INF
			for v: Vector3 in verts:
				ground = minf(ground, v.y)
				for rise: float in [0.0, model.spec.rear_travel * 0.5, model.spec.rear_travel]:
					tyre = minf(tyre, _tyre_gap(v, at, look.rear_tyre_width, rise))
				for side: float in [-1.0, 1.0]:
					# The tread of the peg, where the boot stands.
					var away: Vector3 = (v - Vector3(side * at.peg.x, at.peg.y, at.peg.z)).abs() - Vector3(0.048, 0.015, 0.026)
					peg = minf(peg, away.max(Vector3.ZERO).length())
			check(tyre > 0.012, "%s %s: %.3f from the rear tyre" % [id, exhaust, tyre])
			check(ground > 0.16, "%s %s: %.3f above the ground" % [id, exhaust, ground])
			check(peg > 0.008, "%s %s: %.3f from a peg" % [id, exhaust, peg])


## The whole build() is timed by the mesh tests; this holds the frame, engine and exhaust to their
## share of it.
func test_mechanicals_build_in_time() -> void:
	for id: String in BIKES:
		var model: BikeModel = BikeCatalog.bike(id)
		var at := BikeLayout.new(model.spec, model.look)
		var best: float = INF
		var yard_: float = INF
		for i: int in 5:
			var start: int = Time.get_ticks_usec()
			for builder: Callable in [BikeMechanicals.frame, BikeMechanicals.engine, BikeMechanicals.exhaust]:
				_verts(builder, model.look, at, 0)
			best = minf(best, (Time.get_ticks_usec() - start) / 1000.0)
			for n: int in 10:
				yard_ = minf(yard_, yard())
		check(best < 120.0 * slower(yard_), "%s frame, engine and exhaust took %.0f ms" % [id, best])


func test_crash_bars_clear_the_header() -> void:
	for id: String in ["tumaini_150", "chalbi_450", "marsabit_900"]:
		var model: BikeModel = BikeCatalog.bike(id)
		var at := BikeLayout.new(model.spec, model.look)
		var bars: BikeLook = model.look.duplicate()
		bars.protection = "crash_bars"
		var guard: PackedVector3Array = _verts(BikeMechanicals.protection, bars, at, 0)
		var pipes: PackedVector3Array = _verts(BikeMechanicals.exhaust, model.look, at, 0)
		var near: float = INF
		for a: Vector3 in guard:
			for b: Vector3 in pipes:
				near = minf(near, a.distance_squared_to(b))
		check(sqrt(near) > 0.008, "%s: crash bar %.3f from the exhaust" % [id, sqrt(near)])


func test_exhausts_clear_the_riders_shin() -> void:
	for id: String in BIKES:
		var model: BikeModel = BikeCatalog.bike(id)
		if model.look.engine == "electric":
			continue
		var at := BikeLayout.new(model.spec, model.look)
		# Boot on the peg, knee beside the front of the seat.
		var ankle := Vector3(at.peg.x, at.peg.y + 0.09, at.peg.z - 0.01)
		var knee := Vector3(0.195, at.seat_height - 0.02, at.seat_front_z + 0.02)
		var near: float = INF
		for v: Vector3 in _verts(BikeMechanicals.exhaust, model.look, at, 1):
			near = minf(near, Geometry3D.get_closest_point_to_segment(v, ankle, knee).distance_to(v))
		check(near > 0.030, "%s: exhaust %.3f from the shin line" % [id, near])
