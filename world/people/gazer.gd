class_name Gazer
extends RefCounted
## Somebody with eyes that can be on something: what a Chat needs of those who talk.

var person: Person
var _gazes: float = 0.0


func sees(eyes: Vector3, seconds: float) -> void:
	person.motion.watch = eyes
	_gazes = seconds


func gaze(delta: float) -> void:
	_gazes -= delta
	if _gazes <= 0.0:
		person.motion.watch = Vector3.INF
