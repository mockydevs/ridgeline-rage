class_name RideJobs
extends Node3D
## The jobs of a free ride: people who wait beside the way with goods or for a lift, the load on the bike,
## the clock and the pay. Stop beside one and press J, or A on a gamepad. Only on maps that have jobs.

const STOPPED: float = 1.2 ## m/s
const PEOPLE_WITHIN: float = 160.0 ## m from which whoever waits is drawn
const BESIDE: float = 3.2 ## m from the way to where they wait
const RESULT_SECONDS: float = 9.0
const SURE_SECONDS: float = 3.0 ## within which giving up has to be asked for again
const ACTION: StringName = &"ride_job"
const WHO: Dictionary = {"farm_delivery": "man5", "boda_ride": "woman"}

var runner := MissionRunner.new()
var save: MissionSave
var keeps: bool = false ## whether earnings go to disk
var story: StoryBook
var offered: MissionDef ## what J would take now

var _ride: RideSession
var _jobs: Array[MissionDef] = []
var _markers := MissionMarkers.new()
var _meter := BikeComfortMeter.new()
var _waiting: Dictionary[StringName, Person] = {}
var _crates: Crates
var _pillion: Pillion
var _panel: PanelContainer
var _title: Label
var _text: Label
var _result_left: float = 0.0
var _sure_left: float = 0.0
var _count: int = 0


func _init(ride: RideSession, p_story: StoryBook) -> void:
	name = "Jobs"
	_ride = ride
	story = p_story
	save = MissionSave.new()


func _ready() -> void:
	_jobs = MissionCatalog.for_map(_ride.map.info.id)
	# In the order they come up along the way.
	var from: Vector3 = _ride.map.spawn_transform().origin
	_jobs.sort_custom(func(a: MissionDef, b: MissionDef) -> bool:
		return a.start_position.distance_to(from) < b.start_position.distance_to(from))
	if not InputMap.has_action(ACTION):
		InputMap.add_action(ACTION)
		var key := InputEventKey.new()
		key.physical_keycode = KEY_J
		InputMap.action_add_event(ACTION, key)
		var button := InputEventJoypadButton.new()
		button.button_index = JOY_BUTTON_A
		InputMap.action_add_event(ACTION, button)
	keeps = _ride.profile != null and not _ride.profile.path.is_empty()
	if keeps:
		save.load_from_disk()
	add_child(_markers)
	_markers.setup(_jobs)
	_build_panel()
	if not _jobs.is_empty() and _ride.map.node.has_method(&"clear_ground"):
		var bare: PackedVector3Array = []
		for job: MissionDef in _jobs:
			var spot: Vector3 = _waits_at(job).origin
			bare.append(Vector3(spot.x, spot.z, 2.6))
		_ride.map.node.call(&"clear_ground", bare)


## Where to stop for a job: on the way, a little further on than its very beginning.
func spot_of(job: MissionDef) -> Transform3D:
	if not _ride.map.has_trail():
		return _ride._ground_pose(job.start_position, Vector3.FORWARD)
	var trail: Curve3D = _ride.map.trail()
	var here: float = clampf(trail.get_closest_offset(job.start_position), 10.0, trail.get_baked_length() - 10.0)
	return _ride._ground_pose(trail.sample_baked(here), trail.sample_baked(here + 4.0) - trail.sample_baked(here - 4.0))


func jobs() -> Array[MissionDef]:
	return _jobs


## One physics step, after the bike's.
func step(delta: float) -> void:
	if _jobs.is_empty():
		return
	var bike: Bike = _ride.bike
	_result_left = maxf(_result_left - delta, 0.0)
	_sure_left = maxf(_sure_left - delta, 0.0)
	var pressed: bool = Input.is_action_just_pressed(ACTION)
	if runner.state == MissionRunner.State.ACTIVE:
		_meter.sample_bike(bike, delta)
		var result: Dictionary = runner.step_with_meter(delta, bike.global_position, _meter)
		if not result.is_empty():
			_done(result)
		elif pressed and bike.linear_velocity.length() < STOPPED:
			if _sure_left > 0.0:
				give_up()
			else:
				_sure_left = SURE_SECONDS
		return
	offered = null
	if _result_left <= 0.0 and not bike.is_crashed and bike.linear_velocity.length() < STOPPED:
		for job: MissionDef in _jobs:
			if bike.global_position.distance_to(job.start_position) < job.start_radius:
				offered = job
	if pressed and offered != null:
		take(offered)


func take(job: MissionDef) -> void:
	if not runner.start(job):
		return
	offered = null
	_meter.reset()
	_markers.set_active_goal(job)
	_load(job)


func give_up() -> void:
	runner.cancel()
	_unload()
	_markers.set_active_goal(null)
	_say("Job given up", "No pay this time.")


## The bike has been changed for another: what it carried goes onto the new one.
func new_bike() -> void:
	if runner.state == MissionRunner.State.ACTIVE:
		_load(runner.active)


## Beside the start of the first job not done yet, or of the first one.
func next_start() -> MissionDef:
	for job: MissionDef in _jobs:
		if int(save.record_for(job.id).get("completed", 0)) == 0:
			return job
	return _jobs[0] if not _jobs.is_empty() else null


## Once a frame, after the rider has been posed.
func follow(delta: float) -> void:
	if _jobs.is_empty():
		return
	var crashed: bool = _ride.crash_stage != RideSession.Crash.NONE or _ride.bike.is_crashed
	if _pillion != null:
		if crashed and not _pillion.thrown():
			_pillion.throw(_ride.bike.linear_velocity)
		_pillion.follow(delta, crashed)
	_place_people()
	_show()


func _load(job: MissionDef) -> void:
	_unload()
	_ride.bike.set_cargo(job.load_kg)
	var rider: RiderFigure = _ride._rider as RiderFigure
	if job.kind == "boda_ride":
		if rider != null and rider.pose != null:
			_pillion = Pillion.new()
			add_child(_pillion)
			_pillion.setup(WHO[job.kind], rider, _ride._visual, _ride.map.height_at)
		return
	_crates = Crates.new()
	_ride._visual.add_child(_crates)
	_crates.position = _ride._visual.seat_transform().origin + Vector3(0.0, 0.06, 0.42)


func _unload() -> void:
	if is_instance_valid(_ride.bike):
		_ride.bike.set_cargo(0.0)
	for load: Node in [_crates, _pillion]:
		if is_instance_valid(load):
			load.queue_free()
	_crates = null
	_pillion = null


func _done(result: Dictionary) -> void:
	_unload()
	_markers.set_active_goal(null)
	_count += 1
	save.record_result(result)
	if keeps:
		save.save_to_disk()
	var words: Dictionary = story.mission_frame(StringName(result[&"kind"]), _count)
	if not result[&"succeeded"]:
		_say("Job failed", String(words.get(&"very_late", "")) if result[&"reason"] == &"time_expired"
				else ("The passenger got off and walked." if result[&"kind"] == "boda_ride" else "Nothing left to sell in those crates."))
		return
	var good: bool = float(result[&"condition"]) >= 0.65
	var line: StringName = &"late" if result[&"reason"] == &"delivered_late" else (&"smooth" if good else &"rough")
	story.note_courtesy(3 if good else 1)
	var told: String = story.hear(_ride.map.info.id, _count)
	_say("Paid KSh %d" % result[&"payout"], "“%s”\n%s\nEarned in all: KSh %d" % [words.get(line, ""), told, save.total_earned])


func _say(title: String, text: String) -> void:
	_title.text = title
	_text.text = text
	_result_left = RESULT_SECONDS


func _show() -> void:
	_panel.visible = true
	if _result_left > 0.0:
		return
	if runner.state == MissionRunner.State.ACTIVE:
		var now: Dictionary = runner.snapshot()
		var job: MissionDef = runner.active
		var left: float = now[&"time_remaining_s"]
		_title.text = job.display_name
		var state: String = "Crates whole: %d of %d" % [now[&"crates_intact"], now[&"crate_count"]] if job.kind == "farm_delivery" \
				else "Passenger: %d%% happy" % roundi(float(now[&"condition"]) * 100.0)
		var far: float = _ride.bike.global_position.distance_to(job.goal_position)
		_text.text = "%s    %s\n%s    Pay now: KSh %d" % [
			"%.1f km to go" % (far / 1000.0) if far > job.goal_radius else "Stop here",
			"LATE" if now[&"late"] else "%d:%02d left" % [int(left) / 60, int(left) % 60], state, now[&"payout_preview"]]
		if _sure_left > 0.0:
			_text.text += "\nJ / A again: give the job up"
	elif offered != null:
		_title.text = offered.display_name
		_text.text = "“%s”\n%.1f km    KSh %d    %d min\nJ / A: take the job" % [
			story.mission_frame(StringName(offered.kind), _count).get(&"intro", offered.description),
			offered.trail_length_m / 1000.0, offered.base_reward, ceili(offered.time_limit_s / 60.0)]
	else:
		_panel.visible = false


## Whoever waits with a job, once near enough to be seen.
func _place_people() -> void:
	var at: Vector3 = _ride.bike.global_position
	for job: MissionDef in _jobs:
		var riding: bool = runner.state == MissionRunner.State.ACTIVE and runner.active == job and job.kind == "boda_ride"
		var wanted: bool = at.distance_to(job.start_position) < PEOPLE_WITHIN and not riding
		if wanted and not _waiting.has(job.id):
			_waiting[job.id] = _wait_at(job)
		elif not wanted and _waiting.has(job.id):
			_waiting[job.id].queue_free()
			_waiting.erase(job.id)


func _wait_at(job: MissionDef) -> Person:
	var person := Person.new()
	add_child(person)
	person.setup_as(WHO[job.kind])
	person.ground = _ride.map.height_at
	person.global_transform = _waits_at(job)
	return person


## Where whoever has the job stands, facing the way.
func _waits_at(job: MissionDef) -> Transform3D:
	var stop: Transform3D = spot_of(job)
	var along: Vector3 = (-stop.basis.z).slide(Vector3.UP).normalized()
	var spot: Vector3 = stop.origin + along * 2.0
	var side: Vector3 = along.cross(Vector3.UP)
	# On whichever side the ground is level with the way.
	if absf(_ride.map.height_at(spot + side * BESIDE) - spot.y) > absf(_ride.map.height_at(spot - side * BESIDE) - spot.y):
		side = -side
	spot += side * BESIDE
	spot.y = _ride.map.height_at(spot)
	return Transform3D(Basis.looking_at(-side), spot)


func _build_panel() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 11
	add_child(layer)
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_panel.offset_right = -18.0
	_panel.offset_left = -18.0
	_panel.offset_top = 56.0
	_panel.offset_bottom = 56.0
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var look := StyleBoxFlat.new()
	look.bg_color = Color(0.06, 0.08, 0.11, 0.8)
	look.set_corner_radius_all(6)
	look.set_content_margin_all(12.0)
	_panel.add_theme_stylebox_override("panel", look)
	layer.add_child(_panel)
	var column := VBoxContainer.new()
	_panel.add_child(column)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 22)
	_title.add_theme_color_override("font_color", Color(0.98, 0.90, 0.45))
	column.add_child(_title)
	_text = Label.new()
	_text.add_theme_font_size_override("font_size", 18)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(380.0, 0.0)
	column.add_child(_text)
	_panel.visible = false
