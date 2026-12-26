extends TestCase


func _caught() -> LakeSession:
	var l := (load("res://scenes/lake.tscn") as PackedScene).instantiate() as LakeSession
	l.sampling = false
	l.place = &"homa_bay"
	tree.root.add_child(l)
	await tree.physics_frame
	var crocodile: Beast
	for beast: Beast in l.life.beasts:
		beast.repel()
		if beast.kind == &"crocodile":
			crocodile = beast
	l.walker.place(crocodile.global_position + Vector3(1.0, Walker.FLOAT, 0.0), Vector3.FORWARD)
	await tree.physics_frame
	l.vitals.heals = 0.0
	crocodile._go(Beast.State.HOLD, 1.0)
	crocodile.bit.emit(crocodile)
	return l


func test_it_shakes_rolls_and_bleeds() -> void:
	var l: LakeSession = await _caught()
	check(l.holder != null and not l.walker.is_physics_processing(), "its jaws move the player")
	var blood: int = 0
	var spun: float = 0.0
	var far: float = 0.0
	var acts: Dictionary = {}
	for n: int in 1500:
		l.vitals.restore()
		await tree.physics_frame
		spun = maxf(spun, l.holder.rolling)
		acts[l.holder._act] = true
		if n > 30:
			far = maxf(far, (l.walker.global_transform * Vector3(0.0, 0.95, 0.0)).distance_to(l.holder.grip().origin))
	for child: Node in l.get_children():
		blood += int(child is Blood)
	check(spun > 0.95, "a death roll")
	check(acts.size() >= 3, "does different things: %d" % acts.size())
	check(far < 0.6, "stays between its teeth: %.2f m" % far)
	check(blood >= 3, "blood on the water: %d" % blood)
	l.free()


func test_pulling_from_side_to_side_frees() -> void:
	var l: LakeSession = await _caught()
	var pulls: int = 0
	while l.holder != null and pulls < 60:
		l.vitals.restore()
		l.wish.move.x = 1.0 if pulls % 2 == 0 else -1.0
		pulls += 1
		for n: int in 12:
			await tree.physics_frame
	check(l.holder == null and pulls >= 12, "free after %d pulls" % pulls)
	check(l.walker.is_physics_processing() and not l.walker.held, "swims by itself again")
	check(l.walker.global_basis.y.y > 0.99, "upright again")
	l.free()


func test_far_beasts_rest_cheaply_and_wake_at_once() -> void:
	var water := Node3D.new()
	tree.root.add_child(water)
	var camera := Camera3D.new()
	water.add_child(camera)
	camera.make_current()
	var beast := Beast.new()
	water.add_child(beast)
	beast.setup(&"hippo", Vector3(200.0, 0.0, 0.0), 30.0, 5)
	beast.set_physics_process(false)
	var moved: int = 0
	var gone: float = 0.0
	for n: int in 2400:
		var was: Vector3 = beast.position
		beast._physics_process(1.0 / 120.0)
		moved += int(beast.position != was)
		gone += beast.position.distance_to(was)
	check(gone > 1.0 and gone < 11.0 and moved < 300, "swims %.1f m in 20 s, in %d of 2400 ticks" % [gone, moved])
	var swimmer := Node3D.new()
	water.add_child(swimmer)
	swimmer.global_position = beast.global_position + Vector3(15.0, 0.0, 0.0)
	beast.swimmer = swimmer
	for n: int in 12:
		beast._physics_process(1.0 / 120.0)
	check(beast.state == Beast.State.WARN and beast._pause() == 1, "notices a swimmer within a tenth of a second")
	water.free()
