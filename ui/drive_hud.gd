class_name DriveHud
extends RideHud
## The car's readout, with the look of the bike's: speed, gear, revs, pedals, surface and the dash
## lamps. F1 shows the controls.

const CAR_CONTROLS: String = "Controls\nW / right trigger: go\nS / left trigger: brake; again when stopped: reverse\nA D / left stick: steer\nSpace / A: handbrake\nL / right stick: tap to flash, hold for high beam\nZ C / X Y buttons: indicate left / right\nX / left stick: hazard lights\nH / B: horn\nV / RB: change view\nQ E / right stick: look left and right (inside view)\nM / D-pad right: map\nF / LB: get out\nBackspace / Back: back on the road\nEsc / Start: pause\nF1: hide this list"

var _redline: float = 6000.0
var small_label: Label ## speed and gear alone, when the car's own instruments are in sight


func _ready() -> void:
	super()
	lean_label.visible = false
	(front_susp_bar.get_parent() as Control).visible = false
	(rear_susp_bar.get_parent() as Control).visible = false
	(help_panel.get_child(0) as Label).text = CAR_CONTROLS
	small_label = _label(BASE_TEXT_FONT)
	small_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	small_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	small_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	small_label.offset_right = -BASE_MARGIN
	small_label.offset_bottom = -BASE_MARGIN
	small_label.visible = false
	_panel.get_parent().add_child(small_label)
	_apply_scale()


## The round instrument gives way to a very small one.
func set_compact(on: bool) -> void:
	_instruments.visible = not on
	small_label.visible = on


func set_car(spec: CarSpec) -> void:
	_redline = spec.redline_rpm
	rpm_bar.max_value = _redline * REV_BAR_HEADROOM
	gear_label.visible = true


func show_car(car: Car, throttle: float, brake: float, lamps: CarLamps) -> void:
	speed_kmh = car.linear_velocity.length() * 3.6
	speed_label.text = str(roundi(speed_kmh))
	gear_label.text = ("R" if car.drivetrain.gear < 0 else "N" if car.drivetrain.gear == 0 else str(car.drivetrain.gear))
	small_label.text = "%s km/h   %s" % [speed_label.text, gear_label.text]
	rpm_bar.value = car.drivetrain.rpm
	dial.show_revs(car.drivetrain.rpm / maxf(rpm_bar.max_value, 1.0))
	var warn: bool = car.drivetrain.rpm >= _redline * RED_ZONE_FRACTION
	if warn != rpm_warning:
		rpm_warning = warn
		rpm_bar.add_theme_stylebox_override("fill", _fill_red if rpm_warning else _fill_normal)
	throttle_bar.value = clampf(throttle, 0.0, 1.0) * 100.0
	brake_bar.value = clampf(brake, 0.0, 1.0) * 100.0
	var surface: StringName = car.wheels[Car.RL].surface_id
	surface_label.text = str(surface).capitalize()
	tell_tales.set_lit(lamps.left_lit(), lamps.right_lit(), lamps.high_on())
