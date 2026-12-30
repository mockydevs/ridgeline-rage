class_name PersonMotion
extends RefCounted
## How somebody on foot moves: recordings of real people standing, walking, running and swimming,
## blended by speed. A foot stays where it is put down until it is lifted, on slopes and kerbs too,
## and somebody who stops or turns on the spot takes the small steps that needs.

signal dipped(at: Vector3) ## a swimmer's hand has gone into the water there, in the world

const BONES: Array[StringName] = [&"LeftUpperLeg", &"LeftLowerLeg", &"LeftFoot", &"RightUpperLeg", &"RightLowerLeg", &"RightFoot"]
const GAITS: Array[StringName] = [&"walk_slow", &"walk", &"run_loop_b", &"run_loop_a"]
const EASY: StringName = &"walk_easy" ## another person's walk, in place of the first of them
const EASY_GAITS: Array[StringName] = [EASY, &"walk", &"run_loop_b", &"run_loop_a"]
const RUNS: Vector2 = Vector2(2.0, 2.7) ## m/s between which a quick walk becomes a run
const STANDS: float = 0.12 ## m/s under which somebody stands
const HALTS: float = 0.8 ## m/s under which somebody who brakes takes the last step to a stand
const SLIPS: float = 0.17 ## m a planted foot may be dragged before it lets go
const STEP_FROM: float = 0.055 ## m a standing foot may be off its place before it steps there
const BOX_FROM: float = 0.18 ## m the same for somebody who boxes, whose feet are never quite still
const BOX_STEP: float = 0.17 ## s that a boxer's step takes
const BOX_SURE: float = 0.5 ## of a step, from where on its end stays the same
const BOX_PACE: float = 4.2 ## m/s at which such a foot goes at most
const STEP_S: float = 0.34
const STEP_QUICK: float = 0.21 ## s, of somebody who turns round fast
const TWISTS: Vector2 = Vector2(0.38, 0.75) ## rad a foot may point away from the body before it steps, and at most
const STEP_HIGH: float = 0.055 ## m
const SETTLE: float = 4.5 ## per second: how fast the body comes to rest over the feet
const LET_GO: float = 11.0 ## per second: how fast a lifted foot comes back into the recording's path
const SURFACE: float = 1.45 ## m the water stands over the feet of somebody upright in it
const CRAWL: Vector2 = Vector2(1.15, 1.4) ## m/s between which breaststroke becomes front crawl
const TREADS: Vector2 = Vector2(0.15, 0.6) ## m/s between which treading water becomes breaststroke

var gait: float = 0.0 ## m/s forwards
var turning: float = 0.0 ## rad/s, left positive
var push: float = 0.0 ## m/s^2 forwards
var swimming: bool = false
var drift := Vector3.ZERO ## m/s, in the world: sideways or backwards in small steps, of somebody who does not walk
var watch := Vector3.INF ## what the eyes are on, in the world; INF, whatever they like
var alert: float = 0.0 ## 0 to 1: knees bent, ready to jump
var acts: Callable ## (turn: see BodyLife.shape): lets somebody else have a last word on the pose
var ground: Callable ## (Vector3) -> m, in the world; unset, the floor is flat
var close: bool = true ## near enough to see the feet
var near: bool = true: ## near enough to see fingers
	set(value):
		if value and not near:
			hands.forget()
		near = value
var life := BodyLife.new() ## breath, weight and what swings
var hands := HandLife.new()
var pastime := Pastime.new() ## what somebody does who only stands about, if they are allowed to
var fight := FightMoves.new() ## the stance and the blows of somebody who boxes, and what a blow does to them
var stroke: float = 0.0 ## 0 gliding to 1 pulling, of a swimmer

static var _fronts: Dictionary = {} ## recording -> what _front() found

var _node: Node3D
var _skeleton: Skeleton3D
var _player := RiderMotionPlayer.new()
var _leg: float = 0.85
var _chain: PackedInt32Array = [] ## thigh, shin, foot; left, then right
var _toes: PackedInt32Array = []
var _arms: PackedInt32Array = [] ## upper arm, forearm, hand; left, then right
var _balls: PackedFloat32Array = [0.0, 0.0] ## m that the ball of each foot is high when it is on the ground
var _pace: PackedFloat32Array = [] ## m/s at which each gait was recorded, for these legs
var _strikes: Array[float] = [] ## where in each gait the left leg is furthest ahead, 0 to 1
var _gaits: Array[StringName] = GAITS
var _phase: float = 0.0
var _idle: float = 0.0
var _speed: float = 0.0 ## m/s, as shown
var _water: float = 0.0 ## 1 when it swims
var _strokes: float = 0.0 ## s
var _strides: float = 0.0 ## 0 standing to 1 in full stride
var _stands: bool = true
var _look: float = 0.0 ## rad the head is turned ahead of a bend
var _drop: float = 0.0
var _sunk: float = 0.0 ## m the hips have come down since _places were taken
var _behind: float = 0.0 ## rad the hips are behind the shoulders
var _held: Array[bool] = [false, false]
var _lock: PackedVector3Array = [Vector3.ZERO, Vector3.ZERO] ## in the world
var _off: PackedVector3Array = [Vector3.ZERO, Vector3.ZERO]
var _stepping: PackedFloat32Array = [-1.0, -1.0] ## s into a step on the spot
var _from: PackedVector3Array = [Vector3.ZERO, Vector3.ZERO]
var _to: PackedVector3Array = [Vector3.INF, Vector3.INF] ## where a boxer's step goes
var _aim: PackedFloat32Array = [0.0, 0.0] ## rad, in the world: where a planted foot points, against the body
var _turned: PackedFloat32Array = [0.0, 0.0] ## rad the hips and the stance turn each foot in the pose
var _twist: PackedFloat32Array = [0.0, 0.0] ## rad each foot is turned from where the recording has it
var _soles: PackedVector3Array = [Vector3.INF, Vector3.INF] ## where each foot was, in the world
var _was := Vector3.INF
var _hands := Vector2.INF
var _out: Array[bool] = [false, false] ## hands that are over the water
var _whole: Array[Transform3D] = []
var _above: PackedInt32Array = []
var _moved: PackedInt32Array = [] ## all bones but the fingers, which hang as they are
var _bone: Dictionary = {} ## name -> index
var _called: Dictionary[StringName, int] = {} ## the same
var _upper: PackedInt32Array = [] ## trunk, head and arms, each after the one it hangs from
var _turns: Array[Quaternion] = [] ## what each bone is still to be turned by, in the skeleton's space
var _places: Array[Transform3D] = [] ## where the bones of _upper are, in the skeleton's space
var _known: bool = false ## _places are those of this frame, before the hips came down


func setup(node: Node3D, skeleton: Skeleton3D) -> void:
	_node = node
	_skeleton = skeleton
	_leg = _player.leg_length(skeleton)
	hands.setup(skeleton)
	for bone: StringName in BONES:
		_chain.append(skeleton.find_bone(bone))
	_toes = [skeleton.find_bone("LeftToes"), skeleton.find_bone("RightToes")]
	for side: int in 2:
		_balls[side] = skeleton.get_bone_global_rest(_toes[side]).origin.y
	for i: int in skeleton.get_bone_count():
		_above.append(skeleton.get_bone_parent(i))
		_bone[skeleton.get_bone_name(i)] = i
		_called[StringName(skeleton.get_bone_name(i))] = i
		var called: String = skeleton.get_bone_name(i)
		if not ["Thumb", "Index", "Middle", "Ring", "Little"].any(func(finger: String) -> bool: return called.contains(finger)):
			_moved.append(i)
	for bone: String in ["Spine", "Chest", "UpperChest", "Neck", "Head", "LeftShoulder", "LeftUpperArm", "LeftLowerArm", "LeftHand",
			"RightShoulder", "RightUpperArm", "RightLowerArm", "RightHand"]:
		_upper.append(_index(bone))
	for side: String in ["Left", "Right"]:
		for bone: String in ["UpperArm", "LowerArm", "Hand"]:
			_arms.append(_index(side + bone))
	_turns.resize(skeleton.get_bone_count())
	_turns.fill(Quaternion.IDENTITY)
	_places.resize(skeleton.get_bone_count())
	_walks_as(GAITS)



## The recordings somebody walks and runs by.
func _walks_as(gaits: Array[StringName]) -> void:
	_gaits = gaits
	_strikes.clear()
	_pace.clear()
	for name: StringName in gaits:
		_strikes.append(_front(RiderMotionPlayer.load_motion(name)))
		_pace.append(RiderMotionPlayer.load_motion(name).speed * _leg)


## So that no two people breathe or step together: any number of their own. Nor do they walk alike.
func starts(at: float) -> void:
	if _skeleton != null:
		var easy: bool = roundi(at * 10.0) % 3 != 0
		if easy != (_gaits[0] == EASY):
			_walks_as(EASY_GAITS if easy else GAITS)
	_phase = fposmod(at * 0.37, 1.0)
	_idle = at * 0.83
	_strokes = at * 0.61
	life.setup(roundi(at * 10.0))
	hands.starts(roundi(at * 10.0))
	pastime.starts(roundi(at * 10.0))


## Forgets where the feet stood: after being put somewhere else.
func placed() -> void:
	_was = Vector3.INF
	hands.forget()


## Where in a gait the left leg swings furthest to the front, 0 to 1, from its first harmonic: the
## recordings are laid over each other there.
func _front(motion: RiderMotion) -> float:
	if _fronts.has(motion):
		return _fronts[motion]
	var sum := Vector2.ZERO
	for i: int in 32:
		var pose: Array[Transform3D] = _player.sample(motion, motion.duration() * i / 32.0, _skeleton)
		var ahead: float = _global(pose, _chain[5]).origin.z - _global(pose, _chain[2]).origin.z
		sum += Vector2.from_angle(TAU * i / 32.0) * ahead
	_fronts[motion] = fposmod(sum.angle() / TAU, 1.0)
	return _fronts[motion]


## Whether a foot is down and stays where it is.
func stands_on(side: int) -> bool:
	return _held[side] and _stepping[side] < 0.0


func step(delta: float) -> void:
	var here: Transform3D = _node.get_global_transform_interpolated() if _node.is_inside_tree() else _node.transform
	if _was == Vector3.INF or here.origin.distance_to(_was) > 1.5:
		_held = [false, false]
		_off.fill(Vector3.ZERO)
		_stepping.fill(-1.0)
		_to.fill(Vector3.INF)
		_twist.fill(0.0)
		_drop = 0.0
		_soles.fill(Vector3.INF)
	_was = here.origin
	_speed = lerpf(_speed, gait, 1.0 - exp(-14.0 * delta)) if delta > 0.0 else gait
	_stands = _speed < STANDS or gait < HALTS and (push < -1.5 or _stands and push < 0.5)
	_water = move_toward(_water, float(swimming), delta * 2.2) if delta > 0.0 else float(swimming)
	_player.ik = close
	_player.fingers = false
	fight.step(delta)
	_known = false
	var pose: Array[Transform3D]
	var planted: int = 3
	if _water < 1.0:
		var land: Array = _on_land(delta)
		pose = land[0]
		planted = land[1]
	if _water > 0.0:
		var afloat: Array[Transform3D] = _in_water(delta)
		pose = afloat if _water >= 1.0 else _mix(pose, afloat, smoothstep(0.0, 1.0, _water))
	_bend(pose, delta)
	if _water <= 0.0 and close:
		_hold_feet(pose, planted, delta)
	else:
		_held = [false, false]
		_twist.fill(0.0)
	if close and near:
		_move_hands(pose, delta)
	for i: int in _moved:
		_skeleton.set_bone_pose(i, pose[i])


func _move_hands(pose: Array[Transform3D], delta: float) -> void:
	var places: Array[Transform3D] = []
	for i: int in [_arms[1], _arms[4], _arms[2], _arms[5]]:
		places.append(_places[i].translated(Vector3.DOWN * _sunk) if _known else _global(pose, i))
	var turns: Array[Quaternion] = hands.step(delta, smoothstep(RUNS.x, RUNS.y, _speed), _water, _speed < 0.05,
			[places[0], places[1]], [places[2], places[3]])
	for side: int in 2:
		var hand: int = _arms[side * 3 + 2]
		if turns[side] != Quaternion.IDENTITY:
			var above: Basis = places[side].basis
			pose[hand].basis = above.inverse() * Basis(turns[side]) * above * pose[hand].basis
		if _water <= 0.0:
			pose[hand].basis = Basis(hands.wrist(side, pose[hand].basis.get_rotation_quaternion(), delta))


## Pose on dry land, and which feet are on the ground (bit 0 left, bit 1 right).
func _on_land(delta: float) -> Array:
	_idle += delta
	# Slower than the slowest walk the steps get shorter, by mixing in standing still.
	var whole: float = 0.0 if _stands else smoothstep(0.0, 1.0, clampf(_speed / (_pace[0] * 0.8), 0.0, 1.0))
	var strode: float = maxf(whole, _strides - SETTLE * delta) if delta > 0.0 else whole
	var boxes: float = smoothstep(0.0, 1.0, fight.weight) if _water <= 0.0 else 0.0
	pastime.step(delta, close and _stands and _strides < 0.05 and alert < 0.05
			and drift == Vector3.ZERO and absf(turning) < 0.3 and _water <= 0.0, watch != Vector3.INF)
	# In full stride nothing of it is seen.
	var stand: Array[Transform3D] = []
	if strode < 0.99 or boxes > 0.0:
		stand = _player.sample(RiderMotionPlayer.load_motion(&"stand_idle"), _idle, _skeleton)
		_hang_arms(stand, 1.3)
	if pastime.weight > 0.0 and not stand.is_empty():
		pastime.lay(stand, _player, _skeleton, _index)
	life.led = 0.0 if pastime.is_talk() else pastime.weight # who talks looks where they like
	var boxing: Array[Transform3D] = []
	if boxes > 0.0:
		boxing = fight.pose(_player, _skeleton, _mix)
		stand = _mix(stand, boxing, boxes) if boxes < 1.0 else boxing
	_strides = strode
	if _strides < 0.01:
		return [stand, fight.planted() if _boxes() else 3]
	var first: int = 0
	var blend: float = 1.0
	if _speed < _pace[1]:
		blend = clampf(inverse_lerp(_pace[0], _pace[1], _speed), 0.0, 1.0)
	elif _speed < RUNS.y:
		first = 1
		blend = smoothstep(RUNS.x, RUNS.y, _speed)
	else:
		first = 2
		blend = clampf(inverse_lerp(maxf(_pace[2], RUNS.y), _pace[3], _speed), 0.0, 1.0)
	var a: RiderMotion = RiderMotionPlayer.load_motion(_gaits[first])
	var b: RiderMotion = RiderMotionPlayer.load_motion(_gaits[first + 1])
	var stride: float = lerpf(a.speed * a.duration(), b.speed * b.duration(), blend) * _leg * _node.scale.y * maxf(_strides, 0.25)
	_phase = fposmod(_phase + delta * _speed / stride, 1.0)
	var pose: Array[Transform3D] = _player.sample(a, (_phase + _strikes[first]) * a.duration(), _skeleton)
	if not close:
		if blend > 0.5:
			pose = _player.sample(b, (_phase + _strikes[first + 1]) * b.duration(), _skeleton)
	elif blend > 0.01:
		pose = _mix(pose, _player.sample(b, (_phase + _strikes[first + 1]) * b.duration(), _skeleton), blend)
	_hang_arms(pose, 1.0 - smoothstep(RUNS.x, RUNS.y, _speed))
	if _strides < 0.99:
		pose = _mix(stand, pose, smoothstep(0.0, 1.0, _strides))
	if boxes > 0.0:
		fight.lay_over(pose, boxing, _index, boxes * _strides)
	if _stands:
		return [pose, 3]
	var main: RiderMotion = a if blend < 0.5 else b
	var at: float = fposmod(_phase + _strikes[first if blend < 0.5 else first + 1], 1.0)
	var frame: int = mini(int(at * main.frame_count), main.frame_count - 1)
	return [pose, int(main.weights[frame * 2] > 225) | int(main.weights[frame * 2 + 1] > 225) << 1]


## Stands and boxes: the feet then go where the recorded ones do.
func _boxes() -> bool:
	return fight.weight > 0.5 and _stands and _strides < 0.05


## The recorded walker carried the forearms high: most people let them hang.
func _hang_arms(pose: Array[Transform3D], weight: float) -> void:
	if weight <= 0.0 or not close:
		return
	for side: int in 2:
		var arm: int = _arms[side * 3]
		var elbow: int = _arms[side * 3 + 1]
		var from: Basis
		var upper: Transform3D = _global(pose, _above[arm])
		from = upper.basis
		upper = upper * pose[arm]
		var lower: Transform3D = upper * pose[elbow]
		var above: Vector3 = (lower.origin - upper.origin).normalized()
		var below: Vector3 = (lower * pose[_arms[side * 3 + 2]].origin - lower.origin).normalized()
		pose[elbow].basis = upper.basis.inverse() * Basis(Quaternion.IDENTITY.slerp(Quaternion(below, above), 0.5 * weight)) * lower.basis
		var out: float = side * 2.0 - 1.0
		var falls: Quaternion
		if weight > 1.0:
			# Standing, the whole arm falls beside the thigh.
			falls = Quaternion.IDENTITY.slerp(Quaternion(above, Vector3(0.13 * out, -1.0, 0.0).normalized()), 0.6)
		else:
			# Walking, it swings as recorded, but close by the hips.
			falls = Quaternion(above, Vector3(lerpf(above.x, 0.10 * out, 0.6 * weight), above.y, above.z).normalized())
		pose[arm].basis = from.inverse() * Basis(falls) * upper.basis


## Treading water, breaststroke and front crawl. The body is laid along the surface, which stands
## SURFACE over the node.
func _in_water(delta: float) -> Array[Transform3D]:
	var crawls: float = smoothstep(CRAWL.x, CRAWL.y, _speed)
	var swims: float = smoothstep(TREADS.x, TREADS.y, _speed)
	_strokes += delta * lerpf(lerpf(0.8, 1.0, swims), clampf(_speed / 1.35, 0.95, 1.25), crawls)
	var breast: RiderMotion = RiderMotionPlayer.load_motion(&"swim_breast")
	var crawl: RiderMotion = RiderMotionPlayer.load_motion(&"swim_crawl")
	var pose: Array[Transform3D] = _player.sample(breast, _strokes, _skeleton)
	if crawls >= 1.0:
		pose = _player.sample(crawl, _strokes, _skeleton)
	elif crawls > 0.0:
		pose = _mix(pose, _player.sample(crawl, _strokes, _skeleton), crawls)
	var hips: int = _index("Hips")
	# From lying to upright.
	var up := Basis(Vector3.RIGHT, deg_to_rad(lerpf(64.0, lerpf(-9.0, -15.0, crawls), swims)))
	pose[hips] = Transform3D(up * pose[hips].basis, Vector3.ZERO)
	if swims > 0.0:
		_stretch(pose, swims, crawls)
	if swims < 1.0:
		_scull(pose, 1.0 - swims)
	_measure(pose)
	var head: Vector3 = _whole[_index("Head")].origin
	var chest: Vector3 = _whole[_index("Chest")].origin
	# Upright the mouth is just clear of the water; lying, the shoulders are just under it.
	var wave: float = sin(_strokes * TAU / breast.duration() * 2.0) * 0.025
	var upright: float = SURFACE + 0.10 + wave - head.y
	var lying: float = SURFACE - lerpf(0.13, 0.05, crawls) - chest.y * 0.75
	pose[hips].origin = Vector3(0.0, lerpf(upright, lying, swims), lerpf(0.05, 0.35, swims))
	_keep_under(pose, lerpf(-0.10, 0.0, crawls))
	for side: int in 2:
		var hand: Vector3 = _global(pose, _index("LeftHand" if side == 0 else "RightHand")).origin
		if hand.y > SURFACE + 0.05:
			_out[side] = true
		elif _out[side] and hand.y < SURFACE:
			_out[side] = false
			if _water > 0.9:
				dipped.emit(_node.global_transform * hand)
	# How hard the arms pull: how fast the hands go back along the body.
	var left: float = _whole[_index("LeftHand")].origin.z
	var right: float = _whole[_index("RightHand")].origin.z
	if delta > 0.0 and _hands != Vector2.INF:
		stroke = lerpf(stroke, clampf(maxf(left - _hands.x, right - _hands.y) / delta * 0.6, 0.0, 1.0), 1.0 - exp(-8.0 * delta))
	_hands = Vector2(left, right)
	return pose


## Feet that would come out of the water bend less at the knee.
func _keep_under(pose: Array[Transform3D], highest: float) -> void:
	for side: int in 2:
		var knee: Vector3 = _global(pose, _chain[side * 3 + 1]).origin
		var toes: Vector3 = _global(pose, _toes[side]).origin
		var over: float = maxf(toes.y, _global(pose, _chain[side * 3 + 2]).origin.y) - SURFACE - highest
		if over > 0.0:
			var along: float = maxf(toes.z - knee.z, 0.25)
			_turn(pose, _chain[side * 3 + 1], Quaternion(Vector3.RIGHT, atan2(over, along)))


## The recorded swimmers lay on a bench, with the legs hanging over its end: in water they trail, the
## toes point back, and somebody at breaststroke looks where he goes.
func _stretch(pose: Array[Transform3D], weight: float, crawls: float) -> void:
	for side: int in 2:
		_turn(pose, _chain[side * 3], Quaternion(Vector3.RIGHT, deg_to_rad(-lerpf(6.0, 16.0, crawls)) * weight))
		var foot: int = _chain[side * 3 + 2]
		var shin: Vector3 = (_global(pose, foot).origin - _global(pose, _chain[side * 3 + 1]).origin).normalized()
		var toes: Vector3 = (_global(pose, _toes[side]).origin - _global(pose, foot).origin).normalized()
		var bent: Quaternion = Quaternion(toes, shin)
		_turn(pose, foot, Quaternion.IDENTITY.slerp(bent, lerpf(0.35, 0.75, crawls) * weight))
	_turn(pose, _index("Neck"), Quaternion(Vector3.RIGHT, deg_to_rad(lerpf(14.0, 4.0, crawls)) * weight))
	_turn(pose, _index("Head"), Quaternion(Vector3.RIGHT, deg_to_rad(lerpf(16.0, 0.0, crawls)) * weight))


## The arms of somebody who treads water: out to the front, sweeping in and out, palms pressing down.
func _scull(pose: Array[Transform3D], weight: float) -> void:
	var beat: float = _strokes * TAU / 1.5
	for side: int in 2:
		var out: float = -1.0 if side == 0 else 1.0
		var name: String = "Left" if side == 0 else "Right"
		var sweep: float = sin(beat + side * 0.5)
		var upper := Vector3(out * (0.62 + 0.16 * sweep), -0.62 - 0.08 * cos(beat), -0.42)
		var lower := Vector3(out * (0.25 + 0.55 * sweep), -0.10 + 0.14 * cos(beat), -0.85)
		_point(pose, name + "UpperArm", name + "LowerArm", upper.normalized(), weight)
		_point(pose, name + "LowerArm", name + "Hand", lower.normalized(), weight)


## Turns a bone so that the next one lies that way from it, by the shortest turn.
func _point(pose: Array[Transform3D], bone: String, next: String, way: Vector3, weight: float) -> void:
	var i: int = _index(bone)
	var now: Vector3 = (_global(pose, _index(next)).origin - _global(pose, i).origin).normalized()
	_turn(pose, i, Quaternion.IDENTITY.slerp(Quaternion(now, way), weight))


## Turns a bone, and what hangs from it, in the skeleton's space.
func _turn(pose: Array[Transform3D], bone: int, by: Quaternion) -> void:
	var above: Basis = _global(pose, _above[bone]).basis if _above[bone] >= 0 else Basis.IDENTITY
	pose[bone].basis = above.inverse() * Basis(by) * above * pose[bone].basis


## Between two poses; writes over the first.
func _mix(from: Array[Transform3D], to: Array[Transform3D], weight: float) -> Array[Transform3D]:
	for i: int in _moved:
		from[i] = from[i].interpolate_with(to[i], weight)
	return from


func _index(bone: String) -> int:
	return _bone.get(bone, -1)


func _global(pose: Array[Transform3D], bone: int) -> Transform3D:
	var result: Transform3D = pose[bone]
	var up: int = _above[bone]
	while up >= 0:
		result = pose[up] * result
		up = _above[up]
	return result


func _measure(pose: Array[Transform3D]) -> void:
	_whole.resize(pose.size())
	for i: int in pose.size():
		_whole[i] = _global(pose, i) if _above[i] >= i else (_whole[_above[i]] * pose[i] if _above[i] >= 0 else pose[i])


## Leaning into a bend and into gathering speed, the head first, and all that the body does by itself.
func _bend(pose: Array[Transform3D], delta: float) -> void:
	var ease: float = 1.0 - exp(-6.0 * delta) if delta > 0.0 else 1.0
	var land: float = 1.0 - _water
	var wanted := Vector2(clampf(push * 0.022, -0.10, 0.14), clampf(_speed * turning / 9.81 * 0.7, -0.22, 0.22)) * land
	life.step(delta, _speed, push, turning, wanted, _water > 0.5)
	var lean: Vector2 = life.lean
	_look = lerpf(_look, clampf(turning * 0.16, -0.55, 0.55) if watch == Vector3.INF else 0.0, ease)
	_watching(delta)
	_turned.fill(0.0)
	var hips: int = _index("Hips")
	if lean.length() > 0.002:
		# About the feet, so that these stay where they are.
		var tilt := Basis(Vector3.RIGHT, -lean.x) * Basis(Vector3.BACK, lean.y)
		pose[hips] = Transform3D(tilt, Vector3.ZERO) * pose[hips]
	if close and _water <= 0.0:
		pose[hips].origin.y -= maxf(life.give, -0.012) + 0.055 * alert * (1.0 - _strides) + fight.sinks() - fight.drives()
		pose[hips].origin.z -= fight.goes_in()
		var rests: float = life.shift * (1.0 - _strides)
		pose[hips].origin += Vector3(rests * 0.045, -absf(rests) * 0.008, 0.0)
		_turn(pose, hips, Quaternion(Vector3.BACK, rests * 0.055))
		# Turning on the spot goes from the head down: the hips come after the shoulders, the feet last.
		_behind = lerpf(_behind, clampf(turning * 0.075, -0.32, 0.32) * (1.0 - _strides), ease)
		if absf(_behind) > 0.004:
			_turn(pose, hips, Quaternion(Vector3.UP, -_behind))
			_turn(pose, _index("Spine"), Quaternion(Vector3.UP, _behind * 0.55))
			_turn(pose, _index("Chest"), Quaternion(Vector3.UP, _behind * 0.75))
		for side: int in 2:
			var out: float = (life.toes_out[side] - 0.08) * (1.0 if side == 0 else -1.0) * (1.0 - _strides)
			_turn(pose, _chain[side * 3 + 2], Quaternion(Vector3.UP, out))
			_turned[side] = out - (_behind if absf(_behind) > 0.004 else 0.0)
		life.shape(_turn_later, _strides, smoothstep(RUNS.x, RUNS.y, _speed), _phase * TAU)
		if acts.is_valid():
			acts.call(_turn_later)
		fight.shape(_turn_later)
	if absf(_look) > 0.005 and close:
		_turn_later(&"Neck", Quaternion(Vector3.UP, _look * 0.4))
		_turn_later(&"Head", Quaternion(Vector3.UP, _look * 0.6))
	if close:
		_turn_all(pose)


## Turns a bone of _upper, in the skeleton's space, when _turn_all() comes to it.
func _turn_later(bone: StringName, by: Quaternion) -> void:
	var i: int = _called[bone]
	_turns[i] = by * _turns[i]


## From the hips up in one go: measuring the whole chain again for every turn costs far more.
func _turn_all(pose: Array[Transform3D]) -> void:
	var hips: int = _index("Hips")
	_places[hips] = _global(pose, hips)
	for i: int in _upper:
		var above: Transform3D = _places[_above[i]]
		var place: Transform3D = above * pose[i]
		if _turns[i] != Quaternion.IDENTITY:
			place.basis = Basis(_turns[i]) * place.basis
			pose[i].basis = above.basis.inverse() * place.basis
			_turns[i] = Quaternion.IDENTITY
		_places[i] = place
	_known = true
	_sunk = 0.0


## The head goes to what is watched, and the shoulders with it when that is far round.
func _watching(delta: float) -> void:
	if watch == Vector3.INF or not close or not _node.is_inside_tree():
		life.watches(false, Vector2.ZERO)
		return
	var way: Vector3 = _node.global_basis.orthonormalized().inverse() * (watch - _node.global_position) - Vector3.UP * 1.6
	var level: float = Vector2(way.x, way.z).length()
	life.watches(true, Vector2(atan2(-way.x, -way.z), clampf(atan2(-way.y, maxf(level, 0.3)), -0.5, 0.6)))


## Keeps the feet that are down where they were put, and on the ground wherever that is.
func _hold_feet(pose: Array[Transform3D], planted: int, delta: float) -> void:
	var world: Transform3D = _skeleton.get_global_transform_interpolated() if _skeleton.is_inside_tree() else _skeleton.transform
	var back: Transform3D = world.affine_inverse()
	var hips: int = _index("Hips")
	var boxes: bool = _boxes()
	var stands: bool = _stands
	var yaw: float = atan2(world.basis.z.x, world.basis.z.z)
	# Where each foot of the pose points: the hips and the stance turn it as well as the body.
	var points: PackedFloat32Array = [0.0, 0.0]
	for side: int in 2:
		points[side] = yaw + _turned[side]
	var hurry: float = clampf(maxf(absf(turning) / 4.0, drift.length() / 1.1), 0.0, 1.0)
	var step_s: float = BOX_STEP if boxes else lerpf(STEP_S, STEP_QUICK, hurry)
	# Turning, a foot is put down ahead of the body, to where that will be.
	var lead: float = clampf(turning * step_s * 0.45, -0.4, 0.4) if stands else 0.0
	var further: Vector3 = (drift * step_s * 0.5).limit_length(0.34) if stands else Vector3.ZERO
	var thighs: PackedVector3Array = [Vector3.ZERO, Vector3.ZERO]
	var ankles: PackedVector3Array = [Vector3.ZERO, Vector3.ZERO]
	var balls: PackedVector3Array = [Vector3.ZERO, Vector3.ZERO]
	for side: int in 2:
		var thigh: int = _chain[side * 3]
		var place: Transform3D = _global(pose, _above[thigh]) * pose[thigh]
		thighs[side] = place.origin
		place = place * pose[_chain[side * 3 + 1]] * pose[_chain[side * 3 + 2]]
		ankles[side] = place.origin
		balls[side] = place * pose[_toes[side]].origin
	if stands and not (_held[0] or _held[1]) and _stepping[0] < 0.0 and _stepping[1] < 0.0:
		# Stopped with both feet in the air: the lower one lands first.
		var first: int = 0 if balls[0].y < balls[1].y else 1
		_held[first] = true
		_aim[first] = points[first] + _twist[first]
		_lock[first] = world * (balls[first] + life.stance[first] * (1.0 - _strides)) + _off[first]
	var goals: PackedVector3Array = [Vector3.ZERO, Vector3.ZERO]
	var rises: PackedFloat32Array = [0.0, 0.0]
	for side: int in 2:
		# The toes are what stays: the heel comes up over them.
		var ball: Vector3 = balls[side]
		var foot: Vector3 = world * (Basis(Vector3.UP, lead * hurry) * (ball + life.stance[side] * (1.0 - _strides))) + further
		var goal: Vector3 = foot
		var lift: float = 0.0
		# A boxer's foot is on the ground until it steps, whatever the recorded one does meanwhile.
		var down: bool = boxes or planted & (1 << side) != 0
		if _stepping[side] >= 0.0:
			_stepping[side] += delta
			var done: float = clampf(_stepping[side] / step_s, 0.0, 1.0)
			_twist[side] = lerpf(angle_difference(points[side], _aim[side]), lead, smoothstep(0.0, 1.0, done))
			var to: Vector3 = foot
			if boxes:
				# To where the body will be when it lands, and from halfway on it does not change its mind.
				if done < BOX_SURE or _to[side] == Vector3.INF:
					_to[side] = foot + (drift * step_s * (1.0 - done)).limit_length(0.3)
				to = _to[side]
			goal = _from[side].lerp(to, smoothstep(0.0, 1.0, done))
			lift = sin(done * PI) * STEP_HIGH * clampf(Vector2(_from[side].x - to.x, _from[side].z - to.z).length() / 0.15, 0.2, 1.0)
			if done >= 1.0 or not stands:
				_stepping[side] = -1.0
				_to[side] = Vector3.INF
				_held[side] = stands
				_lock[side] = goal
				_aim[side] = points[side] + _twist[side]
				_off[side] = goal - foot
				if stands:
					life.lands(0.05 if boxes else 0.12)
		elif stands and not _held[side]:
			# The leg that was swinging comes to stand beside the other one.
			_stepping[side] = 0.0
			_aim[side] = points[side] + _twist[side]
			_from[side] = _soles[side] if boxes and _soles[side] != Vector3.INF else foot + _off[side]
			goal = _from[side]
		elif down:
			if not _held[side]:
				_held[side] = true
				_aim[side] = points[side] + _twist[side]
				_lock[side] = foot + _off[side]
				if delta > 0.0 and _speed > STANDS:
					life.lands(minf(0.13 * _speed, 0.62))
			goal = _lock[side]
			# It keeps pointing where it was put down, and turns on its ball only when the leg can no more.
			_twist[side] = clampf(angle_difference(points[side], _aim[side]), -TWISTS.y, TWISTS.y)
			_aim[side] = points[side] + _twist[side]
			var away: float = Vector2(goal.x - foot.x, goal.z - foot.z).length()
			# Left far behind it comes up as soon as the other foot is about to land.
			var free: bool = _stepping[1 - side] < 0.0 or away > SLIPS and _stepping[1 - side] > step_s * (0.6 if away < SLIPS * 2.2 else 0.25)
			if stands and free and (away > (BOX_FROM if boxes else STEP_FROM) or absf(_twist[side]) > TWISTS.x):
				_stepping[side] = 0.0
				_from[side] = _lock[side]
			elif not stands and away > SLIPS:
				_held[side] = false
				_off[side] = goal - foot
			elif away > SLIPS * (2.3 if boxes else 3.0):
				# Turned a long way at once: it is dragged rather than the leg twisted.
				_lock[side] = foot + (goal - foot) * (SLIPS * (2.3 if boxes else 3.0) / away)
				goal = _lock[side]
		else:
			if _held[side]:
				_held[side] = false
				_off[side] = _lock[side] - foot
			_off[side] *= exp(-LET_GO * delta)
			_twist[side] *= exp(-LET_GO * delta)
			goal = foot + _off[side]
		if boxes and _soles[side] != Vector3.INF and delta > 0.0:
			# From one recording into the next a foot takes a quick step, and no jump.
			var goes := Vector2(goal.x - _soles[side].x, goal.z - _soles[side].z)
			if goes.length() > BOX_PACE * delta:
				lift = maxf(lift, minf(goes.length() * 0.3, 0.05))
				goes = goes.limit_length(BOX_PACE * delta)
				goal = Vector3(_soles[side].x + goes.x, goal.y, _soles[side].z + goes.y)
				if _held[side] and _stepping[side] < 0.0:
					_lock[side] = goal
				elif not _held[side]:
					_off[side] = goal - foot
		_soles[side] = goal
		var level: float = world.origin.y + _balls[side] * _node.scale.y
		goal.y = lerpf(foot.y, level, smoothstep(0.0, 1.0, fight.weight) if boxes else 0.0) + lift
		if fight.weight > 0.0:
			goal.y = maxf(goal.y, level) # the recorded boxers are taller, and would stand in the ground
		if ground.is_valid():
			rises[side] = clampf(float(ground.call(goal)) - world.origin.y, -0.45, 0.45)
			goal.y += rises[side]
		goals[side] = back * goal + Basis(Vector3.UP, _twist[side]) * (ankles[side] - ball)
	# The hips come down with the lower foot, and as far as a planted leg needs to reach.
	# Shoved or boxing one does not sink over a foot left behind: that is dragged along.
	var sinks: float = 0.07 if fight.weight > 0.0 or drift.length() > 0.5 else 0.5
	var need: float = -minf(minf(rises[0], rises[1]), 0.0)
	for side: int in 2:
		var hip: Vector3 = thighs[side]
		var reach: float = _leg * 0.997
		var away: Vector3 = goals[side] - hip
		var level: float = sqrt(maxf(reach * reach - away.x * away.x - away.z * away.z, 0.0))
		if _held[side]:
			need = maxf(need, minf(-level - away.y, sinks) if -away.y > level else 0.0)
	_drop = lerpf(_drop, clampf(need, 0.0, 0.5), 1.0 - exp(-13.0 * delta)) if delta > 0.0 else need
	pose[hips].origin.y -= _drop
	_sunk = _drop
	for side: int in 2:
		_reach(pose, side, goals[side], _twist[side])


## Bends a leg so that the ankle comes to a place; the foot keeps its own direction, turned by `twist`,
## and the knee follows it part of the way.
func _reach(pose: Array[Transform3D], side: int, goal: Vector3, twist: float) -> void:
	var thigh: int = _chain[side * 3]
	var shin: int = _chain[side * 3 + 1]
	var foot: int = _chain[side * 3 + 2]
	var above: Transform3D = _global(pose, _above[thigh])
	var upper: Transform3D = above * pose[thigh]
	var lower: Transform3D = upper * pose[shin]
	var end: Transform3D = lower * pose[foot]
	if end.origin.distance_squared_to(goal) < 1e-8 and absf(twist) < 0.002:
		return
	var a: float = upper.origin.distance_to(lower.origin)
	var b: float = lower.origin.distance_to(end.origin)
	var way: Vector3 = goal - upper.origin
	var far: float = clampf(way.length(), absf(a - b) + 0.01, (a + b) * 0.9995)
	var axis: Vector3 = way.normalized()
	var old: Vector3 = (end.origin - upper.origin).normalized()
	var knee: Vector3 = lower.origin - upper.origin
	var pole: Vector3 = knee - old * knee.dot(old)
	# A straight leg bends to the front.
	pole += above.basis.orthonormalized() * Vector3.FORWARD * a * 0.05 if pole.length() < 0.02 else Vector3.ZERO
	pole = Basis(Vector3.UP, twist * 0.55) * Basis(Quaternion(old, axis)) * pole
	pole = (pole - axis * pole.dot(axis)).normalized()
	var along: float = clampf((a * a + far * far - b * b) / (2.0 * a * far), -1.0, 1.0)
	var bent: Vector3 = axis * a * along + pole * a * sqrt(1.0 - along * along)
	var turn_a := Basis(Quaternion(knee.normalized(), bent.normalized()))
	var carried: Vector3 = turn_a * (end.origin - lower.origin)
	var turn_b := Basis(Quaternion(carried.normalized(), (axis * far - bent).normalized())) * turn_a
	var new_upper: Basis = turn_a * upper.basis
	var new_lower: Basis = turn_b * lower.basis
	pose[thigh].basis = above.basis.inverse() * new_upper
	pose[shin].basis = new_upper.inverse() * new_lower
	pose[foot].basis = new_lower.inverse() * (Basis(Vector3.UP, twist) * end.basis)
