extends TestCase
## Points for driving through traffic: what counts, what does not, and what a crash takes away.

const HALF := Vector2(0.92, 2.37)
const DT: float = 1.0 / 60.0


## Drives past a saloon that goes `their` m/s (negative: the other way), `gap` m between the two sides.
func _pass(points: RoadPoints, gap: float, mine: float, their: float, id: int = 1) -> void:
	var v := TrafficVehicle.new()
	v.id = id
	v.kind = VehicleKinds.of(&"saloon_new")
	v.size = Vector3(v.kind.width, v.kind.height, v.kind.length)
	v.front = v.kind.length * 0.5
	v.back = v.front
	v.speed = absf(their)
	v.basis = Basis.IDENTITY if their >= 0.0 else Basis(Vector3.UP, PI)
	v.velocity = Vector3(0.0, 0.0, -their)
	v.position = Vector3(0.0, 0.0, -40.0)
	points.traffic.vehicles = [v]
	var at := Vector3(HALF.x + v.kind.width * 0.5 + gap, 0.0, 0.0)
	for i: int in 60 * 20:
		at.z -= mine * DT
		v.position.z -= their * DT
		points.step(DT, Transform3D(Basis.IDENTITY, at), Vector3(0.0, 0.0, -mine), HALF, false, true)
		if at.z < v.position.z - 8.0:
			break
	points.traffic.vehicles = []


func _points() -> RoadPoints:
	var traffic := Traffic.new()
	var points := RoadPoints.new(traffic)
	tree.root.add_child(points)
	return points


func _end(points: RoadPoints) -> void:
	points.traffic.free()
	points.free()


func test_close_passes_count_by_how_close_and_how_fast() -> void:
	var got: Dictionary = {}
	for one: Array in [["near", 0.3, 25.0, -20.0], ["less near", 0.8, 25.0, -20.0], ["wide", 1.6, 25.0, -20.0],
			["slow", 0.3, 10.0, -20.0], ["in a queue", 0.3, 20.0, 15.0]]:
		var points: RoadPoints = _points()
		_pass(points, one[1], one[2], one[3])
		got[one[0]] = points.run
		_end(points)
	check(got["near"] > got["less near"] and got["less near"] >= 100.0, "closer is worth more: %s" % got)
	check(got["wide"] == 0.0 and got["slow"] == 0.0, "far off or slowly it is nothing: %s" % got)
	check_near(got["in a queue"], 80.0, 0.1, "only the overtaking counts there")


func test_overtaking_counts_once_and_only_going_by_forwards() -> void:
	var points: RoadPoints = _points()
	_pass(points, 1.8, 25.0, 12.0)
	check(points.feats == 1 and points.last == "Overtook", "%d feats, %s" % [points.feats, points.last])
	_pass(points, 1.8, 25.0, 0.0, 2)
	check(points.total + points.worth() == 80, "something parked is not overtaken: %d" % (points.total + points.worth()))
	_end(points)


func test_a_run_grows_is_banked_and_a_crash_takes_only_the_run() -> void:
	var points: RoadPoints = _points()
	_pass(points, 0.4, 25.0, -20.0, 1)
	var one: int = points.worth()
	_pass(points, 0.4, 25.0, -20.0, 2)
	check(points.worth() > one * 2, "two in a run are worth more than twice one: %d and %d" % [one, points.worth()])
	var run: int = points.worth()
	for i: int in roundi((RoadPoints.CALM + 0.2) / DT):
		points.step(DT, Transform3D.IDENTITY, Vector3(0.0, 0.0, -25.0), HALF, false, true)
	check(points.total == run and points.run == 0.0 and points.best == run, "banked: %d of %d" % [points.total, run])
	_pass(points, 0.4, 25.0, -20.0, 3)
	points.step(DT, Transform3D.IDENTITY, Vector3(0.0, 0.0, -15.0), HALF, true, true)
	check(points.run == 0.0 and points.total == run, "the crash took the run, not the bank: %d" % points.total)
	_end(points)


func test_a_slide_counts_and_driving_straight_does_not() -> void:
	for angle: float in [0.0, 0.5]:
		var points: RoadPoints = _points()
		for i: int in 60:
			points.step(DT, Transform3D(Basis(Vector3.UP, angle), Vector3.ZERO), Vector3(0.0, 0.0, -18.0), HALF, false, true)
		check((points.run > 50.0) == (angle > 0.0), "at %.1f rad: %.0f" % [angle, points.run])
		_end(points)


func test_the_choice_of_traffic_is_kept_and_nonsense_is_not() -> void:
	var path: String = "user://test_road_points.json"
	var profile := PlayerProfile.new()
	check(profile.traffic == &"busy", "busy unless chosen otherwise")
	profile.traffic = &"quiet"
	profile.best_run = 1234
	profile.has_ridden_choice = true
	check(profile.save_to(path), "saved")
	var again: PlayerProfile = PlayerProfile.load_from(path)
	check(again.traffic == &"quiet" and again.best_run == 1234, "read again: %s, %d" % [again.traffic, again.best_run])
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string('{"version": 1, "builds": {}, "traffic": "jam", "best_run": -5}')
	file.close()
	again = PlayerProfile.load_from(path)
	check(again.traffic == &"busy" and again.best_run == 0, "nonsense: %s, %d" % [again.traffic, again.best_run])
	for suffix: String in ["", ".bak", ".tmp"]:
		DirAccess.remove_absolute(path + suffix)
