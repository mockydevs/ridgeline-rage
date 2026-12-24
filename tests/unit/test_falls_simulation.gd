extends TestCase
## The help against falling is for the assisted levels only. SIMULATION rides the same scripted
## path as it did before that help existed; the numbers were recorded from that older code.

const SAMPLE: int = 90 ## steps between recorded points
## x, y, z, lean (rad), speed (m/s).
const RECORDED: Array = [
	[-20.107042, -0.096888, 170.380463, 0.139294, 13.637233],
	[-19.677822, -0.097437, 159.677307, 0.258877, 15.042392],
	[-17.724699, -0.097418, 147.985275, 0.253712, 16.446484],
	[-14.296594, -0.094242, 136.826706, -0.248037, 14.974880],
	[-11.104486, -0.105114, 125.499168, -0.322058, 16.020649],
	[-9.669087, 0.036616, 113.303566, 0.015694, 16.380775],
	[-8.465657, -0.096731, 100.414604, 0.003253, 17.983288],
	[-7.280138, -0.100668, 86.532082, -0.000209, 19.135635],
]
## Loose enough for another processor's rounding, far tighter than any change of behaviour.
const TOLERANCE: float = 0.002


func test_scripted_ride_is_unchanged() -> void:
	var rig := RideHarness.new(self, Bike.Assist.SIMULATION)
	rig.pave(&"grass")
	await rig.place(-20.0, 180.0)
	rig.launch(12.0)
	var points: Array = []
	for i: int in 720:
		rig.input.throttle = 0.4
		rig.input.steer = 0.0
		rig.input.front_brake = 0.0
		rig.input.rear_brake = 0.0
		if i >= 60 and i < 270:
			rig.input.steer = 0.5
		elif i >= 270 and i < 330:
			rig.input.throttle = 0.0
			rig.input.rear_brake = 0.2
			rig.input.front_brake = 0.1
			rig.input.steer = -0.4
		elif i >= 330 and i < 480:
			rig.input.steer = -0.35
			rig.input.throttle = 0.35
		if i == 500:
			# A small hop with some roll, so the landing is part of the path too.
			var state: BikeState = rig.bike.get_state()
			state.linear_velocity += Vector3.UP * 2.0
			state.angular_velocity += -rig.bike.global_basis.z * 0.4
			rig.bike.apply_state(state)
		await rig.step()
		if (i + 1) % SAMPLE == 0:
			var at: Vector3 = rig.bike.global_position
			points.append([at.x, at.y, at.z, rig.bike.lean_angle(), rig.speed()])
	if RECORDED.is_empty():
		for p: Array in points:
			print("\t[%.6f, %.6f, %.6f, %.6f, %.6f]," % p)
		print("  crashed %s" % rig.bike.is_crashed)
	check(points.size() == RECORDED.size(), "recorded %d points, rode %d" % [RECORDED.size(), points.size()])
	for i: int in mini(points.size(), RECORDED.size()):
		for k: int in 5:
			check_near(points[i][k], RECORDED[i][k], TOLERANCE, "point %d value %d" % [i, k])
	await rig.free_bike()
