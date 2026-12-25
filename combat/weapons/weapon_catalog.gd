class_name WeaponCatalog
extends RefCounted
## Full catalog of weapons and tactical tools supporting the Kenya open-world story.
## Invented names only; baselines match FIGHTING.md (fists 12, stick/panga 34, pistol 25, rifle 30, shotgun 9x8).
## All stats are calibrated for realistic range, velocity, drop, recoil, sound radius, reload, and penetration.

const DEFAULT_AMMO_CAPS: Dictionary[StringName, int] = {
	&"9mm": 180,
	&"12ga": 48,
	&"5.56mm": 180,
	&"7.62mm": 60,
	&"flare": 6,
	&"pepper": 12,
	&"charge": 16,
}

static var _cache: Dictionary[StringName, WeaponDef] = {}
static var _order: Array[StringName] = []


static func all() -> Array[WeaponDef]:
	_ensure_built()
	var out: Array[WeaponDef] = []
	for id: StringName in _order:
		out.append(_cache[id])
	return out


static func ids() -> Array[StringName]:
	_ensure_built()
	return _order.duplicate()


static func has(id: StringName) -> bool:
	_ensure_built()
	return _cache.has(id)


static func lookup(id: StringName) -> WeaponDef:
	_ensure_built()
	return _cache.get(id) as WeaponDef


static func by_slot(slot: int) -> Array[WeaponDef]:
	_ensure_built()
	var out: Array[WeaponDef] = []
	for id: StringName in _order:
		var def: WeaponDef = _cache[id]
		if def.slot == slot:
			out.append(def)
	return out


static func by_category(category: WeaponDef.Category) -> Array[WeaponDef]:
	_ensure_built()
	var out: Array[WeaponDef] = []
	for id: StringName in _order:
		var def: WeaponDef = _cache[id]
		if def.category == category:
			out.append(def)
	return out


static func for_ammo(ammo_kind: StringName) -> Array[WeaponDef]:
	_ensure_built()
	var out: Array[WeaponDef] = []
	for id: StringName in _order:
		var def: WeaponDef = _cache[id]
		if def.ammo_kind == ammo_kind:
			out.append(def)
	return out


static func ammo_cap(ammo_kind: StringName) -> int:
	return DEFAULT_AMMO_CAPS.get(ammo_kind, 0)


static func _ensure_built() -> void:
	if not _cache.is_empty():
		return
	for def: WeaponDef in _build_all():
		_cache[def.id] = def
		_order.append(def.id)


static func _register_melee(
	id: StringName,
	display_name: String,
	role: String,
	where_from: String,
	story_context: String,
	mass_kg: float,
	length_m: float,
	concealable: bool,
	wanted_weight: float,
	is_bladed: bool,
	wound_depth: float,
	wind_s: float,
	strike_s: float,
	land_share: float,
	recover_s: float,
	reach_m: float,
	half_angle_rad: float,
	damage: float,
	stagger_impulse_ns: float,
	stamina_cost: float,
	audible_radius_m: float,
	draw_time_s: float,
	move_speed_mult: float
) -> WeaponDef:
	var w := WeaponDef.new()
	w.id = id
	w.display_name = display_name
	w.category = WeaponDef.Category.MELEE
	w.slot = 1
	w.role = role
	w.where_from = where_from
	w.story_context = story_context
	w.mass_kg = mass_kg
	w.length_m = length_m
	w.concealable = concealable
	w.wanted_weight = wanted_weight
	w.is_lethal = true
	w.is_bladed = is_bladed
	w.fire_modes = PackedInt32Array([WeaponDef.Mode.MELEE])
	w.wind_s = wind_s
	w.strike_s = strike_s
	w.land_share = land_share
	w.recover_s = recover_s
	w.reach_m = reach_m
	w.half_angle_rad = half_angle_rad
	w.damage = damage
	w.stagger_impulse_ns = stagger_impulse_ns
	w.stamina_cost = stamina_cost
	w.wound_depth = wound_depth
	w.effective_range_m = reach_m
	w.max_range_m = reach_m
	w.falloff_start_m = reach_m
	w.falloff_end_m = reach_m
	w.min_damage_share = 1.0
	w.audible_radius_m = audible_radius_m
	w.draw_time_s = draw_time_s
	w.holster_time_s = draw_time_s * 0.8
	w.move_speed_mult = move_speed_mult
	return w


static func _build_all() -> Array[WeaponDef]:
	var list: Array[WeaponDef] = []

	# ── Slot 1: Melee (Streets, Markets, Farms, Stages, Workshops) ──────────────────────
	list.append(_register_melee(
		&"fists", "Bare Fists", "Unarmed brawling", "Always carried",
		"Everyday street scrapes, stage disagreements, and club brawls without escalating straight to steel.",
		0.0, 0.0, true, 0.6, false, 0.0,
		0.10, 0.12, 0.80, 0.28, 1.0, 0.75,
		12.0, 45.0, 6.0, 8.0, 0.10, 1.0
	))

	list.append(_register_melee(
		&"rungu", "Rungu Club", "Fast blunt control", "Market stalls, watchmen, rural homes",
		"Weighted hardwood knobkerrie carried by askaris and elders; breaks guards and knocks thugs down cleanly.",
		0.72, 0.50, false, 1.0, false, 0.0,
		0.15, 0.13, 0.74, 0.36, 1.15, 0.78,
		28.0, 115.0, 10.0, 12.0, 0.28, 0.99
	))

	list.append(_register_melee(
		&"bakora", "Hardwood Staff", "Long-reach blunt melee", "Herders, roadside stalls, boat landings",
		"Seasoned walking stick matching FIGHTING.md's stick; keeps hostile crowds, stray dogs, or club brawlers at bay.",
		1.05, 1.25, false, 0.9, false, 0.0,
		0.22, 0.16, 0.70, 0.45, 1.60, 0.72,
		34.0, 105.0, 13.0, 14.0, 0.36, 0.98
	))

	list.append(_register_melee(
		&"panga", "Panga Machete", "Edged brush & close-combat blade", "Farms, markets, Kisumu stalls",
		"Everyday farm tool carried openly on the hip; deep slashing wounds and high alarm weight when drawn in town.",
		0.68, 0.58, false, 1.6, true, 0.82,
		0.22, 0.16, 0.70, 0.45, 1.60, 0.82,
		34.0, 75.0, 12.0, 13.0, 0.32, 0.99
	))

	list.append(_register_melee(
		&"pipe_wrench", "Heavy Spanner", "Crushing garage tool", "Mechanic yards, Mai Mahiu workshops, depots",
		"Steel truck wrench improvised during garage ambushes; slow wind-up, short reach, massive stagger impact.",
		2.10, 0.46, false, 1.1, false, 0.0,
		0.30, 0.18, 0.72, 0.48, 0.95, 0.70,
		38.0, 135.0, 18.0, 18.0, 0.40, 0.96
	))

	# ── Slot 2: Less-Lethal & Sidearms (Security, Clubs, Police, Stealth) ───────────────
	var pepper := WeaponDef.new()
	pepper.id = &"pepper_spray"
	pepper.display_name = "Pepper Spray"
	pepper.category = WeaponDef.Category.LESS_LETHAL
	pepper.slot = 2
	pepper.role = "Non-lethal crowd & dog deterrent"
	pepper.where_from = "Shopkeepers, private guards, hiking kits"
	pepper.story_context = "Short aerosol burst that blinds and halts attackers without lethal force or severe police heat."
	pepper.mass_kg = 0.16
	pepper.length_m = 0.12
	pepper.concealable = true
	pepper.wanted_weight = 0.5
	pepper.is_lethal = false
	pepper.fire_modes = PackedInt32Array([WeaponDef.Mode.SEMI])
	pepper.rate_of_fire_rpm = 90.0
	pepper.ammo_kind = &"pepper"
	pepper.mag_capacity = 6
	pepper.chamber_round = false
	pepper.reload_tactical_s = 1.4
	pepper.reload_empty_s = 1.6
	pepper.damage = 4.0
	pepper.pellets = 1
	pepper.muzzle_velocity_mps = 18.0
	pepper.bullet_drag = 0.35
	pepper.gravity_scale = 0.15
	pepper.effective_range_m = 3.5
	pepper.max_range_m = 5.0
	pepper.falloff_start_m = 2.0
	pepper.falloff_end_m = 5.0
	pepper.min_damage_share = 0.2
	pepper.spread_hip_deg = 8.0
	pepper.spread_ads_deg = 5.5
	pepper.spread_move_add_deg = 2.0
	pepper.spread_run_add_deg = 4.0
	pepper.ads_time_s = 0.14
	pepper.draw_time_s = 0.22
	pepper.holster_time_s = 0.18
	pepper.audible_radius_m = 6.0
	pepper.stagger_impulse_ns = 35.0
	list.append(pepper)

	var baton := WeaponDef.new()
	baton.id = &"shock_baton"
	baton.display_name = "Stun Baton"
	baton.category = WeaponDef.Category.LESS_LETHAL
	baton.slot = 2
	baton.role = "Non-lethal incapacitating baton"
	baton.where_from = "Club bouncers, station security, VIP escorts"
	baton.story_context = "Short-range electric baton used to subdue troublemakers at clubs and rail checkpoints without killing."
	baton.mass_kg = 0.52
	baton.length_m = 0.42
	baton.concealable = true
	baton.wanted_weight = 0.8
	baton.is_lethal = false
	baton.fire_modes = PackedInt32Array([WeaponDef.Mode.MELEE])
	baton.wind_s = 0.14
	baton.strike_s = 0.12
	baton.land_share = 0.75
	baton.recover_s = 0.38
	baton.reach_m = 1.15
	baton.half_angle_rad = 0.72
	baton.ammo_kind = &"charge"
	baton.mag_capacity = 8
	baton.reload_tactical_s = 1.8
	baton.reload_empty_s = 2.0
	baton.damage = 16.0
	baton.stagger_impulse_ns = 140.0
	baton.stamina_cost = 9.0
	baton.effective_range_m = 1.15
	baton.max_range_m = 1.15
	baton.falloff_start_m = 1.15
	baton.falloff_end_m = 1.15
	baton.min_damage_share = 1.0
	baton.audible_radius_m = 10.0
	baton.draw_time_s = 0.25
	baton.holster_time_s = 0.20
	list.append(baton)

	var compact := WeaponDef.new()
	compact.id = &"compact_9mm"
	compact.display_name = "Makutano 9 Compact"
	compact.category = WeaponDef.Category.SIDEARM
	compact.slot = 2
	compact.role = "Concealed backup sidearm"
	compact.where_from = "Club back rooms, gloveboxes, street traders"
	compact.story_context = "Short-barrel pocket 9mm easy to hide in town; kicks sharper and drops off earlier than a full service frame."
	compact.mass_kg = 0.62
	compact.length_m = 0.165
	compact.concealable = true
	compact.wanted_weight = 2.0
	compact.fire_modes = PackedInt32Array([WeaponDef.Mode.SEMI])
	compact.rate_of_fire_rpm = 210.0
	compact.ammo_kind = &"9mm"
	compact.mag_capacity = 8
	compact.chamber_round = true
	compact.reload_tactical_s = 1.45
	compact.reload_empty_s = 1.95
	compact.damage = 21.0
	compact.muzzle_velocity_mps = 335.0
	compact.bullet_drag = 0.0022
	compact.effective_range_m = 25.0
	compact.max_range_m = 120.0
	compact.falloff_start_m = 14.0
	compact.falloff_end_m = 55.0
	compact.min_damage_share = 0.42
	compact.penetration = 0.26
	compact.armor_pen = 0.14
	compact.spread_hip_deg = 2.6
	compact.spread_ads_deg = 0.9
	compact.spread_move_add_deg = 1.4
	compact.spread_run_add_deg = 3.6
	compact.spread_bloom_deg = 0.95
	compact.spread_bloom_max_deg = 4.8
	compact.spread_recover_deg_s = 8.5
	compact.recoil_pitch_deg = 2.2
	compact.recoil_yaw_deg = 0.75
	compact.recoil_recover_deg_s = 11.0
	compact.ads_time_s = 0.18
	compact.draw_time_s = 0.28
	compact.holster_time_s = 0.22
	compact.audible_radius_m = 155.0
	list.append(compact)

	var pistol := WeaponDef.new()
	pistol.id = &"service_pistol"
	pistol.display_name = "Askari 9 Service"
	pistol.category = WeaponDef.Category.SIDEARM
	pistol.slot = 2
	pistol.role = "Balanced law-enforcement sidearm"
	pistol.where_from = "Police officers, island guards, supply crates"
	pistol.story_context = "Matches FIGHTING.md pistol (25 dmg, 12 rd, 3/s, 40 m). Standard duty sidearm across towns and the island base."
	pistol.mass_kg = 0.92
	pistol.length_m = 0.205
	pistol.concealable = true
	pistol.wanted_weight = 2.2
	pistol.fire_modes = PackedInt32Array([WeaponDef.Mode.SEMI])
	pistol.rate_of_fire_rpm = 180.0
	pistol.ammo_kind = &"9mm"
	pistol.mag_capacity = 12
	pistol.chamber_round = true
	pistol.reload_tactical_s = 1.55
	pistol.reload_empty_s = 2.10
	pistol.damage = 25.0
	pistol.muzzle_velocity_mps = 365.0
	pistol.bullet_drag = 0.0020
	pistol.effective_range_m = 40.0
	pistol.max_range_m = 200.0
	pistol.falloff_start_m = 22.0
	pistol.falloff_end_m = 80.0
	pistol.min_damage_share = 0.45
	pistol.penetration = 0.32
	pistol.armor_pen = 0.18
	pistol.spread_hip_deg = 2.1
	pistol.spread_ads_deg = 0.55
	pistol.spread_move_add_deg = 1.1
	pistol.spread_run_add_deg = 3.0
	pistol.spread_bloom_deg = 0.72
	pistol.spread_bloom_max_deg = 3.8
	pistol.spread_recover_deg_s = 9.0
	pistol.recoil_pitch_deg = 1.75
	pistol.recoil_yaw_deg = 0.55
	pistol.recoil_recover_deg_s = 12.0
	pistol.ads_time_s = 0.21
	pistol.draw_time_s = 0.34
	pistol.holster_time_s = 0.26
	pistol.audible_radius_m = 195.0
	list.append(pistol)

	var quiet := WeaponDef.new()
	quiet.id = &"suppressed_pistol"
	quiet.display_name = "Kivuli 9 Quiet"
	quiet.category = WeaponDef.Category.SIDEARM
	quiet.slot = 2
	quiet.role = "Low-signature stealth sidearm"
	quiet.where_from = "Smuggler boat drops, armoury locker"
	quiet.story_context = "Subsonic baffled pistol built for quiet night approaches through the reeds into the island barracks."
	quiet.mass_kg = 1.18
	quiet.length_m = 0.31
	quiet.concealable = false
	quiet.wanted_weight = 2.4
	quiet.is_suppressed = true
	quiet.fire_modes = PackedInt32Array([WeaponDef.Mode.SEMI])
	quiet.rate_of_fire_rpm = 165.0
	quiet.ammo_kind = &"9mm"
	quiet.mag_capacity = 10
	quiet.chamber_round = true
	quiet.reload_tactical_s = 1.70
	quiet.reload_empty_s = 2.25
	quiet.damage = 23.0
	quiet.muzzle_velocity_mps = 295.0
	quiet.bullet_drag = 0.0024
	quiet.effective_range_m = 35.0
	quiet.max_range_m = 160.0
	quiet.falloff_start_m = 18.0
	quiet.falloff_end_m = 65.0
	quiet.min_damage_share = 0.40
	quiet.penetration = 0.24
	quiet.armor_pen = 0.14
	quiet.spread_hip_deg = 2.0
	quiet.spread_ads_deg = 0.48
	quiet.spread_move_add_deg = 1.1
	quiet.spread_run_add_deg = 3.1
	quiet.spread_bloom_deg = 0.65
	quiet.spread_bloom_max_deg = 3.5
	quiet.spread_recover_deg_s = 9.5
	quiet.recoil_pitch_deg = 1.45
	quiet.recoil_yaw_deg = 0.40
	quiet.recoil_recover_deg_s = 12.5
	quiet.ads_time_s = 0.24
	quiet.draw_time_s = 0.40
	quiet.holster_time_s = 0.30
	quiet.audible_radius_m = 42.0
	list.append(quiet)

	# ── Slot 3: Shotguns & Compact SMG (Boat House, Farmsteads, Godowns, Convoys) ───────
	var double := WeaponDef.new()
	double.id = &"double_barrel"
	double.display_name = "Shamba 12 Double"
	double.category = WeaponDef.Category.SHOTGUN
	double.slot = 3
	double.role = "Heavy two-shot break-action"
	double.where_from = "Rural homesteads, boat houses, wildlife wardens"
	double.story_context = "Old side-by-side 12-gauge; devastating double-tap inside 18 m, slow shell-by-shell break reload."
	double.mass_kg = 3.25
	double.length_m = 1.06
	double.wanted_weight = 2.8
	double.fire_modes = PackedInt32Array([WeaponDef.Mode.BREAK])
	double.cycle_time_s = 0.32
	double.rate_of_fire_rpm = 180.0
	double.ammo_kind = &"12ga"
	double.mag_capacity = 2
	double.chamber_round = false
	double.shell_by_shell = true
	double.reload_tactical_s = 1.15 ## per shell
	double.reload_empty_s = 1.35 ## per shell (break + eject)
	double.damage = 10.0
	double.pellets = 8
	double.muzzle_velocity_mps = 405.0
	double.bullet_drag = 0.0085
	double.effective_range_m = 18.0
	double.max_range_m = 75.0
	double.falloff_start_m = 9.0
	double.falloff_end_m = 34.0
	double.min_damage_share = 0.16
	double.penetration = 0.18
	double.armor_pen = 0.10
	double.spread_hip_deg = 4.2
	double.spread_ads_deg = 2.8
	double.spread_move_add_deg = 0.9
	double.spread_run_add_deg = 2.2
	double.spread_bloom_deg = 1.8
	double.spread_bloom_max_deg = 4.5
	double.spread_recover_deg_s = 6.0
	double.recoil_pitch_deg = 5.2
	double.recoil_yaw_deg = 1.4
	double.recoil_recover_deg_s = 7.5
	double.ads_time_s = 0.28
	double.draw_time_s = 0.56
	double.holster_time_s = 0.42
	double.move_speed_mult = 0.95
	double.audible_radius_m = 240.0
	list.append(double)

	var pump := WeaponDef.new()
	pump.id = &"pump_shotgun"
	pump.display_name = "Bandari 12 Pump"
	pump.category = WeaponDef.Category.SHOTGUN
	pump.slot = 3
	pump.role = "Close-quarters breaching shotgun"
	pump.where_from = "Boat house, police roadblocks, armoury"
	pump.story_context = "Matches FIGHTING.md shotgun (9x8 dmg, 6 shells, 1/s, 20 m). Dominant inside godowns and pier sheds."
	pump.mass_kg = 3.55
	pump.length_m = 0.99
	pump.wanted_weight = 3.0
	pump.fire_modes = PackedInt32Array([WeaponDef.Mode.PUMP])
	pump.cycle_time_s = 1.00
	pump.rate_of_fire_rpm = 60.0
	pump.ammo_kind = &"12ga"
	pump.mag_capacity = 6
	pump.chamber_round = true
	pump.shell_by_shell = true
	pump.reload_tactical_s = 0.58 ## per shell
	pump.reload_empty_s = 0.85 ## rack + first shell
	pump.damage = 9.0
	pump.pellets = 8
	pump.muzzle_velocity_mps = 395.0
	pump.bullet_drag = 0.0080
	pump.effective_range_m = 20.0
	pump.max_range_m = 80.0
	pump.falloff_start_m = 10.0
	pump.falloff_end_m = 36.0
	pump.min_damage_share = 0.18
	pump.penetration = 0.20
	pump.armor_pen = 0.12
	pump.spread_hip_deg = 4.6
	pump.spread_ads_deg = 3.1
	pump.spread_move_add_deg = 1.0
	pump.spread_run_add_deg = 2.4
	pump.spread_bloom_deg = 1.6
	pump.spread_bloom_max_deg = 4.5
	pump.spread_recover_deg_s = 6.5
	pump.recoil_pitch_deg = 4.8
	pump.recoil_yaw_deg = 1.3
	pump.recoil_recover_deg_s = 8.0
	pump.ads_time_s = 0.30
	pump.draw_time_s = 0.60
	pump.holster_time_s = 0.45
	pump.move_speed_mult = 0.94
	pump.audible_radius_m = 255.0
	list.append(pump)

	var smg := WeaponDef.new()
	smg.id = &"compact_smg"
	smg.display_name = "Mbweha 9 SMG"
	smg.category = WeaponDef.Category.SMG
	smg.slot = 3
	smg.role = "High-cadence close-range automatic"
	smg.where_from = "Island patrol leaders, convoy escorts, godown raids"
	smg.story_context = "Fast-firing 9mm carbine built for tight yards and boat decks; climbs quickly under sustained fire."
	smg.mass_kg = 2.65
	smg.length_m = 0.64
	smg.wanted_weight = 3.2
	smg.fire_modes = PackedInt32Array([WeaponDef.Mode.SEMI, WeaponDef.Mode.BURST, WeaponDef.Mode.AUTO])
	smg.burst_count = 3
	smg.rate_of_fire_rpm = 780.0
	smg.ammo_kind = &"9mm"
	smg.mag_capacity = 25
	smg.chamber_round = true
	smg.reload_tactical_s = 1.90
	smg.reload_empty_s = 2.55
	smg.damage = 19.0
	smg.muzzle_velocity_mps = 390.0
	smg.bullet_drag = 0.0021
	smg.effective_range_m = 45.0
	smg.max_range_m = 200.0
	smg.falloff_start_m = 24.0
	smg.falloff_end_m = 90.0
	smg.min_damage_share = 0.38
	smg.penetration = 0.30
	smg.armor_pen = 0.18
	smg.spread_hip_deg = 3.2
	smg.spread_ads_deg = 1.1
	smg.spread_move_add_deg = 1.2
	smg.spread_run_add_deg = 3.4
	smg.spread_bloom_deg = 0.58
	smg.spread_bloom_max_deg = 5.4
	smg.spread_recover_deg_s = 7.5
	smg.recoil_pitch_deg = 1.15
	smg.recoil_yaw_deg = 0.85
	smg.recoil_recover_deg_s = 10.0
	smg.ads_time_s = 0.24
	smg.draw_time_s = 0.48
	smg.holster_time_s = 0.36
	smg.move_speed_mult = 0.96
	smg.audible_radius_m = 200.0
	list.append(smg)

	# ── Slot 4: Rifles, Marksman & Maritime Signal (Island Base, Parks, Coast) ──────────
	var rifle := WeaponDef.new()
	rifle.id = &"service_rifle"
	rifle.display_name = "Ndovu 556 Carbine"
	rifle.category = WeaponDef.Category.RIFLE
	rifle.slot = 4
	rifle.role = "Versatile military patrol carbine"
	rifle.where_from = "Island base sentries, armoury crates"
	rifle.story_context = "Matches FIGHTING.md rifle (30 dmg, 30 rd, 7/s, 150 m). Flat trajectory and solid cover penetration."
	rifle.mass_kg = 3.35
	rifle.length_m = 0.84
	rifle.wanted_weight = 4.0
	rifle.fire_modes = PackedInt32Array([WeaponDef.Mode.SEMI, WeaponDef.Mode.BURST, WeaponDef.Mode.AUTO])
	rifle.burst_count = 3
	rifle.rate_of_fire_rpm = 420.0
	rifle.ammo_kind = &"5.56mm"
	rifle.mag_capacity = 30
	rifle.chamber_round = true
	rifle.reload_tactical_s = 2.10
	rifle.reload_empty_s = 2.75
	rifle.damage = 30.0
	rifle.muzzle_velocity_mps = 860.0
	rifle.bullet_drag = 0.00085
	rifle.effective_range_m = 150.0
	rifle.max_range_m = 500.0
	rifle.falloff_start_m = 95.0
	rifle.falloff_end_m = 260.0
	rifle.min_damage_share = 0.50
	rifle.penetration = 0.65
	rifle.armor_pen = 0.58
	rifle.spread_hip_deg = 3.4
	rifle.spread_ads_deg = 0.28
	rifle.spread_move_add_deg = 1.6
	rifle.spread_run_add_deg = 4.2
	rifle.spread_bloom_deg = 0.45
	rifle.spread_bloom_max_deg = 4.2
	rifle.spread_recover_deg_s = 7.0
	rifle.recoil_pitch_deg = 1.35
	rifle.recoil_yaw_deg = 0.62
	rifle.recoil_recover_deg_s = 9.0
	rifle.ads_time_s = 0.29
	rifle.draw_time_s = 0.62
	rifle.holster_time_s = 0.48
	rifle.move_speed_mult = 0.92
	rifle.audible_radius_m = 220.0
	list.append(rifle)

	var marksman := WeaponDef.new()
	marksman.id = &"marksman_rifle"
	marksman.display_name = "Kilele 762 Bolt"
	marksman.category = WeaponDef.Category.MARKSMAN
	marksman.slot = 4
	marksman.role = "Long-range precision bolt rifle"
	marksman.where_from = "Watchtowers, anti-poacher ranger posts, escarpment caches"
	marksman.story_context = "Heavy bolt-action rifle built for ridge sightlines and tower sentries; slow cycle, loud report, high penetration."
	marksman.mass_kg = 4.40
	marksman.length_m = 1.12
	marksman.wanted_weight = 4.2
	marksman.fire_modes = PackedInt32Array([WeaponDef.Mode.BOLT])
	marksman.cycle_time_s = 1.25
	marksman.rate_of_fire_rpm = 48.0
	marksman.ammo_kind = &"7.62mm"
	marksman.mag_capacity = 5
	marksman.chamber_round = true
	marksman.reload_tactical_s = 2.60
	marksman.reload_empty_s = 3.30
	marksman.damage = 72.0
	marksman.muzzle_velocity_mps = 840.0
	marksman.bullet_drag = 0.00055
	marksman.effective_range_m = 350.0
	marksman.max_range_m = 900.0
	marksman.falloff_start_m = 220.0
	marksman.falloff_end_m = 600.0
	marksman.min_damage_share = 0.68
	marksman.penetration = 0.85
	marksman.armor_pen = 0.78
	marksman.spread_hip_deg = 5.5
	marksman.spread_ads_deg = 0.08
	marksman.spread_move_add_deg = 2.6
	marksman.spread_run_add_deg = 5.8
	marksman.spread_bloom_deg = 1.4
	marksman.spread_bloom_max_deg = 4.5
	marksman.spread_recover_deg_s = 5.0
	marksman.recoil_pitch_deg = 4.2
	marksman.recoil_yaw_deg = 0.70
	marksman.recoil_recover_deg_s = 6.0
	marksman.ads_time_s = 0.38
	marksman.draw_time_s = 0.75
	marksman.holster_time_s = 0.56
	marksman.move_speed_mult = 0.87
	marksman.audible_radius_m = 340.0
	list.append(marksman)

	var flare := WeaponDef.new()
	flare.id = &"flare_pistol"
	flare.display_name = "Pwani Flare"
	flare.category = WeaponDef.Category.SIGNAL
	flare.slot = 4
	flare.role = "Maritime signal & distraction pistol"
	flare.where_from = "Lake piers, fishing boats, patrol boat lockers"
	flare.story_context = "Single-shot boat signal flare; calls lake rescue, lights dark reeds, or pulls guards toward the splash."
	flare.mass_kg = 0.68
	flare.length_m = 0.24
	flare.concealable = false
	flare.wanted_weight = 1.3
	flare.is_lethal = false
	flare.fire_modes = PackedInt32Array([WeaponDef.Mode.BREAK])
	flare.cycle_time_s = 0.5
	flare.rate_of_fire_rpm = 40.0
	flare.ammo_kind = &"flare"
	flare.mag_capacity = 1
	flare.chamber_round = false
	flare.reload_tactical_s = 2.1
	flare.reload_empty_s = 2.1
	flare.damage = 18.0
	flare.muzzle_velocity_mps = 120.0
	flare.bullet_drag = 0.0065
	flare.gravity_scale = 0.60
	flare.effective_range_m = 75.0
	flare.max_range_m = 180.0
	flare.falloff_start_m = 15.0
	flare.falloff_end_m = 80.0
	flare.min_damage_share = 0.35
	flare.spread_hip_deg = 2.8
	flare.spread_ads_deg = 1.4
	flare.spread_move_add_deg = 1.0
	flare.spread_run_add_deg = 2.5
	flare.recoil_pitch_deg = 2.4
	flare.recoil_yaw_deg = 0.6
	flare.recoil_recover_deg_s = 9.0
	flare.ads_time_s = 0.22
	flare.draw_time_s = 0.36
	flare.holster_time_s = 0.28
	flare.audible_radius_m = 320.0
	list.append(flare)

	return list
