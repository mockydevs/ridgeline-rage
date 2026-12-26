extends "res://assets/market/source/paint.gd"
## Paints only the fried tilapia into the finished pictures again, without the Poly Haven files:
## godot --headless --path . --script res://assets/market/source/repaint_fish.gd


func _initialize() -> void:
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 1.0
	noise.fractal_octaves = 3
	colour = _finished("colour", Image.FORMAT_RGB8)
	normal = _finished("normal", Image.FORMAT_RGB8)
	rough = _finished("rough", Image.FORMAT_L8)
	_fill(Atlas.GOODS[&"fried"], _fish.bind(true))
	_save("goods")
	quit()


func _finished(part: String, format: Image.Format) -> PackedByteArray:
	var image: Image = Image.load_from_file(ProjectSettings.globalize_path("res://assets/market/goods_%s.webp" % part))
	image.convert(format)
	return image.get_data()
