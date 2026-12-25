extends TestCase


func test_graphics_monitor_handles_empty_frames_and_teardown() -> void:
	var settings := GraphicsSettings.new()
	settings.show_stats = true
	settings.adaptive = true
	var monitor := GraphicsMonitor.new(settings)
	tree.root.add_child(monitor)
	monitor._start = Time.get_ticks_usec() - GraphicsMonitor.REPORT_US - 1000
	monitor._sample = monitor._start
	monitor._frames.clear()
	monitor._process(0.016)
	check(monitor.budget != null, "budget initialized on tree entry")
	monitor.free()


func test_foot_input_take_turned_resets_delta() -> void:
	var inp := FootInput.new()
	inp.turned = Vector2(0.25, -0.1)
	var taken: Vector2 = inp.take_turned()
	check_near(taken.x, 0.25, 0.0001, "x delta returned")
	check_near(taken.y, -0.1, 0.0001, "y delta returned")
	check(inp.take_turned() == Vector2.ZERO, "subsequent read is zero")
	inp.free()
