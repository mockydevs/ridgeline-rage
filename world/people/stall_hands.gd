class_name StallHands
extends FoodHands

## Hands of somebody at a market stall, on top of their own standing: whoever sells leans on the edge
## of the table with one hand or both and puts the goods straight; whoever buys feels them. The body
## goes on breathing and swaying over hands that stay where they lie.

enum { HANGS_DOWN, ONE, BOTH, TIDIES }
const AWAY: float = 0.4 ## m from their place at which people keep their hands to themselves
const EDGE := Vector3(0.25, MarketStall.TOP, 0.465) ## where a hand lies on the seller's side, right hand
## Where a hand can be laid on the goods: from the seller's side and from the other one, per kind of goods.
const GOODS: Array[Array] = [
	[[Vector3(-0.43, 1.05, 0.18), Vector3(-0.01, 1.05, 0.18), Vector3(0.41, 1.05, 0.18)], [Vector3(0.64, 0.96, -0.30), Vector3(0.92, 0.96, -0.30), Vector3(0.46, 0.95, -0.30)]],
	[[Vector3(-0.08, 1.09, 0.30), Vector3(0.54, 1.09, 0.30), Vector3(-0.60, 1.07, 0.31)], [Vector3(0.66, 1.00, -0.31), Vector3(0.92, 1.00, -0.30)]],
	[[Vector3(-0.31, 0.945, 0.14), Vector3(0.0, 0.93, 0.13), Vector3(0.27, 0.945, 0.18), Vector3(0.51, 0.945, 0.18)], [Vector3(0.61, 0.95, -0.28), Vector3(0.85, 0.945, -0.28), Vector3(0.52, 0.945, -0.27)]],
	[[Vector3(-0.35, 0.90, 0.23), Vector3(0.0, 0.90, 0.23), Vector3(0.36, 0.90, 0.23)], [Vector3(0.55, 0.89, -0.27), Vector3(0.75, 0.89, -0.27), Vector3(0.92, 0.89, -0.27)]],
	[[Vector3(-0.42, 0.995, 0.24), Vector3(0.05, 0.995, 0.24), Vector3(0.42, 0.995, 0.24)], [Vector3(0.50, 0.995, -0.30), Vector3(0.88, 0.995, -0.30)]]]
const RAISED: float = 0.13 ## m a hand is lifted over the edge before it goes on
const BOWS: Array[float] = [0.50, 0.12] ## rad it takes to the goods at most: first, and then for the rest of the way
const COMES: float = 0.55 ## s an arm takes to leave the side
const GOES: float = 0.30 ## s, when something else wants it
const FLAT := Vector2(0.088, 0.020) ## m from the wrist to where a flat hand lies, and from the palm
const TIP: float = 0.017 ## m from the last joint of a finger to its end
const HEEL_UP: float = 0.30 ## rad from which on only the fingertips touch
const STEEP: float = 1.15 ## rad, at most
const STOOPS: float = 0.12 ## rad somebody leans who rests on both hands

var free: bool = true ## off: the hands are wanted elsewhere
var playing: int = HANGS_DOWN
var placed: Array[float] = [0.0, 0.0] ## how far each hand is led, 0 to 1

var _stall := Transform3D.IDENTITY
var _to_me := Transform3D.IDENTITY # from the stall to the person
var _sells: bool = true
var _goods: Array = []
var _random := RandomNumberGenerator.new()
var _tips := Vector2(0.17, 0.03) # as FLAT, for one that rests on its half bent fingers
var _left: float = 0.0 # s this goes on
var _at: Array[Spring] = []
var _spots: PackedInt32Array = [-1, -1] # on which of the goods each hand is
var _moves: PackedFloat32Array = [0.0, 0.0] # s since the hand was sent there
var _stays: PackedFloat32Array = [0.0, 0.0]
var _stoop: float = 0.0
var _looks: float = 0.0
var _works: PackedFloat32Array = [0.0, 0.0] # how far each hand is set to work and not to rest
var _eyes := Vector3.ZERO
var _seen: int = -1


static func of(who: Person) -> StallHands:
	return who.get_node_or_null("StallHands") as StallHands


## kind: of the goods, see MarketStall. sells: on that side of the table.
## stall: the place of the table in the world.
static func give_hands(who: Person, stall: Transform3D, kind: int, sells: bool, luck: int) -> StallHands:
	var hands: StallHands = of(who)
	if hands == null:
		hands = StallHands.new()
		hands.name = "StallHands"
		hands.setup(who)
		var long: float = who.joint("RightHand").distance_to(who.joint("RightMiddleProximal")) + who.joint("RightMiddleProximal").distance_to(who.joint("RightMiddleDistal"))
		hands._tips = Vector2(long * 0.94 + TIP, long * 0.11 + 0.012)
		for side: int in 2:
			hands._at.append(Spring.new(7.5, 0.95))
	hands._random.seed = luck * 7919 + 3
	hands._stall = stall
	hands._sells = sells
	hands._goods = GOODS[kind][0 if sells else 1]
	hands.free = true
	hands._start(HANGS_DOWN, hands._random.randf_range(0.5, 5.0))
	hands.placed = [0.0, 0.0]
	hands._stoop = 0.0
	hands._looks = 0.0
	hands.set_process(true)
	return hands


## Somebody who has left the stall.
static func forget(who: Person) -> void:
	var hands: StallHands = of(who)
	if hands != null and hands.is_processing():
		hands.placed = [0.0, 0.0]
		hands.set_process(false)
		who.motion.hands.forget()


func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	_to_me = person.global_transform.orthonormalized().affine_inverse() * _stall
	var seat: Vector3 = _to_me * (MarketStall.SELLER if _sells else MarketStall.BUYER)
	var motion: PersonMotion = person.motion
	var may: bool = free and motion.close and person.gait < 0.05 and Vector2(seat.x, seat.z).length() < AWAY and not person.swimming and motion.pastime.playing == &"" \
			and motion.watch == Vector3.INF and motion.alert < 0.05
	_left -= delta
	if not may:
		_start(HANGS_DOWN, _random.randf_range(0.6, 2.5))
	elif _left <= 0.0:
		_choose()
	if playing != HANGS_DOWN:
		motion.pastime.pause(4.0) # one thing at a time
	var busy: bool = false
	for side: int in 2:
		_send(side, delta, may)
		busy = busy or placed[side] > 0.0
	_stoop = move_toward(_stoop, 1.0 if playing == BOTH and minf(placed[0], placed[1]) > 0.9 else 0.0, delta * 0.8)
	_looks = move_toward(_looks, float(playing == TIDIES), delta * 1.8)
	# Only a pose that is new may be bent: the last one is bent already.
	if not (busy or _stoop > 0.0 or _looks > 0.0) or person.posed == _seen:
		return
	_seen = person.posed
	_read()
	_incline(STOOPS * smoothstep(0.0, 1.0, _stoop), 0.0)
	# What the first bow leaves of the way, the second one takes.
	for n: int in 4:
		_most = BOWS[n / 2] * 0.5
		if placed[n % 2] > 0.0 and _works[n % 2] > 0.0:
			_lean(n % 2, _at[n % 2].value, smoothstep(0.0, 1.0, placed[n % 2]) * smoothstep(0.0, 1.0, _works[n % 2]))
	if _looks > 0.0:
		_look_down(smoothstep(0.0, 1.0, _looks), delta)
	for side: int in 2:
		_lay(side)


func _start(what_: int, lasts: float) -> void:
	playing = what_
	_left = lasts
	_spots = [-1, -1]


func _choose() -> void:
	var luck: float = _random.randf()
	if playing != HANGS_DOWN and luck < 0.3:
		_start(HANGS_DOWN, _random.randf_range(3.0, 9.0))
	elif luck < (0.55 if _sells else 0.85) and playing != TIDIES:
		_start(TIDIES, _random.randf_range(4.5, 9.0))
		_stays = [0.0, _random.randf_range(0.3, 1.2)]
	elif not _sells:
		_start(HANGS_DOWN, _random.randf_range(4.0, 12.0))
	else:
		_start(BOTH if _random.randf() < 0.6 else ONE, _random.randf_range(8.0, 22.0))
		_spots = [-1, -1]
		_moves[0] = float(_random.randi() % 2) # which hand, for ONE


## Where a hand should be now, in the person's space, and how far it is led there.
func _send(side: int, delta: float, may: bool) -> void:
	var out: float = side * 2.0 - 1.0
	var wants: bool = playing == BOTH or playing == TIDIES or playing == ONE and side == int(_moves[0])
	var over: Vector3 = _to_me * (Vector3(EDGE.x * out, MarketStall.TOP + RAISED, 0.56) if _sells \
			else MarketStall.BUYER + Vector3(-0.24 * out, MarketStall.TOP + RAISED, 0.38))
	var goal: Vector3 = _to_me * Vector3(EDGE.x * out, EDGE.y, EDGE.z)
	if playing == TIDIES:
		_stays[side] -= delta
		if _stays[side] <= 0.0:
			_spots[side] = _next_spot(side)
			_stays[side] = _random.randf_range(1.1, 2.6)
			_moves[side] = 0.0
		_moves[side] += delta
		if _spots[side] < 0:
			wants = false
		else:
			goal = _to_me * (_goods[_spots[side]] as Vector3)
			# It comes down on them from above and gives them two small pushes.
			goal.y += 0.09 * (1.0 - smoothstep(0.15, 0.65, _moves[side])) + 0.012
			var push: float = sin(clampf((_moves[side] - 0.7) / 0.8, 0.0, 1.0) * TAU * 2.0)
			goal += Vector3(0.014 * push * out, 0.004 * absf(push), 0.010 * push)
	elif not _sells:
		wants = false
	# A hand is at work until it is back at the edge.
	if playing == TIDIES or not _sells or placed[side] <= 0.0:
		_works[side] = move_toward(_works[side], float(playing == TIDIES or not _sells), delta * 2.0)
	elif minf(_at[side].value.distance_to(over), _at[side].value.distance_to(_to_me * Vector3(EDGE.x * out, EDGE.y, EDGE.z))) < 0.12:
		_works[side] = move_toward(_works[side], 0.0, delta * 2.0)
	if placed[side] <= 0.0:
		_at[side].value = over
		_at[side].speed = Vector3.ZERO
	# First up beside the edge, then over it; back the same way.
	var led: float = smoothstep(0.0, 1.0, placed[side])
	_at[side].step(goal if wants and led > 0.7 else over, delta)
	if wants:
		placed[side] = move_toward(placed[side], 1.0, delta / COMES)
	elif not may or _at[side].value.distance_to(over) < 0.09:
		placed[side] = move_toward(placed[side], 0.0, delta / (COMES if may else GOES))
		if placed[side] <= 0.0 and _curled[side] >= 0.0:
			person.motion.hands.forget()
			_curled[side] = -1.0


## One of the goods on this hand's side, not the one it was at nor the other hand's.
func _next_spot(side: int) -> int:
	var out: float = side * 2.0 - 1.0
	var can: PackedInt32Array = []
	for n: int in _goods.size():
		var x: float = (_to_me * (_goods[n] as Vector3)).x * out
		if x > -0.10 and x < 0.62 and n != _spots[side] and n != _spots[1 - side]:
			can.append(n)
	return can[_random.randi() % can.size()] if not can.is_empty() else _spots[side]


func _look_down(k: float, delta: float) -> void:
	var goal := Vector3.ZERO
	var sum: float = 0.0
	for side: int in 2:
		if _spots[side] >= 0:
			# The eyes are with the hand that has just been sent somewhere.
			var much: float = placed[side] / (0.3 + _moves[side])
			goal += _at[side].value * much
			sum += much
	if sum > 0.0:
		_eyes = goal / sum if _eyes == Vector3.ZERO else _eyes.lerp(goal / sum, 1.0 - exp(-5.0 * delta))
	var from: Vector3 = (_whole["Head"] as Transform3D).origin + Vector3(0.0, 0.08, 0.0)
	var way: Vector3 = _eyes - from
	var down: float = clampf(atan2(-way.y, Vector2(way.x, way.z).length()) - 0.45, 0.0, 0.62) * k
	var aside: float = clampf(atan2(-way.x, -way.z), -0.7, 0.7) * 0.6 * k
	for bone: String in ["Neck", "Head"]:
		_swing(bone, Basis(Vector3.UP, aside * 0.5) * Basis(Vector3.RIGHT, -down * 0.5))
	_whole["Head"] = skeleton.get_bone_global_pose(_rest["Head"][0]).orthonormalized()


func _lay(side: int) -> void:
	var weight: float = smoothstep(0.0, 1.0, placed[side])
	if weight <= 0.0:
		return
	var out: float = side * 2.0 - 1.0
	var works: float = smoothstep(0.0, 1.0, _works[side])
	var near: float = 1.0 - clampf(_at[side].value.y - (_to_me * EDGE).y, 0.0, RAISED) / RAISED
	var fingers: Vector3 = Vector3(-0.22 * out, lerpf(-0.45, -0.03, near), -0.95).lerp(Vector3(-0.30 * out, -0.42, -0.86), works).normalized()
	var palm: Vector3 = (Vector3(-0.10 * out, -0.95, 0.0) - fingers * Vector3(-0.10 * out, -0.95, 0.0).dot(fingers)).normalized()
	var limb: Array = ARMS[side]
	var own: Array[Quaternion] = []
	for bone: String in limb:
		own.append(skeleton.get_bone_pose_rotation(_rest[bone][0]))
	var steep: float = _steepness(side, fingers, palm) * (1.0 - works)
	var on_tips: float = smoothstep(0.0, HEEL_UP, steep)
	var rests: Vector2 = FLAT.lerp(_tips, on_tips)
	var side_way: Vector3 = fingers.cross(palm).normalized() * signf(fingers.cross(palm).x)
	fingers = fingers.rotated(side_way, -steep)
	palm = palm.rotated(side_way, -steep)
	reach(limb, _at[side].value - fingers * rests.x - palm * rests.y, Vector3(1.0 * out, -0.55, 0.65))
	hand(side, fingers, palm)
	for n: int in 3:
		var bone: int = _rest[limb[n]][0]
		skeleton.set_bone_pose_rotation(bone, own[n].slerp(skeleton.get_bone_pose_rotation(bone), weight))
	_curled[side] = -1.0
	curl(side, lerpf(HandLife.HANGS, lerpf(lerpf(0.07, 0.26, on_tips), 0.30, works), weight))


## rad a resting hand stands up on its fingertips because the arm is too short to lay it flat.
func _steepness(side: int, fingers: Vector3, palm: Vector3) -> float:
	var limb: Array = ARMS[side]
	var from: Vector3 = (_whole[["LeftShoulder", "RightShoulder"][side]] as Transform3D) * (_rest[limb[0]][4] as Vector3)
	var arm: float = (length(limb[0], limb[1]) + length(limb[1], limb[2])) * 0.985
	var axis: Vector3 = fingers.cross(palm).normalized() * signf(fingers.cross(palm).x)
	var low: float = 0.0
	var high: float = STEEP
	for n: int in 7:
		var tried: float = (low + high) * 0.5 if n > 0 else 0.0
		var rests: Vector2 = FLAT.lerp(_tips, smoothstep(0.0, HEEL_UP, tried))
		var wrist: Vector3 = _at[side].value - fingers.rotated(axis, -tried) * rests.x - palm.rotated(axis, -tried) * rests.y
		if wrist.distance_to(from) <= arm:
			high = tried
			if n == 0:
				return 0.0
		else:
			low = tried
	return high
