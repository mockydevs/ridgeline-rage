class_name BikeBoarding
extends Climber
## Getting onto a motorbike that leans on its side stand, and off it: the left hand takes the bar, the right
## leg swings over the seat, the body sits, the bike is pushed upright and the stand kicked away. One path
## through time: 0 on foot beside the bike, LASTS in the saddle; getting off runs it backwards. Poses a
## figure of its own in the space of the level ground under the bike, which faces -z.

const LASTS: float = 3.0
const PACE: float = 1.12 ## times as fast as the path is written
const MIXES: float = 0.34 ## s it takes over from the standing figure
const SEATED: float = 0.5 ## s it hands over to the riding one
const LEANS: float = SideStand.LEANS ## rad to the left on the stand
const BARS: float = 0.42 ## rad the bars are turned to the left then
const STANDS := Vector3(-0.68, 0.0, 0.14) ## where somebody stands beside it
const FACES: float = -0.95 ## rad, on foot, to the right of straight ahead
const PLANT := Vector3(-0.47, 0.0, 0.0) ## the left foot, while the leg swings over
const OVER: float = 0.13 ## m over the seat the leg clears, tails and racks included
const RISES: float = 0.022 ## m the springs lift a bike without its rider

var inwards: bool = true
var time: float = 0.0
var standing: Person ## the figure on foot, taken over from and handed over to
var rider: RiderFigure ## the one in the saddle

var _visual: BikeVisual
var _upright: Transform3D ## the bike, in the ground's space
var _height: Callable ## (Vector3 in the ground's space) -> m
var _sits: float = 0.0 ## m the hips are over the ground, seated
var _sank := Spring.new(17.0, 0.35) ## the springs under a new weight
var _down: float = 0.0


## ground: level, under the bike. upright: the bike with somebody on it, in the world.
func begin(visual: BikeVisual, p_rider: RiderFigure, ground: Transform3D, upright: Transform3D, height: Callable, p_inwards: bool, p_standing: Person) -> void:
	_visual = visual
	rider = p_rider
	standing = p_standing
	_upright = ground.affine_inverse() * upright
	_height = height
	inwards = p_inwards
	time = 0.0 if inwards else LASTS
	_sank.value = Vector3.ZERO if inwards else Vector3.ONE
	_sank.speed = Vector3.ZERO
	person.global_transform = ground
	person.visible = true
	on = true


func end() -> void:
	on = false
	person.visible = false
	person.set_process(false)


## True when it is over.
func step(delta: float) -> bool:
	time = clampf(time + delta * PACE * (1.0 if inwards else -1.0), 0.0, LASTS)
	_down = _sank.step(Vector3.ONE * smoothstep(1.35, 1.6, time), delta).x
	return time >= LASTS if inwards else time <= 0.0


## 1 leaning on its stand, 0 held upright by the rider.
static func leaning(t: float) -> float:
	return 1.0 - smoothstep(1.78, 2.22, t)


## 1 the stand is out, 0 folded away.
static func stand_out(t: float) -> float:
	return 1.0 - smoothstep(2.24, 2.42, t)


## m the bike rides over its height with somebody on it.
func rise() -> float:
	return RISES * (1.0 - _down)


## The bike in the ground's space, leaning so far.
static func leant(upright: Transform3D, share: float, up: float) -> Transform3D:
	var along := Vector3(0.0, upright.basis.z.y, upright.basis.z.z)
	if along.length_squared() < 1e-8:
		along = Vector3.BACK
	return Transform3D(Basis(along.normalized(), LEANS * share), Vector3.ZERO) * Transform3D(upright.basis, upright.origin + Vector3.UP * up)


## The bike now, in the ground's space.
func bike_now() -> Transform3D:
	return leant(_upright, leaning(time), rise())


func _pose(_delta: float) -> void:
	if not is_instance_valid(rider) or rider.pose == null or not is_instance_valid(_visual):
		return
	var riding: float = smoothstep(LASTS - SEATED, LASTS, time)
	_body(time)
	if riding > 0.0 and is_instance_valid(rider.pose.skeleton):
		mix(taken(rider.pose.skeleton), riding)
	var afoot: float = 1.0 - smoothstep(0.0, MIXES, time)
	if afoot > 0.0 and is_instance_valid(standing) and is_instance_valid(standing._skeleton):
		mix(taken(standing._skeleton), afoot)


func _on_ground(x: float, z: float) -> Vector3:
	var here := Vector3(x, 0.0, z)
	here.y = (_height.call(here) as float if _height.is_valid() else 0.0) + person.ankle
	return here


## Where a joint of the riding figure is, in the ground's space.
func _riding(slot: int) -> Vector3:
	return bike_now() * (rider.pose.joint[slot] as Vector3)


func _body(t: float) -> void:
	var bike: Transform3D = bike_now()
	var hip: float = hips_at_rest().y
	var beside: float = _on_ground(STANDS.x, STANDS.z).y - person.ankle
	var seat: Vector3 = _riding(RiderPose.HIPS)
	var over: float = maxf(hip + beside, seat.y + 0.05)
	var hips: Vector3 = way([
		[0.0, Vector3(STANDS.x, beside + hip - 0.01, STANDS.z)],
		[0.45, Vector3(-0.56, beside + hip - 0.03, 0.13)],
		[0.85, Vector3(-0.46, beside + hip - 0.01, 0.12)],
		[1.10, Vector3(-0.35, over + 0.01, 0.13)],
		[1.35, Vector3(lerpf(-0.35, seat.x, 0.72), over + 0.03, lerpf(0.13, seat.z, 0.6))],
		[1.62, seat + Vector3(0.0, 0.01, 0.0)],
		[1.80, seat],
		[LASTS, seat]], t)
	# x: turned to the left; y: bent forwards; z: leaning to the left.
	var turn_: Vector3 = way([
		[0.0, Vector3(FACES, 0.03, 0.0)],
		[0.45, Vector3(-0.60, 0.22, 0.0)],
		[0.85, Vector3(-0.30, 0.55, 0.08)],
		[1.12, Vector3(-0.08, 0.66, 0.20)],
		[1.38, Vector3(0.0, 0.48, 0.10)],
		[1.70, Vector3(0.0, 0.24, 0.10)],
		[2.20, Vector3(0.0, 0.20, 0.0)],
		[LASTS, Vector3(0.0, 0.20, 0.0)]], t)
	var trunk := func(share: float) -> Basis:
		return Basis(Vector3.UP, turn_.x) * Basis(Vector3.BACK, turn_.z * share) * Basis(Vector3.RIGHT, -turn_.y * share)
	place_hips(hips, trunk.call(0.45))
	turn("Spine", trunk.call(0.7))
	turn("Chest", trunk.call(0.9))
	turn("UpperChest", trunk.call(1.0))
	# The eyes: the bar, the seat the leg goes over, the stand, the road.
	var eyes: Vector3 = way([[0.0, Vector3(0.0, 0.05, 0.0)], [0.4, Vector3(0.1, 0.42, 0.0)], [0.95, Vector3(-0.35, 0.50, 0.0)],
		[1.5, Vector3(0.0, 0.30, 0.0)], [2.15, Vector3(0.45, 0.62, 0.0)], [2.5, Vector3(0.1, 0.15, 0.0)], [LASTS, Vector3.ZERO]], t)
	for part: Array in [["Neck", 0.5], ["Head", 1.0]]:
		var share: float = part[1]
		turn(part[0], Basis(Vector3.UP, turn_.x + eyes.x * share) * Basis(Vector3.BACK, turn_.z * 0.4) * Basis(Vector3.RIGHT, -(eyes.y * share + turn_.y * 0.35)))
	for side: String in ["Left", "Right"]:
		turn(side + "Shoulder", trunk.call(1.0))
	_legs(t, turn_.x, bike)
	_arms(t, bike)


func _legs(t: float, turned_: float, bike: Transform3D) -> void:
	var stance: Basis = Basis(Vector3.UP, FACES)
	var l: Vector3 = STANDS + stance * Vector3(-0.11, 0.0, 0.0)
	var r: Vector3 = STANDS + stance * Vector3(0.11, 0.0, 0.0)
	var plant: Vector3 = _on_ground(PLANT.x, PLANT.z)
	var left: Vector3 = way([
		[0.18, _on_ground(l.x, l.z)],
		[0.34, _on_ground((l.x + PLANT.x) * 0.5, (l.z + PLANT.z) * 0.5) + Vector3.UP * 0.07],
		[0.50, plant],
		[2.16, plant],
		[2.32, bike * Vector3(-0.27, 0.27, 0.16)],
		[2.55, _riding(RiderPose.L_FOOT)]], t)
	# Between two keys at one place it must not creep.
	if t > 0.50 and t < 2.16:
		left = plant
	var top: float = _visual.seat_transform().origin.y + OVER + person.ankle
	var back: Vector3 = _on_ground(-0.60, 0.44)
	var right: Vector3 = way([
		[0.44, _on_ground(r.x, r.z)],
		[0.58, _on_ground((r.x - 0.60) * 0.5, (r.z + 0.44) * 0.5) + Vector3.UP * 0.06],
		[0.70, back],
		[0.98, bike * Vector3(-0.38, top * 0.80, 0.66)],
		[1.14, bike * Vector3(-0.06, top + 0.03, 0.62)],
		[1.28, bike * Vector3(0.27, top - 0.10, 0.50)],
		[1.46, bike * Vector3(0.33, lerpf(top, rider.pose.joint[RiderPose.R_FOOT].y, 0.75), 0.24)],
		[1.64, _riding(RiderPose.R_FOOT)]], t)
	if t > 1.64:
		right = _riding(RiderPose.R_FOOT)
	for side: int in 2:
		var called: String = "Left" if side == 0 else "Right"
		var out: float = side * 2.0 - 1.0
		var limb: Array = [called + "UpperLeg", called + "LowerLeg", called + "Foot"]
		var swings: float = 0.0 if side == 0 else smoothstep(0.75, 1.05, t) * (1.0 - smoothstep(1.25, 1.55, t))
		var astride: float = smoothstep(2.2, 2.5, t) if side == 0 else smoothstep(1.3, 1.6, t)
		var ahead: Vector3 = (Basis(Vector3.UP, turned_) * Vector3(out * 0.12, 0.25, -1.0)).lerp(Vector3(out * 0.35, 0.4, -1.0), astride)
		var to: Vector3 = left if side == 0 else right
		# A leg that is too short stands on its toes.
		turn_with(limb[0])
		var longest: float = length(limb[0], limb[1]) + length(limb[1], limb[2]) - 0.012
		var heel: float = 0.0
		if side == 0 and t < 2.2:
			var from: Vector3 = at(limb[0])
			while heel < 0.12 and from.distance_to(to + Vector3.UP * heel) > longest:
				heel += 0.005
			to.y += heel
		reach(limb, to, ahead.lerp(Vector3(0.75, 0.15, -0.65), swings))
		limb_turned(limb, Basis(Vector3.UP, lerpf(turned_, 0.0, astride) - swings * 0.5))
		var toes: float = -heel * 5.0 - swings * 0.85
		turn(called + "Foot", Basis(Vector3.UP, lerpf(turned_ * 0.7, 0.0, astride) - out * 0.12 - swings * 0.45) * Basis(Vector3.RIGHT, toes))
		turn(called + "Toes", turned(called + "Foot") * Basis(Vector3.RIGHT, heel * 4.0))


func _arms(t: float, bike: Transform3D) -> void:
	for side: int in 2:
		var hold: float = smoothstep(0.12, 0.46, t) if side == 0 else smoothstep(0.46, 0.88, t)
		var out: float = side * 2.0 - 1.0
		var bar: Transform3D = bike * _visual.grip_transform(side == 1)
		var to: Vector3 = hangs(side).lerp(bar * Vector3(out * -0.01, 0.045, 0.085), hold)
		# Not through the tank or the bars on the way there.
		to.y += 0.12 * sin(PI * hold)
		arm(side, to, hold, bar.basis * Vector3(-out * 0.1, -0.35, -1.0), bar.basis * Vector3(0.0, -1.0, 0.25))
