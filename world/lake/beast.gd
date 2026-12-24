class_name Beast
extends Node3D
## A hippo or crocodile that keeps its own water. It rests until somebody comes near, warns, then
## hunts who is swimming; a hippo also charges boats. It tires, and whoever fights back when it bites
## is let go. It decides and moves; what a bite or a blow does is for the owner, through the signals.

signal bit(beast: Beast) ## the swimmer, once at each bite
signal rammed(beast: Beast) ## a boat

enum State { REST, WARN, HUNT, HOLD, LEAVE }

## Per kind: calm and hunting speed in m/s, how near it bears a swimmer and a boat in m, s it warns, s it
## can chase, s until it hunts again, how far its mouth reaches.
const KINDS: Dictionary = {
	&"hippo": {"calm": 0.5, "fast": 3.4, "sees": 24.0, "boat": 11.0, "warns": 2.6, "lasts": 12.0, "rests": 9.0, "reach": 1.9, "deep": -0.12},
	&"crocodile": {"calm": 0.6, "fast": 3.9, "sees": 32.0, "boat": 0.0, "warns": 0.6, "lasts": 9.0, "rests": 8.0, "reach": 1.9, "deep": -0.03},
}

var kind: StringName
var home := Vector3.ZERO
var ground: float = 40.0 ## m from home it goes
var state: State = State.REST
var swimmer: Node3D ## whoever is in the water, or null
var boat: Boat ## the boat the player is in, or null
var depth_at: Callable ## (Vector3) -> m of water
var speed: float = 0.0

var _model: BeastModel
var _left: float = 0.0 ## s of the present state
var _tired: float = 0.0
var _open: float = 0.0
var _under: float = 0.0 ## m it has dived
var _goal := Vector3.ZERO
var _rng := RandomNumberGenerator.new()


func setup(p_kind: StringName, at: Vector3, p_ground: float, p_seed: int) -> void:
	kind = p_kind
	home = at
	ground = p_ground
	_rng.seed = p_seed
	_model = BeastModel.new()
	add_child(_model)
	_model.build(kind)
	_model.scale = Vector3.ONE * _rng.randf_range(0.92, 1.12)
	_goal = _somewhere()
	position = _somewhere()
	rotation.y = _rng.randf() * TAU


func _somewhere() -> Vector3:
	for attempt: int in 12:
		var way := Vector3(_rng.randf_range(-1.0, 1.0), 0.0, _rng.randf_range(-1.0, 1.0)).limit_length(1.0)
		var at: Vector3 = home + way * ground * 0.6
		if not depth_at.is_valid() or float(depth_at.call(at)) > 0.7:
			return at
	return home


func _physics_process(delta: float) -> void:
	step(delta)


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
			wanted = 0.0
			open = 0.5 + 0.5 * sin(_left * 20.0)
			if swimmer == null:
				_tired = traits["rests"]
				_go(State.LEAVE, 4.0)
			elif _left <= 0.0:
				_left = 1.1
				bit.emit(self)
		State.LEAVE:
			wanted = float(traits["fast"]) * 0.5
			dive = 0.5
			if _left <= 0.0:
				_go(State.REST, 2.0)
	_open = move_toward(_open, open, delta * 5.0)
	_under = move_toward(_under, dive, delta * 0.7)
	_swim(delta, wanted)
	_model.move(delta, _open, speed)


## Beaten off: it lets go, dives and has to rest.
func repel() -> void:
	_tired = float(KINDS[kind]["rests"]) + 3.0
	_go(State.LEAVE, 5.0)


func hunting() -> bool:
	return state in [State.WARN, State.HUNT, State.HOLD]


func _go(to: State, seconds: float) -> void:
	state = to
	_left = seconds
	if to == State.LEAVE:
		var from: Vector3 = global_position - (swimmer.global_position if swimmer != null else home)
		_goal = home - from.normalized() * ground * 0.3 if from.length() < 0.1 else global_position + from.normalized() * 14.0


func _prey() -> Node3D:
	var traits: Dictionary = KINDS[kind]
	var far: float = 1.6 if hunting() else 1.0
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
	speed = move_toward(speed, wanted, delta * (4.0 if state == State.HUNT else 2.0))
	var next: Vector3 = global_position - global_basis.z * speed * delta
	# It stays where it can swim.
	if depth_at.is_valid() and float(depth_at.call(next)) < 0.55:
		speed = 0.0
		if state == State.REST:
			_goal = _somewhere()
		next = global_position
	next.y = float(KINDS[kind]["deep"]) - _under
	global_position = next
