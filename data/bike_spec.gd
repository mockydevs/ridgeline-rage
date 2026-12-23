class_name BikeSpec
extends Resource
## Every tuning number for one bike. SI units unless the name says otherwise.

@export_group("Body")
@export var bike_mass: float = 110.0
@export var rider_mass: float = 75.0
@export var wheelbase: float = 1.48
@export var com_height: float = 0.90 ## combined bike + rider, above ground at static sag
@export var com_to_front: float = 0.74 ## horizontal, centre of mass to front axle
@export var rider_shift: float = 0.20 ## max fore/aft movement of the rider's mass

@export_group("Wheels")
@export var front_radius: float = 0.34
@export var rear_radius: float = 0.33
@export var front_inertia: float = 0.55 ## kg m^2
@export var rear_inertia: float = 0.75

@export_group("Suspension")
@export var front_travel: float = 0.30
@export var rear_travel: float = 0.31
@export var spring_rate: float = 9000.0 ## N/m at the wheel, each end
@export var compression_damping: float = 600.0 ## N s/m
@export var rebound_damping: float = 875.0
@export var bump_stop_start: float = 0.80 ## fraction of travel where the bump stop begins
@export var bump_stop_rate: float = 90000.0 ## N/m added at full travel

@export_group("Tyres")
@export var grip_front: float = 1.0 ## multiplies surface grip
@export var grip_rear: float = 1.0
## Extra grip multiplier by surface id, for example {&"mud": 1.2}. Missing means 1.0.
@export var surface_grip: Dictionary[StringName, float] = {}
@export var peak_slip_ratio: float = 0.12 ## on hard ground
@export var peak_slip_angle_deg: float = 8.0

@export_group("Drivetrain")
@export var torque_curve: PackedVector2Array = PackedVector2Array([
	Vector2(1500, 22), Vector2(3000, 34), Vector2(5000, 44), Vector2(7000, 48),
	Vector2(9000, 42.4), Vector2(10000, 32)]) ## x = rpm, y = Nm at the crank
@export var idle_rpm: float = 1700.0
@export var redline_rpm: float = 9500.0
@export var overall_ratios: PackedFloat32Array = PackedFloat32Array([21.5, 16.4, 12.8, 10.1, 8.2])
@export var engine_brake_torque: float = 9.0 ## Nm at the crank at redline, throttle closed
@export var shift_time: float = 0.12

@export_group("Brakes")
@export var front_brake_torque: float = 520.0 ## Nm at the wheel
@export var rear_brake_torque: float = 260.0

@export_group("Aero")
@export var drag_area: float = 0.70 ## Cd * A, m^2


func total_mass() -> float:
	return bike_mass + rider_mass
