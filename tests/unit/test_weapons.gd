extends TestCase
## Realistic capabilities, ballistics, reload rules, and story loadout persistence for combat/weapons/.


func test_catalog_completeness_and_fighting_md_baselines() -> void:
	var all: Array[WeaponDef] = WeaponCatalog.all()
	check(all.size() == 16, "expected 16 story weapons, got %d" % all.size())
	var seen: Dictionary[StringName, bool] = {}
	for def: WeaponDef in all:
		check(def.id != &"" and not seen.has(def.id), "unique id: %s" % def.id)
		seen[def.id] = true
		check(not def.display_name.is_empty(), "%s has display name" % def.id)
		check(not def.role.is_empty() and not def.where_from.is_empty() and not def.story_context.is_empty(),
			"%s has story metadata" % def.id)
		check_between(def.slot, 1, 4, "%s slot" % def.id)
		check(not def.fire_modes.is_empty(), "%s has fire modes" % def.id)
		check(def.damage > 0.0 and def.effective_range_m > 0.0 and def.max_range_m >= def.effective_range_m,
			"%s positive valid damage and range" % def.id)
		check(def.audible_radius_m > 0.0 and def.mass_kg >= 0.0, "%s valid acoustics and mass" % def.id)

	var fists: WeaponDef = WeaponCatalog.lookup(&"fists")
	check_near(fists.damage, 12.0, 0.01, "fists damage matches FIGHTING.md")
	check_near(fists.shots_per_second(), 2.0, 0.05, "fists rate matches FIGHTING.md")
	check_near(fists.reach_m, 1.0, 0.01, "fists reach matches FIGHTING.md")

	var panga: WeaponDef = WeaponCatalog.lookup(&"panga")
	var bakora: WeaponDef = WeaponCatalog.lookup(&"bakora")
	check_near(panga.damage, 34.0, 0.01, "panga damage")
	check_near(bakora.damage, 34.0, 0.01, "bakora damage")
	check_near(panga.reach_m, 1.6, 0.01, "panga reach")
	check(panga.is_bladed and panga.wound_depth > 0.5 and not bakora.is_bladed, "blade vs blunt wound flag")

	var pistol: WeaponDef = WeaponCatalog.lookup(&"service_pistol")
	check_near(pistol.damage, 25.0, 0.01, "pistol damage")
	check(pistol.mag_capacity == 12, "pistol mag")
	check_near(pistol.shots_per_second(), 3.0, 0.05, "pistol rate")
	check_near(pistol.effective_range_m, 40.0, 0.01, "pistol range")

	var rifle: WeaponDef = WeaponCatalog.lookup(&"service_rifle")
	check_near(rifle.damage, 30.0, 0.01, "rifle damage")
	check(rifle.mag_capacity == 30, "rifle mag")
	check_near(rifle.shots_per_second(), 7.0, 0.05, "rifle rate")
	check_near(rifle.effective_range_m, 150.0, 0.01, "rifle range")

	var shotgun: WeaponDef = WeaponCatalog.lookup(&"pump_shotgun")
	check(shotgun.pellets == 8 and is_equal_approx(shotgun.damage, 9.0), "shotgun 9x8 pellets")
	check(shotgun.mag_capacity == 6, "shotgun tube")
	check_near(shotgun.shots_per_second(), 1.0, 0.05, "shotgun rate")
	check_near(shotgun.effective_range_m, 20.0, 0.01, "shotgun range")


func test_realistic_capability_ordering() -> void:
	var compact: WeaponDef = WeaponCatalog.lookup(&"compact_9mm")
	var pistol: WeaponDef = WeaponCatalog.lookup(&"service_pistol")
	var quiet: WeaponDef = WeaponCatalog.lookup(&"suppressed_pistol")
	var smg: WeaponDef = WeaponCatalog.lookup(&"compact_smg")
	var shotgun: WeaponDef = WeaponCatalog.lookup(&"pump_shotgun")
	var rifle: WeaponDef = WeaponCatalog.lookup(&"service_rifle")
	var marksman: WeaponDef = WeaponCatalog.lookup(&"marksman_rifle")
	var flare: WeaponDef = WeaponCatalog.lookup(&"flare_pistol")

	check(marksman.effective_range_m > rifle.effective_range_m
		and rifle.effective_range_m > smg.effective_range_m
		and smg.effective_range_m > pistol.effective_range_m
		and pistol.effective_range_m > compact.effective_range_m
		and compact.effective_range_m > shotgun.effective_range_m,
		"effective range ordering matches weapon classes")
	check(quiet.is_suppressed and quiet.audible_radius_m < pistol.audible_radius_m * 0.35,
		"suppressed pistol is dramatically quieter")
	check(marksman.muzzle_velocity_mps > pistol.muzzle_velocity_mps
		and pistol.muzzle_velocity_mps > quiet.muzzle_velocity_mps
		and quiet.muzzle_velocity_mps > flare.muzzle_velocity_mps,
		"muzzle velocities reflect real classes")
	check(not WeaponCatalog.lookup(&"pepper_spray").is_lethal
		and not WeaponCatalog.lookup(&"shock_baton").is_lethal
		and not flare.is_lethal,
		"less-lethal and signal gear marked non-lethal")
	check(marksman.point_blank_damage() * WeaponDef.zone_multiplier(WeaponDef.HitZone.HEAD) >= 100.0,
		"marksman headshot downs an unarmored target")


func test_ballistics_drop_falloff_zones_armor_and_penetration() -> void:
	var pistol: WeaponDef = WeaponCatalog.lookup(&"service_pistol")
	var rifle: WeaponDef = WeaponCatalog.lookup(&"service_rifle")
	var marksman: WeaponDef = WeaponCatalog.lookup(&"marksman_rifle")
	var shotgun: WeaponDef = WeaponCatalog.lookup(&"pump_shotgun")
	var flare: WeaponDef = WeaponCatalog.lookup(&"flare_pistol")

	var drop_rifle_150: float = Ballistics.drop_at(150.0, rifle.muzzle_velocity_mps, rifle.gravity_scale, rifle.bullet_drag)
	var drop_pistol_40: float = Ballistics.drop_at(40.0, pistol.muzzle_velocity_mps, pistol.gravity_scale, pistol.bullet_drag)
	var drop_flare_75: float = Ballistics.drop_at(75.0, flare.muzzle_velocity_mps, flare.gravity_scale, flare.bullet_drag)
	check_between(drop_rifle_150, 0.12, 0.25, "5.56mm drop at 150 m")
	check_between(drop_pistol_40, 0.04, 0.12, "9mm drop at 40 m")
	check(drop_flare_75 > drop_rifle_150 * 6.0, "flare arcs steeply compared to rifle")
	check(Ballistics.speed_at(100.0, rifle.muzzle_velocity_mps, rifle.bullet_drag) < rifle.muzzle_velocity_mps,
		"drag decelerates projectile")

	check_near(Ballistics.damage_at(rifle, 50.0, WeaponDef.HitZone.TORSO), 30.0, 0.01, "full damage before falloff")
	check_near(Ballistics.damage_at(rifle, 50.0, WeaponDef.HitZone.HEAD), 60.0, 0.01, "head x2")
	check_near(Ballistics.damage_at(rifle, 50.0, WeaponDef.HitZone.LEG), 18.0, 0.01, "leg x0.6")
	check_near(Ballistics.damage_at(rifle, 260.0, WeaponDef.HitZone.TORSO), 15.0, 0.01, "min falloff at end")
	check_near(Ballistics.damage_at(rifle, 501.0, WeaponDef.HitZone.TORSO), 0.0, 0.001, "zero past max range")

	var dmg_marksman: float = Ballistics.damage_at(marksman, 100.0, WeaponDef.HitZone.TORSO, 0.6)
	var dmg_pistol: float = Ballistics.damage_at(pistol, 20.0, WeaponDef.HitZone.TORSO, 0.6)
	check(dmg_marksman / marksman.damage > dmg_pistol / pistol.damage, "rifle penetrates armor better than pistol")

	check(bool(Ballistics.penetrates(rifle, &"glass", 0.02)["through"]), "rifle pierces glass")
	check(bool(Ballistics.penetrates(rifle, &"wood", 0.08)["through"]), "rifle pierces thin wood")
	check(not bool(Ballistics.penetrates(rifle, &"concrete", 0.12)["through"]), "concrete stops rifle")
	check(not bool(Ballistics.penetrates(shotgun, &"sheet_metal", 0.06)["through"]), "sheet metal stops buckshot")
	check(Ballistics.trace_shot(null, rifle, Vector3.ZERO, Vector3.FORWARD, 1).is_empty(), "null space trace safe")


func test_weapon_state_reload_modes_spread_and_recoil() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 17

	var pistol_st := WeaponState.new(WeaponCatalog.lookup(&"service_pistol"), true)
	check(pistol_st.total_rounds() == 13, "pistol starts 12+1 loaded")
	var hip_spread: float = pistol_st.current_spread_deg()
	pistol_st.aiming = true
	pistol_st.crouching = true
	var ads_crouch_spread: float = pistol_st.current_spread_deg()
	pistol_st.aiming = false
	pistol_st.crouching = false
	pistol_st.speed_mps = 5.5
	var run_spread: float = pistol_st.current_spread_deg()
	check(ads_crouch_spread < hip_spread and hip_spread < run_spread, "stance and running affect spread")

	pistol_st.speed_mps = 0.0
	var shot: Dictionary = pistol_st.try_fire(rng, Vector3.ZERO, Vector3.FORWARD)
	check(bool(shot["ok"]) and (shot["rays"] as Array).size() == 1, "pistol fires one ray")
	check(pistol_st.total_rounds() == 12, "pistol decrements loaded rounds")
	check(pistol_st.recoil_pitch_deg > 0.0 and pistol_st.spread_bloom_deg > 0.0, "recoil and bloom applied")
	check(pistol_st.start_reload(30), "tactical reload starts")
	check(not pistol_st.reloading_empty, "tactical reload flag")
	check(pistol_st.step(2.0, 30) == 1, "tactical reload tops mag back to 12+1")
	check(pistol_st.total_rounds() == 13, "restored 12+1")

	# Drain pistol completely -> empty reload takes longer and racks chamber.
	while pistol_st.total_rounds() > 0:
		pistol_st.step(1.0)
		pistol_st.try_fire(rng, Vector3.ZERO, Vector3.FORWARD)
	check(pistol_st.start_reload(12) and pistol_st.reloading_empty, "empty reload starts")
	check(pistol_st.step(1.6, 12) == 0 and pistol_st.is_reloading, "empty reload slower than tactical")
	check(pistol_st.step(0.6, 12) == 12 and pistol_st.total_rounds() == 12 and pistol_st.chambered, "empty reload loads and chambers")

	# Shotgun fires 8 pellets and can interrupt shell-by-shell reload to fire.
	var sg := WeaponState.new(WeaponCatalog.lookup(&"pump_shotgun"), false)
	check(sg.start_reload(6), "empty shotgun starts shell reload")
	check(sg.step(0.9, 6) == 1 and sg.total_rounds() == 1 and sg.is_reloading, "first shell chambered while continuing")
	check(sg.can_fire(), "shell-by-shell reload can be interrupted when loaded")
	var sg_shot: Dictionary = sg.try_fire(rng, Vector3.ZERO, Vector3.FORWARD)
	check(bool(sg_shot["ok"]) and (sg_shot["rays"] as Array).size() == 8 and not sg.is_reloading, "shotgun fires 8 pellets and cancels reload")

	# Select-fire SMG cycles modes.
	var smg := WeaponState.new(WeaponCatalog.lookup(&"compact_smg"), true)
	check(smg.current_mode() == WeaponDef.Mode.SEMI, "smg starts semi")
	check(smg.cycle_fire_mode() == WeaponDef.Mode.BURST, "smg cycles burst")
	check(smg.cycle_fire_mode() == WeaponDef.Mode.AUTO, "smg cycles auto")
	check(smg.step(-1.0, 50) == 0, "negative dt is safe")


func test_loadout_shared_ammo_capture_drop_and_save_roundtrip() -> void:
	var loadout := WeaponLoadout.new()
	check(loadout.has_weapon(&"fists") and loadout.active_id == &"fists", "starts with bare fists")
	loadout.add_weapon(&"service_pistol", true, true)
	loadout.add_weapon(&"compact_smg", false, true)
	loadout.add_weapon(&"service_rifle", false, true)
	check(loadout.add_ammo(&"9mm", 500) == WeaponCatalog.ammo_cap(&"9mm"), "ammo clamps to carry cap")
	check(loadout.select_slot(2) == &"service_pistol", "select_slot picks sidearm")
	check(loadout.select_slot(3) == &"compact_smg", "select_slot picks SMG")

	var saved: Dictionary = loadout.to_dict()
	var restored: WeaponLoadout = WeaponLoadout.from_dict(saved)
	check(restored.has_weapon(&"service_pistol") and restored.is_bought(&"service_pistol"), "restores bought pistol")
	check(restored.has_weapon(&"service_rifle") and not restored.is_bought(&"service_rifle"), "restores found rifle")
	check(restored.reserve_for(&"9mm") == WeaponCatalog.ammo_cap(&"9mm"), "restores shared 9mm reserve")

	var dropped: Array[StringName] = restored.remove_found_weapons()
	check(dropped.has(&"compact_smg") and dropped.has(&"service_rifle"), "capture drops found island weapons")
	check(restored.has_weapon(&"fists") and restored.has_weapon(&"service_pistol"), "bought weapon and fists survive capture")

	var bad := WeaponLoadout.from_dict({
		"active": "no_such_gun",
		"weapons": {"service_pistol": {"mag": NAN, "mode": 99}, "bad_id": {}},
		"ammo": {"9mm": -50, "12ga": INF},
	})
	check(bad.active_id == &"fists" and bad.reserve_for(&"9mm") == 0, "corrupt save payload safely ignored")


func test_weapon_audio_synthesizes_and_caches_all_profiles() -> void:
	WeaponAudio.clear_cache()
	var seen_kinds: Dictionary[StringName, bool] = {}
	for def: WeaponDef in WeaponCatalog.all():
		var kind: StringName = WeaponAudio.fire_kind_for(def)
		seen_kinds[kind] = true
		var s1: AudioStreamWAV = WeaponAudio.stream_for(kind)
		var s2: AudioStreamWAV = WeaponAudio.stream_for(kind)
		check(s1 != null and s1 == s2, "%s stream cached" % kind)
		check(s1.data.size() > 128 and s1.mix_rate == WeaponAudio.SAMPLE_RATE, "%s valid PCM16 stream" % kind)
	for extra: StringName in [&"dry_fire", &"reload_clack", &"bolt_cycle", &"pump_rack", &"impact_metal", &"impact_glass", &"impact_thud"]:
		var st: AudioStreamWAV = WeaponAudio.stream_for(extra)
		check(st != null and st.data.size() > 128, "%s utility sound built" % extra)
	check(seen_kinds.has(&"suppressed_shot") and seen_kinds.has(&"shotgun_boom") and seen_kinds.has(&"marksman_boom"),
		"distinct audio profiles generated")
	var suppressed_len: int = WeaponAudio.stream_for(&"suppressed_shot").data.size()
	var marksman_len: int = WeaponAudio.stream_for(&"marksman_boom").data.size()
	check(marksman_len > suppressed_len * 2, "bolt rifle booms longer than suppressed pistol")


func test_weapon_effects_pool_lifecycle_and_camera_kick() -> void:
	var fx := WeaponEffects.new()
	var rifle: WeaponDef = WeaponCatalog.lookup(&"service_rifle")
	var shot: Dictionary = {"ok": true, "recoil_pitch_deg": 1.35, "recoil_yaw_deg": 0.45}
	fx.spawn_muzzle(rifle, Vector3.ZERO, Vector3.FORWARD, shot)
	fx.spawn_tracer(Vector3.ZERO, Vector3(0.0, 0.0, -40.0), false)
	fx.spawn_tracer(Vector3.ZERO, Vector3(0.0, 6.0, -35.0), true)
	fx.spawn_impact(Vector3(0.0, 1.0, -10.0), Vector3.BACK, &"sheet_metal")
	fx.spawn_impact(Vector3(0.0, 1.0, -12.0), Vector3.UP, &"water")
	check(fx.active_tracer_count() == 2 and fx.active_puff_count() == 2, "tracers and puffs tracked")
	fx.step(0.02)
	check(fx.kick.pitch_deg > 0.0 and fx.kick.yaw_deg != 0.0, "camera kick responds to recoil")
	fx.step(0.2)
	check(fx.active_tracer_count() == 1, "bullet tracer fades before flare")
	for i: int in 60:
		fx.step(1.0 / 60.0)
	check(fx.active_tracer_count() == 0 and fx.active_puff_count() == 0, "all effects retire cleanly")
	check(absf(fx.kick.pitch_deg) < 0.05, "camera kick recovers")
	fx.clear()
	fx.free()


func test_weapon_pickups_crates_shops_and_respawn() -> void:
	var loadout := WeaponLoadout.new()

	var shop: WeaponPickup = WeaponPickup.make_shop_item(&"service_pistol", 15000, 24)
	var poor: Dictionary = shop.try_collect(loadout, 5000)
	check(not bool(poor["ok"]) and poor["reason"] == &"cant_afford", "cannot buy without funds")
	var bought_res: Dictionary = shop.try_collect(loadout, 20000)
	check(bool(bought_res["ok"]) and bool(bought_res["bought"]) and loadout.is_bought(&"service_pistol"), "shop marks weapon bought")
	check(loadout.reserve_for(&"9mm") == 24, "shop adds bonus ammo")

	var crate: WeaponPickup = WeaponPickup.make_crate(&"armoury")
	var got_rifle: Dictionary = crate.try_collect(loadout)
	check(bool(got_rifle["ok"]) and loadout.has_weapon(&"service_rifle") and not loadout.is_bought(&"service_rifle"), "armoury crate grants found rifle")
	check(loadout.reserve_for(&"5.56mm") == 90, "armoury crate refills 5.56mm")
	check(not bool(crate.try_collect(loadout)["ok"]) and crate.taken, "taken crate stays empty until respawn")
	crate.step(crate.respawn_s + 1.0)
	check(not crate.taken and crate.visible, "crate respawns after timer")

	var dropped: WeaponPickup = WeaponPickup.make_dropped(&"rungu", 0, 10.0)
	check(not dropped.step(5.0), "dropped weapon waits before despawn")
	check(dropped.step(6.0), "dropped weapon expires after timeout")

	var already_shop: WeaponPickup = WeaponPickup.make_shop_item(&"service_pistol", 15000, 0)
	var dup_res: Dictionary = already_shop.try_collect(loadout, 99999)
	check(not bool(dup_res["ok"]) and dup_res["reason"] == &"already_owned", "shop refuses to double-charge owned weapon")

	shop.free()
	crate.free()
	already_shop.free()


func test_weapon_controller_signals_trigger_modes_and_hud() -> void:
	var ctrl := WeaponController.new()
	ctrl.play_audio = false
	ctrl.play_effects = true
	ctrl.loadout.add_weapon(&"service_pistol", true, true)
	ctrl.loadout.add_weapon(&"compact_smg", false, true)
	ctrl.loadout.add_ammo(&"9mm", 60)

	var fired_count: Array[int] = [0]
	var dry_count: Array[int] = [0]
	var changed: Array[StringName] = []
	var reloaded_ids: Array[StringName] = []
	ctrl.fired.connect(func(_s: Dictionary) -> void: fired_count[0] += 1)
	ctrl.dry_fired.connect(func(_id: StringName) -> void: dry_count[0] += 1)
	ctrl.weapon_changed.connect(func(id: StringName) -> void: changed.append(id))
	ctrl.reloaded.connect(func(id: StringName, _r: int) -> void: reloaded_ids.append(id))

	check(ctrl.select_weapon(&"service_pistol"), "selects pistol")
	check(changed.size() == 1 and changed[0] == &"service_pistol", "weapon_changed signal emitted")
	# Draw delay blocks immediate firing.
	check(not bool(ctrl.fire(Vector3.ZERO, Vector3.FORWARD, true)["ok"]), "draw delay blocks fire")
	ctrl.step(0.5)
	ctrl.set_stance(true, true, 0.0)
	check(bool(ctrl.fire(Vector3.ZERO, Vector3.FORWARD, true)["ok"]), "semi fires on press")
	ctrl.step(0.5)
	check(not bool(ctrl.fire(Vector3.ZERO, Vector3.FORWARD, false)["ok"]), "semi ignores held trigger")

	# Switch to SMG and test BURST queue.
	ctrl.select_slot(3)
	ctrl.step(0.6)
	check(ctrl.cycle_mode() == WeaponDef.Mode.BURST, "SMG switches to burst")
	check(bool(ctrl.fire(Vector3.ZERO, Vector3.FORWARD, true)["ok"]), "burst shot 1")
	check(ctrl.wants_burst_shot() == false, "cooldown gates burst shot 2")
	ctrl.step(0.1)
	check(ctrl.wants_burst_shot(), "burst follow-up ready after interval")
	check(bool(ctrl.fire(Vector3.ZERO, Vector3.FORWARD, false)["ok"]), "burst shot 2 fires without re-press")
	ctrl.step(0.1)
	check(bool(ctrl.fire(Vector3.ZERO, Vector3.FORWARD, false)["ok"]), "burst shot 3 completes burst")
	check(fired_count[0] == 4, "4 total shots fired")

	# Empty pistol triggers dry_fired once on press, then reloads cleanly.
	ctrl.select_weapon(&"service_pistol")
	ctrl.step(0.5)
	ctrl.active_state().mag_rounds = 0
	ctrl.active_state().chambered = false
	var dry_res: Dictionary = ctrl.fire(Vector3.ZERO, Vector3.FORWARD, true)
	check(not bool(dry_res["ok"]) and dry_res.get("reason") == &"empty" and dry_count[0] == 1, "dry fire emitted")
	check(ctrl.reload(), "reload starts")
	ctrl.step(2.5)
	check(ctrl.active_state().total_rounds() == 12 and reloaded_ids.size() >= 2, "reload restores mag and emits signal")

	# HUD formatting and widget update.
	var hud := WeaponHud.new()
	var snap: Dictionary = ctrl.hud_snapshot()
	check(WeaponHud.ammo_text({"mag_capacity": 0}) == "∞", "melee ammo shows infinity")
	check(WeaponHud.ammo_text({"mag_capacity": 12, "loaded": 13, "reserve": 48, "chambered": true}) == "12+1 / 48", "chambered ammo text")
	check(WeaponHud.mode_label(WeaponDef.Mode.BURST) == "BURST", "mode label")
	hud.update_from(snap)
	hud.update_from(snap)
	check(hud._name_label.text == "Askari 9 Service" and hud._reticle.visible, "HUD shows firearm name and reticle")

	hud.free()
	ctrl.free()

