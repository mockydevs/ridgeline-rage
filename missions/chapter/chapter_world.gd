class_name ChapterWorld
extends RefCounted
## What the runner is told about the world in each physics step. The caller fills it in; nothing here
## looks at a scene, so a test can play a whole mission with it.

var position: Vector3 = Vector3.ZERO ## the player
var mode: StringName = &"foot" ## foot, bike, boat or car
var speed: float = 0.0 ## m/s over the ground
var down: bool = false ## fallen or knocked over: whatever was carried is dropped
var people: Dictionary = {} ## person id (String) -> Vector3, for those who are in the world now
var comfort: BikeComfortMeter = null ## how the ride feels just now, for somebody who rides along
var hour: StringName = &"day" ## day, dusk or night, as in TimeOfDay
