class_name DriveHud
extends RideHud
## The car's readout, with the look of the bike's: speed, gear, revs, pedals, surface and the dash
## lamps. F1 shows the controls.

const CAR_CONTROLS: String = "Controls\nW / right trigger: go\nS / left trigger: brake; again when stopped: reverse\nA D / left stick: steer\nSpace / A: handbrake\nL / right stick: tap to flash, hold for high beam\nZ C / X Y buttons: indicate left / right\nX / left stick: hazard lights\nH / B: horn\nV / RB: change view\nM / D-pad right: map\nF / LB: get out\nBackspace / Back: back on the road\nF1: hide this list"

var _redline: float = 6000.0


func _ready() -> void:
	super()
	lean_label.visible = false
	(front_susp_bar.get_parent() as Control).visible = false
	(rear_susp_bar.get_parent() as Control).visible = false
	(help_panel.get_child(0) as Label).text = CAR_CONTROLS


func set_car(spec: CarSpec) -> void:
	_redline = spec.redline_rpm
	rpm_bar.max_value = _redline * REV_BAR_HEADROOM
	gear_label.visible = true


func show_car(car: Car, throttle: float, brake: float, lamps: CarLamps) -> void:
	speed_kmh = car.linear_velocity.length() * 3.6
	speed_label.text = "%d km/h" % roundi(speed_kmh)
	gear_label.text = "GEAR %s" % ("R" if car.drivetrain.gear < 0 else str(car.drivetrain.gear))
	rpm_bar.value = car.drivetrain.rpm
	rpm_warning = car.drivetrain.rpm >= _redline * RED_ZONE_FRACTION
	rpm_bar.add_theme_stylebox_override("fill", _fill_red if rpm_warning else _fill_normal)
	throttle_bar.value = clampf(throttle, 0.0, 1.0) * 100.0
	brake_bar.value = clampf(brake, 0.0, 1.0) * 100.0
	var surface: StringName = car.wheels[Car.RL].surface_id
	surface_label.text = str(surface).capitalize()
	tell_tales.set_lit(lamps.left_lit(), lamps.right_lit(), lamps.high_on())
