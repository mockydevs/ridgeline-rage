extends TestCase
## How the cars feel to drive, on the flat test slab and on bumps built here.

const G: float = 9.81


## A strip across the road, `high` m high and 0.6 m long, at z.
func _bump(high: float, z: float) -> StaticBody3D:
	var bump := StaticBody3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(20.0, high, 0.6)
	var collider := CollisionShape3D.new()
	collider.shape = box
	bump.add_child(collider)
	bump.position = Vector3(0.0, high * 0.5, z)
	tree.root.add_child(bump)
	return bump


## A bump that both wheels of an axle meet together lifts them together: no roll, no doubled jolt.
func test_every_wheel_sees_a_bump_at_the_same_step() -> void:
	for id: StringName in CarSpec.IDS:
		var rig := CarRig.new(tree, id)
		var bump: StaticBody3D = _bump(0.12, -30.0)
		await rig.launch(50.0 / 3.6)
		var last: float = rig.car.linear_velocity.y
		var jolt: float = 0.0
		var apart: float = 0.0
		var roll: float = 0.0
		for i: int in 3 * CarRig.HZ:
			rig.hold(50.0 / 3.6)
			await tree.physics_frame
			jolt = maxf(jolt, absf(rig.car.linear_velocity.y - last) * CarRig.HZ / G)
			last = rig.car.linear_velocity.y
			apart = maxf(apart, absf(rig.car.wheels[Car.FL].compression - rig.car.wheels[Car.FR].compression))
			roll = maxf(roll, absf(rig.roll()))
			apart = maxf(apart, absf(rig.car.wheels[Car.RL].compression - rig.car.wheels[Car.RR].compression))
		print("     %s over 12 cm at 50: %.2f g, sides apart %.0f mm, rolls %.2f deg" % [id, jolt, apart * 1000.0, roll])
		check(jolt < 1.7, "%s took %.2f g" % [id, jolt])
		check(roll < 0.3, "%s rolled %.2f deg over a bump square to it" % [id, roll])
		check(apart < 0.005, "%s: left and right %.0f mm apart" % [id, apart * 1000.0])
		bump.free()
		rig.close()


func _pitch(car: Car) -> float:
	return rad_to_deg(asin(clampf(-car.global_basis.z.y, -1.0, 1.0)))


## The body shows what the driver does: it leans out of a bend, dips under the brakes and sits back when
## pulling away, catches itself after one swing, and takes a kerb-high bump without hitting the stops.
func test_the_body_leans_dips_and_is_softly_caught() -> void:
	# roll at half a g, then the least dive and squat, all in degrees
	for row: Array in [[&"saloon", 3.0, 3.9, 1.9, 0.75], [&"pickup", 4.3, 5.4, 2.1, 1.2]]:
		var id: StringName = row[0]
		var rig := CarRig.new(tree, id)
		await rig.launch(18.0)
		var steer: float = 0.0
		var lean: float = 0.0
		for i: int in 8 * CarRig.HZ:
			rig.hold(18.0)
			var pull: float = -rig.car.forward_speed() * rig.car.angular_velocity.y / G
			steer = clampf(steer + (0.5 - pull) * 0.6 / CarRig.HZ, 0.0, 1.0)
			rig.input.steer = steer
			await tree.physics_frame
			lean += (rig.roll() - lean) / CarRig.HZ * 2.0
		rig.close()
		check_between(-lean, row[1], row[2], "%s roll at half a g" % id)

		rig = CarRig.new(tree, id)
		await rig.launch(25.0)
		var level: float = _pitch(rig.car)
		rig.input.brake = 1.0
		var dive: float = 0.0
		for i: int in 2 * CarRig.HZ:
			await tree.physics_frame
			dive = maxf(dive, level - _pitch(rig.car))
		rig.close()
		check(dive > row[3], "%s dips %.1f deg" % [id, dive])

		rig = CarRig.new(tree, id)
		await rig.seconds(1.5)
		level = _pitch(rig.car)
		rig.input.throttle = 1.0
		var squat: float = 0.0
		for i: int in 2 * CarRig.HZ:
			await tree.physics_frame
			squat = maxf(squat, _pitch(rig.car) - level)
		rig.close()
		check(squat > row[4], "%s squats %.2f deg" % [id, squat])

		# Let fall a few centimetres: it dips, comes back past its height once, and is still.
		rig = CarRig.new(tree, id)
		await rig.seconds(2.0)
		var rest: float = rig.car.global_position.y
		rig.car.global_position.y = rest + 0.08
		var lowest: float = 0.0
		var back: float = 0.0
		var again: float = 0.0
		for i: int in 3 * CarRig.HZ:
			await tree.physics_frame
			var y: float = rig.car.global_position.y - rest
			lowest = minf(lowest, y)
			if lowest < -0.01:
				back = maxf(back, y)
			if back > 0.003 and y < 0.0:
				again = minf(again, y)
		rig.close()
		check_between(back, 0.002, 0.015, "%s comes back up past rest, m" % id)
		check(again > -0.004, "%s swings on: %.0f mm" % [id, again * 1000.0])

		rig = CarRig.new(tree, id)
		var bump: StaticBody3D = _bump(0.12, -30.0)
		await rig.launch(50.0 / 3.6)
		var deep: float = -INF
		for i: int in 3 * CarRig.HZ:
			rig.hold(50.0 / 3.6)
			await tree.physics_frame
			for wheel: WheelProbe in rig.car.wheels:
				deep = maxf(deep, wheel.compression - wheel.travel)
		rig.close()
		bump.free()
		check(deep < 0.0, "%s bottoms by %.0f mm on a 12 cm bump" % [id, deep * 1000.0])
		print("     %s: roll %.1f, dive %.1f, squat %.1f deg, back %.0f mm, travel to spare %.0f mm"
				% [id, -lean, dive, squat, back * 1000.0, -deep * 1000.0])


## Degrees between where the car points and where it goes, positive when it moves to the right of its nose.
func _slip(car: Car) -> float:
	var going: Vector3 = car.linear_velocity
	return rad_to_deg(atan2(going.dot(car.global_basis.x), maxf(-going.dot(car.global_basis.z), 0.5)))


## Steers where the car is going, as a driver does who catches a slide.
func _catch(car: Car) -> float:
	return clampf(deg_to_rad(_slip(car)) / maxf(car.steer_limit(car.forward_speed()), 0.05), -1.0, 1.0)


## A tyre that has let go holds clearly less than one that grips, so the driver feels it go; a normal
## bend with the pedals trodden at will stays far from that.
func test_a_slide_holds_less_than_a_grip_and_a_bend_does_not_start_one() -> void:
	for id: StringName in CarSpec.IDS:
		# Thrown sideways: what the tyres still pull once they are sliding, in g.
		var rig := CarRig.new(tree, id)
		await rig.seconds(1.0)
		rig.car.linear_velocity = rig.car.global_basis.x * 9.0
		await rig.seconds(0.15)
		var from: float = rig.car.linear_velocity.x
		await rig.seconds(0.3)
		var held: float = (from - rig.car.linear_velocity.x) / 0.3 / G
		rig.close()
		check_between(held, 0.6, 0.76, "%s slides at, g" % id)

		var most: float = 0.0
		for kmh: float in [50.0, 70.0]:
			rig = CarRig.new(tree, id)
			await rig.launch(kmh / 3.6)
			for i: int in 5 * CarRig.HZ:
				rig.input.steer = minf(i / 24.0, 1.0)
				rig.input.throttle = 0.4 if i < 200 else (0.0 if i < 400 else 1.0)
				await tree.physics_frame
				most = maxf(most, absf(_slip(rig.car)))
			rig.close()
		check(most < 6.0, "%s slid %.1f deg in a plain bend" % [id, most])
		print("     %s: sliding %.2f g, plain bend %.1f deg of slip" % [id, held, most])


## A quick step of the wheel at highway speed: the car turns, settles and stays settled.
func test_a_quick_step_of_steering_at_speed_settles_without_swinging_back() -> void:
	for id: StringName in CarSpec.IDS:
		for row: Array in [[80.0, 0.5], [120.0, 0.5], [120.0, 1.0]]:
			var rig := CarRig.new(tree, id)
			var speed: float = row[0] / 3.6
			await rig.launch(speed)
			var turns: PackedFloat32Array = []
			for i: int in 3 * CarRig.HZ:
				rig.hold(speed)
				rig.input.steer = row[1]
				await tree.physics_frame
				turns.append(-rig.car.angular_velocity.y)
			rig.close()
			var settled: float = 0.0
			for i: int in range(2 * CarRig.HZ, 3 * CarRig.HZ):
				settled += turns[i] / CarRig.HZ
			var peak: float = 0.0
			var at: int = 0
			for i: int in turns.size():
				if turns[i] > peak:
					peak = turns[i]
					at = i
			var lowest: float = peak
			for i: int in range(at, turns.size()):
				lowest = minf(lowest, turns[i])
			var over: float = peak / settled - 1.0
			var under: float = 1.0 - lowest / settled
			print("     %s step %.1f at %.0f: over %.0f%%, back under by %.0f%%" % [id, row[1], row[0], over * 100.0, under * 100.0])
			check(over < 0.25, "%s at %.0f overshot %.0f%%" % [id, row[0], over * 100.0])
			check(under < 0.12, "%s at %.0f swung back %.0f%% under" % [id, row[0], under * 100.0])


## Full brakes: the wheels stay at their best without hammering, none of them locks as the car comes to
## walking pace, and it stops as short as before.
func test_the_anti_lock_brake_is_smooth_down_to_walking_pace() -> void:
	for id: StringName in CarSpec.IDS:
		var rig := CarRig.new(tree, id)
		await rig.launch(100.0 / 3.6 + 0.3)
		while rig.car.forward_speed() > 100.0 / 3.6:
			await tree.physics_frame
		var from: Vector3 = rig.car.global_position
		rig.input.brake = 1.0
		var turns: int = 0
		var way: float = 0.0
		var last: float = rig.car.wheels[Car.FL].kappa
		var worst_slow: float = 0.0
		var steps: int = 0
		while rig.car.forward_speed() > 0.3 and steps < 8 * CarRig.HZ:
			await tree.physics_frame
			steps += 1
			var speed: float = rig.car.forward_speed()
			var slip: float = rig.car.wheels[Car.FL].kappa
			if speed > 2.5 and absf(slip - last) > 0.004:
				turns += int((slip - last) * way < 0.0)
				way = slip - last
			last = slip
			# Share of the road's speed a rear tyre still turns at.
			if speed > 1.2 and speed < 3.0:
				for i: int in [Car.RL, Car.RR]:
					var rolling: float = rig.car.wheels[i].spin * rig.car.spec.wheel_radius / speed
					worst_slow = maxf(worst_slow, 1.0 - rolling)
		var distance: float = from.distance_to(rig.car.global_position)
		rig.close()
		print("     %s: %.1f m, slip turned round %d times, a rear wheel %.0f%% slow at walking pace"
				% [id, distance, turns, worst_slow * 100.0])
		check_between(distance, 40.0, 44.0, "%s stops in" % id)
		check(turns < 8, "%s: the brakes hammered %d times" % [id, turns])
		check(worst_slow < 0.3, "%s: a rear wheel locked, %.0f%% slow" % [id, worst_slow * 100.0])


## A held key brings the car round at once at 80 km/h; a tap is a small correction and no more.
func test_keys_turn_promptly_and_taps_stay_small() -> void:
	var input := DriveInput.new()
	tree.root.add_child(input)
	for id: StringName in CarSpec.IDS:
		var turned: Array[float] = []
		var t90: float = -1.0
		for held: float in [3.0, 0.08, 0.15]:
			var rig := CarRig.new(tree, id)
			var speed: float = 80.0 / 3.6
			await rig.launch(speed)
			var heading: float = rig.car.global_rotation.y
			var turns: PackedFloat32Array = []
			Input.action_press(&"drive_right")
			for i: int in 3 * CarRig.HZ:
				if i == roundi(held * CarRig.HZ):
					Input.action_release(&"drive_right")
				rig.hold(speed)
				rig.input.steer = input.sample_car(1.0 / CarRig.HZ, rig.car.forward_speed()).steer
				await tree.physics_frame
				turns.append(-rig.car.angular_velocity.y)
			Input.action_release(&"drive_right")
			if held > 1.0:
				var settled: float = 0.0
				for i: int in range(2 * CarRig.HZ, 3 * CarRig.HZ):
					settled += turns[i] / CarRig.HZ
				for i: int in turns.size():
					if turns[i] >= 0.9 * settled:
						t90 = float(i + 1) / CarRig.HZ
						break
				# Let the wheel come back before the next run.
				for i: int in CarRig.HZ:
					input.sample_car(1.0 / CarRig.HZ, speed)
			else:
				turned.append(rad_to_deg(absf(wrapf(rig.car.global_rotation.y - heading, -PI, PI))))
				for i: int in CarRig.HZ:
					input.sample_car(1.0 / CarRig.HZ, speed)
			rig.close()
		print("     %s at 80: 90%% of the turn in %.2f s, taps of 0.08 and 0.15 s turn %.2f and %.2f deg"
				% [id, t90, turned[0], turned[1]])
		check_between(t90, 0.0, 0.251, "%s time to 90%% of the turn" % id)
		check(turned[0] < 0.7 and turned[1] < 3.0, "%s: taps turn %.1f and %.1f deg" % [id, turned[0], turned[1]])
	input.free()


## A handbrake turn at 60 km/h brings either car round by about a right angle with both rear wheels held,
## and it rolls on; a tail that was flicked out is gathered up again by steering into the slide.
func test_the_handbrake_turns_the_car_and_the_slide_can_be_caught() -> void:
	for id: StringName in CarSpec.IDS:
		var rig := CarRig.new(tree, id)
		await rig.launch(60.0 / 3.6)
		var last: float = rig.car.global_rotation.y
		var turned: float = 0.0
		var rolling: float = 0.0
		for i: int in 180:
			rig.input.steer = 1.0
			rig.input.handbrake = i < 84
			await tree.physics_frame
			turned += wrapf(rig.car.global_rotation.y - last, -PI, PI)
			last = rig.car.global_rotation.y
			if i == 60:
				rolling = maxf(absf(rig.car.wheels[Car.RL].spin), absf(rig.car.wheels[Car.RR].spin)) * rig.car.spec.wheel_radius
		var speed: float = rig.car.linear_velocity.length() * 3.6
		rig.close()
		turned = rad_to_deg(absf(turned))

		rig = CarRig.new(tree, id)
		await rig.launch(60.0 / 3.6)
		var most: float = 0.0
		for i: int in 6 * CarRig.HZ:
			rig.input.throttle = 0.25
			rig.input.handbrake = i >= 120 and i < 180
			rig.input.steer = 0.6 if i < 180 else _catch(rig.car)
			await tree.physics_frame
			most = maxf(most, absf(_slip(rig.car)))
		var left: float = absf(_slip(rig.car))
		var onward: float = rig.car.forward_speed() * 3.6
		rig.close()
		print("     %s: turned %.0f deg, left at %.0f km/h; flicked out to %.0f deg and caught, on at %.0f km/h"
				% [id, turned, speed, most, onward])
		check_between(turned, 90.0, 130.0, "%s handbrake turn" % id)
		check(speed > 20.0, "%s all but stopped, %.0f km/h" % [id, speed])
		check(rolling < 2.0, "%s: a rear wheel rolled on at %.1f m/s" % [id, rolling])
		check(most > 15.0, "%s: the tail hardly moved, %.0f deg" % [id, most])
		check(left < 3.0 and onward > 30.0, "%s was not caught: %.0f deg at %.0f km/h" % [id, left, onward])


## Runs a camera behind the rig's car for `seconds`, returns the furthest it moved the picture, m.
func _film(rig: CarRig, camera: ChaseCamera, focus: Node3D, seconds: float, inside: bool = false) -> float:
	var most: float = 0.0
	for i: int in roundi(seconds * CarRig.HZ):
		if rig.input.throttle < 0.99 and rig.input.brake < 0.99:
			rig.hold(rig.car.forward_speed())
		await tree.physics_frame
		most = maxf(most, camera.feel_car(rig.car, 1.0 / CarRig.HZ, inside).length())
		focus.global_position = rig.car.global_position
		if not inside:
			camera.advance(1.0 / CarRig.HZ)
	return most


## The camera hangs back and closes up with the car's gathering and shedding of speed, trembles on rough
## ground and over kerbs but not on a smooth road in town, and can be switched off.
func test_the_camera_feels_the_road_and_the_pedals_gently() -> void:
	var rig := CarRig.new(tree, &"saloon")
	var focus := Node3D.new()
	focus.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	tree.root.add_child(focus)
	var camera := ChaseCamera.new()
	tree.root.add_child(camera)
	camera.set_process(false)
	camera.target = focus
	var behind := func() -> float: return camera.global_position.z - focus.global_position.z
	await rig.launch(14.0)
	focus.global_position = rig.car.global_position
	camera.snap()
	var town: float = await _film(rig, camera, focus, 2.0)
	var steady: float = behind.call()
	rig.input.throttle = 1.0
	await _film(rig, camera, focus, 1.2)
	var gaining: float = behind.call() - steady
	rig.input.throttle = 0.0
	rig.input.brake = 1.0
	await _film(rig, camera, focus, 1.0)
	var braking: float = behind.call() - steady
	rig.input.brake = 0.0

	var bump: StaticBody3D = _bump(0.1, rig.car.global_position.z - 30.0)
	await rig.launch(14.0)
	var kerb: float = await _film(rig, camera, focus, 3.0)
	bump.free()
	rig.surface = Surfaces.get_surface(&"gravel")
	await rig.launch(20.0)
	var gravel: float = await _film(rig, camera, focus, 1.0)
	await _film(rig, camera, focus, 2.0, true)
	var seat: float = camera.fov - CarCabin.FOV
	camera.motion = 0.0
	var off: float = await _film(rig, camera, focus, 0.5)
	print("     camera: %.2f m back gaining speed, %.2f m braking; town road %.1f mm, gravel %.1f mm, kerb %.1f mm; seat %.1f deg"
			% [gaining, braking, town * 1000.0, gravel * 1000.0, kerb * 1000.0, seat])
	check_between(gaining, 0.08, 0.45, "further back while pulling away, m")
	check_between(braking, -0.55, -0.15, "closer under the brakes, m")
	check(town < 0.0002, "a smooth road at 50 shakes by %.1f mm" % (town * 1000.0))
	check_between(gravel, 0.004, 0.02, "gravel, m")
	check_between(kerb, 0.02, 0.07, "a kerb, m")
	check_between(seat, 1.0, 4.0, "the view from the seat opens, degrees")
	check(off == 0.0, "switched off it still moves")
	camera.free()
	focus.free()
	rig.close()
