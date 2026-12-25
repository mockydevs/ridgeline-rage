class_name TrickDef
extends Resource
## Data definition for one mid-air motorcycle trick, including timing phases,
## scoring weights and key poses prepared for the rider animation system.

@export var id: StringName = &""
@export var display_name: String = ""
@export_enum("easy", "medium", "hard", "expert") var tier: String = "easy"
@export var direction: Vector2 = Vector2.ZERO ## normalized stick direction when G/Y is held
@export var min_air_time: float = 0.6 ## seconds needed to pull cleanly
@export var phase_out_s: float = 0.16 ## seconds to extend into the trick pose
@export var phase_back_s: float = 0.18 ## seconds to return hands/feet to the bike
@export var base_points: float = 100.0
@export var points_per_second: float = 180.0
@export var bike_weight_bonus: float = 0.25 ## bonus share on heavy bikes
## Key poses consumed later by rider/ once Claude's rider work is merged.
## Each entry uses {phase, left_hand, right_hand, left_foot, right_foot, pelvis_offset, torso_pitch_deg, torso_roll_deg, bar_turn_deg, bike_whip_deg}.
@export var key_poses: Array[Dictionary] = []
