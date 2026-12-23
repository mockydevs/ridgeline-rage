extends TestCase

const DT: float = 1.0 / 120.0


func test_spinning_wheel_does_not_change_gear() -> void:
	var box := Drivetrain.new(BikeSpec.new())
	for i: int in 240:
		# Rear wheel flat out while the bike hardly moves.
		box.step(DT, 1.0, false, false, 90.0, 3.0)
	check(box.gear == 1, "a spinning wheel shifted up to %d" % box.gear)


func test_airborne_holds_the_gear() -> void:
	var box := Drivetrain.new(BikeSpec.new())
	for i: int in 240:
		box.step(DT, 0.5, false, false, 60.0, 60.0)
	var gear: int = box.gear
	box.hold = true
	for i: int in 240:
		box.step(DT, 1.0, false, false, 150.0, 60.0)
	check(box.gear == gear, "shifted in the air from %d to %d" % [gear, box.gear])
	for i: int in 240:
		box.step(DT, 0.0, false, false, 5.0, 5.0)
	check(box.gear == gear, "shifted down in the air")
