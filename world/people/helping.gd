class_name Helping
extends FoodHands
## Somebody who helps another one up: hurries there, goes down to them, takes them by the arm and the
## back, comes up together with them, asks how they are and lets go. The one who was knocked over
## waits for them a moment. Whoever runs the place walks the helper by wish() and face().

enum Stage { COMES, TAKES, LIFTS, STANDS, LETS_GO }

const HURRIES: float = 2.3 ## m/s
const BESIDE: Vector2 = Vector2(0.70, 0.54) ## m from the middle of the chest to where the helper stands: over them, and beside them
const BOWS: Array[float] = [0.35, 0.12] ## rad the trunk goes after the hand at most: first, and then for the rest of the way
const HEADS: float = 0.55 ## m at least from the head of whoever gets up
const THERE: float = 0.22 ## m from that place at which they go down
const TAKES: float = 0.55 ## s until both hands have hold
const ROUND: float = 0.75 ## m further out that they walk round the head or the feet
const ASKS: float = 0.9 ## s they stand together before the hands let go
const BINDS: float = 4.0 ## s that they press on a wound and tie it first
const PATIENCE: float = 14.0 ## s after which whoever has not got there gives up
const LOW: Vector2 = Vector2(1.05, 0.35) ## m over the ground of the chest: from here on down one bends, and there as deep as one can
const WORKS: float = 0.50 ## m from what both hands are busy with
const KNEELS: float = 1.36 ## times as deep as for a moment, for whoever stays down
const HOLDS: float = 0.055 ## m from the wrist's line to the middle of an arm that is held

var helper: Reaction
var down: Reaction
var stage: Stage = Stage.COMES
var over: bool = false ## done; whoever began it frees it
var dresses: Callable ## what is done about the wound instead of a cloth round it
var works_at := Vector3.INF ## where both hands are busy, once nothing bleeds any more
var keeps: bool = false ## stays down with them, for somebody else is coming

var _beside := Vector3.ZERO # from the chest to the helper, level, in the world
var _by := Vector3.INF # where they walk first
var _time: float = 0.0
var _hold: float = 0.0 # how far the hands have hold, 0 to 1
var _deep: float = 0.0
var _bowed: float = 0.42
var _near: int = 0 # which arm is taken
var _hand: int = 1 # with which hand
var _at: Array[Spring] = []
var _seen: int = -1


## by: a corner to go round first, or INF.
static func begin(who: Reaction, fallen: Reaction, by: Vector3 = Vector3.INF) -> Helping:
	var one := Helping.new()
	one.name = "Helping"
	one.helper = who
	one.down = fallen
	if by != Vector3.INF and by.distance_to(fallen.person.global_position) > 0.3:
		one._by = by
	one.setup(who.person)
	for side: int in 2:
		one._at.append(Spring.new(9.0, 1.0))
	one._choose_side()
	if fallen.tumble != null:
		fallen.tumble.waits = true
	return one


## Beside the chest, on this side of the body: nobody steps over them.
func _choose_side() -> void:
	var fallen: Person = down.person
	var chest: Vector3 = _joint("UpperChest")
	var along: Vector3 = chest - _joint("Hips")
	along.y = 0.0
	var from: Vector3 = person.global_position - chest
	from.y = 0.0
	var across: Vector3 = along.cross(Vector3.UP).normalized() if along.length() > 0.15 else from.normalized()
	if across == Vector3.ZERO:
		across = fallen.global_basis.x.normalized()
	_beside = across * (1.0 if across.dot(from) >= 0.0 else -1.0)


func _joint(bone: String) -> Vector3:
	return down.person.global_transform * down.person.joint(bone)


func _place() -> Vector3:
	if works_at != Vector3.INF:
		var beside: Vector3 = works_at + _beside * WORKS
		beside.y = person.global_position.y
		return beside
	var chest: Vector3 = _joint("UpperChest")
	var far: float = BESIDE.y if stage == Stage.STANDS else BESIDE.x
	if stage != Stage.STANDS:
		far = maxf(far, (_joint("Head") - chest).dot(_beside) + HEADS)
	var at_: Vector3 = chest + _beside * far
	at_.y = person.global_position.y
	return at_


## m/s: there, and then along with them.
func wish() -> Vector3:
	if _by != Vector3.INF and stage == Stage.COMES:
		var round: Vector3 = _by - person.global_position
		round.y = 0.0
		if round.length() > 0.5:
			return round.normalized() * HURRIES
		_by = Vector3.INF
		_choose_side()
	var way: Vector3 = _place() - person.global_position
	way.y = 0.0
	if stage == Stage.COMES:
		# Round them, and not over them: what is still missing along the body is walked further out.
		var along: float = way.dot(_beside.cross(Vector3.UP))
		if way.dot(_beside) > -0.1:
			way += _beside * ROUND * smoothstep(0.25, 0.9, absf(along))
		return way.normalized() * clampf(way.length() * 1.8, 0.45, HURRIES)
	if way.length() < 0.06 or stage == Stage.LETS_GO:
		return Vector3.ZERO
	return (way * 3.5).limit_length(1.8)


## The heading that has them in front.
func face() -> float:
	var way: Vector3 = (_joint("UpperChest") if works_at == Vector3.INF else works_at) - person.global_position
	return atan2(-way.x, -way.z)


## Hands off at once: something else has happened.
func give_up() -> void:
	if down.tumble != null:
		down.tumble.waits = false
	helper.sidles = false
	down.sidles = false
	stage = Stage.LETS_GO


func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	_time += delta
	if stage != Stage.LETS_GO and not helper.is_calm():
		give_up()
	match stage:
		Stage.COMES:
			var way: Vector3 = _place() - person.global_position
			way.y = 0.0
			if down.mood != Reaction.Mood.DOWN or _time > PATIENCE:
				give_up() # up again without help
			elif way.length() < THERE:
				_next(Stage.TAKES)
				helper.sidles = true
				_take_hold()
		Stage.TAKES:
			# First the bleeding, then up.
			var cut: Wounded = Wounded.of(down.person)
			if cut != null and cut.bleeds():
				if _time > BINDS:
					if dresses.is_valid():
						dresses.call()
					else:
						cut.bind()
					_time = TAKES
			elif _time > TAKES + 0.35 and not keeps:
				if down.tumble != null:
					down.tumble.waits = false
				_next(Stage.LIFTS)
		Stage.LIFTS:
			if down.mood != Reaction.Mood.DOWN:
				down.sidles = true
				FaceLife.of(person).say("Pole sana! Uko sawa?")
				_next(Stage.STANDS)
			elif _time > PATIENCE:
				give_up()
		Stage.STANDS:
			if _time > ASKS:
				FaceLife.of(down.person).say("Niko sawa, asante sana.")
				give_up()
				down.helped_by(helper)
	var holds: bool = stage in [Stage.TAKES, Stage.LIFTS, Stage.STANDS] and person.motion.close
	_hold = move_toward(_hold, float(holds), delta / TAKES)
	var ground: float = person.global_position.y
	var low: float = clampf(inverse_lerp(LOW.x, LOW.y, _joint("UpperChest").y - ground), 0.0, 1.0) if holds else 0.0
	_deep = lerpf(_deep, low * (KNEELS if keeps else 1.0), 1.0 - exp(-5.5 * delta))
	if stage == Stage.LETS_GO and _hold <= 0.0 and _deep < 0.01:
		over = true
		person.motion.hands.forget()
		set_process(false)
		return
	person.motion.pastime.pause(2.0)
	if stage != Stage.LETS_GO:
		helper.minds(_joint("Head") + Vector3.DOWN * 1.05, 0.5)
	if person.posed == _seen or _hold <= 0.0 and _deep < 0.01:
		return
	_seen = person.posed
	_whole.clear()
	go_down(_deep)
	_read()
	_bowed = lerpf(_bowed, 0.22 if stage >= Stage.LIFTS else (0.62 if keeps else 0.42), 1.0 - exp(-4.0 * delta))
	_incline(_bowed * _deep, 0.0)
	var grips: Array[Vector3] = _grips()
	for side: int in 2:
		_at[side].step(grips[side], delta)
	# The trunk goes with the hand that has the arm.
	for most: float in BOWS:
		_most = most
		_lean(_hand, _at[_hand].value, smoothstep(0.0, 1.0, _hold))
	for side: int in 2:
		_grasp(side)


func _next(to: Stage) -> void:
	stage = to
	_time = 0.0


## The arm that is on this side, and the hand that is nearer to it.
func _take_hold() -> void:
	var mine: Transform3D = person.global_transform.orthonormalized().affine_inverse()
	_near = 0 if _joint("LeftLowerArm").distance_to(person.global_position) < _joint("RightLowerArm").distance_to(person.global_position) else 1
	_hand = 1 if (mine * _joint(["Left", "Right"][_near] + "LowerArm")).x > (mine * _joint("UpperChest")).x else 0
	for side: int in 2:
		_at[side].value = person.joint(["LeftHand", "RightHand"][side]) + Vector3(0.0, 0.05, -0.12)
		_at[side].speed = Vector3.ZERO


## Where the left and the right hand take hold, in the helper's space.
func _grips() -> Array[Vector3]:
	var mine: Transform3D = person.global_transform.orthonormalized().affine_inverse()
	var called: String = ["Left", "Right"][_near]
	var arm: Vector3 = _joint(called + "UpperArm").lerp(_joint(called + "LowerArm"), 0.6)
	var back: Vector3 = _joint("UpperChest") + _beside * 0.09 + Vector3.UP * 0.05
	var there: Array[Vector3] = [mine * back, mine * back]
	there[_hand] = mine * arm
	var cut: Wounded = Wounded.of(down.person)
	if stage == Stage.TAKES and cut != null and cut.bleeds():
		there[_hand] = mine * cut.wound.place()
		there[1 - _hand] = there[_hand] + Vector3(0.05, 0.03, 0.0)
	elif works_at != Vector3.INF:
		var busy: float = _time * 4.0
		there[0] = mine * works_at + Vector3(-0.05 + 0.015 * sin(busy), 0.03, 0.012 * cos(busy))
		there[1] = mine * works_at + Vector3(0.05 - 0.015 * sin(busy), 0.03, -0.012 * cos(busy))
	return there


## The hand goes from where it hangs to where it takes hold. What is out of reach it stretches out for.
func _grasp(side: int) -> void:
	var weight: float = smoothstep(0.0, 1.0, _hold)
	if weight <= 0.0:
		return
	var out: float = side * 2.0 - 1.0
	var limb: Array = ARMS[side]
	var from: Vector3 = (_whole[["LeftShoulder", "RightShoulder"][side]] as Transform3D) * (_rest[limb[0]][4] as Vector3)
	var hangs: Vector3 = skeleton.get_bone_global_pose(_rest[limb[2]][0]).origin
	var to: Vector3 = _at[side].value
	var own: Array[Quaternion] = []
	for bone: String in limb:
		own.append(skeleton.get_bone_pose_rotation(_rest[bone][0]))
	var fingers: Vector3 = ((to - from).normalized() + Vector3(-0.35 * out, 0.10, -0.25)).normalized()
	var palm: Vector3 = Vector3(-0.75 * out, -0.55, -0.35)
	palm = (palm - fingers * palm.dot(fingers)).normalized()
	reach(limb, hangs.lerp(to - fingers * GRIP - palm * HOLDS, weight), Vector3(1.0 * out, -0.45, 0.35))
	hand(side, fingers, palm)
	for n: int in 3:
		var bone: int = _rest[limb[n]][0]
		skeleton.set_bone_pose_rotation(bone, own[n].slerp(skeleton.get_bone_pose_rotation(bone), weight if n == 2 else smoothstep(0.0, 0.3, _hold)))
	_curled[side] = -1.0
	curl(side, lerpf(HandLife.HANGS, 0.45 if side == _hand else 0.16, weight))
