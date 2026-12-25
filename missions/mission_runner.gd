class_name MissionRunner
extends RefCounted
## Plain scene-free runner for farm delivery and boda boda passenger missions.
## Tracks condition/comfort, falls, hard landings, braking/bump/lean discomfort,
## time limits, rewards and failure causes.

enum State { IDLE, ACTIVE, COMPLETED, FAILED }

const FALL_COOLDOWN_S: float = 1.0
const HARD_LANDING_COOLDOWN_S: float = 0.6
const ARRIVE_MAX_SPEED_MPS: float = 2.0 ## must slow below 2 m/s to deliver
const ARRIVE_HOLD_S: float = 0.5 ## must stay stopped and upright inside goal for 0.5 s
const BRAKE_DAMAGE_RATE: float = 0.045 ## condition/s per excess m/s^2 factor (calibrated on Mai Mahiu)
const BUMP_DAMAGE_RATE: float = 0.022
const LEAN_DAMAGE_RATE: float = 0.035

var state: State = State.IDLE
var active: MissionDef = null
var elapsed_s: float = 0.0
var condition: float = 1.0 ## 1.0 pristine cargo / delighted passenger .. 0.0 ruined
var falls: int = 0
var hard_landings: int = 0
var brake_hits: int = 0
var bump_hits: int = 0
var lean_hits: int = 0
var arrive_hold_s: float = 0.0
var last_result: Dictionary = {}

var _fall_cd: float = 0.0
var _landing_cd: float = 0.0
var _was_crashed: bool = false
var _was_braking_hard: bool = false
var _was_bumping_hard: bool = false
var _was_leaning_hard: bool = false


func start(def: MissionDef) -> bool:
	if def == null or def.id == &"":
		return false
	active = def
	state = State.ACTIVE
	elapsed_s = 0.0
	condition = 1.0
	falls = 0
	hard_landings = 0
	brake_hits = 0
	bump_hits = 0
	lean_hits = 0
	arrive_hold_s = 0.0
	last_result = {}
	_fall_cd = 0.0
	_landing_cd = 0.0
	_was_crashed = false
	_was_braking_hard = false
	_was_bumping_hard = false
	_was_leaning_hard = false
	return true


func cancel() -> void:
	state = State.IDLE
	active = null
	elapsed_s = 0.0
	condition = 1.0
	arrive_hold_s = 0.0


## Advances the active mission by one physics/update step.
## - speed_mps: ground speed (m/s). Delivery requires stopping below 2 m/s, upright, inside goal_radius for 0.5 s.
## Returns a result Dictionary on completion or failure, otherwise {}.
func step(dt: float, position: Vector3, vertical_jolt_mps2: float, brake_decel_mps2: float,
		lean_rad: float, hard_landing: bool, crashed: bool, speed_mps: float = 0.0) -> Dictionary:
	if state != State.ACTIVE or active == null:
		return {}
	var step_dt: float = maxf(dt, 0.0)
	elapsed_s += step_dt
	_fall_cd = maxf(_fall_cd - step_dt, 0.0)
	_landing_cd = maxf(_landing_cd - step_dt, 0.0)

	# Falls hurt both fragile crates and passenger comfort.
	if crashed and not _was_crashed and _fall_cd <= 0.0:
		falls += 1
		condition = maxf(condition - active.fall_penalty, 0.0)
		_fall_cd = FALL_COOLDOWN_S
	_was_crashed = crashed

	# Hard landings crack crates and shake passengers.
	if hard_landing and _landing_cd <= 0.0:
		hard_landings += 1
		condition = maxf(condition - active.hard_landing_penalty, 0.0)
		_landing_cd = HARD_LANDING_COOLDOWN_S

	if active.kind == "boda_ride":
		_step_comfort(step_dt, vertical_jolt_mps2, brake_decel_mps2, lean_rad)

	if condition < active.min_condition_to_pass:
		var reason: StringName = &"cargo_ruined" if active.kind == "farm_delivery" else &"passenger_left"
		return _finish(false, reason)

	# Being late reduces payout down to late_min_pay_share (30%); only far over the limit does the client give up.
	if elapsed_s > active.give_up_time_s():
		return _finish(false, &"time_expired")

	var inside_goal: bool = position.distance_to(active.goal_position) <= active.goal_radius
	var stopped_upright: bool = inside_goal and not crashed and speed_mps < ARRIVE_MAX_SPEED_MPS
	if stopped_upright:
		arrive_hold_s += step_dt
		if arrive_hold_s >= ARRIVE_HOLD_S:
			return _finish(true, &"delivered_late" if elapsed_s > active.time_limit_s else &"delivered")
	else:
		arrive_hold_s = 0.0

	return {}


## Convenience helper that reads kinematics from a BikeComfortMeter and steps this runner.
func step_with_meter(dt: float, position: Vector3, meter: BikeComfortMeter) -> Dictionary:
	if meter == null:
		return {}
	return step(dt, position, meter.vertical_jolt_mps2, meter.brake_decel_mps2,
		meter.lean_rad, meter.hard_landing, meter.crashed, meter.speed_mps)


func crates_intact() -> int:
	if active == null or active.crate_count <= 0:
		return 0
	return clampi(roundi(float(active.crate_count) * condition), 0, active.crate_count)


func current_payout_preview() -> int:
	if active == null:
		return 0
	return _compute_payout(true)


func comfort_rating() -> String:
	if condition >= 0.85:
		return "smooth"
	if condition >= 0.65:
		return "fast"
	if condition >= 0.40:
		return "rough"
	return "terrifying"


func snapshot() -> Dictionary:
	return {
		&"state": state,
		&"mission_id": active.id if active != null else &"",
		&"display_name": active.display_name if active != null else "",
		&"kind": active.kind if active != null else "",
		&"elapsed_s": elapsed_s,
		&"time_remaining_s": maxf(active.time_limit_s - elapsed_s, 0.0) if active != null else 0.0,
		&"late": active != null and elapsed_s > active.time_limit_s,
		&"give_up_remaining_s": maxf(active.give_up_time_s() - elapsed_s, 0.0) if active != null else 0.0,
		&"arrive_progress": clampf(arrive_hold_s / ARRIVE_HOLD_S, 0.0, 1.0),
		&"condition": condition,
		&"crates_intact": crates_intact(),
		&"crate_count": active.crate_count if active != null else 0,
		&"falls": falls,
		&"hard_landings": hard_landings,
		&"brake_hits": brake_hits,
		&"bump_hits": bump_hits,
		&"lean_hits": lean_hits,
		&"rating": comfort_rating(),
		&"payout_preview": current_payout_preview(),
	}


func _step_comfort(dt: float, vertical_jolt_mps2: float, brake_decel_mps2: float, lean_rad: float) -> void:
	var braking_hard: bool = brake_decel_mps2 > active.comfort_brake_threshold
	if braking_hard:
		if not _was_braking_hard:
			brake_hits += 1
		var excess: float = (brake_decel_mps2 - active.comfort_brake_threshold) / maxf(active.comfort_brake_threshold, 1.0)
		condition = maxf(condition - BRAKE_DAMAGE_RATE * (1.0 + excess) * dt, 0.0)
	_was_braking_hard = braking_hard

	var bumping_hard: bool = absf(vertical_jolt_mps2) > active.comfort_bump_threshold
	if bumping_hard:
		if not _was_bumping_hard:
			bump_hits += 1
		var excess: float = (absf(vertical_jolt_mps2) - active.comfort_bump_threshold) / maxf(active.comfort_bump_threshold, 1.0)
		condition = maxf(condition - BUMP_DAMAGE_RATE * (1.0 + excess) * dt, 0.0)
	_was_bumping_hard = bumping_hard

	var lean_deg: float = absf(rad_to_deg(lean_rad))
	var leaning_hard: bool = lean_deg > active.comfort_lean_deg
	if leaning_hard:
		if not _was_leaning_hard:
			lean_hits += 1
		var excess: float = (lean_deg - active.comfort_lean_deg) / maxf(active.comfort_lean_deg, 1.0)
		condition = maxf(condition - LEAN_DAMAGE_RATE * (1.0 + excess) * dt, 0.0)
	_was_leaning_hard = leaning_hard


func _compute_payout(succeeded: bool) -> int:
	if not succeeded or active == null:
		return 0
	var base: float = float(active.base_reward) * condition
	if elapsed_s <= active.time_limit_s:
		var time_ratio: float = clampf(1.0 - (elapsed_s / maxf(active.time_limit_s, 1.0)), 0.0, 1.0)
		var bonus: float = float(active.time_bonus_max) * time_ratio * condition
		return maxi(roundi(base + bonus), 0)
	# Late delivery decays steadily from 100% at time_limit_s to late_min_pay_share (30%) at give_up_time_s.
	var span: float = maxf(active.give_up_time_s() - active.time_limit_s, 1.0)
	var late_frac: float = clampf((elapsed_s - active.time_limit_s) / span, 0.0, 1.0)
	var pay_share: float = lerpf(1.0, clampf(active.late_min_pay_share, 0.0, 1.0), late_frac)
	return maxi(roundi(base * pay_share), 0)


func _finish(succeeded: bool, reason: StringName) -> Dictionary:
	state = State.COMPLETED if succeeded else State.FAILED
	var result := {
		&"mission_id": active.id,
		&"kind": active.kind,
		&"succeeded": succeeded,
		&"reason": reason,
		&"elapsed_s": elapsed_s,
		&"condition": condition,
		&"crates_intact": crates_intact(),
		&"falls": falls,
		&"hard_landings": hard_landings,
		&"brake_hits": brake_hits,
		&"bump_hits": bump_hits,
		&"lean_hits": lean_hits,
		&"rating": comfort_rating(),
		&"payout": _compute_payout(succeeded),
	}
	last_result = result.duplicate()
	return result
