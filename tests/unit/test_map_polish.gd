extends TestCase


func _count_placeholders(text: String) -> PackedStringArray:
	var re := RegEx.new()
	re.compile("%(?:\\.\\d+)?[sd]")
	var out: PackedStringArray = []
	for m: RegExMatch in re.search_all(text):
		out.append(m.get_string())
	out.sort()
	return out


func test_map_text_swahili_complete_and_matching_placeholders() -> void:
	for key: StringName in MapText.WORDS:
		var entry: Dictionary = MapText.WORDS[key]
		check(entry.has("en") and entry.has("sw"), "missing en/sw for %s" % key)
		var en_s: String = String(entry["en"])
		var sw_s: String = String(entry["sw"])
		check(not sw_s.is_empty(), "empty sw text for %s" % key)
		check(_count_placeholders(en_s) == _count_placeholders(sw_s),
			"placeholder mismatch for %s: %s vs %s" % [key, en_s, sw_s])

	MapText.set_language("sw")
	check(MapText.t(&"map_title") == "Ramani", "Swahili map title")
	check(MapText.t(&"status_arrived") == "Umefika", "Swahili arrived")
	MapText.set_language("xx")
	check(MapText.language == "en" and MapText.t(&"map_title") == "Map", "invalid lang falls back to en")


func test_region_map_picture_decompresses_deflate_heights_and_draws_features() -> void:
	var bs: int = 32
	var heights := PackedFloat32Array()
	heights.resize(bs * bs)
	for z: int in bs:
		for x: int in bs:
			heights[z * bs + x] = float(x) * 4.0 + float(z) * 1.5
	var img: Image = MapPicture.render_sync({
		"kind": "region",
		"half": 512.0,
		"base_size": bs,
		"heights": heights,
		"water_level": 18.0,
		"info": {
			"streams": [{"kind": "stream", "points": [[-200.0, -200.0], [200.0, 200.0]]}],
			"buildings": [[100.0, -120.0]],
			"roads": [{"kind": "tertiary", "points": [[-400.0, 0.0], [400.0, 0.0]]}],
		},
	}, 128)
	check(img != null and img.get_width() == 128, "region image built")
	var low_col: Color = img.get_pixel(2, 2)
	var high_col: Color = img.get_pixel(125, 125)
	check(low_col.b > low_col.r, "low water pixel rendered blue: %s" % low_col)
	check(not low_col.is_equal_approx(high_col), "region image has distinct water/land relief")


func test_route_clear_turn_skips_short_connector_and_windowed_progress_matches() -> void:
	var route := Route.new()
	route.valid = true
	var seg_conn := Route.Segment.new()
	seg_conn.is_connector = true
	seg_conn.lane_id = 1
	var seg_main := Route.Segment.new()
	seg_main.lane_id = 2
	route.segments = [seg_conn, seg_main]

	var t_conn := Route.Turn.new()
	t_conn.kind = Route.TurnKind.RIGHT
	t_conn.distance = 9.0
	t_conn.segment_index = 0
	var t_real := Route.Turn.new()
	t_real.kind = Route.TurnKind.LEFT
	t_real.distance = 24.0
	t_real.segment_index = 1
	var t_arrive := Route.Turn.new()
	t_arrive.kind = Route.TurnKind.ARRIVE
	t_arrive.distance = 500.0
	t_arrive.segment_index = 1
	route.turns = [t_conn, t_real, t_arrive]

	var picked: Route.Turn = route.next_clear_turn_after(0.0, 22.0)
	check(picked == t_real, "expected short 9 m connector turn skipped in favour of 24 m left turn")
	var far_pick: Route.Turn = route.next_clear_turn_after(200.0, 22.0)
	check(far_pick == t_arrive, "expected arrival turn returned near end")

	# Windowed progress fast-path on a long 1,000-vertex route.
	var big := Route.new()
	big.valid = true
	var s0 := Route.Segment.new()
	s0.lane_id = 10
	s0.s_start = 0.0
	s0.s_end = 1000.0
	s0.distance = 1000.0
	big.segments = [s0]
	for i: int in 1001:
		big.points.append(Vector3(float(i), 0.0, sin(float(i) * 0.02) * 10.0))
		big.point_distances.append(float(i))
		big.point_times.append(float(i) * 0.1)
		big.point_segments.append(0)
	big.length = 1000.0
	big.time_s = 100.0
	var target := Vector3(640.0, 0.0, sin(640.0 * 0.02) * 10.0 + 3.0)
	var p_full: Route.Progress = big.progress(target, Vector3.RIGHT, 20.0, -1.0)
	var p_win: Route.Progress = big.progress(target, Vector3.RIGHT, 20.0, 635.0)
	check_near(p_win.route_distance, p_full.route_distance, 0.5, "windowed progress matches full scan")


## The heights of a real place: without them its map is one flat colour.
func test_the_map_of_hells_gate_shows_its_hills() -> void:
	var img: Image = MapPicture.render_sync({
		"kind": "region",
		"half": 2048.0,
		"info": {"id": "hells_gate"},
		"data_dir": "res://world/places/hells_gate/map_data",
	}, 128)
	var shades: Dictionary = {}
	for y: int in range(4, 124, 4):
		for x: int in range(4, 124, 4):
			shades[img.get_pixel(x, y).to_rgba32()] = true
	check(shades.size() > 60, "the map of Hell's Gate is flat: %d colours" % shades.size())
