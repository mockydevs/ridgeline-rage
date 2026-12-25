class_name Binding
extends PressHands
## Somebody ties a cloth round another one's wound: both hands on it, close, and a kind word.
## Whoever runs the place walks them by wish() and face().

const LASTS: float = 3.4 ## s of tying
const NEAR: float = 0.72 ## m between the two
const PATIENCE: float = 9.0 ## s until they give up if they cannot get there

var helper: Reaction
var hurt: Wounded
var over: bool = false

var _hold: float = 0.0
var _seen: int = -1
var _tied: float = 0.0


static func begin(who: Reaction, whom: Wounded) -> Binding:
	var one := Binding.new()
	one.name = "Binding"
	one.helper = who
	one.hurt = whom
	one.setup(who.person)
	FaceLife.of(who.person).say("Pole sana! Tulia, nikufunge.")
	return one


func _way() -> Vector3:
	var way: Vector3 = hurt.person.global_position - person.global_position
	way.y = 0.0
	return way


func wish() -> Vector3:
	var way: Vector3 = _way()
	return way.normalized() * clampf((way.length() - NEAR) * 2.5, 0.0, 1.5) if way.length() > NEAR + 0.08 else Vector3.ZERO


func face() -> float:
	var way: Vector3 = _way()
	return atan2(-way.x, -way.z)


func give_up() -> void:
	over = true
	person.motion.hands.forget()
	set_process(false)


func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	time += delta
	if not is_instance_valid(hurt) or not helper.is_calm() or _way().length() > 3.5:
		give_up()
		return
	helper.minds(hurt.wound.place() + Vector3.DOWN * 1.05, 0.4)
	var there: bool = _way().length() < NEAR + 0.55 # over a table too
	if there and _hold >= 1.0:
		_tied += delta
	if _tied > LASTS and not hurt.wound.bound:
		hurt.bind()
	_hold = move_toward(_hold, float(there and _tied <= LASTS), delta / 0.5)
	if _tied > LASTS and _hold <= 0.0 or time > PATIENCE + LASTS:
		give_up()
		return
	if person.posed == _seen or _hold <= 0.0:
		return
	_seen = person.posed
	_whole.clear()
	_read()
	var mine: Transform3D = person.global_transform.orthonormalized().affine_inverse()
	var at_: Vector3 = mine * hurt.wound.place()
	var skin: Vector3 = mine.basis * hurt.skin_faces()
	var round: float = _tied * 5.2 # the ends go round each other
	_most = 0.85
	_lean(1, at_, smoothstep(0.0, 1.0, _hold))
	for side: int in 2:
		var out: float = side * 2.0 - 1.0
		var moves := Vector3(0.045 * out + 0.03 * sin(round) * out, 0.03 * cos(round) * out, 0.0)
		lay_on(side, at_ + moves + skin * 0.015, skin, smoothstep(0.0, 1.0, _hold))
