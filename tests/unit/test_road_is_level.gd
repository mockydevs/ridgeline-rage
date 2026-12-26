extends TestCase
## Tarmac drawn flat must be flat under the wheels: no hidden dips or steps where trails cross it.

const REACH: float = 3.0 ## m before and after between which the road should lie on a line
const SIDE: float = 0.75 ## m: where the wheels roll
## Kind of road -> [most a wheel's track may stray from that line, share of it that may stray over 4 cm].
const MOST: Dictionary = {&"trunk": [0.045, 0.0], &"tertiary": [0.17, 0.002]}


func test_mai_mahiu_has_no_unseen_bumps_in_its_tarmac() -> void:
	var map := MaiMahiu.new()
	tree.root.add_child(map)
	var traffic: Traffic = Traffic.for_map(RideMap.new(&"mai_mahiu", map), 0.0)
	for kind: StringName in MOST:
		var worst: float = 0.0
		var where := Vector3.ZERO
		var over: int = 0
		var looks: int = 0
		for lane: RoadNet.Lane in traffic.net.lanes:
			if lane.node >= 0 or lane.kind != kind:
				continue
			for side: float in [-SIDE, SIDE]:
				var heights: PackedFloat32Array = []
				var places: PackedVector3Array = []
				for i: int in int(lane.length / 0.5):
					var s: float = i * 0.5
					var k: int = mini(int(s / lane.step), lane.points.size() - 2)
					var ahead: Vector3 = lane.heading(s)
					var at: Vector3 = lane.points[k].lerp(lane.points[k + 1], s / lane.step - k) \
							+ Vector3(-ahead.z, 0.0, ahead.x) * side
					places.append(at)
					heights.append(map.height_at(at))
				var n: int = int(REACH / 0.5)
				for i: int in range(n, heights.size() - n):
					var off: float = absf(heights[i] - (heights[i - n] + heights[i + n]) * 0.5)
					looks += 1
					over += int(off > 0.04)
					if off > worst:
						worst = off
						where = places[i]
		check(looks > 10000, "%s: only %d looks" % [kind, looks])
		check(worst <= MOST[kind][0], "%s: %.3f m off its line at %s" % [kind, worst, where])
		check(over <= looks * float(MOST[kind][1]), "%s: %d of %d looks over 4 cm" % [kind, over, looks])
	traffic.free()
	map.free()
