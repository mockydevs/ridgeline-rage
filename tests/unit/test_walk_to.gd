extends TestCase


func test_center_goal_walks_straight_without_side_detour() -> void:
	var holder := Node3D.new()
	tree.root.add_child(holder)
	var foot := FootMode.new()
	foot.walker = Walker.new()
	foot.input = FootInput.new()
	holder.add_child(foot.walker)
	foot.walker.global_position = Vector3(0.0, 0.0, 3.0)
	var walk := WalkTo.new(foot, Vector3(0.0, 0.0, 2.0), 0.0, Vector2(2.0, 4.0))
	var state: WalkTo.State = walk.step(0.05, Transform3D.IDENTITY)
	check(state == WalkTo.State.WALKING, "walking toward centered rear goal")
	check(foot.walker.wish.z < -0.5 and absf(foot.walker.wish.x) < 0.01,
			"moves straight toward centered goal: %s" % foot.walker.wish)
	foot.input.free()
	foot.free()
	holder.free()


func test_late_and_stop_states() -> void:
	var holder := Node3D.new()
	tree.root.add_child(holder)
	var foot := FootMode.new()
	foot.walker = Walker.new()
	foot.input = FootInput.new()
	holder.add_child(foot.walker)
	foot.walker.global_position = Vector3(5.0, 0.0, 0.0)
	var walk := WalkTo.new(foot, Vector3(1.5, 0.0, 0.0), 0.0, Vector2(2.0, 4.0))
	check(walk.step(WalkTo.LASTS + 0.1, Transform3D.IDENTITY) == WalkTo.State.LATE, "expires after LASTS")

	foot.input.act = true
	check(walk.step(0.05, Transform3D.IDENTITY) == WalkTo.State.STOPPED, "act cancels walk")
	foot.input.free()
	foot.free()
	holder.free()
