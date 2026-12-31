class_name Tusks
extends Node3D
## A pair of giant tusks of sheet metal over one side of a street: each springs from its own pavement, and their
## points cross high over the middle.

const HIGH: float = 9.6 ## m over the road, at the points
const THICK: float = 0.62 ## m from the middle to the skin, at the foot
const STEPS: int = 22
const SIDES: int = 14


## at: near the middle of the carriageway they stand over.
func build(map: CityMap, at: Vector2) -> void:
	name = "Tusks"
	var best: float = INF
	var middle: Vector2 = at
	var way := Vector2.RIGHT
	var wide: float = 7.0
	for street: Dictionary in map.streets():
		var line: Array = street["line"]
		for i: int in range(1, line.size()):
			var a := Vector2(line[i - 1][0], line[i - 1][1])
			var b := Vector2(line[i][0], line[i][1])
			var near: Vector2 = Geometry2D.get_closest_point_to_segment(at, a, b)
			if near.distance_to(at) < best and a != b:
				best = near.distance_to(at)
				middle = near
				way = (b - a).normalized()
				wide = float(street["width"])
	var across := Vector2(-way.y, way.x)
	var half: float = wide * 0.5 + THICK + 0.55
	var skin := SurfaceTool.new()
	skin.begin(Mesh.PRIMITIVE_TRIANGLES)
	var foot: float = map.ground_at(middle)
	var body := StaticBody3D.new()
	for hand: float in [1.0, -1.0]:
		# They pass one another, one a little before the other.
		var stands: Vector2 = across * half * hand
		var ground: float = map.ground_at(middle + stands) + CityMap.KERB - foot
		var line := PackedVector3Array()
		for n: int in STEPS + 1:
			var part: float = float(n) / STEPS
			# Bulging out at first, then over the street and past its middle.
			var side: float = half * (1.0 + 0.16 * sin(part * PI) - 1.30 * pow(part, 2.1))
			var spot: Vector2 = across * side * hand + way * hand * 0.42 * part
			line.append(Vector3(spot.x, lerpf(ground - 0.1, HIGH, pow(part, 0.86)), spot.y))
		_tusk(skin, line)
		ParkMesh.post(skin, Vector3(stands.x, ground - 0.4, stands.y), 0.75, THICK * 1.5, THICK * 1.4, 12, Color(0.52, 0.51, 0.48))
		var post := CollisionShape3D.new()
		var tube := CylinderShape3D.new()
		tube.radius = THICK * 1.3
		tube.height = 5.0
		post.shape = tube
		post.position = Vector3(stands.x, ground + 2.3, stands.y)
		body.add_child(post)
	var metal := StandardMaterial3D.new()
	metal.vertex_color_use_as_albedo = true
	metal.vertex_color_is_srgb = true
	metal.metallic = 0.25
	metal.roughness = 0.42
	var shown := MeshInstance3D.new()
	shown.mesh = skin.commit()
	shown.material_override = metal
	add_child(shown)
	add_child(body)
	position = Vector3(middle.x, foot, middle.y)


## A round horn along that line, thick at its foot, with the seams of the sheets it is made of.
static func _tusk(skin: SurfaceTool, line: PackedVector3Array) -> void:
	var rings: Array[PackedVector3Array] = []
	for n: int in line.size():
		var along: Vector3 = (line[mini(n + 1, line.size() - 1)] - line[maxi(n - 1, 0)]).normalized()
		var right: Vector3 = along.cross(Vector3.FORWARD if absf(along.z) < 0.8 else Vector3.RIGHT).normalized()
		var up: Vector3 = right.cross(along)
		var part: float = float(n) / (line.size() - 1)
		var thick: float = THICK * (1.0 - pow(part, 1.7)) + 0.02
		var ring := PackedVector3Array()
		for k: int in SIDES + 1:
			ring.append(line[n] + (right * cos(TAU * k / SIDES) + up * sin(TAU * k / SIDES)) * thick)
		rings.append(ring)
	for n: int in line.size() - 1:
		var colour: Color = Color(0.84, 0.83, 0.79) if n % 4 != 0 else Color(0.76, 0.75, 0.71)
		for k: int in SIDES:
			var a: Vector3 = rings[n][k]
			var b: Vector3 = rings[n][k + 1]
			var c: Vector3 = rings[n + 1][k + 1]
			var d: Vector3 = rings[n + 1][k]
			ParkMesh.quad(skin, a, b, c, d, (a + b) * 0.5 - line[n], colour)
