class_name Pastime
extends RefCounted
## What somebody does who has nothing to do: puts the hands to the pockets, looks down the road, at the
## watch, scratches the head, stretches. Recorded from people who waited for a bus. Only what is above the
## hips comes from the recording: the legs go on standing as PersonMotion has them.

## Recording -> [how often it is chosen, weight of the left arm, of the right one].
const ALL: Dictionary = {
	&"wait_road": [3.0, 1.0, 1.0],
	&"wait_late": [3.0, 1.0, 1.0],
	&"wait_watch": [2.0, 1.0, 0.0],
	&"wait_scratch": [2.0, 1.0, 1.0],
	&"wait_stretch": [0.7, 1.0, 1.0],
}
const EASES: float = 0.9 ## s into it and out of it
const BREAKS: float = 0.28 ## s out of it when something happens
const PAUSES: Vector2 = Vector2(4.0, 17.0) ## s between two
const TRUNK: Array[StringName] = [&"Chest", &"UpperChest", &"Neck", &"Head"]
const ARM: Array[String] = ["Shoulder", "UpperArm", "LowerArm", "Hand"]

var allowed: bool = false ## whoever owns the person lets them
var patience: float = 0.0 ## s more that they stand still first
var cramped: bool = false ## others stand within an arm's length: no stretching
var weight: float = 0.0 ## 0 none of it to 1 all of it
var playing: StringName = &""

var _at: float = 0.0
var _rate: float = 1.0
var _next: float = 3.0
var _before: StringName = &""
var _breaks: bool = false
var _random := RandomNumberGenerator.new()

static var _warm: bool = false


## who: any number; two people never do the same at the same time.
func starts(who: int) -> void:
	_random.seed = who * 15485863 + 3
	_rate = _random.randf_range(0.9, 1.06)
	_next = _random.randf_range(0.5, PAUSES.y)


## Unpacks the recordings, which takes some milliseconds: to be done while a place is loaded.
static func warm() -> void:
	if _warm:
		return
	_warm = true
	for name: StringName in ALL:
		RiderMotionPlayer.load_motion(name).quats()


## Not for so many seconds: they are talking, or have been moved.
func pause(seconds: float) -> void:
	_next = maxf(_next, seconds)
	_breaks = playing != &""


## stands: they stand still, and nothing goes on that they would mind.
func step(delta: float, stands: bool) -> void:
	if playing == &"":
		if not (allowed and stands):
			_next = maxf(_next, PAUSES.x * 0.5 + patience)
			return
		_next -= delta
		if _next <= 0.0:
			_begin(_choose())
		return
	_at += delta * _rate
	_breaks = _breaks or not (allowed and stands)
	var left: float = RiderMotionPlayer.load_motion(playing).duration() - _at
	if _breaks:
		weight = move_toward(weight, 0.0, delta / BREAKS)
	else:
		weight = move_toward(weight, 1.0 if left > EASES * _rate else 0.0, delta / EASES)
	if weight <= 0.0 and (_breaks or left <= EASES * _rate):
		_before = playing
		playing = &""
		_breaks = false
		_next = _random.randf_range(PAUSES.x, PAUSES.y) + patience


func _begin(what: StringName) -> void:
	playing = what
	_at = 0.0
	weight = 0.0
	_breaks = false


func _choose() -> StringName:
	var sum: float = 0.0
	for name: StringName in ALL:
		sum += 0.0 if _leaves_out(name) else float(ALL[name][0])
	var pick: float = _random.randf() * sum
	for name: StringName in ALL:
		if _leaves_out(name):
			continue
		pick -= float(ALL[name][0])
		if pick <= 0.0:
			return name
	return &"wait_road"


func _leaves_out(name: StringName) -> bool:
	return name == _before or (cramped and name == &"wait_stretch")


## Lays it over the pose of somebody who stands. index: PersonMotion's bones by name.
func lay(pose: Array[Transform3D], player: RiderMotionPlayer, skeleton: Skeleton3D, index: Callable) -> void:
	if weight <= 0.0:
		return
	var ik: bool = player.ik
	player.ik = false
	var theirs: Array[Transform3D] = player.sample(RiderMotionPlayer.load_motion(playing), _at, skeleton)
	player.ik = ik
	var w: float = smoothstep(0.0, 1.0, weight)
	# The trunk stands in the room as the recorded one did, whatever the hips do under it.
	var hips: int = index.call("Hips")
	var spine: int = index.call("Spine")
	var trunk: Basis = (pose[hips].basis.inverse() * theirs[hips].basis * theirs[spine].basis).orthonormalized()
	_turn(pose, spine, trunk, w)
	for bone: StringName in TRUNK:
		var i: int = index.call(String(bone))
		_turn(pose, i, theirs[i].basis, w)
	for side: int in 2:
		var much: float = w * float(ALL[playing][1 + side])
		if much <= 0.0:
			continue
		for part: String in ARM:
			var i: int = index.call(("Left" if side == 0 else "Right") + part)
			_turn(pose, i, theirs[i].basis, much)


static func _turn(pose: Array[Transform3D], bone: int, to: Basis, much: float) -> void:
	pose[bone].basis = Basis(pose[bone].basis.get_rotation_quaternion().slerp(to.get_rotation_quaternion(), much))
