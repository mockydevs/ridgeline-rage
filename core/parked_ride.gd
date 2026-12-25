class_name ParkedRide
extends Node3D
## The player's own bike or car, standing somewhere and waiting for them. Only to be looked at and walked round.


var reach: float = 2.8 ## m from its middle at which one can get on


static func of(profile: PlayerProfile) -> ParkedRide:
	var parked := ParkedRide.new()
	parked.name = "Parked"
	if profile.vehicle == PlayerProfile.MOTORBIKE:
		parked._stand_bike(profile.build_for(profile.selected))
	else:
		parked._stand_car(profile.vehicle)
	return parked


func _stand_bike(build: BikeBuild) -> void:
	var visual := BikeVisual.new()
	add_child(visual)
	visual.build(build.effective_spec(), build.effective_look())
	var stand := SideStand.new()
	visual.add_child(stand)
	stand.build(BikeBoarding.LEANS, 0.0)
	stand.out = 1.0
	visual.rotation.z = BikeBoarding.LEANS
	_block(Vector3(0.7, 1.1, 2.0))


func _stand_car(id: StringName) -> void:
	var car := Car.new()
	car.setup(CarSpec.of(id))
	car.freeze = true
	reach = 4.2
	add_child(car)
	var view := CarView.new()
	car.add_child(view)
	view.build(car)
	CarExterior.attach(view, car)
	# On the road it follows the car by itself, smoothed; a car that stands still simply carries it.
	view.top_level = false
	view.transform = Transform3D.IDENTITY
	car.process_mode = Node.PROCESS_MODE_DISABLED


func _block(size: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position.y = size.y * 0.5
	body.add_child(shape)
	add_child(body)
