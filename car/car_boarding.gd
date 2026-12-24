class_name CarBoarding
extends RefCounted
## Getting into the car and out of it by the driver's door: the hand goes to the handle, the door swings,
## the left leg goes over the sill, the head ducks under the roof, the body sits, the right leg follows and
## the hand pulls the door shut. One path through time: 0 beside the shut door, LASTS at the wheel; getting
## out runs it backwards. Poses the CarDriver's person; all places are in the car's space.

const LASTS: float = 3.15
const PACE: float = 1.18 ## times as fast as the path is written
const WIDE: float = 0.66 ## of the door's whole swing: further, nobody seated could reach it
const MIXES: float = 0.32 ## s it takes over from the standing figure, and hands over to the driving one
const OPENS := Vector2(0.52, 1.30) ## s on the way in: the door swings open, and shut
const SHUTS := Vector2(2.38, 2.88)
const STANDS := Vector2(0.44, 0.32) ## m from the handle, outwards and to the back, where the feet are

var inwards: bool = true
var time: float = 0.0 ## on the path
var standing: Person ## the figure on foot, there or hidden; it is taken over from and handed over to

var _view: CarView
var _sits: CarDriver
var _handle: Vector3
var _hinge: Vector3
var _place: Vector3 ## between the feet, on the ground
var _tall: float ## m from the sole to the hip of somebody who stands
var _sill: float
var _seat: Vector3
var _open: float = 0.0
var _bumped: bool = false


## Where somebody stands to open the door, in the car's space at the height of its wheels' feet.
static func beside(view: CarView) -> Vector3:
	var was: float = view.door_open
	view.set_door(0.0)
	var grip: Vector3 = view.door_handle()
	view.set_door(was)
	return Vector3(grip.x + STANDS.x, 0.0, grip.z + STANDS.y)


## ground: the height under that place, in the car's space.
func begin(view: CarView, p_inwards: bool, ground: float, p_standing: Person) -> void:
	_view = view
	_sits = view.driver
	inwards = p_inwards
	standing = p_standing
	view.set_door(0.0)
	_handle = view.door_handle()
	_hinge = view.door_hinge()
	_place = beside(view)
	_place.y = ground
	_tall = _sits.hips_at_rest().y
	_sill = _hinge.y + 0.05
	_seat = _sits.seat_at()
	time = 0.0 if inwards else LASTS
	_sits.boarding = self


## True when it is over.
func step(delta: float) -> bool:
	time = clampf(time + delta * PACE * (1.0 if inwards else -1.0), 0.0, LASTS)
	_swing()
	return time >= LASTS if inwards else time <= 0.0


func end() -> void:
	_view.set_door(0.0)
	_sits.boarding = null


## The body has come down on the seat, or the door has fallen shut: once each time, for the springs.
func bump() -> bool:
	if not _bumped and (time > 2.1 if inwards else time < 1.9):
		_bumped = true
		return true
	return false


## The door has its own weight: whichever way it goes, it starts slowly.
func _swing() -> void:
	var first: float = clampf((time - OPENS.x) / (OPENS.y - OPENS.x), 0.0, 1.0)
	var last: float = clampf((time - SHUTS.x) / (SHUTS.y - SHUTS.x), 0.0, 1.0)
	if inwards:
		_open = CarView.swing(first) if last <= 0.0 else CarView.swing(last, true)
	else:
		_open = CarView.swing(1.0 - last) if first >= 1.0 else CarView.swing(1.0 - first, true)
	_view.set_door(_open * WIDE)


## How much of the driving pose there is already.
func seated() -> float:
	return smoothstep(LASTS - MIXES * 1.4, LASTS, time)


## How much there still is of the figure on foot.
func afoot() -> float:
	return 1.0 - smoothstep(0.0, MIXES, time)


## The whole body, except what the driving and the standing figure add.
func pose() -> void:
	var t: float = time
	var door_x: float = _handle.x
	var ground: float = _place.y
	var hip: float = ground + _tall
	# Hips: to the opening, in over the sill, down.
	var hips: Vector3 = Climber.way([
		[0.0, Vector3(_place.x, hip - 0.01, _place.z)],
		[0.50, Vector3(_place.x - 0.05, hip - 0.03, _place.z - 0.03)],
		[1.00, Vector3(_place.x + 0.02, hip - 0.02, _place.z + 0.07)],
		[1.45, Vector3(door_x + 0.24, hip - 0.05, _seat.z + 0.16)],
		[1.85, Vector3(door_x - 0.12, lerpf(_seat.y, hip, 0.42), _seat.z + 0.10)],
		[2.15, _seat + Vector3(0.05, -0.012, 0.03)],
		[2.45, _seat + Vector3(0.02, 0.004, 0.0)],
		[LASTS, _seat]], t)
	# x: turned to the left; y: bent forwards; z: leaning to the left.
	var turn: Vector3 = Climber.way([
		[0.0, Vector3(1.45, 0.03, 0.0)],
		[0.45, Vector3(1.32, 0.20, -0.05)],
		[1.00, Vector3(1.10, 0.10, 0.0)],
		[1.45, Vector3(0.62, 0.34, 0.12)],
		[1.80, Vector3(0.42, 0.72, 0.34)],
		[2.15, Vector3(0.20, 0.26, 0.06)],
		[2.45, Vector3(-0.06, 0.02, -0.26)],
		[2.75, Vector3(0.0, -0.16, -0.10)],
		[LASTS, Vector3(0.0, -CarDriver.RECLINE, 0.0)]], t)
	var trunk := func(share: float) -> Basis:
		return Basis(Vector3.UP, turn.x) * Basis(Vector3.BACK, turn.z * share) * Basis(Vector3.RIGHT, -turn.y * share)
	_sits.place_hips(hips, trunk.call(0.35))
	_sits.turn("Spine", trunk.call(0.6))
	_sits.turn("Chest", trunk.call(0.85))
	_sits.turn("UpperChest", trunk.call(1.0))
	# The eyes go to the handle, to the seat, then to the road.
	var eyes: Vector3 = Climber.way([[0.0, Vector3(0.0, 0.1, 0.0)], [0.4, Vector3(-0.45, 0.45, 0.0)], [1.2, Vector3(0.15, 0.40, 0.0)],
		[1.8, Vector3(0.0, 0.15, 0.0)], [2.4, Vector3(-0.60, 0.22, 0.0)], [2.8, Vector3(-0.1, 0.05, 0.0)], [LASTS, Vector3.ZERO]], t)
	var tucks: float = smoothstep(1.4, 1.8, t) * (1.0 - smoothstep(1.95, 2.25, t))
	for part: Array in [["Neck", 0.5], ["Head", 1.0]]:
		var share: float = part[1]
		_sits.turn(part[0], Basis(Vector3.UP, turn.x + eyes.x * share) * Basis(Vector3.BACK, turn.z * (0.6 - 0.2 * share))
				* Basis(Vector3.RIGHT, -(eyes.y * share + turn.y * lerpf(0.5, 0.25, share) + tucks * 0.25)))
	for side: String in ["Left", "Right"]:
		_sits.turn(side + "Shoulder", trunk.call(1.0))
	_legs(t, turn.x)
	_arms(t)


func _legs(t: float, turned: float) -> void:
	var ankle: float = _sits.person.ankle
	var ground: float = _place.y + ankle
	var door_x: float = _handle.x
	var pedals: Array[Vector3] = [_sits.heel(0), _sits.heel(1)]
	var left: Vector3 = Climber.way([
		[1.12, Vector3(_place.x - 0.02, ground, _place.z + 0.10)],
		[1.42, Vector3(door_x + 0.10, _sill + 0.24, _seat.z - 0.10)],
		[1.60, Vector3(door_x - 0.20, _sill + 0.20, _seat.z - 0.24)],
		[1.92, pedals[0] + Vector3(0.05, 0.0, 0.10)],
		[2.6, pedals[0]]], t)
	var right: Vector3 = Climber.way([
		[0.98, Vector3(_place.x, ground, _place.z - 0.11)],
		[1.10, Vector3(lerpf(_place.x, door_x + 0.36, 0.5), ground + 0.07, lerpf(_place.z - 0.11, _seat.z + 0.02, 0.5))],
		[1.24, Vector3(door_x + 0.36, ground, _seat.z + 0.02)],
		[1.98, Vector3(door_x + 0.36, ground, _seat.z + 0.02)],
		[2.22, Vector3(door_x + 0.16, _sill + 0.20, _seat.z - 0.18)],
		[2.36, Vector3(door_x - 0.14, _sill + 0.18, _seat.z - 0.30)],
		[2.66, pedals[1]],
		[LASTS, pedals[1]]], t)
	# A foot that stands still between two keys must not creep.
	if t > 1.24 and t < 1.98:
		right = Vector3(door_x + 0.36, ground, _seat.z + 0.02)
	for side: int in 2:
		var called: String = "Left" if side == 0 else "Right"
		var out: float = side * 2.0 - 1.0
		var inside: float = smoothstep(1.2, 1.9, t) if side == 0 else smoothstep(2.05, 2.6, t)
		var ahead: Vector3 = Basis(Vector3.UP, turned) * Vector3(out * 0.15, 0.25, -1.0)
		_sits.reach([called + "UpperLeg", called + "LowerLeg", called + "Foot"], left if side == 0 else right,
				ahead.lerp(Vector3(out * 0.42, 1.0, -0.2), inside))
		_sits.limb_turned([called + "UpperLeg", called + "LowerLeg", called + "Foot"], Basis(Vector3.UP, lerpf(turned, 0.0, inside)))
		_sits.turn(called + "Foot", Basis(Vector3.UP, lerpf(turned, 0.0, inside) - out * 0.12) * Basis(Vector3.RIGHT, inside * (0.62 if side == 0 else 0.72)))
		_sits.turn_with(called + "Toes")


func _arms(t: float) -> void:
	var grip: Vector3 = _view.door_handle()
	var out_of_door: Vector3 = _view.door_way()
	var pull: Vector3 = _view.door_pull()
	# Right: the handle outside, down, the pull inside, the wheel.
	var hold: float = smoothstep(0.10, 0.42, t) * (1.0 - smoothstep(0.92, 1.22, t))
	var draws: float = smoothstep(2.12, 2.42, t) * (1.0 - smoothstep(2.80, 3.0, t))
	var steers: float = smoothstep(2.80, 3.05, t)
	var hang: Vector3 = _sits.hangs(1)
	var lap: Vector3 = _sits.at("Hips") + Vector3(0.20, 0.16, -0.26)
	var free: Vector3 = hang.lerp(lap, smoothstep(1.6, 2.1, t))
	var to: Vector3 = free.lerp(grip + out_of_door * 0.05 + Vector3(0.0, 0.0, 0.07), hold).lerp(pull + Vector3(-0.04, 0.03, 0.08), draws)
	var wheel: Array = _sits.grip(1)
	to = to.lerp(wheel[0], steers)
	_sits.arm(1, to, maxf(hold, maxf(draws, steers)),
			(-out_of_door + Vector3(0.0, 0.1, -0.7)).lerp(Vector3(0.3, 0.0, -1.0), draws).lerp(wheel[1], steers),
			Vector3(-0.2, 0.9, 0.1).lerp(Vector3(1.0, 0.0, 0.2), draws).lerp(wheel[2], steers))
	# Left: down, a hand on the roof's edge for the way in, the wheel.
	var takes: float = smoothstep(1.55, 2.15, t)
	var roof := Vector3(_handle.x - 0.08, _view.roof() - 0.09, _seat.z + 0.20)
	var leans: float = smoothstep(1.02, 1.36, t) * (1.0 - takes)
	wheel = _sits.grip(0)
	_sits.arm(0, _sits.hangs(0).lerp(roof, leans).lerp(wheel[0], takes), maxf(leans, takes),
			Vector3(-1.0, 0.35, -0.1).lerp(wheel[1], takes), Vector3(0.0, -1.0, 0.0).lerp(wheel[2], takes))
