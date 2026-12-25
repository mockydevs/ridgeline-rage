class_name Vitals
extends RefCounted
## The health of anybody who can be hurt: the player on foot, guards, animals. Whoever owns it calls
## step; it heals by itself after a while without harm.

signal hurt(amount: float, from: Node3D)
signal down

const FULL: float = 100.0

var health: float = FULL
var heals: float = 4.0 ## a second
var heals_after: float = 6.0 ## s without harm

var open: bool = false ## a wound still bleeds: nothing heals

var _calm: float = INF


## Takes health away. from: who did it, or null. Nothing more happens to somebody who is down.
func hit(amount: float, from: Node3D = null) -> void:
	if health <= 0.0 or is_nan(amount) or amount <= 0.0:
		return
	health = maxf(health - amount, 0.0)
	_calm = 0.0
	hurt.emit(amount, from)
	if health <= 0.0:
		down.emit()


func is_down() -> bool:
	return health <= 0.0


func step(delta: float) -> void:
	if is_nan(delta) or delta <= 0.0 or health <= 0.0 or health >= FULL or open:
		return
	_calm += delta
	if _calm >= heals_after:
		health = minf(health + heals * delta, FULL)


## Whole again.
func restore() -> void:
	health = FULL
	open = false
	_calm = INF
