extends TestCase
## What is placed by hand on a moving body is drawn there: the bike under its rider, the car before its camera.
## Smoothed twice, a bike at 80 km/h was drawn 18 cm behind the hands that hold it.

const CLOSE: float = 0.005


class Rides extends PlayerInput:
	func sample(_dt: float) -> RiderInput:
		var asked := RiderInput.new()
		asked.throttle = 0.8
		return asked


## Waits for a frame without a physics step before it: the drawn places are then still those of the last picture.
func _drawn() -> void:
	var steps: int = -1
	while steps != Engine.get_physics_frames():
		steps = Engine.get_physics_frames()
		await tree.process_frame


func _off(node: Node3D, wanted: Vector3) -> float:
	return node.get_global_transform_interpolated().origin.distance_to(wanted)


func test_the_bike_is_drawn_under_its_rider() -> void:
	var ride := RideSession.new()
	ride.start_build = BikeBuild.stock(&"savanna_450")
	tree.root.add_child(ride)
	await physics_steps(30)
	var hands := Rides.new()
	ride.add_child(hands)
	ride.player_input = hands
	await physics_steps(360)
	Engine.physics_ticks_per_second = 60 # two pictures a step
	var worst: float = 0.0
	for i: int in 20:
		await _drawn()
		worst = maxf(worst, _off(ride._visual, ride._rider.global_position))
	Engine.physics_ticks_per_second = 120
	check(ride.bike.linear_velocity.length() > 10.0, "rode at %.1f m/s" % ride.bike.linear_velocity.length())
	check(worst < CLOSE, "the bike is drawn %.3f m from where its rider sits" % worst)
	ride.free()


func test_the_car_is_drawn_where_the_camera_takes_it_to_be() -> void:
	var drive := DriveSession.new()
	tree.root.add_child(drive)
	await physics_steps(30)
	Engine.physics_ticks_per_second = 60
	var worst: float = 0.0
	for i: int in 40:
		drive.car.linear_velocity = -drive.car.global_basis.z * 22.0
		await _drawn()
		if i > 10:
			worst = maxf(worst, _off(drive.view_car, drive.view_car.global_position))
	Engine.physics_ticks_per_second = 120
	check(worst < CLOSE, "the car is drawn %.3f m from its place" % worst)
	drive.free()
