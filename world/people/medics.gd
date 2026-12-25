class_name Medics
extends Node3D
## Who comes when somebody in the town is badly hurt: an ambulance by the streets, and two who get out of
## it, bind wounds, take away on a stretcher whoever lies there, and drive off again. It comes from the nearest hospital, public or
## private. They help everybody, the player too.

signal called ## somebody has phoned for them
signal arrived ## they are here
signal tells(words: String) ## what they are doing, for whoever is near

const LOOKS: Array[String] = ["woman3_c", "man4_c"]
const CALLS: Vector2 = Vector2(3.0, 6.0) ## s until somebody has phoned
const LIES: float = 5.0 ## s on the ground after which it is no mere stumble
const PHONES: float = 32.0 ## m from the one who is hurt to somebody who can phone
const NEAR: float = 70.0 ## m from the player within which people are looked after
const ROUND: float = 60.0 ## m from the car that they go
const AFTER: float = 30.0 ## s from one ambulance to the next
const LOOKS_AGAIN: float = 0.5 ## s
const HURRIES: float = 3.7 ## m/s
const WALKS: float = 1.5
const LOOKS_ON: float = 2.3 ## m from the patient that the other one stands
const APART: float = 1.2 ## m
const BEGINS: float = 2.6 ## m from which the work is begun
const TREATS: float = 2.4 ## m within which the player can ask them
const DOORS: float = 0.8 ## s from one who gets out to the next
const GIVES_UP: float = 25.0 ## s on the way to somebody they cannot reach
const HEARD: float = 20.0 ## m from which the player hears what they say
const SAFE: float = 45.0 ## s that they wait for a fight to end
const LATE: float = 40.0 ## s for the way back to the car
const WEAK: float = 0.05 ## lost blood that is worth a look
const HOLDS_ON: float = Wounded.DEADLY - 0.06 ## lost at most while they are on their way: somebody is with them
const STEADY: float = 60.0 ## health that somebody has at least after they were here


class Medic extends RefCounted:
	var person: Person
	var one: Reaction
	var errand: Errand
	var out: bool = false
	var patient: Reaction
	var helps: Helping
	var binds: Binding
	var time: float = 0.0


var player: Walker
var town: TownLife
var passers: Passers
var streets: Callable ## () -> Traffic or null
var from: Callable ## (Vector3) -> StringName: whose ambulance comes there, see EmergencyCar.SERVICES
var unsafe: Callable ## (Vector3) -> bool: there is still fighting, and they wait in the car
var hospital: Callable ## (Vector3) -> String: where they take somebody
var car: EmergencyCar
var crew: Array[Medic] = []
var ways := TownWays.new()
var rescue: Rescue ## while somebody is put on the stretcher and taken away

var _at := Vector3.INF # where they were called to
var _calls: float = -1.0
var _next: float = 0.0
var _rests: float = 0.0
var _aboard: int = 0
var _steps_out: float = 0.0
var _goes_home: float = 0.0
var _waits: float = 0.0 # s in the car because it is not safe
var _full: bool = false # somebody is in the car already
var _lain: Dictionary = {} # Reaction -> s on the ground
var _done: Dictionary = {} # Reaction -> whom they could not help or have helped, until the car has gone
var _random := RandomNumberGenerator.new()


func _init() -> void:
	_random.seed = 97


## Everybody who may need them. Whoever is dead does not.
func _everybody() -> Array[Reaction]:
	var all: Array[Reaction] = []
	if town != null:
		for n: int in town.people.size():
			if town._at[n] >= 0:
				all.append(town.reactions[n])
	if passers != null:
		for look: int in passers._pool.size():
			if passers._used[look] >= 0:
				all.append(passers._reactions[look])
	return all


## Whether somebody needs a medic, and does not only have to get up again.
func needs(one: Reaction) -> bool:
	if one.dead or not is_instance_valid(one.person) or not one.person.visible or _done.has(one):
		return false
	if one.wounded != null and (one.wounded.bleeds() or one.wounded.wound.lost > WEAK):
		return true
	if one.broken != "":
		return true
	return one.mood == Reaction.Mood.DOWN and float(_lain.get(one, 0.0)) > LIES


func _player_needs() -> bool:
	if not is_instance_valid(player) or not player.visible or player.swimming:
		return false
	var cut: Wounded = Wounded.of(player.person) if player.person != null else null
	return cut != null and cut.bleeds()


## Whether somebody else is near enough to phone, or to have the phone in the pocket.
func _somebody_near(at: Vector3, but: Reaction) -> bool:
	for one: Reaction in _everybody():
		if one != but and not one.dead and one.mood != Reaction.Mood.DOWN and one.person.global_position.distance_to(at) < PHONES:
			return true
	return but != null and is_instance_valid(player) and player.global_position.distance_to(at) < PHONES


## The one of them who can look after the player now, or null.
func free_near(at: Vector3) -> Medic:
	for medic: Medic in crew:
		if medic.out and medic.helps == null and medic.binds == null and medic.one.is_calm() and medic.person.global_position.distance_to(at) < TREATS:
			return medic
	return null


## Looks after the player, who has asked for it.
func treat(medic: Medic) -> void:
	medic.patient = null
	medic.binds = Binding.begin(medic.one, Wounded.of(player.person))


## Says that, if the player is near enough.
func tell(words: String) -> void:
	var at: Vector3 = car.vehicle.position if car != null and is_instance_valid(car) else _at
	if is_instance_valid(player) and minf(player.global_position.distance_to(at), player.global_position.distance_to(_at)) < HEARD:
		tells.emit(words)


## Nobody is needed any more, or the place is left.
func stand_down() -> void:
	_calls = -1.0
	_at = Vector3.INF
	_end_rescue()
	for medic: Medic in crew:
		_dismiss(medic)
	_send_off()


func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	if not is_instance_valid(player) or not player.is_inside_tree():
		return
	_rests -= delta
	_next -= delta
	if _next <= 0.0:
		_look_round(LOOKS_AGAIN - _next)
		_next = LOOKS_AGAIN
	if _calls >= 0.0:
		_calls -= delta
		if _calls < 0.0:
			_send_for()
	if car == null:
		return
	if not is_instance_valid(car):
		car = null
		_aboard = 0
	if _at != Vector3.INF:
		if town != null:
			ways.dry = town.dry
			ways.height = town.height_of
		ways.keep(_at, 25.0, get_world_3d().direct_space_state)
	_get_out(delta)
	var out: int = 0
	_begin_rescue()
	if rescue != null:
		_goes_home = 0.0
		for medic: Medic in crew:
			medic.one.fright = 0.0
		rescue.step(delta)
		if rescue.is_over():
			_end_rescue()
		return
	for medic: Medic in crew:
		if medic.out:
			_go(medic, delta)
			out += int(medic.out)
	if car == null or not car.there or _aboard > 0:
		return
	if out == 0:
		_send_off()
	elif not _is_wanted():
		_goes_home += delta
		if _goes_home > LATE:
			stand_down()
	else:
		_goes_home = 0.0


## Who lies there, for how long, and whether somebody has to phone.
func _look_round(passed: float) -> void:
	var worst: Reaction = null
	var least: float = NEAR
	for one: Reaction in _everybody():
		if one.mood == Reaction.Mood.DOWN and not one.dead:
			_lain[one] = float(_lain.get(one, 0.0)) + passed
		else:
			_lain.erase(one)
		if (car != null or _calls >= 0.0 or _rests > 0.0) and one.wounded != null and not one.dead and one.person.global_position.distance_to(_at) < ROUND:
			one.wounded.wound.lost = minf(one.wounded.wound.lost, HOLDS_ON)
		var far: float = one.person.global_position.distance_to(player.global_position)
		if far < least and needs(one):
			least = far
			worst = one
	if car != null or _calls >= 0.0 or _rests > 0.0:
		return
	var at: Vector3 = player.global_position if _player_needs() else (worst.person.global_position if worst != null else Vector3.INF)
	if at != Vector3.INF and _somebody_near(at, null if _player_needs() else worst):
		_at = at
		_calls = _random.randf_range(CALLS.x, CALLS.y)


func _send_for() -> void:
	_rests = AFTER
	var traffic: Traffic = streets.call() if streets.is_valid() else null
	if traffic == null:
		return
	car = EmergencyCar.send(traffic, _at, from.call(_at) if from.is_valid() else &"ambulance", _random.randi())
	if car == null:
		return
	_done.clear()
	_full = false
	_waits = 0.0
	_goes_home = 0.0
	car.arrived.connect(func(_doors: Array[Vector3]) -> void:
		_aboard = LOOKS.size()
		_steps_out = DOORS
		arrived.emit())
	car.failed.connect(stand_down)
	called.emit()


func _get_out(delta: float) -> void:
	_steps_out -= delta
	if _aboard <= 0 or _steps_out > 0.0:
		return
	if _aboard == LOOKS.size() and unsafe.is_valid() and unsafe.call(_at):
		# Nobody is helped by a medic who gets hurt as well.
		if _waits == 0.0:
			tell("The medics wait in the ambulance until it is safe.")
		_waits += maxf(delta, 0.001)
		if _waits > SAFE:
			stand_down()
		return
	_steps_out = DOORS
	_aboard -= 1
	while crew.size() < LOOKS.size():
		_hire()
	var medic: Medic = crew[_aboard]
	var at: Vector3 = car.doors()[_aboard]
	medic.out = true
	medic.patient = null
	medic.time = 0.0
	medic.errand.restart()
	medic.person.visible = true
	medic.person.set_process(true)
	medic.person.global_position = at
	var way: Vector3 = _at - at
	medic.person.rotation.y = atan2(-way.x, -way.z)
	medic.person.motion.placed()
	medic.one.placed()
	medic.one.vitals.restore()


## Whether anybody is still to be looked after round the car.
func _is_wanted() -> bool:
	if crew.any(func(medic: Medic) -> bool: return medic.helps != null or medic.binds != null or medic.patient != null):
		return true
	return _player_needs() and _in_reach(player.global_position)


func _in_reach(at: Vector3) -> bool:
	return car != null and Errand.flat(at, car.vehicle.position) < ROUND


func _choose(medic: Medic) -> Reaction:
	if _full:
		return null # to the hospital first
	var best: Reaction = null
	var least: float = ROUND
	for one: Reaction in _everybody():
		# Somebody from the street is with them already, or the other medic.
		if not needs(one) or not _in_reach(one.person.global_position) or one.mood == Reaction.Mood.DOWN and one.tumble != null and one.tumble.waits:
			continue
		if crew.any(func(other: Medic) -> bool: return other != medic and other.patient == one):
			continue
		var far: float = Errand.flat(one.person.global_position, medic.person.global_position)
		if far < least:
			least = far
			best = one
	return best


func _go(medic: Medic, delta: float) -> void:
	var one: Reaction = medic.one
	one.fright = 0.0
	if medic.helps != null:
		if not medic.helps.over:
			one.step(delta, medic.helps.wish(), null, medic.helps.face())
			return
		medic.helps.queue_free()
		medic.helps = null
		_finish(medic)
	if medic.binds != null:
		if not medic.binds.over:
			_hold_still(medic.patient)
			one.step(delta, medic.binds.wish(), null, medic.binds.face())
			return
		if medic.patient == null and is_instance_valid(player):
			_treated(Wounded.of(player.person), null)
		medic.binds.queue_free()
		medic.binds = null
		_finish(medic)
	if medic.patient != null and not needs(medic.patient):
		_leave(medic)
	if medic.patient == null:
		medic.patient = _choose(medic)
		medic.time = 0.0
		if medic.patient != null and town != null:
			town.attended.append(medic.patient)
	var here: Vector3 = medic.person.global_position
	if medic.patient != null:
		medic.time += delta
		var to: Vector3 = medic.patient.person.global_position
		one.minds(to + Vector3.UP * 0.5, 0.4)
		if Errand.flat(to, here) < BEGINS:
			_hold_still(medic.patient)
			if medic.patient.mood == Reaction.Mood.DOWN:
				medic.helps = Helping.begin(one, medic.patient, one.way_to(to))
			elif medic.patient.wounded != null and medic.patient.mood != Reaction.Mood.FLEES:
				medic.binds = Binding.begin(one, medic.patient.wounded)
		if medic.time > GIVES_UP:
			_done[medic.patient] = true
			_leave(medic)
			return
		one.step(delta, towards(medic, to, HURRIES, delta), null)
		return
	if _player_needs() and _in_reach(player.global_position):
		# They come to the player, who has only to stand still and ask.
		var to: Vector3 = player.global_position
		var way: Vector3 = to - here
		one.minds(to + Vector3.UP * 0.4, 0.4)
		if way.length() < 1.3:
			one.step(delta, Vector3.ZERO, null, atan2(-way.x, -way.z))
		else:
			one.step(delta, towards(medic, to + _side(medic), HURRIES if way.length() > 5.0 else WALKS, delta), null)
		return
	var busy: Medic = null
	for other: Medic in crew:
		if other != medic and other.out and (other.helps != null or other.binds != null or other.patient != null):
			busy = other
	if busy != null:
		# A little behind the other one, looking on.
		var there: Vector3 = busy.patient.person.global_position if busy.patient != null else player.global_position
		var way: Vector3 = there - here
		if Errand.flat(there, here) < LOOKS_ON:
			one.step(delta, _apart(medic, Vector3.ZERO), null, atan2(-way.x, -way.z))
		else:
			one.step(delta, _apart(medic, towards(medic, there, minf(HURRIES, 0.6 + way.length() - LOOKS_ON), delta)), null)
		return
	var door: Vector3 = car.doors()[crew.find(medic)]
	if Errand.flat(door, here) < 1.2:
		_dismiss(medic)
		return
	one.step(delta, _apart(medic, towards(medic, door, WALKS, delta)), null)


## Once both are out, whoever lies there and cannot get up is taken away.
func _begin_rescue() -> void:
	if rescue != null or _full or car == null or not car.there or _aboard > 0 or crew.size() < 2 or crew.any(func(medic: Medic) -> bool: return not medic.out or medic.binds != null):
		return
	var who: Reaction = null
	for medic: Medic in crew:
		if medic.patient != null and medic.patient.mood == Reaction.Mood.DOWN:
			who = medic.patient
	if who == null:
		return
	var near: int = 0 if Errand.flat(crew[0].person.global_position, who.person.global_position) < Errand.flat(crew[1].person.global_position, who.person.global_position) else 1
	if crew[1 - near].helps != null:
		near = 1 - near
	if crew[1 - near].helps != null:
		return
	for medic: Medic in crew:
		medic.patient = who
	rescue = Rescue.new()
	add_child(rescue)
	rescue.begin(self, who, crew[near], crew[1 - near])


func _end_rescue() -> void:
	if rescue == null:
		return
	var it: Rescue = rescue
	rescue = null
	it.stop()
	it.queue_free()
	for medic: Medic in crew:
		_leave(medic)
		medic.errand.restart()


## They are in the ambulance, and nobody of the street any more.
func gone(one: Reaction) -> void:
	_full = true
	_done[one] = true
	one.placed()
	_lain.erase(one)
	if town != null and one in town.reactions:
		var n: int = town.reactions.find(one)
		town._taken.erase(town._at[n])
		town._at[n] = -1
		one.person.visible = false
		one.person.process_mode = Node.PROCESS_MODE_DISABLED
	elif passers != null and one in passers._reactions:
		var walker: int = passers._used[passers._reactions.find(one)]
		if walker >= 0:
			passers._forget(walker)


## m/s towards a place, along the ways of the town and round the car, not through it.
func towards(medic: Medic, to: Vector3, pace: float, delta: float, clear: float = EmergencyCar.CLEAR) -> Vector3:
	return round_car(car, medic.person.global_position, to, pace, medic.errand.towards(to, pace, delta), clear)


static func round_car(by: EmergencyCar, here: Vector3, to: Vector3, pace: float, wish: Vector3, clear: float = EmergencyCar.CLEAR) -> Vector3:
	if by == null or not is_instance_valid(by) or not by.there or by.vehicle.position.distance_to(here) > 14.0:
		return wish
	var via: Vector3 = to
	if by.vehicle.position.distance_to(to) < 14.0:
		via = by.past(here, to, clear)
	if via == to and wish.length() > 0.05:
		var ahead: Vector3 = here + wish.normalized() * minf(Errand.flat(here, to), 2.5)
		via = by.past(here, ahead, clear)
		if via == ahead:
			return wish
	if via == to:
		return wish
	var way: Vector3 = via - here
	way.y = 0.0
	return way.normalized() * pace


## Not through each other.
func _apart(medic: Medic, wish: Vector3) -> Vector3:
	for other: Medic in crew:
		var off: Vector3 = medic.person.global_position - other.person.global_position
		off.y = 0.0
		if other != medic and other.out and off.length() < APART:
			var way: Vector3 = off.normalized() if off.length() > 0.05 else Vector3.RIGHT
			wish += way * (0.4 + (APART - off.length()) * 1.8)
	return wish


func _side(medic: Medic) -> Vector3:
	return Vector3(0.8 if crew.find(medic) == 0 else -0.8, 0.0, 0.3)


## Whoever is on their way through the town waits while somebody sees to them.
func _hold_still(one: Reaction) -> void:
	if one == null:
		return
	if town != null and one in town.reactions:
		town._rests[town.reactions.find(one)] = 1.5
	elif passers != null and one in passers._reactions:
		var walker: int = passers._used[passers._reactions.find(one)]
		if walker >= 0:
			passers.walkers[walker].rests = 1.5


## The work on one is done, or could not be.
func _finish(medic: Medic) -> void:
	if medic.patient != null:
		if medic.patient.mood != Reaction.Mood.DOWN and (medic.patient.wounded == null or not medic.patient.wounded.bleeds()):
			_treated(medic.patient.wounded, medic.patient.vitals)
			_done[medic.patient] = true
		elif medic.time > GIVES_UP:
			_done[medic.patient] = true
	_leave(medic)


func _treated(cut: Wounded, vitals: Vitals) -> void:
	if cut != null and cut.wound.bound:
		cut.wound.lost = 0.0
	if vitals != null:
		vitals.health = maxf(vitals.health, STEADY)


func _leave(medic: Medic) -> void:
	if town != null and medic.patient != null:
		town.attended.erase(medic.patient)
	medic.patient = null
	medic.time = 0.0


## In the back of the ambulance, with whoever is hurt.
func climbs_in(medic: Medic) -> void:
	_dismiss(medic)


func _dismiss(medic: Medic) -> void:
	if medic.helps != null:
		medic.helps.give_up()
		medic.helps.queue_free()
		medic.helps = null
	if medic.binds != null:
		medic.binds.give_up()
		medic.binds.queue_free()
		medic.binds = null
	_leave(medic)
	medic.out = false
	medic.person.visible = false
	medic.person.set_process(false)


func _send_off() -> void:
	_aboard = 0
	_rests = AFTER
	if car != null and is_instance_valid(car):
		car.leave()
	car = null


func _hire() -> void:
	var medic := Medic.new()
	var who: String = LOOKS[crew.size()]
	medic.person = Person.new()
	add_child(medic.person)
	medic.person.setup_as(who)
	medic.person.motion.starts(crew.size() * 1.3)
	Uniforms.put_on(medic.person, who, "medic")
	_give_bag(medic.person)
	medic.one = Reaction.new(medic.person, 90 + crew.size())
	medic.one.steady = 1.4
	if town != null:
		medic.one.height = town.height_of
		medic.one.free = town.dry
	medic.errand = Errand.new(medic.one, ways)
	crew.append(medic)


## What they bring is on the back, so that both hands are free.
func _give_bag(person: Person) -> void:
	var back := BoneAttachment3D.new()
	back.name = "Bag"
	back.bone_name = "UpperChest"
	person._skeleton.add_child(back)
	var rest: Transform3D = person._bones["UpperChest"][2]
	var bag: Node3D = bag_()
	bag.transform = rest.affine_inverse() * Transform3D(Basis.IDENTITY, rest.origin + Vector3(0.0, -0.05, 0.185))
	back.add_child(bag)


## A rucksack with the things they need; its back is where -Z is.
static func bag_() -> Node3D:
	var bag := Node3D.new()
	for part: Array in [[Vector3(0.29, 0.38, 0.13), Vector3.ZERO, Color(0.62, 0.09, 0.05), 0.75],
			[Vector3(0.21, 0.17, 0.05), Vector3(0.0, -0.06, 0.085), Color(0.55, 0.075, 0.04), 0.75],
			[Vector3(0.296, 0.028, 0.136), Vector3(0.0, 0.105, 0.0), Color(0.82, 0.84, 0.82), 0.3]]:
		var mesh := BoxMesh.new()
		mesh.size = part[0]
		var look := StandardMaterial3D.new()
		look.albedo_color = part[2]
		look.roughness = part[3]
		mesh.material = look
		var box := MeshInstance3D.new()
		box.mesh = mesh
		box.position = part[1]
		bag.add_child(box)
	return bag
