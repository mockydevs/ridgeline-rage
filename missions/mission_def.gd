class_name MissionDef
extends Resource
## Data definition for one mission, including Mai Mahiu start/goal coordinates,
## time limit, physical load weight, reward, penalties and failure rules.

@export var id: StringName = &""
@export var display_name: String = ""
@export_enum("farm_delivery", "boda_ride") var kind: String = "farm_delivery"
@export var map_id: StringName = &"mai_mahiu"
@export_multiline var description: String = ""

@export var start_position: Vector3 = Vector3.ZERO
@export var start_radius: float = 12.0
@export var goal_position: Vector3 = Vector3.ZERO
@export var goal_radius: float = 14.0

@export var trail_length_m: float = 0.0 ## route length along the trail (m)
@export var fair_speed_mps: float = 7.0 ## fair average speed for this mission (m/s)
@export var time_limit_s: float = 240.0
@export var give_up_time_factor: float = 1.8 ## elapsed > time_limit_s * factor -> client gives up
@export var late_min_pay_share: float = 0.30 ## pay floor after time_limit_s before give-up
@export var load_kg: float = 0.0
@export var cargo_name: String = ""
@export var crate_count: int = 0

@export var base_reward: int = 500
@export var time_bonus_max: int = 120
@export var fall_penalty: float = 0.25 ## condition lost per fall
@export var hard_landing_penalty: float = 0.14 ## condition lost per hard landing
@export var min_condition_to_pass: float = 0.20

## Passenger comfort thresholds (used by boda_ride).
@export var comfort_brake_threshold: float = 5.5 ## m/s^2 deceleration
@export var comfort_bump_threshold: float = 6.5 ## m/s^2 vertical jolt
@export var comfort_lean_deg: float = 32.0


## Minimum fair time computed from trail length and fair speed (0 if trail data is unset).
func expected_time_s() -> float:
	if trail_length_m <= 0.0 or fair_speed_mps <= 0.0:
		return 0.0
	return trail_length_m / fair_speed_mps


## Seconds after start when the client stops waiting and fails the mission.
func give_up_time_s() -> float:
	return maxf(time_limit_s, 1.0) * maxf(give_up_time_factor, 1.05)
