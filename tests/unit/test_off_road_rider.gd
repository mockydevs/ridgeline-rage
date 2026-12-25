extends TestCase
## The save itself: a rider catches a bike that is going over, shows it, and cannot catch everything.

const Rig := preload("res://tests/unit/rider_rig.gd")


## Rolling at `speed` on grass, leaned `lean` degrees to the right and still going over.
func _topple(assist: Bike.Assist, speed: float, lean: float, roll_rate: float) -> Dictionary:
	var rig := RideHarness.new(self, assist)
	rig.pave(&"grass")
	await rig.place(0.0, 150.0)
	rig.launch(speed)
	var state: BikeState = rig.bike.get_state()
	var forward: Vector3 = -rig.bike.global_basis.z
	state.rotation = Quaternion(forward, deg_to_rad(lean)) * state.rotation
	state.angular_velocity = forward * roll_rate
	rig.bike.apply_state(state)
	var saved: float = 0.0
	var side: float = 0.0
	var rate: float = roll_rate
	var sharpest: float = 0.0
	var at: int = 0
	for i: int in 360:
		await rig.step()
		if rig.bike.is_crashed:
			break
		# Read by name, so that physics without a save fails the checks instead of stopping the script.
		var holding: Variant = rig.bike.balance.get(&"saving")
		if holding != null and holding > saved:
			saved = holding
			side = rig.bike.balance.get(&"saving_side")
		var now: float = rig.bike.angular_velocity.dot(-rig.bike.global_basis.z)
		if i > 8 and absf(now - rate) / RideHarness.DT > sharpest:
			sharpest = absf(now - rate) / RideHarness.DT
			at = i
		rate = now
	var result: Dictionary = {"fell": rig.bike.is_crashed, "saved": saved, "side": side,
			"lean": rad_to_deg(rig.bike.lean_angle()), "speed": rig.speed(), "sharpest": sharpest, "at": at}
	print("     assist %d, %.0f m/s, %.0f deg: %s" % [assist, speed, lean, result])
	await rig.free_bike()
	return result


func test_slow_topple_is_caught_with_a_foot() -> void:
	for side: float in [-1.0, 1.0]:
		var r: Dictionary = await _topple(Bike.Assist.STANDARD, 5.0, 45.0 * side, 0.8 * side)
		check(not r.fell, "fell from 45 degrees at walking-race speed")
		check(r.saved > 0.3 and r.side == side, "no foot on side %.0f: %.2f on %.0f" % [side, r.saved, r.side])
		check(absf(r.lean) < 15.0, "still leaning %.0f degrees" % r.lean)
		# No snap upright: a hundred radians a second squared would be a blow, not a rider.
		check(r.sharpest < 25.0, "roll changed by %.0f rad/s^2" % r.sharpest)


func test_a_save_has_limits() -> void:
	check((await _topple(Bike.Assist.STANDARD, 20.0, 55.0, 2.5)).fell, "saved a hopeless fall at 72 km/h")
	var plain: Dictionary = await _topple(Bike.Assist.SIMULATION, 5.0, 45.0, 0.8)
	check(plain.fell and plain.saved == 0.0, "SIMULATION helped")


func test_a_wall_still_throws_the_rider() -> void:
	var rig := RideHarness.new(self)
	await rig.place(0.0, 150.0)
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(12.0, 3.0, 1.0)
	shape.shape = box
	wall.add_child(shape)
	wall.position = Vector3(0.0, 1.0, 138.0)
	tree.root.add_child(wall)
	rig.launch(15.0)
	for i: int in 180:
		await rig.step()
		if rig.bike.is_crashed:
			break
	check(rig.bike.is_crashed, "rode into a wall at 54 km/h and stayed on")
	wall.free()
	await rig.free_bike()


func test_the_figure_puts_a_foot_down() -> void:
	for side: int in [-1, 1]:
		var rig := Rig.new(self, &"savanna_450")
		var lean: float = deg_to_rad(32.0) * side
		rig.bike.basis = Basis(Vector3.FORWARD, lean)
		rig.visual.force_update_transform()
		rig.figure.update_pose(0.1)
		# Standing still the rider may already have a foot down of its own accord: take that away.
		var solve_alone := func() -> void:
			rig.figure.intent.dab = 0.0
			rig.figure.intent.foot_out = 0.0
			rig.figure.pose.solve(rig.figure.intent, rig.figure._mounts)
		solve_alone.call()
		var riding: Array[Vector3] = [rig.figure.pose.sole_point(0), rig.figure.pose.sole_point(1)]
		var hips: float = rig.hips().x
		rig.bike.balance.set(&"saving", 1.0)
		rig.bike.balance.set(&"saving_side", float(side))
		# The figure has to pass the save on from the bike to the pose.
		var down: int = 0 if side < 0 else 1
		var last: Vector3 = riding[down]
		var fastest: float = 0.0
		for i: int in 18:
			rig.figure.update_pose(1.0 / 60.0)
			solve_alone.call()
			var now: Vector3 = rig.figure.pose.sole_point(down)
			fastest = maxf(fastest, now.distance_to(last) * 60.0)
			last = now
		# Quick, but a leg that swings: all the way in one frame would be 9 m/s and more.
		check(fastest > 1.5 and fastest < 7.0, "side %d: the foot goes down at %.1f m/s" % [side, fastest])
		var sole: Vector3 = rig.figure.global_transform * rig.figure.pose.sole_point(down)
		var height: float = sole.y - rig.bike.global_position.y
		check(height < 0.25, "side %d: the boot is %.2f m up" % [side, height])
		check((rig.figure.pose.sole_point(down) - riding[down]).x * side > 0.15, "side %d: the leg stayed in" % side)
		check(rig.figure.pose.sole_point(1 - down).distance_to(riding[1 - down]) < 0.08, "side %d: the other foot left its peg" % side)
		check((rig.hips().x - hips) * side < -0.04, "side %d: the hips did not move off the fall" % side)
		rig.figure.free()
		rig.bike.free()
	await physics_steps(1)
