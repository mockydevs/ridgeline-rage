class_name TownGun
extends Node3D
## The gun the player has on foot in a town: held, aimed, fired and hidden again. It can only be had by
## taking it from somebody, see WANTED in Police; it is gone when the player is caught or carried home.

const AIMS: Vector3 = Vector3(0.62, 0.08, 1.9) ## m from the shoulder to the eye while aiming
const LENS: float = 46.0

var controller: WeaponController
var hands: WeaponHands
var hud: WeaponHud
var people: Callable ## () -> Array[Person] who can be hit
var meets: Callable ## (who, from, way, damage) somebody has been hit
var bangs: Callable ## (at) everybody hears it

var _walker: Walker
var _camera: Camera3D
var _layer: CanvasLayer
var _aim: float = 0.0
var _up_for: float = 0.0 # s the gun stays up after a shot


func _init(walker: Walker, camera: Camera3D) -> void:
	name = "Gun"
	_walker = walker
	_camera = camera


func has_one() -> bool:
	return controller != null


func is_out() -> bool:
	return is_instance_valid(hands)


func aiming() -> float:
	return _aim


## A gun and what is in it; a second one of a kind gives only its rounds.
func take(id: StringName, rounds: int) -> void:
	if controller == null:
		controller = WeaponController.new()
		controller.owner_node = _walker
		controller.hit_mask = 1
		controller.apply_damage = false
		controller.material_of = func(_hit: Object, _info: Dictionary) -> StringName: return &"concrete"
		add_child(controller)
		_layer = CanvasLayer.new()
		_layer.layer = 4
		hud = WeaponHud.new()
		_layer.add_child(hud)
		add_child(_layer)
		hud.raise_card(52.0) # over the money
	var def: WeaponDef = WeaponCatalog.lookup(id)
	controller.loadout.add_weapon(id)
	controller.loadout.add_ammo(def.ammo_kind, rounds)
	controller.select_weapon(id)
	draw()


func draw() -> void:
	if controller == null:
		return
	if not is_out():
		hands = WeaponHands.give(_walker.person)
	hands.take(controller.active_def())
	_layer.visible = true


func hide_it() -> void:
	if is_out():
		hands.let_go()
	hands = null
	if _layer != null:
		_layer.visible = false
	_up_for = 0.0


## It is somebody else's again.
func lose() -> void:
	hide_it()
	if controller != null:
		controller.queue_free()
		_layer.queue_free()
	controller = null
	_layer = null
	hud = null


## The next gun the player has.
func change() -> void:
	var have: Array = controller.loadout.weapons.keys().filter(func(id: Variant) -> bool: return WeaponCatalog.lookup(id).is_firearm())
	if have.size() > 1:
		controller.select_weapon(have[(have.find(controller.loadout.active_id) + 1) % have.size()])
		hands.take(controller.active_def())


## One physics step with the gun in the hand. pitch and yaw: of the view.
func step(delta: float, aim: bool, trigger: bool, fresh: bool, yaw: float, pitch: float) -> void:
	if not is_out():
		_aim = 0.0
		return
	if hands.person != _walker.person:
		hands = null
		draw() # the player is somebody else now
	_up_for -= delta
	_aim = move_toward(_aim, float(aim), delta * 6.0)
	hands.raised = aim or _up_for > 0.0
	hands.pitch = pitch
	if hands.raised:
		_walker.rotation.y = lerp_angle(_walker.rotation.y, yaw, 1.0 - exp(-16.0 * delta))
		if aim:
			_walker.wish = Vector3.ZERO
	controller.global_position = _walker.global_position + Vector3.UP * 1.4
	controller.set_stance(aim, false, _walker.velocity.length())
	hud.update_from(controller.hud_snapshot())
	if trigger or controller.wants_burst_shot():
		fire(fresh, yaw)


func fire(fresh: bool, yaw: float) -> bool:
	var def: WeaponDef = controller.active_def()
	_up_for = 1.2
	_walker.rotation.y = lerp_angle(_walker.rotation.y, yaw, 0.6)
	var ahead: Vector3 = -_camera.global_basis.z
	var chest: Vector3 = _walker.global_position + Vector3.UP * 1.4
	# What the middle of the view shows, from beyond the player's own back.
	var eye: Vector3 = _camera.global_position + ahead * _camera.global_position.distance_to(chest)
	var far: float = _wall(eye, ahead, 200.0)
	var seen: Dictionary = GunHits.first(people.call(), eye, ahead, far)
	var to: Vector3 = seen["at"] if not seen.is_empty() else eye + ahead * far
	var from: Vector3 = chest + (to - chest).normalized() * 0.35
	var shot: Dictionary = controller.fire(from, (to - from).normalized(), fresh)
	if not shot.get("ok", false):
		if shot.get("reason", &"") == &"empty":
			controller.reload()
		return false
	hands.shot(clampf(def.recoil_pitch_deg * 0.4, 0.3, 1.4))
	bangs.call(from)
	for ray: Vector3 in shot["rays"] as Array[Vector3]:
		var hit: Dictionary = GunHits.first(people.call(), from, ray, _wall(from, ray, 200.0))
		if not hit.is_empty():
			meets.call(hit["who"], from, ray, Ballistics.damage_at(def, hit["far"], hit["zone"]))
	return true


func _wall(from: Vector3, way: Vector3, far: float) -> float:
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + way * far, 1, [_walker.get_rid()]))
	return from.distance_to(hit["position"]) if not hit.is_empty() else far
