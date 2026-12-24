extends TestCase
## Riding into something a wheel cannot roll over: it may stop the bike, never fling it.

const SPEEDS: Array[float] = [10.0, 15.0, 20.0]
## Metres up the face the obstacle reaches. The hubs are about a third of a metre up.
const LEDGES: Array[float] = [0.35, 0.55, 0.75]


func _obstacle(size: Vector3, at: Vector3, turned: Basis) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.transform = Transform3D(turned, at)
	tree.root.add_child(body)
	return body


## Rides at the obstacle and returns the biggest change of velocity in any one step, the fastest
## the bike ever went, and whether the rider came off.
func _ride_into(body: StaticBody3D, speed: float, id: StringName) -> Dictionary:
	var rig := RideHarness.new(self)
	rig.bike.setup((load("res://data/bikes/%s.tres" % id) as BikeModel).spec)
	await rig.place(0.0, 150.0)
	rig.launch(speed)
	var before: Vector3 = rig.bike.linear_velocity
	var jolt: float = 0.0
	var fastest: float = 0.0
	for i: int in 180:
		await rig.step()
		jolt = maxf(jolt, (rig.bike.linear_velocity - before).length())
		before = rig.bike.linear_velocity
		fastest = maxf(fastest, before.length())
	var result: Dictionary = {"jolt": jolt, "fastest": fastest, "fell": rig.bike.is_crashed}
	await rig.free_bike()
	body.free()
	return result


func _judge(label: String, r: Dictionary, speed: float, height: float) -> void:
	print("     %-26s %2.0f m/s: biggest step %5.1f m/s, fastest %5.1f, %s" % [label, speed, r.jolt, r.fastest,
			"fell" if r.fell else "rode on"])
	check(r.jolt <= speed + 2.0, "%s at %.0f m/s: one step changed the speed by %.1f m/s" % [label, speed, r.jolt])
	check(r.fastest <= speed + 2.0, "%s at %.0f m/s: left at %.1f m/s" % [label, speed, r.fastest])
	if height >= 0.7:
		check(r.fell, "%s at %.0f m/s: a wall to the wheel, and the rider stayed on" % [label, speed])


func test_a_square_ledge() -> void:
	for id: StringName in [&"savanna_450", &"tumaini_150"]:
		for height: float in LEDGES:
			for speed: float in SPEEDS:
				var body: StaticBody3D = _obstacle(Vector3(12.0, height, 6.0), Vector3(0.0, height * 0.5, 138.0), Basis())
				_judge("%s ledge %.2f m" % [id, height], await _ride_into(body, speed, id), speed, height)


func test_the_edge_of_a_boulder() -> void:
	for id: StringName in [&"savanna_450", &"tumaini_150"]:
		for height: float in [0.4, 0.65]:
			for speed: float in SPEEDS:
				# A tipped block: one corner meets the front wheel first, off centre.
				var turned := Basis.from_euler(Vector3(deg_to_rad(25.0), deg_to_rad(35.0), deg_to_rad(20.0)))
				var reach: float = 0.5 * (absf(turned.x.y) + absf(turned.y.y) + absf(turned.z.y))
				var side: float = 1.6
				var body: StaticBody3D = _obstacle(Vector3.ONE * side,
						Vector3(0.25, height - reach * side, 140.0), turned)
				_judge("%s boulder %.2f m" % [id, height], await _ride_into(body, speed, id), speed, height)
