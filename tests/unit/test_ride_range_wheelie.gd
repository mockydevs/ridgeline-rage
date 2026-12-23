extends TestCase


func _wheelie(id: StringName) -> void:
	var rig := RideHarness.new(self)
	rig.bike.setup(BikeCatalog.bike(id).spec)
	rig.pave(&"hardpack")
	await rig.place(0.0, 180.0)
	rig.input.weight = -1.0
	await rig.step(60)
	rig.input.throttle = 1.0
	var highest: float = 0.0
	var up: int = 0
	for i: int in 360:
		await rig.step()
		highest = maxf(highest, rad_to_deg(asin(clampf(-rig.bike.global_basis.z.y, -1.0, 1.0))))
		if not rig.bike.front_wheel.contact and rig.bike.rear_wheel.contact:
			up += 1
	print("  %s weight back: peak pitch %.1f, front up %.2f s, crashed %s" %
			[id, highest, up * RideHarness.DT, rig.bike.is_crashed])
	check(highest > 12.0, "%s: no real wheelie, %.1f deg" % [id, highest])
	check(highest < 40.0, "%s: loops out, %.1f deg" % [id, highest])
	check(up > 60, "%s: front barely left the ground" % id)
	check(not rig.bike.is_crashed, "%s crashed" % id)
	await rig.free_bike()


func test_weight_back_wheelies_duma() -> void:
	await _wheelie(&"duma_450")


func test_weight_back_wheelies_savanna() -> void:
	await _wheelie(&"savanna_450")


func test_weight_back_wheelies_marsabit() -> void:
	await _wheelie(&"marsabit_900")
