class_name WeaponPickup
extends Node3D
## World weapon pickup, armoury supply crate, or buyable weapon display.
## Story crate presets match FIGHTING.md locations (boat house, armoury, roadblock, watchtower, etc.).

signal collected(loadout: WeaponLoadout, result: Dictionary)

enum Kind { DROPPED, CRATE, SHOP }

const AMMO_COLORS: Dictionary[StringName, Color] = {
	&"9mm": Color(0.76, 0.62, 0.24),
	&"12ga": Color(0.72, 0.16, 0.14),
	&"5.56mm": Color(0.32, 0.42, 0.24),
	&"7.62mm": Color(0.62, 0.50, 0.30),
	&"flare": Color(0.95, 0.34, 0.12),
	&"pepper": Color(0.24, 0.46, 0.72),
	&"charge": Color(0.28, 0.66, 0.88),
}

@export var kind: Kind = Kind.DROPPED
@export var weapon_id: StringName = &""
@export var ammo_kind: StringName = &""
@export var ammo_count: int = 0
@export var price_ksh: int = 0 ## > 0 for shop items; bought weapons persist past capture
@export var pickup_radius_m: float = 1.6
@export var despawn_s: float = 0.0 ## > 0 for dropped weapons (e.g. 40 s)
@export var respawn_s: float = 0.0 ## > 0 for crates that refill later

var taken: bool = false
var _timer_s: float = 0.0
var _visual: Node3D


func _ready() -> void:
	_build_visual()


func _process(delta: float) -> void:
	step(delta)


## Advances despawn (dropped) or respawn (crate) timers. Returns true if the pickup expired.
func step(delta: float) -> bool:
	var dt: float = maxf(delta if is_finite(delta) else 0.0, 0.0)
	if taken:
		if respawn_s > 0.0:
			_timer_s += dt
			if _timer_s >= respawn_s:
				taken = false
				_timer_s = 0.0
				visible = true
		return false
	if despawn_s > 0.0:
		_timer_s += dt
		if _timer_s >= despawn_s:
			queue_free()
			return true
	return false


## Attempts to collect this pickup into `loadout`. Caller deducts result["cost_ksh"] from wallet.
func try_collect(loadout: WeaponLoadout, wallet_ksh: int = 0) -> Dictionary:
	if taken or loadout == null:
		return {"ok": false, "reason": &"unavailable"}
	if kind == Kind.SHOP and weapon_id != &"" and loadout.has_weapon(weapon_id) and loadout.is_bought(weapon_id) and ammo_count <= 0:
		return {"ok": false, "reason": &"already_owned"}
	if kind == Kind.SHOP and price_ksh > 0 and wallet_ksh < price_ksh:
		return {"ok": false, "reason": &"cant_afford", "cost_ksh": price_ksh}

	var got_weapon: bool = false
	var already_owned: bool = false
	var is_bought: bool = kind == Kind.SHOP
	var effective_ammo_kind: StringName = ammo_kind
	if weapon_id != &"":
		var def: WeaponDef = WeaponCatalog.lookup(weapon_id)
		if def != null:
			already_owned = loadout.has_weapon(weapon_id)
			loadout.add_weapon(weapon_id, is_bought, true)
			got_weapon = not already_owned
			if effective_ammo_kind == &"":
				effective_ammo_kind = def.ammo_kind

	var ammo_added: int = 0
	if effective_ammo_kind != &"" and ammo_count > 0:
		ammo_added = loadout.add_ammo(effective_ammo_kind, ammo_count)

	if not got_weapon and ammo_added <= 0 and not already_owned:
		return {"ok": false, "reason": &"empty"}

	taken = true
	_timer_s = 0.0
	visible = false
	var result := {
		"ok": true,
		"weapon_id": weapon_id,
		"got_weapon": got_weapon,
		"already_owned": already_owned,
		"bought": is_bought,
		"ammo_kind": effective_ammo_kind,
		"ammo_added": ammo_added,
		"cost_ksh": price_ksh if is_bought else 0,
	}
	collected.emit(loadout, result)
	return result


## Story-matched crate and stash presets across Kenya.
static func make_crate(preset_id: StringName) -> WeaponPickup:
	var p := WeaponPickup.new()
	p.kind = Kind.CRATE
	p.name = "Crate_%s" % preset_id
	match preset_id:
		&"farm_cache":
			p.weapon_id = &"double_barrel"; p.ammo_kind = &"12ga"; p.ammo_count = 8; p.respawn_s = 300.0
		&"market_stall":
			p.weapon_id = &"panga"; p.ammo_count = 0; p.respawn_s = 180.0
		&"workshop_tool":
			p.weapon_id = &"pipe_wrench"; p.ammo_count = 0; p.respawn_s = 180.0
		&"boat_house":
			p.weapon_id = &"pump_shotgun"; p.ammo_kind = &"12ga"; p.ammo_count = 18; p.respawn_s = 300.0
		&"pier_locker":
			p.weapon_id = &"flare_pistol"; p.ammo_kind = &"flare"; p.ammo_count = 3; p.respawn_s = 240.0
		&"police_roadblock":
			p.weapon_id = &"service_pistol"; p.ammo_kind = &"9mm"; p.ammo_count = 36; p.respawn_s = 300.0
		&"smuggler_drop":
			p.weapon_id = &"suppressed_pistol"; p.ammo_kind = &"9mm"; p.ammo_count = 30; p.respawn_s = 420.0
		&"watchtower":
			p.weapon_id = &"marksman_rifle"; p.ammo_kind = &"7.62mm"; p.ammo_count = 15; p.respawn_s = 420.0
		&"armoury":
			p.weapon_id = &"service_rifle"; p.ammo_kind = &"5.56mm"; p.ammo_count = 90; p.respawn_s = 360.0
		_:
			p.weapon_id = &"service_pistol"; p.ammo_kind = &"9mm"; p.ammo_count = 24; p.respawn_s = 300.0
	return p


static func make_dropped(p_weapon_id: StringName, p_ammo_count: int = 0, p_despawn_s: float = 40.0) -> WeaponPickup:
	var p := WeaponPickup.new()
	p.kind = Kind.DROPPED
	p.name = "Dropped_%s" % p_weapon_id
	p.weapon_id = p_weapon_id
	var def: WeaponDef = WeaponCatalog.lookup(p_weapon_id)
	p.ammo_kind = def.ammo_kind if def != null else &""
	p.ammo_count = maxi(p_ammo_count, 0)
	p.despawn_s = p_despawn_s
	return p


static func make_shop_item(p_weapon_id: StringName, p_price_ksh: int, p_ammo_count: int = 0) -> WeaponPickup:
	var p := WeaponPickup.new()
	p.kind = Kind.SHOP
	p.name = "Shop_%s" % p_weapon_id
	p.weapon_id = p_weapon_id
	var def: WeaponDef = WeaponCatalog.lookup(p_weapon_id)
	p.ammo_kind = def.ammo_kind if def != null else &""
	p.ammo_count = maxi(p_ammo_count, 0)
	p.price_ksh = maxi(p_price_ksh, 0)
	return p


func _build_visual() -> void:
	if _visual != null:
		return
	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)

	var body_mesh := BoxMesh.new()
	body_mesh.size = Vector3(0.68, 0.30, 0.38) if kind == Kind.CRATE else Vector3(0.32, 0.14, 0.22)
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.24, 0.28, 0.19) if kind == Kind.CRATE else Color(0.22, 0.22, 0.24)
	body_mat.roughness = 0.85
	var body := MeshInstance3D.new()
	body.mesh = body_mesh
	body.material_override = body_mat
	body.position.y = body_mesh.size.y * 0.5
	_visual.add_child(body)

	var band_kind: StringName = ammo_kind
	if band_kind == &"" and weapon_id != &"":
		var def: WeaponDef = WeaponCatalog.lookup(weapon_id)
		if def != null:
			band_kind = def.ammo_kind
	var stripe_mesh := BoxMesh.new()
	stripe_mesh.size = Vector3(body_mesh.size.x * 1.02, 0.045, body_mesh.size.z * 1.02)
	var stripe_mat := StandardMaterial3D.new()
	stripe_mat.albedo_color = AMMO_COLORS.get(band_kind, Color(0.68, 0.62, 0.42))
	stripe_mat.roughness = 0.55
	var stripe := MeshInstance3D.new()
	stripe.mesh = stripe_mesh
	stripe.material_override = stripe_mat
	stripe.position.y = body_mesh.size.y * 0.72
	_visual.add_child(stripe)
