class_name Diner
extends FoodHands
## Somebody who sits at a table and eats with the right hand, as one does: a pinch of ugali is rolled in
## the fingers, takes a flake of fish or some greens with it, and goes to the mouth. The left hand rests
## on the edge of the table. The person's own sitting goes on underneath.

signal emptied

const TABLE: float = 0.74 ## m the table is high
const PLATES := Vector3(0.0, TABLE, -0.47) ## between the two plates, from the ground under the seat
const REST := Vector3(-0.235, TABLE + 0.012, -0.335) ## of the left wrist
const STOOPS: float = 0.16 ## rad forwards over the plate
const TAKES: float = 0.7 ## s until the hands are on the table
const CLOSE: float = 9.0 ## m from which the plates are worth a new mesh for each mouthful
## A mouthful from 0 to 1: at the ugali, rolled, at the fish, up, at the mouth, down.
const AT_UGALI: float = 0.13
const ROLLED: float = 0.27
const AT_FISH: float = 0.36
const TORN: float = 0.46
const UP: float = 0.63
const EATEN: float = 0.70
const DOWN: float = 0.88

static var _meals: Dictionary = {} # food -> its looks

var pace: float = 2.75 ## s a mouthful takes
var mouthfuls: int = Food.MOUTHFULS ## in one plate
var eaten: int = 0
var empty: bool = false

var _life: FaceLife
var _plates: MeshInstance3D
var _mouth := Vector3.ZERO
var gap: float = INF ## m from the food in the fingers to the mouth, for tests
var _led: int = -1 # which of the person's poses was led last: each only once
var _beat: float = 0.0
var _ends: float = -1.0
var _luck: float = 0.0


static func of(who: Person) -> Diner:
	return who.get_node_or_null(^"Diner") as Diner


static func give(who: Person, food: StringName, slow: float = 2.75, many: int = Food.MOUTHFULS) -> Diner:
	var diner := Diner.new()
	diner.name = "Diner"
	diner.what = food
	diner.pace = slow
	diner.mouthfuls = many
	diner.setup(who)
	diner._begin()
	return diner


## The plates for a kind of food, one look for each step until they are empty.
static func meal(food: StringName, gone: int) -> ArrayMesh:
	var key: String = "%s %d" % [food, gone]
	if not _meals.has(key):
		_meals[key] = Food.table_meal(food, gone)
	return _meals[key]


func _begin() -> void:
	_life = FaceLife.of(person)
	_luck = fposmod(person.get_instance_id() * 0.618, 1.0)
	for part: Node in person.find_children("Teeth", "MeshInstance3D", true, false):
		var box: AABB = (part as MeshInstance3D).get_aabb()
		_mouth = Vector3(0.0, box.get_center().y, box.position.z) - (_rest["Head"][2] as Transform3D).origin
	_plates = _show(meal(what, 0))
	_plates.position = PLATES
	_plates.material_override = Food.cooked()
	_plates.visible = true
	_plates.visibility_range_end = 45.0
	_food = _show(Food.morsel(&"ugali"))
	_picks = true


## Leaves the table: the plates are taken away.
func stop() -> void:
	person.face(&"Talk", 0.0)
	_plates.queue_free()
	_food.queue_free()
	set_process(false)
	name = "DinerGone"
	queue_free()


## Another plate, please.
func refill() -> void:
	eaten = 0
	empty = false
	_ends = -1.0
	_beat = 0.0
	time = 0.0
	_plates.mesh = meal(what, 0)


func _process(delta: float) -> void:
	time += delta
	if _ends >= 0.0:
		_ends += delta
	else:
		var before: float = _beat
		_beat += delta / pace * float(time > TAKES * 0.6)
		if before < EATEN and _beat >= EATEN:
			_swallow()
		if _beat >= 1.0:
			_beat = fposmod(_beat, 1.0)
			if eaten >= mouthfuls:
				_ends = 0.0
				empty = true
				emptied.emit()
	if not person.visible or not person.is_visible_in_tree():
		return
	if person.posed == _led:
		return
	_led = person.posed
	var weight: float = smoothstep(0.0, TAKES, time) * (1.0 - smoothstep(0.2, 0.2 + TAKES, _ends))
	var up: float = smoothstep(TORN, UP, _beat) * (1.0 - smoothstep(EATEN, DOWN, _beat)) if _ends < 0.0 else 0.0
	_read()
	_incline(STOOPS * weight * (0.75 + 0.55 * up), 0.0)
	# Eyes on the plate while the fingers work there.
	var looks: float = weight * (1.0 - smoothstep(TORN, UP, _beat)) * float(person.motion.watch == Vector3.INF)
	_swing("Head", Basis(Vector3.RIGHT, -0.30 * looks))
	_whole["Head"] = skeleton.get_bone_global_pose(_rest["Head"][0]).orthonormalized()
	var head: Transform3D = _whole["Head"]
	var mouth: Vector3 = head.origin + head.basis * (_rest["Head"][3] as Basis).inverse() * _mouth
	_arm(0, REST, Vector3(0.62, -0.10, -0.78), Vector3(0.05, -1.0, -0.10), Vector3(-0.9, -0.55, 0.35), 0.30, weight)
	_right(mouth, up, weight)
	_chew(up)


func _right(mouth: Vector3, up: float, weight: float) -> void:
	var ugali: Vector3 = PLATES + Food.UGALI_PLATE + Vector3(0.010 - 0.030 * eaten / mouthfuls, 0.030, 0.012)
	var fish: Vector3 = PLATES + Food.FISH_PLATE + Vector3(-0.040 + 0.085 * eaten / mouthfuls, 0.030, -0.008)
	if (eaten + int(_luck * 3.0)) % 3 == 2:
		fish = PLATES + Food.UGALI_PLATE + Vector3(0.055, 0.026, 0.025) # greens this time
	var roll := Vector3(0.02, TABLE + 0.085, -0.40)
	var tips: Vector3 = roll.lerp(ugali, smoothstep(0.0, AT_UGALI, _beat) * (1.0 - smoothstep(AT_UGALI + 0.03, ROLLED - 0.04, _beat)))
	tips = tips.lerp(fish, smoothstep(ROLLED, AT_FISH, _beat) * (1.0 - smoothstep(TORN, UP, _beat)))
	# The fingers work: they roll the ugali and pull the flesh off.
	var works: float = float(_beat > AT_UGALI and _beat < ROLLED) + float(_beat > AT_FISH and _beat < TORN)
	tips += Vector3(sin(time * 17.0), 0.4 * sin(time * 13.0), cos(time * 15.0)) * 0.004 * works
	tips = tips.lerp(mouth + Vector3(0.004, -0.010, -0.012), up)
	if _ends >= 0.0:
		tips = Vector3(0.23, TABLE + 0.02, -0.40)
	tips.y += 0.035 * sin(PI * clampf(up, 0.0, 1.0)) * float(_beat > EATEN)
	var fingers: Vector3 = Vector3(-0.42, -0.62, -0.66).normalized().slerp(Vector3(-0.62, 0.72, 0.30).normalized(), smoothstep(0.1, 0.95, up))
	var palm: Vector3 = Vector3(-0.35, -0.62, 0.70).normalized().slerp(Vector3(-0.30, 0.10, 0.95).normalized(), smoothstep(0.1, 0.95, up))
	var pinch: float = 0.40 + 0.07 * sin(time * 9.0) * works + 0.10 * float(_beat > AT_UGALI and _beat < EATEN)
	palm = (palm - fingers * palm.dot(fingers)).normalized()
	_arm(1, tips - fingers * 0.135 - palm * 0.030, fingers, palm, Vector3(0.95, -0.75, 0.30), pinch, weight)
	var wrist: Transform3D = skeleton.get_bone_global_pose(_rest["RightHand"][0]).orthonormalized()
	_food.position = wrist.origin + fingers * 0.135 + palm * 0.030
	gap = _food.position.distance_to(mouth)
	_food.visible = weight > 0.9 and _beat > AT_UGALI and _beat < EATEN


func _arm(side: int, wrist: Vector3, fingers: Vector3, palm: Vector3, bends: Vector3, closes: float, weight: float) -> void:
	var limb: Array = ARMS[side]
	var own: Array[Quaternion] = []
	for bone: String in limb:
		own.append(skeleton.get_bone_pose_rotation(_rest[bone][0]))
	reach(limb, wrist, bends)
	hand(side, fingers, palm)
	share_twist(side)
	for n: int in 3:
		var bone: int = _rest[limb[n]][0]
		skeleton.set_bone_pose_rotation(bone, own[n].slerp(skeleton.get_bone_pose_rotation(bone), weight))
	_curled[side] = -1.0
	curl(side, lerpf(HandLife.HANGS, closes, weight))


func _swallow() -> void:
	eaten += 1
	var gone: int = ceili(float(eaten) * Food.MOUTHFULS / mouthfuls)
	if meal(what, gone) != _plates.mesh:
		_plates.mesh = meal(what, gone)


func _chew(up: float) -> void:
	if _life.is_speaking():
		return
	var open: float = smoothstep(0.72, 1.0, up) * float(_beat < EATEN)
	var since: float = (fposmod(_beat - EATEN, 1.0)) * pace
	var chews: float = (0.5 - 0.5 * cos(since * TAU * 1.5)) * 0.28 if eaten > 0 and since > 0.1 and since < minf(pace * 0.75, 3.2) else 0.0
	person.face(&"Talk", maxf(open * 0.9, chews))
