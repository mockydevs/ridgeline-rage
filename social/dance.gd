class_name Dance
extends RefCounted
## A dance as something one can do well or badly: a step on every second beat. Only counts.

const STEPS: int = 16
const GOOD: float = 0.17 ## s from the beat that still counts

var hits: int = 0
var misses: int = 0
var first: int ## the number of the first step

var _last: int = -1


## step: the number of the next one.
func _init(step: int) -> void:
	first = step + 2


## off: s from the step, as Club.off_step(). Whether it was on the beat.
func press(off: float, step: int) -> bool:
	if step < first or over(step):
		return false
	if absf(off) <= GOOD and step != _last:
		_last = step
		hits += 1
		return true
	misses += 1
	return false


func over(step: int) -> bool:
	return step >= first + STEPS


## 0 stood on their feet, 1 every step on the beat.
func score() -> float:
	return clampf((hits - misses * 0.5) / STEPS, 0.0, 1.0)
