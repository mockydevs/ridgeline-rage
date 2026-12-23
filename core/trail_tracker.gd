class_name TrailTracker
extends RefCounted
## How far down a trail a rider has got. It follows the racing line only around where the rider
## last was, so cutting across to another part of the trail gains nothing and riding back up takes
## it away again. A shortcut counts as the stretch of trail it skips.

const SLACK: float = 6.0 ## m beyond the trail's edge at which the rider still counts as on it
const LEAP_BACK: float = 300.0 ## m: how far a rider who rejoins the trail may be from where they left
const LEAP_ON: float = 60.0
const LOOK_STEPS: int = 30 ## physics steps between searches of the whole trail, which are slow
const MOUTH: float = 40.0 ## m of trail either side of a shortcut's start at which it can be taken

var map: RideMap
var main: RacingLine
var branches: Array[RacingLine] = []
var progress: float = 0.0 ## m along the main line
var branch: int = -1 ## the shortcut being ridden, or -1
var along: float = 0.0 ## m along the line being ridden
var anywhere: bool = false ## free riding: the trail may be joined wherever the rider meets it

var _until_look: int = 0
var _spans: Array[Vector2] = [] ## progress along the main line at each shortcut's two ends


func _init(p_map: RideMap, p_main: RacingLine = null) -> void:
	map = p_map
	main = p_main if p_main != null else RacingLine.new(map.trail(), map.node)
	for curve: Curve3D in map.shortcuts():
		var line := RacingLine.new(curve, map.node)
		branches.append(line)
		_spans.append(Vector2(main.nearest(line.point_at(0.0)), main.nearest(line.point_at(line.length))))


func line() -> RacingLine:
	return main if branch < 0 else branches[branch]


## Puts the rider at a progress on the main line.
func reset(at_progress: float) -> void:
	progress = clampf(at_progress, 0.0, main.length)
	branch = -1
	along = progress


## Puts the rider at the point of the main line nearest to a position, wherever that is.
func locate(at: Vector3) -> void:
	reset(main.nearest(at))


## Level distance from a position to the line being ridden, where the rider is on it.
func distance(at: Vector3) -> float:
	return _flat(at, line().point_at(along))


func update(at: Vector3) -> void:
	if branch >= 0:
		_follow_branch(at)
		return
	var near: float = main.nearest(at, progress)
	var off: float = _flat(at, main.point_at(near))
	for i: int in branches.size():
		if absf(progress - _spans[i].x) > MOUTH:
			continue
		var s: float = branches[i].nearest(at)
		var beside: float = _flat(at, branches[i].point_at(s))
		if s > 2.0 and s < branches[i].length - 2.0 and beside < 3.0 and beside < off - 0.7:
			branch = i
			along = s
			return
	if off <= map.half_width(near) + SLACK:
		progress = near
		along = near
	if off <= map.half_width(near) + 1.0:
		_until_look = 0
		return
	_until_look -= 1
	if _until_look < 0:
		_until_look = LOOK_STEPS
		var found: float = main.nearest(at)
		var gain: float = found - progress
		if _flat(at, main.point_at(found)) <= map.half_width(found) + 1.0 \
				and (anywhere or (gain > -LEAP_BACK and gain < LEAP_ON)):
			reset(found)


func _follow_branch(at: Vector3) -> void:
	var shortcut: RacingLine = branches[branch]
	var span: Vector2 = _spans[branch]
	var s: float = shortcut.nearest(at, along)
	var off: float = _flat(at, shortcut.point_at(s))
	if s >= shortcut.length - 1.0:
		reset(span.y)
	elif s <= 1.0:
		reset(span.x)
	elif off <= 2.0 + SLACK:
		along = s
		progress = lerpf(span.x, span.y, s / shortcut.length)
	else:
		# Left it: whatever part of the trail this is will be found from here.
		var back: float = main.nearest(at, span.x)
		if _flat(at, main.point_at(back)) <= map.half_width(back) + 1.0:
			reset(back)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
