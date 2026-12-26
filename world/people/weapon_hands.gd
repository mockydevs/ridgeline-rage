class_name WeaponHands
extends FoodHands
## Both hands on a weapon, over the person's own movement: a long one with its butt in the shoulder, a
## pistol in two hands, anything else in the right one. Lowered until it is raised.

const RAISES: float = 5.5 ## 1/s
const TURNED: float = 0.75 ## rad
const RECOIL: float = 0.05 ## m a shot pushes it back

var model: WeaponModel
var raised: bool = false
var pitch: float = 0.0 ## rad upwards, where it is aimed

var _up: float = 0.0
var _push: float = 0.0
var _seen: int = -1


static func give(who: Person) -> WeaponHands:
	var one := WeaponHands.new()
	one.name = "WeaponHands"
	one.setup(who)
	return one


## Another weapon, or none.
func take(def: WeaponDef) -> void:
	if model != null:
		if def != null and model.def.id == def.id:
			return
		model.queue_free()
		model = null
	if def != null and def.id != &"fists":
		model = WeaponModel.new(def)
		person.add_child(model)


func shot(hard: float) -> void:
	_push = minf(_push + RECOIL * hard, 0.08)


func let_go() -> void:
	take(null)
	person.motion.hands.forget()
	set_process(false)
	queue_free()


## The end of the barrel, in the world.
func muzzle() -> Vector3:
	return model.global_transform * WeaponModel.muzzle(model.def) if model != null else person.global_position + Vector3.UP * 1.4


func _process(delta: float) -> void:
	_up = move_toward(_up, float(raised), RAISES * delta)
	_push = lerpf(_push, 0.0, 1.0 - exp(-14.0 * delta))
	if model == null or person.posed == _seen:
		return
	_seen = person.posed
	_read()
	var up: float = smoothstep(0.0, 1.0, _up)
	var def: WeaponDef = model.def
	var flat: bool = person.joint("Hips").y < 0.3
	if WeaponModel.is_long(def) and not flat:
		# Side on to it, the left shoulder forward: the left arm gets to the fore-end.
		_incline(0.05 + 0.07 * up, lerpf(-0.35, -TURNED, up))
	var shoulder: Vector3 = (_whole["RightShoulder"] as Transform3D) * (_rest["RightUpperArm"][4] as Vector3)
	var head: Vector3 = (_whole["Head"] as Transform3D).origin
	var level := Basis(Vector3.RIGHT, pitch)
	var held: Transform3D
	if WeaponModel.is_long(def):
		# The butt lies in the hollow of the shoulder, the sights come up to the eye.
		var hollow: Vector3 = shoulder + Vector3(-0.045, -0.035, -0.075)
		var ready := Transform3D(level, hollow + level * Vector3(0.0, -0.02, -WeaponModel.butt(def)))
		var low_turn := Basis(Vector3.UP, 0.55) * Basis(Vector3.RIGHT, -0.62)
		var low := Transform3D(low_turn, hollow + Vector3(-0.02, -0.13, 0.03) + low_turn * Vector3(0.0, 0.0, -WeaponModel.butt(def)))
		held = low.interpolate_with(ready, up)
	elif def.is_melee():
		held = Transform3D(Basis(Vector3.RIGHT, 0.75), shoulder + Vector3(0.05, -0.22, -0.30))
	else:
		var ready := Transform3D(level, Vector3(0.0, head.y - 0.01, head.z) + level * Vector3(0.02, -0.05, -0.52))
		var low_turn := Basis(Vector3.RIGHT, -0.95)
		var low := Transform3D(low_turn, Vector3(0.06, shoulder.y - 0.40, shoulder.z - 0.30))
		held = low.interpolate_with(ready, up)
	held.origin += held.basis.z * _push
	model.transform = held
	_arm(1, held, Vector3.ZERO, def)
	if WeaponModel.is_long(def):
		_arm(0, held, WeaponModel.fore_end(def), def)
	elif not def.is_melee() and def.id != &"pepper_spray" and def.id != &"shock_baton":
		_arm(0, held, Vector3(-0.012, -0.022, -0.012), def)


## One hand round what it holds at `at_`, in the weapon's space.
func _arm(side: int, held: Transform3D, at_: Vector3, def: WeaponDef) -> void:
	var out: float = side * 2.0 - 1.0
	var under: bool = side == 0 and WeaponModel.is_long(def)
	# A grip is closed round from the side with the fingers forward; a fore-end lies in the open palm.
	var fingers: Vector3 = held.basis * (Vector3(0.35, 0.30, -0.88) if under else Vector3(-0.12 * out, -0.22, -0.97))
	var palm: Vector3 = held.basis * (Vector3(0.15, 0.95, 0.15) if under else Vector3(-1.0 * out, 0.0, 0.05))
	fingers = fingers.normalized()
	palm = (palm - fingers * palm.dot(fingers)).normalized()
	var limb: Array = ARMS[side]
	var to: Vector3 = held * at_
	reach(limb, to - fingers * GRIP * 0.82 - palm * (0.034 if under else 0.030), Vector3(0.75 * out, -1.0, 0.15))
	hand(side, fingers, palm)
	share_twist(side)
	_curled[side] = -1.0
	curl(side, 0.42 if under else 0.74)
