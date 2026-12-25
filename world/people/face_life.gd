class_name FaceLife
extends Node
## Keeps a face alive: blinks, moves the mouth while it speaks, and smiles as much as it is told to.

var person: Person
var smile: float = 0.0 ## 0 to 1, where it is heading
var closed: bool = false ## eyes shut
var look := Vector2.ZERO ## rad the eyes are turned against the head, to the left and up
var warm: float = 0.0 ## brows that show feeling
var kiss: float = 0.0 ## lips put forward
var fright: float = 0.0 ## 0 to 1: eyes wide, brows up, mouth open
var pain: float = 0.0 ## 0 to 1: eyes narrowed, teeth shown
var _frights: float = 0.0
var _pains: float = 0.0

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
	if person != null:
		person.motion.pastime.pause(_speaks + 1.5) # no hand on the head while talking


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
	# Fright is there at once and goes slowly.
	_frights = move_toward(_frights, fright, delta * (7.0 if fright > _frights else 0.9))
	_pains = move_toward(_pains, pain, delta * (5.0 if pain > _pains else 0.7))
	var wide: float = _frights * (1.0 - _pains)
	var lids: float = lerpf(-0.36 * wide, 1.0, maxf(_lids, _pains * 0.58))
	# Eyes jump; they do not glide. Small jumps from one of the other's eyes to the other never stop.
	_darts -= delta
	if _darts < 0.0:
		_darts = randf_range(0.4, 1.7)
		_dart = Vector2(randf_range(-0.055, 0.055), randf_range(-0.03, 0.03))
	_eyes = _eyes.move_toward(look + _dart, delta * 7.0)
	person.face(&"LookLeft", clampf(_eyes.x / 0.35, -1.1, 1.1))
	person.face(&"LookUp", clampf(_eyes.y / 0.25, -0.9, 0.9))
	person.face(&"Warm", maxf(warm, maxf(wide * 1.2, _pains * 1.05)))
	person.face(&"Kiss", kiss)
	person.face(&"Talk", maxf(_mouth, maxf(wide * 0.6, _pains * 0.3)))
	person.face(&"Blink", lids)
	person.face(&"Smile", lerpf(_smiles, -0.35, _pains) * (1.0 - wide))
