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
const BASE_HOLD_RAMP_S: float = 0.25 ## hold time needed to earn full base points
const POST_LAND_HOLD_S: float = 1.0 ## landed points stay at risk until rider stays upright this long
const REPEAT_DECAY: float = 0.65
const MIN_REPEAT_FACTOR: float = 0.15
const JUMP_REPEAT_DECAY: float = 0.80
const MIN_JUMP_FACTOR: float = 0.25
const COMBO_STEP_BONUS: float = 0.35

const CLEAN_PITCH_DEG: float = 14.0
const GOOD_PITCH_DEG: float = 26.0
const SKETCHY_PITCH_DEG: float = 40.0
const HARD_PITCH_DEG: float = 58.0

const CLEAN_ROLL_DEG: float = 12.0
const GOOD_ROLL_DEG: float = 22.0
const SKETCHY_ROLL_DEG: float = 35.0
const HARD_ROLL_DEG: float = 52.0

const CLEAN_YAW_DEG: float = 12.0
const GOOD_YAW_DEG: float = 24.0
const SKETCHY_YAW_DEG: float = 38.0
const HARD_YAW_DEG: float = 54.0

## Speed INTO the ground along the ground's normal (m/s, positive downward).
const GOOD_NORMAL_SPEED_MPS: float = 4.5
const SKETCHY_NORMAL_SPEED_MPS: float = 6.5
const HARD_NORMAL_SPEED_MPS: float = 8.5
const SEVERE_NORMAL_SPEED_MPS: float = 12.0

var phase: Phase = Phase.IDLE
var active_trick: TrickDef = null
var progress: float = 0.0 ## 0..1 within OUT or BACK; 1.0 during HOLD
var hold_time: float = 0.0
var total_air_time: float = 0.0
var banked_score: int = 0
var pending_score: int = 0
var pending_time_left: float = 0.0
var warning: StringName = &""
var last_outcome: Dictionary = {}

var _was_airborne: bool = false
var _jump_tricks: Array[StringName] = []
var _jump_unique: Dictionary[StringName, bool] = {}
var _jump_trick_counts: Dictionary[StringName, int] = {}
var _jump_raw_points: float = 0.0
var _jump_used_assist: bool = false
var _trick_counts: Dictionary[StringName, int] = {}
var _jump_counts: Dictionary[StringName, int] = {}
var _pending_tricks: Array[StringName] = []
var _pending_jump_id: StringName = &""
var _current_mass_kg: float = REFERENCE_MASS_KG
var _current_jump_id: StringName = &""


func reset() -> void:
	_clear_active_jump()
	_clear_pending()
	banked_score = 0
	warning = &""
	last_outcome = {}
	_trick_counts.clear()
	_jump_counts.clear()
	_was_airborne = false


## Cancels any active trick immediately without leaving stale state behind.
func abort() -> void:
	_clear_active_jump()
	_clear_pending()
	warning = &""
	_was_airborne = false


## Advances trick state by one step.
## - pitch_rad, roll_rad, yaw_err_rad: bike orientation error relative to the ground surface normal/tangent (radians).
## - normal_speed_mps: impact speed INTO the ground along the ground's normal (m/s, positive downward).
##   Do not pass total forward speed.
## - air_time_left_est: estimated seconds until touchdown (< 0 when unknown).
## - crashed: true when the bike physics already crashed this step.
## Returns a landing/crash outcome Dictionary when touching down after a trick or losing pending points to a crash, else {}.
func step(dt: float, airborne: bool, holding_trick: bool, direction: Vector2,
		air_time_left_est: float, assist_enabled: bool, bike_mass_kg: float,
		pitch_rad: float, roll_rad: float, yaw_err_rad: float, normal_speed_mps: float,
		crashed: bool, jump_id: StringName = &"") -> Dictionary:
	var step_dt: float = maxf(dt, 0.0)
	_current_mass_kg = maxf(bike_mass_kg, 40.0)
	var impact_speed_mps: float = maxf(normal_speed_mps, 0.0)

	if crashed:
		if _was_airborne or phase != Phase.IDLE or not _jump_tricks.is_empty():
			var crash_out: Dictionary = _finish_jump(true, pitch_rad, roll_rad, yaw_err_rad, impact_speed_mps, &"crashed")
			_clear_active_jump()
			_clear_pending()
			_was_airborne = false
			last_outcome = crash_out
			return crash_out
		if pending_score > 0:
			var lost_out: Dictionary = {
				&"event": &"crashed",
				&"grade": LandingGrade.CRASH,
				&"grade_name": grade_name(LandingGrade.CRASH),
				&"reason": &"post_land_crash",
				&"tricks": _pending_tricks.duplicate(),
				&"combo_count": _pending_tricks.size(),
				&"combo_multiplier": 1.0,
				&"points": 0,
				&"lost_points": pending_score,
				&"shaken": 0.0,
				&"score_lost": true,
				&"used_assist": false,
				&"unreturned": 0.0,
			}
			_clear_pending()
			_clear_active_jump()
			_was_airborne = false
			last_outcome = lost_out
			return lost_out
		_clear_active_jump()
		_was_airborne = false
		return {}

	if airborne:
		if not _was_airborne:
			_bank_pending()
			_clear_active_jump()
			warning = &""
			_was_airborne = true
			_current_jump_id = jump_id
		total_air_time += step_dt
		_step_air(step_dt, holding_trick, direction, air_time_left_est, assist_enabled)
		return {}

	if _was_airborne:
		var outcome: Dictionary = _finish_jump(false, pitch_rad, roll_rad, yaw_err_rad, impact_speed_mps, &"")
		_clear_active_jump()
		warning = &""
		_was_airborne = false
		if not outcome.is_empty():
			last_outcome = outcome
		return outcome

	# Tick down the post-landing crash window; points are banked once the rider stays upright.
	if pending_score > 0:
		pending_time_left = maxf(pending_time_left - step_dt, 0.0)
		if pending_time_left <= 0.0:
			_bank_pending()

	# Defensive: guarantee grounded idle can never retain an active trick.
	if phase != Phase.IDLE or active_trick != null:
		_clear_active_jump()
	return {}


## Applies trick landing instability through the existing Balance interface.
## Never forces a crash: Bike physics decides whether shaken causes a fall.
## Returns the shaken level requested by this outcome (0.0 when none).
func apply_landing_to_balance(balance: Balance, outcome: Dictionary) -> float:
	if balance == null or outcome.is_empty():
		return 0.0
	var shaken_add: float = clampf(float(outcome.get(&"shaken", 0.0)), 0.0, 1.0)
	if shaken_add > 0.0:
		balance.shaken = maxf(balance.shaken, shaken_add)
	return shaken_add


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
		&"combo_count": _preview_combo_count(),
		&"combo_multiplier": _preview_combo_multiplier(),
		&"pending_score": pending_score,
		&"pending_time_left": pending_time_left,
		&"banked_score": banked_score,
		&"warning": warning,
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
				if assist_enabled and air_time_left_est >= 0.0 and air_time_left_est < picked.min_air_time:
					warning = &"air_too_short"
					return
				warning = &""
				active_trick = picked
				phase = Phase.OUT
				progress = 0.0
				hold_time = 0.0
		else:
			warning = &""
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
	_jump_trick_counts[active_trick.id] = int(_jump_trick_counts.get(active_trick.id, 0)) + 1
	_jump_raw_points += raw


func _score_trick(def: TrickDef, held_s: float) -> float:
	if def == null or held_s <= 0.005:
		return 0.0
	var repeat_index: int = int(_trick_counts.get(def.id, 0)) + int(_jump_trick_counts.get(def.id, 0))
	var repeat_factor: float = maxf(pow(REPEAT_DECAY, float(repeat_index)), MIN_REPEAT_FACTOR)
	var hold_ramp: float = clampf(held_s / BASE_HOLD_RAMP_S, 0.0, 1.0)
	var mass_ratio: float = clampf((_current_mass_kg - REFERENCE_MASS_KG) / REFERENCE_MASS_KG, 0.0, MAX_WEIGHT_BONUS_SCALE)
	var weight_bonus: float = 1.0 + def.bike_weight_bonus * mass_ratio
	var raw: float = (def.base_points * hold_ramp + def.points_per_second * held_s) * repeat_factor * weight_bonus
	return raw


func _combo_multiplier() -> float:
	var unique_count: int = _jump_unique.size()
	if unique_count <= 1:
		return 1.0
	return 1.0 + float(unique_count - 1) * COMBO_STEP_BONUS


func _preview_combo_count() -> int:
	var unique_count: int = _jump_unique.size()
	if active_trick != null and not _jump_unique.has(active_trick.id) and hold_time > 0.005:
		unique_count += 1
	return unique_count


func _preview_combo_multiplier() -> float:
	var unique_count: int = _preview_combo_count()
	if unique_count <= 1:
		return 1.0
	return 1.0 + float(unique_count - 1) * COMBO_STEP_BONUS


func _current_jump_total_preview() -> float:
	var total: float = _jump_raw_points
	if active_trick != null and hold_time > 0.005:
		total += _score_trick(active_trick, hold_time)
	var mult: float = _preview_combo_multiplier()
	if _jump_used_assist:
		mult *= ASSIST_SCORE_FACTOR
	return total * mult


func _finish_jump(already_crashed: bool, pitch_rad: float, roll_rad: float,
		yaw_err_rad: float, normal_speed_mps: float, forced_reason: StringName) -> Dictionary:
	# If landing while still holding/mid-return, measure how far from home the rider was.
	var unreturned: float = 0.0
	var late_reason: StringName = &""
	if phase == Phase.OUT or phase == Phase.HOLD:
		unreturned = progress
		late_reason = &"late_release" if unreturned >= 0.45 else &"late_release_partial"
		if hold_time > 0.005:
			_commit_active_trick()
	elif phase == Phase.BACK:
		unreturned = progress
		late_reason = &"incomplete_return" if unreturned > 0.55 else (&"late_return" if unreturned > 0.20 else &"")
		if hold_time > 0.005:
			_commit_active_trick()

	# A jump without a trick (and not crashed by physics) has zero effect on the bike.
	if _jump_tricks.is_empty() and unreturned < 0.05 and not already_crashed:
		return {}

	var pitch_deg: float = absf(rad_to_deg(pitch_rad))
	var roll_deg: float = absf(rad_to_deg(roll_rad))
	var yaw_deg: float = absf(rad_to_deg(yaw_err_rad))

	var grade: LandingGrade = LandingGrade.CLEAN
	var reason: StringName = forced_reason
	var score_lost: bool = false

	if already_crashed:
		grade = LandingGrade.CRASH
		score_lost = true
		if reason == &"":
			reason = &"crashed"
	elif unreturned >= 0.50:
		# Too far off the bike at touchdown: trick is lost and Balance.shaken spikes,
		# but physics (not TrickEngine) decides whether the rider goes down.
		grade = LandingGrade.HARD
		score_lost = true
		reason = late_reason if late_reason != &"" else &"late_release"
	elif unreturned >= 0.20:
		grade = LandingGrade.HARD
		reason = late_reason if late_reason != &"" else &"late_release_partial"
	elif pitch_deg >= SKETCHY_PITCH_DEG or roll_deg >= SKETCHY_ROLL_DEG or yaw_deg >= SKETCHY_YAW_DEG \
			or normal_speed_mps >= HARD_NORMAL_SPEED_MPS:
		grade = LandingGrade.HARD
		reason = &"hard_landing"
	elif unreturned >= 0.05 or pitch_deg >= GOOD_PITCH_DEG or roll_deg >= GOOD_ROLL_DEG or yaw_deg >= GOOD_YAW_DEG \
			or normal_speed_mps >= SKETCHY_NORMAL_SPEED_MPS:
		grade = LandingGrade.SKETCHY
		reason = &"sketchy"
	elif pitch_deg >= CLEAN_PITCH_DEG or roll_deg >= CLEAN_ROLL_DEG or yaw_deg >= CLEAN_YAW_DEG \
			or normal_speed_mps >= GOOD_NORMAL_SPEED_MPS:
		grade = LandingGrade.GOOD
		reason = &"good"
	else:
		grade = LandingGrade.CLEAN
		reason = &"clean"

	var quality_mult: float = 1.0
	var shaken: float = 0.0
	match grade:
		LandingGrade.CLEAN:
			quality_mult = 1.2
			shaken = 0.0
		LandingGrade.GOOD:
			quality_mult = 1.0
			shaken = 0.12
		LandingGrade.SKETCHY:
			quality_mult = 0.75
			shaken = 0.40
		LandingGrade.HARD:
			quality_mult = 0.5
			shaken = 0.75
		LandingGrade.CRASH:
			quality_mult = 0.0
			shaken = 1.0

	if not already_crashed:
		if unreturned >= 0.05:
			shaken = maxf(shaken, clampf(0.20 + 0.80 * unreturned, 0.0, 1.0))
		if normal_speed_mps >= SEVERE_NORMAL_SPEED_MPS or pitch_deg >= HARD_PITCH_DEG \
				or roll_deg >= HARD_ROLL_DEG or yaw_deg >= HARD_YAW_DEG:
			shaken = maxf(shaken, 0.95)

	var jump_factor: float = 1.0
	if _current_jump_id != &"":
		var jcount: int = int(_jump_counts.get(_current_jump_id, 0))
		jump_factor = maxf(pow(JUMP_REPEAT_DECAY, float(jcount)), MIN_JUMP_FACTOR)

	var assist_factor: float = ASSIST_SCORE_FACTOR if _jump_used_assist else 1.0
	var raw_lost: int = roundi(_jump_raw_points * _combo_multiplier())
	var points_awarded: int = 0
	if not score_lost and not _jump_tricks.is_empty():
		points_awarded = roundi(_jump_raw_points * _combo_multiplier() * quality_mult * jump_factor * assist_factor)
		pending_score = points_awarded
		pending_time_left = POST_LAND_HOLD_S
		_pending_tricks = _jump_tricks.duplicate()
		_pending_jump_id = _current_jump_id

	return {
		&"event": &"crashed" if already_crashed else &"landed",
		&"grade": grade,
		&"grade_name": grade_name(grade),
		&"reason": reason,
		&"tricks": _jump_tricks.duplicate(),
		&"combo_count": _jump_unique.size(),
		&"combo_multiplier": _combo_multiplier(),
		&"points": points_awarded,
		&"lost_points": raw_lost if score_lost else 0,
		&"shaken": shaken,
		&"score_lost": score_lost,
		&"used_assist": _jump_used_assist,
		&"unreturned": unreturned,
	}


func _bank_pending() -> void:
	if pending_score <= 0:
		_clear_pending()
		return
	banked_score += pending_score
	for tid: StringName in _pending_tricks:
		_trick_counts[tid] = int(_trick_counts.get(tid, 0)) + 1
	if _pending_jump_id != &"":
		_jump_counts[_pending_jump_id] = int(_jump_counts.get(_pending_jump_id, 0)) + 1
	_clear_pending()


func _clear_pending() -> void:
	pending_score = 0
	pending_time_left = 0.0
	_pending_tricks.clear()
	_pending_jump_id = &""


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
	_jump_trick_counts.clear()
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
