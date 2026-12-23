class_name RivalRoute
extends RefCounted
## The line one rival rides: the trail, or the trail with a shortcut spliced into it, so that the
## braking for the way off it is worked out like any other. Progress along it is turned back into
## metres of the trail, which is what places and gaps are counted in.

const JOIN: float = 3.0 ## m dropped either side of each join, which the line then bridges
const MOUTH_SPEED: float = 7.0 ## m/s off the trail and on to the shortcut: a sharp turn on to a steep drop
const SPEED: float = 11.0 ## m/s the rest of the way down it, loose and steep as it is
const MOUTH: float = 30.0 ## m

var line: RacingLine
var main: RacingLine
var span: Vector2 = Vector2(-1.0, -1.0) ## m of the trail skipped; (-1, -1) is the whole trail
var _leaves: float = INF ## m along this route at which it leaves the trail
var _rejoins: float = INF


func _init(p_main: RacingLine, branch: RacingLine = null, p_span: Vector2 = Vector2(-1.0, -1.0)) -> void:
	main = p_main
	line = main
	if branch == null:
		return
	span = p_span
	var curve := Curve3D.new()
	_add(curve, main, 0.0, span.x - JOIN)
	_leaves = span.x - JOIN
	_add(curve, branch, JOIN, branch.length - JOIN)
	_add(curve, main, span.y + JOIN, main.length)
	line = RacingLine.new(curve, main.ground)
	_rejoins = line.length - (main.length - span.y - JOIN)
	line.set_speed_cap(_leaves - 8.0, _leaves + MOUTH, MOUTH_SPEED)
	line.set_speed_cap(_leaves + MOUTH, _rejoins + 10.0, SPEED)


func on_shortcut(at: float) -> bool:
	return at > _leaves and at < _rejoins


## Metres of trail at a progress of this route.
func main_at(at: float) -> float:
	if at <= _leaves:
		return at
	if at >= _rejoins:
		return main.length - (line.length - at)
	return remap(at, _leaves, _rejoins, span.x - JOIN, span.y + JOIN)


## And the other way about.
func route_at(trail: float) -> float:
	if span.x < 0.0 or trail <= span.x - JOIN:
		return trail
	if trail >= span.y + JOIN:
		return line.length - (main.length - trail)
	return remap(trail, span.x - JOIN, span.y + JOIN, _leaves, _rejoins)


static func _add(curve: Curve3D, from: RacingLine, start: float, end: float) -> void:
	var steps: int = maxi(ceili(end - start), 1)
	for i: int in steps + 1:
		curve.add_point(from.point_at(lerpf(start, end, float(i) / steps)))
