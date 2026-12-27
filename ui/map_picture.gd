class_name MapPicture
extends RefCounted
## Renders a calm, top-down map overview image (water, terrain relief/contours or city ground,
## buildings, rails, piers, roads by kind) completely off the scene tree so it can run on a
## worker thread once per map. Contains no street, business or estate names.

const DEFAULT_SIZE: int = 768

## Draw order (bottom to top) and style per road kind: [casing_width_px, fill_width_px, fill_color, casing_color].
const STREET_ORDER: Array[String] = [
	"track", "service", "living_street", "alley", "residential", "unclassified", "street",
	"tertiary", "secondary", "primary", "high_street", "trunk",
]

const ROAD_CASING := Color("#162026")
const WATER_DEEP := Color("#234862")
const WATER_SHORE := Color("#396b8c")
const CITY_LAND := Color("#2a3236")
const CITY_GREEN := Color("#2d3c33")
const CITY_YARD := Color("#393e39")
const BUILDING_FILL := Color("#485258")
const BUILDING_SHADOW := Color("#1c2429")
const PIER_FILL := Color("#5e6668")
const RAIL_COLOR := Color("#1b2226")
const RAIL_TICK := Color("#3d464c")
const TRAIL_COLOR := Color("#8b5a3c")
const COUNTRY_LOW := Color("#3a4230")
const COUNTRY_MID := Color("#4f4b37")
const COUNTRY_HIGH := Color("#5d5649")
const CONTOUR_MINOR := Color("#2a2c24")
const CONTOUR_MAJOR := Color("#1f221b")

const ROAD_STYLES: Dictionary = {
	"track": {"casing": 0.0, "width": 1.1, "color": Color("#6d5743")},
	"service": {"casing": 0.7, "width": 1.1, "color": Color("#556065")},
	"living_street": {"casing": 0.8, "width": 1.2, "color": Color("#5d686e")},
	"alley": {"casing": 0.7, "width": 1.0, "color": Color("#525c61")},
	"residential": {"casing": 1.0, "width": 1.6, "color": Color("#758287")},
	"unclassified": {"casing": 1.0, "width": 1.5, "color": Color("#8e7e67")},
	"street": {"casing": 1.2, "width": 1.9, "color": Color("#7c898e")},
	"tertiary": {"casing": 1.4, "width": 2.4, "color": Color("#aaa087")},
	"secondary": {"casing": 1.7, "width": 3.0, "color": Color("#c1b492")},
	"primary": {"casing": 1.9, "width": 3.3, "color": Color("#ceb98f")},
	"high_street": {"casing": 1.9, "width": 3.3, "color": Color("#c6b692")},
	"trunk": {"casing": 2.3, "width": 4.0, "color": Color("#e0c98e")},
}

var _task_id: int = -1
var _done: bool = false
var _mutex: Mutex = Mutex.new()
var _result_image: Image = null
var _render_usec: int = 0
var _half: float = 1024.0
var _size: int = DEFAULT_SIZE


## Captures immutable metadata on the main thread so the worker never touches scene nodes.
static func snapshot_for_map(map: RideMap) -> Dictionary:
	if map == null or map.node == null:
		return {"kind": "empty", "half": 256.0}
	var half: float = map.info.half_extent
	if map.node is CityMap:
		var city := map.node as CityMap
		return {
			"kind": "city",
			"id": String(city.id),
			"half": city.extent().x * 0.5,
			"base_dir": CityMap.CITIES.path_join(city.id),
		}
	if map.node is MaiMahiu:
		return {
			"kind": "country",
			"half": float(MaiMahiu.HALF),
			"data_dir": MaiMahiu.DATA_DIR,
			"base_size": MaiMahiu.BASE,
			"size": MaiMahiu.SIZE,
		}
	if map.node is RegionMap:
		var region := map.node as RegionMap
		return {
			"kind": "region",
			"id": String(region.id),
			"half": maxf(region.extent().x, region.extent().y) * 0.5,
			"data_dir": RegionMap.PLACES.path_join(region.id).path_join("map_data"),
		}
	return {"kind": "empty", "half": half}


## Starts rendering on WorkerThreadPool. Call poll_image() from the main thread to receive it.
func start(snapshot: Dictionary, size: int = DEFAULT_SIZE) -> void:
	wait()
	_size = size
	_half = float(snapshot.get("half", 1024.0))
	_done = false
	_result_image = null
	_render_usec = 0
	var copy: Dictionary = snapshot.duplicate(true)
	_task_id = WorkerThreadPool.add_task(func() -> void:
		var t0: int = Time.get_ticks_usec()
		var img: Image = render_sync(copy, size)
		var elapsed: int = Time.get_ticks_usec() - t0
		_mutex.lock()
		_result_image = img
		_render_usec = elapsed
		_done = true
		_mutex.unlock())


func is_running() -> bool:
	return _task_id >= 0 and not is_done()


func is_done() -> bool:
	_mutex.lock()
	var finished: bool = _done
	_mutex.unlock()
	return finished


func render_usec() -> int:
	_mutex.lock()
	var val: int = _render_usec
	_mutex.unlock()
	return val


## Returns the finished Image once (null while still running) and clears the task handle.
func take_image() -> Image:
	if _task_id >= 0:
		if not is_done():
			return null
		WorkerThreadPool.wait_for_task_completion(_task_id)
		_task_id = -1
	_mutex.lock()
	var img: Image = _result_image
	_result_image = null
	_mutex.unlock()
	return img


## Blocks until the worker finishes (safe to call on exit_tree to avoid leaking a live task).
func wait() -> void:
	if _task_id >= 0:
		WorkerThreadPool.wait_for_task_completion(_task_id)
		_task_id = -1


## Synchronous render entry point; safe to call on a worker thread or in unit tests.
static func render_sync(snapshot: Dictionary, size: int = DEFAULT_SIZE) -> Image:
	var kind: String = String(snapshot.get("kind", "empty"))
	if kind == "city":
		return _render_city(snapshot, size)
	if kind == "country":
		return _render_country(snapshot, size)
	if kind == "region":
		return _render_region(snapshot, size)
	return _render_empty(size)


static func _render_empty(size: int) -> Image:
	var buf := PackedByteArray()
	buf.resize(size * size * 4)
	_fill_bg(buf, size, CITY_LAND)
	# Subtle grid lines so empty maps still show pan/zoom clearly.
	var step: int = maxi(size / 8, 16)
	for i: int in range(0, size, step):
		for k: int in size:
			_blend_px(buf, size, i, k, Color(1, 1, 1, 0.05))
			_blend_px(buf, size, k, i, Color(1, 1, 1, 0.05))
	return Image.create_from_data(size, size, false, Image.FORMAT_RGBA8, buf)


static func _render_city(snapshot: Dictionary, size: int) -> Image:
	var base_dir: String = String(snapshot.get("base_dir", ""))
	var info: Dictionary = snapshot.get("info", {})
	if info.is_empty() and not base_dir.is_empty():
		var text: String = FileAccess.get_file_as_string(base_dir.path_join("map_data/city_map.json"))
		if not text.is_empty():
			var parsed: Variant = JSON.parse_string(text)
			if parsed is Dictionary:
				info = parsed
	var city_meta: Dictionary = snapshot.get("city_meta", {})
	if city_meta.is_empty() and not base_dir.is_empty():
		var text_meta: String = FileAccess.get_file_as_string(base_dir.path_join("city.json"))
		if not text_meta.is_empty():
			var parsed_meta: Variant = JSON.parse_string(text_meta)
			if parsed_meta is Dictionary:
				city_meta = parsed_meta
	var has_lake: bool = city_meta.has("lake") or bool(snapshot.get("has_lake", false))
	var half: float = float(info.get("land", float(snapshot.get("half", 1024.0)) * 2.0)) * 0.5
	var buf := PackedByteArray()
	buf.resize(size * size * 4)

	var heights: PackedFloat32Array = PackedFloat32Array(info.get("heights", []))
	var columns: int = int(info.get("columns", 0))
	var h_step: float = float(info.get("step", 8.0))
	var field_data := PackedByteArray()
	var field_size: int = 0
	if info.has("fields") and not base_dir.is_empty():
		var raw_fields: PackedByteArray = FileAccess.get_file_as_bytes(base_dir.path_join("map_data/fields.bin"))
		if not raw_fields.is_empty():
			var img := Image.new()
			if img.load_png_from_buffer(raw_fields) == OK:
				img.convert(Image.FORMAT_RGBA8)
				field_data = img.get_data()
				field_size = img.get_width()

	var scale_world: float = (half * 2.0) / float(size)
	var has_heights: bool = columns >= 2 and heights.size() >= columns * columns
	var has_fields: bool = field_size >= 2 and field_data.size() >= field_size * field_size * 4
	var field_far: float = float((info.get("fields", {}) as Dictionary).get("far", 4.0))
	var inv_h_step: float = 1.0 / maxf(h_step, 0.0001)
	var max_col: int = columns - 2
	var f_scale: float = float(field_size) / maxf(half * 2.0, 0.0001)
	var f_max: int = field_size - 1
	var shade_k: float = 0.16 / maxf(h_step * 0.35, 1.0)
	var h_grid_row := PackedFloat32Array()
	h_grid_row.resize(size + 1)

	var h_cache := PackedFloat32Array()
	if has_heights:
		h_cache.resize(size * size)
		for py: int in size:
			var wz_c: float = -half + (float(py) + 0.5) * scale_world
			var gz_f: float = clampf((wz_c + half) * inv_h_step, 0.0, float(columns - 1))
			var gz_i: int = mini(int(gz_f), max_col)
			var gz_frac: float = gz_f - float(gz_i)
			var h_row_a: int = gz_i * columns
			var h_row_b: int = h_row_a + columns
			var cache_off: int = py * size
			for px: int in size:
				var wx_c: float = -half + (float(px) + 0.5) * scale_world
				var gx_f: float = clampf((wx_c + half) * inv_h_step, 0.0, float(columns - 1))
				var gx_i: int = mini(int(gx_f), max_col)
				var fx_h: float = gx_f - float(gx_i)
				var h00: float = heights[h_row_a + gx_i]
				var h10: float = heights[h_row_a + gx_i + 1]
				var h01: float = heights[h_row_b + gx_i]
				var h11: float = heights[h_row_b + gx_i + 1]
				h_cache[cache_off + px] = (h00 + (h10 - h00) * fx_h) * (1.0 - gz_frac) + (h01 + (h11 - h01) * fx_h) * gz_frac

	for py: int in size:
		var wz: float = -half + (float(py) + 0.5) * scale_world
		var fz: int = clampi(int((wz + half) * f_scale), 0, f_max) if has_fields else 0
		var f_row_off: int = fz * field_size
		var cache_row: int = py * size
		var cache_south: int = mini(py + 1, size - 1) * size
		var row_off: int = cache_row * 4

		for px: int in size:
			var wx: float = -half + (float(px) + 0.5) * scale_world
			var cr: float = 42.0
			var cg: float = 50.0
			var cb: float = 54.0
			if has_heights:
				var h: float = h_cache[cache_row + px]
				if has_lake and h < 0.0:
					var dt: float = clampf(-h * 0.2222, 0.0, 1.0)
					cr = 57.0 + (35.0 - 57.0) * dt
					cg = 107.0 + (72.0 - 107.0) * dt
					cb = 140.0 + (98.0 - 140.0) * dt
				else:
					if has_fields:
						var fx: int = clampi(int((wx + half) * f_scale), 0, f_max)
						var fi: int = (f_row_off + fx) * 4
						if field_data[fi + 1] < 127:
							cr = 45.0
							cg = 60.0
							cb = 51.0
						elif field_data[fi + 2] < 127:
							cr = 57.0
							cg = 62.0
							cb = 57.0
					var h_e: float = h_cache[cache_row + mini(px + 1, size - 1)]
					var h_s: float = h_cache[cache_south + px]
					var shade: float = clampf(1.0 + ((h - h_e) * 0.65 + (h - h_s) * 0.55) * shade_k, 0.86, 1.14)
					cr *= shade
					cg *= shade
					cb *= shade
			elif has_fields:
				var fx2: int = clampi(int((wx + half) * f_scale), 0, f_max)
				var fi2: int = (f_row_off + fx2) * 4
				if field_data[fi2 + 1] < 127:
					cr = 45.0
					cg = 60.0
					cb = 51.0
				elif field_data[fi2 + 2] < 127:
					cr = 57.0
					cg = 62.0
					cb = 57.0
			var o: int = row_off + px * 4
			buf[o] = clampi(int(cr), 0, 255)
			buf[o + 1] = clampi(int(cg), 0, 255)
			buf[o + 2] = clampi(int(cb), 0, 255)
			buf[o + 3] = 255

	# Piers over the lake.
	for pier_raw: Variant in info.get("piers", []):
		if pier_raw is Array:
			_fill_polygon(buf, size, half, pier_raw as Array, PIER_FILL, 0)

	# Quiet building footprints with a tiny drop shadow.
	var buildings: Array = info.get("buildings", [])
	for b_raw: Variant in buildings:
		if b_raw is Dictionary:
			var b: Dictionary = b_raw
			var shape: Array = b.get("shape", [])
			if shape.size() >= 3:
				_fill_polygon(buf, size, half, shape, BUILDING_SHADOW, 1)
	for b_raw: Variant in buildings:
		if b_raw is Dictionary:
			var b: Dictionary = b_raw
			var shape: Array = b.get("shape", [])
			if shape.size() >= 3:
				_fill_polygon(buf, size, half, shape, BUILDING_FILL, 0)

	# Rails.
	for rail_raw: Variant in info.get("rails", []):
		if rail_raw is Array:
			_draw_polyline(buf, size, half, rail_raw as Array, 0.9, RAIL_COLOR, false)

	# Streets grouped by kind, drawn casing then fill, lowest kind to highest.
	var streets: Array = info.get("streets", [])
	_draw_roads_layered(buf, size, half, streets, "line", true)
	return Image.create_from_data(size, size, false, Image.FORMAT_RGBA8, buf)


## The heights of a long map in the middle of a square, no finer than the picture needs. Beside it the ground goes on level.
static func _squared(posts: Image, size: int) -> Image:
	var whole := Image.create_from_data(posts.get_width(), posts.get_height(), false, Image.FORMAT_RF, posts.get_data())
	var most: int = maxi(whole.get_width(), whole.get_height())
	var share: float = minf(1.0, size * 2.0 / most)
	whole.resize(maxi(int(whole.get_width() * share), 1), maxi(int(whole.get_height() * share), 1), Image.INTERPOLATE_BILINEAR)
	var side: int = maxi(whole.get_width(), whole.get_height())
	var square := Image.create_empty(side, side, false, Image.FORMAT_RF)
	square.fill(Color(whole.get_pixel(0, 0).r, 0.0, 0.0))
	square.blit_rect(whole, Rect2i(Vector2i.ZERO, whole.get_size()), (square.get_size() - whole.get_size()) / 2)
	return square


static func _render_country(snapshot: Dictionary, size: int) -> Image:
	var data_dir: String = String(snapshot.get("data_dir", ""))
	var info: Dictionary = snapshot.get("info", {})
	if info.is_empty() and not data_dir.is_empty():
		var text: String = FileAccess.get_file_as_string(data_dir.path_join("map.json"))
		if not text.is_empty():
			var parsed: Variant = JSON.parse_string(text)
			if parsed is Dictionary:
				info = parsed
	var half: float = float(snapshot.get("half", 2048.0))
	var base_size: int = int(info.get("base_size", snapshot.get("base_size", 2048)))
	var cover_size: int = int(info.get("size", snapshot.get("size", 4096)))
	var buf := PackedByteArray()
	buf.resize(size * size * 4)

	var heights := PackedFloat32Array()
	var cover := PackedByteArray()
	if not data_dir.is_empty():
		var base_packed: PackedByteArray = FileAccess.get_file_as_bytes(data_dir.path_join("base.bin"))
		if not base_packed.is_empty():
			var raw_h: PackedByteArray = base_packed.decompress(base_size * base_size * 4, FileAccess.COMPRESSION_DEFLATE)
			if raw_h.size() == base_size * base_size * 4:
				heights = raw_h.to_float32_array()
		var cover_packed: PackedByteArray = FileAccess.get_file_as_bytes(data_dir.path_join("cover.bin"))
		if not cover_packed.is_empty():
			var raw_c: PackedByteArray = cover_packed.decompress(cover_size * cover_size * 4, FileAccess.COMPRESSION_DEFLATE)
			if raw_c.size() == cover_size * cover_size * 4:
				cover = raw_c

	var has_h: bool = heights.size() == base_size * base_size
	var has_c: bool = cover.size() == cover_size * cover_size * 4
	var min_h: float = 0.0
	var max_h: float = 700.0
	if has_h:
		min_h = INF
		max_h = -INF
		for i: int in range(0, heights.size(), 64):
			var hv: float = heights[i]
			min_h = minf(min_h, hv)
			max_h = maxf(max_h, hv)
		if min_h >= max_h:
			min_h = 0.0
			max_h = 1.0
	var h_span: float = maxf(max_h - min_h, 1.0)
	var cell_m: float = (half * 2.0) / float(size)
	var inv_span_h: float = 1.0 / h_span
	var inv_cell_m: float = 1.0 / maxf(cell_m, 0.01)
	var step_f: float = float(base_size) / float(size)
	var step_i: int = maxi(int(step_f), 1)
	var cover_f: float = float(cover_size) / float(size)
	var hx_lut := PackedInt32Array()
	var hxe_lut := PackedInt32Array()
	var cx_lut := PackedInt32Array()
	hx_lut.resize(size)
	hxe_lut.resize(size)
	cx_lut.resize(size)
	for px: int in size:
		var hx0: int = mini(int(float(px) * step_f), base_size - 1)
		hx_lut[px] = hx0
		hxe_lut[px] = mini(hx0 + step_i, base_size - 1)
		cx_lut[px] = mini(int(float(px) * cover_f), cover_size - 1) * 4

	for py: int in size:
		var hy: int = mini(int(float(py) * step_f), base_size - 1)
		var hy_s: int = mini(hy + step_i, base_size - 1)
		var cy_off: int = mini(int(float(py) * cover_f), cover_size - 1) * cover_size * 4
		var h_row: int = hy * base_size
		var hs_row: int = hy_s * base_size
		var row_off: int = py * size * 4
		for px: int in size:
			var cr: float = 79.0
			var cg: float = 75.0
			var cb: float = 55.0
			if has_h:
				var hx: int = hx_lut[px]
				var hx_e: int = hxe_lut[px]
				var h: float = heights[h_row + hx]
				var h_e: float = heights[h_row + hx_e]
				var h_s: float = heights[hs_row + hx]
				var t: float = clampf((h - min_h) * inv_span_h, 0.0, 1.0)
				if t < 0.5:
					var u: float = t * 2.0
					cr = 58.0 + 21.0 * u
					cg = 66.0 + 9.0 * u
					cb = 48.0 + 7.0 * u
				else:
					var u2: float = (t - 0.5) * 2.0
					cr = 79.0 + 14.0 * u2
					cg = 75.0 + 11.0 * u2
					cb = 55.0 + 18.0 * u2
				var dx: float = (h_e - h) * inv_cell_m
				var dz: float = (h_s - h) * inv_cell_m
				var d2: float = dx * dx + dz * dz
				var shade: float = clampf(0.76 + (-dx * 0.55 - dz * 0.45 + 0.70) * (1.0 / sqrt(d2 + 1.0) if d2 > 0.0001 else 1.0) * 0.42, 0.65, 1.18)
				cr *= shade
				cg *= shade
				cb *= shade
				if has_c:
					var bush_b: int = cover[cy_off + cx_lut[px]]
					if bush_b > 13:
						var dim: float = 1.0 - float(bush_b) * 0.000549
						cr *= dim * 0.96
						cg *= dim * 1.02
						cb *= dim * 0.93
				var bm: int = int(h * 0.04)
				if bm != int(h_e * 0.04) or bm != int(h_s * 0.04):
					if int(h * 0.01) != int(h_e * 0.01) or int(h * 0.01) != int(h_s * 0.01):
						cr = cr * 0.52 + 14.88
						cg = cg * 0.52 + 16.32
						cb = cb * 0.52 + 12.96
					else:
						cr = cr * 0.78 + 9.24
						cg = cg * 0.78 + 9.68
						cb = cb * 0.78 + 7.92
			var o: int = row_off + px * 4
			buf[o] = clampi(int(cr), 0, 255)
			buf[o + 1] = clampi(int(cg), 0, 255)
			buf[o + 2] = clampi(int(cb), 0, 255)
			buf[o + 3] = 255

	# Quiet building dots in country maps.
	var inv_span: float = float(size) / (half * 2.0)
	for b_raw: Variant in info.get("buildings", []):
		if b_raw is Array and (b_raw as Array).size() >= 2:
			var arr: Array = b_raw
			var bx: int = int((float(arr[0]) + half) * inv_span)
			var by: int = int((float(arr[1]) + half) * inv_span)
			_draw_disc(buf, size, bx, by, 1.5, BUILDING_FILL)

	# Trail and shortcuts drawn quietly as warm earth dashed lines.
	var trail_pts: Array = info.get("trail", [])
	if trail_pts.size() >= 2:
		_draw_polyline(buf, size, half, trail_pts, 1.0, TRAIL_COLOR, true)
	for sc_raw: Variant in info.get("shortcuts", []):
		if sc_raw is Dictionary:
			var pts: Array = (sc_raw as Dictionary).get("points", [])
			if pts.size() >= 2:
				_draw_polyline(buf, size, half, pts, 0.85, TRAIL_COLOR, true)

	for line: Dictionary in info.get("rail", []):
		_draw_polyline(buf, size, half, line["points"], 1.2, RAIL_COLOR, false)

	# Rail separately so roads sit cleanly over crossings.
	var roads: Array = info.get("roads", [])
	for r_raw: Variant in roads:
		if r_raw is Dictionary and String((r_raw as Dictionary).get("kind", "")) == "rail":
			_draw_polyline(buf, size, half, (r_raw as Dictionary).get("points", []), 1.0, RAIL_COLOR, false)

	_draw_roads_layered(buf, size, half, roads, "points", false)
	return Image.create_from_data(size, size, false, Image.FORMAT_RGBA8, buf)


static func _render_region(snapshot: Dictionary, size: int) -> Image:
	var data_dir: String = String(snapshot.get("data_dir", ""))
	var info: Dictionary = snapshot.get("info", {})
	if info.is_empty() and not data_dir.is_empty():
		var text: String = FileAccess.get_file_as_string(data_dir.path_join("map.json"))
		if not text.is_empty():
			var parsed: Variant = JSON.parse_string(text)
			if parsed is Dictionary:
				info = parsed
	var half: float = float(snapshot.get("half", 2048.0))
	var base_size: int = int(info.get("base_size", snapshot.get("base_size", 2048)))
	var buf := PackedByteArray()
	buf.resize(size * size * 4)

	var heights := PackedFloat32Array()
	if snapshot.has("heights") and snapshot["heights"] is PackedFloat32Array:
		heights = snapshot["heights"]
		base_size = int(snapshot.get("base_size", int(sqrt(float(heights.size())))))
	elif not data_dir.is_empty():
		var raw_b: PackedByteArray = FileAccess.get_file_as_bytes(data_dir.path_join("base.bin"))
		if not raw_b.is_empty():
			# A place keeps its heights as a PNG whose four colours are the bytes of one number.
			var posts := Image.new()
			if raw_b.size() > 8 and raw_b[0] == 0x89 and raw_b[1] == 0x50 and posts.load_png_from_buffer(raw_b) == OK:
				if posts.get_format() != Image.FORMAT_RGBA8:
					posts.convert(Image.FORMAT_RGBA8)
				if posts.get_width() != posts.get_height():
					posts = _squared(posts, size)
				base_size = posts.get_width()
				heights = posts.get_data().to_float32_array()
			else:
				var unpacked: PackedByteArray = raw_b.decompress(base_size * base_size * 4, FileAccess.COMPRESSION_DEFLATE)
				if unpacked.size() == base_size * base_size * 4:
					heights = unpacked.to_float32_array()

	var has_h: bool = base_size >= 2 and heights.size() == base_size * base_size
	if has_h:
		var has_water: bool = info.has("water_level") or snapshot.has("water_level")
		var water_level: float = float(snapshot.get("water_level", info.get("water_level", -99999.0)))
		var min_h: float = INF
		var max_h: float = -INF
		var sample_step: int = maxi(heights.size() / 65536, 1)
		for i: int in range(0, heights.size(), sample_step):
			min_h = minf(min_h, heights[i])
			max_h = maxf(max_h, heights[i])
		var span: float = maxf(max_h - min_h, 1.0)
		var inv_span_h: float = 1.0 / span
		var step_f: float = float(base_size) / float(size)
		var step_i: int = maxi(int(step_f), 1)
		var cell_m: float = (half * 2.0) / float(size)
		var inv_cell_m: float = 1.0 / maxf(cell_m, 0.01)
		var hx_lut := PackedInt32Array()
		var hxe_lut := PackedInt32Array()
		hx_lut.resize(size)
		hxe_lut.resize(size)
		for px: int in size:
			var hx0: int = mini(int(float(px) * step_f), base_size - 1)
			hx_lut[px] = hx0
			hxe_lut[px] = mini(hx0 + step_i, base_size - 1)
		for py: int in size:
			var hy: int = mini(int(float(py) * step_f), base_size - 1)
			var hy_s: int = mini(hy + step_i, base_size - 1)
			var h_row: int = hy * base_size
			var hs_row: int = hy_s * base_size
			var row_off: int = py * size * 4
			for px: int in size:
				var hx: int = hx_lut[px]
				var hv: float = heights[h_row + hx]
				var cr: float
				var cg: float
				var cb: float
				if has_water and hv < water_level:
					var dt: float = clampf((water_level - hv) * 0.25, 0.0, 1.0)
					cr = 57.0 + (35.0 - 57.0) * dt
					cg = 107.0 + (72.0 - 107.0) * dt
					cb = 140.0 + (98.0 - 140.0) * dt
				else:
					var h_e: float = heights[h_row + hxe_lut[px]]
					var h_s: float = heights[hs_row + hx]
					var t: float = clampf((hv - min_h) * inv_span_h, 0.0, 1.0)
					cr = 58.0 + 35.0 * t
					cg = 66.0 + 20.0 * t
					cb = 48.0 + 25.0 * t
					var dx: float = (h_e - hv) * inv_cell_m
					var dz: float = (h_s - hv) * inv_cell_m
					var d2: float = dx * dx + dz * dz
					var shade: float = clampf(0.76 + (-dx * 0.55 - dz * 0.45 + 0.70) * (1.0 / sqrt(d2 + 1.0) if d2 > 0.0001 else 1.0) * 0.42, 0.65, 1.18)
					cr *= shade
					cg *= shade
					cb *= shade
					var bm: int = int(hv * 0.04)
					if bm != int(h_e * 0.04) or bm != int(h_s * 0.04):
						cr = cr * 0.78 + 9.24
						cg = cg * 0.78 + 9.68
						cb = cb * 0.78 + 7.92
				var o: int = row_off + px * 4
				buf[o] = clampi(int(cr), 0, 255)
				buf[o + 1] = clampi(int(cg), 0, 255)
				buf[o + 2] = clampi(int(cb), 0, 255)
				buf[o + 3] = 255
	else:
		_fill_bg(buf, size, COUNTRY_MID)

	# Streams / rivers if provided.
	for st_raw: Variant in info.get("streams", []):
		if st_raw is Dictionary:
			var pts: Array = (st_raw as Dictionary).get("points", [])
			if pts.size() >= 2:
				_draw_polyline(buf, size, half, pts, 1.4, WATER_SHORE, false)

	for pond: Variant in info.get("ponds", []):
		if pond is Dictionary:
			_fill_water(buf, size, half, (pond as Dictionary).get("points", []))

	# Quiet building dots.
	var inv_span: float = float(size) / (half * 2.0)
	for b_raw: Variant in info.get("houses", info.get("buildings", [])):
		if b_raw is Array and (b_raw as Array).size() >= 2:
			var arr: Array = b_raw
			_draw_disc(buf, size, int((float(arr[0]) + half) * inv_span), int((float(arr[1]) + half) * inv_span), 1.5, BUILDING_FILL)

	var trail_pts: Array = info.get("trail", [])
	if trail_pts.size() >= 2:
		_draw_polyline(buf, size, half, trail_pts, 1.0, TRAIL_COLOR, true)
	for sc_raw: Variant in info.get("shortcuts", []):
		if sc_raw is Dictionary:
			var spts: Array = (sc_raw as Dictionary).get("points", [])
			if spts.size() >= 2:
				_draw_polyline(buf, size, half, spts, 0.85, TRAIL_COLOR, true)

	var roads: Array = info.get("roads", [])
	_draw_roads_layered(buf, size, half, roads, "points", false)
	return Image.create_from_data(size, size, false, Image.FORMAT_RGBA8, buf)


## Water inside a ring of [x, z], row by row, with its shore.
static func _fill_water(buf: PackedByteArray, size: int, half: float, ring: Array) -> void:
	var scale_by: float = float(size) / (half * 2.0)
	var water := Color(0.21, 0.40, 0.52)
	var cuts: Array[PackedFloat32Array] = []
	cuts.resize(size)
	for n: int in ring.size():
		var a := Vector2(ring[n - 1][0] + half, ring[n - 1][1] + half) * scale_by
		var b := Vector2(ring[n][0] + half, ring[n][1] + half) * scale_by
		if a.y > b.y:
			var c: Vector2 = a
			a = b
			b = c
		for row: int in range(maxi(ceili(a.y), 0), mini(ceili(b.y), size)):
			cuts[row].append(lerpf(a.x, b.x, (row - a.y) / (b.y - a.y)))
	for row: int in size:
		var line: PackedFloat32Array = cuts[row]
		line.sort()
		for n: int in range(0, line.size() - 1, 2):
			for column: int in range(clampi(ceili(line[n]), 0, size), clampi(ceili(line[n + 1]), 0, size)):
				var o: int = (row * size + column) * 4
				buf[o] = roundi(water.r * 255.0)
				buf[o + 1] = roundi(water.g * 255.0)
				buf[o + 2] = roundi(water.b * 255.0)
	if ring.size() > 2:
		_draw_polyline(buf, size, half, ring, 1.2, WATER_SHORE, false)


static func _draw_roads_layered(buf: PackedByteArray, size: int, half: float, roads: Array,
		pts_key: String, scale_by_width: bool) -> void:
	var by_kind: Dictionary = {}
	for r_raw: Variant in roads:
		if not (r_raw is Dictionary):
			continue
		var r: Dictionary = r_raw
		var kind: String = String(r.get("kind", ""))
		if not ROAD_STYLES.has(kind):
			continue
		if not by_kind.has(kind):
			by_kind[kind] = []
		(by_kind[kind] as Array).append(r)

	# Pass 1: dark casings for crisp contrast where roads cross.
	for kind: String in STREET_ORDER:
		if not by_kind.has(kind):
			continue
		var style: Dictionary = ROAD_STYLES[kind]
		var base_c: float = float(style["casing"])
		if base_c <= 0.0:
			continue
		var base_w: float = float(style["width"])
		for r: Dictionary in by_kind[kind]:
			var pts: Array = r.get(pts_key, [])
			var extra: float = clampf(float(r.get("width", 0.0)) * 0.14, 0.0, 1.8) if scale_by_width else 0.0
			_draw_polyline(buf, size, half, pts, base_w + base_c + extra, ROAD_CASING, false)

	# Pass 2: road fills.
	for kind: String in STREET_ORDER:
		if not by_kind.has(kind):
			continue
		var style: Dictionary = ROAD_STYLES[kind]
		var base_w: float = float(style["width"])
		var col: Color = style["color"]
		for r: Dictionary in by_kind[kind]:
			var pts: Array = r.get(pts_key, [])
			var extra: float = clampf(float(r.get("width", 0.0)) * 0.14, 0.0, 1.8) if scale_by_width else 0.0
			_draw_polyline(buf, size, half, pts, base_w + extra, col, false)


static func _draw_polyline(buf: PackedByteArray, size: int, half: float, pts: Array,
		radius: float, col: Color, dashed: bool) -> void:
	if pts.size() < 2:
		return
	var inv_span: float = float(size) / (half * 2.0)
	var prev_x: float = 0.0
	var prev_y: float = 0.0
	var has_prev: bool = false
	var dash_acc: float = 0.0
	for raw: Variant in pts:
		if not (raw is Array):
			continue
		var arr: Array = raw
		var wx: float = float(arr[0])
		# Mai Mahiu trail entries are [x, y, z, half_w]; roads and city lines are [x, z].
		var wz: float = float(arr[2]) if arr.size() >= 4 else float(arr[1])
		var x: float = (wx + half) * inv_span
		var y: float = (wz + half) * inv_span
		if has_prev:
			if dashed:
				var seg_len: float = sqrt((x - prev_x) * (x - prev_x) + (y - prev_y) * (y - prev_y))
				if fmod(dash_acc, 10.0) < 5.5:
					_draw_capsule(buf, size, prev_x, prev_y, x, y, radius, col)
				dash_acc += seg_len
			else:
				_draw_capsule(buf, size, prev_x, prev_y, x, y, radius, col)
		prev_x = x
		prev_y = y
		has_prev = true


static func _draw_capsule(buf: PackedByteArray, size: int, x0: float, y0: float,
		x1: float, y1: float, radius: float, col: Color) -> void:
	var pad: float = radius + 0.8
	var min_x: int = clampi(floori(minf(x0, x1) - pad), 0, size - 1)
	var max_x: int = clampi(ceili(maxf(x0, x1) + pad), 0, size - 1)
	var min_y: int = clampi(floori(minf(y0, y1) - pad), 0, size - 1)
	var max_y: int = clampi(ceili(maxf(y0, y1) + pad), 0, size - 1)
	var abx: float = x1 - x0
	var aby: float = y1 - y0
	var ab_sq: float = abx * abx + aby * aby
	var r_in: float = maxf(radius - 0.5, 0.0)
	var r_out: float = radius + 0.6
	var r_span: float = maxf(r_out - r_in, 0.01)
	var r_out_sq: float = r_out * r_out
	var cr: float = col.r * 255.0
	var cg: float = col.g * 255.0
	var cb: float = col.b * 255.0
	var ca: float = col.a

	for py: int in range(min_y, max_y + 1):
		var fy: float = float(py) + 0.5
		var row_off: int = py * size * 4
		for px: int in range(min_x, max_x + 1):
			var fx: float = float(px) + 0.5
			var t: float = 0.0
			if ab_sq > 0.0001:
				t = clampf(((fx - x0) * abx + (fy - y0) * aby) / ab_sq, 0.0, 1.0)
			var dx: float = fx - (x0 + abx * t)
			var dy: float = fy - (y0 + aby * t)
			var d_sq: float = dx * dx + dy * dy
			if d_sq >= r_out_sq:
				continue
			var d: float = sqrt(d_sq)
			var a: float = ca * clampf((r_out - d) / r_span, 0.0, 1.0)
			if a <= 0.01:
				continue
			var o: int = row_off + px * 4
			if a >= 0.99:
				buf[o] = int(cr)
				buf[o + 1] = int(cg)
				buf[o + 2] = int(cb)
				buf[o + 3] = 255
			else:
				var inv_a: float = 1.0 - a
				buf[o] = int(float(buf[o]) * inv_a + cr * a)
				buf[o + 1] = int(float(buf[o + 1]) * inv_a + cg * a)
				buf[o + 2] = int(float(buf[o + 2]) * inv_a + cb * a)
				buf[o + 3] = 255


static func _draw_disc(buf: PackedByteArray, size: int, cx: int, cy: int, radius: float, col: Color) -> void:
	var r_i: int = ceili(radius + 1.0)
	var min_x: int = maxi(cx - r_i, 0)
	var max_x: int = mini(cx + r_i, size - 1)
	var min_y: int = maxi(cy - r_i, 0)
	var max_y: int = mini(cy + r_i, size - 1)
	var r_sq: float = radius * radius
	for py: int in range(min_y, max_y + 1):
		var dy: float = float(py - cy)
		for px: int in range(min_x, max_x + 1):
			var dx: float = float(px - cx)
			if dx * dx + dy * dy <= r_sq:
				_set_px(buf, size, px, py, col)


static func _fill_polygon(buf: PackedByteArray, size: int, half: float, shape: Array,
		col: Color, offset_px: int) -> void:
	var n: int = shape.size()
	if n < 3:
		return
	var inv_span: float = float(size) / (half * 2.0)
	var xs := PackedFloat32Array()
	var ys := PackedFloat32Array()
	xs.resize(n)
	ys.resize(n)
	var min_y: float = INF
	var max_y: float = -INF
	for i: int in n:
		var pt: Array = shape[i]
		var x: float = (float(pt[0]) + half) * inv_span + float(offset_px)
		var y: float = (float(pt[1]) + half) * inv_span + float(offset_px)
		xs[i] = x
		ys[i] = y
		min_y = minf(min_y, y)
		max_y = maxf(max_y, y)
	var y0: int = clampi(floori(min_y), 0, size - 1)
	var y1: int = clampi(ceili(max_y), 0, size - 1)
	var cr: int = int(clampf(col.r * 255.0, 0.0, 255.0))
	var cg: int = int(clampf(col.g * 255.0, 0.0, 255.0))
	var cb: int = int(clampf(col.b * 255.0, 0.0, 255.0))
	var hits := PackedFloat32Array()

	for py: int in range(y0, y1 + 1):
		var fy: float = float(py) + 0.5
		hits.clear()
		var j: int = n - 1
		for i: int in n:
			var yi: float = ys[i]
			var yj: float = ys[j]
			if (yi <= fy and yj > fy) or (yj <= fy and yi > fy):
				hits.append(xs[i] + (fy - yi) / (yj - yi) * (xs[j] - xs[i]))
			j = i
		if hits.size() < 2:
			continue
		hits.sort()
		var row_off: int = py * size * 4
		for k: int in range(0, hits.size() - 1, 2):
			var xa: int = clampi(floori(hits[k]), 0, size - 1)
			var xb: int = clampi(ceili(hits[k + 1]), 0, size - 1)
			for px: int in range(xa, xb + 1):
				var o: int = row_off + px * 4
				buf[o] = cr
				buf[o + 1] = cg
				buf[o + 2] = cb
				buf[o + 3] = 255


static func _sample_grid_bilinear(heights: PackedFloat32Array, cols: int, half: float,
		step: float, wx: float, wz: float) -> float:
	var gx: float = clampf((wx + half) / step, 0.0, float(cols - 1))
	var gz: float = clampf((wz + half) / step, 0.0, float(cols - 1))
	var x: int = mini(int(gx), cols - 2)
	var z: int = mini(int(gz), cols - 2)
	var fx: float = gx - float(x)
	var fz: float = gz - float(z)
	var i: int = z * cols + x
	var h00: float = heights[i]
	var h10: float = heights[i + 1]
	var h01: float = heights[i + cols]
	var h11: float = heights[i + cols + 1]
	return lerpf(lerpf(h00, h10, fx), lerpf(h01, h11, fx), fz)


static func _fill_bg(buf: PackedByteArray, size: int, col: Color) -> void:
	var fill_img := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	fill_img.fill(col)
	var raw: PackedByteArray = fill_img.get_data()
	buf.clear()
	buf.append_array(raw)


static func _set_px(buf: PackedByteArray, size: int, x: int, y: int, col: Color) -> void:
	if x < 0 or y < 0 or x >= size or y >= size:
		return
	var o: int = (y * size + x) * 4
	buf[o] = int(clampf(col.r * 255.0, 0.0, 255.0))
	buf[o + 1] = int(clampf(col.g * 255.0, 0.0, 255.0))
	buf[o + 2] = int(clampf(col.b * 255.0, 0.0, 255.0))
	buf[o + 3] = 255


static func _blend_px(buf: PackedByteArray, size: int, x: int, y: int, col: Color) -> void:
	if x < 0 or y < 0 or x >= size or y >= size:
		return
	var o: int = (y * size + x) * 4
	var a: float = col.a
	var inv_a: float = 1.0 - a
	buf[o] = int(clampf(float(buf[o]) * inv_a + col.r * 255.0 * a, 0.0, 255.0))
	buf[o + 1] = int(clampf(float(buf[o + 1]) * inv_a + col.g * 255.0 * a, 0.0, 255.0))
	buf[o + 2] = int(clampf(float(buf[o + 2]) * inv_a + col.b * 255.0 * a, 0.0, 255.0))
	buf[o + 3] = 255
