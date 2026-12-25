class_name Panga
extends BoneAttachment3D
## A panga that somebody carries: in the belt, where everybody sees it, or in the right hand. It falls
## to the ground when its owner does.

const MODEL: PackedScene = preload("res://assets/people/props/panga.glb")
const EDGE: float = 0.40 ## m from the grip to where it cuts
const LIES: float = 40.0 ## s that it lies on the ground
const GRIP: float = 0.088 ## m from the wrist to the middle of the hand
const PALM: float = 0.030 ## m from the wrist's middle to the middle of the handle
const BELT := Vector3(-0.175, 0.02, -0.03) ## from the hips' joint, in the person's space

var person: Person
var drawn: bool = false
var lean: float = 0.4 ## rad that the blade leans from the thumb to the fingers

var _blade: Node3D
var _hand: Basis # the hand's rest, turned back


## hidden: nobody sees it until it is drawn.
static func give(who: Person, hidden: bool = false) -> Panga:
	var one: Panga = of(who)
	if one != null:
		return one
	one = Panga.new()
	one.name = "Panga"
	one.person = who
	one._blade = MODEL.instantiate()
	one.add_child(one._blade)
	who._skeleton.add_child(one)
	one.visible = not hidden
	one._hand = (who._bones["RightHand"][3] as Basis).orthonormalized().inverse()
	one.belt()
	return one


static func of(who: Person) -> Panga:
	for child: Node in who._skeleton.get_children():
		if child is Panga and not child.is_queued_for_deletion():
			return child
	return null


static func forget(who: Person) -> void:
	var old: Panga = of(who)
	if old != null:
		old.queue_free()


## Into the belt, at the left, the handle up and forwards.
func belt() -> void:
	drawn = false
	bone_name = "Hips"
	var rest: Basis = (person._bones["Hips"][3] as Basis).orthonormalized().inverse()
	var down: Vector3 = Vector3(-0.10, -0.86, 0.50).normalized()
	var edge: Vector3 = Vector3(0.0, -0.50, -0.86)
	_blade.transform = Transform3D(rest * _turned(down, edge), rest * BELT)


func draw() -> void:
	drawn = true
	visible = true
	bone_name = "RightHand"
	lies(lean)


## In the hand, leaning so far to where the fingers point.
func lies(much: float) -> void:
	lean = much
	var fingers: Vector3 = _hand * Vector3.RIGHT
	var palm: Vector3 = _hand * Vector3.DOWN
	var thumb: Vector3 = fingers.cross(palm)
	var along: Vector3 = thumb * cos(much) + fingers * sin(much)
	var edge: Vector3 = fingers * cos(much) - thumb * sin(much)
	_blade.transform = Transform3D(_turned(along, edge), fingers * GRIP + palm * PALM)


## The middle of its edge, in the world.
func cuts() -> Vector3:
	return _blade.global_transform * Vector3(0.0, EDGE, 0.0)


## One that lies on the ground within reach, or null.
static func near(at: Vector3, tree: SceneTree) -> Node3D:
	for fallen: Node3D in tree.get_nodes_in_group(&"pangas"):
		if fallen.global_position.distance_to(at) < 1.3:
			return fallen
	return null


## Falls, and lies there for a while. ground: (Vector3) -> m, or unset.
func drop(way: Vector3 = Vector3.ZERO, ground: Callable = Callable()) -> void:
	if not is_inside_tree() or not visible:
		queue_free()
		return
	var fallen := Fallen.new()
	fallen.add_to_group(&"pangas")
	fallen.velocity = way.limit_length(2.0) + Vector3.UP * 0.9
	fallen.floor_ = ground.call(person.global_position) if ground.is_valid() else person.global_position.y
	person.get_parent().add_child(fallen)
	fallen.global_transform = _blade.global_transform.orthonormalized()
	_blade.reparent(fallen, false)
	_blade.transform = Transform3D.IDENTITY
	queue_free()


static func _turned(along: Vector3, edge: Vector3) -> Basis:
	return Basis(along.cross(-edge), along, -edge).orthonormalized()


## Turns over in the air, rings once on the ground and lies flat.
class Fallen extends Node3D:
	var velocity := Vector3.ZERO
	var floor_: float = 0.0

	var _time: float = 0.0
	var _lies: bool = false

	func _process(delta: float) -> void:
		_time += delta
		if _time > LIES:
			queue_free()
		if _lies:
			return
		velocity.y -= 9.8 * delta
		global_position += velocity * delta
		# The flat side comes to lie on the ground.
		var up: Vector3 = Vector3.UP * signf(global_basis.x.y + 0.001)
		var near: float = clampf(1.0 - (global_position.y - floor_) / 0.9, 0.05, 1.0)
		var turn := Quaternion(global_basis.x.normalized(), up)
		global_basis = Basis(Quaternion.IDENTITY.slerp(turn, minf(delta * 14.0 * near, 1.0))) * global_basis
		if global_position.y < floor_ + 0.02:
			global_position.y = floor_ + 0.02
			velocity = Vector3(velocity.x * 0.4, -velocity.y * 0.25, velocity.z * 0.4)
			_lies = velocity.length() < 0.35 and absf(global_basis.x.y) > 0.98
