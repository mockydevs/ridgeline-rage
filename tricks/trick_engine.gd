class_name TrickEngine
extends RefCounted
## Plain scene-free rules engine for mid-air tricks.
## Tracks air time, out/hold/back phases, landing quality from bike angle and speed,
## combinations, repeat/jump decay, Tricks assist auto-release and crash score loss.

enum Phase { IDLE, OUT, HOLD, BACK }
enum LandingGrade { NONE, CLEAN, GOOD, SKETCHY, HARD, CRASH }

const REFERENCE_MASS_KG: float = 115.0
const MASS_SLOW_FACTOR: float = 0.35 ## heavy bikes extend/return slightly slower
const MAX_WEIGHT_BONUS_SCALE: float = 1.5 ## mass delta scale (e.g. 230 kg vs 115 kg)
const ASSIST_RELEASE_MARGIN_S: float = 0.06
const ASSIST_SCORE_FACTOR: float = 0.75
const REPEAT_DECAY: float = 0.65
const MIN_REPEAT_FACTOR: float = 0.15
const JUMP_REPEAT_DECAY: float = 0.80
const MIN_JUMP_FACTOR: float = 0.25
const COMBO_STEP_BONUS: float = 0.35

const CLEAN_PITCH_DEG: float = 14.0
const GOOD_PITCH_DEG: float = 26.0
const SKETCHY_PITCH_DEG: float = 40.0
const CRASH_PITCH_DEG: float = 58.0

const CLEAN_ROLL_DEG: float = 12.0
const GOOD_ROLL_DEG: float = 22.0
const SKETCHY_ROLL_DEG: float = 35.0
const CRASH_ROLL_DEG: float = 52.0

const CLEAN_YAW_DEG: float = 12.0
const GOOD_YAW_DEG: float = 24.0
const SKETCHY_YAW_DEG: float = 38.0
const CRASH_YAW_DEG: float = 54.0

const HARD_LANDING_SPEED_MPS: float = 32.0
const CRASH_LANDING_SPEED_MPS: float = 48.0

var phase: Phase = Phase.IDLE
var active_trick: TrickDef = null
var progress: float = 0.0 ## 0..1 within OUT or BACK; 1.0 during HOLD
var hold_time: float = 0.0
var total_air_time: float = 0.0
var banked_score: int = 0
var last_outcome: Dictionary = {}

var _was_airborne: bool = false
var _jump_tricks: Array[StringName] = []
var _jump_unique: Dictionary[StringName, bool] = {}
var _jump_raw_points: float = 0.0
var _jump_used_assist: bool = false
var _trick_counts: Dictionary[StringName, int] = {}
var _jump_counts: Dictionary[StringName, int] = {}
var _current_mass_kg: float = REFERENCE_MASS_KG
var _current_jump_id: StringName = &""


func reset() -> void:
	_clear_active_jump()
	banked_score = 0
	last_outcome = {}
	_trick_counts.clear()
	_jump_counts.clear()
	_was_airborne = false


## Cancels any active trick immediately without leaving stale state behind.
func abort() -> void:
	_clear_active_jump()
	_was_airborne = false


## Advances trick state by one step.
## Returns a landing/crash outcome Dictionary when touching down after a jump, or {}.
func step(dt: float, airborne: bool, holding_trick: bool, direction: Vector2,
		air_time_left_est: float, assist_enabled: bool, bike_mass_kg: float,
		pitch_rad: float, roll_rad: float, yaw_err_rad: float, speed_mps: float,
		crashed: bool, jump_id: StringName = &"") -> Dictionary:
	var step_dt: float = maxf(dt, 0.0)
	_current_mass_kg = maxf(bike_mass_kg, 40.0)

	if crashed:
		if _was_airborne or phase != Phase.IDLE or not _jump_tricks.is_empty():
			var crash_out: Dictionary = _finish_jump(true, pitch_rad, roll_rad, yaw_err_rad, speed_mps, &"crashed")
			_clear_active_jump()
			_was_airborne = false
			last_outcome = crash_out
			return crash_out
		_clear_active_jump()
		_was_airborne = false
		return {}

	if airborne:
		if not _was_airborne:
			_clear_active_jump()
			_was_airborne = true
			_current_jump_id = jump_id
		total_air_time += step_dt
		_step_air(step_dt, holding_trick, direction, air_time_left_est, assist_enabled)
		return {}

	if _was_airborne:
		var outcome: Dictionary = _finish_jump(false, pitch_rad, roll_rad, yaw_err_rad, speed_mps, &"")
		_clear_active_jump()
		_was_airborne = false
		if not outcome.is_empty():
			last_outcome = outcome
		return outcome

	# Defensive: guarantee grounded idle can never retain an active trick.
	if phase != Phase.IDLE or active_trick != null:
		_clear_active_jump()
	return {}


## Applies landing consequences through the existing Balance interface.
## Returns true when the trick landing fault should trigger a crash.
func apply_landing_to_balance(balance: Balance, outcome: Dictionary) -> bool:
	if balance == null or outcome.is_empty():
		return false
	var shaken_add: float = float(outcome.get(&"shaken", 0.0))
	if shaken_add > 0.0:
		balance.shaken = maxf(balance.shaken, clampf(shaken_add, 0.0, 1.0))
	return bool(outcome.get(&"force_crash", false))


func snapshot() -> Dictionary:
	return {
		&"phase": phase,
		&"phase_name": _phase_name(phase),
		&"trick_id": active_trick.id if active_trick != null else &"",
		&"trick_name": active_trick.display_name if active_trick != null else "",
		&"tier": active_trick.tier if active_trick != null else "",
		&"progress": progress,
		&"hold_time": hold_time,
		&"air_time": total_air_time,
		&"live_points": roundi(_current_jump_total_preview()),
		&"combo_count": _jump_unique.size(),
		&"combo_multiplier": _combo_multiplier(),
		&"banked_score": banked_score,
		&"last_outcome": last_outcome.duplicate(),
	}


## Returns an interpolated key-pose dictionary prepared for rider/ animation blending.
func active_pose() -> Dictionary:
	if active_trick == null or active_trick.key_poses.is_empty():
		return {}
	var weight: float = 0.0
	match phase:
		Phase.OUT:
			weight = smoothstep(0.0, 1.0, progress)
		Phase.HOLD:
			weight = 1.0
		Phase.BACK:
			weight = smoothstep(0.0, 1.0, progress)
		_:
			return {}
	var target: Dictionary = active_trick.key_poses[0]
	for pose: Dictionary in active_trick.key_poses:
		if String(pose.get("phase", "")) == "hold":
			target = pose
			break
	return {
		&"trick_id": active_trick.id,
		&"weight": weight,
		&"left_hand": (target.get("left_hand", Vector3.ZERO) as Vector3) * weight,
		&"right_hand": (target.get("right_hand", Vector3.ZERO) as Vector3) * weight,
		&"left_foot": (target.get("left_foot", Vector3.ZERO) as Vector3) * weight,
		&"right_foot": (target.get("right_foot", Vector3.ZERO) as Vector3) * weight,
		&"pelvis_offset": (target.get("pelvis_offset", Vector3.ZERO) as Vector3) * weight,
		&"torso_pitch_deg": float(target.get("torso_pitch_deg", 0.0)) * weight,
		&"torso_roll_deg": float(target.get("torso_roll_deg", 0.0)) * weight,
		&"bar_turn_deg": float(target.get("bar_turn_deg", 0.0)) * weight,
		&"bike_whip_deg": float(target.get("bike_whip_deg", 0.0)) * weight,
	}


static func grade_name(grade: LandingGrade) -> String:
	match grade:
		LandingGrade.CLEAN:
			return "CLEAN"
		LandingGrade.GOOD:
			return "GOOD"
		LandingGrade.SKETCHY:
			return "SKETCHY"
		LandingGrade.HARD:
			return "HARD"
		LandingGrade.CRASH:
			return "CRASH"
		_:
			return ""


func _step_air(dt: float, holding_trick: bool, direction: Vector2,
		air_time_left_est: float, assist_enabled: bool) -> void:
	if phase == Phase.IDLE:
		if holding_trick:
			var picked: TrickDef = TrickCatalog.pick_for_direction(direction)
			if picked != null:
				active_trick = picked
				phase = Phase.OUT
				progress = 0.0
				hold_time = 0.0
		return

	if active_trick == null:
		phase = Phase.IDLE
		progress = 0.0
		hold_time = 0.0
		return

	var out_time: float = _effective_duration(active_trick.phase_out_s)
	var back_time: float = _effective_duration(active_trick.phase_back_s)
	var assist_must_release: bool = assist_enabled and air_time_left_est >= 0.0 \
			and air_time_left_est <= (back_time + ASSIST_RELEASE_MARGIN_S)

	match phase:
		Phase.OUT:
			if not holding_trick or assist_must_release:
				if assist_must_release and holding_trick:
					_jump_used_assist = true
				phase = Phase.BACK
				# progress already reflects how far out the rider got; return from there.
			else:
				progress = minf(progress + dt / out_time, 1.0)
				if progress >= 1.0:
					phase = Phase.HOLD
		Phase.HOLD:
			if not holding_trick or assist_must_release:
				if assist_must_release and holding_trick:
					_jump_used_assist = true
				phase = Phase.BACK
				progress = 1.0
			else:
				hold_time += dt
				progress = 1.0
		Phase.BACK:
			progress = maxf(progress - dt / back_time, 0.0)
			if progress <= 0.0:
				_commit_active_trick()
				active_trick = null
				phase = Phase.IDLE
				progress = 0.0
				hold_time = 0.0


func _commit_active_trick() -> void:
	if active_trick == null:
		return
	var raw: float = _score_trick(active_trick, hold_time)
	if raw <= 0.0:
		return
	_jump_tricks.append(active_trick.id)
	_jump_unique[active_trick.id] = true
	_jump_raw_points += raw


func _score_trick(def: TrickDef, held_s: float) -> float:
	if def == null or held_s <= 0.005:
		return 0.0
	var repeat_index: int = int(_trick_counts.get(def.id, 0))
	var repeat_factor: float = maxf(pow(REPEAT_DECAY, float(repeat_index)), MIN_REPEAT_FACTOR)
	var mass_ratio: float = clampf((_current_mass_kg - REFERENCE_MASS_KG) / REFERENCE_MASS_KG, 0.0, MAX_WEIGHT_BONUS_SCALE)
	var weight_bonus: float = 1.0 + def.bike_weight_bonus * mass_ratio
	var raw: float = (def.base_points + def.points_per_second * held_s) * repeat_factor * weight_bonus
	return raw


func _combo_multiplier() -> float:
	var unique_count: int = _jump_unique.size()
	if unique_count <= 1:
		return 1.0
	return 1.0 + float(unique_count - 1) * COMBO_STEP_BONUS


func _current_jump_total_preview() -> float:
	var total: float = _jump_raw_points
	if active_trick != null and hold_time > 0.0:
		total += _score_trick(active_trick, hold_time)
	var unique_count: int = _jump_unique.size()
	if active_trick != null and not _jump_unique.has(active_trick.id) and hold_time > 0.0:
		unique_count += 1
	var mult: float = 1.0 + float(maxi(unique_count - 1, 0)) * COMBO_STEP_BONUS
	if _jump_used_assist:
		mult *= ASSIST_SCORE_FACTOR
	return total * mult


func _finish_jump(already_crashed: bool, pitch_rad: float, roll_rad: float,
		yaw_err_rad: float, speed_mps: float, forced_reason: StringName) -> Dictionary:
	# If landing while still holding/mid-return, measure how far from home the rider was.
	var unreturned: float = 0.0
	var late_reason: StringName = &""
	if phase == Phase.OUT or phase == Phase.HOLD:
		unreturned = progress
		late_reason = &"late_release" if unreturned >= 0.45 else &"late_release_partial"
		if hold_time > 0.0:
			_commit_active_trick()
	elif phase == Phase.BACK:
		unreturned = progress
		late_reason = &"incomplete_return" if unreturned > 0.55 else (&"late_return" if unreturned > 0.20 else &"")
		if hold_time > 0.0:
			_commit_active_trick()

	var pitch_deg: float = absf(rad_to_deg(pitch_rad))
	var roll_deg: float = absf(rad_to_deg(roll_rad))
	var yaw_deg: float = absf(rad_to_deg(yaw_err_rad))
	var extreme_landing: bool = pitch_deg >= CRASH_PITCH_DEG or roll_deg >= CRASH_ROLL_DEG \
			or yaw_deg >= CRASH_YAW_DEG or speed_mps >= CRASH_LANDING_SPEED_MPS

	if _jump_tricks.is_empty() and unreturned < 0.15 and not already_crashed and not extreme_landing:
		return {}

	var grade: LandingGrade = LandingGrade.CLEAN
	var reason: StringName = forced_reason

	if already_crashed:
		grade = LandingGrade.CRASH
		if reason == &"":
			reason = &"crashed"
	elif unreturned >= 0.50:
		grade = LandingGrade.CRASH
		reason = late_reason if late_reason != &"" else &"late_release"
	elif pitch_deg >= CRASH_PITCH_DEG or roll_deg >= CRASH_ROLL_DEG or yaw_deg >= CRASH_YAW_DEG \
			or speed_mps >= CRASH_LANDING_SPEED_MPS:
		grade = LandingGrade.CRASH
		reason = &"bad_angle" if speed_mps < CRASH_LANDING_SPEED_MPS else &"overspeed"
	elif unreturned >= 0.20:
		grade = LandingGrade.HARD
		reason = late_reason if late_reason != &"" else &"late_release_partial"
	elif pitch_deg >= SKETCHY_PITCH_DEG or roll_deg >= SKETCHY_ROLL_DEG or yaw_deg >= SKETCHY_YAW_DEG \
			or speed_mps >= HARD_LANDING_SPEED_MPS:
		grade = LandingGrade.HARD
		reason = &"hard_landing"
	elif unreturned >= 0.05 or pitch_deg >= GOOD_PITCH_DEG or roll_deg >= GOOD_ROLL_DEG or yaw_deg >= GOOD_YAW_DEG:
		grade = LandingGrade.SKETCHY
		reason = &"sketchy"
	elif pitch_deg >= CLEAN_PITCH_DEG or roll_deg >= CLEAN_ROLL_DEG or yaw_deg >= CLEAN_YAW_DEG:
		grade = LandingGrade.GOOD
		reason = &"good"
	else:
		grade = LandingGrade.CLEAN
		reason = &"clean"

	var quality_mult: float = 1.0
	var shaken: float = 0.0
	var force_crash: bool = false
	match grade:
		LandingGrade.CLEAN:
			quality_mult = 1.2
			shaken = 0.0
		LandingGrade.GOOD:
			quality_mult = 1.0
			shaken = 0.12
		LandingGrade.SKETCHY:
			quality_mult = 0.75
			shaken = 0.45
		LandingGrade.HARD:
			quality_mult = 0.5
			shaken = 0.85
		LandingGrade.CRASH:
			quality_mult = 0.0
			shaken = 1.0
			force_crash = true

	var jump_factor: float = 1.0
	if _current_jump_id != &"":
		var jcount: int = int(_jump_counts.get(_current_jump_id, 0))
		jump_factor = maxf(pow(JUMP_REPEAT_DECAY, float(jcount)), MIN_JUMP_FACTOR)
		if grade != LandingGrade.CRASH and not _jump_tricks.is_empty():
			_jump_counts[_current_jump_id] = jcount + 1

	var assist_factor: float = ASSIST_SCORE_FACTOR if _jump_used_assist else 1.0
	var points_awarded: int = 0
	if grade != LandingGrade.CRASH:
		points_awarded = roundi(_jump_raw_points * _combo_multiplier() * quality_mult * jump_factor * assist_factor)
		banked_score += points_awarded
		for tid: StringName in _jump_tricks:
			_trick_counts[tid] = int(_trick_counts.get(tid, 0)) + 1

	return {
		&"event": &"crashed" if grade == LandingGrade.CRASH else &"landed",
		&"grade": grade,
		&"grade_name": grade_name(grade),
		&"reason": reason,
		&"tricks": _jump_tricks.duplicate(),
		&"combo_count": _jump_unique.size(),
		&"combo_multiplier": _combo_multiplier(),
		&"points": points_awarded,
		&"lost_points": roundi(_jump_raw_points * _combo_multiplier()) if grade == LandingGrade.CRASH else 0,
		&"shaken": shaken,
		&"force_crash": force_crash,
		&"used_assist": _jump_used_assist,
		&"unreturned": unreturned,
	}


func _effective_duration(base_s: float) -> float:
	var mass_delta: float = clampf((_current_mass_kg - REFERENCE_MASS_KG) / REFERENCE_MASS_KG, 0.0, MAX_WEIGHT_BONUS_SCALE)
	return maxf(base_s * (1.0 + MASS_SLOW_FACTOR * mass_delta), 0.05)


func _clear_active_jump() -> void:
	phase = Phase.IDLE
	active_trick = null
	progress = 0.0
	hold_time = 0.0
	total_air_time = 0.0
	_jump_tricks.clear()
	_jump_unique.clear()
	_jump_raw_points = 0.0
	_jump_used_assist = false
	_current_jump_id = &""


static func _phase_name(p: Phase) -> String:
	match p:
		Phase.OUT:
			return "OUT"
		Phase.HOLD:
			return "HOLD"
		Phase.BACK:
			return "BACK"
		_:
			return "IDLE"
