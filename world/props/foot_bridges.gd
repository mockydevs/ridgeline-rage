class_name FootBridges
extends Node3D
## Where people cross a highway of two carriageways: a bridge for walkers with stairs along either verge, and at the foot
## of each a stage where matatus halt: a shelter with a bench on a paved strip. Told where by "footbridges" of the
## road in map.json: [x, z] on its middle.

const CLEAR: float = 5.9 ## m from the tarmac to the underside
const WIDE: float = 2.6 ## m
const VERGE: float = 3.4 ## m from the edge of the road to the middle of the stairs
const RUN: float = 17.0 ## m that the stairs take along the road
const STAGE: float = 27.0 ## m from the bridge back to the middle of the stage
const RAIL: float = 1.25 ## m high
const SEEN_TO: float = 900.0 ## m
const CONCRETE := Color(0.63, 0.61, 0.57)
const STEEL := Color(0.20, 0.36, 0.30)
const ROOF := Color(0.16, 0.34, 0.27)


static func put_on(region: RegionMap) -> FootBridges:
	var made: FootBridges = null
	for road: Dictionary in region.roads():
		for spot: Array in road.get("footbridges", []):
			if made == null:
				made = FootBridges.new()
				made.name = "FootBridges"
				region.add_child(made)
			var at := Vector2(spot[0], spot[1])
			made.build(at, heading(road, at), RoadNet.half_of(road, 4.6), region.ground())
	return made


## The way the road runs at a place on it.
static func heading(road: Dictionary, at: Vector2) -> Vector2:
	var line: PackedVector2Array = RoadNet.centre_line(road["points"])
	var near: int = 0
	for n: int in line.size():
		if line[n].distance_squared_to(at) < line[near].distance_squared_to(at):
			near = n
	return (line[mini(near + 2, line.size() - 1)] - line[maxi(near - 2, 0)]).normalized()


func build(at: Vector2, along: Vector2, half: float, ground: Callable) -> void:
	var body := StaticBody3D.new()
	add_child(body)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	# In its own frame the road runs along z, forward is -z, and y 0 is the tarmac below the middle.
	var forward := Vector3(along.x, 0.0, along.y)
	var frame := Transform3D(Basis.looking_at(forward), Vector3(at.x, 0.0, at.y))
	var top: float = -INF
	for part: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
		top = maxf(top, float(ground.call(frame * Vector3(half * part, 0.0, 0.0))))
	frame.origin.y = top
	var low := func(x: float, z: float) -> float: return float(ground.call(frame * Vector3(x, 0.0, z))) - top
	var out: float = half + VERGE
	var deck: float = CLEAR + 0.35
	_part(tool, body, Vector3(0.0, deck - 0.2, 0.0), Vector3(out * 2.0 + WIDE, 0.4, WIDE), CONCRETE)
	for z: float in [-WIDE * 0.5, WIDE * 0.5]:
		# Open towards the stairs, which go on from the ends, forward on one side and back on the other.
		_fence(tool, body, Vector3(-out + WIDE * 0.5, deck, z), Vector3(out - WIDE * 0.5, deck, z))
	ParkMesh.box(tool, Vector3(0.0, CLEAR * 0.5, 0.0), Vector3(0.7, CLEAR, 1.4), CONCRETE.darkened(0.1))
	for side: float in [-1.0, 1.0]:
		var x: float = out * side
		var foot: float = low.call(x, 0.0)
		_part(tool, body, Vector3(x, (deck - 0.4 + foot - 0.5) * 0.5, 0.0), Vector3(0.8, deck - 0.4 - foot + 0.5, 1.6), CONCRETE.darkened(0.1))
		_fence(tool, body, Vector3(x + side * WIDE * 0.5, deck, -WIDE * 0.5), Vector3(x + side * WIDE * 0.5, deck, WIDE * 0.5))
		# Kenya drives on the left: on the left side traffic goes forward, so its stage lies behind the bridge.
		var ahead: float = 1.0 if side < 0.0 else -1.0 # +z is back
		_fence(tool, body, Vector3(x - WIDE * 0.5, deck, -ahead * WIDE * 0.5), Vector3(x + WIDE * 0.5, deck, -ahead * WIDE * 0.5))
		var end: float = ahead * (WIDE * 0.5 + RUN)
		_stairs(tool, body, Vector3(x, deck, ahead * WIDE * 0.5), Vector3(x, float(low.call(x, end)), end))
		_stage(tool, body, x, ahead * STAGE, side, low)
	body.transform = frame
	if DisplayServer.get_name() == "headless":
		return
	var shown := MeshInstance3D.new()
	shown.mesh = tool.commit()
	shown.transform = frame
	shown.visibility_range_end = SEEN_TO
	var look := StandardMaterial3D.new()
	look.vertex_color_use_as_albedo = true
	look.vertex_color_is_srgb = true
	look.roughness = 0.8
	shown.material_override = look
	add_child(shown)


static func _part(tool: SurfaceTool, body: StaticBody3D, at: Vector3, size: Vector3, colour: Color, turned: Basis = Basis.IDENTITY) -> void:
	ParkMesh.box(tool, at, size, colour, turned)
	RoadDecks._solid(body, size, turned, at)


static func _fence(tool: SurfaceTool, body: StaticBody3D, from: Vector3, to: Vector3) -> void:
	var long: float = from.distance_to(to)
	for high: float in [0.45, 0.85, RAIL]:
		ParkMesh.beam(tool, from + Vector3.UP * high, to + Vector3.UP * high, 0.05, STEEL)
	var posts: int = maxi(ceili(long / 1.6), 1)
	for n: int in posts + 1:
		ParkMesh.box(tool, from.lerp(to, float(n) / posts) + Vector3.UP * RAIL * 0.5, Vector3(0.06, RAIL, 0.06), STEEL)
	RoadDecks._solid(body, Vector3(0.1, RAIL, long), Basis.looking_at(to - from), (from + to) * 0.5 + Vector3.UP * RAIL * 0.5)


static func _stairs(tool: SurfaceTool, body: StaticBody3D, from: Vector3, to: Vector3) -> void:
	var steps: int = ceili((from.y - to.y) / 0.17)
	var tread: float = absf(to.z - from.z) / steps
	for n: int in steps:
		var middle: Vector3 = from.lerp(to, (n + 0.5) / steps)
		ParkMesh.box(tool, middle + Vector3.DOWN * 0.2, Vector3(WIDE, 0.34, tread + 0.02), CONCRETE.darkened(0.06 * (n % 2)))
	var slope := Basis.looking_at(to - from)
	RoadDecks._solid(body, Vector3(WIDE, 0.3, from.distance_to(to)), slope, (from + to) * 0.5 - slope.y * 0.15)
	for side: float in [-1.0, 1.0]:
		var beside := Vector3(side * WIDE * 0.5, 0.0, 0.0)
		_fence(tool, body, from + beside, to + beside)
	var prop: Vector3 = from.lerp(to, 0.45)
	_part(tool, body, Vector3(prop.x, (prop.y + to.y) * 0.5 - 0.4, prop.z), Vector3(0.6, prop.y - to.y, 0.6), CONCRETE.darkened(0.1))


## side: -1 left of the middle, 1 right of it.
static func _stage(tool: SurfaceTool, body: StaticBody3D, x: float, z: float, side: float, low: Callable) -> void:
	var floor_: float = -INF
	for part: float in [-1.0, 0.0, 1.0]:
		floor_ = maxf(floor_, low.call(x, z + part * 5.0))
	floor_ += 0.16
	_part(tool, body, Vector3(x, floor_ - 0.5, z), Vector3(WIDE + 0.6, 1.0, 14.0), CONCRETE.darkened(0.18))
	for post: float in [-3.6, 0.0, 3.6]:
		_part(tool, body, Vector3(x + side * 1.2, floor_ + 1.25, z + post), Vector3(0.1, 2.5, 0.1), STEEL)
	ParkMesh.box(tool, Vector3(x + side * 0.45, floor_ + 2.55, z), Vector3(2.3, 0.09, 8.4), ROOF, Basis(Vector3.BACK, side * 0.09))
	ParkMesh.box(tool, Vector3(x + side * 1.22, floor_ + 1.35, z), Vector3(0.05, 1.5, 7.2), ROOF.lightened(0.25))
	_part(tool, body, Vector3(x + side * 0.85, floor_ + 0.42, z), Vector3(0.42, 0.08, 6.6), Color(0.45, 0.33, 0.20))
	for leg: float in [-2.8, 0.0, 2.8]:
		ParkMesh.box(tool, Vector3(x + side * 0.85, floor_ + 0.2, z + leg), Vector3(0.34, 0.4, 0.1), CONCRETE)
