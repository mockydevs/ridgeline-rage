class_name CombatTuning
extends Resource
## Every number for fighting. SI units. The values in use are in combat_tuning.tres, which lists
## every one of them; the defaults here are only what a new resource starts with.
## "Stagger" is the rider being knocked off balance: a roll torque on the bike for a moment after
## the blow, on top of the blow's own impulse.

const DEFAULT_PATH: String = "res://combat/combat_tuning.tres"

@export_group("Controls")
@export var kick_hold: float = 0.18 ## s an attack button is held before it becomes a kick
@export var request_buffer: float = 0.2 ## s before recovering ends that the next attack is remembered

@export_group("Punch")
@export var punch_wind: float = 0.10
@export var punch_strike: float = 0.12
@export var punch_land: float = 0.8 ## share of the strike at which the fist arrives
@export var punch_recover: float = 0.35
@export var punch_reach: float = 0.82 ## m level from the shoulder to the target's trunk
@export var punch_impulse: float = 45.0 ## N s
@export var punch_height: float = 1.3 ## m up the target where it lands
@export var punch_stagger: float = 1.5 ## N m of roll torque per N s delivered

@export_group("Kick")
@export var kick_wind: float = 0.20
@export var kick_strike: float = 0.14
@export var kick_land: float = 0.75
@export var kick_recover: float = 0.65
@export var kick_reach: float = 0.98 ## m level from the hip
@export var kick_impulse: float = 130.0
@export var kick_height: float = 0.6 ## between footpeg and seat
@export var kick_stagger: float = 6.6

@export_group("Shove")
@export var shove_wind: float = 0.08
@export var shove_strike: float = 0.10
@export var shove_land: float = 0.75
@export var shove_recover: float = 0.45
@export var shove_gap: float = 0.35 ## m between the bikes, under which an attack can be a shove
@export var shove_bike_width: float = 0.8 ## m taken up by two half bikes side by side
@export var shove_steer: float = 0.2 ## steering towards the target needed
@export var shove_push_speed: float = 0.5 ## m/s the rider's own push adds to the closing speed
@export var shove_closing_gain: float = 1.6
@export var shove_max: float = 160.0 ## N s
@export var shove_height: float = 1.1
@export var shove_stagger: float = 2.5

@export_group("Reach")
@export var fore_aft: float = 0.6 ## m ahead or behind that a blow still finds the target
@export var vertical_reach: float = 0.8
@export var kick_low: float = 0.4 ## m up the attacker's bike: where a boot or fist is aimed
@export var kick_high: float = 1.05
@export var punch_low: float = 0.95
@export var punch_high: float = 1.65
@export var trunk_radius: float = 0.18
@export var trunk_bottom: float = 0.55 ## m, bike space: what there is of a target to hit
@export var trunk_top: float = 1.5
@export var shoulder_side: float = 0.2
@export var shoulder_above_com: float = 0.45
@export var hip_side: float = 0.12
@export var hip_above_com: float = 0.02

@export_group("Taking and giving")
@export var recoil: float = 0.35 ## share of the impulse the attacker feels back
@export var stagger_seconds: float = 0.3
@export var stack_window: float = 1.3 ## s after a blow within which the next one finds the rider unready
@export var stack_gain: float = 0.9 ## extra stagger from a second blow straight after a full kick
## A blow that pushes a leaning bike out from under its rider drops it further the way it leans,
## blending in between these two lean angles.
@export var lowside_from: float = 0.27 ## rad
@export var lowside_full: float = 0.5 ## rad
@export var lowside_share: float = 0.76 ## of the stagger, for a rider dropped rather than pushed upright
## A bike heeled over has little left to take a blow with: extra stagger, coming in between the
## first two lean angles and going again between the last two, where the corner does it by itself.
@export var lean_gain: float = 0.0
@export var lean_gain_from: float = 0.3 ## rad
@export var lean_gain_full: float = 0.45
@export var lean_gain_ends: float = 0.55
@export var lean_gain_gone: float = 0.7
## Extra stagger from a shove on a surface that lets the tyres go, by how far its grip is under
## hardpack's.
@export var shove_loose_gain: float = 0.0

@export_group("Block")
@export var block_punch: float = 0.25 ## share of the impulse that still gets through
@export var block_shove: float = 0.5
@export var block_kick: float = 0.8
@export var block_brace: float = 1.0 ## share of the stagger a braced rider still takes, of what gets through
@export var block_max: float = 1.5 ## s of holding before the arm gives out
@export var block_rest: float = 1.0 ## s before it can be raised again; also how fast it recovers
@export var threat_range: float = 3.0 ## m within which the nearest rider decides the blocking side

@export_group("Hard landing")
@export var landing_sink: float = 2.5 ## m/s downwards at touchdown
@export var landing_compression: float = 0.92 ## share of suspension travel
@export var landing_hold: float = 0.4 ## s both hands are on the bars afterwards


static func standard() -> CombatTuning:
	return load(DEFAULT_PATH) as CombatTuning
