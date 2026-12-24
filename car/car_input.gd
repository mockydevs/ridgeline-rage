class_name CarInput
extends RefCounted
## One physics step of driver intent. Player, computer, tests and network all drive a car through this.

var throttle: float = 0.0 ## 0..1
## 0..1. Pressed again while standing still, the car reverses; then this is the reverse pedal and
## `throttle` brakes, so that one pair of keys is always "forwards" and "backwards".
var brake: float = 0.0
var steer: float = 0.0 ## -1 = full left, +1 = full right
var handbrake: bool = false
