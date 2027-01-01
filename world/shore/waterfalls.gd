class_name Waterfalls
extends Node3D
## Water that falls free over an edge: two sheets of it, one before the other, torn into strands on the way down, and the
## spray that stands over the pool. Told where by "falls" in map_data/rivers.json: {at, way, top, foot, wide}.

const ROWS: int = 20
const LIP: float = 0.1 ## of the sheet that lies on the river
const ACROSS: int = 6
const SPRAY: float = 0.5 ## of the height of the fall
const SEEN_TO: float = 5000.0 ## m


static func put_on(region: Node3D, falls: Array) -> Waterfalls:
	if falls.is_empty():
		return null
	var made := Waterfalls.new()
	made.name = "Waterfalls"
	var look := ShaderMaterial.new()
	look.shader = load("res://world/shore/waterfall.gdshader")
	var spray: Array = []
	for fall: Dictionary in falls:
		var high: float = float(fall["top"]) - float(fall["foot"])
		var shown := MeshInstance3D.new()
		shown.mesh = sheets(high, float(fall["wide"]))
		shown.material_override = look
		shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shown.visibility_range_end = SEEN_TO
		var way := Vector3(fall["way"][0], 0.0, fall["way"][1])
		shown.transform = Transform3D(Basis(way.cross(Vector3.UP), Vector3.UP, -way), Vector3(fall["at"][0], fall["top"], fall["at"][1]))
		made.add_child(shown)
		for n: int in 5:
			var foot: Vector3 = shown.transform * Vector3((n - 2) * high * 0.07, 0.0, -reach(high) - 1.0 - (2 - absi(n - 2)) * high * 0.04)
			spray.append([foot.x, foot.z, high * SPRAY * [0.55, 0.8, 1.0, 0.75, 0.6][n]])
	region.add_child(made)
	var ground: Callable = func(at: Vector3) -> float:
		var nearest: Dictionary = falls[0]
		for fall: Dictionary in falls:
			if Vector2(at.x - fall["at"][0], at.z - fall["at"][1]).length_squared() < Vector2(at.x - nearest["at"][0], at.z - nearest["at"][1]).length_squared():
				nearest = fall
		return nearest["foot"]
	SteamVents.put_on(region, spray, ground)
	return made


## How far out from the edge the water has come when it is down.
static func reach(high: float) -> float:
	return 2.2 + 0.55 * sqrt(high)


## x across, y up from the edge, -z downstream.
static func sheets(high: float, wide: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sheet: int in 2:
		var first: int = sheet * (ROWS + 1) * (ACROSS + 1)
		for row: int in ROWS + 1:
			var t: float = float(row) / ROWS
			# First it runs over the edge, then it falls as anything does that is thrown forward.
			var falls: float = maxf(t - LIP, 0.0) / (1.0 - LIP)
			var down: float = high * falls * falls
			var out: float = lerpf(-2.5, 0.8, t / LIP) if t < LIP else 0.8 + (reach(high) - 0.8 + sheet * 0.7) * falls
			var half: float = wide * 0.42 * (1.0 + (0.35 + 0.35 * sheet) * t)
			for column: int in ACROSS + 1:
				var side: float = float(column) / ACROSS * 2.0 - 1.0
				st.set_color(Color(falls, sheet, absf(side)))
				st.set_uv(Vector2(side * half, down))
				st.set_normal(Vector3(side * 0.5, 0.3, -1.0).normalized())
				st.add_vertex(Vector3(side * half, 0.12 - down, -out + 0.5 * side * side * falls))
		for row: int in ROWS:
			for column: int in ACROSS:
				var i: int = first + row * (ACROSS + 1) + column
				for corner: int in [i, i + ACROSS + 1, i + 1, i + 1, i + ACROSS + 1, i + ACROSS + 2]:
					st.add_index(corner)
	return st.commit()
