class_name RacingLine
extends RefCounted
## The path a rival follows, sampled about every metre from a Curve3D and the ground under it,
## and the speeds that are sensible along it. The ground is any object with height_at, normal_at
## and surface_at. Speeds depend on who is riding what, so the line only computes them on request.

const GRAVITY: float = 9.8
const BACK_SEARCH: float = 5.0 ## m searched behind the last progress
const FRONT_SEARCH: float = 10.0 ## m searched ahead of it
const CURVE_HALF: int = 3 ## samples either side used to measure curvature
const LIP_DROP: float = 0.11 ## rise per metre lost within a few metres that makes a jump lip
const MIN_SPEED: float = 2.5


## What one rider on one bike can do, for speed_profile().
class Limits extends RefCounted:
	var lateral_use: float = 0.6 ## share of the surface's grip used to corner
	var brake_use: float = 0.55 ## share used to brake
	var drive_use: float = 0.55 ## share used to accelerate
	var grip: float = 1.0 ## the tyres' own factor
	var surface_grip: Dictionary = {} ## surface id -> factor, as in BikeSpec
	var power_per_kg: float = 100.0 ## W/kg at the wheel
	var drag_per_kg: float = 0.0015 ## drag force over mass and speed squared
	var top_speed: float = 40.0 ## m/s
	var landing_speed: float = 3.5 ## m/s into the ground a jump may end with


var ground: Object
var closed: bool = false
var length: float = 0.0
var spacing: float = 1.0
var count: int = 0

var _points: PackedVector3Array = PackedVector3Array()
var _headings: PackedFloat32Array = PackedFloat32Array() ## 0 = -Z, positive to the right
var _curvature: PackedFloat32Array = PackedFloat32Array() ## 1/m, positive turns right
var _slope: PackedFloat32Array = PackedFloat32Array() ## rise per metre of travel
var _grip: PackedFloat32Array = PackedFloat32Array()
var _surface_ids: Array[StringName] = []
var _marks: Array[Vector3] = [] ## from, to, speed
var _caps: Array[Vector3] = [] ## the same, for set_speed_cap


func _init(curve: Curve3D, p_ground: Object, p_closed: bool = false) -> void:
	ground = p_ground
	closed = p_closed
	length = curve.get_baked_length()
	var cells: int = maxi(roundi(length), 2)
	spacing = length / cells
	count = cells if closed else cells + 1
	_points.resize(count)
	for i: int in count:
		var at: Vector3 = curve.sample_baked(i * spacing, true)
		at.y = ground.call(&"height_at", at)
		_points[i] = at
		var surface: SurfaceSpec = ground.call(&"surface_at", at)
		_surface_ids.append(surface.id)
		_grip.append(surface.grip)
	_headings.resize(count)
	_slope.resize(count)
	_curvature.resize(count)
	for i: int in count:
		var a: Vector3 = _points[_wrap(i - 1)]
		var b: Vector3 = _points[_wrap(i + 1)]
		var run: float = Vector2(b.x - a.x, b.z - a.z).length()
		_headings[i] = atan2(b.x - a.x, a.z - b.z)
		_slope[i] = (b.y - a.y) / maxf(run, 0.1)
	for i: int in count:
		var before: int = _wrap(i - CURVE_HALF)
		var after: int = _wrap(i + CURVE_HALF)
		var span: float = 2.0 * CURVE_HALF * spacing
		if not closed:
			span = maxf(after - before, 1) * spacing
		_curvature[i] = wrapf(_headings[after] - _headings[before], -PI, PI) / span


## Progress of the point of the line nearest to a position. With a hint (the last answer) only the
## line around it is searched, so two legs of a hairpin can never be mistaken for each other.
func nearest(position: Vector3, hint: float = -1.0) -> float:
	var first: int = 0
	var last: int = count - 1
	if hint >= 0.0:
		first = floori((hint - BACK_SEARCH) / spacing)
		last = ceili((hint + FRONT_SEARCH) / spacing)
		if not closed:
			first = maxi(first, 0)
			last = mini(last, count - 1)
	var best: int = first
	var best_distance: float = INF
	for i: int in range(first, last + 1):
		var p: Vector3 = _points[posmod(i, count) if closed else i]
		var dx: float = position.x - p.x
		var dz: float = position.z - p.z
		var d: float = dx * dx + dz * dz
		if d < best_distance:
			best_distance = d
			best = i
	# Between the samples: project on to the segment either side.
	var result: float = best * spacing
	var closest: float = INF
	for from: int in [best - 1, best]:
		if not closed and (from < 0 or from >= count - 1):
			continue
		var a: Vector3 = _points[posmod(from, count)]
		var b: Vector3 = _points[posmod(from + 1, count)]
		var ab := Vector2(b.x - a.x, b.z - a.z)
		var ap := Vector2(position.x - a.x, position.z - a.z)
		var t: float = clampf(ap.dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		var miss: float = (ap - ab * t).length_squared()
		if miss < closest:
			closest = miss
			result = (from + t) * spacing
	return fposmod(result, length) if closed else clampf(result, 0.0, length)


func point_at(progress: float) -> Vector3:
	var f: float = _index(progress)
	var i: int = int(f)
	return _points[i].lerp(_points[_wrap(i + 1)], f - i)


func heading_at(progress: float) -> float:
	var f: float = _index(progress)
	var i: int = int(f)
	return lerp_angle(_headings[i], _headings[_wrap(i + 1)], f - i)


## Unit direction of travel, level.
func direction_at(progress: float) -> Vector3:
	var heading: float = heading_at(progress)
	return Vector3(sin(heading), 0.0, -cos(heading))


func curvature_at(progress: float) -> float:
	return _sample(_curvature, progress)


func slope_at(progress: float) -> float:
	return _sample(_slope, progress)


func grip_at(progress: float) -> float:
	return _grip[int(_index(progress))]


## Sideways distance of a position from the line at a progress, right positive.
func offset_at(position: Vector3, progress: float) -> float:
	var heading: float = heading_at(progress)
	var p: Vector3 = point_at(progress)
	return (position.x - p.x) * cos(heading) + (position.z - p.z) * sin(heading)


## Sets the speed between two progresses by hand, in place of the computed limit. Braking for it
## is still worked out.
func set_speed_mark(from: float, to: float, speed: float) -> void:
	_marks.append(Vector3(from, to, speed))


## No faster than this between two progresses, whatever else allows it.
func set_speed_cap(from: float, to: float, speed: float) -> void:
	_caps.append(Vector3(from, to, speed))


## Target speed at every sample.
func speed_profile(limits: Limits) -> PackedFloat32Array:
	var speeds := PackedFloat32Array()
	speeds.resize(count)
	var grips := PackedFloat32Array()
	grips.resize(count)
	for i: int in count:
		grips[i] = _grip[i] * limits.grip * float(limits.surface_grip.get(_surface_ids[i], 1.0))
		var bend: float = absf(_curvature[i])
		var corner: float = sqrt(GRAVITY * grips[i] * limits.lateral_use / maxf(bend, 0.0001))
		speeds[i] = clampf(corner, MIN_SPEED, limits.top_speed)
	for lip: int in lips():
		speeds[lip] = minf(speeds[lip], _jump_speed(lip, speeds[lip], limits.landing_speed))
	for mark: Vector3 in _marks:
		for i: int in range(maxi(floori(mark.x / spacing), 0), mini(ceili(mark.y / spacing) + 1, count)):
			speeds[i] = mark.z

	for cap: Vector3 in _caps:
		for i: int in range(maxi(floori(cap.x / spacing), 0), mini(ceili(cap.y / spacing) + 1, count)):
			speeds[i] = minf(speeds[i], cap.z)

	var rounds: int = 2 if closed else 1
	# Backwards: brake early enough for what is coming, on this slope and surface.
	for n: int in range(count * rounds - 1, -1, -1):
		var i: int = n % count
		var j: int = _wrap(i + 1)
		if j == i:
			continue
		var next: float = speeds[j]
		var total: float = GRAVITY * grips[i] * limits.brake_use
		# Cornering has first call on the grip.
		var turning: float = next * next * absf(_curvature[j])
		var left: float = sqrt(maxf(total * total - turning * turning, 0.12 * total * total))
		# Braking downhill is trusted less: what gravity takes away is certain, the grip is not.
		var fall: float = GRAVITY * _slope[i] / sqrt(1.0 + _slope[i] * _slope[i])
		var decel: float = maxf(left * (0.8 if fall < 0.0 else 1.0) + fall, 0.3)
		speeds[i] = minf(speeds[i], sqrt(next * next + 2.0 * decel * spacing))
	# Forwards: no faster than the bike can get there.
	for n: int in count * rounds:
		var i: int = n % count
		var j: int = _wrap(i + 1)
		if j == i:
			continue
		var now: float = speeds[i]
		var drive: float = minf(GRAVITY * grips[i] * limits.drive_use, limits.power_per_kg / maxf(now, 3.0))
		var accel: float = drive - limits.drag_per_kg * now * now \
				- GRAVITY * _slope[i] / sqrt(1.0 + _slope[i] * _slope[i])
		speeds[j] = minf(speeds[j], sqrt(now * now + 2.0 * maxf(accel, 0.4) * spacing))
	return speeds


func speed_at(profile: PackedFloat32Array, progress: float) -> float:
	return _sample(profile, progress)


## Samples where the ground falls away so sharply that a fast bike takes off.
func lips() -> PackedInt32Array:
	var found := PackedInt32Array()
	var best: int = -1
	var best_drop: float = 0.0
	for i: int in range(3, count - 3):
		var before: float = (_points[i].y - _points[i - 3].y) / (3.0 * spacing)
		var after: float = (_points[i + 3].y - _points[i].y) / (3.0 * spacing)
		var drop: float = before - after
		if drop > LIP_DROP and before > 0.04:
			if drop > best_drop:
				best_drop = drop
				best = i
		elif best >= 0:
			found.append(best)
			best = -1
			best_drop = 0.0
	return found


## The fastest speed at a lip whose flight ends gently enough: in practice on a downslope, or short.
func _jump_speed(lip: int, most: float, landing: float) -> float:
	var take_off: float = (_points[lip].y - _points[lip - 2].y) / (2.0 * spacing)
	var speed: float = most
	while speed > 5.0:
		if _impact(lip, take_off, speed) <= landing:
			return speed
		speed -= 0.5
	return speed


## Speed into the ground at the end of the flight that starts at a lip.
func _impact(lip: int, take_off: float, speed: float) -> float:
	var forward: float = speed / sqrt(1.0 + take_off * take_off)
	for k: int in range(1, 150):
		if lip + k + 1 >= count and not closed:
			return 0.0
		var x: float = k * spacing
		var fall: float = GRAVITY * x / (forward * forward)
		var height: float = _points[lip].y + take_off * x - 0.5 * fall * x
		var j: int = _wrap(lip + k)
		if height <= _points[j].y:
			if k <= 2:
				return 0.0
			var land: float = _slope[j]
			return forward * maxf(land - (take_off - fall), 0.0) / sqrt(1.0 + land * land)
	return INF


func _wrap(i: int) -> int:
	return posmod(i, count) if closed else clampi(i, 0, count - 1)


func _index(progress: float) -> float:
	var f: float = progress / spacing
	return fposmod(f, count) if closed else clampf(f, 0.0, count - 1.001)


func _sample(values: PackedFloat32Array, progress: float) -> float:
	var f: float = _index(progress)
	var i: int = int(f)
	return lerpf(values[i], values[_wrap(i + 1)], f - i)
