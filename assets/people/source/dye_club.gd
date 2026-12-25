extends SceneTree
## Makes the third set of clothes, "_c", what people in Kisumu wear to go out, from the pictures of the first:
##   godot --headless --path . --script assets/people/source/dye_club.gd
## The cloth's own light and dark is kept and gets another colour; prints are painted on it.

const DIR: String = "res://assets/people/"
const SIZE: int = 1024
## How much light the cloth gives back, not what a screen shows.
const WHITE := Color(0.62, 0.62, 0.60)
const BLACK := Color(0.012, 0.012, 0.014)
const RED := Color(0.36, 0.010, 0.016)
const GREEN := Color(0.006, 0.17, 0.065)
const NAVY := Color(0.012, 0.022, 0.07)

var _sources: Dictionary = {}


func _init() -> void:
	# Name: [shirt from, its colour, trim, print, trousers from, their colour or none to keep them]
	_suit("woman_c", "woman4", BLACK, BLACK, "", "woman", null)
	_suit("woman3_c", "woman4", Color(0.60, 0.34, 0.02), BLACK, "", "woman", BLACK * 1.4)
	_suit("woman4_c", "woman4", RED, WHITE, "", "woman4", null)
	_suit("woman5_c", "woman4", WHITE, WHITE, "", "woman5", BLACK)
	_suit("woman6_c", "woman4", WHITE, WHITE, "", "woman5", BLACK)
	_suit("woman7_c", "woman4", BLACK, WHITE, "", "woman5", BLACK)
	_suit("man_c", "man4", RED, WHITE, "", "man", null)
	_suit("man3_c", "man4", BLACK, BLACK, "", "man4", null)
	_suit("man4_c", "man4", WHITE, WHITE, "", "man3", BLACK * 1.5)
	_suit("man6_c", "man4", WHITE, NAVY, "stripes", "man4", null)
	_blouse("woman2_c", "woman2", WHITE, GREEN)
	_shirt("man2_c", "man2", WHITE, Color(0.03, 0.06, 0.15), BLACK * 1.6)
	_shirt("man7_c", "man2", Color(0.10, 0.10, 0.11), Color(0.10, 0.10, 0.11), Color(0.20, 0.15, 0.09))
	_skirt("woman6_c", GREEN)
	_skirt("woman7_c", WHITE)
	quit()


func _open(called: String) -> Image:
	if not _sources.has(called):
		var picture := Image.load_from_file(DIR + called + ".jpg")
		picture.convert(Image.FORMAT_RGB8)
		picture.resize(SIZE, SIZE, Image.INTERPOLATE_LANCZOS)
		_sources[called] = picture
	return _sources[called]


static func _light(colour: Color) -> float:
	var c: Color = colour.srgb_to_linear()
	return c.r * 0.3 + c.g * 0.6 + c.b * 0.1


## How light a piece of cloth is in the middle, for what lies between two corners (0 to 1).
func _mean(picture: Image, from: Vector2, to: Vector2) -> float:
	var sum: float = 0.0
	for n: int in 400:
		var at: Vector2 = from.lerp(to, 0.0) + Vector2((n % 20) / 19.0, (n / 20) / 19.0) * (to - from)
		sum += _light(picture.get_pixelv(Vector2i(at * (SIZE - 1))))
	return sum / 400.0


static func _dyed(colour: Color, shade: float) -> Color:
	var c: Color = colour * clampf(lerpf(1.0, shade, 0.8), 0.35, 1.35)
	c.a = 1.0
	return c.linear_to_srgb()


static func _is_trousers(called: String, u: float, v: float) -> bool:
	if called.begins_with("man"):
		return u < 0.79 and v > 0.405
	if called == "woman4":
		return u < 0.735 and v > 0.405 + (0.02 if u < 0.1 else 0.0)
	return v > 0.428 and u < (0.752 if v < 0.61 else 0.72)


func _suit(out: String, shirt: String, colour: Color, trim: Color, printed: String, trousers: String, other: Variant) -> void:
	var top: Image = _open(shirt + "_clothes")
	var low: Image = _open(trousers + "_clothes")
	var man: bool = out.begins_with("man")
	var light: float = _mean(top, Vector2(0.08, 0.1) if man else Vector2(0.10, 0.12), Vector2(0.24, 0.3) if man else Vector2(0.38, 0.3))
	var dark: float = _mean(low, Vector2(0.10, 0.6), Vector2(0.24, 0.85))
	var result := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGB8)
	for y: int in SIZE:
		for x: int in SIZE:
			var u: float = float(x) / SIZE
			var v: float = float(y) / SIZE
			var c: Color
			if _is_trousers(trousers, u, v):
				c = low.get_pixel(x, y)
				if other != null:
					c = _dyed(other, _light(c) / dark)
			else:
				c = top.get_pixel(x, y)
				var edge: bool = c.s > 0.45 # the first shirt has its trim in orange
				var paint: Color = trim if edge else colour
				if printed == "stripes" and v < 0.40 and u < 0.71 and fposmod(v * 17.0, 1.0) < 0.42:
					paint = trim
				c = _dyed(paint, 1.0 if edge else _light(c) / light)
			result.set_pixel(x, y, c)
	_keep(result, out + "_clothes", SIZE)


func _blouse(out: String, from: String, colour: Color, skirt: Color) -> void:
	var source: Image = _open(from + "_clothes")
	var light: float = _mean(source, Vector2(0.3, 0.65), Vector2(0.5, 0.9))
	var dark: float = _mean(source, Vector2(0.2, 0.28), Vector2(0.6, 0.48))
	var result := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGB8)
	for y: int in SIZE:
		for x: int in SIZE:
			var u: float = float(x) / SIZE
			var v: float = float(y) / SIZE
			var below: bool = u < 0.79 and v > 0.165 and v < 0.55
			if Vector2((u - 0.104) / 0.046, (v - 0.552) / 0.030).length() < 1.0:
				below = false # the tip of a sleeve reaches in there
			var shade: float = _light(source.get_pixel(x, y)) / (dark if below else light)
			result.set_pixel(x, y, _dyed(skirt, shade * _gathers(u, v)) if below else _dyed(colour, shade))
	_keep(result, out + "_clothes", SIZE)


## A shirt with dark drops all over it.
func _shirt(out: String, from: String, colour: Color, drops: Color, trousers: Color) -> void:
	var source: Image = _open(from + "_clothes")
	var light: float = _mean(source, Vector2(0.3, 0.65), Vector2(0.5, 0.9))
	var dark: float = _mean(source, Vector2(0.15, 0.12), Vector2(0.27, 0.5))
	var result := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGB8)
	for y: int in SIZE:
		for x: int in SIZE:
			var u: float = float(x) / SIZE
			var v: float = float(y) / SIZE
			var shade: float = _light(source.get_pixel(x, y))
			if u > 0.055 and u < 0.795 and v < 0.59 and source.get_pixel(x, y).r > source.get_pixel(x, y).g:
				result.set_pixel(x, y, _dyed(trousers, shade / dark))
				continue
			var cell := Vector2(u * 15.0 + 0.5 * float(floori(v * 13.0) % 2), v * 13.0)
			var middle := Vector2(0.5, 0.5) + Vector2(sin(cell.floor().x * 7.1 + cell.floor().y * 3.3), cos(cell.floor().y * 5.7 + cell.floor().x)) * 0.10
			var in_cell: Vector2 = cell - cell.floor() - middle
			result.set_pixel(x, y, _dyed(drops if in_cell.length() < 0.27 else colour, shade / light))
	_keep(result, out + "_clothes", SIZE)


func _skirt(out: String, colour: Color) -> void:
	var source: Image = _open("woman6_skirt")
	var light: float = _mean(source, Vector2(0.2, 0.28), Vector2(0.6, 0.48))
	var result := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGB8)
	for y: int in SIZE:
		for x: int in SIZE:
			result.set_pixel(x, y, _dyed(colour, _light(source.get_pixel(x, y)) / light * _gathers(float(x) / SIZE, float(y) / SIZE)))
	_keep(result, out + "_skirt", 512)


## Folds from seam to seam, as in a gathered skirt.
static func _gathers(u: float, v: float) -> float:
	var wave: float = v * 210.0 + 2.2 * sin(u * 17.0) + 1.3 * sin(u * 41.0 + v * 30.0)
	return 0.90 + 0.22 * sin(wave) * (0.55 + 0.45 * sin(u * 9.0 + v * 55.0))


func _keep(picture: Image, called: String, size: int) -> void:
	picture.resize(size, size, Image.INTERPOLATE_LANCZOS)
	picture.save_jpg(DIR + called + ".jpg", 0.88)
	print("made ", called)
