class_name RideTricks
extends Node
## Tricks of one ride: hears the trick control while the bike is in the air, runs the rules, poses the
## rider and shows the points. Call step() after the bike's own step and before the next.

const LOOK_AHEAD: float = 3.0 ## s of flight looked along for the ground
const LOOK_STEP: float = 0.12 ## s
const AIR_AFTER: float = 0.12 ## s off the ground, short of which it was only a bump
const PLACE: float = 20.0 ## m: jumps from the same such square are the same jump
const PLAIN: Vector2 = Vector2(0.0, -1.0) ## the trick for the control alone, no direction

var engine := TrickEngine.new()
var readout := TrickReadout.new()
var pose := TrickPose.new()

var _velocity: Vector3 = Vector3.ZERO ## as it was in the air
var _jump: StringName = &""


func _init() -> void:
	name = "Tricks"


func _ready() -> void:
	add_child(readout)


## What the bike is to do with input: in the air the trick control has the stick, and no blows are struck.
func take(input: RiderInput, bike: Bike) -> void:
	if not input.trick or not flying(bike):
		return
	input.steer = 0.0
	input.weight = 0.0
	input.attack = RiderInput.Attack.NONE
	input.block = false
	input.indicator = 0 # the same button on a gamepad


static func flying(bike: Bike) -> bool:
	return not bike.front_wheel.contact and not bike.rear_wheel.contact and bike.body_contacts == 0


## held and direction as the player gave them, before take().
func step(delta: float, bike: Bike, held: bool, direction: Vector2) -> void:
	var airborne: bool = not bike.is_crashed and flying(bike)
	var turned := Vector3.ZERO
	var down: float = 0.0
	var left: float = -1.0
	if airborne:
		_velocity = bike.linear_velocity
		if bike.air_time < AIR_AFTER:
			_jump = StringName("%d %d" % [roundi(bike.global_position.x / PLACE), roundi(bike.global_position.z / PLACE)])
			return
		if held:
			left = time_left(bike)
	elif not bike.is_crashed:
		var normal: Vector3 = bike.rear_wheel.normal if bike.rear_wheel.contact else bike.front_wheel.normal
		turned = off_ground(bike.global_basis, normal, _velocity)
		down = maxf(-_velocity.dot(normal), 0.0)
	var towards: Vector2 = PLAIN if direction.length() < 0.35 else direction
	var outcome: Dictionary = engine.step(delta, airborne, held, towards, left, bike.assist != Bike.Assist.SIMULATION,
			bike.mass, turned.x, turned.y, turned.z, down, bike.is_crashed, _jump)
	if not outcome.is_empty():
		engine.apply_landing_to_balance(bike.balance, outcome)
	pose.want = engine.active_pose()


## The points, once a frame.
func show(delta: float) -> void:
	readout.update_from(engine.snapshot(), delta)


func drop() -> void:
	engine.abort()
	pose.reset()


## Pitch, roll and how far the bike points off its way, rad, against the ground it comes down on.
static func off_ground(basis: Basis, normal: Vector3, velocity: Vector3) -> Vector3:
	var pitch: float = asin(clampf(-basis.z.dot(normal), -1.0, 1.0))
	var roll: float = asin(clampf(-basis.x.dot(normal), -1.0, 1.0))
	var way: Vector3 = velocity.slide(normal)
	var heading: Vector3 = (-basis.z).slide(normal)
	var yaw: float = way.signed_angle_to(heading, normal) if way.length() > 3.0 and heading.length() > 0.1 else 0.0
	return Vector3(pitch, roll, yaw)


## Seconds until the bike comes down, going by its flight; -1 when no ground is met for a while.
static func time_left(bike: Bike) -> float:
	var space: PhysicsDirectSpaceState3D = bike.get_world_3d().direct_space_state
	var at: Vector3 = bike.global_position
	var speed: Vector3 = bike.linear_velocity
	var time: float = 0.0
	while time < LOOK_AHEAD:
		var next: Vector3 = at + speed * LOOK_STEP + Vector3.DOWN * (4.9 * LOOK_STEP * LOOK_STEP)
		var query := PhysicsRayQueryParameters3D.create(at, next, bike.collision_mask, [bike.get_rid()])
		var hit: Dictionary = space.intersect_ray(query)
		if not hit.is_empty():
			return time + LOOK_STEP * at.distance_to(hit["position"]) / maxf(at.distance_to(next), 0.01)
		at = next
		speed += Vector3.DOWN * (9.8 * LOOK_STEP)
		time += LOOK_STEP
	return -1.0


## The machine laid over under its rider for a whip.
func turn(at: Transform3D) -> Transform3D:
	var whip: float = deg_to_rad(float(engine.active_pose().get(&"bike_whip_deg", 0.0)))
	if whip == 0.0:
		return at
	var centre := Vector3(0.0, 0.7, 0.0)
	var by := Basis(Vector3.UP, whip * 0.55) * Basis(Vector3.BACK, whip * 0.8)
	return at * Transform3D(by, centre - by * centre)


func bar_turn() -> float:
	return deg_to_rad(float(engine.active_pose().get(&"bar_turn_deg", 0.0)))
