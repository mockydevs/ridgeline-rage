class_name Pursuit
extends Node3D
## The police behind somebody who flees on wheels or by boat: cars that look for a way anew every few
## seconds, and stop and let their people out when the hunted one stands; and boats on the lake with one
## at the tiller and one who kneels in the bow. Only the armed ones shoot, and only after a stolen gun.

const CARS: PackedInt32Array = [0, 0, 1, 1, 2, 3] ## for each level
const BOATS: PackedInt32Array = [0, 0, 1, 1, 1, 2]
const EVERY: Vector2 = Vector2(4.0, 8.0) ## s from one car or boat to the next
const AHEAD: float = 3.5 ## s of the way of whoever flees that they think ahead
const NEAR: float = 210.0 ## m at most from which a car comes, if there is one
const ANEW: float = 2.0 ## s after which a car looks where the hunted one is now
const SEES: float = 75.0 ## m, on the road or the open water
const SHOOTS: float = 42.0 ## m
const LOST: float = 380.0 ## m behind at which one gives up
const CREW: int = 2 ## who get out of a car
const SLOW: float = 1.5 ## m/s: the hunted one stands
const SURE: Vector3 = Vector3(0.42, 0.006, 0.010) ## chance to hit, less for each m and each m/s
const HURTS: float = 6.0
const COMES: Vector2 = Vector2(75.0, 125.0) ## m away a boat comes into being
const DEEP: float = 0.9 ## m of water that a boat wants
const BESIDE: float = 7.0 ## m from the other boat at which they slow down
const TAKES: float = 11.0 ## m at which somebody who stops can be arrested from the boat
const HOLDS: float = 3.0 ## s

var police: Police
var new_boat: Callable ## () -> Boat, with its model as first child
var end_boat: Callable ## (Boat)
var depth: Callable ## (Vector3) -> float, m of water
var cars: Array[EmergencyCar] = []
var boats: Array[Crewed] = []
var sees: bool = false ## one of them has the hunted one in sight

var _next: float = 0.0
var _anew: Dictionary = {} # car -> s
var _bursts: Dictionary = {} # car -> [s until the next shot, shots left]
var _beside: float = 0.0
var _random := RandomNumberGenerator.new()


## A boat of the police with its two people.
class Crewed extends RefCounted:
	var boat: Boat
	var pilot: Person
	var shooter: SpecialUnit
	var stuck: float = 0.0


func _init() -> void:
	_random.seed = 57


func step(delta: float, level: int) -> void:
	sees = false
	_tidy(level)
	if level == 0 or police.ride == null:
		_next = _random.randf_range(EVERY.x, EVERY.y) # until the first has heard of it
	if level == 0:
		_beside = 0.0
		return
	var on_water: bool = police.ride is Boat
	_next -= delta
	if police.ride != null and _next <= 0.0 and police.last_seen != Vector3.INF:
		_next = _random.randf_range(EVERY.x, EVERY.y)
		if on_water and boats.size() < BOATS[level]:
			_launch()
		elif not on_water and cars.size() < CARS[level]:
			_send_car()
	for car: EmergencyCar in cars.duplicate():
		if car in cars and is_instance_valid(car):
			_drive(car, delta)
	var near: bool = false
	for crew: Crewed in boats.duplicate():
		# A shot may trigger stand_down() and end() mid-loop.
		if crew not in boats or not is_instance_valid(crew.boat) or crew.boat.is_queued_for_deletion():
			continue
		_steer(crew, delta)
		if crew in boats and is_instance_valid(crew.boat) and not crew.boat.is_queued_for_deletion():
			near = near or Errand.flat(crew.boat.global_position, police.at()) < TAKES
	_beside = _beside + delta if near and not police.hunted and police.ride != null and police.pace() < SLOW else 0.0
	if _beside > HOLDS:
		_beside = 0.0
		police.caught.emit()


## A car that was on its way to somebody on foot goes after them now.
func adopt(car: EmergencyCar) -> void:
	cars.append(car)
	car.arrived.connect(_get_out.bind(car))
	car.failed.connect(_give_up.bind(car))


func end() -> void:
	for car: EmergencyCar in cars:
		if is_instance_valid(car):
			car.leave()
	cars.clear()
	for crew: Crewed in boats:
		_end_boat(crew)
	boats.clear()
	_anew.clear()
	_bursts.clear()
	sees = false


func _tidy(level: int) -> void:
	for n: int in range(cars.size() - 1, -1, -1):
		var car: Variant = cars[n]
		if not is_instance_valid(car):
			cars.remove_at(n)
			continue
		var far: float = Errand.flat((car as EmergencyCar).vehicle.position, police.at())
		if level == 0 or far > LOST or police.ride is Boat:
			(car as EmergencyCar).leave()
			cars.remove_at(n)
	for n: int in range(boats.size() - 1, -1, -1):
		var crew: Crewed = boats[n]
		var far: float = Errand.flat(crew.boat.global_position, police.at())
		# Once nobody looks at them any more.
		if far > LOST or level == 0 and far > 90.0 or police.ride == null and far > 160.0:
			_end_boat(crew)
			boats.remove_at(n)
		elif level == 0:
			crew.boat.throttle = 0.35
			crew.boat.steer = 0.15


# On the road.

func _send_car() -> void:
	var traffic: Traffic = police.streets.call() if police.streets.is_valid() else null
	if traffic == null:
		return
	var car: EmergencyCar = EmergencyCar.send(traffic, police.last_seen, &"police", _random.randi(), NEAR)
	if car == null:
		car = EmergencyCar.send(traffic, police.last_seen, &"police", _random.randi())
	if car != null:
		adopt(car)


func _drive(car: EmergencyCar, delta: float) -> void:
	var at: Vector3 = police.at()
	var here: Vector3 = car.vehicle.position
	var far: float = Errand.flat(here, at)
	var clear: bool = police.ride != null and far < SEES and _in_sight(here + Vector3.UP * 1.5)
	sees = sees or clear
	_anew[car] = float(_anew.get(car, 0.0)) - delta
	if _anew[car] <= 0.0:
		_anew[car] = ANEW
		if police.ride != null and not (car.there and police.pace() < SLOW and far < 30.0):
			# Once they see them, to where they will be.
			var to: Vector3 = police.last_seen
			if not (far > 40.0 and sees and car.follow(to + police.velocity() * AHEAD)):
				car.follow(to)
	if clear and police.hunted and far < SHOOTS and not car.there:
		var side: float = signf(((at - here) * car.vehicle.basis).x)
		_fire(car, here + car.vehicle.basis * Vector3(1.05 * (side if side != 0.0 else -1.0), 1.25, -0.5), far, delta)


func _get_out(doors: Array[Vector3], car: EmergencyCar) -> void:
	if not is_instance_valid(car) or police.alarm.level == 0 or police.pace() > SLOW * 2.0:
		return
	for n: int in CREW:
		if police.out() < Police.COMING[police.alarm.level]:
			police.send(doors[n])


func _give_up(car: EmergencyCar) -> void:
	cars.erase(car)
	if is_instance_valid(car):
		car.leave()


# On the lake.

func _launch() -> void:
	if not new_boat.is_valid() or not depth.is_valid():
		return
	var at: Vector3 = police.at()
	var camera: Camera3D = get_viewport().get_camera_3d()
	for attempt: int in 24:
		var way := Vector3.FORWARD.rotated(Vector3.UP, _random.randf() * TAU)
		var from: Vector3 = at + way * _random.randf_range(COMES.x, COMES.y)
		# Not out of nothing before the player's eyes, unless there is no other place.
		if attempt < 16 and camera != null and camera.is_position_in_frustum(from):
			continue
		var wet: bool = true
		for n: int in 12:
			wet = wet and float(depth.call(from.lerp(at, n / 12.0))) > DEEP
		if not wet:
			continue
		from.y = -0.16
		var crew := Crewed.new()
		crew.boat = new_boat.call()
		crew.boat.place(Transform3D(Basis.looking_at(-way), from))
		crew.boat.linear_velocity = -way * 6.0
		crew.boat.push *= 1.7
		crew.boat.pitch_speed = 17.0
		_man(crew)
		boats.append(crew)
		return


func _man(crew: Crewed) -> void:
	var model: BoatModel = crew.boat.get_child(1) if not crew.boat.get_child(0) is BoatModel else crew.boat.get_child(0)
	var seats: Array[Vector3] = model.seats()
	crew.pilot = police.recruit(model, false)
	crew.pilot.sitting = true
	crew.pilot.seat = BoatModel.BENCH - BoatModel.BOARDS
	crew.pilot.reaching_back = true
	crew.pilot.position = seats[8]
	crew.pilot.pose(0.0)
	var other: Person = police.recruit(model, true)
	other.position = Vector3(0.0, BoatModel.BOARDS, -0.30 * crew.boat.length)
	var one := Reaction.new(other, 90 + boats.size())
	crew.shooter = SpecialUnit.new(one, 40 + boats.size(), &"service_rifle" if police.hunted else &"service_pistol")
	crew.shooter.covered = false


func _steer(crew: Crewed, delta: float) -> void:
	var boat: Boat = crew.boat
	var at: Vector3 = police.at()
	var here: Vector3 = boat.global_position
	var far: float = Errand.flat(here, at)
	var clear: bool = far < SEES * (1.0 if police.ride != null else 0.5) and _in_sight(here + Vector3.UP * 1.6)
	sees = sees or clear
	var goal: Vector3 = at if clear else police.last_seen
	var to: Vector3 = boat.to_local(Vector3(goal.x, here.y, goal.z))
	var turn: float = atan2(to.x, -to.z)
	# Shallow ahead: round it, to the deeper side.
	var ahead: Vector3 = -boat.global_basis.z
	if float(depth.call(here + ahead * 14.0)) < DEEP * 0.7:
		var left: float = depth.call(here + ahead.rotated(Vector3.UP, 0.9) * 14.0)
		var right: float = depth.call(here + ahead.rotated(Vector3.UP, -0.9) * 14.0)
		turn = -1.2 if left > right else 1.2
	boat.steer = clampf(turn * 1.6 + boat.angular_velocity.y * 0.7, -1.0, 1.0)
	var pace: float = 14.0
	if far < BESIDE * 3.0:
		pace = clampf(police.pace() + (far - BESIDE) * 0.5, -1.5, 14.0)
	boat.throttle = clampf((pace - boat.forward_speed()) * 0.5 + pace * 0.09, -0.6, 1.0) * clampf(1.3 - absf(turn) * 0.5, 0.4, 1.0)
	_aim(crew, at, far, clear, delta)


func _aim(crew: Crewed, at: Vector3, far: float, clear: bool, delta: float) -> void:
	var unit: SpecialUnit = crew.shooter
	var person: Person = unit.one.person
	var to: Vector3 = crew.boat.to_local(at) - person.position
	person.rotation.y = lerp_angle(person.rotation.y, atan2(-to.x, -to.z) if clear else 0.0, 1.0 - exp(-5.0 * delta))
	unit.does = SpecialUnit.Does.HOLDS
	# Kneeling all the time: nobody stands up in a boat.
	unit._settles -= delta
	unit._take_pose(ShooterPose.Kind.KNEEL)
	if not unit.is_armed():
		return
	unit.hands.raised = clear
	if clear and police.hunted and far < SHOOTS and unit.fires(at, delta):
		police.shoot(unit.gun, unit.hands.muzzle(), _hits(far), HURTS)


func _end_boat(crew: Crewed) -> void:
	if is_instance_valid(crew.boat) and end_boat.is_valid():
		end_boat.call(crew.boat)


# Both.

func _hits(far: float) -> bool:
	return _random.randf() < clampf(SURE.x - far * SURE.y - police.pace() * SURE.z, 0.05, 0.6)


func _fire(who: Object, from: Vector3, far: float, delta: float) -> void:
	var burst: Array = _bursts.get_or_add(who, [1.2, 0])
	burst[0] -= delta
	if burst[0] > 0.0:
		return
	if burst[1] <= 0:
		burst[1] = SpecialUnit.BURST
	burst[1] -= 1
	burst[0] = SpecialUnit.APART if burst[1] > 0 else _random.randf_range(1.8, 3.6)
	police.shoot(WeaponCatalog.lookup(&"service_pistol"), from, _hits(far), HURTS)


func _in_sight(from: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, police.at() + Vector3.UP * 1.0, 1)
	var not_these: Array[RID] = []
	if police.ride is CollisionObject3D:
		not_these.append((police.ride as CollisionObject3D).get_rid())
	for crew: Crewed in boats:
		not_these.append(crew.boat.get_rid())
	query.exclude = not_these
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()
