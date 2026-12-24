class_name FaceLife
extends Node
## Keeps a face alive: blinks, moves the mouth while it speaks, and smiles as much as it is told to.

var person: Person
var smile: float = 0.0 ## 0 to 1, where it is heading
var closed: bool = false ## eyes shut
var look := Vector2.ZERO ## rad the eyes are turned against the head, to the left and up
var warm: float = 0.0 ## brows that show feeling
var kiss: float = 0.0 ## lips put forward

var _eyes := Vector2.ZERO
var _dart := Vector2.ZERO
var _darts: float = 0.0

var _smiles: float = 0.0
var _speaks: float = 0.0 ## s left
var _mouth: float = 0.0
var _opens: float = 0.0
var _syllable: float = 0.0
var _blink: float = 2.0
var _lids: float = 0.0


static func of(who: Person) -> FaceLife:
	for child: Node in who.get_children():
		if child is FaceLife:
			return child
	var life := FaceLife.new()
	life.person = who
	life._blink = randf_range(0.5, 4.0)
	who.add_child(life)
	return life


## Speaks for as long as the words take.
func say(words: String) -> void:
	_speaks = clampf(words.length() * 0.058, 0.6, 7.0)


func is_speaking() -> bool:
	return _speaks > 0.0


func _process(delta: float) -> void:
	_speaks = maxf(_speaks - delta, 0.0)
	_syllable -= delta
	if _syllable <= 0.0:
		_syllable = randf_range(0.07, 0.17)
		_opens = (0.0 if randf() < 0.22 else randf_range(0.25, 0.9)) if _speaks > 0.0 else 0.0
	_mouth = lerpf(_mouth, _opens, 1.0 - exp(-24.0 * delta))
	_blink -= delta
	if _blink < -0.15:
		_blink = randf_range(1.8, 5.5)
	_lids = move_toward(_lids, 1.0 if closed or _blink < 0.0 else 0.0, delta * (4.0 if closed else 14.0))
	_smiles = move_toward(_smiles, smile, delta * 0.9)
	# Eyes jump; they do not glide. Small jumps from one of the other's eyes to the other never stop.
	_darts -= delta
	if _darts < 0.0:
		_darts = randf_range(0.4, 1.7)
		_dart = Vector2(randf_range(-0.055, 0.055), randf_range(-0.03, 0.03))
	_eyes = _eyes.move_toward(look + _dart, delta * 7.0)
	person.face(&"LookLeft", clampf(_eyes.x / 0.35, -1.1, 1.1))
	person.face(&"LookUp", clampf(_eyes.y / 0.25, -0.9, 0.9))
	person.face(&"Warm", warm)
	person.face(&"Kiss", kiss)
	person.face(&"Talk", _mouth)
	person.face(&"Blink", _lids)
	person.face(&"Smile", _smiles)
