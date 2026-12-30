class_name StandHands
extends FoodHands
## What the arms do of somebody who stands about and listens, waits or telephones: crossed, a hand on the
## hip or in the pocket. They change their minds every now and then; legs and trunk go on by themselves.

enum Way { HANG, CROSSED, HIP, HIPS, POCKET, POCKETS, CALLS, READS }

const CHANGES: Vector2 = Vector2(10.0, 30.0) ## s in one way
const TAKES: float = 0.75 ## s from one way to another
## How often each is chosen by somebody who just stands: men, women. Telephones are given by whoever owns them.
const OFTEN: Dictionary = {Way.HANG: [2.0, 2.0], Way.CROSSED: [2.0, 2.5], Way.HIP: [1.5, 3.0], Way.HIPS: [1.0, 0.7],
	Way.POCKET: [2.5, 0.0], Way.POCKETS: [2.0, 0.0]}

var stands: bool = false ## nothing else wants the arms
var way: Way = Way.HANG
var keeps: bool = false ## they stay with this way

var _side: int = 1
var _next: float = 0.0
var _time: float = 0.0
var _weight: PackedFloat32Array = [0.0, 0.0]
var _shown: Way = Way.HANG ## what the weights are of
var _held: int = 1 ## the side it is done with
var _phone: Node3D
var _led: int = -1 # the pose that was led last: each only once
var _front: float = 0.0 ## m the chest reaches forwards
var _random := RandomNumberGenerator.new()

static var _fronts: Dictionary = {} ## looks -> _front


static func give(who: Person, number: int) -> StandHands:
	var hands := StandHands.new()
	hands.name = "StandHands"
	hands._random.seed = number * 104729 + 7
	hands.setup(who)
	hands._side = int(hands._random.randf() < 0.7)
	hands._next = hands._random.randf_range(0.0, CHANGES.y * 0.4)
	hands._time = number * 1.7
	return hands


## Always this way: somebody with a telephone.
func only(this: Way) -> void:
	way = this
	keeps = true
	if this == Way.CALLS or this == Way.READS:
		ClubWear.phone(person, _side)
		_phone = skeleton.get_node_or_null(^"Phone") as Node3D
		if _phone != null:
			_phone.name = "CallPhone"


func _choose() -> void:
	var woman: int = int(person.looks_like.begins_with("woman"))
	var sum: float = 0.0
	for one: Way in OFTEN:
		sum += OFTEN[one][woman] if one != way else 0.0
	var pick: float = _random.randf() * sum
	for one: Way in OFTEN:
		pick -= OFTEN[one][woman] if one != way else 0.0
		if pick <= 0.0:
			way = one
			break
	if _random.randf() < 0.3:
		_side = 1 - _side


func _uses(one: Way, side: int) -> bool:
	return one in [Way.CROSSED, Way.HIPS, Way.POCKETS] or one != Way.HANG and side == _held


func _process(delta: float) -> void:
	_time += delta
	if stands and not keeps:
		_next -= delta
		if _next <= 0.0:
			_next = _random.randf_range(CHANGES.x, CHANGES.y)
			_choose()
	var changes: bool = way != _shown or _held != _side
	if _phone != null:
		_phone.visible = person.visible
	for side: int in 2:
		_weight[side] = move_toward(_weight[side], float(stands and not changes and _uses(_shown, side)), delta / TAKES)
	person.stirs = fmod(_weight[0], 1.0) > 0.0 or fmod(_weight[1], 1.0) > 0.0
	if _weight[0] <= 0.0 and _weight[1] <= 0.0:
		if changes:
			_shown = way
			_held = _side
		return
	if not person.visible or person.posed == _led:
		return
	_led = person.posed
	_whole.clear()
	person.motion.pastime.pause(3.0)
	for bone: String in ["Head", "UpperChest", "LeftShoulder", "RightShoulder", "Hips", "LeftUpperLeg", "RightUpperLeg"]:
		_whole[bone] = skeleton.get_bone_global_pose(_rest[bone][0]).orthonormalized()
	if _shown == Way.READS:
		_swing("Neck", Basis(Vector3.RIGHT, -0.20 * _weight[_held]))
		_swing("Head", Basis(Vector3.RIGHT, -0.28 * _weight[_held]))
		_whole["Head"] = skeleton.get_bone_global_pose(_rest["Head"][0]).orthonormalized()
	for side: int in 2:
		if _weight[side] > 0.0:
			_arm(side, smoothstep(0.0, 1.0, _weight[side]))


func _arm(side: int, k: float) -> void:
	var out: float = side * 2.0 - 1.0
	var limb: Array = ARMS[side]
	var own: Array[Quaternion] = []
	for bone: String in limb:
		own.append(skeleton.get_bone_pose_rotation(_rest[bone][0]))
	var leg: Vector3 = (_whole[["LeftUpperLeg", "RightUpperLeg"][side]] as Transform3D).origin
	var closes: float = 0.3
	match _shown:
		Way.CROSSED:
			var shoulder: Vector3 = (_whole[["LeftShoulder", "RightShoulder"][side]] as Transform3D) * (_rest[limb[0]][4] as Vector3)
			var over: float = 1.0 if side == 1 else 0.0 # the right one lies over the left one
			reach(limb, Vector3(-out * 0.035, shoulder.y - 0.265 + 0.03 * over, -_depth() - 0.055 - 0.045 * over), Vector3(out * 1.0, -0.75, -0.42))
			hand(side, Vector3(-out, 0.10 + 0.25 * over, 0.22 * (1.0 - over) + 0.10), Vector3(-0.15 * out, -0.1, 1.0))
			closes = 0.3
		Way.HIP, Way.HIPS:
			reach(limb, leg + Vector3(out * 0.105, 0.135, 0.035), Vector3(out, 0.1, 0.55))
			hand(side, Vector3(-0.30 * out, -0.35, -1.0), Vector3(-out, -0.25, 0.25))
			closes = 0.2
		Way.POCKET, Way.POCKETS:
			reach(limb, leg + Vector3(out * 0.088, 0.035, -0.035), Vector3(out * 0.55, 0.0, 1.0))
			hand(side, Vector3(-0.42 * out, -1.0, -0.30), Vector3(-out, 0.35, 0.10))
			closes = 0.4
		Way.CALLS:
			var head: Vector3 = (_whole["Head"] as Transform3D).origin
			var with: Basis = turned("Head") # the ear goes round with it
			reach(limb, head + with * Vector3(out * 0.125, -0.150, -0.085), Vector3(out * 0.55, -1.0, -0.35))
			hand(side, with * Vector3(-0.22 * out, 1.0, 0.42), with * Vector3(-out, -0.15, 0.10))
			closes = 0.45
		Way.READS:
			var head: Vector3 = (_whole["Head"] as Transform3D).origin
			var drift := Vector3(sin(_time * 0.6) * 0.008, sin(_time * 0.37) * 0.010, 0.0)
			reach(limb, head + Vector3(out * 0.075, -0.335, -0.315) + drift, Vector3(out * 0.6, -1.0, 0.15))
			hand(side, Vector3(-0.25 * out, 0.62, -0.62), Vector3(-0.20 * out, 0.70, 0.68))
			closes = 0.42
	share_twist(side)
	for n: int in 3:
		var bone: int = _rest[limb[n]][0]
		skeleton.set_bone_pose_rotation(bone, own[n].slerp(skeleton.get_bone_pose_rotation(bone), k))
	_curled[side] = -1.0
	curl(side, lerpf(HandLife.HANGS, closes, k))


## How far chest and belly come forwards where arms are crossed, in their clothes.
func _depth() -> float:
	if _front <= 0.0:
		if not _fronts.has(person.looks_like):
			var most: float = 0.11
			var high: float = (_rest["UpperChest"][2] as Transform3D).origin.y
			for cloth: String in ["Clothes", "Shirt"]:
				var part := skeleton.get_node_or_null(cloth) as MeshInstance3D
				if part == null:
					continue
				for point: Vector3 in part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
					if absf(point.x) < 0.17 and absf(point.y - high + 0.12) < 0.09:
						most = maxf(most, -point.z)
			_fronts[person.looks_like] = most
		_front = _fronts[person.looks_like]
	return _front

