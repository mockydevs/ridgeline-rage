class_name ShooterPose
extends Poser
## How somebody trained shoots: down on one knee, or flat on the belly with the elbows on the ground. The
## arms are laid on the weapon by WeaponHands. rise() stands them up again.

enum Kind { STAND, KNEEL, PRONE }

const TAKES: Vector2 = Vector2(0.45, 0.8) ## s to kneel, and to lie down

var kind: Kind = Kind.STAND

var _low: float = 0.0
var _flat: float = 0.0
var _from: Dictionary = {}


static func give(who: Person) -> ShooterPose:
	var one := ShooterPose.new()
	one.name = "ShooterPose"
	one.process_priority = -1 # before the hands
	one.setup(who)
	return one


func take(to: Kind) -> void:
	kind = to
	if to != Kind.STAND and not on:
		for bone: String in ["Hips", "LeftFoot", "RightFoot"]:
			_from[bone] = person.joint(bone)
		_low = 0.0
		_flat = 0.0
		on = true


## Up at once, for whoever is hit or taken away.
func rise() -> void:
	kind = Kind.STAND
	_low = 0.0
	_flat = 0.0
	on = false


func _pose(delta: float) -> void:
	_flat = move_toward(_flat, float(kind == Kind.PRONE and _low > 0.6), delta / TAKES.y)
	_low = move_toward(_low, float(kind != Kind.STAND or _flat > 0.3), delta / TAKES.x)
	if kind == Kind.STAND and _low <= 0.0:
		rise()
		return
	var low: float = smoothstep(0.0, 1.0, _low)
	var flat: float = smoothstep(0.0, 1.0, _flat)
	var thigh: float = length("LeftUpperLeg", "LeftLowerLeg")
	var shin: float = length("LeftLowerLeg", "LeftFoot")
	var kneels := Vector3(0.02, thigh * 0.94 + 0.055, 0.02)
	var hips: Vector3 = (_from["Hips"] as Vector3).lerp(kneels, low).lerp(Vector3(0.0, 0.125, 0.30), flat)
	var down: float = -PI * 0.5
	place_hips(hips, Basis(Vector3.RIGHT, lerpf(-0.10 * low, down + 0.07, flat)))
	# On the belly the chest comes up on the elbows, and the head looks along the barrel.
	var lifts: Array[float] = [0.17, 0.30, 0.38, 0.95, 1.42]
	var bends: Array[float] = [-0.14, -0.17, -0.19, -0.12, -0.05]
	for n: int in range(1, 6):
		turn(TRUNK[n], Basis(Vector3.RIGHT, lerpf(bends[n - 1] * low, down + lifts[n - 1], flat)))
	for side: int in 2:
		var out: float = side * 2.0 - 1.0
		var name_: String = ["Left", "Right"][side]
		turn_with(name_ + "Shoulder")
		for bone: String in Person.LIMBS[side].slice(4):
			turn_with(bone)
		var leg: Array = Person.LIMBS[side].slice(0, 4)
		var stood: Vector3 = _from[name_ + "Foot"]
		# The left foot stands in front, the right knee is on the ground.
		var set_: Vector3 = Vector3(-0.15, person.ankle, -shin * 0.92) if side == 0 else Vector3(0.13, 0.11, 0.02 + shin * 0.96)
		var behind := Vector3((0.24 + 0.05 * side) * out, 0.075, hips.z + (thigh + shin) * 0.96)
		reach(leg, stood.lerp(set_, low).lerp(behind, flat), Vector3(lerpf(0.12 * out, 0.8 * out, flat), lerpf(0.45 - 1.3 * side, -0.35, flat), lerpf(-1.0, -0.05, flat)))
		turn(leg[2], Basis(Vector3.UP, -0.25 * out * flat) * Basis(Vector3.RIGHT, lerpf(-1.15 * low * side, -1.35, flat)))
		if leg.size() > 3:
			turn_with(leg[3])
			if side == 1 and flat < 0.5:
				turn(leg[3], Basis(Vector3.RIGHT, -0.1 * low))
	person.posed += 1
