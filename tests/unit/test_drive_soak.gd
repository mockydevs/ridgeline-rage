extends TestCase
## A minute's driving along the highway in traffic, by the computer, with whatever that brings.

const SECONDS: float = 60.0


## The lane the drive starts on and what follows it, as points.
func _path(drive: DriveSession) -> PackedVector3Array:
	var net: RoadNet = drive.traffic.net
	var at: Vector3 = drive.car.global_position
	var lane: RoadNet.Lane = null
	var s: float = 0.0
	for found: Dictionary in net.near(at, 3.0):
		var one: RoadNet.Lane = net.lanes[found["lane"]]
		if one.node < 0 and one.heading(found["s"]).dot(-drive.car.global_basis.z) > 0.9:
			lane = one
			s = found["s"]
	var path: PackedVector3Array = lane.points.slice(int(s / lane.step))
	var length: float = lane.length - s
	while length < 1500.0 and not lane.next.is_empty():
		# The straightest way on, past the turnings.
		var best: RoadNet.Lane = net.lanes[lane.next[0]]
		for id: int in lane.next:
			var one: RoadNet.Lane = net.lanes[id]
			if one.kind == &"trunk" and not one.turnback:
				best = one
		lane = best
		path.append_array(lane.points.slice(1))
		length += lane.length
	return path


func test_a_minute_in_traffic_with_a_follower() -> void:
	for id: StringName in CarSpec.IDS:
		var drive := DriveSession.new()
		drive.car_id = id
		tree.root.add_child(drive)
		await physics_steps(2)
		var follower := CarFollower.new(_path(drive), 16.0)
		follower.bend_accel = 3.0
		var from: Vector3 = drive.car.global_position
		var last: Vector3 = from
		var driven: float = 0.0
		var seen: int = 0
		var sunk: float = 0.0
		var steps: int = roundi(SECONDS * 120.0 / CarSpec.IDS.size())
		for i: int in steps:
			var input: CarInput = follower.drive(drive.car)
			# It minds the car ahead, as a driver would.
			var forward: Vector3 = -drive.car.global_basis.z
			for v: TrafficVehicle in drive.traffic.vehicles:
				var to: Vector3 = v.position - drive.car.global_position
				var ahead: float = to.dot(forward) - v.back - 2.5
				if ahead > 0.0 and absf(to.cross(forward).y) < 1.8 and ahead < 8.0 + drive.car.forward_speed() * 2.0 \
						and v.velocity.dot(forward) < drive.car.forward_speed():
					input.throttle = 0.0
					input.brake = 0.5 if drive.car.forward_speed() > 1.0 else 0.0
			drive.car.input = input
			await tree.physics_frame
			driven += drive.car.global_position.distance_to(last)
			last = drive.car.global_position
			seen = maxi(seen, drive.traffic.vehicles.size())
			sunk = maxf(sunk, drive.map.height_at(last) - last.y)
		print("     %s: %.0f m in %.0f s, up to %d vehicles, put back %d times" % [id, driven, steps / 120.0, seen, drive.respawns])
		check(driven > 200.0, "%s got only %.0f m" % [id, driven])
		check(seen >= 5, "only %d vehicles about" % seen)
		check(sunk < 0.3 and drive.respawns == 0, "%s: sank %.2f m, put back %d times" % [id, sunk, drive.respawns])
		drive.free()
		await physics_steps(2)
