extends TestCase
## Sums shared out between the cores.


class Ground extends Node3D:
	var others: int = 0

	func height_at(at: Vector3) -> float:
		if OS.get_thread_caller_id() != OS.get_main_thread_id():
			others += 1
		return to_local(at).x


func test_results_come_in_order() -> void:
	var work: Array[Callable] = []
	for n: int in 40:
		work.append(func() -> int: return n * n)
	var squares: Array = range(40).map(func(n: int) -> int: return n * n)
	check(Workers.reckoned(work) == squares, "out of order on this core")
	check(Workers.begin(func() -> Array: return Workers.reckoned(work)).result() == squares, "out of order shared out")


func test_a_map_in_the_tree_is_asked_for_heights_on_the_main_thread_only() -> void:
	var ground := Ground.new()
	tree.root.add_child(ground)
	var roads: Array = [{"kind": "trunk", "points": [[-400.0, 0.0], [400.0, 0.0]]}, {"kind": "tertiary", "points": [[0.0, 0.0], [0.0, 300.0]]}]
	var net := RoadNet.new()
	net.build(roads, ground.height_at)
	RoadMarkings.gather(roads, ground.height_at, net, RoadMarkings.judge(roads, ground.height_at))
	check(ground.others == 0, "asked %d times on another core" % ground.others)
	var lane: RoadNet.Lane = net.lanes[0]
	check(absf(lane.point(50.0).y - lane.point(50.0).x) < 0.5, "wrong heights: %s" % lane.point(50.0))
	ground.free()
