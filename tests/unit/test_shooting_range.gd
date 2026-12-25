extends TestCase
## The shooting range: weapons are handed out at the table, plates fall when hit, and all is given back.


func _on_foot() -> RideSession:
	var session := RideSession.new()
	tree.root.add_child(session)
	for i: int in 5:
		await tree.physics_frame
	session.teleport_zone(session.map.zones().find(&"range"))
	for i: int in 60:
		await tree.physics_frame
	check(session.off.step_off(), "cannot get off at the range")
	session.off.foot.sampling = false
	session.off._finish()
	session.off.foot.walker.place(Vector3(ShootingRange.AT.x - 0.4, session.off.foot.walker.global_position.y, ShootingRange.AT.z), ShootingRange.WAY)
	for i: int in 10:
		await tree.physics_frame
	return session


func test_plates_fall_and_weapons_are_given_back() -> void:
	var session: RideSession = await _on_foot()
	var place: ShootingRange = session.shooting
	check(place != null and place.armed(), "nobody hands out weapons")
	if place == null or not place.armed():
		return
	check(place.controller.loadout.weapons.size() >= 16, "weapons missing: %d" % place.controller.loadout.weapons.size())
	place.controller.select_weapon(&"service_rifle")
	place.hands.take(place.controller.active_def())
	place.hands.raised = true
	for i: int in 90:
		await tree.physics_frame
	var foot: FootMode = session.off.foot
	var plate: ShootingRange.Plate = place.plates[2]
	for i: int in 40:
		var to: Vector3 = plate.global_position + Vector3.UP * 1.0 - session._camera.global_position
		foot._yaw = atan2(-to.x, -to.z)
		foot._pitch = asin(to.normalized().y)
		await tree.physics_frame
		await tree.process_frame
	var shots: int = 0
	for i: int in 240:
		if place.score > 0:
			break
		if place.shoot(i % 12 == 0).get("ok", false):
			shots += 1
		await tree.physics_frame
	print("  %d shots, %d points" % [shots, place.score])
	check(shots > 0, "the rifle does not fire")
	check(place.score == 25, "the 25 m plate was not hit: %d" % place.score)
	# The hands are where the weapon is.
	var hands: WeaponHands = place.hands
	var grip: Vector3 = hands.model.global_position
	var palm: Vector3 = hands.person.global_transform * hands.at("RightHand")
	check(grip.distance_to(palm) < 0.16, "the right hand is %.2f m off the grip" % grip.distance_to(palm))
	foot.walker.place(Vector3(ShootingRange.AT.x - 20.0, foot.walker.global_position.y, ShootingRange.AT.z), Vector3.LEFT)
	for i: int in 5:
		await tree.physics_frame
	check(not place.armed(), "walked off with the weapons")
	session.queue_free()
	await tree.physics_frame
	await tree.physics_frame


func test_every_weapon_has_a_shape_as_long_as_it_is() -> void:
	for def: WeaponDef in WeaponCatalog.all():
		if def.id == &"fists":
			continue
		var model := WeaponModel.new(def)
		var size: Vector3 = model.mesh.get_aabb().size
		check(model.mesh.get_surface_count() > 0, "%s has no shape" % def.id)
		if WeaponModel.is_long(def) or def.category == WeaponDef.Category.SIDEARM:
			check(absf(size.z - def.length_m) < 0.12, "%s is %.2f m long, not %.2f" % [def.id, size.z, def.length_m])
		model.free()
