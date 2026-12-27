extends TestCase
## Herds that go over a road, and drivers who let them.


class Flat extends Node3D:
	func height_at(_at: Vector3) -> float:
		return 0.0

	func normal_at(_at: Vector3) -> Vector3:
		return Vector3.UP


var _ground: Flat


func _group(kind: String, count: int) -> WildGroup:
	_ground = Flat.new()
	tree.root.add_child(_ground)
	var group := WildGroup.new()
	group.standalone = false
	group.setup(RideMap.new(MapCatalog.TEST_PARK, _ground), {"kind": kind, "at": [26.0, 40.0], "crosses": [-26.0, 40.0], "count": count, "roam": 14}, 5)
	tree.root.add_child(group)
	group.build_all()
	return group


func test_elephants_cross_when_somebody_comes_and_only_then() -> void:
	var group: WildGroup = _group("elephant", 7)
	check(group.minds.any(func(m: WildGroup.Mind) -> bool: return m.animal.kind == "elephant_calf"), "a calf among them")
	var far: Array = [{"at": Vector3(0.0, 0.0, 400.0), "speed": 15.0, "on_foot": false}]
	for n: int in 200:
		group.step(0.1, far, Vector3.ZERO)
	check(not group.crossing() and group.in_road().is_empty(), "nobody near: they stay")
	var near: Array = [{"at": Vector3(0.0, 0.0, 160.0), "speed": 15.0, "on_foot": false}]
	var most: int = 0
	var took: float = 0.0
	for n: int in 1500:
		group.step(0.1, near, Vector3.ZERO)
		most = maxi(most, group.in_road().size())
		if group.crossing():
			took += 0.1
		elif took > 0.0:
			break
	check(most >= 2, "%d on the road at once" % most)
	check_between(took, 20.0, 110.0, "seconds until the last is over")
	check(group.in_road().is_empty(), "the road is free again")
	for mind: WildGroup.Mind in group.minds:
		check(mind.animal.spot.x < -5.0, "one was left behind at %.0f" % mind.animal.spot.x)
	group.free()
	_ground.free()


func test_traffic_waits_without_driving_round_or_hooting() -> void:
	for kind: StringName in [&"saloon", &"matatu", &"lorry", &"boda"]:
		var rig := TrafficRig.new(self, [TrafficRig.road("trunk", [[0.0, 0.0], [700.0, 0.0]])])
		var life := ParkLife.new()
		rig.traffic.wildlife = life
		life.in_road = [Vector3(200.0, 0.0, 6.0)]
		var lane: Dictionary = rig.lane_at(60.0, -2.2, Vector3.RIGHT)
		var v: TrafficVehicle = rig.traffic.spawn(kind, lane["lane"], lane["s"], 20.0)
		v.stop_at = -1.0
		var hooted: bool = false
		for step: int in 1800:
			rig.traffic.step(1.0 / 60.0)
			hooted = hooted or v.horn > 0.0
		check(v.speed < 0.1 and v.position.x < 197.0, "%s waits, at %.0f m" % [kind, v.position.x])
		check(v.position.x > 165.0, "%s does not stop far off, at %.0f m" % [kind, v.position.x])
		check(not hooted, "%s does not hoot at them" % kind)
		life.in_road.clear()
		for step: int in 600:
			rig.traffic.step(1.0 / 60.0)
		check(v.position.x > 215.0 or not v in rig.traffic.vehicles, "%s goes on, at %.0f m" % [kind, v.position.x])
		rig.close()
		life.free()


## Seconds for which drivers have to wait: a sight worth stopping for, but not a jam.
func test_the_road_is_free_again_before_long() -> void:
	for herd: Array in [["zebra", 11, 40.0], ["cow", 11, 50.0], ["elephant", 10, 65.0]]:
		var group: WildGroup = _group(herd[0], herd[1])
		var near: Array = [{"at": Vector3(0.0, 0.0, 160.0), "speed": 15.0, "on_foot": false}]
		var began: bool = false
		var shut: float = 0.0
		for n: int in 1800:
			group.step(0.1, near, Vector3.ZERO)
			shut += 0.0 if group.in_road().is_empty() else 0.1
			began = began or group.crossing()
			if began and not group.crossing():
				break
		print("HERD %s: %.0f s" % [herd[0], shut])
		check_between(shut, 8.0, herd[2], "%s: seconds for which the road is shut" % herd[0])
		group.free()
		_ground.free()
