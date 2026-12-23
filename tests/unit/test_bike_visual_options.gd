extends TestCase
## Every shape and colour choice must change what is built.


func _signature(look: BikeLook) -> String:
	var bike := BikeVisual.new()
	bike.set_detail(1)
	bike.build(BikeSpec.new(), look)
	var out := PackedStringArray()
	for node: MeshInstance3D in bike.find_children("*", "MeshInstance3D", true, false):
		for s: int in node.mesh.get_surface_count():
			var verts: PackedVector3Array = node.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			out.append("%d:%d" % [hash(verts), node.mesh.surface_get_material(s).get_instance_id()])
	bike.free()
	return "|".join(out)


func _check_choices(property: String) -> void:
	var values: PackedStringArray = []
	for info: Dictionary in BikeLook.new().get_property_list():
		if info["name"] == property:
			values = String(info["hint_string"]).split(",")
	check(values.size() >= 2, "%s has choices" % property)
	var seen: Dictionary[String, String] = {}
	for value: String in values:
		var look := BikeLook.new()
		look.set(property, value)
		var signature: String = _signature(look)
		check(not signature.is_empty(), "%s %s builds" % [property, value])
		check(not seen.has(signature), "%s: %s looks the same as %s" % [property, value, seen.get(signature, "")])
		seen[signature] = value


func test_engine_and_frame() -> void:
	_check_choices("engine")
	_check_choices("frame")


func test_tank_and_seat() -> void:
	_check_choices("tank")
	_check_choices("seat")


func test_fender_and_headlight() -> void:
	_check_choices("front_fender")
	_check_choices("headlight")


func test_exhaust_and_wheels() -> void:
	_check_choices("exhaust")
	_check_choices("wheels")


func test_wind_and_protection() -> void:
	_check_choices("wind")
	_check_choices("protection")


func test_luggage_and_tread() -> void:
	_check_choices("luggage")
	_check_choices("tyre_tread")


func test_graphic_number_and_colours() -> void:
	_check_choices("graphic")
	var plain: String = _signature(BikeLook.new())
	for change: Array in [["number", 7], ["primary", Color.BLUE], ["secondary", Color.RED], ["frame_color", Color.RED],
			["rim_color", Color.RED], ["seat_color", Color.RED]]:
		var look := BikeLook.new()
		look.set(change[0], change[1])
		check(_signature(look) != plain, "%s changes the bike" % change[0])
