class_name Fighter
extends Node
## One rider's fighting. One per bike; it works the same for a player, a computer rider, a replay
## or a server, because all it reads is the bike's RiderInput.
## Attach it with Fighter.attach(). The figure is only for what is seen, and may be null: nothing
## that happens in the fight depends on it.

signal attacked(kind: RiderInput.Attack, side: int)
signal landed(target: Fighter, kind: RiderInput.Attack, impulse: Vector3)
signal was_hit(attacker: Fighter, kind: RiderInput.Attack, impulse: Vector3, blocked: bool)

enum State { IDLE, WIND_UP, STRIKE, RECOVER, BLOCKING }

const GROUP: StringName = &"fighters"
const NODE_NAME: String = "Fighter"
const HARD_GRIP: float = 0.85 ## the grip of hardpack: under it a surface is loose

var tuning: CombatTuning = CombatTuning.standard()
var bike: Bike
var figure: RiderFigure

var state: State = State.IDLE
var state_time: float = 0.0
var kind: RiderInput.Attack = RiderInput.Attack.NONE ## of the attack under way
var side: int = 1 ## of the attack or the block, -1 left, +1 right
var last_attacker: Fighter ## who hit this rider last; null if nobody has
var since_hit: float = INF ## s since then

var _aim: Fighter ## who the attack is reaching for
var _spent: bool = false ## this attack has hit
var _buffered: RiderInput.Attack = RiderInput.Attack.NONE
var _buffered_side: int = 0
var _block_used: float = 0.0
var _block_locked: float = 0.0
var _stagger: float = 0.0 ## N m, positive rolls right
var _stagger_left: float = 0.0
var _shaken: float = 0.0 ## how hard the last blow was, as a share of a full kick
var _hands_busy: float = 0.0
var _sink: float = 0.0
var _airborne: float = 0.0


## The fighter for a bike, made if it has none. Call after the bike is in the tree or before.
static func attach(p_bike: Bike, p_figure: RiderFigure = null) -> Fighter:
	var fighter: Fighter = of(p_bike)
	if fighter == null:
		fighter = Fighter.new()
		fighter.name = NODE_NAME
		fighter.bike = p_bike
		p_bike.add_child(fighter)
		# First among the children: whatever else is on the bike keeps its place after it.
		p_bike.move_child(fighter, 0)
	fighter.figure = p_figure
	if p_figure != null:
		p_figure.overlay = StrikePose.new(fighter)
	return fighter


static func of(p_bike: Bike) -> Fighter:
	return p_bike.get_node_or_null(NODE_NAME) as Fighter


func _ready() -> void:
	add_to_group(GROUP)


func _physics_process(delta: float) -> void:
	if bike != null and bike.spec != null:
		step(bike.input, delta)


## One physics step of this rider's intent. Impulses given here act in the same step.
func step(input: RiderInput, dt: float) -> void:
	since_hit += dt
	# Down, being picked up, or held for a start.
	if bike.is_crashed or bike.freeze:
		_stop()
		return
	if _stagger_left > 0.0:
		_stagger_left -= dt
		bike.apply_torque(-bike.global_basis.z * _stagger)
	_watch_landing(dt)
	state_time += dt
	if _block_locked > 0.0:
		_block_locked -= dt
		if _block_locked <= 0.0:
			_block_used = 0.0
	elif state != State.BLOCKING and _block_used > 0.0:
		_block_used = maxf(_block_used - dt * tuning.block_max / tuning.block_rest, 0.0)
	if _hands_busy > 0.0:
		if state != State.IDLE:
			_enter(State.IDLE)
		_buffered = RiderInput.Attack.NONE
		return
	var asked: RiderInput.Attack = input.attack if input != null else RiderInput.Attack.NONE
	var blocking: bool = input != null and input.block
	match state:
		State.IDLE:
			if blocking and _block_locked <= 0.0:
				_enter(State.BLOCKING)
				side = _threat_side()
			elif asked != RiderInput.Attack.NONE and input.attack_side != 0:
				_begin(asked, signi(input.attack_side), input.steer)
		State.BLOCKING:
			_block_used += dt
			if _block_used >= tuning.block_max - 0.0001:
				_block_locked = tuning.block_rest
				_enter(State.IDLE)
			elif not blocking:
				_enter(State.IDLE)
			else:
				side = _threat_side()
		State.WIND_UP:
			if state_time >= _duration() - 0.0001:
				_enter(State.STRIKE)
		State.STRIKE:
			if not _spent and state_time >= _duration() * land_share() - 0.0001:
				_strike()
			if state_time >= _duration() - 0.0001:
				_enter(State.RECOVER)
		State.RECOVER:
			if asked != RiderInput.Attack.NONE and input.attack_side != 0 \
					and state_time >= _duration() - tuning.request_buffer:
				_buffered = asked
				_buffered_side = signi(input.attack_side)
			if state_time >= _duration() - 0.0001:
				_enter(State.IDLE)
				if _buffered != RiderInput.Attack.NONE:
					var next: RiderInput.Attack = _buffered
					_buffered = RiderInput.Attack.NONE
					_begin(next, _buffered_side, input.steer if input != null else 0.0)


## How long the current state of the current attack lasts, s.
func duration() -> float:
	return _duration()


## How far into the strike the limb arrives, and so when the blow is decided.
func land_share() -> float:
	if kind == RiderInput.Attack.KICK:
		return tuning.kick_land
	return tuning.shove_land if kind == RiderInput.Attack.SHOVE else tuning.punch_land


## Whether this attack has already landed or missed.
func is_spent() -> bool:
	return _spent


## The point a boot or fist from `from` can be seen to touch, in world space, or null when there
## is nobody there.
func touch_point(from: Vector3) -> Variant:
	if not is_instance_valid(_aim) or not is_instance_valid(_aim.bike):
		return null
	var low: float = tuning.kick_low if kind == RiderInput.Attack.KICK else tuning.punch_low
	var high: float = tuning.kick_high if kind == RiderInput.Attack.KICK else tuning.punch_high
	return BodySurface.nearest(bike.global_transform, _aim, from, low, high)




## Seconds of blocking left before the arm gives out.
func block_left() -> float:
	return 0.0 if _block_locked > 0.0 else maxf(tuning.block_max - _block_used, 0.0)


func _enter(next: State) -> void:
	state = next
	state_time = 0.0
	if next == State.IDLE:
		kind = RiderInput.Attack.NONE
		_aim = null


func _stop() -> void:
	if state != State.IDLE:
		_enter(State.IDLE)
	_buffered = RiderInput.Attack.NONE
	_stagger_left = 0.0
	_shaken = 0.0
	_hands_busy = 0.0
	_airborne = 0.0
	_sink = 0.0


## A hard landing needs both hands.
func _watch_landing(dt: float) -> void:
	_hands_busy = maxf(_hands_busy - dt, 0.0)
	var front: WheelProbe = bike.front_wheel
	var rear: WheelProbe = bike.rear_wheel
	var hard: bool = false
	if bike.air_time > 0.0:
		_airborne = bike.air_time
		_sink = -bike.linear_velocity.y
	else:
		hard = _airborne > 0.2 and _sink > tuning.landing_sink
		_airborne = 0.0
	hard = hard or (front.contact and front.compression > front.travel * tuning.landing_compression) \
			or (rear.contact and rear.compression > rear.travel * tuning.landing_compression)
	if hard:
		_hands_busy = tuning.landing_hold


func _duration() -> float:
	var wind: float = tuning.punch_wind
	var strike: float = tuning.punch_strike
	var recover: float = tuning.punch_recover
	if kind == RiderInput.Attack.KICK:
		wind = tuning.kick_wind
		strike = tuning.kick_strike
		recover = tuning.kick_recover
	elif kind == RiderInput.Attack.SHOVE:
		wind = tuning.shove_wind
		strike = tuning.shove_strike
		recover = tuning.shove_recover
	match state:
		State.WIND_UP:
			return wind
		State.STRIKE:
			return strike
		State.RECOVER:
			return recover
	return 0.0


func _begin(asked: RiderInput.Attack, p_side: int, steer: float) -> void:
	side = p_side
	_spent = false
	kind = asked
	_aim = null
	# Bikes all but touching and leaning on the other rider: that is a shove, whatever was pressed.
	var near: Fighter = _find(RiderInput.Attack.SHOVE)
	if near != null and steer * side > tuning.shove_steer:
		kind = RiderInput.Attack.SHOVE
	elif kind == RiderInput.Attack.SHOVE:
		kind = RiderInput.Attack.PUNCH
	_aim = near if kind == RiderInput.Attack.SHOVE else _find(kind)
	_enter(State.WIND_UP)
	attacked.emit(kind, side)


## The nearest standing rider this kind of blow reaches on the chosen side.
func _find(blow: RiderInput.Attack) -> Fighter:
	var frame: Transform3D = bike.global_transform
	var from: Vector3 = frame * _origin_of(blow)
	var best: Fighter = null
	var nearest: float = INF
	for node: Node in get_tree().get_nodes_in_group(GROUP):
		var other: Fighter = node as Fighter
		if other == self or not is_instance_valid(other.bike) or other.bike.is_crashed or other.bike.freeze:
			continue
		var theirs: Transform3D = other.bike.global_transform
		if frame.origin.distance_squared_to(theirs.origin) > 16.0:
			continue
		var point: Vector3 = Geometry3D.get_closest_point_to_segment(from,
				theirs * Vector3(0.0, tuning.trunk_bottom, 0.0), theirs * Vector3(0.0, tuning.trunk_top, 0.0))
		var to: Vector3 = frame.basis.inverse() * (point - from)
		var across: float = to.x * side
		if across <= 0.0 or absf(to.z) > tuning.fore_aft or absf(to.y) > tuning.vertical_reach:
			continue
		if blow == RiderInput.Attack.SHOVE:
			var apart: float = (frame.basis.inverse() * (theirs.origin - frame.origin)).x * side
			if apart <= 0.0 or apart - tuning.shove_bike_width > tuning.shove_gap:
				continue
		else:
			var reach: float = tuning.kick_reach if blow == RiderInput.Attack.KICK else tuning.punch_reach
			if Vector2(across, to.z).length() - tuning.trunk_radius > reach:
				continue
		if to.length_squared() < nearest:
			nearest = to.length_squared()
			best = other
	return best


## Where on this rider's own bike a blow starts from, in bike space.
func _origin_of(blow: RiderInput.Attack) -> Vector3:
	var com: float = bike.spec.com_height
	if blow == RiderInput.Attack.KICK:
		return Vector3(side * tuning.hip_side, com + tuning.hip_above_com, 0.0)
	return Vector3(side * tuning.shoulder_side, com + tuning.shoulder_above_com, -0.05)


## The point of the target's body this blow lands on: the near side of the trunk.
func _contact(target: Fighter, blow: RiderInput.Attack) -> Vector3:
	var height: float = tuning.punch_height
	if blow == RiderInput.Attack.KICK:
		height = tuning.kick_height
	elif blow == RiderInput.Attack.SHOVE:
		height = tuning.shove_height
	return target.bike.global_transform * Vector3(0.0, height, 0.0) - _push_way() * tuning.trunk_radius


## Sideways from this bike towards the chosen side, level.
func _push_way() -> Vector3:
	var right: Vector3 = bike.global_basis.x
	return Vector3(right.x, 0.0, right.z).normalized() * side


func _strike() -> void:
	_spent = true
	var target: Fighter = _find(kind)
	if target == null:
		return
	_aim = target
	var way: Vector3 = _push_way()
	var strength: float = tuning.punch_impulse
	if kind == RiderInput.Attack.KICK:
		strength = tuning.kick_impulse
	elif kind == RiderInput.Attack.SHOVE:
		var closing: float = maxf((bike.linear_velocity - target.bike.linear_velocity).dot(way), 0.0)
		var reduced: float = bike.mass * target.bike.mass / (bike.mass + target.bike.mass)
		strength = minf(reduced * (tuning.shove_push_speed + closing * tuning.shove_closing_gain), tuning.shove_max)
	var point: Vector3 = _contact(target, kind)
	# Heard and seen where the limb touches; pushed where the body is.
	var seen: Variant = touch_point(bike.global_transform * _origin_of(kind))
	var impulse: Vector3 = target._receive(self, kind, way * strength, point, point if seen == null else seen)
	# Braced for it: the reaction moves the attacker over but does not tip the bike.
	bike.apply_central_impulse(-impulse * tuning.recoil)
	landed.emit(target, kind, impulse)


## Takes a blow at a point in world space and returns the impulse that got through.
func _receive(attacker: Fighter, blow: RiderInput.Attack, impulse: Vector3, point: Vector3,
		touch: Vector3) -> Vector3:
	var right: Vector3 = bike.global_basis.x
	var push: int = 1 if impulse.dot(right) >= 0.0 else -1
	# The guard only covers the side it is raised on: a push to the right comes from the left.
	var blocked: bool = state == State.BLOCKING and side == -push
	var share: float = 1.0
	var per_impulse: float = tuning.punch_stagger
	var block_share: float = tuning.block_punch
	if blow == RiderInput.Attack.KICK:
		per_impulse = tuning.kick_stagger
		block_share = tuning.block_kick
	elif blow == RiderInput.Attack.SHOVE:
		per_impulse = tuning.shove_stagger
		block_share = tuning.block_shove
	if blocked:
		share = block_share
	var through: Vector3 = impulse * share
	var strength: float = through.length()
	bike.apply_impulse(through, point - bike.global_position)

	var unready: float = _shaken if since_hit < tuning.stack_window else 0.0
	var lean: float = bike.lean_angle()
	var way: float = push
	var share_of: float = 1.0
	if push * lean < 0.0:
		var over: float = smoothstep(tuning.lowside_from, tuning.lowside_full, absf(lean))
		way = lerpf(push, signf(lean), over)
		share_of = lerpf(1.0, tuning.lowside_share, over)
	# A rider braced behind a guard is not caught unready.
	var gain: float = 1.0 + tuning.stack_gain * unready * (tuning.block_stack if blocked else 1.0)
	var heeled: float = smoothstep(tuning.lean_gain_from, tuning.lean_gain_full, absf(lean)) \
			* (1.0 - smoothstep(tuning.lean_gain_ends, tuning.lean_gain_gone, absf(lean)))
	gain *= 1.0 + tuning.lean_gain * heeled
	if blow == RiderInput.Attack.SHOVE:
		var grip: float = Surfaces.get_surface(bike.rear_wheel.surface_id).grip if bike.rear_wheel.contact else 1.0
		gain *= 1.0 + tuning.shove_loose_gain * clampf((HARD_GRIP - grip) / HARD_GRIP, 0.0, 1.0)
	_stagger = way * share_of * strength * per_impulse * gain
	_stagger_left = tuning.stagger_seconds
	_shaken = minf(strength / tuning.kick_impulse, 1.0)
	# A rider just struck cannot get a foot down as well.
	bike.balance.shaken = maxf(bike.balance.shaken, _shaken)
	since_hit = 0.0
	last_attacker = attacker

	if figure != null:
		figure.apply_hit(point, through)
		HitEffects.play(bike, touch, through)
	was_hit.emit(attacker, blow, through, blocked)
	return through


## The side the nearest other rider is on; stays as it was with nobody about.
func _threat_side() -> int:
	var frame: Transform3D = bike.global_transform
	var nearest: float = tuning.threat_range * tuning.threat_range
	var found: int = side
	for node: Node in get_tree().get_nodes_in_group(GROUP):
		var other: Fighter = node as Fighter
		if other == self or not is_instance_valid(other.bike) or other.bike.is_crashed or other.bike.freeze:
			continue
		var to: Vector3 = other.bike.global_position - frame.origin
		if to.length_squared() < nearest:
			nearest = to.length_squared()
			found = 1 if to.dot(frame.basis.x) >= 0.0 else -1
	return found
