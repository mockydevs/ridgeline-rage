class_name BikeState
extends RefCounted
## Everything needed to show or restore a bike at one physics step. Used by online play and replays.

var tick: int = 0 ## physics step number
var position: Vector3 = Vector3.ZERO ## bike body origin, world space
var rotation: Quaternion = Quaternion.IDENTITY
var linear_velocity: Vector3 = Vector3.ZERO
var angular_velocity: Vector3 = Vector3.ZERO
var steer: float = 0.0 ## -1..1, right positive
var front_compression: float = 0.0 ## metres
var rear_compression: float = 0.0
var front_wheel_speed: float = 0.0 ## rad/s, forward positive
var rear_wheel_speed: float = 0.0
var rpm: float = 0.0
var gear: int = 1
var crashed: bool = false
var throttle: float = 0.0 ## 0..1
