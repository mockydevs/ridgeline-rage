class_name PersonMotion
extends RefCounted
## How somebody on foot moves: recordings of real people standing, walking, running and swimming,
## blended by speed. A foot stays where it is put down until it is lifted, on slopes and kerbs too,
## and somebody who stops or turns on the spot takes the small steps that needs.

const BONES: Array[StringName] = [&"LeftUpperLeg", &"LeftLowerLeg", &"LeftFoot", &"RightUpperLeg", &"RightLowerLeg", &"RightFoot"]
const GAITS: Array[StringName] = [&"walk_slow", &"walk", &"run_loop_b", &"run_loop_a"]
const STANDS: float = 0.12 ## m/s under which somebody stands
const SLIPS: float = 0.17 ## m a planted foot may be dragged before it lets go
const STEP_FROM: float = 0.055 ## m a standing foot may be off its place before it steps there
const STEP_S: float = 0.34
const STEP_HIGH: float = 0.055 ## m
const LET_GO: float = 11.0 ## per second: how fast a lifted foot comes back into the recording's path
const SURFACE: float = 1.45 ## m the water stands over the feet of somebody upright in it
const CRAWL: Vector2 = Vector2(1.15, 1.4) ## m/s between which breaststroke becomes front crawl
const TREADS: Vector2 = Vector2(0.15, 0.6) ## m/s between which treading water becomes breaststroke

var gait: float = 0.0 ## m/s forwards
var turning: float = 0.0 ## rad/s, left positive
var push: float = 0.0 ## m/s^2 forwards
var swimming: bool = false
var ground: Callable ## (Vector3) -> m, in the world; unset, the floor is flat
var close: bool = true ## near enough to see the feet
var stroke: float = 0.0 ## 0 gliding to 1 pulling, of a swimmer

var _node: Node3D
var _skeleton: Skeleton3D
var _player := RiderMotionPlayer.new()
var _leg: float = 0.85
var _chain: PackedInt32Array = [] ## thigh, shin, foot; left, then right
var _strikes: Array[float] = [] ## where in each gait the left foot comes down, 0 to 1
var _phase: float = 0.0
var _idle: float = 0.0
var _speed: float = 0.0 ## m/s, as shown
var _water: float = 0.0 ## 1 when it swims
var _strokes: float = 0.0 ## s
var _lean := Vector2.ZERO ## forwards, to the left; rad
var _look: float = 0.0 ## rad the head is turned ahead of a bend
var _drop: float = 0.0
var _held: Array[bool] = [false, false]
var _lock: PackedVector3Array = [Vector3.ZERO, Vector3.ZERO] ## in the world
var _off: PackedVector3Array = [Vector3.ZERO, Vector3.ZERO]
var _stepping: PackedFloat32Array = [-1.0, -1.0] ## s into a step on the spot
var _from: PackedVector3Array = [Vector3.ZERO, Vector3.ZERO]
var _was := Vector3.INF
var _hands := Vector2.INF
var _whole: Array[Transform3D] = []
var _above: PackedInt32Array = []


func setup(node: Node3D, skeleton: Skeleton3D, who: float) -> void:
	_node = node
	_skeleton = skeleton
	_leg = _player.leg_length(skeleton)
	for bone: StringName in BONES:
		_chain.append(skeleton.find_bone(bone))
	for i: int in skeleton.get_bone_count():
		_above.append(skeleton.get_bone_parent(i))
	for name: StringName in GAITS:
		_strikes.append(_strike(RiderMotionPlayer.load_motion(name)))
	# No two people breathe or step together.
	_phase = fposmod(who * 0.37, 1.0)
	_idle = who * 0.83
	_strokes = who * 0.61


## Forgets where the feet stood: after being put somewhere else.
func placed() -> void:
	_was = Vector3.INF


static func _strike(motion: RiderMotion) -> float:
	for i: int in motion.frame_count:
		if motion.contacts[i] & 1 == 1 and motion.contacts[posmod(i - 1, motion.frame_count)] & 1 == 0:
			return float(i) / motion.frame_count
	return 0.0


func step(delta: float) -> void:
	var here: Transform3D = _node.get_global_transform_interpolated() if _node.is_inside_tree() else _node.transform
	if _was == Vector3.INF or here.origin.distance_to(_was) > 1.5:
		_held = [false, false]
		_off.fill(Vector3.ZERO)
		_stepping.fill(-1.0)
		_drop = 0.0
	_was = here.origin
	_speed = lerpf(_speed, gait, 1.0 - exp(-14.0 * delta)) if delta > 0.0 else gait
	_water = move_toward(_water, float(swimming), delta * 2.2) if delta > 0.0 else float(swimming)
	_player.ik = close
	_player.fingers = close
	var pose: Array[Transform3D]
	var planted: int = 3
	if _water < 1.0:
		var land: Array = _on_land(delta)
		pose = land[0]
		planted = land[1]
	if _water > 0.0:
		var afloat: Array[Transform3D] = _in_water(delta)
		pose = afloat if _water >= 1.0 else RiderMotionPlayer.blend_poses(pose, afloat, smoothstep(0.0, 1.0, _water))
	_bend(pose, delta)
	if _water <= 0.0 and close:
		_hold_feet(pose, planted, delta)
	else:
		_held = [false, false]
	_player.apply(_skeleton, pose)


## Pose on dry land, and which feet are on the ground (bit 0 left, bit 1 right).
func _on_land(delta: float) -> Array:
	_idle += delta
	var stand: Array[Transform3D] = _player.sample(RiderMotionPlayer.load_motion(&"stand_idle"), _idle, _skeleton)
	if _speed < 0.03:
		return [stand, 3]
	var first: int = 0
	while first < GAITS.size() - 2 and _speed > _natural(first + 1):
		first += 1
	var blend: float = clampf(inverse_lerp(_natural(first), _natural(first + 1), _speed), 0.0, 1.0)
	var a: RiderMotion = RiderMotionPlayer.load_motion(GAITS[first])
	var b: RiderMotion = RiderMotionPlayer.load_motion(GAITS[first + 1])
	# Slower than the slowest walk the steps get shorter, by mixing in standing still.
	var whole: float = smoothstep(0.0, 1.0, clampf(_speed / (_natural(0) * 0.8), 0.0, 1.0))
	var stride: float = lerpf(a.speed * a.duration(), b.speed * b.duration(), blend) * _leg * maxf(whole, 0.25)
	_phase = fposmod(_phase + delta * _speed / stride, 1.0)
	var pose: Array[Transform3D] = _player.sample(a, (_phase + _strikes[first]) * a.duration(), _skeleton)
	if blend > 0.01:
		pose = RiderMotionPlayer.blend_poses(pose, _player.sample(b, (_phase + _strikes[first + 1]) * b.duration(), _skeleton), blend)
	if whole < 0.99:
		pose = RiderMotionPlayer.blend_poses(stand, pose, whole)
	if _speed < STANDS:
		return [pose, 3]
	var main: RiderMotion = a if blend < 0.5 else b
	var at: float = fposmod(_phase + _strikes[first if blend < 0.5 else first + 1], 1.0)
	return [pose, main.contacts[mini(int(at * main.frame_count), main.frame_count - 1)]]


func _natural(which: int) -> float:
	return RiderMotionPlayer.load_motion(GAITS[which]).speed * _leg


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
		pose = RiderMotionPlayer.blend_poses(pose, _player.sample(crawl, _strokes, _skeleton), crawls)
	var hips: int = _skeleton.find_bone("Hips")
	# From lying to upright.
	var up := Basis(Vector3.RIGHT, deg_to_rad(lerpf(72.0, lerpf(10.0, 2.0, crawls), swims)))
	pose[hips] = Transform3D(up * pose[hips].basis, Vector3.ZERO)
	_measure(pose)
	if swims < 1.0:
		_scull(pose, 1.0 - swims)
		_measure(pose)
	var head: Vector3 = _whole[_skeleton.find_bone("Head")].origin
	var chest: Vector3 = _whole[_skeleton.find_bone("Chest")].origin
	# Upright the mouth is just clear of the water; lying, the shoulders are just under it.
	var wave: float = sin(_strokes * TAU / breast.duration() * 2.0) * 0.025
	var upright: float = SURFACE + 0.03 + wave - head.y
	var lying: float = SURFACE - lerpf(0.13, 0.10, crawls) - chest.y * 0.75
	pose[hips].origin = Vector3(0.0, lerpf(upright, lying, swims), lerpf(0.05, 0.35, swims))
	# How hard the arms pull: how fast the hands go back along the body.
	var left: float = _whole[_skeleton.find_bone("LeftHand")].origin.z
	var right: float = _whole[_skeleton.find_bone("RightHand")].origin.z
	if delta > 0.0 and _hands != Vector2.INF:
		stroke = lerpf(stroke, clampf(maxf(left - _hands.x, right - _hands.y) / delta * 0.6, 0.0, 1.0), 1.0 - exp(-8.0 * delta))
	_hands = Vector2(left, right)
	return pose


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
	var i: int = _skeleton.find_bone(bone)
	var now: Vector3 = (_global(pose, _skeleton.find_bone(next)).origin - _global(pose, i).origin).normalized()
	_turn(pose, i, Quaternion.IDENTITY.slerp(Quaternion(now, way), weight))


## Turns a bone, and what hangs from it, in the skeleton's space.
func _turn(pose: Array[Transform3D], bone: int, by: Quaternion) -> void:
	var above: Basis = _global(pose, _above[bone]).basis if _above[bone] >= 0 else Basis.IDENTITY
	pose[bone].basis = above.inverse() * Basis(by) * above * pose[bone].basis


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


## Leaning into a bend and into gathering speed; the head goes first.
func _bend(pose: Array[Transform3D], delta: float) -> void:
	var ease: float = 1.0 - exp(-6.0 * delta) if delta > 0.0 else 1.0
	var land: float = 1.0 - _water
	var wanted := Vector2(clampf(push * 0.022, -0.10, 0.14), clampf(_speed * turning / 9.81 * 0.7, -0.22, 0.22)) * land
	_lean = _lean.lerp(wanted, ease)
	_look = lerpf(_look, clampf(turning * 0.16, -0.55, 0.55), ease)
	var hips: int = _skeleton.find_bone("Hips")
	if _lean.length() > 0.002:
		# About the feet, so that these stay where they are.
		var tilt := Basis(Vector3.RIGHT, -_lean.x) * Basis(Vector3.BACK, _lean.y)
		pose[hips] = Transform3D(tilt, Vector3.ZERO) * pose[hips]
	if absf(_look) > 0.005:
		_turn(pose, _skeleton.find_bone("Neck"), Quaternion(Vector3.UP, _look * 0.4))
		_turn(pose, _skeleton.find_bone("Head"), Quaternion(Vector3.UP, _look * 0.6))


## Keeps the feet that are down where they were put, and on the ground wherever that is.
func _hold_feet(pose: Array[Transform3D], planted: int, delta: float) -> void:
	var world: Transform3D = _skeleton.get_global_transform_interpolated() if _skeleton.is_inside_tree() else _skeleton.transform
	var back: Transform3D = world.affine_inverse()
	var hips: int = _skeleton.find_bone("Hips")
	var stands: bool = _speed < STANDS
	var goals: PackedVector3Array = [Vector3.ZERO, Vector3.ZERO]
	var rises: PackedFloat32Array = [0.0, 0.0]
	for side: int in 2:
		var foot: Vector3 = world * _global(pose, _chain[side * 3 + 2]).origin
		var goal: Vector3 = foot
		var lift: float = 0.0
		var down: bool = planted & (1 << side) != 0
		if _stepping[side] >= 0.0:
			_stepping[side] += delta
			var done: float = clampf(_stepping[side] / STEP_S, 0.0, 1.0)
			goal = _from[side].lerp(foot, smoothstep(0.0, 1.0, done))
			lift = sin(done * PI) * STEP_HIGH
			if done >= 1.0 or not stands:
				_stepping[side] = -1.0
				_held[side] = stands
				_lock[side] = goal
				_off[side] = goal - foot
		elif down:
			if not _held[side]:
				_held[side] = true
				_lock[side] = foot + _off[side]
			goal = _lock[side]
			var away: float = Vector2(goal.x - foot.x, goal.z - foot.z).length()
			if stands and away > STEP_FROM and _stepping[1 - side] < 0.0:
				_stepping[side] = 0.0
				_from[side] = _lock[side]
			elif not stands and away > SLIPS:
				_held[side] = false
				_off[side] = goal - foot
			elif away > SLIPS * 2.0:
				# Turned a long way at once: it is dragged rather than the leg twisted.
				_lock[side] = foot + (goal - foot) * (SLIPS * 2.0 / away)
				goal = _lock[side]
		else:
			if _held[side]:
				_held[side] = false
				_off[side] = _lock[side] - foot
			_off[side] *= exp(-LET_GO * delta)
			goal = foot + _off[side]
		goal.y = foot.y + lift
		if ground.is_valid():
			rises[side] = clampf(float(ground.call(goal)) - world.origin.y, -0.45, 0.45)
			goal.y += rises[side]
		goals[side] = back * goal
	# The hips come down with the lower foot, and as far as a planted leg needs to reach.
	var need: float = -minf(minf(rises[0], rises[1]), 0.0)
	for side: int in 2:
		var hip: Vector3 = _global(pose, _chain[side * 3]).origin
		var reach: float = _leg * 0.997
		var away: Vector3 = goals[side] - hip
		var level: float = sqrt(maxf(reach * reach - away.x * away.x - away.z * away.z, 0.0))
		if _held[side]:
			need = maxf(need, minf(-level - away.y, 0.5) if -away.y > level else 0.0)
	_drop = lerpf(_drop, clampf(need, 0.0, 0.5), 1.0 - exp(-13.0 * delta)) if delta > 0.0 else need
	pose[hips].origin.y -= _drop
	for side: int in 2:
		_reach(pose, side, goals[side])


## Bends a leg so that the ankle comes to a place; the foot keeps its own direction.
func _reach(pose: Array[Transform3D], side: int, goal: Vector3) -> void:
	var thigh: int = _chain[side * 3]
	var shin: int = _chain[side * 3 + 1]
	var foot: int = _chain[side * 3 + 2]
	var above: Transform3D = _global(pose, _above[thigh])
	var upper: Transform3D = above * pose[thigh]
	var lower: Transform3D = upper * pose[shin]
	var end: Transform3D = lower * pose[foot]
	if end.origin.distance_squared_to(goal) < 1e-8:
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
	pole = Basis(Quaternion(old, axis)) * pole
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
	pose[foot].basis = new_lower.inverse() * end.basis
