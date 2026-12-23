extends SceneTree
## Puts every licence the game must travel with into one folder:
## godot --headless --path . --script res://installer/licences.gd -- <folder>

const FILES: Dictionary[String, String] = {
	"Ridgeline Rage.txt": "res://LICENSE",
	"Art, sounds and maps.md": "res://ASSET_LICENSES.md",
	"Mai Mahiu map data.md": "res://world/mai_mahiu/map_data/LICENSE.md",
	"Terrain3D.txt": "res://addons/terrain_3d/LICENSE.txt",
}


func _init() -> void:
	var folder: String = OS.get_cmdline_user_args()[0]
	var failed: bool = DirAccess.make_dir_recursive_absolute(folder) != OK
	for name: String in FILES:
		failed = _write(folder.path_join(name), FileAccess.get_file_as_string(FILES[name])) or failed
	var engine: String = "Godot Engine\n\n%s\n\nParts used by the engine\n" % Engine.get_license_text()
	for part: Dictionary in Engine.get_copyright_info():
		engine += "\n%s\n" % part["name"]
		for piece: Dictionary in part["parts"]:
			engine += "  (c) %s\n  Licence: %s\n" % ["\n  (c) ".join(piece["copyright"]), piece["license"]]
	var texts: Dictionary = Engine.get_license_info()
	for name: String in texts:
		engine += "\n\n---- %s ----\n\n%s\n" % [name, texts[name]]
	failed = _write(folder.path_join("Godot Engine.txt"), engine) or failed
	quit(1 if failed else 0)


## True when it went wrong.
func _write(path: String, text: String) -> bool:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null or text.is_empty():
		push_error("no licence text for " + path)
		return true
	return not file.store_string(text)
