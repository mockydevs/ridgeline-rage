class_name Sight
## What the camera that looks now can see. Worked out once a frame, however many people ask.

static var _frame: int = -1
static var _of: int = 0 ## the camera it was worked out for
static var _eye := Vector3.ZERO
static var _edges: Array[Plane] = []


## The camera that shows `node`, or null.
static func camera(node: Node) -> Camera3D:
	var view: Viewport = node.get_viewport()
	return view.get_camera_3d() if view != null else null


## Whether anything within `round_` m of `at` is in the picture.
static func covers(by: Camera3D, at: Vector3, round_: float) -> bool:
	var now: int = Engine.get_process_frames()
	if now != _frame or by.get_instance_id() != _of:
		_frame = now
		_of = by.get_instance_id()
		_eye = by.global_position
		_edges = by.get_frustum()
		_edges.remove_at(1) # how far it draws does not matter here
		_edges.remove_at(0)
	if at.distance_squared_to(_eye) < round_ * round_:
		return true
	for edge: Plane in _edges:
		if edge.distance_to(at) > round_:
			return false
	return true
