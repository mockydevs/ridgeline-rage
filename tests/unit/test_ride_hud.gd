extends TestCase


func _hud() -> RideHud:
	var hud: RideHud = RideHud.new()
	tree.root.add_child(hud)
	return hud


func _state() -> BikeState:
	return BikeState.new()


func _f1() -> InputEventKey:
	var ev: InputEventKey = InputEventKey.new()
	ev.keycode = KEY_F1
	ev.physical_keycode = KEY_F1
	ev.pressed = true
	return ev


func test_speed_reads_kilometres_per_hour() -> void:
	var hud: RideHud = _hud()
	var state: BikeState = _state()
	state.linear_velocity = Vector3(0.0, 0.0, -25.0) ## 25 m/s
	hud.show_state(state, 0.0, 0.0, &"hardpack")
	check(hud.speed_label.text == "90 km/h", "25 m/s shows as 90 km/h, got '%s'" % hud.speed_label.text)
	check_near(hud.speed_kmh, 90.0, 0.001, "speed in km/h")
	hud.free()


func test_gear_and_rev_warning() -> void:
	var hud: RideHud = _hud()
	var state: BikeState = _state()
	state.gear = 3
	state.rpm = 4000.0
	hud.show_state(state, 0.0, 0.0, &"hardpack")
	check(hud.gear_label.text.contains("3"), "gear 3 is shown, got '%s'" % hud.gear_label.text)
	check(not hud.rpm_warning, "4000 rpm is not a warning")
	state.rpm = 9600.0
	hud.show_state(state, 0.0, 0.0, &"hardpack")
	check(hud.rpm_warning, "9600 rpm turns the rev bar red")
	check_near(hud.rpm_bar.value, 9600.0, 0.001, "rev bar shows rpm")
	hud.free()


func test_pedals_show_percentages() -> void:
	var hud: RideHud = _hud()
	hud.show_state(_state(), 0.5, 1.0, &"hardpack")
	check_near(hud.throttle_bar.value, 50.0, 0.001, "half throttle is a 50 percent bar")
	check_near(hud.brake_bar.value, 100.0, 0.001, "full brake is a 100 percent bar")
	hud.free()


func test_right_lean_reads_positive() -> void:
	var hud: RideHud = _hud()
	var state: BikeState = _state()
	state.rotation = Quaternion(Vector3.BACK, deg_to_rad(-20.0))
	var top: Vector3 = state.rotation * Vector3.UP
	check(top.x > 0.0, "sanity: this rotation tips the top of the bike towards +X (right)")
	hud.show_state(state, 0.0, 0.0, &"hardpack")
	check_near(hud.lean_degrees, 20.0, 0.1, "right lean is positive")
	check(hud.lean_label.text.contains("+20"), "lean text shows +20, got '%s'" % hud.lean_label.text)
	hud.free()


func test_left_lean_reads_negative() -> void:
	var hud: RideHud = _hud()
	var state: BikeState = _state()
	state.rotation = Quaternion(Vector3.BACK, deg_to_rad(30.0))
	hud.show_state(state, 0.0, 0.0, &"hardpack")
	check_near(hud.lean_degrees, -30.0, 0.1, "left lean is negative")
	check(hud.lean_label.text.contains("-30"), "lean text shows -30, got '%s'" % hud.lean_label.text)
	hud.free()


func test_upright_bike_shows_no_lean() -> void:
	var hud: RideHud = _hud()
	var state: BikeState = _state()
	state.rotation = Quaternion(Vector3.UP, deg_to_rad(73.0)) ## yaw is not lean
	hud.show_state(state, 0.0, 0.0, &"hardpack")
	check_near(hud.lean_degrees, 0.0, 0.1, "turning on the spot is not lean")
	hud.free()


func test_suspension_bars_are_fraction_of_travel() -> void:
	var hud: RideHud = _hud()
	var spec: BikeSpec = BikeSpec.new()
	var state: BikeState = _state()
	state.front_compression = spec.front_travel * 0.5
	state.rear_compression = spec.rear_travel * 0.25
	hud.show_state(state, 0.0, 0.0, &"hardpack")
	check_near(hud.front_susp_bar.value, 50.0, 0.1, "front half compressed")
	check_near(hud.rear_susp_bar.value, 25.0, 0.1, "rear quarter compressed")
	hud.free()


func test_surface_name_is_readable() -> void:
	var hud: RideHud = _hud()
	hud.show_state(_state(), 0.0, 0.0, &"wet_mud")
	check(hud.surface_label.text == "Wet Mud", "wet_mud reads as 'Wet Mud', got '%s'" % hud.surface_label.text)
	hud.free()


func test_help_is_visible_at_start_then_hides_after_eight_seconds() -> void:
	var hud: RideHud = _hud()
	check(hud.help_panel.visible, "help is visible when the HUD enters the tree")
	hud._process(7.9)
	check(hud.help_panel.visible, "help still visible at 7.9 s")
	hud._process(0.2)
	check(not hud.help_panel.visible, "help hides after 8 s")
	hud.free()


func test_f1_shows_help_for_eight_seconds_after_being_hidden() -> void:
	var hud: RideHud = _hud()
	hud._process(8.5)
	check(not hud.help_panel.visible, "help hidden after the start period")
	hud._unhandled_input(_f1())
	check(hud.help_panel.visible, "F1 shows the controls")
	hud._process(7.9)
	check(hud.help_panel.visible, "help still visible at 7.9 s after F1")
	hud._process(0.2)
	check(not hud.help_panel.visible, "help hides 8 s after F1")
	hud.free()


func test_controls_text_says_s_also_brakes_the_rear() -> void:
	var hud: RideHud = _hud()
	check(hud.help_panel.get_child(0).text.contains("plus part of the rear"), "S line mentions the rear brake")
	hud.free()


func test_f1_twice_hides_help_early() -> void:
	var hud: RideHud = _hud()
	hud._unhandled_input(_f1())
	check(not hud.help_panel.visible, "F1 hides the controls when they are showing")
	hud._unhandled_input(_f1())
	check(hud.help_panel.visible, "F1 shows them again")
	hud.free()


func test_red_zone_follows_the_bike_spec() -> void:
	var hud: RideHud = _hud()
	var road: BikeSpec = BikeSpec.new()
	road.redline_rpm = 9500.0
	var big: BikeSpec = BikeSpec.new()
	big.redline_rpm = 12000.0
	var state: BikeState = _state()
	state.rpm = 9100.0
	hud.set_spec(road)
	hud.show_state(state, 0.0, 0.0, &"hardpack")
	check(hud.rpm_warning, "9100 rpm is in the last 5% before a 9500 redline")
	hud.set_spec(big)
	hud.show_state(state, 0.0, 0.0, &"hardpack")
	check(not hud.rpm_warning, "9100 rpm is not in the red zone of a 12000 redline")
	state.rpm = 11500.0
	hud.show_state(state, 0.0, 0.0, &"hardpack")
	check(hud.rpm_warning, "11500 rpm is in the red zone of a 12000 redline")
	hud.free()


func test_rev_bar_maximum_follows_the_bike_spec() -> void:
	var hud: RideHud = _hud()
	var big: BikeSpec = BikeSpec.new()
	big.redline_rpm = 12000.0
	hud.set_spec(big)
	check_near(hud.rpm_bar.max_value, 12000.0 * 1.05, 0.001, "rev bar runs 5% past this bike's redline")
	hud.free()


func test_suspension_bars_follow_the_bike_spec_travel() -> void:
	var hud: RideHud = _hud()
	var long_travel: BikeSpec = BikeSpec.new()
	long_travel.front_travel = 0.6
	hud.set_spec(long_travel)
	var state: BikeState = _state()
	state.front_compression = 0.3
	hud.show_state(state, 0.0, 0.0, &"hardpack")
	check_near(hud.front_susp_bar.value, 50.0, 0.1, "0.3 m of 0.6 m travel is half")
	hud.free()


func test_electric_bike_hides_the_gear() -> void:
	var hud: RideHud = _hud()
	var electric: BikeSpec = BikeSpec.new()
	electric.overall_ratios = PackedFloat32Array([8.0])
	hud.set_spec(electric)
	check(not hud.gear_label.visible, "a single-ratio bike hides the gear text")
	var geared: BikeSpec = BikeSpec.new()
	hud.set_spec(geared)
	check(hud.gear_label.visible, "a geared bike shows the gear text")
	hud.free()


func test_panel_sits_bottom_right_at_1080p() -> void:
	var hud: RideHud = _hud()
	await tree.process_frame
	var size: Vector2 = hud.get_viewport().get_visible_rect().size
	var rect: Rect2 = hud._panel.get_global_rect()
	check(rect.get_center().x > size.x * 0.5, "panel centre is in the right half")
	check(rect.get_center().y > size.y * 0.5, "panel centre is in the bottom half")
	hud.free()


func test_scale_follows_window_height() -> void:
	check_near(RideHud.scale_for_height(2160.0), 2.0 * RideHud.scale_for_height(1080.0), 0.001,
		"a 4K window scales the HUD twice as big as 1080p")
	check(RideHud.scale_for_height(540.0) < RideHud.scale_for_height(1080.0), "a smaller window scales down")
