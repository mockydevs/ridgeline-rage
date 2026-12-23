class_name RiderInput
extends RefCounted
## One physics step of rider intent. Player, AI, tests and replays all drive a bike through this.

var throttle: float = 0.0 ## 0..1
var front_brake: float = 0.0 ## 0..1
var rear_brake: float = 0.0 ## 0..1
var steer: float = 0.0 ## -1 = full left, +1 = full right
var weight: float = 0.0 ## -1 = lean back, +1 = lean forward
var gear_up: bool = false ## true only on the step it was pressed
var gear_down: bool = false ## true only on the step it was pressed
var reset: bool = false ## true only on the step it was pressed

## Combat. SHOVE is not a button: the fighter turns an attack into one when the bikes are touching.
enum Attack { NONE, PUNCH, KICK, SHOVE }

var attack: Attack = Attack.NONE ## set only on the step it was asked for
var attack_side: int = 0 ## -1 left, +1 right
var block: bool = false ## held
