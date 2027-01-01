class_name BeachedBoats
extends Node3D
## Boats pulled up on the sand, each leaning to one side on its keel.

const LEAN: float = 0.2 ## radians


## map: gives the height of the ground; spots: [x, z, the way the bow points in radians] of each.
func setup(map: Node3D, spots: Array) -> void:
	for i: int in spots.size():
		var at := Vector3(spots[i][0], 0.0, spots[i][1])
		at.y = map.call(&"height_at", map.global_transform * at if map.is_inside_tree() else at)
		var bow := Vector3(sin(float(spots[i][2])), 0.0, cos(float(spots[i][2])))
		# The keel lies on the sand, whichever way that slopes.
		var ahead: Vector3 = at + bow * 2.5
		ahead.y = map.call(&"height_at", map.global_transform * ahead if map.is_inside_tree() else ahead)
		var body := StaticBody3D.new()
		body.transform = Transform3D(Basis.looking_at(ahead - at) * Basis(Vector3.BACK, LEAN if i % 2 == 0 else -LEAN), at)
		var box := BoxShape3D.new()
		box.size = Vector3(1.4, 0.8, 6.8)
		var shape := CollisionShape3D.new()
		shape.shape = box
		shape.position.y = 0.42
		body.add_child(shape)
		var model := BoatModel.new()
		body.add_child(model)
		model.build(i + 2, i % 3 == 0)
		add_child(body)
