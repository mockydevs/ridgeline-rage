class_name Beast
extends Node3D
## A hippo or crocodile that keeps its own water. It rests until somebody comes near, warns, then
## hunts who is swimming; a hippo also charges boats. It tires, and whoever fights back when it bites
## is let go. It decides and moves; what a bite or a blow does is for the owner, through the signals.

signal bit(beast: Beast) ## the swimmer, once at each bite
signal rammed(beast: Beast) ## a boat

enum State { REST, WARN, HUNT, HOLD, LEAVE }
enum Act { SHAKE, HEAVE, ROLL, DRAG, WAIT } ## of one that holds somebody

## Per kind: calm and hunting speed in m/s, how near it bears a swimmer and a boat in m, s it warns, s it
## can chase, s until it hunts again, how far its mouth reaches.
const KINDS: Dictionary = {
	&"hippo": {"calm": 0.5, "fast": 3.4, "sees": 24.0, "boat": 11.0, "warns": 2.6, "lasts": 12.0, "rests": 9.0, "reach": 1.9, "deep": -0.12},
	&"crocodile": {"calm": 0.6, "fast": 3.9, "sees": 32.0, "boat": 0.0, "warns": 0.6, "lasts": 9.0, "rests": 8.0, "reach": 1.9, "deep": -0.03},
}

const WATCHED: float = 60.0 ## m within which somebody on the water has it wide awake

static var _streams: Dictionary = {}

var kind: StringName
var home := Vector3.ZERO
var ground: float = 40.0 ## m from home it goes
var state: State = State.REST
var swimmer: Node3D ## whoever is in the water, or null
var boat: Boat ## the boat the player is in, or null
var depth_at: Callable ## (Vector3) -> m of water
var speed: float = 0.0

var rolling: float = 0.0 ## 0 to 1, how much of a death roll it is in
var violence: float = 0.0 ## 0 to 1, for sound, water and the view

var _model: BeastModel
var _act: Act = Act.SHAKE
var _act_left: float = 0.0
var _act_time: float = 0.0
var _act_long: float = 1.0
var _side: float = 1.0
var _rolls: float = 1.0 ## turns of this roll, left positive
var _jerk := Vector3.ZERO
var _jerk_left: float = 0.0
var _neck := Poser.Spring.new(19.0, 0.42)
var _voice: AudioStreamPlayer3D
var _water: AudioStreamPlayer3D
var _fight: float = 0.0 ## s it has held on
var _left: float = 0.0 ## s of the present state
var _tired: float = 0.0
var _open: float = 0.0
var _under: float = 0.0 ## m it has dived
var _goal := Vector3.ZERO
var _rng := RandomNumberGenerator.new()
var _wait: int = 0 ## ticks until it moves again
var _saved: float = 0.0 ## s it has not moved for


func setup(p_kind: StringName, at: Vector3, p_ground: float, p_seed: int) -> void:
	kind = p_kind
	home = at
	ground = p_ground
	_rng.seed = p_seed
	_model = BeastModel.new()
	add_child(_model)
	_model.build(kind)
	_model.scale = Vector3.ONE * _rng.randf_range(0.92, 1.12)
	_voice = _speaker("beast_hippo" if kind == &"hippo" else "beast_growl", 6.0)
	_water = _speaker("beast_thrash", 2.0)
	bit.connect(func(_who: Beast) -> void: _speaker_once("beast_snap"))
	_goal = _somewhere()
	position = _somewhere()
	rotation.y = _rng.randf() * TAU
	_wait = p_seed % 10 # not all in the same tick


func _speaker(called: String, loud: float) -> AudioStreamPlayer3D:
	var speaker := AudioStreamPlayer3D.new()
	var path: String = BikeAudio.DIR + called + ".wav"
	if not _streams.has(path):
		_streams[path] = load(path)
	speaker.stream = _streams[path] as AudioStream
	speaker.volume_db = loud
	speaker.unit_size = 9.0
	speaker.max_distance = 140.0
	add_child(speaker)
	return speaker


func _speaker_once(called: String) -> void:
	var speaker: AudioStreamPlayer3D = _speaker(called, 6.0)
	speaker.finished.connect(speaker.queue_free)
	speaker.play()


func _somewhere() -> Vector3:
	for attempt: int in 12:
		var way := Vector3(_rng.randf_range(-1.0, 1.0), 0.0, _rng.randf_range(-1.0, 1.0)).limit_length(1.0)
		var at: Vector3 = home + way * ground * 0.6
		if not depth_at.is_valid() or float(depth_at.call(at)) > 0.7:
			return at
	return home


func _physics_process(delta: float) -> void:
	_saved += delta
	_wait -= 1
	if _wait > 0:
		return
	var passed: float = _saved
	_saved = 0.0
	step(passed)
	_wait = _pause()


## In how many ticks it moves next. One that rests with nobody near it moves so slowly that nobody sees the
## difference; whoever comes near, and every hunt, has all of it.
func _pause() -> int:
	if state != State.REST or absf(_open) > 0.01 or _model.beating > 0.01:
		return 1
	for who: Node3D in [swimmer, boat]:
		if is_instance_valid(who) and _flat(who.global_position) < WATCHED:
			return 1
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return 1
	var away: float = camera.global_position.distance_to(global_position)
	return 2 if away < 25.0 else (4 if away < 70.0 else 10)


func step(delta: float) -> void:
	var traits: Dictionary = KINDS[kind]
	_left -= delta
	_tired = maxf(_tired - delta, 0.0)
	var prey: Node3D = _prey()
	var away: float = _flat(prey.global_position) if prey != null else INF
	var wanted: float = traits["calm"]
	var open: float = 0.0
	var dive: float = 0.0
	match state:
		State.REST:
			if _flat(_goal) < 2.0:
				_goal = _somewhere()
				_left = _rng.randf_range(3.0, 9.0)
			if _left > 0.0:
				wanted = 0.0
			# A crocodile floats like a log and then is gone.
			if prey != null and _tired <= 0.0:
				_go(State.WARN, traits["warns"])
		State.WARN:
			wanted = 0.0
			open = 1.0 if kind == &"hippo" else 0.0
			dive = 0.5 if kind == &"crocodile" else 0.0
			if prey == null:
				_go(State.REST, 0.0)
			else:
				_goal = prey.global_position
				if _left <= 0.0:
					_go(State.HUNT, traits["lasts"])
		State.HUNT:
			if prey == null or _left <= 0.0 or prey.global_position.distance_to(home) > ground * 1.5:
				_tired = traits["rests"]
				_go(State.LEAVE, 5.0)
			else:
				_goal = prey.global_position
				wanted = traits["fast"]
				dive = 0.28 if kind == &"crocodile" and away > 6.0 else 0.0
				open = 1.0 - smoothstep(3.0, 6.0, away)
				if kind == &"crocodile":
					# The last metres in one leap.
					open = float(away < 3.4)
					if away < 4.6:
						wanted = 8.5
						_model.beating = 1.0
						_model.toss = _neck.step(Vector3(0.28, 0.0, 0.0), delta)
				var reach: float = float(traits["reach"]) + (0.9 if prey == boat else 0.0)
				if away < reach:
					if prey == boat:
						_tired = traits["rests"]
						_go(State.LEAVE, 5.0)
						rammed.emit(self)
					else:
						_go(State.HOLD, 1.0)
						bit.emit(self)
		State.HOLD:
			if _fight <= 0.0:
				_begin_act(Act.SHAKE)
			_fight += delta
			# Shut on what it has; it opens only to bite again, further up.
			open = 0.85 if _left < 0.13 else 0.34
			dive = _struggle(delta)
			# Always away from the shore, pulling.
			wanted = {Act.DRAG: -1.7, Act.SHAKE: -0.5, Act.ROLL: -0.3}.get(_act, 0.0)
			if swimmer == null:
				_tired = traits["rests"]
				_go(State.LEAVE, 4.0)
			elif _left <= 0.0:
				_left = _rng.randf_range(0.8, 1.4)
				bit.emit(self)
		State.LEAVE:
			wanted = float(traits["fast"]) * 0.5
			dive = 0.5
			if _left <= 0.0:
				_go(State.REST, 2.0)
	if state != State.HOLD:
		_fight = 0.0
		rolling = 0.0
		violence = 0.0
		if _model.roll != 0.0:
			_model.roll = 0.0
			_model._past.clear()
		if not (state == State.HUNT and kind == &"crocodile" and away < 4.6):
			_model.toss = _neck.step(Vector3.ZERO, delta)
			_model.beating = move_toward(_model.beating, 0.6 if state == State.LEAVE else 0.0, delta * 2.0)
	_open = move_toward(_open, open, delta * (5.0 if state != State.HOLD else 14.0))
	if violence > 0.0 and not _water.playing:
		_water.play()
	elif violence <= 0.0 and _water.playing:
		_water.stop()
	_under = move_toward(_under, dive, delta * 0.7)
	_swim(delta, wanted)
	_model.move(delta, _open, speed)


## What it does with what it holds, never twice the same. Returns how deep it goes, m.
func _struggle(delta: float) -> float:
	_act_left -= delta
	_act_time += delta
	if _act_left <= 0.0:
		_next_act()
	var aim := Vector3.ZERO
	var deep: float = 0.0
	rolling = 0.0
	match _act:
		Act.SHAKE:
			# Jerks of uneven strength and length, mostly from one side to the other.
			_jerk_left -= delta
			if _jerk_left <= 0.0:
				_jerk_left = _rng.randf_range(0.11, 0.30)
				_side = -_side if _rng.randf() < 0.82 else _side
				_jerk = Vector3(_rng.randf_range(-0.05, 0.55), _side * _rng.randf_range(0.35, 1.05), _side * _rng.randf_range(-0.1, 0.5))
			aim = _jerk
			violence = lerpf(violence, 0.9, 1.0 - exp(-9.0 * delta))
		Act.HEAVE:
			# Out of the water with it, and down.
			aim = Vector3(0.95 if _act_time < _act_long * 0.55 else -0.45, _side * 0.25, 0.0)
			violence = lerpf(violence, 0.8, 1.0 - exp(-9.0 * delta))
		Act.ROLL:
			var u: float = clampf(_act_time / _act_long, 0.0, 1.0)
			_model.roll = _rolls * TAU * smoothstep(0.0, 1.0, pow(u, 0.85))
			rolling = smoothstep(0.0, 0.18, u) * (1.0 - smoothstep(0.86, 1.0, u))
			aim = Vector3(0.05, 0.12 * sin(_act_time * 9.0), 0.0)
			violence = lerpf(violence, 1.0, 1.0 - exp(-9.0 * delta))
			deep = 0.10
		Act.DRAG:
			aim = Vector3(-0.25, 0.18 * sin(_act_time * 2.7 + _side), 0.0)
			violence = lerpf(violence, 0.45, 1.0 - exp(-5.0 * delta))
			deep = 0.42
		Act.WAIT:
			# Only holds on, and gathers itself.
			aim = Vector3(0.06, _side * 0.10, 0.05 * sin(_act_time * 1.9))
			violence = lerpf(violence, 0.12, 1.0 - exp(-4.0 * delta))
	_model.toss = _neck.step(aim, delta)
	_model.beating = violence
	return deep


func _next_act() -> void:
	if _act == Act.ROLL:
		_model.roll = 0.0
		_model._past = _model._past.map(func(was: Array) -> Array: return [was[0], was[1] - _rolls * TAU])
	var after: Array = {Act.SHAKE: [Act.ROLL, Act.ROLL, Act.HEAVE, Act.WAIT], Act.HEAVE: [Act.SHAKE, Act.ROLL, Act.DRAG], Act.ROLL: [Act.WAIT, Act.DRAG, Act.SHAKE],
			Act.DRAG: [Act.HEAVE, Act.SHAKE], Act.WAIT: [Act.SHAKE, Act.HEAVE, Act.ROLL]}[_act]
	if kind == &"hippo":
		after = [Act.SHAKE, Act.HEAVE, Act.WAIT]
	_begin_act(after[_rng.randi() % after.size()])


func _begin_act(act: Act) -> void:
	_act = act
	_act_time = 0.0
	_side = -1.0 if _rng.randf() < 0.5 else 1.0
	_rolls = _side * float([1, 2, 2, 3][_rng.randi() % 4])
	_act_long = {Act.SHAKE: _rng.randf_range(0.9, 2.0), Act.HEAVE: _rng.randf_range(0.6, 0.9), Act.ROLL: 0.45 + 0.52 * absf(_rolls),
			Act.DRAG: _rng.randf_range(0.8, 1.5), Act.WAIT: _rng.randf_range(0.35, 0.9)}[act]
	_act_left = _act_long


## Between its teeth, in the world, turned as the head is.
func grip() -> Transform3D:
	var at: Transform3D = _model.head()
	return Transform3D(at.basis.orthonormalized(), at * Vector3(0.0, 0.02, -0.62 if kind == &"crocodile" else -0.45))


func head() -> Transform3D:
	return _model.head().orthonormalized()


## Beaten off: it lets go, dives and has to rest.
func repel() -> void:
	_tired = float(KINDS[kind]["rests"]) + 3.0
	_go(State.LEAVE, 5.0)


func hunting() -> bool:
	return state in [State.WARN, State.HUNT, State.HOLD]


func _go(to: State, seconds: float) -> void:
	if (to == State.WARN and kind == &"hippo" or to == State.HOLD) and state != to and not _voice.playing:
		_voice.play()
	state = to
	_left = seconds
	if to == State.LEAVE:
		var from: Vector3 = global_position - (swimmer.global_position if is_instance_valid(swimmer) else home)
		_goal = home - from.normalized() * ground * 0.3 if from.length() < 0.1 else global_position + from.normalized() * 14.0


func _prey() -> Node3D:
	var traits: Dictionary = KINDS[kind]
	var far: float = 1.6 if hunting() else 1.0
	if not is_instance_valid(swimmer):
		swimmer = null
	if not is_instance_valid(boat):
		boat = null
	if swimmer != null and _flat(swimmer.global_position) < float(traits["sees"]) * far:
		return swimmer
	if boat != null and float(traits["boat"]) > 0.0 and _flat(boat.global_position) < float(traits["boat"]) * far:
		return boat
	return null


func _flat(at: Vector3) -> float:
	return Vector2(at.x - global_position.x, at.z - global_position.z).length()


func _swim(delta: float, wanted: float) -> void:
	var to: Vector3 = _goal - global_position
	to.y = 0.0
	if state != State.HOLD and to.length() > 0.3:
		var turn: float = 0.8 if state == State.REST else 2.4
		rotation.y = rotate_toward(rotation.y, atan2(-to.x, -to.z), turn * delta)
	speed = move_toward(speed, wanted, delta * ((18.0 if wanted > 6.0 else 4.0) if state == State.HUNT else (5.0 if state == State.HOLD else 2.0)))
	var next: Vector3 = global_position - global_basis.z * speed * delta
	# It stays where it can swim.
	if depth_at.is_valid() and float(depth_at.call(next)) < 0.55:
		speed = 0.0
		if state == State.REST:
			_goal = _somewhere()
		next = global_position
	next.y = float(KINDS[kind]["deep"]) - _under
	global_position = next
