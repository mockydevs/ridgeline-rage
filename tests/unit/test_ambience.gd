extends TestCase
## The mix and behaviour of the place's sounds. The loops themselves are checked for clicks,
## clipping and silence with all other sounds in test_bike_audio.gd.

const FAR: float = INF


func _spawn() -> WorldAmbience:
	var ambience := WorldAmbience.new()
	tree.root.add_child(ambience)
	ambience.set_process(false)
	return ambience


func _settle(ambience: WorldAmbience, targets: Dictionary[StringName, float]) -> void:
	for i: int in 300:
		ambience.follow(1.0 / 60.0, targets)


func test_mix_follows_height_and_distance_within_the_cap() -> void:
	var low: Dictionary = WorldAmbience.mix(10.0, TimeOfDay.DAY, FAR, FAR)
	var high: Dictionary = WorldAmbience.mix(480.0, TimeOfDay.DAY, FAR, FAR)
	check(float(high[&"wind"]) > float(low[&"wind"]) * 2.0, "windier on the heights")
	check(float(low[&"road"]) == 0.0 and float(low[&"stream"]) == 0.0, "no road or stream near")
	for id: StringName in [&"road", &"stream"]:
		var last: float = INF
		for metres: float in [0.0, 30.0, 60.0, 100.0]:
			var gain: float = WorldAmbience.mix(0.0, TimeOfDay.DAY, metres, metres)[id]
			check(gain < last or metres == 0.0, "%s fades with distance" % id)
			last = gain
	for time: StringName in TimeOfDay.TITLES:
		var loud: Dictionary = WorldAmbience.mix(5000.0, time, 0.0, 0.0)
		for id: StringName in WorldAmbience.LAYERS:
			check_between(loud[id], 0.0, WorldAmbience.MAX_GAIN, "%s at %s" % [id, time])


func test_birds_by_day_and_insects_after_dark() -> void:
	var day: Dictionary = WorldAmbience.mix(0.0, TimeOfDay.DAY, FAR, FAR)
	var dusk: Dictionary = WorldAmbience.mix(0.0, TimeOfDay.DUSK, FAR, FAR)
	var night: Dictionary = WorldAmbience.mix(0.0, TimeOfDay.NIGHT, FAR, FAR)
	check(float(day[&"birds"]) > float(day[&"insects"]) * 5.0, "day belongs to the birds")
	check(float(dusk[&"insects"]) > float(dusk[&"birds"]), "insects lead at dusk")
	check(float(night[&"birds"]) == 0.0 and float(night[&"insects"]) > 0.1, "no birds at night")


func test_process_reads_the_hour_and_the_place() -> void:
	var ambience: WorldAmbience = _spawn()
	ambience.setup([[[-500.0, 0.0], [500.0, 0.0]]], [], 1024.0)
	ambience.listener = Node3D.new()
	ambience.add_child(ambience.listener)
	var before: StringName = TimeOfDay.current
	TimeOfDay.current = TimeOfDay.NIGHT
	ambience.listener.position = Vector3(0.0, 0.0, 20.0)
	for i: int in 300:
		ambience._process(1.0 / 60.0)
	check(ambience.gain_of(&"insects") > 0.1 and ambience.gain_of(&"birds") < 0.01, "night heard")
	check(ambience.gain_of(&"road") > 0.1 and ambience.gain_of(&"stream") == 0.0, "road heard, no stream")
	TimeOfDay.current = TimeOfDay.DAY
	ambience.listener.position = Vector3(0.0, 0.0, 900.0)
	for i: int in 300:
		ambience._process(1.0 / 60.0)
	check(ambience.gain_of(&"birds") > 0.1 and ambience.gain_of(&"road") < 0.01, "day, away from the road")
	TimeOfDay.current = before
	ambience.free()


func test_distance_field_is_close_to_the_true_distance() -> void:
	var line: Array = [[-700.0, -300.0], [100.0, 250.0], [600.0, 200.0]]
	var field := WorldAmbience.DistanceField.new()
	check(field.at(0.0, 0.0) == INF, "nothing built, nothing near")
	field.build([line], 1024.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i: int in 300:
		var p := Vector2(rng.randf_range(-900.0, 900.0), rng.randf_range(-900.0, 900.0))
		var truth: float = INF
		for k: int in line.size() - 1:
			var near: Vector2 = Geometry2D.get_closest_point_to_segment(p,
					Vector2(line[k][0], line[k][1]), Vector2(line[k + 1][0], line[k + 1][1]))
			truth = minf(truth, near.distance_to(p))
		check_near(field.at(p.x, p.y), truth, 32.0 + truth * 0.08, "distance at %s" % p)


## A layer nobody can hear must not go on playing, and must come back by itself.
func test_layers_start_loop_and_stop() -> void:
	var ambience: WorldAmbience = _spawn()
	for id: StringName in WorldAmbience.LAYERS:
		check(not ambience.is_playing(id), "%s silent at first" % id)
	var all: Dictionary[StringName, float] = {}
	for id: StringName in WorldAmbience.LAYERS:
		all[id] = 0.2
	_settle(ambience, all)
	for id: StringName in WorldAmbience.LAYERS:
		check(ambience.is_playing(id), "%s plays" % id)
		check_near(ambience.gain_of(id), 0.2, 0.01, "%s reaches its level" % id)
	for voice: Node in ambience.get_children():
		var player := voice as AudioStreamPlayer
		var stream := player.stream as AudioStreamWAV
		check(stream.loop_mode == AudioStreamWAV.LOOP_FORWARD and stream.loop_end > stream.mix_rate, "%s loops" % voice.name)
		check(player.bus == WorldAmbience.BUS, "%s on its own bus" % voice.name)
	_settle(ambience, {})
	for id: StringName in WorldAmbience.LAYERS:
		check(not ambience.is_playing(id), "%s stopped" % id)
	_settle(ambience, all)
	check(ambience.is_playing(&"birds"), "birds come back")
	ambience.free()
