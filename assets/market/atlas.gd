class_name MarketAtlas

## Where things are in the two pictures of the market stalls, and the materials that show them.
## assets/market/source/ paints the pictures; the pixels below are of an atlas SIDE wide.

const SIDE: float = 2048.0
const DIR := "res://assets/market/"
const GOODS: Dictionary = {
	&"white": Rect2i(0, 0, 64, 64), # what has no places in the picture looks here, and stays as it was
	&"tomato": Rect2i(256, 0, 256, 256), &"unripe": Rect2i(512, 0, 256, 256), &"calyx": Rect2i(768, 0, 256, 256),
	&"red_onion": Rect2i(1024, 0, 256, 256), &"orange": Rect2i(1280, 0, 256, 256), &"mango": Rect2i(1536, 0, 256, 256),
	&"green_mango": Rect2i(1792, 0, 256, 256), &"melon": Rect2i(0, 256, 512, 256), &"melon_cut": Rect2i(512, 256, 256, 256),
	&"pine": Rect2i(768, 256, 256, 256), &"pine_leaf": Rect2i(1024, 256, 256, 256), &"avocado": Rect2i(1280, 256, 256, 256),
	&"lemon": Rect2i(1536, 256, 256, 256), &"lime": Rect2i(1792, 256, 256, 256), &"banana": Rect2i(0, 512, 512, 512),
	&"sukuma": Rect2i(512, 512, 512, 512), &"cabbage": Rect2i(1024, 512, 256, 256), &"coriander": Rect2i(1280, 512, 256, 256),
	&"husk": Rect2i(1536, 512, 256, 256), &"kernel": Rect2i(1792, 512, 256, 256), &"roast": Rect2i(1024, 768, 256, 256),
	&"stem": Rect2i(1280, 768, 256, 256), &"onion": Rect2i(1536, 768, 256, 256), &"sweet_potato": Rect2i(1792, 768, 256, 256),
	&"tilapia": Rect2i(0, 1024, 512, 256), &"fried": Rect2i(0, 1280, 512, 256), &"fin": Rect2i(512, 1024, 256, 256),
	&"omena": Rect2i(768, 1024, 256, 256), &"metal": Rect2i(1024, 1024, 256, 256), &"sack": Rect2i(1280, 1024, 256, 256),
	&"wicker": Rect2i(1536, 1024, 256, 256), &"wood": Rect2i(1792, 1024, 256, 256), &"ginger": Rect2i(512, 1280, 256, 256),
	&"denim": Rect2i(768, 1280, 256, 256), &"linen": Rect2i(1024, 1280, 256, 256), &"plastic": Rect2i(1280, 1280, 256, 256),
	&"sisal": Rect2i(1536, 1280, 256, 256), &"kanga0": Rect2i(0, 1536, 512, 512), &"kanga1": Rect2i(512, 1536, 512, 512),
	&"kanga2": Rect2i(1024, 1536, 512, 512),
}
const PLANKS: int = 8 ## strips of worn wood, each 1024 x 128 from the top left
const FRAME: Dictionary = {
	&"bark": Rect2i(1024, 0, 512, 1024), &"cloth0": Rect2i(1536, 0, 512, 512), &"cloth1": Rect2i(1536, 512, 512, 512),
	&"tarp": Rect2i(0, 1024, 512, 512), &"iron": Rect2i(512, 1024, 512, 512), &"burlap": Rect2i(1024, 1024, 512, 512),
	&"plastic": Rect2i(1536, 1024, 512, 512), &"board0": Rect2i(0, 1536, 256, 192), &"board1": Rect2i(256, 1536, 256, 192),
	&"board2": Rect2i(512, 1536, 256, 192), &"board3": Rect2i(768, 1536, 256, 192), &"metal": Rect2i(0, 1728, 256, 256),
	&"rope": Rect2i(256, 1728, 256, 256), &"end": Rect2i(512, 1728, 256, 256), &"dial": Rect2i(768, 1728, 256, 256),
}

const PARTS: Array[String] = ["_colour.webp", "_normal.webp", "_rough.webp"]

static var _materials: Dictionary = {}
static var _asked: Dictionary = {} # path -> true, while it is read from the disk on another thread


## Begins to read a file on another thread, so that nobody waits for it later.
static func ask(path: String) -> void:
	if not _asked.has(path) and not ResourceLoader.has_cached(path):
		_asked[path] = ResourceLoader.load_threaded_request(path) == OK


## The file, from there if it was asked for.
static func fetch(path: String) -> Resource:
	var asked: bool = _asked.get(path, false)
	_asked.erase(path)
	return ResourceLoader.load_threaded_get(path) if asked else load(path)


static func ask_for_pictures() -> void:
	for file: String in ["frame", "goods"]:
		for part: String in PARTS:
			ask(DIR + file + part)


## The part of the goods' picture, or the frame's, in texture coordinates, a little inside its edges.
static func goods(what: StringName) -> Rect2:
	return _inside(GOODS[what])


static func frame(what: StringName) -> Rect2:
	return _inside(FRAME[what])


static func plank(n: int) -> Rect2:
	return _inside(Rect2i(0, 128 * posmod(n, PLANKS), 1024, 128))


static func _inside(at: Rect2i) -> Rect2:
	return Rect2((Vector2(at.position) + Vector2(3, 3)) / SIDE, (Vector2(at.size) - Vector2(6, 6)) / SIDE)


## Where a fried tilapia was slashed before it went into the oil, along u.
const CUTS: Array[float] = [-0.26, -0.03, 0.20, 0.43]


## Half the height of a tilapia at u, which is -1 at the snout and 1 where the tail ends, as a part
## of half its greatest height. The tail fin is not in it beyond the narrow part before it.
static func fish_half(u: float) -> float:
	if u < -0.3:
		return pow(maxf(1.0 - pow((-0.3 - u) / 0.7, 2.0), 0.0), 0.62)
	return lerpf(1.0, 0.24, smoothstep(-0.3, 0.68, u))


static func goods_material() -> StandardMaterial3D:
	return _material(&"goods", "goods")


static func frame_material() -> StandardMaterial3D:
	return _material(&"frame", "frame")


## The frame's picture again, for cloth that the sun shines through.
static func cloth_material() -> StandardMaterial3D:
	if not _materials.has(&"cloth"):
		var cloth: StandardMaterial3D = frame_material().duplicate()
		cloth.backlight_enabled = true
		cloth.backlight = Color(0.42, 0.36, 0.30)
		cloth.backlight_texture = cloth.albedo_texture
		_materials[&"cloth"] = cloth
	return _materials[&"cloth"]


static func _material(key: StringName, file: String) -> StandardMaterial3D:
	if not _materials.has(key):
		var made := StandardMaterial3D.new()
		made.albedo_texture = fetch(DIR + file + PARTS[0])
		made.normal_enabled = true
		made.normal_texture = fetch(DIR + file + PARTS[1])
		made.roughness_texture = fetch(DIR + file + PARTS[2])
		made.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		made.metallic_specular = 0.7 # wet fish and waxy skins catch the light
		made.vertex_color_use_as_albedo = true
		made.vertex_color_is_srgb = true
		made.cull_mode = BaseMaterial3D.CULL_DISABLED
		_materials[key] = made
	return _materials[key]
