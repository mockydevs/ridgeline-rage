class_name CookHands
extends FoodHands
## Somebody at a stove who turns what fries with a long spoon, looks at it and waits a while. The other
## hand rests on the hip. The body goes on by itself underneath.

const PAN: float = 0.70 ## m over the ground
const LONG: float = 0.34 ## m of the spoon beyond the hand

var _pan := Vector3.ZERO ## its middle, in the person's space
var _spoon: MeshInstance3D
var _led: int = -1
var _luck: float = 0.0


static func give(who: Person, pan: Vector3) -> CookHands:
	var hands := CookHands.new()
	hands.name = "CookHands"
	hands._pan = Vector3(pan.x, PAN, pan.z)
	hands.setup(who)
	var kit := KitShapes.new()
	kit.tube(PackedVector3Array([Vector3(0.0, 0.0, 0.10), Vector3(0.0, 0.0, -LONG)]), 0.006, Color(0.60, 0.60, 0.61), 8)
	kit.soft(Vector3(0.085, 0.006, 0.10), Vector3(0.0, 0.0, -LONG - 0.04), Color(0.58, 0.58, 0.59), 0.003)
	hands._spoon = kit.part(KitShapes.look(0.35, 0.8))
	hands._spoon.visibility_range_end = 40.0
	who.add_child(hands._spoon)
	return hands


func _process(delta: float) -> void:
	time += delta
	if not person.is_visible_in_tree() or person.posed == _led:
		return
	_led = person.posed
	_read()
	_incline(0.20, 0.0)
	_swing("Head", Basis(Vector3.RIGHT, -0.34))
	_whole["Hips"] = skeleton.get_bone_global_pose(_rest["Hips"][0]).orthonormalized()
	# Ten seconds: under a fish and over with it, on to the next, then a pause over the pan.
	var beat: float = fposmod(time, 10.0)
	var over: float = smoothstep(0.6, 1.2, beat) * (1.0 - smoothstep(6.4, 7.4, beat))
	var turn_: float = sin(PI * clampf((fposmod(beat - 1.2, 2.6) - 0.7) / 1.0, 0.0, 1.0)) * float(beat > 1.2 and beat < 6.4)
	var which: float = clampf(floorf((beat - 1.2) / 2.6), 0.0, 1.0)
	var tip: Vector3 = _pan + Vector3(-0.05 + 0.03 * which, 0.015 + 0.07 * turn_, 0.10 - 0.13 * which)
	tip = (_pan + Vector3(0.10, 0.16, 0.14)).lerp(tip, over)
	tip += Vector3(sin(time * 3.1), 0.0, cos(time * 2.3)) * 0.006
	var wrist_to: Vector3 = _pan + Vector3(0.21, 0.27, 0.22) + (tip - _pan) * 0.25
	var way: Vector3 = (tip - wrist_to).normalized()
	reach(ARMS[1], wrist_to, Vector3(1.0, -0.7, 0.5))
	hand(1, (way + Vector3(-0.35, 0.15, 0.0)).normalized(), Vector3(-0.75, -0.55 + 0.9 * turn_, 0.25))
	share_twist(1)
	_curled[1] = -1.0
	curl(1, 0.78)
	var held: Transform3D = skeleton.get_bone_global_pose(_rest["RightHand"][0]).orthonormalized()
	var palm: Vector3 = held.basis * (_rest["RightHand"][3] as Basis).inverse() * Vector3.DOWN
	var fingers: Vector3 = held.basis * (_rest["RightHand"][3] as Basis).inverse() * Vector3.RIGHT
	var grip: Vector3 = held.origin + fingers * 0.075 + palm * 0.028
	_spoon.transform = Transform3D(Basis.looking_at(tip - grip, Vector3.UP) * Basis(Vector3.BACK, turn_ * 1.6), grip)
	var hip: Vector3 = (_whole["Hips"] as Transform3D).origin
	reach(ARMS[0], hip + Vector3(-0.195, 0.115, 0.035), Vector3(-1.0, 0.1, 0.55))
	hand(0, Vector3(0.30, -0.35, -1.0), Vector3(1.0, -0.25, 0.25))
	_curled[0] = -1.0
	curl(0, 0.2)
