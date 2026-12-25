class_name Holding
extends PressHands
## Both hands on something that is pushed or carried, and the knees bent for what is low.

const TAKES: float = 0.45 ## s until the hands have hold

var grips: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO] ## where the left and the right hand are, in the world
var holds: bool = false
var under: bool = false ## the palms carry it from below
var deep: float = 0.0 ## how far the knees go down, 0 to 1

var _hold: float = 0.0
var _down: float = 0.0
var _seen: int = -1


static func of(who: Person) -> Holding:
	var one := who.get_node_or_null(^"Holding") as Holding
	if one == null:
		one = Holding.new()
		one.name = "Holding"
		one.setup(who)
	return one


func let_go() -> void:
	holds = false
	deep = 0.0


func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	var before: float = _hold
	_hold = move_toward(_hold, float(holds), delta / TAKES)
	_down = lerpf(_down, deep if holds else 0.0, 1.0 - exp(-5.0 * delta))
	if _hold <= 0.0 and before > 0.0:
		person.motion.hands.forget()
	if person.posed == _seen or _hold <= 0.0 and _down < 0.01:
		return
	_seen = person.posed
	_whole.clear()
	go_down(_down)
	_read()
	_incline(0.10 * _hold + 0.45 * _down, 0.0)
	var mine: Transform3D = person.global_transform.orthonormalized().affine_inverse()
	var weight: float = smoothstep(0.0, 1.0, _hold)
	_most = 0.55
	_lean(1, mine * ((grips[0] + grips[1]) * 0.5), weight)
	if _hold <= 0.0:
		return
	for side: int in 2:
		lay_on(side, mine * grips[side], Vector3.DOWN if under else Vector3.UP, weight)
