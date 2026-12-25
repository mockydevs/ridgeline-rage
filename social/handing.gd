class_name Handing
extends FoodHands

## Somebody who sells takes a thing from the table and holds it out until the other hand has it,
## GIVES seconds on. The other one is a Snack that was told the same place.

const DOWN := Vector3(0.20, 0.98, -0.40) ## where it is picked up, before the one who sells

var meets := Vector3.ZERO ## in the world


## Where two who face each other reach the same spot, over what is between them.
static func between(a: Person, b: Person) -> Vector3:
	var middle: Vector3 = (a.global_position + b.global_position) * 0.5
	return middle + Vector3.UP * 1.19


static func give(who: Person, called: StringName, meets_at: Vector3) -> Handing:
	stop(who)
	var handing := Handing.new()
	handing.name = "Handing"
	handing.what = called
	handing.meets = meets_at
	handing.setup(who)
	handing._lay_out()
	return handing


static func stop(who: Person) -> void:
	for child: Node in who.get_children():
		if child is Handing and not child.is_queued_for_deletion():
			(child as Handing)._put_away()


func _process(delta: float) -> void:
	time += delta
	if time > GIVES + 0.7:
		_put_away()
		return
	_read()
	var there: Vector3 = person.global_transform.affine_inverse() * meets
	var out: float = smoothstep(0.50, GIVES - 0.15, time)
	var back: float = smoothstep(GIVES + 0.05, GIVES + 0.7, time)
	_lean(1, there, out * (1.0 - back))
	var served: bool = Food.is_served(what)
	var thick: float = PLATE if served else (Food.WHOLE[what]["size"] as Vector3).z
	_lead(1, DOWN.lerp(there, out), 0.0, smoothstep(0.0, 0.42, time) * (1.0 - back), thick)
	var has: bool = time > 0.42 and time < GIVES
	if served:
		_set_dish(_in_hand(1, thick, true))
		_dish.visible = has
		_heap.visible = has
	else:
		_food.transform = _in_hand(1, thick, false)
		_food.visible = has
