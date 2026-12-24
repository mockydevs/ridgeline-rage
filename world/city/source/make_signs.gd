extends SceneTree

## Paints assets/signs/shop_signs.png: sixteen boards by hand, words that name a trade and nobody.
## Run in a window: godot --path . --script res://world/city/source/make_signs.gd

const WORDS: Array[String] = ["DUKA LA JUMLA", "KINYOZI", "SALON & SPA", "HOTELI", "BUTCHERY", "CHEMIST", "HARDWARE", "MITUMBA",
	"SAMAKI FRESH", "BAKERY", "CYBER CAFE", "FUNDI WA NGUO", "SIMU & CHARGER", "MBOGA NA MATUNDA", "CHAI & CHAPATI", "WELDING"]
const PAINT: Array[Array] = [["f4efe2", "b3201c"], ["1f4f8f", "f7f3e6"], ["b0306a", "fff4e0"], ["f2c230", "1c1a18"], ["a81f1b", "fbf6ea"], ["1d7a4a", "ffffff"],
	["2b2f36", "f2b72c"], ["eae4d4", "1f4f8f"], ["2a7f95", "fdf8ec"], ["e58a2b", "2a1a10"], ["183a63", "8fe0f0"], ["efe6d0", "5a2a72"], ["2f9a48", "fff6d8"],
	["f3ead4", "2c7a34"], ["8a3b1e", "ffe9b8"], ["55595e", "ffd23a"]]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(2048, 512)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	for i: int in 16:
		var board := ColorRect.new()
		board.color = Color(PAINT[i][0])
		board.position = Vector2(i % 4 * 512, i / 4 * 128)
		board.size = Vector2(512, 128)
		view.add_child(board)
		var line := ReferenceRect.new()
		line.border_color = Color(PAINT[i][1])
		line.border_width = 5.0
		line.editor_only = false
		line.position = Vector2(10, 10)
		line.size = Vector2(492, 108)
		board.add_child(line)
		var text := Label.new()
		text.text = WORDS[i]
		text.add_theme_font_size_override(&"font_size", mini(74, int(740.0 / WORDS[i].length())))
		text.add_theme_color_override(&"font_color", Color(PAINT[i][1]))
		text.add_theme_color_override(&"font_outline_color", Color(PAINT[i][1]))
		text.add_theme_constant_override(&"outline_size", 5)
		text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		text.size = Vector2(512, 128)
		board.add_child(text)
	for n: int in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var picture: Image = view.get_texture().get_image()
	# Sun and rain on old paint.
	var wear := FastNoiseLite.new()
	wear.seed = 8
	wear.frequency = 0.02
	wear.fractal_octaves = 5
	for y: int in picture.get_height():
		for x: int in picture.get_width():
			var worn: float = smoothstep(0.12, 0.5, wear.get_noise_2d(x, y * 0.5)) * 0.35
			var colour: Color = picture.get_pixel(x, y).lerp(Color(0.55, 0.50, 0.44), worn)
			colour.a = 1.0
			picture.set_pixel(x, y, colour)
	picture.convert(Image.FORMAT_RGB8)
	picture.save_png("res://assets/signs/shop_signs.png")
	quit()
