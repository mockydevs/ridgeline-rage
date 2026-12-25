class_name Loot
extends FoodHands
## Something snatched off a table: the hand darts out, closes, and holds the thing against the ribs
## while one runs; then it goes into a pocket or under the shirt. Somebody else's Snack comes first.

const OUT: float = 0.26 ## s until the hand is there
const HAS: float = 0.34 ## s until it is off the table
const HOME: float = 0.75 ## s until it is held to the body
const TUCKS: float = 6.0 ## s until it is put away
const HELD := Vector3(0.10, -0.40, -0.20) ## against the middle of the shoulders, at the height of the mouth

var from := Vector3.ZERO ## in the world: where it lies

var _done: float = -1.0


static func grab(who: Person, called: StringName, at: Vector3) -> Loot:
	stop(who)
	var loot := Loot.new()
	loot.name = "Loot"
	loot.what = called
	loot.from = at
	loot.setup(who)
	loot._lay_out()
	return loot


static func of(who: Person) -> Loot:
	for child: Node in who.get_children():
		if child is Loot and not child.is_queued_for_deletion():
			return child
	return null


static func stop(who: Person) -> void:
	var old: Loot = of(who)
	if old != null:
		old._put_away()


## Puts it away now, to have the hands free.
func tuck() -> void:
	if _done < 0.0:
		_done = 0.0


func _lay_out() -> void:
	var plate: bool = _is_carried_flat()
	_food = _show(Food.heap(what, 0) if plate else Food.whole(what, 0))


## Cloth has no single piece: the folded stack is what one takes.
func _is_carried_flat() -> bool:
	return not Food.WHOLE.has(what)


func _process(delta: float) -> void:
	time += delta
	if time > TUCKS:
		tuck()
	if _done >= 0.0:
		_done += delta
		if _done > 0.5:
			_put_away()
			return
	_read()
	var flat: bool = _is_carried_flat()
	var there: Vector3 = person.global_transform.affine_inverse() * from
	var home: float = smoothstep(HAS, HOME, time)
	_lean(1, there, smoothstep(0.0, OUT, time) * (1.0 - home))
	var trunk: Vector3 = ((_whole["LeftShoulder"] as Transform3D).origin + (_whole["RightShoulder"] as Transform3D).origin) * 0.5 + Vector3.UP * 0.14
	var thick: float = PLATE if flat else (Food.WHOLE[what]["size"] as Vector3).z
	var held: Vector3 = trunk + HELD
	if _done > 0.0:
		held += Vector3(0.02, -0.16, 0.03) * smoothstep(0.0, 0.3, _done)
	var weight: float = smoothstep(0.0, OUT * 0.8, time) * (1.0 - smoothstep(0.28, 0.5, _done))
	_lead(1, there.lerp(held, home), 0.0, weight, thick)
	_food.transform = _in_hand(1, thick, false)
	if flat:
		_food.transform = _in_hand(1, thick, true) * Food.lies(what)
	_food.visible = time > HAS and _done < 0.28


func _by_its_end() -> float:
	return 1.0 - smoothstep(HAS, HOME, time)
