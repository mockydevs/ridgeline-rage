extends SceneTree
## Paints the two atlases of the market stalls: godot --headless --path . --script res://assets/market/source/paint.gd -- <src>
## <src> holds the Poly Haven files (textures/<id>/, models/<id>/), which are not in the repository.

const Atlas := preload("res://assets/market/atlas.gd")
const SIDE: int = 2048

var src: String
var colour := PackedByteArray()
var normal := PackedByteArray()
var rough := PackedByteArray()
var noise := FastNoiseLite.new()
var cells := FastNoiseLite.new()
# What the last painted point is like, besides its colour.
var high: float = 0.0 ## height in pixels
var gloss: float = 0.7 ## roughness


func _initialize() -> void:
	src = OS.get_cmdline_user_args()[0]
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 1.0
	noise.fractal_octaves = 3
	cells.noise_type = FastNoiseLite.TYPE_CELLULAR
	cells.frequency = 1.0
	cells.fractal_type = FastNoiseLite.FRACTAL_NONE
	cells.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
	_start()
	_goods()
	_save("goods")
	_start()
	_frame()
	_save("frame")
	quit()


func _start() -> void:
	colour.resize(SIDE * SIDE * 3)
	colour.fill(128)
	normal.resize(SIDE * SIDE * 3)
	for n: int in SIDE * SIDE:
		normal[n * 3] = 128
		normal[n * 3 + 1] = 128
		normal[n * 3 + 2] = 255
	rough.resize(SIDE * SIDE)
	rough.fill(180)


func _save(name: String) -> void:
	var to: String = ProjectSettings.globalize_path("res://assets/market/")
	Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_RGB8, colour).save_webp(to + name + "_colour.webp", true, 0.9)
	Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_RGB8, normal).save_webp(to + name + "_normal.webp", true, 0.9)
	Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_L8, rough).save_webp(to + name + "_rough.webp", true, 0.85)
	print("painted ", name)


## Fills a part of the atlas. `shade` gets a place from 0 to 1 in it, gives the colour and leaves
## the height and roughness in `high` and `gloss`.
func _fill(at: Rect2i, shade: Callable) -> void:
	var w: int = at.size.x
	var h: int = at.size.y
	var heights := PackedFloat32Array()
	heights.resize(w * h)
	for y: int in h:
		for x: int in w:
			high = 0.0
			gloss = 0.7
			var c: Color = shade.call((x + 0.5) / w, (y + 0.5) / h)
			var i: int = (at.position.y + y) * SIDE + at.position.x + x
			colour[i * 3] = clampi(int(c.r * 255.0), 0, 255)
			colour[i * 3 + 1] = clampi(int(c.g * 255.0), 0, 255)
			colour[i * 3 + 2] = clampi(int(c.b * 255.0), 0, 255)
			rough[i] = clampi(int(gloss * 255.0), 0, 255)
			heights[y * w + x] = high
	for y: int in h:
		for x: int in w:
			var dx: float = (heights[y * w + mini(x + 1, w - 1)] - heights[y * w + maxi(x - 1, 0)]) * 0.5
			var dy: float = (heights[mini(y + 1, h - 1) * w + x] - heights[maxi(y - 1, 0) * w + x]) * 0.5
			var n := Vector3(-dx, dy, 1.0).normalized()
			var i: int = (at.position.y + y) * SIDE + at.position.x + x
			normal[i * 3] = int(n.x * 127.0 + 128.0)
			normal[i * 3 + 1] = int(n.y * 127.0 + 128.0)
			normal[i * 3 + 2] = int(n.z * 127.0 + 128.0)


func _read(path: String) -> Image:
	var image: Image = Image.load_from_file(src + "/" + path)
	image.convert(Image.FORMAT_RGB8)
	return image


func _blit(into: PackedByteArray, at: Rect2i, image: Image) -> void:
	var data: PackedByteArray = image.get_data()
	var channels: int = 1 if into == rough else 3
	for y: int in at.size.y:
		var from: int = y * at.size.x * 3
		var to: int = (at.position.y + y) * SIDE + at.position.x
		for x: int in at.size.x:
			if into.size() == SIDE * SIDE:
				rough[to + x] = data[from + x * 3]
			else:
				for k: int in channels:
					into[(to + x) * 3 + k] = data[from + x * 3 + k]


## A surface of a Poly Haven model or texture into a part of the atlas, as it is or retinted.
func _photo(at: Rect2i, diff: String, nor: String, rgh: String, tint: Callable = Callable(), rough_channel: int = 0) -> void:
	var image: Image = _read(diff)
	image.resize(at.size.x, at.size.y, Image.INTERPOLATE_LANCZOS)
	if tint.is_valid():
		for y: int in at.size.y:
			for x: int in at.size.x:
				image.set_pixel(x, y, tint.call(image.get_pixel(x, y), float(x) / at.size.x, float(y) / at.size.y))
	# The black round a scan's pieces becomes their own colour, so that a plain ball can wear it too.
	var sum := Color(0, 0, 0)
	var seen: int = 0
	for y: int in at.size.y:
		for x: int in at.size.x:
			var c: Color = image.get_pixel(x, y)
			if c.get_luminance() > 0.06:
				sum += c
				seen += 1
	for y: int in at.size.y:
		for x: int in at.size.x:
			if image.get_pixel(x, y).get_luminance() <= 0.06:
				image.set_pixel(x, y, sum / maxi(seen, 1))
	_blit(colour, at, image)
	var bumps: Image = _read(nor)
	bumps.resize(at.size.x, at.size.y, Image.INTERPOLATE_LANCZOS)
	_blit(normal, at, bumps)
	var shine: Image = _read(rgh)
	shine.resize(at.size.x, at.size.y, Image.INTERPOLATE_LANCZOS)
	var data: PackedByteArray = shine.get_data()
	for y: int in at.size.y:
		for x: int in at.size.x:
			rough[(at.position.y + y) * SIDE + at.position.x + x] = data[(y * at.size.x + x) * 3 + rough_channel]


func _model(what: StringName, id: String, tint: Callable = Callable()) -> void:
	var base: String = "models/%s/textures/%s_" % [id, id]
	var arm: bool = FileAccess.file_exists(src + "/" + base + "arm_1k.jpg")
	_photo(Atlas.GOODS[what], base + "diff_1k.jpg", base + "nor_gl_1k.jpg", base + ("arm_1k.jpg" if arm else "rough_1k.jpg"), tint, 1 if arm else 0)


## Noise from 0 to 1.
func n2(x: float, y: float) -> float:
	return clampf(noise.get_noise_2d(x, y) * 0.8 + 0.5, 0.0, 1.0)


## 1 on the small specks of a fine scatter.
func speck(x: float, y: float, size: float) -> float:
	return 1.0 - smoothstep(size * 0.6, size, cells.get_noise_2d(x, y) + 1.0)


func _goods() -> void:
	_fill(Atlas.GOODS[&"white"], func(_u: float, _v: float) -> Color:
		gloss = 0.5
		return Color.WHITE)
	# Fruit skins: u goes round, v from the stalk end to the other.
	_fill(Atlas.GOODS[&"tomato"], func(u: float, v: float) -> Color:
		var c := Color(0.70, 0.075, 0.035).lerp(Color(0.86, 0.20, 0.04), n2(u * 6.0, v * 4.0))
		c = c.lerp(Color(0.93, 0.52, 0.10), smoothstep(0.28, 0.0, v + 0.12 * (n2(u * 30.0, v * 3.0) - 0.5)) * 0.8)
		c = c.lerp(Color(0.98, 0.70, 0.30), speck(u * 90.0, v * 60.0, 0.16) * 0.55)
		c = c.darkened(speck(u * 14.0 + 7.0, v * 11.0, 0.14) * 0.45)
		gloss = 0.20 + 0.16 * n2(u * 20.0, v * 20.0)
		high = n2(u * 24.0, v * 16.0) * 0.7
		return c)
	_fill(Atlas.GOODS[&"unripe"], func(u: float, v: float) -> Color:
		var c := Color(0.82, 0.36, 0.05).lerp(Color(0.42, 0.50, 0.07), smoothstep(0.35, 0.7, n2(u * 4.0 + 9.0, v * 3.0) + 0.3 * (0.5 - v)))
		c = c.lerp(Color(0.92, 0.80, 0.35), speck(u * 80.0, v * 55.0, 0.16) * 0.5)
		gloss = 0.24 + 0.16 * n2(u * 20.0, v * 20.0)
		high = n2(u * 24.0, v * 16.0) * 0.7
		return c)
	_fill(Atlas.GOODS[&"calyx"], func(u: float, v: float) -> Color:
		gloss = 0.75
		high = n2(u * 40.0, v * 8.0) * 2.0
		return Color(0.13, 0.22, 0.05).lerp(Color(0.34, 0.42, 0.12), n2(u * 40.0, v * 6.0)))
	# Oranges and mangoes are smooth: slow changes of colour and only a few tiny marks.
	_fill(Atlas.GOODS[&"orange"], func(u: float, v: float) -> Color:
		var side: float = 0.5 + 0.5 * cos((u - 0.2) * TAU)
		var ripe: float = clampf(0.25 + 0.55 * side + 0.35 * (v - 0.4) + 0.10 * (n2(u * 1.5, v * 1.5) - 0.5), 0.0, 1.0)
		var c := Color(0.50, 0.58, 0.09).lerp(Color(0.90, 0.72, 0.07), smoothstep(0.15, 0.55, ripe)).lerp(Color(0.95, 0.55, 0.04), smoothstep(0.55, 0.95, ripe))
		var pore: float = speck(u * 70.0, v * 50.0, 0.30)
		c = c.darkened(pore * 0.07)
		c = c.lerp(Color(0.42, 0.28, 0.08), speck(u * 17.0 + 3.0, v * 13.0, 0.05) * 0.5)
		gloss = 0.38 + 0.12 * pore
		high = -pore * 1.6
		return c)
	_fill(Atlas.GOODS[&"mango"], func(u: float, v: float) -> Color:
		var drift: float = 0.10 * (n2(u * 1.5, v * 1.5 + 11.0) - 0.5)
		var c := Color(0.45, 0.55, 0.10).lerp(Color(0.95, 0.70, 0.09), smoothstep(0.05, 0.65, v + drift))
		var side: float = 0.5 + 0.5 * cos((u - 0.3) * TAU)
		c = c.lerp(Color(0.80, 0.20, 0.07), smoothstep(0.35, 1.0, side + drift) * smoothstep(0.02, 0.5, v) * (1.0 - smoothstep(0.75, 1.0, v)) * 0.9)
		c = c.lerp(Color(0.96, 0.88, 0.55), speck(u * 60.0, v * 42.0, 0.10) * 0.5)
		gloss = 0.36
		high = n2(u * 30.0, v * 20.0) * 0.25
		return c)
	_fill(Atlas.GOODS[&"green_mango"], func(u: float, v: float) -> Color:
		var drift: float = 0.10 * (n2(u * 1.5, v * 1.5) - 0.5)
		var c := Color(0.30, 0.45, 0.08).lerp(Color(0.68, 0.66, 0.12), smoothstep(0.2, 0.9, v + drift))
		var side: float = 0.5 + 0.5 * cos((u - 0.3) * TAU)
		c = c.lerp(Color(0.66, 0.28, 0.09), smoothstep(0.65, 1.05, side + drift) * smoothstep(0.1, 0.6, v) * 0.6)
		c = c.lerp(Color(0.82, 0.84, 0.50), speck(u * 60.0, v * 42.0, 0.10) * 0.55)
		gloss = 0.42
		high = n2(u * 30.0, v * 20.0) * 0.25
		return c)
	_fill(Atlas.GOODS[&"melon"], func(u: float, v: float) -> Color:
		var wave: float = sin(u * TAU * 11.0 + 2.6 * (n2(u * 26.0, v * 14.0) - 0.5) + 1.4 * sin(v * 17.0 + u * 30.0))
		var dark: float = smoothstep(-0.15, 0.45, wave + 1.3 * (n2(u * 60.0, v * 30.0) - 0.5))
		var c := Color(0.34, 0.49, 0.18).lerp(Color(0.06, 0.17, 0.05), dark)
		c = c.lerp(Color(0.55, 0.62, 0.28), speck(u * 100.0, v * 50.0, 0.3) * 0.35)
		c = c.lerp(Color(0.80, 0.68, 0.30), smoothstep(0.7, 0.85, n2(u * 5.0, v * 3.0 + 2.0)) * 0.7) # where it lay
		gloss = 0.3 + 0.25 * n2(u * 30.0, v * 30.0)
		high = n2(u * 40.0, v * 20.0) * 0.6
		return c)
	_fill(Atlas.GOODS[&"melon_cut"], func(u: float, v: float) -> Color:
		var at := Vector2(u - 0.5, v - 0.5) * 2.0
		var r: float = at.length()
		var c := Color(0.82, 0.08, 0.07).lerp(Color(0.93, 0.24, 0.17), n2(u * 22.0, v * 22.0))
		c = c.lerp(Color(0.96, 0.55, 0.50), speck(u * 40.0, v * 40.0, 0.3) * 0.5)
		c = c.lerp(Color(0.95, 0.72, 0.62), smoothstep(0.70, 0.83, r))
		c = c.lerp(Color(0.90, 0.93, 0.76), smoothstep(0.80, 0.86, r))
		c = c.lerp(Color(0.12, 0.28, 0.07), smoothstep(0.92, 0.945, r))
		gloss = 0.22 if r < 0.8 else 0.5
		high = n2(u * 30.0, v * 30.0) * 3.0
		# Black seeds in two loose rings.
		var turn: float = atan2(at.y, at.x)
		for ring: Array in [[0.36, 9, 0.3], [0.56, 15, 0.0]]:
			var step: float = TAU / ring[1]
			var one: float = roundf((turn - ring[2]) / step) * step + ring[2]
			var off: Vector2 = at.rotated(-one) - Vector2(ring[0] + 0.05 * sin(one * 7.0), 0.0)
			if Vector2(off.x / 0.055, off.y / 0.030).length() < 1.0:
				c = Color(0.05, 0.025, 0.02)
				gloss = 0.15
				high += 2.0
		return c)
	_fill(Atlas.GOODS[&"pine"], func(u: float, v: float) -> Color:
		var a: float = u * 9.0 + v * 7.0
		var b: float = u * 9.0 - v * 7.0
		var cell := Vector2(a - floorf(a) - 0.5, b - floorf(b) - 0.5)
		var edge: float = maxf(absf(cell.x), absf(cell.y)) * 2.0
		var eye: float = cell.length()
		var ripe: float = n2(u * 3.0, v * 2.0 + 20.0) + (v - 0.5) * 0.5
		var c := Color(0.42, 0.40, 0.07).lerp(Color(0.86, 0.52, 0.05), smoothstep(0.35, 0.7, ripe))
		c = c.lerp(Color(0.19, 0.15, 0.04), smoothstep(0.72, 0.98, edge))
		c = c.lerp(Color(0.34, 0.19, 0.05), smoothstep(0.20, 0.08, eye))
		gloss = 0.65
		high = (1.0 - edge * edge) * 6.0 + 3.0 * smoothstep(0.14, 0.0, eye)
		return c)
	_fill(Atlas.GOODS[&"pine_leaf"], func(u: float, v: float) -> Color:
		var c := Color(0.20, 0.33, 0.14).lerp(Color(0.40, 0.50, 0.26), n2(u * 30.0, v * 3.0))
		c = c.lerp(Color(0.62, 0.45, 0.14), smoothstep(0.78, 1.0, v + 0.2 * n2(u * 10.0, v * 10.0) - 0.1))
		c = c.lerp(Color(0.55, 0.22, 0.14), smoothstep(0.82, 1.0, absf(u - 0.5) * 2.0) * 0.8)
		gloss = 0.55
		high = sin(u * 90.0) * 0.6
		return c)
	_model(&"banana", "bananas")
	# The avocados of the markets here stay green.
	_model(&"avocado", "food_avocado_01", func(c: Color, u: float, v: float) -> Color:
		return Color(0.20, 0.34, 0.07).lerp(Color(0.44, 0.52, 0.14), n2(u * 3.0, v * 3.0)) * (0.55 + 2.2 * c.get_luminance()))
	_model(&"lemon", "lemon")
	_model(&"lime", "food_lime_01")
	_model(&"onion", "yellow_onion")
	_model(&"red_onion", "yellow_onion", func(c: Color, _u: float, _v: float) -> Color:
		var light: float = c.get_luminance()
		return Color(0.36, 0.07, 0.17).lerp(Color(0.86, 0.62, 0.66), smoothstep(0.45, 0.95, light)).darkened(maxf(0.45 - light, 0.0)))
	_model(&"sweet_potato", "sweet_potato")
	_model(&"ginger", "food_ginger_01")
	_greens()
	_fishes()
	_things()
	for n: int in 3:
		_kanga(n)


## A leaf: u across, v from the stalk to the tip.
func _leaf(u: float, v: float, dark: Color, light: Color, vein: Color) -> Color:
	var side: float = absf(u - 0.5) * 2.0
	var c: Color = dark.lerp(light, n2(u * 9.0, v * 9.0))
	c = c.lerp(light.lightened(0.12), smoothstep(0.55, 0.9, n2(u * 4.0 + 3.0, v * 4.0)) * 0.5)
	var rib: float = 1.0 - smoothstep(0.02, 0.02 + 0.07 * (1.0 - v), side)
	var branch: float = fposmod((v - side * 0.30) * 7.0 + 0.3 * n2(u * 12.0, v * 12.0), 1.0)
	var veins: float = (1.0 - smoothstep(0.03, 0.11, absf(branch - 0.5))) * (1.0 - side * 0.6) * float(side > 0.06)
	var fine: float = (1.0 - smoothstep(0.02, 0.10, absf(cells.get_noise_2d(u * 16.0, v * 16.0) + 0.1))) * 0.25
	c = c.lerp(vein, maxf(maxf(rib, veins * 0.8), fine))
	gloss = 0.52 + 0.2 * n2(u * 20.0, v * 20.0)
	high = (rib * 5.0 + veins * 3.0 + n2(u * 14.0, v * 14.0) * 5.0)
	return c


func _greens() -> void:
	_fill(Atlas.GOODS[&"sukuma"], func(u: float, v: float) -> Color:
		var c: Color = _leaf(u, v, Color(0.055, 0.19, 0.11), Color(0.14, 0.33, 0.17), Color(0.55, 0.68, 0.45))
		return c.lerp(Color(0.62, 0.56, 0.14), smoothstep(0.72, 0.86, n2(u * 5.0 + 30.0, v * 5.0)) * smoothstep(0.5, 1.0, absf(u - 0.5) * 2.0)))
	_fill(Atlas.GOODS[&"cabbage"], func(u: float, v: float) -> Color:
		return _leaf(u, v, Color(0.38, 0.55, 0.24), Color(0.66, 0.76, 0.42), Color(0.90, 0.93, 0.74)))
	_fill(Atlas.GOODS[&"coriander"], func(u: float, v: float) -> Color:
		return _leaf(u, v, Color(0.09, 0.27, 0.05), Color(0.24, 0.46, 0.10), Color(0.48, 0.64, 0.28)))
	_fill(Atlas.GOODS[&"husk"], func(u: float, v: float) -> Color:
		var line: float = n2(u * 45.0, v * 1.5)
		var c := Color(0.36, 0.50, 0.17).lerp(Color(0.70, 0.74, 0.42), line)
		c = c.lerp(Color(0.72, 0.60, 0.34), smoothstep(0.75, 1.0, v + 0.3 * n2(u * 8.0, v * 4.0) - 0.15))
		gloss = 0.68
		high = line * 3.0
		return c)
	for roasted: bool in [false, true]:
		_fill(Atlas.GOODS[&"roast" if roasted else &"kernel"], func(u: float, v: float) -> Color:
			# u along the cob, v round it: rows of kernels.
			var row: float = v * 14.0
			var along: float = u * 30.0 + 0.5 * floorf(row)
			var cell := Vector2(along - floorf(along) - 0.5, row - floorf(row) - 0.5)
			var bulge: float = clampf(1.0 - Vector2(cell.x * 1.8, cell.y * 1.9).length_squared(), 0.0, 1.0)
			var one: float = n2(floorf(along) * 3.7, floorf(row) * 5.3)
			var c := Color(0.93, 0.78, 0.30).lerp(Color(0.97, 0.91, 0.66), one)
			c = c.darkened(0.45 * (1.0 - smoothstep(0.0, 0.45, bulge)))
			if roasted:
				c = c.lerp(Color(0.72, 0.40, 0.08), 0.45)
				var burnt: float = smoothstep(0.42, 0.85, n2(u * 5.0, v * 5.0 + 7.0) + (one - 0.5) * 0.35)
				c = c.lerp(Color(0.20, 0.10, 0.03), burnt * 0.85)
			gloss = 0.42
			high = bulge * 5.0
			return c)
	_fill(Atlas.GOODS[&"stem"], func(u: float, v: float) -> Color:
		var line: float = n2(u * 30.0, v * 2.0)
		gloss = 0.55
		high = line * 3.0
		return Color(0.30, 0.45, 0.20).lerp(Color(0.66, 0.74, 0.46), line).lerp(Color(0.45, 0.50, 0.22), n2(u * 3.0, v * 7.0) * 0.4))


func _fish(u: float, v: float, fried: bool) -> Color:
	# Seen from the side: x from -1 (snout) to 1 (tail), y from -1.4 to 1.4 of half its height.
	var x: float = u * 2.0 - 1.0
	var y: float = (0.5 - v) * 2.8
	var half: float = Atlas.fish_half(x)
	var r: float = clampf(y / maxf(half, 0.05), -1.3, 1.3)
	var scales_at := Vector2(x * 26.0, y * 9.0)
	scales_at.x += 0.5 * floorf(scales_at.y)
	var cell := Vector2(scales_at.x - floorf(scales_at.x), scales_at.y - floorf(scales_at.y) - 0.5)
	var scale_edge: float = smoothstep(0.34, 0.50, Vector2(cell.x - 0.3, cell.y).length())
	var scales: float = scale_edge * float(x > -0.46 and x < 0.66)
	var c: Color
	if fried:
		# Deep fried: scaled before, so none are left; a dry crackled crust, darkest at the edges.
		var crust: float = n2(x * 5.0, y * 4.0)
		c = Color(0.40, 0.18, 0.035).lerp(Color(0.63, 0.34, 0.075), crust)
		c = c.lerp(Color(0.19, 0.07, 0.015), smoothstep(0.50, 0.78, n2(x * 9.0 + 4.0, y * 7.0)) * 0.8)
		c = c.lerp(Color(0.17, 0.065, 0.015), smoothstep(0.45, 1.0, absf(r)) * 0.75)
		c = c.lerp(Color(0.24, 0.10, 0.02), smoothstep(-0.52, -0.72, x) * 0.55)
		var blister: float = n2(x * 34.0, y * 24.0)
		c = c.lerp(Color(0.74, 0.45, 0.13), smoothstep(0.62, 0.85, blister) * 0.45)
		gloss = 0.34 + 0.34 * n2(x * 20.0, y * 14.0)
		high = blister * 5.0 + n2(x * 70.0, y * 50.0) * 2.0
		for cut: float in Atlas.CUTS:
			# Slashed to the bone, open in the heat: pale flesh inside a dark crisp lip.
			var off: float = absf(x - cut - y * 0.13) + 0.010 * (n2(y * 9.0 + cut * 40.0, 3.0) - 0.5)
			var wide: float = 0.030 * sqrt(maxf(1.0 - pow(r / 0.78, 2.0), 0.0))
			if off < wide + 0.026 and absf(r) < 0.80:
				c = c.lerp(Color(0.16, 0.06, 0.015), (1.0 - smoothstep(wide, wide + 0.026, off)) * 0.85)
				if off < wide:
					c = Color(0.88, 0.76, 0.55).lerp(Color(0.62, 0.36, 0.12), smoothstep(0.35, 1.0, off / wide)).darkened(0.18 * n2(x * 60.0, y * 26.0))
					gloss = 0.62
				high -= 9.0 * (1.0 - smoothstep(wide * 0.4, wide + 0.012, off))
	else:
		c = Color(0.60, 0.65, 0.66).lerp(Color(0.86, 0.87, 0.82), smoothstep(0.0, -0.7, r))
		c = c.lerp(Color(0.12, 0.17, 0.14), smoothstep(0.05, 0.80, r))
		c = c.lerp(Color(0.55, 0.50, 0.30), smoothstep(0.35, 0.7, n2(x * 3.0, y * 3.0 + 9.0)) * 0.35)
		c = c.darkened(0.22 * smoothstep(0.4, 1.0, sin(x * 24.0)) * smoothstep(-0.3, 0.5, r) * float(x > -0.4)) # bars
		c = c.lightened(speck(scales_at.x, scales_at.y, 0.5) * 0.25 * float(x > -0.46 and x < 0.66))
		c = c.darkened(scales * 0.28)
		gloss = 0.06 + 0.12 * n2(x * 14.0, y * 10.0)
		high = -scales * 2.0
	var gill: float = absf(Vector2(x + 0.80, y * 0.42).length() - 0.34)
	if x > -0.72 and gill < 0.022 and absf(r) < 0.86:
		c = c.darkened(0.5)
		high -= 3.0
	var mouth: float = absf(y + 0.10 - (x + 1.0) * -0.9)
	if x < -0.84 and mouth < 0.035:
		c = c.darkened(0.55)
	var eye: float = Vector2((x + 0.77) * 1.0, (y - 0.22) * 0.37).length()
	if eye < 0.075:
		if fried:
			c = Color(0.66, 0.56, 0.42) if eye < 0.036 else Color(0.15, 0.06, 0.02)
		else:
			c = Color(0.04, 0.04, 0.04) if eye < 0.042 else Color(0.82, 0.70, 0.30)
		gloss = 0.08
		high = 4.0 * (1.0 - eye / 0.075)
	if absf(r) > 1.0 or x > 0.66:
		# Fins and tail: rays.
		var ray: float = 0.5 + 0.5 * sin((atan2(y, x - 0.45) if x > 0.6 else x * 2.2 + absf(y) * 0.9) * 46.0)
		c = (Color(0.27, 0.11, 0.025) if fried else Color(0.30, 0.34, 0.32)).darkened(0.35 * ray)
		gloss = 0.35
		high = ray * 2.0
	return c


func _fishes() -> void:
	for fried: bool in [false, true]:
		_fill(Atlas.GOODS[&"fried" if fried else &"tilapia"], _fish.bind(fried))
	_fill(Atlas.GOODS[&"fin"], func(u: float, v: float) -> Color:
		var ray: float = 0.5 + 0.5 * sin(u * 80.0)
		gloss = 0.16
		high = ray * 2.0
		return Color(0.42, 0.45, 0.42).darkened(0.35 * ray).lerp(Color(0.62, 0.42, 0.36), smoothstep(0.75, 1.0, v)))
	_fill(Atlas.GOODS[&"omena"], func(u: float, v: float) -> Color:
		# Many small silver fish lying every way: slivers in turned cells.
		var best := Color(0.20, 0.18, 0.13)
		var up: float = 0.0
		for layer: int in 3:
			var at := Vector2(u * 7.0 + layer * 0.37, v * 14.0 + layer * 0.61)
			var cell := at.floor()
			var luck: float = fposmod(sin(cell.x * 12.9 + cell.y * 78.2 + layer * 37.7) * 437.5, 1.0)
			var off: Vector2 = ((at - cell - Vector2(0.5, 0.5)) * Vector2(1.0, 0.5)).rotated((luck - 0.5) * 2.2)
			var d: float = Vector2(off.x / 0.52, off.y / 0.11).length()
			if d < 1.0:
				best = Color(0.52, 0.50, 0.42).lerp(Color(0.86, 0.85, 0.78), luck).darkened(0.28 * d + 0.35 * float(off.y < -0.02))
				up = (1.0 - d) * 4.0 + layer * 2.0
				if Vector2((off.x + 0.36) / 0.035, off.y / 0.035).length() < 1.0:
					best = Color(0.05, 0.04, 0.03)
		gloss = 0.26
		high = up
		return best)


func _things() -> void:
	_fill(Atlas.GOODS[&"metal"], func(u: float, v: float) -> Color:
		var c := Color(0.52, 0.55, 0.56).lerp(Color(0.70, 0.72, 0.72), n2(u * 5.0, v * 5.0))
		c = c.lightened(smoothstep(0.80, 0.95, n2(u * 80.0, v * 4.0)) * 0.3)
		var rust: float = smoothstep(0.72, 0.98, n2(u * 6.0 + 12.0, v * 6.0))
		c = c.lerp(Color(0.36, 0.20, 0.09), rust)
		gloss = 0.13 + 0.55 * rust + 0.14 * n2(u * 9.0, v * 9.0)
		high = n2(u * 6.0, v * 6.0) * 4.0 - rust
		return c)
	var linen: Image = _read("textures/rough_linen/diff.jpg")
	linen.resize(256, 256, Image.INTERPOLATE_LANCZOS)
	var mean: float = 0.0
	for y: int in range(0, 256, 8):
		for x: int in range(0, 256, 8):
			mean += linen.get_pixel(x, y).get_luminance() / 1024.0
	var weave: String = "textures/rough_linen/"
	# Shirt cloth: the linen's threads, with soft creases.
	_fill(Atlas.GOODS[&"linen"], func(u: float, v: float) -> Color:
		var thread: float = linen.get_pixel(int(u * 255.0), int(v * 255.0)).get_luminance() - mean
		var crease: float = noise.get_noise_2d(u * 5.0 + v * 2.0, v * 2.5)
		var light: float = clampf(0.86 + thread * 0.9 + crease * 0.08, 0.0, 1.0)
		gloss = 0.88
		high = thread * 6.0 + crease * 14.0
		return Color(light, light, light))
	_photo(Atlas.GOODS[&"sack"], weave + "diff.jpg", weave + "nor.jpg", weave + "rough.jpg", func(c: Color, u: float, v: float) -> Color:
		var light: float = 0.95 + (c.get_luminance() - mean) * 2.2
		return Color(0.60, 0.47, 0.28) * light * (0.82 + 0.3 * n2(u * 5.0, v * 5.0)))
	var jeans: String = "textures/denim_fabric/"
	_photo(Atlas.GOODS[&"denim"], jeans + "diff.jpg", jeans + "nor.jpg", jeans + "rough.jpg")
	var planks: Image = _read("textures/weathered_brown_planks/diff.jpg").get_region(Rect2i(0, 199, 512, 76))
	planks.resize(256, 256, Image.INTERPOLATE_LANCZOS)
	_blit(colour, Atlas.GOODS[&"wood"], planks)
	_fill(Atlas.GOODS[&"wicker"], func(u: float, v: float) -> Color:
		var a: float = u * 24.0
		var b: float = v * 14.0
		var over: bool = (int(a) + int(b)) % 2 == 0
		var f := Vector2(a - floorf(a), b - floorf(b))
		var round_: float = sin(f.y * PI) if over else sin(f.x * PI)
		var c := Color(0.45, 0.29, 0.12).lerp(Color(0.74, 0.55, 0.28), n2(floorf(a) * 7.0, floorf(b) * 3.0))
		gloss = 0.55
		high = round_ * 4.0 + float(over) * 2.0
		return c.darkened(0.55 * (1.0 - round_)))
	_fill(Atlas.GOODS[&"plastic"], func(u: float, v: float) -> Color:
		var c := Color(0.92, 0.92, 0.90).darkened(0.14 * smoothstep(0.35, 1.0, n2(u * 4.0, v * 4.0)))
		c = c.lightened(smoothstep(0.82, 0.95, n2(u * 70.0, v * 3.0 + u * 20.0)) * 0.5)
		gloss = 0.34 + 0.3 * n2(u * 12.0, v * 12.0)
		return c)
	_fill(Atlas.GOODS[&"sisal"], func(u: float, v: float) -> Color:
		var twist: float = 0.5 + 0.5 * sin((u * 10.0 + v * 4.0) * TAU)
		var fibre: float = n2(u * 90.0 + v * 40.0, v * 12.0)
		gloss = 0.85
		high = twist * 4.0 + fibre * 2.0
		return Color(0.52, 0.40, 0.21).lerp(Color(0.80, 0.68, 0.42), fibre).darkened(0.35 * (1.0 - twist)))


## A printed cloth of no real maker: a border of teeth and dots round a field of drops, flowers and
## a medallion, in three colours, without any writing.
func _kanga(n: int) -> void:
	var inks: Array = [[Color(0.78, 0.10, 0.08), Color(0.97, 0.74, 0.10), Color(0.09, 0.07, 0.07)],
		[Color(0.05, 0.30, 0.56), Color(0.94, 0.92, 0.84), Color(0.93, 0.45, 0.08)],
		[Color(0.04, 0.42, 0.30), Color(0.96, 0.82, 0.22), Color(0.42, 0.08, 0.30)]][n]
	_fill(Atlas.GOODS[StringName("kanga%d" % n)], func(u: float, v: float) -> Color:
		var ground: Color = inks[0]
		var light: Color = inks[1]
		var deep: Color = inks[2]
		var c: Color = ground
		var edge: float = minf(minf(u, 1.0 - u), minf(v, 1.0 - v))
		var along: float = u if minf(v, 1.0 - v) < minf(u, 1.0 - u) else v
		if edge < 0.17:
			c = deep
			var tooth: float = absf(fposmod(along * 13.0, 1.0) - 0.5) * 2.0
			if edge > 0.035 and edge < 0.035 + 0.055 * (1.0 - tooth):
				c = light
			if edge > 0.145 - 0.040 * (1.0 - tooth) and edge < 0.155:
				c = ground
			var dot := Vector2(fposmod(along * 26.0, 1.0) - 0.5, (edge - 0.105) * 26.0)
			if dot.length() < 0.24:
				c = light
		elif edge < 0.19:
			c = light
		else:
			# Drops in rows, every other row shifted.
			var at := Vector2(u * 9.0, v * 9.0)
			at.x += 0.5 * (int(floorf(at.y)) % 2)
			var p: Vector2 = at - at.floor() - Vector2(0.5, 0.5)
			var lean: float = p.x - 0.16 * sin(p.y * 4.0)
			var drop: float = Vector2(lean / maxf(0.26 * (0.55 + p.y), 0.03), p.y / 0.36).length()
			if drop < 1.0:
				c = light if drop > 0.55 else deep
			var spot := Vector2(u * 18.0 + 0.25, v * 18.0)
			if (spot - spot.floor() - Vector2(0.5, 0.5)).length() < 0.11 and drop > 1.25:
				c = light
			var mid := Vector2(u - 0.5, v - 0.5)
			var r: float = mid.length()
			var turn: float = atan2(mid.y, mid.x)
			if r < 0.215 + 0.028 * sin(turn * 12.0):
				c = deep
				if r < 0.20 + 0.02 * sin(turn * 12.0):
					c = ground
				if absf(r - 0.168) < 0.013:
					c = light
				if r < 0.145 * (0.62 + 0.38 * absf(sin(turn * 4.0))):
					c = light
				if r < 0.085 * (0.62 + 0.38 * absf(cos(turn * 4.0))):
					c = deep
				if r < 0.030:
					c = light
		var threads: float = sin(u * 512.0 * 1.3) * sin(v * 512.0 * 1.3)
		c = c.darkened(0.10 * n2(u * 30.0, v * 30.0) + 0.04 * threads)
		gloss = 0.82
		high = threads * 0.8
		return c)


# --- the frame -----------------------------------------------------------------------------------

func _frame() -> void:
	var wood: Image = _read("textures/weathered_brown_planks/diff.jpg")
	var wood_n: Image = _read("textures/weathered_brown_planks/nor.jpg")
	var wood_r: Image = _read("textures/weathered_brown_planks/rough.jpg")
	for n: int in Atlas.PLANKS:
		var at := Rect2i(0, 128 * n, 1024, 128)
		var from := Rect2i(0, int(43.0 + 78.8 * (n + 2)), 1024, 74)
		var part: Array[Image] = [wood.get_region(from), wood_n.get_region(from), wood_r.get_region(from)]
		for image: Image in part:
			image.resize(1024, 128, Image.INTERPOLATE_LANCZOS)
		for y: int in 128:
			var rim: float = minf(y, 127 - y) / 128.0
			for x: int in 1024:
				var c: Color = part[0].get_pixel(x, y)
				c = c.lightened(0.07 * n2(x * 0.003 + n * 9.0, y * 0.008)) * 1.20
				# Dirt and old juice along the edges and in patches.
				c = c.darkened(0.55 * (1.0 - smoothstep(0.0, 0.09, rim)))
				var stain: float = smoothstep(0.62, 0.95, n2(x * 0.006 + n * 31.0, y * 0.011))
				c = c.lerp(Color(0.10, 0.06, 0.04), stain * 0.40)
				if Vector2(minf(x - 26, 998 - x), y - 64).length() < 7.0:
					c = Color(0.16, 0.11, 0.09)
				var i: int = (at.position.y + y) * SIDE + x
				colour[i * 3] = clampi(int(c.r * 255.0), 0, 255)
				colour[i * 3 + 1] = clampi(int(c.g * 255.0), 0, 255)
				colour[i * 3 + 2] = clampi(int(c.b * 255.0), 0, 255)
		_blit(normal, at, part[1])
		for y: int in 128:
			for x: int in 1024:
				rough[(at.position.y + y) * SIDE + x] = int(part[2].get_pixel(x, y).r * 255.0)
	var bark: String = "textures/eucalyptus_bark/"
	_photo(Atlas.FRAME[&"bark"], bark + "diff.jpg", bark + "nor.jpg", bark + "rough.jpg", func(c: Color, u: float, v: float) -> Color:
		var knot: float = Vector2((fposmod(u * 3.0 + floorf(v * 7.0) * 0.37, 1.0) - 0.5) * 0.9, (fposmod(v * 7.0, 1.0) - 0.5) * 1.8).length()
		var one: float = n2(floorf(v * 7.0) * 11.0, floorf(u * 3.0) * 5.0)
		if one > 0.55 and knot < 0.22:
			c = c.darkened(0.6 * smoothstep(0.22, 0.08, knot)).lerp(Color(0.62, 0.48, 0.30), 0.5 * smoothstep(0.03, 0.0, absf(knot - 0.18)))
		return (c * 1.12).lerp(Color(0.55, 0.46, 0.36), 0.12))
	_cloths()
	var iron: String = "textures/rusty_corrugated_iron/"
	# Old galvanised sheets, rusting in patches and along the low edge.
	_photo(Atlas.FRAME[&"iron"], iron + "diff.jpg", iron + "nor.jpg", iron + "rough.jpg", func(c: Color, u: float, v: float) -> Color:
		var zinc: Color = Color(0.50, 0.52, 0.52) * (0.55 + 1.5 * c.get_luminance())
		var rusted: float = smoothstep(0.35, 0.80, n2(u * 3.0 + 7.0, v * 2.0) + 0.45 * (v - 0.5))
		return zinc.lerp(c, 0.15 + 0.80 * rusted))
	var weave: String = "textures/rough_linen/"
	_photo(Atlas.FRAME[&"burlap"], weave + "diff.jpg", weave + "nor.jpg", weave + "rough.jpg", func(c: Color, u: float, v: float) -> Color:
		var coarse: float = sin(u * 420.0 + 3.0 * n2(u * 40.0, v * 40.0)) * sin(v * 300.0 + 3.0 * n2(u * 30.0, v * 30.0 + 5.0))
		return Color(0.60, 0.46, 0.27) * (0.55 + c.get_luminance() * 1.0 + coarse * 0.22) * (0.80 + 0.35 * n2(u * 5.0, v * 5.0)))
	_fill(Atlas.FRAME[&"plastic"], func(u: float, v: float) -> Color:
		var c := Color(0.92, 0.92, 0.90).darkened(0.16 * smoothstep(0.35, 1.0, n2(u * 4.0, v * 4.0)))
		c = c.lightened(smoothstep(0.82, 0.95, n2(u * 70.0, v * 3.0 + u * 20.0)) * 0.5)
		c = c.lerp(Color(0.45, 0.34, 0.22), smoothstep(0.6, 1.0, v) * n2(u * 20.0, v * 20.0))
		gloss = 0.36 + 0.3 * n2(u * 12.0, v * 12.0)
		return c)
	var prices: Array[String] = ["30/=", "150/=", "50/=", "20/="]
	for n: int in 4:
		_board(Atlas.FRAME[StringName("board%d" % n)], prices[n], n)
	_fill(Atlas.FRAME[&"metal"], func(u: float, v: float) -> Color:
		var c := Color(0.46, 0.48, 0.49).lerp(Color(0.64, 0.66, 0.66), n2(u * 5.0, v * 5.0))
		var rust: float = smoothstep(0.66, 0.95, n2(u * 6.0 + 2.0, v * 6.0))
		gloss = 0.3 + 0.5 * rust
		high = -rust * 2.0
		return c.lerp(Color(0.34, 0.18, 0.08), rust))
	_fill(Atlas.FRAME[&"rope"], func(u: float, v: float) -> Color:
		var twist: float = 0.5 + 0.5 * sin((u * 14.0 + v * 6.0) * TAU)
		var fibre: float = n2(u * 90.0 + v * 40.0, v * 12.0)
		gloss = 0.85
		high = twist * 6.0 + fibre * 2.0
		return Color(0.48, 0.37, 0.20).lerp(Color(0.76, 0.64, 0.40), fibre).darkened(0.45 * (1.0 - twist)))
	_fill(Atlas.FRAME[&"end"], func(u: float, v: float) -> Color:
		var r: float = Vector2(u - 0.5, v - 0.5).length() * 2.0
		var ring: float = sin(r * 40.0 + n2(u * 6.0, v * 6.0) * 4.0)
		var c := Color(0.62, 0.47, 0.28).darkened(0.18 * ring + 0.2 * n2(u * 30.0, v * 30.0))
		c = c.lerp(Color(0.24, 0.17, 0.10), smoothstep(0.82, 0.95, r))
		c = c.darkened(0.5 * (1.0 - smoothstep(0.01, 0.03, absf(v - 0.5 - (u - 0.5) * 0.3))) * float(u > 0.55))
		gloss = 0.8
		high = ring
		return c)
	_fill(Atlas.FRAME[&"dial"], func(u: float, v: float) -> Color:
		var at := Vector2(u - 0.5, v - 0.5) * 2.0
		var r: float = at.length()
		var turn: float = atan2(at.y, at.x)
		var c := Color(0.90, 0.88, 0.80)
		if r > 0.62 and r < 0.82 and absf(fposmod(turn / TAU * 40.0, 1.0) - 0.5) < 0.12:
			c = Color(0.08, 0.08, 0.08)
		if at.y < 0.08 and at.y > -0.6 and absf(at.x + at.y * 0.55) < 0.03:
			c = Color(0.72, 0.08, 0.05)
		if r < 0.09:
			c = Color(0.20, 0.20, 0.22)
		if r > 0.86:
			c = Color(0.50, 0.40, 0.18).darkened(0.3 * n2(u * 12.0, v * 12.0))
		gloss = 0.25
		return c)


func _cloths() -> void:
	var linen: Image = _read("textures/rough_linen/diff.jpg")
	linen.resize(512, 512, Image.INTERPOLATE_LANCZOS)
	var mean: float = 0.0
	for y: int in range(0, 512, 16):
		for x: int in range(0, 512, 16):
			mean += linen.get_pixel(x, y).get_luminance() / 1024.0
	var stripes: Array = [[Color(0.72, 0.14, 0.10), Color(0.88, 0.83, 0.70)], [Color(0.10, 0.30, 0.55), Color(0.87, 0.84, 0.73)]]
	for k: int in 2:
		var at: Rect2i = Atlas.FRAME[StringName("cloth%d" % k)]
		_fill(at, func(u: float, v: float) -> Color:
			# u across the stall, v from the back to the front edge.
			var thread: float = linen.get_pixel(int(u * 511.0), int(v * 511.0)).get_luminance() - mean
			var band: float = u * (10.0 if k == 0 else 8.0)
			var c: Color = stripes[k][int(band) % 2]
			if k == 1 and absf(fposmod(band, 1.0) - 0.5) < 0.07 and int(band) % 2 == 1:
				c = Color(0.80, 0.55, 0.14)
			var sun: float = smoothstep(0.1, 0.95, n2(u * 1.5, v * 1.5 + k * 9.0))
			c = c.lerp(Color(0.82, 0.76, 0.66), 0.14 + 0.20 * sun)
			var dirt: float = smoothstep(0.4, 1.0, n2(u * 4.0 + 3.0, v * 2.5)) * 0.22 + smoothstep(0.55, 1.0, v) * 0.30 * n2(u * 30.0, v * 5.0)
			c = c.lerp(Color(0.30, 0.22, 0.14), dirt)
			c = c.lightened(clampf(thread * 0.7, 0.0, 0.3)).darkened(clampf(-thread * 0.9, 0.0, 0.3))
			for hem: float in [0.015, 0.985, 0.90]:
				if absf(v - hem) < 0.006:
					c = c.darkened(0.3 if fposmod(u * 90.0, 1.0) < 0.6 else 0.05)
			gloss = 0.9
			high = thread * 8.0 + 3.0 * n2(u * 9.0, v * 4.0) + float(absf(v - 0.95) < 0.05) * 2.0
			return c)
	_fill(Atlas.FRAME[&"tarp"], func(u: float, v: float) -> Color:
		var thread: float = sin(u * 700.0) * sin(v * 700.0)
		var c := Color(0.07, 0.24, 0.46).lerp(Color(0.12, 0.33, 0.56), n2(u * 1.2, v * 1.2))
		high = absf(noise.get_noise_2d(u * 4.0, v * 2.0)) * 9.0 + thread * 0.3
		gloss = 0.62 + 0.15 * n2(u * 4.0, v * 4.0)
		for patch: Array in [[Rect2(0.08, 0.55, 0.22, 0.24), Color(0.10, 0.36, 0.24)], [Rect2(0.58, 0.14, 0.18, 0.20), Color(0.55, 0.50, 0.40)], [Rect2(0.66, 0.66, 0.24, 0.16), Color(0.35, 0.42, 0.55)]]:
			var r: Rect2 = patch[0]
			if r.has_point(Vector2(u, v)):
				c = patch[1]
				c = c.darkened(0.2 * n2(u * 20.0, v * 20.0))
				var rim: float = minf(minf(u - r.position.x, r.end.x - u), minf(v - r.position.y, r.end.y - v))
				high += 3.0
				if rim > 0.008 and rim < 0.018 and fposmod((u + v) * 60.0, 1.0) < 0.55:
					c = Color(0.82, 0.78, 0.62)
		c = c.lerp(Color(0.62, 0.68, 0.72), smoothstep(0.6, 1.0, n2(u * 2.0 + 8.0, v * 2.0)) * 0.18)
		c = c.lerp(Color(0.36, 0.26, 0.16), smoothstep(0.5, 1.0, n2(u * 2.0, v * 3.0 + 13.0)) * 0.3)
		for hem: float in [0.015, 0.985]:
			if absf(v - hem) < 0.012:
				c = c.darkened(0.3)
		return c.darkened(0.05 * thread))


## A torn piece of carton with a price on it, painted by hand.
func _board(at: Rect2i, price: String, n: int) -> void:
	# The strokes of each sign in a box 1 wide and 2 high.
	var signs: Dictionary = {
		"0": [[Vector2(0.5, 0), Vector2(0.95, 0.4), Vector2(0.95, 1.6), Vector2(0.5, 2), Vector2(0.05, 1.6), Vector2(0.05, 0.4), Vector2(0.5, 0)]],
		"1": [[Vector2(0.2, 0.4), Vector2(0.6, 0), Vector2(0.55, 2)]],
		"2": [[Vector2(0.05, 0.4), Vector2(0.45, 0), Vector2(0.95, 0.4), Vector2(0.8, 0.95), Vector2(0.05, 2), Vector2(1.0, 1.95)]],
		"3": [[Vector2(0.05, 0.2), Vector2(0.6, 0), Vector2(0.95, 0.45), Vector2(0.4, 0.95), Vector2(0.95, 1.45), Vector2(0.65, 2), Vector2(0.0, 1.8)]],
		"5": [[Vector2(0.95, 0.0), Vector2(0.15, 0.05), Vector2(0.08, 0.95), Vector2(0.65, 0.85), Vector2(0.98, 1.4), Vector2(0.6, 2), Vector2(0.02, 1.85)]],
		"/": [[Vector2(0.95, 0.05), Vector2(0.05, 1.95)]],
		"=": [[Vector2(0.0, 0.75), Vector2(1.0, 0.68)], [Vector2(0.02, 1.35), Vector2(1.0, 1.28)]],
	}
	var strokes: Array[PackedVector2Array] = []
	var wide: float = 0.82 / (price.length() * 1.3)
	for k: int in price.length():
		for line: Array in signs[price[k]]:
			var points := PackedVector2Array()
			for p: Vector2 in line:
				points.append(Vector2(0.10 + wide * (k * 1.32 + p.x), 0.26 + p.y * 0.24 + 0.012 * sin(k * 2.3 + n + p.x * 3.0)))
			strokes.append(points)
	_fill(at, func(u: float, v: float) -> Color:
		var c := Color(0.62, 0.47, 0.28).darkened(0.18 * n2(u * 8.0 + n * 5.0, v * 6.0) + 0.08 * n2(u * 90.0, v * 20.0))
		c = c.darkened(0.25 * smoothstep(0.35, 0.5, maxf(absf(u - 0.5), absf(v - 0.5)) + 0.03 * n2(u * 30.0, v * 30.0)))
		gloss = 0.9
		high = sin(u * 110.0) * 0.6 + n2(u * 20.0, v * 20.0)
		var here := Vector2(u, v * 0.75)
		for line: PackedVector2Array in strokes:
			for k: int in line.size() - 1:
				var a := Vector2(line[k].x, line[k].y * 0.75)
				var b := Vector2(line[k + 1].x, line[k + 1].y * 0.75)
				if here.distance_to(Geometry2D.get_closest_point_to_segment(here, a, b)) < 0.024 + 0.006 * n2(u * 25.0, v * 25.0):
					return (Color(0.62, 0.07, 0.05) if n == 1 else Color(0.07, 0.06, 0.07)).lightened(0.2 * n2(u * 60.0, v * 60.0))
		return c)
