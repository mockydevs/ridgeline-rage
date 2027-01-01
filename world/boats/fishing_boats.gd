class_name FishingBoats
extends Node3D
## Sailing boats going slowly round their fishing grounds. They keep to their line; the player's boat
## bumps into them, they do not give way.

const SPEED: float = 1.6 ## m/s
const ROUND: float = 45.0 ## m, half the length of a round

const NEAR: float = 160.0 ## m
const RARELY: int = 8 ## physics steps between two of a boat further off

var boats: Array[AnimatableBody3D] = []
var _middles: PackedVector3Array = []
var _turns: PackedFloat32Array = []
var _tick: int = 0


## grounds: the middles of their rounds, their height that of the water.
func setup(grounds: Array) -> void:
	for ground: Vector3 in grounds:
		var body := AnimatableBody3D.new()
		body.sync_to_physics = false
		body.collision_layer = 1
		body.collision_mask = 0
		var box := BoxShape3D.new()
		box.size = Vector3(1.6, 1.0, 7.0)
		var shape := CollisionShape3D.new()
		shape.shape = box
		shape.position.y = 0.4
		body.add_child(shape)
		var model := BoatModel.new()
		body.add_child(model)
		model.build(boats.size() + 1, true)
		for who: int in 2:
			var fisher := Person.new()
			model.add_child(fisher)
			fisher.setup(boats.size() * 3 + who + 5)
			fisher.sitting = true
			fisher.seat = BoatModel.BENCH - BoatModel.BOARDS
			fisher.position = model.seats()[4 if who == 0 else 8]
		add_child(body)
		boats.append(body)
		_middles.append(ground)
		_turns.append(boats.size() * 2.1)
	_physics_process(0.0)


func _physics_process(delta: float) -> void:
	_tick += 1
	var camera: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	for i: int in boats.size():
		# Whoever is far off sees no difference, and everything aboard moves with the boat.
		if delta > 0.0 and camera != null and camera.global_position.distance_squared_to(boats[i].global_position) > NEAR * NEAR:
			if (_tick + i) % RARELY != 0:
				continue
			_turns[i] += delta * (RARELY - 1) * SPEED / ROUND
		_turns[i] += delta * SPEED / ROUND
		var a: float = _turns[i]
		var way := Vector3(-sin(a), 0.0, cos(a) * 0.6).normalized()
		var at: Vector3 = _middles[i] + Vector3(cos(a), 0.0, sin(a) * 0.6) * ROUND
		at.y = _middles[i].y - 0.17 + sin(a * 23.0) * 0.03
		boats[i].global_transform = Transform3D(Basis.looking_at(way) * Basis(Vector3.BACK, -0.06 + 0.02 * sin(a * 31.0)), at)
