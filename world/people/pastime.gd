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
## What the hands do while somebody explains something: recorded from two who did. The head is their own.
const TALKS: Dictionary = {
	&"talk_a": [1.0, 0.72, 0.72],
	&"talk_b": [1.0, 0.7, 0.7],
	&"talk_c": [1.0, 0.85, 0.85],
	&"talk_d": [1.0, 0.65, 0.65],
}
const TALK_TRUNK: float = 0.6 ## of how the speaker's trunk moved
const TALK_EASES: float = 0.45 ## s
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
var _talks: bool = false
var _which: int = 0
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
	for name: StringName in ALL.keys() + TALKS.keys():
		RiderMotionPlayer.load_motion(name).quats()


## Not for so many seconds: they are talking, or have been moved.
func pause(seconds: float) -> void:
	_next = maxf(_next, seconds)
	_breaks = playing != &""


## The hands help to say something, one recording after the other until hush(). which: any number.
func talk(which: int) -> void:
	_talks = true
	_which = absi(which)
	if playing != &"" and not is_talk():
		_breaks = true


func hush() -> void:
	_talks = false


## Hands or head are led by a recording, or are about to be.
func is_busy() -> bool:
	return _talks or playing != &""


func is_talk() -> bool:
	return TALKS.has(playing)


## stands: they stand still, and nothing goes on that they would mind. looks: at something, which is no
## moment for a stretch but does not keep anybody from talking.
func step(delta: float, stands: bool, looks: bool = false) -> void:
	if _talks and stands and playing == &"":
		_which += 1
		_begin(TALKS.keys()[_which % TALKS.size()])
	if is_talk():
		_say(delta, stands)
		return
	stands = stands and not looks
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


func _say(delta: float, stands: bool) -> void:
	_at += delta * _rate
	var left: float = RiderMotionPlayer.load_motion(playing).duration() - _at
	if not stands or left <= 0.0:
		_breaks = true
	var goes: bool = _talks and not _breaks and left > TALK_EASES * _rate
	weight = move_toward(weight, float(goes), delta / (BREAKS if _breaks else TALK_EASES))
	if weight <= 0.0 and not goes:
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
	var talk_: bool = is_talk()
	var how: Array = TALKS[playing] if talk_ else ALL[playing]
	var bends: float = w * (TALK_TRUNK if talk_ else 1.0)
	_turn(pose, spine, trunk, bends)
	for bone: StringName in TRUNK:
		if talk_ and (bone == &"Neck" or bone == &"Head"):
			continue
		var i: int = index.call(String(bone))
		_turn(pose, i, theirs[i].basis, bends)
	for side: int in 2:
		var much: float = w * float(how[1 + side])
		if much <= 0.0:
			continue
		for part: String in ARM:
			var i: int = index.call(("Left" if side == 0 else "Right") + part)
			_turn(pose, i, theirs[i].basis, much)


static func _turn(pose: Array[Transform3D], bone: int, to: Basis, much: float) -> void:
	pose[bone].basis = Basis(pose[bone].basis.get_rotation_quaternion().slerp(to.get_rotation_quaternion(), much))
