class_name ShootingRange
extends Node3D
## A shooting range beside the test park's start: every weapon of the catalogue, steel plates to shoot at
## from 10 to 100 m and posts to hit by hand. Whoever comes to the table on foot is handed the weapons,
## and gives them back by leaving. Nobody else is ever in front of it.

const AT: Vector3 = Vector3(24.0, 0.0, 214.0)
const WAY: Vector3 = Vector3.RIGHT ## down the range
const NEAR: float = 7.0 ## m from the table within which the weapons are handed out
const LEFT: float = 14.0 ## m from it by which they are given back
const PLATES: Array[Vector2] = [Vector2(10.0, -3.0), Vector2(15.0, 2.5), Vector2(25.0, -1.5), Vector2(40.0, 3.0),
	Vector2(60.0, -3.5), Vector2(80.0, 1.0), Vector2(100.0, -1.0)] ## m down the range and across it
const POSTS: Array[Vector2] = [Vector2(2.2, -5.0), Vector2(2.2, 5.0)]
const KEYS: String = "1 to 4: weapon, again: the next   Left mouse / RT: shoot or hit   Right mouse / LT: aim   R / X: reload   V / Y: single or burst"
const AIM_FOV: float = 42.0
const SCOPE_FOV: float = 16.0

var controller: WeaponController
var hands: WeaponHands
var hud: WeaponHud
var score: int = 0
var plates: Array[Plate] = []

var _ride: RideSession
var _foot: FootMode
var _layer: CanvasLayer
var _tally: Label
var _keys_were: String = ""
var _pressed: Dictionary[StringName, bool] = {}
var _fov: float = 0.0


## Something of steel or wood that can be hit, and comes up again.
class Plate extends StaticBody3D:
	var vitals := Vitals.new()
	var far: float = 0.0
	var _falls: float = 0.0
	var _hinge := Node3D.new()
	var _down: float = 0.0

	func _init(size: Vector3, colour: Color, post: bool) -> void:
		collision_layer = 1
		collision_mask = 0
		add_child(_hinge)
		var plate := MeshInstance3D.new()
		var steel := StandardMaterial3D.new()
		steel.albedo_color = colour
		steel.metallic = 0.0 if post else 0.6
		steel.roughness = 0.5
		if post:
			var trunk := CylinderMesh.new()
			trunk.top_radius = size.x * 0.5
			trunk.bottom_radius = size.x * 0.5
			trunk.height = size.y
			plate.mesh = trunk
		else:
			var board := BoxMesh.new()
			board.size = size
			plate.mesh = board
			var ring := MeshInstance3D.new()
			var disc := CylinderMesh.new()
			disc.top_radius = size.z * 0.26
			disc.bottom_radius = disc.top_radius
			disc.height = 0.004
			ring.mesh = disc
			ring.rotation.z = PI * 0.5
			ring.position = Vector3(-size.x * 0.5 - 0.002, size.y * 0.72, 0.0)
			var red := StandardMaterial3D.new()
			red.albedo_color = Color(0.75, 0.10, 0.06)
			ring.material_override = red
			_hinge.add_child(ring)
		plate.material_override = steel
		plate.position.y = size.y * 0.5
		_hinge.add_child(plate)
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		shape.shape = box
		shape.position.y = size.y * 0.5
		add_child(shape)
		vitals.down.connect(func() -> void: _falls = 2.5)

	func _process(delta: float) -> void:
		if _falls > 0.0:
			_falls -= delta
			if _falls <= 0.0:
				vitals.restore()
		_down = move_toward(_down, float(_falls > 0.0), delta * (6.0 if _falls > 0.0 else 1.5))
		_hinge.rotation.z = -_down * 1.35


func _init(ride: RideSession) -> void:
	name = "Range"
	_ride = ride


func _ready() -> void:
	for spot: Vector2 in PLATES:
		var plate := Plate.new(Vector3(0.02, 1.7, 0.55), Color(0.80, 0.80, 0.76), false)
		plate.far = spot.x
		plate.vitals.health = 1.0
		plates.append(plate)
		_stand(plate, spot)
	for spot: Vector2 in POSTS:
		var post := Plate.new(Vector3(0.26, 1.6, 0.26), Color(0.33, 0.22, 0.13), true)
		plates.append(post)
		_stand(post, spot)
	_build_table()
	_layer = CanvasLayer.new()
	_layer.layer = 11
	_layer.visible = false
	add_child(_layer)
	hud = WeaponHud.new()
	_layer.add_child(hud)
	_tally = Label.new()
	_tally.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_tally.position = Vector2(18.0, 18.0)
	_tally.add_theme_font_size_override("font_size", 22)
	_tally.add_theme_color_override("font_shadow_color", Color.BLACK)
	_layer.add_child(_tally)


func _stand(one: Node3D, spot: Vector2) -> void:
	add_child(one)
	var at: Vector3 = AT + WAY * spot.x + Vector3.BACK * spot.y
	at.y = _ride.map.height_at(at)
	one.global_position = at


func armed() -> bool:
	return controller != null


## One physics step while the player is on foot; foot: null when they are not.
func step(delta: float, foot: FootMode) -> void:
	var walks: bool = foot != null and foot.active and foot.walker != null
	var away: float = foot.walker.global_position.distance_to(Vector3(AT.x, foot.walker.global_position.y, AT.z)) if walks else INF
	if controller == null:
		if away < NEAR:
			_hand_out(foot)
		return
	if away > LEFT:
		give_back()
		return
	for plate: Plate in plates:
		plate.vitals.step(delta)
	if foot.sampling:
		_sample()
	_aim(delta)


func _sample() -> void:
	var pad: bool = not Input.get_connected_joypads().is_empty()
	for slot: int in 4:
		if _press(StringName("slot%d" % slot), Input.is_physical_key_pressed((KEY_1 + slot) as Key)):
			choose(slot + 1)
	if _press(&"next", pad and Input.is_joy_button_pressed(0, JOY_BUTTON_DPAD_RIGHT)):
		choose(controller.active_def().slot % 4 + 1)
	if _press(&"reload", Input.is_physical_key_pressed(KEY_R) or pad and Input.is_joy_button_pressed(0, JOY_BUTTON_X)):
		controller.reload()
	if _press(&"mode", Input.is_physical_key_pressed(KEY_V) or pad and Input.is_joy_button_pressed(0, JOY_BUTTON_Y)):
		controller.cycle_mode()
	hands.raised = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or pad and Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT) > 0.4
	var trigger: bool = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or pad and Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT) > 0.4
	var fresh: bool = _press(&"trigger", trigger)
	if trigger or controller.wants_burst_shot():
		shoot(fresh)


func _press(what: StringName, down: bool) -> bool:
	var was: bool = _pressed.get(what, false)
	_pressed[what] = down
	return down and not was


func choose(slot: int) -> void:
	controller.select_slot(slot)
	hands.take(controller.active_def())


## Fires, or strikes with what is no firearm, at what is in the middle of the view.
func shoot(fresh: bool) -> Dictionary:
	var eye: Camera3D = _ride._camera
	var def: WeaponDef = controller.active_def()
	var ahead: Vector3 = -eye.global_basis.z
	var chest: Vector3 = _foot.walker.global_position + Vector3.UP * 1.35
	if not def.is_firearm():
		_face(1.0)
		return _felt(controller.fire(chest, -_foot.walker.global_basis.z, fresh), 0.4)
	# From the barrel to whatever the middle of the view shows.
	var from: Vector3 = hands.muzzle() if hands.raised else chest + ahead * 0.5
	var query := PhysicsRayQueryParameters3D.create(eye.global_position + ahead * eye.global_position.distance_to(chest), eye.global_position + ahead * 400.0, 3, [_foot.walker.get_rid()])
	var seen: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	var to: Vector3 = seen["position"] if not seen.is_empty() else eye.global_position + ahead * 400.0
	hands.raised = true
	return _felt(controller.fire(from, (to - from).normalized(), fresh), clampf(def.recoil_pitch_deg * 0.4, 0.3, 1.4))


func _felt(shot: Dictionary, hard: float) -> Dictionary:
	if shot.get("ok", false):
		hands.shot(hard)
		var def: WeaponDef = controller.active_def()
		controller.loadout.add_ammo(def.ammo_kind, 60) # there is plenty on the table
	return shot


func _aim(delta: float) -> void:
	hands.pitch = _foot._pitch
	if hands.raised:
		_foot.walker.wish = Vector3.ZERO
		_face(1.0 - exp(-14.0 * delta))
	controller.set_stance(hands.raised, false, _foot.walker.velocity.length())
	controller.global_position = _foot.walker.global_position + Vector3.UP * 1.4
	hud.update_from(controller.hud_snapshot())
	_tally.text = "Range   %d points" % score


func _face(share: float) -> void:
	_foot.walker.rotation.y = lerp_angle(_foot.walker.rotation.y, _foot._yaw, share)


## The view, once a frame after the walking camera: closer when aiming, and kicked by a shot.
func follow(delta: float) -> void:
	if controller == null:
		return
	var eye: Camera3D = _ride._camera
	var wanted: float = ChaseCamera.FOV_REST
	if hands.raised:
		wanted = SCOPE_FOV if controller.active_def().category == WeaponDef.Category.MARKSMAN else AIM_FOV
	_fov = lerpf(_fov, wanted, 1.0 - exp(-10.0 * delta))
	eye.fov = _fov
	var kick: WeaponEffects.CameraKick = controller.effects.kick
	eye.global_basis = eye.global_basis * Basis(Vector3.RIGHT, deg_to_rad(kick.pitch_deg)) * Basis(Vector3.UP, deg_to_rad(kick.yaw_deg))


func _hand_out(foot: FootMode) -> void:
	_foot = foot
	_fov = _ride._camera.fov
	controller = WeaponController.new()
	controller.owner_node = foot.walker
	controller.material_of = func(hit: Object, _info: Dictionary) -> StringName:
		return &"sheet_metal" if hit is Plate and (hit as Plate).far > 0.0 else (&"wood" if hit is Plate else &"concrete")
	add_child(controller)
	for def: WeaponDef in WeaponCatalog.all():
		controller.loadout.add_weapon(def.id)
		controller.loadout.add_ammo(def.ammo_kind, 9999)
	controller.hit.connect(_on_hit)
	hands = WeaponHands.give(foot.walker.person)
	controller.select_weapon(&"service_pistol")
	hands.take(controller.active_def())
	_layer.visible = true
	_keys_were = _ride._controls.text
	_ride._controls.text = KEYS
	KeysFade.on(_ride._controls)


func give_back() -> void:
	if controller == null:
		return
	controller.queue_free()
	controller = null
	if is_instance_valid(hands):
		hands.let_go()
	hands = null
	_layer.visible = false
	_ride._controls.text = _keys_were
	_ride._camera.fov = ChaseCamera.FOV_REST
	_pressed.clear()


## Further is worth more; a plate that lies down gives nothing.
func _on_hit(target: Object, _damage: float, _zone: WeaponDef.HitZone, _info: Dictionary) -> void:
	var plate := target as Plate
	if plate != null and plate.far > 0.0 and plate._falls >= 2.4:
		score += int(plate.far)


func _build_table() -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part: Array in [[Vector3(0.7, 0.05, 3.2), Vector3(0.0, 0.82, 0.0)], [Vector3(0.06, 0.8, 0.06), Vector3(-0.28, 0.4, -1.5)],
			[Vector3(0.06, 0.8, 0.06), Vector3(0.28, 0.4, -1.5)], [Vector3(0.06, 0.8, 0.06), Vector3(-0.28, 0.4, 1.5)],
			[Vector3(0.06, 0.8, 0.06), Vector3(0.28, 0.4, 1.5)], [Vector3(0.04, 0.10, 3.0), Vector3(0.0, 0.2, 0.0)]]:
		var box := BoxMesh.new()
		box.size = part[0]
		tool.append_from(box, 0, Transform3D(Basis.IDENTITY, part[1]))
	var table := MeshInstance3D.new()
	table.mesh = tool.commit()
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.42, 0.28, 0.16)
	wood.roughness = 0.8
	table.material_override = wood
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = Vector3(0.7, 0.85, 3.2)
	shape.shape = block
	shape.position.y = 0.43
	body.add_child(shape)
	body.add_child(table)
	_stand(body, Vector2(0.9, 0.0))
	# What is on it: a few of the weapons, lying on their sides.
	var z: float = -1.25
	for id: StringName in [&"pump_shotgun", &"service_rifle", &"marksman_rifle", &"compact_smg", &"service_pistol", &"flare_pistol", &"panga"]:
		var lies := WeaponModel.new(WeaponCatalog.lookup(id))
		body.add_child(lies)
		lies.transform = Transform3D(Basis(Vector3.UP, -PI * 0.5) * Basis(Vector3.BACK, PI * 0.5), Vector3(-0.12, 0.875, z))
		z += 0.4
	var sign := Label3D.new()
	sign.text = "SHOOTING RANGE\nLeave the bike and walk to the table"
	sign.font_size = 60
	sign.pixel_size = 0.004
	sign.visibility_range_begin = 6.0
	sign.outline_size = 14
	sign.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	body.add_child(sign)
	sign.position = Vector3(0.0, 2.5, 0.0)
