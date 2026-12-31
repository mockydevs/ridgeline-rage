class_name Reaction
extends Gazer
## Somebody in the street who notices what goes on: walks where they are told to, goes out of the way of
## whatever comes at them, looks where a noise was, runs from what frightens them, and catches their
## balance when pushed. It moves its Person; call step() once a frame, with where they would like to go.

signal run_down(by: int) ## a vehicle knocked them over: the id it has in the Commotion
signal took_fright(from: Vector3)
signal bled ## has lost too much and dies
signal beaten ## has no strength left and goes down

enum Mood { CALM, ASIDE, STUMBLES, FLEES, SPENT, DOWN, HIDES }

const THINKS: float = 0.08 ## s between two looks round
const ROUND_TABLES: float = 2.4 ## m to the side at which one gets past a table
const SEES: Vector2 = Vector2(2.3, 1.25) ## s before it is there that a vehicle is minded, from the front and from behind
const ROOM: float = 0.55 ## m between a shoulder and what passes
const TIGHT: float = 1.5 ## m within which something fast makes one lean away
const LEAPS: float = 3.4 ## m/s at most, out of the way
const RUNS: Vector2 = Vector2(4.1, 5.2)
const FELLS: float = 3.4 ## m/s at which a vehicle knocks somebody over
const FALTERS: float = 3.2 ## m/s^2 with which somebody pushed catches their balance
const SHOVED: float = 2.6 ## m/s at most that a push gives
const BREAKS: float = 7.5 ## m/s at which it breaks a leg
const COPES: float = 200.0 ## s after which one with a broken leg gets away somehow, if nobody comes
const TURNS: float = 4.6 ## rad/s
const CALMS: float = 0.07 ## of fright, per second
const SHOTS: Vector2 = Vector2(45.0, 85.0) ## m at which shots still make one run, and look
const LIMIT: float = 1.0 ## fright at which one runs
const REELS: float = 0.013 ## m/s that one goes back for each point of a blow, times ten

var mood: Mood = Mood.CALM
var fright: float = 0.0
var steady: float = 1.0 ## 0.7 easily frightened to 1.4 not at all
var velocity := Vector3.ZERO
var height: Callable ## (Vector3) -> m of the ground
var free: Callable ## (Vector3) -> bool, whether one may run there; unset, anywhere without a wall
var scare: float = 0.0 ## 0 to 1: shoulders up, hands before the chest
var wobble: float = 0.0 ## 0 to 1: the arms save the balance

var tumble: Tumble ## once they have been knocked over

var pain: float = 0.0 ## 0 to 1, after a fall
var vitals := Vitals.new()
var temper: float = 0.5 ## 0 gives way to 1 hits back
var might: float = 1.0 ## 0.6 weak to 1.6 strong
var dead: bool = false
var cover: TakeCover ## while they hide from shots
var _hides: float = 0.0 # s that they stay down
var _drops: float = -1.0 # s until they do
var _lies_down: bool = false
var _shots: bool = false # they run from shots
var _stuck: float = 0.0 # s that they have got nowhere
var broken: String = "" ## the bone of a leg that a vehicle broke: they stay down until somebody takes them away
var _lies: float = 0.0 # s with it
var falls: int = 0 ## how often they were beaten down
var sidles: bool = false ## small steps without turning away from what they face; or held by somebody

var wounded: Wounded ## since somebody cut them
var _face: FaceLife
var _speed: float = 0.0
var _slide := Vector3.ZERO
var _turn: float = 0.0
var _thinks: float = 0.0
var _waits: float = -1.0 ## s until what has been noticed is acted on
var _dodge := Vector3.ZERO
var _dodges: float = 0.0
var _away := Vector3.ZERO
var _source := Vector3.INF
var _flees: float = 0.0
var _runs: float = 4.6
var _late: float = 0.25
var _watch := Vector3.INF
var _watches: float = 0.0
var _follows: int = -1
var _heard: int = 0
var _touched: float = 0.0
var _scared_to: float = 0.0
var _beat: float = 0.0
var _covers: float = 0.0 # 0 to 1: the arms over the face
var _covers_for: float = 0.0
var _side: float = 1.0
var _random := RandomNumberGenerator.new()


func _init(who: Person, number: int = 0) -> void:
	person = who
	person.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF # moved every frame, not every physics step
	person.motion.acts = _act
	_random.seed = number * 6151 + 29
	steady = _random.randf_range(0.7, 1.4)
	_late = _random.randf_range(0.16, 0.34)
	_runs = _random.randf_range(RUNS.x, RUNS.y)
	_thinks = _random.randf() * THINKS
	_side = signf(_random.randf() - 0.5)
	temper = _random.randf()
	might = _random.randf_range(0.6, 1.6)
	person.motion.fight.starts(number)


## After being put somewhere else.
func placed() -> void:
	if tumble != null:
		tumble.stop()
	_leave_cover()
	_drops = -1.0
	mood = Mood.CALM
	fright = 0.0
	pain = 0.0
	if _face != null:
		_face.fright = 0.0
		_face.pain = 0.0
	velocity = Vector3.ZERO
	sidles = false
	_speed = 0.0
	_slide = Vector3.ZERO
	_turn = 0.0
	_waits = -1.0
	_watches = 0.0
	scare = 0.0
	_scared_to = 0.0
	wobble = 0.0
	person.motion.fight.calms()
	_covers = 0.0
	_covers_for = 0.0
	person.motion.watch = Vector3.INF
	person.motion.drift = Vector3.ZERO


func is_calm() -> bool:
	return mood == Mood.CALM


## wish: m/s and which way, in the world. face: the heading of somebody who stands, or INF as they are.
func step(delta: float, wish: Vector3, around: Commotion, face: float = INF) -> void:
	if delta <= 0.0:
		return
	_show(delta)
	if wounded != null:
		_weaken()
	if mood == Mood.DOWN:
		velocity = Vector3.ZERO
		if broken != "":
			_lies += delta
			pain = 1.0
			if tumble != null and not dead:
				tumble.for_good = _lies < COPES
			if _lies >= COPES:
				broken = ""
		return
	delta = minf(delta, 0.05)
	if _hide(delta):
		return
	_thinks -= delta
	_touched -= delta
	fright = maxf(fright - CALMS * delta, 0.0)
	if around != null:
		_touch(around)
		if _thinks <= 0.0:
			_thinks = THINKS
			_listen(around)
			_look_out(around)
		_follow(around)
	if _waits >= 0.0:
		_waits -= delta
		if _waits < 0.0 and mood != Mood.FLEES and mood != Mood.STUMBLES:
			mood = Mood.ASIDE
	_move(delta, wish, face)
	_scared_to = move_toward(_scared_to, 0.0, delta * 0.8)
	vitals.step(delta)
	_covers_for -= delta
	_covers = lerpf(_covers, float(_covers_for > 0.0 and mood != Mood.FLEES), 1.0 - exp(-(20.0 if _covers_for > 0.0 else 4.0) * delta))
	scare = lerpf(scare, _scared_to, 1.0 - exp(-(16.0 if _scared_to > scare else 3.0) * delta))
	var unsure: float = clampf(_slide.length() / 1.6, 0.0, 1.0) if mood == Mood.STUMBLES else 0.0
	wobble = lerpf(wobble, unsure, 1.0 - exp(-(13.0 if unsure > wobble else 3.2) * delta))
	_beat += delta


## Whoever has lost much falls, and stays down until somebody has bound them up.
func _weaken() -> void:
	vitals.open = wounded.bleeds()
	if mood == Mood.DOWN:
		if tumble != null and not dead:
			tumble.for_good = wounded.bleeds() or wounded.is_spent() and not wounded.wound.bound
			if wounded.is_deadly():
				die()
				bled.emit()
	elif wounded.is_spent() and not wounded.wound.bound:
		var way: Vector3 = _uphill()
		knock(way, person.global_position + way)
	pain = maxf(pain, 0.75 if wounded.bleeds() else 0.0)
	wounded.hand_free = mood != Mood.DOWN and _covers < 0.3


## Whoever faints sinks down against the slope: beside the lake nobody is to roll into the water.
func _uphill() -> Vector3:
	var here: Vector3 = person.global_position
	var hit: Dictionary = person.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(here + Vector3.UP, here + Vector3.DOWN, 1))
	var lean: Vector3 = hit.get("normal", Vector3.UP)
	lean.y = 0.0
	return -lean.normalized() * (0.6 + lean.length() * 4.0) if lean.length() > 0.04 else -person.global_basis.z * 0.5


## What the face shows of it. Only a face near enough to be seen gets a life of its own.
func _show(delta: float) -> void:
	var fear: float = maxf(scare, wobble * 0.5)
	match mood:
		Mood.FLEES:
			fear = maxf(fear, 0.55)
		Mood.SPENT:
			fear = maxf(fear, 0.3)
		Mood.DOWN:
			fear = 0.95
			if tumble != null and tumble.stage != Tumble.Stage.FALLS:
				pain = 1.0
	if mood != Mood.DOWN:
		pain = maxf(pain - delta * 0.12, 0.0)
	if fear < 0.05 and pain <= 0.0 and _face == null or not person.motion.close and _face == null:
		return
	if _face == null:
		_face = FaceLife.of(person)
	_face.fright = fear if fear > 0.05 else 0.0
	_face.pain = pain


## Pushed: way in m/s. They lean with it, step after it and find their balance.
func shove(way: Vector3) -> void:
	var flat := Vector3(way.x, 0.0, way.z).limit_length(SHOVED)
	if flat.length() < 0.25:
		return
	_slide += flat
	_slide = _slide.limit_length(SHOVED)
	_speed *= 0.4
	var here: Vector3 = person.global_basis.orthonormalized().inverse() * flat
	person.motion.life.shoved(Vector2(-here.z, -here.x) * 1.5)
	person.motion.life.lands(0.25 * flat.length())
	_waits = -1.0
	if mood != Mood.FLEES:
		mood = Mood.STUMBLES


## Hit by a fist or a stick from there, at the side of the face it came to (-1 their left to 1 their
## right), or in the body. True if that was more than they can take.
func struck(from: Vector3, damage: float, side: float = 0.0, body: bool = false, edge: Vector3 = Vector3.INF) -> bool:
	if mood == Mood.DOWN:
		return false
	var way: Vector3 = person.global_position - from
	way.y = 0.0
	way = way.normalized() if way.length() > 0.05 else person.global_basis.z
	vitals.hit(damage)
	pain = minf(pain + damage * 0.035, 1.0)
	if edge != Vector3.INF:
		wounded = Wounded.cut(person, edge, way, damage)
	var here: Vector3 = person.global_basis.orthonormalized().inverse() * way
	var hard: float = clampf(damage / 12.0, 0.5, 2.2)
	person.motion.fight.struck(here, side, hard, body)
	_waits = -1.0
	if vitals.is_down():
		falls += 1
		knock(way * (1.5 + hard * 0.5) + Vector3.UP * 0.4, from)
		beaten.emit()
		return true
	shove(way * damage * REELS * 10.0)
	_covers_for = 0.0 if body else _random.randf_range(0.7, 1.5) * (1.4 - temper)
	_look(from, 3.0)
	return false


## Knocked off their feet: way in m/s. They fall, get up again, and are shaken.
func knock(way: Vector3, from: Vector3) -> void:
	if mood == Mood.DOWN or not person.is_inside_tree():
		return
	if tumble == null:
		tumble = Tumble.new()
		tumble.setup(person, _random.randi() % 1000)
		tumble.rose.connect(_risen)
	tumble.height = height
	placed()
	mood = Mood.DOWN
	_source = from
	var panga: Panga = Panga.of(person)
	if panga != null and panga.drawn:
		panga.drop(way * 0.4, height)
	var flat := Vector3(way.x, 0.0, way.z)
	# Hit low, the legs are swept away and the head goes back to where the blow came from.
	var spin: Vector3 = Vector3.UP.cross(-flat.normalized()) * clampf(flat.length() * 0.32, 0.6, 4.5) if flat.length() > 0.1 else Vector3.ZERO
	tumble.fall(way, spin + Vector3.UP * _side * _random.randf_range(0.2, 1.4))


func _break_leg(right: bool) -> void:
	broken = "RightLowerLeg" if right else "LeftLowerLeg"
	_lies = 0.0
	if tumble != null:
		tumble.for_good = true


## They do not get up again.
func die() -> void:
	dead = true
	if tumble != null:
		tumble.for_good = true
	if _face != null:
		_face.process_mode = Node.PROCESS_MODE_DISABLED
	person.face(&"Blink", 1.0)


## Somebody new stands here.
func begin_anew() -> void:
	dead = false
	falls = 0
	broken = ""
	Care.clear(person)
	wounded = null
	Wounded.clear(person)
	vitals.restore()
	if tumble != null:
		tumble.for_good = false


func _risen() -> void:
	if vitals.is_down():
		vitals.restore()
		vitals.health = 45.0
	mood = Mood.SPENT
	_flees = _random.randf_range(3.0, 6.0)
	fright = 0.5
	person.motion.life.effort = maxf(person.motion.life.effort, 0.85)


## Somebody has helped them up: they turn to them and calm down sooner.
func helped_by(who: Reaction) -> void:
	_source = who.person.global_position
	_flees = minf(_flees, 3.2)
	fright = minf(fright, 0.25)


## Sees that something has happened there.
func minds(at: Vector3, seconds: float) -> void:
	_look(at, seconds)


## The eyes go exactly there, in the world, without anything to be startled by.
func sees(eyes: Vector3, seconds: float) -> void:
	_watch = eyes
	_watches = seconds
	_follows = -1


## Something frightful there, going that way in m/s: 0 to 1 and more.
func frighten(from: Vector3, much: float, going: Vector3 = Vector3.ZERO) -> void:
	fright += much / steady
	_scared_to = maxf(_scared_to, clampf(much * 1.5, 0.0, 1.0))
	_look(from, 1.6)
	if fright > LIMIT and mood != Mood.FLEES:
		_flee(from, going)


## Shots fall there. Some run, some lie down flat, some go down on their heels behind their hands; far
## away they only look. Whoever is down stays there until it has been quiet for a while.
func gunfire(from: Vector3) -> void:
	if dead or mood == Mood.DOWN or not person.visible or person.sitting:
		return
	_source = from
	var far: float = Vector2(from.x - person.global_position.x, from.z - person.global_position.z).length()
	if mood == Mood.HIDES or _drops >= 0.0:
		_hides = maxf(_hides, _random.randf_range(4.0, 9.0))
		return
	if far > SHOTS.y:
		_look(from, _random.randf_range(2.0, 5.0))
		return
	fright = maxf(fright, 1.5)
	_scared_to = 1.0
	if mood == Mood.FLEES:
		_flees = maxf(_flees, _random.randf_range(5.0, 9.0))
		return
	# The nearer it is, the more throw themselves down at once.
	var runs: float = lerpf(0.42, 0.70, clampf(far / SHOTS.x, 0.0, 1.0))
	var what: float = _random.randf()
	if what < runs:
		_flee(from, Vector3.ZERO)
		_flees = _random.randf_range(8.0, 14.0)
		_shots = true
		_stuck = 0.0
		return
	_lies_down = what < runs + (1.0 - runs) * 0.62
	_drops = _late * _random.randf_range(0.5, 2.2)
	_hides = _random.randf_range(6.0, 12.0)


func _hide(delta: float) -> bool:
	if _shots:
		# Whoever cannot get away, on a pier or before a wall, lies down after all.
		if mood != Mood.FLEES:
			_shots = false
		else:
			_stuck = _stuck + delta if velocity.length() < 1.2 else 0.0
			if _stuck > 0.9:
				_shots = false
				_lies_down = _random.randf() < 0.7
				_drops = 0.0
				_hides = _random.randf_range(6.0, 12.0)
	if _drops >= 0.0:
		_drops -= delta
		if _drops < 0.0 and mood != Mood.STUMBLES:
			mood = Mood.HIDES
			_waits = -1.0
			cover = TakeCover.begin(person, _lies_down)
	if mood != Mood.HIDES:
		_leave_cover()
		return false
	velocity = Vector3.ZERO
	_speed = 0.0
	person.gait = 0.0
	_hides -= delta
	if cover == null or cover.over:
		# Up again, and away from here.
		cover = null
		mood = Mood.CALM
		_flee(_source, Vector3.ZERO)
	elif _hides <= 0.0:
		cover.let_go()
	return true


func _leave_cover() -> void:
	if cover != null and is_instance_valid(cover):
		cover.stop()
	cover = null


func _flee(from: Vector3, going: Vector3) -> void:
	mood = Mood.FLEES
	_source = from
	_flees = _random.randf_range(4.5, 8.0)
	_waits = -1.0
	var way: Vector3 = person.global_position - from
	way.y = 0.0
	if going.length() > 2.0:
		# From a vehicle one runs to the side, not along with it.
		var along: Vector3 = going.normalized()
		var aside: Vector3 = way - along * way.dot(along)
		way = (aside.normalized() if aside.length() > 0.05 else along.cross(Vector3.UP) * _side) - along * 0.35
	_away = _way_out(way.normalized() if way.length() > 0.1 else person.global_basis.z)
	took_fright.emit(from)


func _look(at: Vector3, seconds: float, follow: int = -1) -> void:
	_watch = at + Vector3.UP * 1.1
	_watches = seconds
	_follows = follow


func _listen(around: Commotion) -> void:
	for heard: Commotion.Sound in around.noises:
		if heard.number <= _heard:
			continue
		_heard = heard.number
		var much: float = Commotion.felt(heard, person.global_position)
		if much > 0.45:
			frighten(heard.at, much * 0.8)
		elif much > 0.12:
			_look(heard.at, _random.randf_range(0.8, 2.2))


## What comes this way, and when it will be here.
func _look_out(around: Commotion) -> void:
	var soonest: float = INF
	var here: Vector3 = person.global_position
	for mover: Commotion.Mover in around.movers:
		var nears: Vector3 = mover.velocity - velocity
		var pace: float = nears.length()
		if pace < 0.7 or mover.velocity.length() < 0.4 and not mover.walks:
			continue
		var way: Vector3 = nears / pace
		var to: Vector3 = here - mover.at
		to.y = 0.0
		var ahead: float = to.dot(way) - absf(mover.forward.dot(way)) * mover.half.y - mover.half.x * (1.0 - absf(mover.forward.dot(way)))
		if ahead < -0.3:
			continue
		var across := Vector3(-way.z, 0.0, way.x)
		var aside: float = to.dot(across)
		var wide: float = lerpf(mover.half.y, mover.half.x, absf(mover.forward.dot(way)))
		var gap: float = absf(aside) - wide - 0.25
		var comes: float = maxf(ahead, 0.0) / pace
		var faces: float = 0.5 + 0.5 * (-person.global_basis.z).dot(-to.normalized())
		var sees: float = lerpf(SEES.y, SEES.x, faces)
		if comes > sees or comes > soonest:
			continue
		if mover.walks:
			if gap < 0.12 and comes < 1.1 and mood == Mood.CALM:
				_step_aside(across * (signf(aside) if absf(aside) > 0.05 else _side), 0.3 - minf(gap, 0.0), comes, 1.0)
				_look(mover.at + Vector3.UP * 0.4, 0.9, mover.id)
				soonest = comes
			continue
		if gap < ROOM:
			soonest = comes
			_look(mover.at, 1.4, mover.id)
			_step_aside(across * (signf(aside) if absf(aside) > 0.05 else _side), ROOM + 0.25 - gap, comes, LEAPS)
			var hard: float = clampf(inverse_lerp(1.2, 0.35, comes), 0.0, 1.0) * clampf(pace / 9.0, 0.0, 1.0)
			if hard > 0.25 and scare < 0.3:
				frighten(mover.at, hard * 0.55, mover.velocity)
		elif gap < TIGHT and pace > 6.0 and comes < 0.7 and scare < 0.2:
			_look(mover.at, 1.2, mover.id)
			_scared_to = maxf(_scared_to, 0.35 * clampf(pace / 16.0, 0.3, 1.0))
			if mood == Mood.CALM:
				_step_aside(across * signf(aside), 0.3, 0.4, 1.2)


func _step_aside(way: Vector3, far: float, time: float, most: float) -> void:
	if mood == Mood.FLEES or mood == Mood.STUMBLES:
		return
	if mood != Mood.ASIDE and _waits < 0.0:
		_waits = minf(_late, time * 0.4)
	if not _open(way, far + 0.3):
		way = -way if _open(-way, far + 0.8) else way * 0.2
	var pace: float = clampf(far / maxf(time * 0.75, 0.12), 0.75, most)
	_dodge = way * pace
	_dodges = far / pace


## Whoever is touched is pushed.
func _touch(around: Commotion) -> void:
	if _touched > 0.0:
		return
	for mover: Commotion.Mover in around.movers:
		var to: Vector3 = person.global_position - mover.at
		if absf(to.y) > 2.0 or absf(to.x) + absf(to.z) > mover.half.y * 1.5 + 1.5:
			continue
		var along: float = to.dot(mover.forward)
		var across := Vector3(-mover.forward.z, 0.0, mover.forward.x)
		var aside: float = to.dot(across)
		var out := Vector2(absf(aside) - mover.half.x, absf(along) - mover.half.y)
		if maxf(out.x, out.y) > 0.22:
			continue
		var off: Vector3 = across * signf(aside) if out.x > out.y else mover.forward * signf(along)
		var hard: float = maxf((mover.velocity - velocity).dot(off), 0.0)
		# Out of what one stands in, even if it does not move.
		person.global_position += off * (0.22 - maxf(out.x, out.y)) * 0.5
		if hard < 0.3:
			continue
		if not mover.walks and hard > FELLS:
			knock(mover.velocity * 0.72 + off * minf(hard * 0.25, 2.0) + Vector3.UP * minf(hard * 0.16, 2.2), mover.at)
			if mover.velocity.length() > BREAKS and hard > BREAKS * 0.6:
				_break_leg(across.dot(person.global_basis.x) * signf(aside) < 0.0)
			around.noise(person.global_position, Commotion.KNOCK)
			run_down.emit(mover.id)
			return
		_touched = 0.35
		_look(mover.at + Vector3.UP * 0.4, 1.8, mover.id)
		shove(off * hard * (0.55 if mover.walks else 0.8) + mover.velocity * 0.15)
		if mover.walks:
			_scared_to = maxf(_scared_to, clampf(hard * 0.12, 0.0, 0.5))
			fright += hard * 0.05 / steady
		else:
			frighten(mover.at, 0.3 + hard * 0.12, mover.velocity)


## The eyes stay on what they follow.
func _follow(around: Commotion) -> void:
	if _follows < 0 or _watches <= 0.0:
		return
	for mover: Commotion.Mover in around.movers:
		if mover.id == _follows:
			_watch = mover.at + Vector3.UP * (1.5 if mover.walks else 1.1)
			return


func _move(delta: float, wish: Vector3, face: float) -> void:
	var goal: float = 0.0
	var heading: float = person.rotation.y
	var slides := Vector3.ZERO
	var quick: float = 2.4
	var push: float = 2.2
	match mood:
		Mood.CALM:
			wish.y = 0.0
			goal = wish.length()
			if sidles:
				goal = 0.0
				slides = wish
				heading = face
			elif goal > 0.05:
				heading = atan2(-wish.x, -wish.z)
			elif face != INF:
				heading = face
			if goal > 0.05:
				goal *= clampf(cos(angle_difference(person.rotation.y, heading)) * 1.4 - 0.3, 0.0, 1.0)
		Mood.ASIDE:
			slides = _dodge
			_dodges -= delta
			push = 5.0
			if _dodges <= 0.0:
				mood = Mood.CALM
		Mood.STUMBLES:
			push = 5.0
			if _slide.length() < 0.12 and wobble < 0.45:
				mood = Mood.CALM
		Mood.FLEES:
			_flees -= delta
			quick = TURNS
			push = 4.6
			if _thinks == THINKS and not _open(_away, 2.4):
				_away = _way_out(_away)
			heading = atan2(-_away.x, -_away.z)
			goal = _runs * clampf(cos(angle_difference(person.rotation.y, heading)) * 1.3, 0.0, 1.0)
			# Now and then a look over the shoulder.
			if _watches <= 0.0 and _random.randf() < delta * 0.45:
				_look(_source, 0.55)
			if _flees <= 0.0:
				mood = Mood.SPENT
				_flees = _random.randf_range(3.5, 7.0)
				person.motion.life.effort = maxf(person.motion.life.effort, 0.75)
				fright = minf(fright, 0.5)
		Mood.SPENT:
			_flees -= delta
			push = 3.4
			var back: Vector3 = _source - person.global_position
			if _speed < 1.0 and not sidles:
				heading = atan2(-back.x, -back.z)
				_look(_source, 0.4)
			if _flees <= 0.0:
				mood = Mood.CALM
	if wounded != null:
		goal *= wounded.pace()
	var off: float = angle_difference(person.rotation.y, heading)
	_turn = move_toward(_turn, clampf(off * (3.0 if quick < 3.0 else 8.0), -quick, quick), 24.0 * delta)
	if absf(off) < 0.02 and absf(_turn) < 0.1:
		_turn = 0.0
	person.rotation.y += _turn * delta
	var was: float = _speed
	_speed = move_toward(_speed, goal, push * delta)
	if slides != Vector3.ZERO:
		_slide = _slide.move_toward(slides, (3.0 if sidles else 14.0) * delta)
	else:
		_slide = _slide.move_toward(Vector3.ZERO, (FALTERS if mood == Mood.STUMBLES else 5.0) * delta)
	var ahead: Vector3 = -person.global_basis.z.normalized()
	if _slide.length() > 0.35:
		_slide = _stopped(_slide)
	velocity = ahead * _speed + _slide
	person.global_position += velocity * delta
	if height.is_valid():
		person.global_position.y = float(height.call(person.global_position))
	# Where one wants to go one walks; pushed there, one steps.
	var forward: float = velocity.dot(ahead)
	var walks: bool = _speed > 0.12 and forward > 0.12
	person.gait = forward if walks else 0.0
	person.turning = _turn
	person.push = (_speed - was) / delta
	person.motion.drift = Vector3.ZERO if walks else velocity
	person.motion.alert = maxf(scare, wobble)
	_watches -= delta
	person.motion.watch = _watch if _watches > 0.0 else Vector3.INF


## Where to walk first to get there: that place itself, a corner to go round, or INF if there is no way.
func way_to(at: Vector3) -> Vector3:
	var from: Vector3 = person.global_position
	var way: Vector3 = at - from
	way.y = 0.0
	if _clear(from, at, 0.6):
		return at
	var across: Vector3 = way.normalized().cross(Vector3.UP)
	for far: float in [1.8, 3.2]:
		for part: float in [0.5, 0.1, 0.9]:
			for side: float in [_side, -_side]:
				var by: Vector3 = from + way * part + across * side * far
				if (not free.is_valid() or bool(free.call(by))) and _clear(from, by, 0.0) and _clear(by, at, 0.6):
					return by
	return Vector3.INF


## The same round two corners, as between the tables of a market: the first of them, or INF.
func way_round(at: Vector3) -> Vector3:
	var first: Vector3 = way_to(at)
	if first != Vector3.INF:
		return first
	var from: Vector3 = person.global_position
	var mine: Array[Vector3] = []
	var theirs: Array[Vector3] = []
	for n: int in 8:
		var off: Vector3 = Vector3(ROUND_TABLES, 0.0, 0.0).rotated(Vector3.UP, n * TAU / 8.0)
		if (not free.is_valid() or bool(free.call(from + off))) and _clear(from, from + off, 0.0):
			mine.append(from + off)
		if (not free.is_valid() or bool(free.call(at + off))) and _clear(at + off, at, 0.6):
			theirs.append(at + off)
	var least: float = INF
	for a: Vector3 in mine:
		for b: Vector3 in theirs:
			var far: float = from.distance_to(a) + a.distance_to(b) + b.distance_to(at)
			if far < least and _clear(a, b, 0.0):
				least = far
				first = a
	return first


## Whether somebody can walk straight from one place to the other, but for the last `short` m.
func _clear(from: Vector3, to: Vector3, short: float) -> bool:
	if not person.is_inside_tree():
		return true
	var way: Vector3 = to - from
	way.y = 0.0
	if way.length() <= short + 0.2:
		return true
	var ends: Vector3 = from + way.normalized() * (way.length() - short)
	var aside: Vector3 = way.normalized().cross(Vector3.UP) * 0.25
	var here: float = person.global_position.y
	for shift: Vector3 in [aside, -aside]:
		var a: Vector3 = from + shift
		var b: Vector3 = ends + shift
		a.y = (float(height.call(a)) if height.is_valid() else here) + 0.8
		b.y = (float(height.call(b)) if height.is_valid() else here) + 0.8
		if not person.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1)).is_empty():
			return false
	return true


## Pushed against a table or a wall one goes no further, but along it.
func _stopped(way: Vector3) -> Vector3:
	if not person.is_inside_tree():
		return way
	var from: Vector3 = person.global_position + Vector3.UP * 0.6
	var room: float = 0.54 + 0.08 * person.motion.fight.weight # who boxes has a knee in front
	var hit: Dictionary = person.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + way.normalized() * room, 1))
	if hit.is_empty():
		return way
	var off: Vector3 = hit["normal"]
	off.y = 0.0
	off = off.normalized()
	return way - off * minf(way.dot(off), 0.0)


## Whether nothing solid is in the way.
func _open(way: Vector3, far: float) -> bool:
	var to: Vector3 = person.global_position + way.normalized() * far
	if free.is_valid() and not bool(free.call(to)):
		return false
	if not person.is_inside_tree():
		return true
	var from: Vector3 = person.global_position + Vector3.UP * 0.8
	return person.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to + Vector3.UP * 0.8, 1)).is_empty()


## The best way to run: roughly this one, with room to run, and never past whatever they run from.
func _way_out(way: Vector3) -> Vector3:
	var back: Vector3 = _source - person.global_position
	back.y = 0.0
	var near: bool = back.length() < 5.0
	var best: Vector3 = way
	var most: float = -INF
	for n: int in 12:
		var other: Vector3 = way.rotated(Vector3.UP, n * TAU / 12.0 * _side)
		var room: float = 1.0 if _open(other, 7.0) else (0.5 if _open(other, 3.5) else (0.15 if _open(other, 1.6) else 0.0))
		var good: float = room * (1.3 + other.dot(way))
		if near and other.dot(back.normalized()) > 0.3:
			good *= 0.15
		if good > most:
			most = good
			best = other
	return best


## The nearest way to this one that nothing solid is in.
func open_way(way: Vector3) -> Vector3:
	for turn: float in [0.0, 0.5, 1.0, 1.5, 2.0]:
		for side: float in [_side, -_side]:
			var other: Vector3 = way.rotated(Vector3.UP, turn * side)
			if _open(other, 6.0) or turn == 2.0:
				return other
	return way


## What fright and a lost balance do to the pose. turn: see BodyLife.shape.
func _act(turn: Callable) -> void:
	# Whoever has the fists up already has the arms where they are needed.
	var boxes: float = 1.0 - person.motion.fight.weight
	var covers: float = _covers * boxes
	var wobble: float = self.wobble * lerpf(0.25, 1.0, boxes)
	var scare: float = self.scare * boxes
	if covers > 0.01:
		# Down behind the arms, chin on the chest.
		turn.call(&"Spine", Quaternion(Vector3.RIGHT, -0.16 * covers))
		turn.call(&"UpperChest", Quaternion(Vector3.RIGHT, -0.14 * covers))
		turn.call(&"Head", Quaternion(Vector3.RIGHT, -0.22 * covers))
		for side: int in 2:
			var out: float = -1.0 if side == 0 else 1.0
			var name: String = "Left" if side == 0 else "Right"
			var most: float = covers * (1.0 if out == _side else 0.9)
			turn.call(StringName(name + "UpperArm"), Quaternion(Vector3.UP, out * 0.34 * most) * Quaternion(Vector3.RIGHT, 0.86 * most))
			turn.call(StringName(name + "LowerArm"), Quaternion(Vector3.UP, out * 0.55 * most) * Quaternion(Vector3.RIGHT, 2.05 * most))
	if scare > 0.01:
		var s: float = scare * (0.45 if mood == Mood.FLEES else 1.0)
		turn.call(&"Spine", Quaternion(Vector3.RIGHT, 0.10 * s))
		turn.call(&"UpperChest", Quaternion(Vector3.RIGHT, -0.16 * s))
		turn.call(&"Neck", Quaternion(Vector3.RIGHT, -0.18 * s))
		turn.call(&"Head", Quaternion(Vector3.RIGHT, 0.20 * s))
		for side: int in 2:
			var out: float = -1.0 if side == 0 else 1.0
			var name: String = "Left" if side == 0 else "Right"
			# The two hands do not come up alike.
			var most: float = s * (1.0 if out == _side else 0.78)
			turn.call(StringName(name + "Shoulder"), Quaternion(Vector3.BACK, out * 0.24 * s))
			turn.call(StringName(name + "UpperArm"), Quaternion(Vector3.BACK, out * 0.24 * most) * Quaternion(Vector3.RIGHT, 0.62 * most))
			turn.call(StringName(name + "LowerArm"), Quaternion(Vector3.UP, out * 0.35 * most) * Quaternion(Vector3.RIGHT, 1.45 * most))
	if wobble > 0.01:
		for side: int in 2:
			var out: float = -1.0 if side == 0 else 1.0
			var name: String = "Left" if side == 0 else "Right"
			var round: float = _beat * 8.5 + side * 2.1
			var up: float = wobble * (0.72 + 0.30 * sin(round) + 0.18 * out * _side)
			turn.call(StringName(name + "UpperArm"), Quaternion(Vector3.RIGHT, wobble * 0.38 * cos(round)) * Quaternion(Vector3.BACK, out * up))
			turn.call(StringName(name + "LowerArm"), Quaternion(Vector3.RIGHT, wobble * (0.45 + 0.2 * sin(round + 1.0))))
