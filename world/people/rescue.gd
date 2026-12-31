class_name Rescue
extends Node3D
## Two medics take somebody away who lies badly hurt: one kneels down and binds the wound, the other
## brings the stretcher out of the ambulance. Together they lift them on to it, push it to the doors at
## the back and in. Medics has the medics and the car; step() does all of it.

enum Stage { OPENS, OUT, BRINGS, PARKS, STOOPS, LIFTS, RETURNS, TAKES_AWAY, LINES_UP, IN, CLIMBS, CLOSES, DONE }

const REACH: float = 1.52 ## m from the middle of the stretcher to whoever pushes it
const BEHIND: float = 1.40 ## m from the back of the car to the middle of the stretcher as it comes out
const INSIDE: float = -1.33 ## m, the same once it is in
const RUNS: float = 2.6 ## m/s with an empty one
const ROLLS: float = 1.45 ## m/s with somebody on it
const BENDS: float = 0.45 ## rad they turn at once at most: it is long
const ASIDE: float = 1.05 ## m from the middle of who lies there to the middle of the stretcher
const FREE: float = 0.17 ## m at least between the bed and them, fingers and feet included
const GENTLE: float = 0.75 ## m/s with the bed beside them
const RUN_UPS: Array[float] = [2.4, 1.6, 0.9] ## m behind its place from which it comes straight
const SWAYS: float = 0.35 ## m further off on the way past them
const WAITS: float = 4.2 ## m from them that the stretcher waits until its side is known
const STRAIGHTENS: float = 0.9 ## s that they are laid straight before they are lifted
const LIFTS: float = 2.0 ## s
const SWINGS: float = 1.1 ## s for one door
const RIDES: float = AmbulanceCabin.FLOOR + 0.232 ## m, the bed in the car
const STEPS: Vector2 = Vector2(0.42, 0.34) ## m, the height of the step under the doors and how far it stands out
const KEEPS: float = 1.45 ## m that the way of the stretcher stays from whoever lies or stands there
const BUMPS: float = 0.75 ## m before it in which nobody may stand
const SITS_DOWN: float = 0.9 ## s
const SLIDES: float = 2.4 ## s in or out of the car
const PATIENT: float = 3.0 ## s it waits for them to step aside
const LATE: float = 40.0 ## s for each step, and then it is over somehow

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
var _steps: Array[Dictionary] = []
var _planned: bool = false
var _cared: bool = false ## all of it is done, and they may be moved
var _works: float = 0.0 # s at one step of the care
var _moves: float = 0.0 # s with the doors, or into the car
var _off: float = 0.0 # m from the back of the car to the middle of the stretcher while it slides
var _walked: float = 0.0 # m behind the car of whoever climbs in
var _turned: float = 0.0
var _run_up: float = RUN_UPS[0]
var _aside: float = ASIDE # m to the stretcher beside them: further off where an arm lies there
var _waited: float = 0.0 # s for somebody who stands in the way
var _bag: Node3D # beside them while somebody kneels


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
	_take_bag(false)
	var in_ambulance: bool = stage >= Stage.IN
	if patient != null and is_instance_valid(patient.person) and patient.person.taken and stage >= Stage.LIFTS:
		patient.person.taken = false
		patient.person.set_process(true)
		if in_ambulance:
			medics.gone(patient)
		elif patient.tumble != null and patient.person.is_inside_tree():
			# mood is already DOWN, so knock() would return early.
			patient.tumble.fall(Vector3.ZERO, Vector3.ZERO)
	if car != null and is_instance_valid(car):
		car.open_back(0.0, 0.0)
	_leave_seat()
	if stage >= Stage.CLIMBS and stage != Stage.DONE and aboard:
		medics.climbs_in(kneels)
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
			if _go_to(pushes, _van(0.0, 1.5), RUNS + 0.8, delta):
				_moves += delta
				if _swing_doors(_moves / SWINGS, true, delta):
					_moves = 0.0
					stretcher.visible = true
					_next(Stage.OUT)
		Stage.OUT:
			# Hands on the end of it, and backwards with it.
			if not _first:
				_slide(1.0)
				_first = _line_up(pushes, _van(AmbulanceCabin.BED, INSIDE + REACH), _van_ahead(), delta)
				_time = 0.0
			_slide(1.0 - (_time - 0.6) / SLIDES)
			_take_handle()
			_stay(pushes, _van(AmbulanceCabin.BED, _off + REACH), _van_ahead(), delta)
			if _time > SLIDES + 0.6 and _behind_it() < 0.06:
				_held = true
				_next(Stage.BRINGS)
		Stage.BRINGS:
			stretcher.high = move_toward(stretcher.high, Stretcher.HIGH, delta * 0.5)
			var known: bool = kneels.helps != null
			if known:
				_find_place()
				var spot: Vector3 = _spot()
				if not _first:
					_first = _push_to(spot - _beside * SWAYS - _ahead * _run_up, RUNS, 0.35, delta)
				elif _push_to(spot - _beside * SWAYS - _ahead * 0.35, GENTLE, 0.30, delta):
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
			var there: bool = _line_up(pushes, _end(_middle), _ahead, delta)
			if there and _cared:
				_take_up()
				if stage != Stage.DONE:
					_next(Stage.LIFTS)
		Stage.LIFTS:
			_lift(delta)
		Stage.RETURNS:
			_hands[1].let_go()
			if _line_up(pushes, _spot(), _ahead, delta):
				_take_handle()
				stretcher.high = move_toward(stretcher.high, Stretcher.HIGH, delta * 0.4)
				if stretcher.high >= Stretcher.HIGH and (_is_clear() or _time > 7.0):
					_held = true
					_next(Stage.TAKES_AWAY)
					medics.tell("Lying flat, strapped in and under a blanket: whoever has lost blood must not get cold." if stretcher.raised == 0.0 else "The head a little higher, strapped in, and a blanket against the cold.")
			_accompany(delta)
		Stage.TAKES_AWAY:
			if not _first:
				_first = _push_to(_van(AmbulanceCabin.BED, BEHIND + REACH + 1.7), ROLLS, 0.5, delta)
			elif _push_to(_van(AmbulanceCabin.BED, BEHIND + REACH + 0.4), ROLLS * 0.7, 0.3, delta):
				_next(Stage.LINES_UP)
			_accompany(delta)
		Stage.LINES_UP:
			if _line_up(pushes, _van(AmbulanceCabin.BED, BEHIND + REACH), _van_ahead(), delta):
				_held = false
				_next(Stage.IN)
			_accompany(delta)
		Stage.IN:
			var k: float = _time / SLIDES
			_slide(k)
			_stay(pushes, _van(AmbulanceCabin.BED, _off + REACH), _van_ahead(), delta)
			_accompany(delta)
			if k >= 1.0 and _behind_it() < 0.10:
				_hands[0].let_go()
				medics.tell("To %s: %s." % [medics.hospital.call(patient.person.global_position) if medics.hospital.is_valid() else "the hospital", Care.report(patient)])
				_moves = 0.0
				_first = false
				_next(Stage.CLIMBS)
		Stage.CLIMBS:
			# One goes with them, and looks after them on the way.
			_stay(pushes, _van(-0.62, 1.25), _van_ahead(), delta)
			if _climb(delta):
				_moves = 0.0
				_next(Stage.CLOSES)
		Stage.CLOSES:
			_moves += delta
			_watches_over()
			if _swing_doors(_moves / SWINGS, false, delta):
				_shut_in()
				stop()
				return
	if _held:
		_along()
	stretcher.settle()
	if _hands[0].holds and stage != Stage.LIFTS:
		_hands[0].grips = stretcher.grips()
	if aboard and stage != Stage.LIFTS:
		stretcher.leans = move_toward(stretcher.leans, stretcher.raised, delta * 0.6)
		patient.person.global_transform = stretcher.bed()
		_sit_up(stretcher.leans * Stretcher.RAISED)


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
	var at: Vector3 = _van(AmbulanceCabin.BED, lerpf(BEHIND, INSIDE, smoothstep(0.0, 1.0, k)))
	stretcher.global_transform = Transform3D(Basis.looking_at(_van_ahead()), at)
	_off = lerpf(BEHIND, INSIDE, smoothstep(0.0, 1.0, k))
	# No further ahead of the hands, nor nearer to them, than arms can give.
	var by: float = (pushes.person.global_position - car.vehicle.position).dot(car.vehicle.basis.z) - car.back() - REACH
	stretcher.global_position += car.vehicle.basis.z * (clampf(_off, by - 0.10, by + 0.05) - _off)
	stretcher.high = lerpf(Stretcher.HIGH, RIDES, smoothstep(0.0, 0.22, k))
	stretcher.fold = smoothstep(0.20, 0.42, k)


## m that whoever pushes is still from where they should be.
func _behind_it() -> float:
	return Errand.flat(pushes.person.global_position, _van(AmbulanceCabin.BED, _off + REACH))


## One door after the other, by hand; true once both are open, or shut. k: how far, one door for each 1.
func _swing_doors(k: float, opens: bool, delta: float) -> bool:
	var ks: Array[float] = [clampf(k - 0.35, 0.0, 1.0), clampf(k - 1.75, 0.0, 1.0)]
	if not opens:
		ks = [1.0 - ks[0], 1.0 - ks[1]]
	car.open_back(ks[0], ks[1])
	var side: float = -1.0 if k < 1.4 else 1.0
	var wide: float = smoothstep(0.0, 1.0, ks[int(side > 0.0)])
	_stay(pushes, _van(side * lerpf(0.20, 0.75, wide), lerpf(0.68, 1.22, wide)), _van_ahead(), delta)
	var at: Vector3 = car.door_edge(side)
	_hands[0].holds = k < 2.7
	_hands[0].under = false
	_hands[0].deep = 0.0
	var across: Vector3 = car.vehicle.basis.x * 0.05
	_hands[0].grips = [at - across, at + across + Vector3.DOWN * 0.16]
	return k > 3.0


## A place in the car, on its floor.
func _in_car(across: float, along: float) -> Vector3:
	return car.global_transform * Vector3(across, AmbulanceCabin.FLOOR, along)


## The ground, the step under the doors and the floor of the car, for the feet of whoever climbs in.
func _stairs(at: Vector3) -> float:
	var ground: float = _level(at)
	var here: Vector3 = car.global_transform.affine_inverse() * at
	if absf(here.x) > 0.75 or here.z > car.back() + STEPS.y:
		return ground
	return ground + (STEPS.x if here.z > car.back() - 0.04 else AmbulanceCabin.FLOOR)


## The same as a slope: the body does not jump.
func _ramp(at: Vector3) -> float:
	var here: Vector3 = car.global_transform.affine_inverse() * at
	return _level(at) + AmbulanceCabin.FLOOR * (1.0 - smoothstep(car.back() - 0.45, car.back() + 0.40, here.z))


## Beside the chest of who lies there, whichever way round that is.
func _seat_at() -> float:
	return AmbulanceCabin.SITS + stretcher.head * 0.34


## Up into the car beside the stretcher, bent under the roof, along the rail and down on the bench.
func _climb(delta: float) -> bool:
	var medic: Medics.Medic = kneels
	var person: Person = medic.person
	var lane: float = 0.30
	if _moves == 0.0:
		if not _beside_doors(delta) or not _line_up(medic, _van(lane, 0.62), _van_ahead(), delta):
			return false
		_walked = 0.62
		medic.one.height = _ramp
		person.motion.ground = _stairs
	_moves += delta
	var end: float = _seat_at() - car.back()
	_walked = move_toward(_walked, end, delta * 0.62)
	var inside: float = smoothstep(0.30, -0.35, _walked)
	var hands: Holding = _hands[1]
	if _walked > end:
		_stay(medic, _van(lane, _walked), _van_ahead(), delta)
		hands.holds = true
		hands.under = false
		hands.deep = 0.62 * inside
		var along: float = car.back() + _walked - 0.34
		hands.grips = [car.global_transform * Vector3(0.20, AmbulanceCabin.ROOF - 0.09, along), car.global_transform * (Vector3(0.66, 1.62, car.back() - 0.05) if _walked > -0.25 else Vector3(0.53, 1.92, along))]
		_moves = maxf(delta, 0.001)
		return false
	# Round, with the back to the wall, and down.
	hands.let_go()
	if not person.sitting:
		var seat: Vector3 = _in_car(AmbulanceCabin.BENCH.x, _seat_at())
		var facing: float = car.global_rotation.y + PI * 0.5
		_turned += delta / SITS_DOWN
		hands.holds = _turned < 0.5
		hands.deep = 0.62
		person.global_position = person.global_position.lerp(seat, clampf(_turned, 0.0, 1.0) * 0.25)
		person.rotation.y = lerp_angle(person.rotation.y, facing, clampf(_turned, 0.0, 1.0) * 0.25)
		if _turned >= 1.0:
			person.seat = AmbulanceCabin.BENCH.y
			person.sitting = true
			_put_bag_down()
			person.global_position = seat
			person.rotation.y = facing
			_moves = 0.0
			_turned = 0.0
			return true
	return false


## The rucksack stands on the bench beside them.
func _put_bag_down() -> void:
	_take_bag(true)
	var at: float = _seat_at() - stretcher.head * 0.55
	_bag.global_transform = car.global_transform * Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(0.60, AmbulanceCabin.FLOOR + 0.64, at))


## Behind whoever has pushed, to the free side of the doors: not through them nor the stretcher.
func _beside_doors(delta: float) -> bool:
	var here: Vector3 = car.global_transform.affine_inverse() * kneels.person.global_position
	var to: Vector3 = _van(0.45 if stage == Stage.CLIMBS else 0.72, 1.0)
	if _first or Errand.flat(to, kneels.person.global_position) < 0.4:
		_first = true
		return true
	if here.x < 0.25:
		var behind: float = maxf((car.global_transform.affine_inverse() * pushes.person.global_position).z - car.back() + 1.0, 2.0)
		to = _van(0.75, behind) if here.z - car.back() > behind - 0.25 else _van(minf(here.x, -1.25), behind + 0.1)
	kneels.one.sidles = false
	kneels.one.step(delta, medics.towards(kneels, to, 1.7, delta, 0.2), null)
	return false


## Both of them go with the car now, behind shut doors.
func _shut_in() -> void:
	stretcher.visible = false
	if patient != null and is_instance_valid(patient.person):
		patient.person.taken = false
		patient.person.set_process(true)
		medics.gone(patient)
	aboard = false
	_leave_seat()
	medics.climbs_in(kneels)


## On their own feet again, on the ground of the town.
func _leave_seat() -> void:
	kneels.person.sitting = false
	kneels.one.height = pushes.one.height
	kneels.person.motion.ground = pushes.person.motion.ground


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
	var others: PackedVector3Array = _others()
	if _is_blocked(others) and _waited < PATIENT:
		_waited += delta
		one.step(delta, Vector3.ZERO, null)
		return false
	_waited = maxf(_waited - delta * 0.5, 0.0)
	to = _round(here, to, others)
	if not aboard and Errand.flat(stretcher.global_position, _middle if _middle != Vector3.ZERO else patient.person.global_position) < 2.6:
		pace = minf(pace, GENTLE)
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


## The people about that the stretcher must not touch.
func _others() -> PackedVector3Array:
	var there := PackedVector3Array()
	for one: Reaction in medics._everybody():
		if one != patient and one != pushes.one and one != kneels.one and Errand.flat(one.person.global_position, pushes.person.global_position) < 9.0:
			there.append(one.person.global_position)
	if is_instance_valid(medics.player) and medics.player.visible and Errand.flat(medics.player.global_position, pushes.person.global_position) < 9.0:
		there.append(medics.player.global_position)
	return there


## The way there, or first to a place on the bow round whoever is in between. Who lies there and who
## kneels beside them count as one.
func _round(here: Vector3, to: Vector3, others: PackedVector3Array) -> Vector3:
	var best: Vector3 = to
	var first: float = INF
	if not aboard:
		var middle: Vector3 = _middle if _middle != Vector3.ZERO else patient.person.global_position
		best = _bow(middle, KEEPS + 0.55, here, to)
		if best != to:
			first = Errand.flat(middle, here) - 0.5
	for at: Vector3 in others:
		var far: float = Errand.flat(at, here)
		var by: Vector3 = _bow(at, KEEPS, here, to)
		if by != to and far < first:
			first = far
			best = by
	return best


## The next point on the shorter way round a circle, or `to` if the circle is not in between.
static func _bow(at: Vector3, wide: float, here: Vector3, to: Vector3) -> Vector3:
	wide = minf(wide, Errand.flat(at, to) - 0.05)
	if Errand.flat(Geometry3D.get_closest_point_to_segment(at, Vector3(here.x, at.y, here.z), Vector3(to.x, at.y, to.z)), at) >= wide:
		return to
	var from := Vector3(here.x - at.x, 0.0, here.z - at.z)
	var goal := Vector3(to.x - at.x, 0.0, to.z - at.z)
	var turn: float = from.signed_angle_to(goal, Vector3.UP)
	return at + from.normalized().rotated(Vector3.UP, clampf(turn, -0.75, 0.75)) * (wide + 0.35)


## Whether somebody stands right before the stretcher, or before whoever pushes it.
func _is_blocked(others: PackedVector3Array) -> bool:
	if not _held:
		return false
	var mine: Transform3D = stretcher.global_transform.affine_inverse()
	for at: Vector3 in others:
		var here: Vector3 = mine * at
		if absf(here.x) < Stretcher.WIDE * 0.5 + 0.22 and here.z < 0.0 and here.z > -Stretcher.LONG * 0.5 - BUMPS:
			return true
	return false


func _go_to(medic: Medics.Medic, to: Vector3, pace: float, delta: float) -> bool:
	if _first or Errand.flat(to, medic.person.global_position) < 0.5:
		_first = true
		return true
	medic.one.sidles = false
	medic.one.step(delta, medics._apart(medic, medics.towards(medic, to, pace, delta)), null)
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
	medic.one.step(delta, (way * 3.2).limit_length(1.5), null, atan2(-ahead.x, -ahead.z))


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
			kneels.helps.dresses = _dress
		else:
			one.step(delta, medics._apart(kneels, medics.towards(kneels, to, Medics.HURRIES, delta)), null)
			return
	kneels.helps.keeps = true
	if kneels.helps.stage == Helping.Stage.TAKES:
		_care(delta)
	one.step(delta, kneels.helps.wish(), null, kneels.helps.face())


## What bleeds first, then one thing after the other.
func _care(delta: float) -> void:
	if not _planned:
		_planned = true
		_take_bag(true)
		_steps = Care.plan(patient)
		FaceLife.of(kneels.person).say("Unanisikia? Tulia, tuko hapa.")
		if patient.wounded != null and patient.wounded.bleeds():
			medics.tell(Care.dressing(patient.wounded.wound.limb)["words"])
	if patient.wounded != null and patient.wounded.bleeds() or kneels.helps._hold < 1.0 or _cared:
		return
	if _steps.is_empty():
		_cared = true
		kneels.helps.at_head = false
		kneels.helps.works_at = Vector3.INF
		return
	var step_: Dictionary = _steps[0]
	kneels.helps.works_at = _joint(step_["bone"])
	if step_["do"] == &"splint":
		kneels.helps.works_at = _joint(step_["bone"]).lerp(_joint(Care.PARTS[step_["bone"]][1]), 0.3)
	kneels.helps.at_head = step_["bone"] in ["Head", "Neck"]
	kneels.helps.spread = 0.075
	kneels.helps.above = 0.05 if kneels.helps.at_head else 0.03
	if kneels.helps._goes_round():
		return # there first
	if _works == 0.0:
		medics.tell(step_["words"])
	_works += delta
	if _works > float(step_["secs"]):
		Care.put_on(patient, step_["do"])
		_steps.pop_front()
		_works = 0.0


func _dress() -> void:
	Care.put_on(patient, Care.dressing(patient.wounded.wound.limb)["do"])


## The rucksack stands open beside them, or is on the back again.
func _take_bag(off: bool) -> void:
	var back: Node3D = kneels.person._skeleton.get_node_or_null(^"Bag")
	if back != null:
		back.visible = not off
	if off and _bag == null:
		_bag = MedicKit.bag()
		add_child(_bag)
		var way: Vector3 = kneels.person.global_basis.x.normalized()
		var at: Vector3 = kneels.person.global_position + way * 0.62
		at.y = _level(at) + 0.19
		_bag.global_transform = Transform3D(Basis(Vector3.UP, kneels.person.rotation.y + 0.5), at)
	elif not off and _bag != null:
		_bag.queue_free()
		_bag = null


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
	_aside = ASIDE
	for bone: String in ["LeftHand", "RightHand", "LeftLowerArm", "RightLowerArm", "Head", "LeftFoot", "RightFoot"]:
		var off: Vector3 = _joint(bone) - _middle
		if absf(off.dot(_head)) < Stretcher.LONG * 0.5 + 0.2:
			_aside = maxf(_aside, -off.dot(_beside) + Stretcher.WIDE * 0.5 + (FREE + 0.18 if bone.ends_with("Hand") else FREE))
	# From the head or from the feet, wherever there is room beside the car to come straight.
	var best: float = INF
	for way: float in [1.0, -1.0]:
		var ahead: Vector3 = _head * way
		var spot: Vector3 = _middle - _beside * _aside - ahead * REACH
		for run: float in RUN_UPS:
			var start: Vector3 = spot - _beside * SWAYS - ahead * run
			var far: float = Errand.flat(start, pushes.person.global_position) + (RUN_UPS[0] - run) * 2.0
			for at: Vector3 in [start, spot, spot + ahead * (REACH + Stretcher.LONG * 0.5)]:
				far += 50.0 if car.is_inside(at, 0.55 if at != start else 1.05) else 0.0
			if far < best:
				best = far
				_ahead = ahead
				_run_up = run


func _spot() -> Vector3:
	return _middle - _beside * _aside - _ahead * REACH


## Where the one who pushes stands to lift: at the end of them that is nearer.
func _end(middle: Vector3) -> Vector3:
	return middle - _ahead * 1.22


## From how they lie there to flat on the back.
func _take_up() -> void:
	_drop_helps()
	var person: Person = patient.person
	var skeleton: Skeleton3D = person._skeleton
	if patient.tumble == null:
		stop()
		return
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
	stretcher.raised = float(Care.raised(patient))
	_take_bag(false)
	stretcher.head = -1.0 if _head.dot(_ahead) > 0.0 else 1.0


## The upper body goes up with the bed under it.
func _sit_up(by: float) -> void:
	if by <= 0.0:
		return
	var skeleton: Skeleton3D = patient.person._skeleton
	var bone: int = patient.person._bones["Spine"][0]
	var above: Basis = skeleton.get_bone_global_pose(skeleton.get_bone_parent(bone)).basis.orthonormalized()
	skeleton.set_bone_pose_rotation(bone, (above.inverse() * Basis(Vector3.RIGHT, -by) * above).get_rotation_quaternion() * _straight[bone].basis.get_rotation_quaternion())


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


## The other one comes along behind whoever pushes, where the long bed never swings.
func _accompany(delta: float) -> void:
	if stage >= Stage.LINES_UP:
		_beside_doors(delta)
		return
	var one: Reaction = kneels.one
	one.sidles = false
	var here: Vector3 = kneels.person.global_position
	var mine: Vector3 = stretcher.global_transform.affine_inverse() * here
	var side: float = 1.0 if mine.x >= 0.0 else -1.0
	var to: Vector3 = stretcher.global_transform * Vector3(side * 0.72, 0.0, REACH + 0.75)
	if mine.z < REACH + 0.2:
		to = stretcher.global_transform * Vector3(side * 1.05, 0.0, REACH + 0.6)
	to.y = here.y
	var way: Vector3 = to - here
	way.y = 0.0
	if way.length() < 0.30:
		var look: Vector3 = stretcher.global_position - here
		one.step(delta, Vector3.ZERO, null, atan2(-look.x, -look.z))
	else:
		one.step(delta, medics.towards(kneels, to, clampf(way.length() * 1.8, 0.4, 2.6), delta), null)


## Out of the reach of the bed when it turns.
func _is_clear() -> bool:
	return (stretcher.global_transform.affine_inverse() * kneels.person.global_position).z > REACH + 0.1


## On the bench: a hand on the wrist for the pulse, the other on the chest that has to rise and fall.
func _watches_over() -> void:
	var hands: Holding = _hands[1]
	hands.holds = true
	hands.under = false
	hands.deep = 0.0
	var near: String = "Left" if _joint("LeftHand").distance_to(kneels.person.global_position) < _joint("RightHand").distance_to(kneels.person.global_position) else "Right"
	var wrist: Vector3 = _joint(near + "LowerArm").lerp(_joint(near + "Hand"), 0.8) + Vector3.UP * 0.035
	var chest: Vector3 = _joint("UpperChest") + Vector3.UP * 0.125
	var me: Transform3D = kneels.person.global_transform.affine_inverse()
	var left: bool = (me * wrist).x < (me * chest).x
	hands.grips[0] = wrist if left else chest
	hands.grips[1] = chest if left else wrist
	kneels.person.motion.life.glance = Vector2.ZERO
