class_name WeaponState
extends RefCounted
## Live state of one carried weapon instance (ammo, chamber, mode, reload, recoil, spread bloom).
## Scene-tree free: FootMode, guards, and police step it with delta and consume shot dicts.

var def: WeaponDef
var mag_rounds: int = 0
var chambered: bool = false
var fire_mode_index: int = 0
var cooldown_s: float = 0.0
var reload_remaining_s: float = 0.0
var reload_total_s: float = 0.0
var draw_remaining_s: float = 0.0
var burst_remaining: int = 0
var spread_bloom_deg: float = 0.0
var recoil_pitch_deg: float = 0.0
var recoil_yaw_deg: float = 0.0
var aiming: bool = false
var crouching: bool = false
var speed_mps: float = 0.0
var durability: float = 1.0
var is_reloading: bool = false
var reloading_empty: bool = false


func _init(weapon_def: WeaponDef = null, fill_loaded: bool = true) -> void:
	def = weapon_def
	if def != null and fill_loaded and def.mag_capacity > 0:
		mag_rounds = def.mag_capacity
		chambered = def.chamber_round
	else:
		mag_rounds = 0
		chambered = false


func total_rounds() -> int:
	if def == null or def.mag_capacity <= 0:
		return 0
	return mag_rounds + (1 if chambered else 0)


func current_mode() -> int:
	if def == null or def.fire_modes.is_empty():
		return WeaponDef.Mode.MELEE
	return def.fire_modes[clampi(fire_mode_index, 0, def.fire_modes.size() - 1)]


func cycle_fire_mode() -> int:
	if def == null or def.fire_modes.size() <= 1:
		return current_mode()
	fire_mode_index = (fire_mode_index + 1) % def.fire_modes.size()
	burst_remaining = 0
	return current_mode()


func start_draw() -> void:
	if def == null:
		return
	cancel_reload()
	burst_remaining = 0
	draw_remaining_s = maxf(def.draw_time_s, 0.0)
	cooldown_s = 0.0


func can_fire() -> bool:
	if def == null or draw_remaining_s > 0.0 or cooldown_s > 0.0:
		return false
	if is_reloading:
		# Shell-by-shell weapons (shotguns) can interrupt reload as soon as a round is ready.
		if def.shell_by_shell and total_rounds() > 0:
			return true
		return false
	if def.mag_capacity > 0 and total_rounds() <= 0:
		return false
	return true


## Active spread half-angle in degrees combining stance, movement, and sustained-fire bloom.
func current_spread_deg() -> float:
	if def == null:
		return 0.0
	var base: float = def.spread_ads_deg if aiming else def.spread_hip_deg
	if crouching:
		base *= def.spread_crouch_mult
	var spd: float = maxf(speed_mps if is_finite(speed_mps) else 0.0, 0.0)
	var move_share: float = clampf(spd / 2.5, 0.0, 1.0)
	var run_share: float = clampf((spd - 2.8) / 2.7, 0.0, 1.0)
	return maxf(base + def.spread_move_add_deg * move_share + def.spread_run_add_deg * run_share + spread_bloom_deg, 0.0)


## Attempts one shot or melee swing. Returns a structured dictionary with "ok" plus rays/acoustics.
func try_fire(rng: RandomNumberGenerator, origin: Vector3, aim_dir: Vector3) -> Dictionary:
	if not can_fire():
		return {"ok": false}
	if is_reloading and def.shell_by_shell and total_rounds() > 0:
		cancel_reload()

	var mode: int = current_mode()
	var consumed: int = 0
	if def.mag_capacity > 0:
		if chambered:
			chambered = false
			if mag_rounds > 0:
				mag_rounds -= 1
				chambered = true
		elif mag_rounds > 0:
			mag_rounds -= 1
		consumed = 1

	var dir: Vector3 = aim_dir.normalized() if aim_dir.length_squared() > 1e-8 else Vector3.FORWARD
	var spread: float = current_spread_deg()
	var pellets: int = maxi(def.pellets, 1)
	var rays: Array[Vector3] = []
	for i: int in pellets:
		rays.append(_cone_ray(rng, dir, spread))

	cooldown_s = def.shot_interval_s(mode)
	if mode == WeaponDef.Mode.BURST and burst_remaining == 0 and def.burst_count > 1:
		burst_remaining = mini(def.burst_count - 1, total_rounds())
	elif burst_remaining > 0:
		burst_remaining -= 1

	var pitch_kick: float = def.recoil_pitch_deg * (0.72 if crouching else 1.0) * (0.85 if aiming else 1.0)
	var yaw_span: float = def.recoil_yaw_deg * (0.75 if crouching else 1.0)
	var yaw_kick: float = rng.randf_range(-yaw_span, yaw_span) if rng != null and yaw_span > 0.0 else 0.0
	recoil_pitch_deg = minf(recoil_pitch_deg + pitch_kick, 18.0)
	recoil_yaw_deg = clampf(recoil_yaw_deg + yaw_kick, -12.0, 12.0)
	spread_bloom_deg = minf(spread_bloom_deg + def.spread_bloom_deg, def.spread_bloom_max_deg)

	return {
		"ok": true,
		"weapon_id": def.id,
		"mode": mode,
		"origin": origin,
		"pellets": pellets,
		"rays": rays,
		"spread_deg": spread,
		"muzzle_velocity_mps": def.muzzle_velocity_mps,
		"audible_radius_m": def.audible_radius_m,
		"recoil_pitch_deg": pitch_kick,
		"recoil_yaw_deg": yaw_kick,
		"ammo_consumed": consumed,
		"is_melee": def.is_melee(),
		"is_bladed": def.is_bladed,
		"is_lethal": def.is_lethal,
		"wanted_weight": def.wanted_weight,
	}


## Starts reloading from `reserve_rounds`. True if reload started.
func start_reload(reserve_rounds: int) -> bool:
	if def == null or def.mag_capacity <= 0 or is_reloading or reserve_rounds <= 0:
		return false
	var target: int = def.max_loaded_rounds()
	# Tactical reload can top up to mag + 1 only if a round is already chambered.
	if def.chamber_round and not chambered and total_rounds() == 0:
		target = def.mag_capacity
	if total_rounds() >= target:
		return false
	reloading_empty = total_rounds() == 0
	is_reloading = true
	burst_remaining = 0
	reload_total_s = def.reload_empty_s if reloading_empty else def.reload_tactical_s
	reload_remaining_s = maxf(reload_total_s, 0.05)
	return true


func cancel_reload() -> void:
	is_reloading = false
	reloading_empty = false
	reload_remaining_s = 0.0
	reload_total_s = 0.0


## Advances timers, recoil/bloom recovery, and completes reloads. Returns ammo consumed from reserve.
func step(delta: float, reserve_rounds: int = 0) -> int:
	var dt: float = maxf(delta if is_finite(delta) else 0.0, 0.0)
	if def == null or dt <= 0.0:
		return 0
	draw_remaining_s = maxf(draw_remaining_s - dt, 0.0)
	cooldown_s = maxf(cooldown_s - dt, 0.0)
	spread_bloom_deg = maxf(spread_bloom_deg - def.spread_recover_deg_s * dt, 0.0)
	recoil_pitch_deg = move_toward(recoil_pitch_deg, 0.0, def.recoil_recover_deg_s * dt)
	recoil_yaw_deg = move_toward(recoil_yaw_deg, 0.0, def.recoil_recover_deg_s * dt)

	if not is_reloading:
		return 0
	reload_remaining_s -= dt
	if reload_remaining_s > 0.0:
		return 0

	if def.shell_by_shell:
		if reserve_rounds <= 0:
			cancel_reload()
			return 0
		if def.chamber_round and not chambered:
			chambered = true
		else:
			mag_rounds = mini(mag_rounds + 1, def.mag_capacity)
		var used: int = 1
		var still_room: bool = total_rounds() < (def.max_loaded_rounds() if def.chamber_round and chambered else def.mag_capacity)
		if still_room and reserve_rounds - used > 0:
			reloading_empty = false
			reload_total_s = maxf(def.reload_tactical_s, 0.05)
			reload_remaining_s = reload_total_s
		else:
			cancel_reload()
		return used

	var room: int = maxi(def.mag_capacity - mag_rounds, 0)
	var take: int = mini(room, maxi(reserve_rounds, 0))
	mag_rounds += take
	if reloading_empty and def.chamber_round and mag_rounds > 0:
		mag_rounds -= 1
		chambered = true
	cancel_reload()
	return take


func snapshot() -> Dictionary:
	if def == null:
		return {}
	return {
		"id": def.id,
		"name": def.display_name,
		"slot": def.slot,
		"mode": current_mode(),
		"loaded": total_rounds(),
		"mag_capacity": def.mag_capacity,
		"chambered": chambered,
		"ammo_kind": def.ammo_kind,
		"reloading": is_reloading,
		"reload_share": 1.0 - clampf(reload_remaining_s / maxf(reload_total_s, 0.001), 0.0, 1.0) if is_reloading else 0.0,
		"spread_deg": current_spread_deg(),
		"is_suppressed": def.is_suppressed,
		"is_lethal": def.is_lethal,
	}


static func _cone_ray(rng: RandomNumberGenerator, dir: Vector3, spread_deg: float) -> Vector3:
	if rng == null or spread_deg <= 0.001:
		return dir
	var up_ref: Vector3 = Vector3.UP if absf(dir.y) < 0.98 else Vector3.RIGHT
	var right: Vector3 = dir.cross(up_ref).normalized()
	var up: Vector3 = right.cross(dir).normalized()
	var angle: float = rng.randf_range(0.0, TAU)
	var radius: float = tan(deg_to_rad(spread_deg)) * sqrt(rng.randf())
	return (dir + (right * cos(angle) + up * sin(angle)) * radius).normalized()
