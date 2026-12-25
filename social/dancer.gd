class_name Dancer
extends Poser
## Somebody who dances: weight from foot to foot on every beat, hips and shoulders against each
## other, arms that change what they do every eight beats. Alone, or `with` another one.

const STYLES: int = 6 ## sway, hands up, one hand up, shuffle, clap, a hand on the hip
const APART: float = 0.86 ## m between two who dance together

var beat: Callable ## () -> beats since the music began, with the part of the beat
var style: int = 0
var energy: float = 0.8 ## 0 hardly moves, 1.3 gives it everything
var with: Dancer
var life: FaceLife

var _hands: Array[Vector3] = [Vector3.INF, Vector3.INF]
var _fidgets: bool = false ## what they were allowed before the dance
var _lively: float = 0.8
var _waited: float = randf() * 0.03 ## s since the last pose; not all in the same frame
var _late: float = 0.0 ## beats this one is behind the music; nobody is exactly on it


static func of(who: Person, music: Callable, number: int) -> Dancer:
	var dancer := Dancer.new()
	dancer.setup(who)
	dancer.beat = music
	dancer.style = number % STYLES
	dancer.energy = 0.65 + 0.12 * (number * 7 % 5)
	dancer._late = 0.05 * (number * 3 % 4)
	dancer.life = FaceLife.of(who)
	# Nobody scratches their neck in the middle of a dance.
	dancer._fidgets = who.motion.pastime.allowed
	who.motion.pastime.allowed = false
	return dancer


## Where the two stand opposite each other, hand in hand.
static func couple(a: Dancer, b: Dancer) -> void:
	a.with = b
	b.with = a
	b._late = a._late


func _exit_tree() -> void:
	if is_instance_valid(person) and person.motion != null:
		person.motion.pastime.allowed = _fidgets


func let_go() -> void:
	if with != null:
		with.with = null
	with = null


## Close by, every frame; further off, or behind whoever looks, a few times a second are enough.
func _process(delta: float) -> void:
	if not on:
		return
	_waited += delta
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera != null and with == null:
		var off: Vector3 = person.global_position - camera.global_position
		var away: float = off.length()
		var wait: float = 0.0 if away < 7.0 else (0.03 if away < 18.0 else (0.05 if away < 45.0 else 0.12))
		if away > 3.0 and off.dot(-camera.global_basis.z) < 0.0:
			wait = 0.25
		if _waited < wait or wait > 0.0 and not Person.takes_turn(_waited, wait, delta):
			return
	_whole.clear()
	_pose(minf(_waited, 0.05))
	_waited = 0.0


func _pose(delta: float) -> void:
	var now: float = float(beat.call()) - _late
	_lively = lerpf(_lively, energy, 1.0 - exp(-3.0 * delta))
	var much: float = _lively
	# Opposite each other, one goes left while the other goes right: the same way in the room.
	var mirror: float = mirror_of()
	var swing: float = sin(PI * now) * mirror
	var down: float = pow(0.5 + 0.5 * cos(TAU * now), 1.5)
	var phrase: int = floori(now / 8.0)
	var does: int = posmod(style + phrase, STYLES)
	life.smile = 0.55 + 0.25 * sin(now * 0.31 + style)
	var rest: Vector3 = hips_at_rest()
	var hips := Basis.from_euler(Vector3(0.05 * much, 0.16 * swing * much, -0.13 * swing * much))
	place_hips(rest + Vector3(0.065 * swing * much, -0.035 - 0.045 * down * much, 0.02), hips)
	# The back takes the hips' tilt out again, and the shoulders turn against them.
	var parts: Array[String] = ["Spine", "Chest", "UpperChest"]
	for n: int in 3:
		var share: float = (n + 1) / 3.0
		turn(parts[n], Basis.from_euler(Vector3(-0.05 * much - 0.05 * down * much * share, lerpf(0.16, -0.20, share) * swing * much, lerpf(-0.13, 0.07, share) * swing * much)))
	var nod: float = -0.10 * down * much
	turn("Neck", Basis.from_euler(Vector3(nod * 0.5, -0.08 * swing * much, 0.03 * swing)))
	turn("Head", Basis.from_euler(Vector3(nod, 0.04 * swing * much + 0.12 * sin(now * 0.37) * float(with == null), 0.06 * swing * much)))
	for n: int in 2:
		_step(n, swing, now, much)
		_arm(n, does, swing, down, much, delta, now)


## The foot without weight comes in and taps.
func _step(n: int, swing: float, _now: float, much: float) -> void:
	var out: float = n * 2.0 - 1.0
	var names: Array = Person.LIMBS[n]
	var free: float = smoothstep(0.15, 0.95, -swing * out)
	var ankle: Vector3 = (_rest[names[2]][2] as Transform3D).origin
	var to: Vector3 = ankle + Vector3(out * (0.055 - 0.05 * free * much), 0.05 * sin(PI * free) * much + 0.030 * free * much, -0.05 * free * much)
	reach(names, to, Vector3(out * 0.18, 0.0, -1.0))
	var heel := Basis(Vector3.UP, -out * 0.16) * Basis(Vector3.RIGHT, -0.38 * free * much)
	turn(names[2], heel)
	turn(names[3], Basis(Vector3.UP, -out * 0.16) * Basis(Vector3.RIGHT, -0.05 * free))


func _arm(n: int, does: int, swing: float, down: float, much: float, delta: float, now: float) -> void:
	var out: float = n * 2.0 - 1.0
	var names: Array = Person.LIMBS[n].slice(4)
	turn_with(["LeftShoulder", "RightShoulder"][n])
	turn_with(names[0])
	var shoulder: Vector3 = at(names[0])
	var to: Vector3
	var fingers: Vector3
	var palm: Vector3
	var bends := Vector3(out * 0.7, -0.7, 0.35)
	var closes: float = 0.35
	if with != null:
		# Hand in hand between the two, a little up and down with the music.
		var theirs: Transform3D = with.person.global_transform
		var mine: Transform3D = person.global_transform
		var side: Vector3 = mine.basis.x.normalized() * out * 0.27
		var between: Vector3 = (mine.origin + theirs.origin) * 0.5 + side + Vector3.UP * (1.06 + 0.05 * swing * out - 0.03 * down)
		to = mine.affine_inverse() * between + Vector3(0.0, -0.022 if mirror_of() > 0 else 0.022, 0.095)
		fingers = Vector3(-out * 0.12, 0.05, -1.0)
		palm = Vector3.UP if mirror_of() > 0 else Vector3.DOWN
		closes = 0.45
	elif does == 1 or (does == 2 and n == style % 2):
		# Up in the air.
		to = shoulder + Vector3(out * (0.13 + 0.05 * swing), 0.33 + 0.07 * (1.0 - down) * much, -0.17 + 0.05 * swing * out)
		fingers = Vector3(-out * 0.15 + 0.35 * swing, 1.0, -0.12)
		palm = Vector3(-out * 0.25, 0.1, -1.0)
		bends = Vector3(out * 1.0, -0.25, -0.2)
		closes = 0.18
	elif does == 3:
		# Fists that roll before the body.
		var goes: float = swing * out
		to = shoulder + Vector3(-out * 0.02 + 0.06 * swing, -0.26 + 0.10 * goes * much, -0.27 - 0.07 * goes)
		fingers = Vector3(-out * 0.75, 0.45, -0.6)
		palm = Vector3(-out * 0.4, -0.4, 0.8)
		closes = 0.80
	elif does == 4:
		# Hands that meet on every second beat, before the chest.
		var apart: float = 0.022 + 0.17 * pow(absf(sin(PI * now * 0.5)), 0.7)
		to = Vector3(out * apart, shoulder.y - 0.10 + 0.03 * swing, shoulder.z - 0.30)
		fingers = Vector3(-out * 0.15, 0.85, -0.55)
		palm = Vector3(-out, 0.0, 0.0)
		closes = 0.08
	elif does == 5 and n == style % 2:
		# On the hip.
		to = at("Hips") + Vector3(out * 0.215, 0.075, -0.015)
		fingers = Vector3(-out * 0.45, -0.45, -0.75)
		palm = Vector3(-out, -0.1, 0.25)
		bends = Vector3(out * 1.0, 0.0, 0.55)
		closes = 0.30
	else:
		# Loose at the sides, elbows bent.
		to = shoulder + Vector3(out * (0.13 + 0.04 * down), -0.34 + 0.06 * swing * out * much, -0.22 - 0.06 * swing * out)
		fingers = Vector3(-out * 0.12, 0.22, -1.0)
		palm = Vector3(-out * 0.85, -0.5, 0.0)
		closes = 0.42
	if _hands[n] == Vector3.INF or _hands[n].distance_to(to) > 1.5:
		_hands[n] = to
	_hands[n] = _hands[n].lerp(to, 1.0 - exp(-11.0 * delta))
	reach(names, _hands[n], bends)
	hand(n, fingers, palm)
	curl(n, closes)


## One of two dances mirrored, and has the palms up.
func mirror_of() -> int:
	return -1 if with != null and with.get_instance_id() < get_instance_id() else 1
