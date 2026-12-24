extends SceneTree
## Where the stages are judged: the real map with its stages, in a real window.
##
##   godot --path . --resolution 1920x1080 --script res://assets/stages/source/studio.gd -- <out folder>
##       [--stage n] [--kind hub] [--measure] shot [shot ...]
##
## shot: name:from:to[:fov] with from and to as x,y,z in the stage's own frame (+Z is the road,
## y above the floor). --hour morning, noon, day, dusk or night.

var _map: RideMap
var _traffic: Traffic
var _camera := Camera3D.new()


func _initialize() -> void:
	_run.call_deferred()


func _vector(text: String) -> Vector3:
	var bits: PackedFloat64Array = text.split_floats(",")
	return Vector3(bits[0], bits[1], bits[2])


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var out: String = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	var pick: int = -1
	var hour: String = "day"
	var shots: Array[PackedStringArray] = []
	var measure: bool = false
	var kind: String = ""
	var i: int = 1
	while i < args.size():
		match args[i]:
			"--stage":
				i += 1
				pick = args[i].to_int()
			"--hour":
				i += 1
				hour = args[i]
			"--kind":
				i += 1
				kind = args[i]
			"--measure":
				measure = true
			_:
				shots.append(args[i].split(":"))
		i += 1
	root.msaa_3d = Viewport.MSAA_4X
	_map = RideMap.new(MapCatalog.MAI_MAHIU)
	root.add_child(_camera)
	_camera.far = 6000.0
	_camera.make_current()
	root.add_child(_map.node)
	TimeOfDay.apply(_map.node, StringName(hour) if TimeOfDay.known(StringName(hour)) else TimeOfDay.DAY)
	BodaStages.studio_kind = StringName(kind)
	_traffic = Traffic.for_map(_map, 1.0, 1)
	_traffic.spawning = false
	root.add_child(_traffic)
	var sun := _map.node.find_child("Sun", false, false) as DirectionalLight3D
	var toward_sun: Vector3 = sun.basis.z
	for n: int in _traffic.stages.size():
		var stage: Dictionary = _traffic.stages[n]
		var frame: Transform3D = stage["frame"]
		print("STAGE %d %s at %s front-to-sun %.2f, %d bikes" % [n, stage["kind"], frame.origin.round(),
				frame.basis.z.dot(toward_sun), (stage["bikes"] as Array).size()])
		if pick < 0 or frame.basis.z.dot(toward_sun) > (_traffic.stages[pick]["frame"] as Transform3D).basis.z.dot(toward_sun):
			if not "--stage" in args:
				pick = n
	var frame: Transform3D = _traffic.stages[pick]["frame"]
	print("using stage %d" % pick)
	# The map as built is a late afternoon: for the other hours of light the studio swings the sun.
	var ahead := Vector3(frame.basis.z.x, 0.0, frame.basis.z.z).normalized()
	if hour == "morning":
		sun.basis = Basis.looking_at(-(ahead * 0.8 + ahead.cross(Vector3.UP) * 0.45 + Vector3.UP * 0.42).normalized())
	elif hour == "noon":
		sun.basis = Basis.looking_at(-(ahead * 0.38 + ahead.cross(Vector3.UP) * 0.2 + Vector3.UP * 0.9).normalized())
	var disc := _map.node.find_child("SunDisc", false, false) as DirectionalLight3D
	if disc != null and hour in ["morning", "noon"]:
		disc.basis = sun.basis
	BodaMeshes.settle()
	for shot: PackedStringArray in shots:
		var from: Vector3 = frame * _vector(shot[1])
		var to: Vector3 = frame * _vector(shot[2])
		_camera.fov = shot[3].to_float() if shot.size() > 3 else 60.0
		_camera.look_at_from_position(from, to)
		for n: int in 90:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join(shot[0] + ".png"))
		print("shot %s" % shot[0])
	if measure:
		await _measure(frame)
	quit()


## The frame's cost looking at the stage from 25 m, with it and without it.
func _measure(frame: Transform3D) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_camera.fov = 42.0
	_camera.look_at_from_position(frame * Vector3(-22.0, 2.0, 9.0), frame * Vector3(0.0, 1.5, 0.0))
	var rid: RID = root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	var mine: Array[Node] = _traffic.find_children("Stage*", "Node3D", false, false)
	var sums: Dictionary = {true: [0.0, 0.0, 0], false: [0.0, 0.0, 0]}
	for round_: int in 8:
		var shown: bool = round_ % 2 == 0
		for node: Node in mine:
			(node as Node3D).visible = shown
		for n: int in 40:
			await process_frame
		for n: int in 120:
			await process_frame
			sums[shown][0] += RenderingServer.viewport_get_measured_render_time_gpu(rid)
			sums[shown][1] += RenderingServer.viewport_get_measured_render_time_cpu(rid)
			sums[shown][2] += 1
	for shown: bool in [true, false]:
		print("FRAME stages %s: gpu %.3f ms, cpu %.3f ms" % ["shown" if shown else "hidden",
				sums[shown][0] / sums[shown][2], sums[shown][1] / sums[shown][2]])
