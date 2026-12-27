extends TestCase
## The road vehicles: the nodes and materials the traffic code relies on, real sizes, triangle budgets
## and wheels that stand on the ground.

const DIR: String = "res://assets/vehicles"
const FOUR: Array[String] = ["Wheel_FL", "Wheel_FR", "Wheel_RL", "Wheel_RR"]
const SIX: Array[String] = ["Wheel_FL", "Wheel_FR", "Wheel_RL", "Wheel_RR", "Wheel_R2L", "Wheel_R2R"]
const TRAILER: Array[String] = ["Wheel_RL", "Wheel_RR", "Wheel_R2L", "Wheel_R2R", "Wheel_R3L", "Wheel_R3R"]
## length, width (without mirrors), height, wheelbase (0 for trailers), most LOD0 triangles
const VEHICLES: Dictionary = {
	"saloon": [4.3, 1.70, 1.45, 2.55, 18000],
	"hatch": [3.7, 1.65, 1.50, 2.40, 18000],
	"estate": [4.45, 1.70, 1.50, 2.60, 18000],
	"pickup": [5.1, 1.80, 1.75, 3.05, 18000],
	"matatu": [4.9, 1.75, 2.10, 2.60, 18000],
	"minibus": [7.6, 2.20, 3.00, 4.20, 25000],
	"coach": [11.0, 2.50, 3.40, 5.60, 25000],
	"lorry": [6.4, 2.20, 2.80, 3.50, 25000],
	"truck": [6.0, 2.50, 3.40, 3.40, 25000],
	"trailer_box": [12.4, 2.50, 3.90, 0.0, 25000],
	"trailer_tank": [12.4, 2.50, 3.50, 0.0, 25000],
	"tuktuk": [2.75, 1.35, 1.80, 1.95, 18000],
	# the 2020s fleet
	"tractor_kifaru": [6.62, 2.5, 3.9, 3.9, 25000],
	"tractor_nyati": [6.62, 2.5, 3.82, 3.9, 25000],
	"suv_ev": [4.54, 1.9, 1.68, 2.9, 18000],
	"hatch_ev": [3.75, 1.74, 1.56, 2.55, 18000],
	"suv_4x4": [4.95, 1.98, 1.98, 2.86, 18000],
	"hatch_new": [4.28, 1.8, 1.47, 2.66, 18000],
	"saloon_new": [4.75, 1.84, 1.45, 2.82, 18000],
	"pickup_new": [5.3, 1.89, 1.9, 3.2, 18000],
	"matatu_new": [5.4, 1.95, 2.55, 3.33, 18000],
	"coach_new": [12.1, 2.55, 3.73, 6.4, 25000],
	"coach_upepo": [12.1, 2.55, 3.73, 6.4, 25000],
	"coach_savanna": [12.1, 2.55, 3.73, 6.4, 25000],
	"box_truck": [7.3, 2.5, 3.3, 4.4, 25000],
	"box_truck_beba": [7.3, 2.5, 3.3, 4.4, 25000],
	"box_truck_rift": [7.3, 2.5, 3.3, 4.4, 25000],
	"tipper": [8.85, 2.5, 3.2, 5.9, 25000],
	"bus_ev": [10.9, 2.55, 3.34, 5.6, 25000],
	"trailer_curtain": [12.4, 2.5, 3.9, 0.0, 25000],
	"trailer_cold": [12.4, 2.5, 3.9, 0.0, 25000],
	"trailer_flat": [12.4, 2.5, 3.9, 0.0, 25000],
	"trailer_covered": [12.4, 2.5, 3.8, 0.0, 25000],
}
const MATERIALS: Array[String] = ["paint", "art", "trim", "glass", "metal", "rubber", "cargo", "light_front",
	"light_brake", "light_turn_L", "light_turn_R", "interior"]
const EIGHT: Array[String] = ["Wheel_FL", "Wheel_FR", "Wheel_F2L", "Wheel_F2R", "Wheel_RL", "Wheel_RR", "Wheel_R2L",
	"Wheel_R2R"]
const TRACTORS: Array[String] = ["truck", "tractor_kifaru", "tractor_nyati"]
const TRAILERS: Array[String] = ["trailer_box", "trailer_tank", "trailer_curtain", "trailer_flat", "trailer_covered", "trailer_cold"]
const LIVERIED: Array[String] = ["matatu", "minibus", "matatu_new"]
const LODS: Array[String] = ["Body", "Body_LOD1", "Body_LOD2"]
## Models a player can drive: their people are nodes of their own, to be hidden.
const PEOPLED: Array[String] = ["saloon_new", "pickup_new"]
const PEOPLE: Array[String] = ["Body_Driver", "Body_Passengers"]


func _wheel_names(id: String) -> Array[String]:
	if id.begins_with("trailer"):
		return TRAILER
	if id in TRACTORS:
		return SIX
	if id == "tipper":
		return EIGHT
	if id == "tuktuk":
		return ["Wheel_F", "Wheel_RL", "Wheel_RR"]
	return FOUR


func _load(id: String) -> Node3D:
	var scene: PackedScene = load("%s/%s.glb" % [DIR, id])
	check(scene != null, id + " does not load")
	return scene.instantiate() as Node3D


func _info() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(DIR + "/vehicles.json"))


func _triangles(mesh: Mesh) -> int:
	var total: int = 0
	for s: int in mesh.get_surface_count():
		total += (mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return total


func _box(node: MeshInstance3D) -> AABB:
	return node.transform * node.mesh.get_aabb()


## Surface name to the box of its vertices, in the vehicle's space.
func _surfaces(node: MeshInstance3D) -> Dictionary:
	var out: Dictionary = {}
	for s: int in node.mesh.get_surface_count():
		var points: PackedVector3Array = node.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
		var box := AABB(node.transform * points[0], Vector3.ZERO)
		for p: Vector3 in points:
			box = box.expand(node.transform * p)
		out[node.mesh.surface_get_material(s).resource_name] = box
	return out


func test_nodes_and_materials() -> void:
	for id: String in VEHICLES:
		var root: Node3D = _load(id)
		for name: String in LODS + _wheel_names(id):
			check(root.get_node_or_null(name) is MeshInstance3D, "%s has no %s" % [id, name])
		var meshes: int = root.find_children("*", "MeshInstance3D", true, false).size()
		var apart: Array[String] = []
		if id in PEOPLED:
			apart = PEOPLE
		for name: String in apart:
			check(root.get_node_or_null(name) is MeshInstance3D, "%s has no %s" % [id, name])
		check(meshes == 3 + apart.size() + _wheel_names(id).size(), "%s has %d meshes" % [id, meshes])
		for child: Node in root.find_children("*", "MeshInstance3D", true, false):
			var mesh: Mesh = (child as MeshInstance3D).mesh
			for s: int in mesh.get_surface_count():
				var material := mesh.surface_get_material(s) as BaseMaterial3D
				check(material.resource_name in MATERIALS, "%s has material %s" % [id, material.resource_name])
				check(material.albedo_texture != null and material.albedo_texture.resource_path == DIR + "/vehicle_atlas.webp",
					"%s %s does not use the shared atlas" % [id, material.resource_name])
		# Seven is the least that keeps paint, trim, see-through glass and four separate lamps.
		var near: Dictionary = _surfaces(root.get_node("Body"))
		check(near.size() <= 7, "%s LOD0 has %d surfaces" % [id, near.size()])
		check((root.get_node("Body_LOD1") as MeshInstance3D).mesh.get_surface_count() <= 3, id + " LOD1 surfaces")
		check((root.get_node("Body_LOD2") as MeshInstance3D).mesh.get_surface_count() == 1, id + " LOD2 surfaces")
		var lamps: Array = ["light_brake", "light_turn_L", "light_turn_R"]
		if not id.begins_with("trailer"):
			lamps.append("light_front")
		for lamp: String in lamps:
			check(near.has(lamp), "%s has no %s" % [id, lamp])
		check(near.has("art" if id in LIVERIED else "paint"), id + " has no body colour")
		check((near["light_turn_L"] as AABB).end.x < 0.0, id + " left indicator is not on the left")
		check((near["light_turn_R"] as AABB).position.x > 0.0, id + " right indicator is not on the right")
		check((near["light_brake"] as AABB).position.z > 0.0, id + " brake lamps are not at the back")
		if near.has("light_front"):
			check((near["light_front"] as AABB).end.z < 0.0, id + " headlamps are not at the front")
		root.free()


func test_sizes() -> void:
	var info: Dictionary = _info()
	for id: String in VEHICLES:
		var size: Array = VEHICLES[id]
		var root: Node3D = _load(id)
		var whole: AABB = _box(root.get_node("Body"))
		for name: String in _wheel_names(id):
			whole = whole.merge(_box(root.get_node(name)))
		# The far body has no mirrors, so it gives the width.
		var width: float = _box(root.get_node("Body_LOD2")).size.x
		check_near(whole.size.z, size[0], size[0] * 0.03, id + " length")
		check_near(width, size[1], size[1] * 0.03, id + " width")
		check_between(whole.size.x, size[1] * 0.97, size[1] + 0.75, id + " width over mirrors")
		check_near(whole.end.y, size[2], size[2] * 0.03, id + " height")
		for key: int in 3:
			check_near(float(info[id][["length", "width", "height"][key]]), size[key], 0.001, id + " json size")
		if size[3] > 0.0:
			var front: float = (root.get_node(_wheel_names(id)[0]) as Node3D).position.z
			var rear: float = 0.0
			var rears: int = 0
			for name: String in _wheel_names(id):
				if name.begins_with("Wheel_R") and name.ends_with("L"):
					rear += (root.get_node(name) as Node3D).position.z
					rears += 1
			check_near(rear / rears - front, size[3], size[3] * 0.03, id + " wheelbase")
			check_near(rear / rears + front, 0.0, 0.01, id + " origin is not mid wheelbase")
		root.free()


func test_triangle_budgets() -> void:
	for id: String in VEHICLES:
		var root: Node3D = _load(id)
		var wheels: int = 0
		for name: String in _wheel_names(id):
			wheels += _triangles((root.get_node(name) as MeshInstance3D).mesh)
		var counts: Array[int] = []
		for name: String in LODS:
			counts.append(_triangles((root.get_node(name) as MeshInstance3D).mesh))
		# People apart from the body still count against what is drawn near by.
		if id in PEOPLED:
			for name: String in PEOPLE:
				counts[0] += _triangles((root.get_node(name) as MeshInstance3D).mesh)
		print("     %s: LOD0 %d (wheels %d), LOD1 body %d, LOD2 %d" % [id, counts[0] + wheels, wheels, counts[1], counts[2]])
		check(counts[0] + wheels <= int(VEHICLES[id][4]), "%s LOD0 has %d triangles" % [id, counts[0] + wheels])
		check(counts[1] <= 3100, "%s LOD1 has %d triangles" % [id, counts[1]])
		check(counts[2] < 350, "%s LOD2 has %d triangles" % [id, counts[2]])
		check(counts[1] < counts[0] and counts[2] < counts[1], id + " levels do not get cheaper")
		root.free()


func test_wheels_stand_on_the_ground() -> void:
	var info: Dictionary = _info()
	for id: String in VEHICLES:
		var root: Node3D = _load(id)
		for name: String in _wheel_names(id):
			var wheel: MeshInstance3D = root.get_node(name)
			var box: AABB = _box(wheel)
			check_near(box.position.y, 0.0, 0.008, "%s %s ground" % [id, name])
			var centre: Vector3 = wheel.mesh.get_aabb().get_center()
			check(absf(centre.y) < 0.01 and absf(centre.z) < 0.01, "%s %s is off its axle" % [id, name])
			check_near(wheel.position.y, float(info[id]["wheel_radius"]), 0.005, "%s %s axle height" % [id, name])
			if name.ends_with("L"):
				check(wheel.position.x < 0.0, "%s %s side" % [id, name])
			elif name.ends_with("R"):
				check(wheel.position.x > 0.0, "%s %s side" % [id, name])
		for name: String in LODS:
			check(_box(root.get_node(name)).position.y >= -0.008, "%s %s goes below the ground" % [id, name])
		check_near(_box(root.get_node("Body_LOD2")).position.y, 0.0, 0.008, id + " far wheels")
		root.free()


func test_trailers_couple_to_the_tractor_units() -> void:
	for tractor: String in TRACTORS:
		var truck: Node3D = _load(tractor)
		var fifth := truck.get_node_or_null("Fifth") as Node3D
		check(fifth != null, tractor + " has no Fifth")
		for id: String in TRAILERS:
			var trailer: Node3D = _load(id)
			var hitch := trailer.get_node_or_null("Hitch") as Node3D
			check(hitch != null, id + " has no Hitch")
			if hitch != null and fifth != null:
				check_near(hitch.position.y, fifth.position.y, 0.01, id + " coupling height")
				# Coupled up, the trailer's nose must clear the back of the cab.
				var nose: float = fifth.position.z + _box(trailer.get_node("Body")).position.z - hitch.position.z
				check(nose > -0.65, "%s runs into the cab of %s: nose at %.2f" % [id, tractor, nose])
			trailer.free()
		truck.free()


func test_folder_size() -> void:
	var total: int = 0
	for file: String in DirAccess.get_files_at(DIR):
		total += FileAccess.open(DIR.path_join(file), FileAccess.READ).get_length()
	check(total > 0 and total < 25_000_000, "vehicle files take %d bytes" % total)
