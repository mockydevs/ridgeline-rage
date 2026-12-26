class_name StoryCommotion
extends Commotion
## The street's commotion with the people of the story standing in it, so that who walks by goes
## round them.

var standing: PackedVector3Array = []


func begin(delta: float) -> void:
	super(delta)
	for n: int in standing.size():
		add(-1000 - n, standing[n], Vector3.ZERO, Vector3.FORWARD, Vector2(0.3, 0.3), true)
