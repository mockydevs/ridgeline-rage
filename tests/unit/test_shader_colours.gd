extends TestCase
## With smoothed edges a colour kept in the corners is read a little outside its triangle and can fall below
## nothing. A power of that is not a number, and the glow makes a white ball of it.

const PLACES: Array[String] = ["res://world", "res://vfx", "res://assets", "res://car", "res://bike", "res://core", "res://social"]


func test_no_shader_takes_a_power_of_a_bare_corner_colour() -> void:
	var bare := RegEx.create_from_string("pow\\(\\s*COLOR")
	check(bare.search("ALBEDO = pow(COLOR.rgb, vec3(2.2));") != null, "the search itself finds nothing")
	var files: PackedStringArray = []
	for place: String in PLACES:
		_collect(place, files)
	check(files.size() > 100, "only %d files looked at" % files.size())
	for file: String in files:
		check(bare.search(FileAccess.get_file_as_string(file)) == null, "%s: use max(COLOR.rgb, vec3(0.0))" % file)


func _collect(place: String, into: PackedStringArray) -> void:
	for file: String in DirAccess.get_files_at(place):
		if file.get_extension() in ["gd", "gdshader", "gdshaderinc"]:
			into.append(place.path_join(file))
	for inner: String in DirAccess.get_directories_at(place):
		_collect(place.path_join(inner), into)
