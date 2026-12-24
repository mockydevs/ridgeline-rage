class_name Alarm
extends RefCounted
## How hard somebody is being looked for, from 0 (nobody cares) to 5. Offences raise it at once; it
## falls step by step while nobody sees the wanted one. Knows nothing of places or of who is looking.

signal changed(level: int)

const MOST: int = 5

var level: int = 0
var forgets_after: float = 60.0 ## s unseen until it falls by one, and again for the next

var _unseen: float = 0.0


## Raises it by `steps`, but to at least `least`.
func raise(steps: int = 1, least: int = 0) -> void:
	_unseen = 0.0
	_set_level(maxi(level + steps, least))


## seen: somebody who is looking sees the wanted one now.
func step(delta: float, seen: bool) -> void:
	if level == 0 or seen:
		_unseen = 0.0
		return
	_unseen += delta
	if _unseen >= forgets_after:
		_unseen = 0.0
		_set_level(level - 1)


func clear() -> void:
	_unseen = 0.0
	_set_level(0)


func _set_level(to: int) -> void:
	to = clampi(to, 0, MOST)
	if to != level:
		level = to
		changed.emit(level)
