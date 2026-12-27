class_name RoadPoints
extends CanvasLayer
## Points for driving or riding well through traffic: passing close, overtaking, a slide held, real speed.
## They gather in a run, worth more the longer it goes on. A calm moment puts the run in the bank; a crash
## loses it, and nothing else. For a car and a motorbike alike.

const FAST: float = 16.7 ## m/s under which nothing here counts: 60 km/h
const NEAR: float = 1.0 ## m between two outlines that is close
const PASSING: float = 8.0 ## m/s of difference at which passing close is a feat and not a queue
const LOOKS: float = 30.0 ## m from the middle of a vehicle within which it is watched
const OVERTAKE_SIDE: float = 7.0 ## m to the side within which going by counts as overtaking
const SLIDE_FROM: float = 0.2 ## rad between where it points and where it goes
const SLIDE_MOST: float = 1.4
const SLIDE_LEAST: float = 0.35 ## s before it is a slide
const VERY_FAST: float = 33.4 ## m/s: 120 km/h
const CALM: float = 4.0 ## s without anything new after which the run is banked
const STEP: float = 0.1 ## how much more each feat makes the run worth
const MOST: float = 4.0
const KNOCK: float = 2.2 ## m/s lost or gained at once, while touching something, that ends a run
const WORDS: float = 1.6 ## s a feat's name stays

signal banked(points: int)

var traffic: Traffic
var total: int = 0 ## in the bank
var run: float = 0.0 ## points of the run, before they are multiplied
var feats: int = 0
var best: int = 0 ## the best run so far
var last: String = "" ## the feat named last

var _near: Dictionary = {} # vehicle id -> the closest it has been while passing, m
var _ahead: Dictionary = {} # vehicle id -> whether it was ahead
var _calm: float = 0.0
var _slid: float = 0.0
var _was := Vector3.INF ## velocity a step ago
var _words_left: float = 0.0
var _lost_left: float = 0.0
var _name: Label
var _sum: Label
var _bank: Label
var _bar: ColorRect


func _init(p_traffic: Traffic = null) -> void:
	traffic = p_traffic
	layer = 11


func _ready() -> void:
	var column := VBoxContainer.new()
	column.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	column.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	column.offset_right = -28.0
	column.offset_top = 22.0
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 0)
	add_child(column)
	_bank = _label(column, 20, Color(1, 1, 1, 0.8))
	_sum = _label(column, 40, Color("#ffd257"))
	_bar = ColorRect.new()
	_bar.color = Color("#ffd257")
	_bar.custom_minimum_size = Vector2(0.0, 3.0)
	_bar.size_flags_horizontal = Control.SIZE_SHRINK_END
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_bar)
	_name = _label(column, 24, Color.WHITE)
	_show()


func _label(column: VBoxContainer, font_size: int, colour: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	column.add_child(label)
	return label


## What the run would bring if it were banked now.
func worth() -> int:
	return roundi(run * minf(1.0 + STEP * maxi(feats - 1, 0), MOST))


## One step of the drive. half: half the width and half the length of what is driven; touches: whether its
## body touches something; slides: whether a slide counts, which on two wheels it does not.
func step(delta: float, pose: Transform3D, velocity: Vector3, half: Vector2, touches: bool, slides: bool) -> void:
	var speed: float = Vector2(velocity.x, velocity.z).length()
	var knock: float = 0.0 if _was == Vector3.INF else (velocity - _was).length()
	_was = velocity
	if touches and knock > KNOCK:
		lose()
	_watch(pose, velocity, speed, half)
	_slide(delta, pose, velocity, speed, slides and not touches)
	if speed > VERY_FAST:
		run += 30.0 * delta
		_calm = 0.0
	if run > 0.0:
		_calm += delta
		if _calm >= CALM:
			bank()
	_words_left -= delta
	_lost_left -= delta
	_show()


func _watch(pose: Transform3D, velocity: Vector3, speed: float, half: Vector2) -> void:
	if traffic == null:
		return
	var seen: Dictionary = {}
	for v: TrafficVehicle in traffic.vehicles:
		if v.position.distance_squared_to(pose.origin) > (LOOKS + v.back) * (LOOKS + v.back):
			continue
		seen[v.id] = true
		var gap: float = INF
		for part: Array in outlines(v):
			gap = minf(gap, between(pose, half, part[0], part[1]))
		var passing: float = Vector2(velocity.x - v.velocity.x, velocity.z - v.velocity.z).length()
		if gap <= 0.02:
			_near.erase(v.id) # touched: nothing to be proud of
			_ahead.erase(v.id)
			continue
		if gap < NEAR and speed > FAST and passing > PASSING:
			_near[v.id] = minf(_near.get(v.id, INF), gap)
		elif _near.has(v.id) and gap > NEAR + 0.3:
			var oncoming: bool = v.velocity.dot(velocity) < 0.0
			var points: float = lerpf(300.0, 100.0, clampf(float(_near[v.id]) / NEAR, 0.0, 1.0))
			_near.erase(v.id)
			_feat("Close, and coming the other way" if oncoming else "Close pass", points * (1.5 if oncoming else 1.0))
		_overtaking(v, pose, velocity, speed, half)
	for id: int in _ahead.keys():
		if not seen.has(id):
			_ahead.erase(id)
			_near.erase(id)


func _overtaking(v: TrafficVehicle, pose: Transform3D, velocity: Vector3, speed: float, half: Vector2) -> void:
	if v.speed < 2.0 or v.forward().dot(velocity) <= 0.0:
		_ahead.erase(v.id)
		return
	var to: Vector3 = pose.origin - v.position
	var along: float = to.dot(v.forward())
	if absf(to.dot(v.basis.x)) > OVERTAKE_SIDE:
		return
	if along < -v.back - half.y:
		_ahead[v.id] = true
	elif along > v.front + half.y and _ahead.get(v.id, false):
		_ahead.erase(v.id)
		if speed > FAST * 0.6:
			_feat("Overtook a long one" if v.trailer != null or v.size.z > 10.0 else "Overtook", 150.0 if v.trailer != null else 80.0)


func _slide(delta: float, pose: Transform3D, velocity: Vector3, speed: float, may: bool) -> void:
	var nose := Vector2(-pose.basis.z.x, -pose.basis.z.z)
	var angle: float = absf(nose.angle_to(Vector2(velocity.x, velocity.z))) if speed > 1.0 else 0.0
	if may and speed > FAST * 0.6 and angle > SLIDE_FROM and angle < SLIDE_MOST:
		_slid += delta
		if _slid > SLIDE_LEAST:
			run += 150.0 * delta
			_calm = 0.0
			_say("Slide")
	else:
		if _slid > SLIDE_LEAST:
			feats += 1
		_slid = 0.0


func _feat(called: String, points: float) -> void:
	run += points
	feats += 1
	_calm = 0.0
	_say(called)


func _say(called: String) -> void:
	last = called
	_words_left = WORDS


## The run goes into the bank.
func bank() -> void:
	var points: int = worth()
	total += points
	best = maxi(best, points)
	_clear()
	if points > 0:
		banked.emit(points)


## A crash: the run is gone, the bank is not.
func lose() -> void:
	if run > 0.0:
		_lost_left = WORDS
	_clear()


## Put somewhere else: nothing that went before counts as passing.
func forget() -> void:
	bank()
	_near.clear()
	_ahead.clear()
	_was = Vector3.INF


func _clear() -> void:
	run = 0.0
	feats = 0
	_calm = 0.0
	_slid = 0.0


func _show() -> void:
	if _sum == null:
		return
	_bank.text = "%d points" % total
	_bank.visible = total > 0 or run > 0.0
	_sum.visible = run >= 1.0
	_bar.visible = _sum.visible
	if _sum.visible:
		_sum.text = "+%d" % worth() if feats < 2 else "+%d   x%.1f" % [worth(), minf(1.0 + STEP * (feats - 1), MOST)]
		_bar.custom_minimum_size.x = 160.0 * clampf(1.0 - _calm / CALM, 0.0, 1.0)
	_name.visible = _words_left > 0.0 or _lost_left > 0.0
	_name.text = "Run lost" if _lost_left > 0.0 else last


## The outlines of a vehicle on the ground: [pose, half its width and length], the trailer apart.
static func outlines(v: TrafficVehicle) -> Array:
	var parts: Array = [[Transform3D(v.basis, v.position), Vector2(v.size.x, v.size.z) * 0.5]]
	if v.trailer != null:
		var middle: float = v.hitch.z - Traffic.OVER_HITCH + v.trailer.length * 0.5
		parts.append([Transform3D(v.trailer_basis, v.trailer_position + v.trailer_basis.z * middle),
				Vector2(v.trailer.width, v.trailer.length) * 0.5])
	return parts


## Metres between two outlines seen from above; 0 when they overlap.
static func between(a: Transform3D, half_a: Vector2, b: Transform3D, half_b: Vector2) -> float:
	if absf(a.origin.y - b.origin.y) > 4.0:
		return INF
	var one: PackedVector2Array = _corners(a, half_a)
	var two: PackedVector2Array = _corners(b, half_b)
	if Geometry2D.is_point_in_polygon(one[0], two) or Geometry2D.is_point_in_polygon(two[0], one):
		return 0.0
	var least: float = INF
	for i: int in 4:
		for k: int in 4:
			var ends: PackedVector2Array = Geometry2D.get_closest_points_between_segments(
					one[i], one[(i + 1) % 4], two[k], two[(k + 1) % 4])
			least = minf(least, ends[0].distance_to(ends[1]))
	return least


static func _corners(pose: Transform3D, half: Vector2) -> PackedVector2Array:
	var at := Vector2(pose.origin.x, pose.origin.z)
	var x: Vector2 = Vector2(pose.basis.x.x, pose.basis.x.z).normalized() * half.x
	var z: Vector2 = Vector2(pose.basis.z.x, pose.basis.z.z).normalized() * half.y
	return [at + x + z, at + x - z, at - x - z, at - x + z]
