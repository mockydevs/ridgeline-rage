class_name Rescue
extends Node3D
## Two medics take somebody away who lies badly hurt: one kneels down and binds the wound, the other
## brings the stretcher out of the ambulance. Together they lift them on to it, push it to the doors at
## the back and in. Medics has the medics and the car; step() does all of it.

enum Stage { OPENS, OUT, BRINGS, PARKS, STOOPS, LIFTS, RETURNS, TAKES_AWAY, LINES_UP, IN, CLOSES, DONE }

const REACH: float = 1.52 ## m from the middle of the stretcher to whoever pushes it
const BEHIND: float = 1.40 ## m from the back of the car to the middle of the stretcher as it comes out
const INSIDE: float = -1.02 ## m, the same once it is in
const RUNS: float = 2.6 ## m/s with an empty one
const ROLLS: float = 1.45 ## m/s with somebody on it
const BENDS: float = 0.45 ## rad they turn at once at most: it is long
const ASIDE: float = 0.84 ## m from the middle of who lies there to the middle of the stretcher
const WAITS: float = 4.2 ## m from them that the stretcher waits until its side is known
const STRAIGHTENS: float = 0.9 ## s that they are laid straight before they are lifted
const LIFTS: float = 2.0 ## s
const SLIDES: float = 1.7 ## s in or out of the car
const LATE: float = 30.0 ## s for each step, and then it is over somehow

var stage: Stage = Stage.OPENS
var patient: Reaction
var medics: Medics
var car: EmergencyCar
var pushes: Medics.Medic
var kneels: Medics.Medic
var stretcher := Stretcher.new()
var aboard: bool = false ## they lie on it

var _time: float = 0.0
var _hands: Array[Holding] = []
var _held: bool = false ## the stretcher goes with whoever pushes it
var _ahead := Vector3.FORWARD # the way the stretcher stands beside them
var _middle := Vector3.ZERO # of who lies there
var _head := Vector3.FORWARD # which way their head lies
var _beside := Vector3.RIGHT # from them to who kneels
var _first := false # past the point from which one comes straight
var _from: Array[Transform3D] = []
var _straight: Array[Transform3D] = []
var _ground: Transform3D


func begin(of: Medics, who: Reaction, near: Medics.Medic, far: Medics.Medic) -> void:
	medics = of
	patient = who
	kneels = near
	pushes = far
	car = of.car
	top_level = true
	add_child(stretcher)
	stretcher.visible = false
	for medic: Medics.Medic in [pushes, kneels]:
		_hands.append(Holding.of(medic.person))


func is_over() -> bool:
	return stage == Stage.DONE


## Everything as it was, as far as that goes: whoever is on the stretcher is taken along.
func stop() -> void:
	for hands: Holding in _hands:
		hands.let_go()
	pushes.one.sidles = false
	kneels.one.sidles = false
	_drop_helps()
	if patient != null and patient.person.taken and stage >= Stage.LIFTS and (patient.tumble == null or not patient.tumble.is_down()):
		patient.person.taken = false
		patient.person.set_process(true)
		medics.gone(patient)
	if car != null and is_instance_valid(car):
		car.open_back(0.0)
	stage = Stage.DONE


func _next(to: Stage) -> void:
	stage = to
	_time = 0.0
	_first = false


func step(delta: float) -> void:
	_time += delta
	if stage == Stage.DONE:
		return
	if _time > LATE or not is_instance_valid(car) or not is_instance_valid(patient.person) or patient.dead or stage < Stage.LIFTS and patient.mood != Reaction.Mood.DOWN:
		stop()
		return
	_kneel(delta)
	match stage:
		Stage.OPENS:
			if _go_to(pushes, _van(0.0, BEHIND + REACH), RUNS + 0.8, delta) and _line_up(pushes, _van(0.0, BEHIND + REACH), _van_ahead(), delta):
				stretcher.visible = true
				_next(Stage.OUT)
			car.open_back(clampf((_time - 0.8) / 0.6, 0.0, 1.0))
		Stage.OUT:
			_slide(1.0 - _time / SLIDES)
			_stay(pushes, _van(0.0, BEHIND + REACH), _van_ahead(), delta)
			if _time > SLIDES * 0.6:
				_take_handle()
			if _time > SLIDES + 0.3:
				_held = true
				_next(Stage.BRINGS)
		Stage.BRINGS:
			stretcher.high = move_toward(stretcher.high, Stretcher.HIGH, delta * 0.5)
			var known: bool = kneels.helps != null and kneels.helps.stage == Helping.Stage.TAKES
			if known:
				_find_place()
				var spot: Vector3 = _spot()
				if not _first:
					_first = _push_to(spot - _ahead * 1.3, RUNS, 0.45, delta)
				elif _push_to(spot - _ahead * 0.35, ROLLS, 0.35, delta):
					_next(Stage.PARKS)
			elif Errand.flat(pushes.person.global_position, patient.person.global_position) > WAITS + REACH:
				_push_to(patient.person.global_position, RUNS, 0.5, delta)
			else:
				pushes.one.step(delta, Vector3.ZERO, null)
		Stage.PARKS:
			stretcher.high = move_toward(stretcher.high, Stretcher.LOW, delta * 0.6)
			if _line_up(pushes, _spot(), _ahead, delta) and stretcher.high <= Stretcher.LOW:
				_held = false
				_hands[0].let_go()
				_next(Stage.STOOPS)
		Stage.STOOPS:
			var cut: Wounded = Wounded.of(patient.person)
			var there: bool = _line_up(pushes, _end(_middle), _ahead, delta)
			if there and (cut == null or not cut.bleeds()):
				_take_up()
				_next(Stage.LIFTS)
		Stage.LIFTS:
			_lift(delta)
		Stage.RETURNS:
			_hands[1].let_go()
			if _line_up(pushes, _spot(), _ahead, delta):
				_take_handle()
				stretcher.high = move_toward(stretcher.high, Stretcher.HIGH, delta * 0.4)
				if stretcher.high >= Stretcher.HIGH:
					_held = true
					_next(Stage.TAKES_AWAY)
			_accompany(delta)
		Stage.TAKES_AWAY:
			if not _first:
				_first = _push_to(_van(0.0, BEHIND + REACH + 1.7), ROLLS, 0.5, delta)
			elif _push_to(_van(0.0, BEHIND + REACH + 0.4), ROLLS * 0.7, 0.3, delta):
				_next(Stage.LINES_UP)
			_accompany(delta)
		Stage.LINES_UP:
			if _line_up(pushes, _van(0.0, BEHIND + REACH), _van_ahead(), delta):
				_held = false
				_next(Stage.IN)
			_accompany(delta)
		Stage.IN:
			var k: float = _time / SLIDES
			_slide(k)
			_stay(pushes, _van(0.0, BEHIND + REACH - minf(k, 1.0) * 1.7), _van_ahead(), delta)
			if k > 0.62:
				_hands[0].let_go()
			_accompany(delta)
			if k >= 1.0:
				stretcher.visible = false
				patient.person.taken = false
				patient.person.set_process(true)
				medics.gone(patient)
				aboard = false
				_next(Stage.CLOSES)
		Stage.CLOSES:
			car.open_back(1.0 - _time / 0.7)
			_stay(pushes, _van(0.0, 1.25), _van_ahead(), delta)
			_accompany(delta)
			if _time > 0.8:
				stop()
				return
	if _held:
		_along()
	stretcher.settle()
	if _hands[0].holds and stage != Stage.LIFTS:
		_hands[0].grips = stretcher.grips()
	if aboard and stage != Stage.LIFTS:
		patient.person.global_transform = stretcher.bed()


## A place behind the car: across, and m from its back.
func _van(across: float, off: float) -> Vector3:
	var at: Vector3 = car.vehicle.position + car.vehicle.basis * Vector3(across, 0.0, car.back() + off)
	at.y = _level(at)
	return at


func _van_ahead() -> Vector3:
	var way: Vector3 = -car.vehicle.basis.z
	way.y = 0.0
	return way.normalized()


func _level(at: Vector3) -> float:
	return float(pushes.one.height.call(at)) if pushes.one.height.is_valid() else pushes.person.global_position.y


## The stretcher behind the car at 0, and in it at 1.
func _slide(k: float) -> void:
	k = clampf(k, 0.0, 1.0)
	var at: Vector3 = _van(0.0, lerpf(BEHIND, INSIDE, smoothstep(0.0, 1.0, k)))
	stretcher.global_transform = Transform3D(Basis.looking_at(_van_ahead()), at)
	stretcher.high = Stretcher.HIGH
	stretcher.fold = smoothstep(0.12, 0.42, k)


func _take_handle() -> void:
	_hands[0].holds = true
	_hands[0].under = false
	_hands[0].deep = 0.0


## The stretcher is where the one who pushes it has it.
func _along() -> void:
	var ahead: Vector3 = -pushes.person.global_basis.z
	ahead.y = 0.0
	ahead = ahead.normalized()
	var at: Vector3 = pushes.person.global_position + ahead * REACH
	var front: float = _level(at + ahead * 0.66)
	var back: float = _level(at - ahead * 0.66)
	at.y = (front + back) * 0.5
	stretcher.global_transform = Transform3D(Basis.looking_at((ahead * 1.32 + Vector3.UP * (front - back)).normalized()), at)


## Pushes it there; true once near enough. Long as it is it goes round in a bow.
func _push_to(to: Vector3, pace: float, near: float, delta: float) -> bool:
	var one: Reaction = pushes.one
	one.sidles = false
	var here: Vector3 = pushes.person.global_position
	if Errand.flat(to, here) < near:
		one.step(delta, -pushes.person.global_basis.z * 0.3, null)
		return true
	var wish: Vector3 = medics.towards(pushes, to, pace, delta, 1.0)
	wish.y = 0.0
	if wish.length() < 0.05:
		one.step(delta, Vector3.ZERO, null)
		return false
	var ahead: Vector3 = -pushes.person.global_basis.z
	var off: float = ahead.signed_angle_to(wish, Vector3.UP)
	var slow: float = lerpf(1.0, 0.3, clampf(absf(off) / 1.2, 0.0, 1.0))
	one.step(delta, ahead.rotated(Vector3.UP, clampf(off, -BENDS, BENDS)) * maxf(wish.length() * slow, 0.45), null)
	return false


func _go_to(medic: Medics.Medic, to: Vector3, pace: float, delta: float) -> bool:
	if _first or Errand.flat(to, medic.person.global_position) < 0.5:
		_first = true
		return true
	medic.one.sidles = false
	medic.one.step(delta, medics.towards(medic, to, pace, delta), null)
	return false


## The last small steps to a place, facing that way; true once there.
func _line_up(medic: Medics.Medic, to: Vector3, ahead: Vector3, delta: float) -> bool:
	_stay(medic, to, ahead, delta)
	var off: float = absf(angle_difference(medic.person.rotation.y, atan2(-ahead.x, -ahead.z)))
	return Errand.flat(to, medic.person.global_position) < 0.07 and off < 0.05


func _stay(medic: Medics.Medic, to: Vector3, ahead: Vector3, delta: float) -> void:
	var way: Vector3 = to - medic.person.global_position
	way.y = 0.0
	medic.one.sidles = true
	medic.one.step(delta, (way * 3.0).limit_length(1.1), null, atan2(-ahead.x, -ahead.z))


func _joint(bone: String) -> Vector3:
	return patient.person.global_transform * patient.person.joint(bone)


## One kneels beside them and stays there until they are lifted.
func _kneel(delta: float) -> void:
	if stage >= Stage.LIFTS:
		return
	if patient.tumble != null and patient.tumble.stage == Tumble.Stage.LIES:
		patient.tumble._time = 0.0 # nobody gets up now
	var one: Reaction = kneels.one
	if kneels.helps != null and kneels.helps.over:
		_drop_helps()
	if kneels.helps == null:
		var to: Vector3 = patient.person.global_position
		if Errand.flat(to, kneels.person.global_position) < Medics.BEGINS:
			kneels.helps = Helping.begin(one, patient, one.way_to(to))
		else:
			one.step(delta, medics.towards(kneels, to, Medics.HURRIES, delta), null)
			return
	kneels.helps.keeps = true
	one.step(delta, kneels.helps.wish(), null, kneels.helps.face())


func _drop_helps() -> void:
	if kneels.helps != null:
		kneels.helps.give_up()
		kneels.helps.queue_free()
		kneels.helps = null
		kneels.person.motion.hands.forget()


## How they lie, and with it where the stretcher goes: on the side where nobody kneels.
func _find_place() -> void:
	if _first or stage != Stage.BRINGS:
		return
	var along: Vector3 = _joint("UpperChest") - _joint("Hips")
	along.y = 0.0
	_head = along.normalized() if along.length() > 0.12 else kneels.helps._beside.cross(Vector3.UP).normalized()
	_beside = _head.cross(Vector3.UP).normalized()
	if _beside.dot(kneels.person.global_position - _joint("Hips")) < 0.0:
		_beside = -_beside
	_middle = _joint("Hips") - _head * 0.05
	_middle.y = _level(_middle)
	var best: float = INF
	for way: float in [1.0, -1.0]:
		var ahead: Vector3 = _head * way
		var spot: Vector3 = _middle - _beside * ASIDE - ahead * REACH
		var far: float = Errand.flat(spot - ahead * 1.3, pushes.person.global_position) + (50.0 if car.is_inside(spot, 0.4) or car.is_inside(spot + ahead * REACH * 1.6, 0.2) else 0.0)
		if far < best:
			best = far
			_ahead = ahead


func _spot() -> Vector3:
	return _middle - _beside * ASIDE - _ahead * REACH


## Where the one who pushes stands to lift: at the end of them that is nearer.
func _end(middle: Vector3) -> Vector3:
	return middle - _ahead * 1.22


## From how they lie there to flat on the back.
func _take_up() -> void:
	_drop_helps()
	var person: Person = patient.person
	var skeleton: Skeleton3D = person._skeleton
	var tumble: Tumble = patient.tumble
	_ground = Stretcher.lies(_head, _middle)
	_from = tumble._player.rebase(RiderMotionPlayer.capture_pose(skeleton), skeleton, (_ground * skeleton.transform).affine_inverse() * skeleton.global_transform)
	tumble.stop()
	person.gait = 0.0
	person.turning = 0.0
	person.motion.placed()
	person.pose(0.0)
	_straight = RiderMotionPlayer.capture_pose(skeleton)
	person.taken = true
	person.set_process(false)
	person.global_transform = _ground
	tumble._player.apply(skeleton, _from)
	stretcher.head = -1.0 if _head.dot(_ahead) > 0.0 else 1.0


func _lift(delta: float) -> void:
	var person: Person = patient.person
	patient.tumble._player.apply(person._skeleton, RiderMotionPlayer.blend_poses(_from, _straight, smoothstep(0.0, 1.0, _time / STRAIGHTENS)))
	var k: float = clampf((_time - STRAIGHTENS) / LIFTS, 0.0, 1.0)
	var to: Transform3D = stretcher.bed()
	var across: float = smoothstep(0.18, 0.88, k)
	var place: Transform3D = _ground.interpolate_with(to, across)
	place.origin.y = lerpf(_ground.origin.y, to.origin.y, smoothstep(0.0, 0.35, k)) + 0.13 * sin(PI * smoothstep(0.0, 1.0, k))
	person.global_transform = place
	var middle: Vector3 = place.origin + _head * Stretcher.TALL
	var side: Vector3 = _ahead.cross(Vector3.UP)
	_hands[0].holds = k < 0.95
	_hands[0].under = true
	_hands[0].deep = 0.95
	# At the shoulders, or under the calves.
	var end: float = 0.55 if _head.dot(_ahead) < 0.0 else 0.62
	_hands[0].grips = [middle - _ahead * end - side * 0.15 + Vector3.DOWN * 0.07, middle - _ahead * end + side * 0.15 + Vector3.DOWN * 0.07]
	_hands[1].holds = k < 0.95
	_hands[1].under = true
	_hands[1].deep = 0.95
	var facing: Vector3 = -_beside
	var right: Vector3 = facing.cross(Vector3.UP)
	_hands[1].grips = [middle + _beside * 0.10 - right * 0.24 + Vector3.DOWN * 0.07, middle + _beside * 0.10 + right * 0.24 + Vector3.DOWN * 0.07]
	_stay(pushes, _end(middle), _ahead, delta)
	_stay(kneels, middle + _beside * 0.56, facing, delta)
	if k >= 1.0:
		aboard = true
		stretcher.strapped = 1.0
		_hands[0].let_go()
		_hands[1].let_go()
		_next(Stage.RETURNS)


## The other one walks along beside it.
func _accompany(delta: float) -> void:
	var one: Reaction = kneels.one
	one.sidles = false
	var here: Vector3 = kneels.person.global_position
	var across: Vector3 = stretcher.global_basis.x.normalized()
	var side: float = 1.0 if across.dot(here - stretcher.global_position) >= 0.0 else -1.0
	var to: Vector3 = stretcher.global_position + across * side * 0.85 + stretcher.global_basis.z * (0.2 if stage < Stage.LINES_UP else 1.0)
	if stage >= Stage.IN:
		to = _van(1.25 * side, 1.6)
	var way: Vector3 = to - here
	way.y = 0.0
	if way.length() < 0.35:
		var look: Vector3 = stretcher.global_position - here
		one.step(delta, Vector3.ZERO, null, atan2(-look.x, -look.z))
	else:
		one.step(delta, medics.towards(kneels, to, clampf(way.length() * 1.6, 0.4, 2.4), delta), null)
