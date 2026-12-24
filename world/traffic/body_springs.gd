class_name BodySprings
extends RefCounted
## How a vehicle's body moves on its springs: it dives and rocks back when braking, rolls in bends, nods at each
## change of gear, rides over the bumps that its wheels meet, and trembles with its engine at a standstill.
## Only what is seen: nothing here touches how the vehicle drives.

## group -> [how often it swings, Hz; damping; how far it dives and rolls; its engine's tremble, mm]
const KINDS: Dictionary = {
	&"car": [1.35, 0.30, 1.0, 0.25], &"pickup": [1.55, 0.26, 1.15, 0.5], &"matatu": [1.25, 0.22, 1.3, 0.8],
	&"bus": [1.05, 0.22, 1.2, 0.9], &"coach": [0.95, 0.24, 1.1, 0.7], &"lorry": [1.5, 0.22, 1.1, 1.3],
	&"tractor": [1.6, 0.22, 1.2, 1.4], &"trailer": [1.25, 0.18, 1.1, 0.0], &"tuktuk": [2.0, 0.22, 1.5, 1.5],
	&"boda": [2.1, 0.26, 1.6, 0.7]}
const BUMP: float = 0.0032 ## m, half the height of the bumps of a good road
const GEARS: Array[float] = [3.2, 6.5, 10.5, 15.5] ## m/s at which an engine with gears changes up
const MOST: Vector3 = Vector3(0.06, 0.085, 0.05) ## rad of dive, rad of roll, m up and down

var pose: Vector3 = Vector3.ZERO ## nose up, leaning to the left (rad), up (m)
var tremble: Vector2 = Vector2.ZERO ## m up, rad sideways
var wheels: PackedFloat32Array = [0.0, 0.0, 0.0, 0.0] ## m each wheel is up on a bump: front left, right, rear left, right

var _speeds: Vector3 = Vector3.ZERO
var _rate: float
var _damping: float
var _soft: float
var _engine: float
var _height: float
var _wheelbase: float
var _track: float
var _gears: bool
var _gear: int = 0
var _shift: float = 0.0 ## s for which the engine does not pull
var _time: float = 0.0
var _road: float = 0.0 ## so that no two vehicles meet the same bumps


func _init(kind: VehicleKinds.Kind, number: int) -> void:
	var row: Array = KINDS.get(kind.group, KINDS[&"car"])
	_rate = row[0] * TAU
	_damping = row[1]
	_soft = row[2]
	var electric: bool = String(kind.id).contains("_ev")
	_engine = 0.0 if electric else row[3] * 0.001
	_gears = not electric and kind.group != &"trailer"
	_height = kind.height
	_wheelbase = maxf(kind.wheelbase, 1.0)
	_track = maxf(kind.track, 0.9)
	_road = fmod(number * 137.31, 900.0)


## rough: 1 on a good road, about 5 on murram. curve: 1/m, to the left positive. Returns whether anything moves.
func step(delta: float, speed: float, accel: float, curve: float, odometer: float, rough: float) -> void:
	_time += delta
	if delta > 0.12:
		pose = Vector3.ZERO
		_speeds = Vector3.ZERO
		return
	if _gears:
		var gear: int = 0
		while gear < GEARS.size() and speed > GEARS[gear]:
			gear += 1
		if gear > _gear and accel > 0.3:
			_shift = 0.32
		_gear = gear
		_shift = maxf(_shift - delta, 0.0)
	var pulls: float = -0.25 if _shift > 0.0 else accel
	var up: float = BUMP * rough * smoothstep(0.2, 6.0, speed)
	for i: int in 4:
		wheels[i] = up * (1.0 + bump(odometer + _road + (0.0 if i < 2 else -_wheelbase), i % 2))
	var front: float = (wheels[0] + wheels[1]) * 0.5
	var rear: float = (wheels[2] + wheels[3]) * 0.5
	var tall: float = 0.4 + _height * 0.2
	var wanted := Vector3(clampf(pulls * 0.0052 * _soft, -0.04, 0.026) + (front - rear) / _wheelbase,
			-clampf(speed * speed * curve * 0.0125 * _soft, -0.06, 0.06) * tall
			+ (wheels[1] + wheels[3] - wheels[0] - wheels[2]) * 0.5 / _track,
			(front + rear) * 0.5)
	var parts: int = ceili(delta / 0.012)
	var h: float = delta / parts
	for i: int in parts:
		_speeds += (_rate * _rate * (wanted - pose) - 2.0 * _damping * _rate * _speeds) * h
		pose += _speeds * h
	pose = pose.clamp(-MOST, MOST)
	# An engine at rest shakes the whole body; at speed it is lost in the road.
	var idle: float = _engine * (1.0 - 0.75 * smoothstep(0.5, 6.0, speed)) * (1.6 if accel > 0.3 and speed < 2.0 else 1.0)
	tremble = Vector2(sin(_time * 71.0) + 0.5 * sin(_time * 44.3 + 1.0), sin(_time * 58.7) / maxf(_track, 1.0)) * idle


## The road under one wheel track after so many metres, -1 to about 1.6 where there is a hole's edge.
static func bump(at: float, side: int) -> float:
	var x: float = at + side * 411.7
	var waves: float = 0.45 * sin(x * 0.83) + 0.33 * sin(x * 2.17 + 1.3) + 0.22 * sin(x * 4.9 + 0.4)
	# Now and then something harder.
	var cell: float = floorf(x / 9.0)
	var luck: float = fposmod(sin(cell * 12.9898) * 43758.5453, 1.0)
	if luck > 0.82:
		waves += 0.6 * exp(-pow((x - (cell + 0.5) * 9.0) * 2.2, 2.0))
	return waves


## Where the body stands over its wheels, turning about a point so high above the road.
func place(pivot: float) -> Transform3D:
	var turned := Basis(Vector3.BACK, pose.y + tremble.y) * Basis(Vector3.RIGHT, pose.x)
	var about := Vector3(0.0, pivot, 0.0)
	return Transform3D(turned, about - turned * about + Vector3(0.0, pose.z + tremble.x, 0.0))
