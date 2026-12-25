class_name Errand
extends RefCounted
## Somebody on the way to a place in a town, along its dry ways and round what stands on them; and what
## they can see on the way.

const AGAIN: float = 0.2 ## s between two looks at what stands in the way
const CLOSE: float = 9.0 ## m
const NOTICES: float = 7.0 ## m at which somebody behind them is noticed too
const WIDE: float = 1.25 ## rad to each side that they see

var one: Reaction
var ways: TownWays

var _corners: PackedVector3Array = []
var _by := Vector3.INF
var _straight := Vector3.INF
var _asks: float = 0.0 # s until they think about the way again
var _looks: float = 0.0


func _init(who: Reaction, over: TownWays) -> void:
	one = who
	ways = over


## Forgets the way, as after being put somewhere else.
func restart() -> void:
	_corners.clear()
	_by = Vector3.INF
	_asks = 0.0


## m/s towards the goal, no faster than `pace`; none if one cannot get nearer.
func towards(goal: Vector3, pace: float, delta: float) -> Vector3:
	var here: Vector3 = one.person.global_position
	_asks -= delta
	_looks -= delta
	if _asks <= 0.0:
		_asks = randf_range(0.7, 1.0)
		_corners = ways.way(here, goal)
		_by = Vector3.INF
	while not _corners.is_empty() and flat(_corners[0], here) < 0.9:
		_corners.remove_at(0)
		_by = Vector3.INF
	# The last corner is only the square that the goal lies in.
	var to: Vector3 = goal
	if flat(goal, here) < CLOSE:
		# Between tables the squares are too coarse: there one looks for oneself.
		if _looks <= 0.0 or _by == Vector3.INF or here.distance_to(_by) < 0.4:
			_looks = AGAIN
			_straight = one.way_to(goal)
		if _straight != Vector3.INF:
			_by = _straight
			return _pace(here, goal, pace)
	if ways.is_ready():
		if _corners.size() > 1 or not ways.is_open(goal) and not _corners.is_empty():
			to = _corners[0]
		elif not ways.is_open(goal):
			return Vector3.ZERO
	if _by == Vector3.INF or here.distance_to(_by) < 0.6 or _looks <= 0.0:
		_looks = AGAIN
		_by = one.way_to(to)
		if _by == Vector3.INF:
			_by = here + one.open_way((to - here).normalized()) * 4.0
	return _pace(here, goal, pace)


func _pace(here: Vector3, goal: Vector3, pace: float) -> Vector3:
	var way: Vector3 = _by - here
	way.y = 0.0
	# One slows down for the goal, not for each corner.
	return way.normalized() * minf(pace, flat(goal, here) * 2.5)


## Whether somebody has the player in sight, not through walls and not behind their back.
static func sees(who: Person, player: Walker, far: float) -> bool:
	if not player.visible:
		return false
	var from: Vector3 = who.global_position + Vector3.UP * 1.6
	var to: Vector3 = player.global_position + Vector3.UP * 1.3
	var way: Vector3 = to - from
	if way.length() > (far * 0.5 if player.swimming else far):
		return false
	if way.length() > NOTICES and way.angle_to(-who.global_basis.z) > WIDE:
		return false
	return who.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1)).is_empty()


static func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
