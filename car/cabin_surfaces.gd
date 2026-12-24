class_name CabinSurfaces
extends RefCounted
## The surfaces inside a car, one material to each name the cabins are built with. Their pictures
## are made here by code and tile; a picture set of the same name in assets/vehicles/surfaces/
## (<base>_albedo.png, _normal.png, _roughness.png) takes its place. The colour is the model's own,
## per vertex, and the pictures lighten and darken it.

const DIR: String = "res://assets/vehicles/surfaces"
const SIZE: int = 256
## name -> [base of the file names, how many tiles to a metre, roughness, metallic, specular,
## depth of the grain]
const KINDS: Dictionary = {
	"SoftPlastic": ["plastic", 9.0, 0.78, 0.0, 0.35, 0.55],
	"GlossBlack": ["gloss", 3.0, 0.16, 0.0, 0.6, 0.04],
	"Metal": ["metal", 7.0, 0.34, 0.85, 0.5, 0.3],
	"Leather": ["leather", 8.0, 0.52, 0.0, 0.45, 0.7],
	"Perforated": ["perforated", 9.0, 0.6, 0.0, 0.4, 0.8],
	"Cloth": ["cloth", 11.0, 0.95, 0.0, 0.15, 0.8],
	"Headlining": ["headlining", 9.0, 0.97, 0.0, 0.1, 0.5],
	"Carpet": ["carpet", 6.0, 1.0, 0.0, 0.05, 1.0],
	"Grille": ["grille", 14.0, 0.45, 0.6, 0.4, 1.0],
}

static var _made: Dictionary = {}


static func material(label: String) -> StandardMaterial3D:
	if not _made.has(label):
		_made[label] = _make(label, KINDS.get(label, KINDS["SoftPlastic"]))
	return _made[label]


static func _make(label: String, kind: Array) -> StandardMaterial3D:
	var made := StandardMaterial3D.new()
	made.resource_name = label
	made.vertex_color_use_as_albedo = true
	made.roughness = kind[2]
	made.metallic = kind[3]
	made.metallic_specular = kind[4]
	# Laid over each part from three sides in its own space, so a turning wheel keeps its grain.
	made.uv1_triplanar = true
	made.uv1_scale = Vector3.ONE * float(kind[1])
	made.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var base: String = DIR.path_join(str(kind[0]))
	var given: bool = ResourceLoader.exists(base + "_albedo.png")
	var height: Image = null if given else _height(label)
	made.albedo_texture = load(base + "_albedo.png") if given else _shades(height, label)
	if ResourceLoader.exists(base + "_normal.png"):
		made.normal_enabled = true
		made.normal_texture = load(base + "_normal.png")
	elif height != null:
		var bumps: Image = height.duplicate() as Image
		bumps.bump_map_to_normal_map(float(kind[5]) * 4.0)
		bumps.generate_mipmaps(true)
		made.normal_enabled = true
		made.normal_texture = ImageTexture.create_from_image(bumps)
	if ResourceLoader.exists(base + "_roughness.png"):
		made.roughness = 1.0
		made.roughness_texture = load(base + "_roughness.png")
	return made


## The relief of a surface, 0 deep to 1 high, tiling.
static func _height(label: String) -> Image:
	var image := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.seed = label.hash() % 1000
	var rng := RandomNumberGenerator.new()
	rng.seed = label.hash()
	var cells := FastNoiseLite.new()
	cells.noise_type = FastNoiseLite.TYPE_CELLULAR
	cells.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	cells.frequency = 0.075 if label == "Leather" or label == "Perforated" else 0.16
	noise.frequency = 0.03
	for y: int in SIZE:
		for x: int in SIZE:
			var h: float = 0.5
			match label:
				"SoftPlastic":
					h = 0.5 + 0.45 * _tiled(cells, x, y)
				"Leather", "Perforated":
					h = clampf(0.25 + _tiled(cells, x, y) * 1.6, 0.0, 0.9) + 0.1 * _tiled(noise, x, y)
					if label == "Perforated":
						var at := Vector2((x + (16 if (y / 16) % 2 == 1 else 0)) % 32 - 16, y % 32 - 16)
						h *= smoothstep(4.0, 6.0, at.length())
				"Cloth", "Headlining":
					var thread: int = 8 if label == "Cloth" else 4
					var over: bool = (x / thread + y / thread) % 2 == 0
					var across: float = float((y if over else x) % thread) / thread
					h = 0.25 + 0.6 * sin(across * PI) + 0.25 * (rng.randf() - 0.5)
				"Carpet":
					h = rng.randf() * 0.8 + 0.2 * _tiled(noise, x * 4, y * 4)
				"Metal":
					h = 0.5 + 0.4 * _tiled(noise, x / 24, y * 9)
				"Grille":
					var hole := Vector2((x + (8 if (y / 14) % 2 == 1 else 0)) % 16 - 8, y % 14 - 7)
					h = smoothstep(4.0, 6.0, hole.length())
				_:
					h = 0.5 + 0.05 * _tiled(noise, x, y)
			image.set_pixel(x, y, Color(clampf(h, 0.0, 1.0), clampf(h, 0.0, 1.0), clampf(h, 0.0, 1.0)))
	return image


## Noise that meets itself at the edges: four samples blended across the tile.
static func _tiled(noise: FastNoiseLite, x: int, y: int) -> float:
	var u: float = float(x % SIZE) / SIZE
	var v: float = float(y % SIZE) / SIZE
	var a: float = lerpf(noise.get_noise_2d(x % SIZE, y % SIZE), noise.get_noise_2d(x % SIZE - SIZE, y % SIZE), u)
	var b: float = lerpf(noise.get_noise_2d(x % SIZE, y % SIZE - SIZE), noise.get_noise_2d(x % SIZE - SIZE, y % SIZE - SIZE), u)
	return lerpf(a, b, v)


## The relief seen as light and dark: hollows hold shadow and a little dust.
static func _shades(height: Image, label: String) -> ImageTexture:
	var depth: float = {"Carpet": 0.45, "Cloth": 0.3, "Headlining": 0.14, "Leather": 0.16, "Perforated": 0.6,
			"Grille": 0.85, "Metal": 0.1, "SoftPlastic": 0.08, "GlossBlack": 0.02}.get(label, 0.1)
	var image := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for y: int in SIZE:
		for x: int in SIZE:
			var h: float = height.get_pixel(x, y).r
			var light: float = 1.0 - depth * (1.0 - h)
			image.set_pixel(x, y, Color(light, light, light))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
