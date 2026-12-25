class_name WeaponLoadout
extends RefCounted
## Holds a character's carried weapons, bought-vs-found ownership, and shared ammo reserve.
## Matches FIGHTING.md: bought weapons persist after capture/KO; found island weapons are dropped.

var weapons: Dictionary[StringName, WeaponState] = {}
var bought: Dictionary[StringName, bool] = {}
var ammo: Dictionary[StringName, int] = {}
var active_id: StringName = &"fists"


func _init() -> void:
	add_weapon(&"fists", true, false)
	active_id = &"fists"


func add_weapon(id: StringName, is_bought: bool = false, fill_loaded: bool = true) -> WeaponState:
	var def: WeaponDef = WeaponCatalog.lookup(id)
	if def == null:
		return null
	if weapons.has(id):
		if is_bought:
			bought[id] = true
		return weapons[id]
	var state := WeaponState.new(def, fill_loaded)
	weapons[id] = state
	bought[id] = is_bought
	return state


func has_weapon(id: StringName) -> bool:
	return weapons.has(id)


func is_bought(id: StringName) -> bool:
	return bool(bought.get(id, false))


func active() -> WeaponState:
	if not weapons.has(active_id):
		active_id = &"fists"
	return weapons[active_id]


func select(id: StringName) -> bool:
	if not weapons.has(id):
		return false
	if id == active_id:
		return true
	var previous: WeaponState = weapons.get(active_id)
	if previous != null:
		previous.cancel_reload()
		previous.burst_remaining = 0
	active_id = id
	weapons[id].start_draw()
	return true


## Cycles through weapons belonging to `slot` (1..4). Returns the newly selected id, or &"" if none.
func select_slot(slot: int) -> StringName:
	var options: Array[StringName] = []
	for def: WeaponDef in WeaponCatalog.by_slot(slot):
		if weapons.has(def.id):
			options.append(def.id)
	if options.is_empty():
		return &""
	var current_idx: int = options.find(active_id)
	var next_id: StringName = options[(current_idx + 1) % options.size()] if current_idx >= 0 else options[0]
	select(next_id)
	return next_id


func add_ammo(ammo_kind: StringName, count: int) -> int:
	if ammo_kind == &"" or count <= 0:
		return 0
	var cap: int = WeaponCatalog.ammo_cap(ammo_kind)
	if cap <= 0:
		return 0
	var before: int = int(ammo.get(ammo_kind, 0))
	var after: int = mini(before + count, cap)
	ammo[ammo_kind] = after
	return after - before


func reserve_for(ammo_kind: StringName) -> int:
	return int(ammo.get(ammo_kind, 0))


func reload_active() -> bool:
	var state: WeaponState = active()
	if state == null or state.def == null:
		return false
	return state.start_reload(reserve_for(state.def.ammo_kind))


func step(delta: float) -> void:
	var state: WeaponState = active()
	if state == null or state.def == null:
		return
	var kind: StringName = state.def.ammo_kind
	var used: int = state.step(delta, reserve_for(kind))
	if used > 0 and kind != &"":
		ammo[kind] = maxi(reserve_for(kind) - used, 0)


## Called on capture/KO per FIGHTING.md: drops found weapons while keeping bought ones and bare fists.
func remove_found_weapons() -> Array[StringName]:
	var dropped: Array[StringName] = []
	for id: StringName in weapons.keys():
		if id == &"fists" or is_bought(id):
			continue
		weapons.erase(id)
		bought.erase(id)
		dropped.append(id)
	if not weapons.has(active_id):
		active_id = &"fists"
	return dropped


func to_dict() -> Dictionary:
	var saved_weapons: Dictionary = {}
	for id: StringName in weapons.keys():
		var st: WeaponState = weapons[id]
		saved_weapons[String(id)] = {
			"bought": is_bought(id),
			"mag": st.mag_rounds,
			"chambered": st.chambered,
			"mode": st.fire_mode_index,
		}
	var saved_ammo: Dictionary = {}
	for kind: StringName in ammo.keys():
		saved_ammo[String(kind)] = reserve_for(kind)
	return {
		"active": String(active_id),
		"weapons": saved_weapons,
		"ammo": saved_ammo,
	}


static func from_dict(data: Dictionary) -> WeaponLoadout:
	var loadout := WeaponLoadout.new()
	var saved_weapons: Variant = data.get("weapons")
	if saved_weapons is Dictionary:
		for raw_id: Variant in (saved_weapons as Dictionary).keys():
			if not (raw_id is String):
				continue
			var id := StringName(raw_id)
			var def: WeaponDef = WeaponCatalog.lookup(id)
			if def == null:
				continue
			var entry: Variant = (saved_weapons as Dictionary)[raw_id]
			if not (entry is Dictionary):
				continue
			var d: Dictionary = entry
			var st: WeaponState = loadout.add_weapon(id, bool(d.get("bought", false)), false)
			if st == null:
				continue
			var mag_val: Variant = d.get("mag", 0)
			if (mag_val is int or mag_val is float) and is_finite(float(mag_val)):
				st.mag_rounds = clampi(int(mag_val), 0, def.mag_capacity)
			st.chambered = bool(d.get("chambered", false)) and def.chamber_round
			var mode_val: Variant = d.get("mode", 0)
			if (mode_val is int or mode_val is float) and is_finite(float(mode_val)):
				st.fire_mode_index = clampi(int(mode_val), 0, maxi(def.fire_modes.size() - 1, 0))
	var saved_ammo: Variant = data.get("ammo")
	if saved_ammo is Dictionary:
		for raw_kind: Variant in (saved_ammo as Dictionary).keys():
			if not (raw_kind is String):
				continue
			var val: Variant = (saved_ammo as Dictionary)[raw_kind]
			if (val is int or val is float) and is_finite(float(val)):
				loadout.add_ammo(StringName(raw_kind), int(val))
	var raw_active: Variant = data.get("active")
	if raw_active is String:
		var wanted := StringName(raw_active)
		if loadout.weapons.has(wanted):
			loadout.active_id = wanted
	return loadout
