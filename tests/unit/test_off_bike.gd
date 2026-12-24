extends TestCase
## Getting off the motorbike in a free ride, and on again.

const BIKES: Array[StringName] = [&"savanna_450", &"mbuzi_300", &"tsavo_1000"]


func _ride(id: StringName, body: String = "man") -> RideSession:
	var ride := RideSession.new()
	ride.start_build = BikeBuild.stock(id)
	if body != "man":
		ride.profile = PlayerProfile.new()
		ride.profile.rider = {"body": body}
	tree.root.add_child(ride)
	await physics_steps(90)
	return ride


func _done(ride: RideSession) -> void:
	ride.free()
	await physics_steps(2)


## Runs until the player is off or on. Returns the fastest any bone moved against the ground, m/s, where, the
## seconds it took and the lowest a foot came, m over the ground.
func _watch(ride: RideSession) -> Array:
	var was: Dictionary = {}
	var fastest: float = 0.0
	var where: String = ""
	var lowest: float = INF
	var steps: int = 0
	while ride.off.boarding != null and steps < 1000:
		var climber: BikeBoarding = ride.off.boarding
		await physics_steps(2)
		steps += 2
		if ride.off.boarding == null:
			break
		ride._process(1.0 / 60.0)
		climber._process(1.0 / 60.0)
		for bone: String in ["Head", "Hips", "LeftHand", "RightHand", "LeftFoot", "RightFoot"]:
			var at: Vector3 = climber.person.global_transform * climber.person.joint(bone)
			if was.has(bone) and (at - was[bone]).length() * 60.0 > fastest:
				fastest = (at - was[bone]).length() * 60.0
				where = "%s at %.2f" % [bone, climber.time]
			was[bone] = at
			if bone.ends_with("Foot"):
				lowest = minf(lowest, at.y - ride.map.height_at(at))
	return [fastest, where, steps / 120.0, lowest]


func test_off_and_on_again() -> void:
	for id: StringName in BIKES:
		var ride: RideSession = await _ride(id, "woman" if id == BIKES[2] else "man")
		var stood: Vector3 = ride.bike.global_position
		check(ride.off.step_off(), "%s: gets off" % id)
		ride.off.foot.sampling = false
		check(not ride._rider.visible and not ride.off.foot.walker.visible and ride.off._climber.person.visible, "one figure, not three")
		var seen: Array = await _watch(ride)
		print("     %s: off in %.1f s, fastest %.1f m/s (%s), feet down to %.2f m" % [id, seen[2], seen[0], seen[1], seen[3]])
		check_between(seen[2], 1.8, 3.4, "takes as long as it takes people")
		check(seen[0] < 6.0, "nothing jumps: %.1f m/s (%s)" % [seen[0], seen[1]])
		check(seen[3] > 0.02, "no foot in the ground: %.2f m" % seen[3])
		check(ride.off.foot.walker.visible and not ride.off._climber.person.visible, "then somebody on foot")
		ride._process(1.0 / 60.0)
		check_near(ride.bike.lean_angle(), -BikeBoarding.LEANS, 0.02, "the bike leans on its stand")
		check(ride.off._stand.out == 1.0, "which is out")
		# Away, and on again from the other side.
		ride.off.foot.walker.place(ride.off._ground * Vector3(1.4, 0.05, 0.6), Vector3.FORWARD)
		await physics_steps(20)
		check(stood.distance_to(ride.bike.global_position) < 0.25, "the bike stays where it was left")
		ride.off.foot.input.act = true
		await physics_steps(1)
		ride.off.foot.input.act = false
		var walked: int = 0
		while ride.off.boarding == null and ride.off.active and walked < 1000:
			await physics_steps(1)
			walked += 1
		check(ride.off.boarding != null, "%s: walks round to it by themself (%.1f s)" % [id, walked / 120.0])
		seen = await _watch(ride)
		print("     %s: round it in %.1f s, on after %.1f s, fastest %.1f m/s (%s)" % [id, walked / 120.0, seen[2], seen[0], seen[1]])
		check(seen[0] < 6.0, "nothing jumps: %.1f m/s (%s)" % [seen[0], seen[1]])
		check(not ride.off.active and ride._rider.visible and not ride.bike.freeze, "sits and rides")
		await physics_steps(120)
		check(not ride.bike.is_crashed and absf(ride.bike.lean_angle()) < 0.05, "and the bike stands")
		check(ride.bike.global_position.distance_to(stood) < 0.4, "where it was")
		await _done(ride)


func test_hands_hold_the_bars() -> void:
	var ride: RideSession = await _ride(&"savanna_450")
	ride.off.step_off()
	var climber: BikeBoarding = ride.off.boarding
	climber.standing = null
	for t: float in [0.95, 1.2, 1.6, 2.2]:
		climber.time = t
		ride.off.place_bike()
		ride._rider.call(&"update_pose", 0.016)
		climber._process(0.016)
		for side: int in 2:
			var bar: Vector3 = ride._visual.global_transform * ride._visual.grip_transform(side == 1).origin
			var far: float = (climber.person.global_transform * climber.person.joint(["LeftHand", "RightHand"][side])).distance_to(bar)
			check(far < 0.16, "%s hand at the bar at %.2f s: %.2f m" % [["left", "right"][side], t, far])
	await _done(ride)


func test_only_when_it_stands_and_nobody_races() -> void:
	var ride: RideSession = await _ride(&"savanna_450")
	ride.bike.linear_velocity = -ride.bike.global_basis.z * 6.0
	check(not ride.off.step_off(), "not from a moving bike")
	ride._place(ride.map.spawn_transform())
	await physics_steps(60)
	var asks := RiderInput.new()
	asks.block = true
	check(ride.off.asked(asks) and not ride.off.asked(asks), "one press asks once")
	check(ride.off.step_off(), "but when it stands")
	ride.spawn_bike(BikeBuild.stock(&"mbuzi_300"))
	check(not ride.off.active and ride._rider.visible, "another bike comes with its rider on it")
	await physics_steps(30)
	check(ride.off.step_off(), "and that one too can be left")
	ride.off.back_on()
	check(not ride.off.active and not ride.bike.freeze, "at once, if need be")
	await _done(ride)
