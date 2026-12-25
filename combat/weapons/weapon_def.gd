class_name WeaponDef
extends Resource
## Static specification for one weapon or tactical tool. SI units: m, m/s, kg, s, deg, N s.
## Invented names only — no real weapon brands or military designations.

enum Category { MELEE, LESS_LETHAL, SIDEARM, SHOTGUN, SMG, RIFLE, MARKSMAN, SIGNAL }
enum Mode { MELEE, SEMI, BURST, AUTO, PUMP, BOLT, BREAK }
enum HitZone { TORSO, HEAD, ARM, LEG }

@export_group("Identity & Story")
@export var id: StringName = &""
@export var display_name: String = ""
@export var category: Category = Category.MELEE
@export_range(1, 4) var slot: int = 1 ## 1 melee, 2 sidearm/less-lethal, 3 shotgun/SMG, 4 rifle/marksman/signal
@export var role: String = ""
@export var where_from: String = ""
@export var story_context: String = ""
@export var mass_kg: float = 0.0
@export var length_m: float = 0.0
@export var concealable: bool = false
@export var wanted_weight: float = 1.0 ## multiplier on Alarm suspicion when drawn/fired
@export var is_lethal: bool = true
@export var is_bladed: bool = false ## true produces cut/bleed wounds compatible with Wound.cut()
@export var is_suppressed: bool = false

@export_group("Action & Fire Modes")
@export var fire_modes: PackedInt32Array = PackedInt32Array([Mode.MELEE])
@export var burst_count: int = 3
@export var cycle_time_s: float = 0.0 ## manual action time for pump, bolt, or break-action
@export var rate_of_fire_rpm: float = 120.0 ## mechanical cyclic cap for firearms

@export_group("Melee")
@export var wind_s: float = 0.10
@export var strike_s: float = 0.12
@export var land_share: float = 0.8
@export var recover_s: float = 0.28
@export var reach_m: float = 1.0
@export var half_angle_rad: float = 0.75
@export var stamina_cost: float = 8.0
@export var wound_depth: float = 0.0 ## 0 blunt, 0..1 blade cut depth
@export var stagger_impulse_ns: float = 45.0

@export_group("Ammo & Reload")
@export var ammo_kind: StringName = &"" ## &"" for melee / infinite
@export var mag_capacity: int = 0
@export var chamber_round: bool = false ## true supports +1 round in chamber on tactical reload
@export var reload_tactical_s: float = 0.0
@export var reload_empty_s: float = 0.0
@export var shell_by_shell: bool = false ## tube-fed shotgun or break-action reload per shell

@export_group("Ballistics & Damage")
@export var damage: float = 12.0 ## per pellet for multi-pellet weapons, per hit otherwise
@export var pellets: int = 1
@export var muzzle_velocity_mps: float = 0.0 ## 0 for melee
@export var bullet_drag: float = 0.0 ## 1/m exponential velocity decay factor
@export var gravity_scale: float = 1.0
@export var effective_range_m: float = 1.0
@export var max_range_m: float = 1.0
@export var falloff_start_m: float = 1.0
@export var falloff_end_m: float = 1.0
@export_range(0.0, 1.0) var min_damage_share: float = 0.35
@export_range(0.0, 1.0) var penetration: float = 0.0 ## ability to pass through thin cover
@export_range(0.0, 1.0) var armor_pen: float = 0.0 ## share of armor mitigation bypassed

@export_group("Accuracy & Recoil")
@export var spread_hip_deg: float = 0.0
@export var spread_ads_deg: float = 0.0
@export var spread_crouch_mult: float = 0.72
@export var spread_move_add_deg: float = 0.0
@export var spread_run_add_deg: float = 0.0
@export var spread_bloom_deg: float = 0.0
@export var spread_bloom_max_deg: float = 0.0
@export var spread_recover_deg_s: float = 8.0
@export var recoil_pitch_deg: float = 0.0
@export var recoil_yaw_deg: float = 0.0
@export var recoil_recover_deg_s: float = 10.0

@export_group("Handling & Acoustics")
@export var ads_time_s: float = 0.16
@export var draw_time_s: float = 0.32
@export var holster_time_s: float = 0.24
@export var move_speed_mult: float = 1.0
@export var audible_radius_m: float = 10.0


## Hit-zone damage multiplier matching FIGHTING.md (head x2, legs x0.6).
static func zone_multiplier(zone: HitZone) -> float:
	match zone:
		HitZone.HEAD:
			return 2.0
		HitZone.ARM:
			return 0.75
		HitZone.LEG:
			return 0.6
		_:
			return 1.0


func is_melee() -> bool:
	return category == Category.MELEE


func is_firearm() -> bool:
	return muzzle_velocity_mps > 0.0 and ammo_kind != &""


func has_mode(mode: int) -> bool:
	return fire_modes.has(mode)


## Practical sustained cycle rate (shots or swings per second).
func shots_per_second() -> float:
	if is_melee():
		var total: float = wind_s + strike_s + recover_s
		return 1.0 / total if total > 0.001 else 0.0
	if cycle_time_s > 0.0:
		return 1.0 / maxf(cycle_time_s, 60.0 / maxf(rate_of_fire_rpm, 1.0))
	return rate_of_fire_rpm / 60.0


## Seconds between consecutive shots in the active mode.
func shot_interval_s(mode: int) -> float:
	if is_melee():
		return maxf(wind_s + strike_s + recover_s, 0.05)
	var base: float = 60.0 / maxf(rate_of_fire_rpm, 1.0)
	if mode == Mode.PUMP or mode == Mode.BOLT or mode == Mode.BREAK:
		return maxf(cycle_time_s, base)
	return base


## Maximum rounds held inside the weapon (including +1 chambered if supported).
func max_loaded_rounds() -> int:
	if mag_capacity <= 0:
		return 0
	return mag_capacity + (1 if chamber_round else 0)


## Potential single-shot torso damage at point-blank (all pellets hit).
func point_blank_damage() -> float:
	return damage * float(maxi(pellets, 1))
