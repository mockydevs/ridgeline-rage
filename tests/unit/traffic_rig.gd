class_name TrafficRig
extends RefCounted
## Shared rig for the traffic tests: roads made up on flat ground, traffic stepped by hand, and
## its own measure of who is on top of whom.

var case: TestCase
var traffic: Traffic
var bikes: Array[Node3D] = []


static func flat(_at: Vector3) -> float:
	return 0.0


static func road(kind: String, corners: Array) -> Dictionary:
	# Corners are rounded off, as real roads are.
	var points: Array = [corners[0]]
	for i: int in range(1, corners.size() - 1):
		var at := Vector2(corners[i][0], corners[i][1])
		var before := Vector2(corners[i - 1][0], corners[i - 1][1])
		var after := Vector2(corners[i + 1][0], corners[i + 1][1])
		var reach: float = minf(30.0, minf(at.distance_to(before), at.distance_to(after)) * 0.45)
		var a: Vector2 = at + (before - at).normalized() * reach
		var b: Vector2 = at + (after - at).normalized() * reach
		for k: int in 13:
			var t: float = k / 12.0
			var p: Vector2 = a.lerp(at, t).lerp(at.lerp(b, t), t)
			points.append([p.x, p.y])
	points.append(corners[-1])
	return {"kind": kind, "points": road_dense(points)}


static func road_dense(points: Array) -> Array:
	var dense: Array = [points[0]]
	for i: int in range(1, points.size()):
		var a := Vector2(points[i - 1][0], points[i - 1][1])
		var b := Vector2(points[i][0], points[i][1])
		var count: int = ceili(a.distance_to(b) / 3.0)
		for k: int in range(1, count + 1):
			var p: Vector2 = a.lerp(b, float(k) / count)
			dense.append([p.x, p.y])
	return dense


## North along x = 0, round a half circle of the given radius and back south.
static func hairpin(kind: String, radius: float) -> Dictionary:
	var points: Array = [[0.0, 0.0], [0.0, -90.0]]
	for i: int in range(1, 24):
		var a: float = PI * i / 24.0
		points.append([radius - cos(a) * radius, -90.0 - sin(a) * radius])
	points.append([radius * 2.0, -90.0])
	points.append([radius * 2.0, 0.0])
	return {"kind": kind, "points": road_dense(points)}


func _init(p_case: TestCase, roads: Array, height: Callable = TrafficRig.flat, seed_value: int = 1) -> void:
	case = p_case
	traffic = Traffic.new()
	traffic.spawning = false
	traffic.drawing = false
	traffic.setup(roads, height, seed_value)
	case.tree.root.add_child(traffic)
	traffic.set_physics_process(false)


func bike(at: Vector3, body: bool = false) -> Node3D:
	var node: Node3D
	if body:
		var rigid := RigidBody3D.new()
		rigid.gravity_scale = 0.0
		rigid.collision_layer = 0
		rigid.collision_mask = 0
		node = rigid
	else:
		node = Node3D.new()
	case.tree.root.add_child(node)
	node.global_position = at
	traffic.track(node)
	bikes.append(node)
	return node


## The lane of a kind of road nearest to a point and heading roughly that way.
func lane_at(x: float, z: float, heading: Vector3) -> Dictionary:
	var best: Dictionary = {}
	for found: Dictionary in traffic.net.near(Vector3(x, 0.0, z), 8.0):
		var lane: RoadNet.Lane = traffic.net.lanes[found["lane"]]
		if lane.node < 0 and lane.heading(found["s"]).dot(heading) > 0.7 \
				and (best.is_empty() or found["distance"] < best["distance"]):
			best = found
	return best


func close() -> void:
	for node: Node3D in bikes:
		node.free()
	traffic.free()


## Whether two rectangles on the ground share any of it.
static func overlap(a: Transform3D, a_half: Vector2, b: Transform3D, b_half: Vector2) -> bool:
	var axes: Array[Vector2] = []
	var corners: Array[PackedVector2Array] = []
	for pair: Array in [[a, a_half], [b, b_half]]:
		var t: Transform3D = pair[0]
		var right: Vector2 = Vector2(t.basis.x.x, t.basis.x.z).normalized()
		var back: Vector2 = Vector2(t.basis.z.x, t.basis.z.z).normalized()
		var at := Vector2(t.origin.x, t.origin.z)
		var half: Vector2 = pair[1]
		axes.append(right)
		axes.append(back)
		corners.append(PackedVector2Array([at + right * half.x + back * half.y, at - right * half.x + back * half.y,
				at + right * half.x - back * half.y, at - right * half.x - back * half.y]))
	for axis: Vector2 in axes:
		var low: PackedFloat32Array = [INF, INF]
		var high: PackedFloat32Array = [-INF, -INF]
		for n: int in 2:
			for p: Vector2 in corners[n]:
				low[n] = minf(low[n], p.dot(axis))
				high[n] = maxf(high[n], p.dot(axis))
		if high[0] <= low[1] or high[1] <= low[0]:
			return false
	return true


## The rectangles a vehicle covers: itself and its trailer.
static func footprints(v: TrafficVehicle) -> Array:
	var result: Array = [[Transform3D(v.basis, v.position), Vector2(v.kind.width, v.kind.length) * 0.5]]
	if v.trailer != null:
		# The trailer runs 12.4 m back from 1.2 m ahead of its hitch.
		var middle: float = v.hitch.z - 1.2 + v.trailer.length * 0.5
		result.append([Transform3D(v.trailer_basis, v.trailer_position + v.trailer_basis.z * middle),
				Vector2(v.trailer.width, v.trailer.length) * 0.5])
	return result


static func collide(a: TrafficVehicle, b: TrafficVehicle) -> bool:
	if a.position.distance_squared_to(b.position) > 1600.0:
		return false
	for one: Array in footprints(a):
		for other: Array in footprints(b):
			if overlap(one[0], one[1], other[0], other[1]):
				return true
	return false


static func hits(v: TrafficVehicle, at: Vector3, half: Vector2) -> bool:
	for part: Array in footprints(v):
		if overlap(part[0], part[1], Transform3D(Basis.IDENTITY, at), half):
			return true
	return false
