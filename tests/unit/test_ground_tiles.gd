extends TestCase
## The ground that comes in pieces: whole in the end, without gaps, and always there under whoever is.

const SIZE := Vector2i(700, 520)


## Rolling ground: the height of post (i, j).
static func _high(i: float, j: float) -> float:
	return 6.0 * sin(i * 0.031) + 4.0 * cos(j * 0.043)


func _ground(lines: Array[Curve3D], across: Vector2i = SIZE) -> GroundTiles:
	var posts: PackedFloat32Array = []
	for j: int in across.y:
		for i: int in across.x:
			posts.append(_high(i, j))
	var ground := GroundTiles.new()
	tree.root.add_child(ground)
	ground.setup(posts, across.x, Vector2(across) * 0.5, lines)
	return ground


## Height of the ground over post (i, j), or NAN where there is none.
func _hit(ground: GroundTiles, i: float, j: float) -> float:
	var at := Vector3(i - SIZE.x * 0.5, 0.0, j - SIZE.y * 0.5)
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 100.0, at + Vector3.DOWN * 100.0, 1)
	var hit: Dictionary = ground.get_world_3d().direct_space_state.intersect_ray(ray)
	return NAN if hit.is_empty() else (hit["position"] as Vector3).y


func test_whole_and_without_gaps() -> void:
	var ground: GroundTiles = _ground([])
	ground.finish()
	check(ground.is_finished(), "nothing is still to come")
	await physics_steps(2)
	var worst: float = 0.0
	var missing: int = 0
	# On and beside the edges of the pieces, exactly on the posts, and a spread of other posts.
	var across: Array[int] = [1, 127, 128, 129, 254, 255, 256, 382, 383, 384, 509, 510, 511, 637, 690]
	for i: int in across:
		for j: int in range(1, SIZE.y - 1, 3):
			var found: float = _hit(ground, i, j)
			if is_nan(found):
				missing += 1
			else:
				worst = maxf(worst, absf(found - _high(i, j)))
	check(missing == 0, "%d rays fell through" % missing)
	check(worst < 0.03, "the ground is where the posts are, worst %.3f m" % worst)
	ground.free()


func test_there_under_whoever_comes() -> void:
	var line := Curve3D.new()
	line.add_point(Vector3(-300, 0, -200))
	line.add_point(Vector3(-280, 0, -200))
	var ground: GroundTiles = _ground([line])
	await physics_steps(2)
	check(not is_nan(_hit(ground, 60, 60)), "there is ground under the line at once")
	check(is_nan(_hit(ground, 600, 450)), "far from it there is none yet")
	# Somebody is put down far away: all about them is there after one step.
	ground.step([Vector3(600 - SIZE.x * 0.5, 0, 450 - SIZE.y * 0.5)])
	await physics_steps(2)
	for off: Vector2i in [Vector2i.ZERO, Vector2i(-55, 0), Vector2i(55, 0), Vector2i(0, -55), Vector2i(0, 55)]:
		check(not is_nan(_hit(ground, 600 + off.x, 450 + off.y)), "ground %s m from them" % off)
	ground.free()


func test_a_piece_a_frame() -> void:
	var ground: GroundTiles = _ground([])
	var before: int = ground.get_child_count()
	# A slow frame makes many physics steps: they must not add up.
	for n: int in 8:
		ground.step([])
	check(ground.get_child_count() == before + 1, "one piece in a frame, not %d" % (ground.get_child_count() - before))
	var frames: int = 0
	while not ground.is_finished() and frames < 200:
		await tree.process_frame
		ground.step([])
		frames += 1
	check(ground.is_finished(), "all of it comes by itself")
	ground.free()


## On a big map what is far from everybody waits until somebody goes there.
func test_only_what_is_near_comes_by_itself() -> void:
	var ground: GroundTiles = _ground([], Vector2i(3000, 400))
	var here := Vector3(-1300, 0, 0)
	for n: int in 200:
		await tree.process_frame
		ground.step([here])
	var near: int = ground.get_child_count()
	check(near > 20 and not ground.is_finished(), "%d pieces, finished %s" % [near, ground.is_finished()])
	for n: int in 5:
		await tree.process_frame
		ground.step([here + Vector3(20, 0, 0)])
	check(ground.get_child_count() == near, "nothing more comes while they stay")
	var after: float = -INF
	for child: Node3D in ground.get_children():
		after = maxf(after, child.position.x)
	check(after < here.x + 1000.0, "a piece at %.0f m came for nobody" % after)
	for n: int in 200:
		await tree.process_frame
		ground.step([Vector3(1300, 0, 0)])
	check(ground.get_child_count() > near + 20, "it comes where they go")
	ground.free()
