extends TestCase
## A crowd that began together is posed evenly over the frames, and nobody is left out.


func test_even_and_nobody_forgotten() -> void:
	const CROWD: int = 24
	const WAIT: float = 0.03
	const FRAME: float = 0.016
	var late: PackedFloat32Array = []
	late.resize(CROWD)
	var worst: float = 0.0
	var most: int = 0
	for frame: int in 60:
		await tree.process_frame
		var posed: int = 0
		for n: int in CROWD:
			late[n] += FRAME
			if late[n] >= WAIT and Person.takes_turn(late[n], WAIT, FRAME):
				if frame > 10:
					worst = maxf(worst, late[n])
				check(late[n] < 0.1, "nobody is left out at the beginning: %.3f s" % late[n])
				late[n] = 0.0
				posed += 1
		if frame > 10: # by then they are spread out
			most = maxi(most, posed)
	check(most <= Person.TURNS, "never more than their share in one frame: %d of %d" % [most, CROWD])
	check(worst < WAIT * 2.0, "nobody waits long: %.3f s" % worst)
