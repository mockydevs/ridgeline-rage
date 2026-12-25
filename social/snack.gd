class_name Snack
extends FoodHands

## Somebody eats something out of the hand, standing or walking. It may first be taken from
## somebody who hands it over (see Handing): `time` then starts before 0.

signal finished

const ROUND: float = 2.3 ## s from bite to bite
const KEEPS: float = 0.75 ## s until a thing that is not eaten is put away
const TAKES: float = 0.55 ## s until the arm is up, and until it hangs again
## In the person's space, for the right hand; the left is the mirror image.
const LOW := Vector3(0.11, -0.40, -0.40) ## of the food between two bites, against the mouth's height over the shoulders
const DISH := Vector3(-0.09, -0.38, -0.40) ## of the dish

var bites: int = 0
var meets := Vector3.INF ## in the world: where it is handed over

var _life: FaceLife
var _sound: AudioStreamPlayer3D
var _mouth := Vector3.ZERO ## against the head, at rest
var _ends: float = -1.0 ## s since the last bite, or -1


## meets: where another hand holds it out from GIVES seconds on; without, it is in the hand at once.
static func eat(who: Person, called: StringName, meets_at := Vector3.INF) -> Snack:
	stop(who)
	var snack := Snack.new()
	snack.name = "Snack"
	snack.what = called
	snack.meets = meets_at
	if meets_at != Vector3.INF:
		snack.time = -GIVES
	snack.setup(who)
	snack._begin()
	return snack


## At once, whatever is still in the hand.
static func stop(who: Person) -> void:
	var old: Snack = of(who)
	if old != null:
		old._put_away()


static func of(who: Person) -> Snack:
	for child: Node in who.get_children():
		if child is Snack and not child.is_queued_for_deletion():
			return child
	return null


func _begin() -> void:
	_life = FaceLife.of(person)
	for part: Node in person.find_children("Teeth", "MeshInstance3D", true, false):
		var box: AABB = (part as MeshInstance3D).get_aabb()
		_mouth = Vector3(0.0, box.get_center().y, box.position.z) - (_rest["Head"][2] as Transform3D).origin
	_picks = Food.is_served(what) and not what in Food.KEPT
	_lay_out()
	_sound = AudioStreamPlayer3D.new()
	_sound.stream = load("res://assets/audio/eat_%s.wav" % Food.sounds(what))
	_sound.volume_db = -9.0
	_sound.max_distance = 12.0
	_sound.position.y = 1.6
	person.add_child(_sound)
	# Nothing may lie on the ground for the first frame.
	_process(0.0)


func _put_away() -> void:
	person.face(&"Talk", 0.0)
	if is_instance_valid(_sound):
		_sound.queue_free()
	super()


func _process(delta: float) -> void:
	time += delta
	if _ends >= 0.0:
		_ends += delta
	var kept: bool = what in Food.KEPT
	if kept and time > KEEPS and _ends < 0.0:
		_ends = 0.5
	var ends: float = 1.0 - smoothstep(0.5, 0.5 + TAKES, _ends)
	var weight: float = smoothstep(0.0, TAKES, time) * ends
	if _ends > 0.5 + TAKES:
		_put_away()
		finished.emit()
		return
	_read()
	var served: bool = Food.is_served(what)
	var takes: int = 0 if served else 1 # the hand that takes it
	var handed: bool = meets != Vector3.INF
	var there := Vector3.ZERO
	if handed:
		there = person.global_transform.affine_inverse() * meets
		_lean(takes, there, smoothstep(-0.75, -0.05, time) * (1.0 - smoothstep(0.05, 0.75, time)))
	var head: Transform3D = _whole["Head"]
	var mouth: Vector3 = head.origin + head.basis * (_rest["Head"][3] as Basis).inverse() * _mouth
	# Up to the mouth, a moment there, and down again.
	var beat: float = fposmod(time - TAKES * 0.6, ROUND) if time > TAKES * 0.6 else 0.0
	var up: float = smoothstep(0.35, 0.95, beat) * (1.0 - smoothstep(1.25, 1.8, beat)) if _ends < 0.0 else 0.0
	if kept:
		up = 0.0
	elif _ends < 0.0 and time - TAKES * 0.6 > ROUND * bites + 1.12:
		_bite()
	# What is held low goes with the trunk and not with every turn of the head.
	var trunk: Vector3 = ((_whole["LeftShoulder"] as Transform3D).origin + (_whole["RightShoulder"] as Transform3D).origin) * 0.5
	trunk.y = mouth.y
	var thick: float = 0.006 if served else (Food.WHOLE[what]["size"] as Vector3).z
	var own: float = smoothstep(-0.75, -0.05, time) * ends if handed else weight
	var home: float = smoothstep(0.0, 0.65, time) if handed else 1.0
	if served:
		_lead(0, there.lerp(trunk + DISH, home), 0.0, own, PLATE)
		_set_dish(_in_hand(0, PLATE, true))
	var low: Vector3 = trunk + (LOW if not served else DISH + Vector3(0.02, 0.115, 0.0))
	if not served:
		low = there.lerp(low, home)
	var high: Vector3 = mouth + Vector3(0.0, -0.004, -thick * 0.75)
	if Food.is_long(what):
		high.x += END - Food.bite_at(what, bites)
	_lead(1, low.lerp(high, up), up, (0.0 if kept else weight) if served else own, thick)
	_food.transform = _in_hand(1, thick, false)
	var has: bool = time >= 0.0 and own > 0.25
	_food.visible = has and _ends < 0.0 and (not served or (up > 0.02 and beat < 1.12))
	if served:
		_dish.visible = has
		_heap.visible = has
	if time >= 0.0 and not kept:
		_chew(beat, up)


func _by_its_end() -> float:
	return 1.0 - smoothstep(0.0, 0.65, time) if meets != Vector3.INF else 0.0


func _bite() -> void:
	bites += 1
	_sound.pitch_scale = randf_range(0.93, 1.07)
	_sound.play()
	if _dish != null:
		_heap.mesh = Food.heap(what, bites)
	elif bites < Food.BITES:
		_food.mesh = Food.whole(what, bites)
	if bites >= Food.BITES:
		_ends = 0.0


## The mouth opens for the food and then has work to do.
func _chew(beat: float, up: float) -> void:
	if _life.is_speaking():
		return
	var open: float = smoothstep(0.75, 1.0, up) * float(beat < 1.12)
	var since: float = beat - 1.12 if beat > 1.12 else (beat + ROUND - 1.12 if bites > 0 else -1.0)
	var chews: float = (0.5 - 0.5 * cos(since * TAU * 1.6)) * 0.30 if since > 0.1 and since < 1.8 else 0.0
	person.face(&"Talk", maxf(open * 0.95, chews))
