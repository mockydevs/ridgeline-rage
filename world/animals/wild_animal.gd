class_name WildAnimal
extends Node3D
## One lion, zebra, giraffe, wildebeest or buffalo. Its clip always plays at the speed it really covers ground, it turns only while
## it moves, and it gets down and up one pose at a time. Its owner gives orders and calls step().

## Per kind: body width m, turning radius m, the gaits from slowest to fastest, whether it can lie, size against the model's.
const KINDS: Dictionary = {
	"lion": {"width": 0.55, "radius": 1.2, "gaits": [&"walk", &"trot", &"run"], "lies": true},
	"lioness": {"width": 0.5, "radius": 1.1, "gaits": [&"walk", &"trot", &"run"], "lies": true},
	"zebra": {"width": 0.6, "radius": 1.6, "gaits": [&"walk", &"trot", &"gallop"], "lies": false},
	"giraffe": {"width": 0.9, "radius": 3.0, "gaits": [&"walk", &"trot", &"gallop"], "lies": false},
	"buffalo": {"width": 0.9, "radius": 2.2, "gaits": [&"walk", &"trot", &"gallop"], "lies": false},
	"wildebeest": {"width": 0.6, "radius": 1.6, "gaits": [&"walk", &"trot", &"gallop"], "lies": false},
	"cow": {"width": 0.75, "radius": 1.8, "gaits": [&"walk", &"trot", &"gallop"], "lies": false, "size": 0.78},
	"goat": {"width": 0.55, "radius": 1.2, "gaits": [&"walk", &"trot", &"gallop"], "lies": false, "size": 0.44},
	# An elephant never trots: it walks, or walks very fast.
	"elephant": {"width": 1.5, "radius": 3.2, "gaits": [&"walk", &"fast"], "lies": false},
	"elephant_bull": {"width": 1.8, "radius": 3.6, "gaits": [&"walk", &"fast"], "lies": false},
	"elephant_calf": {"width": 0.6, "radius": 1.6, "gaits": [&"walk", &"fast"], "lies": false, "size": 1.25},
}
const LEVELS: Dictionary = {&"sit": 1, &"lie": 2, &"yawn": 2, &"sleep": 3} ## others stand
const LEVEL_CLIPS: Array[StringName] = [&"idle", &"sit", &"lie", &"sleep"]
const ANIMATE_WITHIN: float = 140.0
const FULL_WITHIN: float = 30.0 ## m within which a moving animal's clip is renewed 60 times a second
const CLOSE_WITHIN: float = 12.0 ## m within which one that stays put has 30, its motion being slow
const HIDDEN_BEYOND: float = 420.0
const WATER_EDGE: float = 0.5 ## m the middle of the body stays out of a water circle
const HYSTERESIS: float = 1.08
const LOOK: float = 1.0 / 30.0 ## s between looks at the way ahead

static var _infos: Dictionary = {}

var kind: String
var map: RideMap
var waters: Array[Vector3] = [] ## circles as (x, z, radius)
var others: Array[WildAnimal] = [] ## whom it must not walk through
var cars := PackedVector2Array()
var spot := Vector2.ZERO ## on the ground, world x and z
var yaw: float = 0.0 ## 0 looks along -Z
var speed: float = 0.0 ## m/s along its own heading, negative when backing
var gait: StringName = &"walk" ## the fastest it may use on this order
var moving: bool = false ## it has somewhere to go
var clip: StringName = &"idle" ## the clip now playing or being faded in
var ratio: float = 1.0 ## the player's speed scale
var scaled: float = 1.0 ## size against the model's
var keen: float = 1.0 ## its own share of every pace
var length: float = 1.6
var width: float = 0.5
var player: AnimationPlayer
var model: Node3D
var blocked: float = 0.0 ## s it has been unable to go on

var _speeds: Dictionary = {} ## m/s each gait is made for, at this size
var _radius: float = 1.2
var _to := Vector2.ZERO
var _arrive: float = 0.6
var _brake: float = 0.0 ## m/s2 towards the goal, 0 for the gait's own
var _rest: StringName = &"idle"
var _fade: float = 0.0 ## s left of a change of pose
var _back: float = 0.0 ## m still to step backwards
var _normal := Vector3.UP
var _sampled := Vector2(INF, INF)
var _slope := Vector3.UP
var _read := Vector2.ZERO
var _waited: float = 0.0
var _tries: int = 0
var _rng := RandomNumberGenerator.new()
var _due: float = 0.0 ## s of animation not yet shown
var _look: float = 0.0 ## s until it looks again at what is in the way
var _aim: float = 0.0 ## the heading it is making for
var _cap: float = 0.0 ## the speed that leaves room to stop


static func info_of(p_kind: String) -> Dictionary:
	if not _infos.has(p_kind):
		_infos[p_kind] = AnimalModel.info(p_kind)
	return _infos[p_kind]


static func make(p_kind: String, coat: int, p_seed: int) -> WildAnimal:
	var animal := WildAnimal.new()
	animal._build(p_kind, coat, p_seed)
	return animal


func _build(p_kind: String, coat: int, p_seed: int) -> void:
	kind = p_kind
	_rng.seed = p_seed
	var info: Dictionary = info_of(kind)
	var traits: Dictionary = KINDS[kind]
	scaled = _rng.randf_range(0.94, 1.06) * float(traits.get("size", 1.0))
	keen = _rng.randf_range(0.94, 1.06)
	length = float(info["sizes"]["body_length"]) * scaled
	width = float(traits["width"]) * scaled
	_radius = float(traits["radius"])
	for name_: String in info["clips"]:
		_speeds[StringName(name_)] = float(info["clips"][name_]["speed"]) * scaled
	model = AnimalModel.make(kind, coat)
	model.scale = Vector3.ONE * scaled
	add_child(model)
	player = model.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL


## Sets it down as it is found, without any fading.
func place(p_map: RideMap, at: Vector2, p_yaw: float, pose: StringName) -> void:
	map = p_map
	spot = at
	yaw = p_yaw
	_rest = pose
	clip = pose
	_due = _rng.randf() / 30.0  # so that they are not all renewed in the same step
	player.play(pose)
	player.seek(_rng.randf() * player.current_animation_length, true)
	ratio = keen
	player.speed_scale = ratio
	_sampled = Vector2(INF, INF)
	_stand_on_ground(1.0)


## How far down it is: 0 standing, 1 sitting, 2 lying, 3 asleep.
func level() -> int:
	return LEVELS.get(clip, 0)


## The ground speed the clip now playing is made for, 0 for a pose.
func clip_speed() -> float:
	return _speeds.get(clip, 0.0)


## The gait it has for one that is asked for: its fastest where it has no such.
func _own(asked: StringName) -> StringName:
	return asked if _speeds.has(asked) else KINDS[kind]["gaits"][-1]


func pace(of_gait: StringName) -> float:
	return float(_speeds[_own(of_gait)]) * keen


func forward() -> Vector2:
	return Vector2(-sin(yaw), -cos(yaw))


## rad/s it can turn at a speed: nothing at all while it stands.
func turn_limit(at_speed: float) -> float:
	var v: float = absf(at_speed)
	return minf(minf(v / _radius, 6.0 / maxf(v, 0.1)), 1.6)


func go(to: Vector2, p_gait: StringName, arrive: float = 0.6, brake: float = 0.0) -> void:
	if not moving or to.distance_to(_to) > 1.0:
		_waited = 0.0
		_tries = 0
	_to = to
	_rest = &"idle"
	_look = 0.0
	gait = _own(p_gait)
	_arrive = arrive
	_brake = brake
	_back = 0.0
	moving = true


func goal() -> Vector2:
	return _to


func back(metres: float) -> void:
	_rest = &"idle"
	_back = metres
	moving = false


func backing() -> bool:
	return _back > 0.0


## Stops (from a walk or a run) and takes up a pose.
func rest(pose: StringName) -> void:
	_rest = pose if KINDS[kind]["lies"] or not LEVELS.has(pose) else &"idle"
	moving = false


func posing() -> StringName:
	return _rest


## One step of movement and, for one near enough to be seen, of its clip. eye is how far the camera is.
func step(delta: float, eye: float) -> void:
	_fade = maxf(_fade - delta, 0.0)
	var wanted: float = 0.0
	var accel: float = 1.5 if gait == &"walk" or gait == &"stalk" else 5.0
	var brake: float = accel
	if _back > 0.0:
		if level() > 0:
			_settle(&"idle")
		else:
			wanted = -float(_speeds[&"walk"]) * 0.8 if _back > 0.15 else 0.0
			if wanted == 0.0 and speed == 0.0:
				_back = 0.0
	elif moving:
		if level() > 0 or (speed == 0.0 and _fade > 0.45):
			_settle(&"idle")
		else:
			wanted = _steer(delta, accel)
			brake = maxf(_brake, accel)
	speed = move_toward(speed, wanted, (accel if absf(wanted) > absf(speed) else brake) * delta)
	if speed != 0.0:
		_travel(delta)
	if speed != 0.0:
		_stride()
	else:
		if _is_gait(clip):
			_play(_rest if level() == LEVELS.get(_rest, 0) else &"idle", _rng.randf_range(0.35, 0.6), true)
		if not moving and _back <= 0.0:
			_settle(_rest)
		ratio = keen
	player.speed_scale = ratio
	_stand_on_ground(delta)
	_animate(delta, eye)


func _is_gait(of: StringName) -> bool:
	return float(_speeds.get(of, 0.0)) > 0.0


## Turns towards the goal, round whatever is in the way, and says how fast to go.
func _steer(delta: float, accel: float) -> float:
	var away: Vector2 = _to - spot
	var far: float = away.length()
	if far <= _arrive:
		if absf(speed) < 0.35:
			moving = false
			speed = 0.0
		return 0.0
	_waited += delta
	var top: float = pace(gait)
	if _waited > 25.0 + 3.0 * far / top:
		moving = false
		return 0.0
	_look -= delta
	if _look <= 0.0:
		_look += LOOK
		_look_ahead(away, far, accel)
	var most: float = turn_limit(speed) * delta
	yaw = wrapf(yaw + clampf(angle_difference(yaw, _aim), -most, most), -PI, PI)
	return minf(minf(top, _cap), sqrt(2.0 * maxf(_brake, accel) * (far - _arrive)) + 0.3)


func _look_ahead(away: Vector2, far: float, accel: float) -> void:
	var ahead: Vector2 = forward()
	var right := Vector2(-ahead.y, ahead.x)
	var error: float = angle_difference(yaw, atan2(-away.x, -away.y))
	# A goal inside the turning circle would be orbited for ever: go straight until it is clear.
	var side: float = -signf(error)
	if far < 2.2 * _radius and absf(error) > 1.0 and (spot + right * side * _radius).distance_to(_to) < _radius - _arrive * 0.5:
		error = 0.0
	var limit: float = INF
	if absf(error) > 1.2:
		limit = minf(limit, pace(&"walk"))
	var look: float = 3.0 + absf(speed) * 1.2
	var push: float = 0.0
	for other: WildAnimal in others:
		if other == self:
			continue
		var rel: Vector2 = other.spot - spot
		var on: float = rel.dot(ahead)
		var across: float = rel.dot(right)
		var room: float = (width + other.width) * 0.5 + 0.7
		if on < -0.3 or on > look + room or absf(across) > room + 0.3:
			continue
		var near: float = clampf(1.0 - (on - room) / look, 0.0, 1.0)
		push += (1.0 if across >= 0.0 else -1.0) * near * 1.1  # yaw grows to the left
		if on > 0.0 and absf(across) < room:
			var theirs: float = maxf(other.forward().dot(ahead) * other.speed, 0.0)
			limit = minf(limit, sqrt(2.0 * accel * maxf(on - room - length * 0.5, 0.0)) + theirs + 0.35)
	for car: Vector2 in cars:
		var rel: Vector2 = car - spot
		var on: float = rel.dot(ahead)
		if on > 0.0 and on < look + 2.0 and absf(rel.dot(right)) < 2.6 and absf(error) < 1.4:
			push += (1.0 if rel.dot(right) >= 0.0 else -1.0) * 1.2
	for water: Vector3 in waters:
		var rel: Vector2 = Vector2(water.x, water.y) - spot
		var on: float = rel.dot(ahead)
		var keep: float = water.z + WATER_EDGE + 1.0
		if on > 0.0 and on < look + keep and absf(rel.dot(right)) < keep and _to.distance_to(Vector2(water.x, water.y)) > water.z:
			if rel.length() < look + keep and far > rel.length() - water.z:
				push += (1.0 if rel.dot(right) >= 0.0 else -1.0) * 1.3
	error += clampf(push, -1.6, 1.6)
	# With the goal dead behind, it keeps to the side it has begun to turn to.
	var turning: float = angle_difference(yaw, _aim)
	if absf(error) > 2.4 and absf(turning) > 0.05:
		error = absf(wrapf(error, -PI, PI)) * signf(turning)
	error = clampf(error, -2.8, 2.8)
	_aim = wrapf(yaw + error, -PI, PI)
	# Slower than this the walk looks wrong; whoever is too close is stopped by the step itself.
	_cap = limit if gait == &"stalk" else maxf(limit, float(_speeds[&"walk"]) * 0.8)


func _travel(delta: float) -> void:
	var next: Vector2 = spot + forward() * speed * delta * _normal.y
	if _barred(next):
		speed = 0.0
		blocked += delta
		if moving and _back <= 0.0:
			_tries += 1
			if _tries > 4:
				moving = false
			else:
				_back = 1.0
		else:
			_back = 0.0
		return
	blocked = 0.0
	spot = next
	if _back > 0.0:
		var done: float = absf(speed) * delta
		_back = maxf(_back - done, 0.001)
		# Backing out of a jam, it swings so as to come at it from another side.
		if moving:
			yaw = wrapf(yaw + turn_limit(speed) * delta, -PI, PI)


## Whether a step would take it into somebody, into water or off the map.
func _barred(next: Vector2) -> bool:
	for other: WildAnimal in others:
		if other == self:
			continue
		var near: float = (width + other.width) * 0.5
		var reach: float = near + (length + other.length) * 0.3
		if other.spot.distance_squared_to(next) > reach * reach:
			continue
		var now: float = gap_to(other, spot)
		var then: float = gap_to(other, next)
		if then < near and then < now:
			return true
	for water: Vector3 in waters:
		var centre := Vector2(water.x, water.y)
		var then: float = next.distance_to(centre)
		if then < water.z + WATER_EDGE and then < spot.distance_to(centre):
			return true
	return not map.inside(Vector3(next.x, 0.0, next.y), 60.0) and next.length_squared() > spot.length_squared()


## Between the two backbones, seen from above, were this one at `at`.
func gap_to(other: WildAnimal, at: Vector2) -> float:
	var a: Vector2 = forward() * length * 0.3
	var b: Vector2 = other.forward() * other.length * 0.3
	if Geometry2D.segment_intersects_segment(at - a, at + a, other.spot - b, other.spot + b) != null:
		return 0.0
	var pairs: PackedVector2Array = Geometry2D.get_closest_points_between_segments(at - a, at + a, other.spot - b, other.spot + b)
	return pairs[0].distance_to(pairs[1])


## The gait that suits the speed, with a margin so it does not flicker between two.
func _stride() -> void:
	var next: StringName = clip
	var list: Array = [&"stalk"] if gait == &"stalk" and absf(speed) < 0.8 else KINDS[kind]["gaits"]
	if not list.has(next):
		next = list[0]
	var at: int = list.find(next)
	var v: float = absf(speed)
	while at < list.size() - 1 and list[at] != gait and v > sqrt(float(_speeds[list[at]]) * float(_speeds[list[at + 1]])) * HYSTERESIS:
		at += 1
	while at > 0 and v < sqrt(float(_speeds[list[at]]) * float(_speeds[list[at - 1]])) / HYSTERESIS:
		at -= 1
	next = list[at]
	ratio = speed / float(_speeds[next])
	if next != clip:
		var from_gait: bool = _is_gait(clip)
		# From one gait to another the legs keep their place in the stride.
		var phase: float = _rng.randf()
		if from_gait and player.current_animation != "":
			phase = player.current_animation_position / player.current_animation_length
		_play(next, _rng.randf_range(0.35, 0.6), false)
		player.seek(phase * player.current_animation_length, false)


## Works towards a pose, down or up one stage at a time.
func _settle(pose: StringName) -> void:
	if clip == pose or _fade > 0.0 and LEVELS.get(pose, 0) != level():
		return
	var now: int = level()
	var then: int = LEVELS.get(pose, 0)
	if now == then:
		var slow: bool = now > 0
		_play(pose, _rng.randf_range(0.9, 1.4) if slow else _rng.randf_range(0.35, 0.6), true)
		return
	var next: int = now + signi(then - now)
	var fade: float = _rng.randf_range(0.9, 1.4)
	_play(pose if next == then else LEVEL_CLIPS[next], fade, true)
	_fade = fade + (0.0 if next == then else _rng.randf_range(0.1, 0.5))


func _play(next: StringName, fade: float, anywhere: bool) -> void:
	clip = next
	player.play(next, fade)
	if anywhere and next != &"roar" and next != &"yawn":
		player.seek(_rng.randf() * player.current_animation_length, false)


func _animate(delta: float, eye: float) -> void:
	_due += delta
	if eye > HIDDEN_BEYOND:
		_due = 0.0
		return
	var every: float = 0.1
	if eye <= ANIMATE_WITHIN:
		if speed == 0.0 and _fade <= 0.0:
			every = 1.0 / 30.0 if eye <= CLOSE_WITHIN else 1.0 / 15.0
		else:
			every = 1.0 / 60.0 if eye <= FULL_WITHIN else 1.0 / 30.0
	if _due >= every - 0.001:
		player.advance(_due)
		_due = 0.0


func _stand_on_ground(delta: float) -> void:
	visible = true
	if spot == _sampled and delta < 1.0:
		return
	var ahead: Vector2 = forward()
	var at := Vector3(spot.x, 0.0, spot.y)
	at.y = map.height_at(at)
	# The slope changes slowly: it is read again only every few hand's breadths.
	if delta >= 1.0 or spot.distance_squared_to(_read) > 0.06:
		var half := Vector3(ahead.x, 0.0, ahead.y) * length * 0.3
		_slope = (map.normal_at(at + half) + map.normal_at(at - half)).normalized()
		_read = spot
	_normal = _slope if delta >= 1.0 else _normal.slerp(_slope, 1.0 - exp(-6.0 * delta)).normalized()
	_sampled = spot
	var right: Vector3 = Vector3(-ahead.y, 0.0, ahead.x)
	right = (right - _normal * right.dot(_normal)).normalized()
	transform = Transform3D(Basis(right, _normal, right.cross(_normal)), at)
