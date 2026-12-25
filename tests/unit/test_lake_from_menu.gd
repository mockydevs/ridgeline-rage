extends TestCase
## The lake is one place of a bigger game: it is entered from a menu and left again, and leaves nothing behind.


func test_in_and_out_again() -> void:
	var left: PackedInt32Array = []
	var asked: Array[int] = [0]
	for n: int in 3:
		var lake := (load("res://scenes/lake.tscn") as PackedScene).instantiate() as LakeSession
		lake.sampling = false
		lake.place = [&"kisumu", &"homa_bay", &"mbita"][n]
		lake.menu_requested.connect(func() -> void: asked[0] += 1)
		tree.root.add_child(lake)
		for frame: int in 20:
			await tree.process_frame
		check(lake.mode == LakeSession.Mode.WALK, "on foot on the pier")
		lake.set_paused(true)
		check(tree.paused and lake._pause_menu.menu_button.visible, "the way back to the menu is offered")
		lake._pause_menu.menu_requested.emit()
		check(asked[0] == n + 1, "the game hears it")
		# Left straight out of the pause.
		lake.free()
		check(not tree.paused, "the game goes on")
		tree.paused = false
		for frame: int in 5:
			await tree.process_frame
		left.append(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)))
	check(left[2] <= left[0], "no nodes left behind: %s" % left)
