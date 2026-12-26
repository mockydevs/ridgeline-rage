class_name Chat
extends RefCounted
## A few who stand together and talk. One has the word: the mouth moves, the hands help, the eyes go from
## one to the next. The others look at them, nod now and then and smile. Then somebody else goes on.

const SAYS: Vector2 = Vector2(2.2, 7.5) ## s that somebody has the word
const BREATH: Vector2 = Vector2(0.15, 1.3) ## s until the next one begins
const LOOKS: Vector2 = Vector2(0.9, 2.8) ## s that a speaker looks at the same person
const NODS: Vector2 = Vector2(1.6, 6.5) ## s between two nods of a listener
const EYES: float = 1.6 ## m
const HOLDS: float = 0.3 ## s that a gaze lasts unless it is asked for again

var speaker: Reaction ## who has the word; null in a pause
var _here: Array[Reaction] = []
var _said: float = 0.0
var _pause: float = 0.6
var _listener: Reaction
var _looks: float = 0.0
var _nods: Dictionary = {} # Reaction -> s until the next one
var _last: Reaction
var _random := RandomNumberGenerator.new()


func _init(number: int = 0) -> void:
	_random.seed = number * 7919 + 11
	_pause = _random.randf_range(0.2, 1.5)


## This one stands there in this frame and has nothing else to mind.
func joins(one: Reaction) -> void:
	_here.append(one)


## Once a frame, after joins() for everybody.
func step(delta: float) -> void:
	for one: Reaction in _nods.keys():
		if not _here.has(one) or _here.size() < 2:
			leaves(one)
	if speaker != null and not _here.has(speaker):
		speaker = null
	if _here.size() >= 2:
		_goes_on(delta)
	_here.clear()


## Everybody is let go at once.
func ends() -> void:
	for one: Reaction in _nods.keys():
		leaves(one)
	_here.clear()


func _goes_on(delta: float) -> void:
	for one: Reaction in _here:
		if not _nods.has(one):
			_nods[one] = _random.randf_range(NODS.x, NODS.y)
	if speaker == null:
		_pause -= delta
		if _pause <= 0.0:
			_begins()
	else:
		_said -= delta
		if _said <= 0.0:
			_last = speaker
			speaker.person.motion.pastime.hush()
			speaker = null
			_pause = _random.randf_range(BREATH.x, BREATH.y)
	var heard: Reaction = speaker if speaker != null else _last
	for one: Reaction in _here:
		if one == heard:
			_speaks(one, delta)
		elif heard != null and _here.has(heard):
			_listens(one, heard, delta)


func _begins() -> void:
	var others: Array[Reaction] = _here.filter(func(one: Reaction) -> bool: return one != _last)
	speaker = others[_random.randi() % others.size()]
	_said = _random.randf_range(SAYS.x, SAYS.y)
	_looks = 0.0
	FaceLife.of(speaker.person).talks(_said)
	speaker.person.motion.pastime.talk(_random.randi())


func _speaks(one: Reaction, delta: float) -> void:
	_looks -= delta
	if _looks <= 0.0 or _listener == null or not _here.has(_listener) or _listener == one:
		var others: Array[Reaction] = _here.filter(func(other: Reaction) -> bool: return other != one)
		_listener = others[_random.randi() % others.size()]
		_looks = _random.randf_range(LOOKS.x, LOOKS.y)
	_sees(one, _listener)


func _listens(one: Reaction, heard: Reaction, delta: float) -> void:
	_sees(one, heard)
	_nods[one] = float(_nods[one]) - delta
	if float(_nods[one]) > 0.0:
		return
	_nods[one] = _random.randf_range(NODS.x, NODS.y)
	one.person.motion.life.nods(_random.randf_range(1.6, 3.0))
	FaceLife.of(one.person).smile = _random.randf_range(0.25, 0.8) if _random.randf() < 0.55 else 0.0


static func _sees(one: Reaction, other: Reaction) -> void:
	# Whoever is taller looks down a little.
	var up: float = other.person.scale.y * EYES - EYES * one.person.scale.y
	one.sees(other.person.global_position + Vector3.UP * (EYES + up), HOLDS)


## They walk off, or are startled.
func leaves(one: Reaction) -> void:
	_nods.erase(one)
	if one == speaker:
		speaker = null
	if one == _last:
		_last = null
	if one == _listener:
		_listener = null
	one.person.motion.pastime.hush()
	var face: FaceLife = FaceLife.of(one.person)
	face.smile = 0.0
	face.talks(0.0)
