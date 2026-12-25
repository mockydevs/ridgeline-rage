class_name WeaponController
extends Node3D
## Drop-in orchestrator tying WeaponLoadout, WeaponState, Ballistics, WeaponAudio, and WeaponEffects
## into one reusable node for FootMode, guards, and police.
## Works inside a scene tree or headless/detached for unit testing.

signal fired(shot: Dictionary)
signal hit(target: Object, damage: float, zone: WeaponDef.HitZone, info: Dictionary)
signal dry_fired(weapon_id: StringName)
signal reloaded(weapon_id: StringName, reserve_left: int)
signal weapon_changed(weapon_id: StringName)
signal mode_changed(mode: int)
signal hud_changed(snapshot: Dictionary)

@export var owner_node: Node3D
@export var hit_mask: int = 3 ## layer 1 ground/walls + layer 2 actors
@export var apply_damage: bool = true
@export var play_audio: bool = true
@export var play_effects: bool = true

var loadout := WeaponLoadout.new()
var audio := WeaponAudio.new()
var effects := WeaponEffects.new()
var rng := RandomNumberGenerator.new()

var material_of: Callable = Callable() ## (collider, hit_dict) -> StringName
var armor_of: Callable = Callable() ## (collider) -> float 0..0.9

var _was_reloading: bool = false
var _last_hud_key: String = ""
var _initialized: bool = false


func _ready() -> void:
	rng.randomize()
	_ensure_children()
	_emit_hud(true)


func _ensure_children() -> void:
	if _initialized:
		return
	_initialized = true
	audio.name = "WeaponAudio"
	effects.name = "WeaponEffects"
	if audio.get_parent() == null:
		add_child(audio)
	if effects.get_parent() == null:
		add_child(effects)


func _process(delta: float) -> void:
	step(delta)


func active_state() -> WeaponState:
	return loadout.active()


func active_def() -> WeaponDef:
	var st: WeaponState = loadout.active()
	return st.def if st != null else null


func set_stance(aiming: bool, crouching: bool, speed_mps: float) -> void:
	var st: WeaponState = loadout.active()
	if st == null:
		return
	st.aiming = aiming
	st.crouching = crouching
	st.speed_mps = maxf(speed_mps if is_finite(speed_mps) else 0.0, 0.0)


func select_weapon(id: StringName) -> bool:
	var prev: StringName = loadout.active_id
	if not loadout.select(id):
		return false
	if loadout.active_id != prev:
		_was_reloading = false
		weapon_changed.emit(loadout.active_id)
		_emit_hud(true)
	return true


func select_slot(slot: int) -> StringName:
	var prev: StringName = loadout.active_id
	var chosen: StringName = loadout.select_slot(slot)
	if chosen != &"" and chosen != prev:
		_was_reloading = false
		weapon_changed.emit(chosen)
		_emit_hud(true)
	return chosen


func cycle_mode() -> int:
	var st: WeaponState = loadout.active()
	if st == null:
		return WeaponDef.Mode.MELEE
	var before: int = st.current_mode()
	var after: int = st.cycle_fire_mode()
	if after != before:
		mode_changed.emit(after)
		_emit_hud(true)
	return after


func reload() -> bool:
	var st: WeaponState = loadout.active()
	if st == null or st.def == null:
		return false
	if not loadout.reload_active():
		return false
	_was_reloading = true
	if play_audio:
		audio.play_reload(st.def, _sound_origin())
	reloaded.emit(st.def.id, loadout.reserve_for(st.def.ammo_kind))
	_emit_hud(true)
	return true


func wants_burst_shot() -> bool:
	var st: WeaponState = loadout.active()
	return st != null and st.burst_remaining > 0 and st.can_fire()


## Fires or swings the active weapon from `origin` along `direction`.
## Enforces semi/pump/bolt/break requiring `trigger_just_pressed`, while AUTO and queued bursts fire on hold.
func fire(origin: Vector3, direction: Vector3, trigger_just_pressed: bool = true) -> Dictionary:
	_ensure_children()
	var st: WeaponState = loadout.active()
	if st == null or st.def == null:
		return {"ok": false}
	var def: WeaponDef = st.def
	var mode: int = st.current_mode()
	var allowed_by_trigger: bool = trigger_just_pressed or mode == WeaponDef.Mode.AUTO or st.burst_remaining > 0
	if not allowed_by_trigger:
		return {"ok": false}

	if st.draw_remaining_s > 0.0 or st.cooldown_s > 0.0:
		return {"ok": false}
	if def.mag_capacity > 0 and st.total_rounds() <= 0 and not (st.is_reloading and def.shell_by_shell):
		if trigger_just_pressed:
			if play_audio:
				audio.play_dry_fire(origin)
			dry_fired.emit(def.id)
		return {"ok": false, "reason": &"empty"}

	var shot: Dictionary = st.try_fire(rng, origin, direction)
	if not bool(shot.get("ok", false)):
		return shot

	if play_audio:
		audio.play_fire(def, origin)
		if mode == WeaponDef.Mode.BOLT and st.total_rounds() > 0:
			audio.play_bolt(origin)
		elif mode == WeaponDef.Mode.PUMP and st.total_rounds() > 0:
			audio.play_reload(def, origin)
	if play_effects:
		effects.spawn_muzzle(def, origin, direction, shot)

	if not def.is_melee():
		_resolve_projectiles(def, origin, shot["rays"] as Array[Vector3])
	else:
		_resolve_melee(def, origin, direction)

	fired.emit(shot)
	_emit_hud(true)
	return shot


func step(delta: float) -> void:
	_ensure_children()
	var dt: float = maxf(delta if is_finite(delta) else 0.0, 0.0)
	var st: WeaponState = loadout.active()
	var reloading_before: bool = st.is_reloading if st != null else false
	loadout.step(dt)
	if play_effects:
		effects.step(dt)
	var reloading_after: bool = st.is_reloading if st != null else false
	if (reloading_before or _was_reloading) and not reloading_after and st != null and st.def != null:
		_was_reloading = false
		reloaded.emit(st.def.id, loadout.reserve_for(st.def.ammo_kind))
	_emit_hud(false)


func hud_snapshot() -> Dictionary:
	var st: WeaponState = loadout.active()
	if st == null or st.def == null:
		return {}
	var snap: Dictionary = st.snapshot()
	snap["reserve"] = loadout.reserve_for(st.def.ammo_kind)
	snap["bought"] = loadout.is_bought(st.def.id)
	snap["burst_remaining"] = st.burst_remaining
	snap["recoil_pitch_deg"] = effects.kick.pitch_deg
	snap["recoil_yaw_deg"] = effects.kick.yaw_deg
	snap["role"] = st.def.role
	snap["where_from"] = st.def.where_from
	snap["owned_slots"] = _owned_slots()
	return snap


func _owned_slots() -> PackedInt32Array:
	var present := PackedInt32Array()
	for slot: int in range(1, 5):
		for def: WeaponDef in WeaponCatalog.by_slot(slot):
			if loadout.has_weapon(def.id):
				present.append(slot)
				break
	return present


func _sound_origin() -> Vector3:
	if is_instance_valid(owner_node) and owner_node.is_inside_tree():
		return owner_node.global_position + Vector3.UP * 1.4
	return global_position if is_inside_tree() else position


func _resolve_projectiles(def: WeaponDef, origin: Vector3, rays: Array[Vector3]) -> void:
	var space: PhysicsDirectSpaceState3D = _space()
	var exclude: Array[RID] = _exclude_rids()
	var is_flare: bool = def.id == &"flare_pistol"
	for ray_dir: Vector3 in rays:
		var end_pos: Vector3 = origin + ray_dir * def.effective_range_m
		if space != null:
			var hits: Array[Dictionary] = Ballistics.trace_shot(space, def, origin, ray_dir, hit_mask, exclude, material_of)
			if not hits.is_empty():
				end_pos = hits[hits.size() - 1]["position"] as Vector3
			for info: Dictionary in hits:
				var collider: Object = info["collider"]
				var mat: StringName = info["material"] as StringName
				var hit_pos: Vector3 = info["position"] as Vector3
				var hit_normal: Vector3 = info["normal"] as Vector3
				if play_effects:
					effects.spawn_impact(hit_pos, hit_normal, mat)
				if play_audio:
					audio.play_impact(mat, hit_pos)
				var armor: float = 0.0
				if armor_of.is_valid():
					var raw_armor: Variant = armor_of.call(collider)
					if raw_armor is float or raw_armor is int:
						armor = float(raw_armor)
				var zone: WeaponDef.HitZone = info["zone"] as WeaponDef.HitZone
				var dmg: float = Ballistics.damage_at(def, float(info["distance_m"]), zone, armor, float(info["energy_share"]))
				_deliver_hit(collider, dmg, zone, info)
		if play_effects:
			effects.spawn_tracer(origin, end_pos, is_flare)


func _resolve_melee(def: WeaponDef, origin: Vector3, direction: Vector3) -> void:
	var space: PhysicsDirectSpaceState3D = _space()
	if space == null:
		return
	var dir: Vector3 = direction.normalized() if direction.length_squared() > 1e-8 else Vector3.FORWARD
	var ball := SphereShape3D.new()
	ball.radius = def.reach_m
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.transform.origin = origin
	query.collision_mask = hit_mask
	query.exclude = _exclude_rids()
	var best: Object = null
	var best_pos: Vector3 = origin
	var nearest: float = INF
	for found: Dictionary in space.intersect_shape(query, 16):
		var target := found.get("collider") as Node3D
		if target == null or not (&"vitals" in target):
			continue
		var v: Variant = target.get(&"vitals")
		if not (v is Vitals) or (v as Vitals).is_down():
			continue
		var way := Vector3(target.global_position.x - origin.x, 0.0, target.global_position.z - origin.z)
		var dist: float = way.length()
		if dist > 0.05 and way.angle_to(Vector3(dir.x, 0.0, dir.z)) > def.half_angle_rad:
			continue
		if dist < nearest:
			nearest = dist
			best = target
			best_pos = Vector3(target.global_position.x, origin.y, target.global_position.z)
	if best == null:
		return
	var info := {"collider": best, "position": best_pos, "normal": -dir, "distance_m": nearest,
		"zone": WeaponDef.HitZone.TORSO, "energy_share": 1.0, "material": &"flesh"}
	if play_effects:
		effects.spawn_impact(best_pos, -dir, &"flesh")
	_deliver_hit(best, def.damage, WeaponDef.HitZone.TORSO, info)


func _deliver_hit(collider: Object, dmg: float, zone: WeaponDef.HitZone, info: Dictionary) -> void:
	if dmg <= 0.0 or collider == null:
		return
	if apply_damage and (&"vitals" in collider):
		var v: Variant = collider.get(&"vitals")
		if v is Vitals and not (v as Vitals).is_down():
			(v as Vitals).hit(dmg, owner_node)
	hit.emit(collider, dmg, zone, info)


func _space() -> PhysicsDirectSpaceState3D:
	if not is_inside_tree() or get_world_3d() == null:
		return null
	return get_world_3d().direct_space_state


func _exclude_rids() -> Array[RID]:
	var out: Array[RID] = []
	if is_instance_valid(owner_node) and owner_node is CollisionObject3D:
		out.append((owner_node as CollisionObject3D).get_rid())
	return out


func _emit_hud(force: bool) -> void:
	var snap: Dictionary = hud_snapshot()
	if snap.is_empty():
		return
	var key: String = "%s|%d|%d|%d|%.1f|%.2f" % [
		snap["id"], snap["loaded"], snap["reserve"], snap["mode"],
		snap["spread_deg"], snap["reload_share"],
	]
	if force or key != _last_hud_key:
		_last_hud_key = key
		hud_changed.emit(snap)
