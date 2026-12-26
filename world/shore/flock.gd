class_name Flock
extends MultiMeshInstance3D
## Birds of one kind that belong together. They feed, swim or sit at their places, go up one after the other
## when somebody comes too near, circle over the water, and settle again when it is quiet.

const SEEN: float = 700.0 ## m
## near: m at which they go up; wade: how deep they may stand; swim: they float; up: m they circle at.
const WAYS: Dictionary = {
	&"flamingo": {"near": 34.0, "wade": [-0.12, 0.36], "up": 22.0, "ring": 85.0},
	&"pelican": {"near": 26.0, "wade": [0.7, 3.0], "swim": true, "up": 34.0, "ring": 95.0},
	&"cormorant": {"near": 20.0, "wade": [0.0, 9.0], "up": 12.0, "ring": 70.0},
	&"fish_eagle": {"near": 16.0, "wade": [0.0, 9.0], "up": 26.0, "ring": 60.0},
	&"egret": {"near": 14.0, "wade": [-1.2, 0.2], "up": 9.0, "ring": 40.0},
}

class Bird extends RefCounted:
	var spot: Vector3 ## where it belongs
	var at: Vector3
	var speed := Vector3.ZERO
	var yaw: float = 0.0
	var own: float = 0.0 ## 0 to 1, its own moment
	var fly: float = 0.0
	var wait: float = -1.0 ## s until it goes up or comes down, negative: nothing planned
	var up: bool = false
	var size: float = 1.0

var kind: StringName
var birds: Array[Bird] = []
var level: float = 0.0 ## of the water
var middle := Vector3.ZERO ## what they circle round
var always_up: bool = false
var airborne: bool = false

var _quiet: float = 0.0 ## s since somebody was near
var _turn: float = 0.0
var _next: int = 0


func setup(p_kind: StringName, spots: PackedVector3Array, p_level: float, p_middle: Vector3, p_seed: int, air: bool = false) -> void:
	kind = p_kind
	level = p_level
	middle = p_middle
	always_up = air
	var rng := RandomNumberGenerator.new()
	rng.seed = p_seed
	_turn = rng.randf() * TAU
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = ShoreMeshes.bird(kind)
	multimesh.instance_count = spots.size()
	var facing: float = rng.randf() * TAU
	var box := AABB(p_middle, Vector3.ZERO)
	for spot: Vector3 in spots:
		var bird := Bird.new()
		bird.spot = spot
		bird.at = spot
		bird.own = rng.randf()
		bird.yaw = facing + rng.randfn(0.0, 0.9)
		bird.size = rng.randf_range(0.9, 1.1)
		if air:
			bird.at = _ring(bird, 0.0)
			bird.up = true
			bird.fly = 1.0
			airborne = true
		birds.append(bird)
		box = box.expand(spot)
		_place(birds.size() - 1)
	# They fly out of the box they stand in.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	custom_aabb = box.grow(float(WAYS[kind]["ring"]) + 40.0)
	visibility_range_end = SEEN
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


## visitors: {at, speed, on_foot} as ParkLife has them.
func step(delta: float, visitors: Array, eye: Vector3) -> void:
	if birds.is_empty() or eye.distance_to(birds[0].spot) > SEEN + 100.0:
		return
	var rules: Dictionary = WAYS[kind]
	if not always_up:
		_quiet += delta
		var reach: float = rules["near"]
		for visitor: Dictionary in visitors:
			var fast: float = clampf(float(visitor["speed"]) / 25.0, 0.0, 1.0) * 0.6
			for n: int in range(0, birds.size(), maxi(birds.size() / 12, 1)):
				if birds[n].spot.distance_to(visitor["at"]) < reach * (1.0 + fast):
					_quiet = 0.0
					break
		if _quiet == 0.0 and not airborne:
			_scatter(true)
		elif airborne and _quiet > 14.0:
			_scatter(false)
	_turn += delta * float(ShoreMeshes.KINDS[kind]["speed"]) / float(rules["ring"])
	if airborne:
		var any: bool = false
		for n: int in birds.size():
			_fly(n, delta)
			any = any or birds[n].up or birds[n].fly > 0.0
		airborne = any
		return
	# On the ground a few of them move a little each frame.
	for i: int in mini(birds.size(), 6):
		_next = (_next + 1) % birds.size()
		_potter(birds[_next], delta * birds.size() / 6.0)
		_place(_next)


func _scatter(up: bool) -> void:
	airborne = true
	for bird: Bird in birds:
		if bird.up != up and bird.wait < 0.0:
			bird.wait = bird.own * (2.2 if up else 7.0)


## Where on the circle it belongs, some seconds ahead.
func _ring(bird: Bird, ahead: float) -> Vector3:
	var rules: Dictionary = WAYS[kind]
	var angle: float = _turn + ahead + (bird.own - 0.5) * 1.5
	var out: float = float(rules["ring"]) * (0.8 + 0.4 * fposmod(bird.own * 7.3, 1.0))
	var high: float = float(rules["up"]) * (3.0 if always_up else 1.0) * (0.8 + 0.5 * fposmod(bird.own * 3.7, 1.0))
	return Vector3(middle.x + cos(angle) * out, level + high, middle.z + sin(angle) * out)


func _fly(n: int, delta: float) -> void:
	var bird: Bird = birds[n]
	if bird.wait >= 0.0:
		bird.wait -= delta
		if bird.wait < 0.0:
			bird.up = not bird.up
			if bird.up:
				bird.speed = Vector3(-sin(bird.yaw), 0.35, -cos(bird.yaw)) * 2.0
	if not bird.up and bird.fly <= 0.0:
		return
	var pace: float = ShoreMeshes.KINDS[kind]["speed"]
	var to: Vector3 = (_ring(bird, 0.35) if bird.up else bird.spot + Vector3.UP * 0.05) - bird.at
	var left: float = to.length()
	if not bird.up:
		pace = clampf(left * 0.7, 1.6, pace)
		# In over the water, not straight down.
		to.y += clampf(Vector2(to.x, to.z).length() * 0.12, 0.0, 9.0)
	bird.speed = bird.speed.move_toward(to.normalized() * pace, delta * (9.0 if bird.up else 12.0))
	bird.at += bird.speed * delta
	bird.at.y = maxf(bird.at.y, minf(bird.spot.y, level + 0.02))
	bird.fly = move_toward(bird.fly, 1.0 if bird.up or left > 2.5 else 0.25, delta * 2.5)
	if not bird.up and left < 0.35:
		bird.at = bird.spot
		bird.fly = 0.0
		bird.speed = Vector3.ZERO
	elif Vector2(bird.speed.x, bird.speed.z).length() > 0.5:
		bird.yaw = lerp_angle(bird.yaw, atan2(-bird.speed.x, -bird.speed.z), minf(delta * 4.0, 1.0))
	_place(n)


## Small steps round the place it has, or a slow drift on the water.
func _potter(bird: Bird, delta: float) -> void:
	var rules: Dictionary = WAYS[kind]
	if kind == &"cormorant" or kind == &"fish_eagle":
		return
	bird.yaw += sin(Time.get_ticks_msec() * 0.0002 + bird.own * 40.0) * delta * 0.25
	var ahead := Vector3(-sin(bird.yaw), 0.0, -cos(bird.yaw)) * minf(delta, 0.5) * (0.22 if rules.has("swim") else 0.09)
	var next: Vector3 = bird.at + ahead
	if next.distance_to(bird.spot) < (5.0 if rules.has("swim") else 0.7):
		bird.at.x = next.x
		bird.at.z = next.z
	else:
		bird.yaw = lerp_angle(bird.yaw, atan2(bird.at.x - bird.spot.x, bird.at.z - bird.spot.z), 0.3)


func _place(n: int) -> void:
	var bird: Bird = birds[n]
	var basis := Basis(Vector3.UP, bird.yaw)
	if bird.fly > 0.5:
		basis = basis * Basis(Vector3.RIGHT, clampf(bird.speed.y * 0.05, -0.4, 0.4))
	multimesh.set_instance_transform(n, Transform3D(basis.scaled(Vector3.ONE * bird.size), bird.at))
	multimesh.set_instance_custom_data(n, Color(bird.own, bird.fly, 1.0 - bird.fly, float(ShoreMeshes.KINDS[kind]["beat"]) * (0.92 + bird.own * 0.16)))
